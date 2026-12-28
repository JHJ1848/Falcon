"""Godot desktop device preview, NOT the iOS Simulator or a phone benchmark.

python tools/release/mobile.py --godot path/to/godot --device iphone-island --start flight
python tools/release/mobile.py --godot path/to/godot --device android --bench 60 --scale 1

F5 toggles safe zone and touch guides. F10 swaps the screen's cutout side.
I/J/K/L steer. Hold F6 for thrust. F7 taps sweep. F8/F9 activate skills.
Use the mouse in parallel with keys. Save games are isolated by --preview-device.
"""
from __future__ import annotations

import argparse
import datetime
import json
import math
import os
from pathlib import Path
import platform
import re
import shutil
import statistics
import subprocess
import sys
import time

BASE = Path(__file__).resolve().parents[2]
GAME = BASE/'game'
SCRIPT = Path(__file__).with_name('mobile_preview.gd').resolve()


def screens():
    source = (GAME/'systems/hud_layout.gd').read_text('utf8')
    return json.loads(re.search(r'const DEVICES=(\{[^}]+\})',source)[1])


def summary(frames):
    """Unsmoothed monotonic microseconds, including stutters. No fixed FPS."""
    times = sorted(frames)
    count = len(times)
    if not count or times[0] <= 0:
        raise ValueError("Missing or invalid frame times")
    worst = times[-math.ceil(count / 100):]
    return {k:round(v,3) for k,v in {
        "n":count, "avg_fps":1e6/statistics.mean(times), "min_fps":1e6/times[-1],
        "one_percent_low":1e6/statistics.mean(worst), "median_ms":statistics.median(times)/1000,
        "p95_ms":times[math.ceil(.95*count)-1]/1000, "p99_ms":times[math.ceil(.99*count)-1]/1000,
        "max_ms":times[-1]/1000, "jitter_std_ms":statistics.pstdev(times)/1000,
        "over_33_3ms":sum(t>100000/3 for t in times), "over_50ms":sum(t>50000 for t in times)
    }.items()}


def godot_path(path):
    exe = shutil.which(path)
    if not exe and Path(path).is_file():
        exe = str(Path(path).resolve())
    if not exe:
        raise SystemExit('Set GODOT or supply --godot with the local Godot 4.7.2 executable')
    if exe.endswith('_console.exe') and Path(exe[:-12]+'.exe').is_file():
        exe = exe[:-12]+'.exe'
    return exe


def write_view(out, records):
    """Save a self-contained viewer. Escape '<' in untrusted profile and GPU names."""
    view = Path(__file__).with_name('frame_report.html').read_text('utf8')
    embedded = json.dumps(records, ensure_ascii=False, allow_nan=False, separators=(',', ':'))
    page = view.replace('id="dataset">{}</script>', 'id="dataset">' + embedded.replace('<', r'\u003c') + '</script>', 1)
    (out/'frame-report.html').write_text(page, encoding='utf8', newline='\n')


def run_benchmark(args, cmd, out):
    # Always read the engine log as well as stdout. Windows GUI binaries
    # need not inherit stdout. Optional psutil reports process RSS, not VRAM.
    try:
        import psutil
    except ImportError:
        psutil = None
    samples = []
    engine = out/'engine.log'
    with (out/'process.log').open('wb') as file:
        start = time.perf_counter()
        process = subprocess.Popen(cmd,stdout=file,stderr=subprocess.STDOUT,
                                    creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0))
        watcher = psutil.Process(process.pid) if psutil else None
        while process.poll() is None:
            elapsed = time.perf_counter()-start
            if watcher:
                try:
                    usage = watcher.memory_info()
                    samples.append([round(elapsed,3),usage.rss,getattr(usage,'peak_wset',usage.rss)])
                except (psutil.NoSuchProcess,psutil.AccessDenied):
                    watcher = None
            if elapsed > 180 + args.seconds + 90 * args.cycles:
                process.terminate()
                process.wait(timeout=10)
                raise SystemExit(f'Benchmark timed out. See {engine}')
            try:
                process.wait(timeout=.25)
            except subprocess.TimeoutExpired:
                pass
    rows = engine.read_text('utf8',errors='replace').splitlines() if engine.exists() else []
    records = [line.split(' ',1)[1] for line in rows if line.startswith('FALCON_REPORT ')]
    messages = [line for line in rows if 'ERROR:' in line or 'WARNING:' in line]
    if messages:
        print('\n'.join(dict.fromkeys(messages[:10])))
    if not records:
        raise SystemExit(f'No data. Review {engine} and process.log')
    data = json.loads(records[-1])
    data.update(host=platform.platform(),profile=args.device,landscape_right=args.landscape_right,
                interface=args.language,variant=args.map,hud=args.hud,host_memory=samples,diagnostics=messages,
                measured=datetime.datetime.now().astimezone().isoformat(timespec='seconds'))
    stats = summary(data['frame_us'])
    requested = cmd[cmd.index('--resolution') + 1]
    actual = f"{data['pixel_width']}x{data['pixel_height']}"
    data['requested_pixels'] = requested
    if actual != requested:
        print(f'Window manager limited {requested} to {actual}. Report uses actual size.')
    stats['max_static_MiB'] = round(data['max_static']/2**20,1)
    stats['peak_video_MiB'] = round(max(row[5] for row in data['samples'])/2**20,1)
    if samples:
        stats['peak_rss_MiB'] = round(max(row[2] for row in samples)/2**20,1)
        end = data['begin_at']+data['duration']
        for label, stop in [('start',data['begin_at']),('end',end)]:
            near = [row[1] for row in samples if stop-1 <= row[0] < stop]
            if near:
                stats[label+'_rss_MiB'] = round(statistics.median(near)/2**20,1)
        for row in data.get('switches', []):
            near = [sample[1] for sample in samples if row['at']-1 <= sample[0] < row['at']]
            if near:
                row['rss_MiB'] = round(statistics.median(near)/2**20, 1)
    data['summary'] = stats
    (out/'benchmark.json').write_text(json.dumps(data,indent=2,ensure_ascii=False)+'\n','utf8')
    print(out, json.dumps(stats))
    if process.returncode or not data['contacts_ok'] or data['failed'] or 'FLIGHT' not in data['phases']:
        raise SystemExit('Incomplete takeoff or contact sequence; exclude this run.')
    if any('ERROR:' in line for line in messages):
        raise SystemExit('Renderer reported errors; review the log.')
    write_view(out, {out.name: data})


def choose(args, models):
    """Small picker for artists and QA. Use CLI flags for reproducible runs."""
    def pick(prompt, items, fallback):
        while True:
            value = input(prompt).strip() or fallback
            if value in items:
                return items[value]
            print("请输入列表中的数字。")

    print("\n夜隼 · Falcon   /   移动端画面与触控预览\n")
    print("使用临时进度。这里模拟屏幕和触点，系统仍为本机桌面系统。\n")
    ids = {}
    for i, (name, spec) in enumerate(models.items(), 1):
        print(f"  {i}    {name:14} {spec[0]} × {spec[1]}")
        ids[str(i)] = name
    args.device = pick("\n设备   [回车选灵动岛]   ", ids, str(list(models).index('iphone-island') + 1))
    location = pick("场景   0 菜单   1 航母   2 峡谷   3 雪岭   [回车选航母]   ",
                    {'0': None, '1': 0, '2': 3, '3': 6}, '1')
    args.start = 'menu' if location is None else 'flight'
    args.map = location or 0
    args.language = pick("语言   0 跟随系统   1 简体中文   2 English   [回车跟随系统]   ",
                         {'0': 'system', '1': 'zh', '2': 'en'}, '0')
    print("\n鼠标模拟触摸，I J K L 控杆，按住 F6 推力，F7 收翼，F8 和 F9 释放技能。")
    print("F5 显示安全区和热区，F10 左右翻转横屏。\n")


def main():
    models = screens()
    parser = argparse.ArgumentParser(description=__doc__,formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--godot',default=os.environ.get('GODOT','godot'))
    parser.add_argument('--choose',action='store_true',help='Interactive screen, route and language picker')
    parser.add_argument('--device',choices=models,default='iphone-island')
    parser.add_argument('--landscape-right',action='store_true')
    parser.add_argument('--language',choices=['system','en','zh'],default='system')
    parser.add_argument('--hud',choices=range(4),type=int,default=0,help='0 standard, 1 minimal, 2 pro, 3 off')
    parser.add_argument('--scale',type=float,help='Window size relative to the simulated screen; default 1 for benchmarks')
    parser.add_argument('--start',choices=['flight','menu'],default='menu')
    parser.add_argument('--map',type=int,choices=range(9),default=0,help='Free flight variant')
    parser.add_argument('--bench',type=int,choices=[30,60,120],help='Run measured takeoff, then quit')
    parser.add_argument('--tier',type=int,choices=range(3),help='0 economy, 1 balanced, 2 high')
    parser.add_argument('--seconds',type=int,default=30)
    parser.add_argument('--cycles',type=int,default=0,choices=range(0,11),
                        help='After --bench, switch between all three aircraft and bases N times')
    parser.add_argument('--compatibility',action='store_true',help='Desktop OpenGL, for simulator preparation')
    parser.add_argument('--out',type=Path,help='New folder for raw benchmark data and logs')
    args = parser.parse_args()
    if args.choose:
        if args.bench:
            parser.error('Use --device for benchmarks.')
        choose(args, models)
    if args.cycles and not args.bench:
        parser.error('Use --cycles with --bench.')
    width,height = models[args.device][:2]
    scale = args.scale if args.scale is not None else (1. if args.bench else min(1.,1500/width,820/height))
    if not .25 <= scale <= 1.5 or not 16 <= args.seconds <= 3600:
        parser.error('Use a scale of 0.25 to 1.5 and 16 to 3600 seconds.')
    width,height = round(width*scale),round(height*scale)
    if width<800 or height<450:
        parser.error('Choose a larger window. Its minimum is 800 by 450.')
    tier = args.tier if args.tier is not None else {None:0,30:0,60:1,120:2}[args.bench]
    cmd = [godot_path(args.godot),'--path',str(GAME),'--script',str(SCRIPT),
           '--resolution',f'{width}x{height}','--rendering-method','gl_compatibility' if args.compatibility else 'mobile']
    if not args.compatibility and sys.platform=='win32':
        cmd.extend(['--rendering-driver','vulkan'])
    if args.bench:
        name = f'{args.device}-{args.bench}-'+datetime.datetime.now().strftime('%Y%m%d-%H%M%S')
        out = (args.out or BASE/'work/mobile'/name).resolve()
        if out.is_relative_to(GAME):
            parser.error('Store reports outside game/.')
        out.mkdir(parents=True,exist_ok=False)
        cmd.extend(['--disable-vsync','--audio-driver','Dummy','--log-file',str(out/'engine.log')])
        if sys.platform=='win32':
            cmd.extend(['--position','-9500,-8200'])
    cmd.extend(['--',f'--preview-device={args.device}',f'--language={args.language}',f'--map={args.map}',
                f'--start={args.start}',f'--tier={tier}',f'--hud={args.hud}',f'--pixels={width}x{height}'])
    if args.landscape_right:
        cmd.append('--landscape-right')
    if args.bench:
        cmd.extend(['--mobile-bench',f'--bench={args.bench}',f'--seconds={args.seconds}',f'--cycles={args.cycles}'])
        run_benchmark(args,cmd,out)
    else:
        if not args.choose:
            print(__doc__)
        sys.exit(subprocess.call(cmd))


if __name__=='__main__':
    main()
