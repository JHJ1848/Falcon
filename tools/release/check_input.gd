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
	menu.act("about")
	expect(menu.page=="about" and menu.board.info.artist=="JHJ1848" and menu.buttons.has("copy_phone") and menu.buttons.has("copy_mail"),"developer card")
	menu.act("back")
	menu.act("settings")
	menu.act("tab_flight")
	var path:="user://flight-test-"+str(Time.get_ticks_usec())+".cfg"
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
	cfg.save(path)
	profile.restore(path)
	expect(profile.steering_mode==0,"older save defaults to direct")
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
	game.action("resume")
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
