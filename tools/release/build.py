"""Build Falcon releases. Signing the feed and publishing are separate steps."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import stat
import struct
import subprocess
import tempfile
import zipfile

if __package__:
    from . import channel
else:
    import channel

ROOT = Path(__file__).resolve().parents[2]
GAME = ROOT / "game"
BRAND = GAME / "brand"
PRESS = ROOT / "reference" / "release"
CAREER = PRESS.parent / "career"
META = json.loads((BRAND / "release.json").read_text("utf-8"))
VERSION = re.search(r'^config/version="([^"]+)"', (GAME / "project.godot").read_text("utf-8"), re.M)[1]
STEM = "Nightfalcon-v" + VERSION
PLATFORMS = {
    "windows": ("Windows Desktop", "Nightfalcon.exe", "Windows-x86_64.zip"),
    "linux": ("Linux", "Nightfalcon.x86_64", "Linux-x86_64.zip"),
    "macos": ("macOS", "Nightfalcon.zip", "macOS-universal.zip"),
    "android": ("Android", "Nightfalcon-unsigned.apk", "Android-arm64-preview.apk"),
}
HIDE = getattr(subprocess, "CREATE_NO_WINDOW", 0)


def check(condition, message):
    if not condition:
        raise RuntimeError(message)


def sha(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def run(argv, log):
    with log.open("wb") as stream:
        ret = subprocess.run(argv, cwd=ROOT, stdout=stream, stderr=subprocess.STDOUT, creationflags=HIDE)
    text = log.read_text("utf-8", errors="replace")
    errors = [line for line in text.splitlines() if "ERROR:" in line or "SCRIPT ERROR" in line]
    if ret.returncode or errors:
        raise RuntimeError(f"See {log}\n" + ("\n".join(errors[:6]) or text[-1100:]))
    for line in text.splitlines():
        if "warning:" in line.lower() or line.startswith("warn:"):
            print(line, flush=True)
    return text


def import_game(cmd, work):
    # On a fresh clone Godot can resolve the project theme before its first
    # font import. Retry only that bootstrap case, keeping both diagnostics.
    imported = GAME / ".godot/imported"
    font = "NotoSansSC-Falcon.ttf"
    pattern = font + "-*.fontdata"
    cold = not any(imported.glob(pattern))
    log = work / "import.log"
    args = [*cmd, "--import", "--", "--career-sim"]
    try:
        run(args, log)
    except RuntimeError:
        errors = [line for line in log.read_text("utf-8", errors="replace").splitlines()
                  if "ERROR:" in line or "SCRIPT ERROR" in line]
        if (not cold or not errors or any(font not in line for line in errors)
                or not any(path.stat().st_size for path in imported.glob(pattern))):
            raise
        log.replace(work / "font-bootstrap.log")
        print("Project font imported. Verifying a second startup.", flush=True)
        run(args, log)


def documents(with_updater=False):
    release = (PRESS / "RELEASE.md").read_text("utf-8").replace("](../career/", "](")
    guide = (CAREER / "试玩说明.txt").read_bytes()
    check("v" + VERSION in release and VERSION.encode() in guide, "Update the release notes and guide first")
    for field in ("email", "artist", "phone"):
        check(META[field] in release, f"Outdated developer {field}")
    credits = (CAREER / "夜隼素材来源.md").read_text("utf-8").replace(
        "](../../tools/", f"]({META['homepage']}/blob/v{VERSION}/tools/")
    docs = {
        "RELEASE.md": release.encode(), "试玩说明.txt": guide, "夜隼素材来源.md": credits.encode(),
        "手柄指南.md": (ROOT / "tools/flight/GAMEPAD.md").read_bytes(),
        "装配与远航.md": (CAREER / "装配与远航.md").read_bytes(),
        "GODOT_LICENSES.txt": (CAREER / "GODOT_LICENSES.txt").read_bytes(),
        "audio.json": (CAREER / "audio.json").read_bytes(),
        **{p: (PRESS / p).read_bytes() for p in ["OFL-NotoSansSC.txt", "launch.png", "developer.png"]},
    }
    if with_updater:
        go_root = subprocess.check_output([os.environ.get("GOEXE", "go"), "env", "GOROOT"],
                                          text=True, creationflags=HIDE).strip()
        docs["Go-LICENSE.txt"] = (Path(go_root) / "LICENSE").read_bytes()
    return docs


def verify_archive(file):
    with zipfile.ZipFile(file) as bundle:
        check(len(set(bundle.namelist())) == len(bundle.namelist()), f"Duplicate files in {file}")
        check(not any(n.lower().endswith((".keystore", ".jks", ".log", ".pfx", ".pending"))
                      for n in bundle.namelist()), "Private files in archive")
        check(bundle.testzip() is None, f"CRC failed for {file}")


def zip_doc(bundle, prefix, docs):
    for name, data in docs.items():
        bundle.writestr(prefix + name, data, compress_type=zipfile.ZIP_DEFLATED)


def desktop(platform, exe, dest, docs):
    pck = exe.with_suffix(".pck")
    check(pck.stat().st_size > 0, "Missing resource pack")
    with exe.open("rb") as source:
        head = source.read(64)
        if platform == "linux":
            check(head.startswith(b"\x7fELF\x02\x01") and head[18:20] == b">\0", "Expected Linux x86-64")
        else:
            source.seek(struct.unpack_from("<I", head, 60)[0])
            check(head[:2] == b"MZ" and source.read(6) == b"PE\0\0d\x86", "Expected Windows x86-64")
    target = platform + "-x86_64"
    helper = channel.compile_helper(target, exe.parent / channel.HELPER[target])
    with zipfile.ZipFile(dest, "w", zipfile.ZIP_DEFLATED, compresslevel=3) as bundle:
        for file in [exe, pck, helper]:
            info = zipfile.ZipInfo.from_file(file, "Nightfalcon/" + file.name)
            info.create_system = 3
            info.external_attr = (stat.S_IFREG | (0o755 if file != pck else 0o644)) << 16
            info.compress_type = zipfile.ZIP_DEFLATED
            with file.open("rb") as src, bundle.open(info, "w") as dst:
                shutil.copyfileobj(src, dst, 1024 * 1024)
        zip_doc(bundle, "Nightfalcon/", docs)
    with zipfile.ZipFile(dest) as bundle:
        check(bundle.getinfo("Nightfalcon/" + exe.name).external_attr >> 16 & 0o111, "Executable bit lost")


def windows_setup(iscc, source, output, docs):
    """Only package the checked game files and updater and the published notices."""
    name = STEM + "-Windows-x86_64-Setup"
    dest = output / (name + ".exe")
    with tempfile.TemporaryDirectory(dir=output) as temp:
        staging = Path(temp)
        notices = staging / "docs"
        notices.mkdir()
        for file, data in docs.items():
            (notices / file).write_bytes(data)
        run([iscc, f"/DSourceDir={source}", f"/DDocDir={notices}",
             f"/DReleaseVersion={VERSION}", f"/DTargetDir={staging}", f"/DSetupName={name}",
             ROOT / "tools/release/windows.iss"], source / "setup.log")
        (staging / dest.name).replace(dest)
    print("Ready", dest.name, dest.stat().st_size, flush=True)
    return dest


def macos(src, dest, docs):
    # Keep the signed .app byte-for-byte intact. Documentation belongs beside it.
    shutil.copyfile(src, dest)
    with zipfile.ZipFile(dest, "a") as bundle:
        base = META["title"] + ".app/Contents/"
        plist = plistlib.loads(bundle.read(base + "Info.plist"))
        check(plist["CFBundleIdentifier"] == META["id"] and plist["CFBundleName"] == META["title"],
              "Incorrect macOS app name or bundle identifier")
        check(plist["CFBundleShortVersionString"] == VERSION.split("-")[0]
              and plist["CFBundleVersion"] == str(META["build"]), "Incorrect macOS version")
        binary = plist["CFBundleExecutable"]
        entry = bundle.getinfo(base + "MacOS/" + binary)
        check(entry.external_attr >> 16 & 0o111, "macOS executable bit missing")
        with bundle.open(entry) as f:
            header = f.read(48)
        check(struct.unpack_from(">II", header) == (0xCAFEBABE, 2)
              and {struct.unpack_from(">I", header, off)[0] for off in [8, 28]} == {0x01000007, 0x0100000C},
              "Expected arm64 and x86_64 Mach-O")
        for path in ["Resources/icon.icns", "Resources/" + binary + ".pck", "_CodeSignature/CodeResources"]:
            check(bundle.getinfo(base + path).file_size > 0, "Missing " + path)
        zip_doc(bundle, "", docs)


def installer_dex(work, sdk_build):
    """An additional standard DEX, called through Godot 4.7 JavaClassWrapper."""
    platform = sdk_build.parents[1] / "platforms/android-36/android.jar"
    jdk = Path(os.environ["JAVA_HOME"]) / "bin"
    source = ROOT / "tools/release/android/FalconInstaller.java"
    with tempfile.TemporaryDirectory(dir=work) as tmp:
        classes = Path(tmp)
        run([jdk / "javac", "-encoding", "UTF-8", "--release", "8", "-cp", platform, "-d",
             classes, source], work / "javac.log")
        run([jdk / "java", "-cp", sdk_build / "lib/d8.jar", "com.android.tools.r8.D8", "--release",
             "--lib", platform, "--min-api", "24", "--output", classes,
             *sorted(classes.rglob("*.class"))], work / "d8.log")
        dex = (classes / "classes.dex").read_bytes()
        check(b"Lio/github/jhj1848/falcon/FalconInstaller;" in dex and b"PackageInstaller" in dex,
              "Missing Android update bridge")
        return dex


def assemble_android(src, docs, sdk_build):
    """Prepare and validate an unsigned APK without opening signing keys."""
    from mobile_pack import check_apk
    check_apk(src)
    work = src.parent
    unsigned = work / "assembled.apk"
    aligned = work / "aligned.apk"
    shutil.copyfile(src, unsigned)
    with zipfile.ZipFile(unsigned, "a") as apk:
        data = json.loads(apk.read("assets/brand/release.json"))
        check(data == META, "Expected developer card in APK")
        check("classes2.dex" not in apk.namelist(), "Review template DEX layout")
        apk.writestr("classes2.dex", installer_dex(work, sdk_build), compress_type=zipfile.ZIP_STORED)
        root = "res/mipmap-anydpi-v26/"
        if root + "themed_icon.xml" not in apk.namelist() and root + "icon.xml" in apk.namelist():
            # Godot 4.7 uses the themed XML for icon.xml but leaves the former
            # path in resources.arsc. Retain both paths for Android launchers.
            apk.writestr(root + "themed_icon.xml", apk.read(root + "icon.xml"))
        zip_doc(apk, "assets/notices/", docs)
    align = sdk_build / ("zipalign.exe" if os.name == "nt" else "zipalign")
    run([align, "-f", "-P", "16", "4", unsigned, aligned], work / "align.log")
    run([align, "-c", "-P", "16", "4", aligned], work / "verify-unsigned-alignment.log")
    return aligned


def android(src, dest, docs, sdk_build, preview_key):
    # The preview identifier and key must be independent of any future store release.
    check(preview_key and preview_key.is_file(), "Supply --preview-key (Android debug.keystore)")
    check(preview_key.resolve().is_relative_to(ROOT) is False, "Keep signing keys outside the project")
    java = Path(os.environ["JAVA_HOME"]) / "bin" / ("java.exe" if os.name == "nt" else "java")
    sign = [java, "-jar", sdk_build / "lib" / "apksigner.jar"]
    work = src.parent
    aligned = assemble_android(src, docs, sdk_build)
    align = sdk_build / ("zipalign.exe" if os.name == "nt" else "zipalign")
    aapt = sdk_build / ("aapt2.exe" if os.name == "nt" else "aapt2")
    run([*sign, "sign", "--ks", preview_key, "--ks-key-alias", "androiddebugkey",
         "--ks-pass", "pass:android", "--key-pass", "pass:android", "--v4-signing-enabled", "false",
         "--out", dest, aligned], work / "sign.log")
    run([align, "-c", "-P", "16", "4", dest], work / "verify-alignment.log")
    result = run([*sign, "verify", "--verbose", "--print-certs", dest], work / "signature.log")
    check("Verified using v2 scheme (APK Signature Scheme v2): true" in result, "No APK v2 signature")
    manifest = run([aapt, "dump", "badging", dest], work / "manifest.log")
    required = ["name='" + META["id"] + ".preview'", "versionCode='" + str(META["build"]) + "'",
                "versionName='" + VERSION + "'", "application-label:'" + META["title"] + "'",
                "native-code: 'arm64-v8a'"]
    check(all(item in manifest for item in required), "Unexpected APK manifest")
    permissions = set(re.findall(r"uses-permission(?:-sdk-\d+)?: name='([^']+)'", manifest))
    check(permissions == {"android.permission.INTERNET", "android.permission.REQUEST_INSTALL_PACKAGES"},
          "Review requested Android permissions: " + str(permissions))
    with zipfile.ZipFile(dest) as apk:
        abis = {name.split("/")[1] for name in apk.namelist() if name.startswith("lib/")}
        check(abis == {"arm64-v8a"}, f"Unexpected ABIs: {abis}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.getenv("GODOT", "godot"))
    parser.add_argument("--out", type=Path, default=ROOT / "artifacts")
    parser.add_argument("--work", type=Path, default=ROOT / "work" / "rc")
    parser.add_argument("--platform", nargs="+", choices=PLATFORMS, default=list(PLATFORMS))
    parser.add_argument("--sdk-build", type=Path)
    parser.add_argument("--preview-key", type=Path)
    parser.add_argument("--iscc", type=Path, help="Inno Setup 7 ISCC.exe for a per-user Windows installer")
    opts = parser.parse_args()
    work = opts.work.resolve()
    out = opts.out.resolve() / ("v" + VERSION)
    check(not work.is_relative_to(GAME) and not out.is_relative_to(GAME), "Build outside res://")
    if opts.iscc:
        check("windows" in opts.platform and opts.iscc.is_file(), "Select windows and provide ISCC.exe")
    if "android" in opts.platform:
        if not opts.sdk_build:
            opts.sdk_build = Path(os.environ["ANDROID_HOME"]) / "build-tools" / "36.1.0"
        check(opts.preview_key and opts.preview_key.is_file(), "Set --preview-key or select desktop platforms")
        check(not opts.preview_key.resolve().is_relative_to(out), "Move test key outside release folder")
    for directory in [work, out]:
        directory.mkdir(exist_ok=True, parents=True)
    docs = documents(with_updater=bool({"linux", "windows"}.intersection(opts.platform)))
    cmd = [opts.godot, "--headless", "--audio-driver", "Dummy", "--path", GAME]
    version = run([opts.godot, "--version"], work / "version.log").strip()
    check(version.startswith("4.7.2.stable"), f"Expected Godot 4.7.2 stable, got {version}")
    print(STEM, "import", flush=True)
    import_game(cmd, work)
    products = []
    for platform in dict.fromkeys(opts.platform):
        preset, file, suffix = PLATFORMS[platform]
        print("Export", preset, flush=True)
        directory = work / platform
        directory.mkdir(exist_ok=True)
        executable = directory / file
        dest = out / (STEM + "-" + suffix)
        draft = dest.with_suffix(".partial" + dest.suffix)
        run([*cmd, "--export-release", preset, executable, "--", "--career-sim"], directory / "export.log")
        print("Package", platform, flush=True)
        if platform == "android":
            android(executable, draft, docs, opts.sdk_build, opts.preview_key)
        elif platform == "macos":
            macos(executable, draft, docs)
        else:
            desktop(platform, executable, draft, docs)
        verify_archive(draft)
        draft.replace(dest)
        products.append(dest)
        print("Ready", dest.name, dest.stat().st_size, flush=True)
        if platform == "windows" and opts.iscc:
            products.append(windows_setup(opts.iscc.resolve(), directory, out, docs))
    art = out / (STEM + "-Artwork.zip")
    with zipfile.ZipFile(art, "w", zipfile.ZIP_DEFLATED) as z:
        for path in sorted(BRAND.iterdir()):
            if path.suffix in {".svg", ".png", ".icns", ".ico", ".jpg", ".json"}:
                z.write(path, "brand/" + path.name)
        for path in sorted(PRESS.glob("*.png")):
            z.write(path, path.name)
        zip_doc(z, "", {k: v for k, v in docs.items() if not k.endswith(".png")})
    verify_archive(art)
    products.append(art)
    for name, data in docs.items():
        (out / name).write_bytes(data)
        products.append(out / name)
    products.extend(out / (STEM + "-" + suffix) for key, (_, _, suffix) in PLATFORMS.items()
                    if key not in opts.platform and (out / (STEM + "-" + suffix)).is_file())
    (out / "SHA256SUMS.txt").write_text("".join(sha(path) + "  " + path.name + "\n"
                                            for path in sorted(products)), encoding="utf-8", newline="\n")
    print("Done", out, flush=True)


if __name__ == "__main__":
    main()
