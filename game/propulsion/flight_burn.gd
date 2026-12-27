extends RefCounted

# A visual response to the two linked engines. No simulation variables are
# written here. All transients use the supplied flight clock, including replay.
const Abilities = preload("res://systems/abilities.gd")
const Design = preload("res://fleet/design.gd")
const IGNITION_TIME := [.49, .405, .56]
const DRY_M := [2.46, 3.14, 1.86]
# Mixing length beyond the dry core, before the engine's own thrust gain.
# The shielded mixer opens out into two much longer, low-temperature jets.
const REHEAT_M := [
	[3.61, 4.07, 4.39, 4.77, 5.14],
	[5.02, 5.56, 6.06, 6.47, 6.82, 7.34],
	[2.19, 2.57, 2.98, 3.45, 4.04, 4.69, 5.40],
]
# Cell length in metres across the nozzle throat/cone combinations.
const PITCH_M := [
	[1.49, 1.421, 1.353, 1.284, 1.219],
	[1.262, 1.201, 1.142, 1.089, 1.036, .986],
	[1.92, 1.775, 1.63, 1.507, 1.4, 1.32, 1.24],
]

var frame: int
var grade: int
var trim: float
var pitch_m: float
var stability: float
var power := Vector2.ZERO
var hot := Vector2.ZERO
var wet := 0.
var damage := 0.
var overload := 0.
var kick := 0.
var speed := 0.
var time := -1.
var stroke := Vector2.ZERO
var length_m := Vector2.ZERO
var steering := [Vector2.ZERO, Vector2.ZERO]
var mode := -1
var _ignition := -10.
var _last_wet := 0.
var _lever := 0.
var _spool := 0.
var _acceleration := 0.
var _boost := 0.
var _economy := 0.
var _mixing_m: float
var _rated: float

func _init(airframe: int, level: int) -> void:
	frame = airframe
	grade = clampi(level,1,Design.max_level(frame))
	trim = Design.trim(grade)
	var rows: Array = Design.catalog[frame].parts[0].levels
	_rated = float(rows[grade-1].stats[0].current) / float(rows[0].stats[0].current)
	stability = minf(.985,.12 + .76 * trim)
	pitch_m = PITCH_M[frame][grade - 1]
	_mixing_m = REHEAT_M[frame][grade - 1]

func reset() -> void:
	time = -1.
	_ignition = -10.
	_last_wet = 0.
	mode = -1
	kick = 0.
	_acceleration = 0.

func _misfire(t: float) -> float:
	if damage <= .0:
		return 1.
	if damage >= 1.:
		return 0.
	# Two non-harmonic beat periods open short, increasingly deep gaps in
	# the flame before the handling model orders a real left-channel trip.
	var beat := sin(t * 32.7 + .56 * sin(t * 16.1)) + .61 * cos(t * 51.16 + frame)
	var miss := smoothstep(1.24 - 1.65 * damage, 1.58 - .92 * damage, beat)
	return (1. - .27 * damage) * (1. - miss * smoothstep(.04, .79, damage))

func _vector(side: float, command: Vector4) -> Vector2:
	if frame != 2 or mode != Abilities.VECTOR:
		return Vector2.ZERO
	var roll := clampf(command.y * .46, -1., 1.)
	var load := clampf((command.z - 1.) * .24, -1., 1.)
	var pitch := load * .132 + side * roll * .086
	var yaw := side * (.059 + trim * .025) - clampf(command.w, -.25, .25) * .28
	return Vector2(pitch, yaw).limit_length(.183)

# fan = plume, N1, N2, actuator. thermal = burner, system heat, left
# hot-section distress, EGT. command = ability + 1, roll rate, g, rudder.
func sample(stamp: float, fan: Vector4, thermal: Vector4, phase_speed: float, command: Vector4) -> void:
	var dt := stamp - time
	var cut := time < 0. or dt < -.0001 or dt > .245
	if cut:
		reset()
		dt = 0.
	var last_mode := mode
	mode = roundi(command.x) - 1
	time = stamp
	var velocity := maxf(0., phase_speed)
	var surge := mode == Abilities.PULSE or mode == Abilities.OVERDRIVE
	var live := fan.x > .001
	wet = clampf(thermal.x, 0., 1.) if live else 0.
	damage = clampf(thermal.z, 0., 1.)
	var ignite := wet > .235 and _last_wet <= .235
	var passing := speed < 343. and velocity >= 343.
	if not cut and live and ((ignite and stamp - _ignition > .36) or (surge and last_mode != mode and wet > .15) or passing):
		_ignition = stamp
	_last_wet = wet
	var ignition_age := (stamp - _ignition) / float(IGNITION_TIME[frame])
	kick = smoothstep(0., .19, ignition_age) * (1. - smoothstep(.23, 1., ignition_age))
	# NF's pulsed injection releases smaller pressure fronts after initial
	# light-off. The KX holds its overdrive instead. The same envelope
	# clocks the thrust cone, wake, reflected light and wet sound layer.
	if mode == Abilities.PULSE and stamp - _ignition > .52 and _ignition >= 0.:
		var age := fposmod(stamp - _ignition, .814 - .119 * trim)
		kick = (.51 + .18 * trim) * wet * smoothstep(0., .089, age) * (1. - smoothstep(.12, .423, age))
	if not live:
		kick = 0.
	var spool_target := smoothstep(.545, 1., fan.z)
	if dt > .00001:
		var accel := clampf((velocity - speed) / (dt * 38.), -1., 1.)
		_acceleration = lerpf(_acceleration, accel, 1. - exp(-dt * 5.8))
	speed = velocity
	var fast := 1. if cut else 1. - exp(-dt * (8.5 + 2.4 * trim))
	_spool = lerpf(_spool, spool_target, fast)
	_boost = lerpf(_boost, float(surge), fast)
	var bypass := .43 if mode == Abilities.RECYCLE else float(mode == Abilities.ECONOMY)
	_economy = lerpf(_economy, bypass, fast)
	var load := smoothstep(.72, .988, thermal.y)
	var peak := maxf(load * smoothstep(.12, .96, wet), _boost * wet * (.66 if frame == 1 else .18))
	overload = lerpf(overload, peak, 1. if cut else 1. - exp(-dt * (8. if peak > overload else 3.55)))
	# Fuel shutoff is instantaneous. The metal and refractive wake still cool.
	power = Vector2(_misfire(stamp), 1.) * fan.x
	var temp := smoothstep(150., 865., thermal.w)
	var goal := .487 * temp + .204 * wet + .32 * overload + .045 * kick
	var demand := float(DRY_M[frame]) * (.24 + .76 * _spool)
	demand += _mixing_m * wet
	demand *= _rated * (1. + trim * .126) * (1. - .16 * _economy)
	demand *= 1. + .086 * _acceleration + .043 * smoothstep(174., 317., speed)
	demand *= 1. + (kick * (.16 + .055 * trim) + .052 * overload + _boost * (.217 if frame == 1 else .125)) * (.24 + .76 * wet)
	_lever = lerpf(_lever, demand, 1. if cut else 1. - exp(-dt * (18. if demand > _lever else 8.4)))
	for i in 2:
		var side := i * 2. - 1.
		var strength := power[i] / maxf(.001, fan.x)
		var burn := goal * (.4 + .6 * strength) if live and (i == 1 or damage < 1.) else 0.
		var response := 3.36 if burn > hot[i] else .66 + trim * .33
		hot[i] = lerpf(hot[i], clampf(burn, 0., 1.), 1. if cut else 1. - exp(-dt * response))
		var actuator := fan.w
		if i == 0:
			actuator = lerpf(fan.w, .044, damage * damage)
		stroke[i] = lerpf(stroke[i], actuator, 1. if cut else 1. - exp(-dt * (22. + trim * 4.)))
		var goal_vector := _vector(side, command) * strength
		steering[i] = steering[i].lerp(goal_vector, fast)
		var hz: float = [23.13, 36.38, 16.44][frame]
		var beat := .623 * sin(hz * stamp + side) + .377 * sin(stamp * (hz * .627) + side * 2.38)
		var ripple := 1. + beat * (.019 + .117 * overload + .029 * kick) * (1. - trim * .47)
		var span := _lever * ripple * sqrt(strength)
		# A soft shoulder preserves shock motion at the top of overdrive.
		if span > 16.2: span = 16.2 + 1.3 * (1. - exp((16.2 - span) / 1.3))
		length_m[i] = span if live else 0.
