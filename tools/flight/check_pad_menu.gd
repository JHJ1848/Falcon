extends SceneTree
# Drive the real menu and its focus graph. Only the test profile, the completed
# first leg fixture and the return trip from each flight are set up directly.

const MENU="res://menu/Menu.tscn"
const CAREER="res://Career.tscn"
const FREE="res://FreeFlight.tscn"
const A=JOY_BUTTON_A
const B=JOY_BUTTON_B
const LB=JOY_BUTTON_LEFT_SHOULDER
const RB=JOY_BUTTON_RIGHT_SHOULDER
const LEFT=JOY_BUTTON_DPAD_LEFT
const RIGHT=JOY_BUTTON_DPAD_RIGHT
const UP=JOY_BUTTON_DPAD_UP
const DOWN=JOY_BUTTON_DPAD_DOWN
var profile
var menu
var checks:=0
var failures:=0

func _initialize():
	call_deferred("_run")

func check(ok:bool,what:String):
	checks+=1
	if ok:return
	failures+=1
	print("FAIL ",what," / focus ",root.gui_get_focus_owner())

func button(code:int,device:=0):
	for down in [true,false]:
		var event:=InputEventJoypadButton.new()
		event.device=device
		event.button_index=code
		event.pressed=down
		root.push_input(event,true)

func stick(axis:int,amount:float,device:=0):
	var event:=InputEventJoypadMotion.new()
	event.device=device
	event.axis=axis
	event.axis_value=amount
	root.push_input(event,true)

func move(axis:int,amount:float):
	stick(axis,amount)
	stick(axis,0.)

func focus(id:String):
	var target=menu.buttons.get(id)
	check(target!=null and target.has_focus() and target.get_node("FocusRing").visible,menu.page+" > "+id)

func _start_menu():
	profile.still=true
	profile.muted=true
	profile.graphics=0
	profile.interface_language=1
	profile.apply_language()
	profile.input_source.init(false)
	change_scene_to_file(MENU)
	await scene_changed
	menu=current_scene
	await process_frame
	focus("fly")

func flight(path:String,stage:int,mission:=-1,back:="home"):
	button(A)
	for i in 30:
		await process_frame
		if current_scene and current_scene.scene_file_path==path:break
	var ready:bool=current_scene!=null and current_scene.scene_file_path==path
	check(ready,"entered "+path)
	if not ready:
		await _start_menu()
		return
	check(current_scene.stage.id==stage and current_scene.stage.relay==(stage==9),"stage "+str(stage))
	check(profile.operation==mission and (mission<0 or current_scene.operation!=null),"mission "+str(mission))
	check(profile.pad_hint and menu==null,"flight owns pad")
	current_scene.action(back)
	await scene_changed
	menu=current_scene
	await process_frame
	check(menu.scene_file_path==MENU and menu.page==back,"return "+back)

func _routes():
	# Cold start with no previously observed input. The very first A launches.
	await flight(CAREER,0)
	focus("fly")
	profile.input_source.disconnect_pad(0,false,false)
	stick(JOY_AXIS_LEFT_X,.12)
	check(not menu.using_pad and not menu.pad_legend.visible,"neutral drift")
	stick(JOY_AXIS_LEFT_X,.85)
	focus("routes")
	stick(JOY_AXIS_LEFT_X,.96)
	stick(JOY_AXIS_LEFT_Y,.8)
	focus("routes")
	button(A)
	focus("stage0")
	stick(JOY_AXIS_LEFT_X,.98)
	focus("stage0")
	stick(JOY_AXIS_LEFT_X,0.)
	stick(JOY_AXIS_LEFT_Y,0.)
	button(RB)
	focus("relay")
	button(A)
	check(menu.page=="routes" and menu.buttons.fly.disabled and not menu.changing and profile.selected==0,"relay lock")
	button(LB)
	focus("stage0")
	button(DOWN)
	button(A)
	check(menu.board.selected==1 and menu.buttons.fly.disabled and profile.selected==0,"career lock")
	button(B)
	focus("routes")
	check(menu.pad_shortcuts.visible and "LB" in menu.pad_shortcuts.text and "RB" in menu.pad_shortcuts.text,"home shoulder hints")
	profile.input_source.disconnect_pad(0,false,false)
	button(RB)
	focus("relay")
	check(menu.pad_legend.visible and "LB" in menu.pad_legend.text,"first shoulder after reconnect")
	button(A)
	check(menu.buttons.fly.disabled and profile.selected==0 and profile.stage_id==0 and not menu.changing,"home relay preview preserves locked profile")
	button(B)
	button(LB)
	focus("stage0")
	button(B)
	profile.career_records[0].mask=profile.MEDAL_FINISH
	button(LB)
	move(JOY_AXIS_LEFT_Y,.85)
	focus("stage1")
	button(RB)
	focus("relay")
	button(LB)
	focus("stage1")
	await flight(CAREER,1,-1,"routes")
	focus("stage1")
	button(UP)
	button(UP)
	focus("shadow")
	button(RIGHT)
	focus("relay")
	button(B)
	button(RB)
	focus("relay")
	check(profile.selected==1 and profile.stage_id==1,"open relay without changing last campaign")
	await flight(CAREER,9,-1,"routes")
	focus("relay")
	button(B)
	focus("routes")
	button(LB)
	focus("stage1")
	check(profile.selected==9 and profile.stage_id==9,"preview previous campaign without replacing relay")
	button(B)

func _operations():
	button(RIGHT)
	button(A)
	focus("variant0")
	button(RB)
	focus("variant3")
	move(JOY_AXIS_LEFT_X,1.)
	focus("variant4")
	button(B)
	focus("explore")
	button(RIGHT)
	button(A)
	focus("mission0")
	button(LB)
	focus("mission8")
	button(RB)
	button(DOWN)
	focus("mission1")
	button(RIGHT)
	move(JOY_AXIS_LEFT_X,1.)
	focus("sector1")
	button(DOWN)
	button(RIGHT)
	focus("period2")
	button(DOWN)
	focus("deploy")
	await flight(FREE,5,1,"operations")
	focus("mission1")
	button(B)
	focus("operations")

func _settings():
	button(B)
	focus("back")
	button(B)
	focus("operations")
	button(UP)
	button(RIGHT)
	focus("more")
	button(A)
	focus("bench")
	button(LB)
	button(RB)
	check(menu.page=="home" and menu.more_panel.visible and not menu.pad_shortcuts.visible,"more panel isolates shortcuts")
	focus("bench")
	button(B)
	focus("more")
	button(RIGHT)
	focus("settings")
	button(A)
	button(LB)
	focus("tab_pad")
	button(RIGHT)
	focus("pad_curve1")
	button(RIGHT)
	button(A)
	focus("pad_curve2")
	check(profile.pad_curve==2,"curve")
	button(DOWN)
	focus("pad_deadzone_more")
	button(A)
	check(is_equal_approx(profile.pad_deadzone,.16),"dead zone step")
	button(LEFT)
	check(menu.board.sliders.pad_deadzone.has_focus(),"dead zone slider")
	move(JOY_AXIS_LEFT_X,-1.)
	check(is_equal_approx(profile.pad_deadzone,.15),"stick adjusts slider")
	check(menu.board.sliders.pad_deadzone.has_focus(),"stick retains slider focus")
	button(RIGHT)
	check(is_equal_approx(profile.pad_deadzone,.16),"D-pad adjusts slider")
	button(DOWN)
	check(menu.board.sliders.pad_look_speed.has_focus(),"look speed slider focus")
	move(JOY_AXIS_LEFT_X,1.)
	check(is_equal_approx(profile.pad_look_speed,1.05),"look speed")
	button(DOWN)
	button(A)
	check(profile.invert_y,"shared pitch inversion")
	button(DOWN)
	button(A)
	focus("pad_vibration")
	check(not profile.pad_vibration,"vibration")
	button(DOWN)
	focus("pad_labels0")
	for i in [1,2,3]:
		button(RIGHT)
		button(A)
		check(profile.pad_labels==i and profile.input_source.cap("A")==["","A","×","B"][i],"override button labels")
		focus("pad_labels"+str(i))
	button(RB)
	focus("tab_display")
	button(RB)
	focus("tab_flight")
	button(RB)
	button(RIGHT)
	focus("sound")
	button(DOWN)
	button(DOWN)
	focus("music_less")
	button(A)
	check(profile.music_level==6,"existing music slider")
	button(B)
	focus("settings")

func _disconnect():
	var pointer:=InputEventMouseMotion.new()
	pointer.relative=Vector2(10,4)
	root.push_input(pointer,true)
	check(not menu.using_pad and menu.pointer_nav and not menu.pad_legend.visible,"mouse restores pointer mode")
	root.gui_get_focus_owner().release_focus()
	button(LEFT,3)
	focus("more")
	stick(JOY_AXIS_LEFT_X,-.9,3)
	focus("pilot")
	profile.input_source.disconnect_pad(3,false,false)
	check(not profile.pad_hint and not menu.pad_legend.visible,"disconnect")
	root.gui_get_focus_owner().release_focus()
	stick(JOY_AXIS_LEFT_X,.9,3)
	focus("more")
	check(menu.using_pad and menu.pad_legend.visible,"reconnect restores navigation")
	stick(JOY_AXIS_LEFT_X,0.,3)
	button(RIGHT,3)
	root.gui_get_focus_owner().release_focus()
	button(A,3)
	check(menu.page=="settings","restore focus before confirm")
	check("L3" in menu.board.hints.hud_layout.text,"gamepad controls in settings")
	profile.input_source.disconnect_pad(3,false,false)
	check("F4" in menu.board.hints.hud_layout.text and "Q / E" in menu.board.hints.category.text,"live keyboard hints on disconnect")
	button(B,3)
	focus("settings")

func _defaults(label:String):
	check(is_equal_approx(profile.pad_deadzone,.15) and profile.pad_curve==1 and profile.pad_vibration and is_equal_approx(profile.pad_look_speed,1.) and profile.pad_labels==0,label)

func _save():
	var path:="user://pad-menu-%d.cfg"%Time.get_ticks_usec()
	check(profile.save_to(path),"write isolated save")
	profile.restore("")
	_defaults("new defaults")
	profile.restore(path)
	check(is_equal_approx(profile.pad_deadzone,.16) and profile.pad_curve==2 and not profile.pad_vibration and is_equal_approx(profile.pad_look_speed,1.05) and profile.invert_y and profile.pad_labels==3,"round trip")
	var cfg:=ConfigFile.new()
	cfg.set_value("pilot","credits",1234)
	for values in [[],[-1.,99,2.,0,8],["bad",.5,[],{},"PS"],[NAN,"wrong",INF,"false",-1]]:
		for i in values.size():
			cfg.set_value("pilot",["pad_deadzone","pad_curve","pad_look_speed","pad_vibration","pad_labels"][i],values[i])
		check(cfg.save(path)==OK,"test fixture")
		profile.restore(path)
		_defaults("old or damaged preferences "+str(values))
		check(profile.credits==1234,"keep existing progress")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _measure_pad_page(english:bool):
	var han:=RegEx.create_from_string("[一-鿿]")
	var original:Vector2=menu.size
	menu.size=Vector2(800,450)
	menu.layout()
	for node in menu.screen.find_children("*","Label",true,false):
		var label:Label=node
		if label.text.is_empty():continue
		if english:check(not han.search(label.text),"translated "+label.text)
		var width:=label.get_theme_font("font").get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,label.get_theme_font_size("font_size")).x
		check(width<=label.size.x+1.,"fits "+label.text)
		check(Rect2(Vector2.ZERO,menu.size).encloses(label.get_global_rect()),"in viewport "+label.text)
	check(menu.buttons.tab_pad.get_global_rect().end.y<menu.buttons.quit.get_global_rect().position.y,"tab clear of quit")
	menu.size=original
	menu.layout()

func _locales_and_ranges():
	profile.still=true
	profile.muted=true
	profile.interface_language=1
	profile.apply_language()
	button(A)
	button(LB)
	focus("tab_pad")
	_measure_pad_page(false)
	button(LB)
	button(RIGHT)
	focus("interface_language1")
	button(RIGHT)
	button(A)
	button(RB)
	focus("tab_pad")
	check(menu.buttons.tab_pad.accessibility_name=="Gamepad","English tab name")
	_measure_pad_page(true)
	button(RIGHT)
	button(DOWN)
	for i in 30:button(RIGHT)
	check(is_equal_approx(profile.pad_deadzone,.30) and menu.board.readouts.pad_deadzone.text=="30%","dead zone max")
	for i in 32:button(LEFT)
	check(is_equal_approx(profile.pad_deadzone,.05),"dead zone min")
	button(DOWN)
	for i in 22:button(LEFT)
	check(is_equal_approx(profile.pad_look_speed,.5),"look speed min")
	for i in 24:button(RIGHT)
	check(is_equal_approx(profile.pad_look_speed,1.5) and menu.board.readouts.pad_look_speed.text=="150%","look speed max")
	for down in [true,false]:
		var key:=InputEventKey.new()
		key.keycode=KEY_E
		key.pressed=down
		root.push_input(key,true)
	focus("tab_display")
	check(not menu.using_pad and "Q / E" in menu.board.hints.category.text,"keyboard category shortcut")
	button(B)
	check("D-pad" in menu.pad_legend.text,"English home legend")
	check("Campaign" in menu.pad_shortcuts.text,"English shoulder hints")

func _engine_input():
	# Use the OS input queue for a second cold start. Also check that Godot's
	# built-in ui_right and the stick latch never move focus twice.
	await _start_menu()
	for value in [.9,.96,.8,0.]:
		var event:=InputEventJoypadMotion.new()
		event.axis=JOY_AXIS_LEFT_X
		event.axis_value=value
		Input.parse_input_event(event)
		await process_frame
		focus("routes")
	for down in [true,false]:
		var event:=InputEventJoypadButton.new()
		event.button_index=RIGHT
		event.pressed=down
		Input.parse_input_event(event)
		await process_frame
	focus("explore")

func _run():
	profile=root.get_node("Profile")
	if not profile.isolated or not OS.get_cmdline_user_args().has("--career-sim"):
		quit(2)
		return
	await _start_menu()
	await _routes()
	await _operations()
	_settings()
	_disconnect()
	_save()
	_locales_and_ranges()
	await _engine_input()
	print("PAD MENU / ",checks," checks / ",failures," failures")
	await menu.shutdown()
	if failures:quit(1)
