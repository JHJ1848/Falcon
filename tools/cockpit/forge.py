"""Profile stations in mm, in flight (X right, Y up, -Z forward) coordinates.
Emit editable native Bob sections, then build only from the evaluated solids.
Hardware proportions: Wraith F-35 HOTAS photo plates 3-5,10-12.
Glove seams: GS/FRP-2. Sleeve: CWU-27/P. See SOURCES.md.
"""
import sys,os,json,shutil,math
from pathlib import Path
from math import sin,cos,pi,sqrt,exp
import numpy as np
from scipy.interpolate import CubicSpline
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from job import W,call
ROOT=Path(os.environ.get('FALCON_STUDIO',W/'work/cabin_lab'))
DIR=ROOT/'pilot'
DIR.mkdir(exist_ok=True,parents=True)
BOB=os.environ.get('BOB') or shutil.which('bob') or ROOT/'bob.exe'
S=['# Nightfalcon, full scale. Bob Z-up, millimetres.','units("mm")']
meta={'parts':{},'bones':{},'joints':{},'fingers':{},'materials':{},'sculpt':{}}
parts=meta['parts']
def v(*p):return np.array(p,dtype=float)
def normal(p):return p/max(np.linalg.norm(p),1e-9)
def pt(p):return '(%g,%g,%g)'%(p[0],-p[2],p[1])
def f(a):return ("%.5f"%a).rstrip('0').rstrip('.')
def put(key,shape,group,finish,**kw):
 assert key not in parts
 parts[key]=dict(group=group,finish=finish,**kw)
 S.append(key+' = '+shape)
def axis(tangent,u):
 u=normal(u-tangent*np.dot(tangent,u))
 return u,normal(np.cross(tangent,u))
def ring(c,d,u,w,h,count=24,k=1.0,phi=0.):
 u,b=axis(normal(d),u)
 def trig(x):return math.copysign(abs(x)**k,x)
 return [c+w*trig(cos(a+phi))*u+h*trig(sin(a+phi))*b for a in np.arange(count)*(2*pi/count)]
def loft(name,rows,group,finish,**kw):
 p='['+','.join('['+','.join(map(pt,row))+']' for row in rows)+']'
 put(name,'loft('+p+') | smooth(42)',group,finish,segments=len(rows[0]),**kw)
def sweep(name,control,init,group,finish,segments=16,sub=2,k=1.0,**kw):
 path=np.asarray(control,dtype=float)
 curve=CubicSpline(np.arange(len(path)),path,bc_type='natural')
 prev=np.array(init,dtype=float)
 rows=[]
 for t in np.linspace(0,len(path)-1,(len(path)-1)*sub+1):
  key=curve(t)
  d=normal(curve(t,1)[:3])
  prev,_=axis(d,prev)
  w=max(.18,key[3])
  h=max(.18,key[4]) if len(key)>4 else w
  rows.append(ring(key[:3],d,prev,w,h,segments,k))
 loft(name,rows,group,finish,**kw)
def pipe(name,points,r,group,finish,sides=8):
 put(name,'tube(['+','.join(pt(p) for p in points)+'],r='+f(r)+',segs='+str(sides)+') | smooth(48)',group,finish)
def block(name,c,size,bevel,group,finish,rot=None):
 a,b,h=size[0],size[2],size[1]
 p='box(%g,%g,%g)'%(a,b,h)
 if bevel>0:p+=' | bevel(all,%g,3)'%bevel
 if rot:p+=' | rot(%g,%g,%g)'%rot
 put(name,p+' | move'+pt(c),group,finish)
def turning(key,c,d,profile,group,finish,n=28,k=1.,init=None):
 d=normal(d)
 init=init if init is not None else (v(1,0,0) if abs(d[0])<.92 else v(0,1,0))
 rings=[ring(c+d*t,d,init,w,h[0] if h else w,n,k) for t,w,*h in profile]
 loft(key,rings,group,finish)
def keycap(name,pos,d,r,kind,group):
 d=normal(d)
 u,b=axis(d,v(1,0,0) if abs(d[0])<.9 else v(0,1,0))
 # Stepped boot, sunken seat and individual moving caps
 turning(name+'Socket',pos,d,[(-4,r+2.4),(1,r+2.4),(2,r+2),(2.4,r+1.2)],group,'boot')
 turning(name+'Collar',pos,d,[(2.1,r+1.1),(3,r+1.1),(3.5,r+.8),(3.7,r+.15)],group,'graphite')
 turning(name+'Stem',pos,d,[(3.4,r-.85),(6.1,r-.9)],group,'boot')
 if kind=='red':
  turning(name+'Button',pos,d,[(3.9,r-1.5),(7.6,r-1.6),(8.4,r-2.),(8.8,r-2.8),(9,r-4)],group,'safety')
 elif kind in ['trim','cup']:
  turning(name+'Hat',pos,d,[(4.,r*.61),(6.,r*.62),(7.9,r),(9,r+.2),(10,r-.4),(9.6,r*.68),(9.1,.8)],group,'grip')
  for j in range(1,5):
   put(name+'Rim'+str(j),'sweep([(0.23*cos(i*pi/4),0.23*sin(i*pi/4)) for i in range(8)],['+','.join(pt(pos+d*(9.26+j*.1)+(u*cos(t)+b*sin(t))*(r*j*.175)) for t in np.linspace(0,2*pi-.04,25))+'])',group,'graphite')
 else:
  turning(name+'Hat',pos,d,[(4.7,r*.76,r*.69),(7.85,r,r*.82),(8.8,r*.91,r*.74)],group,'graphite',20,.56,u)
  if kind=='rib':
   for j in range(-2,3):
    a=pos+d*8.9+b*(j*1.8)
    pipe(name+'Bar'+str(j+2),[a-u*r*.73,a+u*r*.73],.52,group,'rim',8)
  else:
   for j in range(4):
    a=u*cos(j*pi/2)+b*sin(j*pi/2)
    c=pos+d*8.85+a*r*.66
    turning(name+'Lug'+str(j),c,d,[(-.45,r*.28),(1.4,r*.27),(1.8,r*.21)],group,'rim',10,.67)
X=v(1,0,0); Y=v(0,1,0); Z=v(0,0,1)
def lever(side,O):
 g=side+'_handle'
 pivot=O-Y*105
 base=side+'_base'
 # Quadrants and pivot boots are fixed to the tub. Only the grip moves.
 block(base+'Pedestal',pivot-v(0,195,0),(147,324,205),9,base,'pedestal')
 block(base+'Skirt',pivot-v(0,41,0),(149,13,205),4,base,'graphite')
 block(base+'Top',pivot-v(0,34,0),(144,9,201),3,base,'boot')
 for j in range(4):
  bolt=pivot+v(64*(1 if j<2 else -1),-30,89*(-1 if j%2 else 1))
  turning(base+'Retainer'+str(j),bolt,Y,[(-1,4.4),(1,4.4),(2,3.2),(2.4,2.7)],base,'steel',14)
  turning(base+'Hex'+str(j),bolt,Y,[(2.1,1.8),(2.5,1.8)],base,'boot',6)
 if side=='R':
  turning('RBezel',pivot,Y,[(-30,62),(-28,63),(-26,62),(-24,54)],base,'rim',48)
  turning('RBoot',pivot,Y,[(-25,54),(-23,55),(-21,52),(-18,44),(-16,48),(-13,49),(-10,42),(-8,36),(-5,41),(-3,42),(0,37),(3,26),(6,32),(9,32),(11,29),(13,21),(14,18)],base,'boot',48)
  for i in range(29):
   t=pi*(.033+i/29*1.93)
   a=pivot+v(cos(t)*57,-24,sin(t)*57)
   pipe('RIndex'+str(i),[a,a+v(cos(t),0,sin(t))*(4.5 if i%5==0 else 2.7)],.47,base,'mark',6)
  # Curved neck and canted thumb face. Stations are traced from the rear and side photos.
  sections=[(-101,0,0,20,20),(-88,0,0,22,22),(-67,0,0,21,21),(-56,1,0,20,21),
   (-46,1,0,20,22),(-36,-2,0,23,23),(-29,-5,-1,25,24),(-21,-6,-1,26,24),(-15,-3,-1,23,23),
   (-8,0,-2,19,22),(1,1,-3,18,22),(14,2,-5,17,21),(24,2,-7,17,21),(33,1,-10,19,25),
   (39,-3,-10,24,25),(43,-7,-9,30,24),(47,-9,-9,34,24),(53,-9,-10,34,24),
   (59,-7,-11,32,25),(65,-4,-12,29,25),(72,0,-12,26,23),(77,3,-12,23,20),
   (80,5,-13,19,16),(81,6,-13,15,12),(81.5,6,-13,8,6)]
  loft('RSidestick',[ring(O+v(x,y,z),Y,X,w,h,40,.70) for y,x,z,w,h in sections],g,'grip',smooth=1)
  turning('RWristRest',O+v(13,-48,0),Y,[(-6,24,26),(-3,32,38),(0,34,39),(4,32,36),(5,28,31)],g,'graphite',32,.8)
  keycap('RRed',O+v(-32,52,8),v(-.57,.28,.79),7.3,'red',g)
  keycap('RTrim',O+v(8,70,11),v(-.38,.51,.83),9.,'trim',g)
  keycap('RUpper',O+v(-13,72,9),v(-.43,.54,.8),8.,'rib',g)
  keycap('RLower',O+v(-4,51,15),v(-.28,.19,.95),8.1,'cross',g)
  turning('RLeftFairing',O+v(-12,-4,17),normal(v(-.6,.1,.8)),[(-6,13),(-2,12),(1,11),(4,9)],g,'grip',32)
  keycap('RLeft',O+v(-14,-4,20),v(-.68,.14,.72),6.35,'rib',g)
  sweep('RTrigger',[[*(O+v(0,y,z)),w,h] for y,z,w,h in [(44,-36,7,3),(32,-40,8,4),(26,-42,8,3),(22,-44,6,2)]],X,g,'safety',14,2,.68)
  sweep('RPaddle',[[*(O+v(0,y,z)),w,h] for y,z,w,h in [(-61,-15,7,3),(-58,-28,8,3),(-49,-36,10,3),(-26,-53,10,2)]],X,g,'boot',14,2,.6)
  # Mould seam between the two shells, tucked into the crown above the switches.
  pipe('RPart', [O+v(x,y,z) for x,y,z in [(-40,47,-7),(-43.2,51,-8),(-42,56,-8),
   (-37,62,-8),(-30,68,-9),(-24,72,-9),(-18,77,-9),(-11,80,-9),(-4,81,-9),
   (8,81.6,-9),(17,81,-9),(23,79,-9),(26,75,-9),(27,71,-9)]],.34,g,'boot')
  pipe('RSplit',[O+v(x,y,z) for x,y,z in [(-1,-40,22),(-1,-8,20),(-1,18,16),(-2,36,15),(-4,50,16),(-4,64,14),(-3,73,9),(-3,78,0)]],.5,g,'boot')
 else:
  block('LRail',pivot+v(-38,-28,0),(35,8,157),3,base,'rim')
  block('LSlot',pivot+v(-38,-25,0),(24,7,153),3,base,'boot')
  block('LQuadrant',O+v(-42,-52,-4),(19,160,40),4,g,'graphite')
  for j in range(15):
   z=j*11-78
   block('LIndex'+str(j),pivot+v(30,-29,z),(17 if j%3==0 else 8,1.2,1.6),.33,base,'mark' if j>2 else 'safety')
  stations=[(-37,1,0,42,28),(-33,0,0,50,34),(-23,1,-1,54,41),(-6,2,-3,56,43),(9,2,-3,55,41),
   (18,1,-4,52,37),(28,3,-3,44,30),(34,6,-4,35,22),(39,10,-6,24,14),(40,12,-6,16,8)]
  loft('LThrottle',[ring(O+v(x,y,z),Y,X,w,h,40,.68) for y,x,z,w,h in stations],g,'grip',smooth=1)
  turning('LPalmHorn',O+v(41,18,9),v(.1,1,.24),[(-11,18,21),(3,15,21),(15,13,22),(25,18,31),(35,18,31),(40,17,26),(46,9,17)],g,'grip',32,.69,X)
  keycap('LTop',O+v(55,55,14),v(.9,.55,.09),8.,'cross',g)
  keycap('LCup',O+v(57,38,0),v(.94,.25,.28),9.,'cup',g)
  keycap('LSpeed',O+v(56,-10,9),v(.97,.23,.25),8.,'rib',g)
  keycap('LLow',O+v(55,-13,-13),v(.95,.15,-.12),7.2,'rib',g)
  keycap('LRear',O+v(39,5,33),v(.6,.23,.89),6.,'cross',g)
  turning('LDetent',O+v(42,54,41),v(.18,.34,.96),[(-15,4),(3,4),(3.5,2.4),(8,2.4),(8.5,2.)],g,'steel',16)
  pipe('LLedge',[O+v(x,y,z) for x,y,z in [(-43,-23,38),(-28,-24,39),(20,-26,39),(42,-26,34),(51,-26,26),(55,-25,14)]],.68,g,'boot')

def hand(side,O,Wrist,E):
 g=side+'_glove'
 hand=side+'_hand'
 towards=normal(E-Wrist)
 rx,ry=axis(towards,X)
 # Anatomical carpal tunnel into a soft tapered gauntlet, hidden under the cuff.
 wrist=([(0,-21,24,31),(0,-13,26,32),(0,0,29,33),(-1,8,30,33),(0,15,28,31),(0,18,29,31),
            (0,22,29,31),(0,28,28,31),(1,37,30,33),(1,50,32,34),(0,67,32,35),(0,80,31,34)]
           if side=='R' else [(0,-23,34,26),(0,-12,36,28),(0,0,35,29),(0,9,34,30),(0,17,32,26),
            (1,24,33,28),(1,31,33,28),(0,50,36,30),(0,75,37,33)])
 def gauntlet(a,h,w,t):
  crease=.978-.024*sin(h*.63+2.*sin(a*2.)+.5*cos(a))-.009*cos(a*11.+h*.16)
  return Wrist+towards*h+crease*(rx*cos(a)*w+ry*sin(a)*t)
 loft(side+'Gauntlet',[[gauntlet(a,t,w,h) for a in np.arange(32)*pi/16] for _,t,w,h in wrist],g,'jersey')
 fingers=[]
 if side=='R':
  palm=[(32,1,-19,39,11),(34,1,-10,46,15),(34,0,5,47,17),(32,0,21,46,18),(26,-2,33,43,19),(19,-4,43,39,21),(12,-4,52,35,21),(10,-4,63,30,19),(9,-4,67,26,17)]
  for j in range(4):
   y=[30.,9.8,-10.5,-29.4][j]
   w=[9.85,10.35,9.7,8.8][j]
   # Subtle PIP and DIP pads, progressive curl towards the little finger.
   depth=[.99,1.,1.04,1.07][j]
   off=[-2.3,-.2,1.2,2.8][j]
   dy=[1.,.6,.0,-1.4][j]
   pts=[(33,y,-.5,w*1.27),(33,y+dy,-14.,w*1.12),(28,y+dy,-25*depth,w*1.05),
    (18,y,-32*depth,w),(7,y,-34*depth,w*.92),(-4,y,-33*depth,w*.98),
    (-15,y+off*.6,-28*depth,w*1.02),(-23,y+off*.7,-22*depth,w*.89),
    (-27.8+j*-.92,y+off,-13.8*depth,w*.95),(-28.1-j*1.65,y+off-.8,-6.+j*1.5,w*.81),
    (-26.-1.7*j,y+off-1.,4.+j*1.8,w*.78),(-23.5-2.*j,y+off-.6,10.+j*1.9,5.9),
    (-22.-1.95*j,y+off,12.+j*2.,3.2)]
   if j==3:
    pts=[(px+max(0,k-8)*.4,py-max(0,k-7)*.52,pz-max(0,k-7)*2.65,r*.97) for k,(px,py,pz,r) in enumerate(pts)]
   fingers.append(pts)
  fingers.append([(21,-3,39,20),(12,6,38,18),(2,12,35,15.8),(-11,16,33,13.5),(-17.5,23,30,12.3),(-21,29,27,10.8),(-21,36,25,10.1),(-21,40,23,9.8),(-19,42,22,7.4),(-18,44,22,5.2),(-17,45,22,2.8)])
 else:
  palm=[(-7,30,-13,36,12),(-9,40,-3,41,15),(-9,45,12,46,17),(-8,41,28,45,16),(-6,32,44,41,16),(-4,19,55,38,18),(-4,10,64,36,22),(-4,5,73,31,20)]
  for j in range(4):
   x=[20.6,.8,-19.5,-38.5][j]
   w=[10.2,10.55,10.3,9.15][j]
   d=[1.,1.07,1.,.82][j]
   dx=[2.6,0.,-1.7,-3.9][j]
   fingers.append([(x,43,13,w*1.26),(x,46,2,w*1.16),(x,43,-12*d,w*1.02),(x+dx*.3,39,-21*d,w*.93),
    (x+dx*.5,34,-30*d,w),(x+dx*.6,27,-39*d,w*.92),(x+dx*.8,17,-46*d,w*.89),(x+dx,7,-49*d,w*.94),
    (x+dx,-3*d,-50*d,w*.84),(x+dx,-11*d,-48*d,w*.79),(x+dx,-16*d,-46*d,w*.61),(x+dx,-18*d,-45*d,3.),(x+dx,-18.6*d,-44*d,1.4)])
  fingers.append([(3,18,50,19),(18,17,50,18),(35,16,48,14.1),(48,11,46,13.2),(57,7,42,11.5),(64,5,35,11.1),(68,2,27,11.4),(69,.5,20,9.4),(69,-.3,16,6.2),(69,-.9,14,2.)])
 sweep(side+'Dorsum',[[*(O+v(x,y,z)),w*.968,h*.944] for x,y,z,w,h in palm],Y if side=='R' else X,g,'jersey',24,2,.86)
 for j,pts in enumerate(fingers):
  tag=side+'_'+['index','middle','ring','little','thumb'][j]
  axis0=(Y if side=='R' else X) if j<4 else Z
  sweep(side+'Finger'+str(j),[[*(O+v(x,y,z)),r*.968,r*(.989 if j!=4 else .83)] for x,y,z,r in pts],axis0,g,'jersey',16,2,.91)
  joints=[0,4,8,-1] if j<4 else [0,3,6,-1]
  ref=[(O+np.array(pts[i][:3])).tolist() for i in joints]
  meta['fingers'][tag]=ref
  for i in range(3):meta['bones'][tag+str(i)]=[hand if i==0 else tag+str(i-1),ref[i],ref[i+1]]
def clothing(side,O,Wrist,E,Shoulder):
 g=side+'_sleeve'
 s=1 if side=='R' else -1
 t=normal(E-Wrist)
 u,b=axis(t,X)
 length=np.linalg.norm(E-Wrist)
 def point(d,a,bias=0.):
  # Fitted pattern, in mm. The radial belly sits below the elbow.
  # Keep clearance for the glove under the facing and reduce ease above it.
  radius=np.interp(d,[39,42,47,56,70,74,77,85,93,110,140,185,220,275,302,340],
                     [35.7,37.9,38.1,38.35,39.,39.4,40.,41.3,42.2,43.4,46.1,50.6,51.4,49.1,47.5,44.5])
  theta=a+.066*sin((d-60)*.014+s*.5)
  tension=sin(theta*3.-s*2)*.73+cos(5*theta)*.27
  # A few short, staggered compression folds. Most of the outer arm is taut.
  cr=0.
  for j,(loc,amp,skew,width,phase) in enumerate([(80,1.55,1,2.4,.56),(91,2.6,-1,3.6,.64),
        (107,2.3,1,4.2,2.5),(127,1.45,1,5.3,1.95),(166,1.1,-1,6.4,.85),
        (209,2.3,1,6.1,.3),(233,3.75,-1,5.2,1.6),(247,4.5,-1,4.1,1.1),
        (263,4.85,1,6.3,2.15),(282,3.1,-1,7.,3.45)]):
   x=d-loc+skew*min(20.,(loc-66)*.48)*sin(theta+phase)+3.35*sin(2*theta+phase)
   mask=.49+.34*sin(theta*2.+phase+s)+.15*cos(theta*3.-j)
   cr+=amp*mask*(.68*exp(-((x-width*1.28)/width)**2)-exp(-(x/width)**2))
  sr=min(1,max(0,(d-74)/10.))
  gathers=sin(theta*9.-d*.024)+.52*cos(theta*14.+d*.041+1.7)+.37*sin(theta*19.+.019*d)
  fold=cr*sr+gathers*(.63*exp(-((d-86.)/22.)**2)+.16*sr)
  # The inner side bunches against the cuff, with diagonal pulls spreading
  # from the seam. Keep the opposite side under tension across the radius.
  face=1.57+.48*s
  for anchor,center,angle,wide,amp,span in [
      (83.,-.51,12.,3.6,1.91,.62),(93.,-.14,23.,4.,2.6,.73),
      (113.,.15,-14.,4.8,2.32,.49),(133.,-.72,-30.,5.2,1.42,.58),
      (163.,.47,24.,6.9,1.72,.83),(194.,-.81,31.,7.7,1.69,.64),
      (217.,-.29,-27.,5.2,2.95,.64),(227.,.47,-24.,4.5,2.94,.5),
      (239.,.02,23.,5.2,3.26,.72),(253.,-.53,-18.,4.7,3.09,.7)]:
   rel=s*(theta-face)-center
   valley=(d-anchor+angle*sin(rel)+3.24*sin(2.*theta+anchor*.029)+s*2.4)/wide
   fold+=amp*sr*exp(-(rel/span)**2)*(.56*exp(-((valley-1.23)/1.24)**2)-exp(-valley**2))

  # Allow the two folded seams to change the silhouette very slightly.
  dart=sum(exp(-((a-line(d,j)-.034)/.075)**2) for j in (0,1))
  r=radius+fold+tension+bias+.48*sr*dart
  squash=.907-.051*sr+.035*min(1,max(0,(d-125.)/110.))
  return Wrist+t*d+u*cos(theta)*r+b*sin(theta)*r*squash+Y*(sin(d*.021)*1.7+sr*.95)
 def line(d,j):
  return (1.03,2.31)[j]+s*(.154*sin((d-85.)*.013)+.08*(d-78.)/200.)*(1. if j else .51)
 angles=np.arange(52)*pi/26
 stations=[39,40,42,46,49,54,62,67,70,72,74,76]+list(range(78,272,3))+[273,276,281,284,286,290,295,303,318]
 loft(side+'Forearm',[[point(d,a) for a in angles] for d in stations],g,'cloth',smooth=1,tubular=True)
 # Smooth inside wrist facing, visible topstitched bands on both sides of the hook-and-loop tab.
 for j,d in enumerate([42.5,45.2,70.3,73.2]):
  pipe(side+'Welt'+str(j),[point(d,a,.15) for a in np.linspace(0,2*pi-.018,82)],.44 if j in [0,3] else .28,g,'welt' if j in (1,2) else 'hem',6)
 for j in range(2):
  for k in range(2):
   pipe(side+'FrenchSeam'+str(2*j+k),[point(d,line(d,j)+k*.069,.19) for d in np.arange(74.,277.,2.5)],.52 if k==0 else .29,g,'welt' if k else 'hem',6)
 # The cuff has a sewn rectangular strap with radiused corners, never a floating bracelet.
 def tab(a0,a1,h,w,tag,mat):
  rings=[]
  for a in np.linspace(a0,a1,18):
   d=56 if tag!='Patch' else 57
   pct=(a-a0)/(a1-a0)
   R=w-min(5.,w*.34)*pow(abs(2.*pct-1.),12)
   rings.append([point(d+R*math.copysign(abs(cos(th))**.36,cos(th)),a,h+.68*math.copysign(abs(sin(th))**.36,sin(th))) for th in np.arange(16)*pi/8.])
  loft(side+tag,rings,g,mat)
 a0,a1=(.79,2.62) if s==1 else (.47,2.31)
 tab(a0-.28,a1+.27,.43,11.,'Patch','velcro')
 tab(a0,a1,1.35,11.7,'Cuff','tab')
 for j,d in enumerate([47.,65.]):
  pipe(side+'TabEdge'+str(j),[point(d,a,2.16) for a in np.linspace(a0+.08,a1-.08,31)],.29,g,'welt',6)
 for j,a in enumerate([a0+.07,a1-.07]):
  pipe(side+'TabEnd'+str(j),[point(d,a,2.13) for d in np.linspace(49.,64.,11)],.30,g,'welt',6)
 # A cloth elbow above the grip is part of the bent arm, not the camera.
 # Broad compression folds stack up against the elbow; the upper arm
 # flattens against the seat instead of terminating in a circular cap.
 arm=normal(Shoulder-E)
 ax,ay=axis(arm,X)
 dist=np.linalg.norm(Shoulder-E)
 def upper(q,a,offset=0.):
  r=np.interp(q,[-.106,-.083,-.055,-.024,.046,.19,.38,.61,.93,1.05],[17,32,41,46,48,49,53,56,59,54])
  phi=a+s*.15*q
  z=q*dist
  drag=sin(2*phi+.9)+.5*cos(3*phi+.4)
  r+=.93*sin(3.*phi+.008*z)+.62*sin(6.*phi-.023*z)+.34*cos(11*phi+.04*z)
  for k,(p,h,w) in enumerate([(17,5.7,5),(39,4.2,5.1),(67,7.,6.3),(102,6.1,6.8),(140,4.5,8),(185,3.2,6)]):
   t=z-p+10.*sin(phi*2.+k*.85)+8.*drag
   r+=h*(.44+.28*sin(phi*3.+k))*(.69*exp(-((t-8)/w)**2)-exp(-(t/w)**2))
  return E+arm*z+(ax*cos(phi)+ay*sin(phi)*.91)*(r+offset)
 rows=[-.106,-.083,-.055,-.024]+list(np.arange(0.,.77,.012))+[.81,.89,.94,.996,1.05]
 loft(side+'Upper',[[upper(q,a) for a in np.arange(36)*pi/18] for q in rows],side+'_upper','cloth',smooth=1,tubular=True)
 for k,a in enumerate([1.16,1.215,4.27]):
  pipe(side+'ArmJoin'+str(k),[upper(q,a,.18) for q in np.arange(.04,.90,.012)],.47 if k!=1 else .29,side+'_upper','hem' if k!=1 else 'welt',6)
def assemble():
 meta['bones']['root']=[None,[0,0,0],[0,35,0]]
 for side,origin,wr,elbow,shoulder in [
   ('R',(325,-227,-315),(10,-4,59),(246,-398,-19),(196,-154,156)),
   ('L',(-334,-227,-315),(-4,7,69),(-257,-393,-18),(-200,-151,158))]:
  O=v(*origin); Wrist=O+v(*wr); E=v(*elbow); Shoulder=v(*shoulder)
  H=O+v(30,0,-5) if side=='R' else O+v(-12,42,1)
  meta['joints'][side]={k:a.tolist() for k,a in [('origin',O),('wrist',Wrist),('elbow',E),('shoulder',Shoulder)]}
  for name,par,a,b in [('upper','root',Shoulder,E),('lower',side+'_upper',E,Wrist),('hand',side+'_lower',Wrist,H),('handle','root',O-Y*105,O)]:
   meta['bones'][side+'_'+name]=[par,a.tolist(),b.tolist()]
  S.append('# '+side+' quadrant and articulated arm')
  lever(side,O)
  hand(side,O,Wrist,E)
  clothing(side,O,Wrist,E,Shoulder)
def main():
 assemble()
 (DIR/'station.pipe').write_text('\n'.join(S)+'\n',encoding='utf8')
 (DIR/'pattern.json').write_text(json.dumps(meta,indent=1),encoding='utf8')
 res=call([BOB,'eval','--strict','--scene','--full','--out',DIR/'station.obj','--out',DIR/'station.glb',DIR/'station.pipe'],cwd=DIR,capture_output=True)
 (DIR/'bob.json').write_bytes(res.stdout)
 if res.returncode:raise RuntimeError((res.stderr+res.stdout[:500]).decode(errors='replace'))
 d=json.loads(res.stdout)
 bad=[k for k,p in d['parts'].items() if not p['watertight'] or p['volume']<=0]
 print('Bob solids:',len(d['parts']),'invalid:',bad,'warnings:',d.get('warnings',[])[:3],'bones:',len(meta['bones']))
 assert set(parts)==set(d['parts']) and not bad
if __name__=="__main__":main()
