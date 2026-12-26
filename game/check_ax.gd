extends SceneTree
const Pilot=preload("res://pilot.gd")
const Course=preload("res://course.gd")
var ok=true
var result={}
func _initialize():
	call_deferred("suite")
func expect(passed:bool,label:String):
	result[label]=passed
	if not passed:
		push_error(label)
		ok=false
func pulse(code):
	var e=InputEventKey.new()
	e.keycode=code
	e.pressed=true
	Input.parse_input_event(e)
	await process_frame
	var release=InputEventKey.new()
	release.keycode=code
	Input.parse_input_event(release)
	await process_frame
func suite():
	root.get_node("Profile").quick_start=true # Separate ground tests in tools/verify_sorties.gd.
	var laps=[]
	var jets=[]
	for mode in [0,1,2]:
		var p=Pilot.new()
		p.actual=Course.center(0)
		p.throttle_trim=0. if mode==0 else 1.
		p.burn_command=mode==2
		for i in range(240):
			p.advance(1./120.,p.assisted(0.,0.,0.,0.))
		laps.append({"speed":p.speed,"thrust_kN":p.engine.thrust*2.,"spent_kg":p.engine.used*2.,"time":p.clock})
		jets.append(p.engine.plume())
		expect(absf(p.clock-2.)<1.e-6 and absf(11410.-p.aircraft_kg-2.*p.engine.used)<.001,"mass_balance_"+str(mode))
	result["two_seconds"]=laps
	expect(jets[0]>.30 and jets[0]<jets[1] and jets[1]<jets[2],"idle_dry_reheat_plume")
	expect(laps[0].speed<laps[1].speed and laps[1].speed<laps[2].speed and laps[1].spent_kg<laps[2].spent_kg,"throttle_matters")
	for correct in [true,false]:
		var p=Pilot.new()
		p.actual=Course.center(0)
		for i in range(3600):
			var sweep=1. if correct and p.d>=2345. and p.d<3360. else 0.
			p.advance(1./120.,p.assisted(0.,0.,sweep,0.))
			if p.failed or p.victory:break
		result["assisted_"+str(correct)]=[p.passed,p.narrow_clearance,p.clock,p.failed]
		expect((p.passed==5 and p.victory and not p.failed) if correct else (p.failed and p.passed==3 and p.narrow_clearance<0.),"sweep_"+str(correct))
	change_scene_to_file("res://Bench.tscn")
	await scene_changed
	expect(current_scene.state.plume()==0. and not current_scene.trail.visible,"bench_shutdown")
	await pulse(KEY_I)
	expect(current_scene.start,"ignition")
	await pulse(KEY_F)
	for i in range(5):await process_frame
	if current_scene and current_scene.scene_file_path=="res://Flight.tscn":
		expect(not current_scene.demo and current_scene.outlets.size()==2 and current_scene.outlets[0].petals.size()==18 and current_scene.outlets[1].petals.size()==18,"two_outlets")
		await pulse(KEY_R)
		expect(not current_scene.demo and current_scene.pilot.navigating,"player")
		var jet=current_scene.pilot
		expect(jet.computer.enabled and jet.engine.burner==0. and current_scene.fuel[0].get_shader_parameter("power")>.4,"assisted_cruise")
		var position:Vector3=jet.actual
		await pulse(KEY_F1)
		expect(jet==current_scene.pilot and not jet.computer.enabled and position.distance_to(jet.actual)<18.,"instant_takeover")
		var motion:=InputEventMouseMotion.new()
		motion.relative=Vector2(128.,-72.)
		root.push_input(motion,true)
		await process_frame
		await process_frame
		var command:Vector4=current_scene.pilot.request
		expect(command.x>.7 and command.y>.35 and not current_scene.pilot.burn_command,"steer_without_button")
		var mouse:=InputEventMouseButton.new()
		mouse.button_index=MOUSE_BUTTON_LEFT
		mouse.pressed=true
		root.push_input(mouse,true)
		await process_frame
		expect(current_scene.pilot.burn_command and current_scene.pilot.request.x==command.x,"independent_boost")
		mouse.pressed=false
		root.push_input(mouse,true)
		mouse.button_index=MOUSE_BUTTON_RIGHT
		mouse.pressed=true
		root.push_input(mouse,true)
		await process_frame
		expect(current_scene.flight_input.stick==Vector2.ZERO and not current_scene.pilot.burn_command,"recenter")
		expect(current_scene.fuel[0].get_shader_parameter("power")>.4 and current_scene.fuel[1].get_shader_parameter("power")>.4,"both_jets_after_release")
		var sweep_key:=InputEventKey.new()
		sweep_key.keycode=KEY_SPACE
		sweep_key.pressed=true
		Input.parse_input_event(sweep_key)
		for i in 3:await process_frame
		expect(current_scene.pilot.fold>0. and current_scene.pilot.fold<1.,"wing_actuator")
		sweep_key.pressed=false
		Input.parse_input_event(sweep_key)
		for i in 5:await process_frame
		expect(current_scene.pilot.fold==0.,"wing_release")
		await pulse(KEY_X)
		expect(current_scene.pilot.throttle_trim>0.,"manual_power")
		await pulse(KEY_Q)
		expect(current_scene.pilot.skills.active==current_scene.airframe*2 and current_scene.pilot.throttle_trim>0.,"skill_q")
		await pulse(KEY_E)
		expect(current_scene.pilot.skills.active==current_scene.airframe*2+1,"skill_e")
		await pulse(KEY_T)
		expect(current_scene.pilot.throttle_trim<0.,"auto_power")
		await pulse(KEY_B)
		for i in range(5):await process_frame
		expect(current_scene and current_scene.scene_file_path=="res://Bench.tscn","return")
	else:expect(false,"flight")
	var f=FileAccess.open("res://../checks/integration.json",FileAccess.WRITE)
	f.store_string(JSON.stringify(result,"  "))
	f.close()
	print("INTEGRATION ",JSON.stringify(result))
	# In fixed-fps smoke tests simulated seconds can pass before the audio worker runs once.
	var deadline=Time.get_ticks_msec()+340
	while Time.get_ticks_msec()<deadline:
		OS.delay_msec(10)
		await process_frame
	quit(0 if ok else 2)
