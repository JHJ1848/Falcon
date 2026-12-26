"""Editable machining instructions for the Falcon landing systems.

All inputs here are millimetres in the aircraft's rig space (+X right,
+Y up, -Z nose). Geometry is made by Forma in Z-up coordinates. Only
the writer changes basis. Each 'part' becomes a watertight solid. The
packer batches the solids that actually move together.
"""
from math import cos, sin, tau, radians

# sRGB paint, roughness, metalness, wear. Atlas order is significant.
FINISH = {
    'tread':   ('333437', .85, .01, .37),
    'rubber':  ('22252a', .77, .01, .12),
    'cavity':  ('142029', .68, .21, .15),
    'carbon':  ('383f46', .62, .26, .42),
    'enamel':  ('c4c9c5', .41, .32, .36),
    'paint':   ('8b9ca3', .49, .46, .42),
    'alloy':   ('73838c', .38, .76, .56),
    'bearing': ('46525a', .36, .84, .37),
    'nickel':  ('bec7c9', .25, .88, .25),
    'chrome':  ('e2e9e9', .15, .97, .10),
    'brass':   ('b19056', .37, .74, .38),
    'warning': ('edb33c', .47, .20, .54),
    'lock':    ('cf462d', .43, .18, .55),
    'shell':   ('586a77', .47, .55, .49),
    'lip':     ('93a6b0', .35, .67, .67),
    'blue':    ('285777', .45, .55, .28),
}


def point(p):
    x, y, z = p
    return f'({x:.5f},{-z:.5f},{y:.5f})'


def ring(n, radius, x, phase=0):
    """Circle of bolt centres in the wheel plane."""
    return [(x, radius*cos(tau*i/n+phase), radius*sin(tau*i/n+phase)) for i in range(n)]


def points(locations):
    return '[' + ','.join(point(p) for p in locations) + ']'


def path(points2):
    return '[' + ','.join(f'({x:.5f},{y:.5f})' for x,y in points2) + ']'


class Mill:
    def __init__(self, coarse=False):
        self.coarse = coarse
        self.source = ['units("mm")']
        self.counts = {}

    def set(self, name):
        self.group = name

    def put(self, title, expr, paint, fine=False):
        if fine and self.coarse:
            return
        name = self.group + '_' + title
        i = self.counts.get(name, 0)
        self.counts[name] = i+1
        if i:
            name += str(i+1)
        col, rough, metal, _ = FINISH[paint]
        c = tuple(round(v / 255., 4) for v in bytes.fromhex(col))
        self.source.append(f'{name} = {expr} | mat("{paint}",color={c},roughness={rough},metallic={metal}) | group("{self.group}")')

    def segs(self, n):
        return max(8,n//2) if self.coarse and n > 8 else n

    @staticmethod
    def shift(p):
        x,y,z = p
        return f' | move({x:.5f},{-z:.5f},{y:.5f})'

    def cyl(self, name, radius, length, p, paint, axis='y', n=16, bevel=0, fine=False):
        expr = f'cyl({radius},{length},segs={self.segs(n)})'
        if not self.coarse:
            if bevel:
                expr += f' | bevel(top_rim,{bevel},2) | bevel(bottom_rim,{bevel},2)'
            if n > 8:
                expr += ' | smooth(angle=36)'
        expr += {'x':' | rot(0,90,0)', 'y':'', 'z':' | rot(90,0,0)'}[axis]
        self.put(name,expr+self.shift(p),paint,fine)

    def batch(self, name, radius, length, places, paint, axis='x', n=8, fine=True):
        ax={'x':'x','y':'z','z':'y'}[axis]
        expr=f'cyl({radius},{length},axis={ax},segs={self.segs(n)},at={points(places)})'
        self.put(name,expr,paint,fine)

    def box(self,name,dims,p,paint,b=0,ang=(0,0,0),fine=False):
        x,y,z=dims
        expr=f'box({x},{z},{y})'
        if b and not self.coarse:
            expr+=f' | bevel(all,{b})'
        if ang!=(0,0,0):
            # Rotations are intrinsic in Forma. All component operations
            # use single-axis rotations in the aircraft space.
            expr+=f' | rot({ang[0]},{-ang[2]},{ang[1]})'
        self.put(name,expr+self.shift(p),paint,fine)

    def tube(self,name,radius,pts,paint,fine=True):
        self.put(name,f'tube({points(pts)},r={radius}) | smooth(angle=42)',paint,fine)

    def bush(self,name,outer,bore,width,x,paint,n=32,fine=False):
        self.put(name,f'pipe({outer},{bore},{width},segs={self.segs(n)}) | smooth(angle=33) | rot(0,90,0)'+self.shift((x,0,0)),paint,fine)

    def xz_plate(self, name, polygon, y0, y1, paint, holes=(), fine=False, rotate=0, origin=(0,0,0)):
        # Outline and bores are supplied in the X/Z plane.
        poly=lambda pts:path([(x,-z) for x,z in pts])
        cuts = ',holes=[' + ','.join(map(poly,holes)) + ']' if holes else ''
        expr = f'extrude2d({poly(polygon)},{y0},{y1}{cuts})'
        if rotate:
            expr+=f' | rot(0,{-rotate},0)'
        self.put(name,expr+self.shift(origin),paint,fine)

    def wheel(self):
        self.set("Roll")
        # Crown, radiused shoulders, twin balancing ridges, sidewall and
        # recessed bead are turned on one profile. R = 385, section = 225.
        profile = [(236,-94),(282,-109),(321,-112),(342,-108),(365,-97),
                   (377,-82),(382,-68),(385,-53)]
        if not self.coarse:
            # Four water escape grooves, each with a 7.5 mm rounded root.
            for x in (-42,-14,14,42):
                profile.extend([(385,x-5),(383,x-3.8),(377.5,x-2.9),
                                (377.5,x+2.9),(383,x+3.8),(385,x+5)])
        profile+= [(385,53),(382,68),(377,82),(365,97),(342,108),(321,112),(282,109),(236,94)]
        if self.coarse:
            profile = [(236,-94),(320,-111),(373,-87),(385,-56),(385,56),(373,87),(320,111),(236,94)]
        n=20 if self.coarse else 64
        rim = f'revolve({path(profile)},segs={n}) | cut(cyl(217,275,segs={n})) | smooth(angle=38) | rot(0,90,0)'
        self.put('Tyre',rim,'tread')
        # White inspection stripe and geometry on the side wall make
        # wheel speed perceptible even when rolling slowly on the deck.
        self.bush('SidewallBand',325,300,2.2,111.3,'rubber',64,True)
        self.bush('BeadStrip',271,263,3,104.7,'rubber',64,True)
        self.bush('RimLip',227,189,199,0,'nickel',48)
        self.bush('DirtSeal',234,226,191,0,'carbon',48,True)
        self.bush('Channel',197,178,160,-13,'alloy',40,True)
        self.cyl('BrakeRotor',188,40,(-82,0,0),'bearing','x',36)
        self.bush('CarbonDisc',174,72,14,-106,'carbon',32,True)
        self.bush('Liner',183,166,8,-110,'brass',32,True)
        self.bush('HubLip',212,189,11,98,'enamel',48,True)
        self.cyl('Backing',182,26,(-18,0,0),'cavity','x',36)
        if not self.coarse:
            # Actual through holes, not dots painted onto a disc.
            web='cyl(193,35,segs=48,axis=x) | cut(cyl(26,60,axis=x,segs=12),at='+points(ring(10,131,0))+')'
            self.put('Forging',web + self.shift((44,0,0)),'enamel')
            self.batch('SeatBeads',9,9,ring(10,165,65,tau/20),'bearing',n=10)
            self.batch('SeatBolts',6.2,14,ring(10,165,68,tau/20),'nickel',n=6)
            self.bush('NutRetainer',103,80,14,68,'paint',36,True)
            self.batch('Nuts',8,18,ring(10,92,80),'nickel',n=6)
            self.bush('Seam',82,78,7,82,'carbon',32,True)
            self.box('Mark',(4,46,12),(111,316,0),'warning',1.4)
            self.box('Witness',(5,31,10),(103,224,0),'lock',1.3)
            self.batch('MouldDots',3.4,3,ring(24,290,110),'rubber')
            # Circumferential stencil on one quarter of the side wall.
            for i in range(8):
                phi=radians(119+i*4.3)
                self.box('Embossed',(2.9,11+5*(i%3),6+8*(i%2)),(112.9,312*cos(phi),312*sin(phi)),'carbon',0,(119+i*4.3,0,0))
            self.cyl('ValveStem',6.2,45,(82,-130,-96),'carbon','x',10)
            self.cyl('ValveCap',7,11,(109,-130,-96),'brass','x',8)
        else:
            self.cyl('Web',191,27,(45,0,0),'enamel','x',22)
            self.batch('Cool',25,12,ring(8,132,58),'bearing',n=8,fine=False)
        self.cyl('AxleBoss',80,99,(45,0,0),'alloy','x',28,3)
        self.cyl('AxleCap',62,19,(101,0,0),'nickel','x',24,3)
        self.cyl('Locknut',28,11,(113,0,0),'bearing','x',6,2)
        self.cyl('SafetyCap',17,8,(121,0,0),'brass','x',12,2,True)
        self.box('Reflector',(4,29,9),(107,298,-88),'enamel',.9,(-16,0,0),True)

    def yz_plate(self, name, polygon, x0, x1, paint, holes=(), fine=False):
        poly = lambda pts:path([(-y,-z) for y,z in pts])
        cuts = ',holes=[' + ','.join(map(poly,holes)) + ']' if holes else ''
        expr = f'extrude2d({poly(polygon)},{x0},{x1}{cuts}) | rot(0,90,0)'
        self.put(name,expr,paint,fine)

    def xy_plate(self,name,polygon,z0,z1,paint,fine=False):
        poly=path(polygon)
        self.put(name,f'extrude2d({poly},{z0},{z1}) | rot(90,0,0)',paint,fine)

    def crown(self,nose):
        self.set(('Nose' if nose else 'Main')+'Crown')
        length=1070 if nose else 830
        pin=927 if nose else 694
        brace=810 if nose else 648
        sign=1 if nose else -1
        self.cyl('Trunnion',94,354,(0,0,0),'alloy','x',24,6)
        self.cyl('ForgedTop',118,206,(0,-174,0),'paint','y',24,12)
        # Cast upper oleo with stepped shoulders, ring seals and oil collars.
        self.cyl('Leg',84,length-226,(0,-(length+202)*.5,0),'enamel','y',24,4)
        for d,r,h,c in [(202,121,34,'alloy'),(290,98,48,'paint'),(length-124,94,26,'alloy'),
                        (length-66,102,73,'enamel'),(length-21,99,16,'bearing'),
                        (length-8,87,11,'nickel'),(length+1,74,12,'rubber')]:
            self.cyl('Collar',r,h,(0,-d,0),c,'y',24,1.75,h<22)
        self.cyl('WearBand',86,29,(0,-343,0),'warning','y',24,fine=True)
        self.cyl('Index',86,9,(0,-376,0),'bearing','y',24,fine=True)
        for d in [196,316,length-115]:
            self.batch('CapScrews',8,15,[(r*cos(tau*i/10),-d,r*sin(tau*i/10)) for i in range(10)
                       for r in [103 if d==196 else 86]],'bearing',axis='y',n=6)
        # Clevis bosses for anti-rotation and drag pins.
        self.box('ScissorBase',(128,77,84),(0,-pin,79),'enamel',8)
        self.cyl('ScissorPin',24,187,(0,-pin,107),'bearing','x',18)
        self.batch('ScissorNut',19,16,[(-94,-pin,107),(94,-pin,107)],'brass',n=6)
        self.box('DragBoss',(104,84,109),(0,-brace,61*sign),'paint',7)
        self.cyl('DragPin',29,202,(0,-brace,110*sign),'nickel','x',16)
        self.batch('DragStop',25,13,[(-98,-brace,110*sign),(98,-brace,110*sign)],'bearing',n=6)
        if not self.coarse:
            # Hard lines around an accumulator with barrel clamps,
            # hydraulic couplings and a lock-out indicator.
            self.cyl('Accumulator',31,251,(-106,-484,0),'alloy','y',18,5)
            for d in [374,584]:
                self.cyl('Clamp',34,15,(-106,-d,0),'nickel','y',16)
                self.box('Mount',(57,15,43),(-82,-d,0),'alloy',2)
            self.cyl('HeadPort',14,38,(-106,-350,0),'brass','y',6)
            self.tube('OilFeed',9,[(-106,-341,0),(-106,-320,0),(-100,-296,30),(-87,-278,89),(-54,-204,106),(-12,-185,104)],'bearing')
            self.tube('Return',7,[(-106,-607,0),(-108,-644,0),(-102,-675,-30),(-83,-724,-61),(-76,-length+39,-63)],'nickel')
            self.tube('Loom',9,[(76,-220,-86),(94,-272,-72),(98,-322,-18),(95,-484,-12),
                                (91,-length+152,-32),(75,-length+62,-69)],'rubber')
            self.box('Sensor',(47,119,38),(3,-492,-88),'bearing',6)
            self.box('Warning',(36,62,4),(3,-482,-108),'lock',1)
            self.box('Serial',(23,22,5),(3,-520,-108),'enamel')
            for sign_x in [-1,1]:
                self.cyl('PivotEnd',72,18,(176*sign_x,0,0),'nickel','x',16,4)
                self.cyl('PivotBolt',48,14,(186*sign_x,0,0),'bearing','x',6)
        if nose:
            # Taxilight bracket, reflector and protected glass.
            self.box('BeaconSaddle',(137,146,63),(0,-536,-93),'paint',9)
            self.cyl('Beacon',65,56,(0,-536,-146),'bearing','z',24,4)
            self.cyl('Lens',55,7,(0,-536,-177),'nickel','z',24,2)
            self.cyl('Bulb',26,7,(0,-536,-181),'enamel','z',16,2,True)
            for s in [-1,1]:
                self.cyl('SteerMotor',28,303,(s*79,-845,28),'paint','y',14,3)
                self.cyl('SteerStem',15,95,(s*79,-1009,28),'chrome','y',12)
                self.box('Keys',(90,28,68),(s*60,-1061,28),'alloy',4)

    def piston(self,nose):
        self.set(('Nose' if nose else 'Main')+'Piston')
        pin=340 if nose else 172
        self.cyl('SlidingOleo',59,800,(0,pin+337,0),'chrome','y',28,2)
        self.cyl('DustCap',71,32,(0,pin+46,0),'bearing','y',20,2)
        self.cyl('Sleeve',77,116,(0,pin-10,0),'enamel','y',20,7)
        self.cyl('JawSeal',79,13,(0,pin-49,0),'paint','y',20,2,True)
        self.box('LowerTab',(94,70,77),(0,pin,74),'enamel',5)
        self.cyl('Pivot',23,163,(0,pin,107),'bearing','x',16)
        self.batch('Lock',17,17,[(-80,pin,107),(80,pin,107)],'brass',n=6)
        # Hydraulic hose is looped above the yoke to allow steering.
        self.tube('Flexible',8,[(-45,pin+55,-30),(-80,pin+80,-57),(-105,pin+128,-61),
                                 (-114,pin+202,-66),(-93,pin+259,-53),(-59,pin+266,-39)],'rubber')

    def axle(self,nose):
        self.set(('Nose' if nose else 'Main')+'Axle')
        if nose:
            # The narrow fork runs between the two tyres, not through them.
            shape=[(-43,-58),(-80,-37),(-84,53),(-50,181),(-47,251),
                   (54,251),(65,138),(95,49),(73,-44),(37,-59)]
            self.xy_plate('Fork',[(-42,-40),(42,-40),(48,230),(47,297),(-47,297),(-48,230)],-46,46,'paint')
            self.yz_plate('Web',[(y,z) for z,y in shape],-40,40,'enamel')
            self.cyl('SteerBase',62,71,(0,287,0),'alloy','y',18,4)
            self.cyl('Kingpin',39,59,(0,311,0),'chrome','y',18)
            self.cyl('Hub',65,101,(0,0,0),'paint','x',22,5)
            self.cyl('Shaft',36,310,(0,0,0),'bearing','x',20)
            self.box('LaunchWeb',(57,55,106),(0,27,-81),'paint',6)
            self.cyl('LaunchLug',33,71,(0,24,-124),'bearing','x',16)
            self.cyl('TowPin',19,89,(0,24,-124),'brass','x',12,1.5)
            self.tube('SteerTube',6,[(40,17,37),(48,93,56),(45,179,53),(35,252,35),(26,283,30)],'carbon')
            self.box('Link',(87,51,42),(0,211,-41),'alloy',4, fine=True)
        else:
            self.cyl('Knuckle',81,159,(0,59,0),'enamel','y',20,12)
            self.cyl('AxleSupport',86,149,(19,0,0),'alloy','x',22,5)
            self.cyl('Shaft',39,261,(126,0,0),'bearing','x',20)
            self.cyl('AxleEnd',50,19,(-58,0,0),'nickel','x',20,4)
            self.cyl('Pin',27,24,(-64,0,0),'bearing','x',6,2,True)
            self.cyl('Index',12,12,(-76,0,0),'brass','x',10,1,True)
            self.cyl('Bushing',84,20,(0,117,0),'paint','y',20,4)
            self.bush('Rotor',154,61,31,110,'carbon',36)
            self.bush('RotorTrack',151,88,12,96,'alloy',32,True)
            self.bush('TorquePlate',116,48,47,90,'bearing',32)
            self.batch('PistonPins',8,23,ring(8,97,64),'brass',n=6)
            self.box('Caliper',(65,105,72),(89,12,147),'paint',7)
            self.box('Lining',(58,90,20),(93,11,182),'carbon',3)
            self.box('LimitMark',(34,20,3),(90,20,193),'lock',1,fine=True)
            self.box('CoolingFin',(29,105,83),(52,18,114),'alloy',4)
            self.tube('BrakePipe',7,[(83,64,154),(68,92,148),(44,127,115),(14,140,68),(8,129,39)],'bearing')
            self.tube('AntiSkid',5,[(35,61,-3),(31,93,-53),(15,92,-81),(-30,62,-93),(-53,20,-69)],'rubber')

    def links(self):
        for upper in (True,False):
            self.set('TopLink' if upper else 'FootLink')
            for side in (-1,1):
                x=side*(67 if upper else 38)
                poly=[(-25,0),(-20,106),(-13,313),(-18,397),(18,397),(14,297),(19,100),(25,0)]
                holes=[] if self.coarse else [[(-8,59),(-5,225),(5,225),(8,59)]]
                self.yz_plate('Arm',poly,x-10,x+10,'paint' if upper else 'alloy',holes)
                self.cyl('Eye',31,24,(x,0,0),'paint','x',16)
                self.cyl('Wrist',25,24,(x,0,397),'alloy','x',16)
            self.box('Brace',(137 if upper else 78,18,26),(0,0,297),'enamel',3, fine=True)
            if upper:
                self.cyl('Knuckle',16,201,(0,0,397),'nickel','x',16)
                self.batch('Kingpin',19,16,[(-93,0,397),(93,0,397)],'bearing',n=6)
                self.cyl('Core',23,60,(0,0,397),'brass','x',16,2,True)
        self.set('DragCylinder')
        self.cyl('Fork',51,133,(0,0,0),'alloy','x',18,4)
        self.cyl('Pin',32,190,(0,0,0),'bearing','x',16)
        self.cyl('Body',49,775,(0,0,438),'paint','z',20,5)
        self.cyl('Sleeve',54,72,(0,0,833),'enamel','z',18,4)
        self.cyl('End',48,48,(0,0,881),'bearing','z',18,2)
        for z in [92,735,811]:
            self.cyl('Band',54,23,(0,0,z),'nickel','z',16,2,True)
        self.cyl('Marker',51,58,(0,0,319),'warning','z',20,0,True)
        self.tube('LockPipe',7,[(44,0,81),(70,0,109),(70,0,747),(44,0,789)],'bearing')
        self.set('DragRod')
        self.cyl('Rod',28,828,(0,0,-435),'chrome','z',20)
        self.cyl('Coupler',41,90,(0,0,-72),'bearing','z',16,3)
        for x in [-65,65]:
            self.box('Tongue',(20,58,98),(x,0,-26),'enamel',6)
            self.cyl('Eye',34,23,(x,0,0),'alloy','x',16)
        self.box('Beam',(143,53,35),(0,0,-65),'enamel',4)


    def bays(self):
        # Two-facet inboard leaf and swept outer leaf. A full-depth tunnel
        # liner overlaps the curved belly, so the lugs are always attached.
        self.set('MainWell')
        under=[(-448,-285),(-295,-273),(-158,-235),(-35,-197),
               (69,-163),(183,-105),(311,-14),(432,63)]
        self.xy_plate('Tub',under+[(432,205),(-448,-92)],-2048,322,'cavity')
        for x,y in [(-437,-290),(414,44)]:
            self.box('Rail',(33,73,2330),(x,y+31,-859),'alloy',8)
            for z in (-1854,-921,136):
                self.cyl('Hinge',31,159,(x,y,z),'paint','z',14,4)
                self.cyl('Knuckle',16,206,(x,y,z),'nickel','z',12,2,True)
        for x in (-142,142):
            self.box('Block',(87,234,241),(x,-101,13),'bearing',13)
            self.cyl('Hub',109,103,(x,-93,0),'alloy','x',20,4)
            self.box('Clevis',(52,175,127),(x*.61,-190,-1680),'paint',6)
        self.box('Strap',(209,67,173),(0,-199,-1680),'bearing',5)
        self.cyl('Pin',43,246,(0,-247,-1680),'alloy','x',14)
        self.tube('Feed',15,[(-229,-255,-1918),(-216,-265,-1711),
                 (-215,-265,-697),(-137,-247,-580),(-140,-235,-89)],'brass')
        self.set('MainInner')
        self.xy_plate('Shell',[(0,0),(151,12),(286,49),(407,88),(407,107),
                       (286,68),(151,31),(0,19)],-2036,312,'shell')
        self.xy_plate('Spar',[(0,0),(24,2),(24,25),(0,24)],-2030,306,'lip')
        self.box('Edge',(16,22,2341),(398,96,-858),'alloy',3)
        self.box('Doubler',(81,9,719),(224,28,-1388),'alloy',2,(0,0,15),True)
        self.batch('Studs',5,7,[(31,2,k) for k in range(-1949,292,142)],'nickel',axis='y',n=8)
        self.set('MainOuter')
        self.xy_plate('Shell',[(0,0),(-109,-74),(-221,-169),(-360,-232),(-457,-254),
                   (-457,-234),(-360,-212),(-221,-149),(-109,-54),(0,20)],-2037,311,'shell')
        self.box('Rim',(17,19,2344),(-450,-244,-859),'lip',3)
        for z in (-1954,-1090,-463,220):
            self.box('Form',(243,22,21),(-113,-58,z),'paint',3,(0,0,36),True)
            self.box('Spar',(239,30,21),(-335,-181,z),'paint',3,(0,0,20),True)
        self.box('Band',(140,8,47),(-295,-207,-1867),'warning',1,(0,0,24),True)
        self.box('Latch',(116,20,177),(-346,-234,120),'alloy',6,(0,0,20),True)
        self.batch('Screws',5.1,8,[(-432,-248,k) for k in range(-1914,299,132)],'nickel',axis='y',n=8)

        self.set('NoseWell')
        outer=[(-353,-264),(-296,-325),(296,-325),(353,-264),(353,2212),(282,2348),(-282,2348),(-353,2212)]
        self.xz_plate('Liner',outer,-4,126,'cavity')
        for side in (-1,1):
            self.box('Lip',(29,101,2456),(side*333,36,976),'bearing',5)
            self.box('Fork',(70,161,205),(side*142,55,0),'alloy',11)
            self.box('Stay',(54,113,166),(side*78,4,2104),'alloy',5)
            for z in (-196,895,2081):
                self.cyl('DoorPin',22,148,(side*339,-14,z),'paint','z',12,2)
                self.cyl('Plug',9,201,(side*339,-14,z),'brass','z',10,2,True)
            self.tube('LinerPipe',13,[(side*193,-13,-118),(side*254,-13,7),
                      (side*254,-13,1954),(side*173,-13,2103)],'bearing')
        self.cyl('RodAxle',38,260,(0,-14,2104),'nickel','x',16)
        self.set('NoseDoor')
        outer=[(-336,-304),(-71,-304),(0,-245),(0,2221),(-79,2330),(-336,2330)]
        self.xz_plate('Shell',outer,0,19,'shell')
        self.box('Rib',(25,29,2466),(-61,22,993),'alloy',3)
        self.box('Rim',(15,20,2609),(-328,8,1013),'lip',3)
        self.batch('Attach',6,8,[(-25,1,z) for z in range(-114,2203,158)],'nickel',axis='y')
        for z in (-152,495,1523,2071):
            self.box('Form',(266,28,26),(-169,29,z),'paint',5,fine=True)
        self.box('Stencil',(162,7,44),(-185,0,-88),'warning',1,fine=True)
        self.box('Latch',(121,12,124),(-183,-1,1836),'bearing',3,fine=True)
        self.box('LatchHead',(78,12,81),(-183,-4,1836),'nickel',4,fine=True)

    def brake(self):
        # The speed brake has a cambered upper surface following the
        # dorsal spine. Two parallel rams share a driven yoke.
        self.set('AirDeck')
        section=[(-536,-182),(-421,-85),(-290,-42),(0,-13),
                 (290,-42),(421,-85),(536,-182),(536,-254),(-536,-254)]
        self.xy_plate('Bed',section,3,1692,'cavity')
        for x in (-307,307):
            self.box('Fork',(99,113,145),(x,-99,692),'bearing',8)
            self.cyl('Pin',21,114,(x,-95,679),'nickel','x',16,3)
        self.cyl('Spar',37,989,(0,-59,42),'alloy','x',22,3)
        self.set('AirPanel')
        section=[(-547,-123),(-419,-64),(-284,-22),(-94,5),
                 (0,8),(94,5),(284,-22),(419,-64),(547,-123)]
        self.xy_plate('Shell',section+[(x,y-35) for x,y in reversed(section)],7,1735,'shell')
        self.xy_plate('Wear',section+[(x,y-43) for x,y in reversed(section)],1723,1751,'lip')
        for side in (-1,1):
            x=side*307
            self.cyl('Leaf',49,120,(x,-45,37),'bearing','x',18)
            self.box('Seat',(66,66,89),(x,-76,1320),'paint',5)
            self.cyl('Gudgeon',23,97,(x,-97,1320),'nickel','x',18,3)
            self.box('Underbar',(39,26,1584),(x,-68,891),'alloy',5,fine=True)
            self.box('SideMember',(48,21,1608),(side*463,-113,871),'bearing',4,(0,0,-side*25),True)
            self.batch('Rivets',5,8,[(side*347,-40,z) for z in range(79,1697,133)],'nickel',axis='y')
            self.box('Caution',(26,7,248),(side*481,-92,1512),'warning',1,(0,0,-side*25),True)
            self.box('Edge',(16,28,1690),(side*542,-138,874),'lip',4,(0,0,-side*25))
        self.box('Stiffener',(64,15,1580),(0,-34,857),'alloy',3,fine=True)
        if not self.coarse:
            for z in [267,641,1035,1411]:
                self.xy_plate('Frame',[(-366,-55),(-72,-24),(72,-24),(366,-55),(366,-97),
                               (57,-62),(-57,-62),(-366,-97)],z,z+21,'paint')
            self.box('Access',(176,9,212),(0,12,1118),'alloy',3)
            self.batch('Screws',6,8,[(x,18,z) for x in [-66,66] for z in [1037,1194]],'nickel',axis='y')
        self.set('BrakeBarrels')
        for x in [-307,307]:
            self.cyl('Housing',41,533,(x,0,274),'paint','z',20,3)
            self.cyl('Boot',49,75,(x,0,512),'bearing','z',20,3)
            self.cyl('Seal',34,30,(x,0,552),'brass','z',16,2,True)
            self.cyl('Fork',39,115,(x,0,0),'alloy','x',16,4)
        self.set('BrakeRods')
        for x in [-307,307]:
            self.cyl('Piston',24,543,(x,0,-269),'chrome','z',16)
            self.cyl('Joint',30,80,(x,0,-33),'alloy','z',16,3)
            self.cyl('Clevis',27,94,(x,0,0),'bearing','x',16)

    def flap(self):
        # Fowler panels for the two fixed wing aircraft. The mirrored
        # instance scales the span, the chord is common to all panels.
        self.set('FlapGuide')
        for x in (188,1400,2610):
            self.box('Guide',(71,76,451),(x,41,-61),'bearing',9)
            self.cyl('Piston',21,330,(x,-1,45),'nickel','z',14)
            self.cyl('Hinge',32,100,(x,-8,116),'alloy','x',16,3)
        self.set('FlapPanel')
        outer=[(0,0),(2800,0),(2800,291),(2746,406),(104,406),(0,360)]
        self.xz_plate('Foil',outer,-28,21,'shell')
        self.box('Rod',(2705,29,38),(1398,-22,68),'alloy',4)
        self.box('Edge',(2615,28,34),(1421,-4,401),'lip',5)
        for x in (188,1400,2610):
            self.cyl('Rail',23,257,(x,2,-61),'alloy','z',18)
            self.box('Cover',(82,36,342),(x,-31,93),'bearing',6)
            self.cyl('Stop',28,93,(x,-23,107),'nickel','x',16)
        self.batch('FlushBolts',7,8,[(x,-28,z) for x in range(131,2772,159) for z in [121,318]],'nickel',axis='y')
        self.box('Caution',(116,6,119),(87,-29,196),'warning',1,fine=True)

    def hook(self):
        self.set('TailMount')
        base=[(-190,-141),(-127,-236),(127,-236),(190,-141),(174,663),(86,1104),(-86,1104),(-174,663)]
        self.xz_plate('Well',base,-19,183,'cavity')
        for s in (-1,1):
            self.box('Lug',(60,145,231),(s*109,17,0),'alloy',9)
            self.cyl('Boss',80,91,(s*97,0,0),'paint','x',20,5)
            self.batch('Bolts',11,16,[(s*152,0,z) for z in [0,355,533]],'nickel',axis='y',n=6)
        self.cyl('Pivot',43,312,(0,0,0),'nickel','x',16,4)
        self.box('Socket',(95,106,97),(96,57,650),'alloy',7)
        self.cyl('SocketPin',24,148,(103,35,650),'nickel','x',14)
        self.set('HookArm')
        self.cyl('RootPin',70,125,(0,0,0),'bearing','x',20,4)
        self.cyl('Shank',53,1891,(0,0,993),'alloy','z',20,4)
        self.cyl('Bush',62,121,(0,0,1913),'bearing','z',20,5)
        self.cyl('Cover',59,692,(0,0,543),'enamel','z',20,3)
        self.cyl('LockSleeve',64,178,(0,0,99),'bearing','z',20)
        for z in [926,1203,1480,1757]:
            self.cyl('Stripe',54,119,(0,0,z),'warning','z',20)
        self.cyl('Stop',61,57,(0,0,1824),'nickel','z',16,3,True)
        self.cyl('Bearing',66,89,(0,0,1129),'bearing','z',20)
        self.cyl('ActuatorPin',32,218,(0,0,1129),'nickel','x',16)
        self.set('HookPoint')
        # The local origin is the point used by the deck wire solver.
        self.cyl('Slide',36,1863,(0,10,-966),'bearing','z',18)
        self.cyl('ShoeSeat',43,304,(0,21,-177),'nickel','z',18,4)
        self.yz_plate('Grab',[(-22,-159),(-13,-41),(-20,0),(5,19),(45,9),(96,-27),
                      (106,-94),(88,-121),(65,-119),(71,-74),(47,-47),(31,-65),(46,-170)],-43,43,'alloy')
        self.cyl('Eye',25,126,(0,24,-112),'bearing','x',14,2)
        self.cyl('Damper',23,103,(0,77,-45),'brass','x',16,2,True)
        self.set('HookCylinder')
        self.cyl('Body',33,366,(0,0,171),'paint','z',16,3)
        self.cyl('Swivel',42,108,(0,0,0),'alloy','x',16,3)
        self.cyl('Seal',36,52,(0,0,344),'bearing','z',16,3)
        self.set('HookRod')
        self.cyl('Extension',19,341,(0,0,-170),'chrome','z',14)
        self.cyl('Pivot',32,132,(0,0,0),'bearing','x',16,3)

    def write(self):
        self.wheel()
        for nose in [False,True]:
            self.crown(nose)
            self.piston(nose)
            self.axle(nose)
        self.links()
        self.bays()
        self.brake()
        self.flap()
        self.hook()
        return '\n'.join(self.source)+'\n'
