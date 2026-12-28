"""Publish signed stable-channel metadata and resource-aware patches.

The local signing key is protected by Windows DPAPI for the current user.
Neither the key nor a GitHub credential belongs in the build or in Git.
"""
from __future__ import annotations

import argparse
import base64
import hashlib
import json
import mmap
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[2]
KEY = ROOT / "game/updates/release_key.gd"
NOTES = ROOT / "game/updates/history.json"
APP = "io.github.jhj1848.falcon"
FEED = "nightfalcon-stable.json"
PLATFORMS = {"windows-x86_64": "Windows-x86_64.zip", "linux-x86_64": "Linux-x86_64.zip",
             "android-arm64": "Android-arm64-preview.apk", "macos-universal": "macOS-universal.zip"}
EXE = {"windows-x86_64": "Nightfalcon.exe", "linux-x86_64": "Nightfalcon.x86_64"}
HELPER = {"windows-x86_64": "Nightfalcon.Update.exe", "linux-x86_64": "Nightfalcon.Update"}
MAGIC = b"NFDELTA1"
PCK = "Nightfalcon.pck"


def require(ok, message):
    if not ok:
        raise ValueError(message)


def identity():
    meta = json.loads((ROOT / "game/brand/release.json").read_text("utf8"))
    version = re.search(r'^config/version="([^"]+)"', (ROOT / "game/project.godot").read_text("utf8"), re.M)[1]
    require(meta["id"] == APP and re.fullmatch(r"(0|[1-9]\d*)(\.(0|[1-9]\d*)){2}", version),
            "Stable builds require a canonical x.y.z version")
    return version, meta["build"]


def public_key():
    return re.search(r"-----BEGIN PUBLIC KEY-----.*?-----END PUBLIC KEY-----", KEY.read_text("ascii"), re.S)[0] + "\n"


def init_key(path):
    import win32crypt
    from cryptography.hazmat.primitives import serialization as enc
    from cryptography.hazmat.primitives.asymmetric import rsa

    require(not path.exists() and not KEY.exists(), "An existing signing identity must be retained")
    require(not path.resolve().is_relative_to(ROOT), "Store the signing key outside the repository")
    path.parent.mkdir(parents=True, exist_ok=True)
    key = rsa.generate_private_key(public_exponent=65537, key_size=3072)
    encrypted = win32crypt.CryptProtectData(
        key.private_bytes(enc.Encoding.DER, enc.PrivateFormat.PKCS8, enc.NoEncryption()), "Nightfalcon release", None, None, None, 1)
    with path.open("xb") as out:
        out.write(encrypted)
    public = key.public_key().public_bytes(enc.Encoding.PEM, enc.PublicFormat.SubjectPublicKeyInfo).decode()
    KEY.parent.mkdir(parents=True, exist_ok=True)
    KEY.write_text('extends RefCounted\nconst PEM = """' + public + '"""\n', "ascii", newline="\n")
    print("Public key SHA256", hashlib.sha256(public.encode()).hexdigest())


def sign(payload, path):
    import win32crypt
    from cryptography.hazmat.primitives import hashes, serialization as enc
    from cryptography.hazmat.primitives.asymmetric import padding

    require(not path.resolve().is_relative_to(ROOT), "Do not put the key in the repository")
    key = enc.load_der_private_key(win32crypt.CryptUnprotectData(path.read_bytes(), None, None, None, 1)[1], None)
    public = enc.load_pem_public_key(public_key().encode("ascii"))
    require(public.public_numbers() == key.public_key().public_numbers(), "Signing key mismatch")
    raw = json.dumps(payload, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()
    sig = key.sign(raw, padding.PKCS1v15(), hashes.SHA256())
    public.verify(sig, raw, padding.PKCS1v15(), hashes.SHA256())
    return json.dumps({"payload": base64.b64encode(raw).decode(), "signature": base64.b64encode(sig).decode()},
                      separators=(",", ":")).encode() + b"\n"


def compile_helper(target, dest):
    version, build = identity()
    go = os.environ.get("GOEXE", "go")
    pem = base64.b64encode(public_key().encode()).decode()
    flags = f"-s -w -X main.publicPEM={pem} -X main.installedBuild={build} -X main.installedVersion={version}"
    if target.startswith("windows"):
        flags += " -H=windowsgui"
    env = dict(os.environ, GOOS=target.split("-")[0], GOARCH="amd64", CGO_ENABLED="0",
               GO111MODULE="off", GOPROXY="off", GOTOOLCHAIN="local")
    subprocess.run([go, "build", "-trimpath", "-buildvcs=false", "-ldflags", flags,
                    "-o", str(dest.resolve()), "."], cwd=ROOT / "tools/release/updater", env=env,
                   creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0), check=True)
    return dest


def digest(file):
    with file.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def info(file):
    return {"size": file.stat().st_size, "sha256": digest(file)}


def asset(file):
    return dict(info(file), name=file.name)


def spans(data, pck):
    """Return reusable byte ranges, never rely on the pack's own checksums."""
    if pck and data[:8] == b"GDPC\x04\0\0\0":
        base, directory = struct.unpack_from("<QQ", data, 24)
        count, = struct.unpack_from("<I", data, directory)
        require(0 < count < 500000 and base < directory, "Invalid pack index")
        cursor = directory + 4
        ranges = []
        for _ in range(count):
            n, = struct.unpack_from("<I", data, cursor)
            cursor += 4 + n
            offset, size = struct.unpack_from("<QQ", data, cursor)
            cursor += 36
            require(base + offset + size <= directory, "PCK entry out of bounds")
            if size >= 128:
                ranges.append((base + offset, size))
        yield from sorted(ranges)
    else:
        for start in range(0, len(data), 65536):
            yield start, min(65536, len(data) - start)


def encode(old, new, dst, pck):
    with old.open("rb") as a, new.open("rb") as b, mmap.mmap(a.fileno(), 0, access=mmap.ACCESS_READ) as left, \
            mmap.mmap(b.fileno(), 0, access=mmap.ACCESS_READ) as right:
        dst.write(MAGIC)
        lookup = {(length, hashlib.sha256(left[pos:pos + length]).digest()): pos
                  for pos, length in spans(left, pck)}
        at = 0
        for pos, length in spans(right, pck):
            ref = lookup.get((length, hashlib.sha256(right[pos:pos + length]).digest()))
            if ref is None or pos < at:
                continue
            if pos > at:
                dst.write(struct.pack("<BI", 0, pos - at))
                dst.write(right[at:pos])
            dst.write(struct.pack("<BIQ", 1, length, ref))
            at = pos + length
        if at < len(right):
            dst.write(struct.pack("<BI", 0, len(right) - at))
            dst.write(right[at:])


def unpack(source, folder):
    folder.mkdir()
    with zipfile.ZipFile(source) as bundle:
        for entry in bundle.infolist():
            if entry.is_dir():
                continue
            stem = Path(entry.filename).name
            require(entry.filename == "Nightfalcon/" + stem and stem not in (".", ".."), "Archive path")
            with (folder / stem).open("xb") as target, bundle.open(entry) as src:
                shutil.copyfileobj(src, target, 1024 * 1024)


def desktop(platform, out, name, base, old_build, target):
    with tempfile.TemporaryDirectory(dir=out) as stage:
        new, old = Path(stage) / "new", Path(stage) / "old"
        unpack(out / name, new)
        target["files"] = {p.name: info(p) for p in sorted(new.iterdir())}
        require(all(key in target["files"] for key in (PCK, EXE[platform], HELPER[platform])), "Incomplete client")
        if base is None:
            return
        previous = next(base.glob("Nightfalcon-v*-" + PLATFORMS[platform]))
        verify_sums(base, previous)
        unpack(previous, old)
        names = [PCK, EXE[platform]]
        delta = out / name.replace(".zip", f"-from-{old_build}.delta.zip")
        with zipfile.ZipFile(delta, "w", zipfile.ZIP_DEFLATED, compresslevel=5) as archive:
            for file in sorted(new.iterdir()):
                if file.name in names:
                    with archive.open("Nightfalcon/" + file.name + ".delta", "w") as dst:
                        encode(old / file.name, file, dst, file.name == PCK)
                else:
                    archive.write(file, "Nightfalcon/" + file.name)
        require(delta.stat().st_size < (out / name).stat().st_size, "Ineffective delta; ship full only")
        target["delta"] = dict(asset(delta), source=old_build, base={key: info(old / key) for key in names})


def verify_sums(root, item):
    lines = (root / "SHA256SUMS.txt").read_text("utf-8-sig").splitlines()
    require(digest(item) + "  " + item.name in lines, "Checksum mismatch " + item.name)


def seal(out, key, base=None, old_build=0):
    version, build = identity()
    require(not key.resolve().is_relative_to(out.resolve()), "Key in output directory")
    require(base is None or 0 < old_build < build, "Previous build must be older")
    details = json.loads(NOTES.read_text("utf8"))
    require(details["history"][0]["version"] == version and details["history"][0]["build"] == build,
            "Update the release history")
    require(details["policy"] in ("optional", "important", "required") and 0 < details["minimum"] <= build,
            "Check update policy")
    require(details["policy"] != "required" or details["affected"], "Which features are blocked?")
    packages = {}
    for platform, suffix in PLATFORMS.items():
        name = f"Nightfalcon-v{version}-{suffix}"
        verify_sums(out, out / name)
        target = {"full": asset(out / name)}
        packages[platform] = target
        if platform in EXE:
            desktop(platform, out, name, base, old_build, target)
            if platform.startswith("windows"):
                setup = out / name.replace(".zip", "-Setup.exe")
                verify_sums(out, setup)
                target["installer"] = asset(setup)
        print(platform, target["full"]["size"], target.get("delta", {}).get("size", "-"))
    payload = dict(details, schema=1, app=APP, channel="stable", build=build, version=version, packages=packages)
    (out / FEED).write_bytes(sign(payload, key))
    public = [item for item in out.iterdir() if item.name.startswith(f"Nightfalcon-v{version}-")
              and item.suffix in (".zip", ".exe", ".apk")]
    public.append(out / FEED)
    (out / "SHA256SUMS.txt").write_text("".join(digest(i) + "  " + i.name + "\n" for i in sorted(public)),
                                        "utf8", newline="\n")
    print("Signed", version, build, len(public), "artifacts including feed")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("init-key", "seal"))
    parser.add_argument("--key", required=True, type=Path)
    parser.add_argument("--out", type=Path)
    parser.add_argument("--base", type=Path)
    parser.add_argument("--old-build", type=int, default=0)
    args = parser.parse_args()
    if args.action == "init-key":
        init_key(args.key)
    else:
        seal(args.out, args.key, args.base, args.old_build)
