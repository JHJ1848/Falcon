extends SceneTree
## Run the live scene at a prescribed engine tick. This tests frame pacing
## arithmetic, not the refresh rate or input latency of physical hardware.
const PAD:=14
var g
var profile
var rate:=0
var checks:=0
var failed:=0

func _initialize():
	call_deferred("_run")

func check(ok:bool,label:String):
	checks+=1
	if ok:return
	failed+=1
	printerr("PAD TIMING FAIL ",label)

func press(code:int,down:bool):
	var event:=InputEventJoypadButton.new()
	event.button_index=code
	event.pressed=down
	event.device=PAD
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func look(value:float):
	var event:=InputEventJoypadMotion.new()
	event.axis=JOY_AXIS_RIGHT_X
	event.axis_value=value
	event.device=PAD
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func tick():
	await process_frame
	g._process(g.get_process_delta_time())

func _run():
	profile=root.get_node("Profile")
	var args:=OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--rate="):rate=int(arg.trim_prefix("--rate="))
	if not profile.isolated or not args.has("--career-sim") or DisplayServer.get_name()!="headless" or PAD in Input.get_connected_joypads() or rate not in [30,60,120]:
		quit(2)
		return
	profile.graphics=0
	profile.muted=true
	profile.stage_id=0
	profile.quick_start=false
	profile.manual=true
	change_scene_to_file("res://Career.tscn")
	await scene_changed
	g=current_scene
	g.set_process(false)
	await process_frame
	check(absf(g.get_process_delta_time()-1./rate)<.00001,"engine step")
	for speed in [.5,1.,1.5]:
		profile.pad_look_speed=speed
		look(.84)
		var input:float=g.controller.look().x
		for i in int(.2*rate):await tick()
		var aimed:float=g.flight_input.look.x
		check(input>.35 and absf(aimed/input-(1.-exp(-1.9*speed)))<.0005,"aim interpolation")
		look(0.)
		for i in int(.6*rate):await tick()
		var settled:float=g.flight_input.look.x
		check(absf(settled-aimed*exp(-5.7*speed))<.0002,"recenter interpolation")
		check(g.input_vector()==Vector4.ZERO,"camera independent of steering")
		print("PAD LOOK speed=",speed," aim=",snappedf(aimed,.00001)," after_release=",snappedf(settled,.00001))
		# Clear gaze through the same pause transition as a player.
		for i in 2:
			press(JOY_BUTTON_START,true)
			press(JOY_BUTTON_START,false)
		check(not g.paused and g.flight_input.look==Vector2.ZERO,"pause resets view")
	press(JOY_BUTTON_BACK,true)
	var guide:=0
	while guide<rate and g.pad_controls._state!="chords":
		await tick()
		guide+=1
	press(JOY_BUTTON_BACK,false)
	check(guide>=ceil(.24*rate) and guide<=ceil(.24*rate)+1 and profile.pad_vibration,"modifier threshold")
	var old=g.pilot
	press(JOY_BUTTON_Y,true)
	for i in roundi(.7*rate)-1:await tick()
	press(JOY_BUTTON_Y,false)
	await tick()
	check(old==g.pilot and not g.controller.retrying,"cancel before 0.7 s")
	press(JOY_BUTTON_Y,true)
	var retry:=0
	while retry<rate and g.pilot==old:
		await tick()
		retry+=1
	var after=g.pilot
	for i in rate:await tick()
	press(JOY_BUTTON_Y,false)
	check(retry>=roundi(.7*rate) and retry<=roundi(.7*rate)+1,"restart timing")
	check(after!=old and after==g.pilot and not g.controller.retrying,"one hold, one restart")
	print("PAD TIMING fps=",rate," guide_frames=",guide," retry_frames=",retry," checks=",checks," failures=",failed)
	g.close_player(1 if failed else 0)
