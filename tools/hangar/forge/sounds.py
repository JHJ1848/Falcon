"""Short, deterministic Falcon machine Foley. No samples, music or time driver.

Run from the repo with Python, NumPy and SciPy. The game triggers each sound
from the actual actuator / spool event rather than a recipe in wall time.
"""
from pathlib import Path
import wave
import numpy as np
from scipy.signal import butter, sosfilt

ROOT = Path(__file__).resolve().parents[3] / "game/fleet/audio"
SR = 32000
rng = np.random.default_rng(928501)
TAU = np.pi * 2
ROOT.mkdir(parents=True, exist_ok=True)


class Cue:
    def __init__(self, seconds):
        self.x = np.zeros(round(seconds*SR))

    def bed(self, at, n, amp, low, high, attack=.006, decay=.18, flutter=0.):
        t = np.arange(int(n*SR))/SR
        y = sosfilt(butter(3, (low, high), btype="band", fs=SR, output="sos"), rng.normal(size=len(t)))
        y /= max(1e-5, y.std())
        shape = np.minimum(1., t/attack)*np.minimum(1., (n-t)/max(.01,decay))*np.exp(-t/(decay*2.4))
        self.push(at, y*shape*amp*(1.+.37*np.cos(TAU*flutter*t*t) if flutter else 1.))

    def tone(self, at, n, a, f, end, fade, attack=.003, rough=.0):
        t = np.arange(int(n*SR))/SR
        hz = f + (end-f)*(t/n)**1.32 + rough*np.sin(87*t)
        env = np.minimum(1., t/attack)*np.minimum(1., (n-t)/.021)*np.exp(-t/fade)
        self.push(at, a*env*np.sin(np.cumsum(hz)*(TAU/SR)))

    def push(self, at, data):
        k = int(at*SR)
        if k < len(self.x):
            target = self.x[k:k+len(data)]
            target[:] += data[:len(target)]

    def hit(self, at, amp, freq=275, mass=1.):
        self.bed(at, .066, amp*.47, 1300, 9700, .0008, .013)
        self.bed(at, .1, amp*.23, 81, 740, .0014, .028)
        for ratio, gain, length in [(1, .71, .066),(1.38,.57,.04),(3.73,.21,.081),(6.71,.21,.033),(7.89,.17,.024)]:
            self.tone(at, .38, amp*gain, freq*ratio, freq*ratio*.985, length*mass, .001)
        self.tone(at+.004, .153, amp*.51, 135/mass, 52/mass, .065)

    def emit(self, title):
        # Reflections from two bay walls. Neither wet bus clips nor loops.
        source = self.x.copy()
        for delay, amount in [(.0239, .122),(.0416, .098),(.0736, .066),(.0971, .041)]:
            d = round(delay*SR)
            self.x[d:] += amount*source[:-d]
        self.x[-670:] *= np.linspace(1., 0., 670)
        self.x -= self.x.mean()
        signal = np.tanh(self.x / max(.00001, np.std(self.x)*4))
        data = np.asarray(signal*(26600/np.max(np.abs(signal))), dtype="<i2")
        with wave.open(str(ROOT/(title+".wav")), "wb") as out:
            out.setparams((1,2,SR,0,"NONE","not compressed"))
            out.writeframes(data.tobytes())


def fixture():
    c=Cue(.34)
    c.hit(0,.39,477,.65)
    c.tone(.033,.17,.28,1160,550,.048)
    c.emit("index")
    c=Cue(.52)
    c.hit(.0,.72,194)
    c.bed(.037,.38,.15,1300,7200,.015,.19)
    c.tone(.043,.259,.13,246,693,.21,.022,25)
    c.hit(.274,.33,276)
    c.emit("unseal")
    c=Cue(.38)
    for t in [.0,.038,.126]:c.hit(t,.42,467+310*t,.51)
    c.bed(.1,.21,.14,3400,8200,.001,.057)
    c.emit("unplug")
    c=Cue(.54)
    c.tone(.0,.36,.15,786,309,.31,.016,14)
    c.bed(.014,.37,.18,135,1700,.041,.13,43)
    for n in range(9):c.hit(.017+n*.029,.072,570,.42)
    c.hit(.316,.36,148)
    c.emit("slide")
    c=Cue(.64)
    c.tone(.01,.44,.18,73,142,.41,.061,3)
    c.bed(.004,.48,.126,490,3400,.08,.21,22)
    c.bed(.23,.34,.14,1800,5100,.12,.11)
    c.hit(.38,.57,115,1.48)
    c.emit("ram")
    c=Cue(.42)
    for at,amp,f in [(0,.56,371),(.039,.98,233),(.095,.42,556)]:c.hit(at,amp,f)
    c.emit("latch")
    c=Cue(.44)
    c.bed(.0,.166,.151,1300,5650,.002,.039)
    for i in range(4):
        c.tone(.03+i*.038,.156,.37,514+i*172,535+i*170,.052)
        c.tone(.03+i*.038,.1,.091,1194,1475,.034)
    c.emit("contacts")
    c=Cue(.43)
    c.hit(.0,.8,142,1.53)
    c.bed(.023,.291,.16,520,7100,.001,.094)
    c.hit(.086,.28,411)
    c.emit("seat")
    c=Cue(.37)
    c.tone(0,.154,.45,1736,1715,.065)
    c.tone(.079,.29,.55,1161,1137,.098)
    c.tone(.076,.297,.21,2350,2325,.073)
    c.emit("verified")


def stations():
    for i,name in enumerate(["turbine","servo","sweep","frame","boot","scan","pump","cure","write","vector","thermal"]):
        c=Cue(.8)
        if i==0:
            for f,a in [(118,.3),(477,.21),(839,.127),(3447,.034)]:
                c.tone(0,.72,a,f,f*2.84,1.06,.152,11.1)
            c.bed(.12,.62,.25,70,2340,.22,.34)
            c.tone(.38,.34,.64,105,43,.19)
        elif i==1:
            for at,f,g in [(0,571,1212),(.244,1428,644),(.404,905,1267)]:
                c.tone(at,.147,.37,f,g,.121,.01,33)
                c.tone(at,.168,.19,f*.42,g*.38,.13)
                c.bed(at,.115,.08,1213,7517,.012,.051,92)
                c.hit(at+.144,.113,411,.48)
        elif i==2:
            c.bed(.0,.591,.167,216,1464,.022,.35,13)
            c.bed(.055,.5,.099,1700,8100,.16,.21)
            c.hit(.418,.81,161,1.44)
            c.hit(.48,.45,258)
        elif i==3:
            for j in range(4):
                c.hit(j*.122,.5+j*.13,144-j*12,1.72)
                c.tone(j*.122,.34,.45,103,51,.105)
        elif i in (4,5,8):
            for j in range([3,7,11][[4,5,8].index(i)]):
                at=j*(.136 if i==4 else .063 if i==5 else .041)
                f=1127+345*j if i==5 else (600+139*j if i==4 else 1250+387*(j%3))
                c.tone(at,.16,.33,f,f*(.35 if i==5 else .994),.046,.004)
                c.bed(at,.037,.041,2700,7600,.002,.021)
            c.tone(.035,.568,.15,113 if i==4 else 516,512 if i==8 else 153,.31,.042,5)
        elif i==6:
            c.hit(0,.3,233)
            c.bed(.03,.481,.17,170,1000,.026,.31)
            for at in rng.uniform(.037,.415,51):
                f=rng.uniform(366,1700)
                c.tone(at,.043,.074,f,f*1.8,.026)
            c.bed(.42,.32,.103,2023,5960,.02,.106)
        elif i==7:
            for j in range(2):c.bed(.026+j*.229,.26,.33,2890,12101,.061,.089)
            c.tone(.387,.27,.113,580,1687,.234)
        elif i==9:
            c.tone(0,.47,.28,116,49,.29,.052,7)
            c.bed(.012,.5,.215,73,2025,.056,.24,14)
            c.bed(.066,.52,.105,2421,7882,.04,.22)
        else:
            for j in range(6):c.hit(j*.053,.23,665-j*11,.43)
            c.bed(.133,.562,.082,150,7130,.11,.315,47)
        c.emit(name)


def transients():
    for i,name in enumerate(["experiment","prototype","catapult","pass","surge"]):
        c=Cue(1.34)
        c.tone(0,1.14,.63,111+i*7,35,.374,.014,3.46)
        c.tone(.012,.73,.36,79,45,.426,.009)
        c.bed(.001,.75,.26,65,988,.012,.421)
        if i<2:
            for k in range(i+2):c.hit(.01+k*.069,.36,157+57*k,1.85)
            c.tone(.086,.81,.24,315+i*81,906+398*i,.52,.215,6.15)
            c.bed(.104,.644,.09,441,4371,.08,.48)
        elif i==2:
            c.hit(.015,.91,175,1.4)
            c.bed(.04,1.21,.253,271,9084,.025,.63)
            c.bed(.081,.82,.26,73,470,.042,.52)
        else:
            c.tone(.01,.67,.234,635+i*43,135,.53,.015,31)
            c.bed(.035,.91,.237,260,4411,.105,.417,11)
            c.bed(.087,.77,.143,1321,8710,.035,.286,14)
            if i==3:c.tone(.16,.94,.178,495,478,.431,.041)
        c.emit(name)


if __name__=="__main__":
    fixture()
    stations()
    transients()
    print(f"{len(list(ROOT.glob('*.wav')))} machine and flight cues")
