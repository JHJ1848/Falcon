"""Seated crew trousers. Millimetres, X right / Y forward / Z up in Bob.
Run from the game checkout with Python. Build output stays in cabin_lab/lap.
"""
from pathlib import Path
from math import sin,cos,exp,pi,tau,sqrt,degrees,copysign
import json,os,sys,shutil,struct
HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[2]
sys.path.insert(0,str(ROOT/'tools'))
from job import cfg, call
LAB=Path(os.getenv('FALCON_STUDIO',ROOT/'work/cabin_lab'))
D=LAB/'lap'
D.mkdir(parents=True,exist_ok=True)
BOB=os.getenv('BOB') or LAB/'bob.exe'
S=['# CWU-27/P seated trouser assemblies: nominal eye origin, millimetres.','units("mm")']
# These are the two independent contours of a bent leg. A simple sweep
# pinches at the back of the knee as soon as the bend radius drops below
# the pattern width. Use shorter station spacing on the compression side.
# length / centre x / half width / upper y,z / underside y,z
stations=[
(0,94,80,-148,-512,-124,-656),
(48,97,90,-95,-491,-73,-675),
(112,108,93,-22,-472,-9,-660),
(176,119,89,44,-455,56,-637),
(238,132,84,106,-438,111,-617),
(288,140,80,158,-431,159,-596),
(337,149,77,209,-426,196,-579),
(373,156,74,247,-421,219,-568),
(405,160,71,281,-418,236,-563),
(439,162,69,316,-420,250,-565),
(466,163,65,345,-431,260,-569),
(494,163,62,372,-453,269,-577),
(527,163,61,390,-486,279,-589),
(565,163,62,402,-530,291,-606),
(609,164,64,417,-578,304,-633),
(662,165,60,435,-631,324,-672),
(722,164,53,454,-691,354,-727),
(772,166,49,468,-744,381,-781),
(826,166,45,481,-795,401,-826),
(850,166,39,480,-821,413,-848)]
def section(t):
 i=next(i for i in range(len(stations)-1) if stations[i+1][0]>=t)
 a,b,c,d=(stations[max(0,min(j,len(stations)-1))] for j in [i-1,i,i+1,i+2])
 dt=c[0]-b[0];u=(t-b[0])/dt
 def hermite(i):
  return ((1+2*u)*(1-u)**2*b[i]+u*u*(3-2*u)*c[i]+
    u*(1-u)**2*dt*(c[i]-a[i])/(c[0]-a[0])+(u-1)*u*u*dt*(d[i]-b[i])/(d[0]-b[0]))
 return tuple(hermite(j) for j in range(1,7))
def gauss(x,w):return exp(-(x/w)**2)
def coords(t,a,d=0):
 x,w,uy,uz,ly,lz=section(t)
 # Arc length is measured along the longer, stretched anterior surface.
 # Keep the patella under tension; gather cloth in smaller diagonal folds
 # near the side seams and over the shorter inner crook of the knee.
 u=sin(a);v=cos(a)
 wy,wz=(uy-ly)*.5,(uz-lz)*.5
 sy,sz=(uy+ly)*.5,(uz+lz)*.5
 # Remove ease at the upper thigh and calf. Leave room over the
 # kneecap and concentrate compression inside the bend.
 w*=.90+.035*gauss(t-442,62)+.055*gauss(t-40,88)
 sy+=2.1*gauss(t-432,55)
 fit=.908+.042*gauss(t-435,68)
 wy*=fit;wz*=fit
 fold=0.
 # Darts have distinct end points. A narrow trough and a wider shoulder
 # fade independently before they reach the stretched anterior panel.
 for at,slant,depth,width,side,spread in [
  (137,26,2.5,10,1,.44),(188,-19,2.7,11,-1,.56),(227,17,2.3,9,1,.36),
  (285,-30,2.1,13,-1,.53),(326,18,2.7,9,1,.47),
  (348,-28,4.2,9,-1,.48),(374,35,3.6,8,1,.41),
  (398,-18,2.6,8,-1,.35),(449,24,2.2,11,1,.34),
  (474,-28,3.9,8,-1,.46),(499,24,3.6,10,1,.48),
  (531,-31,2.8,12,-1,.47),(590,24,2.4,11,1,.37),
  (713,-20,2.3,14,-1,.51),(769,18,3.1,11,1,.45)]:
  q=t-at-slant*(u-side*.8)-s*3.2*cos(at*.027+a)
  strength=gauss(u-side*.84,spread)*(.9+.1*v)
  fold+=depth*strength*(.76*gauss(q-width,width*1.35)-gauss(q,width*.84))
 fold-=2.2*gauss(t-206,15)
 fold+=2.5*gauss(t-433,41)*gauss(u,.48)*max(0.,v)
 fold-=1.6*gauss(t-409,29)*gauss(abs(u)-.51,.22)*max(0.,v)
 for k,q in [(431,-18),(457,12),(482,20)]:
  fold-=2.8*gauss(t-k-q*u,7.2)*max(0.,-v)**2
 # Slight toe-out and circumferential drift prevent a mirrored pose.
 x+=s*2.5*gauss(t-430,153)
 sy+=s*5.1*gauss(t-432,121)
 sz-=s*3.7*gauss(t-415,134)
 length=sqrt(wy*wy+wz*wz)
 radial=d+fold
 return (s*(x+(w+radial)*copysign(abs(u)**.94,u)),
  sy+wy*(1+radial/length)*copysign(abs(v)**.932,v),
  sz+wz*(1+radial/length)*copysign(abs(v)**.932,v))
def seq(a,b,n):return [a+(b-a)*i/n for i in range(n+1)]
def fields(v):
 if isinstance(v,tuple):return '('+','.join(map(fields,v))+')'
 if isinstance(v,list):return '['+','.join(map(fields,v))+']'
 return str(round(v,4))
parts={}
def put(tag,shape,mat,seg=0):
 key=('R' if s>0 else 'L')+'_'+tag+'_%03d'%len(parts)
 parts[key]=[mat,seg]
 S.append(key+' = '+shape)
def loft(tag,rows,mat,seg=0):put(tag,'loft('+fields(rows)+')',mat,seg)
def tube(tag,pts,r,mat,seg=6):put(tag,'tube('+fields(pts)+',r='+str(r)+',segs='+str(seg)+')',mat)
def box(tag,pt,dims,mat,rot,bevel=.45):
 put(tag,'box'+fields(dims)+' | bevel(all,'+str(bevel)+',1) | rot'+fields(rot)+' | move'+fields(pt),mat)
def band(label,start,end,a,b,height,mat,ns=8,na=18,under=-1.35,drift=0):
 # A closed curved patch follows the cut of the trouser, including folds.
 rows=[]
 for t in seq(start,end,ns):
  p=(t-start)/(end-start)
  row=[]
  for sign in (1,-1):
   for q in (seq(0,1,na) if sign>0 else seq(1,0,na)):
    angle=a+(b-a)*q
    lift=(height if sign>0 else under)
    if label=='Pocket' and sign>0:lift+=1.25*sin(pi*p)*sin(pi*q)
    row.append(coords(t+drift*sin(angle),angle,lift))
  rows.append(row)
 loft(label,rows,mat)
for s in [-1,1]:
 rows=[]
 for t in seq(0,850,100):
  rows.append([coords(t,2*pi*j/36) for j in range(36)])
 loft('Trouser',rows,'cloth',36)
 # Two-piece knee pattern, with a pressure seam on each side and a curved
 # upper arc. The crossing seams are stitched into the trouser, not decals.
 for a in (-1.19,1.21):
  curve=lambda t:a+.036*sin(t*.009+s)+.075*gauss(t-424,76)
  tube('FelledSeam',[coords(t,curve(t),.12) for t in seq(78,793,80)],.97,'hem')
  tube('SeamWelt',[coords(t,curve(t)+.039,.12) for t in seq(104,685,68)],.43,'welt')
 # Tapered reinforcement cut on the bias. The side edges return under
 # the main welt. Its raised centre must stay smooth across the patella.
 def knee(t,a,d):
  shift=(1.-cos(a))*(20.-39.*(t-360.)/139.)+s*2.7*sin(a)
  return coords(t+shift,a,d)
 panels=[]
 for t in seq(360.,499.,18):
  width=1.09+.074*gauss(t-425.,62.)
  cut=seq(-width,width,14)
  panels.append([knee(t,a,1.25+.36*gauss(t-435.,53.)) for a in cut]+
                 [knee(t,a,-1.35) for a in cut[::-1]])
 loft('KneePanel',panels,'pocket')
 for at,step in [(360.,1.),(499.,-1.)]:
  tube('KneeJoin',[knee(at,a,1.05) for a in seq(-1.11,1.11,24)],.94,'hem')
  tube('KneeStitch',[knee(at+step*3.,a,1.41) for a in seq(-1.06,1.06,26)],.49,'welt')
 for side in [-1.,1.]:
  tube('KneeDart',[knee(t,side*(1.09+.074*gauss(t-425.,62.)),1.1) for t in seq(361,498,18)],.83,'hem')
 # Zipped upper-thigh pocket, concealed teeth under the forward-facing
 # lip. The two pattern pieces are offset a little under the kneeboard tie.
 delta=7*s
 band('Pocket',129+delta,324+delta,-.79,.81,2.35,'pocket',21,14,drift=s*6)
 for a in [-.75,.77]:
  tube('PocketBinding',[coords(t+delta+s*6*sin(a),a,2.6) for t in seq(135,318,22)],.9,'hem')
  tube('PocketStitch',[coords(t+delta+s*6*sin(a),a-.04,2.7) for t in seq(135,318,22)],.45,'welt')
 band('ZipTape',294+delta,310+delta,-.756,.77,3.85,'hem',3,17,1.,s*6)
 band('Foldover',308+delta,327+delta,-.799,.818,4.55,'pocket',3,18,.8,s*6)
 for t,d,r,mat in [(300,3.95,.84,'tab'),(304,3.95,.84,'tab'),(312,4.7,.42,'welt'),(323,4.5,.56,'hem')]:
  tube('ZipEdge',[coords(t+delta+s*6*sin(a),a,d) for a in seq(-.739,.756,28)],r,mat)
 for j,a in enumerate(seq(-.68,.71,31)):
  offset=.37 if j%2 else -.37
  tube('ZipTeeth',[coords(t+delta+s*6*sin(a)+offset,a,4.05) for t in [300.4,303.6]],.64,'metal',4)
 a=.54 if s==1 else -.52
 base=302+delta+s*6*sin(a)
 box('Slider',coords(base,a,5.35),(8,12,4.1),'metal',(7,s*degrees(a),-3),.9)
 tube('Bail',[coords(base+dy,a+da,h) for dy,da,h in [(3,-.028,7),(1,-.028,12),(-6,0,12),(-8,.03,8)]],1.2,'alloy')
 band('Pull',base-33,base-6,a-.065,a+.064,6.35,'tab',4,4,2.75)
 tube('PullSeam',[coords(base-26,ang,6.45) for ang in seq(a-.051,a+.051,4)],.51,'welt')
 # Compression webbing crosses the lower thigh; hardware lives outboard.
 band('Webbing',193,219,-1.75,1.79,5.15,'webbing',4,30,-1.1,3*s)
 for t in (196,216):
  tube('WebbingEdge',[coords(t+3*s*sin(a),a,5.3) for a in seq(-1.73,1.77,36)],.48,'hem')
 for t in (192,220):
  tube('Buckle',[coords(t+3*s*sin(a),a,8.3) for a in seq(.69,1.03,7)],2,'metal')
 for a in (.69,.845,1.03):
  tube('Buckle',[coords(t+3*s*sin(a),a,8.3) for t in seq(192,220,4)],1.9,'metal')
 band('Tab',199,214,.325,.807,9.3,'tab',4,12,6,3*s)
 band('Keeper',189,222,.399,.48,10.4,'webbing',4,4,5.,3*s)
 # Small lower leg storage panel and covered ankle closure.
 band('CalfPocket',591,741,.25,1.22,1.65,'pocket',11,8)
 tube('CalfZip',[coords(623,a,1.67) for a in seq(.26,1.2,16)],1.4,'hem')
 band('Ankle',765,788,-1.34,1.5,1.86,'hem',3,16)
# The survey camera can look directly into the lap. Continue the suit up
# the reclined waist so no trouser end caps or a gap between the hips show.
# The broad shallow bridge occupies only the lower body, behind both thigh
# pockets. Shoulder harness and the existing moving arms stay separate.
waist=[
 (-680,-124,75,70),(-663,-114,138,112),(-627,-100,165,137),
 (-592,-96,169,143),(-557,-99,166,133),(-525,-102,159,120),
 (-499,-107,154,110),(-476,-106,147,99),(-458,-106,141,94),
 (-445,-105,138,91),(-431,-106,137,89),(-417,-107,138,91),
 (-402,-112,141,92),(-388,-119,147,95),(-370,-130,152,96),
 (-336,-151,161,101),(-300,-179,163,101),(-261,-223,159,99),
 (-222,-256,153,90),(-189,-279,147,80),(-163,-296,138,68)]
def trunk(z,a,d=0):
 i=next(i for i in range(len(waist)-1) if waist[i+1][0]>=z)
 lo,hi=waist[i:i+2];q=(z-lo[0])/(hi[0]-lo[0])
 y,w,h=[lo[j]+q*(hi[j]-lo[j]) for j in (1,2,3)]
 sx=sin(a);cy=cos(a)
 # Fitted torso. Keep the placket quiet, shape the oblique muscles and
 # anchor local cloth creases at the restraint and waist contact points.
 front=max(cy,0.)**2
 strain=1.8*gauss(z+337,53)*gauss(abs(sx)-.31,.19)
 strain-=2.8*gauss(z+365,60)*gauss(sx,.09)
 strain-=3.1*gauss(z+439,11)
 for at,skew,side,span,amplitude in [(-483,26,1,.43,3.2),(-464,-25,-1,.39,2.9),
  (-409,-21,1,.52,3.2),(-397,25,-1,.41,3.8),(-374,28,1,.5,2.8),
  (-352,-44,-1,.36,2.7),(-310,-28,1,.48,2.1),(-275,22,-1,.45,1.9)]:
  q=z-at-skew*(sx-.48*side)
  strain+=amplitude*gauss(sx-.48*side,span)*(.64*gauss(q-8.,9.)-gauss(q,6.7))
 # Harness depression under the long, tensioned webbing.
 strap=.56+.15*sin((z+424)*.0071)
 strain-=2.1*gauss(abs(a)-strap,.159)*gauss(z+332,122)
 r=strain*front
 return ((w+d+.58*r)*copysign(abs(sx)**.94,sx),y+(h+d+r)*copysign(abs(cy)**.89,cy),z)
s=1
loft('Waist',[[trunk(z,(k-22)*tau/44) for k in range(44)] for z in seq(-680,-163,63)],'cloth',44)
def belt(label,a0,a1,low,high,d1,d2,mat,n=28):
 rows=[]
 for a in seq(a0,a1,n):
  z=-431.-23.*sin(a)**2+4.*sin(a)
  rows.append([trunk(z+dz,a,d) for dz,d in [(low,d1),(low,d2-1),(low+1,d2),(high-1,d2),(high,d2-1),(high,d1)]])
 loft(label,rows,mat)
# The two wider restraint webs sit on the torso and return under the
# waist assembly. Their seam paths follow the changing suit cross section.
def strap_point(z,s,k,h):
 a=s*(.56+.15*sin((z+424)*.0071)+k*.153)
 return trunk(z,a,h+1.3*(1.-k*k))
def restraint(s,tag,z0,z1,width,low,high,mat,n):
 rows=[]
 for z in seq(z0,z1,n):
  row=[]
  for k,h in [(-1.,low),(-1.,high-.7),(-.91,high),(0.,high),(.91,high),(1.,high-.7),(1.,low)]:
   row.append(strap_point(z,s,k*width,h))
  rows.append(row)
 loft(tag,rows,mat)
for s in [-1,1]:
 restraint(s,'HarnessWeb',-451,-163,1.,-2.7,4.7,'webbing',46)
 restraint(s,'HarnessFold',-391,-329,.82,3.1,7.1,'tab',10)
 for edge in [-.85,.85]:
  tube('HarnessEdge',[strap_point(z,s,edge,4.7) for z in seq(-442,-164,46)],.48,'hem')
 for z in [-335.,-310.]:
  restraint(s,'HarnessKeeper',z,z+5,1.20,4.,11.1,'metal',3)
 for k in [-1.08,1.08]:
  tube('SideRail',[strap_point(z,s,k,8.4) for z in seq(-332,-307,7)],2.3,'metal',10)
 tube('Adjuster',[strap_point(-319.,s,k,9.4) for k in seq(-1.,1.,11)],2.4,'alloy',10)
 for a in [.355,.812]:
  tube('PanelDart',[trunk(z,s*a+.018*sin(z*.026),.03) for z in seq(-517,-164,55)],.72,'hem')
 # Narrow reinforced placket with a folded lip on either side. The steel
 # teeth engage on the centreline; there is no parallel free-standing rail.
 rows=[]
 for z in seq(-499.,-163.,51):
  rows.append([trunk(z,s*a,h) for a,h in [(.009,-1.8),(.009,1.25),(.024,1.75),(.071,1.08),(.079,-1.8)]])
 loft('ZipTapeFront',rows,'hem')
 tube('MainTopstitch',[trunk(z,s*.055,1.18) for z in seq(-496,-164,54)],.45,'welt')
 belt('WaistBand',s*.035,s*1.94,-23.,23.,-3.3,4.2,'webbing',37)
 for h in [-19.,19.]:
  tube('BoundEdge',[trunk(-431.-23.*sin(a)**2+4.*sin(a)+h,a,4.45) for a in seq(s*.043,s*1.94,40)],.68,'hem')
 belt('WaistAdjuster',s*.33,s*.92,-15.,15.,3.4,6.25,'tab',15)
 for k in [.51,1.17]:
  belt('BeltLoop',s*k,s*(k+.096),-29.,29.,-2.,8.4,'pocket',4)
 # Darkened metal adjuster web around a captive keeper.
 for k in [.265,.368]:
  tube('BuckleBar',[trunk(-431.-23.*sin(s*k)**2+4.*sin(s*k)+dz,s*k,7.5) for dz in seq(-18,18,5)],2.,'metal')
 for h in [-18.,18.]:
  tube('BuckleBar',[trunk(-431.-23.*sin(a)**2+4.*sin(a)+h,a,7.5) for a in seq(s*.265,s*.368,4)],2.,'metal')
for j,z in enumerate(seq(-402.,-165.,77)):
 side=1 if j%2 else -1
 tube('Closure',[trunk(z+k*.23,k*side*.015,1.43) for k in (-.45,1.)],.76,'metal',5)
box('Clasp',(0,-13,-431),(60,17,48),'hem',(0,0,0),3)
box('ClaspBody',(0,-3,-431),(47,8,36),'metal',(0,0,0),2)
box('ReleaseTongue',(-3,2,-431),(28,6,21),'tab',(0,0,0),2)
for x in [-18.,18.]:
 put('ClaspPin','cyl(2.3,3,axis=y,segs=10) | move'+fields((x,1,-431)),'alloy')
(D/'lap.pipe').write_text('\n'.join(S)+'\n',encoding='ascii')
(D/'parts.json').write_text(json.dumps(parts,indent=1))
with (D/'bob.log').open('w',encoding='utf8') as fp:
 result=call([BOB,'eval','--strict','--scene','--out',D/'lap.obj',D/'lap.pipe'],cwd=D,stdout=fp,stderr=fp)
print((D/'bob.log').read_text(errors='replace')[:520])
if result.returncode:raise SystemExit(result.returncode)
if '--bob-only' in sys.argv:raise SystemExit(0)
with (D/'blender.log').open('w',encoding='utf8') as fp:
 result=call([cfg['blender'],'-b','--factory-startup','--disable-autoexec','-t','2','--python-exit-code','1','-P',HERE/'finish.py'],cwd=ROOT,stdout=fp,stderr=fp)
log=(D/'blender.log').read_text(encoding='utf8',errors='replace')
print(log[-1360:])
if result.returncode or 'LAP READY' not in log:raise SystemExit(1)
b=(D/'lap.glb').read_bytes();doc=json.loads(b[20:20+struct.unpack_from('<I',b,12)[0]])
assert len(doc['meshes'])==1 and len(doc['meshes'][0]['primitives'])==1
assert set(doc['meshes'][0]['primitives'][0]['attributes'])=={'POSITION','NORMAL','TANGENT','COLOR_0','TEXCOORD_0','TEXCOORD_1'}
if '--stage' not in sys.argv:
 shutil.copyfile(D/'lap.glb',ROOT/'game/career/cockpit/lap.glb')
