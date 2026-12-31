"""Blender background finishing step. No rendering; use job.call via build.py."""
import bpy,bmesh,sys,json,time,math,struct
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from collections import defaultdict
import os
source=Path(__file__).resolve().parent
here=Path(os.environ.get('FALCON_STUDIO',source.parents[2]/'work/cabin_lab'))/'shell'
root=source.parents[2]
palette=json.loads((here/'palette.json').read_text())
scene=bpy.context.scene
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
scene.unit_settings.system='METRIC'
scene.unit_settings.length_unit='MILLIMETERS'
bpy.context.preferences.filepaths.save_version=0
raw=bpy.data.collections.new('01 · Bob solids | original millimetre sketches')
out=bpy.data.collections.new('02 · Flight geometry | UV, AO, RGBA')
scene.collection.children.link(raw)
scene.collection.children.link(out)
mat=bpy.data.materials.new('Anodized / tint and finish')
mat.use_nodes=True
nodes=mat.node_tree.nodes
bs=nodes.get('Principled BSDF')
attr=nodes.new('ShaderNodeVertexColor')
attr.layer_name='Finish'
attr.location=(-460,220)
mat.node_tree.links.new(attr.outputs['Color'],bs.inputs['Base Color'])
bs.inputs['Roughness'].default_value=.65
def import_bob(name):
 # Bob OBJ is native Z up. Keep names, discrete solids, ngons and units,
 # without an intermediate axis swap. Each component is a named vertex group.
 lines=(here/(name+'.obj')).read_text().splitlines()
 v=[];f=[];parts=[];colors=[]
 for line in lines:
  tok=line.split()
  if not tok:continue
  if tok[0]=='o':
   label=tok[1];parts.append((label,len(v)))
   color=palette[label.split('_')[-1]]
  elif tok[0]=='v':
   v.append(tuple(float(s)*.001 for s in tok[1:4]));colors.append(color)
  elif tok[0]=='f':
   f.append(tuple(int(s.split('/')[0])-1 for s in tok[1:]))
 me=bpy.data.meshes.new(name+' | Bob OBJ')
 me.from_pydata(v,[],f)
 me.update()
 obj=bpy.data.objects.new(name,me)
 raw.objects.link(obj)
 obj['native_part_count']=len(parts)
 obj['source_pipe']=name+'.pipe'
 obj['source_obj']=name+'.obj'
 obj.data.materials.append(mat)
 for i,(label,start) in enumerate(parts):
  end=parts[i+1][1] if i+1<len(parts) else len(v)
  obj.vertex_groups.new(name=label).add(list(range(start,end)),1.,'REPLACE')
 ca=me.color_attributes.new(name='Finish',type='FLOAT_COLOR',domain='POINT')
 ca.data.foreach_set('color',[c for rgba in colors for c in rgba])
 me.color_attributes.active_color=ca
 return obj
src=[import_bob(name) for name in ['Coaming','Footwell','Port','Starboard','Canopy','SillL','SillR','Optical']]
def combine(items,name):
 bpy.ops.object.select_all(action='DESELECT')
 copies=[]
 for obj in items:
  clone=obj.copy();clone.data=obj.data.copy()
  out.objects.link(clone)
  clone.select_set(True);copies.append(clone)
 bpy.context.view_layer.objects.active=copies[0]
 if len(copies)>1:bpy.ops.object.join()
 ob=copies[0];ob.name=name
 me=ob.data;me.name=name
 bm=bmesh.new();bm.from_mesh(me)
 bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
 for e in bm.edges:
  e.smooth=e.is_manifold and e.calc_face_angle(0)<math.radians(42)
 for f in bm.faces:f.smooth=True
 bmesh.ops.triangulate(bm,faces=list(bm.faces),quad_method='BEAUTY',ngon_method='BEAUTY')
 bmesh.ops.dissolve_degenerate(bm,dist=.00000008,edges=list(bm.edges))
 bm.to_mesh(me);bm.free()
 me.update()
 me.color_attributes.active_color=me.color_attributes['Finish']
 return ob
body=combine(src[:-1],'ShellBody')
mount=combine(src[-1:],'OpticalMount')
raw.hide_viewport=True;raw.hide_render=True
# AO runs in native 3D space. An exposed vertex is 1, fully enclosed 0.35.
def tree_of(objects):
 v=[];f=[]
 for ob in objects:
  start=len(v);v.extend([p.co.copy() for p in ob.data.vertices])
  f.extend(tuple(i+start for i in p.vertices) for p in ob.data.polygons)
 return BVHTree.FromPolygons(v,f,all_triangles=True,epsilon=0)
tree=tree_of([body])
both=tree_of([body,mount])
def qc():
 bad=[]
 for y in range(193,402,2):
  for x in range(-260,261,2):
   p=Vector((x/477.736,1.,-y/477.736))*0.4667113231
   hit=both.ray_cast(Vector((0.,0.,0.)),p.normalized(),p.length-.00002)
   if hit[0] is not None:bad.append((x,y,tuple(round(a*1000,1) for a in hit[0])))
 print('LCD occluded rays',len(bad),'of',261*105, bad[::max(1,len(bad)//6)][:8],flush=True)
 for x,y in [(0,0),(0,118),(340,70),(-320,75)]:
  assert tree.ray_cast(Vector(),Vector((x/477.736,1.,-y/477.736)).normalized(),1.6)[0] is None
 for pitch in (22,26,30,35,45,53,60,70,78,85):
  gaps=[]
  for yaw in (range(-105,106) if pitch<45 else range(-180,181)):
   a=math.radians(yaw);el=math.radians(pitch)
   d=Vector((math.sin(a),math.cos(a),-math.tan(el))).normalized()
   if not tree.ray_cast(Vector(),d,1.75)[0]:gaps.append(yaw)
  assert not gaps, (pitch,gaps)
  print('drop',pitch,'gap yaw ranges',[(i,next((j-1 for j in range(i,106) if j not in gaps),105)) for i in gaps if i-1 not in gaps])
 return not bad
clear=qc()
assert clear, 'blocked PCD'
def finish(ob,accel):
 me=ob.data
 uv=me.uv_layers.new(name='Grain_100mm')
 ao=me.uv_layers.new(name='Occlusion')
 # Cache AO per vertex and smoothing island, retaining the hard edges.
 cache={}
 axes=[Vector((1.,0.,0.)),Vector((0.,1.,0.)),Vector((0.,0.,1.))]
 uv0=[];uv1=[]
 hemi=[(math.cos(i*math.pi/3.),math.sin(i*math.pi/3.)) for i in range(6)]
 normals=[n.vector.copy() for n in me.corner_normals]
 vertices=[v.co.copy() for v in me.vertices]
 for face in me.polygons:
  n=face.normal
  major=max(range(3),key=lambda a:abs(n[a]))
  side=1. if n[major]>=0 else -1.
  for idx,vi in zip(face.loop_indices,face.vertices):
   p=vertices[vi]
   uv0.extend([side*p[(major+1)%3]*10.,p[(major+2)%3]*10.])
   normal=normals[idx];key=(vi,round(normal.x,2),round(normal.y,2),round(normal.z,2))
   if key not in cache:
    a=normal.orthogonal().normalized();b=normal.cross(a)
    start=p+normal*.00013
    occ=0.
    for du,dv in hemi:
     d=normal*.64+(a*du+b*dv)*.7684
     dist=accel.ray_cast(start,d,.038)[3]
     if dist is not None:occ+=(1.-dist/.038)**1.45
    cache[key]=1.-.65*occ/len(hemi)
   uv1.extend([cache[key],.5])
 me.uv_layers[0].data.foreach_set('uv',uv0)
 me.uv_layers[1].data.foreach_set('uv',uv1)
 me.uv_layers.active_index=0
 me.uv_layers[0].active_render=True
 me.color_attributes.active_color=me.color_attributes['Finish']
 me.calc_tangents(uvmap='Grain_100mm')
 print(ob.name,len(me.vertices),'vertices',len(me.polygons),'triangles',len(cache),'AO samples',min(cache.values()),flush=True)
 ob['UV0']='box projection, 100 mm / repeat'
 ob['UV1']='x = baked hemispherical occlusion, linear'
 ob['finish']='COLOR_0.rgb = raw numeric palette, alpha = finish ID'
finish(body,tree);finish(mount,both)
bpy.ops.object.select_all(action='DESELECT')
for ob in (body,mount):ob.select_set(True)
bpy.context.view_layer.objects.active=body
# A workbench camera aligned with the game eye is saved only in the .blend.
cam=bpy.data.cameras.new('Pilot eye / 74 vertical')
cam.sensor_fit='VERTICAL';cam.sensor_height=24.;cam.lens=12./math.tan(math.radians(37));cam.clip_start=.025
eye=bpy.data.objects.new('Pilot eye',cam);scene.collection.objects.link(eye)
eye.rotation_euler=(math.pi*.5,0,0)
scene.camera=eye;scene.render.resolution_x=1920;scene.render.resolution_y=1080
for a in bpy.context.screen.areas:
 if a.type=='VIEW_3D':
  a.spaces.active.region_3d.view_perspective='CAMERA'
  a.spaces.active.shading.color_type='VERTEX'
  a.spaces.active.overlay.show_overlays=False
for name in ['REFERENCES.md','build.py','finish.py']:
 if (source/name).exists():bpy.data.texts.load(str(source/name))
for p in here.glob('*.pipe'):
 if p.stem in [s.name for s in src]:bpy.data.texts.load(str(p))
bpy.ops.wm.save_as_mainfile(filepath=str(here/'housing.blend'),compress=True)
ops=bpy.ops.export_scene.gltf.get_rna_type().properties
args=dict(filepath=str(here/'housing.glb'),export_format='GLB',use_selection=True,export_yup=True,
 export_normals=True,export_tangents=True,export_texcoords=True,export_materials='NONE',
 export_animations=False,export_cameras=False,export_lights=False,export_vertex_color='ACTIVE',
 export_all_vertex_colors=True,export_active_vertex_color_when_no_material=True)
bpy.ops.export_scene.gltf(**{k:v for k,v in args.items() if k in ops})
print('QC CLEAR',clear)
