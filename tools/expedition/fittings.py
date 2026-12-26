"""Common fittings. Metres, +Y up, +Z points back toward the airfield."""
from math import ceil, cos, pi, sin

import numpy as np

from foundry import UP, rx, ry, toward, unit

TAU = 2 * pi


def rail(s, a, b, color="hazard", pitch=3.1, height=1.22, group="Trim"):
    a, b = np.array(a), np.array(b)
    n = ceil(np.linalg.norm(b-a)/pitch)
    for i in range(n+1):
        base = a + (b-a)*(i/n)
        s.bar(base, base+UP*height, .087, color, group)
    for y in (.45*height, height):
        s.bar(a+UP*y, b+UP*y, .091, color, group)


def ladder(s, base, top, color="alum", group="Trim"):
    x, y, z = base
    for off in (-.37, .37):
        s.bar((x+off,y,z), (x+off,top+.71,z), .088, color, group)
    for h in np.arange(y+.16, top, .36):
        s.bar((x-.37,h,z), (x+.37,h,z), .059, color, group)


def stairs(s, a, b, width=1.5, color="alloy"):
    """Industrial stair flight with treads, stringers and balustrades."""
    a, b = np.asarray(a), np.asarray(b)
    n = ceil(abs(b[1]-a[1])/.218)
    direction = b-a
    direction[1] = 0
    length = np.linalg.norm(direction)
    side = unit(np.cross(UP, direction))
    axes = np.stack([side, UP, unit(direction)], axis=1)
    for i in range(n):
        center = a+(b-a)*((i+.5)/n)
        s.p("Web", center, (width,.092,(length/n)*1.1), color, "Trim", axes)
    for sign in (-1., 1.):
        side_offset = side*width*.47*sign
        s.bar(a+side_offset-UP*.13, b+side_offset-UP*.13, .27, "steel", form="Web")
        rail(s, a+side_offset, b+side_offset, pitch=1.95)


def ring(s, center, radius, width, color, group="Plant", n=24, axes=np.eye(3)):
    points = [np.asarray(center)+axes@(np.array((cos(a),0.,sin(a)))*radius)
              for a in np.arange(n)*TAU/n]
    for a, b in zip(points, points[1:]+points[:1]):
        s.bar(a, b, width, color, group)


def tubes(s, route, diameter=.54, color="alloy", group="Plant"):
    """Mitred service runs with bolted radial couplings."""
    for i, (p, q) in enumerate(zip(route, route[1:])):
        a, b = np.array(p), np.array(q)
        axis = unit(b-a)
        s.bar(a-.06*diameter*axis, b+.06*diameter*axis, diameter, color, group)
        for t in (.11,.89):
            c = a+(b-a)*t
            s.bar(c-axis*.12*diameter, c+axis*.12*diameter, diameter*1.27, "steel", "Trim")
        if i > 0:
            s.p("Drill", a, (diameter*1.14,)*3, color, group, toward(axis))


def cylinder(s, bottom, height, dia, color, group="Plant"):
    """Horizontal stiffeners, bottom shoes and a capped vent."""
    p = np.asarray(bottom)
    s.p("Bin", p+UP*(height*.5), (dia,height,dia), color, group)
    for frac in (.22,.74):
        s.p("Rod", p+UP*(height*frac), (dia*1.058,.071*height,dia*1.058), "steel", "Plant")
    s.p("Vent", p+UP*(height+.082*dia), (.31*dia,.18*dia,.31*dia), "iron", "Trim")
    for sign in (-1.,1.):
        s.p("Web", p+np.array((sign*.21*dia,.057*height,0.)),
            (.16*dia,.16*height,.75*dia), "iron", "Plant")


def truss(s, a, b, width, height, color="alloy", cells=6, axes=None, group="Plant"):
    a, b = np.array(a), np.array(b)
    vec = b-a
    if axes is None:
        axes = toward(vec)
    x, z = axes[:,0]*width*.5, axes[:,2]*height*.5
    corners = [-x-z, x-z, x+z, -x+z]
    dia = min(.49, min(width,height)*.107)
    for corner in corners:
        s.bar(a+corner, b+corner, dia, color, group)
    for i in range(cells+1):
        mid = a+vec*(i/cells)
        for j in range(4):
            c0, c1 = corners[j], corners[(j+1)%4]
            if i%2:
                c0, c1 = c1, c0
            if i < cells:
                s.bar(mid+c0, mid+vec/cells+c1, dia*.53, color, group)
            s.bar(mid+c0, mid+c1, dia*.61, color, group)


def lattice(s, top, group="CoreMast", color="paint", radar=True, floor=0.):
    """Radar pedestal pivots around the exact yoke given in world.gd."""
    x, y, z = top
    s.p("Deck", (x,floor+.52,z), (8.4,1.5,8.4), "pad", group)
    s.p("Well", (x,floor+2.,z), (5.4,2.3,5.4), "steel", group)
    truss(s, (x,floor+3.,z), (x,y-1.,z), 3.4, 3.4, color, 7, group=group)
    s.p("Deck", (x,y-1.32,z), (6.75,.36,6.75), "iron", group)
    rail(s, (x-2.49,y-1.15,z+3.16), (x+2.49,y-1.15,z+3.16), height=1.)
    rail(s, (x-2.49,y-1.15,z-3.16), (x+2.49,y-1.15,z-3.16), height=1.)
    ladder(s, (x,floor+1.14,z+1.96), y-1.1)
    s.p("Rod", (x,y-.48,z), (2.54,1.25,2.54), "ochre", group)
    if not radar:
        s.p("Rod", (x,y+3.,z), (.43,6.6,.43), "iron", group)
        for h in range(1,6):
            s.bar((x-.54,y+h,z),(x+1.64,y+h,z),.13,"rust")
        s.p("Rod", (x,y+6.37,z), (.46,.25,.46), "rust")
        return
    s.p("Drum", (0,.27,0), (2.58,.61,2.58), "iron", "Rotor")
    s.p("Wall", (0,1.58,0), (1.5,2.87,1.37), "unit", "Rotor")
    s.p("Isection", (0,2.98,0), (1.13,1.26,11.), "steel", "Rotor", ry(90))
    for i in range(-6,7):
        p = np.array((i*.88,3.24,1.03-.01*i*i))
        s.p("Armor", p, (.817,3.42,.39), "navy" if i%4 else "slate", "Rotor", rx(-13))
        s.bar(p-np.array((0.,1.68,.38)), (0.,1.42,0.), .074, "alloy", "Rotor")
    for sign in (-1.,1.):
        s.bar((sign*5.71,1.61,1.09), (sign*5.71,4.93,.37), .23, "hazard", "Rotor")
    s.p("Rod", (0.,5.12,.67), (.61,.47,.61), "red", "Rotor")


def dish(s, center, diameter, azimuth, elevation, group="CoreDish"):
    """Paraboloid mesh, radially stiffened back, horn and four feed struts."""
    origin = np.array(center)
    axes = ry(azimuth) @ rx(90-elevation)
    normal = axes[:,1]
    d = diameter
    s.p("Drum", origin, (d*.168,d*.158,d*.168), "steel", group, axes)
    s.p("Parabola", origin, (d,d*.68,d), "enamel", group, axes)
    s.p("Rim", origin+normal*(d*.274), (d*1.012,d*.041,d*1.012), "alum", group, axes)
    feed = origin+normal*(d*.472)
    s.bar(feed-normal*(d*.047), feed+normal*(d*.047), d*.059, "ochre", group)
    for i in range(24):
        a=TAU*i/24
        ray = axes @ np.array((cos(a),0,sin(a)))
        edge = origin+ray*(d*.49)+normal*(d*.248)
        mid = origin+ray*(d*.312)+normal*(d*.082)
        s.bar(origin-normal*(d*.043), mid, d*.009, "alloy", "Plant")
        s.bar(mid, edge, d*.009, "alloy", "Plant")
        s.bar(mid, origin+ray*(d*.13), d*.006, "steel", "Trim")
        if i%6==0:
            s.bar(edge+normal*(d*.03), feed, d*.012, "steel", group)
    ring(s, origin+normal*(d*.075), d*.312, d*.011, "alloy", "Plant", 24, axes)


def service(s, center, size, color, group, snow=False):
    """Ribbed equipment shelter with air handlers, louvres and utility doors."""
    x, y, z = center
    w, h, length = size
    s.p("Deck", (x,y+.5,z), (w+1.1,1.3,length+1.1), "darkpad", group)
    s.p("Armor", (x,y+.5*h,z), (w,h,length), color, group)
    s.p("Deck", (x,y+h,z), (w+.61,.42,length+.61), "steel", group)
    if snow:
        s.p("Deck", (x,y+h+.25,z), (w+.43,.23,length+.42), "snow", "Plant")
    for sign in (-1.,1.):
        for off in np.linspace(-w*.42,w*.42,9):
            s.p("Web", (x+off,y+h*.49,z+(length*.5+.08)*sign),
                (.22,h*.95,.19), "steel", "Plant")
        for off in np.linspace(-length*.35,length*.35,5):
            s.p("Web", (x+(w*.5+.07)*sign,y+h*.58,z+off),
                (.19,h*.163,.146*length), "glass", "Plant")
    for i in (-1.,1.):
        loc = x+i*w*.196
        s.p("Armor", (loc,y+h+.81,z), (3.8,1.34,2.7), "fog", "Plant")
        s.p("Drum", (loc,y+h+1.51,z), (1.81,.14,1.81), "black", "Plant")
        for a in range(4):
            s.p("Web", (loc,y+h+1.6,z), (.077,.06,1.56), "alloy", "Trim", ry(a*45))
        s.p("Armor", (loc,y+2.,z+length*.5+.26), (2.4,3.83,.26), "iron", "Plant")
        for row in range(7):
            s.p("Web", (loc,y+1.3+row*.34,z+length*.5+.41),
                (2.21,.12,.187), "alloy", "Trim", rx(17.))
        s.p("Web", (loc,y+4.04,z+length*.5+.38), (1.35,.097,.12), "lane", "Plant")
