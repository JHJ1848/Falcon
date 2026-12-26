"""Jacket platform, sea rescue craft and the coastal interferometer."""
from math import cos, sin

import numpy as np

from fittings import (TAU, cylinder, dish, ladder, lattice, rail, ring, service,
                      stairs, truss, tubes)
from foundry import Site, UP, rx, ry, rz, toward, unit


def platform():
    s=Site("kestrel")
    # Four piles sunk below the surveyed seabed, orthogonal K-bracing
    # through the splash zone and two levels of load-spreading girders.
    for x in (-21.,21.):
        for z in (-21.,21.):
            core="CorePile"+str(int((x>0)*2+(z>0)))
            s.p("Drum",(x,1.,z),(4.9,47.,4.9),"oxide",core)
            s.p("Rod",(x,12.,z),(5.04,20.,5.04),"hazard",core)
            for y in (2.,7.7,18.1,22.1):
                s.p("Rod",(x,y,z),(5.61,.71,5.61),"steel", "Plant")
            s.p("Foot",(x,21.7,z),(8.9,5.,8.9),"ochre",core,rx(180))
            s.p("Deck",(x,5.,z),(8.4,.47,8.4),"alloy")
            s.p("Web",(x,3.77,z+np.sign(z)*3.21),(4.6,2.17,.41),"rubber")
            ladder(s,(x+2.96,-.42,z+np.sign(z)*3.24),21.)
            for delta in (-1.86,1.86):
                s.bar((x+delta,1.7,z+np.sign(z)*3.47),(x+delta,5.11,z+np.sign(z)*3.47),.52,"rubber")
    for i in range(4):
        axes=ry(i*90.)
        a=axes@np.array((-21.,0.,21.))
        b=axes@np.array((21.,0.,21.))
        group="CoreTie"+str(i)
        top=(a+b)*.5+UP*21.7
        for p in (a,b):
            s.bar(p+UP*1.9,top,1.51,"hazard",group)
            s.bar(p+UP*20.,p*.68+np.array((0,7,0))+(a+b-p)*.32,1.08,"ochre",group)
        s.bar(a+UP*7.,b+UP*7.,1.14,"hazard",group)
        s.bar(a+UP*20.5,b+UP*20.5,1.49,"hazard",group)
        truss(s,a*1.34+UP*23.27,b*1.34+UP*23.27,2.6,2.4,"ochre",9)
        rail(s,axes@(-27.,25.7,33.5),axes@(27.,25.7,33.5))
    for x in np.arange(-28,29,7.):
        s.p("Isection",(x,23.5,0.),(.97,2.38,62.),"steel","Plant")
    for z in np.arange(-28,29,7.):
        s.p("Isection",(0.,23.5,z),(1.14,2.38,62.),"steel","Plant",ry(90.))
    s.p("Deck",(0.,25.,0.),(68.,1.5,68.),"steel","CoreDeck")
    s.p("Deck",(0.,25.71,0.),(67.7,.18,67.7),"navy","CoreDeck")
    # Tapered drilling tower, drill string, crown block and aft utility crane.
    x,z=-6.,-9.
    for i in range(7):
        y=25.79+i*7.3
        r0=8.3-.85*i
        r1=r0-.85
        mid=np.array((x,y,z))
        for j in range(4):
            local=ry(j*90.)
            a=mid+local@(-r0,0,r0)
            b=mid+local@(r0,0,r0)
            c=mid+local@(-r1,7.3,r1)
            d=mid+local@(r1,7.3,r1)
            col="ember" if i%3==0 else "paint"
            s.bar(a,c,.64,col,"CoreDerrick")
            s.bar(a,b,.43,col,"CoreDerrick")
            s.bar(a,d,.28,col,"CoreDerrick")
            s.bar(b,c,.29,col,"CoreDerrick")
        if i in (0,3,6):
            s.p("Deck",(x,y+.48,z),(2*r0+2.8,.47,2*r0+2.8),"alloy","CoreDerrick")
            for j in range(4):
                mat=ry(j*90.)
                rail(s,mid+mat@(-r0,.71,r0+1.1),mid+mat@(r0,.71,r0+1.1))
    s.p("Well",(x,28.8,z),(6.4,5.7,6.4),"hazard","CoreDerrick")
    s.p("Rod",(x,53.5,z),(.74,48.,.74),"iron","CoreDerrick")
    for i in (-1.,1.):
        s.bar((x+i,31.,z+1.),(x+i,77.,z+1.),.14,"wire")
    s.p("Armor",(x,77.7,z),(6.5,2.2,6.5),"ember","CoreDerrick")
    s.p("Rod",(x,79.1,z),(.88,.74,.88),"red","Frame")
    service(s,(17.6,25.80,-14.),(19.,10.6,29.),"unit","CorePower")
    s.p("Web",(17.6,34.32,.59),(17.8,1.78,.19),"glass")
    for i in range(6):
        s.p("Web",(10.3+i*2.8,34.32,.74),(.19,1.88,.18),"paint","Trim")
    stairs(s,(7.13,25.8,-2.),(7.13,36.43,-16.))
    for i in range(4):
        cylinder(s,(-23.,25.79,13.-i*9.2),7.8,6.74,"alloy","CoreSeparators")
        tubes(s,[(-22.,31.71,13.-i*9.2),(-16.,31.71,13.-i*9.2),
                 (-16.,28.39,13.-i*9.2),(-11.,28.39,13.-i*9.2)],1.11,"teal")
    for i in range(5):
        tubes(s,[(-18.+i*1.5,28.,-23.),(-18.+i*1.5,27.,21.4-i*.89),
                 (11.,27.,21.4-i*.89),(11.,31.,21.4-i*.89)],.58,
              ("ochre","alloy","fog","steel","hazard")[i])
    crane=np.array((-20.,32.,21.))
    s.p("Well",crane-UP*3.,(5.7,6.8,5.7),"hazard","CoreCrane")
    s.p("Armor",crane,(6.1,3.2,5.9),"ochre","CoreCrane")
    s.p("Armor",crane+(2.,2.,1.),(2.2,2.43,2.41),"glass","Plant")
    jib=crane+np.array((-16.,22.8,21.4))
    truss(s,crane,jib,2.2,2.1,"hazard",10,group="CoreCrane")
    heel=crane+np.array((.7,11.2,-3.8))
    for side in (-1.,1.):
        s.bar(crane+(2.*side,0.,0.),heel,.53,"hazard","CoreCrane")
        s.bar(heel+(side*.14,0.,0.),jib,.087,"wire")
        s.bar(jib+(side*.23,0.,0.),jib-UP*14.,.061,"wire")
    s.p("Well",jib-UP*14.,(1.1,1.4,1.1),"hazard")
    # Cantilevered helideck with an actual round recess, lamp trough,
    # H marking, access stairs and under-deck diagonal tube struts.
    c=np.array((21.,39.,21.))
    for i in range(8):
        v=ry(45*i)@np.array((1.,0.,0.))
        end=c+v*15.-UP*1.2
        base=c+v*6.-UP*13.6
        s.bar(base,end,1.04,"hazard","CoreWalk")
        s.bar(base,c-UP*2.,.81,"steel","CoreWalk")
    s.p("Rod",c-UP*.96,(34.6,1.7,34.6),"ochre","CoreWalk")
    s.p("Rod",c,(34.,.38,34.),"teal","CoreWalk")
    s.p("Rim",c+UP*.185,(25.9,.082,25.9),"hazard","Frame")
    for x in (-3.,3.):
        s.p("Web",c+(x,.23,0.),(1.64,.078,11.2),"enamel","Frame")
    s.p("Web",c+(0.,.23,0.),(5.1,.075,1.61),"enamel","Frame")
    for i in range(16):
        pt=c+ry(22.5*i)@(15.7,.29,0.)
        s.p("Rod",pt,(.49,.28,.49),"nav","Frame")
    stairs(s,(1.,25.76,7.),(7.6,39.,20.),2.)
    return s


def receiver():
    s=Site("receiver")
    s.p("Deck",(-1.,-.15,-3.),(200.,.97,113.),"pad","CoreYard")
    for i,(x,z,d,az,el) in enumerate([(-8.,0.,67.,23.,34.),(-73.,-26.,29.,73.,26.),(63.,-26.,30.,44.,39.)]):
        group="CoreAxis"+str(i)
        y=d*.54+1.8
        p=np.array((x,y,z))
        s.p("Foot",(x,.61,z),(d*.84,1.3,d*.84),"darkpad",group)
        s.p("Foot",(x,d*.12+.69,z),(d*.426,d*.24,d*.426),"pad",group)
        s.p("Drum",(x,d*.231+.7,z),(d*.446,d*.064,d*.446),"lichen",group)
        s.p("Band",(x,d*.214+.77,z),(d*.475,.68,d*.475),"steel","Plant")
        for side in (-1.,1.):
            axle=ry(az)@np.array((d*.21*side,0.,0.))
            top=p+axle
            base=p+axle*.62-UP*d*.28
            truss(s,base,top,d*.062,d*.083,"unit",5,group=group)
            s.bar(top,p,d*.057,"steel",group)
            s.bar(top,top+axle*.13,d*.083,"ochre",group)
        dish(s,p,d,az,el,"CoreReflector"+str(i))
        for j in range(15):
            v=ry(j*24.)@np.array((d*.23,0.,0.))
            s.p("Drill",(x,d*.26+1.27,z)+v,(.54,.54,.54),"iron","Trim")
    service(s,(-68.,.36,23.),(29.,8.7,22.),"teal","CoreStation")
    for j in range(3):
        tubes(s,[(-68.,3.1,18.+j*1.8),(-43.,3.1,18.+j*1.8),
                 (-43.,3.1,-j*1.7),(-15.,3.1,-j*1.7)],.82,"alum")
    lattice(s,(73.,29.,32.),floor=.36)
    for x in (-88.,-75.,-61.,-46.,-31.,-16.,-1.,14.,29.,44.,59.,74.,89.):
        s.p("Rod",(x,.61,51.),(.66,.63,.66),"lane","Frame")
    for j,x in enumerate((39.,53.)):
        s.p("Drum",(x,4.,24.),(11.,9.,11.),"navy","CoreDrums")
        s.p("Globe",(x,10.,24.),(13.2,14.,13.2),"enamel","CoreDrums")
        s.p("Band",(x,10.,24.),(13.6,1.04,13.6),"ochre","Plant")
    # The wind mast is anchored on three separate stays. A tight footprint
    # prevents the wires cutting across the line between receiver heads.
    x,z=21.,-42.
    truss(s,(x,0.,z),(x,65.,z),1.78,1.78,"ember",15,group="CoreAerial")
    for i in range(3):
        foot=ry(120*i+24.)@(16.,0.,0.)+np.array((x,1.,z))
        s.p("Armor",foot,(2.2,2.,2.2),"darkpad")
        s.bar(foot,(x,43.,z),.156,"wire","CoreAerial")
    s.p("Rod",(x,65.6,z),(.94,1.,.94),"red","Frame")
    return s


def raft():
    s=Site("raft")
    s.p("Rod",(0.,-.26,0.),(6.2,.54,6.2),"rubber")
    s.p("Float",(0.,.09,0.),(7.8,7.8,7.8),"signal")
    s.p("Canopy",(0.,.51,0.),(5.7,4.72,5.7),"ochre")
    for i in range(8):
        angle=ry(45.*i)
        b=angle@(3.,.72,0.)
        e=angle@(1.75,2.44,0.)
        s.bar(b,e,.23,"paint")
        s.bar(e,(0.,2.83,0.),.19,"paint")
        s.p("Armor",angle@(3.02,1.,0.),(.98,.16,.4),"enamel",axes=angle)
    s.p("Rod",(0.,3.43,0.),(.22,1.4,.22),"wire")
    s.p("Drum",(0.,4.24,0.),(.72,.56,.72),"red")
    return s
