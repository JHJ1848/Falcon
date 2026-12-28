"""Render original one-shot instrument, latch and score transients. No sample inputs."""
import math
import random
import struct
import wave
from pathlib import Path

RATE = 32000
ROOT = Path(__file__).resolve().parents[2] / "game/sounds/feedback"
# Delay, starting Hz, final Hz, decay in ms, level. Short inharmonic
# resonators and damped contact noise, with no pitched song material.
VOICES = {
    "score": [(0, 1820, 1460, 17, .65), (2, 3130, 3000, 10, .22), (0, 280, 185, 14, .32)],
    "accurate": [(0, 2240, 2100, 33, .56), (1, 3760, 3710, 23, .4), (11, 1320, 1025, 26, .48), (0, 5710, 5490, 11, .17)],
    "streak": [(0, 1290, 1700, 29, .53), (1, 2870, 2400, 19, .24), (0, 303, 119, 23, .56)],
    "surge": [(0, 189, 53, 48, .85), (5, 1580, 2160, 34, .59), (13, 3460, 3190, 15, .28), (23, 270, 103, 28, .65)],
    "settle": [(0, 1800, 530, 21, .49), (3, 256, 87, 33, .72), (39, 825, 575, 12, .5)],
    "ready": [(0, 1780, 2220, 34, .42), (9, 3920, 3220, 27, .25), (26, 1640, 1890, 34, .63)],
    "latch": [(0, 443, 180, 22, .64), (1, 3200, 1790, 8, .3), (51, 244, 89, 39, .95), (54, 1460, 1310, 26, .46), (63, 2630, 2520, 22, .41)],
}

def render(name, parts):
    rng = random.Random("Falcon." + name)
    count = int(RATE * max((delay + 6 * decay) * .001 for delay, _, _, decay, _ in parts))
    pcm = [0.] * count
    for delay, start, end, decay, amplitude in parts:
        phase = previous = 0.
        for n in range(int(delay * .001 * RATE), count):
            t = n / RATE - delay * .001
            phase += math.tau * (end + (start-end) * math.exp(-t*98)) / RATE
            u = rng.uniform(-1, 1)
            click = (u - previous) * math.exp(-t*350) * (.54 if name == "latch" else .2)
            previous = u
            pcm[n] += amplitude * (math.sin(phase) + click) * min(1, t * 1800) * math.exp(-t * 1000 / decay)
    gain = 27100 / max(map(abs, pcm))
    with wave.open(str(ROOT / (name + ".wav")), "wb") as out:
        out.setparams((1, 2, RATE, count, "NONE", "NONE"))
        out.writeframes(struct.pack("<%dh" % count, *(round(s * gain * min(1, (count-i)/140)) for i,s in enumerate(pcm))))


if __name__ == "__main__":
    ROOT.mkdir(parents=True, exist_ok=True)
    for key, values in VOICES.items():
        render(key, values)
