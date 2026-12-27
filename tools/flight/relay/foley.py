"""Build the relay's dry one-shot SFX. No runtime DSP, samples or music."""
import wave
from pathlib import Path

import numpy as np
from scipy.signal import butter, sosfilt

TARGET = Path(__file__).resolve().parents[3] / "game/career/relay/audio"
TARGET.mkdir(parents=True, exist_ok=True)
HZ = 32000
rng = np.random.default_rng(8140310)


class Foley:
    def __init__(self, duration):
        self.y = np.zeros(int(HZ * duration), np.float64)
        self.t = np.arange(len(self.y)) / HZ

    def layer(self, start, amplitude, ring, high, low, attack=.00065, sweep=.08, noise=False):
        t = np.maximum(0., self.t - start)
        if noise:
            n = rng.normal(size=len(t))
            waves = sosfilt(butter(2, [low, high], fs=HZ, output='sos', btype='bandpass'), n)
            waves *= .42 / np.std(waves)
        else:
            phase = low * t + (high - low) * sweep * (1 - np.exp(-t / sweep))
            waves = np.sin(phase * (2. * np.pi))
        self.y += amplitude * waves * np.exp(-t / ring) * (1. - np.exp(-t / attack))
        return self

    def latch(self, start=0., gain=1., metal=1.):
        self.layer(start, gain, .007, 6500, 1040, noise=True)
        self.layer(start, gain * .43, .039, 1255 * metal, 871 * metal, sweep=.009)
        self.layer(start+.021, gain*.73, .012, 377., 115., sweep=.006)
        self.layer(start+.024, gain*.35, .005, 4200., 730., noise=True)
        return self

    def air(self, start, gain, attack, decay):
        self.layer(start, gain, decay, 4400., 560., attack, noise=True)
        self.layer(start, gain*1.22, decay, 550., 84., attack, noise=True)
        return self

    def sub(self, start, gain, decay, floor):
        return self.layer(start, gain, decay, 175., floor, .002, .023)

    def save(self, stem, peak=.83):
        out = np.tanh(self.y * 1.31)
        out[-440:] *= np.linspace(1., 0., 440)
        out[:23] *= np.linspace(0., 1., 23)
        out *= peak / max(1.e-6, np.abs(out).max())
        with wave.open(str(TARGET / (stem + ".wav")), 'wb') as f:
            f.setparams((1, 2, HZ, 0, "NONE", "not compressed"))
            f.writeframes(np.rint(out * 32766.).astype('<i2').tobytes())


Foley(.096).layer(0., .8, .015, 1240., 2120., sweep=.021).latch(.002, .58, 1.52).save("hover", .43)
Foley(.24).latch().latch(.062, .67, .73).sub(.042, .63, .058, 96.).save("lock")
Foley(.33).air(0., .92, .042, .071).latch(.094, .68).layer(0., .3, .061, 372., 2118.).save("roll")
Foley(.39).air(0., .84, .054, .11).sub(.052, .87, .083, 63.).latch(.12, .5, 1.41).save("appear")
Foley(.51).latch().sub(.01, 1.21, .1, 49.).layer(.01, .42, .091, 411., 1831., .035).save("gate")
Foley(.68).layer(0., 1., .17, 1555., 106., sweep=.042).air(.006, .66, .011, .17).sub(.022, 1., .27, 51.).save("time")
Foley(.49).layer(.0, 1., .115, 431., 2785., .015, .058).latch(.12, .53).save("link")
Foley(.64).sub(0., 1.12, .145, 56.).air(.003, 1., .008, .127).layer(.0, .58, .19, 1490., 226.).save("shield")
Foley(.82).air(0., 1., .06, .123).sub(.034, 1.3, .19, 39.).layer(.064, .69, .23, 106., 633.).save("ignite")
Foley(1.1).sub(.02, 1.06, .33, 40.).air(.02, .86, .082, .24).layer(.03, .34, .3, 96., 1373., .054, .24).save("beam")
Foley(1.16).air(0., .81, .071, .23).latch(.063, .66).latch(.144, .68, 1.22).sub(.22, 1.23, .34, 45.).layer(
    .22, .55, .23, 252., 1971., .034, .27).save("evolve")
# Aluminium latch, hydraulic click, capacitor, ion arc, turbine, magnetic shock.
for rank in range(6):
    sound = Foley(.26 + rank * .137).latch(metal=1.05+rank*.091)
    sound.sub(.014, .53+.116*rank, .044+.036*rank, 105.-12.*rank)
    if rank >= 1:
        sound.latch(.049, .66, 1.32).air(.037, .5, .013, .055)
    if rank >= 2:
        sound.layer(.014, .43, .09+.022*rank, 458., 1998.+rank*98., .026, .168)
    if rank >= 3:
        sound.layer(.016, .33, .21, 2970., 570., .007, .126).air(.031, .61, .073, .173)
    if rank >= 4:
        sound.sub(.111, 1.21, .24, 44.).layer(.122, .42, .23, 165., 819., .06, .219)
    if rank == 5:
        sound.air(.127, .92, .029, .19).layer(.143, .68, .24, 187., 63., .019, .085)
    sound.save(f"pick{rank}")
print("Rendered 17 original mono Foley hits at", HZ, "Hz")
