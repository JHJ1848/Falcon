"""Abandoned field and a hardened supply depot in the red-rock basin."""
from math import cos, sin

import numpy as np

from fittings import (TAU, cylinder, ladder, lattice, rail, ring, service,
                      stairs, truss, tubes)
from foundry import Site, UP, rx, ry, rz
from stone import mesa


def hangar(s,x,z,broken,side):
    group="CoreShelter"+str(side)
    y=.212
    s.p("Slab",(x,-.16,z),(44.,.74,58.),"pad",group)
    for k in range(9):
        zz=z+6.*(k-4)
        steel="oxide" if broken else "steel"
        s.p("Shed",(x,y,zz),(1.,1.,.56),steel,group)
        if k==8:
            continue
        if broken and k in [1,2,4,6]:
            continue
        s.p("Shed",(x,y,zz+3.),(.987,.982,5.91),"lichen" if k%3==0 else "burnt",group)
        for j in range(1,4):
            s.p("Shed",(x,y,zz+j*1.49),(1.001,1.001,.135),"rust","Plant")
    for off,h in [(-19.41,7.),(-14.2,14.),(-7.9,16.2),(0.,17.15),(7.9,16.2),(14.2,14.),(19.41,7.)]:
        s.p("Isection",(x+off,h+y,z),(.26,.54,49.4),"oxide","Plant")
        if abs(off)>18.:
            for i in range(8):
                a=(x+off,y+1.,z-24.+6.*i)
                b=(x+off,y+7.,z-18.+6.*i)
                s.bar(a,b,.17,"rust","Plant")
    s.p("Wall",(x,6.49,z-23.44),(38.,13.,.7),"sand",group)
    for sign in (-1.,1.):
        x0=x+sign*(15.7 if broken else 11.1)
        w=6.5 if broken else 16.
        s.p("Deck",(x0,4.74,z+24.3),(w,9.1,.64),"oxide",group)
        for j in range(9):
            s.p("Web",(x0+w*(j-4)*.105,4.74,z+24.72),(.1,8.88,.19),"rust","Trim")
        s.p("Web",(x0,8.09,z+24.89),(.88*w,.51,.16),"black","Plant")
    for j in range(3):
        cylinder(s,(x-13.+j*4.,.23,z-11.),3.35,2.56,"rust")
    s.p("Isection",(x,9.52,z+24.63),(.67,.66,38.),"steel","Plant",ry(90))
    s.p("Isection",(x,.31,z+24.63),(.3,.27,39.),"steel","Plant",ry(90))


def field():
    s=Site("strip")
    rng=np.random.default_rng(2158)
    s.p("Slab",(0.,-.49,0.),(78.,1.31,528.),"tarmac","CoreRunway")
    # Dog-leg taxiway leading to two stripped hangars, with concrete tracks
    # split by old service trenches. Crosses designate a closed runway.
    for side in (-1.,1.):
        s.p("Slab",(side*74.,-.25,0.),(69.,.78,337.),"pad","CoreApron")
        for z in (-191.,191.):
            s.p("Slab",(side*54.,-.24,z),(21.,.75,67.),"tarmac","CoreApron",ry(-44.*side*np.sign(z)))
        for i in range(-13,14):
            if i in (-8,3,7): continue
            s.p("Web",(side*35.2,.20,i*19.2),(.56,.059,19.1),"strip","Frame")
        for i in range(-10,11):
            if rng.random()>.32:
                s.p("Foot",(side*37.6,.49,i*25.),(.73,.67,.73),"oxide","Plant")
        for z in (-223.,223.):
            s.p("Web",(0.,.252+.016*side,z),(3.6,.16,43.),"strip","Frame",ry(48.*side))
    for i in range(-6,7):
        if i not in (-4,4):
            s.p("Web",(0.,.215,i*29.),(1.48,.079,15.7),"strip","Frame")
    for z in (-180.,180.):
        for x in (-27.,-21.,-15.,15.,21.,27.):
            s.p("Web",(x,.209,z),(3.35,.082,13.6),"strip","Frame")
    for n in range(75):
        # Wind-blown broken joins and dark tar splices.
        x=rng.uniform(-34.,34.)
        z=rng.uniform(-253.,253.)
        for k in range(rng.integers(1,5)):
            b=(x+rng.uniform(-3.5,3.5),.183,z+rng.uniform(1.,4.6))
            s.bar((x,.183,z),b,.139,"burnt","Trim","Web")
            x,_,z=b
    hangar(s,-88.,-114.,True,0)
    hangar(s,-88.,-34.,False,1)
    hangar(s,88.,-108.,True,2)
    # Radial air-traffic cabin. Some window bays have lost their glass.
    x,z=81.,72.
    s.p("Deck",(x,.2,z),(27.,1.31,26.),"darkpad","CoreOldTower")
    s.p("Foot",(x,10.,z),(10.,20.,10.),"sand","CoreOldTower")
    for h in (4.,12.,18.9):
        s.p("Band",(x,h,z),(10.35-h*.094,.71,10.35-h*.094),"rust","Plant")
    s.p("Rod",(x,20.,z),(15.4,1.07,15.4),"oxide","CoreOldTower")
    s.p("Rod",(x,21.2,z),(11.07,2.22,11.07),"lichen","CoreOldTower")
    s.p("Foot",(x,25.86,z),(15.2,1.48,15.2),"darkpad","CoreOldTower")
    for i in range(8):
        axes=ry(45.*i)
        p=np.array((x,23.72,z))
        if i not in (0,3,7):
            s.p("Web",p+axes@(0.,0.,5.6),(4.74,3.19,.24),"glass","CoreOldTower",axes@rx(19.))
        s.p("Web",p+axes@(2.37,0.,5.6),(.27,3.81,.42),"oxide","CoreOldTower",axes@rx(19.))
        rail(s,p+axes@(-2.91,-3.19,7.04),p+axes@(2.91,-3.19,7.04),"rust")
    ladder(s,(x,0.,z+5.19),20.1,"rust")
    s.p("Rod",(x,29.,z),(.43,5.7,.43),"rust","CoreOldTower")
    s.bar((x,30.,z),(x+6.,33.,z+3.),.24,"oxide","CoreOldTower")
    lattice(s,(-89.,19.,114.),"CoreDisused","rust",radar=False)
    for i in range(5):
        cylinder(s,(68.+i*7.,.15,-27.),7.2,5.7,("oxide","lichen","rust")[i%3],"CoreOldFuel")
    tubes(s,[(97.,3.,-27.),(97.,3.,-18.),(67.,3.,-18.),(67.,.23,-18.)],.71,"oxide")
    service(s,(-87.,.16,49.),(24.,7.,17.),"burnt","CoreMaintenance")
    # Eroded earth berms and detached roof plates stay off the circuit.
    for sign in (-1.,1.):
        for j in range(9):
            p=(sign*rng.uniform(116.,135.), .91, (j-4)*29.)
            s.p("Revet",p,(rng.uniform(4.,13.),rng.uniform(3.,6.),rng.uniform(18.,31.)),
                "sand","CoreBerms",ry(rng.uniform(-21.,21.)))
    for i in range(9):
        s.p("Armor",(-84.+i*3.,.41,-83.+6.*sin(i)),(2.61,.18,5.71),
            "oxide","Plant",ry(21.*i)@rz(11.*sin(i)))
    return s


def depot():
    s=Site("vault")
    mesa(s)
    # The armored closure sits inside the rock reveal, looking over a
    # 95 m clear drop circle. The forecourt is intentionally unobstructed.
    s.p("Deck",(0.,-.67,-1.),(216.,1.71,166.),"sand","CoreApron")
    s.p("Portal",(0.,.2,-55.),(.91,.84,25.),"darkpad","CorePortal")
    s.p("Portal",(0.,.22,-43.6),(.93,.861,3.13),"pad","CorePortal")
    s.p("Portal",(0.,.22,-42.2),(.91,.844,1.25),"lichen","CorePortal")
    s.p("Wall",(0.,15.5,-56.),(62.,31.,4.),"iron","CoreBlastDoor")
    s.p("Wall",(0.,28.4,-55.),(48.,14.4,4.),"steel","CoreBlastDoor")
    for sign in (-1.,1.):
        s.p("Wall",(sign*14.,13.6,-51.),(27.6,27.,3.26),"leaf","CoreBlastDoor")
        s.p("Web",(sign*14.,26.86,-49.23),(27.8,.93,.52),"hazard","Plant")
        s.p("Deck",(sign*.6,13.56,-48.93),(1.1,27.2,1.1),"iron","Plant")
        for i in range(7):
            y=2.+i*3.54
            s.p("Isection",(sign*14.,y,-49.1),(.96,.61,27.34),"steel","Plant",ry(90))
            for x in (3.,9.,17.,25.):
                s.p("Drill",(x*sign,y,-48.56),(.29,.27,.29),"alloy","Trim",rx(90))
        for k in range(3):
            x=sign*(35.+k*6.)
            s.p("Revet",(x,9.9,-54.),(8.,20.,22.),"pad","CoreAbutment")
            s.p("Isection",(x,18.93,-51.),(2.5,1.86,21.),"iron")
            s.p("Web",(x,19.31,-40.42),(1.63,.63,.32),"lane","Frame")
        for k in (-1.,1.):
            y=13.+k*7.
            a=(sign*3.45,y,-48.11)
            b=(sign*23.1,y,-48.11)
            c=(sign*13.,y,-48.11)
            s.bar(a,c,.76,"alum")
            s.bar(c,b,1.14,"ochre")
            for p in (a,b):
                s.p("Well",p,(2.08,1.21,2.08),"steel","Plant",rx(90.))
        for x in range(18):
            s.p("Web",(sign*(1.7+1.31*x),1.9,-48.17),(.54,2.64,.28),
                "hazard","Trim",rz(22.*sign))
        s.p("Isection",(sign*14.1,.48,-46.5),(.71,.57,28.),"alloy","Plant",ry(90))
        for k in range(3):
            s.p("Web",(sign*(4.+9.*k),32.6,-50.61),(7.63,.28,.63),"lane","Frame")
    # Recovery zone is cleared long before placing the side plant.
    s.p("Drum",(0.,.211,12.),(99.,.082,99.),"darkpad","CoreApron")
    s.p("Rim",(0.,.289,12.),(95.,.067,95.),"hazard","Frame")
    s.p("Rim",(0.,.298,12.),(78.,.096,78.),"paint","Frame")
    for i in range(4):
        transform=ry(i*90.)
        s.p("Web",np.array((0.,.32,12.))+transform@(0.,0.,22.),(2.4,.14,18.),"paint","Frame",transform)
    s.p("Drum",(0.,.341,12.),(11.6,.14,11.6),"ochre","Frame")
    for i in range(18):
        pt=np.array((0.,.44,12.))+ry(20.*i+5.)@(46.,0.,0.)
        s.p("Rod",pt,(.91,.44,.91),"lane","Frame")
    service(s,(75.,.21,8.),(29.,8.9,25.),"leaf","CoreControl")
    service(s,(-81.,.21,39.),(24.,8.9,28.),"lichen","CoreShelter")
    lattice(s,(-77.,29.,-11.),floor=.19)
    for i in range(4):
        cylinder(s,(61.+10.*i,.22,45.),8.2,7.9,"lichen","CoreFuel")
    tubes(s,[(61.,5.,45.),(61.,5.,52.),(97.,5.,52.),(97.,5.,5.),(86.,5.,5.)],.81,"ochre")
    for side in (-1.,1.):
        for i in range(5):
            z=-34.+i*20.4
            s.p("Revet",(side*107.,2.4,z),(4.6,5.,19.7),"sand","CoreWall")
            s.p("Web",(side*107.,5.14,z),(.96,.53,18.4),"darkpad","Plant")
        rail(s,(side*107.,5.42,-43.),(side*107.,5.42,58.),"steel")
    return s


def cargo():
    s=Site("crate")
    s.p("Armor",(0.,0.,0.),(2.55,2.17,2.55),"leaf")
    s.p("Deck",(0.,-1.07,0.),(2.82,.22,2.82),"steel")
    for i in (-.7,.7):
        s.p("Web",(i,0.,0.),(.19,2.34,2.61),"hazard")
        s.p("Web",(0.,0.,i),(2.67,2.39,.21),"lichen")
    s.p("Canopy",(0.,9.4,0.),(15.4,12.93,15.4),"ochre")
    ring(s,(0.,9.43,0.),7.7,.21,"enamel")
    for i in range(16):
        axes=ry(22.5*i)
        a=axes@(7.63,9.43,0.)
        b=axes@(5.8,13.06,0.)
        c=axes@(2.59,15.3,0.)
        s.bar(axes@(1.32,1.,0.),a,.069,"alum")
        s.bar(a,b,.137,"paint" if i%4 else "enamel")
        s.bar(b,c,.164,"paint")
        s.bar(c,(0.,15.65,0.),.154,"paint")
    return s
