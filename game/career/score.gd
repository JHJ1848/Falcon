extends Node
# Two synchronized layers across scene changes. Keep the cockpit and the
# turbine in the foreground. Pausing ducks the score instead of restarting it.
var menu:AudioStreamPlayer
var race:AudioStreamPlayer
var focused := true
var cinema := false

func _ready():
	process_mode = PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	cinema = args.has("take") or args.has("--film") or args.has("--impact") or args.has("--verify-flight")
	menu = _loop(preload("res://sounds/Tidewatch.ogg"))
	race = _loop(preload("res://sounds/Slipstream.ogg"))
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -1.3
	AudioServer.add_bus_effect(0, limiter)

func _notification(what):
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT: focused = false
	if what == NOTIFICATION_APPLICATION_FOCUS_IN: focused = true

func _loop(audio:AudioStreamOggVorbis) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = "Music"
	player.stream = audio
	audio.loop = true
	player.volume_db = -80.
	add_child(player)
	return player

func _mix(player:AudioStreamPlayer, level:float, dt:float):
	if level > .001 and not player.playing: player.play()
	var v := lerpf(db_to_linear(player.volume_db), level, 1. - exp(-3.6*dt))
	if v < .0003 and level == 0.:
		if player.playing: player.stop()
		v = .0001
	player.volume_db = linear_to_db(v)

func _process(dt):
	var scene = get_tree().current_scene
	if not scene: return
	var a := 0.
	var b := 0.
	if (focused or Profile.isolated) and Profile.music and not cinema and not Profile.muted:
		if scene.scene_file_path == "res://menu/Menu.tscn":
			a = .245
		elif scene.scene_file_path in ["res://Career.tscn","res://FreeFlight.tscn"]:
			b = .178 if scene.paused or scene.result_shown else .34
			if scene.pilot.failed: b = .052
			elif scene.pilot.burn_command and not scene.paused: b += .036
			if scene.stage.get("region",0)==2: a=b*.91;b=0.
	_mix(menu, a, dt)
	_mix(race, b, dt)

func stop_all():
	set_process(false)
	for player in [menu,race]:
		player.stop()

func _exit_tree():
	for player in [menu,race]:
		player.stop()
		player.stream = null
