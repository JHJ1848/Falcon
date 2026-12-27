extends SceneTree
# godot --headless --path game --script ../tools/release/check_input.gd -- --career-sim
var passed:=0
var failed:=0
var profile

func _initialize():
	call_deferred("_run")

func expect(value:bool,label:String):
	if value:passed+=1
	else:
		failed+=1
		print("FAIL ",label)

func button(input,which:int,down:bool,point:=Vector2.ZERO):
	var e:=InputEventMouseButton.new()
	e.button_index=which
	e.pressed=down
	e.position=point
	input.handle(e)

func motion(input,point:Vector2):
	var e:=InputEventMouseMotion.new()
	e.position=point
	e.relative=point
	input.handle(e)

func key(code:int,down:bool):
	var e:=InputEventKey.new()
	e.keycode=code
	e.physical_keycode=code
	e.pressed=down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _desktop():
	var input=load("res://systems/flight_input.gd").new()
	for mode in 3:
		profile.steering_mode=mode
		input.set_flying(true)
		motion(input,Vector2(156,-156))
		var first:Vector4=input.sample(Vector4.ZERO)
		if mode==0:
			expect(first==Vector4(1,1,0,0),"relative mouse without drag")
			button(input,MOUSE_BUTTON_RIGHT,true)
			expect(input.sample(Vector4.ZERO)==Vector4.ZERO,"right click center")
			key(KEY_W,true)
			expect(input.sample(Vector4.ZERO)==Vector4.ZERO,"W for view only")
			key(KEY_W,false)
		else:
			expect(first==Vector4.ZERO,"legacy ignores free motion")
			key(KEY_W,true)
			key(KEY_D,true)
			expect(input.sample(Vector4.ZERO)==Vector4(1,1,0,0),"legacy WASD")
			key(KEY_ALT,true)
			expect(input.sample(Vector4.ZERO)==Vector4.ZERO,"legacy view")
			key(KEY_ALT,false)
			key(KEY_W,false)
			key(KEY_D,false)
			button(input,MOUSE_BUTTON_RIGHT,true)
			expect(input.sample(Vector4.ZERO).w==1.,"legacy boost")
			button(input,MOUSE_BUTTON_RIGHT,false)
		button(input,MOUSE_BUTTON_LEFT,true,Vector2(185,350))
		expect(input.sample(Vector4.ZERO).w==float(mode==0),"left button binding")
		if mode==2:
			motion(input,Vector2(185,296))
			expect(is_equal_approx(input.sample(Vector4.ZERO).y,.5),"108 unit drag lever")
			profile.invert_y=true
			expect(is_equal_approx(input.sample(Vector4.ZERO).y,-.5),"inverted lever")
			profile.invert_y=false
			motion(input,Vector2(685,350))
			expect(input.sample(Vector4.ZERO).x==1.,"drag limit")
		button(input,MOUSE_BUTTON_LEFT,false)
		expect(input.sample(Vector4.ZERO)==Vector4.ZERO,"release")
		key(KEY_SHIFT,true)
		expect(input.sample(Vector4.ZERO).w==1.,"shift boost")
		key(KEY_SHIFT,false)
		input.set_flying(false)
		expect(input.sample(Vector4.ONE)==Vector4.ZERO,"disarm")

func touch(deck,id:int,pos:Vector2,down:bool):
	var e:=InputEventScreenTouch.new()
	e.index=id
	e.position=pos
	e.pressed=down
	deck._input(e)

func drag(deck,id:int,pos:Vector2):
	var e:=InputEventScreenDrag.new()
	e.index=id
	e.position=pos
	deck._input(e)

func tap(deck,zone:String):
	deck._process(0.)
	if not deck._zones.has(zone):
		expect(false,"touch zone "+zone)
		return
	var pos:Vector2=deck._zones[zone].get_center()
	touch(deck,4,pos,true)
	touch(deck,4,pos,false)
	deck._process(0.)

func _menu_response(menu):
	# One input dispatch must move the entire highlight, even when two
	# buttons are crossed in the same frame. Never depend on wall time.
	var pilot:Button=menu.buttons.pilot
	var other:Button=menu.buttons.settings
	var pane:ColorRect=pilot.get_child(0)
	var ev:=InputEventMouseMotion.new()
	ev.position=pilot.get_global_rect().get_center()
	ev.relative=Vector2(10.,1.)
	root.push_input(ev,true)
	expect(pane.visible and pane.material.get_shader_parameter("hover")==1.,"pointer highlights immediately")
	ev.position=other.get_global_rect().get_center()
	root.push_input(ev,true)
	expect(not pane.visible and pane.material.get_shader_parameter("hover")==0.,"pointer clears previous highlight immediately")
	expect(other.get_child(0).material.get_shader_parameter("hover")==1.,"fast pointer entry")
	key(KEY_SHIFT,true)
	key(KEY_SHIFT,false)
	expect(menu.buttons.fly.get_node("FocusRing").visible,"keyboard focus restored after mouse input")
	expect(not other.get_child(0).visible,"keyboard clears stale pointer highlight")
	expect(Engine.max_fps==root.get_node("RenderQuality").frame_limit(),"desktop menu respects frame limit")

	var history:Array=profile.logbook.history
	profile.logbook.history=[]
	for i in 16:
		profile.logbook.history.append({"frame":i%3,"mode":"巡航","won":i%2==0,"seconds":10.+i,"distance":2000.,"xp":10,"cr":1})
	ev.position=pilot.get_global_rect().get_center()
	root.push_input(ev,true)
	for down in [true,false]:
		var click:=InputEventMouseButton.new()
		click.position=ev.position
		click.button_index=MOUSE_BUTTON_LEFT
		click.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
		click.pressed=down
		root.push_input(click,true)
	expect(menu.page=="pilot" and menu.screen.modulate.a==1. and menu.board.sheet.is_visible_in_tree(),"record sheet visible on mouse release")
	if menu.page!="pilot":menu.act("pilot")
	var shell:Control=menu.board.body
	var first:Control=menu.board.sheet
	menu.buttons.older.pressed.emit()
	menu.buttons.older.pressed.emit()
	expect(menu.board.page==2 and menu.buttons.older.disabled and menu.buttons.newer.has_focus(),"last record page")
	menu.buttons.newer.pressed.emit()
	menu.act("ledger1")
	var report:Control=menu.board.sheet
	expect(not menu.buttons.has("older") and not first.visible,"no hidden paging buttons on reports")
	menu.act("ledger2")
	menu.act("ledger1")
	expect(menu.board.sheet==report and report.visible,"reuse mission report")
	menu.act("ledger0")
	menu.buttons.newer.pressed.emit()
	expect(menu.board.body==shell and menu.board.sheet==first and first.visible and menu.buttons.newer.disabled,"reuse first log page and controls")
	menu.act("log1")
	expect(not shell.visible and not menu.buttons.has("older"),"hidden history relinquishes navigation")
	menu.act("log0")
	expect(menu.board.body==shell and menu.buttons.log0.has_focus() and menu.buttons.older.is_visible_in_tree(),"return to mounted logbook")
	menu.act("back")
	profile.logbook.history=history
	menu.buttons.bay.pressed.emit()
	menu.act("pilot")
	expect(menu.page=="pilot" and menu.pending_bay.is_empty(),"logbook interrupts cold hangar preparation")
	menu.act("back")
	menu.buttons.fly.grab_focus()

func _run():
	profile=root.get_node("Profile")
	if not profile.isolated:
		print("FAIL use -- --career-sim")
		quit(2)
		return
	var store:=OS.get_user_data_dir().replace("\\","/")
	if OS.has_feature("windows") or OS.has_feature("linux"):
		expect(store.ends_with(("godot" if OS.has_feature("linux") else "Godot")+"/app_userdata/夜隼 · 裂谷穿行"),"legacy userdata path")
	profile.still=true
	change_scene_to_file("res://menu/Menu.tscn")
	await scene_changed
	await process_frame
	var menu=current_scene
	expect(menu.buttons.has("about"),"home About button")
	expect(not menu.buttons.about.is_visible_in_tree() and menu.buttons.fly.has_focus(),"secondary commands start folded")
	_menu_response(menu)
	menu.buttons.more.pressed.emit()
	expect(menu.buttons.bench.is_visible_in_tree() and menu.buttons.bench.has_focus(),"drawer focus")
	menu.act("back")
	expect(menu.page=="home" and not menu.more_panel.visible and menu.buttons.more.has_focus(),"back closes drawer first")
	menu.act("more")
	menu.act("about")
	expect(menu.page=="about" and menu.board.info.artist=="JHJ1848" and menu.buttons.has("copy_phone") and menu.buttons.has("copy_mail"),"developer card")
	menu.act("back")
	expect(menu.more_panel.visible and menu.buttons.about.has_focus(),"return to calling drawer")
	menu.act("back")
	menu.act("explore")
	var selected: int = profile.selected
	profile.still=false
	for variant in [7,2]:
		menu.act("variant"+str(variant))
		expect(menu.board.selected==variant and profile.selected==selected,"preview does not change career")
	var photo=menu.field.texture
	menu.playback()
	expect(photo==menu.field.texture and photo==menu.flight_photo(2),"resume the selected airspace")
	profile.still=true
	menu.act("back")
	expect(menu.field.texture==menu.poster and menu.previous_view.texture==null,"leave preview during dissolve")
	menu.act("operations")
	var old_pad:bool=menu.using_pad
	menu.using_pad=true
	menu.act("mission3")
	expect(menu.board.hint.text.contains("LT"),"landing controls for gamepad")
	menu.using_pad=false
	profile.touch_ui=true
	menu.act("mission6")
	expect(menu.board.hint.text.contains("轻触拍摄"),"recon controls for touch")
	profile.touch_ui=false
	menu.using_pad=old_pad
	menu.act("mission4")
	menu.act("sector2")
	menu.act("period1")
	expect(menu.board.selected==4 and menu.board.variant==7 and menu.field.texture==menu.flight_photo(7),"choose formation and time")
	menu.act("back")
	menu.act("routes")
	expect(menu.board.selected==selected and menu.buttons[menu.board.key_for(selected)].has_focus(),"route selection survives previews")
	menu.act("back")
	menu.act("settings")
	var path:="user://flight-test-"+str(Time.get_ticks_usec())+".cfg"
	for layout in [2,1,0]:
		menu.buttons["hud_layout"+str(layout)].pressed.emit()
		expect(profile.hud_layout==layout and profile.save_to(path),"choose HUD layout")
		profile.hud_layout=99
		profile.restore(path)
		expect(profile.hud_layout==layout,"restore HUD layout")
	menu.act("tab_flight")
	var assist:bool=profile.assist
	menu.buttons.assist.pressed.emit()
	expect(profile.assist!=assist and menu.buttons.assist.has_focus(),"switch retains focus")
	menu.buttons.assist.pressed.emit()
	expect(profile.assist==assist,"restore assist switch")
	for mode in [1,2,0]:
		var id:String="steering_mode"+str(mode)
		expect(menu.buttons.has(id),"steering button")
		menu.buttons[id].pressed.emit()
		await process_frame
		expect(profile.steering_mode==mode and menu.board.tab==1,"menu applies "+id)
		expect(profile.save_to(path),"isolated save")
		profile.steering_mode=99
		profile.restore(path)
		expect(profile.steering_mode==mode,"persisted "+id)
	var cfg:=ConfigFile.new()
	cfg.load(path)
	cfg.erase_section_key("pilot","steering_mode")
	cfg.erase_section_key("pilot","hud_layout")
	cfg.save(path)
	profile.hud_layout=2
	profile.restore(path)
	expect(profile.steering_mode==0,"older save defaults to direct")
	expect(profile.hud_layout==0,"older save defaults to compact HUD")
	for suffix in ["",".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	_desktop()
	profile.touch_ui=true
	profile.restore("")
	expect(profile.low_fx() and profile.fps_cap==0 and profile.resolution==0,"mobile defaults")
	profile.free_variant=0
	profile.operation=-1
	profile.quick_start=false
	change_scene_to_file("res://FreeFlight.tscn")
	await scene_changed
	var game=current_scene
	game.set_process(false)
	await process_frame
	var deck=game.touch_deck
	deck._process(0.)
	var field=game.airfield
	expect(deck.visible and field.on_ground() and game.pilot.speed==0.,"mobile runway")
	expect(not deck._zones.has("cam") and deck._zones.has("assist"),"touch essentials")
	tap(deck,"tools")
	expect(deck.drawer_visible() and deck._zones.has("cam"),"touch camera on demand")
	tap(deck,"tools")
	var thrust:Vector2=deck._zones.boost.get_center()
	var center:Vector2=deck._base
	touch(deck,1,thrust,true)
	touch(deck,2,center,true)
	drag(deck,2,center+Vector2(45,-42))
	var axes:Vector4=game.input_vector()
	expect(axes.y>.4 and axes.x>.4 and axes.w==1.,"multitouch")
	drag(deck,2,center)
	var rotated:=false
	for n in 3200:
		if field.vr and not rotated:
			rotated=true
			drag(deck,2,center+Vector2.UP*58.)
		if field.phase==field.Phase.CLIMB:drag(deck,2,center)
		game._simulate(game.input_vector())
		if n%6==0:
			field.advance(.05)
			game.recording.sample(.05)
		if field.enroute or game.pilot.failed:break
	expect(rotated and field.enroute and not game.pilot.failed and field.gear==0.,"touch takeoff and retract")
	touch(deck,2,thrust,false)
	expect(game.input_vector().w==1.,"throttle remains held")
	touch(deck,1,center,false)
	expect(game.input_vector()==Vector4.ZERO,"release off control")
	tap(deck,"tools")
	expect(deck._zones.has("radio") and deck._zones.has("mark"),"exploration tools")
	tap(deck,"tools")
	tap(deck,"ability0")
	expect(game.pilot.skills.active==0,"ability")
	tap(deck,"return")
	expect(field.guidance,"return guidance")
	tap(deck,"gear")
	expect(field.gear_target==1.,"landing gear")
	tap(deck,"flaps")
	expect(field.flap_target==1.,"landing flaps")
	touch(deck,1,thrust,true)
	tap(deck,"pause")
	expect(game.paused and not game.flight_input.touch_boost and not deck.visible,"no stuck touch on pause")
	var pause_menu=game.overlay
	expect(pause_menu.buttons.resume.has_focus() and pause_menu.buttons.has("guide"),"compact pause actions")
	pause_menu.buttons.guide.pressed.emit()
	expect(game.paused and pause_menu.buttons.fold.has_focus(),"expand control reference while paused")
	pause_menu.buttons.fold.pressed.emit()
	expect(game.paused and pause_menu.buttons.guide.has_focus(),"return to pause actions")
	pause_menu.buttons.resume.pressed.emit()
	profile.hud_layout=profile.HudLayout.FULL
	game.action("pause")
	expect(game.paused and pause_menu.buttons.resume.has_focus() and not pause_menu.buttons.has("guide"),"full mode keeps controls expanded")
	pause_menu.buttons.resume.pressed.emit()
	profile.hud_layout=profile.HudLayout.COMPACT
	tap(deck,"tools")
	tap(deck,"review")
	expect(game.recording.active,"replay")
	tap(deck,"exit")
	expect(game.flight_input.enabled and not game.recording.active,"return from replay")
	tap(deck,"tools")
	tap(deck,"photo")
	expect(game.photo.active,"photo")
	tap(deck,"exit")
	expect(game.flight_input.enabled and not game.photo.active,"return from photo")
	print("INPUT ",passed," passed, ",failed," failed")
	game.close_player(int(failed>0))
