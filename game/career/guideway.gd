extends Node3D
## Purely optical. Each lane uses a single draw call and changes its short
## visibility window only when a sample enters or leaves it.
const Course=preload("res://course.gd")
const INK=preload("res://career/guideway.gdshader")
const RANGE=840.
const CAPACITY=48

class Lane extends MultiMeshInstance3D:
	var samples:Array[Transform3D]=[]
	var distance:=PackedFloat32Array()
	var first:=-1
	var last:=-1
	func setup(shape:Mesh,ink:ShaderMaterial):
		cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		multimesh=MultiMesh.new()
		multimesh.transform_format=MultiMesh.TRANSFORM_3D
		multimesh.mesh=shape
		multimesh.instance_count=CAPACITY
		multimesh.visible_instance_count=0
		material_override=ink
		hide()
	func add_pose(d:float,pose:Transform3D):
		distance.append(d)
		samples.append(pose)
	func clear():
		distance.clear()
		samples.clear()
		first=-1
		last=-1
		multimesh.visible_instance_count=0
		hide()
	func present(d:float,enabled:bool):
		visible=enabled and not samples.is_empty()
		if not visible:return
		var a:=distance.bsearch(d-RANGE)
		var b:=mini(a+CAPACITY,distance.bsearch(d+RANGE))
		if a==first and b==last:return
		first=a
		last=b
		for i in range(a,b):multimesh.set_instance_transform(i-a,samples[i])
		multimesh.visible_instance_count=b-a

var hoops:=Lane.new()
var axis:=Lane.new()
var previous:=-1

func _init():
	var ink:=ShaderMaterial.new()
	ink.shader=INK
	hoops.setup(_band(),ink)
	add_child(hoops)
	var stroke:=ink.duplicate() as ShaderMaterial
	stroke.set_shader_parameter("line",true)
	var dash:=QuadMesh.new()
	dash.orientation=PlaneMesh.FACE_Y
	dash.size=Vector2(2.,9.)
	axis.setup(dash,stroke)
	add_child(axis)

static func _band()->ArrayMesh:
	# A narrow ribbon instead of a transparent, screen-filling disk.
	var vertices:=PackedVector3Array()
	var tex:=PackedVector2Array()
	var indices:=PackedInt32Array()
	for i in 81:
		var phi:=i*TAU/80.
		var ray:=Vector3(cos(phi),sin(phi),0.)
		for side in [-1.,1.]:
			vertices.append(ray*(1.+.068*side))
			tex.append(Vector2(side,phi))
		if i>0:
			var j:=i*2
			indices.append_array(PackedInt32Array([j-2,j-1,j,j-1,j+1,j]))
	var buffers:=[]
	buffers.resize(Mesh.ARRAY_MAX)
	buffers[Mesh.ARRAY_VERTEX]=vertices
	buffers[Mesh.ARRAY_TEX_UV]=tex
	buffers[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,buffers)
	return mesh

static func tangent(d:float)->Vector3:
	return (Course.guide(minf(Course.END,d+5.))-Course.guide(maxf(0.,d-5.))).normalized()

static func spacing(d:float)->float:
	var a:=tangent(maxf(0.,d-55.))
	var b:=tangent(minf(d+55.,Course.END))
	var curve:=a.angle_to(b)+.9*absf(b.y-a.y)
	return lerpf(136.,63.,smoothstep(.018,.174,curve))

func reset(frame:int):
	hoops.clear()
	axis.clear()
	previous=-1
	if Course.stage.get("free",false) or Course.GATES.is_empty():return
	# Radius is based on the normal gate opening, not the one-off narrow gate.
	var gate:=mini(1,Course.GATES.size()-1)
	var radius:=Vector2(Course.gate_width(gate,frame),Course.gate_height(gate)).length()*1.24
	var right:=Vector3.RIGHT
	var d:=51.
	while d<Course.END-30.:
		var f:=tangent(d)
		# Parallel-transport the previous rim axis through the next bend.
		right=(right-f*right.dot(f)).normalized()
		var pose:=Basis(right,right.cross(f),-f).scaled(Vector3.ONE*radius)
		hoops.add_pose(d,Transform3D(pose,Course.guide(d)))
		d+=spacing(d)
	d=43.
	while d<Course.END-15.:
		var pose:=Basis.looking_at(tangent(d),Vector3.UP)
		axis.add_pose(d,Transform3D(pose,Course.guide(d)))
		d+=43.

func follow(d:float,mode:int):
	if previous!=mode:
		previous=mode
		axis.material_override.set_shader_parameter("both",mode==3)
	axis.present(d,(mode&1)!=0)
	hoops.present(d,(mode&2)!=0)
