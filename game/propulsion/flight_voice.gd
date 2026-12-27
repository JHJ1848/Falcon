extends RefCounted

## The four recorded stems stay centred in the player's mix. Two small
## spatial sources add fan orders that track the actual left/right nacelles.
## All players join the original arrays used by pause, replay and shutdown.
const LIGHTOFF := preload("res://sounds/Lightoff.ogg")
const BLEED := preload("res://menu/hangar/foley/vent.wav")
const LEFT := Vector3(-1.468, 0.0, 2.95)
const RIGHT := Vector3(1.468, 0.0, 2.95)
# Rotor / compressor / dry jet / reheat. AX-72A has the broad midrange,
# AX-91R the fastest compressor and AX-80S a subdued high bypass note.
const BALANCE := [
	Vector4(1.04, 0.95, 1.03, 1.0),
	Vector4(0.92, 1.17, 1.12, 1.11),
	Vector4(1.13, 0.63, 0.78, 0.86)
]
const RATIO := [
	Vector4(0.99, 0.94, 1.00, 0.97),
	Vector4(1.12, 1.10, 1.09, 1.15),
	Vector4(0.85, 0.78, 0.88, 0.82)
]
var _mixer
var _port: AudioStreamPlayer3D
var _starboard: AudioStreamPlayer3D
var _igniter: AudioStreamPlayer3D
var _bleed: AudioStreamPlayer3D
var _frame := -1
var _level := 0
var _grade := 0.0
var _engine_id := 0
var _temperature := 0.0
var _damage := 0.0
var _kick := 0.0
var _speed := 0.0
var _previous_speed := 0.0
var _accel := 0.0
var _lost := 0.0
var _phase := 0.0
var _firing := false
var _running := false
var _fault := false
var _relight := 0.0

func bind(mixer) -> void:
	_mixer = mixer
	_port = _source(mixer.players)
	_starboard = _source(mixer.players)
	_igniter = _source(mixer.effects)
	_igniter.stream = LIGHTOFF
	_bleed = _source(mixer.effects)
	_bleed.stream = BLEED

func _source(group: Array) -> AudioStreamPlayer3D:
	var voice := AudioStreamPlayer3D.new()
	voice.bus = &"Effects"
	voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	voice.max_distance = 126.0
	voice.panning_strength = 1.6
	voice.volume_db = -90.0
	_mixer.add_child(voice)
	group.append(voice)
	return voice

func configure(frame: int, level: int) -> void:
	frame = clampi(frame, 0, 2)
	level = clampi(level, 1, preload("res://fleet/design.gd").max_level(frame))
	if _frame == frame and _level == level:
		return
	_frame = frame
	_level = level
	_grade = preload("res://fleet/design.gd").trim(level)
	_engine_id = 0
	_port.stream = _fan_orders()
	_starboard.stream = _port.stream

func _fan_orders() -> AudioStreamWAV:
	# One 8 KiB mono pressure cycle for the pair, built only on a change
	# of equipment. Integer turns and modulation orders close the seam.
	# At nominal RPM the fundamentals are 88, 112 and 76 Hz respectively.
	const COUNT := 4096
	var data := PackedByteArray()
	data.resize(COUNT * 2)
	var turns: float = [22.0, 28.0, 19.0][_frame]
	var vanes: float = [9.0, 11.0, 7.0][_frame]
	var edge: float = [0.143, 0.182, 0.076][_frame]
	var grain := 0.093 - 0.06 * _grade
	for i in COUNT:
		var u := TAU * float(i) / COUNT
		var angle := turns * u + grain * (sin(3.0 * u) + 0.35 * sin(7.0 * u))
		var wave := (0.31 + 0.065 * _grade) * sin(angle)
		wave += 0.17 * sin(2.0 * angle + 0.24 * sin(u)) + grain * sin(3.0 * angle - 2.0 * u)
		wave += edge * sin(vanes * angle + 0.48 * sin(2.0 * angle))
		wave += grain * 0.62 * sin((vanes + 1.0) * angle + 5.0 * u)
		data.encode_s16(i * 2, roundi(wave * 32767.0))
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = 16384
	sound.data = data
	sound.loop_mode = AudioStreamWAV.LOOP_FORWARD
	sound.loop_end = COUNT
	return sound

func sample(heat: float, damage: float, kick: float, speed: float) -> void:
	_temperature = clampf(heat, 0.0, 1.0)
	_damage = clampf(damage, 0.0, 1.0)
	_kick = clampf(kick, 0.0, 1.0)
	_speed = maxf(speed, 0.0)

func _mounts(ship: Node3D) -> void:
	var pose := ship.global_transform
	_port.global_position = pose * LEFT
	_starboard.global_position = pose * RIGHT
	_bleed.global_position = pose * Vector3(-1.468, 0.1, 4.8)
	_igniter.global_position = pose * Vector3(0.75 * _lost, 0.0, 5.8)

func _reset(id: int) -> void:
	_engine_id = id
	_previous_speed = _speed
	_accel = 0.0
	_lost = _damage
	_fault = _lost > 0.5
	_running = false
	_firing = false
	_relight = 0.0
	_phase = 0.0
	_igniter.stop()
	_bleed.stop()

func _strike(player: AudioStreamPlayer3D, gain: float, pitch: float) -> void:
	if gain > 0.0002:
		player.volume_db = linear_to_db(gain)
		player.pitch_scale = pitch
		player.play()

func _events(dt: float, running: bool, hot: float, master: float, tone: float) -> void:
	# A requested boost can be denied or still spooling. Only a real
	# combustion transition may fire the one-shot, including in Classic.
	_relight = maxf(0.0, _relight - dt)
	if not _firing and hot >= 0.065 and _relight == 0.0:
		_strike(_igniter, master * (0.56 + 0.072 * _grade) * (1.0 - 0.36 * _lost), tone)
		_relight = 0.82
	if (not _fault and _damage >= 0.52) or (_running and not running):
		_strike(_bleed, master * 0.72, 0.66 * tone)
	_fault = _damage > 0.35 if _fault else _damage >= 0.52
	_firing = hot > 0.025 if _firing else hot >= 0.065
	_running = running
	if master <= 0.0 or not running:
		for voice in [_igniter, _bleed]:
			if voice.playing and (master <= 0.0 or voice == _igniter):
				voice.volume_db -= 230.0 * dt
				if voice.volume_db < -70.0:
					voice.stop()

func _loop(voice, gain: float, pitch: float, blend: float) -> void:
	if gain < 0.0001 and not voice.playing:
		return
	var next := lerpf(db_to_linear(voice.volume_db), gain, blend)
	if next < 0.0001 and gain < 0.0001:
		voice.stop()
		voice.volume_db = -90.0
		return
	voice.volume_db = linear_to_db(maxf(0.00001, next))
	if not voice.playing:
		voice.pitch_scale = pitch
		voice.play()
	else:
		voice.pitch_scale = lerpf(voice.pitch_scale, pitch, blend)

func drive(engine, dt: float, side: float, master: float) -> void:
	var game = _mixer.get_parent()
	if _engine_id != engine.get_instance_id():
		_reset(engine.get_instance_id())
	_mounts(game.ship)
	var rate := (_speed - _previous_speed) / maxf(0.001, dt)
	_previous_speed = _speed
	_accel = lerpf(_accel, clampf(rate / 63.0, -1.0, 1.0), 1.0 - exp(-dt * 6.5))
	_lost = lerpf(_lost, _damage, 1.0 - exp(-dt * 5.9))
	var lp := clampf(engine.n1, 0.0, 1.0)
	var hp := clampf(engine.n2, 0.0, 1.0)
	var running: bool = engine.enabled and engine.fuel_kg > 0.0
	var hot := clampf(engine.burner, 0.0, 1.0) if running else 0.0
	var thrust := clampf(engine.thrust / maxf(1.0, engine.data.wet_kN), 0.0, 1.24) if running else 0.0
	var overload := maxf(smoothstep(0.72, 0.98, _temperature), smoothstep(1.0, 1.13, thrust))
	var load_g := smoothstep(3.5, 7.0, absf(game.pilot.gforce))
	var rush := smoothstep(64.0, 315.0, _speed)
	var surge := _kick * smoothstep(0.015, 0.32, hot)
	var attack := maxf(0.0, _accel) * lp
	var front := 1.0 - 0.33 * side
	var aft := 1.0 + 0.28 * side
	var pair := master * (1.0 - 0.38 * _lost)
	var ratio: Vector4 = RATIO[_frame]
	ratio.y*=_mixer.relay_pitch
	ratio.w*=1.0-(_mixer.relay_pitch-1.0)*.69
	var color: Vector4 = BALANCE[_frame]
	var blend := 1.0 - exp(-dt * (14.0 + 6.5 * _grade))
	_phase = fposmod(_phase + dt * (19.0 + 11.0 * lp + 4.0 * rush), TAU * 3.0)
	var pulse := sin(_phase) * (0.025 + 0.070 * overload + 0.027 * load_g) * (1.0 - 0.31 * _grade)
	var tone := 1.0 + 0.041 * _grade + 0.047 * _accel + 0.024 * rush
	_events(dt, running, hot, master, ratio.w * (0.98 + 0.06 * _grade))
	# The shafts coast after fuel exhaustion. Exhaust and reheat do not.
	var rotor := lp * (0.237 + 0.070 * lp + 0.036 * attack + 0.032 * load_g)
	var whine := hp * (0.085 + 0.075 * hp + 0.056 * attack + 0.02 * surge)
	var jet := thrust * (0.19 + 0.23 * thrust + 0.04 * rush + 0.045 * attack)
	var roar := 0.066 * thrust + hot * (0.325 + 0.06 * overload + 0.042 * _grade) + 0.14 * surge
	var stems: Array = _mixer.players
	_loop(stems[0], pair * front * color.x * rotor, ratio.x * (0.62 + 0.57 * lp) * tone, blend)
	_loop(stems[1], pair * front * color.y * whine, ratio.y * (0.59 + 0.60 * hp) * tone, blend)
	_loop(stems[2], pair * aft * color.z * jet, ratio.z * (0.73 + 0.31 * lp + 0.058 * surge) * tone, blend)
	_loop(stems[3], pair * aft * color.w * roar * (1.0 + pulse), ratio.w * (0.75 + 0.28 * hot + 0.065 * overload) * tone, blend)
	var shaft := master * lp * (0.152 + 0.053 * hot + 0.041 * load_g + 0.052 * surge)
	var rpm := (0.42 + 0.66 * lp + 0.046 * hot) * tone
	# Damage removes only the port orders. A short irregular pressure
	# collapse precedes the silence, the starboard shaft keeps its RPM.
	var flutter := 1.0 + 0.29 * _lost * sin(_phase * 2.0 / 3.0)
	_loop(_port, shaft * (1.0 - _lost) * flutter, rpm * (1.0 - 0.57 * _lost), blend)
	_loop(_starboard, shaft, rpm * (1.009 - 0.006 * _grade), blend)
