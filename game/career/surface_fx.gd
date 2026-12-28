extends Node3D
# One bounded world-space pool. The transform is a fixed point on the surveyed
# surface and its tangent frame; only the shader advances parcels after release.
const MIST = preload("res://career/surface_fx.gdshader")
const TURBULENCE = preload("res://impact/turbulence.tres")
enum Parcel { WASH, HAZE, FAN, GRAIN, RING }
var game
var pool := MultiMesh.new()
var material := ShaderMaterial.new()
var _rng := RandomNumberGenerator.new()
var _economy := false
var _region := 0
var _cursor := 0
var _spacing := 3.2
var _previous := Vector3.ZERO
var _to_next := 3.2
var _clock := 0.
var _expiry := 0.
var _impact_time := -1.
var _ruptured := false

func setup(flight):
	game = flight
	_region = game.stage.region
	_rng.seed = 7901 + _region
	_economy = get_node("/root/Profile").low_fx()
	if _economy: _spacing = 5.6
	_previous = game.pilot.actual
	_to_next = _spacing
	var quads := MultiMeshInstance3D.new()
	quads.name = "GroundWash"
	pool.transform_format = MultiMesh.TRANSFORM_3D
	pool.use_custom_data = true
	pool.mesh = QuadMesh.new()
	pool.instance_count = 164 if _economy else 432
	pool.visible_instance_count = 0
	quads.multimesh = pool
	quads.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	quads.extra_cull_margin = 42.
	material.shader = MIST
	material.set_shader_parameter("field", TURBULENCE)
	material.set_shader_parameter("region", _region)
	material.set_shader_parameter("economy", _economy)
	quads.material_override = material
	add_child(quads)
	# First land departure otherwise compiles the spray pipeline at rotation.
	# Submit one zero-force parcel while staged, outside the moving flight.
	if game.airfield and game.airfield.on_ground() and DisplayServer.get_name() != "headless":
		pool.set_instance_transform(0, Transform3D(Basis.IDENTITY, _previous))
		pool.set_instance_custom_data(0, Color(0., 0., 0., 0.))
		pool.visible_instance_count = 1
		RenderingServer.frame_post_draw.connect(_end_primer, CONNECT_ONE_SHOT)

func _end_primer():
	if _expiry == 0.: pool.visible_instance_count = 0

func advance(dt:float):
	if game.paused or (game.airfield and game.airfield.on_ground()): return
	if game.crash:
		_impact(game.crash)
	else:
		_clock += dt
		_flyby(dt)
	if pool.visible_instance_count == 0: return
	if _clock >= _expiry:
		pool.visible_instance_count = 0
		_cursor = 0
	else:
		material.set_shader_parameter("clock", _clock)

func _stamp(frame:Transform3D, kind:int, strength:float, born:float):
	# Forward+ custom data is FP32, including the unscaled local clock.
	pool.set_instance_transform(_cursor, frame)
	pool.set_instance_custom_data(_cursor, Color(born, strength, _rng.randf(), kind))
	if _cursor >= pool.visible_instance_count: pool.visible_instance_count = _cursor + 1
	_cursor = (_cursor + 1) % pool.instance_count
	_expiry = maxf(_expiry, born + (.92 if kind <= Parcel.HAZE else 2.35))

func _flyby(dt:float):
	var p = game.pilot
	var pos:Vector3 = p.actual
	var from := _previous
	_previous = pos
	var distance := from.distance_to(pos)
	if distance < .0001: return
	# Never bridge a teleport, a restart, or an inactive high-altitude segment.
	if distance > 48. or pos.y - game.valley.ground_y(pos) > 17.:
		_to_next = _spacing
		return
	var forward := Vector3(p.heading.x, 0., p.heading.z).normalized()
	var right := forward.cross(Vector3.UP)
	var gain := clampf(p.speed / 198., .55, 1.14)
	var next := _to_next
	while next <= distance:
		var u := next / distance
		var at := from.lerp(pos, u)
		var agl:float = at.y - game.valley.ground_y(at)
		# Downwash builds under the wing roots; the lower wing drives more spray.
		for side in [-1., 1.]:
			var level:float = agl - side * sin(p.bank) * 1.7
			var force := (1. - smoothstep(2., 16., level)) * gain
			if force < .012: continue
			var out:Vector3 = right * side
			var centre := at + out * (1.9 + .055 * agl)
			centre.y = game.valley.ground_y(centre)
			if _region == 0 and centre.y > .05: continue
			var frame := _surface_frame(centre, out, -forward)
			var born := _clock - dt * (1. - u)
			_stamp(frame, Parcel.WASH, force, born)
			if not _economy or force > .28:
				_stamp(frame, Parcel.HAZE, force, born)
		next += _spacing
	_to_next = next - distance

func _surface_frame(at:Vector3, side:Vector3, back:Vector3) -> Transform3D:
	var normal := Vector3.UP
	if _region != 0:
		var gx:float = game.valley.ground_y(at + Vector3.RIGHT) - at.y
		var gz:float = game.valley.ground_y(at + Vector3.BACK) - at.y
		normal = Vector3(-gx, 1., -gz).normalized()
		side = side.slide(normal).normalized()
		back = back.slide(normal).slide(side).normalized()
	return Transform3D(Basis(side, normal, back), at + normal * .045)

func _impact(crash):
	# Use the same integrated time as the deformed contact joint and fragments.
	# The second impulse belongs to the rupture, not the first collision.
	if _impact_time < 0.:
		_impact_time = _clock
		if crash.contact.ground_hit: _splash(crash.contact.point, false)
	_clock = _impact_time + crash.time + crash.fire_time
	if crash.exploded and not _ruptured:
		_ruptured = true
		if crash.contact.ground_hit: _splash(crash.contact.point, true)

func _splash(point:Vector3, secondary:bool):
	point.y = game.valley.ground_y(point)
	if _region == 0 and point.y > .05: return
	var count := 24 if _economy else 64
	var forward := Vector3(game.pilot.heading.x, 0., game.pilot.heading.z).normalized()
	var gain := .80 if secondary else 1.
	for i in count:
		var angle := TAU * (i + _rng.randf()) / count
		var out := Vector3(cos(angle), 0., sin(angle))
		# First contact shears material forward; the blast throws it radially.
		if not secondary: out = (out + .39 * forward).normalized()
		var at := point + out * _rng.randf_range(.08, 1.2)
		at.y = game.valley.ground_y(at)
		var frame := _surface_frame(at, out, out.cross(Vector3.UP))
		var force := gain * _rng.randf_range(.64, 1.13)
		_stamp(frame, Parcel.GRAIN, force, _clock)
		if i % 3 == 0: _stamp(frame, Parcel.FAN, force, _clock)
	if _region == 0:
		_stamp(Transform3D(Basis.IDENTITY, point + Vector3.UP * .07), Parcel.RING, gain, _clock)

