extends SceneTree
## Do not let a disconnected controller, lost focus, or a duplicate edge
## finish a purchase. All credits here belong to an isolated test pilot.
const PAD:=14
var menu
var profile
var checks:=0
var failed:=0

func _initialize():
	call_deferred("_run")

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		failed+=1
		printerr("PAD HANGAR FAIL ",label)

func press(key:int,down:bool,device:=PAD):
	var e:=InputEventJoypadButton.new()
	e.button_index=key
	e.device=device
	e.pressed=down
	root.push_input(e,true)

func tap(key:int,device:=PAD):
	press(key,true,device)
	press(key,false,device)

func tick(frames:int):
	for i in frames:
		menu.bench.advance(1./30.)
		menu.view._process(1./30.)

func _cancel(reason:String):
	var balance:int=profile.credits
	var level:int=profile.levels[0][0]
	menu.buttons.upgrade.grab_focus()
	press(JOY_BUTTON_A,true)
	tick(24)
	check(menu.bench.gesture=="upgrade" and menu.bench.fill>.8 and balance==profile.credits,"pending "+reason)
	match reason:
		"disconnect":Input.joy_connection_changed.emit(PAD,false)
		"focus":profile._activity(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
		"takeover":tap(JOY_BUTTON_BACK,15)
		"release":press(JOY_BUTTON_A,false)
		"move":tap(JOY_BUTTON_DPAD_LEFT)
	tick(36)
	check(profile.credits==balance and profile.levels[0][0]==level and menu.bench.gesture.is_empty(),"cancel "+reason)
	press(JOY_BUTTON_A,false)
	if reason=="disconnect":Input.joy_connection_changed.emit(PAD,true)
	if reason=="focus":profile._activity(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	tick(45)

func _run():
	profile=root.get_node("Profile")
	if not profile.isolated or not OS.get_cmdline_user_args().has("--career-sim") or DisplayServer.get_name()!="headless":
		quit(2)
		return
	profile.muted=true
	profile.credits=500000
	profile.active=0
	profile.return_page="bay"
	menu=load("res://menu/Menu.tscn").instantiate()
	root.add_child(menu)
	current_scene=menu
	menu.set_process(false)
	menu.view.set_process(false)
	await process_frame
	menu.buttons.slot0.grab_focus()
	tap(JOY_BUTTON_A)
	check(menu.tray.visible and profile.pad_hint,"controller opens first component")
	var badge=menu.bench.aircraft_title.get_node("SkillBadge")
	check(badge._key=="RB","hangar shows career gamepad binding")
	Input.joy_connection_changed.emit(PAD,false)
	check(badge._key=="Q","disconnect restores keyboard labels")
	Input.joy_connection_changed.emit(PAD,true)
	for reason in ["release","move","disconnect","focus","takeover"]:_cancel(reason)
	var credits:int=profile.credits
	var price:int=profile.row(0,0).cr
	var level:int=profile.levels[0][0]
	menu.buttons.upgrade.grab_focus()
	press(JOY_BUTTON_A,true)
	tick(31)
	check(profile.credits==credits-price and profile.levels[0][0]==level+1,"pay quoted price once")
	tick(115)
	press(JOY_BUTTON_A,false)
	check(profile.credits==credits-price and profile.levels[0][0]==level+1,"no automatic repeat")
	menu.buttons.test.grab_focus()
	press(JOY_BUTTON_A,true)
	tick(10)
	check(menu.bench.gesture=="test","preview held")
	Input.joy_connection_changed.emit(PAD,false)
	check(menu.bench.gesture.is_empty(),"stop held preview on unplug")
	press(JOY_BUTTON_A,false)
	menu.free()
	await process_frame
	print("PAD HANGAR ",checks," checks, ",failed," failures")
	quit(1 if failed else 0)
