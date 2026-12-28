extends Node3D

## The player, replay and formation aircraft have separate state, but share
## the same engine station, cartridge meshes, materials and projection rules.
const Burn = preload("res://propulsion/flight_burn.gd")
const Nozzle = preload("res://propulsion/flight_nozzle.gd")
const Wake = preload("res://propulsion/flight_wake.gd")
const Distress = preload("res://propulsion/flight_distress.gd")
const JET := preload("res://propulsion/flight_jet.gdshader")
const FLEET := preload("res://propulsion/flight_jet_lite.gdshader")
const HEAT := preload("res://propulsion/flight_heat.gdshader")
const FIELD := preload("res://impact/turbulence.tres")
const SPEC := preload("res://propulsion/spec.json")
const PIVOT := Vector3.BACK * Nozzle.PIVOT_Z
static var _box: BoxMesh

class Channel:
	var nozzle := Nozzle.new()
	var stream: MeshInstance3D
	var haze: MeshInstance3D
	var fire: ShaderMaterial
	var air: ShaderMaterial
	var glow: OmniLight3D
	var reflected: Color
	var seed: float

var burn: Burn
var fuel: Array[ShaderMaterial] = []
var ports := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var channels: Array[Channel] = []
var wake := Wake.new()
var distress: Distress
var _wingman := false
var _budget := false
var _phase := 0.
var _aloft := false
var _stamp := -1.
var _last_draw := -1.
var _fan: Vector4
var _thermal: Vector4
var _command: Vector4
var _speed: float
var relay_span:=1.
var relay_vector:=0.

func setup(frame: int, level: int, budget: bool, wingman: bool = false, stand:=false) -> void:
	name = "FlightJets"
	add_to_group(&"propulsion_effects")
	burn = Burn.new(frame, level)
	_wingman = wingman
	_budget = budget or wingman
	if not _box:
		_box = BoxMesh.new()
	for side: float in [-1., 1.]:
		if stand and side>0.:continue
		var suffix := "L" if side < 0. else "R"
		var ship := get_parent()
		for part in ["Fan", "Nozzle"]:
			var stock := ship.find_child(part + suffix, true, false) as Node3D
			if stock: stock.hide()
		# Preserve the existing convex collision assembly on the player.
		var turbine := ship.find_child("SM_Turbine" + suffix, true, false) as MeshInstance3D
		if turbine:
			turbine.layers = 0
			turbine.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var unit := Channel.new()
		unit.nozzle.name = "Iris" + suffix
		add_child(unit.nozzle)
		unit.nozzle.position.x = 0. if stand else side * float(SPEC.data.axis_x_m)
		unit.nozzle.setup(frame, level, side, _budget)
		unit.seed = side * 1.43 + frame * .24 + (3.9 if wingman else 0.)
		unit.fire = _material(FLEET if _budget else JET, unit.seed, 2)
		unit.fire.set_shader_parameter(&"design", frame)
		unit.fire.set_shader_parameter(&"pitch_m", burn.pitch_m)
		unit.fire.set_shader_parameter(&"stability", burn.stability)
		Profile.logbook.apply_plume(unit.fire, frame, 0 if wingman else -1)
		unit.stream = _volume("Exhaust" + suffix, unit.fire, 1.66, 18.4)
		if not _budget:
			unit.air = _material(HEAT, unit.seed, 0)
			unit.haze = _volume("Refraction" + suffix, unit.air, 2.45, 22.)
			unit.glow = OmniLight3D.new()
			unit.glow.name = "JetBounce" + suffix
			unit.glow.shadow_enabled = false
			unit.glow.light_size = .59
			unit.glow.omni_attenuation = 1.74
			unit.glow.omni_range = 4.8 if frame != 2 else 3.95
			unit.glow.light_energy = 0.
			var dye: Color = unit.fire.get_shader_parameter(&"plume_color")
			var cold: Color = [Color("96adff"), Color("8bd5ff"), Color("75bbdc")][frame]
			unit.reflected = cold.lerp(dye, .63 * dye.a)
			add_child(unit.glow)
		channels.append(unit)
		fuel.append(unit.fire)
	add_child(wake)
	if stand: return
	wake.setup(frame, level, budget, wingman)
	if not wingman:
		distress = Distress.new()
		add_child(distress)
		distress.setup(frame, level, budget)

func _material(shader: Shader, seed: float, order: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.render_priority = order
	mat.set_shader_parameter(&"field", FIELD)
	mat.set_shader_parameter(&"noise_seed", seed)
	return mat

func _volume(label: String, mat: ShaderMaterial, width: float, depth: float) -> MeshInstance3D:
	var volume := MeshInstance3D.new()
	volume.name = label
	volume.mesh = _box
	volume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	volume.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	volume.custom_aabb = AABB(Vector3(-width, -width, 0.), Vector3(width*2., width*2., depth))
	volume.material_override = mat
	volume.hide()
	add_child(volume)
	return volume

func reset() -> void:
	burn.reset()
	wake.reset()
	if distress: distress.reset()
	_stamp = -1.
	for u in channels:
		u.stream.hide()
		if u.haze:
			u.haze.hide()
			u.glow.hide()

func fly(stamp: float, cam: Camera3D, fan: Vector4, thermal: Vector4, phase: float,
		speed: float, airborne: bool, command := Vector4.ZERO) -> void:
	_stamp = stamp
	_phase = phase
	_aloft = airborne
	_fan = fan
	_thermal = thermal
	_command = command
	_speed = speed
	burn.sample(stamp, fan, thermal, speed, command)
	refocus(cam)

# Advance the residual jet during impact slow motion or the post-finish orbit.
# Use the last flight sample rather than the mission timer (which may exclude
# the runway and reset at launch). Never modify engine demand or spend fuel.
func coast(elapsed: float, cam: Camera3D) -> void:
	if _stamp < 0.: return
	var t := maxf(0., elapsed)
	var end := 1. - exp(-t * 2.3)
	var fan := _fan.lerp(Vector4(minf(.411, _fan.x), .48, .656, .48), end)
	var thermal := _thermal
	thermal.x *= 1. - end
	thermal.w = lerpf(thermal.w, 403., end)
	burn.sample(_stamp + t, fan, thermal, _speed * (1. - end), _command if t < .1 else Vector4.ZERO)
	_phase = fposmod(_phase + maxf(0., _stamp + t - _last_draw) * fan.y * 2.51, TAU)
	refocus(cam)

func _pixels(cam: Camera3D) -> float:
	if not cam or not cam.is_inside_tree(): return 24.
	var viewport := cam.get_viewport()
	var pixels := float(viewport.size.y) * viewport.scaling_3d_scale
	var at := global_transform * Vector3(0., 0., 6.24)
	var distance := maxf(1., cam.global_position.distance_to(at))
	return pixels / (2. * tan(deg_to_rad(.5 * cam.fov)) * distance)

# Photographic zoom changes only the projection, even while the flight
# clock is frozen. No repeated ignition, emission, or simulation step.
func refocus(cam: Camera3D) -> void:
	if burn.time < 0.: return
	var pixels := _pixels(cam)
	_last_draw = burn.time
	visible = pixels > .15 and (not cam or (cam.cull_mask & channels[0].nozzle.layers) != 0)
	_update_ports(pixels)

# Rebuild a short section of the exhaust path on a replay seek. No camera
# changes, light updates or GPU buffer uploads for intermediate poses.
func history(stamp: float, fan: Vector4, thermal: Vector4, speed: float,
		airborne: bool, command: Vector4) -> void:
	burn.sample(stamp, fan, thermal, speed, command)
	_aloft = airborne
	_update_ports(0.)

func _update_ports(pixels: float) -> void:
	for i in channels.size():
		var u := channels[i]
		var angles: Vector2 = burn.steering[i]
		if relay_vector>0.:
			angles+=Vector2(clampf((_command.z-1.)*.024+_command.y*(.029 if i==0 else -.029),-.115,.115),
				clampf(_command.w*.6,-.11,.11))*relay_vector
		var axis := Basis.from_euler(Vector3(angles.x, angles.y, 0.))
		u.nozzle.vector_angles = angles
		var live := burn.power[i] / maxf(.001, burn.power.y)
		var wet := burn.wet * live
		u.nozzle.pose(burn.time, burn.stroke[i], burn.power[i], burn.hot[i], wet, _phase, pixels)
		var lip := u.nozzle.position + PIVOT + axis.z * (u.nozzle.exit_z - PIVOT.z)
		ports[i] = global_transform * lip
		if pixels > 0. and (visible or not _wingman):
			_display(i, u, axis, lip, wet, pixels)
	if channels.size()==1:return
	wake.feed(burn.time, ports, burn.power, burn.speed, burn.wet, burn.kick, burn.overload, _aloft, pixels)
	if distress:
		distress.feed(burn.time, ports[0], burn.damage, burn.power.x, burn.speed, burn.hot.x, pixels)

func _display(i: int, u: Channel, axis: Basis, lip: Vector3, wet: float, pixels: float) -> void:
	var power := burn.power[i]
	var radii: Vector2 = u.nozzle.radii
	# Compensation for sub-pixel radii is restricted to distant aircraft.
	var aperture := maxf(radii.x, radii.y)
	var shape := radii / aperture
	aperture *= 1. + .23 * (1. - smoothstep(1.3, 5., pixels))
	var span := burn.length_m[i]
	if relay_span>1.:
		span+=(17.5-span)*(1.-exp(-(relay_span-1.)*span/maxf(.1,17.5-span)))
	u.fire.set_shader_parameter(&"power", power)
	u.stream.visible = power > .01 and span > .04 and pixels > .31
	if u.stream.visible:
		# Sink the pilot flame into the mixing duct. Opaque depth clips
		# the column at the liners and the outside edges of the petals.
		var inset: float = [.39, .50, .32][burn.frame] + .075 * wet + .09 * burn.trim
		u.stream.transform = Transform3D(axis, lip - axis.z * inset)
		u.fire.set_shader_parameter(&"aperture", aperture)
		u.fire.set_shader_parameter(&"shape", shape)
		u.fire.set_shader_parameter(&"bound", aperture * (1.65 if burn.frame == 2 else 1.17))
		if burn.frame == 2:
			u.fire.set_shader_parameter(&"lip_depth",inset)
			u.fire.set_shader_parameter(&"vector_mode",Vector2(float(burn.mode==Burn.Abilities.ECONOMY),float(burn.mode==Burn.Abilities.VECTOR)))
		u.fire.set_shader_parameter(&"span_z", span + inset)
		u.fire.set_shader_parameter(&"phase", burn.time)
		u.fire.set_shader_parameter(&"wet", wet)
		u.fire.set_shader_parameter(&"overload", burn.overload)
		u.fire.set_shader_parameter(&"kick", burn.kick)
		u.fire.set_shader_parameter(&"pixel_m", pixels)
	if _budget: return
	var warmth := maxf(power, .82 * burn.hot[i])
	var strength := warmth * smoothstep(5., 15., pixels)
	u.haze.visible = strength > .042
	if u.haze.visible:
		u.haze.transform = Transform3D(axis, lip - axis.z * .08)
		u.air.set_shader_parameter(&"phase", burn.time)
		u.air.set_shader_parameter(&"aperture", aperture)
		u.air.set_shader_parameter(&"shape", shape)
		u.air.set_shader_parameter(&"bound", aperture * 2.12)
		u.air.set_shader_parameter(&"span_z", .62 + span + warmth * 2.47)
		u.air.set_shader_parameter(&"run", strength * (.83 if burn.frame == 2 else 1.))
		u.air.set_shader_parameter(&"gust", Vector2(wet, burn.kick + burn.overload))
		u.air.set_shader_parameter(&"pixel_m", pixels)
	u.glow.visible = warmth > .04 and pixels > 4.
	if u.glow.visible:
		u.glow.position = lip + axis.z * (.35 + .66 * wet)
		u.glow.light_color = Color("ff9455").lerp(u.reflected, .69 * wet + .091 * burn.kick)
		if burn.mode==Burn.Abilities.ECONOMY:u.glow.light_color=Color("66e5f2")
		var flux := .52 * power + .21 * burn.hot[i] + 1.39 * wet + .68 * burn.kick * power
		u.glow.light_energy = flux * (.54 if burn.frame == 2 else 1.) * (1. + .021 * sin(burn.time * 25. + u.seed))
