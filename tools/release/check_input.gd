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

func touch_editor(editor,at:Vector2,to:Vector2):
	var down:=InputEventScreenTouch.new()
	down.index=3
	down.pressed=true
	down.position=at
	expect(editor.handle(down),"editor capture")
	var move:=InputEventScreenDrag.new()
	move.index=3
	move.position=to
	expect(editor.handle(move),"editor drag")
	down.position=to
	down.pressed=false
	expect(editor.handle(down),"editor release")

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

func _preview(game,deck):
	# Exercise the actual desktop bridge and viewport delivery, including an
	# orientation change with unchanged resolution.
	var layout=profile.Layout
	layout.preview="iphone-island"
	var layer:=CanvasLayer.new()
	layer.layer=120
	root.add_child(layer)
	var glass=load(get_script().resource_path.get_base_dir()+"/preview_glass.gd").new()
	layer.add_child(glass)
	await process_frame
	deck._process(0.)
	var left:float=deck._bounds.position.x
	key(KEY_F10,true)
	key(KEY_F10,false)
	await process_frame
	deck._process(0.)
	expect(deck._bounds.position.x<left,"switch cutout side")
	for value in [KEY_F6,KEY_I,KEY_L,KEY_F7,KEY_F9]:key(value,true)
	await process_frame
	var cmd:Vector4=game.input_vector()
	expect(deck._paths.size()==4 and cmd.x>.2 and cmd.y>.2 and cmd.z==1. and cmd.w==1.,"four preview contacts through root viewport")
	for value in [KEY_F6,KEY_I,KEY_L,KEY_F7,KEY_F9]:key(value,false)
	await process_frame
	expect(deck._paths.is_empty() and not game.flight_input.touch_boost,"preview release")
	layout.preview=""
	layout.reverse=false
	layer.queue_free()

func _run():
	profile=root.get_node("Profile")
	if not profile.isolated:
		print("FAIL use -- --career-sim")
		quit(2)
		return
	var store:=OS.get_user_data_dir().replace("\\","/")
	if OS.has_feature("windows") or OS.has_feature("linux"):
		expect(store.ends_with(("godot" if OS.has_feature("linux") else "Godot")+"/app_userdata/夜隼 · 裂谷穿行"),"legacy userdata path")
	profile.interface_language=1
	profile.apply_language()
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
	profile.input_source.init(true)
	menu.act("mission6")
	expect(menu.board.hint.text.contains("轻触拍摄"),"recon controls for touch")
	menu.act("mission8")
	expect(menu.board.hint.text.contains("切换目标"),"recon extraction controls for touch")
	profile.touch_ui=false
	profile.input_source.init(false)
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
	menu.act("tab_sortie")
	var physical:=InputEventJoypadButton.new()
	physical.device=9
	physical.pressed=true
	physical.button_index=JOY_BUTTON_A
	profile.input_source.observe(physical)
	expect(menu.board.hints.liftoff.text.contains("LT") and menu.using_pad,"live settings gamepad hints")
	profile.input_source.disconnect_pad(9,false,true)
	expect(menu.board.hints.liftoff.text.contains("VR") and not menu.using_pad,"disconnect returns touch guide")
	var pointer:=InputEventMouseButton.new()
	pointer.pressed=true
	pointer.button_index=MOUSE_BUTTON_LEFT
	profile.input_source.observe(pointer)
	expect(menu.board.hints.liftoff.text.contains("Ctrl"),"live keyboard hints")
	menu.act("tab_display")
	var path:="user://flight-test-"+str(Time.get_ticks_usec())+".cfg"
	for layout in [3,2,1,0]:
		menu.buttons["hud_layout"+str(layout)].pressed.emit()
		expect(profile.hud_layout==layout and profile.save_to(path),"choose HUD layout")
		profile.hud_layout=99
		profile.restore(path)
		expect(profile.hud_layout==layout,"restore HUD layout")
	menu.act("tab_instruments")
	menu.act("hud_size2")
	menu.act("hud_opacity0")
	menu.act("sweep_toggle")
	menu.act("custom_layout")
	expect(menu.page=="touch_layout" and menu.board.boxes.size()==9,"open HUD editor")
	# A native flip can change insets while the window stays the same size.
	var old_touch:bool=profile.touch_ui
	var screen=profile.Layout
	profile.touch_ui=true
	screen.preview="iphone-island"
	await process_frame
	var before:Rect2=menu.board.bounds
	screen.reverse=true
	await process_frame
	expect(before.position.x>menu.board.bounds.position.x and menu.board.bounds==screen.safe(menu.size),"same-size landscape flip in editor")
	screen.preview=""
	screen.reverse=false
	profile.touch_ui=old_touch
	menu.layout()
	menu.act("preset3")
	menu.act("hand")
	menu.act("float")
	menu.act("gain+1")
	var editor=menu.board
	var start:Vector2=editor.boxes.ability0.get_center()
	var point:=start+Vector2(12,32)
	touch_editor(editor,start,point)
	menu.act("alpha-1")
	menu.act("save_layout")
	expect(profile.touch_layout.preset==3 and profile.touch_layout.left and profile.touch_layout.floating and profile.touch_layout.gain>1.,"custom layout options")
	expect(profile.touch_layout.controls.has("ability0") and profile.touch_layout.controls.ability0.x>=0. and profile.touch_layout.controls.ability0.w<.86,"drag and change a skill button")
	profile.save_to(path)
	profile.restore(path)
	expect(not profile.sweep_toggle and profile.hud_size==2 and profile.hud_opacity==0 and profile.touch_layout.preset==3,"saved display and touch")
	menu.act("custom_layout")
	menu.act("reset_layout")
	menu.act("back")
	expect(profile.touch_layout.preset==3,"cancel retains layout")
	menu.act("custom_layout")
	menu.act("reset_layout")
	menu.act("save_layout")
	expect(profile.touch_layout.preset==2 and profile.touch_layout.controls.is_empty(),"reset saved")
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
	profile.manual=true
	change_scene_to_file("res://Flight.tscn")
	await scene_changed
	var classic=current_scene
	var controls=classic.touch_deck
	controls._process(0.)
	touch(controls,1,controls._zones.boost.get_center(),true)
	tap(controls,"pause")
	var paused_time:float=classic.airfield.time
	classic._process(.1)
	expect(classic.classic_paused and not classic.flight_input.touch_boost and classic.airfield.time==paused_time and not controls.visible and classic.classic_menu.buttons.has("guide"),"classic touch pause stays in flight")
	classic.classic_menu.buttons.guide.pressed.emit()
	expect(classic.classic_menu.buttons.has("settings") and not classic.classic_menu.buttons.has("assist"),"classic has shared reference")
	classic.classic_menu.buttons.resume.pressed.emit()
	controls._process(0.)
	expect(classic.flight_input.enabled and controls._zones.has("boost") and not classic.flight_input.touch_boost,"classic resumes with no stuck thrust")
	profile._activity(Node.NOTIFICATION_APPLICATION_PAUSED)
	profile._activity(Node.NOTIFICATION_APPLICATION_RESUMED)
	expect(classic.classic_paused and not classic.flight_input.enabled,"classic foreground awaits explicit resume")
	classic.classic_menu.buttons.retry.pressed.emit()
	expect(not classic.classic_paused and classic.flight_input.enabled,"classic reset from touch pause")
	classic.release_scene()
	change_scene_to_file("res://FreeFlight.tscn")
	await scene_changed
	var game=current_scene
	game.set_process(false)
	await process_frame
	var deck=game.touch_deck
	deck._process(0.)
	var field=game.airfield
	expect(deck.visible and field.on_ground() and game.pilot.speed==0.,"mobile runway")
	expect(deck._zones.has("cam") and not deck._zones.has("assist"),"camera stays available, assist moves into tray")
	expect(not deck._zones.has("sweep") and not deck._zones.has("ability0") and not deck._zones.has("skip"),"ground phase filters controls")
	tap(deck,"tools")
	expect(deck.drawer_visible() and deck._zones.has("assist"),"touch flight controls on demand")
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
	deck._process(0.)
	var sweep:Vector2=deck._zones.sweep.get_center()
	touch(deck,1,thrust,true)
	touch(deck,2,center,true)
	drag(deck,2,center+Vector2(38,-43))
	touch(deck,3,sweep,true)
	touch(deck,4,deck._zones.ability0.get_center(),true)
	drag(deck,1,sweep)
	var cmd:Vector4=game.input_vector()
	expect(cmd.w==1. and cmd.z==1. and cmd.x>.2 and cmd.y>.2 and game.pilot.skills.active==0,"four simultaneous fingers, throttle still captured over sweep")
	touch(deck,3,center,false)
	touch(deck,4,center,false)
	expect(game.input_vector().z==1. and game.input_vector().w==1.,"sweep remains latched")
	for n in 8:game._simulate(game.input_vector())
	expect(game.pilot.fold>0. and game.pilot.fold<1.,"sweep uses physical actuator")
	tap(deck,"sweep")
	expect(game.input_vector().z==0. and game.input_vector().w==1.,"second tap reverses during travel")
	touch(deck,2,center,false)
	var cancel:=InputEventScreenTouch.new()
	cancel.index=1
	cancel.position=thrust
	cancel.canceled=true
	deck._input(cancel)
	expect(not game.flight_input.touch_boost,"system cancellation releases only owner")
	profile.touch_layout.floating=true
	var edge:Vector2=deck._bounds.position+Vector2(9.,deck._bounds.size.y-12.)
	touch(deck,7,edge,true)
	expect(deck._bounds.encloses(Rect2(deck._base-deck._main.stick.size*.5,deck._main.stick.size)) and game.input_vector().x==0.,"floating stick stays inside safe area and starts at neutral")
	drag(deck,7,edge+Vector2(40.,-40.))
	expect(game.input_vector().x>.3 and game.input_vector().y>.3,"floating stick responds relative to first contact")
	touch(deck,7,edge,false)
	profile.touch_layout.floating=false
	profile.sweep_toggle=false
	touch(deck,1,sweep,true)
	expect(game.input_vector().z==1.,"hold sweep")
	touch(deck,1,thrust,false)
	expect(game.input_vector().z==0.,"release hold off-zone")
	profile.sweep_toggle=true
	expect(game.pilot.skills.active==0,"ability")
	touch(deck,1,thrust,true)
	touch(deck,2,center,true)
	tap(deck,"sweep")
	profile.muted=false
	profile._activity(Node.NOTIFICATION_APPLICATION_PAUSED)
	profile._activity(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	profile.apply_audio()
	expect(game.paused and game.lost_focus and not game.flight_input.touch_boost and deck._paths.is_empty(),"OS interruption releases touches and pauses")
	profile._activity(Node.NOTIFICATION_APPLICATION_RESUMED)
	game.action("resume")
	expect(game.paused and AudioServer.is_bus_mute(0) and not game.flight_input.enabled,"still out of focus")
	profile._activity(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	expect(game.paused and not AudioServer.is_bus_mute(0) and not game.flight_input.enabled,"foreground requires deliberate resume")
	game.action("resume")
	deck._process(0.)
	expect(game.input_vector()==Vector4(0.,0.,1.,0.),"latched sweep preserved without phantom throttle")
	tap(deck,"sweep")
	profile.muted=true
	profile._activity(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	profile._activity(Node.NOTIFICATION_APPLICATION_PAUSED)
	profile._activity(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	profile._activity(Node.NOTIFICATION_APPLICATION_RESUMED)
	expect(game.paused and AudioServer.is_bus_mute(0),"user mute survives reverse order")
	profile.muted=false
	profile.apply_audio()
	game.action("resume")
	deck._process(0.)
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
	expect(pause_menu.buttons.has("settings") and not pause_menu.buttons.has("assist"),"settings replace autopilot")
	var old:int=profile.course_aids
	pause_menu.buttons.settings.pressed.emit()
	pause_menu.buttons.course_aids.pressed.emit()
	expect(game.paused and profile.course_aids==(old+1)%4,"change navigation while paused")
	for n in 3:pause_menu.buttons.course_aids.pressed.emit()
	game._menu_key()
	expect(game.paused and profile.course_aids==old and pause_menu.buttons.settings.has_focus(),"settings return to rail")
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
	profile._activity(Node.NOTIFICATION_APPLICATION_PAUSED)
	profile._activity(Node.NOTIFICATION_APPLICATION_RESUMED)
	expect(game.recording.active and not game.recording.playing and game.paused and not game.overlay.visible,"suspend stays in review")
	tap(deck,"exit")
	expect(game.flight_input.enabled and not game.recording.active,"return from replay")
	tap(deck,"tools")
	tap(deck,"photo")
	expect(game.photo.active,"photo")
	tap(deck,"exit")
	expect(game.flight_input.enabled and not game.photo.active,"return from photo")
	await _preview(game,deck)
	game.pilot.failed=true
	deck._process(0.)
	expect(deck._zones.has("retry") and deck._zones.has("report") and not deck._zones.has("boost"),"touch crash offers recovery instead of keyboard shortcuts")
	print("INPUT ",passed," passed, ",failed," failed")
	game.close_player(int(failed>0))
