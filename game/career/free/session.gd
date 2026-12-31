extends "res://career/session.gd"
const Travel=preload("res://career/free/logbook.gd")

func select_flight():
	HUD=preload("res://career/free/hud.gd")
	var id:=clampi(Profile.free_variant,0,8)
	stage=Stages.get_stage(id)
	stage["free"]=true
	stage.length=9000.
	stage.gate_count=0
	stage.name="自由飞行"
	pilot=FreePilot.new()
	run=Travel.new()
	Profile.manual=true

func create_panel():
	return preload("res://career/free/panels.gd").new()

func reset(_auto:bool):
	if not is_node_ready():return
	demo=false
	pilot=FreePilot.new()
	Profile.configure(pilot)
	pilot.setup(stage,Profile.levels[airframe])
	run=Travel.new()
	countdown=0.
	_begin_leg("")

func _menu_key():
	if result_shown:_menu("operations" if operation else "explore")
	else:super._menu_key()

func _unhandled_key_input(e):
	if e.pressed and not e.echo and not paused and not pilot.failed:
		if e.keycode==KEY_G:
			action("cycle")
			get_viewport().set_input_as_handled()
			return
	super._unhandled_key_input(e)

func _unhandled_input(e):
	if Profile.interrupted:return
	if not overlay.visible and not pilot.failed and e is InputEventJoypadButton and e.pressed:
		if e.button_index==JOY_BUTTON_RIGHT_SHOULDER:
			action("cycle")
			get_viewport().set_input_as_handled()
			return
	super._unhandled_input(e)

func action(id:String):
	if leaving:return
	match id:
		"routes","explore":_menu("explore")
		"demo":return
		"cycle":
			if paused or pilot.failed or pilot.victory or not airfield.enroute or airfield.guidance:return
			if operation:
				operation.command(KEY_G)
				return
			run.next_mark(true)
			signals.pulse(-15.,1.13,true)
		_:super.action(id)

func _simulate(command:Vector4):
	if airfield.before_step(STEP,command):
		if operation and airfield.phase==airfield.Phase.LANDING:operation.step(STEP)
		return
	pilot.advance(STEP,command)
	airfield.check_landing(pilot,STEP)
	_pose_shell(false)
	if not pilot.failed and airfield.phase==airfield.Phase.FLIGHT and contact.touches_world(pilot,valley):pilot.failed=true
	var before:float=run.last_ping
	run.advance(pilot,valley)
	if operation:operation.step(STEP)
	if expedition:expedition.step(STEP)
	if run.last_ping!=before:
		signals.pulse(-9.,1.11)
		controller.tone=.52

func _process(dt):
	super._process(dt)
	if paused or leaving or pilot.failed or (expedition and Profile.dynamic_weather):return
	var agl:float=pilot.actual.y-valley.ground_y(pilot.actual)
	# As the view rises, fade the remote mesh boundary into sky rather
	# than letting the mountain horizon end in a rectangular platform.
	var haze:float=smoothstep(170.,1260.,agl)
	world.fog_density=valley.ENVIRONMENTS[stage.region][stage.weather][4]*(.72 if Profile.grade==2 else 1.)+.00065*haze

func _end_leg():
	if operation:
		end_operation()
		return
	if expedition:expedition.abort()
	_exit_cabin()
	disarm_controls()
	controller.reset()
	signals.hide()
	hud.queue_redraw()
	if not airfield.failure.is_empty():
		report={"reason":airfield.failure,"paid":run.paid,"won":false}
		return
	crash=Crash.new()
	add_child(crash)
	crash.begin(self,contact)
	var label:String="触水" if contact.ground_hit and stage.region==0 and contact.point.y<.1 else ("触地" if contact.ground_hit else "碰撞")
	report={"reason":contact.name+label,"paid":run.paid,"won":false}

func update_camera(axes:Basis):
	if viewmode!=0:
		super.update_camera(axes)
		return
	_exit_cabin()
	var dt:=clampf(get_process_delta_time(),.001,.08)
	var position_now:Vector3=pilot.actual
	var nose:Vector3=pilot.heading
	steer=nose if steer.length_squared()<.5 or steer.dot(nose)<-.98 else steer.lerp(nose,1.-exp(-dt*9.7)).normalized()
	var track:=Basis.looking_at(steer,Vector3.UP if absf(steer.y)<.999 else Vector3.BACK)
	var kick:=smoothstep(145.,227.,pilot.speed)
	var distance:float=(39.6 if airframe==2 else 35.)+kick*3.
	var eye:Vector3=position_now+track*Vector3(-1.09*sin(pilot.bank),8.49,distance)
	eye.y=maxf(valley.ground_y(eye)+3.1,eye.y)
	if Profile.shake:
		var t:float=pilot.clock
		eye+=Vector3(sin(49.*t),cos(53.*t),sin(37.*t))*(.006+.025*pilot.engine.burner+(.11 if pilot.stalling else 0.))
	cam.position=eye
	cam.look_at(position_now+track*Vector3(0.,5.2,-3.),Vector3.UP)
	if Profile.sway:cam.rotate_object_local(Vector3.BACK,-pilot.bank*.31)
	cam.fov=60.
