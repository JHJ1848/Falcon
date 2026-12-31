extends "res://operations/wing.gd"

# The transponder accumulates reception time. A missed turn costs time,
# never already received data. Only a sustained escape ends the attempt.
const CAPTURE := 18.
const NEAR := 60.
const FAR := 320.
const ESCAPE := 1000.
const GRACE := 12.
const RADIUS := 540.
const SOUTH := -1250.
const LOOKAHEAD := 84
const NORTH := 7650.

var target := Vector3.INF
var progress := 0.
var good := false
var headline := ""
var cue := ""
var score := 0
var status := 0
var detail := ""

var _game
var _contact
var _signal := 0.
var _points := 0.
var _blocked := false
var _turn := 0.
var _start := 0.
var _heights := PackedFloat32Array()

func setup(game) -> void:
	_game = game
	create(game, false)

# Two semicircles join the valley runs tangentially. Even a very fast
# pursuit can stay inside the surveyed map for the full mission clock.
func _route(s: float) -> Vector3:
	const LEG := NORTH - SOUTH
	const ARC := PI * RADIUS
	var frame: int = _game.airframe
	var side := -1. if frame == 1 else 1.
	var t := fposmod(s - SOUTH, 2. * (LEG + ARC))
	var returning := t >= LEG + ARC
	if returning:
		side = -side
		t -= LEG + ARC
	var end_d := SOUTH if returning else NORTH
	if t >= LEG:
		var a := (t - LEG) / RADIUS
		var d := end_d + (-1. if returning else 1.) * RADIUS * sin(a)
		return Vector3(Course.axis(end_d) - side * RADIUS * cos(a), Course.altitude(end_d) + 138., -d)
	var d := NORTH - t if returning else SOUTH + t
	var bend := smoothstep(0., 1850., minf(t, LEG - t))
	var center := (Course.axis(d - 210.) + 2. * Course.axis(d) + Course.axis(d + 210.)) * .25
	# Standard S-turns, wider fast sweeps or tighter climbing reversals.
	var phase: float = s * [.0036, .0030, .0042][frame] + frame * 1.4
	var x := center + side * (55. * sin(phase) + 19. * sin(phase * 1.59))
	var y := Course.altitude(d) + 97. + (34. if frame == 2 else 22.) * sin(phase * .82)
	var edge := SOUTH if t < LEG * .5 else NORTH
	return Vector3(lerpf(Course.axis(edge) - side * RADIUS, x, bend),
		lerpf(Course.altitude(edge) + 138., y, bend), -d)

func _floor(at: Vector3) -> float:
	var top: float = _game.valley.ground_y(at)
	if _contact:
		top = maxf(top, _contact.obstacle_top(at))
	return top

func _plan(p) -> void:
	# Contact is bound after operation setup. The first airborne step also
	# gives us the actual takeoff heading and position for either start mode.
	_contact = _game.get("contact")
	_start = -p.actual.z + 380.
	datum = _start
	_extend(p, LOOKAHEAD + 8)
	position = _at(datum)
	_frame = Basis.looking_at((_at(datum+36.) - _at(datum-36.)).normalized())
	speed = clampf(p.speed, 105., p._cruise)
	active = true
	show()

# Survey just over 4 km ahead. Extend in small batches so retries and
# short flights pay only for the part of the valley actually flown.
func _extend(p, count: int) -> void:
	var first := maxi(0, path.size()-1)
	for i in range(path.size(), path.size()+count):
		var s := _start + SPACING * (i-3)
		var at := _route(s)
		if s < _start + 810.:
			var blend := smoothstep(0., 810., s - _start)
			at.x = lerpf(lerpf(p.actual.x, Course.axis(_start), .65), at.x, blend)
			at.y = lerpf(p.actual.y + 12., at.y, blend)
		path.append(at)
		_heights.append(at.y)
	for i in range(first, path.size()-1):
		var height := _heights[i]
		for j in 4:
			var at := path[i].lerp(path[i+1], j * .25)
			# Include the wing corridor at rotor disks and steep ridges.
			height = maxf(height, _floor(at) + 62.)
			height = maxf(height, _floor(at + Vector3.RIGHT * 23.) + 62.)
			height = maxf(height, _floor(at - Vector3.RIGHT * 23.) + 62.)
		_heights[i] = height
	# Bound both climb and descent before smoothing. Keep the raw profile
	# separate so adding another batch cannot smooth an old crest twice.
	var lo := maxi(0, first - LOOKAHEAD)
	for i in range(path.size()-2, lo-1, -1):
		_heights[i] = maxf(_heights[i], _heights[i+1] - SPACING * .19)
	for i in range(maxi(1,lo), path.size()):
		_heights[i] = maxf(_heights[i], _heights[i-1] - SPACING * .19)
	for i in range(maxi(2,lo), path.size()-2):
		path[i].y = (_heights[i-2] + 2.*_heights[i-1] + 3.*_heights[i] + 2.*_heights[i+1] + _heights[i+2]) / 9.

func _fly(p, dt: float) -> void:
	if (datum - _start) / SPACING + LOOKAHEAD + 3 >= path.size():
		_extend(p, 8)
	var trail: float = -_frame.z.dot(position - p.actual)
	var demand: float = p._cruise + 12. * sin((datum-_start)*.0047) + (185. - trail) * .28
	demand = clampf(demand, p._cruise * .71, minf(190., p._cruise * 1.3))
	speed = move_toward(speed, demand, 23. * dt)
	# Account for lateral and vertical travel as well as forward distance.
	var axis := _at(datum + 36.) - _at(datum - 36.)
	datum += speed * dt * minf(1., 72. / maxf(1., axis.length()))
	position = _at(datum)
	target = position
	var ahead := _at(datum + 48.)
	var behind := _at(datum - 48.)
	_frame = Basis.looking_at((ahead - behind).normalized())
	var curve := _frame.x.dot(ahead + behind - 2. * position) / (48. * 48.)
	var roll := clampf(atan(curve * speed * speed / 16.6), -1.12, 1.12)
	bank = move_toward(bank, roll, 1.58 * dt)
	basis = _frame * Basis(Vector3.BACK, -bank) * Basis(Vector3.RIGHT, .024)
	_stamp = p.clock
	_drive(dt, p._cruise, demand, -_frame.z.y)

func _occluded(origin: Vector3, distance: float) -> bool:
	var samples := ceili(distance / 16.)
	for i in range(1, samples):
		var at := origin.lerp(target, float(i) / samples)
		if _floor(at) > at.y:
			return true
	return false

func step(dt: float, readout: bool) -> void:
	if status != 0 or dt <= 0.:
		return
	var p = _game.pilot
	if not active:
		_plan(p)
		readout = true
	_fly(p, dt)
	var gap: Vector3 = target - p.actual
	var distance := gap.length()
	var direction := gap.normalized()
	var aim: float = p.heading.dot(direction)
	var behind := -_frame.z.dot(direction) > .35
	var in_range := distance >= NEAR and distance <= FAR
	if readout:
		_blocked = in_range and _occluded(p.actual, distance)
	good = in_range and behind and aim >= .92 and not p.stalling and not _blocked
	lost = lost + dt if distance > ESCAPE else 0.
	if good:
		var precision := clampf((aim - .92) / .08, 0., 1.)
		_signal = minf(CAPTURE, _signal + dt)
		_points += dt * (180. + 110. * precision + 48. * absf(bank))
		score = floori(_points)
		progress = _signal / CAPTURE
		if _signal >= CAPTURE:
			status = 1
			detail = "已捕获目标信号"
	elif lost >= GRACE:
		status = -1
		detail = "目标已逃逸"
	if readout or status != 0:
		_read(distance, behind, aim)

func _read(distance: float, behind: bool, aim: float) -> void:
	headline = "信号 %.1f / 18 秒" % _signal
	# Forecast heading change from the actual spline, including the turn
	# back into the valley. Hysteresis keeps the cue steady near level.
	var future := _at(datum + speed * 1.65) - _at(datum + speed * .9)
	var turn := _frame.x.dot(future.normalized())
	_turn = turn if absf(turn) > (.066 if turn * _turn > 0. else .114) else 0.
	if lost > 0.:
		cue = "目标即将逃逸    %.1f 秒" % maxf(0., GRACE - lost)
	elif distance < NEAR or not behind:
		cue = "减速，退回后方" if distance < NEAR or aim < 0. else "从后方接近"
	elif aim < .92 or _game.pilot.stalling:
		cue = "对准目标"
	elif distance > FAR:
		cue = "加速追赶"
	elif _blocked:
		cue = "避开遮挡"
	elif _turn != 0.:
		cue = "准备右转" if _turn > 0. else "准备左转"
	elif absf(future.y) > future.length() * .072:
		cue = "跟随爬升" if future.y > 0. else "跟随下降"
	else:
		cue = "保持跟踪"
