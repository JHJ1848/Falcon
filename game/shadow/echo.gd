extends "res://operations/wing.gd"
# A visual-only aircraft. The position, roll, pitch and wing sweep come from the
# previous pilot, including any detours. It never enters the collision index.
const Tape=preload("res://shadow/tape.gd")
var tape:Tape
var recorded_velocity:=Vector3.ZERO
var panels:Array[Node3D]=[]
var _wake:MeshInstance3D
var _line:=ImmediateMesh.new()
var _last_sample:=-1
var _material:=StandardMaterial3D.new()

func mount(data:Tape):
	tape=data
	create({"airframe":data.aircraft},true)
	if not Profile.low_fx():
		_jets=FlightJets.new()
		jet.add_child(_jets)
		_jets.setup(data.aircraft,1,true,true)
		_cam=get_parent().cam
	foil.shader=preload("res://shadow/echo.gdshader")
	if data.aircraft==0:
		for name_id in ["WingL","WingR"]:
			panels.append(jet.find_child(name_id,true,false))
	_wake=MeshInstance3D.new()
	_wake.mesh=_line
	_wake.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wake)
	_wake.top_level=true
	_wake.global_transform=Transform3D.IDENTITY
	_material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.vertex_color_use_as_albedo=true
	_material.cull_mode=BaseMaterial3D.CULL_DISABLED

func follow(stamp:float,eye:Vector3):
	if stamp<0. or stamp>=tape.time():
		hide()
		return
	cursor=mini(floori(stamp*Tape.HZ),tape.points.size()-2)
	var a:=tape.points[cursor]
	var b:=tape.points[cursor+1]
	var t:=clampf(inverse_lerp(a.w,b.w,stamp),0.,1.)
	recorded_velocity=(tape.position(cursor+1)-tape.position(cursor))/maxf(.001,b.w-a.w)
	position=tape.position(cursor).lerp(tape.position(cursor+1),t)
	basis=Basis(tape.attitude(cursor).slerp(tape.attitude(cursor+1),t))
	var gap:=eye.distance_to(position)
	visible=gap<2600. and gap>5.
	if not visible:return
	var sweep:=lerpf(tape.folds[cursor],tape.folds[cursor+1],t)
	for side in panels.size():
		panels[side].basis=Basis(Vector3.UP,(1.-2.*side)*.579*sweep)
	foil.set_shader_parameter("opacity",smoothstep(5.,19.,gap))
	foil.set_shader_parameter("clock",stamp)
	if _jets:
		_jets.visible=gap>14. and gap<600.
		if _jets.visible:
			var wet:=lerpf(tape.reheat[cursor],tape.reheat[cursor+1],t)/255. if not tape.reheat.is_empty() else 0.
			var fan:=lerpf(.38,.85,smoothstep(0.,165.,recorded_velocity.length()))
			_jets.fly(stamp,_cam,Vector4(fan+wet*.28,fan,fan,.46+wet*.4),Vector4(wet,.46,0.,604.+wet*160.),stamp*9.,recorded_velocity.length(),position.z<550.)
	_wake.visible=not Profile.low_fx() and gap>32. and gap<1150. and cursor>1
	if not _wake.visible or _last_sample==cursor:return
	_last_sample=cursor
	_line.clear_surfaces()
	var count:=mini(cursor,9)
	for side:float in [-1.,1.]:
		_line.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP,_material)
		for k in count+1:
			var idx:=cursor-k
			var right:=Basis(tape.attitude(idx)).x
			var point:=tape.position(idx)+right*side*2.3
			var fade:=1.-float(k)/count
			for tip:float in [-1.,1.]:
				_line.surface_set_color(Color(1.,.59,.26,.34*fade*fade))
				_line.surface_add_vertex(point+right*tip*(.055+.105*fade))
		_line.surface_end()
