"""Check source coverage, formatting arguments and both offline radio banks."""
from __future__ import annotations

import json
from pathlib import Path
import re
import sys
import wave

GAME = Path(__file__).resolve().parents[2] / 'game'
CJK = re.compile(r'[\u3400-\u9fff]')
TOKEN = re.compile(r'''"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'|#[^\n]*''')
SPEC = re.compile(r'%(?:[-+0 ]?\d*(?:\.\d+)?[dsifxX]|%)')
# These are capture/debug tools, never exported to players.
EXCLUDED = {'career/review.gd','menu/demo.gd','career/showreel.gd','career/portraits.gd',
            'updates/history.json',  # Signed zh/en notes are paired in the same file.
            'test.gd','check_ax.gd','career/two_takes.gd','i18n/language.gd','airfields/radio.gd'}


def messages():
    sources = {}
    for file in sorted(GAME.rglob('*')):
        if file.suffix not in {'.gd','.json','.tscn'} or '.godot' in file.parts:
            continue
        name = file.relative_to(GAME).as_posix()
        if name in EXCLUDED or name.startswith(('i18n/', 'platform/')):  # Lab is .gdignore'd in stable.
            continue
        for match in TOKEN.finditer(file.read_text('utf-8-sig')):
            item = match[0]
            if item.startswith('#') or not CJK.search(item) or 'res://' in item:
                continue
            item = item[1:-1].replace(r'\n','\n').replace(r'\"','"').strip()
            if item:
                sources.setdefault(item,name)
    return sources


def validate():
    catalog = json.loads((GAME/'i18n/en.json').read_text('utf8'))
    errors = []
    sources = messages()
    for item, file in sources.items():
        if item not in catalog:
            errors.append(f'{file}: missing {item!r}')
    for zh, en in catalog.items():
        if not en or not en.strip():
            errors.append(f'Empty translation for {zh}')
        if SPEC.findall(zh) != SPEC.findall(en):
            errors.append(f'Placeholders differ: {zh} -> {en}')
    calls = json.loads((GAME/'i18n/radio.json').read_text('utf8'))
    for key, row in calls.items():
        for lang in ['zh', 'en']:
            if not row[lang].strip():
                errors.append(f'Missing {lang} caption for {key}')
            folder = GAME/'airfields/radio'
            if lang=='zh':
                folder /= 'zh'
            with wave.open(str(folder/(key+'.wav'))) as wav:
                if wav.getnchannels()!=1 or wav.getframerate()!=24000 or wav.getnframes()<4800:
                    errors.append(f'{key}: invalid {lang} radio WAV')
    print(f'{len(sources)} unique UI strings, {len(catalog)} translations, {len(calls)} bilingual calls, {len(errors)} issues')
    for line in errors[:40]:
        print(line)
    return int(bool(errors))


if __name__=='__main__':
    sys.exit(validate())
