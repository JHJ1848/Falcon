"""Validate the actual imported mobile payload, including Godot remaps."""
from __future__ import annotations

import json
import mmap
from pathlib import Path
import re
import struct
from zipfile import ZipFile

GAME = Path(__file__).resolve().parents[2] / 'game'


def require(ok, message):
    if not ok:
        raise RuntimeError(message)


def verify(files, read, simulator=False):
    def payload(name):
        require(files.get(name, 0) > 0, f'Missing or empty mobile resource {name}')
        return read(name)

    def remap(name, attr='path'):
        result = re.search(rb'^' + re.escape(attr.encode()) + rb'="res://([^"]+)"',
                           payload(name), re.MULTILINE)
        require(result, f'Missing {attr} in {name}')
        return result[1].decode()

    settings = payload('project.binary')
    require(settings.startswith(b'ECFG'), 'Invalid project settings')
    require((b'gl_compatibility' in settings) == simulator, 'Unexpected renderer configuration')
    for path in ['i18n/en.json', 'i18n/radio.json', 'brand/release.json']:
        require(json.loads(payload(path)) == json.loads((GAME/path).read_bytes()),
                'Outdated '+path)
    for path in ['menu/touch_editor', 'systems/input_source', 'systems/hud_layout',
                 'systems/touch_deck', 'i18n/language']:
        require(payload(remap(path+'.gd.remap')).startswith(b'GDSC'), 'Missing script '+path)
    require(payload(remap('brand/NotoSansSC-Falcon.ttf.import'))[:4] in [b'RSRC', b'RSCC'],
            'Missing font data')
    calls = json.loads(payload('i18n/radio.json'))
    samples = set()
    for lang in ['', 'zh/']:
        for key in calls:
            path = remap(f'airfields/radio/{lang}{key}.wav.import')
            require(path.endswith('.sample') and payload(path)[:4] in [b'RSRC', b'RSCC'],
                    'Invalid voice '+path)
            samples.add(path)
    require(len(samples) == 2*len(calls), 'Radio lines share an unexpected remap')
    textures = [*GAME.glob('surface/*.jpg.import'), GAME/'airfields/carrier/deck_plan.png.import']
    compressed = [p for p in textures if 'path.astc=' in p.read_text('utf-8')]
    require(len(compressed) >= 5, 'Check VRAM compression settings')
    codec = 'etc2' if simulator else 'astc'
    for path in compressed:
        target = remap(path.relative_to(GAME).as_posix(), 'path.'+codec)
        require(target.endswith(f'.{codec}.ctex') and payload(target)[:4] == b'GST2',
                'Missing compressed payload '+target)
    require(not any(p.endswith(('.bptc.ctex','.s3tc.ctex')) for p in files), 'Desktop textures included')
    print(f'Checked {len(files)} resources, {len(samples)} radio samples, {len(compressed)} {codec.upper()} textures')


def check_arm64(archive):
    """Check ELF load segments separately from APK zip entry alignment."""
    files = [p for p in archive.namelist() if p.startswith('lib/') and p.endswith('.so')]
    require('lib/arm64-v8a/libgodot_android.so' in files, 'Missing Android engine')
    page = 16384
    for name in files:
        require(name.startswith('lib/arm64-v8a/'), 'Unexpected APK ABI '+name)
        with archive.open(name) as stream:
            header = stream.read(64)
            require(header[:6] == b'\x7fELF\x02\x01' and struct.unpack_from('<H', header, 18)[0] == 183,
                    'Expected little-endian AArch64 ELF '+name)
            offset, = struct.unpack_from('<Q', header, 32)
            stride, count = struct.unpack_from('<HH', header, 54)
            require(stride == 56 and 0 < count < 1024, 'Invalid ELF table '+name)
            stream.seek(offset)
            rows = list(struct.iter_unpack('<IIQQQQQQ', stream.read(stride*count)))
        loads = [row for row in rows if row[0] == 1]  # PT_LOAD
        require(len(rows) == count and loads, 'Missing ELF program headers '+name)
        for row in loads:
            require(row[7] >= page and (row[2]-row[3]) % page == 0, 'Unaligned PT_LOAD '+name)
        for row in rows:
            if row[0] != 0x6474e552:  # PT_GNU_RELRO
                continue
            end = row[3]+row[6]
            require(end % page == 0 or any(seg[3] <= row[3] and seg[3]+seg[6] == end for seg in loads),
                    'RELRO shares its trailing page with writable data '+name)
    print(f'Checked 16 KiB load segments and RELRO in {len(files)} ARM64 libraries')


def check_apk(path):
    with ZipFile(path) as archive:
        check_arm64(archive)
        files = {p.filename[7:]: p.file_size for p in archive.infolist()
                 if p.filename.startswith('assets/')}
        verify(files, lambda name: archive.read('assets/'+name))


def check_pack(path, simulator):
    """Read the unencrypted Godot 4.7 PCK v4 directory with relative offsets."""
    with path.open('rb') as source, mmap.mmap(source.fileno(), 0, access=mmap.ACCESS_READ) as pack:
        magic, fmt, major, minor, _, flags, base, directory = struct.unpack_from('<4s5IQQ', pack)
        require((magic, fmt, major, minor, flags) == (b'GDPC', 4, 4, 7, 2), 'Unexpected pack version')
        count, = struct.unpack_from('<I', pack, directory)
        cursor = directory + 4
        entries = {}
        for _ in range(count):
            length, = struct.unpack_from('<I', pack, cursor)
            cursor += 4
            name = pack[cursor:cursor+length].rstrip(b'\0').decode()
            cursor += length
            offset, size = struct.unpack_from('<QQ', pack, cursor)
            cursor += 36  # offset, size, digest and flags
            require(base + offset + size <= directory and name not in entries, 'Invalid entry '+name)
            entries[name] = (base+offset, size)

        def read(name):
            start, size = entries[name]
            return pack[start:start+size]

        verify({name: size for name, (_, size) in entries.items()}, read, simulator)
        require('brand/notices.json' in entries and 'GODOT_LICENSES.txt' in json.loads(read('brand/notices.json')),
                'Missing license notices')
