extends SceneTree
# Run with --script ../tools/operations/verify_shadow.gd -- --career-sim
const DT:=1./120.
var errors:=0
var profile
var g
var visual:=false
var args:=OS.get_cmdline_user_args()

func _initialize():
	call_deferred("_suite")

func check(ok:bool,message:String):
	if not ok:
		errors+=1
		push_error(message)

func photo(name_id:String,frames:=3):
	if not visual:return
	for i in frames:await process_frame
	await RenderingServer.frame_post_draw
	var path:=ProjectSettings.globalize_path("res://../work/shadow_"+name_id+".jpg")
	print("SHOT ",name_id," ",root.get_texture().get_image().save_jpg(path,.94))
	await process_frame

func _suite():
	profile=root.get_node("Profile")
	if not profile.isolated or not args.has("--career-sim"):
		quit(2)
		return
	visual=DisplayServer.get_name()!="headless"
	profile.assist=true
	profile.quick_start=args.has("--quick")
	profile.active=2 if args.has("--vx") else (1 if args.has("--kx") else 0)
	root.get_node("L10n").configure(2 if args.has("--en") else 1,1,1)
	var old:=int(profile.selected)
	var book:Dictionary=profile.record_for(1).duplicate(true)
	change_scene_to_file("res://menu/Menu.tscn")
	await scene_changed
	await process_frame
	var hub=current_scene
	hub.act("routes")
	hub.act("shadow")
	check(hub.board.selected==10 and not hub.buttons.fly.disabled,"available to new profiles")
	if args.has("--duel"):
		hub.buttons.rival2.pressed.emit()
		hub.buttons.headstart.pressed.emit()
	await photo("entry",15)
	check(hub.board.selected==10,"shadow focus retained")
	hub.act("fly")
	await scene_changed
	g=current_scene
	check(g.name=="ShadowReturn","shadow scene")
	g.set_process(false)
	check(g.stage.id==1 and not g.demo and g.airfield.enroute==profile.quick_start,"correct start")
	if args.has("--duel"):
		await duel()
		print("SHADOW_CHECK ",errors==0," failures=",errors)
		g.close_player(1 if errors else 0)
		return
	check(g.opponent==null and g.capture.points.size()==1,"no imaginary opponent")
	check(g.airframe==profile.active,"uses chosen aircraft")
	var original:int=profile.credits
	await fly(0)
	if not g.pilot.victory:
		print("NO REFERENCE")
		g.close_player(1)
		return
	var t:float=g.race_time
	check(g.report.first and g.report.saved and g.report.reward==110,"reference saved")
	var once:int=profile.credits
	g._finish_leg_once()
	check(profile.credits==once and once==original+110,"single settlement")
	g._show_result()
	await photo("saved",10)
	g.contest.cache.clear()
	g.overlay.buttons.lead0.pressed.emit()
	check(g.opponent!=null and absf(g.opponent.time()-t)<.001 and absf(g.lead-.5)<.001,"loaded last lap")
	var before:=float(g.pilot.clock)
	g.action("pause")
	g._process(.3)
	check(g.pilot.clock==before and g.race_time==0.,"paused")
	g.action("resume")
	await fly(1)
	if visual:
		g._process(.8)
		await photo("finish")
	g._show_result()
	await photo("result",10)
	check(g.report.won and g.report.reward==490 and g.report.saved,"catch and win")
	check(g.splits.size()==3 and g.pace.peak_band>=2,"three splits and boost")
	var already_paid:int=profile.credits
	var paid:Dictionary=profile.settle_shadow(g.run.uid,true,true,2,30.,5200.)
	check(paid.reward==0 and profile.credits==already_paid,"reject duplicate reward")
	if g.pilot.victory:
		var fast:float=g.race_time
		var credits:int=profile.credits
		g.recording.open()
		g.recording.playing=false
		g.recording.seek(2. if profile.quick_start else 10.)
		g._process(0.)
		check(g.recording.active and g.echo.visible,"F3 replay includes opponent")
		g.recording.close()
		check(profile.credits==credits and g.race_time==fast,"replay leaves finish intact")
		g.action("lead2")
		check(absf(g.deadline-fast+2.)<.001,"new reference on win")
		await fly(2)
		if args.has("--hold"):
			check(g.pace.venting and g.race_time>fast,"sustained reheat loses pressure and time")
		check(g.report.arrived and not g.report.won and g.report.saved,"complete after echo")
		g._show_result()
		var slower:float=g.race_time
		g.action("lead1")
		check(absf(g.opponent.time()-slower)<.001 and absf(g.opponent.best-fast)<.001,"previous lap, independent PB")
		await depart(3)
		g.pilot.computer.enabled=false
		for step in 720:
			g._simulate(Vector4(0.,-1.,0.,0.))
			if g.pilot.failed:break
		check(g.pilot.failed and g.contact.touched_root!=null,"actual impact")
		g._finish_leg_once()
		check(g.report.reward==0,"no payout on impact")
		g.reset(false)
		check(absf(g.opponent.time()-slower)<.001 and g.pace.charge==0.,"loss and reset")
	if not profile.quick_start:
		g.airfield.command(KEY_ENTER)
		check(g.airfield.enroute and not g.capture.deck_start and not g.opponent,"distinct fast-start record")
		g.action("retry")
		check(g.airfield.enroute and not g.capture.deck_start,"repeat fast start")
	check(profile.selected==old and profile.record_for(1)==book,"no career contamination")
	print("SHADOW_CHECK ",errors==0," failures=",errors)
	g.close_player(1 if errors else 0)

func depart(mode:int):
	var a=g.airfield
	if a.enroute:return
	var p=g.pilot
	var rotation:=-1
	var seen:=false
	for i in 3300:
		if a.vr and rotation<0:rotation=i
		var pitch:=.74 if rotation>=0 and i-rotation>31 and a.on_ground() else 0.
		g._simulate(Vector4(0.,pitch,0.,1.))
		g.recording.sample(DT)
		if i%12==0:
			a.advance(.1)
			g._process(0.)
			if mode==1 and not seen and g.echo.visible and a.on_ground() and p.actual.distance_to(g.echo.position)>25.:
				seen=true
				await photo("deck")
		if p.failed or a.enroute:break
	print("LAUNCH ",mode," time=",g.race_time," origin=",g.capture.position(0)," xyz=",p.actual," ",a.failure)
	check(a.enroute and not p.failed,"catapult")
	if mode==1:check(seen,"earlier launch on deck")
	g.use_system(KEY_T)

func fly(mode:int):
	await depart(mode)
	var p=g.pilot
	var shot:=0
	var sprint:=true
	for i in 120*55:
		var near:bool=p.passed<g.Course.GATES.size() and g.Course.GATES[p.passed]-p.d<285.
		if p.systems.heat>.73:sprint=false
		elif p.systems.heat<.44:sprint=true
		var boost:bool=(mode==1 and (sprint or p.d>4180.) and p.clock>2.8) or (mode==2 and args.has("--hold"))
		g._simulate(Vector4(0.,0.,1. if near else 0.,1. if boost else 0.))
		g.recording.sample(DT)
		if i%24==0:
			g._process(0.)
		if p.failed or p.victory:break
		if visual and mode==1 and shot<5 and p.clock>[1.2,2.8,4.3,7.5,17.][shot]:
			g.viewmode=4 if shot==1 else 0
			g._process(0.)
			await photo("chase"+str(shot))
			shot+=1
	g._finish_leg_once()
	print("FLIGHT ",mode," time=",p.clock," result=",p.victory," XYZ=",p.actual," hit=",g.contact.name," gates=",p.passed," speed=",p.peak_speed*3.6," band=",g.pace.peak_band," trace=",g.capture.points.size())

func duel():
	check(g.opponent!=null and g.opponent==g.contest.standard,"factory trial available before a first flight")
	if g.opponent==null:return
	var reference:float=g.opponent.time()
	check(g.opponent.aircraft==g.airframe,"matched stock aircraft")
	var before:=int(profile.credits)
	# Same physical inputs stress both lines. Only the route action varies.
	check(g.Tape.tier==1 and absf(g.lead-1.2)<.001,"lead selection from menu")
	var upper:float=await timed_line(false)
	check(g.pilot.victory and g.lines.wins==0,"clean high route")
	g._show_result()
	g.overlay.buttons.rival2.pressed.emit()
	g.overlay.buttons.lead1.pressed.emit()
	check(absf(g.opponent.time()-reference)<.001 and g.lead==1.2,"fixed trial after PB")
	var lower:float=await timed_line(true)
	check(g.pilot.victory and g.lines.mask==3,"both low gates flown")
	check(lower+.12<upper,"low-line advantage under the same boost schedule")
	print("ROUTE_TIMES high=",upper," low=",lower," diff=",upper-lower)
	if not g.pilot.victory:return
	g._show_result()
	await photo("duel",9)
	g.contest.cache.clear()
	g.overlay.buttons.rival1.pressed.emit()
	g.overlay.buttons.lead3.pressed.emit()
	check(g.lead==0. and absf(g.opponent.time()-minf(upper,lower))<.001,"PB recorded independently")
	var initial_target:float=g.contest.target(2)
	var slow:Dictionary=profile.settle_shadow("mock-slow",true,true,2,reference+2.,5200.,initial_target)
	var tie:Dictionary=profile.settle_shadow("mock-tie",true,true,2,initial_target,5200.,initial_target)
	var quick:Dictionary=profile.settle_shadow("mock-fast",true,true,2,initial_target-.1,5200.,initial_target)
	check(slow.reward==110 and tie.reward==110 and quick.reward==920,"premium requires beating the stock trial")
	check(before<profile.credits and g.review.attempts.size()==2,"journal records earned races once")
	await depart(3)
	await manual_turn()
	g.action("retry")
	check(g.review.attempts.size()==3 and g.review.attempts[2].status=="restart","mid-run restart counted without a finish")
	await depart(3)
	await direct_route()

func timed_line(low:bool)->float:
	await depart(4)
	var p=g.pilot
	var sprint:=true
	var shots:={}
	var started:=false
	var alarms:=0
	for i in 120*52:
		if low and g.lines.available(p) and not g.lines.selected:
			var e:=InputEventKey.new()
			e.keycode=KEY_G
			e.pressed=true
			g._input(e)
			check(g.lines.selected,"G selects line")
		var near:bool=p.passed<g.Course.GATES.size() and g.Course.GATES[p.passed]-p.d<285.
		if p.systems.heat>.73:sprint=false
		elif p.systems.heat<.44:sprint=true
		var power:bool=(sprint or p.d>4180.) and p.clock>2.8
		g._simulate(Vector4(0.,0.,float(near),float(power)))
		g.recording.sample(DT)
		if i%12==0:
			g._process(0.)
			var remaining:float=g.lines.distance(p)
			if p.track_velocity().y< -6. and p.actual.y+p.track_velocity().y*1.55<5.:alarms+=1
			var fork:int=g.lines.index
			if absf(remaining)<19. and not shots.has(fork):
				shots[fork]=true
				print("LANE ",fork," low=",low," position=",p.actual," d=",remaining," charge=",g.pace.charge," airspeed=",p.speed," split=",g.split)
			if visual and low:
				if not started and p.d>500.:
					started=true
					await photo("trial")
				if remaining>210. and remaining<241. and not shots.has(fork+10):
					shots[fork+10]=true
					await photo("fork"+str(fork))
				if remaining>20. and remaining<48. and not shots.has(fork+20):
					shots[fork+20]=true
					await photo("skim"+str(fork))
		if p.victory or p.failed:break
	g._finish_leg_once()
	if p.failed:print("LANE failure ",p.actual," bank=",p.bank," speed=",p.speed)
	print("CHALLENGE ",low," sink_warnings=",alarms," score=",g.report.seconds," delta=",g.report.delta," passes=",g.review.passes," counters=",g.review.counters," sections=",g.review.sections," routes=",g.lines.mask," low_m=",g.review.low_m," reason=",g.report.reason)
	return g.race_time

func manual_turn():
	var p=g.pilot
	g.use_system(KEY_F1)
	check(not p.computer.enabled,"manual flight control")
	for i in 120*4:
		g._simulate(Vector4(0.,.54 if i<360 else 0.,1.,1.))
		if p.failed:break
	for i in 210:
		g._simulate(Vector4(1.,.68,1.,1.))
		if p.failed:break
	var high:float=g.pace.peak_strain
	if visual:
		g._process(0.)
		await photo("stress")
	for i in 300:
		g._simulate(Vector4(0.,0.,0.,0.))
		if p.failed:break
	print("STRESS pos=",p.actual," hit=",g.contact.name," peak=",high," end=",g.pace.strain," survived=",not p.failed," speed=",p.speed)
	check(not p.failed and high>.32 and g.pace.strain<.05,"manual high load then recover")

func direct_route():
	var p=g.pilot
	g.use_system(KEY_F1)
	# Simulated hand flying via roll and pitch inputs, with no navigation assist.
	for i in 120*55:
		var v:Vector3=p.destination-p.actual
		var yaw_err:=wrapf(atan2(v.x,-v.z)-p.yaw,-PI,PI)
		var bank:=clampf(yaw_err*5.3-p.roll_rate*.14,-.88,.88)
		var aim:=184. if p.d<3350. else 45.
		var pitch:=clampf((aim-p.actual.y)/280.-p.gamma*.38,-.6,.6)
		var boost:bool=p.clock<4. or (p.clock>14. and p.clock<17.)
		g._simulate(Vector4(bank,pitch,0.,float(boost)))
		if p.failed or p.victory:break
	g._finish_leg_once()
	print("MANUAL_DIRECT ",g.report.reason," time=",g.race_time," gates=",p.passed," manual=",g.review.attempts[-1].manual_pct," loc=",p.actual)
	check(p.victory and g.review.attempts[-1].manual_pct==100,"manual route reaches finish")
