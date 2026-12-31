"""Blender pass: remesh the closed Bob glove lasts, refine seams, bind, bake
hemisphere occlusion in rest position, retain workpieces and export a game skin."""
import bpy, bmesh, sys, os, math, json, time
from pathlib import Path
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from collections import defaultdict
here=Path(__file__).resolve().parent
root=here.parents[1]
work=Path(os.environ.get('FALCON_STUDIO',root/'work/cabin_lab'))/'pilot'
slot=root/'game/career/cockpit'
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version=0
scene=bpy.context.scene
scene.unit_settings.system='METRIC'
scene.unit_settings.length_unit='MILLIMETERS'
scene.render.resolution_x=1920
scene.render.resolution_y=1080
pattern=json.loads((work/'pattern.json').read_text())
def col(name):
 c=bpy.data.collections.new(name);scene.collection.children.link(c);return c
refs=col('COL_Reference')
stock=col('COL_Blockout · Bob | individual solids')
sculpts=col('COL_Sculpt · glove lasts')
art=col('COL_Geo · articulated pilot')
def blender(p):
 return Vector((p[0],-p[2],p[1]))*.001
def xyz(array):return array[:,[0,2,1]]*np.array([1000.,1000.,-1000.])
def new(name,verts,faces,group):
 mesh=bpy.data.meshes.new('Mesh_'+name)
 mesh.from_pydata(verts,[],faces)
 if mesh.validate():raise RuntimeError('invalid topology: '+name)
 mesh.update()
 ob=bpy.data.objects.new('SM_'+name,mesh)
 group.objects.link(ob)
 return ob
def active(o):
 bpy.ops.object.select_all(action='DESELECT')
 o.select_set(True);bpy.context.view_layer.objects.active=o
def apply(o,mod):
 active(o); bpy.ops.object.modifier_apply(modifier=mod.name)
def verts(me):
 a=np.empty(len(me.vertices)*3,dtype=np.float32)
 me.vertices.foreach_get('co',a)
 return a.reshape((-1,3))
def dup(o,c,name):
 du=o.copy();du.data=o.data.copy();du.name='SM_'+name;c.objects.link(du)
 return du
def group_meshes(objects,name,collection):
 vs=[];fs=[]
 for ob in objects:
  start=len(vs);vs.extend(v.co[:] for v in ob.data.vertices)
  fs.extend(tuple(start+i for i in f.vertices) for f in ob.data.polygons)
 return new(name,vs,fs,collection)
def bob_obj(path):
 vs=[]; fs=[];idx=0;key=''
 def accept():
  if vs:yield key,new(key,vs,fs,stock)
 for raw in path.read_text().splitlines():
  if raw.startswith('o '):
   yield from accept()
   idx+=len(vs);vs=[];fs=[];key=raw[2:].strip()
  elif raw.startswith('v '):vs.append(tuple(float(q)*.001 for q in raw.split()[1:]))
  elif raw.startswith('f '):fs.append(tuple(int(t.split('/')[0])-1-idx for t in raw.split()[1:]))
 yield from accept()
raw=dict(bob_obj(work/'station.obj'))
assert len(raw)==len(pattern['parts'])
print('BOB import',len(raw),flush=True)
# Reference swatches in sRGB. Material families use scanned maps in the blend,
# with the flight shader reading the same UV and material IDs from the GLB.
swatch={
 'cloth':('292d32',.03,'weave'),'hem':('181b1e',.05,'weave'),'welt':('484c50',.07,'weave'),
 'velcro':('1e2226',.09,'knit'),'jersey':('272b30',.29,'knit'),'hide':('1b1e22',.47,'hide'),
 'tab':('24282c',.12,'weave'),'webbing':('22262a',.11,'weave'),
 'grip':('2b2d30',.64,None),'boot':('191b1e',.61,None),'pedestal':('30343a',.70,None),
 'rim':('565859',.82,None),'mark':('d7d3ba',.91,None),'safety':('9e3427',.92,None),
 'steel':('888989',.84,None),'graphite':('3b3d3e',.76,None)}
def rgba(name):
 s=swatch[name][0];return [int(s[i:i+2],16)/255. for i in (0,2,4)]+[1.]
mats={}
for ident,(hexcode,code,tex) in swatch.items():
 ma=bpy.data.materials.new('MAT_'+ident.capitalize())
 ma.use_nodes=True
 nodes=ma.node_tree.nodes;links=ma.node_tree.links;bs=nodes.get('Principled BSDF')
 color=[i**2.2 for i in rgba(ident)]
 ma.diffuse_color=bs.inputs['Base Color'].default_value=color
 bs.inputs['Metallic'].default_value=.72 if .75<code<.90 else 0.
 bs.inputs['Roughness'].default_value=.82 if code<.34 else (.46 if code>.71 else .65)
 if tex:
  maps={}
  for j,k in enumerate(['albedo','arm','normal']):
   node=nodes.new('ShaderNodeTexImage');node.location=(-1050,380-320*j)
   node.image=bpy.data.images.load(str(slot/'surfaces'/(tex+'_'+k+'.jpg')),check_existing=True)
   if k!='albedo':node.image.colorspace_settings.name='Non-Color'
   maps[k]=node
  nor=nodes.new('ShaderNodeNormalMap');nor.location=(-410,-390);nor.inputs['Strength'].default_value=1.75 if tex=='weave' else 2.12
  links.new(maps['normal'].outputs[0],nor.inputs['Color']);links.new(nor.outputs[0],bs.inputs['Normal'])
  split=nodes.new('ShaderNodeSeparateColor');split.location=(-430,-140)
  links.new(maps['arm'].outputs[0],split.inputs[0]);links.new(split.outputs[1],bs.inputs['Roughness'])
  lum=nodes.new('ShaderNodeRGBToBW');lum.location=(-675,400)
  links.new(maps['albedo'].outputs[0],lum.inputs[0])
  mix=nodes.new('ShaderNodeMixRGB');mix.blend_type='MULTIPLY';mix.location=(-385,400)
  mix.inputs[0].default_value=.69;mix.inputs[1].default_value=[i*1.42 for i in color[:3]]+[1.]
  links.new(lum.outputs[0],mix.inputs[2]);links.new(mix.outputs[0],bs.inputs['Base Color'])
  bs.inputs['Sheen Weight'].default_value=.13 if tex!='hide' else .025
 mats[ident]=ma
for k,ob in raw.items():ob.data.materials.append(mats[pattern['parts'][k]['finish']])
stock.hide_render=True;stock.hide_viewport=True
def sculpt(side):
 batch=[ob for k,ob in raw.items() if pattern['parts'][k]['group']==side+'_glove']
 last=group_meshes(batch,side+'_GS_FRP2_high',sculpts)
 active(last)
 last.data.remesh_voxel_size=.00105
 last.data.use_remesh_fix_poles=True
 bpy.ops.object.voxel_remesh()
 sm=last.modifiers.new('Soften glove seams','SMOOTH');sm.iterations=5;sm.factor=.7;apply(last,sm)
 me=last.data
 # Knuckle wrinkles in the actual glove surface. Displace along the sewn
 # shell, avoiding spherical knuckles and hard ribs at the finger joints.
 co=verts(me)
 loc=xyz(co)-np.array(pattern['joints'][side]['origin'])
 x,y,z=loc.T
 nr=np.empty_like(co);me.vertices.foreach_get('normal',nr.ravel())
 if side=='R':
  tendons=(.54*np.sin(.33*y-.062*z)+.37*np.sin(.18*y+.2*z))*np.clip((x-22.)/14.,0,1)
  flex=np.sin(.88*z+.13*y+np.sin(x*.21))*.51*np.exp(-((z-26)/13.)**2)
 else:
  tendons=(.57*np.sin(.31*x-.06*z)+.3*np.sin(.49*x+.2*z))*np.clip((y-37.)/10.,0,1)
  flex=np.sin(.75*z+.096*x+np.sin(y*.15))*.63*np.exp(-((z-31)/13.)**2)
 folds=.73*np.sin(z*.54+y*.11+x*.065+np.sin(.13*x+.1*y))*np.exp(-((z-77)/22.)**2)
 # Drape localised across the knuckles. Depress the flexion crease instead
 # of adding a contrasting band on top of each finger.
 if side=='R':
  ridge=np.exp(-((x+28.)/10.5)**2)
  crease=np.exp(-((z+10.7-1.65*np.sin(.27*y)) / 1.28)**2)
  pip=ridge*(.36*np.sin(.96*z+.59*y)-.94*crease)
  thumb=-.84*np.exp(-((y-28+.34*x-.18*z+4.3)/1.15)**2)*np.exp(-((x+20)/13)**2)
 else:
  ridge=np.exp(-((y-45.)/10.5)**2)
  pip=.57*ridge*np.sin(z*.71+.17*x+1.38*np.sin(.24*x)) * np.exp(-((z-4.)/23.)**2)
  thumb=-.73*np.exp(-((x+.3*z-.19*y-67.)/1.42)**2)
 # Prominence of the four knuckles and the hollows between extensor
 # tendons. Taper the ridges into a single plane before they meet the cuff.
 if side=='L':
  spread=(x+8.)*(1.+.0043*(z-14.))
  webs=sum(np.exp(-((spread-q)/6.7)**2) for q in (28.,8.,-12.,-31.))
  ridge=np.clip((y-33.+.34*z)/14.,0.,1.)
  tension=ridge*(1.44*webs-.72)*np.exp(-((z-13.)/27.)**2)
  tension+=ridge*.57*np.sin(.54*z-.14*x+np.sin(.23*x))*np.exp(-((z-44.)/12.)**2)
 else:
  compressed=np.clip((-x-24.)/8.,0.,1.)
  tension=compressed*.38*np.sin(.71*z+.16*y+.84*np.cos(.38*y))*np.exp(-((z+5.)/10.)**2)
  tension+=.46*np.sin(.73*x+.35*z+.18*y)*np.exp(-((y-20.)/7.)**2)*np.exp(-((x+15.)/14.)**2)
 grain=.114*np.sin(.62*z+.35*x+.13*y)*np.cos(.23*y+.57*x)
 co+=nr*((tendons*.91+flex*.89+folds*.82+pip+thumb+grain+tension)[:,None]*.001)
 me.vertices.foreach_set('co',co.ravel());me.update()
 print('Sculpt',side,len(me.vertices),flush=True)
 game=dup(last,art,side+'_FlightGlove')
 dec=game.modifiers.new('Retain finger and cuff detail','DECIMATE')
 dec.ratio=min(.99,30000/(len(me.polygons)*2.))
 dec.use_collapse_triangulate=True
 apply(game,dec)
 sm=game.modifiers.new('Relax','SMOOTH');sm.factor=.26;sm.iterations=2;apply(game,sm)
 return game
gloves={s:sculpt(s) for s in 'LR'}
sculpts.hide_viewport=True;sculpts.hide_render=True
# Rig axes are in metres in the rest pose. The arm roots never parent back to
# the controllers. The game solves each elbow against a wrist socket per frame.
ad=bpy.data.armatures.new('ARM_FlightCrew')
rig=bpy.data.objects.new('ARM_FlightCrew',ad);art.objects.link(rig);active(rig)
bpy.ops.object.mode_set(mode='EDIT')
for name,(parent,start,end) in pattern['bones'].items():
 bone=ad.edit_bones.new(name)
 bone.head=blender(start);bone.tail=blender(end)
 if parent:
  bone.parent=ad.edit_bones[parent]
  bone.use_connect=(bone.parent.tail-bone.head).length<1.e-6
bpy.ops.object.mode_set(mode='OBJECT')
ad.display_type='OCTAHEDRAL'
def smooth(x):
 x=np.clip(x,0,1);return x*x*(3.-2.*x)
def glove_weights(side,p,t):
 # Distance to the actual segments, with proximal falloff into the palm.
 names=[];cost=[]
 for fid,arr in pattern['fingers'].items():
  if fid[0]!=side:continue
  for j,(a,b) in enumerate(zip(arr[:-1],arr[1:])):
   a=np.asarray(a);ab=np.asarray(b)-a
   local=np.clip(np.sum((p-a)*ab,axis=1)/np.dot(ab,ab),0,1)
   diff=p-(a+local[:,None]*ab)
   d2=np.sum(diff*diff,axis=1)
   falloff=1.0 if j>0 else .42+.58*smooth(local*1.8)
   r=19. if 'thumb' in fid else 14.
   cost.append(np.exp(-d2/54.)*falloff*smooth((r+6.-np.sqrt(d2))/7.))
   names.append(fid+str(j))
 weights=np.stack(cost,axis=1)
 weight_hand=np.clip(1.-weights.sum(axis=1)*2.,.025,1.)
 weights=np.column_stack((weights,weight_hand,3.*smooth((t-11.)/32.)))
 names.extend([side+'_hand',side+'_lower'])
 idx=np.argsort(weights,axis=1)[:,-4:]
 arr=np.take_along_axis(weights,idx,axis=1)
 arr[arr<.025]=0.
 arr/=arr.sum(axis=1)[:,None]
 return [[(names[k],float(w)) for k,w in zip(a,b) if w>.00001] for a,b in zip(idx,arr)]
def glove_panel(side,local,along):
 # Positive = goatskin. A single folded strip follows the radial edge of
 # the cuff, blends into the thumb and turns around the palm and fingertips.
 x,y,z=local.T
 if side=='L':
  dorsal=31.-y+.11*z
  fingers=(z+49.)*.75-y*.17
  edge=smooth((-z-15.)/19.)
  g=dorsal*(1.-edge)+fingers*edge
  # Palm side of thumb is leather. Leave a continuous knit back.
  thumb=smooth((x-25.)/19.)
  g=(1.-thumb)*g+thumb*(32.-z-y*.14)
  wrist=-y+3.+along*.14
 else:
  # The hide stops just beyond the finger pads. Its outseam rolls round
  # the thumb instead of ending in a straight line across the back.
  g=30.-np.sqrt((x-1.2)**2+(z+2.)**2)
  # Turn the palm leather over each fingertip along the outside seam.
  tip=smooth((-x-16.)/8.)*smooth((z+13.)/12.)
  inset=.7*np.cos(.30*y)+np.clip(2.4-.175*y,-1.,6.)
  g=g*(1.-tip)+(z-5.3-inset+(.12*(x+29.)))*tip
  thumb=smooth((z-10.)/16.)*smooth((y-1.)/17.)
  g=(1.-thumb)*g+thumb*(y-34.-.48*(z-26.))
  wrist=-x+1.-along*.36-.24*y+1.25*np.sin(.11*z+.14*y)
 blend=smooth((z-30.)/37.)
 return np.clip(.37+np.clip(g+(wrist-g)*blend,-17.,17.)*.008,.23,.51)
def item(obj,group,finish,opts):
 me=obj.data
 co=xyz(verts(me))
 side=group[0]
 dt=pattern['joints'][side]
 origin=np.array(dt['origin'])
 wrist=np.array(dt['wrist'])
 elbow=np.array(dt['elbow'])
 axis=elbow-wrist;length=np.linalg.norm(axis);axis=axis/length
 t=np.sum((co-wrist)*axis,axis=1)
 n=len(co)
 code=np.full(n,swatch[finish][1])
 if group.endswith('glove'):
  weights=glove_weights(side,co,t)
  code=glove_panel(side,co-origin,t)
 elif group.endswith('sleeve'):
  if opts.get('tubular'):code[:]=.034 if side=='L' else .038
  upper=smooth((t-length+40.)/90.)
  lower=1.-.37*smooth((80.-t)/56.)
  weights=[[(side+'_lower',float(a*(1-b))),(side+'_hand',float(1.-a)),(side+'_upper',float(a*b))] for a,b in zip(lower,upper)]
 elif group.endswith('upper'):
  along=(co-elbow)@((np.asarray(dt['shoulder'])-elbow)/np.linalg.norm(np.asarray(dt['shoulder'])-elbow))
  upper=.51+.49*smooth((along+15.)/65.)
  weights=[[(side+'_upper',float(a)),(side+'_lower',float(1.-a))] for a in upper]
 else:weights=[[(group if group.endswith('handle') else 'root',1.)]]*n
 return dict(obj=obj,group=group,finish=finish,code=code,weights=weights,opts=opts)
items=[]
for side,o in gloves.items():items.append(item(o,side+'_glove','jersey',{}))
def bvh(obj):
 return BVHTree.FromPolygons([v.co[:] for v in obj.data.vertices],[p.vertices[:] for p in obj.data.polygons])
# The parting line follows the finished mould, including the upper arc.
# Keep the tube's cross section; align its centreline to the casting.
def fit_piping(ob,tree,sides=8,height=.000018):
 points=ob.data.vertices
 for j in range(0,len(points),sides):
  ring=points[j:j+sides]
  center=sum((p.co for p in ring),Vector())/len(ring)
  near,normal,_,_=tree.find_nearest(center)
  delta=near-center+normal*height
  for p in ring:p.co+=delta
 ob.data.update()
seam_trees={}
right_glove=bvh(gloves['R'])
for name,ob in raw.items():
 data=pattern['parts'][name];g=data['group']
 if g.endswith('glove'):continue
 o=dup(ob,art,name+'_finished')
 if data.get('tubular'):
  sm=o.modifiers.new('Relax woven cloth','SMOOTH');sm.iterations=2;sm.factor=.39;apply(o,sm)
 if data.get('smooth') and not data.get('tubular'):
  sub=o.modifiers.new('Rounded shell','SUBSURF');sub.levels=1;apply(o,sub)
 if data.get('tubular') or name[1:]=='Cuff':
  seam_trees[name]=bvh(o)
 if name[1:].startswith(('Welt','FrenchSeam','TabEdge','TabEnd','ArmJoin')):
  host=('Cuff' if name[1:].startswith('Tab') else 'Upper' if 'ArmJoin' in name else 'Forearm')
  fit_piping(o,seam_trees[name[0]+host],6,.000055)
 if name=='RSidestick':casting=bvh(o)
 if name=='RPart':fit_piping(o,casting)
 if name.startswith(('RLeftHat','RLeftBar','RLeftStem','RLeftCollar','RLeftSocket','RRedButton','RTrimHat','RLowerHat','RLowerLug','RUpperHat')):
  overlap=right_glove.overlap(bvh(o))
  if overlap:print('CONTACT',name,len(overlap),flush=True)
  if name.startswith(('RLeftHat','RLeftBar','RLowerHat')):assert not overlap, name
 items.append(item(o,g,data['finish'],data))
# Join by layout. Keep the high-resolution conformal glove and original
# garment sections in separate collections for future pattern changes.
vs=[];fs=[];weights=[];code=[];cols=[];finishes=[];tube={};hand_ranges=[]
for part in items:
 ob=part['obj'];me=ob.data
 start=len(vs);finish=part['finish']
 vs.extend(v.co.copy() for v in me.vertices)
 fs.extend(tuple(start+i for i in f.vertices) for f in me.polygons)
 weights+=part['weights'];code.extend(part['code'])
 cols.extend([rgba(finish)]*len(me.vertices))
 if finish=='jersey':
  hand_ranges.append((start,len(vs),part['group'][0]))
  finishes.extend('hide' if np.mean(part['code'][list(f.vertices)])>.37 else 'jersey' for f in me.polygons)
 else:finishes.extend([finish]*len(me.polygons))
 if part['opts'].get('tubular'):
  seg=part['opts']['segments'];r=np.array(vs[start:]).reshape(-1,seg,3)
  dd=np.r_[0,np.cumsum(np.linalg.norm(np.diff(r.mean(axis=1),axis=0),axis=1))]
  # One full tile around a sleeve. Keep the seam below the arm and
  # apportion each step by its actual arc length on the elliptical last.
  offset=seg*3//4
  rings=np.roll(r,-offset,axis=1)
  arc=np.linalg.norm(np.roll(rings,-1,axis=1)-rings,axis=2).mean(axis=0)
  phase=np.r_[0.,np.cumsum(arc[:-1])]/arc.sum()
  assert np.all(np.diff(phase)>0) and .18<arc.sum()<.4
  for j in range(len(r)):
   for k in range(seg):tube[start+j*seg+k]=(phase[(k-offset)%seg],dd[j]/arc.sum())
 elif finish=='welt':
  # Thread UV runs along the tube centreline, independent of direction.
  knots=np.array(vs[start:]).reshape(-1,6,3).mean(axis=1)
  run=np.r_[0,np.cumsum(np.linalg.norm(np.diff(knots,axis=0),axis=1))]
  for j in range(len(knots)):
   for k in range(6):tube[start+j*6+k]=(k/6.,run[j]*5.)
 bpy.data.objects.remove(ob,do_unlink=True)
body=new('Crew_Gloves_HOTAS',vs,fs,art)
me=body.data
for mat in mats.values():me.materials.append(mat)
# Split hard normals at milled edges and at the circular end caps.
bm=bmesh.new();bm.from_mesh(me)
for e in bm.edges:
 if e.is_manifold and e.calc_face_angle(0.)>.88:e.smooth=False
bm.to_mesh(me);bm.free()
for face,k in zip(me.polygons,finishes):
 face.material_index=list(mats).index(k);face.use_smooth=True
me.update()
ve=me.color_attributes.new(name='Dye',type='FLOAT_COLOR',domain='POINT')
ve.data.foreach_set('color',np.asarray(cols,dtype='f').ravel());me.color_attributes.active_color=ve
for bone in pattern['bones']:body.vertex_groups.new(name=bone)
for i,wts in enumerate(weights):
 assert len(wts)<=4 and abs(sum(w for _,w in wts)-1.)<.0001
 for k,w in wts:
  if w>1e-6:body.vertex_groups[k].add([i],w,'REPLACE')
print('Binding',len(ad.bones),len(weights),'vertices',flush=True)
uv=me.uv_layers.new(name='Weave')
idmap=me.uv_layers.new(name='BakedAO_Surface')
me.uv_layers.active_index=0;me.uv_layers[0].active_render=True
accel=BVHTree.FromPolygons(vs,fs,all_triangles=False)
normals=[v.normal.copy() for v in me.vertices]
# AO on compressed finger webs, cuff folds, grip ridges and bevels.
count=int(os.environ.get('FALCON_AO','20'))
samples=[]
for k in range(count):
 phi=k*2.399963
 c=math.sqrt((k+.5)/count);r=math.sqrt(1.-c*c)
 samples.append((c,r*math.cos(phi),r*math.sin(phi)))
occlusion=[]
for i,(p,n) in enumerate(zip(vs,normals)):
 u=n.orthogonal().normalized();b=n.cross(u)
 origin=p+n*.00021
 occ=0.
 for c,du,dv in samples:
  d=accel.ray_cast(origin,n*c+u*du+b*dv,.046)[3]
  if d is not None:occ+=(1.-d/.046)**1.75
 occlusion.append(max(.18,1.-.83*occ/count))
print('AO baked',len(vs)*count,'rays',min(occlusion),flush=True)
# Orient the most continuous box face of each glove towards the eye. The
# remaining two projections only cover the sidewalls and finger returns.
hand_axes={}
for start,end,side in hand_ranges:
 eye=(-blender(pattern['joints'][side]['origin'])).normalized()
 across=Vector((0.,0.,1.)).cross(eye).normalized()
 plane=(across,eye.cross(across),eye)
 for i in range(start,end):hand_axes[i]=plane
uv0=[];uv1=[]
for face in me.polygons:
 basis=hand_axes.get(face.vertices[0])
 n=face.normal
 if basis:n=tuple(n.dot(ax) for ax in basis)
 major=max(range(3),key=lambda a:abs(n[a]))
 flip=1. if n[major]>=0 else -1.
 tubular=face.vertices[0] in tube and len(face.vertices)==4
 seam=tubular and max(tube[j][0] for j in face.vertices)-min(tube[j][0] for j in face.vertices)>.5
 for i in face.vertices:
  p=vs[i]
  if tubular:
   a,b=tube[i];uv0.extend([1. if seam and a==0 else a,b])
  elif basis:
   uv0.extend([flip*p.dot(basis[(major+1)%3])*5.,p.dot(basis[(major+2)%3])*5.])
  else:uv0.extend([flip*p[(major+1)%3]*5.,p[(major+2)%3]*5.])
  uv1.extend([occlusion[i],code[i]])
me.uv_layers[0].data.foreach_set('uv',uv0)
me.uv_layers[1].data.foreach_set('uv',uv1)
bm=bmesh.new();bm.from_mesh(me)
bmesh.ops.triangulate(bm,faces=[f for f in bm.faces if len(f.verts)>4])
bm.to_mesh(me);bm.free();me.update()
me.calc_tangents(uvmap='Weave')
me.calc_loop_triangles()
print('TRIANGLES',len(me.loop_triangles),flush=True)
body.parent=rig
mod=body.modifiers.new('Crew skin','ARMATURE');mod.object=rig
rig['units']='metres'
rig['motion']='Godot solves upper/lower arm IK from each controller pivot and the unscaled rest pose.'
body['material_contract']='UV0=surface, UV1=(hemisphere AO, finish), COLOR_0=raw finish tint'
cam=bpy.data.cameras.new('Reference eye');cam.sensor_fit='VERTICAL';cam.sensor_height=24.;cam.lens=12./math.tan(math.radians(37.))
cam.clip_start=.025
eye=bpy.data.objects.new('Eye',cam);refs.objects.link(eye);eye.rotation_euler=(math.radians(70.),0.,0.);scene.camera=eye
for script in [here/'forge.py',here/'tailor.py',work/'station.pipe',work/'pattern.json']:
 bpy.data.texts.load(str(script))
for area in bpy.context.screen.areas:
 if area.type=='VIEW_3D':
  area.spaces.active.region_3d.view_perspective='CAMERA';area.spaces.active.overlay.show_overlays=False
  area.spaces.active.shading.color_type='MATERIAL'
active(body);rig.select_set(True)
bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=str(work/'pilot.blend'),compress=True)
# Export one skinned material batch. All physical material maps are bound by the game.
me.materials.clear()
bpy.ops.export_scene.gltf(filepath=str(work/'pilot.glb'),use_selection=True,export_format='GLB',export_yup=True,
 export_normals=True,export_texcoords=True,export_tangents=True,export_materials='NONE',
 export_vertex_color='ACTIVE',export_all_vertex_colors=True,export_active_vertex_color_when_no_material=True,
 export_skins=True,export_animations=False,export_cameras=False,export_lights=False)
print('PILOT READY',work/'pilot.glb')
