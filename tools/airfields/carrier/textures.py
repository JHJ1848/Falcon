"""Deterministic nautical paint masks and packed periodic material data.
Coordinates are ship-local metres. All lettering is made from stencil strokes.
"""
from math import cos, sin, tau, pi, hypot
from random import Random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.ndimage import gaussian_filter, zoom

from yard import OUT


PPM = 16
WHITE, YELLOW, RED, EMPTY = (238,0,0), (0,241,0), (0,0,237), (0,0,0)
# Seven-stroke stencils with cuts between runs for the reusable deck template.
RUNS = [[(-.39,-.88),(-.29,-1),(.29,-1),(.39,-.88)],
        [(.43,-.81),(.43,-.11)],[(.43,.11),(.43,.81)],
        [(.39,.88),(.29,1),(-.29,1),(-.39,.88)],
        [(-.43,.81),(-.43,.11)],[(-.43,-.11),(-.43,-.81)],
        [(-.34,0),(.34,0)]]
DIGITS = ["012345","12","01643","01623","5612","05623","056234","012","0123456","056123"]


class Plan:
    def __init__(self):
        self.size = (PPM*96, PPM*312)
        self.paint = Image.new("RGB", self.size)
        self.soil = Image.new("L", self.size, 12)
        self.brush = ImageDraw.Draw(self.paint)
        self.rubber = ImageDraw.Draw(self.soil)

    @staticmethod
    def uv(x,z):
        return (round((x+30.)*PPM), round((z+150.)*PPM))

    def path(self, pts, w, color, border=0., wear=0):
        points=[self.uv(*p) for p in pts]
        if wear:
            self.rubber.line(points, wear, max(1,round(w*PPM)), joint="curve")
            return
        if border:
            self.rubber.line(points, 187, round((w+2*border)*PPM), joint="curve")
        self.brush.line(points, color, max(1,round(w*PPM)), joint="curve")

    def dashed(self, start, end, long, gap, width, color):
        x,z=start
        dx,dz=end[0]-x,end[1]-z
        length=hypot(dx,dz)
        for t in np.arange(0.,length,long+gap):
            u=min(t+long,length)
            self.path([(x+t*dx/length,z+t*dz/length),(x+u*dx/length,z+u*dz/length)],width,color)

    def circle(self,x,z,r,angles,w,col):
        a,b=angles
        self.path([(x+cos(v)*r,z+sin(v)*r) for v in np.linspace(a,b,int((b-a)*r*3)+8)], w,col)

    def numbers(self,label,x,z,size,col=WHITE,angle=0.,border=.06):
        scale=size*.5
        spacing=1.27
        for j, digit in enumerate(label):
            offset=(j+.5-len(label)*.5)*spacing
            if digit=="1":
                strokes=[[(-.36,-.61),(.045,-1),(.045,-.07)],
                         [(.045,.07),(.045,.84)], [(-.31,1),(.41,1)]]
            else:
                strokes=[RUNS[int(i)] for i in DIGITS[int(digit)]]
            for stroke in strokes:
                self.path([(x+scale*((u+offset)*cos(angle)+v*sin(angle)),
                            z+scale*(v*cos(angle)-(u+offset)*sin(angle))) for u,v in stroke],
                          .187*scale, col, border)

    def tire_tracks(self):
        rng=Random(18)
        # Touchdowns leave sharply defined beginnings with wandering, tapered
        # twin main-gear scuffs. The return lane fades before the launcher.
        for j in range(88):
            inbound=j<65
            origin=rng.uniform(-121.,-71.) if inbound else rng.uniform(88.,107.)
            length=rng.uniform(21.,152.)*(1. if inbound else -1.)
            bias=rng.gauss(.0,.87 if inbound else .064)
            drift=rng.gauss(.0,.68 if inbound else .13)
            skid=rng.randint(60,131)
            for side in [-1.,1.]:
                width=rng.uniform(.096,.29)
                pts=[]
                for i in range(10):
                    t=i/9
                    pts.append((side*2.2 + bias*(1.-t) + drift*t + sin(t*pi)*drift*.6,origin+t*length))
                self.path(pts,width,EMPTY,wear=skid)
                self.path(pts[:2],.19,EMPTY,wear=skid+38)
                self.path(pts[7:],.065,EMPTY,wear=24)
        self.soil=self.soil.filter(ImageFilter.GaussianBlur(1.49))
        self.rubber=ImageDraw.Draw(self.soil)
        for x,z,r in [(23.,103.,10.), (24.,-62.,9.3), (26.,-60.,11.), (30.,115.,12.)]:
            for i in range(11):
                rad=r+rng.uniform(-.58,.58)
                self.path([(x+rad*cos(v),z+rad*sin(v)) for v in np.linspace(1.,3.54,65)],
                          rng.uniform(.068,.25),EMPTY,wear=rng.randint(33,102))

    def runway(self):
        for sign in [-1.,1.]:
            def edge(x,z0,z1,w,col,outline=0.):
                self.path([(x*sign,z0),(x*sign,z1)],w,col,outline)
            # Foul line, red and white deck edge, paired landing and lineup bars.
            edge(13.35,-144.,155.,.36,WHITE,.115)
            edge(12.69,-144.,155.,.16,WHITE)
            edge(16.34,-140.,152.,.46,WHITE)
            self.dashed((16.34*sign,-140.),(16.34*sign,152.),1.3,1.3,.46,RED)
            edge(.797,-119.5,122.,.174,YELLOW,.124)
            for z in range(-117,121,4):
                self.path([(.9*sign,z),(1.27*sign,z)],.122,YELLOW)
            for z in (-66.,-56.,-46.):
                self.path([(12.*sign,z-.56),(10.97*sign,z),(12.*sign,z+.56)],.273,YELLOW,.075)
                for dz in (-.47,.47):
                    self.path([(14.*sign,z+dz),(15.87*sign,z+dz)],.135,YELLOW)
            for z in (-117.,-98.,-79.,-38.,-19.,0.,19.,38.,57.,76.,95.,114.):
                edge(9.89,z,z+7.15,.565,WHITE,.088)
            for z in (-111.,-106.,-101.):
                edge(7.4,z,z+2.72,.437,WHITE)
            for z in (-140.,132.):
                for i in range(4):
                    edge(7.9+i*1.32,z,z+8.,.659,WHITE,.079)
            self.path([(12.7*sign,-125.),(8.73*sign,-125.),(6.61*sign,-127.)],.34,WHITE,.1)
            self.path([(12.7*sign,147.),(8.73*sign,147.),(6.61*sign,149.)],.34,WHITE,.1)
            # Forward-facing launch chevrons and the holdback shoe envelope.
            for start in [80.,88.,96.]:
                self.path([(1.39*sign,start),(4.74*sign,start+3.32)],.318,YELLOW,.114)
            for z in (104.,107.35,110.7):
                self.path([(1.61*sign,z),(4.1*sign,z),(5.5*sign,z+1.54)],.205,WHITE,.08)
            self.path([(2.86*sign,116.2),(6.2*sign,116.2),(6.2*sign,112.2)],.193,YELLOW,.091)
            self.path([(10.62*sign,121.04),(9.1*sign,121.04),(8.49*sign,121.83),
                       (8.49*sign,129.12),(8.*sign,129.79),(0.,129.79)],.277,RED,.15)
            for i in range(7):
                self.path([(7.66*sign,123.38+i*.79),(8.257*sign,122.93+i*.79)],.201,YELLOW)
        self.path([(-12.9,-145.7),(12.9,-145.7)],.43,WHITE,.113)
        self.path([(-12.9,155.4),(12.9,155.4)],.43,WHITE,.113)
        self.numbers("18",0.,-136.6,10.6,angle=pi,border=.21)
        self.numbers("18",0.,145.3,11.7,border=.25)
        for sign in (-1,1):
            self.path([(sign*4.34,-124.8),(sign*.38,-120.72)],.342,WHITE,.096)
        for z in (-110.,-90.,-70.,-31.,-11.,9.,29.,49.,69.):
            for s in (-1.,1.):
                self.path([(s*5.2,z),(s*5.2,z+4.98)],.145,WHITE)

    def apron(self):
        # Tug service lane and broken elevator safety boundaries.
        for x in (17.29,20.27):
            self.dashed((x,-117.),(x,126.),2.42,.78,.153,WHITE)
        for z in range(-105,115,24):
            self.path([(18.,z+.9),(18.74,z),(19.48,z+.9)],.153,WHITE)
        for z in (-66.,66.):
            self.path([(47.41,z-13.76),(47.41,z+13.76)],.451,YELLOW)
            for i in range(26):
                self.path([(47.03,z-12.91+i),(47.82,z-13.49+i)],.27,EMPTY)
        self.path([(21.61,120.),(22.34,117.98),(25.95,116.62),(33.94,116.62)],
                  .196,YELLOW,.071)
        for j,z in enumerate((98.2,67.7,-68.,-98.5)):
            yaw=.88 if z>0. else pi-.88
            def pos(u,v):
                return 33.6+u*cos(yaw)+v*sin(yaw),z-u*sin(yaw)+v*cos(yaw)
            self.path([pos(-.47,-12.),pos(-.47,9.2)],.152,YELLOW,.084)
            self.path([pos(-3.51,-5.25),pos(3.51,-5.25)],.259,YELLOW,.075)
            for s in (-1.,1.):
                self.path([pos(7.81*s,-4.),pos(8.83*s,-3.),pos(8.83*s,3.),pos(7.81*s,4.)],
                          .208,WHITE,.064)
                self.path([pos(2.52*s,7.2),pos(3.69*s,7.2),pos(3.69*s,5.81)],.217,YELLOW)
            self.numbers(f"0{j+1}",25.37,z+8.35*(1 if z>0 else -1),2.6,WHITE,0.)
        for z in (32.,-32.):
            self.path([(33.,z-7.),(46.21,z-7.),(46.21,z+7.),(33.,z+7.),(33.,z-7.)],.23,YELLOW,.065)
        self.path([(22.26,-19.),(22.26,19.),(29.7,19.),(29.7,-19.),(22.26,-19.)],.196,WHITE)
        for z in range(-18,17,2):
            self.path([(22.56,z+1.2),(29.44,z-1.2)],.174,WHITE)
        for x,z,r in [(31.4,131.7,10.41),(-20.54,72.,2.69)]:
            for i in range(12):
                self.circle(x,z,r,(i*pi/6.+.053,(i+1)*pi/6.-.053),.285,YELLOW)
        self.circle(31.4,131.7,9.34,(0.,tau),.21,WHITE)
        self.path([(28.42,127.),(28.42,136.4)],1.21,WHITE,.155)
        self.path([(34.38,127.),(34.38,136.4)],1.21,WHITE,.155)
        self.path([(28.42,131.7),(34.38,131.7)],1.21,WHITE,.155)
        for side in [-1,1]:
            points=[(-23.35,144.),(-23.35,110.),(-25.33,88.),(-25.33,-44.),
                    (-23.87,-56.),(-23.87,-89.),(-20.7,-109.),(-19.28,-141.)] if side<0 else [
                    (33.41,160.),(41.28,152.),(46.7,130.),(46.7,41.),(53.8,35.),(53.8,-35.),
                    (46.67,-42.),(46.67,-109.),(39.98,-126.),(31.83,-142.),(26.,-148.)]
            self.path(points,.162,WHITE)
            for i in range(len(points)-1):
                a,b=points[i:i+2]
                self.dashed((a[0]-.47*side,a[1]),(b[0]-.47*side,b[1]),1.34,1.34,.187,YELLOW)
        for z in [-117.,-96.,-76.,-36.,-16.,4.,24.,44.,64.,84.,104.]:
            self.path([(-18.78,z),(-17.9,z+.66),(-17.9,z-.66),(-18.78,z)],.145,WHITE)

    def write(self,path):
        self.tire_tracks()
        self.runway()
        self.apron()
        self.paint.putalpha(self.soil)
        self.paint.save(path, compress_level=7)


def weather(size=768):
    # Tileable, isotropic marine coating with sand aggregate. The surface
    # gradient is in RG. B carries grit/erosion and A carries salt streaks.
    rng=np.random.default_rng(518)
    def random_field(res):
        grid=rng.normal(size=(res,res)).astype(np.float32)
        return zoom(grid,size/res,order=3,mode="grid-wrap",grid_mode=True)
    def soften(a,r):
        return gaussian_filter(a,r,mode="wrap")
    grain=random_field(size)
    base=random_field(8)*.46+random_field(16)*.24+random_field(48)*.19+random_field(96)*.15
    scale=random_field(192)*.29+random_field(384)*.33+grain*.18
    chip=soften(grain,.45)*.68+.4*scale
    chip+=.32*np.clip((scale-.44)*9.,0.,1.)+.21*soften(scale,.98)
    out=[]
    for axis in (1,0):
        grad=np.roll(chip,1,axis)-np.roll(chip,-1,axis)
        out.append(.5+grad*.241)
    out.extend([.5+grain*.16+scale*.25+base*.08,.5+base*.294+scale*.068])
    return Image.fromarray(np.clip(np.stack(out,-1)*253.+1.,1.,255.).astype(np.uint8))


def prepare():
    OUT.mkdir(parents=True,exist_ok=True)
    Plan().write(OUT/"deck_plan.png")
    weather().save(OUT/"marine.png",compress_level=4)
    for key in ("deck_plan.png","marine.png"):
        with Image.open(OUT/key) as image:
            assert image.mode=="RGBA" and all(maximum>180 for _,maximum in image.getextrema())
            print(f"{key}: {image.size} {image.getextrema()}")
