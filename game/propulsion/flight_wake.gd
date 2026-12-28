extends Node3D
## World-space exhaust entrainment. The flight/replay clock drives both
## shedding and advection, so a paused photo has no hidden animation.

const FLOW := preload("res://propulsion/flight_wake.gdshader")
const NOISE := preload("res://impact/turbulence.tres")
const SLOTS := 32 # Same ring size in the shader. Low settings draw fewer stations.
static var _strips := {}

var _stream: MeshInstance3D
var _surface: ShaderMaterial
var _left := PackedVector4Array()
var _right := PackedVector4Array()
var _air := PackedVector4Array()
var _limit: int
var _step: float
var _life: float
var _opacity: float
var _dirty := false
var _count := 0
var _head := -1
var _remainder := 0.
var _stamp := -INF
var _last_lit := -INF
var _last_lod := -1.
var _a: Vector3
var _b: Vector3
var _power: Vector2
var _state: Vector4
var _heading: Vector3
var _wind: Vector3
var _flare := 0.
var _surge_at := -INF
var _surge_travel := 0.
var _prime := true

func setup(frame: int, level: int, budget: bool, wingman: bool = false) -> void:
	if not _stream:
		_stream = MeshInstance3D.new()
		_stream.name = "TwinWake"
		_stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_stream.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		_stream.top_level = true
		_stream.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_surface = ShaderMaterial.new()
		_surface.shader = FLOW
		_surface.render_priority = -1 # Keep the hotter near field in front.
		_surface.set_shader_parameter(&"eddies", NOISE)
		_stream.material_override = _surface
		add_child(_stream)
		_left.resize(SLOTS)
		_right.resize(SLOTS)
		_air.resize(SLOTS)
	reset()
	frame = clampi(frame, 0, 2)
	var grade := clampf((level - 1) / float(4+frame), 0., 1.)
	# NF round, KX narrow/long, VX shielded low-observable outlets.
	# Radius, entrainment rate, ellipticity, vortex rotation.
	var section: Vector4 = [
		Vector4(.81, 1.72, .07, 9.4),
		Vector4(.73, 1.41, .03, 11.2),
		Vector4(.89, 1.84, .126, 7.7)
	][frame]
	section.x *= 1. + .09 * grade
	section.y *= 1. - .24 * grade
	section.w *= 1. - .16 * grade
	_limit = (14 if budget else 18) if wingman else (20 if budget else SLOTS)
	var span: float = [84., 99., 73.][frame] * (1. + .19 * grade)
	span *= .64 if wingman else (.80 if budget else 1.)
	_step = span / (_limit - 2)
	_life = [.53, .60, .47][frame] * (1. + .14 * grade)
	_opacity = (.71 if wingman else 1.) * [.99, 1.06, .83][frame]
	_surface.set_shader_parameter(&"section", section)
	_surface.set_shader_parameter(&"reach", Vector3(_step, span, _life))
	_surface.set_shader_parameter(&"budget", budget or wingman)
	_stream.mesh = _strip(_limit)
	var radius := Vector3.ONE * (span + 14.)
	_stream.custom_aabb = AABB(-radius, radius * 2.)

func reset() -> void:
	if _stream:
		_stream.hide()
	_count = 0
	_head = -1
	_stamp = -INF
	_last_lit = -INF
	_last_lod = -1.
	_remainder = 0.
	_heading = Vector3.ZERO
	_wind = Vector3.ZERO
	_flare = 0.
	_surge_at = -INF
	_surge_travel = 0.
	_dirty = false

func feed(stamp: float, ports: PackedVector3Array, power: Vector2, speed: float,
		wet: float, pulse: float, heat: float, airborne: bool, lod: float) -> void:
	# The two strips share one shader. Prime with an empty, transparent station
	# on deck without inserting any artificial samples into the physics ring.
	if _prime and _stream and not airborne and ports.size() == 2 and lod > .46 and DisplayServer.get_name() != "headless":
		_prime = false
		_stream.position = ports[0]
		_surface.set_shader_parameter(&"ring", Vector2i(0,1))
		_surface.set_shader_parameter(&"opacity", 0.)
		_stream.show()
		RenderingServer.frame_post_draw.connect(_end_prime, CONNECT_ONE_SHOT)
		return
	if not _stream or not airborne or speed < 56. or ports.size() < 2 or not is_finite(stamp) \
			or not ports[0].is_finite() or not ports[1].is_finite():
		if _count:
			reset()
		return
	var center := (ports[0] + ports[1]) * .5
	var travel := center - (_a + _b) * .5
	var distance := travel.length()
	var dt := stamp - _stamp
	# Never bridge a respawn, rewind, or a seek across a cut in the replay.
	if dt < 0. or dt > .24 or distance > speed * dt * 1.95 + 3.5:
		reset()
	elif dt == 0.:
		if lod != _last_lod:
			_present(lod)
		return
	if _count and distance > .001:
		# Estimate lateral load from two lags of the actual nozzle path.
		# This also works for the formation pilot and recorded paths.
		var axis := travel / distance
		if _heading == Vector3.ZERO:
			_heading = axis
			_wind = axis
		_heading = _heading.lerp(axis, 1. - exp(-dt * 22.))
		_wind = _wind.lerp(_heading, 1. - exp(-dt * 9.))
	var load_factor := smoothstep(11., 53., _heading.distance_to(_wind) * speed * 9.)
	var fast := smoothstep(84., 182., speed)
	var density := smoothstep(56., 115., speed) * (.027 + .088 * fast + .38 * load_factor +
			.29 * wet + .095 * heat + .16 * pulse)
	var state := Vector4(stamp, density, wet, heat)
	if power.x > .01 or power.y > .01:
		_last_lit = stamp
	if not _count:
		_push(ports[0], ports[1], power, state)
	else:
		if _flare < .26 and pulse >= .26:
			_surge_at = stamp
			_surge_travel = 0.
		elif stamp - _surge_at < .49:
			_surge_travel += distance
		# Arc-length sampling keeps the same plume at 30, 60 and 120 Hz.
		# At low frame rates more than one station may be shed per tick.
		var next := _step - _remainder
		while next <= distance and distance > .00001:
			var u := next / distance
			_push(_a.lerp(ports[0], u), _b.lerp(ports[1], u),
					_power.lerp(power, u), _state.lerp(state, u))
			next += _step
		_remainder = distance + _step - next
	_stamp = stamp
	_a = ports[0]
	_b = ports[1]
	_state = state
	_power = power
	_flare = pulse
	_stream.position = center
	_present(lod)

func _end_prime() -> void:
	if not _count and _stream:
		_stream.hide()

func _push(a: Vector3, b: Vector3, power: Vector2, state: Vector4) -> void:
	_head = (_head + 1) % SLOTS
	_count = mini(_count + 1, _limit)
	_left[_head] = Vector4(a.x, a.y, a.z, power.x)
	_right[_head] = Vector4(b.x, b.y, b.z, power.y)
	_air[_head] = state
	_dirty = true

func _present(lod: float) -> void:
	_last_lod = lod
	_stream.visible = lod > .46 and _count > 2 and _stamp - _last_lit < _life \
			and _stamp - _air[_head].x < _life
	if not _stream.visible:
		return
	if _dirty:
		_surface.set_shader_parameter(&"port", _left)
		_surface.set_shader_parameter(&"starboard", _right)
		_surface.set_shader_parameter(&"air", _air)
		_surface.set_shader_parameter(&"ring", Vector2i(_head, _count))
		_dirty = false
	var age := _stamp - _surge_at
	var wave := smoothstep(0., .057, age) * (1. - smoothstep(.092, .43, age))
	var fade := smoothstep(.46, 2.4, lod) * _opacity
	_surface.set_shader_parameter(&"flow", Vector4(_stamp, _remainder, wave, _surge_travel * .75))
	_surface.set_shader_parameter(&"opacity", fade)

# One shared draw topology for both streams. Vertex coordinates encode
# history rank, outlet and edge, the GPU expands each station to face the eye.
static func _strip(count: int) -> ArrayMesh:
	if _strips.has(count):
		return _strips[count]
	var points := PackedVector3Array()
	var indices := PackedInt32Array()
	for lane in [-1., 1.]:
		for rank in count:
			var i := points.size()
			points.append(Vector3(rank, lane, -1.))
			points.append(Vector3(rank, lane, 1.))
			if rank > 0:
				indices.append_array(PackedInt32Array([i-2, i-1, i, i, i-1, i+1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = indices
	var model := ArrayMesh.new()
	model.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_strips[count] = model
	return model
