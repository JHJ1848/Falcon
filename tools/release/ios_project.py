"""Create a local, unsigned Xcode project. No account, signing or upload.

python tools/release/ios_project.py --godot path/to/godot --out builds/ios-device
Add --simulator for a separate Compatibility renderer project.
"""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import struct
import subprocess
import tempfile
from xml.etree import ElementTree

from mobile_pack import check_pack, require

GAME = Path(__file__).resolve().parents[2] / 'game'
NAME = 'Nightfalcon'
# Godot checks for a nonempty team even when only generating project files.
# This token is local to the temporary copy. Never use it for an Xcode build.
TOKEN = 'UNSIGNED00'


def command(args, log):
    with log.open('wb') as stream:
        code = subprocess.run(args, stdout=stream, stderr=subprocess.STDOUT,
                              creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0)).returncode
    lines = log.read_text('utf-8', errors='replace').splitlines()
    for line in lines:
        if 'WARNING:' in line or 'ERROR:' in line:
            print(line)
    require(code == 0 and not any('ERROR:' in ln for ln in lines), f'Godot failed. See {log}')


def localize_names(out, text):
    # The Godot template supplies an English variant, even without a PO file.
    meta = json.loads((GAME/'brand/release.json').read_text('utf-8'))
    for loc, label in [('en', NAME), ('zh-Hans', meta['title'])]:
        folder = out/NAME/(loc+'.lproj')
        folder.mkdir(exist_ok=True)
        (folder/'InfoPlist.strings').write_text(
            '"CFBundleDisplayName" = '+json.dumps(label, ensure_ascii=False)+';\n', 'utf-8')
    match = re.search(r'^\s*([A-F0-9]{24}) /\* en \*/ = [^\n]*path = en\.lproj/InfoPlist.strings;.*$',
                      text, re.M)
    require(match, 'Unexpected localization group')
    new_id = 'F414A601C6F044B296BD1A03'
    ref = match[1]+' /* en */,'
    require(new_id not in text and text.count(ref) == 1, 'Unexpected localization variant')
    zh_file = match[0].replace(match[1], new_id).replace('/* en */','/* zh-Hans */')
    zh_file = zh_file.replace('name = en;', 'name = "zh-Hans";').replace(
        'path = en.lproj/InfoPlist.strings;', 'path = "zh-Hans.lproj/InfoPlist.strings";')
    text = text.replace(match[0], match[0]+'\n'+zh_file)
    text = text.replace(ref, ref+'\n\t\t\t\t'+new_id+' /* zh-Hans */,')
    return re.sub(r'(knownRegions = \(\s+en,)', r'\1\n\t\t\t\t"zh-Hans",', text)


def pack_notices(src):
    ref = GAME.parent/'reference'
    docs = [ref/'career'/p for p in ['GODOT_LICENSES.txt', '夜隼素材来源.md', 'audio.json']]
    docs.append(ref/'release/OFL-NotoSansSC.txt')
    (src/'brand/notices.json').write_text(json.dumps(
        {p.name: p.read_text('utf-8') for p in docs}, ensure_ascii=False), 'utf-8')


def prepare_project(out):
    """Normalize only files in the newly created export, never the checkout."""
    project = out / f'{NAME}.xcodeproj/project.pbxproj'
    text = project.read_text('utf-8').replace(TOKEN, '""')
    require(not re.search(r'=\s*;', text), 'Empty Xcode build setting')
    text = localize_names(out, text)
    project.write_text(text, 'utf-8', newline='\n')
    options = out / NAME / 'export_options.plist'
    config = plistlib.loads(options.read_bytes())
    config.pop('teamID', None)
    config.pop('provisioningProfiles', None)
    options.write_bytes(plistlib.dumps(config))
    # The upstream template also lists desktop, TV and visionOS Vulkan
    # slices. Keep only the iOS archives physically present in this export.
    vk = out / 'MoltenVK.xcframework/Info.plist'
    if vk.exists():
        data = plistlib.loads(vk.read_bytes())
        data['AvailableLibraries'] = [lib for lib in data['AvailableLibraries']
                                      if lib['SupportedPlatform'] == 'ios']
        vk.write_bytes(plistlib.dumps(data))
    info = out / NAME / f'{NAME}-Info.plist'
    data = plistlib.loads(info.read_bytes())
    for key in ['NSCameraUsageDescription', 'NSMicrophoneUsageDescription', 'NSPhotoLibraryUsageDescription']:
        if not data.get(key):
            data.pop(key, None)
    data['CFBundleLocalizations'] = ['en','zh-Hans']
    info.write_bytes(plistlib.dumps(data))


def validate(out, simulator):
    meta = json.loads((GAME/'brand/release.json').read_text('utf-8'))
    pbx = (out/f'{NAME}.xcodeproj/project.pbxproj').read_text('utf-8')
    version = re.search(r'^config/version="([^"-]+)', (GAME/'project.godot').read_text('utf8'), re.M)[1]
    for setting in ['PRODUCT_BUNDLE_IDENTIFIER = '+meta['id'], 'TARGETED_DEVICE_FAMILY = "1,2"',
                    'MARKETING_VERSION = '+version, 'CURRENT_PROJECT_VERSION = '+str(meta['build']),
                    'IPHONEOS_DEPLOYMENT_TARGET = 15.0', 'DEVELOPMENT_TEAM = ""']:
        require(setting+';' in pbx, 'Missing Xcode setting '+setting)
    for item in out.rglob('*'):
        if not item.is_file() or item.stat().st_size > 2**20:
            continue
        require(TOKEN.encode() not in item.read_bytes(), f'Unresolved token in {item.name}')
        if item.suffix in {'.xcscheme', '.storyboard'}:
            ElementTree.parse(item)
    base = out/NAME
    data = plistlib.loads((base/f'{NAME}-Info.plist').read_bytes())
    for suffix in ['', '~ipad']:
        orientations = data['UISupportedInterfaceOrientations'+suffix]
        require(set(orientations) == {'UIInterfaceOrientationLandscapeLeft',
                                      'UIInterfaceOrientationLandscapeRight'}, 'Incorrect orientations')
    require(set(data['CFBundleLocalizations']) == {'en', 'zh-Hans'}, 'Missing app locales')
    for loc in data['CFBundleLocalizations']:
        require(f'{loc}.lproj/InfoPlist.strings' in pbx and 'CFBundleDisplayName' in
                (base/(loc+'.lproj')/'InfoPlist.strings').read_text('utf-8'), f'Missing {loc} name')
    require(re.search(r'knownRegions = \([^)]*zh-Hans', pbx), 'Missing Xcode language')
    a12 = 'iphone-ipad-minimum-performance-a12' in data.get('UIRequiredDeviceCapabilities', [])
    require(a12 != simulator, 'Check Metal device / Compatibility simulator capability')
    require(data['CADisableMinimumFrameDurationOnPhone'], 'Missing high refresh opt-in')
    require(not any(key.startswith('NS') and key.endswith('UsageDescription') for key in data),
            'Unexpected runtime permission')
    privacy = plistlib.loads((out/'PrivacyInfo.xcprivacy').read_bytes())
    require(not privacy['NSPrivacyTracking'], 'Tracking enabled')
    require(not plistlib.loads((base/f'{NAME}.entitlements').read_bytes()), 'Review entitlements')
    icons = base/'Images.xcassets/AppIcon.appiconset'
    catalog = json.loads((icons/'Contents.json').read_text('utf-8'))
    for entry in catalog['images']:
        file = icons/entry['filename']
        header = file.read_bytes()[:26]
        size = int(float(entry['size'].split('x')[0])*int(entry.get('scale','1x')[0]))
        require(struct.unpack('>II',header[16:24]) == (size,size), 'Wrong icon size')
        if size==1024:
            require(header[25]==2, 'Store icon must use RGB')
    splash = base/'Images.xcassets/SplashImage.imageset'
    images = json.loads((splash/'Contents.json').read_text('utf-8'))['images']
    for scale in ['2x', '3x']:
        image = next(entry for entry in images if entry.get('scale') == scale)
        require((splash/image['filename']).read_bytes().startswith(b'\x89PNG\r\n\x1a\n'),
                'Missing launch image '+scale)
    for name in [NAME, 'MoltenVK']:
        folder = out/(name+'.xcframework')
        if name=='MoltenVK' and not folder.exists():
            continue
        targets = set()
        for lib in plistlib.loads((folder/'Info.plist').read_bytes())['AvailableLibraries']:
            if lib['SupportedPlatform']!='ios':
                continue
            binary = folder / lib['LibraryIdentifier'] / lib['LibraryPath']
            require(binary.is_file() and 'arm64' in lib['SupportedArchitectures'], f'Invalid {binary.name}')
            targets.add(lib.get('SupportedPlatformVariant','device'))
        require({'device', 'simulator'} <= targets, f'Missing {name} iOS architecture')
    check_pack(out / f'{NAME}.pck', simulator)
    print(f'Checked unsigned project, {len(catalog["images"])} icons, iPhone/iPad, privacy, frameworks and pack')


def export(godot, out, simulator):
    require(not out.exists(), 'Use a new directory. Previous exports are never deleted.')
    require(not out.is_relative_to(GAME), 'Choose a directory outside game/')
    version = subprocess.check_output([godot, '--version'], text=True).strip()
    require(version.startswith('4.7.2.stable'), 'Use Godot 4.7.2 stable with matching export templates')
    out.mkdir(parents=True)
    with tempfile.TemporaryDirectory(prefix='falcon-ios-', dir=out.parent) as temp:
        src = Path(temp)/'game'
        shutil.copytree(GAME, src, ignore=shutil.ignore_patterns('.godot','.git','export_credentials.cfg',
                                                              '*.p12','*.mobileprovision','*.keystore'))
        pack_notices(src)
        presets = src/'export_presets.cfg'
        cfg = presets.read_text('utf8')
        require('application/export_project_only=true' in cfg, 'Expected project-only iOS preset')
        require(cfg.count('application/app_store_team_id=""')==1, 'Expected an unsigned preset')
        cfg = cfg.replace('application/app_store_team_id=""',f'application/app_store_team_id="{TOKEN}"')
        presets.write_text(cfg,'utf8')
        project = src/'project.godot'
        if simulator:
            cfg = project.read_text('utf8').replace('renderer/rendering_method.mobile="mobile"',
                'renderer/rendering_method.mobile="gl_compatibility"\nrenderer/rendering_method.ios="gl_compatibility"')
            require('rendering_method.ios="gl_compatibility"' in cfg, 'Missing simulator override')
            project.write_text(cfg, 'utf8')
            # Compatibility uses ETC2. A Windows headless import would otherwise
            # pick the desktop renderer and leave an ASTC-only mobile remap.
            for path in src.rglob('*.import'):
                options = path.read_text('utf8')
                if 'compress/high_quality=true' in options:
                    path.write_text(options.replace('compress/high_quality=true',
                                                    'compress/high_quality=false'), 'utf8')
        cmd = [godot, '--headless', '--audio-driver', 'Dummy', '--path', str(src)]
        # On a clean checkout 4.7 loads theme/custom_font before importing its
        # .fontdata. Defer the override only during the first staging scan.
        settings = project.read_text('utf8')
        project.write_text(re.sub(r'^theme/custom_font=.*$', '', settings, flags=re.M), 'utf8')
        command([*cmd,'--import'],out/'import.log')
        project.write_text(settings, 'utf8')
        command([*cmd,'--export-release','iOS',str(out/f'{NAME}.ipa')],out/'export.log')
    prepare_project(out)
    validate(out, simulator)
    print('Simulator / Compatibility' if simulator else 'Device / Metal', out/f'{NAME}.xcodeproj')


if __name__=='__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot',default=os.environ.get('GODOT','godot'))
    parser.add_argument('--out',type=Path,required=True)
    parser.add_argument('--simulator',action='store_true')
    parser.add_argument('--check-only',action='store_true')
    args = parser.parse_args()
    if args.check_only:
        validate(args.out.resolve(), args.simulator)
    else:
        export(args.godot,args.out.resolve(),args.simulator)
