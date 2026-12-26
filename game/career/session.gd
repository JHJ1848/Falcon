extends "res://flight.gd"
# Career and relay share the production rig, contact probes, camera mounts,
# audio, variable-sweep animation and crash simulation with the classic route.
const Stages = preload("res://career/stages.gd")
const Aviator = preload("res://career/aviator.gd")
const Landscape = preload("res://career/landscape.gd")
const Run = preload("res://career/run.gd")
const Overlay = preload("res://career/overlay.gd")
const Nav = preload("res://career/signals.gd")
const STEP = 1./120.
var stage:Dictionary
var run
var paused := false
var result_shown := false
var supply := false
var countdown := 2.
var overlay
var signals
var surface_fx
var deck
var photo
const MOUNTS=[0,4,1,2,3]
const AIRCRAFT_LAYER:=Landscape.AIRCRAFT_LAYER
var report := {}
var relay_distance := 0.
var shake := 0.
var steer := Vector3.ZERO
var transition := false
var hide_instruments := false
var intro := 2.
var lost_focus := false
var prefer_mouse := false
var pointer_anchor := Vector2.ZERO
var pointer := Vector2.ZERO
var pointer_boost := false

func select_flight():
	HUD = preload("res://career/instruments.gd")
	if Profile.stage_id < 0 or not Profile.unlocked(Profile.stage_id):
		Profile.stage_id = 0
	stage = Stages.get_stage(Profile.stage_id)
	pilot = Aviator.new()
	run = Run.new()

func create_panel():
	return Overlay.new()

func create_contact():
	return Contact.new()

func _ready():
	classic=false
	select_flight()
	Course.setup(stage)
	signals = Nav.new()
	super._ready()
	for visual in ship.find_children("*","VisualInstance3D",true,false):visual.layers=1<<(AIRCRAFT_LAYER-1)
	add_child(signals)
	var panels := CanvasLayer.new()
	panels.layer = 9
	add_child(panels)
	overlay = create_panel()
	overlay.game = self
	panels.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	photo=preload("res://career/photo.gd").new()
	photo.game=self
	panels.add_child(photo)
	photo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not Input.get_connected_joypads().is_empty():controller.device=Input.get_connected_joypads()[0]
	_begin_leg("")
	var curtain=RenderQuality.get_node_or_null("Departure")
	if curtain and curtain.get_child_count():curtain.get_child(0).depart()
	if not Profile.isolated:
		Engine.max_fps = RenderQuality.frame_limit()
		if not get_window().has_focus(): action("pause")

func build_space():
	pilot.setup(stage,Profile.levels[airframe],Profile.assist)
	valley = Landscape.new()
	valley.frame_id = airframe
	add_child(valley)
	preload("res://career/escarpment/cliffs.gd").populate(valley)
	valley.illuminate(world,sun)
	if Profile.low_fx():
		world.ssao_enabled = false
		world.glow_enabled = false

func _begin_leg(perk:String,from_checkpoint:=false):
	if crash:
		crash.restore()
		crash = null
	payment = 0
	Profile.result = 0
	rewarded = false
	result_shown = false
	supply = false
	report = {}
	elapsed = 0.
	accumulator = 0.
	transition = false
	paused = false
	shake = 0.
	overlay.close_panel()
	if stage.leg>0 and perk!="cell": pilot.energy=.45
	if from_checkpoint:run.resume_at_gate(pilot)
	else:run.begin(stage,self,perk)
	prefer_mouse = false
	pointer_boost = false
	controller.reset()
	if not contact.has_method("touches_world"):
		contact = create_contact()
		contact.bind(self)
	else:contact.reset_hit()
	if is_instance_valid(surface_fx):surface_fx.free()
	surface_fx=preload("res://career/surface_fx.gd").new()
	add_child(surface_fx)
	surface_fx.setup(self)
	paths = [[],[]]
	steer = pilot.heading
	for t in trails: t.visible=true
	hud.visible = not hide_instruments
	ship.show()
	valley.set_process(true)
	signals.reset()
	soundstage.reset()
	_muffle(false)
	update_pose()
	signals.update(self)
	hud.queue_redraw()

func _travel(next_stage:Dictionary,perk:String):
	transition=true
	_muffle(true)
	overlay.close_panel()
	var curtain=preload("res://career/departure.gd").new()
	curtain.present(next_stage)
	await get_tree().process_frame
	await get_tree().process_frame
	_change_course(next_stage,perk,false)
	curtain.depart()

func _change_course(next_stage:Dictionary,perk:String,automatic:bool):
	# Keep live meshes and camera mounts. A fresh landscape is needed only
	# on a genuine course change. R is a cheap same-stage restart.
	var rebuild = stage.id != next_stage.id or stage.leg != next_stage.leg
	stage = next_stage
	demo = automatic
	pilot = Aviator.new()
	Profile.configure(pilot)
	if rebuild:
		Course.setup(stage)
		remove_child(valley)
		valley.queue_free()
		build_space()
	else:
		pilot.setup(stage,Profile.levels[airframe],Profile.assist)
	intro = 1.1 if not rebuild else 1.8
	countdown = intro
	_begin_leg(perk)

func reset(auto:bool):
	_accept_loss()
	if stage.relay and not demo and run.legs>0 and report.is_empty():
		_settle(true,"安全返航")
	run = Run.new()
	relay_distance = 0.
	_change_course(Stages.get_stage(stage.id),"",auto)

func _notification(what):
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready() and not Profile.isolated:
		if is_instance_valid(overlay) and not paused and not overlay.visible and not pilot.failed and not pilot.victory:
			action("pause")
			lost_focus = true
		Engine.max_fps = 10
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN and is_node_ready() and not Profile.isolated:
		Engine.max_fps = RenderQuality.frame_limit()
		lost_focus = false
	elif what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready() and not leaving:
		_keep_relay()

func _muffle(stop:bool):
	for p in soundstage.layers.values()+prop_sound.players+prop_sound.effects+[signals.readout,signals.ticks]:
		p.stream_paused = stop
	if stop: controller.reset()

func can_recover()->bool:
	return pilot.failed and not demo and not stage.relay and not run.recovered and not run.checkpoint.is_empty()

func _accept_loss():
	# A loss with a checkpoint has a provisional award. Commit only if
	# the pilot actually leaves/retries, so recovering cannot duplicate it.
	if not report.get("pending",false):return
	var reason:String=report.reason
	report={}
	_settle(false,reason)

func _recover():
	if not can_recover() or not report.get("pending",false):return
	pilot=Aviator.new()
	Profile.configure(pilot)
	pilot.setup(stage,Profile.levels[airframe],Profile.assist)
	countdown=1.45
	intro=countdown
	_begin_leg("",true)
	run.announce("已复飞    本局保留通关与收集奖励")

func release_scene():
	if is_instance_valid(signals):signals.stop_audio()
	super.release_scene()

func close_player(exit_status=0):
	if is_instance_valid(signals):signals.stop_audio()
	if not leaving and is_instance_valid(pilot) and run!=null:
		_keep_relay()
	super.close_player(exit_status)

func _keep_relay():
	_accept_loss()
	if not demo and stage.relay and run.legs>0 and report.is_empty():
		_settle(true,"安全返航")

func _menu(page:String):
	_keep_relay()
	release_scene()
	Profile.return_page = page
	get_tree().change_scene_to_file.call_deferred("res://menu/Menu.tscn")

func action(id:String):
	if leaving or transition:return
	# During a supply stop only a new perk or explicit return can end it.
	# Ignore a repeated restart/demo key left down as the previous leg ends.
	if supply and id not in ["magnet","cell","risk","finish"]:return
	match id:
		"pause":
			if pilot.failed or pilot.victory or paused or result_shown:return
			paused = true
			prefer_mouse = false
			pointer_boost = false
			_muffle(true)
			valley.set_process(false)
			hud.queue_redraw()
			overlay.show_pause()
		"resume":
			if not paused or supply or result_shown:return
			overlay.close_panel()
			paused = false
			_muffle(false)
			valley.set_process(true)
			hud.queue_redraw()
		"recover":_recover()
		"retry","demo":
			reset(id=="demo")
		"home","routes","bay":
			_menu(id)
		"next","relay":
			var next_id:int = 9 if id=="relay" else stage.id+1
			if not result_shown or not Profile.choose_stage(next_id):return
			relay_distance = 0.
			run = Run.new()
			_travel(Stages.get_stage(next_id),"")
		"magnet","cell","risk":
			if supply:
				_travel(Stages.get_stage(9,run.legs),id)
		"finish":
			if demo:
				reset(false)
			elif stage.relay and (supply or paused):
				paused = false
				_exit_cabin()
				supply = false
				_muffle(false)
				pilot.victory = true
				_settle(run.legs>0,"安全返航")
				_show_result()

func _menu_key():
	if result_shown:_menu("routes")
	elif supply:action("finish")
	elif paused:action("resume")
	elif pilot.failed or pilot.victory:
		if demo: _menu("routes")
		else: _show_result()
	else:action("pause")

func _unhandled_key_input(e):
	if not e.pressed or e.echo or leaving or transition: return
	match e.keycode:
		KEY_ESCAPE:_menu_key()
		KEY_R:action("retry")
		KEY_F:action("recover")
		KEY_P:action("demo")
		KEY_ENTER,KEY_KP_ENTER:
			if (pilot.failed or pilot.victory) and not demo and not overlay.visible: _show_result()
		KEY_C:
			if not overlay.visible and not pilot.failed:cycle_camera()
		KEY_TAB:
			if not overlay.visible and not pilot.failed:viewmode=0 if viewmode==4 else 4
		KEY_H:
			if overlay.visible:return
			hide_instruments = not hide_instruments
			signals.visible = not hide_instruments and not crash
			hud.visible = not hide_instruments and not crash
		KEY_M:
			Profile.muted = not Profile.muted
			Profile.apply_audio()
			Profile.persist()
		KEY_V:controller.toggle()
		KEY_Q:pilot.throttle_trim = -1.
		KEY_F11:
			Profile.fullscreen=get_window().mode!=Window.MODE_FULLSCREEN
			get_window().mode=Window.MODE_FULLSCREEN if Profile.fullscreen else Window.MODE_WINDOWED
			Profile.persist()
		_:return
	get_viewport().set_input_as_handled()

func _input(e):
	if leaving or not is_node_ready(): return
	if is_instance_valid(photo):
		if photo.active:
			photo.handle(e)
			get_viewport().set_input_as_handled()
			return
		if e is InputEventKey and e.pressed and e.keycode==KEY_F2 and not e.echo:
			photo.open()
			get_viewport().set_input_as_handled()
			return
	if e is InputEventJoypadButton and e.pressed and overlay.visible:
		controller.device=e.device
		if e.button_index==JOY_BUTTON_A:
			var b=get_viewport().gui_get_focus_owner()
			if b is Button and not b.disabled:
				get_viewport().set_input_as_handled()
				b.pressed.emit()
		elif e.button_index in [JOY_BUTTON_B, JOY_BUTTON_START]:
			get_viewport().set_input_as_handled()
			_menu_key()
	# Releasing the mouse must always brake, including over a UI control.
	if e is InputEventMouseButton and not e.pressed:
		if e.button_index==MOUSE_BUTTON_LEFT:prefer_mouse=false
		if e.button_index==MOUSE_BUTTON_RIGHT:pointer_boost=false
	if prefer_mouse and e is InputEventMouseMotion:
		pointer=e.position

func _unhandled_input(e):
	if leaving:return
	if e is InputEventMouseButton and e.pressed and not overlay.visible and not demo and not pilot.failed and not pilot.victory:
		if e.button_index==MOUSE_BUTTON_LEFT:
			pointer_anchor=e.position
			pointer=e.position
			prefer_mouse=true
		if e.button_index==MOUSE_BUTTON_RIGHT:pointer_boost=true
	if e is InputEventJoypadMotion:
		if absf(e.axis_value)>.22:controller.device=e.device
	elif e is InputEventJoypadButton and e.pressed:
		controller.device=e.device
		match e.button_index:
			JOY_BUTTON_START,JOY_BUTTON_B:_menu_key()
			JOY_BUTTON_Y:action("retry")
			JOY_BUTTON_X:
				if not overlay.visible and not pilot.failed:cycle_camera()
			JOY_BUTTON_BACK:controller.toggle()
			JOY_BUTTON_A:
				if can_recover():action("recover")
				elif (pilot.failed or pilot.victory) and not overlay.visible and not demo:_show_result()

func _process(dt):
	if leaving or paused or transition:return
	if result_shown or supply:
		if crash:
			if elapsed<9.:
				elapsed+=dt
				crash.advance(dt)
				surface_fx.advance(dt)
		else:_coast(dt)
		_quiet(dt)
		return
	if pilot.failed or pilot.victory:
		elapsed += dt
		if crash:
			crash.advance(dt)
			surface_fx.advance(dt)
		else:_coast(dt)
		_quiet(dt)
		if demo:
			if elapsed>(6.8 if crash else 2.3):reset(true)
		elif elapsed>(6.25 if crash else (.74 if pilot.failed else 1.08)):
			_show_result()
		return
	if countdown>0.:
		countdown = maxf(0.,countdown-minf(dt,.1))
		update_pose()
		signals.update(self)
		soundstage.drive(pilot,dt,viewmode)
		prop_sound.drive(pilot.engine,dt,.6,.35)
		return
	accumulator += minf(dt,.12)
	while accumulator>=STEP:
		accumulator -= STEP
		var command:Vector4 = input_vector()
		if not demo:
			if pointer_boost:command.w=1.
			if prefer_mouse:
				var steer_mouse := (pointer-pointer_anchor).limit_length(108.)/108.
				var aim := steer_mouse * Vector2(1.,1. if Profile.invert_y else -1.)
				command=pilot.assisted(aim.x,aim.y,command.z,command.w)
		_simulate(command)
		if pilot.failed or pilot.victory:break
	update_pose()
	signals.update(self)
	if pilot.failed or pilot.victory:_end_leg()
	surface_fx.advance(dt)
	soundstage.drive(pilot,dt,viewmode)
	prop_sound.drive(pilot.engine,dt,-1. if viewmode in [2,4] else .62,.335 if viewmode==4 else .52)
	if not demo and not pilot.failed and not pilot.victory:controller.drive(pilot,dt)

func _simulate(command:Vector4):
	pilot.advance(STEP,command)
	if not pilot.failed and not pilot.victory and contact.touches_terrain(pilot,valley):
		pilot.failed = true
	# Evaluate deployed wings and tail at 120 Hz around the timing plane,
	# independent of how many simulation ticks the renderer consumed.
	if not pilot.failed and pilot.passed<Course.GATES.size() and Course.GATES[pilot.passed]-pilot.d<27.:
		_pose_shell(false)
		if contact.touches_portal(pilot):pilot.failed=true
	run.advance(pilot,valley)

func _quiet(dt:float):
	soundstage.drive(pilot,dt,viewmode)
	prop_sound.drive(pilot.engine,dt,0.,0.)

func _settle(won:bool,reason:String):
	if demo or not report.is_empty():return
	report = Profile.settle(stage,run.stats(pilot,won,reason))
	rewarded = true
	payment = report.reward
	if report.best and not stage.relay: run.save_record(pilot)
	if Profile.isolated:
		print("SETTLED ",stage.id," ",JSON.stringify(report))

func _end_leg():
	_exit_cabin()
	prefer_mouse = false
	pointer_boost = false
	controller.reset()
	signals.hide()
	hud.queue_redraw()
	if pilot.failed:
		var reason = "错过第 %d 道航门"%(pilot.passed+1)
		if not pilot.missed:
			crash = Crash.new()
			add_child(crash)
			crash.begin(self,contact)
			reason = contact.name+("触地" if contact.ground_hit else "撞上第 %d 道航门"%(pilot.hit_gate+1))
			if contact.ground_hit and stage.region==0:reason=contact.name+"触水"
		else:signals.pulse(-9.,.68,true)
		if can_recover():
			report=run.stats(pilot,false,reason)
			report.pending=true
			report.reward=Profile.partial_credits(stage.id,report.distance,stage.length,report.score)
		else:_settle(false,reason)
		return
	if demo:return
	signals.pulse(-12.,1.21)
	if stage.relay:
		run.bank_leg(pilot)
		relay_distance = run.distance_done
	else:_settle(true,"")

func _show_result():
	if result_shown or supply or demo:return
	if stage.relay and pilot.victory and report.is_empty():
		supply = true
		overlay.show_supply(Stages.get_stage(9,run.legs))
	elif not report.is_empty():
		result_shown = true
		if crash:crash.hud.hide()
		hud.hide()
		overlay.show_result(report)

func _coast(dt:float):
	# Let the jet clear the timing line and bank into open sky as results arrive.
	if result_shown or supply:elapsed+=dt
	var t = elapsed
	var k = 1.-exp(-t*.82)
	var forward:Vector3 = pilot.heading
	var frame = Basis.looking_at(forward,Vector3.UP)
	var at:Vector3 = pilot.actual+forward*154.*k + Vector3.UP*pow(k,2.)*48.
	at.y = maxf(at.y,valley.ground_y(at)+7.)
	ship.position = at
	ship.basis = frame*Basis(Vector3.BACK,lerpf(-pilot.bank,-.33,k))*Basis(Vector3.RIGHT,.28*k+.025)
	for trail in trails:trail.visible=false
	for fx in fuel:fx.set_shader_parameter("stamp",pilot.clock+t)
	for m in motors:m.set_shader_parameter("stamp",pilot.clock+t)
	var orbit:float = -.69*k+sin(t*.28)*.17
	var eye = at+frame*Vector3(35.*sin(orbit),8.+6.*k,36.*cos(orbit))
	var eye_d = 1.-exp(-dt*5.)
	cam.global_position = cam.global_position.lerp(eye,eye_d)
	var target_basis = Basis.looking_at((at+Vector3.UP*2.-cam.global_position).normalized(),Vector3.UP)
	cam.basis = cam.basis.slerp(target_basis,eye_d)
	cam.fov = lerpf(cam.fov,47.,eye_d)

func cycle_camera():
	viewmode=MOUNTS[(MOUNTS.find(viewmode)+1)%MOUNTS.size()]

func _exit_cabin():
	if not is_instance_valid(deck) or not deck.visible:return
	deck.hide()
	cam.near=.17
	cam.set_cull_mask_value(AIRCRAFT_LAYER,true)

func _fly_from_deck(axes:Basis):
	if not is_instance_valid(deck):
		deck=preload("res://career/cockpit/deck.gd").new()
		cam.add_child(deck)
		deck.setup(self)
	deck.show()
	cam.set_cull_mask_value(AIRCRAFT_LAYER,false)
	cam.near=.025
	cam.fov=74.
	var t:float=pilot.clock
	var eye:Vector3=pilot.actual+ship.basis*Vector3(0.,1.26,-2.7)
	if Profile.shake:
		eye+=axes*Vector3(sin(51*t),cos(61*t),0.)*(.0008+.002*pilot.engine.burner)
	var base:=Course.direction(pilot.d+49.)
	var ahead:Vector3=pilot.heading if stage.get("free",false) else base.slerp(pilot.heading,.42).normalized()
	cam.position=eye
	cam.look_at(eye+ahead,Vector3.UP)
	cam.rotate_object_local(Vector3.RIGHT,-.051)
	if Profile.sway:cam.rotate_object_local(Vector3.BACK,-pilot.bank*.82)
	deck.advance(get_process_delta_time())

func update_camera(axes:Basis):
	if viewmode==4:
		_fly_from_deck(axes)
		return
	_exit_cabin()
	if viewmode!=0:
		super.update_camera(axes)
		return
	var dt := clampf(get_process_delta_time(),.001,.08)
	var speed_gain := smoothstep(142.,228.,pilot.speed)
	# Keep the horizon legible while allowing the ship to slip across frame.
	# Aim along the local course rather than pointing a hundred metres past a
	# turn with the unfiltered lateral velocity of a keyboard correction.
	var along := Course.direction(pilot.d+39.)
	var want:Vector3 = along.lerp(pilot.heading,.27).normalized()
	steer = want if steer.length_squared()<.5 else steer.slerp(want,1.-exp(-dt*6.7)).normalized()
	var basis = Basis.looking_at(steer,Vector3.UP)
	var lead:Vector3 = pilot.actual
	var t:float = pilot.clock
	var start := smoothstep(0.,1.,countdown/intro)
	var boost:float = pilot.engine.burner
	var eye:Vector3 = lead+basis*Vector3(3.8*start-1.02*sin(pilot.bank),7.6+2.*speed_gain-3.2*start,
		(40. if airframe==2 else 34.)+speed_gain*3.7-start*9.)
	var floor_y:float = valley.ground_y(eye)
	eye.y = maxf(floor_y+2.5,eye.y)
	var target := lead+Vector3.UP*(5.2+speed_gain*.8-3.4*start)+steer*5.
	var bank_trim:float = -pilot.bank*.15 if Profile.sway else 0.
	if Profile.shake:
		var impulse := exp(-absf(t-run.last_gate)*9.) if run else 0.
		eye += Vector3(sin(54.*t),cos(61.*t),sin(44.*t))*(.008+.022*boost+.063*impulse+.015*absf(pilot.roll_rate))
	cam.position = eye
	cam.look_at(target,Vector3.UP)
	cam.rotate_object_local(Vector3.BACK,bank_trim)
	cam.fov = 58.5 + speed_gain*5.4 + 1.8*boost - start*4.
