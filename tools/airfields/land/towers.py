"""ATC structures and the northern long-baseline radar installation.

The southwest base has a monocoque poured spine. At the alpine site the
elevator hangs within a splayed, braced steel frame above a thermal plant.
The cab is a sealed twelve-light lantern with a cantilever maintenance walk.
"""
from math import sin, cos, pi
import numpy as np
import trimesh
from fabricate import Kit, UP, SIDES, rotation, strip
from geology import outcrop


def ring(origin, r, z, sides=12, phase=.5):
    phi = (np.arange(sides)+phase)*(2*pi/sides)
    return origin+np.column_stack((r*np.cos(phi),r*np.sin(phi),np.full(sides,z)))


def mast(k, at, high, color="ivory", width=.13):
    """Insulated mast seat, stepped radio whip and aircraft obstruction lamp."""
    o = np.asarray(at)
    k.rod(o,o+.47*UP,width*2.6,"steel","Mass")
    k.rod(o+.35*UP,o+high*.57*UP,width,color,"Mass")
    k.rod(o+high*.54*UP,o+high*.81*UP,width*.69,"orange","Mass")
    k.rod(o+high*.81*UP,o+high*UP,width*.51,"pearl","Mass")
    k.rod(o+(high-.18)*UP,o+(high+.21)*UP,width*1.35,"warn","Mass")
    for z in (.45,.60):
        k.rod(o+(high*z-.11)*UP,o+(high*z+.11)*UP,width*1.36,"jet","Trim")
    if high > 6:
        for offset in (0.,120.,240.):
            p = o+high*.49*UP
            q = p+rotation(offset) @ [width*4.8,0,0]
            k.rod(p,q,.057,"steel","Trim")
            k.rod(q-UP*high*.12,q+UP*high*.17,.080,"pearl","Trim")


def lantern(k, origin, ice):
    o = np.asarray(origin)
    panel = "pearl" if ice else "olive"
    topcoat = "rescue" if ice else "tan"
    k.use("ops_hub",o,"navy" if ice else "beam")
    k.use("ops_deck",o+UP*5.05,"steel")
    k.use("ops_crown",o+UP*10.40,"pearl" if ice else "slate")
    k.use("ops_deck",o+UP*10.39,topcoat,scale=(1.,1.,.36))
    # Conical glazing leans over the runway. A thick storm mullion carries
    # each joint through to the cantilever bracket below the gallery.
    curb = ring(o,7.97,5.49)
    pane = ring(o,8.04,6.49)
    eave = ring(o,9.46,10.44)
    deck = ring(o,10.31,5.52)
    under = ring(o,9.85,5.11)
    foot = ring(o,6.07,.016)
    sash = ring(o,8.32,4.14)
    sill = ring(o,8.32,2.05)
    ridge = ring(o,10.09,10.54)
    for i in range(12):
        j = (i+1)%12
        k.wall(curb[i],curb[j],pane[j],pane[i],.17,panel,joint=.008)
        k.wall(pane[i],pane[j],eave[j],eave[i],.13,"water" if ice else "glass",joint=.013)
        k.wall(sill[i],sill[j],sash[j],sash[i],.085,"slit",joint=.01)
        k.link(pane[i],eave[i],.23,.19,"jet","Mass")
        k.link(sill[i],sash[i],.21,.19,"steel","Trim")
        k.link(foot[i],under[i],.33,.37,panel,"Mass")
        k.link(curb[i],pane[i],.14,.21,"chrome","Trim")
        k.link(pane[i],pane[j],.22,.16,"steel","Trim")
        k.link(eave[i],eave[j],.34,.23,"beam","Trim")
        mid = (eave+pane)*.5
        k.link(mid[i]-.09*UP,mid[j]-.09*UP,.128,.088,"navy","Trim")
        k.link((pane[i]+pane[j])*.5,(eave[i]+eave[j])*.5,.094,.10,"slate","Trim")
        k.link(sill[i],sill[j],.17,.16,topcoat,"Trim")
        k.link(sash[i],sash[j],.20,.14,"steel","Trim")
        k.rail(deck[i],deck[j],color="orange" if ice else "ivory",gap=2.8)
        a,b = ridge[i],ridge[j]
        k.link(a,b,.18,.34,topcoat,"Mass")
        if i%2:
            k.link(a*.73+b*.27-UP*.24,a*.27+b*.73-UP*.24,.24,.14,"bulb","Trim")
        k.link(deck[i]-.21*UP,deck[j]-.21*UP,.26,.23,"navy","Trim")
        if i%3==0:
            k.rod(a,a+.38*UP,.135,"slate","Mass")
            k.rod(a+.38*UP,a+.74*UP,.176,"warn","Mass")
        if i in (2,4,8,10):
            mast(k,a,8.6 if i==2 else 5.4-.18*i,"ivory",.118)
        if ice:
            k.link(a+.19*UP,b+.19*UP,.51,.19,"snow","Trim","wall_plug")
    k.rod(o+UP*11.87,o+UP*12.01,6.97,"drift" if ice else "tarmac","Mass",12)
    k.use("radar_drive",o+UP*11.98,"navy")
    # Transmitter services, access lids and lightning protection ring.
    for sign in SIDES:
        k.use("cover",o+[sign*3.48,2.,12.52],"steel","Trim")
        k.louver(o+[sign*3.48,1.11,12.59],2.34,.54,"pearl")
        k.use("fluid_pipe",o+[sign*3.18,-1.68,12.],topcoat,"Close",scale=(sign,1,1))
        k.block(o+[sign*3.8,-1.64,12.11],(2.65,.66,.25),"beam","Trim","foot")
    for i in range(16):
        v = o+1.26*np.array([cos(i*pi/8),sin(i*pi/8),0])
        k.use("bolt",v+UP*12.162,"chrome","Close",1.7,rotation(90.,0))


def plant(k, ice):
    """Utility wing. Wraparound windows extend past the public entry."""
    x,y = (-11.05,-.82) if ice else (8.66,-1.14)
    w,d = (8.15,10.78) if ice else (10.31,8.49)
    wall = "cool" if ice else "sand"
    accent = "orange" if ice else "rail"
    skirt = "navy" if ice else "teal"
    k.use("annex",(x,y,0.),wall,scale=(w/10.85,d/7.9,1.))
    k.block((x,y,8.30),(2*w+.54,2*d+.52,.37),skirt,"Mass","slab")
    k.block((x,y,8.56),(2*w+.48,2*d+.48,.18),"snow" if ice else "cast","Mass","slab")
    # Strips of clerestory glazing. Each corner has its own end mullion.
    for t in range(4):
        a = rotation(t*90)
        span = (w if not t%2 else d)-1.6
        depth = w if t%2 else d
        o = np.asarray([x,y,0])+a @ [0,-depth,0]
        def at(xx,yy,h):
            return o+a @ [xx,yy,h]
        for h in (1.21,4.79,7.46):
            k.block(at(0,-.094,h),(2*span,.24,.65 if h<2 else .21),skirt,"Mass",axes=a)
        k.block(at(0,-.075,6.22),(2*span,.17,1.94),"glass","Mass",axes=a)
        n = round(2.*span/2.24)
        for u in np.linspace(-span,span,n+1):
            k.block(at(u,-.163,6.22),(.105,.19,2.40),"steel","Trim",axes=a)
        for i in range(3):
            k.block(at(0,-.41,7.15+.12*i),(2*span,.69,.063),"pearl","Trim",
                    axes=a@rotation((i+1)*4.,0))
        if t==0:
            k.block(at(-.4,-.21,2.28),(3.22,.47,3.55),"jet","Mass","wall_plug",a)
            for s in SIDES:
                k.block(at(-.4+ .657*s,-.48,2.08),(1.25,.13,3.0),skirt,"Trim",axes=a)
                k.block(at(-.4+ .657*s,-.56,2.45),(.75,.05,.81),"glass","Trim",axes=a)
                k.block(at(-.4+1.63*s,-.96,2.1),(.18,.16,3.27),"steel","Trim",axes=a)
                k.block(at(-.4+1.63*s,-.96,1.31),(.19,.18,.52),accent,"Trim",axes=a)
                k.block(at(-.4+.13*s,-.64,1.95),(.074,.118,.87),"chrome","Close",axes=a)
            k.block(at(-.4,-1.06,3.91),(4.24,2.33,.24),skirt,"Trim","foot",a)
            k.block(at(-.4,-2.18,3.81),(2.14,.12,.12),"bulb","Trim",axes=a)
            k.digits("62" if ice else "41",at(span-1.81,-.12,3.16),1.69,skirt,"Mass",a)
            k.louver(at(-span+1.46,-.08,3.02),2.36,1.66,skirt,a)
        else:
            for s in SIDES:
                k.louver(at((span-1.66)*s,-.09,3.17),2.61,1.73,skirt,a)
            k.block(at(0,-.1,3.16),(2*span-7.8,.23,1.78),skirt,"Trim","foot",a)
            for h in (2.57,2.94,3.31):
                k.block(at(0,-.26,h),(2*span-8.1,.18,.082),"steel","Trim",axes=a)
    # HVAC pack, conduit bridges, access ladder and rooftop guard rails.
    for dx in SIDES:
        p = np.array([x+dx*w*.53,y+2.9,8.61])
        k.use("cowl",p,skirt,scale=.89)
        k.use("cowl_cap",p+2.68*UP,"pearl",scale=.89)
        for dy in SIDES:
            for off in SIDES:
                k.rod(p+[dx*.66*off,dy*.66,2.19],p+[dx*.66*off,dy*.66,2.72],.056,"jet")
        k.block(p+[0,-5.,.86],(3.23,4.29,1.82),"steel","Trim","wall_plug")
        k.louver(p+[0,-7.18,.96],2.54,1.08,"slate")
        k.use("fluid_pipe",p+[-.805,-5.,1.77],accent,"Close")
        k.rod(p+[0,-1.,1.26],p+[0,-3.,1.26],.46,"steel","Trim",12)
        k.rail((x+dx*(w-.53),y-d+1.83,8.63),(x+dx*(w-.53),y+d-1.83,8.63))
    k.rail((x-w+1.6,y+d-.42,8.62),(x+w-1.6,y+d-.42,8.62))
    mast(k,(x,y+5.,8.64),8.79,skirt,.16)
    k.steps((x-.4,-18.41,-.01),(x-.4,-16.66,.54),4.82,"cast")
    for s in SIDES:
        k.rail((x-.4+2.41*s,-16.62,.54),(x-.4+2.41*s,y-d-.41,.54),color=accent)


def spine(k, o):
    """Splayed concrete shear walls and an external escape stair."""
    k.use("main_shaft",o,"cast")
    for i in range(4):
        a = rotation(i*90.)
        low = 4.91 if i%2==0 else 4.71
        high = 4.65 if i%2==0 else 4.35
        def at(x,z,buffer=.0):
            d = np.interp(z,[.47,7.5,9.5,23.,25.6],
                          [6.5,5.7,low,high,6.04])
            return o+a @ [x,-d-buffer,z]
        for dx in (-3.2,3.2):
            k.link(at(dx,9.5),at(dx,23.),.56,.57,"sand","Mass","wall_plug")
            k.link(at(dx,23.),at(dx,25.37),.56,.62,"sand","Mass","wall_plug")
            k.link(at(dx,7.5),at(dx,9.5),.54,.53,"sand","Mass","wall_plug")
            k.link(at(dx,.54),at(dx,7.5),.62,.74,"sand","Mass","wall_plug")
        for z in (9.74,13.37,17.01,20.65):
            k.block(at(0,z+.77,.065),(5.47,.23,1.91),"olive","Mass",axes=a)
            k.block(at(0,z+.96,.211),(5.18,.10,1.15),"slit","Trim",axes=a)
            k.block(at(0,z+1.67,.32),(5.74,.73,.143),"sand","Trim",axes=a)
            for dx in np.linspace(-1.66,1.66,3):
                k.block(at(dx,z+.96,.28),(.094,.19,1.16),"beam","Trim",axes=a)
            k.block(at(0,z-.54,.041),(6.85,.12,.049),"ash","Trim",axes=a)
        if i:
            k.louver(at(0,4.33,.13),4.18,2.38,"steel",a)
        else:
            k.block(at(0,2.42,.036),(3.26,.81,3.74),"beam","Mass","foot")
            for s in SIDES:
                k.block(at(s*.697,2.23,.436),(1.33,.11,3.36),"teal","Trim")
                k.block(at(s*.697,2.71,.508),(1.17,.066,1.74),"glass","Trim")
            k.block(at(0,4.41,.86),(6.01,2.97,.26),"teal","Mass","foot")
            k.block(at(0,4.31,2.25),(5.31,.21,.15),"bulb","Trim")
            k.digits("41",at(0,6.54,.24),2.47,"chalk")
    k.steps(o+[0,-19.91,0],o+[0,-18.11,.54],4.71,"cast")
    for x in (-2.35,2.35):
        k.rail(o+[x,-18.06,.54],o+[x,-6.82,.54],"rail")
    # Escape stair at the lee elevation. Alternate flights meet on a landing.
    for i in range(6):
        sign = -1 if i%2 else 1
        b = o+[sign*3.43,9.48,.54+i*3.69]
        a = b+[-sign*6.86,0.,3.69]
        k.steps(b,a,1.15)
        k.block(a+[-sign*.79,-1.26,-.106],(1.68,4.04,.197),"steel","Trim")
        k.rail(a+[-sign*1.52,-3.41,0],a+[-sign*1.52,.66,0])
        k.link(a+[-sign*1.28,.61,-.13],a+[-sign*.2,-3.62,-1.84],.14,.14,"slate")
    for x in (-4.63,4.63):
        k.link(o+[x,10.04,.53],o+[x,10.04,22.72],.17,.17,"beam")


def outriggers(k, o):
    """Cross-braced snow rig with frost sleeves at grade and heater cables."""
    k.use("core",o,"slate")
    for i in range(4):
        axis = rotation(i*90)
        for z in (5.1,10.,14.9,19.8,24.7):
            p = o+axis @ [0,-(2.91 if i%2==0 else 2.72),z]
            k.block(p,(4.16,.18,3.49),"icy","Mass",axes=axis)
            k.block(p+axis@[0,-.14,.29],(3.8,.13,.97),"slit","Trim",axes=axis)
            k.block(p+axis@[0,-.11,1.56],(3.91,.071,.21),"rescue","Trim",axes=axis)
        k.block(o+axis@[0,-2.92,1.91],(2.51,.61,2.76),"beam","Trim","wall_plug",axis)
    legs = [ring(o,r,z,6) for r,z in [(9.25,.54),(8.36,6.63),(7.44,12.73),
                                          (6.55,18.82),(5.65,24.91),(6.24,29.18)]]
    for i in range(6):
        a = legs[0][i]
        b = legs[-2][i]
        k.block(a+UP*.72,(2.28,2.28,1.43),"cool","Mass","foot")
        k.block(a+UP*1.37,(2.08,2.08,.29),"orange","Mass","foot")
        k.link(a,b,.89,.95,"pearl","Mass","wall_plug")
        k.link(b,legs[-1][i],.91,.95,"rescue","Mass","wall_plug")
        k.rod(a+.19*UP,b,.31,"steel")
        for dx in SIDES:
            for dy in SIDES:
                k.use("bolt",a+[dx*.72,dy*.73,1.54],"chrome","Close",2.37,rotation(90,0))
        for j in range(5):
            l,h = legs[j],legs[j+1]
            nxt = (i+1)%6
            k.link(h[i],h[nxt],.51,.38,"navy","Mass")
            k.link(l[i],h[nxt],.23,.25,"steel","Mass")
            k.link(l[nxt],h[i],.21,.22,"slate","Mass")
            k.block(h[i],(1.27,1.27,.62),"orange" if not j%2 else "navy","Mass","slab")
        k.rod(a+[.49,0,1.42],b+[.49,0,0.],.113,"orange")
    k.rod(o+12.38*UP,o+12.71*UP,7.18,"navy","Mass",12)
    k.rod(o+12.7*UP,o+12.84*UP,7.24,"snow","Mass",12)
    walk = ring(o,7.16,12.81)
    for i in range(12):
        k.rail(walk[i],walk[(i+1)%12],"rail")
    # Signal floor hanging beneath the lantern.
    k.rod(o+25.*UP,o+25.51*UP,6.2,"navy","Mass",12)
    k.rod(o+25.5*UP,o+28.25*UP,5.96,"slit","Mass",12)
    k.rod(o+28.21*UP,o+29.26*UP,6.34,"pearl","Mass",12)
    k.steps(o+[0,-20.37,0.],o+[0,-19.1,.54],3.16,"cool")


def build_tower(ice):
    k = Kit("PolarTower" if ice else "MesaTower")
    k.use("platform",(0.,0.,0.),"ash" if ice else "cast")
    plant(k,ice)
    o = np.array([6.8,2.2,0.] if ice else [-7.75,1.5,0.])
    if ice:
        outriggers(k,o)
    else:
        spine(k,o)
    lantern(k,o+UP*(29.10 if ice else 25.50),ice)
    return k


def build_azimuth():
    """Turning primary radar with a segmented doubly curved reflector."""
    k = Kit("Azimuth")
    k.use("bearing",(0.,0.,-.043),"steel")
    k.use("cover",(0.,.42,1.61),"slate")
    k.rod((-1.62,.93,3.41),(1.62,.93,3.41),.41,"steel","Mass",16)
    for s in SIDES:
        k.block((s*1.03,.92,2.72),(.49,1.07,2.01),"orange","Mass","foot")
        k.rod((1.43*s,.93,3.41),(1.76*s,.93,3.41),.24,"jet","Trim",12)
        k.use("housing",(s*.95,1.92,1.92),"pearl","Trim",.8)
        k.use("fluid_pipe",(s*1.52,1.9,2.14),"orange","Trim",.47,rotation(90+s*90))
    a = rotation(-8.,0)
    def at(x,h,d=.0):
        return np.array([0.,0.,3.72])+a @ [x,-.033*x**2-.128*h**2+d,h]
    px = np.linspace(-6.67,6.67,15)
    ph = np.linspace(-1.95,1.95,6)
    def aperture(x):
        return np.interp(abs(x),[0.,4.84,5.72,6.67],[1.,1.,.86,.73])
    for i,x in enumerate(px):
        for j,h in enumerate(ph):
            left = at(x,h*aperture(x))
            if j+1<len(ph):
                k.link(left,at(x,ph[j+1]*aperture(x)),.042,.063,"jet","Trim")
            if i+1<len(px):
                r = px[i+1]
                right = at(r,h*aperture(r))
                if j+1<len(ph):
                    corner = at(r,ph[j+1]*aperture(r))
                    k.wall(left,right,corner,at(x,ph[j+1]*aperture(x)),.10,
                           "pearl" if (i+j)%5 else "steel",joint=.008)
                k.link(left,right,.068,.057,"slate","Trim")
        k.link(at(x,-1.94*aperture(x),.13),at(x,0,.25),.091,.154,"slate","Mass")
        k.link(at(x,1.94*aperture(x),.13),at(x,0,.25),.091,.154,"slate","Mass")
        k.link(at(x,0,.12),at(x,0,.55+.83*aperture(x)),.12,.14,"beam","Trim")
        if i+1<len(px):
            dr = px[i+1]
            for h in (-.97,0.,.97):
                k.link(at(x,h*aperture(x),1.29),at(dr,h*aperture(dr),1.29),.14,.12,"slate","Mass")
                k.link(at(x,h*aperture(x),1.29),at(dr,0.,.18),.069,.066,"steel")
    # The horn looks back into the bowl. Twin feed struts are canted out of
    # the centre line so the silhouette stays legible as it turns overhead.
    feed = at(.0,0.,-3.84)
    for side in SIDES:
        for h in (-1.75,1.75):
            k.rod(at(4.78*side,h),feed+[side*.11,0.,h*.07],.063,"navy","Mass")
        k.rod(at(side*6.62,1.38),at(side*6.62,1.62),.12,"warn","Mass")
    k.rod(feed+[0,0,0],feed+[0,-.73,0],.21,"orange","Mass",12)
    k.rod(feed+[0,.11,0],feed+[0,-.042,0],.32,"navy","Mass",12)
    return k


def radome(k, o):
    """Hemisphere of individual triangles, a raised weather ring and ribs."""
    k.rod(o,o+UP*4.67,10.92,"slate","Mass",24)
    k.rod(o+UP*4.21,o+UP*4.64,12.1,"orange","Mass",24)
    k.rod(o+UP*4.61,o+UP*5.32,11.67,"navy","Mass",24)
    k.rod(o+UP*5.27,o+UP*5.42,11.71,"snow","Trim",24)
    k.rod(o+UP*7.82,o+UP*8.13,11.65,"steel","Mass",32)
    # The lower skirt is buried inside the circular plinth.
    s = trimesh.creation.icosphere(subdivisions=2,radius=11.67)
    p = s.vertices.copy()
    inside = p[:,2]<-3.83
    p[inside,2] = -3.83
    p[inside,:2] *= np.clip(np.linalg.norm(p[inside,:2],axis=1)/11.,.14,1.)[:,None]
    p += o+8.86*UP
    k.mesh(p,s.faces,"dome")
    for i,j in s.edges_unique:
        if min(p[i,2],p[j,2])>o[2]+5.21:
            k.link(p[i],p[j],.073,.067,"pearl","Trim")
    for q in range(12):
        rot = rotation(q*30)
        k.block(o+rot @ [0,-10.96,2.11],(4.19,.34,3.47),"cool","Mass","foot",rot)
        if q%2:
            k.louver(o+rot @ [0,-11.16,2.46],3.28,1.21,"slate",rot)
        else:
            k.block(o+rot @ [0,-11.17,1.62],(2.36,.17,3.31),"navy","Trim","foot",rot)
            k.block(o+rot @ [0,-11.32,3.22],(2.31,.25,.22),"bulb","Trim",axes=rot)
        k.block(o+rot @ [2.56,-10.84,2.16],(.31,.62,4.25),"pearl","Trim",axes=rot)


def field_trellis(k, origin):
    """Four legs carry the remote survey antenna on an ice-clearing deck."""
    o = np.asarray(origin)
    spans = [ring(o,r,z,4) for r,z in [(8.48,.0),(7.09,6.41),
                                       (5.67,12.82),(4.26,19.23),(3.,25.64)]]
    for i in range(4):
        j = (i+1)%4
        k.block(spans[0][i]+.91*UP,(2.56,2.56,1.93),"ice","Mass","foot")
        k.link(spans[0][i],spans[-1][i],.67,.69,"pearl","Mass")
        for n in range(4):
            a,b = spans[n],spans[n+1]
            mat = "rescue" if n%2 else "steel"
            k.link(a[i],b[j],.29,.28,mat,"Mass")
            k.link(b[i],a[j],.29,.28,mat,"Mass")
            k.link(b[i],b[j],.34,.35,"navy","Mass")
            k.block(b[i],(.94,.93,.65),"orange","Mass","slab")
            if n==3:
                k.link(a[i],b[i]+np.sign(b[i]-o)*[1.54,1.54,.0],.24,.33,"navy","Trim")
    k.use("ops_deck",o+25.49*UP,"slate",scale=(.61,.61,1.6))
    k.use("ops_deck",o+26.19*UP,"drift",scale=(.62,.62,.47))
    k.use("radar_drive",o+26.32*UP,"orange",scale=1.30)
    walk = ring(o,6.15,26.38)
    for i in range(12):
        k.rail(walk[i],walk[(i+1)%12],"rail")
        if i%3==0:
            k.rod(walk[i]+1.1*UP,walk[i]+1.47*UP,.146,"warn","Mass")
    # A continuous service riser and a ladder from the station.
    for x in (-.6,.6):
        k.link(o+[x,.37,0],o+[x,.37,25.57],.14,.16,"steel")
        k.rod(o+[x,1.21,0],o+[x,1.21,25.57],.24,"navy","Mass")
    for z in np.arange(.31,25.52,.38):
        k.link(o+[-.6,.37,z],o+[.6,.37,z],.069,.065,"steel","Close")


def build_station():
    k = Kit("IceStation")
    rng = np.random.default_rng(9217)
    # Outboard contours are cut away along the staircase and connected at
    # the crest by a frost-heave raft. The rock projects below grade.
    t = np.arange(40)*2.*pi/40.
    uv = np.column_stack((np.cos(t),np.sin(t)))
    uv = np.sign(uv)*abs(uv)**.70
    uv[abs(uv)<.0001] = 0.
    rings = []
    for height,rx,ry in [(-1.73,60,72),(2.,55,66),(5.88,48,52),
                         (9.74,45,44),(14.41,43,39),(18.44,38,31),(21.47,34,27)]:
        rough = np.minimum(1.,np.abs(uv[:,0]*5.))
        jitter = 1.+rng.uniform(-.052,.052,len(uv))*rough
        rings.append(np.column_stack((uv*jitter[:,None]*[rx,ry],height+rough*rng.uniform(-1.07,1.07,len(uv)))))
    k.mesh(*strip(rings),"drift")
    for s in SIDES:
        for j in range(8):
            x,y = s*rng.uniform(31.,44.),rng.uniform(-39.,39.)
            z = rng.uniform(9.77,21.65)
            outcrop(k,(x,y,-1.),rng.uniform(7.,14.),rng.uniform(11.,21.),z,
                    2154+9*s+j,"schist")
            outcrop(k,(x,y,z*.81),rng.uniform(5.,8.),rng.uniform(6.,11.),
                    rng.uniform(2.,6.),2478+9*s+j,"snow","Trim",ledges=False)
    k.block((0.,0.,20.216),(59.46,44.12,4.96),"cool","Mass","slab")
    k.block((0.,0.,22.691),(59.52,44.19,.27),"drift","Mass","slab")
    for y in (-21.86,21.86):
        for s in SIDES:
            k.rail((s*2.84,y,22.79),(s*22.66,y,22.79),"orange")
    radome(k,np.array([-13.,4.,22.79]))
    field_trellis(k,[13.,4.,22.79])
    # Four flights sit on a cast-in concrete spine. Landing decks align
    # with the intermediate red marker poles and the wire feed to the hut.
    k.link((0.,-72.13,-2.12),(0.,-21.61,20.27),7.05,3.21,"slate","Mass")
    for i in range(4):
        y = -72.29+i*12.60
        z = 22.79*i/4.
        k.steps((0.,y,z),(0.,y+10.29,z+5.6975),4.83,"steel")
        k.block((0.,y+11.46,z+5.35),(5.82,2.41,.65),"navy","Mass")
        for s in SIDES:
            k.block((s*2.47,y+11.42,z+1.84),(.62,1.09,7.72),"cool","Mass")
            k.rail((s*2.42,y+10.31,z+5.7),(s*2.42,y+12.58,z+5.7),"orange")
            k.rod((s*2.48,y+11.41,z+6.55),(s*2.48,y+11.41,z+7.05),.112,"pilot","Trim")
    k.use("annex",(12.1,-11.93,22.31),"slate",scale=(.71,.65,.76))
    k.block((12.1,-11.93,28.65),(16.43,11.36,.55),"orange","Mass","slab")
    k.block((12.1,-11.93,29.04),(16.58,11.46,.39),"snow","Mass","slab")
    k.block((7.7,-17.14,24.53),(3.01,.36,3.58),"pearl","Trim","foot")
    k.louver((12.58,-17.08,25.72),3.16,2.36,"pearl")
    k.digits("06",(16.67,-17.18,25.81),2.15,"snow","Mass")
    mast(k,(6.,-8.69,29.17),10.64,"rescue",.18)
    return k
