extends SceneTree
## Exercise the live pause, help, settings and report widgets with an isolated pilot.
var profile
var g
var ui
var checks:=0
var errors:=0

func _initialize():
	call_deferred("_run")

func check(ok:bool,what:String):
	checks+=1
	if ok:return
	errors+=1
	push_error(what)

func focused(id:String)->bool:
	return ui.buttons.has(id) and root.gui_get_focus_owner()==ui.buttons[id]

func tap(code:int):
	for down in [true,false]:
		var event:=InputEventJoypadButton.new()
		event.device=0
		event.button_index=code
		event.pressed=down
		root.push_input(event,true)

func stick(y:float):
	var event:=InputEventJoypadMotion.new()
	event.device=0
	event.axis=JOY_AXIS_LEFT_Y
	event.axis_value=y
	root.push_input(event,true)

func click(id:String):
	var center:Vector2=ui.buttons[id].get_global_rect().get_center()
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.position=center
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=down
		root.push_input(event,true)

func move(key:int,id:String):
	tap({KEY_LEFT:JOY_BUTTON_DPAD_LEFT,KEY_RIGHT:JOY_BUTTON_DPAD_RIGHT,KEY_UP:JOY_BUTTON_DPAD_UP,KEY_DOWN:JOY_BUTTON_DPAD_DOWN}[key])
	check(focused(id),"Expected focus on "+id+"; got "+str(root.gui_get_focus_owner()))

func select(id:String):
	check(focused(id),"Expected to activate "+id)
	if focused(id):tap(JOY_BUTTON_A)

func device(kind:int,model:=""):
	var source=profile.input_source
	source.source=kind
	source.pad_id=0 if profile.pad_hint else -1
	source._pad_name=model
	source.changed.emit()

func words()->String:
	var text:=""
	for node in ui.pane.find_children("*","Label",true,false):
		if node.is_visible_in_tree():text+=node.text+"\n"
	return text

func readable(page:String):
	var han:=RegEx.create_from_string("[\u3400-\u9fff]")
	var problems:=[]
	for node in ui.pane.find_children("*","Control",true,false):
		if not (node is Label or node is Button) or not node.is_visible_in_tree() or node.text.is_empty():continue
		var face:Font=node.get_theme_font("font")
		var measured:=face.get_string_size(node.text,HORIZONTAL_ALIGNMENT_LEFT,-1,node.get_theme_font_size("font_size")).x
		if measured>node.size.x+1.:problems.append("%s  %.0f > %.0f"%[node.text,measured,node.size.x])
		if profile.interface_language==2 and han.search(node.text):problems.append(node.text)
	check(problems.is_empty(),page+" "+str(problems))

func scene(path:String,operation:=-1):
	if is_instance_valid(g):g.release_scene()
	profile.operation=operation
	profile.manual=true
	change_scene_to_file(path)
	await scene_changed
	g=current_scene
	g.set_process(false)
	ui=g.classic_menu if g.classic else g.overlay

func _run():
	profile=root.get_node("Profile")
	if not profile.isolated or not OS.get_cmdline_user_args().has("--career-sim"):
		quit(2)
		return
	profile.still=true
	profile.muted=true
	profile.graphics=0
	profile.quick_start=true
	profile.manual=true
	profile.stage_id=0
	profile.interface_language=1
	profile.apply_language()
	device(profile.InputSource.Kind.PAD)
	await scene("res://Career.tscn")
	_pause()
	_mixed_input()
	_languages()
	await _career()
	_relay()
	await scene("res://FreeFlight.tscn")
	_free()
	profile.owned=[true,true,true]
	profile.active=2
	await scene("res://FreeFlight.tscn",8)
	_missions()
	profile.active=0
	await scene("res://Shadow.tscn")
	_shadow()
	await scene("res://Flight.tscn")
	_classic()
	await process_frame
	print("PAD PANELS / ",checks," checks, ",errors," failures")
	g.close_player(1 if errors else 0)

func _pause():
	tap(JOY_BUTTON_START)
	check(g.paused and focused("resume") and not g.flight_input.enabled,"pause and disarm")
	move(KEY_UP,"home")
	move(KEY_DOWN,"resume")
	stick(.8)
	stick(.95)
	check(focused("guide"),"held stick moves once")
	stick(0.)
	select("guide")
	check(focused("fold") and "RB / R3" in words() and "长按 0.7 秒" in words(),"flight reference")
	var guide=ui.pane
	device(profile.InputSource.Kind.POINTER)
	check(focused("fold") and guide==ui.pane and "F2 / F3" in words() and not "RB / R3" in words(),"live keyboard reference")
	device(profile.InputSource.Kind.TOUCH)
	check(focused("fold") and "滑动空白处" in words(),"live touch reference")
	device(profile.InputSource.Kind.PAD,"DualSense")
	check(focused("fold") and "R1 / R3" in words() and "R2 / L2" in words() and "×  确认" in words(),"PlayStation keycaps")
	move(KEY_LEFT,"settings")
	select("settings")
	check(focused("hud_layout") and "调整摇杆与振动" in words(),"settings entry")
	move(KEY_RIGHT,"course_aids")
	move(KEY_DOWN,"hud_opacity")
	var previous:int=profile.hud_opacity
	select("hud_opacity")
	check(profile.hud_opacity==(previous+1)%3 and focused("hud_opacity"),"apply setting without losing focus")
	move(KEY_LEFT,"hud_size")
	move(KEY_UP,"hud_layout")
	move(KEY_UP,"close_settings")
	tap(JOY_BUTTON_B)
	check(focused("settings") and ui.buttons.has("fold"),"back to guide")
	tap(JOY_BUTTON_START)
	check(focused("guide") and ui.pause_rail,"back to rail")
	move(KEY_UP,"resume")
	select("resume")
	check(not g.paused and not ui.visible and not ui.pad_move(KEY_RIGHT),"resume and release focus")
	device(profile.InputSource.Kind.PAD)
	profile.hud_layout=profile.HudLayout.FULL
	tap(JOY_BUTTON_B)
	check(focused("resume") and not ui.buttons.has("fold"),"full layout opens the guide directly")
	move(KEY_UP,"settings")
	select("settings")
	check(ui.back() and focused("settings") and not ui.back(),"no hidden fold on full layout")
	g.action("resume")
	profile.hud_layout=profile.HudLayout.COMPACT

func _mixed_input():
	tap(JOY_BUTTON_START)
	click("guide")
	check(not profile.pad_hint and focused("fold"),"pointer opens guide after gamepad pause")
	move(KEY_LEFT,"settings")
	click("settings")
	check(not profile.pad_hint and focused("hud_layout"),"pointer keeps its click when the guide changes device")
	for down in [true,false]:
		var event:=InputEventKey.new()
		event.keycode=KEY_ESCAPE
		event.pressed=down
		root.push_input(event,true)
	check(focused("settings") and ui.buttons.has("fold"),"Escape restores the guide")
	tap(JOY_BUTTON_B)
	tap(JOY_BUTTON_B)
	check(not g.paused and not ui.visible,"gamepad resumes after keyboard input")

func _languages():
	for lang in [1,2]:
		profile.interface_language=lang
		profile.apply_language()
		tap(JOY_BUTTON_START)
		readable("pause")
		move(KEY_DOWN,"guide")
		select("guide")
		readable("guide")
		move(KEY_LEFT,"settings")
		select("settings")
		readable("settings")
		for i in 3:tap(JOY_BUTTON_B)
		check(not g.paused and not ui.visible,"back to flight from localized settings")
	profile.interface_language=1
	profile.apply_language()

func _career():
	# Enter via the real checkpoint, pending reward and recovery code paths.
	g.pilot.passed=1
	g.pilot.gates_seen=1
	g.pilot.events.append({"gate":1,"perfect":true})
	g.pilot.clock=5.
	g.run.advance(g.pilot,g.valley)
	g.pilot.failed=true
	g.pilot.missed=true
	g._show_result()
	check(g.report.pending and focused("recover"),"recover is the primary action for a pending loss")
	move(KEY_RIGHT,"retry")
	move(KEY_LEFT,"recover")
	select("recover")
	check(g.run.recovered and not ui.visible and not g.pilot.failed,"resume from checkpoint")
	for i in 12:g.recording.sample(.05)
	g.pilot.clock=57.
	g.pilot.victory=true
	g._show_result()
	check(g.result_shown and focused("next") and "X  回放" in words(),"continue to next route")
	readable("career report")
	ui.buttons.retry.disabled=true
	move(KEY_RIGHT,"bay")
	ui.buttons.retry.disabled=false
	move(KEY_LEFT,"retry")
	for i in 3:
		if i==1:
			profile.interface_language=2
			profile.apply_language()
			ui.show_result(g.report)
			readable("English report")
			move(KEY_RIGHT,"retry")
		tap(JOY_BUTTON_X)
		check(g.recording.active and not ui.visible,"report replay "+str(i))
		if g.recording.active:tap(JOY_BUTTON_START if i==1 else JOY_BUTTON_B)
		await process_frame
		check(focused("retry") and not g.recording.active,"restore selection when report reappears "+str(i))
	profile.interface_language=1
	profile.apply_language()
	move(KEY_LEFT,"next")
	select("next")
	for i in 30:
		if not g.transition:break
		await process_frame
	check(g.stage.id==1 and not g.transition and not ui.visible,"next route launched")
	g.action("pause")
	var previous=g.pilot
	ui.buttons.retry.grab_focus()
	select("retry")
	check(previous!=g.pilot and not g.paused and not ui.visible,"retry launched")

func _relay():
	g._change_course(g._new_route(profile.RELAY_ID,false),"",false)
	g.run.bank_leg(g.pilot)
	g.action("pause")
	move(KEY_DOWN,"guide")
	select("guide")
	check("暂停菜单 → 构筑图谱" in words() and "RB / R3" in words(),"relay guide includes build and skills")
	check(ui.back() and focused("guide"),"fold relay guide")
	move(KEY_DOWN,"settings")
	move(KEY_DOWN,"build")
	select("build")
	check(ui.draft.visible and not ui.pad_move(KEY_DOWN),"build owns focus")
	tap(JOY_BUTTON_B)
	check(focused("resume"),"chart back to pause")
	move(KEY_DOWN,"guide")
	move(KEY_DOWN,"settings")
	move(KEY_DOWN,"build")
	move(KEY_DOWN,"finish")
	select("finish")
	check(g.result_shown and g.report.legs==1 and g.report.reason=="安全返航" and focused("retry"),"banked relay returned safely")
	if not g.result_shown:return
	readable("relay report")
	move(KEY_RIGHT,"build")
	select("build")
	check(ui.draft.visible and ui.draft.source=="result","debrief opens the final build")
	tap(JOY_BUTTON_B)
	check(focused("retry"),"chart back to report")
	move(KEY_LEFT,"home")
	move(KEY_RIGHT,"retry")
	select("retry")
	check(g.run.legs==0 and not ui.visible,"fresh relay")

func _free():
	g.action("pause")
	ui.show_pause(true)
	check("切换地标 / 搜索与呼叫" in words() and "Back + LB" in words() and "请求进近" in words(),"free flight shortcuts")
	readable("free flight")
	g.action("resume")
	g.airfield.failure="返航失败"
	g.pilot.failed=true
	g._show_result()
	check(focused("retry") and ui.buttons.has("explore"),"free flight report")
	move(KEY_RIGHT,"explore")
	move(KEY_RIGHT,"bay")
	move(KEY_RIGHT,"home")
	move(KEY_RIGHT,"retry")
	select("retry")
	check(not ui.visible and not g.pilot.failed,"free flight resumes")

func _missions():
	var catalog=load("res://operations/catalog.gd")
	g.action("pause")
	for lang in [1,2]:
		profile.interface_language=lang
		profile.apply_language()
		for id in catalog.TITLES.size():
			profile.operation=id
			ui.show_pause(true)
			check(profile.binding_hint(catalog.tip(id,true,false)) in words() and "Back + RB" in words(),"operation "+str(id))
			readable("operation "+str(id))
			if id==catalog.AEROBATICS:check("起落架" not in words() and "Gear" not in words(),"trick keys replace landing keys")
			if id==catalog.RECON:check("R3" in words() and "K 或 R3" not in words(),"recon camera")
	profile.interface_language=1
	profile.apply_language()
	g.action("resume")
	g.finish_operation(false,0,"任务失败")
	g._show_result()
	check(focused("retry") and "X    精彩回放" in words() and "F3" not in words(),"mission report replay key")
	move(KEY_RIGHT,"operations")
	device(profile.InputSource.Kind.PAD,"Nintendo Switch Pro")
	check(focused("operations") and "Y    精彩回放" in words() and "B  确认" in words(),"Switch button names and selection")
	device(profile.InputSource.Kind.PAD)

func _shadow():
	g.action("pause")
	ui.show_pause(true)
	check("辅助驾驶选线" in words() and "Back + RB" in words(),"shadow route controls")
	g.action("resume")
	g.pilot.failed=true
	g.pilot.missed=true
	g._show_result()
	check(focused("lead3"),"shadow primary retry")
	move(KEY_RIGHT,"bay")
	move(KEY_RIGHT,"routes")
	move(KEY_UP,"rival2")
	device(profile.InputSource.Kind.PAD,"DualSense")
	check("□    精彩回放" in words() and focused("rival2"),"shadow uses the active controller for replay")
	device(profile.InputSource.Kind.PAD)
	ui.close_panel()
	var academy=load("res://platform/academy_panel.gd").new()
	academy.game=g
	g.add_child(academy)
	ui=academy
	ui.show_pause()
	check(focused("resume") and not ui.buttons.has("fold") and not ui.back(),"academy has no guide controls")
	check(ui.pad_move(KEY_LEFT) and focused("home"),"academy focus wraps")
	ui.close_panel()

func _classic():
	tap(JOY_BUTTON_START)
	move(KEY_DOWN,"guide")
	select("guide")
	check("RB / R3" in words() and "长按 0.7 秒" in words(),"classic guide")
	move(KEY_LEFT,"settings")
	select("settings")
	check(focused("hud_layout") and not ui.buttons.has("cockpit_mode"),"classic settings")
	move(KEY_UP,"close_settings")
	select("close_settings")
	check(focused("settings") and ui.back() and focused("guide"),"classic back")
	move(KEY_UP,"resume")
	select("resume")
	check(not g.classic_paused and not ui.visible,"classic resumed")
	tap(JOY_BUTTON_B)
	check(g.classic_paused and focused("resume"),"classic B pauses")
	tap(JOY_BUTTON_B)
	check(not g.classic_paused and not ui.visible,"classic B resumes")
	g.airfield.begin(true)
	tap(JOY_BUTTON_DPAD_RIGHT)
	check(g.airfield.enroute,"classic quick start")
	var gear:float=g.airfield.gear_target
	var flaps:float=g.airfield.flap_target
	tap(JOY_BUTTON_DPAD_DOWN)
	tap(JOY_BUTTON_DPAD_LEFT)
	check(g.airfield.gear_target!=gear and g.airfield.flap_target!=flaps,"classic gear and flaps")
