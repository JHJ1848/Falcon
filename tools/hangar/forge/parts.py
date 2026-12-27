"""Forma 0.4.5 assembly vocabulary. Millimetres, X starboard, Y forward, Z out.
The fixture datum is the local tangent plane on the aircraft. Motor carriage
and both shoes slide in Y. Only the skids and connector pins enter the skin.
"""
from math import sin, cos, pi

# sRGB coatings, metalness, microfacet roughness
FINISH = {
    'carbon': ('14202b', .68, .43), 'armour': ('384b5c', .76, .35),
    'steel': ('718698', .83, .30), 'cold': ('b6c8d6', .86, .25),
    'nickel': ('dde7ed', .94, .20), 'dark': ('060c13', .25, .61),
    'rubber': ('171c20', .12, .65), 'copper': ('b26a3c', .84, .28),
    'brass': ('dcab64', .87, .30), 'ceramic': ('ced6cf', .24, .38),
    'orange': ('ef7429', .41, .36), 'red': ('ab332c', .46, .39),
    'blue': ('1a5b78', .82, .18), 'glass': ('14475d', .43, .08),
    'live': ('53ebfa', .26, .19), 'hot': ('ffaf48', .22, .25),
    'mint': ('71ffbe', .25, .16), 'violet': ('b39bff', .31, .19),
}
LIGHTS = ('live', 'mint', 'hot', 'violet')


def data(values):
    return '(' + ','.join(f'{v:.5f}'.rstrip('0').rstrip('.') for v in values) + ')'


def loop(points):
    return '[' + ','.join(data(p) for p in points) + ']'


def octagon(w, length, chamfer, cx=0, cy=0, taper=1.0):
    x, y, b = w / 2, length / 2, chamfer
    return [(cx + i * (taper if j > 0 else 1), cy+j) for i, j in [
        (-x+b,-y),(x-b,-y),(x,-y+b),(x,y-b),(x-b,y),(-x+b,y),(-x,y-b),(-x,-y+b)]]


def profile(w, length, height, chamfer=25, shift=0, taper=1.0):
    """Milled shoulder with a narrowed upper lip and sloped leading edge."""
    c = min(chamfer, .2*w, .2*length)
    b = min(c*.45, height*.24)
    bottom = octagon(w, length, c, taper=taper)
    lip = octagon(w-2*b, length-2*b-abs(shift), c*.75, cy=shift*.5, taper=taper)
    return 'loft([(-%.3f,%s),(%.3f,%s),(%.3f,%s)],segs=8)' % (
        height/2,loop(bottom),height/2-b,loop(bottom),height/2,loop(lip))


class Assembly:
    def __init__(self, code):
        self.code = code
        self.lines = ['units("mm")']
        self.ids = {}

    def add(self, group, mat, expr, pos=(0,0,0), rot=(0,0,0), detail=False):
        name = f'{group}_{mat}_{len(self.ids):03}'
        self.ids[name] = (group, mat, detail)
        line = name + ' = ' + expr
        if any(rot): line += ' | rot' + data(rot)
        if any(pos): line += ' | move' + data(pos)
        rgb, metal, rough = FINISH[mat]
        col = data(int(rgb[i:i+2],16)/255 for i in (0,2,4))
        emission = (',emissive='+col+',emissive_strength=2.5') if mat in LIGHTS else ''
        line += f' | mat("{mat}",color={col},metallic={metal},roughness={rough}{emission})'
        self.lines.append(line)

    def panel(self, g, mat, pos, dim, chamfer=14, rot=(0,0,0), **kw):
        w,l,h = dim
        self.add(g,mat,profile(w,l,h,chamfer,kw.pop('shift',0),kw.pop('taper',1.)),pos,rot,**kw)

    def flat(self, g, mat, pos, dim, rot=(0,0,0), detail=False):
        w,l,h = dim
        edge = min(.16*w,.16*l,8)
        self.add(g,mat,'box'+data(dim)+f' | bevel(vertical,{edge:.3f})',pos,rot,detail)

    def shaft(self, g, mat, pos, r, h, axis='z', n=18, detail=False):
        self.add(g,mat,f'cyl({r},{h},axis={axis},segs={n}) | smooth(angle=42)',pos,detail=detail)

    def ring(self, g, mat, pos, r, width, h, axis='z', detail=False):
        self.add(g,mat,f'pipe({r},{r-width},{h},segs=24) | smooth(angle=42)',pos,
                 dict(x=(0,90,0),y=(90,0,0),z=(0,0,0))[axis],detail)

    def hose(self, g, mat, points, r=7, detail=False):
        self.add(g,mat,'tube('+loop(points)+f',r={r},segs=10) | smooth(angle=50)',detail=detail)

    def fasten(self, g, points, r=9):
        points=list(points)
        if not points:return
        self.add(g,'rubber',f'cyl({r+3},2,segs=12,at={loop(points)})',detail=True)
        self.add(g,'cold',f'cyl({r},5,segs=6,at={loop(points)}) | move(0,0,2)',detail=True)
        self.add(g,'dark',f'cyl({r*.44},1,segs=6,at={loop(points)}) | move(0,0,4.6)',detail=True)

    def dial(self, g, pos, r, n=12, glow='live', detail=False):
        x,y,z=pos
        self.ring(g,'steel',(x,y,z),r,.18*r,13,detail=detail)
        self.shaft(g,'dark',(x,y,z-4),.855*r,7,detail=detail)
        self.ring(g,glow,(x,y,z+1),.66*r,.06*r,5,detail=detail)
        for i in range(n):
            angle=2*pi*i/n
            self.flat(g,'brass' if i%3==0 else 'cold',(x+.88*r*sin(angle),y+.88*r*cos(angle),z+7),
                      (r*.062,r*.14,2),(0,0,-360*i/n),True)


def cradle(a):
    # A removable inspection shroud pivots about two continuous lateral shafts.
    a.panel('Bed','carbon',(0,0,-24),(676,1556,68),64,taper=.89)
    a.panel('Bed','rubber',(0,2,8),(522,1450,17),42)
    for s in (-1,1):
        hinge = 'CowlR' if s>0 else 'CowlL'
        latch = 'LockR' if s>0 else 'LockL'
        a.panel('Bed','armour',(s*273,-20,21),(89,1424,69),21)
        a.flat('Bed','dark',(s*255,0,57),(52,1235,7))
        a.shaft('Bed','nickel',(s*251,0,65),12,1230,'y')
        a.shaft('Bed','brass',(s*313,0,58),12,1158,'y',detail=True)
        for i in [-1,0,1]:
            a.shaft(hinge,'steel',(s*313,i*489,58),22,101,'y')
            a.flat(latch,'cold',(s*246,i*488,73),(102,67,22))
            a.flat(latch,'orange',(s*212,i*488,90),(29,55,14))
            a.shaft(latch,'carbon',(s*276,i*488,94),18,18,n=6,detail=True)
        # The moving shrouds protect the rail bearings. Leave the machine's
        # active central face exposed: ducts, lenses and intakes must work.
        a.panel(hinge,'armour',(s*284,-22,101),(130,1302,75),34,(0,12*s,0),taper=.64)
        a.flat(hinge,'steel',(s*258,-35,145),(24,897,5),(0,12*s,0))
        a.flat(hinge,'live',(s*240,329,150),(8,229,6),(0,12*s,0))
        a.fasten(hinge,[(s*291,y,137) for y in (-510,-330,-100,210,520)],7)
        a.shaft('Bed','steel',(s*177,-499,29),26,273,'y',detail=True)
        a.shaft('Ram','nickel',(s*177,-312,29),15,277,'y',detail=True)
        a.shaft('Ram','copper',(s*177,-192,29),22,32,'y',detail=True)
        a.hose('Bed','red',[(s*230,-490,33),(s*232,-651,31),(s*198,-680,35),
                             (s*136,-675,34),(s*101,-613,31)],6,True)
    a.panel('Socket','steel',(0,629,65),(288,96,87),24)
    a.flat('Socket','dark',(0,572,69),(241,35,55))
    for x in range(-4,5):
        a.shaft('Plug','brass',(x*23,530,69),6,79,'y',12,True)
    a.fasten('Bed',[(s*224,y,16) for s in (-1,1) for y in (-714,713)])


def cartridge(a):
    a.panel('Sled','carbon',(0,-12,53),(444,1152,48),53)
    a.flat('Sled','steel',(0,17,78),(394,1050,13))
    a.flat('Sled','dark',(0,18,86),(341,980,13))
    a.panel('SocketMate','armour',(0,504,89),(256,98,84),23)
    a.flat('SocketMate','brass',(0,557,89),(196,15,34))
    for s in (-1,1):
        a.flat('Sled','cold',(s*210,-28,66),(17,1020,32))
        for i in range(3):
            a.flat('Sled','rubber',(s*184,-361+i*329,95),(31,131,17),detail=True)
        a.hose('Loom','copper',[(s*186,-444,88),(s*185,-386,111),(s*198,-302,103),
                                (s*193,301,96),(s*171,399,116),(s*102,443,101)],8)
        a.hose('Loom','dark',[(s*164,-444,81),(s*171,-373,103),(s*172,334,105),
                              (s*142,460,100),(s*104,478,100)],6,True)
        a.fasten('Sled',[(s*191,i,85) for i in (-473,-211,104,382)],7)
        a.flat('Level2','brass',(s*204,-12,117),(18,653,21))
        a.flat('Level3','cold',(s*202,-51,142),(34,423,33))
        a.flat('Level3','live',(s*201,12,160),(9,223,5))
    a.panel('Sled','steel',(0,-512,106),(312,122,55),23)
    for j in range(4):
        a.flat('Light'+str(j),'live',(-93+j*62,-517,135),(42,15,5))
    a.fasten('Sled',[(s*138,-513,131) for s in (-1,1)],7)
