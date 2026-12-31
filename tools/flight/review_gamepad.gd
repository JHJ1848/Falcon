extends SceneTree
## Off-screen visual review of real game screens. Uses an isolated pilot with
## stage one complete. The monitor always shows actual connected devices.
const A:=JOY_BUTTON_A
const B:=JOY_BUTTON_B
const BACK:=JOY_BUTTON_BACK
const LB:=JOY_BUTTON_LEFT_SHOULDER
const RB:=JOY_BUTTON_RIGHT_SHOULDER
const DOWN:=JOY_BUTTON_DPAD_DOWN
const PAD:=14
var profile
var count:=0
var errors:=0
var out_dir:String
var prefix:=""

func _initialize():
	if DisplayServer.get_name()!="headless":
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	call_deferred("_run")

func press(key:int,down:bool):
	var event:=InputEventJoypadButton.new()
	event.device=PAD
	event.button_index=key
	event.pressed=down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func tap(key:int):
	press(key,true)
	press(key,false)

func snap(id:String):
	for i in 4:await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	var name:=prefix+id+".png"
	var code:=img.save_png(out_dir.path_join(name))
	if code!=OK:errors+=1
	else:count+=1
	print("PAD SHOT ",name," ",img.get_size()," ",code)

func _run():
	var args:=OS.get_cmdline_user_args()
	profile=root.get_node("Profile")
	if not profile.isolated or not args.has("--career-sim") or DisplayServer.get_name()=="headless" or PAD in Input.get_connected_joypads():
		quit(2)
		return
	out_dir=ProjectSettings.globalize_path("res://../builds/GamepadReview")
	DirAccess.make_dir_recursive_absolute(out_dir)
	profile.still=true
	profile.muted=true
	profile.quick_start=true
	profile.manual=true
	profile.interface_language=2 if args.has("--en") else 1
	profile.graphics=1
	profile.apply_language()
	profile.career_records[0].mask=profile.MEDAL_FINISH
	if args.has("--en"):prefix="en_"
	change_scene_to_file("res://menu/Menu.tscn")
	await scene_changed
	var menu=current_scene
	for i in 5:await process_frame
	if args.has("--ps"):
		profile.pad_labels=2
		prefix+="ps_"
	tap(LB)
	await snap("02_campaign")
	tap(B)
	await snap("01_home")
	tap(RB)
	await snap("03_relay")
	tap(B)
	menu.show_page("settings")
	tap(LB)
	tap(JOY_BUTTON_DPAD_RIGHT)
	for i in 6:tap(DOWN)
	if menu.option_group!=7 or not menu.buttons.pad_monitor.has_focus():errors+=1
	await snap("04_settings")
	tap(A)
	if menu.page!="pad_monitor":errors+=1
	await snap("05_device")
	tap(JOY_BUTTON_START)
	menu.show_page("home","fly")
	tap(LB)
	tap(A)
	await scene_changed
	var g=current_scene
	g.set_process(false)
	for i in 100:g._process(1./30.)
	press(BACK,true)
	for i in 9:g._process(1./30.)
	await snap("06_shortcuts")
	tap(A)
	press(BACK,false)
	for i in 20:
		g._process(1./30.)
		await process_frame
	await snap("07_instruments")
	tap(B)
	tap(JOY_BUTTON_START)
	tap(DOWN)
	tap(A)
	await snap("08_help")
	tap(B)
	tap(B)
	g.release_scene()
	profile.manual=true
	profile.quick_start=true
	profile.assist=true
	profile.stage_id=profile.RELAY_ID
	change_scene_to_file("res://Career.tscn")
	await scene_changed
	g=current_scene
	g.set_process(false)
	g.run.build.route_seed=19
	g.run.build.rng.seed=99
	# Drive just the physics to the first real choice, without rendering
	# thousands of unneeded intermediate frames.
	for i in 4200:
		if g.airfield.enroute or g.pilot.failed:break
		g._simulate(Vector4.ZERO if g.airfield.expedite else Vector4(0.,float(g.airfield.vr),0.,1.))
	g.pilot.throttle_trim=-1.
	for i in 14000:
		if g.pilot.failed or g.pilot.victory:break
		g._simulate(Vector4.ZERO)
	if g.pilot.victory:
		g.update_pose()
		g._finish_leg_once()
		tap(A)
		await snap("09_cards")
		tap(RB)
		await snap("10_blueprints")
		tap(B)
		tap(A)
		for i in 12:await process_frame
		if g.overlay.draft.phase==g.overlay.draft.PRESS:tap(A)
		await snap("11_service")
	else:
		print("PAD STAGE ",g.stage.id," failed=",g.pilot.failed," phase=",g.airfield.phase," d=",g.pilot.d," time=",g.pilot.clock)
		errors+=1
	print("PAD GALLERY ",count," captures, ",errors," errors")
	g.close_player(1 if errors else 0)
