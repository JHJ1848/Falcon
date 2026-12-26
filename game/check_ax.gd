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
	var laps=[]
	for mode in [0,1,2]:
		var p=Pilot.new()
		p.actual=Course.center(0)
		p.throttle_trim=0. if mode==0 else 1.
		p.burn_command=mode==2
		for i in range(240):
			p.advance(1./120.,p.assisted(0.,0.,0.,0.))
		laps.append({"speed":p.speed,"thrust_kN":p.engine.thrust*2.,"spent_kg":p.engine.used*2.,"time":p.clock})
		expect(absf(p.clock-2.)<1.e-6 and absf(11410.-p.aircraft_kg-2.*p.engine.used)<.001,"mass_balance_"+str(mode))
	result["two_seconds"]=laps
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
	await pulse(KEY_I)
	expect(current_scene.start,"ignition")
	await pulse(KEY_F)
	for i in range(5):await process_frame
	if current_scene and current_scene.scene_file_path=="res://Flight.tscn":
		expect(current_scene.demo and current_scene.outlets.size()==2 and current_scene.outlets[0].petals.size()==18 and current_scene.outlets[1].petals.size()==18,"two_outlets")
		await pulse(KEY_R)
		expect(not current_scene.demo,"player")
		await pulse(KEY_X)
		expect(current_scene.pilot.throttle_trim>0.,"manual_power")
		await pulse(KEY_Q)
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
