"""Rebuild the 24 kHz Mandarin radio bank from dry, local review masters.

python tools/flight/radio_zh.py [work/radio/mandarin-20261227]
tower, wing, wing2 and alert2 are WAV copies of the Sound originals.
Other files are offline repairs named after keys in game/i18n/radio.json.
"""
from pathlib import Path
import json
import sys

import numpy as np
from scipy.io.wavfile import read
from scipy.signal import resample_poly

import radio

# Each cut is bounded by quiet gaps. For the changed callsign and the final
# pull-up warning, retain only the clean readings before adding the squelch.
CUTS = {
    'launch': [('tower', 0, 2)],
    'climb': [('tower', 7.25, 9.55)],
    'inbound': [('tower', 10.8, 12.6)],
    'landed': [('tower', 14.25, 16.2)],
    'divert': [('tower', 17.9, 19.5)],
    'complete': [('tower', 21.2, 23.35)],
    'missed': [('tower', 24.8, 27.05)],
    'join': [('wing2', 0, .7), ('wing', .99, 2.4)],
    'ready': [('wing', 4.25, 5.8)],
    'sync': [('wing', 8.18, 10.15)],
    'break': [('wing2', 6.41, 8.69)],
    'rotate': [('alert2', .01, 1.)],
    'gear': [('alert2', 1., 2.4)],
    'pull': [('alert2', 8.7, 9.54), ('alert2', 8.74, 9.6)],
}
# Offline Kokoro multi-lang v1.0, sherpa-onnx 2.0.4, speed 1.04.
REPAIRS = {'deck': 49, 'supply': 49, 'waveoff': 52, 'stall': 47, 'heat': 47, 'engine': 47}


def main():
    source = Path(sys.argv[1]) if len(sys.argv)>1 else radio.ROOT/'work/radio/mandarin-20261227'
    radio.TARGET /= 'zh'
    radio.TARGET.mkdir(exist_ok=True, parents=True)
    calls = json.loads((radio.ROOT/'game/i18n/radio.json').read_text('utf8'))
    assert set(calls)==set(CUTS)|set(REPAIRS)
    dry = {}

    def part(name, start=0, end=None):
        if name not in dry:
            rate, signal = read(source/(name+'.wav'))
            x = signal.astype(float)
            if x.ndim == 2:
                x = x.mean(axis=1)
            dry[name] = resample_poly(x-x.mean(), radio.FS, rate)
        audio = dry[name]
        piece = audio[round(start*radio.FS):round(end*radio.FS) if end else len(audio)].copy()
        piece[:240] *= np.linspace(0., 1., 240)
        piece[-240:] *= np.linspace(1., 0., 240)
        return piece / max(1., np.percentile(abs(piece), 99.6))

    for i, key in enumerate(calls):
        cuts = CUTS[key] if key in CUTS else [(key+'_'+str(REPAIRS[key]),)]
        x = np.concatenate([part(*segment) for segment in cuts])
        block = radio.FS//100
        radio.comms(key, np.pad(x, (0, -len(x)%block)), 40+i)


if __name__ == '__main__':
    main()
