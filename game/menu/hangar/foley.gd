extends Node3D

## Only the in-bay machinery is audible here. Payment, cursor and confirmation
## sounds belong to the menu. No extra global buses, effects or timers survive
## the preview. Coordinates are in the same metres as the display aircraft.
const CATCH = preload("res://menu/hangar/foley/catch.wav")
const CARRIAGE = preload("res://menu/hangar/foley/traverse.wav")
const SEAT = preload("res://menu/hangar/foley/seat.wav")
const VENT = preload("res://menu/hangar/foley/vent.wav")
const RELAY = preload("res://menu/hangar/foley/relay.wav")
const PING = preload("res://menu/hangar/foley/return.wav")
const BIT = preload("res://menu/hangar/foley/test.wav")
const SWEEP = preload("res://menu/hangar/foley/sweep.wav")
const HYDRAULIC = preload("res://sounds/hydraulic.ogg")
const IGNITION = preload("res://sounds/Lightoff.ogg")
# Trim per assembly, before the user-controlled Effects bus. Keep fine
# electrical cues distinct under the score without boosting the entire bus.
const TRIM = [1.22, 1.15, 1.15, 1.39, 1.58, 1.53, 1.1, 2.3]
const LOOPS = {
	&"pump": preload("res://menu/hangar/foley/fuel.wav"),
	&"motor": preload("res://menu/hangar/foley/servo.wav"),
	&"shaft": preload("res://propulsion/rotor.ogg"),
	&"compressor": preload("res://sounds/turbine.ogg"),
	&"exhaust": preload("res://propulsion/jet.ogg"),
	&"burner": preload("res://propulsion/roar.ogg"),
	&"plume": preload("res://sounds/Plume.ogg"),
	&"buffet": preload("res://sounds/vibration.ogg"),
	&"air": preload("res://sounds/airstream.ogg"),
	&"slip": preload("res://sounds/Slip.ogg"),
}

class Layer:
	var player: AudioStreamPlayer3D
	var target := 0.0
	var pitch := 1.0
	var gain := 0.0

var _layers: Dictionary = {}
var _shots: Array[AudioStreamPlayer3D] = []
var _cursor := 0
var _frame := 0
var _previous_slot := -1
var _previous_power := 0.0
var _previous_time := 0.0
var _rpm := 0.0
var _running := false
var _pitch := 1.0
var _focused := true

func setup(frame: int) -> void:
	_frame = frame
	for key in LOOPS:
		var layer := Layer.new()
		layer.player = _source()
		# These files are also used by the flight and test stand. Never
		# change loop flags on an imported or globally cached stream.
		var stream: AudioStream = LOOPS[key].duplicate()
		if stream is AudioStreamWAV:
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
		elif stream is AudioStreamOggVorbis:
			stream.loop = true
		layer.player.stream = stream
		_layers[key] = layer
	for i in 6:
		_shots.append(_source())

func _source() -> AudioStreamPlayer3D:
	var voice := AudioStreamPlayer3D.new()
	voice.bus = &"Effects"
	# Keep a 4 m macro shot and a 50 m establishing shot intelligible.
	# max_distance retains a gentle linear falloff while orbit changes pan.
	voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	voice.max_distance = 116.0
	voice.panning_strength = 1.25
	voice.volume_db = -80.0
	add_child(voice)
	return voice

func _strike(sound: AudioStream, at: Vector3, gain: float, pitch: float) -> void:
	var player := _shots[_cursor]
	_cursor = (_cursor + 1) % _shots.size()
	player.stop()
	player.stream = sound
	player.position = at
	player.pitch_scale = pitch * _pitch
	player.volume_db = linear_to_db(gain * TRIM[_previous_slot])
	player.set_meta(&"part", _previous_slot)
	player.play()

func _run(key: StringName, at: Vector3, gain: float, pitch: float) -> void:
	var layer: Layer = _layers[key]
	layer.target = gain * TRIM[_previous_slot]
	layer.pitch = pitch * _pitch
	layer.player.position = at

func _mix(dt: float, slot: int) -> void:
	for player in _shots:
		if player.playing and player.get_meta(&"part", -1) != slot:
			player.volume_db -= 380.0 * dt
			if player.volume_db < -65.0:
				player.stop()
	for key in _layers:
		var layer: Layer = _layers[key]
		if layer.gain == 0.0 and layer.target == 0.0:
			continue
		var player := layer.player
		var speed := 18.0 if layer.target > layer.gain else 12.0
		if slot < 0:
			speed = 30.0
		layer.gain = lerpf(layer.gain, layer.target, 1.0 - exp(-speed * dt))
		if layer.gain < 0.0002 and layer.target < 0.0002:
			player.stop()
			layer.gain = 0.0
		else:
			player.volume_db = linear_to_db(maxf(0.00001, layer.gain))
			if not player.playing:
				player.pitch_scale = layer.pitch
				player.play()
			else:
				player.pitch_scale = lerpf(player.pitch_scale, layer.pitch, 1.0 - exp(-dt * 12.0))
		layer.target = 0.0

func _up(value: float, threshold: float) -> bool:
	return _previous_power < threshold and value >= threshold

func _down(value: float, threshold: float) -> bool:
	return _previous_power >= threshold and value < threshold

func _engine(dt: float, power: float, grade: float) -> void:
	if power > 0.01:
		_running = true
	if not _running:
		return
	var camera := get_viewport().get_camera_3d()
	var rear := 0.5
	if camera:
		rear += 0.5 * (camera.global_position - Vector3(0, 0, 3)).normalized().z
	var demand := 0.105 + 0.895 * sqrt(power)
	var response := 7.5 + 2.3 * grade if demand > _rpm else 2.1 + 0.35 * grade
	_rpm = lerpf(_rpm, demand, 1.0 - exp(-response * dt))
	var dry := smoothstep(0.09, 0.62, power)
	var hot := smoothstep(0.57, 0.79, power)
	var peak := smoothstep(0.84, 0.98, power)
	var intake: float = (1.28 - 0.58 * rear) * [1.0, 1.13, 0.86][_frame]
	var aft: float = (0.64 + 0.63 * rear) * [1.0, 1.08, 0.81][_frame]
	if _up(power, 0.135):
		_strike(IGNITION, Vector3(0, 0, 4.8), 0.16, 0.91)
	if _up(power, 0.60):
		_strike(HYDRAULIC, Vector3(-1.47, 0, 5.3), 0.095, 0.86)
	if _down(power, 0.19):
		_strike(VENT, Vector3(1.47, 0, 5.0), 0.39, 0.68)
	# Independent sources avoid duplicating a mono loop in phase on both
	# shafts. The near compressor takes over when the lens passes the lip.
	_run(&"shaft", Vector3(-1.47, 0, 2.7), intake * 0.092 * _rpm, 0.56 + 0.56 * _rpm)
	_run(&"compressor", Vector3(1.47, 0, 1.5), intake * 0.081 * _rpm, 0.61 + 0.59 * _rpm)
	_run(&"exhaust", Vector3(-1.47, 0, 5.75), aft * (0.18 * dry + 0.02 * hot), 0.71 + 0.43 * _rpm)
	_run(&"plume", Vector3(1.47, 0, 6.05), aft * (0.058 * dry + 0.051 * hot), 0.79 + 0.3 * power)
	_run(&"burner", Vector3(0, 0, 6.5), aft * (0.135 * hot + 0.064 * peak), 0.88 + 0.16 * hot + 0.06 * peak)
	_run(&"buffet", Vector3(0, 0, 3.0), peak * (0.078 - 0.017 * grade), 0.91 + 0.07 * peak)

func _aero(slot: int, level: int, power: float, cycle: float, at: Vector3) -> void:
	var wing := slot == 2
	var span: float = [4.9, 4.25, 7.65][_frame] if wing else [2.8, 2.4, 8.7][_frame]
	var left := Vector3(-span, at.y, at.z)
	var right := Vector3(span, at.y, at.z)
	var phase: float = cycle * ([2.45, 3.05, 2.14][_frame] + 0.1 * (level - 1))
	var speed := absf(cos(phase + (0.2 if wing else 0.55)))
	var move := smoothstep(0.0, 0.12, power) * (0.24 + 0.76 * speed)
	var vortex := smoothstep(0.64, 1.0, power)
	if _up(power, 0.045):
		_strike(CATCH if wing else HYDRAULIC, left, 0.29 if wing else 0.14, 0.77 if wing else 1.05)
	if wing and _frame == 0 and _up(power, 0.19):
		_strike(CARRIAGE, right, 0.11, 1.07)
	if wing and _up(power, 0.53):
		_strike(VENT, left, 0.38, 0.84)
	if _down(power, 0.075):
		_strike(SEAT, right, 0.22, 0.86 if wing else 1.18)
	_run(&"motor", left, move * (0.097 if wing else 0.13), 0.65 + 0.32 * speed)
	_run(&"buffet", right, move * (0.056 if _frame == 2 else 0.029), 0.87 + 0.21 * speed)
	_run(&"slip", left, 0.135 * vortex, 0.62 + 0.31 * power)
	_run(&"air", right, 0.073 * vortex, 0.7 + 0.26 * power)

func _service(slot: int, power: float, cycle: float, at: Vector3) -> void:
	var fuel := slot == 6
	if _up(power, 0.055):
		_strike(CATCH, at, 0.38, 1.04 if fuel else 0.72)
	if _up(power, 0.24):
		_strike(VENT if fuel else HYDRAULIC, at, 0.4 if fuel else 0.112, 0.85 if fuel else 0.74)
	if _down(power, 0.07):
		_strike(SEAT, at, 0.36, 0.91 if fuel else 0.76)
	if fuel:
		if _up(power, 0.43):
			_strike(RELAY, at, 0.45, 1.29)
		if _down(power, 0.34):
			_strike(VENT, at, 0.35, 0.72)
		var flow := smoothstep(0.48, 0.74, power)
		var pressure := smoothstep(0.74, 1.0, power)
		var ripple := 0.019 * sin(cycle * 4.3) + 0.013 * sin(cycle * 2.8)
		var shoulder := 1.47 if at.x >= 0.0 else -1.47
		_run(&"pump", Vector3(shoulder, at.y, at.z), 0.25 * flow, 0.86 + 0.13 * flow + 0.14 * pressure + ripple)
		_run(&"motor", Vector3(-shoulder, at.y, at.z), 0.075 * flow, 0.75 + 0.28 * pressure)
	else:
		var fan := smoothstep(0.48, 0.71, power)
		var stress := smoothstep(0.75, 1.0, power)
		_run(&"shaft", at, 0.067 * fan, 0.64 + 0.37 * fan)
		_run(&"air", at, 0.034 * fan, 0.67 + 0.15 * fan)
		_run(&"buffet", at, 0.057 * stress, 1.01 + 0.18 * stress)

func _instruments(slot: int, power: float, at: Vector3) -> void:
	var radar := slot == 5
	# The radome's slide is on the right side of the flange. The canopy
	# cylinders sit aft of the breaker panel, so the orbit moves the sound
	# image from the canopy rail to the powered-up instruments.
	var pin := Vector3(0.73, 0.01, -5.68) if radar else Vector3(-0.64, 0.81, -1.52)
	var panel := Vector3(0, 0.05, -5.80) if radar else Vector3(0, 0.75, -3.73)
	if _up(power, 0.04):
		_strike(CATCH, pin, 0.34, 0.85 if radar else 1.08)
	if _up(power, 0.09):
		_strike(VENT if radar else HYDRAULIC, pin, 0.28 if radar else 0.093, 0.72 if radar else 0.83)
	if _up(power, 0.30):
		_strike(RELAY, panel, 0.52, 0.88 if radar else 1.0)
	if _up(power, 0.54):
		_strike(PING if radar else SWEEP, panel, 0.078 if radar else 0.084, 0.72 if radar else 1.12)
	if _up(power, 0.86):
		_strike(PING if radar else BIT, panel, 0.105, 1.04)
	if _down(power, 0.06):
		_strike(SEAT, pin, 0.31, 0.89 if radar else 1.15)
	var live := smoothstep(0.26, 0.43, power)
	var slide := smoothstep(0.04, 0.10, power) * (1.0 - smoothstep(0.18, 0.26, power))
	_run(&"motor", pin, (0.071 if radar else 0.033) * live + 0.13 * slide, 0.74 + 0.28 * power + 0.29 * slide)
	_run(&"slip", at, 0.03 * live, 0.73 if radar else 0.64)

func _coating(power: float, cycle: float, grade: float, at: Vector3) -> void:
	# Match the film's actual 1.25 s round trip. Better absorbers return
	# less energy. Hold tests remain phase locked even at low frame rates.
	if floori((cycle - 0.09) / 1.25) > floori((_previous_time - 0.09) / 1.25):
		_strike(SWEEP, at + Vector3(-3.6, 1.2, 0), 0.046 + 0.036 * power, 0.89)
	if power > 0.30 and floori((cycle - 0.65) / 1.25) > floori((_previous_time - 0.65) / 1.25):
		var reflection := 1.0 - 0.67 * grade * smoothstep(0.45, 0.76, power)
		_strike(PING, at + Vector3(2.1, 0.3, 0), 0.08 * reflection, 0.66 + 0.08 * power)
	_run(&"motor", at, 0.032 * power, 0.76 + 0.28 * power)

func mix_step(dt: float, slot: int, level: int, activity: float, power: float,
		cycle: float, charge: float, fitting: float, anchor: Vector3) -> void:
	if not _focused or Profile.muted or Profile.fx_level <= 0 or charge > 0.0 or fitting >= 0.0 or slot >= 8:
		slot = -1
	if slot != _previous_slot:
		# Re-enabling audio mid-test must not replay every crossed event.
		_previous_power = power if cycle > 0.21 else 0.0
		_previous_time = cycle if cycle > 0.21 else 0.0
		_rpm = 0.0
		_running = false
		_previous_slot = slot
	if cycle < _previous_time:
		_previous_time = 0.0
	var grade := clampf((level - 1) * 0.25, 0.0, 1.0)
	_pitch = [0.98, 1.085, 0.896][_frame] * (1.0 + 0.045 * grade)
	# Power already includes the presentation's envelope. In particular,
	# do not multiply it twice on an aborted demonstration.
	if slot == 0:
		_engine(dt, power, grade)
	elif activity > 0.0 or _previous_power > 0.0:
		match slot:
			1, 2: _aero(slot, level, power, cycle, anchor)
			3, 6: _service(slot, power, cycle, anchor)
			4, 5: _instruments(slot, power, anchor)
			7: _coating(power, cycle, grade, anchor)
	_mix(dt, slot)
	_previous_time = cycle
	_previous_power = power

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_focused = false
		_stop()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_focused = true

func _stop() -> void:
	for player in _shots:
		player.stop()
	for key in _layers:
		var layer: Layer = _layers[key]
		layer.player.stop()
		layer.target = 0.0
		layer.gain = 0.0

func _exit_tree() -> void:
	_stop()
