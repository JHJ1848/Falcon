extends SceneTree
## Only the signal-processing checks inject raw data into the display.
## All navigation and exit checks go through the actual viewport and menu.
const TEST_DEVICE:=12
var menu
var profile
var checks:=0
var failed:=0

func _initialize():call_deferred("_run")

func check(ok:bool,label:String):
	checks+=1
	if ok:return
	failed+=1
	print("FAIL ",label," / ",menu.page," / ",root.gui_get_focus_owner())

func press(code:int,down:bool):
	var event:=InputEventJoypadButton.new()
	event.device=TEST_DEVICE
	event.button_index=code
	event.pressed=down
	root.push_input(event,true)

func tap(code:int):
	press(code,true)
	press(code,false)

func axis(index:int,value:float)->InputEventJoypadMotion:
	var event:=InputEventJoypadMotion.new()
	event.device=TEST_DEVICE
	event.axis=index
	event.axis_value=value
	return event

func _open():
	tap(JOY_BUTTON_A)
	check(menu.page=="pad_monitor" and menu.buttons.has("back"),"test page")
	check(not menu.board.is_processing(),"no idle polling")

func _returned():
	check(menu.page=="settings" and menu.option_group==7 and menu.buttons.pad_monitor.has_focus(),"back to entry")

func _layout(english:bool):
	var original:Vector2=menu.size
	menu.size=Vector2(800,450)
	menu.layout()
	var han:=RegEx.create_from_string("[一-鿿]")
	for child in menu.screen.find_children("*","Label",true,false):
		var label:Label=child
		if label.text.is_empty():continue
		if english and not (label==menu.board.nameplate and menu.board.device>=0):
			check(not han.search(label.text),"translation "+label.text)
		var width:=label.get_theme_font("font").get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,label.get_theme_font_size("font_size")).x
		check(width<=label.size.x+1.,"label width "+label.text)
		check(Rect2(Vector2.ZERO,menu.size).encloses(label.get_global_rect()),"bounds "+label.text)
	menu.size=original
	menu.layout()

func _synthetic():
	var controller=load("res://controller.gd")
	var monitor=menu.board
	var pads:=Input.get_connected_joypads()
	if pads.is_empty():
		check(monitor.device==-1 and monitor.nameplate.text=="未连接手柄","no invented device")
		check(monitor.plots[0].readout.text=="—" and monitor.triggers[1].text.text=="—","no invented measurements")
		check(menu.buttons.pad_rumble.disabled,"vibration unavailable offline")
		root.push_input(axis(JOY_AXIS_LEFT_X,.98),true)
		check(monitor.device==-1 and not monitor.plots[0].connected,"unknown event is not hardware")
	else:
		check(monitor.device in pads and monitor.nameplate.text==Input.get_joy_name(monitor.device),"hardware name")
	# Supply an isolated monitor fixture directly. Never register a virtual
	# device and never call the platform's vibration APIs from the test.
	monitor.device=TEST_DEVICE
	monitor._labels("DualSense")
	check(monitor.caps[JOY_BUTTON_B].get_child(0).text=="○" and monitor.caps[JOY_BUTTON_BACK].get_child(0).text=="Create","PlayStation caps")
	check("Options" in monitor.exit_hint.text and "○" in monitor.exit_hint.text,"model-specific exit")
	for sample in [axis(JOY_AXIS_LEFT_X,.04),axis(JOY_AXIS_LEFT_Y,-.05),axis(JOY_AXIS_RIGHT_X,.64),axis(JOY_AXIS_RIGHT_Y,-.38)]:
		monitor.handle(sample)
	var left=monitor.plots[0]
	var right=monitor.plots[1]
	check(left.raw.is_equal_approx(Vector2(.04,-.05)) and left.response==Vector2.ZERO,"raw center drift remains visible")
	check("+0.040" in left.readout.text and "-0.050" in left.readout.text,"signed drift readout")
	check(right.response.is_equal_approx(controller.shape(right.raw,.15,1)),"actual right stick curve")
	monitor.handle(axis(JOY_AXIS_LEFT_X,.64))
	monitor.handle(axis(JOY_AXIS_LEFT_Y,-.38))
	check(left.response.is_equal_approx(controller.shape(left.raw,.15,2)) and left.response.length()<right.response.length(),"selected left stick curve")
	monitor.handle(axis(JOY_AXIS_LEFT_X,NAN))
	check(is_equal_approx(left.raw.x,.64),"ignore non-finite samples")
	monitor.handle(axis(JOY_AXIS_TRIGGER_LEFT,.43))
	monitor.handle(axis(JOY_AXIS_TRIGGER_RIGHT,.87))
	check(monitor.triggers[0].text.text=="43%" and monitor.triggers[1].text.text=="87%","independent analog triggers")
	check(is_equal_approx(monitor.triggers[1].bar.size.x,282.*.87),"analog travel")
	for key in monitor.KEYS:
		if key==JOY_BUTTON_START:continue
		var event:=InputEventJoypadButton.new()
		event.device=TEST_DEVICE
		event.button_index=key
		event.pressed=true
		monitor.handle(event)
		check(monitor.caps[key].get_theme_stylebox("panel")==monitor.on,"button down "+str(key))
		event.pressed=false
		monitor.handle(event)
		check(monitor.caps[key].get_theme_stylebox("panel")==monitor.off,"button up "+str(key))
	check(monitor.last_pulse<0,"no pulse on synthetic device")
	monitor._labels("Xbox Wireless Controller")
	check(monitor.caps[JOY_BUTTON_START].get_child(0).text=="Menu" and monitor.caps[JOY_BUTTON_BACK].get_child(0).text=="View","Xbox caps")
	monitor._labels("Nintendo Switch Pro")
	check(monitor.caps[JOY_BUTTON_A].get_child(0).text=="B" and monitor.triggers[0].key.text=="ZL","Nintendo caps")
	_layout(false)
	monitor._connection(TEST_DEVICE,false)
	check(monitor.device!=TEST_DEVICE and not monitor.is_processing(),"remove fixture and reset")

func _exit_and_focus():
	for key in [JOY_BUTTON_A,JOY_BUTTON_X,JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER]:
		tap(key)
	root.push_input(axis(JOY_AXIS_LEFT_Y,.98),true)
	check(menu.page=="pad_monitor" and menu.buttons.back.has_focus(),"no navigation or accidental confirmation")
	press(JOY_BUTTON_B,true)
	for i in 4:await process_frame
	check(menu.page=="pad_monitor" and menu.board.progress.size.x>0.,"hold indicator")
	press(JOY_BUTTON_B,false)
	check(menu.page=="pad_monitor" and not menu.board.is_processing(),"short B tests the button")
	press(JOY_BUTTON_B,true)
	menu.board._connection(TEST_DEVICE,false)
	check(not menu.board.is_processing() and menu.board.hold_device==-1,"disconnect cancels hold")
	press(JOY_BUTTON_B,false)
	press(JOY_BUTTON_B,true)
	menu.board._activity(false)
	check(not menu.board.is_processing() and menu.board.held==0.,"losing focus cancels hold")
	press(JOY_BUTTON_B,false)
	press(JOY_BUTTON_B,true)
	for i in 25:await process_frame
	press(JOY_BUTTON_B,false)
	_returned()
	for i in 2:tap(JOY_BUTTON_DPAD_UP)
	tap(JOY_BUTTON_A)
	for i in 2:tap(JOY_BUTTON_DPAD_DOWN)
	_open()
	check(not profile.pad_vibration and menu.buttons.pad_rumble.disabled,"vibration setting respected")
	tap(JOY_BUTTON_START)
	_returned()
	_open()
	for down in [true,false]:
		var key:=InputEventKey.new()
		key.keycode=KEY_ESCAPE
		key.pressed=down
		root.push_input(key,true)
	_returned()
	_open()
	var center:Vector2=menu.buttons.back.get_global_rect().get_center()
	for down in [true,false]:
		var mouse:=InputEventMouseButton.new()
		mouse.position=center
		mouse.button_index=MOUSE_BUTTON_LEFT
		mouse.pressed=down
		root.push_input(mouse,true)
	_returned()

func _run():
	profile=root.get_node("Profile")
	if not profile.isolated or not OS.get_cmdline_user_args().has("--career-sim"):
		quit(2)
		return
	profile.still=true
	profile.muted=true
	profile.pad_curve=2
	profile.interface_language=1
	profile.apply_language()
	change_scene_to_file("res://menu/Menu.tscn")
	await scene_changed
	menu=current_scene
	await process_frame
	tap(JOY_BUTTON_DPAD_UP)
	for i in 3:tap(JOY_BUTTON_DPAD_RIGHT)
	tap(JOY_BUTTON_A)
	tap(JOY_BUTTON_LEFT_SHOULDER)
	tap(JOY_BUTTON_DPAD_RIGHT)
	for i in 6:tap(JOY_BUTTON_DPAD_DOWN)
	_returned()
	_open()
	_layout(false)
	_synthetic()
	await _exit_and_focus()
	profile.interface_language=2
	profile.apply_language()
	menu.show_page("settings","pad_monitor")
	_open()
	_layout(true)
	check("Hold" in menu.board.exit_hint.text,"English instructions")
	tap(JOY_BUTTON_START)
	for i in 3:tap(JOY_BUTTON_LEFT_SHOULDER)
	check(menu.option_group==4 and "Hold Y" in menu.board.hints.recovery.text and "Back + R3" in menu.board.hints.recovery.text,"current flight hints")
	print("PAD MONITOR / ",checks," checks / ",failed," failures")
	await menu.shutdown()
	if failed:quit(1)
