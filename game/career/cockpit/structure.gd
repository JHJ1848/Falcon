extends RefCounted
# Bob + Blender supply the complete static station in metric eye space.
# Only the two optical surfaces are dynamic. Their coordinates are shared
# with the 74-degree camera projection, using the reference 720-pixel gate.
const HOUSING = preload("res://career/cockpit/housing.glb")
const DISPLAY = Rect2(-260.,186.,520.,208.)
const FOCAL = 477.736
const LCD_Z = 508. * FOCAL / DISPLAY.size.x
const EYE_RISE = 7.

func build(host:Node3D, lcd:Material, glass:Material, standby:Material):
	var skin := ShaderMaterial.new()
	skin.shader = preload("res://career/cockpit/enamel.gdshader")
	skin.set_shader_parameter("grain",preload("res://impact/turbulence.tres"))
	for key in ["alloy_normal","alloy_rough","resin_normal","resin_rough"]:
		skin.set_shader_parameter(key,load("res://career/cockpit/surfaces/"+key+".jpg"))
	var cabin:Node3D = HOUSING.instantiate()
	cabin.name = "PressureShell"
	for part:MeshInstance3D in cabin.find_children("*","MeshInstance3D",true,false):
		if part.name == &"OpticalMount" and glass == null:
			part.free()
			continue
		_finish(part,skin)
	host.add_child(cabin)
	var a := DISPLAY.position
	var b := DISPLAY.end
	var corners := PackedVector2Array([a,Vector2(b.x,a.y),b,Vector2(a.x,b.y)])
	var quad := PackedVector3Array()
	for p in corners:
		quad.append(_at(p,LCD_Z))
	_surface(host,"FlightInstruments",lcd,quad,
		PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]))
	# Aperture on the original Bob peripheral unit, projected in metric
	# cockpit coordinates after the same calibration as the main display.
	var center:=Vector3(.038866,-.486333,-.3971)
	var backup:=PackedVector3Array()
	for corner in [Vector2(-1,1),Vector2(1,1),Vector2(1,-1),Vector2(-1,-1)]:
		backup.append(center+Vector3(.0322*corner.x,.0404*corner.y,0.))
	_surface(host,"StandbyAttitude",standby,backup,
		PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]))
	if glass != null:
		var pane := PackedVector3Array()
		for p:Vector2 in [Vector2(-104,154),Vector2(-129,59),Vector2(-129,-66),
			Vector2(-122,-78),Vector2(-100,-86),Vector2(-60,-90),Vector2(0,-92),
			Vector2(60,-90),Vector2(100,-86),Vector2(122,-78),Vector2(129,-66),
			Vector2(129,59),Vector2(104,154)]:
			pane.append(_at(p,777.-p.y*.45))
		_surface(host,"Collimator",glass,pane)

func _at(p:Vector2, depth:float) -> Vector3:
	return Vector3(p.x/FOCAL,-(p.y+EYE_RISE)/FOCAL,-1.)*(depth*.001)

func _finish(part:MeshInstance3D, material:Material):
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

func _surface(host:Node3D,label:String,material:Material,points:PackedVector3Array,
		uv:=PackedVector2Array()):
	var indices := PackedInt32Array()
	for i in range(1,points.size()-1):
		indices.append_array(PackedInt32Array([0,i,i+1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = indices
	if not uv.is_empty():arrays[Mesh.ARRAY_TEX_UV] = uv
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = surface
	_finish(part,material)
	host.add_child(part)
