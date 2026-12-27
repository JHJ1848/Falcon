extends Node
## Sound for the silent canyon.ogv montage. The aircraft in the film is
## independent of the player's fleet. Follow the video clock, including
## pauses and loops, rather than running another timeline.

# Seconds, visible reheat, rear exposure, air rush. Changes within a shot
# follow the nozzles and bridge passes. No mission beeps in the background.
const SHOTS := [
	Vector4(0.00, 0.84, 0.84, 0.60), # coast
	Vector4(3.40, 0.00, 0.76, 0.45), # desert bridge
	Vector4(5.00, 0.00, 0.88, 0.98),
	Vector4(5.65, 0.34, 0.68, 0.59),
	Vector4(6.60, 0.00, 0.25, 0.38), # snowy hillside, side view
	Vector4(9.60, 1.00, 1.00, 1.00), # close chase
	Vector4(11.10, 0.00, 0.16, 0.90), # reverse angle
	Vector4(12.60, 0.75, 0.81, 0.62),
	Vector4(13.25, 0.00, 0.70, 0.45),
	Vector4(15.90, 0.00, 0.12, 0.32), # low side pass
	Vector4(19.23, 0.00, 0.59, 0.45),
	Vector4(20.90, 0.76, 0.80, 0.74),
	Vector4(22.45, 0.00, 0.63, 0.58),
	Vector4(22.73, 0.83, 0.92, 0.72), # return to the bay
	Vector4(23.95, 0.00, 0.83, 0.96),
	Vector4(24.58, 0.00, 0.63, 0.49),
]

var exhaust: AudioStreamPlayer
var compressor: AudioStreamPlayer
var plume: AudioStreamPlayer
var wind: AudioStreamPlayer
var _fade := 0.0
var _playhead := 0.0

func _ready() -> void:
	exhaust = _loop(preload("res://propulsion/jet.ogg"))
	compressor = _loop(preload("res://sounds/turbine.ogg"))
	plume = _loop(preload("res://sounds/Plume.ogg"))
	wind = _loop(preload("res://sounds/airstream.ogg"))

func _loop(clip: AudioStreamOggVorbis) -> AudioStreamPlayer:
	var voice := AudioStreamPlayer.new()
	voice.bus = &"Effects"
	# The flight mixer and the hangar use these same imported resources.
	voice.stream = clip.duplicate()
	voice.stream.loop = true
	voice.volume_db = -80.
	add_child(voice)
	return voice

func _mix(voice: AudioStreamPlayer, gain: float, pitch: float, blend: float) -> void:
	if gain == 0. and not voice.playing:return
	var level := lerpf(voice.volume_linear, gain, blend)
	if gain == 0. and level < 0.0003:
		voice.stop()
		voice.volume_db = -80.
		return
	voice.volume_linear = level
	voice.pitch_scale = lerpf(voice.pitch_scale, pitch, blend) if voice.playing else pitch
	# Re-enter a loop at the current shot, not always on the first gust.
	if not voice.playing:voice.play(fposmod(_playhead * pitch, voice.stream.get_length()))

func mix(dt: float, playhead: float, active: bool, behind_panel: bool) -> void:
	if not active and _fade == 0.0:return
	_playhead = playhead
	# Make room for the return stroke when the operator browses pages quickly.
	_fade = move_toward(_fade, 1.0 if active else 0.0, minf(dt, 0.05) * (2.7 if active else 8.0))
	var shot: Vector4 = SHOTS[0]
	for mark: Vector4 in SHOTS:
		if mark.x > playhead:break
		shot = mark
	var heat := shot.y
	var rear := shot.z
	var air := shot.w
	var gain := smoothstep(0.0, 1.0, _fade) * (0.40 if behind_panel else 1.0)
	var blend := 1.0 - exp(-dt * (7.0 if active else 36.0))
	_mix(exhaust, gain * (0.052 + 0.047*rear + 0.025*heat), 0.87 + 0.16*heat, blend)
	_mix(compressor, gain * (0.051 - 0.024*rear + 0.005*heat), 0.90 + 0.14*heat, blend)
	_mix(plume, gain * 0.056 * heat * rear, 0.90 + 0.10*heat, blend)
	_mix(wind, gain * (0.010 + 0.018*air), 0.81 + 0.20*air, blend)
	if _fade == 0.0:stop()

func stop() -> void:
	for voice in [exhaust, compressor, plume, wind]:
		if voice:
			voice.stop()
			voice.volume_db = -80.
	_fade = 0.0
