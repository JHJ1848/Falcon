"""Create the native Bob solids used for the Nightfalcon panoramic station.
All sketches use millimetres. X right, Y nose, Z up. See REFERENCES.md.
"""
from pathlib import Path
from math import *
from collections import defaultdict
import sys, json
import os,shutil
source=Path(__file__).resolve().parent
root=source.parents[2]
here=Path(os.environ.get('FALCON_STUDIO',root/'work/cabin_lab'))/'shell'
here.mkdir(parents=True,exist_ok=True)
bob=os.environ.get('BOB') or shutil.which('bob') or here.parent/'bob.exe'
sys.path.insert(0,str(root/'tools'))
from job import call,cfg
palette={
"Black":(.048,.056,.063,.10), "Rubber":(.095,.105,.109,.10),
"Seal":(.128,.14,.145,.14), "Trim":(.19,.212,.221,.25),
"Bow":(.123,.137,.149,.38), "Strip":(.223,.24,.25,.52),
"Panel":(.143,.155,.165,.27), "Dash":(.106,.117,.126,.23),
"Cast":(.265,.28,.29,.44), "Fast":(.375,.385,.38,.68),
"Alloy":(.47,.48,.49,.78), "Nickel":(.62,.62,.59,.8),
"Grip":(.214,.22,.229,.14), "Titan":(.294,.31,.325,.58),
"Yellow":(.739,.573,.184,.28), "Red":(.462,.148,.099,.36),
"RedTop":(.614,.202,.132,.40), "Gasket":(.074,.081,.084,.09),
"Wire":(.194,.2,.184,.12), "Wrap":(.33,.353,.334,.21),
"White":(.704,.696,.609,.21), "Amber":(.853,.56,.12,.97),
"Green":(.45,.746,.526,.975), "Lens":(.054,.094,.105,.58),
"Glass":(.103,.16,.199,.53), "Dark":(.072,.088,.091,.32),
}
batches=defaultdict(list)
def nums(p):
 if isinstance(p,list):return '['+','.join(map(nums,p))+']'
 if isinstance(p,tuple):return '('+','.join(map(nums,p))+')'
 return str(round(p,5))
def add(tag,mat,body):
 # Calibrate the original 620px sketch to the public 20 by 8 inch PCD.
 # Keep the full-size pressure vessel and the optional projector independent.
 if group in ('Coaming','Footwell','Port','Starboard') and tag not in ('RearBulkhead','Floor','Return'):
  body+=' | scale(0.6940342256) | move(0,75.27601985,-25.49454094)'
 tag=f'{group}_{tag}_{len(batches[group]):04}_{mat}'
 params=nums(palette[mat][:3])
 batches[group].append(f'{tag} = {body} | mat("{mat}",color={params})')
def box(tag,mat,xyz,dims,bevel=0,rot=None,n=1):
 cmd=f'box{nums(dims)}'
 if bevel:cmd+=f' | bevel(all,{bevel},{n})'
 if rot:cmd+=f' | rot{nums(rot)}'
 add(tag,mat,cmd+' | move'+nums(xyz))
def cyl(tag,mat,xyz,r,h,axis='y',n=16,b=0):
 cmd=f'cyl({r},{h},axis={axis},segs={n})'
 if b:cmd+=f' | bevel(rim,{b},1)'
 add(tag,mat,cmd+' | move'+nums(xyz))
def conduit(tag,mat,pts,r,n=8):
 add(tag,mat,f'tube({nums(pts)},r={nums(r)},segs={n})')
def loft(tag,mat,rows):
 add(tag,mat,f'loft({nums(rows)})')
def arc(x,z,r,a,b,n=6):
 return [(x+r*cos(radians(a+(b-a)*i/n)),z+r*sin(radians(a+(b-a)*i/n))) for i in range(n+1)]
def rect(x,z,w,h,r=2,n=4):
 return sum([arc(x+dx*(w/2-r),z+dz*(h/2-r),r,a,a+90,n) for dx,dz,a in [(1,-1,-90),(1,1,0),(-1,1,90),(-1,-1,180)]],[])
def profile(tag,mat,sketch,y,t,holes=None):
 body=f'extrude2d({nums(sketch)},h={t}'
 if holes:body+=',holes='+nums([list(reversed(h)) for h in holes])
 add(tag,mat,body+') | rot(90,0,0) | move'+nums((0,y+t,0)))
def ring(tag,mat,x,z,w,h,r,y,t,g):
 profile(tag,mat,rect(x,z,w,h,r),y,t,[rect(x,z,w-2*g,h-2*g,max(1.,r-g))])
def badge(label,x,y,z,size=4.5,col='White'):
 add('Stencil',col,f'text3d("{label}",size={size},depth=.35) | rot(90,0,0) | move'+nums((x,y,z)))
def screw(x,y,z,r=3.4,side=0):
 # Recessed retaining cup, dull fastener and internal hex drive.
 axis='x' if side else 'y'
 def v(d):return (x-side*d,y,z) if side else (x,y-d,z)
 cyl('Cup','Black',v(.35),r*1.32,1.1,axis,12)
 cyl('Cap','Fast',v(1.04),r,.8,axis,12)
 cyl('Socket','Black',v(1.55),r*.48,.3,axis,6)
def blade(x,y,z,lever,tip='Grip'):
 cyl('SwitchBase','Black',(x,y-1,z),9,3,n=14)
 cyl('Nut','Fast',(x,y-3,z),7,4,n=6)
 cyl('Bush','Rubber',(x,y-6,z),5,5,n=12)
 conduit('Stem','Nickel',[(x,y-6,z),(x,y-22,z+lever)],2.5)
 box('Cap',tip,(x,y-24,z+lever),(13,7,8),1.8,n=2)
def wheel(x,y,z,r=15):
 cyl('Well','Black',(x,y-1,z),r+3,4,n=24)
 cyl('Surround','Titan',(x,y-3,z),r+1,3,n=24)
 cyl('Dial','Grip',(x,y-11,z),r,15,n=24)
 cyl('DialLip','Trim',(x,y-18,z),r-1,3,n=24)
 cyl('DialFace','Panel',(x,y-20,z),r-3,2,n=20)
 for i in range(14):
  a=i*tau/14
  cyl('Flute','Seal',(x+r*cos(a),y-11,z+r*sin(a)),1.25,11,n=6)
 for i in range(9):
  a=radians(-124+31*i)
  box('Scale','White',(x+(r+7)*sin(a),y-.18,z+(r+7)*cos(a)),(1.4,.5,4.8 if not i%2 else 2.8),rot=(0,degrees(a),0))
 box('Index','White',(x-2.7,y-21.2,z+r*.58),(1.8,.5,r*.57),rot=(0,-17,0))

# Formed, continuous shroud and recessed panoramic glass cartridge.
group='Coaming'
def brow(y,w,top,low,r,t):
 # U section with generous rolled outer corners.
 def layer(w,top,r):
  return [(-w,low)]+arc(-w+r,top-r,r,180,90,10)+arc(w-r,top-r,r,90,0,10)+[(w,low)]
 return [(x,y,z) for x,z in layer(w,top,r)+layer(w-t,top-t,r-t)[::-1]]
loft('Dashboard','Panel',[brow(*q) for q in [(506,413,-190,-334,46,9),(514,415,-189,-346,47,11),
 (549,422,-197,-387,49,14),(586,431,-213,-417,54,15),(700,460,-248,-461,68,22),(818,491,-286,-524,76,25)]])
loft('RolledLip','Trim',[brow(*q) for q in [(500,408,-193,-331,42,6),(502,412,-190,-333,45,11),
 (506,415,-188,-335,47,15),(512,416,-188,-338,47,13)]])
loft('LipBinding','Rubber',[brow(*q) for q in [(499,408,-194,-330,43,5),(500,411,-192,-332,44,10),(503,412,-192,-333,45,10)]])
loft('SunSeal','Gasket',[brow(515,405,-200,-340,37,4),brow(552,410,-210,-367,37,6)])
# Contact shoulder and optical recess. Sketch lens at Y=564 before calibration.
box('PCDBack','Black',(0,600,-381),(807,69,362),8,n=2)
ring('Casting','Dash',0,-381,808,362,21,552,28,23)
ring('Chamfer','Trim',0,-381,797,346,18,549,7,4)
ring('Cover','Bow',0,-381,788,337,14,548.5,9,11)
ring('GlassSeat','Black',0,-381,756,324,9,549,16,6)
ring('GlassSeal','Seal',0,-381,743,309,5,558,7,2.5)
# Slim side and bottom retention hardware, no rows of invented keycaps.
for s in (-1,1):
 for x,z in [(381,-231),(381,-530),(199,-541),(255,-218)]:screw(s*x,548.4,z,2.9)
 for k in range(2):
  box('Catch','Black',(s*386,548,-318-k*114),(9,3,37),1.2)
  box('Catch','Strip',(s*386,546,-317-k*114),(5,2,27),.7)
 # Cheek skins flare towards the side consoles over the quadrants.
 rows=[]
 for y,x,z,tip in [(505,409,-330,-423),(522,417,-348,-475),(560,426,-371,-528),(656,448,-408,-607)]:
  rows.append([(s*a,y,b) for a,b in [(x-6,z+9),(x+5,z+9),(x+12,z-9),(x+38,z-24),(x+110,z-57),(x+120,z-75),(x+120,tip),(x+109,tip),(x+109,z-79),(x+102,z-66),(x+32,z-35),(x+1,z-18)]])
 loft('WingReturn','Panel',rows)
# Slope and fore/aft seam in the glare shield. The center raised fitting is
# visible in the Lockheed training brochure.
for s in (-1,1):
 conduit('Seam','Rubber',[(s*326,523,-190),(s*331,550,-197),(s*344,586,-212),(s*363,700,-247)],1.45)
box('TopBoss','Bow',(0,566,-194),(48,42,16),5,( -16,0,0),2)
box('TopGlass','Lens',(0,551,-192),(27,15,10),3,(-16,0,0))
# The bulkhead closes the entire field of view. Lower pedal wells and the
# central pedestal stand proud of it, with visible space between them.
group='Footwell'
box('RearBulkhead','Black',(0,831,-707),(1460,56,734),8)
for side in (-1,1):
 box('Return','Black',(side*465,566,-608),(198,173,478),18)
box('Floor','Gasket',(0,186,-914),(1370,1320,28),9)
for s in [-1,1]:
 x=s*241
 box('ToeWell','Dark',(x,788,-712),(248,48,293),14,n=2)
 box('PedalArm','Titan',(x,729,-756),(29,57,274),6,(-16,0,0))
 box('PedalPlate','Bow',(x,688,-678),(125,26,149),7,(-11,0,0))
 ring('PedalFrame','Fast',x,-675,115,137,14,653,18,7)
 box('PedalWeb','Cast',(x,655,-674),(9,12,115),3)
 box('PedalRubber','Rubber',(x,645,-723),(123,22,34),5)
 for k in range(5):box('PedalGrip','Trim',(x,633,-735+k*6),(114,3,2))
 for dx in [-50,50]:screw(x+dx,652,-615,3)
 # Inner well shield and braided supply line following its upper corner.
 box('ShinGuard','Bow',(s*365,617,-709),(33,186,321),8)
 for dx in [0,13]:
  conduit('Loom','Wire' if not dx else 'Rubber',[(s*(321+dx),596,-539),(s*(329+dx),597,-580),(s*(332+dx),614,-602),(s*(332+dx),675,-643),(s*(338+dx),702,-688),(s*(336+dx),702,-820)],6,10)
 for z,y in [(-569,596),(-745,702)]:box('Pclip','Strip',(s*337,y,z),(36,20,10),2)
profile('Pedestal','Bow',[(-124,-544),(124,-544),(124,-760),(87,-830),(39,-830),(39,-895),(-39,-895),(-39,-827),(-111,-817),(-124,-762)],489,169)
box('PedestalBrim','Trim',(0,498,-556),(259,81,24),6,(-7,0,0),2)
# The below-display peripheral unit carries three rheostats and a recessed
# dark standby lens. No frozen flight numbers are painted on the lens.
box('ControlFace','Panel',(0,482,-663),(231,26,158),6)
ring('LensBevel','Strip',56,-664,111,133,6,463,12,7)
box('Lens','Glass',(56,468,-664),(98,6,122),2)
for i in range(3):wheel(-80,469,-614-48*i,12)
blade(-25,469,-655,-6,'Alloy')
for x in (-109,109):
 for z in (-592,-732):screw(x,469,z,2.8)
cyl('Socket','Black',(0,481,-850),31,18,n=24)
cyl('Collar','Titan',(0,469,-850),26,9,n=24)
cyl('Recess','Gasket',(0,462,-850),22,7,n=24)
box('PullTab','Grip',(-76,468,-776),(33,61,66),8,n=2)
badge('PULL',-76,437,-776,6)
# Narrow avionics lip below the panoramic screen.
box('Bridge','Dash',(0,534,-554),(269,50,33),4)
for x in [-86,-30,30,86]:
 box('Recess','Black',(x,507,-553),(45,6,21),2)
 box('SoftControl','Grip',(x,503,-553),(36,6,15),2)
 box('Witness','White',(x,499,-550),(9,1,1.5))
# Independent side panels from the published rig, not mirrored hardware.
group='Port'
for s in (-1,1):
 group='Port' if s<0 else 'Starboard'
 # Narrow outboard cheek and an inboard control rack. The distinctively
 # sloping upper edge of each rack meets the underside of the shroud.
 profile('Web','Dash',[(s*x,z) for x,z in [(395,-295),(415,-307),(512,-384),(558,-395),(558,-788),(416,-788),(395,-604)]],529,185)
 profile('Inboard','Panel',[(s*x,z) for x,z in [(401,-318),(414,-324),(469,-366),(469,-654),(401,-654)]],514,19)
 profile('Outboard','Bow',[(s*x,z) for x,z in [(473,-374),(501,-393),(543,-405),(543,-661),(473,-661)]],510,23)
 for x,z in [(410,-338),(459,-372),(410,-634),(459,-634),(481,-401),(534,-415),(481,-651),(534,-651)]:screw(s*x,514 if x<470 else 510,z,3.7)
 # Independent weather boots, captive hinge barrel and guarded toggle.
 if s<0:
  wheel(-436,514,-383,13)
  box('PowerWell','Black',(-436,512,-440),(34,6,36),2)
  box('ToggleBoot','Grip',(-436,503,-440),(26,17,27),4,(-15,0,0))
  blade(-436,514,-505,11,'Grip')
  badge('UP',-436,513.7,-484,5)
  box('SelectorGate','Black',(-437,509,-567),(27,13,56),4)
  conduit('GearStem','Titan',[(-437,506,-559),(-437,473,-579)],6)
  cyl('GearHandle','Rubber',(-437,471,-581),15,16,'x',20)
  cyl('GearHub','Fast',(-428,471,-581),10,2,'x',18)
  # Alternating diagonal paint on a captive rotary control.
  box('CautionBase','Black',(-507,508,-472),(61,6,61),3)
  for i in range(-3,4):
   a=max(-27.,-27.+i*16.);b=min(27.,27.+i*16.)
   if b-a>2:conduit('Stripe','Yellow',[(-507+a,504.5,-472+a-i*16.),(-507+b,504.5,-472+b-i*16.)],2.8,6)
  cyl('GripBase','Grip',(-507,491,-472),23,25,n=24)
  cyl('Detent','Titan',(-507,476,-472),19,6,n=24)
  cyl('GripCap','Black',(-507,472,-472),15,4,n=24)
  for i in [-1,0,1]:
   r=10 if i else 14
   conduit('Caution','Yellow',[(-507+i*7-r*.707,469,-472-i*7-r*.707),(-507+i*7+r*.707,469,-472-i*7+r*.707)],2.6,6)
  badge('PULL',-507,509.5,-430,6)
  blade(-507,510,-560,-9,'Alloy')
  for z in (-538,-582):box('Witness','White',(-507,509.7,z),(15,.7,2))
 else:
  # Yellow hazard border around the right-hand red guard, with a recessed
  # body, front edge rolled away from the finger and visible hinge pins.
  x=434
  box('GuardSeat','Black',(x,512,-422),(60,7,103),3)
  ring('CautionBand','Yellow',x,-422,55,98,5,507,4,9)
  for sgn in [-1,1]:
   for k in range(6):
    z=-456+k*14
    profile('Hash','Gasket',[(x+sgn*18,z-4),(x+sgn*27,z+4),(x+sgn*27,z+10),(x+sgn*18,z+2)],506,1.3)
  box('CoverShadow','Gasket',(x,498,-422),(35,25,73),4)
  box('FireGuard','Red',(x,485,-422),(29,34,62),5,(-9,0,0),2)
  box('GuardLip','RedTop',(x,473,-448),(31,16,10),3,(-9,0,0))
  cyl('Barrel','Titan',(x,491,-391),6,39,'x',16)
  cyl('Hinge','RedTop',(x,491,-391),7,22,'x',16)
  for u in [-1,1]:
   cyl('Pin','Nickel',(x+20*u,491,-391),3,3,'x',12)
   box('HingePost','Panel',(x+15*u,501,-391),(8,25,14),3)
  badge('AUTO',x,513.6,-357,5)
  # Outboard equipment rack with the smaller yellow safety cover.
  ring('OutboardTrim','Yellow',508,-454,48,51,3,504,6,6)
  box('GuardRoot','Black',(508,497,-452),(32,20,37),3)
  box('Guard','Yellow',(508,489,-451),(27,18,34),4,(12,0,0))
  cyl('Barrel','Alloy',(508,491,-434),4,35,'x',12)
  wheel(508,510,-527,16)
  blade(508,510,-594,6,'Grip')
  for i in range(3):
   cyl('AnnunciatorBase','Black',(421+i*13,511,-501),5,7,n=12)
   cyl('Annunciator','Green' if i==1 else 'Lens',(421+i*13,507,-501),3,2,n=12)
# Thick canopy bow, continuous channel seal and a short grab handle.
group='Canopy'
# Complete the aft enclosure revealed by large downward glances. The seat
# cradle and the side bolsters follow the publicly visible US16E proportions.
box('AftFrame','Bow',(0,-466,-413),(1250,58,1092),23,n=2)
box('SeatSpine','Panel',(0,-412,-251),(455,47,849),18,n=2)
box('BackPad','Grip',(0,-390,-312),(352,31,620),13,n=3)
box('SeatTub','Bow',(0,-51,-765),(492,463,76),17,n=2)
box('Cushion','Grip',(0,-47,-710),(446,435,44),19,n=3)
for s in (-1,1):
 box('PanLip','Rubber',(s*231,-55,-685),(21,422,91),8,n=2)
 box('SideReturn','Dash',(s*429,-172,-552),(243,538,250),12,n=2)
 box('SeatSide','Panel',(s*211,-341,-434),(46,172,524),19,n=2)
 box('LumbarBolster','Grip',(s*187,-302,-516),(42,89,248),16,n=2)
 conduit('EdgeBinding','Seal',[(s*221,135,-655),(s*221,124,-642),(s*221,100,-638),(s*221,-212,-638),(s*221,-242,-632),(s*221,-266,-617)],4,8)
 for y in (-371,-170,73):
  box('SillTie','Bow',(s*462,y,-416),(105,32,30),5,n=2)
  cyl('Nut','Fast',(s*446,y,-400),5,4,'z',8)
def bow(t,dr,dy):
 a=radians(t)
 return ((552+dr)*cos(a),440-110*sin(a)+dy, (527+dr)*sin(a)+18)
for tag,mat,cross in [
 ('Extrusion','Bow',[(-14,3),(-12,-12),(-8,-17),(10,-17),(16,-12),(17,11),(-9,13)]),
 ('Land','Strip',[(-12,-12),(-10,-17),(-7,-19),(-3,-18),(-3,-15)]),
 ('Seal','Gasket',[(12,-14),(14,-17),(19,-15),(21,-8),(21,6),(17,12),(14,8)]),
 ('RubberCord','Rubber',[(-17,-6),(-15,-13),(-12,-14),(-10,-8),(-12,5),(-16,5)])]:
 loft(tag,mat,[[bow(t,dr,dy) for dr,dy in cross] for t in range(-27,208,2)])
for s in [-1,1]:
 def pt(t,dr,dy):
  x,y,z=bow(t,dr,dy)
  return s*x,y,z
 for angle in [-21,-10,2,17,36,57,80]:
  x,y,z=pt(angle,4,-17);screw(x,y,z,3)
 # Weatherstrip and cable clipping into the bow at its roots.
 for dr,dy,r,mat in [(-21,0,5.,'Rubber'),(-25,8,3.,'Wire')]:
  conduit('Defog',mat,[pt(t,dr,dy) for t in range(6,-23,-2)]+[(s*484,479,-206),(s*471,480,-255),(s*470,491,-305)],r)
 for a in [-18,-6,4]:
  x,y,z=pt(a,-14,-11)
  box('Clip','Trim',(x,y,z),(33,16,13),2,(0,s*-a,0))
  screw(x+s*6,y-8,z,2.5)
 # Bent tubular grab handle and the flanged feet seen on the FMS.
 handle=[pt(t,i,-17) for t,i in [(-17,-5),(-16,-18),(-15,-29),(-13,-34),(-10,-36),(-7,-36),(-5,-32),(-4,-21),(-3,-5)]]
 conduit('Grab','Bow',handle,6.8,12)
 for pos in [handle[0],handle[-1]]:
  x,y,z=pos
  box('Mount','Panel',(x,y,z),(22,21,26),4)
  screw(x,y-11,z+7,2.6)
 # Closed sill structure under the canopy, including the top gasket,
 # machined recesses and retaining straps that are visible in side-glance.
 group='SillL' if s<0 else 'SillR'
 box('Sidewall','Panel',(s*576,12,-566),(54,954,723),9)
 box('CanopyRail','Strip',(s*564,37,-220),(78,905,44),7,n=2)
 box('RailRebate','Black',(s*550,26,-197),(33,879,6),2)
 for xx in (539,554):conduit('Seal','Rubber',[(s*xx,-408,-193),(s*xx,384,-193),(s*(xx-6),470,-204),(s*(xx-9),552,-238)],5,10)
 box('Shoulder','Bow',(s*543,25,-278),(28,924,88),5)
 box('Bead','Trim',(s*526,16,-241),(10,894,9),2.3)
 box('LowerRib','Dash',(s*541,-2,-372),(30,940,99),4)
 # Return the rails to the forward bulkhead. The seal, flange and stepped
 # liner are continuous round the foot of the bow, with no open end grain.
 sweep_pts=[(556,451,-200),(553,469,-201),(550,478,-203),(542,494,-206),
  (530,508,-210),(514,520,-214),(485,537,-218),(452,553,-222),
  (419,572,-224),(376,585,-227),(339,592,-228),(293,602,-233)]
 def corner(depth,section):
  rows=[]
  for i,(x,y,z) in enumerate(sweep_pts):
   a,b=sweep_pts[max(0,i-1)],sweep_pts[min(len(sweep_pts)-1,i+1)]
   nx,ny=b[1]-a[1],a[0]-b[0];l=hypot(nx,ny)
   rows.append([(s*(x+k*nx/l),y+k*ny/l,z+v-depth) for k,v in section])
  return rows
 loft('RailTurn','Bow',corner(0,[(-25,-79),(-25,-14),(-23,-6),(-18,-2),
  (-10,0),(28,0),(35,-4),(39,-12),(39,-85),(15,-86)]))
 loft('TurnTrim','Trim',corner(0,[(-26,-25),(-26,-19),(-22,-19),(-22,-25)]))
 loft('CornerSkin','Dash',corner(65,[(-15,-180),(-15,-25),(-22,-12),
  (-22,-3),(38,-3),(80,-18),(80,-180)]))
 for k in [-11,4]:
  conduit('CornerSeal','Rubber',[q[0] for q in corner(-1,[(k,0)])],4.3,10)
 for y in [339.,256.,69.,-20.]:
  box('Socket','Black',(s*532,y,-199),(16,51,8),2)
  box('Collar','Titan',(s*531,y,-194),(18,56,4),1)
  box('PinSlot','Gasket',(s*531,y,-191),(10,33,4),1)
  for v in (-21.,21.):cyl('ClampBolt','Fast',(s*531,y+v,-191),2.8,3,'z',8)
 for y in [426.,285.,145.,-32.]:
  box('Retainer','Dash',(s*527,y,-277),(9,67,53),3)
  box('Catch','Trim',(s*521,y,-269),(8,52,26),3)
  box('Recess','Gasket',(s*516,y,-269),(4,31,14),1)
  cyl('CrossPin','Fast',(s*513,y,-269),3.7,29,'y',10)
  for zz in (-263,-292):
   for yy in (-21,21):screw(s*516,y+yy,zz,2.5,s)
 # Flat ribbon and two sleeved runs; terminate into strain relief on the
 # side of the rack, clear of the pilot's knuckles and control arcs.
 for j,d in enumerate([0,13,24]):
  conduit('Harness',['Rubber','Wire','Gasket'][j],[(s*519,-280,-310-d),(s*519,20,-310-d),(s*520,180,-310-d),(s*522,326,-310-d),(s*523,387,-313-d),(s*511,446,-336-d),(s*510,479,-372-d),(s*510,515,-394-d)],5.8 if not j else 4.,10)
 for y in (21.,180.,327.):
  box('Strap','Wrap',(s*515,y,-322),(18,11,45),2)
  screw(s*506,y,-305,2.6,s)
 box('ConduitReturn','Black',(s*522,132,-490),(60,840,176),6)
 # Inward facing knee guard down the side of the pedestal.
 box('KneeRail','Bow',(s*284,272,-609),(17,377,238),8,n=2)
 box('WearStrip','Seal',(s*279,266,-498),(21,331,31),6,n=2)
 for yy in [174.,365.]:screw(s*268,yy,-498,3,s)
 group='Canopy'

# Optional fixed HUD only. Omit the entire moving-hardware node for the HMD.
group='Optical'
box('LightTrap','Dash',(0,624,-198),(216,112,25),6,(-14,0,0))
for i in range(6):
 box('Baffle','Rubber',(0,595+i*13,-187-i*3.4),(194,6,14),2,(-14,0,0))
for s in (-1,1):
 box('Foot','Panel',(s*151,556,-187),(39,63,32),5)
 screw(s*151,524,-185,4)
 conduit('Strut','Bow',[(s*151,540,-181),(s*155,591,-177),(s*172,692,-161),(s*183,726,-152)],9.5,12)
 cyl('Pivot','Trim',(s*174,693,-162),15,24,n=16)
 screw(s*174,681,-162,5.)
pts=[(-104,154),(-129,59),(-129,-66),(-122,-78),(-100,-86),(-60,-90),(0,-92),(60,-90),(100,-86),(122,-78),(129,-66),(129,59),(104,154)]
conduit('CombinerSeal','Fast',[(x*(777-y*.45)/477.736,777-y*.45,-(y+7)*(777-y*.45)/477.736) for x,y in pts],1.75)

if __name__=='__main__':
 (here/'palette.json').write_text(json.dumps(palette,indent=1))
 for group,lines in batches.items():
  src=here/f'{group}.pipe'
  src.write_text(f'# Nightfalcon / {group} / millimetres, Y forward, Z up\nunits("mm")\n'+'\n'.join(lines)+'\n',encoding='ascii')
  with (here/f'{group}.log').open('w') as fp:
   p=call([bob,'eval','--strict',src,'--scene','--out',src.with_suffix('.obj')],stdout=fp,stderr=fp)
  report=(here/f'{group}.log').read_text(errors='ignore')
  print(group,len(lines),'solids',p.returncode,report[:260] if p.returncode else report.splitlines()[0])
  if p.returncode:sys.exit(p.returncode)
 if '--blender' in sys.argv:
  with (here/'blender.log').open('w') as fp:
   p=call([cfg['blender'],'-b','--factory-startup','--disable-autoexec','-t','2','--python-exit-code','1','-P',source/'finish.py'],stdout=fp,stderr=fp)
  print((here/'blender.log').read_text(errors='replace')[-1200:])
  if not p.returncode:
   call([sys.executable,source/'verify.py'],check=True)
   shutil.copy2(here/'housing.glb',root/'game/career/cockpit/housing.glb')
  sys.exit(p.returncode)
