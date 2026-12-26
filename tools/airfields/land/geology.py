"""Cut-and-cover roofs, talus and a continuous carved rock bore.

Every terrain section is volumetric. Keep the throat envelope continuous
from the fascia through the tail of each chamber rather than draping a
heightfield over the opening. Width, crown and lining are in metres.
"""
from math import pi, cos, sin
import numpy as np
from fabricate import Kit, strip, SIDES, rotation


def outcrop(k, centre, rx, ry, height, seed, style="mesa", group="Mass", *, ledges=True, limit=None):
    """Irregular wind-cut profiles. Beds use shared joints over a sloping datum."""
    rng = np.random.default_rng(seed)
    n = 15 if ledges else 8
    phi = np.arange(n)*2.*pi/n + rng.uniform(-.09,.09,n)
    unit = np.stack((np.cos(phi),np.sin(phi)),axis=1)
    unit = np.sign(unit)*np.abs(unit)**rng.uniform(.52,.91)
    unit *= rng.uniform(.86,1.05,(n,1))
    lean = rng.uniform(-.16,.16,(1,2))
    dip = rng.uniform(-.082,.082,(2,1))
    c = np.asarray(centre)
    # Reverse weathered lips are slightly broader than their eroded beds.
    levels = [(0,.99),(.12,1.),(.38,.86),(.43,.9),(.56,.78),(.71,.75),
              (.743,.81),(.88,.69),(.965,.61),(1.,.39)]
    if not ledges:
        levels = [(0,.98),(.41,.92),(.89,.64),(1.,.33)]
    rings = []
    for i,(t,w) in enumerate(levels):
        xy = unit*w+rng.uniform(-.042,.042,(n,2))+lean*t
        z = np.clip(t+(xy @ dip).ravel()*min(1.,t*5.)+rng.uniform(-.011,.011,n),0.,1.15)
        ring = c+np.column_stack((xy*[rx,ry],height*z))
        if limit is not None:
            ring[:,:2] = np.clip(ring[:,:2],limit[:2],limit[2:])
        rings.append(ring)
    # Fan from the actual centre, leaving no gaps across a concave crest.
    p,f = strip(rings,False)
    p = np.vstack((p,rings[0].mean(axis=0),rings[-1].mean(axis=0)))
    top = (len(rings)-1)*n
    cap = []
    for i in range(n):
        j = (i+1)%n
        cap.extend(((j,i,len(p)-2),(top+i,top+j,len(p)-1)))
    k.mesh(p,np.vstack([f,cap]),style,group)


def mantle(k, sections, mat, fold=None):
    """Join arched longitudinal sections. Cap the crescents, never the void."""
    rings = [np.vstack((outer,inner[::-1])) for outer,inner in sections]
    p,f = strip(rings,False)
    ends = []
    n = len(rings[0])
    length = n//2
    rims = [np.arange(length)]
    if fold is not None:
        # Build a weather-rounded lip between the inner lining and the top
        # of the earthwork. A mesa has projecting beds, a snow cap softer rolls.
        rng = np.random.default_rng(fold)
        snow = mat=="drift"
        outer,inner = sections[0]
        u = np.linspace(-1.,1.,length)
        for t in (.19,.46,.69,.85):
            lip = (1.-t)*outer+t*inner
            z = np.sin(pi*t)*(1.88 if snow else 1.11)
            lip[:,2] += z*(1.-u**4)*(1.+.23*np.cos(17.*u+t*2.))
            ledge = (.11 if snow else .36)*rng.uniform(-1.,1.,length)
            lip[:,1] += np.sin(pi*t)*(ledge+.28*np.cos(u*12.+t*4.)-.61)
            lip[:,1] = np.maximum(lip[:,1],1.94)
            rims.append(np.arange(len(p),len(p)+length))
            p = np.vstack((p,lip))
    rims.append(np.arange(n-1,length-1,-1))
    for outer,inner in zip(rims,rims[1:]):
        for a,b,c,d in zip(outer,outer[1:],inner[1:],inner):
            ends.extend(((a,d,c),(a,c,b)))
    off = (len(rings)-1)*n
    for i in range(length-1):
        a,b,c,d = i,i+1,n-2-i,n-1-i
        ends.extend(((off+a,off+b,off+c),(off+a,off+c,off+d)))
    for idx in (0,-1):
        path = [r[idx] for r in rims]
        for a,b in zip(path[1:-1],path[2:]):
            ends.append((path[0],b,a) if idx==0 else (path[0],a,b))
    k.mesh(p,np.vstack([f,ends]),mat)


def vault_cap(k, ice, cx, seed):
    """Covered front, crown drainage ridge and the weather-side backslope."""
    rng = np.random.default_rng(seed)
    n = 31
    f = np.linspace(-1.,1.,n)
    u = np.abs(f)
    span = 52.7 if ice else 49.6
    # Match the exterior profile inside the concrete thickness. No exposed
    # low-poly slab at the ends and no collision through the hangar interior.
    if ice:
        profile = [(0.,19.3),(8.,18.9),(14.95,17.4),(20.4,14.95),
                   (24.,11.9),(25.6,8.3),(25.92,-.66)]
    else:
        profile = [(0.,17.52),(14.85,17.52),(22.,15.37),(26.1,11.9),(26.35,-.65)]
    a,b = np.array(profile).T
    x = np.interp(u,np.linspace(0,1,len(a)),a)*np.sign(f)
    inside = np.interp(abs(x),a,b)
    rows = []
    longitudinal = [2.,3.7,6.,10.,15.,17.4,24.,31.,36.,40.,45.,50.,53.2,54.2]
    sides = np.interp(u,[0.,.36,.55,.68,.82,.92,1.],[1.,.95,.86,.73,.49,.195,-.03])
    mean = rng.uniform(.12,.5)
    phase = rng.uniform(-pi,pi)
    for z in longitudinal:
        centre = np.sin((z-2.)/52.2*pi)
        r = span*(.928+.068*centre+rng.uniform(-.012,.012))
        radial = u * r
        ridge = (25.6 if ice else 28.5) + centre*(4.4 if ice else 14.)
        wave = np.cos(f*8.+phase+.058*z)+.41*np.sin(f*17.-z*.131)
        scale = (.64 if ice else 1.91) * (.51+centre)
        height = (ridge+wave*scale) * sides
        height[0] = height[-1] = -.72
        wobble = rng.uniform(-.33,.33,n)
        depth = z + max(0.,12.-z)*(.51 if ice else .29)
        outer = np.column_stack((cx+np.sign(f)*radial+wobble, depth+mean*wave, height))
        lining = np.column_stack((cx+x,np.full(n,z),inside))
        rows.append((outer,lining))
    mantle(k,rows,"drift" if ice else "sandstone",seed+732)
    # The rear berm closes behind the thick back wall and ties into grade.
    rows = []
    end = 73.5 if ice else 77.25
    for t in (0.,.18,.39,.54,.77,.86,1.):
        z = 53.35+(end-53.35)*t
        height = (28. if ice else 31.)*(1.-t**1.65)*sides
        height *= 1.+.038*np.cos(9.*f+phase-t*4.)
        wobble = rng.uniform(-.33,.33,n)
        height[0] = height[-1] = -.77
        outer = np.column_stack((cx+f*span*(.96-.088*t)+wobble,
                                 z+np.sin(f*13.+t)*.35,height-.22))
        lower = np.column_stack((cx+f*span*(.947-.088*t),
                                 np.full(n,z),np.full(n,-1.15)))
        rows.append((outer,lower))
    mantle(k,rows,"ice" if ice else "scree")
    # Flank stones must stay outside the clear frontage, even for snow drifts.
    for s in SIDES:
        for j in range(6):
            salt = seed+21+j+s*6
            if ice:
                outcrop(k,(cx+s*rng.uniform(35.,44.),rng.uniform(.84,41.),-.74),
                        6.2,5.,rng.uniform(3.,8.),salt,"snow","Trim",ledges=False)
            else:
                outcrop(k,(cx+s*rng.uniform(34.,42.),rng.uniform(2.4,29.),-.94),
                        5.5,5.,rng.uniform(8.,21.),salt,"scree","Trim",ledges=False)
    if not ice:
        # Scarps rise above the roof, not in front of the blast portals.
        for i in range(5):
            dx = rng.uniform(-30.,30.)
            y = rng.uniform(20.,48.)
            h = 16.+rng.uniform(6.,24.)
            outcrop(k,(cx+dx,y,20.4),rng.uniform(8.2,15.),rng.uniform(8.,15.),
                    h,seed+51+i,"mesa" if i%2 else "sandstone")
    else:
        # Three wind-carved banks, and the exposed surface of a service hatch.
        for i in range(3):
            outcrop(k,(cx+rng.uniform(-11.,11.),22.+i*11.,23.1),16.,7.,7.3+.4*i,
                    seed+71+i,"snow","Trim",ledges=False)


def build_caps(ice):
    k = Kit("PolarBerms" if ice else "MesaButtes")
    spacing = 114. if ice else 92.
    for i,x in enumerate((-spacing,0,spacing)):
        vault_cap(k,ice,x,1750+50*i)
    if not ice:
        # Interlocking spurs turn three hardstands into one cut within the mesa.
        for i,x in enumerate((-137.,-46.,46.,137.)):
            outcrop(k,(x,30.,-1.34),14.6,25.8,47.+7.*sin(i*5.1),816+i,"sandstone")
            outcrop(k,(x+2.,51.,-.91),16.2,20.4,37.+8.*sin(i*3.4),900+i,"mesa")
            outcrop(k,(x-1.,12.,-.86),9.7,16.,31.,941+i,"scree")
    else:
        # Camouflaged thermal exhausts and ice catch fencing break the skyline.
        for i,x in enumerate((-57.,57.)):
            outcrop(k,(x,38.,-.8),10.,18.,8.,1000+i,"ice",ledges=False)
            for j in range(9):
                p = (x,8.+3.75*j)
                k.block((*p,3.2),(.14,.18,6.65),"steel","Trim")
            for z in (1.5,2.25,3.,3.75,4.5,5.25,6.):
                k.block((x-.13,23.,z),(.15,30.,.41),"navy" if z<5. else "rescue","Trim")
    return k



def rock_spur(k):
    """An asymmetrical sedimentary spur with a real flight-sized aperture."""
    n = 35
    u = np.linspace(-1.,1.,n)
    profile = [(0.,31.2),(13.25,30.3),(21.8,27.1),(27.4,22.1),(29.,17.5),(29.3,-.85)]
    a,b = np.array(profile).T
    inner_x = np.interp(abs(u),np.linspace(0,1,len(a)),a)*np.sign(u)
    lower = np.interp(abs(inner_x),a,b)
    rng = np.random.default_rng(9854)
    rows = []
    for i,d in enumerate(np.linspace(2.67,191.33,41)):
        # Keep both outcrops clear of the apron and the active runway.
        x = np.where(u>0,54.*u,77.*u)+rng.uniform(-.82,.82,n)
        broad = sin(pi*i/40.)
        shoulders = np.interp(abs(u),[0.,.35,.56,.72,.85,.94,1.],[1.,.98,.91,.83,.58,.23,0.])
        peak = 42.+broad*(11.+11.*cos(.078*d)+6.*sin(.18*d))
        texture = 2.94*np.sin(u*8.+d*.14)+1.4*np.cos(u*15.-d*.066)+rng.uniform(-.8,.8,n)
        xy = x+1.38*np.sin(d*.12+u*1.7)
        h = (peak+texture)*shoulders-.83
        front = np.column_stack((xy,d+np.sin(x*.41+d*.43)*.61,h))
        void = np.column_stack((inner_x,np.full(n,d),lower))
        rows.append((front,void))
    mantle(k,rows,"sandstone")
    for i in range(16):
        x,y = rng.uniform(-32.,21.),rng.uniform(19.,175.)
        outcrop(k,(x,y,32.5),rng.uniform(12.,23.),rng.uniform(8.,18.),
                rng.uniform(17.,43.),7100+i,"scree" if i%3==0 else "mesa")
    for direction in SIDES:
        for j in range(7):
            x = direction*(44. if direction>0 else 55.)
            y = 14.+27.4*j
            outcrop(k,(x,y,-1.),7.9 if direction>0 else 14.,12.5,
                    rng.uniform(17.,39.),936+j+10*direction,"sandstone")
            for t in range(4):
                outcrop(k,(x+rng.uniform(2.,5.)*direction,y+3.2*t,-.53),3.3,5.,
                        rng.uniform(1.94,6.73),1380+47*j+t+direction,"mesa","Trim",ledges=False)


def tunnel_portal(k, rear=False):
    axes = rotation(180.) if rear else np.eye(3)
    origin = np.array([0.,194. if rear else 0.,0.])
    def loc(x,y,z):
        return origin+axes @ [x,y,z]
    def block(x,y,z,dims,mat,profile="unit",group="Trim"):
        k.block(loc(x,y,z),dims,mat,group,profile,axes)
    k.use("rock_portal",origin,"sand",axes=axes)
    points = [(25.53,.61),(25.53,20.52),(20.97,24.43),(12.74,27.36),(0.,28.42)]
    for s in SIDES:
        block(29.9*s,-.63,10.61,(5.23,1.77,21.31),"cast","wall_plug","Mass")
        block(29.9*s,-1.53,10.76,(4.11,.24,19.4),"slate","wall_plug","Mass")
        block(29.9*s,-1.75,11.21,(3.42,.29,18.01),"primer","wall_plug","Mass")
        block(29.9*s,-1.92,16.92,(3.2,.12,1.47),"rail")
        block(29.9*s,-1.93,17.94,(2.95,.13,.28),"chalk")
        k.louver(loc(29.9*s,-1.92,4.25),2.4,3.52,"steel",axes)
        block(29.9*s,-1.99,11.54,(2.73,.13,7.32),"jet")
        for j in range(4):
            for sign in SIDES:
                k.link(loc(29.9*s+sign*.96,-2.11,8.53+1.65*j),
                       loc(29.9*s,-2.11,9.27+1.65*j),.19,.31,"signal")
        for a,b in zip(points,points[1:]):
            x,z = a
            u,v = b
            k.link(loc(s*x,-.134,z),loc(s*u,-.134,v),.46,.46,"beam","Mass")
            k.link(loc(s*x,-.41,z),loc(s*u,-.41,v),.16,.18,"signal","Trim")
        for j in range(7):
            block(26.48*s,-.23,2.2+j*2.76,(.6,.38,1.16),"ivory")
            block(26.48*s,-.453,2.2+j*2.76,(.43,.08,1.),"pilot")
        for j in range(4):
            block((5.2+3.29*j)*s,-.24,31.,(2.65,.60,.84),"beam","foot")
            block((5.2+3.29*j)*s,-.562,31.,(2.43,.10,.41),"bulb")
        block(33.1*s,-.28,20.8,(1.9,.76,1.91),"beam","foot")
        k.rod(loc(33.1*s,-.28,20.8),loc(33.1*s,-.28,26.84),.14,"steel")
        k.rod(loc(33.1*s,-.28,26.84),loc(33.1*s,-.28,27.49),.21,"warn")
    block(0,-.22,31.62,(7.39,.67,4.44),"beam","foot","Mass")
    k.digits("04",loc(0.,-.615,31.6),3.33,"ivory","Mass",axes)
    block(0,-1.19,34.22,(21.25,2.57,.38),"slate","wall_plug","Mass")
    k.rail(loc(-10.4,-2.26,34.4),loc(10.4,-2.26,34.4))


def build_tunnel():
    k = Kit("Spur04")
    rock_spur(k)
    tunnel_portal(k)
    tunnel_portal(k,True)
    for i in range(8):
        k.use("rock_bore",(0,2.57+23.61*i,0),"ash",scale=(1,23.63/24.25,1))
    k.block((0.,97.,-.25),(52.,194.,.5),"asphalt")
    for s in SIDES:
        k.block((s*20.89,97.,.009),(.28,193.97,.016),"rail")
        k.block((s*22.26,97.,.009),(.15,193.97,.016),"chalk")
        k.block((s*24.68,97.,.224),(1.94,193.96,.44),"ash","Mass","wall_plug")
        k.block((s*25.45,97.,.81),(.76,193.74,1.56),"cast")
        for z in (2.31,7.98,15.61):
            k.rod((s*25.53,3.06,z),(s*25.53,190.94,z),.188,"rail" if z>9. else "steel","Trim",10)
        for j in range(26):
            y = 4.5+j*7.4
            k.block((s*23.46,y,.092),(.31,1.79,.16),"steel","Trim","foot")
            k.block((s*23.46,y,.184),(.21,1.51,.056),"star","Trim")
            k.block((s*25.61,y,6.17),(.66,.76,3.09),"jet","Trim")
            k.block((s*25.22,y,6.17),(.16,.37,2.61),"bulb","Trim")
            for z in (2.31,7.98,15.61):
                k.block((s*25.66,y,z),(.73,.22,.52),"beam","Trim")
            if j%2==0:
                k.block((s*25.63,y+1.8,12.33),(.81,2.36,1.48),"navy","Trim")
                for j2 in range(4):
                    k.block((s*25.16,y+.91+j2*.536,12.33),(.14,.26,1.22),"signal","Trim")
        for row in range(8):
            y = 10.+row*24.
            k.block((s*25.49,y,3.17),(.92,4.9,3.89),"navy","Trim","wall_plug")
            k.louver((s*24.98,y,3.55),3.92,1.91,"steel",rotation(-90*s))
            k.block((s*24.96,y,2.1),(.08,3.94,.34),"rail","Trim")
        for z in (1.1,17.44):
            k.block((s*25.82,97.,z),(.39,188.18,.22),"seal","Trim")
    for j in range(20):
        k.block((0.,2.84+9.88*j,.008),(.21,4.5,.016),"chalk","Trim")
    arch = [(-25.71,.22),(-25.71,19.95),(-21.21,24.15),(-12.91,27.33),
            (0.,28.41),(12.91,27.33),(21.21,24.15),(25.71,19.95),(25.71,.22)]
    for i,y in enumerate(np.linspace(3.74,190.26,17)):
        for a,b in zip(arch,arch[1:]):
            k.link((a[0],y,a[1]),(b[0],y,b[1]),.78,.64,"cast","Mass")
        for s in SIDES:
            k.block((s*17.56,y,24.53),(3.7,.94,.5),"beam","Trim")
            k.block((s*17.56,y,24.24),(3.54,.64,.11),"pilot","Trim")
            k.block((s*3.92,y,27.15),(3.61,.68,.54),"beam","Trim")
            k.block((s*3.92,y,26.83),(3.38,.56,.13),"bulb","Trim")
            for x in (3.,5.):
                k.rod((s*x,y,27.17),(s*x,y,28.26),.08,"steel","Trim")
    return k
