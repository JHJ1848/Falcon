"""Independent payloads on the common 444 mm service sled."""
from parts import Assembly, cartridge, cradle, data, loop, octagon, profile, sin, cos, pi

PAYLOADS = ('bus','radiator','ferry','compressor','puffer','fin','gimbal','augment',
            'radar','ir','pulse','survey','core','cryo','computer')
TECH = ('engine','tail','wing','keel','canopy','radome','tank','film',
        'intake','bleed','cycle','vector','morph','skin','thermal','fusion')


def thermal(a, variant):
    # Each bank is a separate hollow heat exchanger, not a texture on a plate.
    n = 12 if variant=='radiator' else 8
    a.panel('Block','carbon',(0,-6,126),(352,839,81),45,taper=.9)
    for sign in (-1,1):
        x=139*sign
        a.shaft('Loom','copper',(x,0,172),15,754,'y')
        for y in (-376,390):
            a.shaft('Loom','steel',(x,y,172),23,45,'y')
            a.shaft('Loom','brass',(x,y-26,172),20,11,'y',n=6,detail=True)
    for i in range(n):
        y=(i-(n-1)/2)*706/n
        a.panel('Vanes','steel' if i%3 else 'cold',(0,y,190),(241,41,32),9,(24,0,0))
        a.flat('Vanes','dark',(0,y+12,211),(164,8,4),detail=True)
    for x in (-105,105):
        a.flat('Vanes','live',(x,0,220),(7,661,6))
    a.fasten('Block',[(x,y,166) for y in (-385,385) for x in (-88,88)])


def cylinders(a, variant):
    # Twin pressure bottles with a rounded nose, end fittings and safety bands.
    cold=variant=='cryo'
    count=3 if variant=='bus' else 2
    for j in range(count):
        x=(j-(count-1)/2)*336/count
        r=144/count
        height=101+r
        mat='blue' if cold else ('brass' if variant=='bus' else 'steel')
        points=[(r*.35,-369),(r*.68,-354),(r*.95,-312),(r,-280),(r,279),(r*.91,322),(r*.65,350),(r*.3,363)]
        a.add('Block',mat,'revolve('+loop(points)+',segs=24) | smooth(angle=42)',(x,-9,height),(90,0,0))
        for k in (-1,1):
            a.ring('Brace','carbon',(x,k*221,height),r+8,12,56,'y')
            a.ring('Brace','cold',(x,k*221,height),r+11,4,18,'y',True)
            a.shaft('Block','steel',(x,k*371,height),r*.42,39,'y')
            a.shaft('Block','brass',(x,k*397,height),r*.49,16,'y',n=6)
        a.flat('Live','live' if cold else 'hot',(x,0,height+r+2),(r*.21,263,5))
        a.hose('Loom','brass',[(x,392,height),(x,422,height),(x*.61,456,height),
                               (0,447,height-19),(0,476,103)],8)
    a.shaft('Brace','steel',(0,-423,150),18,344,'x')
    a.dial('Rotor',(0,-399,188),43,9,'mint')


def fan(a, variant):
    # Flow-facing bellmouth and bladed impeller. Each moving ring retains a
    # cylindrical running clearance inside the stationary compressor cage.
    count=2 if variant in ('compressor','bleed') else 1
    for j in range(count):
        y=-204+412*j
        a.shaft('Block','carbon',(0,y,117),162,57,n=36)
        a.ring('Brace','steel',(0,y,166),177,29,83)
        a.ring('Brace','cold',(0,y,211),173,14,11)
        a.ring('Live','live',(0,y,196),150,7,7)
        for i in range(16):
            rad=i*pi/8
            a.flat('Rotor','cold' if i%2 else 'steel',(94*sin(rad),y+94*cos(rad),180),
                   (38,103,14),(13,25,-22.5*i-13))
        a.shaft('Rotor','armour',(0,y,169),55,61)
        a.add('Rotor','nickel','cone(50,28,32,segs=24)',(0,y,212))
        a.shaft('Rotor','brass',(0,y,228),16,4,n=6,detail=True)
        a.fasten('Brace',[(164*sin(i*pi/6),y+164*cos(i*pi/6),216) for i in range(12)],6)
    if count==1:
        a.panel('Block','armour',(0,208,146),(359,420,110),67,taper=.57)
        for i in range(6):
            a.flat('Vanes','blue' if i%2 else 'cold',(0,71+i*45,210),(294-i*17,23,22),(22,0,0))


def nozzle(a, variant):
    # Gimbal yoke, pivots and forked piston rods follow the thrust axis.
    hot=variant in ('augment','engine','pulse')
    a.panel('Block','carbon',(0,214,151),(329,428,112),58,taper=.77)
    a.shaft('Brace','steel',(0,-67,217),37,378,'x')
    for sign in (-1,1):
        x=150*sign
        a.flat('Brace','armour',(x,35,190),(63,237,133))
        a.shaft('Brace','brass',(x+sign*39,-67,217),49,24,'x',n=12)
        a.shaft('Brace','carbon',(x+sign*50,-67,217),26,10,'x',n=6,detail=True)
        a.shaft('Block','steel',(x*.66,239,220),34,320,'y')
        a.shaft('Ram','nickel',(x*.66,43,220),19,148,'y')
    for i in range(5):
        a.ring('Pivot',['armour','cold','copper','steel','carbon'][i],(0,-114-54*i,205),116+i*4,28,55,'y')
        a.ring('Live','hot' if hot else 'live',(0,-135-54*i,205),121+i*4,7,8,'y')
    for i in range(12):
        rad=i*pi/6
        a.flat('Pivot','cold' if i%2 else 'steel',(118*sin(rad),-374,205+118*cos(rad)),
               (59,117,12),(12,30*i,0))
    a.shaft('Pivot','dark',(0,-197,205),86,14,'y')
    a.ring('Live','hot' if hot else 'live',(0,-219,205),83,9,11,'y')
    a.panel('Brace','steel',(0,290,231),(95,193,66),21)
    for n in range(3):
        a.flat('Live','hot' if hot else 'mint',(0,255+35*n,269),(68,14,6))


def optical(a, variant):
    dome=variant in ('survey','ir','canopy')
    a.panel('Block','carbon',(0,0,120),(384,870,69),52,taper=.81)
    if dome:
        y=173
        a.shaft('Brace','armour',(0,y,174),152,65,n=32)
        a.ring('Pivot','cold',(0,y,209),151,22,26)
        a.add('Pivot','glass','sphere(136,segs=28) | scale(1,1,.71) | smooth(angle=55)',(0,y,191))
        a.ring('Pivot','dark',(0,y,278),76,15,14)
        a.ring('Live','violet' if variant=='ir' else 'mint',(0,y,286),64,6,8)
        a.shaft('Pivot','blue',(0,y,288),55,9)
        a.shaft('Pivot','glass',(8,y+7,293),37,4)
        a.add('Pivot','cold','arc_tube(center=(0,0,0),rx=139,rz=109,start=2,end=178,r=7)',(0,y-8,192))
        for x in (-80,80):
            a.dial('Rotor',(x,-150,165),72,14,'hot' if variant=='ir' else 'live')
        a.panel('Brace','steel',(0,-343,169),(325,146,32),26)
        for i in range(7):
            a.shaft('Live','mint',((i-3)*37,-341,190),9,12)
    else:
        a.panel('Brace','steel',(0,20,160),(361,764,27),43,taper=.88)
        a.flat('Pivot','dark',(0,60,184),(293,610,29))
        for j in range(9):
            for i in range(5):
                x=(i-2)*52
                y=319-j*63+(i%2)*17
                a.shaft('Pivot','blue' if (i+j)%3 else 'brass',(x,y,204),26,12,n=6)
                a.shaft('Live','mint' if i==2 else 'cold',(x,y,212),10,6,n=6,detail=True)
        a.shaft('Brace','copper',(0,-314,189),27,319,'x')
        a.fasten('Brace',[(s*156,t,177) for s in (-1,1) for t in (-311,0,296)],7)


def circuits(a, variant):
    # Concentric induction engine in the core. A graphite switchboard and
    # removable ceramic processor packs in the parallel controller.
    reactor=variant=='core'
    a.panel('Block','carbon',(0,-2,122),(366,873,76),49,taper=.91)
    a.flat('Block','blue',(0,0,165),(299,798,15))
    for side in (-1,1):
        for i in range(9):
            a.flat('Brace','copper',(side*128,-328+83*i,183),(24,57,19),detail=True)
    if reactor:
        for i in (-1,0,1):
            y=i*277
            a.shaft('Rotor','dark',(0,y,203),117,61,n=32)
            for j in range(4):
                a.ring('Rotor','copper' if j%2 else 'steel',(0,y,226+j*12),118-17*j,12,21)
            a.ring('Live','violet',(0,y,263),81,9,16)
            a.add('Live','live','sphere(52,segs=20) | scale(1,1,.65)',(0,y,257))
            for j in range(6):
                rad=j*pi/3
                a.flat('Rotor','cold',(92*sin(rad),y+92*cos(rad),267),(12,54,17),(0,0,-j*60))
    else:
        for i in range(4):
            y=-254+i*166
            a.panel('Brace','brass',(0,y,186),(176,146,31),18)
            a.panel('Brace','ceramic',(0,y,206),(154,117,22),12)
            a.flat('Block','carbon',(0,y,221),(108,79,11))
            for sign in (-1,1):
                for j in range(7):
                    a.flat('Loom','brass',(sign*90,y+j*15-45,204),(24,7,9),detail=True)
            a.flat('Live','mint',(0,y,228),(44,14,6))


def airfoil(a, variant):
    a.panel('Block','carbon',(0,-19,116),(334,835,56),39,taper=.61)
    a.shaft('Brace','steel',(0,0,162),37,724,'y')
    for y in (-341,0,341):
        a.shaft('Brace','brass',(0,y,162),47,51,'y')
    if variant=='fin':
        points=[(-355,-24),(394,-24),(-82,211),(-273,194)]
        a.add('Pivot','steel',f'extrude2d({loop(points)},-14,14)',(0,0,171),(90,0,90))
        a.add('Pivot','carbon','extrude2d([(-272,159),(-125,176),(-150,207),(-272,196)],-17,17)',(0,0,171),(90,0,90))
        a.hose('Live','mint',[(0,389,154),(0,-83,382),(0,-269,366)],6)
    else:
        for sign in (-1,1):
            for idx in range(5):
                x=(91-idx*5)*sign
                m='ceramic' if variant in ('skin','film') else 'steel'
                a.panel('Vanes',m if idx%2 else 'armour',(x,idx*146-289,168+(idx%2)*9),
                        (140-idx*8,156,32),21,(9,-sign*14,-sign*16),taper=.76)
                a.flat('Live','live',(x+sign*31,idx*146-304,199),(8,94,6),(9,-sign*14,-sign*16))
        a.fasten('Brace',[(0,y,209) for y in (-341,0,341)])


def structural(a, variant):
    # Machined clevises and slot trusses.
    a.panel('Block','armour',(0,0,129),(341,839,88),45,taper=.85)
    for s in (-1,1):
        a.flat('Block','dark',(s*80,-12,174),(82,650,15))
        a.shaft('Ram','nickel',(s*81,-60,207),28,548,'y')
        a.shaft('Brace','carbon',(s*81,201,207),44,211,'y')
        a.shaft('Brace','brass',(s*81,95,207),51,40,'y')
    for y in (-328,322):
        a.shaft('Brace','cold',(0,y,206),35,354,'x')
        for s in (-1,1):a.shaft('Brace','copper',(s*158,y,206),52,47,'x')
    a.flat('Live','hot',(0,0,204),(19,650,9))
    for i in range(5):
        a.flat('Pivot','steel',(0,-221+90*i,251),(273,24,21),(0,0,(-1)**i*17))


def breakthrough(a, code):
    """Additional working hardware above the stock service pack.

    A uniform flange lets the workshop use the same fixture for every
    machine, while each family has a different cross-section, actuator
    and swept volume. The last stage retracts inside the outer cheek.
    """
    if code in ('engine','vector'):
        # Segmented dilating tailcone. Hold the inlet ends to the nozzle
        # bearing as the tips splay. The vector model uses the same hinge.
        a.ring('Level6Pivot','armour',(0,-342,205),157,15,49,'y')
        a.ring('Level6Pivot','brass',(0,-352,205),159,5,13,'y')
        for k in range(16):
            az=k*pi/8
            x,z=153*sin(az),205+153*cos(az)
            a.flat('Level6Pivot','cold' if k%2 else 'copper',(x,-366,z),
                   (21,72,11),(0,k*22.5,0))
            a.panel('Level7Iris','steel' if k%2 else 'armour',(x,-409,z),
                    (55,114,12),8,(0,k*22.5,0),taper=.86)
            a.flat('Level7Iris','mint' if code=='vector' else 'hot',
                   (158*sin(az),-448,205+158*cos(az)),(24,26,6),(0,k*22.5,0))
        for side in (-1,1):
            a.shaft('Level6','nickel',(side*109,-81,336),12,189,'y')
            a.ring('Level6','copper',(side*109,-23,336),20,9,84,'y')
    elif code in ('cycle','intake','bleed'):
        for y in ((-204,208) if code=='bleed' else (-204,)):
            a.ring('Level6','carbon',(0,y,248),181,18,55)
            a.ring('Level6','cold',(0,y,273),182,18,11)
            for j in range(10):
                r=j*pi/5
                a.flat('Level6','copper',(167*sin(r),y+167*cos(r),283),(22,20,14),(0,0,-36*j))
            a.ring('Level7Spool','blue',(0,y,273),157,14,19)
            a.ring('Level7Spool','live',(0,y,285),151,6,7)
            a.add('Level7Spool','cold','cone(43,13,75,segs=24)',(0,y,264))
            for j in range(9):
                r=j*pi*2/9
                a.flat('Level7Spool','ceramic' if j%3 else 'brass',
                       (91*sin(r),y+91*cos(r),268),(35,122,11),(12,-21,-40*j+11))
    elif code in ('fusion','radome','canopy'):
        # Independent autofocus barrel suspended on two transverse bearings.
        for sign in (-1,1):
            a.panel('Level6','carbon',(sign*103,254,271),(43,148,124),14,(0,sign*6,0))
            a.shaft('Level6','cold',(sign*102,254,307),37,88,'x')
            a.shaft('Level6','brass',(sign*146,254,307),29,11,'x',10)
        a.ring('Level6','steel',(0,254,297),85,18,58)
        a.ring('Level6','live',(0,254,326),75,6,9)
        a.shaft('Level6','glass',(0,254,323),62,13)
        a.ring('Level7Lens','carbon',(0,254,342),78,16,51)
        a.ring('Level7Lens','nickel',(0,254,367),74,7,6)
        a.add('Level7Lens','glass','sphere(59,segs=24) | scale(1,1,.36) | smooth(angle=40)',(0,254,359))
        a.ring('Level7Lens','violet',(0,254,372),47,5,4)
        for j in range(8):
            r=j*pi/4
            a.flat('Level7Lens','steel',(78*sin(r),254+78*cos(r),347),(19,12,36),(0,0,-45*j))
    elif code in ('tail','morph','wing','thermal','skin','film'):
        # Six leaves fold independently on fore-aft pins. Open position
        # fans the two banks out without stretching the meshes.
        heat=code=='thermal'
        depth=183 if heat else 160
        for s in (-1,1):
            a.shaft('Level6','cold',(s*128,8,296),17,701,'y')
            for y in (-312,1,314):
                a.shaft('Level6','carbon',(s*128,y,262),25,77)
                a.ring('Level6','brass',(s*128,y,296),25,9,49,'y')
            for j in range(3):
                y=-197+216*j
                a.panel('Level7Foil','ceramic' if code in ('skin','film') else 'steel',
                        (s*151,y,309),(129,depth,19),24,(0,-6*s,-12*s),taper=.53)
                a.flat('Level7Foil','hot' if heat else 'mint',
                       (s*178,y-9,322),(9,depth-49,7),(0,-6*s,-12*s))
    elif code in ('tank','keel'):
        for s in (-1,1):
            a.shaft('Level6','armour',(s*91,4,299),41,319,'y')
            a.ring('Level6','brass',(s*91,157,299),47,9,34,'y')
            a.shaft('Level7Slides','nickel',(s*91,228,299),23,181,'y')
            a.shaft('Level7Slides','carbon',(s*91,305,299),31,42,'y')
            a.hose('Level6','copper',[(s*92,-116,327),(s*92,-217,327),
                                     (s*143,-258,277),(s*143,-318,231)],9)
        a.shaft('Level7Slides','steel',(0,320,299),25,243,'x')
        a.ring('Level7Slides','mint',(0,320,299),31,8,67,'x')


def technology(a, code):
    # Two additional expansion plates, skirt and louvres. The laboratory
    # flywheel and prototype bypass actuator are independent structural parts.
    for sign in (-1,1):
        a.flat('Level4','copper',(sign*175,126,169),(23,427,23))
        a.shaft('Level5','steel',(sign*191,0,177),18,668,'y')
        a.ring('Level5','nickel',(sign*191,-186,177),28,12,59,'y')
        a.panel('Level6','cold',(sign*194,57,199),(72,630,37),26,(0,sign*17,0),taper=.6)
        a.flat('Level6','hot',(sign*201,216,222),(19,158,9))
        a.panel('Level7','armour',(sign*160,-132,237),(73,564,47),28,(0,-sign*15,0),taper=.72)
        for k in range(4):
            a.flat('Level7','mint',(sign*165,21-87*k,267),(53,39,13),(18,0,-14*sign))
    stamp=TECH.index(code)
    breakthrough(a,code)
    # Laser-etched serial stripes remain identifiable at mid range.
    for j in range(5):
        a.flat('Block','orange' if (stamp+1)&(1<<j) else 'steel',((j-2)*36,490,134),(19,78,8))


def secondary(a, code):
    # Interfaces share a mechanical pitch. Their exposed service hardware
    # differs: lateral reaction jets, thrust bearings, coolant or optics.
    if code in ('puffer','vector'):
        for side in (-1,1):
            for y in (108,251,386):
                a.shaft('Block','armour',(side*114,y,235),62,155,'x')
                a.ring('Pivot','cold',(side*184,y,235),67,16,62,'x')
                a.shaft('Pivot','dark',(side*211,y,235),53,8,'x')
                a.ring('Live','live',(side*215,y,235),39,6,5,'x')
    elif code=='gimbal':
        a.ring('Brace','carbon',(0,-85,207),175,25,48,'y')
        for side in (-1,1):
            a.hose('Ram','copper',[(side*83,317,261),(side*83,72,285),(side*65,-13,360),
                                   (side*62,-72,360)],12)
        a.shaft('Pivot','brass',(0,-88,338),30,64)
    elif code in ('augment','engine'):
        for i in range(3):
            y=-158-70*i
            a.ring('Pivot','carbon',(0,y,211),157,24,47,'y')
            a.ring('Live','hot',(0,y,211),163,13,15,'y')
        for i in range(8):
            rad=i*pi/4
            a.shaft('Brace','brass',(154*sin(rad),-236,211+154*cos(rad)),8,266,'y')
    elif code=='pulse':
        for s in (-1,1):
            a.shaft('Block','blue',(s*99,204,274),54,339,'y')
            for y in (101,270,311):
                a.ring('Live','violet',(s*99,y,274),62,12,21,'y')
        for n in range(4):
            a.flat('Brace','carbon',(0,-211-n*58,328),(263,42,21),(16,0,0))
    elif code in ('ir','fusion'):
        for side in (-1,1):
            a.flat('Brace','armour',(side*131,-30,211),(64,759,75))
            for j in range(10):
                a.flat('Vanes','cold',(side*136,j*72-345,260),(84,41,32),(26,0,0))
    elif code in ('intake','morph','tail'):
        for sign in (-1,1):
            a.panel('Vanes','steel',(sign*127,68,241),(131,726,44),32,(0,sign*24,0),taper=.36)
            a.flat('Live','hot',(sign*98,6,278),(11,433,8))
    elif code in ('film','thermal','bleed'):
        for j in range(6):
            a.ring('Brace','copper',(0,-314+j*121,127),170,6,12,'y')
    elif code=='keel':
        for s in (-1,1):
            a.hose('Brace','nickel',[(s*102,-368,161),(s*102,-257,299),
                                      (s*102,249,299),(s*102,371,161)],14)


def machine(code):
    a=Assembly(code)
    if code=='rail':
        cradle(a)
        return a
    cartridge(a)
    if code in ('radiator','thermal'): thermal(a,code)
    elif code in ('bus','cryo','ferry','tank'): cylinders(a,code)
    elif code in ('compressor','bleed','intake','cycle'): fan(a,code)
    elif code in ('pulse','puffer','gimbal','augment','vector','engine'): nozzle(a,code)
    elif code in ('ir','survey','fusion','radar','radome','canopy'): optical(a,code)
    elif code in ('skin','film','fin','morph','wing'): airfoil(a,code)
    elif code in ('tail','keel'): structural(a,code)
    elif code in ('computer','core'): circuits(a,code)
    else: raise ValueError(code)
    secondary(a,code)
    if code in TECH: technology(a,code)
    return a
