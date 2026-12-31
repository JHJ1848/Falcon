"""Serial, low-priority Godot gamepad regression suite. No user save writes."""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
import subprocess
import sys
import time

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from job import W, call, cfg

# Require a final success marker, not just a zero exit code. The engine may
# report script errors to stderr and exit with zero after --quit-after.
SHORT = {
    "input": ("release/check_input", r"INPUT \d+ passed, 0 failed"),
    "menu": ("flight/check_pad_menu", r"PAD MENU / \d+ checks / 0 failures"),
    "monitor": ("flight/check_pad_monitor", r"PAD MONITOR .+ 0 failures"),
    "integration": ("flight/check_pad_integration", r"PAD INTEGRATION \d+ checks, 0 failures"),
    "touch_switch": ("flight/check_pad_integration", r"PAD INTEGRATION \d+ checks, 0 failures", "--touch-ui"),
    "hangar": ("flight/check_pad_hangar", r"PAD HANGAR \d+ checks, 0 failures"),
    "panels": ("flight/check_pad_panels", r"PAD PANELS / \d+ checks, 0 failures"),
    "relay": ("flight/check_relay_pad", r"RELAY PAD \d+ checks, 0 failures"),
    "launch": ("flight/check_pad_routes", r"PAD_PREFLIGHT checks=\d+ failures=0", "--pad-preflight"),
}
FLIGHT = {
    "assisted": ("flight/check_pad_routes", r"PAD_ROUTES mode=assisted routes=9 gates=68 perfect=68 beacons=204 .* failures=0"),
    "endurance": ("flight/check_pad_integration", r"PAD ENDURANCE legs=5 picks=6 km=57\.5 credits=9000\s+PAD INTEGRATION \d+ checks, 0 failures", "--pad-endurance"),
    "manual": ("flight/check_pad_routes", r"PAD_ROUTES mode=manual routes=9 .* failures=0", "--pad-manual"),
}
RELATED = {
    "mobile": ("release/check_mobile", r"MOBILE \d+ passed, 0 failed"),
    "language": ("release/check_language", r"LANGUAGE \d+ passed, 0 failed .+ 0 overflowing"),
    "hud": ("flight/check_feedback", r"FLIGHT FEEDBACK / \d+ checks 0 failures"),
    "touch_hud": ("flight/check_feedback", r"FLIGHT FEEDBACK / \d+ checks 0 failures", "--touch-ui"),
    "navigation": ("flight/check_navigation", r"NAVIGATION \d+ checks, 0 failures", "--touch-ui"),
    "pages": ("flight/check_pages", r"PAGES / 0 failures"),
    "hangar_parts": ("hangar/check", r"Hangar checks .+ failures 0"),
    "cockpit": ("cockpit/verify", r"RIG \d+ checks, 0 failures"),
    "loadout": ("flight/verify_relay", r"RELAY CHECKS +\d+ passed +0 failed"),
    "sorties": ("verify_sorties", r"SORTIES +\d+ checks +0 failures"),
    "missions": ("verify_sorties", r"SORTIES +\d+ checks +0 failures", "--missions"),
    "deployment": ("verify_sorties", r"SORTIES +\d+ checks +0 failures", "--deployment"),
    "operations": ("res://operations/check", r"Operations checks: 0 failures"),
    "shadow": ("operations/verify_shadow", r"SHADOW_CHECK true failures=0", "--duel"),
}
TIMING = {
    f"timing{rate}": ("flight/check_pad_timing", rf"PAD TIMING fps={rate} .+ failures=0", f"--rate={rate}")
    for rate in (30, 60, 120)
}
TESTS = {**SHORT, **FLIGHT, **TIMING, **RELATED}
ERRORS = re.compile(r"ERROR:|WARNING:|^FAIL\b|^OVERFLOW |^.+\bFAIL ", re.MULTILINE)


def run(name: str, log_dir: Path) -> dict:
    script, success, *flags = TESTS[name]
    if not script.startswith("res://"):
        script = "../tools/" + script
    fps = name.removeprefix("timing") if name in TIMING else "30"
    command = [cfg["godot"], "--path", W / "game", "--headless", "--audio-driver", "Dummy",
               "--single-threaded-scene", "--resolution", "1280x720", "--fixed-fps", fps,
               "--max-fps", fps, "--quit-after", "6000", "--script", script + ".gd",
               "--", "--career-sim", "--low-fx", *flags]
    log = log_dir / f"{name}.log"
    started = time.monotonic()
    with log.open("w", encoding="utf-8") as output:
        try:
            code = call(command, cwd=W, stdout=output, stderr=subprocess.STDOUT, timeout=240).returncode
        except subprocess.TimeoutExpired:
            code = "timeout"
    data = log.read_text("utf-8", errors="replace")
    elapsed = round(time.monotonic() - started, 2)
    errors = [line for line in data.splitlines() if ERRORS.search(line)]
    match = re.search(success, data)
    ok = code == 0 and not errors and bool(match)
    summary = match.group(0) if match else "missing success marker"
    print("PASS" if ok else "FAIL", name, elapsed, summary, *errors[:2], flush=True)
    return dict(test=name, ok=ok, seconds=elapsed, exit_code=code, result=summary, errors=errors[:8], log=log.name)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--quick", action="store_true", help="Check primary screens and takeoff without full runs")
    group.add_argument("--only", nargs="+", choices=TESTS, metavar="TEST", help=", ".join(TESTS))
    options = parser.parse_args()
    tests = options.only or (SHORT if options.quick else TESTS)
    log_dir = W / "work/gamepad"
    log_dir.mkdir(exist_ok=True)
    rows = [run(name, log_dir) for name in tests]
    output = "subset.json" if options.only else ("quick.json" if options.quick else "report.json")
    summary = dict(hardware_verified=False, isolated=True, elapsed=sum(r["seconds"] for r in rows), tests=rows)
    (log_dir / output).write_text(json.dumps(summary, ensure_ascii=False, indent=2) + "\n", "utf-8")
    count = sum(r["ok"] for r in rows)
    print(f"{count}/{len(rows)} suites passed. See {log_dir / output}")
    return int(count != len(rows))


if __name__ == "__main__":
    sys.exit(main())
