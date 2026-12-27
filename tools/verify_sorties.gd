extends SceneTree
# Headless, opt-in checks on production scenes using Profile's isolated store.
# godot --headless --path game --script ../tools/verify_sorties.gd -- --career-sim
const STEP:=1./120.
var profile
var failures:=0
var checks:=0
var trace:=false
var args:=OS.get_cmdline_user_args()

func _initialize():
	call_deferred("_suite")

func check(ok:bool,message:String):
	checks+=1
	if not ok:
		failures+=1
		print("FAIL  ",message)

func _scene(id:int,mission:int,free:bool,quick:=false):
	profile.active=id/3
	profile.free_variant=id
	profile.operation=mission
	profile.stage_id=id
	profile.manual=true
	profile.quick_start=quick
	profile.assist=true
	profile.advanced=args.has("--advanced")
	var path:="res://FreeFlight.tscn" if free else "res://Career.tscn"
	change_scene_to_file(path)
	await scene_changed
	var g=current_scene
	g.set_process(false)
	await process_frame
	return g

func _launch(g):
	var p=g.pilot
	var a=g.airfield
	var here:Vector3=p.actual
	var initial:float=p.engine.fuel_kg
	var label:String=str(g.stage.id)+"/"+str(profile.operation)
	check(a.phase==a.Phase.HOLD and p.speed==0. and a.gear==1. and p.clock==0.,label+" hold")
	check(absf(here.y-a.position.y-a.Site.HEIGHT[g.airframe])<.001,label+" wheel contact")
	for i in 300:g._simulate(Vector4.ZERO)
	check(here.is_equal_approx(p.actual) and p.clock==0. and p.engine.plume()>.3,label+" idle")
	check(not g.skills_available(),label+" inhibit before start")
	var rotating:=false
	var airborne:=false
	var ground_speed:=0.
	var elapsed:=0.
	var start:=0.
	var powered:=Vector4(0.,0.,0.,1.)
	for i in 3300:
		if i==18:check(p.engine.n1>.25 and p.engine.n1<.5 and p.speed<1.,label+" progressive spool")
		if a.vr and not rotating:
			rotating=true
			start=elapsed
			ground_speed=p.speed
		if rotating and elapsed-start>.26:powered.y=.74
		if a.phase==a.Phase.CLIMB:
			airborne=true
			powered.y=0.
		g._simulate(powered)
		if i%6==0:
			a.advance(.05)
			g.recording.sample(.05)
		elapsed+=STEP
		if p.failed or a.enroute:break
	print("DEPART  ",label,"  ",snappedf(elapsed,.01),"s  VR=",snappedf(ground_speed,.1),"  xyz=",p.actual,"  speed=",snappedf(p.speed,.1)," gear=",a.gear,"  ",a.failure)
	check(rotating and airborne and not p.failed and a.enroute,label+" takeoff")
	check(p.clock==0. and p.actual.z<=0. and p.actual.z>=-2. and a.gear==0.,label+" start line")
	check(p.energy==1. and is_equal_approx(initial,p.engine.fuel_kg),label+" prestart budget")
	check(g.run.previous.distance_to(p.actual)<.01 and g.run.previous_t==0.,label+" first datum")
	if not p.failed:
		g._simulate(Vector4.ZERO)
		check(absf(p.clock-STEP)<.00001,label+" clock")
	g.update_pose()
	return not p.failed

func _return(g,already_requested:=false):
	var a=g.airfield
	var p=g.pilot
	var emergency:bool=profile.operation==3
	var label:=str(g.stage.id)
	var id:String=g.run.uid
	var credits:int=profile.credits
	var elapsed:=0.
	if emergency:
		for i in 615:g._simulate(Vector4.ZERO)
		check(p.systems.left_out and p.engine.fuel_kg<=104. and p.engine.fuel_kg>0.,"single engine")
		g.update_pose()
		check(g.fuel[0].get_shader_parameter("power")==0. and g.fuel[1].get_shader_parameter("power")>.25,"left engine inhibited")
	if not already_requested:a.command(KEY_I)
	check(a.guidance and a.recovery.path.size()>2,"pattern acquired")
	var impact:=Vector3.ZERO
	var low:=INF
	var dropped:=false
	var pedal:=InputEventKey.new()
	pedal.keycode=KEY_CTRL
	for i in range(120*163):
		if (emergency or profile.advanced) and a.recovery._left<1350. and not dropped:
			dropped=true
			a.command(KEY_L)
			if profile.advanced:a.command(KEY_N)
		if a.phase==a.Phase.LANDING and profile.advanced and not pedal.pressed:
			pedal.pressed=true
			Input.parse_input_event(pedal)
			Input.flush_buffered_events()
		if i%6==0:
			a.advance(.05)
			g.recording.sample(.05)
		if trace and i%240==0:
			print("   ",i/120,"  ",p.actual," @",snappedf(p.speed,.1)," h=",snappedf(p.actual.y-a.deck_height(p.actual),.01)," g=",a.gear," next=",a.recovery.next," range=",int(a.recovery._left)," gamma=",snappedf(p.gamma,.02))
		g._simulate(Vector4.ZERO)
		elapsed+=STEP
		if a.phase==a.Phase.LANDING and impact.is_zero_approx():impact=p.actual-a.position
		if a.phase==a.Phase.FLIGHT:low=minf(low,p.actual.y-a.deck_height(p.actual))
		if p.failed or p.victory or a.phase==a.Phase.PARKED:break
	if pedal.pressed:
		pedal=pedal.duplicate()
		pedal.pressed=false
		Input.parse_input_event(pedal)
		Input.flush_buffered_events()
	print("ARRIVE  ",label," ",snappedf(elapsed,.01),"s touch=",impact," sink=",snappedf(a.impact_sink,.01)," speed=",snappedf(p.speed,.1)," at=",p.actual," fuel=",snappedf(p.engine.fuel_kg,.1)," paid=",profile.credits-credits," ",a.failure," hit=",g.contact.point)
	check(not p.failed and a.phase==a.Phase.PARKED and p.speed==0.,label+" landing")
	if p.failed:_incident(g)
	if p.failed or a.phase!=a.Phase.PARKED:return
	if a.region==0:check(a.cable and impact.z<=-39.7,"wire capture")
	check(profile.credits>credits and not id.is_empty(),"landing payment")
	var once:int=profile.credits
	profile.record_landing(id,a.region,3000.,90.,true)
	check(profile.credits==once,"no duplicate payment")
	if emergency:
		check(g.report.get("won",false) and g.operation.finished,"mission resolved")
		g._finish_leg_once()
		g._show_result()
		check(g.overlay.visible and g.overlay.buttons.has("operations"),"mission summary")
		return
	a.command(KEY_U)
	for i in 432:g._simulate(Vector4.ZERO)
	await process_frame
	check(g.run.uid!=id and g.airfield.phase==a.Phase.HOLD and g.pilot.clock==0.,"rearm fresh sortie")

func _recording(g):
	var p=g.pilot
	var t:float=p.clock
	var at:Vector3=p.actual
	var money:int=profile.credits
	g.recording.open()
	check(g.recording.active and g.paused,"replay opened")
	for i in 5:
		g.recording.mount=i
		g.recording.seek(i*1.3)
		check(g.cam.transform.is_finite(),"replay camera")
	g.recording.close()
	check(not g.paused and t==p.clock and p.actual==at and money==profile.credits,"playback isolation")

func _incident(g):
	var p=g.pilot
	var c=g.contact
	print("   failure detail: ground=",c.ground_hit," part=",c.touched_root," altitude=",g.valley.ground_y(p.actual)," guide=",g.Course.guide(p.d)," bank=",rad_to_deg(p.bank))
	for obstacle in c._near:
		var bounds:AABB=obstacle.bounds.grow(-15.8)
		if bounds.has_point(c.point):print("   at ",bounds," rock=",obstacle.is_rock)

func _systems():
	var g=await _scene(0,2,true)
	var a=g.airfield
	var p=g.pilot
	var position:Vector3=p.actual
	var display=g.flight_display
	check(not display.drawer_open,"stick starts stowed")
	var toggle:=InputEventKey.new()
	toggle.pressed=true
	toggle.keycode=KEY_F4
	root.push_input(toggle,true)
	check(display.drawer_open and not g.flight_input.boost,"open instruments by keyboard")
	toggle.echo=true
	root.push_input(toggle,true)
	check(display.drawer_open,"ignore key repeat")
	var middle:=InputEventMouseButton.new()
	middle.button_index=MOUSE_BUTTON_MIDDLE
	middle.pressed=true
	root.push_input(middle,true)
	check(not display.drawer_open and not g.flight_input.boost,"mouse button does not command power")
	var stick:=InputEventJoypadButton.new()
	stick.pressed=true
	stick.button_index=JOY_BUTTON_LEFT_STICK
	root.push_input(stick,true)
	check(display.drawer_open and g.controller.device==stick.device,"left stick button")
	g.controller.release_pad()
	g.viewmode=4
	g.update_pose()
	check(g.deck.visible and g.deck.display.taxi and g.deck.display.track.is_finite(),"cockpit on apron")
	g.photo.open()
	toggle.echo=false
	root.push_input(toggle,true)
	check(display.drawer_open and not display.is_visible_in_tree(),"photography owns its input")
	g.photo.switch_lens()
	g.photo.eye=a.position+Vector3(5.,-50.,11.)
	g.photo.place()
	check(g.paused and g.photo.free_lens and g.cam.position.y>a.position.y,"free camera floor")
	g.photo.close()
	check(not g.paused and g.deck.visible and p.actual==position and p.speed==0.,"camera resume")
	g.viewmode=0
	g.update_pose()
	var click:=InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_LEFT
	click.pressed=true
	g._input(click)
	var motion:=InputEventMouseMotion.new()
	motion.relative=Vector2(0.,-95.)
	for i in 2600:
		if a.vr and a.pitch_up==0.:g._input(motion)
		if a.phase==a.Phase.CLIMB:g.flight_input.pointer=Vector2.ZERO
		g._simulate(g.input_vector())
		if a.enroute or p.failed:break
	click.pressed=false
	g._input(click)
	check(a.enroute and not p.failed and g.operation.elapsed==0.,"LMB takeoff with mouse pitch")
	if p.failed:return
	# An unobstructed volume lets this exercise all four physical attitudes
	# independently of the local valley walls.
	p.actual.y=1550.
	p.gamma=0.
	p.yaw=0.
	p.bank=0.
	p.heading=Vector3.FORWARD
	g._simulate(Vector4.ZERO)
	for kind in [2,0,1,3]:
		var early:bool=kind==2
		if kind==3:
			a.command(KEY_4)
			check(p.systems.trick==-1 and "522" in a.hint,"cobra minimum entry speed")
			for tick in 115:g._simulate(Vector4(0.,0.,0.,1.))
		a.command(KEY_1+kind)
		check(p.systems.trick==kind,"engage "+str(kind))
		var peak:float=p.actual.y
		var vertical:=false
		var t:=0
		for tick in 4500:
			if kind==2 and p.systems._inverted>.15 and not p.systems._returning:a.command(KEY_3)
			g._simulate(Vector4.ZERO)
			peak=maxf(peak,p.actual.y)
			vertical=vertical or p.heading.y>.995
			if tick%6==0:g.recording.sample(.05)
			if p.failed or p.systems.trick<0:break
			t=tick
		check(p.systems.trick<0 and p.actual.is_finite() and not p.failed,"complete "+str(kind))
		if early:check(g.operation.variety==0 and g.operation.score==0,"brief inversion gives no credit")
		if kind==1:check(vertical and peak-p.actual.y>300.,"vertical loop")
		print("MANEUVER  ",kind,"  t=",snappedf(t*STEP,.01)," speed=",p.speed," points=",g.operation.score)
		if p.failed:break
	check(g.operation.variety==3 and p.victory and g.report.get("won",false),"scored aerobatics")
	g._process(.04)
	check(g._ended and not g.flight_input.enabled,"operation terminal state")
	g._show_result()
	check(g.overlay.visible and g.overlay.buttons.has("operations"),"result actions")
	_recording(g)
	g.reset(false)
	check(not g._ended and g.operation.variety==0 and g.flight_input.enabled,"new challenge clears terminal state")
	g.airfield.fast_start()
	g.pilot.actual.y=1200.
	g._simulate(Vector4.ZERO)
	g.airfield.command(KEY_3)
	for i in 790:
		if g.pilot.systems._inverted>=2.1:g.airfield.command(KEY_3)
		g._simulate(Vector4.ZERO)
		if g.pilot.systems.trick<0:break
	check(g.operation.tricks==4 and g.operation.variety==1,"inversion earns credit after recovery")

func _limits():
	var g=await _scene(3,-1,true,true)
	var p=g.pilot
	var a=g.airfield
	p.actual.y=1900.
	p.speed=225.
	a.command(KEY_L)
	for i in 580:g._simulate(Vector4(0.,0.,0.,1.))
	check(p.systems.hydraulics and a.gear==1.,"high-speed gear damage")
	a.command(KEY_L)
	for i in 240:g._simulate(Vector4.ZERO)
	check(a.gear>.25 and a.gear<.67,"degraded retraction")
	g.reset(false)
	p=g.pilot
	p.actual.y=1750.
	p.engine.prime(1.)
	p.engine.burner=1.
	p.systems.heat=.93
	var initial:float=p.engine.fuel_kg
	for i in 240:g._simulate(Vector4(0.,0.,0.,1.))
	check(p.systems.thermal_lock and not p.burn_command,"thermal protection")
	if profile.advanced:
		check(p.systems.left_out and p.engine.fuel_kg>104. and p.engine.fuel_kg<initial,"overheat engine fault retains actual fuel")
	else:check(not p.systems.left_out and p.engine.fuel_kg==initial,"arcade unlimited endurance")
	for i in 900:g._simulate(Vector4.ZERO)
	check(not p.systems.thermal_lock,"cooldown hysteresis")
	g.reset(false)
	p=g.pilot
	p.actual.y=2300.
	p.speed=235.
	p.gamma=-.75
	p.heading=Vector3(0.,sin(p.gamma),-cos(p.gamma))
	p.computer.enabled=false
	for i in 550:g._simulate(Vector4(0.,-.91,0.,1.))
	print("LIMITS  Mach=",p.speed/343.," t=",p.systems.sonic," h=",p.actual.y)
	check(p.systems.sonic>0. and not p.failed,"Mach crossing in dive")
	g.reset(false)
	p=g.pilot
	p.actual.y=1100.
	p.speed=55.
	p.throttle_trim=.02
	for i in 60:g._simulate(Vector4.ZERO)
	check(p.stalling and p.heading.y<-.05,"stall unload")
	g.reset(false)
	p=g.pilot
	p.actual=a.landing_target()+Vector3.UP*.1
	p.heading=Vector3(0.,-.03,.99955)
	p.speed=79.
	a.check_landing(p,STEP)
	check(p.failed and a.failure=="起落架未锁定","belly landing")
	g.reset(false)
	p=g.pilot
	p.actual=a.landing_target()+Vector3(0.,16.,-220.)
	p.heading=Vector3.BACK
	p.yaw=PI
	p.speed=78.
	a.command(KEY_I)
	a.recovery.override(KEY_L)
	for i in 80:
		g._simulate(Vector4.ZERO)
		if not a.guidance:break
	check(not p.failed and not a.guidance and p.gamma>0.,"gear warning waveoff")

func _classic():
	profile.active=0
	profile.manual=true
	profile.operation=-1
	profile.quick_start=false
	profile.assist=true
	profile.stage_id=-1
	change_scene_to_file("res://Flight.tscn")
	await scene_changed
	var g=current_scene
	g.set_process(false)
	var a=g.airfield
	var p=g.pilot
	check(g.classic and a.on_ground() and p.speed==0.,"classic runway spawn")
	g.flight_input.boost=true
	for tick in 2300:
		g.flight_input.pointer.y=.72 if a.vr and a.phase==a.Phase.ROLL else 0.
		g._process(1./60.)
		if p.failed or p.victory or a.enroute:break
	check(a.enroute and p.clock<.025 and not p.failed,"classic launch")
	print("CLASSIC  launch=",p.actual," t=",p.clock,"  ",a.failure)
	g.flight_input.boost=false
	var swept:=false
	for tick in 3500:
		var narrow:bool=p.d>2700. and p.d<3270.
		if narrow!=swept:
			swept=narrow
			var key:=InputEventKey.new()
			key.keycode=KEY_SPACE
			key.pressed=swept
			Input.parse_input_event(key)
			Input.flush_buffered_events()
		g._process(1./60.)
		if p.failed or p.victory:break
	print("CLASSIC  victory=",p.victory," gates=",p.passed," pos=",p.actual," hit=",g.contact.point)
	check(not p.failed and p.victory,"classic passage")

func _remote(sectors:Array):
	for id in sectors:
		var g=await _scene(id,-1,true,true)
		for slot in 2:
			if slot>0:g.reset(false)
			var p=g.pilot
			var world=g.expedition
			var home:Vector3=world.anchor(slot)
			p.actual=home+Vector3.UP*122.
			p.d=-p.actual.z
			p.yaw=.53 if slot==0 else -.72
			p.gamma=0.
			p.heading=Vector3(sin(p.yaw),0.,-cos(p.yaw))
			g.run.previous=p.actual
			var prior:int=profile.credits
			g._simulate(Vector4.ZERO)
			g.airfield.advance(.03)
			print("EXPLORE  ",id,"/",slot," ",p.actual,"  site=",home)
			check(world.known[slot] and profile.credits-prior==profile.SITE_REWARD,"remote discovery")
			if p.failed:
				_incident(g)
				check(false,"site obstructed")
				continue
			await _return(g)

func _passages():
	for id in [3,6]:
		var g=await _scene(id,-1,true,true)
		var p=g.pilot
		var a=g.airfield
		p.actual=a.position+Vector3(-116.,11.,-219.) if id==3 else g.expedition.sites[0]+Vector3.UP*16.
		p.d=-p.actual.z
		p.yaw=0.
		p.gamma=0.
		p.heading=Vector3.FORWARD
		g.run.previous=p.actual
		a.command(KEY_I)
		check(a.waiting_exit and not a.guidance,"underpass holds clearance")
		a.command(KEY_I)
		check(not a.waiting_exit and not a.guidance,"underpass cancel")
		a.command(KEY_I)
		for i in 240:
			g._simulate(Vector4.ZERO)
			if a.guidance or p.failed:break
		print("PASSAGE  ",id," xyz=",p.actual," hit=",g.contact.point)
		check(a.guidance and not p.failed and not a.waiting_exit,"clear portal before turning")
		if not p.failed:await _return(g,true)

func _deployment():
	profile.quick_start=false
	profile.assist=true
	change_scene_to_file("res://menu/Menu.tscn")
	await scene_changed
	await process_frame
	var hub=current_scene
	check(hub.page=="home" and hub.buttons.has("operations"),"mission entry on home")
	hub.act("operations")
	for i in 7:
		hub.act("mission"+str(i))
		check(hub.board.selected==i and hub.board.goal.text!="","select mission "+str(i))
	hub.act("mission1")
	hub.act("sector1")
	hub.act("period1")
	hub.act("deploy")
	await scene_changed
	var g=current_scene
	g.set_process(false)
	check(g.stage.region==1 and g.stage.id==4 and g.operation.id==1,"selected airfield and challenge")
	check(g.operation.passages.size()==5 and g.operation.elapsed==0.,"five passages before timer starts")
	if not _launch(g):return
	check(g.operation.elapsed>0. and g.operation.elapsed<.02,"crossing line activates mission")

func _suite():
	profile=root.get_node("Profile")
	if not profile.isolated or not args.has("--career-sim"):
		quit(3)
		return
	profile.owned=[true,true,true]
	profile.graphics=1
	trace=args.has("--trace")
	for i in 9:profile.career_records[i].mask=1
	var ids:=[0,3,6]
	if args.has("--all"):ids=range(9)
	for token in args:
		if token.begins_with("--variant="):ids=[token.trim_prefix("--variant=").to_int()]
	if args.has("--deployment"):
		await _deployment()
		ids.clear()
	if args.has("--passages"):
		await _passages()
		ids.clear()
	if args.has("--high"):
		var high=await _scene(0,-1,true,true)
		high.pilot.actual=Vector3(0.,2370.,0.)
		high.run.previous=high.pilot.actual
		await _return(high)
		ids.clear()
	if args.has("--remote"):
		await _remote(ids)
		ids.clear()
	if args.has("--limits"):
		await _limits()
		ids.clear()
	if args.has("--classic"):
		await _classic()
		ids.clear()
	if args.has("--systems"):
		await _systems()
		ids.clear()
	for id in ids:
		var g=await _scene(id,3 if args.has("--emergency") else -1,true)
		if not _launch(g):continue
		if id==ids[0]:_recording(g)
		await _return(g)
		if args.has("--emergency"):continue
		g=await _scene(id,-1,false)
		if not _launch(g):continue
		for i in 120*90:
			var near:bool=g.pilot.passed<g.Course.GATES.size() and g.Course.GATES[g.pilot.passed]-g.pilot.d<285.
			g._simulate(Vector4(0.,0.,1. if near else 0.,0.))
			if g.pilot.failed or g.pilot.victory:break
		print("COURSE  ",id," victory=",g.pilot.victory,"  gates=",g.pilot.passed," xyz=",g.pilot.actual," hit=",g.contact.point)
		if g.pilot.failed:_incident(g)
		check(g.pilot.victory and not g.pilot.failed,"guided route "+str(id))
		g.reset(false)
		g.airfield.fast_start()
		check(g.airfield.enroute and g.pilot.speed>125. and g.airfield.gear==0.,"fast start")
		g.reset(false)
		for i in 120*24:
			g._simulate(Vector4(0.,0.,0.,1.))
			if g.pilot.failed:break
		check(g.pilot.failed and not g.airfield.enroute and g.pilot.clock==0.,"no automatic rotation")
	print("SORTIES  ",checks," checks  ",failures," failures")
	if current_scene:current_scene.close_player(1 if failures>0 else 0)
	else:quit(2)
