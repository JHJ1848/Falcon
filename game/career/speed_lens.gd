extends RefCounted

# A single post mesh belongs to the flight camera. No viewport or frame history.
const ShaderFX = preload("res://career/speed_lens.gdshader")
var _post: MeshInstance3D
var _material: ShaderMaterial
var _gain := 0.
var _mount := -1

func clear() -> void:
	_mount = -1
	_gain = 0.
	if is_instance_valid(_post):_post.hide()

func _create(cam: Camera3D) -> void:
	_post = MeshInstance3D.new()
	_post.name = "PeripheralFlow"
	var quad := QuadMesh.new()
	quad.size = Vector2(2.,2.)
	_post.mesh = quad
	_material = ShaderMaterial.new()
	_material.shader = ShaderFX
	_material.render_priority = -120
	_post.material_override = _material
	_post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_post.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_post.ignore_occlusion_culling = true
	_post.position.z = -.5
	cam.add_child(_post)

# Called after the flight mount and head turn, before the HUD samples projection.
func update(game,dt:float) -> void:
	var p = game.pilot
	if not Profile.speed_lens or game.demo or game.paused or game.transition or game.supply \
			or game.result_shown or game.viewmode not in [0,4] or p.failed or p.victory \
			or not game.airfield or not game.airfield.enroute or game.airfield.guidance:
		clear()
		return
	var cam: Camera3D = game.cam
	var target := smoothstep(142.,237.,p.speed)
	if _mount!=game.viewmode:
		_mount=game.viewmode
		_gain=target
	_gain=lerpf(_gain,target,1.-exp(-clampf(dt,0.,.1)*3.6))
	cam.fov+=_gain*(1.7 if _mount==4 else 5.4)
	if _gain<.055 or Profile.low_fx() or Profile.touch_ui or DisplayServer.get_name()=="headless":
		if is_instance_valid(_post):_post.hide()
		return
	if not is_instance_valid(_post):_create(cam)
	# Velocity in the current eye frame. Looking sideways changes streak direction.
	var velocity:Vector3=p.track_velocity() if p.has_method(&"track_velocity") else p.heading*p.speed
	_material.set_shader_parameter("eye_speed",cam.global_basis.transposed()*velocity)
	_material.set_shader_parameter("amount",_gain*(.33 if _mount==4 else .48))
	_post.show()
