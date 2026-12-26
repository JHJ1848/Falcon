"""Snow shed with a flyable barrel and polar sounding station."""
from math import cos, pi, sin

import numpy as np

from fittings import (TAU, cylinder, dish, ladder, lattice, rail, ring, service,
                      stairs, truss, tubes)
from foundry import Site, UP, rx, ry, rz, toward
from stone import ice_cut


def gallery():
    s=Site("pass")
    ice_cut(s)
    # The bore is 210 m between outside faces. The roof, abutments and
    # physical side walls use the same Bob profiles as collision.
    s.p("Arch",(0.,0.,0.),(1.,1.,202.),"darkpad","CoreBarrel")
    s.p("Slab",(0.,-.61,0.),(63.,1.56,218.),"darkpad","CoreBed")
    for sign in (-1.,1.):
        s.p("Portal",(0.,0.,sign*101.),(1.,1.,8.),"pad","CoreMouth"+str(int(sign>0)))
        s.p("Arch",(0.,0.,sign*105.),(.989,.992,1.32),"alloy","CoreMouth"+str(int(sign>0)))
        s.p("Arch",(0.,0.,sign*105.63),(.983,.992,.62),"hazard","Plant")
        s.p("Arch",(0.,0.,sign*105.94),(.961,.978,.49),"navy","Plant")
        # Channel drains, protective curb, embedded trench lights.
        s.p("Web",(sign*28.8,.33,0.),(.86,.29,210.),"black","CoreBed")
        s.p("Web",(sign*27.1,.29,0.),(.52,.088,210.),"hazard","Plant")
        s.p("Revet",(sign*30.84,1.2,0.),(2.38,2.25,210.),"pad","CoreCurb")
        for i in range(20):
            z=-97.+10.*i
            s.p("Isection",(sign*31.64,9.7,z),(.71,.88,15.1),"steel","Plant",rx(90.))
            s.p("Web",(sign*30.71,10.6,z),(1.54,.48,6.44),"iron","Plant")
            s.p("Web",(sign*29.91,10.62,z),(.16,.31,4.97),"nav","Frame")
            s.p("Web",(sign*29.82,1.44,z),(.23,.44,3.2),"lane","Frame")
            for k in range(4):
                s.p("Web",(sign*28.8,.5,z+1.8*k),(.92,.09,.16),"steel","Trim")
        for h in (3.,4.6,14.7):
            s.bar((sign*31.11,h,-97.),(sign*31.11,h,97.),.47,"alloy" if h<14. else "ochre")
        for h in (3.,5.1,7.2,9.3,11.4,13.5,15.6):
            s.p("Web",(sign*34.8,h,106.4),(4.2,.89,.46),"ochre","Plant",rz(26.*sign))
            s.p("Web",(sign*34.8,h,-106.4),(4.2,.89,.46),"ochre","Plant",rz(26.*sign))
        for side in (-1.,1.):
            z=106.26*side
            s.p("Isection",(sign*37.6,18.,z),(1.9,1.84,34.),"steel","CoreDoorpost",rx(90.))
            # Buttresses step down into the scree instead of a vertical seam.
            for i in range(7):
                h=31.-3.95*i
                x=sign*(41.6+i*7.)
                s.p("Revet",(x,h*.5,side*(94.+i*1.7)),(10.,h,24.),"pad","CoreBelow")
                s.p("Web",(x,h+.21,side*(94.+i*1.7)),(5.83,.51,24.3),"snow","Plant")
                s.p("Isection",(x,h*.45,side*(106.+i*1.7)),(.82,1.2,h*.91),"navy","Plant",rx(90.))
            for h in (5.,19.,28.):
                s.p("Rod",(sign*36.3,h,107.16*side),(.85,.65,.85),"lane","Frame",rx(90.))
            s.p("Web",(sign*27.,40.2,z),(.5,.84,6.),"iron","Plant",ry(90.))
            s.p("Web",(sign*27.,40.21,107.*side),(.43,.44,5.6),"nav","Frame",ry(90.))
            for i in range(8):
                landing_z=side*(124.+19.*i)
                s.p("Revet",(sign*27.,.4,landing_z),(1.48,1.1,2.06),"alloy","Plant")
                s.p("Web",(sign*27.,1.06,landing_z),(.92,.31,1.93),"lane","Frame")
        # Maintenance gallery above each opening, snow fences and beacons.
        s.p("Isection",(0.,48.2,sign*105.43),(2.3,1.66,45.),"iron","Plant",ry(90.))
        s.p("Web",(0.,49.25,sign*105.36),(46.,.62,3.1),"snow","Plant")
        rail(s,(-22.,49.56,sign*106.71),(22.,49.56,sign*106.71),"hazard")
        for x in (-21.,0.,21.):
            s.p("Wall",(x,46.,sign*105.44),(1.71,4.46,1.05),"steel","Plant")
            s.p("Web",(x,46.,sign*106.04),(1.04,3.83,.44),"nav","Frame")
        for x in (-34.,34.):
            s.p("Rod",(x,37.74,sign*101.),(.32,7.,.32),"oxide","Plant")
            s.p("Rod",(x,41.61,sign*101.),(.8,.76,.8),"red","Frame")
    for i in range(-7,8):
        z=13.28*i
        s.p("Arch",(0.,0.,z),(.986,.984,.65),"steel","Plant")
        s.p("Web",(0.,41.98,z),(14.5,.81,2.16),"iron","Plant")
        s.p("Web",(0.,41.49,z),(12.81,.26,1.25),"lane","Frame")
        for side in (-1.,1.):
            for k in range(3):
                a=pi*.5+(k+1.)*.31*side
                c=(31.7*cos(a),17.+25.48*sin(a),z)
                s.p("Web",c,(1.04,.49,.84),"alum","Plant",rz(a*180./pi-90.))
    # Side shelters and the avalanche instrument stay clear of the bore.
    service(s,(113.,.1,215.),(21.,6.8,23.),"slate","CorePassShelter",True)
    tubes(s,[(111.,4.,216.),(99.,4.,216.),(99.,4.,134.),(82.,4.,134.)],.72,"ochre")
    lattice(s,(136.,21.,211.),"CoreWarning","ochre",False)
    s.split_bore(("CoreBarrel", "CoreCurb", "CoreBelow", "CoreMouth0",
                  "CoreMouth1", "CoreDoorpost"),
                 ("CoreWestWall", "CoreCeiling", "CoreEastWall"))
    s.split_bore(("RockSpine",), ("RockLeeward", "RockRoof", "RockWindward"))
    return s


def summit():
    s=Site("summit")
    s.p("Deck",(0.,-.76,0.),(176.,2.19,115.),"pad","CorePlinth")
    s.p("Deck",(0.,.28,0.),(175.7,.24,114.71),"snow","Plant")
    c=np.array((0.,0.,-4.))
    # Twelve-sided observing tower, winterized ring corridor, service
    # trusses, polar dome and split rotating telescope slit.
    s.p("Foot",c+UP*8.,(48.,16.,48.),"slate","CoreDrum")
    s.p("Drum",c+UP*19.8,(39.,9.,39.),"paint","CoreDrum")
    s.p("Band",c+UP*15.36,(42.8,2.96,42.8),"ochre","CoreDrum")
    s.p("Rod",c+UP*23.68,(44.,1.74,44.),"steel","CoreDrum")
    s.p("Drum",c+UP*25.73,(37.,4.11,37.),"navy","CoreDrum")
    for i in range(12):
        mat=ry(i*30.)
        s.p("Web",c+mat@(0.,19.9,19.59),(9.66,3.94,.47),"glass","Plant",mat)
        s.p("Isection",c+mat@(5.,10.7,20.8),(1.81,1.75,21.4),"alum","Plant",mat@rx(80.))
        rail(s,c+mat@(-5.3,24.59,20.21),c+mat@(5.3,24.59,20.21),"ochre")
        s.p("Web",c+mat@(0.,17.96,19.91),(5.16,.22,.31),"lane","Plant",mat)
    s.p("Canopy",c+UP*27.,(38.73,39.27,38.73),"enamel","CoreCap")
    for i in range(16):
        for a,b in zip((0.,.35,.7,1.05),( .35,.7,1.05,1.4)):
            def vertex(t):
                return c+ry(i*22.5)@(19.61*cos(t),27.+19.41*sin(t),0.)
            s.bar(vertex(a),vertex(b),.32,"alloy")
    for h,r in ((30.,19.41),(39.,15.78),(44.,9.18)):
        ring(s,c+UP*h,r,.27,"alloy",n=32)
    # External spectrometer and sunshade. The instrument train is aligned
    # to the same sightline from the pedestal through each aperture.
    axis=ry(-37.)@rx(43.)
    ray=axis[:,1]
    s.p("Well",c+UP*27.+ray*19.,(11.5,6.44,11.5),"steel","CoreCap",axis)
    s.p("Vent",c+UP*27.+ray*23.,(7.74,5.7,7.74),"ochre","CoreCap",axis)
    s.p("Drum",c+UP*27.+ray*24.71,(6.74,.8,6.74),"frost","Plant",axis)
    # Inclined telemetry relay on a separate trussed platform.
    mast=np.array((55.,0.,-23.))
    s.p("Foot",mast+UP*4.,(19.,8.,19.),"pad","CoreDish")
    truss(s,mast+UP*8.,mast+UP*19.,9.,9.,"unit",4,group="CoreDish")
    s.p("Well",mast+UP*19.,(13.,5.,13.),"slate","CoreDish")
    dish(s,mast+UP*22.,26.,141.,55.)
    lattice(s,(-59.,32.,28.),floor=.4)
    service(s,(-58.,.4,-17.),(35.,10.8,32.),"ochre","CoreLab",True)
    service(s,(55.,.4,27.),(30.,8.8,25.),"slate","CoreShelter",True)
    s.p("Roof",(-31.,3.47,-10.),(23.4,6.03,7.8),"unit","CoreConnector")
    for i in range(8):
        s.p("Web",(-39.5+i*2.6,3.81,-5.89),(1.95,2.26,.48),"glass","Plant")
    stairs(s,(28.,.43,22.),(0.,24.51,16.94),1.86)
    for y in (3.8,5.):
        tubes(s,[(40.,y,27.),(9.6,y,27.),(9.6,y,9.)],.66,"ochre")
    for i in range(3):
        cylinder(s,(-77.+i*10.,.43,-42.),10.,8.19,"unit","CoreOxygen")
    for i in range(16):
        s.p("Rod",(-73.+i*10.,.71,49.),(.72,.84,.72),"nav","Frame")
    # The moored radiosonde berth has no aircraft landing markings.
    s.p("Rod",(-24.,.6,33.),(24.,.54,24.),"slate","CorePad")
    s.p("Band",(-24.,.94,33.),(18.,.23,18.),"hazard","Frame")
    for i in range(6):
        q=np.array((-24.,1.17,33.))+ry(60.*i)@(9.,0.,0.)
        s.p("Well",q,(.85,.96,.85),"alloy","Plant")
    return s


def balloon():
    s=Site("balloon")
    s.p("Envelope",(0.,28.,0.),(14.,18.7,14.),"enamel")
    s.p("Rim",(0.,28.6,0.),(14.28,.91,14.28),"ochre")
    s.p("Well",(0.,19.,0.),(2.09,2.44,2.09),"hazard")
    s.bar((0.,18.3,0.),(0.,3.4,0.),.109,"wire")
    for i in range(6):
        mat=ry(i*60.)
        s.bar((0.,18.3,0.),mat@(5.63,24.16,0.),.086,"oxide")
        s.bar((0.,3.4,0.),mat@(1.04,.87,0.),.076,"iron")
    s.p("Armor",(0.,0.,0.),(1.7,1.84,1.7),"signal")
    s.p("Web",(0.,.01,0.),(1.79,.44,1.79),"steel")
    s.p("Vent",(0.,-1.21,0.),(1.1,.73,1.1),"iron",axes=rx(180.))
    s.p("Drum",(0.,-1.69,0.),(.89,.21,.89),"nav")
    return s
