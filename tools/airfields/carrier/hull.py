"""Float, internal galleries, primary thrust structure and runway steelwork."""
from math import cos, sin, pi, atan2, degrees, hypot
from yard import Cad, box, loft, prism

# Longitudinal frames. The flat transom and the underwater ram have separate
# station tables in the yard drawing. y=-18 is the design waterline.
STATIONS = [(-149., .022),(-143., .118),(-132., .283),(-120., .43),
            (-105., .612),(-88., .765),(-66., .882),(-38., .976),
            (-11., 1.),(16., 1.),(48., .99),(81., .95),(109., .91),
            (133., .84),(151., .776),(157., .674)]


def contour(width, length, center=10., trim=0.):
    return [(center + side*width*b, length*z+trim)
            for side in (-1,1) for z,b in (STATIONS if side<0 else reversed(STATIONS))]


def hull():
    m = Cad("frames_and_sheer")
    m.add("Keel", "bottom", loft([
        (-29., contour(9.,.76, trim=1.)),
        (-28.65, contour(11.,.81, trim=1.)),
        (-27.22, contour(15.6,.86)),
        (-25.1, contour(18.33,.90)),
        (-21.5, contour(20.2,.946)),
        (-18.56, contour(20.8,.97)),
    ]), "DoubleBottom")
    m.add("Keel", "boot", loft([
        (-18.56, contour(20.8,.97)), (-17.52, contour(20.91,.972))]), "BootTop")
    m.add("Shell", "battleship", loft([
        (-17.52, contour(20.91,.972)),
        (-15.4, contour(21.63,.976)),
        (-12.9, contour(22.18,.981)),
        (-10.46, contour(22.29,.989))]), "RollChine")
    m.add("Shell", "rib", loft([
        (-10.46, contour(22.30,.989)), (-10.19, contour(22.38,.99))]), "SheerStringer")
    # Open hangar bays on the starboard gallery. Their bulkheads, deep brackets,
    # door recesses and interior roof remain visible with lowered elevators.
    bulk = [(-13,-87),(-14,-56),(-14,101),(-10,133),(-5,151),(-2,157),
            (24,157),(30,135),(34,107),(34,81),(18,81),(18,51),(35,51),
            (35,-51),(18,-51),(18,-81),(33,-81),(32,-90),(27,-112),
            (16,-139),(12,-147),(8,-147),(0,-132),(-7,-111)]
    m.add("Shell", "battleship", prism(bulk,-10.19,-1.54), "GalleryBulkhead")
    # The carrier is stationary, but propulsion shafts and bilge keels are
    # carried under the stern so free photo views see a complete hull.
    for s in [-1,1]:
        x=10+s*8
        m.part("Keel","bottom",(1.1,5.2,8.), (x,-26.,143.), .5,"vertical", (0,-s*5,0))
        m.strut("Keel","steel",(x,-23.,117.),(x,-26.,137.),.53,16)
        m.cylinder("Keel","brass",.88,1.72,(x,-26.,137.),"z",16)
        for j in range(5):
            a=2*pi*j/5.
            m.part("Keel","brass",(1.24,3.32,.18),(x+sin(a)*1.75,-26.+cos(a)*1.75,137.),
                   .36,"vertical",(0,17,-degrees(a)),2)
        m.strut("Keel","bottom",(10+s*19.3,-23.3,-58),(10+s*19.3,-23.3,74),.26)
    # Corner sponsons support the forward and rear flight deck where the
    # rounded shell is significantly narrower than the launch line.
    for end in [-1,1]:
        outline = [(-12, end*85),(-17,end*124),(-15,end*139),(-6,end*146),
                   (29,end*146),(38,end*124),(36,end*85)]
        if end < 0:
            outline.reverse()
        m.add("Shell","girder",loft([
            (-9.9, [(10+(x-10)*.59,z*.94) for x,z in outline]),
            (-3.15, outline),(-1.51,outline)]), "EndSponson")
    # Separate raised forecastle with windlass pockets, fairleads and prow.
    m.add("Shell","light",prism([(-12,-124),(-13,-141),(-6,-149),
           (22,-149),(31,-141),(35,-126)],-5.83,-5.54))
    for x in (-6.,22.):
        m.cylinder("Skin","steel",1.02,1.04,(x,-5.10,-143.2))
        m.cylinder("Skin","girder",.7,.65,(x,-4.25,-143.2))
        m.cylinder("Skin","black",.52,.92,(x,-4.52,-143.2),"z")
        m.strut("Skin","steel",(x,-4.5,-143.2),(x,-5.58,-148.8),.17)
        for i in range(3):
            m.part("Skin","tread",(.74,.5,.75),(x-1.4+i*1.4,-5.36,-147.9),.13)
    return m


def flight_deck():
    m = Cad("flight_deck")
    # Three longitudinal structures: a through-rail and two port/starboard
    # cantilevered decks. The catapult channel is recessed, never an overlay.
    left=[(-.47,-150.),(-16.8,-150.),(-20.8,-144.),(-22.5,-110.),
          (-25.,-91.),(-25.,-58.),(-27.,-45.),(-27.,92.),
          (-25.,108.),(-25.,148.),(-21.,162.),(-.47,162.)]
    right=[(.47,162.),(34.,162.),(43.,154.),(48.,131.),(48.,41.),(55.,37.),
           (55.,-36.),(48.,-42.),(48.,-110.),(41.,-127.),
           (33.,-143.),(27.,-150.),(.47,-150.)]
    for rim in (left,right):
        # Two layers form the walking surface and the deep underside plate.
        m.add("Deck","deck",prism(rim,-.43,0.)+
              " | cut(box(14.94,4.7,.64,at=(0,-126.37,-.08)))","NonSkid")
        m.add("Shell","rib",prism(rim,-.66,-.43),"Bandplate")
        m.add("Shell","girder",prism([(x*.993,z*.998) for x,z in rim],-1.6,-.66),"DeepGirder")
    for z1,z2 in [(-150.,-119.),(122.,162.)]:
        slot = box((.94,.43,z2-z1),(0,-.215,(z1+z2)*.5))
        if z1>0:
            slot+=" | cut(box(1.1,4.7,.64,at=(0,-126.37,-.08)))"
        m.add("Deck","deck",slot)
    m.part("Rails","black",(14.87,.019,4.62),(0,-.386,126.36))
    for s in [-1,1]:
        m.part("Rails","steel",(.094,.16,4.68),(s*7.464,-.073,126.37),.013)
        for z in [124.,128.72]:
            m.part("Rails","steel",(7.46,.13,.124),(s*3.73,-.06,z),.015)
    m.part("Shell","girder",(.94,1.,312.),(0,-1.09,6.))
    m.part("Rails","black",(.94,.29,241.),(0,-.458,1.5))
    # The gap is narrow enough for the twin front wheels to ride the rails.
    for side in (-1.,1.):
        for x,w,h,y,mat in [(.386,.168,.297,-.157,"tread"),
                            (.279,.042,.289,-.158,"weld"),
                            (.161,.190,.191,-.0955,"steel"),
                            (.054,.024,.179,-.091,"chrome")]:
            m.part("Rails",mat,(w,h,241.),(x*side,y,1.5),.004,"top_rim")
        m.part("Rails","tread",(.205,.077,241.),(.148*side,-.254,1.5))
        m.part("Rails","steel",(.039,.04,241.),(.235*side,-.221,1.5))
    # Arrester wire channels and armoured marker boards at touchdown.
    for z in [-66.,-56.,-46.]:
        for s in [-1.,1.]:
            m.part("Rails","steel",(15.4,.017,.193),(s*8.15,.0005,z),.007)
            m.part("Rails","weld",(15.3,.018,.085),(s*8.15,.001,z))
            m.part("Rails","steel",(1.38,.19,.71),(s*16.55,.065,z),.077)
            m.cylinder("Rails","rubber",.22,.22,(s*16.48,.095,z),"y",12)
            m.cylinder("Rails","brass",.087,.026,(s*16.48,.21,z),"y",8)
            m.cylinder("Rails","steel",.156,.49,(s*16.04,.197,z),"z",12)
            m.part("Rails","warning",(1.21,.148,.176),(s*16.49,.168,z+.32),.031)
    # Side drains and recessed lamp strips are serviceable below the deck.
    for side in (-1.,1.):
        m.part("Rails","black",(.45,.018,287.),(side*15.35,.001,3.))
        m.part("Rails","tread",(.32,.021,293.),(side*14.61,.002,1.))
        m.part("Rails","steel",(.039,.012,287.),(side*15.59,.012,3.))
        m.part("Rails","steel",(.039,.012,287.),(side*15.11,.012,3.))
    return m


def ribbing():
    m=Cad("cantilever_frames")
    # Port and starboard V bracing distributes the deck overhang into the hull.
    for s, lo, hi, x1, x2 in [(-1,-116,146,-12.,-24.),(1,-113,129,31.,47.)]:
        for z in range(lo,hi,8):
            if s>0 and 49.<abs(z)<83.:
                continue
            outer=x2
            if s==1 and abs(z)<36.:outer=54.
            if s<0 and abs(z)<92.:outer=-26.
            under=x1+min(1.,max(0.,(abs(z)-80)/66.))*(-s)*7.
            if z<-90 and s<0:
                outer+=2.5
            datum=(under+outer)*.5
            span=abs(outer-under)
            m.part("Frames","girder",(span,.63,.56),(datum,-1.91,z),.07)
            m.part("Frames","rib",(span,.13,.91),(datum,-2.19,z),.045)
            w=span*.91
            a=degrees(atan2(6.23,w))*s
            m.part("Frames","girder",(hypot(w,6.23),.73,.56),
                   (under+w*s*.5,-5.02,z),.1,"all",(0,0,a))
            m.part("Frames","rib",(hypot(w,6.23),.12,.81),
                   (under+w*s*.5,-5.39,z),.04,"all",(0,0,a))
            m.part("Frames","slab",(.48,6.31,.81),(under,-5.18,z),.08)
            m.strut("Skin","rib",(under+s*span*.32,-5.96,z),
                    (under+s*span*.32,-1.78,z),.16,6)
            m.strut("Skin","rib",(under+s*span*.32,-2.11,z),
                    (under+s*span*.61,-4.,z),.13,6)
    # Maintenance decks, folded scuppers and drain/fuel conduits.
    for x0, z, depth in [(-26.,-74.,30.),(-28.,22.,128.),(-26.,128.,38.),
                         (48.94,105.,46.),(55.97,-1.,71.),(48.94,-95.,28.)]:
        side=1 if x0>0 else -1
        m.part("Frames","rib",(2.18,.18,depth),(x0,-1.72,z),.04)
        m.part("Frames","girder",(.21,.34,depth),(x0+.95*side,-1.92,z))
        for x,y,r in [(.84,-.58,.036),(.86,-1.03,.026),(.85,-1.42,.026),
                      (-.73,-.74,.09),(-.73,-1.09,.125)]:
            m.cylinder("Skin","steel" if r<.09 else "red",r,depth,
                       (x0+x*side,y,z),"z",8)
        for x,y in [(-.4,-2.31),(.4,-2.23)]:
            m.cylinder("Frames","tread",.215,depth,(x0+x,-2.316,z),"z",10)
            m.cylinder("Skin","light",.18,depth,(x0+x,-2.35,z),"z",10)
        for j in range(int(depth/5)+1):
            zi=z-depth*.5+j*5
            m.strut("Skin","girder",(x0-.93*side,-3.27,zi),(x0+.9*side,-1.76,zi),.08,6)
    return m


def bays():
    m=Cad("aircraft_lifts")
    for z in (-66., 66.):
        m.part("Frames","tread",(30.2,.6,30.1),(33.,-10.46,z),.1)
        m.part("Frames","rib",(22.,.53,30.1),(38.,-1.83,z),.08)
        # Steelwork creates an open, shaded hangar, not a texture of a door.
        for s in (-1.,1.):
            m.part("Frames","slab",(30.,8.4,.51),(33.,-5.97,z+14.73*s),.08)
            for x in (20.,25.,30.,35.,40.,45.,47.):
                m.part("Frames","light",(.44,8.6,.55),(x,-5.94,z+14.4*s),.06)
                m.strut("Skin","rib",(x,-2.,z+s*14.),(x,-8.4,z+s*11.4),.114)
                m.strut("Skin","light",(x,-8.39,z+s*11.4),(x,-8.4,z+s*14.4),.114)
            # Maintenance platform and luminous return beacons in lift wells.
            m.part("Frames","girder",(28.,.35,3.7),(32.,-8.53,z+12.65*s),.07)
            m.cylinder("Skin","warning",.067,28.,(32.,-7.36,z+10.9*s),"x",8)
            for x in (18.,22.,26.,30.,34.,38.,42.,46.):
                m.cylinder("Skin","warning",.051,1.13,(x,-7.93,z+10.9*s),"y",6)
            m.part("Frames","lit",(22.,.094,.22),(31.,-2.16,z+6*s),.03)
            m.part("Frames","black",(.63,9.8,1.07),(47.91,-5.21,z+13.66*s),.12)
            m.part("Frames","steel",(.29,10.,.26),(48.24,-5.1,z+13.66*s),.055)
            m.part("Frames","girder",(18.,.8,1.05),(56.5,-1.61,z+14.5*s),.11)
            m.strut("Frames","girder",(45.,-9.76,z+14.5*s),(64.8,-1.7,z+14.5*s),.49)
            m.cylinder("Frames","steel",.59,1.52,(47.08,-8.8,z+14.5*s),"z",12)
            m.part("Frames","warning",(17.,.18,.47),(56.5,-1.18,z+14.5*s),.054)
            # The trolley guide rails and sheave guards are visible from the
            # hangar floor. The lift's own cross-pins travel between these.
            for x in (48.27,49.46):
                m.cylinder("Frames","steel",.083,10.1,(x,-5.21,z+13.61*s),"y",10)
                m.cylinder("Frames","tread",.371,.21,(x,-.616,z+13.61*s),"z",12)
                m.cylinder("Skin","brass",.182,.259,(x,-.616,z+13.61*s),"z",12)
            m.part("Frames","girder",(1.42,.91,.801),(48.8,-9.8,z+13.72*s),.075)
            m.part("Skin","warning",(1.69,.125,.753),(48.86,-.16,z+13.83*s),.024)
            m.part("Frames","girder",(.43,.47,12.12),(19.27,-2.42,z+s*6.06),.063)
            m.cylinder("Skin","steel",.117,11.21,(19.47,-3.02,z+8.19*s),"z",12)
            for x in (32.46,38.14):
                m.cylinder("Skin","warning",.023,3.24,(x,-7.26,z+s*12.87),"z",6)
            for step in range(5):
                m.part("Skin","girder",(.51,.5,1.47),(18.71,-3.62-.94*step,z+10.71*s),.084)
                m.part("Skin","warning",(.18,.58,1.66),(19.,-3.62-.94*step,z+10.71*s),.045)
            for j in range(6):
                m.strut("Skin","rib",(48+j*2.2,-8.11+ .91*j,z+14.5*s),
                        (48+j*2.2,-1.54,z+14.5*s),.15,6)
        m.part("Frames","black",(.5,7.7,22.),(18.3,-6.,z))
        for dz in (-12.,-4.,4.,12.):
            m.cylinder("Skin","red",.085,22.,(30.,-2.25,z+dz),"x",8)
        m.part("Frames","lit",(.1,.36,13.),(18.7,-2.51,z),.024)
        for dz in (-10.,-5.,0.,5.,10.):
            m.part("Frames","steel",(28.,.25,.24),(32.,-2.1,z+dz))
            m.strut("Skin","rib",(19.,-5.,z+dz),(22.,-2.,z+dz),.13,8)
    # Elevator platform at local origin. The apron's painted safety border and
    # underslung lattice move with the trolley, not with the deck above it.
    m.part("Lift","slab",(17.54,.48,26.55),(0,-.25,0),.11,"vertical")
    m.part("Lift","deck",(17.46,.15,26.4),(0,-.075,0),.05,"top_rim")
    for s in [-1.,1.]:
        m.part("Lift","warning",(.23,.015,25.72),(s*8.32,.009,0))
        m.part("Lift","warning",(16.87,.015,.23),(0,.009,s*12.81))
        m.part("Lift","ivory",(.12,.018,24.25),(s*7.78,.011,0))
        m.part("Lift","ivory",(15.62,.018,.12),(0,.011,s*12.1))
        for k in range(12):
            m.part("Lift","black",(.19,.01,.66),(s*8.29,.019,-11.+2.*k),
                   0,turns=(0,31.,0))
    for z in range(-12,13,4):
        m.part("Lift","battleship",(17.37,.41,.39),(0,-.68,z),.067)
        m.part("Lift","rib",(17.4,.27,.37),(0,-1.76,z),.051)
        for i in range(8):
            m.strut("Lift","rib",(i*2-8.,-.73,z),(i*2-7.,-1.74,z),.085,6)
            m.strut("Lift","girder",(i*2-7.,-1.74,z),(i*2-6.,-.73,z),.085,6)
    for s in [-1.,1.]:
        m.part("Lift","girder",(.63,1.1,26.35),(s*8.36,-1.2,0),.08)
        m.part("Lift","girder",(2.29,1.29,.46),(-7.72,-.71,s*13.24),.067)
        for x in (-8.57,-7.46):
            m.cylinder("Lift","tread",.301,.68,(x,-.69,s*13.399),"z",12)
            m.cylinder("Lift","brass",.144,.779,(x,-.69,s*13.399),"z",12)
            m.cylinder("Lift","steel",.078,.85,(x,-.69,s*13.399),"z",8)
    m.cylinder("Lift","warning",.045,26.,(8.61,1.03,0),"z",8)
    for i in range(14):
        m.cylinder("Lift","warning",.05,1.04,(8.61,.52,-13+2*i),"y",8)
    # Telescoping hangar shutter. Front panel moves on tracks into the
    # outboard bulkhead, exposing warm maintenance lights during lift travel.
    m.part("Shutter","battleship",(.245,7.38,10.35),(0,0,0),.06)
    for j in range(-5,6):
        m.part("Shutter","rib",(.16,.32,10.32),(.16,.63*j,0),.035)
    for s in (-1.,1.):
        m.part("Shutter","warning",(.143,7.28,.19),(.203,0,s*4.91),.042)
        m.part("Shutter","black",(.167,.65,2.1),(.2,1.25,s*2.54),.079)
        m.part("Shutter","glass",(.069,.48,1.9),(.264,1.25,s*2.54),.032)
    return m
