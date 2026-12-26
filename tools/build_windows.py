"""Export the native game without relying on the author's working directory."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys

from job import W, LIB, cfg, call


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot', default=cfg['godot'], help='Godot 4.7.2 console executable')
    parser.add_argument('--templates', type=Path, help='Folder with stock Windows x86_64 templates')
    parser.add_argument('--release', action='store_true', help='Run all 17 reviews and package the Windows ZIP')
    args = parser.parse_args()
    if sys.platform != 'win32':
        raise SystemExit('This helper runs on Windows. On other platforms, open game/project.godot in Godot.')
    editor = shutil.which(args.godot)
    if not editor:
        raise SystemExit('Godot not found. Use --godot, ASTRA_GODOT, or put godot on PATH.')
    version = call([editor, '--version'], stdout=subprocess.PIPE, text=True, check=True).stdout.strip()
    if not version.startswith('4.7.2.stable'):
        raise SystemExit(f'Expected Godot 4.7.2 stable, found {version}.')
    print('Godot', version, flush=True)
    env = os.environ.copy()
    # An explicit offline template folder is isolated from the user's editor settings.
    templates = args.templates
    fallback = LIB / 'runtime/godot'
    if templates is None and (fallback / 'windows_release_x86_64.exe').is_file():
        templates = fallback
    if templates is not None:
        profile = W / 'work/export-profile'
        dest = profile / 'Godot/export_templates/4.7.2.stable'
        dest.mkdir(parents=True, exist_ok=True)
        for name in ('windows_debug_x86_64.exe', 'windows_release_x86_64.exe'):
            src = templates / name
            if not src.is_file():
                raise SystemExit(f'Missing export template: {src}')
            if src.resolve() != (dest / name).resolve():
                shutil.copy2(src, dest / name)
        env['APPDATA'] = str(profile)

    stage = W / 'work/ship'
    stage.mkdir(exist_ok=True)
    exe = stage / 'Nightfalcon.exe'
    for label, options in [('import', ['--import']), ('export', ['--export-release', 'Windows Desktop', exe])]:
        log = W / f'work/windows_{label}.log'
        cmd = [editor, '--path', W / 'game', '--headless', '--audio-driver', 'Dummy',
               '--single-threaded-scene', '--max-fps', '30', *options]
        print(label, log.name, flush=True)
        with log.open('w', encoding='utf8') as stream:
            result = call(cmd, env=env, cwd=W, stdout=stream, stderr=subprocess.STDOUT)
        output = log.read_text(encoding='utf-8', errors='replace')
        if result.returncode or 'ERROR:' in output or 'SCRIPT ERROR' in output:
            print(output[-1600:])
            raise SystemExit(f'Godot {label} failed. See {log}')
    for path in (exe, exe.with_suffix('.pck')):
        if not path.is_file() or path.stat().st_size == 0:
            raise SystemExit(f'Missing export output: {path}')
    print('Ready:', exe, flush=True)
    if args.release:
        for script in ('verify_career.py', 'ship_career.py'):
            call([sys.executable, W / 'tools' / script], cwd=W, check=True)


if __name__ == '__main__':
    main()
