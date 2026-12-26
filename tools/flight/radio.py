"""Edit dry Sound masters into radio cues and runway Foley for Godot.
Usage: python tools/flight/radio.py [directory containing the five WAVs]
Dry recordings stay in work/radio/master alongside the matching project files.
"""
from pathlib import Path
import sys

import numpy as np
from scipy.io.wavfile import read, write
from scipy.signal import butter, resample_poly, sosfilt

ROOT = Path(__file__).resolve().parents[2]
SOURCE = Path(sys.argv[1]) if len(sys.argv)>1 else ROOT/'work'/'radio'/'master'
TARGET = ROOT/'game'/'airfields'/'radio'
FILES = {
    "voicetower": "music-30s-e921f2ca91e1.wav",
    "voicewing": "music-30s-df5356d3ecf9.wav",
    "rolling": "music-8s-c221f2c23902.wav",
    "touchdown": "music-3s-1ff33ea03bc6.wav",
    "sonic": "music-4s-2c3888df5383.wav"
}
# Splits are between phrases, including their internal pauses.
CUES = {
  "voicetower": [
    [
      "launch",
      "Falcon One, cleared for takeoff."
    ],
    [
      "deck",
      "Falcon One, the deck is yours."
    ],
    [
      "climb",
      "Positive climb. Gear up."
    ],
    [
      "inbound",
      "Falcon One, cleared to land."
    ],
    [
      "landed",
      "Welcome back, Falcon."
    ],
    [
      "divert",
      "Priority landing approved."
    ],
    [
      "complete",
      "Objective complete. Good work."
    ],
    [
      "missed",
      "Mission ended. Return to base."
    ],
    [
      "supply",
      "Fuel and hydraulics checked."
    ],
    [
      "waveoff",
      "Go around, go around!"
    ]
  ],
  "voicewing": [
    [
      "join",
      "Falcon Two, joining formation."
    ],
    [
      "ready",
      "Two's in position."
    ],
    [
      "sync",
      "Steady. Hold that line."
    ],
    [
      "break",
      "Lost visual. I'll circle back."
    ],
    [
      "rotate",
      "Rotate."
    ],
    [
      "gear",
      "Check landing gear."
    ],
    [
      "stall",
      "Stall. Lower your nose."
    ],
    [
      "heat",
      "Engine temperature high."
    ],
    [
      "engine",
      "Left engine failure."
    ],
    [
      "pull",
      "Pull up. Pull up!"
    ]
  ]
}
FS = 24000

def mono(name):
    rate, x = read(SOURCE/FILES[name])
    y = x.astype(float)
    if y.ndim == 2:
        y = y.mean(axis=1)
    return resample_poly(y - y.mean(), FS, rate)

def output(name, x, scale=.87):
    x = x*scale/max(abs(x))
    write(TARGET/(name+'.wav'), FS, np.round(x*32767.).astype('<i2'))

def comms(name, x, seed):
    rng = np.random.default_rng(seed+7127)
    block = FS//100
    energy = np.std(x.reshape(-1,block),axis=1)
    voiced = np.flatnonzero(energy>max(energy)*.019)
    a,b = voiced[0],voiced[-1]
    x=x[max(0,(a-11)*block):(b+12)*block]
    radio = butter(3,[310,3950],fs=FS,btype='bandpass',output='sos')
    x=sosfilt(radio,x)
    x=np.tanh(x/np.percentile(abs(x),98.9)*1.1)
    x=np.pad(x,(1200,1850))
    t=np.arange(len(x))/FS
    edge=np.minimum(t,t[-1]-t)
    # A single close squelch, attenuated between transmissions.
    x=x+sosfilt(radio,rng.normal(size=len(t)))*(.009+.13*np.exp(-edge*88))
    x*=np.clip(edge*170,0,1)
    output(name,x)

def main():
    TARGET.mkdir(exist_ok=True,parents=True)
    for j,(speaker,cues) in enumerate(CUES.items()):
        dry=mono(speaker)
        for i,(key,_) in enumerate(cues):
            comms(key,dry[i*3*FS:(i+1)*3*FS],j*10+i)
    for key in ['rolling','touchdown','sonic']:
        y=mono(key)
        y=sosfilt(butter(2,32.,btype='highpass',fs=FS,output='sos'),y)
        if key=='rolling':
            # A constant-power overlap hides the loop boundary.
            y=y[FS//2:-FS//2]
            n=FS//3
            t=np.linspace(0.,np.pi/2,n)
            y=np.r_[y[-n:]*np.cos(t)+y[:n]*np.sin(t),y[n:-n]]
        else:
            y[:240]*=np.linspace(0.,1.,240)
            y[-2400:]*=np.linspace(1.,0.,2400)
        output(key,y,.93)

if __name__=='__main__':
    main()
