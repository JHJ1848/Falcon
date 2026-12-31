extends SceneTree
## python tools/job.py godot pad_routes --headless --fixed-fps 30 --quit-after 6000 --script ../tools/flight/check_pad_routes.gd -- --career-sim --low-fx [--pad-manual]
## --pad-preflight only checks the controls and takeoff shortcuts.
## Only the first scene is selected by the harness. A fresh pilot must earn
## each following route and enter it from the preceding result screen.
const PAD:=14
var profile
var game
var manual:=false
var checks:=0
var failures:=0
var finishes:=0
var gates:=0
var beacons:=0
var perfect:=0
var events:=0

func _initialize():
	call_deferred("_run")

func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("PAD_ROUTES FAIL ",game.stage.id+1," ",label)
	return ok

func _send(event:InputEvent):
	event.device=PAD
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	events+=1

func _button(index:int,down:bool):
	var event:=InputEventJoypadButton.new()
	event.button_index=index
	event.pressed=down
	_send(event)

func _tap(index:int):
	_button(index,true)
	_button(index,false)

func _axis(index:int,value:float):
	var event:=InputEventJoypadMotion.new()
	event.axis=index
	event.axis_value=value
	_send(event)

func _stick(want:Vector2):
	# Invert the standard radial response independently of the game code.
	# The only values crossing into the player scene are raw joypad events.
	var strength:=minf(want.length(),1.)
	var radius:=strength
	if strength>0.:
		if profile.pad_curve==1:
			var lo:=0.
			var hi:=1.
			for n in 16:
				var x:=(lo+hi)*.5
				if .6*x+.4*x*x*x<strength:lo=x
				else:hi=x
			radius=(lo+hi)*.5
		radius=lerpf(profile.pad_deadzone,1.,radius)
	var raw:=want.normalized()*radius
	_axis(JOY_AXIS_LEFT_X,raw.x)
	_axis(JOY_AXIS_LEFT_Y,raw.y if profile.invert_y else -raw.y)

func _release():
	_stick(Vector2.ZERO)
	_axis(JOY_AXIS_TRIGGER_RIGHT,0.)
	_axis(JOY_AXIS_RIGHT_X,0.)
	_axis(JOY_AXIS_RIGHT_Y,0.)
	_button(JOY_BUTTON_A,false)

func _preflight():
	_axis(JOY_AXIS_TRIGGER_RIGHT,.7312)
	check(profile.pad_hint and profile.input_source.pad_id==PAD,"pad selected by RT")
	var expected:=Vector2(.32,-.49)
	_stick(expected)
	var command:Vector4=game.input_vector()
	check(command.distance_to(Vector4(expected.x,expected.y,0.,.72))<.001,"left stick + analog RT readback "+str(command))
	_tap(JOY_BUTTON_START)
	check(game.paused and game.overlay.visible and not game.flight_input.enabled,"Start pauses")
	_tap(JOY_BUTTON_START)
	check(not game.paused and not game.overlay.visible and game.flight_input.enabled,"Start resumes")
	check(game.input_vector()==Vector4.ZERO,"held stick and throttle blocked on resume")
	_release()
	_axis(JOY_AXIS_LEFT_X,.09)
	_axis(JOY_AXIS_LEFT_Y,-.09)
	_axis(JOY_AXIS_TRIGGER_RIGHT,.03)
	check(game.input_vector()==Vector4.ZERO,"neutral and trigger dead zones")
	_release()
	var original:int=game.viewmode
	_tap(JOY_BUTTON_X)
	check(game.viewmode!=original,"X changes camera")
	for i in game.MOUNTS.size()-1:_tap(JOY_BUTTON_X)
	check(game.viewmode==original,"camera cycle")
	game.update_pose()
	var facing:Vector3=game.cam.basis.z
	_axis(JOY_AXIS_RIGHT_X,.8)
	_axis(JOY_AXIS_RIGHT_Y,-.55)
	game.update_pose()
	check(game.flight_input.look.length()>.01 and facing.distance_to(game.cam.basis.z)>.005 and game.input_vector()==Vector4.ZERO,"right stick looks without steering")
	_release()
	_button(JOY_BUTTON_A,true)
	check(game.airfield.enroute and game.pilot.clock==0. and game.pilot.speed>125.,"A quick launch")
	check(game.input_vector().z==0.,"launch A does not also sweep wings")
	_button(JOY_BUTTON_A,false)
	_button(JOY_BUTTON_Y,true)
	for i in 3:game._process(.1)
	_button(JOY_BUTTON_Y,false)
	check(game.airfield.enroute and game.pilot.clock>.25,"short Y cannot discard flight")
	_button(JOY_BUTTON_Y,true)
	for i in 8:game._process(.1)
	_button(JOY_BUTTON_Y,false)
	check(game.airfield.phase==game.airfield.Phase.HOLD and game.pilot.speed==0.,"retry on runway")
	print("PAD_ROUTES preflight device=",PAD," curve=",profile.pad_curve," command=",command)

func _takeoff()->bool:
	# Based on tools/verify_sorties.gd. Roll, rotate at VR, climb and
	# cross the start line on the physical runway, including carrier launches.
	var p=game.pilot
	var a=game.airfield
	if not check(a.phase==a.Phase.HOLD and p.clock==0. and p.speed==0. and a.gear==1.,"runway hold"):return false
	if manual:_tap(JOY_BUTTON_LEFT_SHOULDER)
	if not check(p.computer.enabled!=manual,"LB selects requested flight mode"):return false
	var rotated:=false
	var climbed:=false
	var fuel:float=p.engine.fuel_kg
	_axis(JOY_AXIS_TRIGGER_RIGHT,1.)
	if not check(game.input_vector().w>.999,"RT takeoff power"):return false
	for tick in 900:
		if a.vr and not rotated:
			_stick(Vector2(0.,.74))
			rotated=true
		if a.phase==a.Phase.CLIMB and not climbed:
			_stick(Vector2(0.,.32 if manual else 0.))
			climbed=true
		game._process(1./30.)
		if a.enroute or p.failed:break
	_stick(Vector2.ZERO)
	print("PAD_LAUNCH ",game.stage.id+1," VR=",rotated," climb=",climbed," time=",snappedf(a.time,.01)," speed=",snappedf(p.speed,.1)," failure=",a.failure)
	return check(rotated and climbed and a.enroute and not p.failed and a.gear==0. and p.engine.fuel_kg<fuel and p.clock<.04,"physical takeoff")

func _over_ridge(p,top:float)->Vector2:
	# game/menu/demo.gd fly_over_ridge, adapted to an analog stick.
	var distance:float=p.actual.distance_to(p.destination)
	var altitude:=lerpf(p.destination.y+65.,top,smoothstep(500.,2100.,distance))
	var climb:=clampf((altitude-p.actual.y-p.speed*p.heading.y*.46)/230.,-.52,.71)
	var line:Vector3=p.destination-p.actual
	var course:Vector3=p.track_velocity()
	var turn:=clampf(angle_difference(atan2(course.x,-course.z),atan2(line.x,-line.z))*6.,-.79,.79)
	return Vector2(turn if absf(turn)>.002 else 0.,climb if absf(climb)>.01 else 0.)

func _fly()->bool:
	var p=game.pilot
	var top:float=p.actual.y+230.
	if manual:
		var samples:=ceili(p.actual.distance_to(p.destination)/40.)
		for j in range(1,samples):
			var at:Vector3=p.actual.lerp(p.destination,float(j)/samples)
			top=maxf(top,game.valley.ground_y(at)+100.)
	else:
		_axis(JOY_AXIS_TRIGGER_RIGHT,.7312) # .72 dry cruise after trigger dead zone.
	var sweeping:=false
	var mode_held:=true
	var steered:=false
	for tick in 1000:
		if manual:
			_stick(_over_ridge(p,top))
		else:
			# Apply a small two-axis trim, then track the guide and sweep
			# before each gate as in the guided sortie regression.
			if tick==0:_stick(Vector2(.15,.09))
			if tick==4:_stick(Vector2.ZERO)
			var near:bool=p.passed<game.Course.GATES.size() and game.Course.GATES[p.passed]-p.d<285.
			if near!=sweeping:
				sweeping=near
				_button(JOY_BUTTON_A,sweeping)
		game._process(.1)
		steered=steered or (absf(p.request.x)>.002 and absf(p.request.y)>.002)
		mode_held=mode_held and p.computer.enabled!=manual
		if p.failed or p.victory:break
	_release()
	print("PAD_FLIGHT ",game.stage.id+1," ",game.stage.name," mode=","manual" if manual else "assisted"," gates=",p.passed,"/",game.stage.gate_count," time=",snappedf(p.clock,.01)," victory=",p.victory," position=",p.actual," contact=",game.contact.name)
	if not check(p.victory and not p.failed and not game.run.recovered,"live finish"):return false
	check(steered and mode_held,"steering reached flight model in selected mode")
	if not manual:
		var folded:=0
		for crossing in p.events:
			if crossing.fold>.95:folded+=1
		check(folded==game.stage.gate_count and p.passed==folded,"crossed every gate with swept wings")
	gates+=p.passed
	perfect+=p.perfect
	beacons+=game.run.collected
	return true

func _debrief(id:int,credits:int)->bool:
	if not check(game.report.get("won",false) and game.payment>0 and profile.credits==credits+game.payment,"settled on finish"):return false
	var record:Dictionary=profile.record_for(id)
	check((record.mask&profile.MEDAL_FINISH)!=0 and record.runs==1 and is_equal_approx(record.time,game.pilot.clock),"first clear recorded once")
	if id<8:check(game.report.unlocked_id==id+1 and profile.unlocked(id+1),"earned next route")
	_tap(JOY_BUTTON_A)
	await process_frame
	var action:="next" if id<8 else "relay"
	var focus:=root.gui_get_focus_owner()
	if not check(game.result_shown and game.overlay.visible and focus is Button and not focus.disabled and game.overlay.buttons.get(action)==focus,"A opens result with "+action+" selected"):return false
	var paid:int=profile.credits
	game._process(.1)
	check(paid==profile.credits,"reward cannot be repeated")
	finishes+=1
	_tap(JOY_BUTTON_A)
	for i in 90:
		await process_frame
		if not game.transition and game.stage.id!=id:break
	print("PAD_RESULT ",id+1," credits=",paid," action=",action," stage_id=",game.stage.id)
	return check(game.stage.id==id+1 and profile.stage_id==id+1 and not game.transition and not game.result_shown and not game.demo and game.flight_input.enabled,"A enters "+action)

func _run():
	profile=root.get_node("Profile")
	var args:=OS.get_cmdline_user_args()
	if DisplayServer.get_name()!="headless" or not profile.isolated or not args.has("--career-sim") or PAD in Input.get_connected_joypads():
		printerr("Requires isolated headless --career-sim and unused joypad ID ",PAD)
		quit(2)
		return
	manual=args.has("--pad-manual")
	profile.graphics=0
	profile.muted=true
	profile.pad_vibration=false
	profile.stage_id=0
	change_scene_to_file("res://Career.tscn")
	await scene_changed
	game=current_scene
	game.set_process(false)
	await process_frame
	check(profile.stars()==0 and not profile.unlocked(1) and game.airframe==0,"fresh isolated stock pilot")
	_preflight()
	if args.has("--pad-preflight"):
		print("PAD_PREFLIGHT checks=",checks," failures=",failures)
		game.close_player(1 if failures else 0)
		return
	for id in profile.CAREER_STAGES:
		if not check(game.stage.id==id and not game.demo and not game.stage.relay,"expected playable stage"):break
		var credits:int=profile.credits
		if not _takeoff() or not _fly():break
		if not await _debrief(id,credits):break
	_release()
	check(finishes==9 and game.stage.relay and profile.runs[0]==9,"nine live settlements and relay entry")
	print("PAD_ROUTES mode=","manual" if manual else "assisted"," routes=",finishes," gates=",gates," perfect=",perfect," beacons=",beacons," events=",events," checks=",checks," failures=",failures)
	game.close_player(1 if failures else 0)
