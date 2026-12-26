extends Node
## Persists across the menu's rebuilt controls. Only the demonstration in the
## aircraft viewport uses 3D sources. These are the operator's desk and tools.
const PAGES := ["bay", "look", "fleet", "buy", "liveries"]
const ENTER = preload("res://sounds/hangar/Enter.wav")
const LIST = preload("res://sounds/hangar/List.wav")
const BACK = preload("res://sounds/hangar/Back.wav")
const FOCUS = preload("res://sounds/hangar/Focus.wav")
const AIRFRAME = preload("res://sounds/hangar/Airframe.wav")
const AUTHORIZE = preload("res://sounds/hangar/Authorize.wav")
const DELIVERY = preload("res://sounds/hangar/Delivery.wav")
const HARDWARE = preload("res://sounds/hangar/Hardware.wav")
const SOFTWARE = preload("res://sounds/hangar/Software.wav")
const AUTO = preload("res://sounds/hangar/Auto.wav")
const MANUAL = preload("res://sounds/hangar/Manual.wav")
const STAGE = preload("res://sounds/hangar/Stage.wav")
const SWATCH = preload("res://sounds/hangar/Swatch.wav")
const PAINT = preload("res://sounds/hangar/Paint.wav")
const BLOCKED = preload("res://sounds/hangar/Blocked.wav")
const RELEASE = preload("res://sounds/hangar/Release.wav")
const UPLOAD = preload("res://sounds/hangar/Upload.wav")
const VERIFIED = preload("res://sounds/hangar/Verified.wav")
const MODULE := [
	preload("res://sounds/hangar/Module.wav"),
	preload("res://sounds/hangar/Terrain.wav"),
	preload("res://sounds/hangar/Sequence.wav"),
	preload("res://sounds/hangar/Recovery.wav"),
]
const MODULE_DB := [-16., -14., -14., -18.5]
const DETENT = preload("res://sounds/hangar/Detent.wav")
const TRIM = preload("res://sounds/hangar/Trim.wav")
const CONTACT = preload("res://sounds/hangar/Contact.wav")
const COUPLE = preload("res://sounds/hangar/Couple.wav")
const CLAMPS = preload("res://sounds/hangar/Clamps.wav")
const BRACE = preload("res://sounds/hangar/Brace.wav")
const SCAN = preload("res://sounds/hangar/Scan.wav")
const SELECT := [DETENT, TRIM, CLAMPS, BRACE, CONTACT, SCAN, COUPLE, SWATCH]
const SELECT_DB := [-17.5, -17.5, -14., -16., -17.5, -15., -16., -17.]
const SELECT_PITCH := [0.90, 1.12, 1., 1., 0.93, 1., 0.97, 0.89]
const CALIBRATE = preload("res://sounds/hangar/Calibrate.wav")
const RECONNECT = preload("res://sounds/hangar/Reconnect.wav")
const DRUM = preload("res://sounds/hangar/Drum.wav")
const STYLE := [
	preload("res://sounds/hangar/Flare.wav"),
	preload("res://sounds/hangar/Panel.wav"),
	preload("res://sounds/hangar/Stamp.wav"),
]
const RACK := [DETENT, TRIM, COUPLE, MODULE[2], MODULE[3]]
# Two alternatives for each of the five calibration stations. Returning
# to stock has the same short return stroke on every selector.
const MAP_SELECT := [
	[STAGE, CONTACT],
	[CLAMPS, BRACE],
	[CONTACT, DETENT],
	[MODULE[3], MODULE[0]],
	[MODULE[2], SCAN],
]

# The reversible lead-in has no lock or confirmation. Both arrays follow
# catalog order, including the third aircraft's control surfaces in slot 1.
const PREPARE := [
	preload("res://sounds/hangar/Tension.wav"),
	preload("res://sounds/hangar/Actuate.wav"),
	preload("res://sounds/hangar/Lift.wav"),
	preload("res://sounds/hangar/Torque.wav"),
	preload("res://sounds/hangar/Cabin.wav"),
	preload("res://sounds/hangar/Power.wav"),
	preload("res://sounds/hangar/Prime.wav"),
	preload("res://sounds/hangar/Purge.wav"),
]
const PREPARE_DB := [-14., -15.5, -15., -17., -16.5, -16.5, -16., -17.]

# Each performance has its own extraction, replacement at
# 42% and lock at 80% of the 2.15 s fit. Keep the playback rate at unity.
const INSTALL := [
	preload("res://sounds/hangar/Nozzle.wav"),
	preload("res://sounds/hangar/Hinge.wav"),
	preload("res://sounds/hangar/Wing.wav"),
	preload("res://sounds/hangar/Frame.wav"),
	preload("res://sounds/hangar/Canopy.wav"),
	preload("res://sounds/hangar/Sensor.wav"),
	preload("res://sounds/hangar/Fuel.wav"),
	preload("res://sounds/hangar/Coating.wav"),
]
const FIT_DB := [-13.5, -14.0, -14.5, -14.5, -13.0, -10.5, -15.0, -14.0]
var _desk: AudioStreamPlayer
var _drive: AudioStreamPlayer
var _fit: AudioStreamPlayer
var _fade: Tween
var _holding := false
var _focused := true
var _last_blocked := -300

func _ready() -> void:
	_desk = _voice()
	_drive = _voice()
	_fit = _voice()

func _voice() -> AudioStreamPlayer:
	var voice := AudioStreamPlayer.new()
	voice.bus = &"Effects"
	add_child(voice)
	return voice

func _audible() -> bool:
	return _focused and not Profile.muted and Profile.fx_level > 0 and not ScoreAudio.cinema

func _play(voice: AudioStreamPlayer, sound: AudioStream, db: float, rate := 1.0) -> void:
	if not _audible():return
	voice.stop()
	voice.stream = sound
	voice.pitch_scale = rate
	voice.volume_db = db
	voice.play()

# Return true even for silent or deferred actions so the generic menu click
# cannot mask the actual result. Focus restoration alone makes no sound.
func handles(page: String, action: String) -> bool:
	# The pilot desk also offers aircraft configurations. Its archive and
	# mission log keep their existing feedback.
	if page == "pilot":
		if action == "align":_play(_desk, FOCUS, -19.)
		for prefix in ["log", "rack", "map", "sample", "style"]:
			if action.begins_with(prefix):return true
		return action in ["align", "fit", "install", "tens+", "unit+", "tens-", "unit-", "factory"]
	if page not in PAGES and action not in ["bay", "fleet"]:return false
	match action:
		"bay": _play(_desk, ENTER, -18.)
		"fleet": _play(_desk, LIST, -15.)
		"liveries": _play(_desk, FOCUS, -17., 0.94)
		"back": _play(_desk, RELEASE if page=="buy" else BACK, -19.)
		"center": _play(_desk, FOCUS, -19.)
		"test_mode": _play(_desk, STAGE, -19.)
	return true

func tab(software: bool) -> void:
	if software:_play(_desk, SOFTWARE, -14.5)
	else:_play(_desk, HARDWARE, -17.5)

func select(software: bool, index: int) -> void:
	if software:_play(_desk, MODULE[index], MODULE_DB[index])
	else:_play(_desk, SELECT[index], SELECT_DB[index], SELECT_PITCH[index])

func pilot_tab(index: int) -> void:
	_play(_desk, [LIST, CONTACT, HARDWARE, FOCUS][index], -17.)

func rack(station: int) -> void:
	_play(_desk, RACK[station], -16.5)

func map_preview(station: int, option: int) -> void:
	if option == 0:_play(_desk, BACK, -19., 1.14)
	else:_play(_desk, MAP_SELECT[station][option - 1], -16.5, 1.06 if option == 1 else 0.95)

func configured(paid: bool, station: int) -> void:
	_play(_desk, CALIBRATE if paid else RECONNECT, -13. if paid else -15., 0.96 + 0.02 * station)

func style_selector(kind: int) -> void:
	_play(_desk, [COUPLE, CONTACT, DRUM][kind], -16.)

func number_wheel(id: String) -> void:
	if id == "factory":_play(_desk, RELEASE, -19., 1.16)
	else:
		var rate := 0.90 if id.begins_with("tens") else 1.05
		_play(_desk, DRUM, -16., rate * (1.08 if id.ends_with("+") else 0.92))

func styled(kind: int) -> void:
	_play(_desk, STYLE[kind], -15.)

func assist(enabled: bool) -> void:
	if enabled:_play(_desk, AUTO, -17.)
	else:_play(_desk, MANUAL, -19.)

func preview() -> void:
	_play(_desk, FOCUS, -18., 1.08)

func aircraft(changed: bool) -> void:
	_play(_desk, AIRFRAME if changed else ENTER, -17.)

func purchase(confirmed: bool) -> void:
	if confirmed:_play(_desk, DELIVERY, -15.)
	else:_play(_desk, AUTHORIZE, -15.)

func swatch(index: int) -> void:
	_play(_desk, SWATCH, -17., 0.95 + 0.03 * index)

func painted() -> void:
	_play(_desk, PAINT, -14.5)

func denied() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_blocked < 240:return
	_last_blocked = now
	_play(_desk, BLOCKED, -18.)

func disabled_press(event: InputEvent, button: BaseButton) -> void:
	if button.disabled and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		denied()

# One non-looping take per gesture. The actual UI progress controls both
# gain and pitch. Nothing here can spend credits or advance the operation.
func hold(progress: float, software: bool, index: int) -> void:
	if not _audible():return
	var amount := clampf(progress, 0., 1.)
	var gain := -13.5 if software else float(PREPARE_DB[index])
	var pitch := (0.94 + 0.04 * index) if software else 1.
	if not _holding:
		_holding = true
		if _fade and _fade.is_valid():_fade.kill()
		_play(_drive, UPLOAD if software else PREPARE[index], gain - 8.5, 0.87 * pitch)
	_drive.volume_db = gain - 8.5 * (1. - amount)
	_drive.pitch_scale = lerpf(0.87, 1.17, amount) * pitch

func _release_drive() -> void:
	_holding = false
	if not _drive.playing:return
	_fade = create_tween()
	_fade.tween_property(_drive, "volume_db", -64., 0.055)
	_fade.tween_callback(_drive.stop)

func cancel_hold() -> void:
	if not _holding:return
	_release_drive()
	_play(_desk, RELEASE, -18., 1.08 / _drive.pitch_scale)

# Only called after the profile accepts the displayed quote.
func installed(software: bool, index: int, level: int) -> void:
	_release_drive()
	if software:
		_play(_fit, VERIFIED, -11., 1.0 + 0.018 * index)
	else:
		_play(_fit, INSTALL[index], FIT_DB[index] + (0.8 if level == 5 else 0.0))

func end_fit() -> void:
	if _fit:_fit.stop()

func stop_all() -> void:
	_holding = false
	if _fade and _fade.is_valid():_fade.kill()
	for voice in [_desk, _drive, _fit]:
		if voice:voice.stop()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		_focused = false
		stop_all()
	elif what in [NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_WM_WINDOW_FOCUS_IN]:
		_focused = true

func _exit_tree() -> void:
	stop_all()
