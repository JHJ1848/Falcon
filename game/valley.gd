extends Node3D
const Course=preload("res://course.gd")
var frame_id=0
var batches={}
# Reuse the centre strip of the rendered canyon. Rows run back-to-front in -Z.
const STRIP=167
var structures=[]
var ground=PackedVector3Array()
func ground_y(at:Vector3)->float:
	if at.z>=-366.:return .365
	if ground.is_empty():return -1.
	var lo=0
	var hi=ground.size()/STRIP-1
	while hi-lo>1:
		var mid=(lo+hi)>>1
		if ground[mid*STRIP+STRIP/2].z>at.z:lo=mid
		else:hi=mid
	var row=lo*STRIP
	var t=clampf(inverse_lerp(ground[row+STRIP/2].z,ground[row+STRIP+STRIP/2].z,at.z),0.,1.)
	return lerpf(row_height(row,at.x),row_height(row+STRIP,at.x),t)

func row_height(row:int,x:float)->float:
	var a=row
	var b=row+STRIP-1
	while b-a>1:
		var mid=(a+b)>>1
		if ground[mid].x<x:a=mid
		else:b=mid
	var left=ground[a]
	var right=ground[b]
	return lerpf(left.y,right.y,clampf((x-left.x)/maxf(.01,right.x-left.x),0.,1.))
var mats={}
var steel:StandardMaterial3D
var dark:StandardMaterial3D
var bright:StandardMaterial3D
var red:StandardMaterial3D
var amber:StandardMaterial3D
var stripe:StandardMaterial3D
var concrete:StandardMaterial3D
var bulk:StandardMaterial3D
var lamp:StandardMaterial3D
var lamp2:StandardMaterial3D
func surface(color:Color,metal:float,rough:float,glow:float=0)->StandardMaterial3D:
	var m=StandardMaterial3D.new()
	m.albedo_color=color
	m.metallic=metal;m.roughness=rough
	if glow>0:
		m.emission_enabled=true;m.emission=color;m.emission_energy_multiplier=glow
	return m
func box(pos:Vector3,size:Vector3,m:Material,basis:Basis=Basis.IDENTITY):
	if size.x*size.y*size.z>=1. or (size.y>9. and size.z>.6):
		structures.append([Transform3D(basis,pos),size])
	if not batches.has(m):batches[m]=[]
	batches[m].append(Transform3D(basis*Basis.from_scale(size),pos))
func bar(a:Vector3,b:Vector3,t:float,m:Material):
	var u=b-a
	var up=Vector3.UP if absf(u.normalized().y)<.999 else Vector3.FORWARD
	box((a+b)*.5,Vector3(t,t,u.length()),m,Basis.looking_at(u,up))
func flush():
	for material in batches:
		var transforms=batches[material]
		var inst=MultiMeshInstance3D.new()
		inst.multimesh=MultiMesh.new()
		var mm=inst.multimesh
		mm.mesh=BoxMesh.new()
		mm.mesh.material=material
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.instance_count=transforms.size()
		for i in range(transforms.size()):mm.set_instance_transform(i,transforms[i])
		add_child(inst)
	batches.clear()
func terrain():
	var f=FileAccess.open("res://canyon.bin",FileAccess.READ)
	var rows=f.get_32();var cols=f.get_32()
	var count=rows*cols
	var verts=f.get_buffer(count*12).to_vector3_array()
	# Continue the old taxi tunnel floor right up to the new graded apron.
	for i in cols*min(60,rows):
		var v:Vector3=verts[i]
		if v.z<=54.:continue
		var clear:=lerpf(25.,204.,smoothstep(62.,415.,v.z))
		verts[i].y=lerpf(v.y,.365,smoothstep(54.,100.,v.z)*(1.-smoothstep(clear,clear+106.,absf(v.x))))
	for j in rows:
		var start=j*cols+(cols-STRIP)/2
		ground.append_array(verts.slice(start,start+STRIP))
	var normals=f.get_buffer(count*12).to_vector3_array()
	var info=f.get_buffer(count*16).to_float32_array()
	var tint=PackedColorArray();tint.resize(count)
	for i in range(count):tint[i]=Color(info[4*i],info[4*i+1],info[4*i+2],1)
	var shader=ShaderMaterial.new()
	shader.shader=preload("res://rock.gdshader")
	shader.set_shader_parameter("stone",preload("res://surface/rock_face_03_diff_2k.jpg"))
	shader.set_shader_parameter("sand",preload("res://surface/sand_01_diff_2k.jpg"))
	shader.set_shader_parameter("detail",preload("res://surface/rock_face_03_nor_gl_2k.jpg"))
	preload("res://airfields/classic_apron.gd").extend(self,shader,verts,cols)
	# Split into tiles for frustum culling.
	for first in range(0,rows-1,96):
		var last=mini(rows-1,first+96);var arr=[]
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX]=verts.slice(first*cols,(last+1)*cols)
		arr[Mesh.ARRAY_NORMAL]=normals.slice(first*cols,(last+1)*cols)
		arr[Mesh.ARRAY_COLOR]=tint.slice(first*cols,(last+1)*cols)
		var idx=PackedInt32Array()
		idx.resize((last-first)*(cols-1)*6)
		var k=0
		for j in range(last-first):
			for x in range(cols-1):
				var a=j*cols+x
				idx[k]=a;idx[k+1]=a+cols;idx[k+2]=a+1
				idx[k+3]=a+1;idx[k+4]=a+cols;idx[k+5]=a+cols+1
				k+=6
		arr[Mesh.ARRAY_INDEX]=idx
		var tile=MeshInstance3D.new();tile.mesh=ArrayMesh.new()
		tile.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr);tile.material_override=shader
		tile.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		add_child(tile)
func tunnel():
	box(Vector3(0,-.3,-152),Vector3(68,1.33,438),concrete)
	box(Vector3(0,32.7,-141),Vector3(63,2.4,409),dark)
	for s in [-1,1]:
		box(Vector3(s*28,14,-141),Vector3(3.48,40,409),steel)
		for x in [1.31,12.85,13.58,18.11]:
			box(Vector3(s*x,.386,-151),Vector3(.112,.02,438),stripe if x<16 else bright)
		for i in range(-9,73):
			var z=-4.7*i
			box(Vector3(6.15*s,.382,z),Vector3(1.13,.03,1.83),bright)
			box(Vector3(16.2*s,.478,z),Vector3(.366,.117,1.24),lamp)
			if i%3==0:
				box(Vector3(0,29,z),Vector3(52,1.68,1.86),steel)
				box(Vector3(0,28.087,z),Vector3(27,.19,.416),lamp)
				box(Vector3(24.88*s,12,z),Vector3(2.163,36,2.94),dark)
				box(Vector3(23.66*s,14,z),Vector3(.245,19,.431),lamp2)
				bar(Vector3(24*s,19,z),Vector3(15*s,29,z),1.96,steel)
				bar(Vector3(24*s,4,z),Vector3(16*s,-1,z),1.87,steel)
				box(Vector3(s*21,2,z),Vector3(5.83,2.13,3.96),bulk)
			else:
				box(Vector3(s*25,5,z),Vector3(2.78,.81,4.359),bulk)
				box(Vector3(s*23.569,5,z),Vector3(.15,.187,3.932),amber)
		for i in range(3):
			box(Vector3(s*(22.253-.423*i),23+i*.7,-141),Vector3(.41,.39,409),bright)
	for i in range(6):
		var z=-337-i*3.0
		box(Vector3(0,25.3,z),Vector3(55,1.7,1.03),steel)
		for s in [-1,1]:
			box(Vector3(s*21.462,9,z),Vector3(1.48,32.98,1.03),steel)
			box(Vector3(s*20.682,9,z),Vector3(.171,24,.48),lamp2)
	flush()
func portal(d:float,narrow:bool,variant:int):
	var c=Course.center(d)
	var frame=Basis.looking_at(Course.direction(d),Vector3.UP)
	var w=Course.half_gate(frame_id,narrow)
	var h=10.42 if narrow else 12.78
	for s in [-1,1]:
		var x=s*(w+5.84)
		box(c+frame*Vector3(x,-10,0),Vector3(11.68,2*h+22,8.6),concrete,frame)
		box(c+frame*Vector3(x,h-1,0),Vector3(12.18,5.71,10.12),steel,frame)
		box(c+frame*Vector3(s*(w+.35),0,4.516),Vector3(.281,2*h,1.135),amber if narrow else lamp2,frame)
		for k in range(-5,6):
			var p=c+frame*Vector3(s*(w+1.9),k*2,4.41)
			box(p,Vector3(2.14,1.316,.41),stripe if k%2 else dark,frame*Basis(Vector3.BACK,.41*s))
		for xoff in [3.19,6.41,9.75]:
			box(c+frame*Vector3(s*(w+xoff),-3,4.716),Vector3(.41,28,1.13),steel,frame)
		for k in range(2):
			var p=c+frame*Vector3(x+s*(k*4.61-2.31),h+4.5,0)
			box(p,Vector3(.175,6,.175),steel,frame)
			box(p+Vector3.UP*3,Vector3(.541,.73,.541),red,frame)
		for j in range(4):
			for k in range(5):
				box(c+frame*Vector3(s*(w+4.78+j*1.52),h-1.81+k*.37,5.168),Vector3(1.393,.132,.114),dark,frame)
		for k in range(8):
			var y=h-3.08-k*3.77
			box(c+frame*Vector3(s*(w+7.11),y,4.57),Vector3(8.31,.185,.574),bright,frame)
			for j in range(2):
				var x1=s*(w+3.2+j*3.3)
				bar(c+frame*Vector3(x1,y,4.65),c+frame*Vector3(x1+3.17*s,y-3.71,4.65),.243,steel)
		for k in range(6):
			var u=s*(w+13+k*8)
			bar(c+frame*Vector3(u,h+3,0),c+frame*Vector3(u+s*8,h-1,0),.39,dark)
			bar(c+frame*Vector3(u,h-1,0),c+frame*Vector3(u+s*8,h+3,0),.39,dark)
	for j in range(-15,16):
		box(c+frame*Vector3(j*3.12,h+4.41,3.36),Vector3(.1,1.71,.1),dark,frame)
		if j%5==0:box(c+frame*Vector3(j*3.12,h+5.31,3.36),Vector3(.24,.19,.22),red,frame)
	for y in [4.415,5.139]:
		box(c+frame*Vector3(0,h+y,3.374),Vector3(96,.058,.072),steel,frame)
	box(c+frame*Vector3(0,h+1.24,0),Vector3(154,2.43,6.53),steel,frame)
	box(c+frame*Vector3(0,h+3.414,0),Vector3(154,.92,7.161),dark,frame)
	box(c+frame*Vector3(0,h+.397,3.519),Vector3(2*w,.212,.195),amber if narrow else lamp,frame)
	box(c+frame*Vector3(0,h+2.428,3.45),Vector3(2*w,1.6,.526),dark,frame)
	for i in range(variant+1):
		box(c+frame*Vector3((i-variant*.5)*1.73,h+2.42,3.83),Vector3(.79,1.31,.28),bright,frame*Basis(Vector3.BACK,.376))
	flush()
func _ready():
	# The hangar texture is already dark. Keep truss details visible in shade.
	steel=surface(Color("9caaba"),.54,.58)
	dark=surface(Color("272827"),.32,.72)
	bright=surface(Color("dfdac8"),.25,.55)
	stripe=surface(Color("be7d26"),.17,.58)
	bulk=surface(Color("897966"),.44,.63)
	red=surface(Color("ff2809"),.25,.41,4.5)
	amber=surface(Color("ff801c"),.24,.61,2.75)
	lamp=surface(Color("ffe8c8"),.21,.51,4.1)
	lamp2=surface(Color("e6f2ff"),.12,.39,3.0)
	concrete=surface(Color("e1e4e7"),.06,.81)
	concrete.albedo_texture=preload("res://surface/hangar_concrete_floor_diff_2k.jpg")
	concrete.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	concrete.uv1_triplanar=true;concrete.uv1_world_triplanar=true;concrete.uv1_scale=Vector3.ONE*.0912
	for m in [steel,bulk,bright]:
		m.albedo_texture=preload("res://surface/hangar_concrete_floor_diff_2k.jpg")
		m.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		m.uv1_triplanar=true;m.uv1_world_triplanar=true;m.uv1_scale=Vector3.ONE*.123
	terrain();talus();tunnel();transmission()
	for i in range(Course.GATES.size()):
		portal(Course.GATES[i],i==Course.NARROW,i)


func talus_mesh(variant:int,large:bool,mat:Material)->ArrayMesh:
	var shape=SphereMesh.new()
	shape.radial_segments=11 if large else 6
	shape.rings=6 if large else 3
	var a=shape.get_mesh_arrays()
	var points:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var indices:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var normals:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	# Accumulate face areas at shared positions, including the sphere UV seam.
	var areas={}
	for i in points.size():
		var p=points[i].snapped(Vector3.ONE*.00001)
		points[i]=Vector3(p.x*1.93,p.y*.643,p.z*1.58)*(.914+.19*sin(p.x*14.18+p.z*6.18+variant)+.12*cos(p.y*12.63+variant))
		areas[points[i]]=Vector3.ZERO
	for i in range(0,indices.size(),3):
		var p=points[indices[i]]
		var q=points[indices[i+1]]
		var r=points[indices[i+2]]
		var face=(r-p).cross(q-p)
		if face.dot(p)<0.:face=-face
		areas[p]+=face
		areas[q]+=face
		areas[r]+=face
	for i in points.size():
		normals[i]=areas[points[i]].normalized()
	a[Mesh.ARRAY_VERTEX]=points
	a[Mesh.ARRAY_NORMAL]=normals
	a[Mesh.ARRAY_TANGENT]=null
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	mesh.surface_set_material(0,mat)
	return mesh

func talus():
	var rng=RandomNumberGenerator.new();rng.seed=157
	var f=FileAccess.open("res://talus.bin",FileAccess.READ)
	var items=f.get_buffer(f.get_length()).to_float32_array()
	for variant in range(6):
		var mat=surface(Color("cebaaa").lerp(Color("a99a90"),rng.randf()),0.,.96)
		mat.albedo_texture=preload("res://surface/rock_face_03_diff_2k.jpg")
		mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		mat.uv1_world_triplanar=true;mat.uv1_triplanar=true;mat.uv1_scale=Vector3.ONE*.116
		# Spend the existing triangle budget on boulders with visible silhouettes.
		var groups=[[],[]]
		for i in range(floori(items.size()/24.)):
			var k=24*i+4*variant
			var r=items[k+3]
			var v=Vector3(items[k],items[k+1]-.12*r,items[k+2])
			var basis=Basis.from_euler(Vector3(rng.randf_range(-.51,.51),rng.randf()*TAU,rng.randf_range(-.36,.51)))
			groups[int(r>=1.55)].append(Transform3D(basis.scaled(Vector3(r,r*rng.randf_range(.63,1.38),r)),v))
		for group in groups.size():
			var inst=MultiMeshInstance3D.new()
			var mm=MultiMesh.new()
			mm.mesh=talus_mesh(variant,group==1,mat)
			mm.transform_format=MultiMesh.TRANSFORM_3D
			mm.instance_count=groups[group].size()
			for i in mm.instance_count:mm.set_instance_transform(i,groups[group][i])
			inst.multimesh=mm
			add_child(inst)
func transmission():
	# Steel lattice masts on the canyon shoulders and hanging cross-valley lines.
	for d in [516.,782.,1241.,1479.,1995.,2222.,2726.,3020.,3460.,3656.,4212.]:
		var mid=Course.axis(d)
		for s in [-1,1]:
			var o=Vector3(mid+s*35.,0,-d)
			for j in range(12):
				var y=j*5.
				var r=4.34-.205*j
				for side in [-1,1]:
					bar(o+Vector3(r*side,y-5,0),o+Vector3((r-.205)*side,y,0),.404,steel)
					bar(o+Vector3(r*side,y-5,0),o+Vector3(-(r-.205)*side,y,0),.179,steel)
					bar(o+Vector3(r*side,y-5,0),o+Vector3((r-.205)*side,y,-1.811),.154,steel)
				box(o+Vector3(0,y,0),Vector3(2*r,.257,1.98),steel)
			for y in [45,54]:
				box(o+Vector3(0,y,0),Vector3(17,.57,2.24),steel)
				box(o+Vector3(s*8,y+.583,0),Vector3(.68,.612,.79),red)
				for j in range(16):
					var q0=j/16.;var q1=(j+1)/16.
					var a=Vector3(mid-29+58*q0,y-4.9*sin(q0*PI),-d)
					var b=Vector3(mid-29+58*q1,y-4.9*sin(q1*PI),-d)
					if s==1:bar(a,b,.083,dark)
		flush()
