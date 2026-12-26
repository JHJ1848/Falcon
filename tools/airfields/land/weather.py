"""Tileable field data at three octaves of surface pitting and capillary leaks.

The four channels are runoff, an uncorrelated weather mask, and the X/Y
components of the pitted normal. The shader supplies actual material scales.
"""
from io import BytesIO
import numpy as np
from scipy.ndimage import gaussian_filter
from PIL import Image
from fabricate import GAME


def finish_map():
    rng = np.random.default_rng(846132)
    n = 512

    def layer(width):
        fine = rng.standard_normal((n,n))
        smooth = gaussian_filter(fine,width,mode="wrap")
        return smooth/max(smooth.std(),1.e-8)

    def field(v):
        return np.clip(.5+.22*v,0.,1.)

    blotch = layer(48.)*.53+layer(17.)*.49+layer(5.)*.39+layer(1.74)*.34+layer(.33)*.26
    runoff = layer((22.,.92))*.47+layer((63.,2.92))*.44+layer((67.,8.71))*.32
    runoff += layer((5.46,.58))*.39+layer(.61)*.29+layer((73.,21.))* .33
    pits = np.maximum(0.,layer(1.46)-1.44)*1.42
    cement = layer(.67)*.128+layer(1.38)*.185+layer(3.61)*.26+layer(9.7)*.31
    h = cement-.41*pits+.048*runoff
    relief = [(np.roll(h,1,axis=i)-np.roll(h,-1,axis=i))*.60 for i in (1,0)]
    norm = np.sqrt(1.+relief[0]**2+relief[1]**2)
    data = np.stack([field(runoff),field(blotch),.5+.5*relief[0]/norm,.5+.5*relief[1]/norm],axis=2)
    output = GAME/"runoff.png"
    b = BytesIO()
    Image.fromarray(np.round(data*255).astype("u1")).save(b,format="PNG")
    if not output.exists() or output.read_bytes()!=b.getvalue():
        output.write_bytes(b.getvalue())
    print(f"{output.name:18} {len(b.getvalue())/1.e6:6.2f} MB  {n} x {n} RGBA")
    return output
