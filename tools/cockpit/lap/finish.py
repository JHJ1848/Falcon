"""Finish Bob garment in Blender, then verify against the actual flight GLBs."""
import bpy,bmesh,sys,os,math,json,struct
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree
here=Path(__file__).resolve().parent
root=here.parents[2]
work=Path(os.getenv('FALCON_STUDIO',root/'work/cabin_lab'))/'lap'
game=root/'game/career/cockpit'
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version=0
scene=bpy.context.scene
scene.unit_settings.system='METRIC';scene.unit_settings.length_unit='MILLIMETERS'
parts=json.loads((work/'parts.json').read_text())
# Same garment dye as the arms, varied only by the cloth cut and binding.
palette={'cloth':('292d32',.03),'pocket':('25292f',.03),'hem':('181b1e',.05),
 'welt':('484c50',.07),'webbing':('22262a',.11),'tab':('1e2226',.09),
 'metal':('494b47',.78),'alloy':('76766a',.84)}
def rgba(mat):return [int(palette[mat][0][i:i+2],16)/255 for i in (0,2,4)]+[1.]
def glb(name,mesh):
 raw=(game/(name+'.glb')).read_bytes()
 size=struct.unpack_from('<I',raw,12)[0];data=json.loads(raw[20:20+size])
 item=next(m for m in data['meshes'] if m['name']==mesh)['primitives'][0]
 def read(i,dimension):
  a=data['accessors'][i];b=data['bufferViews'][a['bufferView']]
  pos=28+size+b.get('byteOffset',0)+a.get('byteOffset',0)
  code={5123:'H',5125:'I',5126:'f'}[a['componentType']]
  fmt='<'+str(dimension)+code;stride=b.get('byteStride',struct.calcsize(fmt))
  for j in range(a['count']):yield struct.unpack_from(fmt,raw,pos+j*stride)
 verts=[(x,-z,y) for x,y,z in read(item['attributes']['POSITION'],3)]
 indices=[j[0] for j in read(item['indices'],1)]
 return BVHTree.FromPolygons(verts,[indices[i:i+3] for i in range(0,len(indices),3)],all_triangles=True)
verts=[];faces=[];group={};tube={};matids=[];tints=[];owners=[]
for line in (work/'lap.obj').read_text().splitlines():
 token=line.split()
 if not token:continue
 if token[0]=='o':
  part=token[1];kind,segments=parts[part];group[part]=[];start=len(verts)
 elif token[0]=='v':
  p=Vector(tuple(float(x)*.001 for x in token[1:4]))
  j=len(verts);group[part].append(j)
  if segments:
   k=j-start
   # Continuous weave on the bent trouser tube. Put the cut line behind
   # the knee, invisible in both the forward and the downward view.
   waist=segments==44
   a=(k%segments)/segments
   tube[j]=(a if waist else (a+.5)%1.,k//segments*((.517/63) if waist else (.85/100))/.242,3. if waist else 2.)
  verts.append(p);matids.append(palette[kind][1]);tints.extend(rgba(kind))
 elif token[0]=='f':
  faces.append(tuple(int(j.split('/')[0])-1 for j in token[1:]));owners.append(part)
assert len(group)==len(parts)
me=bpy.data.meshes.new('Pilot · fitted flight suit')
me.from_pydata(verts,[],faces)
me.update()
lap=bpy.data.objects.new('PilotLap',me)
scene.collection.objects.link(lap)
# Keep the physical parts selectable by role in the master without
# duplicating geometry or emitting a draw call for every trim piece.
def assembly(tag):
 if tag in ('Trouser','FelledSeam','SeamWelt'):return 'Trouser'
 if tag.startswith('Knee'):return 'Knee'
 if tag in ('Waist','PanelDart'):return 'Torso'
 if tag in ('HarnessWeb','HarnessFold','HarnessKeeper','HarnessEdge','SideRail','Adjuster'):return 'ShoulderHarness'
 if tag in ('ZipTapeFront','MainTopstitch','Closure'):return 'Placket'
 if tag in ('WaistBand','BoundEdge','WaistAdjuster','BeltLoop','BuckleBar','Clasp','ClaspBody','ClaspPin','ReleaseTongue'):return 'LapBelt'
 if tag in ('Webbing','WebbingEdge','Buckle','Tab','Keeper'):return 'ThighStrap'
 if tag in ('Ankle','CalfPocket','CalfZip'):return 'LowerLeg'
 return 'ThighPocket'
zones={}
for name,indices in group.items():
 side,tag,_=name.split('_')
 role=assembly(tag)
 key=role if role in ('Torso','Placket','LapBelt') else side+'_'+role
 zones.setdefault(key,[]).extend(indices)
for name,indices in sorted(zones.items()):lap.vertex_groups.new(name=name).add(indices,1.,'REPLACE')
# Finish as a single draw, while retaining original part groups in the blend.
bm=bmesh.new();bm.from_mesh(me)
bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
for f in bm.faces:f.smooth=True
for edge in bm.edges:
 if edge.is_manifold:edge.smooth=edge.calc_face_angle(0.)<1.12
bm.to_mesh(me);bm.free();me.update()
assert len(verts)==len(me.vertices)
# Press the thread centreline into the actual triangulated fabric.
# A curve sampled from the ideal pattern can otherwise bridge a crease.
host={'FelledSeam':'Trouser','SeamWelt':'Trouser','KneeJoin':'KneePanel',
 'KneeStitch':'KneePanel','KneeDart':'KneePanel','PocketBinding':'Pocket',
 'PocketStitch':'Pocket','WebbingEdge':'Webbing','PullSeam':'Pull',
 'CalfZip':'CalfPocket','HarnessEdge':'HarnessWeb','PanelDart':'Waist',
 'MainTopstitch':'ZipTapeFront','BoundEdge':'WaistBand','ZipTeeth':'ZipTape'}
buckets={}
for face,part in zip(me.polygons,owners):
 tag=part.split('_')[1]
 if tag in host.values():buckets.setdefault(tag,[]).append(face.vertices[:])
trees={k:BVHTree.FromPolygons(verts,f) for k,f in buckets.items()}
attached=0;shift=0.
for name,indices in group.items():
 tag=name.split('_')[1]
 if tag not in host:continue
 donor=trees[host[tag]]
 count=4 if tag=='ZipTeeth' else 6
 assert len(indices)%count==0,name
 for i in range(0,len(indices),count):
  ring=indices[i:i+count]
  center=sum((verts[j] for j in ring),Vector())/count
  on,normal,_,distance=donor.find_nearest(center)
  radius=(verts[ring[0]]-center).length
  delta=on+normal*(radius*.12)-center
  shift=max(shift,delta.length)
  for j in ring:
   verts[j]+=delta
   me.vertices[j].co=verts[j]
  attached+=1
# Use measured length for thread spacing even on curved knee seams.
for name,indices in group.items():
 if parts[name][0]!='welt':continue
 assert len(indices)%6==0,name
 prior=None;length=0.
 for i in range(0,len(indices),6):
  ring=indices[i:i+6]
  point=sum((verts[j] for j in ring),Vector())/6
  if prior is not None:length+=(point-prior).length
  for k,j in enumerate(ring):tube[j]=(k/6.,length*5.,1.)
  prior=point
me.update()
print('Fitted seam stations',attached,'largest correction mm',shift*1e3,flush=True)
ca=me.color_attributes.new(name='Dye',type='FLOAT_COLOR',domain='POINT')
ca.data.foreach_set('color',tints);me.color_attributes.active_color=ca
# Compare with both fitted assets, never an earlier calibration sketch.
accel=BVHTree.FromPolygons(verts,[p.vertices[:] for p in me.polygons])
report=dict(assemblies=len(zones),fitted_seams=attached,max_fit_mm=shift*1000)
for file,label in [('housing','ShellBody'),('pilot','Mesh_Crew_Gloves_HOTAS')]:
 target=glb(file,label)
 hits=accel.overlap(target)
 dist=min(target.find_nearest(p)[3] for p in verts[::4])
 print('CLEARANCE',file,len(hits),'intersections, sampled nearest mm',round(1000*dist,3),flush=True)
 report[file]=[len(hits),dist]
 if hits:
  print('Sample contacts',[[round(x*1000,2) for x in me.polygons[i].center] for i,j in hits[:6]],flush=True)
depth=min(-p.z*477.736/p.y for p in verts if p.y>.001)
report['upper_extent_px']=depth
print('Most elevated trouser vertex',depth,'LCD lower edge 401',flush=True)
assert depth>409.
def visible_at(pitch):
 angle=math.radians(pitch)
 count=0
 for p in verts:
  d=p.y*math.cos(angle)-p.z*math.sin(angle)
  y=p.y*math.sin(angle)+p.z*math.cos(angle)
  if d>0 and abs(y/d)<.75355 and abs(p.x/d)<1.339:count+=1
 return count
report['in_frustum']={a:visible_at(a) for a in [0,23,28,30.5,35,45,55,78]}
print('Field of view samples',report['in_frustum'],flush=True)
samples=[]
for k in range(9):
 phi=k*2.399963
 c=math.sqrt((k+.5)/9);r=math.sqrt(1.-c*c)
 samples.append((c,r*math.cos(phi),r*math.sin(phi)))
occlusion=[]
for v in me.vertices:
 p=v.co;n=v.normal
 u=n.orthogonal().normalized();b=n.cross(u)
 origin=p+n*.00017;occ=0.
 for c,du,dv in samples:
  d=accel.ray_cast(origin,n*c+u*du+b*dv,.043)[3]
  if d is not None:occ+=(1.-d/.043)**1.6
 occlusion.append(max(.18,1.-.82*occ/len(samples)))
uv=me.uv_layers.new(name='Weave')
idmap=me.uv_layers.new(name='BakedAO_Surface')
me.uv_layers.active_index=0;me.uv_layers[0].active_render=True
weave=[];surface=[]
for face in me.polygons:
 n=face.normal;major=max(range(3),key=lambda a:abs(n[a]))
 flip=1. if n[major]>=0 else -1.
 tubular=face.vertices[0] in tube and len(face.vertices)==4
 seam=tubular and max(tube[j][0] for j in face.vertices)-min(tube[j][0] for j in face.vertices)>.5
 for i in face.vertices:
  p=verts[i]
  if tubular:
   a,b,repeat=tube[i];weave.extend([(1. if seam and a==0 else a)*repeat,b])
  else:weave.extend([flip*p[(major+1)%3]*5.,p[(major+2)%3]*5.])
  surface.extend([occlusion[i],matids[i]])
me.uv_layers[0].data.foreach_set('uv',weave)
me.uv_layers[1].data.foreach_set('uv',surface)
bm=bmesh.new();bm.from_mesh(me)
bmesh.ops.triangulate(bm,faces=[f for f in bm.faces if len(f.verts)>4])
bm.to_mesh(me);bm.free();me.update()
me.calc_tangents(uvmap='Weave');me.calc_loop_triangles()
report.update(triangles=len(me.loop_triangles),points=len(verts),ao_min=min(occlusion),bob_parts=len(group))
(work/'clearance.json').write_text(json.dumps(report,indent=2))
print('GEOMETRY',len(verts),len(me.loop_triangles),flush=True)
assert not report['housing'][0] and not report['pilot'][0],'clearance failed'
mat=bpy.data.materials.new('Flight suit · dye')
mat.use_nodes=True
bs=mat.node_tree.nodes.get('Principled BSDF')
attr=mat.node_tree.nodes.new('ShaderNodeVertexColor')
attr.layer_name='Dye';attr.location=(-540,230)
curve=mat.node_tree.nodes.new('ShaderNodeGamma');curve.inputs['Gamma'].default_value=2.18
curve.location=(-295,230)
mat.node_tree.links.new(attr.outputs['Color'],curve.inputs['Color'])
mat.node_tree.links.new(curve.outputs['Color'],bs.inputs['Base Color'])
bs.inputs['Roughness'].default_value=.82
me.materials.append(mat)
lap['Flight finish']='UV0 weave, UV1.x AO, UV1.y surface code in Blender, raw COLOR_0 sRGB'
lap['Reference']='Lockheed Martin Fig.16; Valley Apparel CWU-27/P; kneeboard strap photo. See SOURCES.md.'
for script in [here/'build.py',here/'finish.py',here/'SOURCES.md',work/'lap.pipe',work/'parts.json',work/'clearance.json']:
 if script.is_file():
  text=bpy.data.texts.load(str(script));text.filepath=''
cam=bpy.data.cameras.new('Crew eye')
cam.sensor_fit='VERTICAL';cam.sensor_height=24.;cam.lens=12./math.tan(math.radians(37.));cam.clip_start=.025
eye=bpy.data.objects.new('Eye',cam);scene.collection.objects.link(eye)
eye.rotation_euler=(math.radians(45.),0.,0.);scene.camera=eye
for area in bpy.context.screen.areas:
 if area.type=='VIEW_3D':
  space=area.spaces.active;space.region_3d.view_perspective='CAMERA'
  space.shading.color_type='VERTEX';space.overlay.show_overlays=False
bpy.context.view_layer.objects.active=lap;lap.select_set(True)
bpy.ops.wm.save_as_mainfile(filepath=str(work/'lap.blend'),compress=True)
bpy.ops.export_scene.gltf(filepath=str(work/'lap.glb'),export_format='GLB',use_selection=True,
 export_yup=True,export_normals=True,export_tangents=True,export_texcoords=True,
 export_materials='NONE',export_vertex_color='ACTIVE',export_all_vertex_colors=True,
 export_active_vertex_color_when_no_material=True,export_animations=False)
print('LAP READY',flush=True)
