extends Node
## Main menu and its panels. A light contact can accompany a deliberate
## press. The actual command or state change owns the release accent.
const Desk = preload("res://menu/hangar_audio.gd")
const SEAT = preload("res://menu/hangar/foley/seat.wav")
const FLARE = Desk.STYLE[0]
const PANEL = Desk.STYLE[1]
const STAMP = Desk.STYLE[2]
const TERRAIN = Desk.MODULE[1]
const SEQUENCE = Desk.MODULE[2]
const TICK_MS := 85
const DRAG_MS := 140
const PRESS_MS := 105
const COMMANDS := ["fly", "routes", "explore", "operations", "bay", "fleet", "bench",
	"pilot", "about", "settings", "back", "quit", "accept", "launch", "deploy",
	"copy_mail", "copy_phone", "project_link"]

var desk: Desk
var film := preload("res://menu/film_audio.gd").new()
var _touch := AudioStreamPlayer.new()
var _hovered: Control
var _held: BaseButton
var _press_at := -1
var _last_tick := -TICK_MS
var _nav_frame := -1
var _dragging := false
var _grab_pending := false
var _at_limit := false

func _init(mixer: Desk) -> void:
	desk = mixer

func _ready() -> void:
	_touch.bus = &"Effects"
	add_child(_touch)
	add_child(film)

func reset_input() -> void:
	_held = null
	_press_at = -1
	_nav_frame = -1
	_dragging = false
	_grab_pending = false

func stop() -> void:
	reset_input()
	_silence()

func _silence() -> void:
	_touch.stop()
	film.stop()
	desk.stop_all()
	ScoreAudio.hover.stop()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT] and is_node_ready():
		stop()

func _tick(clip: AudioStream, db: float, interval := TICK_MS) -> void:
	if not desk.audible():return
	var now := Time.get_ticks_msec()
	if now - _last_tick < interval:return
	_last_tick = now
	_touch.stream = clip
	_touch.volume_db = db
	_touch.play()

func bind_pointer(button: BaseButton) -> void:
	button.gui_input.connect(_pointer.bind(button))
	button.mouse_exited.connect(_leave.bind(button))

func _leave(button: BaseButton) -> void:
	if _hovered == button:_hovered = null

func _pointer(event: InputEvent, button: BaseButton) -> void:
	if button.disabled:
		desk.disabled_press(event, button)
		return
	# A newly rebuilt button under a stationary cursor isn't a hover.
	if not event is InputEventMouseMotion or event.relative.is_zero_approx():return
	if _hovered == button:return
	_hovered = button
	if event.button_mask != 0 or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:return
	if button.is_visible_in_tree():_tick(Desk.DRUM, -19.)

func navigation(event: InputEvent) -> void:
	_nav_frame = -1
	if not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion):return
	for action in [&"ui_left", &"ui_right", &"ui_up", &"ui_down", &"ui_focus_next", &"ui_focus_prev"]:
		if event.is_action_pressed(action, true):
			_nav_frame = Engine.get_process_frames()
			return

func bind_key(button: BaseButton, id: String) -> void:
	# These controls already preview an actual change as focus moves.
	for prefix in ["mission", "sector", "period", "variant", "sample"]:
		if id.begins_with(prefix):return
	var route := id.begins_with("stage") or id in ["classic", "relay"]
	button.focus_entered.connect(focus.bind(route))
	if id in COMMANDS:
		button.button_down.connect(_down.bind(button))
		# 'pressed' consumes the gesture synchronously. A release with no
		# accepted command (e.g. outside the button) is a cancellation.
		button.button_up.connect(_released.bind(button.get_instance_id()), CONNECT_DEFERRED)

func focus(route := false) -> void:
	if _nav_frame != Engine.get_process_frames():return
	_nav_frame = -1
	_tick(Desk.SCAN if route else Desk.TRIM, -20.5 if route else -23.)

func _down(button: BaseButton) -> void:
	if not desk.audible():return
	_held = button
	_press_at = Time.get_ticks_msec() + PRESS_MS

func _process(_dt: float) -> void:
	if _press_at < 0 or Time.get_ticks_msec() < _press_at:return
	_press_at = -1
	if is_instance_valid(_held) and _held.is_pressed():_tick(Desk.CONTACT, -22.)

func _released(button_id: int) -> void:
	if not is_instance_valid(_held) or _held.get_instance_id() != button_id:return
	if not _held.disabled and _held.is_visible_in_tree():_tick(Desk.BRACE, -22.)
	reset_input()

func command(page: String, id: String) -> void:
	reset_input()
	if page in Desk.PAGES or id in ["bay", "fleet", "align"]:
		desk.command(page, id)
		return
	match id:
		"routes": desk.cue(Desk.FOCUS, -16.)
		"explore": desk.cue(FLARE, -17.5)
		"operations": desk.cue(PANEL, -16.)
		"pilot": desk.cue(STAMP, -17.5)
		"settings": desk.cue(Desk.HARDWARE, -17.5)
		"about": desk.cue(Desk.SWATCH, -15.)
		"quit": desk.cue(Desk.AUTHORIZE, -15.)
		"back":
			match page:
				"home": desk.cue(Desk.AUTHORIZE, -15.)
				"settings": desk.cue(Desk.RELEASE, -18.)
				"quit": desk.cue(Desk.MANUAL, -20.)
				_: desk.cue(Desk.BACK, -19.)

func depart(target: String, mission: int) -> void:
	stop()
	if not desk.audible():return
	if mission >= 0:ScoreAudio.depart(Desk.CALIBRATE, -15.)
	elif target == "Bench":ScoreAudio.depart(Desk.AIRFRAME, -17.)
	elif target == "FreeFlight":ScoreAudio.depart(Desk.RECONNECT, -14.)
	else:ScoreAudio.depart(SEAT, -12.5)

func confirm_exit() -> void:
	desk.cue(Desk.STAGE, -19.)

func about(id: String, success := true) -> void:
	if not success:
		desk.denied()
		return
	match id:
		"copy_mail": desk.cue(Desk.CONTACT, -16.)
		"copy_phone": desk.cue(SEQUENCE, -15.)
		"project_link": desk.cue(Desk.COUPLE, -16.)

func archive(index: int) -> void:
	desk.cue([Desk.CONTACT, Desk.SCAN, SEQUENCE][index], -16.)

func turn_page(older: bool) -> void:
	desk.cue(Desk.SWATCH if older else Desk.COUPLE, -17.)

func route_selected() -> void:
	desk.cue(Desk.AUTO, -17.)

func region() -> void:
	desk.cue(TERRAIN, -14.)

func period() -> void:
	desk.cue(Desk.TRIM, -18.)

func mission(index: int) -> void:
	# Same order as operations/catalog.gd, including ghost and recon.
	var clips := [TERRAIN, Desk.BRACE, Desk.TRIM, Desk.CLAMPS, Desk.COUPLE, SEQUENCE, Desk.SCAN, Desk.COUPLE, Desk.SCAN]
	var levels := [-14., -16., -17.5, -14., -16., -14., -15., -15., -16.]
	desk.cue(clips[index], levels[index])

func replan() -> void:
	desk.cue(Desk.RELEASE, -17.)

func tab(index: int) -> void:
	var clips := [Desk.MODULE[0], Desk.COUPLE, SEQUENCE, Desk.DETENT, Desk.STAGE, Desk.SCAN, Desk.SOFTWARE, Desk.CLAMPS]
	desk.cue(clips[index], [-16., -16., -14., -18., -19., -17., -17., -16.][index])

func preset(key: String) -> void:
	match key:
		"steering_mode", "pad_curve": desk.cue(Desk.CLAMPS, -14.)
		"guides", "course_aids", "hud_layout", "hud_size", "hud_opacity", "interface_language", "subtitle_language", "voice_language": desk.cue(Desk.SCAN, -16.)
		"grade": desk.cue(Desk.SWATCH, -17.)
		"fps_cap": desk.cue(Desk.DRUM, -15.)
		"resolution": desk.cue(Desk.BRACE, -16.)
		"graphics": desk.cue(Desk.DETENT, -18.)

func switched(key: String, enabled: bool) -> void:
	match key:
		"sound":
			if enabled:desk.cue(Desk.SOFTWARE, -15.)
			else:stop()
		"full", "more": desk.cue(Desk.FOCUS if enabled else Desk.BACK, -17.5 if enabled else -19.)
		"motion": desk.cue(Desk.RECONNECT if enabled else Desk.STAGE, -16. if enabled else -19.)
		_: desk.assist(enabled)

func grab_slider() -> void:
	_dragging = true
	_at_limit = false
	_grab_pending = true
	# Clicking the track moves the value in the same input event. Let
	# that movement (or the end stop) take the place of the grip sound.
	_grip.call_deferred()

func _grip() -> void:
	if _grab_pending:_tick(Desk.CONTACT, -23.)
	_grab_pending = false

func release_slider(changed: bool) -> void:
	if _dragging and changed and not _at_limit:_tick(Desk.SWATCH, -22., DRAG_MS)
	_grab_pending = false
	_dragging = false

func level(previous: int, value: int, step_button: bool, minimum:=0., maximum:=10.) -> void:
	_grab_pending = false
	_at_limit = value == maximum or value == minimum
	if Profile.fx_level == 0 or Profile.muted:
		# Keep the active drag if the user sweeps down to zero and back.
		_silence()
		return
	var up := value > previous
	if _at_limit:
		_last_tick = Time.get_ticks_msec()
		desk.cue(Desk.DETENT if up else Desk.MANUAL, -18. if up else -22.)
	elif step_button:
		desk.cue(Desk.TRIM if up else Desk.BRACE, -18.)
	else:
		_tick(Desk.DRUM if up else Desk.CONTACT, -18. if up else -22., DRAG_MS if _dragging else TICK_MS)
