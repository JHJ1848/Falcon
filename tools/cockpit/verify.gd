extends SceneTree
# godot --headless --path game --script ../tools/cockpit/verify.gd -- --career-sim
const Frame=preload("res://career/cockpit/structure.gd")
var failures:=0
var max_error:=0.
var worst:=0.
var limit:=INF
var source:=PackedVector3Array()
var binds:=PackedInt32Array()
var weights:=PackedFloat32Array()
var skin:Skin
var rig:Skeleton3D
var tests:=0

func _initialize():call_deferred("run")
func check(ok:bool,message:String):
	tests+=1
	if not ok:
		if failures<8:print("FAIL ",message)
		failures+=1

func run():
	if not root.get_node("Profile").isolated:quit(3);return
	var mount:=Node3D.new()
	root.add_child(mount)
	var controls=load("res://career/cockpit/hotas.gd").new()
	controls.build(mount)
	rig=controls.skeleton
	var mesh:MeshInstance3D=controls.mesh
	skin=mesh.skin
	var arrays:=mesh.mesh.surface_get_arrays(0)
	source=arrays[Mesh.ARRAY_VERTEX]
	binds=arrays[Mesh.ARRAY_BONES]
	weights=arrays[Mesh.ARRAY_WEIGHTS]
	check(rig.get_bone_count()==39 and skin.get_bind_count()==39,"rig")
	check(source.size()*4==weights.size(),"four influence format")
	for i in source.size():
		var s:=0.
		for j in range(i*4,i*4+4):s+=weights[j]
		worst=maxf(worst,absf(1.-s))
	check(worst<.0002,"influence normalization")
	# Check the actual imported channels, including glTF V inversion.
	var surfaces:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV2]
	var tangent:PackedFloat32Array=arrays[Mesh.ARRAY_TANGENT]
	var dyes:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
	check(tangent.size()==source.size()*4,"tangent channel")
	var counts:=[0,0]
	var invalid:=0
	for i in source.size():
		var id:=1.-surfaces[i].y
		if absf(id-.034)<.001 or absf(id-.038)<.001:
			counts[0 if id<.036 else 1]+=1
			var dye:=dyes[i]
			if dye.b<dye.r or dye.b>.22 or dye.r<.12:invalid+=1
	check(counts[0]>3000 and counts[1]>3000,"sleeve masks present")
	check(invalid==0,"black dye on both sleeves")
	for u in [-1.,-.5,0.,.5,1.]:
		for v in [-1.,-.5,0.,.5,1.]:
			for w in [0.,.25,.5,.75,1.]:
				controls.reset()
				controls.advance({"request":Vector4(u,v,0.,0.),"engine":{"demand":w,"burner":w},"gforce":4.},.05)
				var pressure:Vector2=controls.mat.get_shader_parameter("effort")
				var force:=Vector2(.65*w+.35*.69,minf(Vector2(u,v).length()*.7+.69*.3,1.))
				check(pressure.is_equal_approx(force),"two independent grip pressures")
				for arm in [controls.left,controls.right]:
					var a:=rig.get_bone_global_pose(arm.upper)
					var b:=rig.get_bone_global_pose(arm.lower)
					var c:=rig.get_bone_global_pose(arm.palm)
					var grip:=rig.get_bone_global_pose(arm.lever)
					var socket:Vector3=(grip*arm.c.affine_inverse())*arm.w.origin
					max_error=maxf(max_error,c.origin.distance_to(socket))
					check(absf(a.origin.distance_to(b.origin)-arm.far)<.00001,"humerus")
					check(absf(b.origin.distance_to(c.origin)-arm.near)<.00001,"radius")
					check(c.origin.distance_to(socket)<.00001,"wrist")
					check(absf(c.basis.determinant()-1.)<.00005,"pose")
				if abs(u)==1. and abs(v)==1. and (w==0. or w==1.) or u==0. and v==0. and w==.5:_clearance()
	print("CREW 125 poses, ",rig.get_bone_count()," bones, ",source.size()," vertices, max wrist error mm ",max_error*1000.," normalized weights deviation ",worst," LCD edge min px ",limit)
	print("RIG ",tests," checks, ",failures," failures")
	mount.free()
	quit(1 if failures else 0)

func _clearance():
	var bone:Array[Transform3D]=[]
	for i in skin.get_bind_count():
		var j:=rig.find_bone(skin.get_bind_name(i))
		if j<0:j=skin.get_bind_bone(i)
		bone.append(rig.get_bone_global_pose(j)*skin.get_bind_pose(i))
	var inside:=0
	for i in source.size():
		var p:=Vector3.ZERO
		for k in range(i*4,i*4+4):
			if weights[k]>.000001:p+=(bone[binds[k]]*source[i])*weights[k]
		if p.z>=-.025 or p.z< -Frame.LCD_Z*.001:continue
		var px:=Vector2(p.x,-p.y)*(Frame.FOCAL/-p.z)-Vector2(0.,Frame.EYE_RISE)
		if px.y<Frame.DISPLAY.position.y or px.y>Frame.DISPLAY.end.y:continue
		var gap:=absf(px.x)-Frame.DISPLAY.size.x*.5
		limit=minf(limit,gap)
		if gap<-.05:inside+=1
	check(inside==0,"mesh over display "+str(inside))
