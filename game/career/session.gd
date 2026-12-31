extends "res://flight.gd"
# Career and relay share the production rig, contact probes, camera mounts,
# audio, variable-sweep animation and crash simulation with the classic route.
const Stages = preload("res://career/stages.gd")
const Aviator = preload("res://career/aviator.gd")
const Landscape = preload("res://career/landscape.gd")
const WorldContact = preload("res://career/free/contact.gd")
const Run = preload("res://career/run.gd")
const Overlay = preload("res://career/overlay.gd")
const Nav = preload("res://career/signals.gd")
const STEP = 1./120.
var stage:Dictionary
var run
var paused := false
var result_shown := false
var supply := false
var _ended := false
var _finish_cut:=0
var countdown := 0. # Kept for legacy photo and demonstration consumers.
var overlay
var signals
var surface_fx
var deck
var cockpit_aviation:=true
var speed_lens = preload("res://career/speed_lens.gd").new()
var photo
const MOUNTS=[0,4,1,2,3]
const AIRCRAFT_LAYER:=Landscape.AIRCRAFT_LAYER
var report := {}
var relay_distance := 0.
var relay_drive
var relay_fx
var _standby
var shake := 0.
var steer := Vector3.ZERO
var transition := false
var hide_instruments := false
var _force_launch:=false
var lost_focus := false

func select_flight():
	HUD = preload("res://career/instruments.gd")
	if Profile.stage_id < 0 or not Profile.unlocked(Profile.stage_id):
		Profile.stage_id = 0
	pilot = FreePilot.new() if Profile.manual else Aviator.new()
	stage = _new_route(Profile.stage_id,not Profile.manual)

func _new_route(id:int,automatic:bool)->Dictionary:
	run=Run.new()
	relay_distance=0.
	if id==Profile.RELAY_ID and not automatic:
		run.build=load("res://career/relay/loadout.gd").new()
		run.build.bay.start(Profile.active)
		return run.build.stage_for(0)
	return Stages.get_stage(id)

func create_panel():
	return Overlay.new()

func _ready():
	classic=false
	Profile.activity_changed.connect(_session_activity)
	select_flight()
	Course.setup(stage)
	signals = Nav.new()
	super._ready()
	for visual in ship.find_children("*","VisualInstance3D",true,false):
		if visual.layers!=0:visual.layers=1<<(AIRCRAFT_LAYER-1)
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
	controller.device=Profile.input_source.pad_id
	recording=preload("res://career/recording.gd").new()
	panels.add_child(recording)
	recording.attach(self)
	_begin_leg("")
	var curtain=RenderQuality.get_node_or_null("Departure")
	if curtain and curtain.get_child_count():curtain.get_child(0).depart()
	if not Profile.isolated:
		Engine.max_fps = RenderQuality.frame_limit()
		if not get_window().has_focus(): action("pause")

func build_space():
	pilot.setup(stage,Profile.levels[airframe])
	valley = Landscape.new()
	valley.frame_id = airframe
	add_child(valley)
	preload("res://career/escarpment/cliffs.gd").populate(valley)
	if stage.get("free",false) and Profile.operation==1:
		preload("res://operations/catalog.gd").build_slalom(valley)
	valley.illuminate(world,sun)
	if Profile.low_fx():
		world.ssao_enabled = false
		world.glow_enabled = false

func _begin_leg(perk:String,from_checkpoint:=false):
	speed_lens.clear()
	jets.reset()
	if wash:wash.hide()
	if crash:
		crash.restore()
		crash = null
	payment = 0
	Profile.result = 0
	rewarded = false
	result_shown = false
	_ended = false
	supply = false
	report = {}
	elapsed = 0.
	accumulator = 0.
	transition = false
	paused = false
	shake = 0.
	overlay.close_panel()
	run.tally.reset()
	if from_checkpoint:run.resume_at_gate(pilot)
	else:run.begin(stage,self,perk)
	if stage.relay and not demo:run.build.bay.apply(pilot)
	if not is_instance_valid(airfield) or airfield.get_parent()!=valley:
		open_airfield()
		if stage.get("free",false) and Profile.operation<0:
			expedition=preload("res://expedition/world.gd").new()
			valley.add_child(expedition)
			expedition.build(self)
	if not stage.get("free",false) or Profile.operation>=0:expedition=null
	valley.prepare_draw(cam)
	if Profile.operation>=0 and not demo:
		if not operation:
			operation=preload("res://operations/operations.gd").new()
			add_child(operation)
		operation.tally=run.tally
		operation.begin(self,Profile.operation)
	airfield.begin(not (demo or from_checkpoint) and (stage.relay or _force_launch or not Profile.quick_start))
	if stage.relay and not demo and Profile.quick_start and not _force_launch:airfield.fast_start()
	_force_launch=false
	countdown=0.
	recording.reset()
	arm_controls()
	controller.reset()
	# Reuse the spatial index across retries only on the same landscape.
	if not demo and contact is WorldContact and contact.terrain_id==valley.get_instance_id():
		contact.reset_hit()
	else:
		contact=Contact.new() if demo else WorldContact.new()
		contact.bind(self)
	relay_drive=null
	if stage.relay and not demo:
		if not relay_fx:
			relay_fx=load("res://career/relay/effects.gd").new()
			add_child(relay_fx)
			relay_fx.setup(self)
			overlay.prepare_relay()
		relay_drive=load("res://career/relay/drive.gd").new()
		relay_drive.install(self,run.build)
	if relay_fx:relay_fx.tune(relay_drive)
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
	disarm_controls()
	_muffle(true)
	overlay.close_panel()
	var primed:=is_instance_valid(_standby)
	var curtain=_standby if primed else preload("res://career/departure.gd").new()
	_standby=null
	curtain.present(next_stage)
	await get_tree().process_frame
	await get_tree().process_frame
	if primed:
		while curtain.moving:await get_tree().process_frame
	elif next_stage.relay:await curtain.warm()
	_change_course(next_stage,perk,false)
	curtain.depart()

func _release_standby():
	if is_instance_valid(_standby):_standby.abandon()
	_standby=null

func _exit_tree():
	_release_standby()
	super._exit_tree()

func _swap_aircraft():
	_exit_cabin()
	if is_instance_valid(deck):deck.free()
	if crash:
		crash.restore()
		crash=null
	recording.retire_model()
	if relay_fx:relay_fx.shell.reparent(relay_fx,false)
	for trail in trails:trail.free()
	trails.clear()
	outlets.clear()
	controls.clear()
	wings.clear()
	ship.free()
	jets=preload("res://propulsion/flight_jets.gd").new()
	prop_sound.configure_flight(airframe,Profile.levels[airframe][0])
	_mount_aircraft()
	for visual in ship.find_children("*","VisualInstance3D",true,false):
		if visual.layers!=0:visual.layers=1<<(AIRCRAFT_LAYER-1)
	if relay_fx:relay_fx.rebind()

func _change_course(next_stage:Dictionary,perk:String,automatic:bool):
	# Keep live meshes and camera mounts. A fresh landscape is needed only
	# on a genuine course change. R is a cheap same-stage restart.
	var frame:int=run.build.bay.active if next_stage.relay and not automatic else Profile.active
	var swap:bool=frame!=airframe
	var rebuild = swap or stage.id != next_stage.id or stage.leg != next_stage.leg or stage.seed!=next_stage.seed
	stage = next_stage
	demo = automatic
	var carry = pilot.computer if next_stage.leg>0 and not demo and pilot.navigating else null
	pilot = Aviator.new() if demo else FreePilot.new()
	airframe=frame
	Profile.configure(pilot,airframe)
	if swap:_swap_aircraft()
	if carry:
		pilot.computer.enabled=carry.enabled
		pilot.computer.spent=carry.spent
	if rebuild:
		Course.setup(stage)
		remove_child(valley)
		valley.queue_free()
		build_space()
	else:
		pilot.setup(stage,Profile.levels[airframe])
	countdown = 0.
	_begin_leg(perk)

func reset(auto:bool):
	_accept_loss()
	if stage.relay and not demo and run.legs>0 and report.is_empty():
		_settle(true,"安全返航")
	_change_course(_new_route(stage.id,auto),"",auto)

func _session_activity(active:bool):
	if not is_node_ready() or leaving:return
	if not Profile.isolated:Engine.max_fps=RenderQuality.frame_limit() if active else 10
	lost_focus=not active
	if active:return # Stay on the pause screen until the pilot explicitly resumes.
	disarm_controls()
	controller.reset()
	if recording.active:recording.playing=false
	if photo.active:photo._drag=0
	if not paused and not overlay.visible and not pilot.failed and not pilot.victory:
		action("pause")

func _notification(what):
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready() and not leaving:
		_keep_relay()

func _muffle(stop:bool):
	if stop:speed_lens.clear()
	radio.pause(stop)
	for p in soundstage.layers.values()+prop_sound.players+prop_sound.effects+[signals.readout,signals.ticks]+signals.feedback:
		p.stream_paused = stop
	if stop: controller.reset()

func can_recover()->bool:
	return not operation and pilot.failed and not demo and not stage.relay and not run.recovered and not run.checkpoint.is_empty()

func _accept_loss():
	# A loss with a checkpoint has a provisional award. Commit only if
	# the pilot actually leaves/retries, so recovering cannot duplicate it.
	if not report.get("pending",false):return
	var reason:String=report.reason
	report={}
	_settle(false,reason)

func _recover():
	if not can_recover() or not report.get("pending",false):return
	var carry=pilot.computer
	pilot=FreePilot.new()
	Profile.configure(pilot)
	pilot.computer.enabled=carry.enabled
	pilot.computer.spent=carry.spent
	pilot.setup(stage,Profile.levels[airframe])
	countdown=0.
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

func continue_relay():
	if not supply or transition or run.build.opened or not report.is_empty():return
	if not run.build.bay.deploy(run.build):return
	_travel(run.build.next_stage,"")

func action(id:String):
	if leaving or transition:return
	# During a supply stop only a new perk or explicit return can end it.
	# Ignore a repeated restart/demo key left down as the previous leg ends.
	if supply and id!="finish":return
	match id:
		"pause":
			if pilot.failed or pilot.victory or paused or result_shown:return
			paused = true
			disarm_controls()
			_muffle(true)
			valley.set_process(false)
			hud.queue_redraw()
			overlay.show_pause()
		"resume":
			if Profile.interrupted or not paused or supply or result_shown:return
			overlay.close_panel()
			paused = false
			arm_controls()
			_muffle(false)
			valley.set_process(true)
			hud.queue_redraw()
		"recover":_recover()
		"retry","demo":
			if id=="demo" and operation:return
			reset(id=="demo")
		"home","routes","bay","operations","pilot":
			_menu(id)
		"next","relay":
			var next_id:int = 9 if id=="relay" else stage.id+1
			if not result_shown or not Profile.choose_stage(next_id):return
			_travel(_new_route(next_id,false),"")
		"finish":
			if demo:
				reset(false)
			elif stage.relay and (supply or paused) and (not supply or run.build.opened or run.build.bay.ready):
				paused = false
				_exit_cabin()
				supply = false
				_muffle(false)
				pilot.victory = true
				_ended=true # Only the legs reaching their finish have been banked.
				_settle(run.legs>0,"安全返航")
				_show_result()

func _menu_key():
	if result_shown:_menu("operations" if operation else "routes")
	elif supply:action("finish")
	elif paused:
		if not overlay.back():action("resume")
	elif pilot.failed or pilot.victory:
		if demo: _menu("routes")
		else: _show_result()
	else:action("pause")

func skills_available()->bool:
	return super.skills_available() and not paused and not transition

func _switch_driver():
	if not paused and not overlay.visible:
		use_system(KEY_F1)

func _unhandled_key_input(e):
	if not e.pressed or e.echo or leaving or transition: return
	if flight_input.enabled and not paused and not overlay.visible:
		if airfield.command(e.keycode):
			get_viewport().set_input_as_handled()
			return
		if airfield.phase==airfield.Phase.FLIGHT:
			if operation and e.keycode==KEY_K:
				operation.command(KEY_K)
				get_viewport().set_input_as_handled()
				return
			if expedition and e.keycode==KEY_J:
				expedition.command(KEY_J)
				get_viewport().set_input_as_handled()
				return
	match e.keycode:
		KEY_ESCAPE:_menu_key()
		KEY_R:action("retry")
		KEY_B:
			if relay_drive and not pilot.victory and not pilot.failed:
				var shortcut:=not paused
				if not paused:action("pause")
				overlay.show_build(shortcut)
		KEY_F:action("recover")
		KEY_P:action("demo")
		KEY_ENTER,KEY_KP_ENTER:
			if (pilot.failed or pilot.victory) and not demo and not overlay.visible: _show_result()
		KEY_C:
			if not overlay.visible and not pilot.failed:cycle_camera()
		KEY_TAB:
			if not overlay.visible and not pilot.failed:viewmode=0 if viewmode==4 else 4
		KEY_F7,KEY_F8,KEY_F9,KEY_F10:
			if viewmode!=4 or paused or overlay.visible or pilot.failed or pilot.victory:return
			if e.keycode==KEY_F7 and Profile.cockpit_mode!=0:
				Profile.cockpit_mode=0
				Profile.persist()
			if not is_instance_valid(deck) or deck.mode!=Profile.cockpit_mode or not deck.visible:update_pose()
			if not is_instance_valid(deck):return
			match e.keycode:
				KEY_F7:deck.cycle_sensor()
				KEY_F8:deck.cycle_layout()
				KEY_F9:deck.set_inspection(not deck.inspecting)
				KEY_F10:
					cockpit_aviation=not cockpit_aviation
					deck.display.aviation=cockpit_aviation
					deck.display.queue_redraw()
		KEY_F6:
			if viewmode==4 and not paused and not overlay.visible and not pilot.failed:
				Profile.cockpit_mode=1-Profile.cockpit_mode
				Profile.persist()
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
		KEY_F1:_switch_driver()
		KEY_Q,KEY_E,KEY_T:
			if not paused and not overlay.visible:use_system(e.keycode)
		KEY_F11:
			Profile.fullscreen=get_window().mode!=Window.MODE_FULLSCREEN
			get_window().mode=Window.MODE_FULLSCREEN if Profile.fullscreen else Window.MODE_WINDOWED
			Profile.persist()
		_:return
	get_viewport().set_input_as_handled()

func _input(e):
	observe_device(e)
	if pilot and pilot.victory and not demo and not supply and not result_shown and not paused and not overlay.visible:
		if (e is InputEventScreenTouch and e.pressed) or (e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT):
			get_viewport().set_input_as_handled()
			_show_result()
			return
	if leaving or not is_node_ready(): return
	if relay_drive and overlay.draft.visible:
		if overlay.draft.handle(e):get_viewport().set_input_as_handled()
		return
	if is_instance_valid(deck) and deck.inspecting:
		if e is InputEventKey and e.pressed and e.keycode in [KEY_ESCAPE,KEY_F2,KEY_F3,KEY_TAB,KEY_C,KEY_F6]:
			deck.set_inspection(false)
			if e.keycode==KEY_ESCAPE:
				get_viewport().set_input_as_handled()
				return
		elif not paused and not transition and not overlay.visible and deck.panel_input(e):
			get_viewport().set_input_as_handled()
			return
	if is_instance_valid(recording) and not photo.active:
		if recording.active:
			recording.handle(e)
			get_viewport().set_input_as_handled()
			return
		if e is InputEventKey and e.pressed and e.keycode==KEY_F3 and not e.echo:
			recording.open()
			get_viewport().set_input_as_handled()
			return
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
	if not paused and not transition and not overlay.visible:flight_input.handle(e)

func _unhandled_input(e):
	if leaving:return
	if e is InputEventJoypadMotion:
		if Profile.pad_hint:controller.device=Profile.input_source.pad_id
	elif e is InputEventJoypadButton and e.pressed:
		controller.device=e.device
		match e.button_index:
			JOY_BUTTON_START,JOY_BUTTON_B:_menu_key()
			JOY_BUTTON_Y:action("retry")
			JOY_BUTTON_LEFT_SHOULDER:_switch_driver()
			JOY_BUTTON_X:
				if not overlay.visible and not pilot.failed:cycle_camera()
			JOY_BUTTON_BACK:controller.toggle()
			JOY_BUTTON_DPAD_DOWN,JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT:
				if not flight_input.enabled or overlay.visible:return
				if operation and Profile.operation==2:
					var kind:=[JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN,JOY_BUTTON_DPAD_RIGHT].find(e.button_index)
					airfield.command(KEY_1+kind)
				else:
					match e.button_index:
						JOY_BUTTON_DPAD_UP:airfield.command(KEY_I)
						JOY_BUTTON_DPAD_DOWN:airfield.command(KEY_L)
						JOY_BUTTON_DPAD_LEFT:airfield.command(KEY_N)
						JOY_BUTTON_DPAD_RIGHT:airfield.command(KEY_ENTER)
			JOY_BUTTON_RIGHT_STICK:
				if operation and not overlay.visible and airfield.enroute:operation.command(KEY_K)
				elif expedition and not overlay.visible and airfield.enroute:expedition.command(KEY_J)
			JOY_BUTTON_A:
				if airfield.phase==airfield.Phase.PARKED and not paused:airfield.command(KEY_U)
				elif airfield.phase==airfield.Phase.HOLD and not paused:airfield.command(KEY_ENTER)
				elif can_recover():action("recover")
				elif (pilot.failed or pilot.victory) and not overlay.visible and not demo:_show_result()

func _process(dt):
	if leaving or paused or transition or Profile.interrupted:return
	if relay_drive and not pilot.failed and not pilot.victory:dt*=relay_drive.slow
	run.tally.advance(dt)
	if operation and pilot.victory and run.tally.age<1.5:hud.queue_redraw()
	airfield.advance(dt)
	if result_shown or supply:
		if crash:
			if elapsed<9.:
				elapsed+=dt
				crash.advance(dt)
				surface_fx.advance(dt)
		elif not operation and airfield.failure.is_empty():_coast(dt*.15 if supply else dt)
		_quiet(dt)
		return
	if pilot.failed or pilot.victory:
		_finish_leg_once()
		elapsed += dt
		if crash:
			crash.advance(dt)
			surface_fx.advance(dt)
		elif not operation and airfield.failure.is_empty():_coast(dt)
		_quiet(dt)
		if demo:
			if elapsed>(6.8 if crash else 2.3):reset(true)
		elif elapsed>(6.25 if crash else (.74 if pilot.failed else finish_length())):
			_show_result()
		return
	accumulator += minf(dt,.12)
	while accumulator>=STEP:
		accumulator -= STEP
		_simulate(input_vector())
		if not demo:recording.sample(STEP)
		if pilot.failed or pilot.victory:break
	if relay_drive:relay_fx.sync(dt)
	update_pose()
	signals.update(self)
	signals.confirm(run.tally)
	if pilot.failed or pilot.victory:_finish_leg_once()
	surface_fx.advance(dt)
	soundstage.drive(pilot,dt,viewmode)
	prop_sound.drive(pilot.engine,dt,-1. if viewmode in [2,4] else .62,.335 if viewmode==4 else .52)
	if not demo and not pilot.failed and not pilot.victory:controller.drive(pilot,dt)

func _simulate(command:Vector4):
	if airfield.before_step(STEP,command):return
	var water:float=run.high_water if relay_drive else 0.
	if relay_drive:relay_drive.before(pilot,STEP)
	pilot.advance(STEP,command)
	if pilot.navigating:
		_pose_shell(false)
		if not pilot.victory and (not relay_drive or pilot.clock>=relay_drive.invincible) and contact.touches_world(pilot,valley):
			if not relay_drive or not relay_drive.protect(pilot,contact):pilot.failed=true
		run.advance(pilot,valley)
		if relay_drive and not pilot.failed:
			relay_drive.after(pilot,run,STEP,maxf(0.,run.high_water-water))
		if operation:operation.step(STEP)
		return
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
	_release_standby()
	var stats:Dictionary=run.stats(pilot,won,reason)
	if relay_drive:stats["relay_summary"]=run.build.summary()
	report = Profile.settle(stage,stats)
	rewarded = true
	payment = report.reward
	if report.best and not stage.relay: run.save_record(pilot)
	if Profile.isolated:
		print("SETTLED ",stage.id," ",JSON.stringify(report))

func _finish_leg_once():
	if _ended:return
	speed_lens.clear()
	_ended=true
	_end_leg()

func _end_leg():
	if operation:
		end_operation()
		return
	_exit_cabin()
	disarm_controls()
	controller.reset()
	signals.hide()
	hud.queue_redraw()
	if pilot.failed:
		var reason = airfield.failure if not airfield.failure.is_empty() else "错过第 %d 道航门"%(pilot.passed+1)
		if not pilot.missed:
			crash = Crash.new()
			add_child(crash)
			crash.begin(self,contact)
			reason = contact.name+("触地" if contact.ground_hit else "撞上第 %d 道航门"%(pilot.hit_gate+1))
			if pilot.navigating and not contact.ground_hit:reason=contact.name+"碰撞"
			if contact.ground_hit and stage.region==0 and contact.point.y<.1:reason=contact.name+"触水"
		else:signals.pulse(-9.,.68,true)
		if can_recover():
			report=run.stats(pilot,false,reason)
			report.pending=true
			report.reward=Profile.partial_credits(stage.id,report.distance,stage.length,report.score)
		else:_settle(false,reason)
		return
	if demo:return
	signals.pulse(-12.,1.21)
	_finish_cut=posmod(stage.region+stage.leg/3+airframe,3)
	radio.effect("line",[1.,1.09,.91][_finish_cut])
	radio.say("complete",true)
	if stage.relay:
		run.bank_leg(pilot)
		run.build.bay.dock(pilot,stage,run)
		run.build.arrive(stage,pilot,run)
		relay_distance = run.distance_done
	else:_settle(true,"")

func _show_result():
	if result_shown or supply or demo:return
	if pilot.failed or pilot.victory:_finish_leg_once()
	if stage.relay and pilot.victory and report.is_empty():
		supply = true
		hud.hide()
		overlay.show_supply(run.build.next_stage)
		_standby=preload("res://career/departure.gd").new()
		_standby.standby(run.build.next_stage)
	elif not report.is_empty():
		result_shown = true
		if crash:crash.hud.hide()
		hud.hide()
		if operation:overlay.show_operation(report)
		else:overlay.show_result(report)

func finish_length()->float:
	if Profile.still:return .58
	if operation:return 1.08
	return 1.66 if stage.relay else 1.85

func _coast(dt:float):
	# Let the jet clear the timing line and bank into open sky as results arrive.
	if result_shown or supply:elapsed+=dt
	var t:float=elapsed
	var film:bool=not demo and pilot.victory and not Profile.still
	if film:
		# Slow only the photograph. Timing, final speed and rewards have
		# already been frozen on the simulation frame that crossed the line.
		t=.315*minf(elapsed,1.37)+maxf(0.,elapsed-1.37)
		if not supply and not result_shown:hud.queue_redraw()
	var k = 1.-exp(-t*.82)
	var forward:Vector3 = pilot.heading
	var frame := flight_axes()
	var at:Vector3 = pilot.actual+forward*154.*k + Vector3.UP*pow(k,2.)*48.
	at.y = maxf(at.y,valley.ground_y(at)+7.)
	ship.position = at
	ship.basis = frame*Basis(Vector3.BACK,lerpf(-pilot.bank,-.33,k))*Basis(Vector3.RIGHT,.28*k+.025)
	for trail in trails:trail.visible=false
	var orbit:float=-.69*k+sin(t*.28)*.17
	var boom:=Vector3(35.*sin(orbit),8.+6.*k,36.*cos(orbit))
	var lens:=47.
	if film:
		var stage_cut:=smoothstep(.04,.52,elapsed)*(1.-smoothstep(1.54,2.75,elapsed))
		var first:float=[-1.,1.,-1.][_finish_cut]
		var scale:=1.12 if airframe==2 else 1.
		var arc:=Vector3(22.*first,3.5+4.*k,15.)
		if _finish_cut==1:arc=Vector3(18.5,1.5+3.*k,8.+6.*k)
		elif _finish_cut==2:arc=Vector3(-31.,4.1+6.*k,-25.+elapsed*26.)
		boom=boom.lerp(arc*scale,stage_cut)
		lens=lerpf(lens,[43.,54.,35.][_finish_cut],stage_cut)
	var eye:Vector3=at+frame*boom
	if film:eye.y=maxf(valley.ground_y(eye)+2.4,eye.y)
	var eye_d = 1.-exp(-dt*(10. if film else 5.))
	cam.global_position = cam.global_position.lerp(eye,eye_d)
	var target_basis = Basis.looking_at((at+Vector3.UP*2.-cam.global_position).normalized(),Vector3.UP)
	cam.basis = cam.basis.slerp(target_basis,eye_d)
	cam.fov = lerpf(cam.fov,lens,eye_d)
	jets.coast(t,cam)

func cycle_camera():
	viewmode=MOUNTS[(MOUNTS.find(viewmode)+1)%MOUNTS.size()]

func disarm_controls():
	if is_instance_valid(deck):deck.suspend()
	super.disarm_controls()

func _exit_cabin():
	if not is_instance_valid(deck) or not deck.visible:return
	deck.hide()
	cam.near=.17
	cam.set_cull_mask_value(AIRCRAFT_LAYER,true)

func _fly_from_deck(axes:Basis):
	var previous:Array=[]
	if is_instance_valid(deck) and deck.mode!=Profile.cockpit_mode:
		previous=deck.display.layout_state()
		deck.free()
	if not is_instance_valid(deck):
		deck=preload("res://career/cockpit/deck.gd").new()
		cam.add_child(deck)
		deck.setup(self)
		deck.display.restore_layout(previous)
	deck.show()
	cam.set_cull_mask_value(AIRCRAFT_LAYER,false)
	cam.near=.025
	cam.fov=74.
	var t:float=airfield.time if airfield and not demo else pilot.clock
	var eye:Vector3=pilot.actual+ship.basis*Vector3(0.,1.26,-2.7)
	if Profile.shake:
		eye+=axes*Vector3(sin(51*t),cos(61*t),0.)*(.0008+.002*pilot.engine.burner)
	var base:=Course.direction(pilot.d+49.)
	var ahead:Vector3=base.lerp(pilot.heading,.42).normalized() if demo else pilot.heading
	cam.position=eye
	cam.look_at(eye+ahead,Vector3.UP if absf(ahead.y)<.999 else Vector3.BACK)
	cam.rotate_object_local(Vector3.RIGHT,-.051)
	if Profile.sway and not demo:
		# The pilot rolls with the airframe. Mount the eye slightly below the nose line.
		cam.basis=ship.basis.orthonormalized()*Basis(Vector3.RIGHT,-.078)
	elif Profile.sway:cam.rotate_object_local(Vector3.BACK,-pilot.bank*.82)

func apply_glance():
	var dt:=get_process_delta_time()
	var survey:bool=viewmode==4 and deck.sensor_mode==2
	if viewmode==4:deck.focus=move_toward(deck.focus,1. if deck.inspecting else 0.,dt*3.9)
	var focus:float=deck.focus if viewmode==4 else 0.
	var offset=flight_input.glance(cam,viewmode,pilot.actual,valley,dt,survey,focus)
	if focus>0. or survey:
		speed_lens.clear()
		var aspect:float=cam.get_viewport().get_visible_rect().size.aspect()
		var zoom:=clampf(rad_to_deg(2.*atan(.575/aspect)),39.,74.)
		cam.fov=lerpf(cam.fov,zoom,smoothstep(0.,1.,focus))
	else:
		speed_lens.update(self,dt)
	if viewmode==4:
		# The cockpit is mounted under the camera. Keep the console fixed
		# relative to the airframe while the pilot turns their head.
		deck.basis=offset.transposed()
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
	var want:Vector3 = pilot.heading
	if demo:want=Course.direction(pilot.d+39.).lerp(want,.27).normalized()
	steer = want if steer.length_squared()<.5 or steer.dot(want)<-.98 else steer.lerp(want,1.-exp(-dt*8.5)).normalized()
	var basis = Basis.looking_at(steer,Vector3.UP if absf(steer.y)<.999 else Vector3.BACK)
	var lead:Vector3 = pilot.actual
	var t:float = pilot.clock
	var start := 0.
	var boost:float = pilot.engine.burner
	var eye:Vector3 = lead+basis*Vector3(3.8*start-1.02*sin(pilot.bank),7.6+2.*speed_gain-3.2*start,
		(40. if airframe==2 else 34.)+speed_gain*3.7-start*9.)
	var floor_y:float = valley.ground_y(eye)
	eye.y = maxf(floor_y+2.5,eye.y)
	var target := lead+Vector3.UP*(5.2+speed_gain*.8-3.4*start)+steer*5.
	var bank_trim:float = -pilot.bank*.15 if Profile.sway else 0.
	var vector_hit:float=0.
	if pilot.skills.active==5 and not Profile.still:
		vector_hit=smoothstep(0.,.105,pilot.skills.elapsed)*exp(-pilot.skills.elapsed*3.2)
		eye+=basis.z*(vector_hit*3.8)
		if Profile.sway:bank_trim-=vector_hit*pilot.aileron*.32
	if Profile.shake:
		var impulse := exp(-absf(t-run.last_gate)*9.) if run else 0.
		eye += Vector3(sin(54.*t),cos(61.*t),sin(44.*t))*(.008+.022*boost+.063*impulse+.015*absf(pilot.roll_rate))
	cam.position = eye
	cam.look_at(target,Vector3.UP)
	cam.rotate_object_local(Vector3.BACK,bank_trim)
	cam.fov = 58.5 + (speed_gain*5.4 if demo else 0.) - start*4.
	if Profile.speed_lens:cam.fov += 1.8*boost + 10.*vector_hit

func route_started():
	super.route_started()
	if relay_drive:relay_drive.launched(pilot)
	# Replace only the very first trajectory point. The run ID, medals,
	# challenge seed and personal record still belong to this sortie.
	run.previous=pilot.actual
	run.previous_t=0.
	if pilot.navigating:
		pilot.start_range=pilot.actual.distance_to(pilot.destination)
		if not run.history.is_empty():run.history[0]=Vector4(pilot.actual.x,pilot.actual.y,pilot.actual.z,0.)
	else:
		run.highest=pilot.actual.y
		run.top_speed=pilot.speed
	if not is_instance_valid(operation) and not stage.get("free",false):run.announce("正式航线    计时开始")

func trigger_emergency():
	pilot.systems.emergency(pilot)

func finish_operation(won:bool,points:int,detail:String):
	if not operation or not report.is_empty():return
	var distance:float=maxf(0.,pilot.d) if pilot.navigating else run.traveled
	report=Profile.settle_operation(Profile.operation,run.uid,won,points,pilot.clock,distance,stage.region)
	report.reason=detail
	report.seconds=pilot.clock
	report.distance=distance
	report.won=won
	report.score=points
	rewarded=true
	payment=report.reward
	pilot.victory=won
	pilot.failed=not won
	if won and Profile.operation==5 and Profile.update_ghost(stage.id,pilot.clock):run.save_record(pilot)
	if not contact.touched_root:radio.say("complete" if won else "missed",true)
	if recording:recording.mark("任务完成" if won else "任务结束",4.)

func end_operation():
	_exit_cabin()
	disarm_controls()
	controller.reset()
	signals.hide()
	if not operation.finished:operation.abort(airfield.failure if airfield.failure!="" else "战机损毁")
	if contact.touched_root:
		crash=Crash.new()
		add_child(crash)
		crash.begin(self,contact)
		if not report.won:report.reason=contact.name+("触地" if contact.ground_hit else "碰撞")
	hud.queue_redraw()

func rearm():
	if leaving or operation or not stage.get("free",false) or airfield.phase!=airfield.Phase.PARKED:return
	_force_launch=true
	reset(false)
