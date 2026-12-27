extends Node3D

const Course = preload("res://course.gd")
const Finish = preload("res://career/aircraft_finish.gd")
const FlightJets = preload("res://propulsion/flight_jets.gd")
const EngineState = preload("res://propulsion/engine_state.gd")
const SPACING := 48.
const STATION := Vector3(-32., -7., 78.)
const SPAN := Vector3(48., 37., 68.)

var jet: Node3D
var path := PackedVector3Array()
var foil: ShaderMaterial
var cursor := 0
var datum := 0.
var speed := 0.
var bank := 0.
var station := Vector3.INF
var error := Vector3.ZERO
var fidelity := 0.
var aligned := false
var banking := false
var lost := 0.
var cleared := false
var active := false
var _frame := Basis.IDENTITY
var _jets: FlightJets
var _engine: EngineState
var _cam: Camera3D
var _lens := Transform3D.IDENTITY
var _fov := -1.
var _stamp := 0.
var _heat := 0.
var _pending := false

func create(game, ghost: bool) -> void:
	jet = load(Profile.AIRFRAMES[game.airframe]).instantiate()
	add_child(jet)
	hide()
	set_process(not ghost)
	if ghost:
		foil = ShaderMaterial.new()
		foil.shader = preload("res://operations/trace.gdshader")
		for part: MeshInstance3D in jet.find_children("*", "MeshInstance3D", true, false):
			part.material_override = foil
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		var number := 2 if Profile.logbook.serial(game.airframe) != 2 else 3
		Finish.apply(jet, game.airframe, Profile.levels[game.airframe], 2, number)
		_cam = game.cam
		_engine = EngineState.new()
		_engine.spool_gain = game.pilot.engine.spool_gain
		_engine.prime(.72)
		_jets = FlightJets.new()
		jet.add_child(_jets)
		_jets.setup(game.airframe, Profile.levels[game.airframe][0], Profile.low_fx(), true)
		# The session updates its camera after all the 120 Hz route steps.
		process_priority = 1

func _drive(dt: float, cruise: float, demand: float, climb: float) -> void:
	# Invert the free-flight dry speed curve and allow extra thrust to
	# accelerate, climb or hold a bank. This shaft model is cosmetic only.
	var target := demand + clampf((demand - speed) * .62, -15., 15.) + 12. * climb + 5. * absf(bank)
	var lever := .72 * inverse_lerp(58., cruise, target) if target < cruise else .72 + (target - cruise) / 92.
	var reheat := lever > (.88 if _engine.reheat_request else .99)
	_engine.step(dt, 1. if reheat else lever, reheat, true, 0.)
	var cooling := .038 + .026 * clampf(speed / 170., 0., 1.)
	_heat = clampf(_heat + dt * (lerpf(-cooling, .101, _engine.burner) + maxf(0., _engine.demand - .88) * .104), 0., 1.)
	_pending = true

func _process(_dt: float) -> void:
	if not active or not is_visible_in_tree():
		return
	# Photo mode can move the lens while the mission clock is frozen.
	if not _pending and _lens == _cam.global_transform and _fov == _cam.fov:
		return
	_pending = false
	_lens = _cam.global_transform
	_fov = _cam.fov
	var fan := Vector4(_engine.plume(), _engine.n1, _engine.n2, _engine.actuator)
	var thermal := Vector4(_engine.burner, _heat, 0., _engine.temp)
	_jets.fly(_stamp, _cam, fan, thermal, _engine.low_phase, speed, true)

# Build a route once from the actual flight start. Only the leader's speed
# responds to separation. Leaving the formation never teleports the plane.
func _plot(p, terrain) -> void:
	var nose: Vector3 = p.heading
	nose.y = 0.
	if nose.length_squared() < .01:
		nose = Vector3.FORWARD
	_frame = Basis.looking_at(nose.normalized(), Vector3.UP)
	position = p.actual - _frame * STATION
	datum = -position.z
	var slope := clampf(nose.x / maxf(.5, -nose.z), -.36, .36)
	var length := maxf(1800., Course.END - datum)
	for i in ceili(length / SPACING) + 1:
		var s := SPACING * i
		var d := datum + s
		# The individual regions have different curvature. Smooth tight
		# changes a little, then add alternating coordinated banks.
		var center := (Course.axis(d-195.) + 2.*Course.axis(d) + Course.axis(d+195.)) * .25
		var across := center + 20. + 31.*sin(.0039 * d)
		var x := lerpf(position.x + slope * minf(s, 180.), across, smoothstep(0., 720., s))
		var y := Course.altitude(d) + 84. + 16.*sin(.0024*d)
		for bridge: float in terrain.bridges:
			y += 117. * (1.-smoothstep(90., 920., absf(bridge - d)))
		var at := Vector3(x, lerpf(position.y, y, smoothstep(0., 790., s)), -d)
		at.y = maxf(at.y, terrain.ground_y(at) + lerpf(12., 60., smoothstep(0., 760., s)))
		path.append(at)
	# Pre-climb for rising ground and limit the descent over the reverse slope.
	for i in range(path.size()-2, 0, -1):
		path[i].y = maxf(path[i].y, path[i+1].y - SPACING*.15)
	for i in range(1, path.size()):
		path[i].y = maxf(path[i].y, path[i-1].y - SPACING*.15)
	speed = clampf(p.speed, .82 * p._cruise, p._cruise * 1.15)
	active = true
	show()

func _at(d: float) -> Vector3:
	var index := clampf((d + path[0].z)/SPACING, 0., path.size()-1.001)
	var i := floori(index)
	return path[i].cubic_interpolate(path[i+1], path[maxi(i-1,0)], path[mini(i+2,path.size()-1)], index-i)

func lead(p, terrain, dt: float) -> void:
	if not active:
		_plot(p, terrain)
	var separation: float = _frame.z.dot(p.actual - position) - STATION.z
	var demand := clampf(p._cruise - separation * .51, p._cruise * .72, p._cruise * 1.27)
	speed = move_toward(speed, demand, 21. * dt)
	datum += speed * dt * maxf(.5, _frame.z.z)
	cleared = datum > -path[-1].z - SPACING
	position = _at(datum)
	var from := _at(datum - 43.)
	var to := _at(datum + 43.)
	var forward := (to - from).normalized()
	if forward.length_squared() < .1:
		return
	_frame = Basis.looking_at(forward)
	var curvature := _frame.x.dot(to + from - position * 2.) / (43. * 43.)
	var desired := clampf(atan(curvature * speed * speed / 16.6), -.98, .98)
	bank = move_toward(bank, desired, 1.65 * dt)
	basis = _frame * Basis(Vector3.BACK, -bank) * Basis(Vector3.RIGHT, .024)
	station = position + _frame * STATION
	error = _frame.transposed() * (p.actual - station)
	var normalized := error.abs() / SPAN
	var separation_ratio := maxf(normalized.x, maxf(normalized.y, normalized.z))
	fidelity = clampf(1. - normalized.length() / 1.75, 0., 1.)
	aligned = separation_ratio <= 1. and p.heading.dot(forward) > .925 and not p.stalling
	banking = aligned and absf(bank) > .2 and p.bank * signf(bank) > .12 and absf(p.bank - bank) < .64
	lost = lost + dt if position.distance_squared_to(p.actual) > 660. * 660. else 0.
	_stamp = p.clock
	_drive(dt, p._cruise, demand, forward.y)

func chase(p, samples: PackedVector4Array, dt: float) -> void:
	while cursor + 1 < samples.size() and samples[cursor + 1].w <= p.clock:
		cursor += 1
	if cursor + 1 >= samples.size():
		hide()
		return
	var a := samples[cursor]
	var b := samples[cursor+1]
	var now := a.lerp(b, clampf(inverse_lerp(a.w,b.w,p.clock),0.,1.))
	position = Vector3(now.x, now.y, now.z)
	var forward := Vector3(b.x-a.x, b.y-a.y, b.z-a.z).normalized()
	if forward.length_squared() > .01:
		var axes := Basis.looking_at(forward, Vector3.UP if absf(forward.y) < .999 else Vector3.BACK)
		var following := samples[mini(cursor+2, samples.size()-1)]
		var tilt := axes.x.dot(Vector3(following.x-b.x, following.y-b.y, following.z-b.z))
		bank = lerpf(bank, clampf(tilt * 4., -.96, .96), 1. - exp(-dt * 6.))
		basis = axes * Basis(Vector3.BACK, -bank)
	var gap := position.distance_to(p.actual)
	visible = gap > 4. and gap < 2400.
	foil.set_shader_parameter("opacity", smoothstep(4., 19., gap))
	foil.set_shader_parameter("clock", p.clock)
