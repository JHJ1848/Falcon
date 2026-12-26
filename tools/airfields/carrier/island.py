"""Two flight-control galleries, deck workshops, service stack and sensors."""
from math import hypot, ceil
from yard import Cad, chamfer, loft, prism, tube, vec


def guard(m, outline, y, group="Lifelines", post_step=3.):
    """Raised restraint rails fitted around the perimeter of each open walk."""
    for a,b in zip(outline, outline[1:]+outline[:1]):
        count=ceil(hypot(a[0]-b[0],a[1]-b[1])/post_step)
        for j in range(count):
            t=j/count
            x=a[0]+(b[0]-a[0])*t
            z=a[1]+(b[1]-a[1])*t
            m.cylinder(group,"steel",.039,1.02,(x,y+.51,z),"y",6)
        for h in (.45,1.):
            m.strut(group,"trim",(a[0],y+h,a[1]),(b[0],y+h,b[1]),.033 if h<.9 else .047,6)


def panoramic(m,x,z,y,w,d,h):
    floor=chamfer(x,z,w,d,2.)
    over=chamfer(x,z,w+1.68,d+1.68,2.3)
    platform=chamfer(x,z,w+3.8,d+3.8,2.75)
    roof=chamfer(x,z,w+2.57,d+2.57,2.25)
    m.add("Island","girder",loft([(y-1.17,floor),(y-.35,platform)]))
    m.add("Island","trim",prism(platform,y-.35,y-.16))
    m.add("Island","light",prism(floor,y-.16,y+.83))
    m.add("Island","slab",prism(floor,y+.83,y+.99))
    m.add("Glass","glass",loft([(y+.99,floor),(y+h,over)]),"CantedPanoramic")
    m.add("Island","tread",prism(roof,y+h,y+h+.07))
    m.add("Island","trim",prism(roof,y+h+.07,y+h+.34))
    m.add("Island","battleship",prism(over,y+h+.34,y+h+.5))
    guard(m,platform,y-.16)
    for k in range(len(floor)):
        j=(k+1)%len(floor)
        a,b=floor[k],floor[j]
        c,d=over[k],over[j]
        n=ceil(hypot(a[0]-b[0],a[1]-b[1])/1.69)
        # Cabins widen with height. All mullions share the exact glass rake.
        for s in range(n):
            t=s/n
            lo=(a[0]+(b[0]-a[0])*t, y+.91, a[1]+(b[1]-a[1])*t)
            hi=(c[0]+(d[0]-c[0])*t, y+h+.03, c[1]+(d[1]-c[1])*t)
            m.strut("Island","light",lo,hi,.112 if not s else .066,6)
            if s%5==0:
                m.strut("Lifelines","lit",(hi[0],hi[1]-.09,hi[2]),
                        (hi[0]+.39*(d[0]-c[0])/n,hi[1]-.09,hi[2]+.39*(d[1]-c[1])/n),.043,6)


def label(m, sx, y, sz, angle=0, scale=1.):
    # Raised hull numbers with separate shadow trim and marine ivory faces.
    # Local 'right' is +z on the port side and +x on the aft face.
    for at,segments in ((-1.47,"bc"),(1.47,"abcdefg")):
        for segment in segments:
            fx={"a":(0,2.04,2.28,.42),"g":(0,0,2.28,.42),"d":(0,-2.04,2.28,.42),
                "b":(.94,1.,.43,1.68),"c":(.94,-1.,.43,1.68),
                "e":(-.94,-1.,.43,1.68),"f":(-.94,1.,.43,1.68)}[segment]
            u,v,w,h=fx
            if at<0:u=0
            for extra,mat,lateral in [(.135,"black",.046),(0.,"ivory",.111)]:
                extents=((.09,h+extra,w+extra) if angle==0 else (w+extra,h+extra,.09))
                pos=(sx-lateral*scale,y+v*scale,sz+(u+at)*scale) if angle==0 else (
                    sx+(u+at)*scale,y+v*scale,sz+lateral*scale)
                m.part("Island",mat,tuple(a*scale for a in extents),pos,.022*scale)


def command():
    m=Cad("superstructure")
    base=chamfer(41.,0.,12.,35.7,1.8)
    m.add("Island","girder",prism(chamfer(41.,0.,12.6,36.3,2.),-.03,.32))
    m.add("Island","battleship",prism(base,.32,13.54))
    m.add("Island","light",prism(chamfer(41.,-5.,9.6,22.,2.),13.54,20.41))
    m.add("Island","light",prism(chamfer(41.,10.,9.8,15.4,1.2),13.54,17.8))
    for level in [3.95,6.81,12.85]:
        m.add("Island","rib",prism(chamfer(41.,0.,12.25,35.98,1.9),level,level+.17))
    for level in (6.82,12.89):
        shelf=chamfer(41.,0.,14.85,38.,2.16)
        m.add("Island","girder",prism(shelf,level-.12,level+.12))
        guard(m,shelf,level+.12)
        for s in [-1,1]:
            for z in range(-15,18,4):
                m.strut("Lifelines","rib",(41.+s*5.9,level-1.22,z),
                        (41.+s*7.33,level-.12,z),.077,6)
    # Stowage lockers and downward-rolling workshop shutters on the hangar deck.
    for s in [-1,1]:
        x=41+s*6.04
        for z in (-13.,-7.,1.,7.,13.):
            m.part("Island","weld",(.21,3.4,4.72),(x,1.85,z),.087)
            m.part("Island","rib",(.22,3.04,4.24),(x+.041*s,1.77,z),.08)
            for k in range(8):
                m.part("Lifelines","battleship",(.044,.041,4.13),(x+.164*s,.51+.345*k,z))
            for offset in (-2.14,2.14):
                m.part("Lifelines","warning",(.1,2.71,.14),(x+.16*s,1.52,z+offset),.033)
                for j in range(5):
                    m.part("Lifelines","black",(.111,.175,.162),(x+.17*s,.37+.57*j,z+offset),.035,turns=(19,0,0))
            m.part("Island","lit",(.28,.11,1.74),(x+.17*s,3.66,z),.026)
            m.part("Lifelines","slab",(.78,.13,2.07),(x+.21*s,3.79,z),.04)
        for z in [-13.5,-11.5,-8.5,-5.,-2.,1.,5.,8.,11.,14.]:
            m.part("Island","tread",(.17,.96,1.44),(x,5.23,z),.07)
            m.part("Glass","glass",(.2,.74,1.22),(x+.053*s,5.21,z),.068)
        for z in [-13.,5.53,12.15]:
            m.part("Island","weld",(.34,3.35,3.92),(x,9.77,z),.12)
            for j in range(9):
                m.part("Island","rib",(.29,.11,3.69),(x+.22*s,8.36+.35*j,z),
                       .018,turns=(0,0,-s*26))
        for z in [-9.91,9.73,15.73]:
            m.add("Lifelines","red",tube([(x+.14*s,.18,z),(x+.44*s,.42,z),
                  (x+.44*s,11.91,z),(x+.19*s,12.18,z)],.071,8))
            for h in [1.86,4.53,7.2,9.89,11.84]:
                m.cylinder("Lifelines","steel",.102,.11,(x+.44*s,h,z),"y",8)
                m.cylinder("Lifelines","steel",.048,.42,(x+.23*s,h,z),"x",8)
        # A service ladder attaches to the aft face at both landings.
        for px in [37.9,38.59]:
            m.cylinder("Lifelines","steel",.044,13.71,(px,6.94,s*18.16),"y",8)
        for j in range(36):
            m.cylinder("Lifelines","rib",.027,.71,(38.24,.35+j*.366,s*18.165),"x",6)
    label(m,35.,9.86,-3.6,scale=1.09)
    label(m,42.,9.86,17.85,angle=90,scale=1.)
    panoramic(m,41.,-8.7,14.38,15.95,15.17,2.92)
    panoramic(m,40.,-5.6,19.35,13.61,18.66,3.19)
    # Aft funnel has a perforated cap and staggered, inclined exhaust blades.
    m.add("Island","battleship",loft([(17.6,chamfer(41.,11.7,9.87,11.,1.62)),
                                        (23.,chamfer(41.,12.9,7.83,8.26,1.65))]))
    m.add("Island","black",loft([(23.,chamfer(41.,12.9,7.95,8.4,1.65)),
                                   (24.76,chamfer(41.,13.6,7.41,8.02,1.54))]))
    for j in range(10):
        m.part("Lifelines","tread",(6.51,.19,.31),(41.,24.7,10.53+j*.679),.052,turns=(-28,0,0))
    m.part("Island","light",(5.81,.28,9.),(41.,17.71,11.),.09)
    # Boxed stabilizers and external communication blisters.
    for side in [-1,1]:
        m.part("Island","girder",(6.83,.39,5.37),(41.+side*6.54,17.6,8.21),.15)
        m.strut("Island","rib",(41.+side*4.,14.23,8.21),(41.+side*8.1,17.59,8.21),.21)
    for x,z,r,y in [(33.4,8.21,2.11,18.82),(48.58,8.21,1.66,18.97),
                    (41.,-13.3,1.32,24.43),(40.2,1.78,1.5,24.49)]:
        m.cylinder("Island","girder",r*.78,1.42,(x,y-.74,z),"y",16)
        m.cylinder("Island","rib",r*.96,.32,(x,y-.2,z),"y",16)
        levels=[(r*.86,0.),(r,.27*r),(r,.88*r),(r*.92,1.2*r),
                (r*.74,1.53*r),(r*.48,1.72*r),(r*.17,1.82*r),(0.,1.83*r)]
        m.add("Island","ivory","revolve(["+",".join(vec(a) for a in levels)+
              f"],segs=20) | smooth(angle=48) | move({x},{-z},{y})","Radome")
        m.cylinder("Island","rib",r+.05,.11,(x,y+.45*r,z),"y",20)
    return m


def antennae():
    m=Cad("sensor_spine")
    m.add("Island","light",loft([(22.83,chamfer(40.,-5.96,7.1,8.3,1.7)),
                                   (28.4,chamfer(40.,-5.1,4.86,6.17,1.08)),
                                   (31.16,chamfer(40.,-5.1,4.13,4.63,.77))]))
    for side in [-1,1]:
        # Array faces tilted into the load-bearing mast, with individual row bars.
        x=40+side*3.05
        m.part("Island","battleship",(.44,4.31,5.23),(x,25.68,-5.7),.165,
               turns=(0,0,side*11.))
        m.part("Island","tread",(.22,4.03,4.95),(x+side*.197,25.7,-5.7),.089,
               turns=(0,0,side*11.))
        for j in range(-5,6):
            m.part("Lifelines","slab",(.09,.276,4.61),
                   (x+side*(.329-j*.067),25.7+j*.342,-5.7),.015,turns=(0,0,side*11.))
        for j in range(4):
            x=40+side*(6.+.34*j)
            z=-8.9+j*2.06
            m.cylinder("Lifelines","light",.13,1.31,(x,23.61,z))
            m.cylinder("Lifelines","black",.04,2.99+j*.82,(x,25.54+j*.41,z),"y",8)
    m.add("Island","slab",prism(chamfer(40.,-5.1,9.2,7.,1.2),31.14,31.54))
    guard(m,chamfer(40.,-5.1,9.2,7.,1.2),31.54)
    for x in (36.,44.):
        m.strut("Island","rib",(40.,27.,-5.2),(x,31.2,-5.2),.18)
    m.cylinder("Island","rib",1.55,1.24,(40.,32.13,-5.1),"y",20)
    m.cylinder("Island","slab",1.35,.61,(40.,33.04,-5.1),"y",24)
    m.cylinder("Island","steel",.91,.46,(40.,33.48,-5.1),"y",24)
    # Aft lattice signal mast trusses support two yards, IFF and nav lights.
    for x in [-1.,1.]:
        for z in [-1.,1.]:
            m.strut("Island","rib",(41.+x*1.6,17.46,7.+z*1.5),(41.+x*.37,36.4,7.+z*.37),.174)
            for j in range(5):
                t=j*.2
                p=(41.+x*(1.6-1.23*t),17.46+18.94*t,7.+z*(1.5-1.13*t))
                q=(41.-x*(1.6-1.23*(t+.2)),17.46+18.94*(t+.2),7.+z*(1.5-1.13*(t+.2)))
                m.strut("Lifelines","light",p,q,.062,6)
                m.strut("Lifelines","rib",p,(82.-q[0],q[1],14.-q[2]),.048,6)
    for y,w in [(28.6,13.),(33.45,8.6),(36.34,4.52)]:
        m.part("Island","light",(w,.21,1.64),(41.,y,7.),.066)
        for s in [-1.,1.]:
            m.strut("Island","rib",(41.,y-2.17,7.),(41.+s*(w*.5-.2),y,7.),.103)
            m.cylinder("Lifelines","light",.055,2.8,(41.+s*w*.43,y+1.39,7.),"y",8)
            m.cylinder("Lifelines","marker" if s<0 else "green",.107,.27,(41.+s*w*.43,y+2.8,7.),"y",8)
            m.strut("Lifelines","steel",(41.+s*6.23,28.72,7.),(41.+s*.86,36.76,7.),.015,6)
    for r,h,y in [(.232,1.85,37.24),(.119,2.11,39.14),(.053,3.09,41.74),(.027,2.26,44.42)]:
        m.cylinder("Island","rib",r,h,(41.,y,7.),"y",10)
    m.cylinder("Island","marker",.126,.28,(41.,43.29,7.),"y",10)
    return m
