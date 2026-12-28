extends "res://menu/demo.gd"
# Isolated opt-in playback, never reads or updates a live pilot's garage.
const Stages = preload("res://career/stages.gd")
const Course = preload("res://course.gd")
var args := OS.get_cmdline_user_args()

func _ready():
	if not Profile.isolated:return
	Profile.quick_start=true # A relay still has a rapid physical departure.
	if DisplayServer.get_name()!="headless":DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	if args.has("--fine"):Profile.graphics=2
	if args.has("--minimal"):Profile.guides=0
	if args.has("--vivid"):Profile.guides=2
	if args.has("--clear"):Profile.grade=2
	if args.has("--flat"):Profile.grade=0
	RenderQuality.apply_preset()
	await frames(12)
	if args.has("--plates"):await preload("res://career/portraits.gd").new().make(self)
	elif args.has("--service"):await service_station()
	elif args.has("--performance"):await performance_options()
	elif args.has("--bench"):await benchmark()
	elif args.has("--details"):await details()
	elif args.has("--studio"):await studio()
	elif args.has("--career-review"):await photos()
	elif args.has("--career-film"):await trailer()
	elif args.has("--practice"):await practice()
	elif args.has("--free-test"):await free_flights()
	else:await campaign()
	print("CAREER_CHECK ",not fail)
	var scene = get_tree().current_scene
	if scene.has_method("shutdown"):scene.shutdown()
	else:scene.close_player(2 if fail else 0)

func snap(id):
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var dir := OS.get_executable_path().get_base_dir() if OS.has_feature("template") else ProjectSettings.globalize_path("res://../work")
	var file := dir.path_join("career_"+str(id)+".png")
	var pic := get_viewport().get_texture().get_image()
	print("SHOT ",id," ",pic.get_size()," ",pic.save_png(file))

func press(id,wait=10):
	var tree=get_tree()
	var from_menu=tree.current_scene
	await super.press(id,wait)
	if id not in ["fly","launch"]:return
	var begun=Time.get_ticks_msec()
	if args.has("--departures") and RenderQuality.has_node("Departure"):await snap("departure")
	while is_instance_valid(from_menu) and from_menu.is_inside_tree() and from_menu.changing:
		if Time.get_ticks_msec()-begun>20000:
			check(false,"loading deadline")
			return
		await tree.process_frame
	if not tree.current_scene:await tree.scene_changed
	await frames(5)

func photos():
	var hub = get_tree().current_scene
	await snap("home")
	await press("routes",15)
	await snap("routes")
	await press("stage6")
	await snap("locked")
	await press("stage0")
	await press("fly")
	var g = get_tree().current_scene
	if not g.has_method("_begin_leg"): check(false,"flight not started");return
	g.set_process(false)
	g.reset(true)
	for i in 9:
		if i>0:
			g.run = g.Run.new()
			g._change_course(Stages.get_stage(i),"",true)
		g.countdown=0.
		for n in 25:g._process(.1)
		await frames(4)
		await snap("leg"+str(i))
		if args.has("--cockpit") and i in [0,1,3,4,6,8]:
			await pulse(KEY_C)
			check(g.viewmode==4,"first cockpit view")
			g.update_pose()
			await frames(6)
			await snap("deck"+str(i))
			for n in 21:g._process(.1)
			await frames(6)
			await snap("turn"+str(i))
			g.viewmode=0
			g.update_pose()
			check(not g.deck.visible and g.cam.get_cull_mask_value(g.AIRCRAFT_LAYER),"exit cockpit")
		if i in [0,3,6]:
			g.action("pause")
			await frames(10)
			await snap("pause"+str(i))
			g.action("resume")
		if args.has("--crossings") and not g.valley.bridges.is_empty():
			var under:float=g.valley.bridges[0]
			for lead in [700.,340.,95.,12.]:
				while g.pilot.d<under-lead and not g.pilot.failed and not g.pilot.victory:g._process(.05)
				g.hud.hide()
				await frames(3)
				await snap("bridge_%d_%03d"%[i,int(lead)])
				g.hud.show()
		if args.has("--gallery"):
			for t in [4.,8.,12.,15.,19.,22.]:
				while g.pilot.clock<t and not g.pilot.victory and not g.pilot.failed:g._process(.1)
				if g.pilot.failed or g.pilot.victory:break
				for m in [0,1]:
					g.viewmode=m
					g.hud.hide()
					g.signals.hide()
					g.update_pose()
					await frames(2)
					await snap("view_%d_%02d_%d"%[i,int(t),m])
				g.viewmode=0
				g.hud.show()
				g.signals.show()
		while not g.pilot.failed and not g.pilot.victory and g.pilot.clock<90.:
			g._process(.10)
		check(g.pilot.victory and g.pilot.passed==g.stage.gate_count,"demo "+str(i))
		print("DEMO ",i, " t=",g.pilot.clock, " beacons=",g.run.collected," gates=",g.pilot.passed," cr=",Profile.credits)
	g.action("bay")
	await frames(22)
	await snap("bay")
	await press("fleet")
	await snap("fleet")
	await press("back")
	await press("settings")
	await snap("settings")
	await press("tab_flight")
	await snap("flight_config")
	await press("tab_audio")
	await snap("audio_config")

var keys_down := {}
func hold(k:int,on:bool):
	if keys_down.get(k,false)==on:return
	keys_down[k] = on
	var e := InputEventKey.new()
	e.pressed=on
	e.keycode=k
	Input.parse_input_event(e)

func steer_keys(v:Vector2, boost:bool):
	hold(KEY_LEFT,v.x<0)
	hold(KEY_RIGHT,v.x>0)
	hold(KEY_UP,v.y>0)
	hold(KEY_DOWN,v.y<0)
	hold(KEY_SHIFT,boost)
	Input.flush_buffered_events()

func click_on(button:Button):
	check(button!=null and button.is_visible_in_tree() and not button.disabled,"action disabled")
	if fail:return
	var center := button.get_global_rect().get_center()
	for down in [true,false]:
		var e := InputEventMouseButton.new()
		e.position=center
		e.button_index=MOUSE_BUTTON_LEFT
		e.pressed=down
		get_viewport().push_input(e,true)
	await frames(10)

func wait_for_travel(g):
	var until:=Time.get_ticks_msec()+30000
	while g.transition and Time.get_ticks_msec()<until:
		await frames(1)
	check(not g.transition,"course loading timed out")

func _lap(g):
	g.set_process(false)
	var before = Profile.credits
	var tick := 0
	if g.stage.relay:
		for n in 4200:
			if g.airfield.enroute or g.pilot.failed:break
			g._simulate(Vector4.ZERO)
		check(g.airfield.enroute and g.pilot.clock==0. and not g.pilot.failed,"relay launch before lap")
		if fail:return
	var top:float=g.pilot.actual.y+230.
	if g.stage.relay:
		# The direct (zero-gate) review line can cross the flanks of the
		# procedural canyon. Survey that chord, then clear its highest ridge.
		var start:Vector3=g.pilot.actual
		var samples:=ceili(start.distance_to(g.pilot.destination)/40.)
		for j in range(1,samples):
			var at:=start.lerp(g.pilot.destination,float(j)/samples)
			top=maxf(top,g.valley.ground_y(at)+100.)
		print("RELAY REVIEW ",g.stage.seed," cruise=",top)
	hold(KEY_SHIFT,true)
	Input.flush_buffered_events()
	while not g.pilot.failed and not g.pilot.victory and tick<1000:
		if g.stage.relay and tick%50==0 and args.has("--trace-course"):
			print("COURSE ",g.pilot.actual," -> ",g.pilot.destination," v=",g.pilot.track_velocity()," hdg=",g.pilot.yaw)
		fly_over_ridge(g,top)
		g._process(.1)
		tick+=1
		if g.stage.id==0 and tick==75:await snap("player")
		if tick%50==0:await frames(1)
	steer_keys(Vector2.ZERO,false)
	print("FLY ",g.stage.id,"/",g.stage.leg," ",g.pilot.frame_id," ",g.pilot.passed," time=",g.pilot.clock," chain=",g.run.max_chain," skim=",g.run.skim)
	check(g.pilot.victory and not g.pilot.failed and g.pilot.passed==0 and g.run.collected==0,"free-route clear "+str(g.stage.id))
	if fail:return
	for n in ceili(g.finish_length()/.1)+2:
		if g.result_shown or g.supply:break
		g._process(.1)
	await frames(10)
	if g.stage.relay:
		check(g.supply and Profile.credits==before,"bank until return")
	else:
		check(g.result_shown and g.payment>0 and Profile.credits==before+g.payment,"reward once")
		check(g.report.mask==(5 if g.pilot.clock<=g.stage.par else 1),"finish medal independent of bonus targets")
		var paid = Profile.credits
		for n in 4:g._process(.1)
		check(Profile.credits==paid,"no repeat payment")

func campaign():
	# The bypass tests explicitly fly above the gates in manual mode.
	Profile.assist=false
	var hub = get_tree().current_scene
	check(Profile.credits==6200 and Profile.stars()==0 and not Profile.livery_open(4),"isolated pilot")
	await snap("home")
	await press("routes")
	await press("stage8")
	check(hub.buttons.fly.disabled and Profile.selected==0 and not Profile.choose_stage(8),"locked")
	await snap("locked")
	await press("stage0")
	await press("fly")
	var g=get_tree().current_scene
	if not g.has_method("_begin_leg"):check(false,"missing career scene");return
	check(g.stage.id==0 and not g.demo,"player control")
	await pulse(KEY_ESCAPE)
	var stamp=g.countdown
	await frames(6)
	check(g.paused and g.overlay.visible and g.countdown==stamp,"pause freezes clock")
	await snap("pause")
	await click_on(g.overlay.buttons.resume)
	check(not g.paused,"resume")
	g.set_process(false)
	# A gate bypass is harmless. A deliberate dive still hits the sea.
	g.countdown=0.
	for n in 130:g._process(.1)
	check(not g.pilot.failed and g.pilot.passed==0 and g.pilot.d>Course.GATES[1],"bypass two gates")
	move_stick(g,Vector2(0.,-1.))
	for n in 45:
		if g.pilot.failed:break
		g._process(.1)
	check(g.pilot.failed and g.crash!=null and g.contact.ground_hit,"physical impact")
	check(Profile.runs[0]==0 and Profile.stars()==0 and Profile.credits<7200,"partial salvage only")
	if fail:return
	g.set_process(true)
	await frames(48)
	await snap("collision")
	await frames(39)
	await snap("burst")
	for n in 600:
		if g.result_shown:break
		await frames(1)
	await snap("recovery")
	check(g.result_shown and g.crash.fracture.events>0,"crash and result")
	if fail:return
	await click_on(g.overlay.buttons.retry)
	check(g.crash==null and g.pilot.d<100. and not g.paused,"clean restart")
	for i in 9:
		check(g.stage.id==i,"next stage")
		await _lap(g)
		if fail:return
		check(Profile.stars()>=i+1 and Profile.record_for(i).mask&1,"finish medal saved")
		if i==0:
			await snap("first")
			check(g.report.paint_unlock==-1 and g.report.unlocked_id==1,"first award")
			await click_on(g.overlay.buttons.retry)
			check(not g.run.record.is_empty(),"timing trace")
			for j in 60:g._process(.1)
			check(is_finite(g.run.delta),"best time delta")
			await snap("trace")
			g.action("pause")
			await frames(7)
			await click_on(g.overlay.buttons.routes)
			await press("stage1")
			await press("fly")
			g=get_tree().current_scene
		elif i in [1,7]:
			var plane=1 if i==1 else 2
			await click_on(g.overlay.buttons.bay)
			await press("fleet")
			await press("plane"+str(plane))
			await press("accept")
			check(Profile.owned[plane] and Profile.active==plane and Profile.levels[plane][0]==1,"airframe unlock")
			await press("slot0")
			await hold_upgrade()
			check(Profile.levels[plane][0]==2 and Profile.levels[0][0]==1,"gear independence")
			await press("liveries")
			await press("paint"+str(plane))
			var cr=Profile.credits
			await press("equip")
			check(Profile.paint[plane]==plane and Profile.credits==cr,"paint applied")
			await snap("finish"+str(plane))
			await press("back")
			await press("back")
			await press("routes")
			await press("stage"+str(i+1))
			await press("fly")
			g=get_tree().current_scene
		elif i<8:
			await click_on(g.overlay.buttons.next)
			await wait_for_travel(g)
		else:
			await snap("complete")
			check(Profile.unlocked(9) and not Profile.livery_open(4),"all routes without collection medals")
			await click_on(g.overlay.buttons.relay)
			await wait_for_travel(g)
			check(g.stage.id==9 and g.stage.relay,"relay launch")
			# The first leg is fixed. Seed the upcoming procedural routes
			# and the draft in this isolated review only, for repeatable QA.
			var review_seed:=1003
			for arg in args:
				if arg.begins_with("--review-seed="):review_seed=arg.get_slice("=",1).to_int()
			g.run.build.rng.seed=review_seed
			g.run.build.route_seed=g.run.build.rng.randi_range(0,900001)
	if fail:return
	var pre=Profile.credits
	for choice in 3:
		await _lap(g)
		if fail:return
		var draft=g.overlay.draft
		var build=g.run.build
		if choice==0:
			await snap("supply")
			var held=build.offers[0]
			draft.pin(0)
			await pulse(KEY_R)
			await pulse(KEY_P)
			check(g.supply and g.run.legs==1 and Profile.credits==pre and not g.demo,"keep supply on restart keys")
			check(build.offers[0]==held,"pinned supply survives refresh")
		await click_on(draft.cards[choice])
		draft.skip()
		if draft.phase==draft.OFFERS:
			await click_on(draft.cards[0])
			draft.skip()
		check(draft.phase==draft.SERVICE and build.bay.ready,"service follows last card")
		draft.service.action("deploy")
		await wait_for_travel(g)
		check(g.stage.leg==g.run.legs and g.stage.region==g.run.legs%3 and not g.airfield.enroute and g.pilot.speed==0.,"relay transition")
		var energy=1. if build.charges("charge") else (build.stat("cell")*.01 if build.has("cell") else .45)
		check(is_equal_approx(g.pilot.energy,energy),"supplied energy")
		check(is_equal_approx(g.run.multiplier,(1.+build.stat("risk")*.01)*(2. if build.charges("double") else 1.)),"supplied score")
		check(is_equal_approx(g.run.radius,5.+build.stat("magnet")),"supplied radius")
	g.action("pause")
	await frames(9)
	await click_on(g.overlay.buttons.finish)
	await snap("return")
	check(g.report.legs==3 and g.report.distance==29000. and Profile.credits==pre+g.payment and g.payment>0,"return settlement")
	await click_on(g.overlay.buttons.routes)
	await snap("gold")
	await press("classic")
	await press("fly")
	var c=get_tree().current_scene
	check(c.classic and Course.stage.is_empty() and Course.GATES.size()==5,"classic restored")
	await pulse(KEY_ESCAPE)
	check(c.classic_paused and c.classic_menu.visible,"classic pause")
	await click_on(c.classic_menu.buttons.home)
	await press("bay")
	await press("liveries")
	var tier:=3 if Profile.livery_open(3) else 2
	var earned:=Profile.stars()
	await press("paint"+str(tier))
	await press("equip")
	await snap("goldpaint")
	await press("back")
	await press("back")
	# Test persistence on a disposable profile, never the normal hangar.
	var path="user://flight_test_%d.cfg"%OS.get_process_id()
	var expected=Profile.credits
	check(Profile.save_to(path),"temporary save")
	Profile.restore(path)
	check(Profile.stars()==earned and Profile.credits==expected and Profile.paint[2]==tier and Profile.record_for(9).distance==29000.,"reload")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("GARAGE ",Profile.stars()," / 27 money=",Profile.credits," cleared=",Profile.runs," finishes=",Profile.paint)

# Isolated starting poses for a short approach to a specific feature.
# Every crossing, collision, continuation and settlement uses the live scene.
func _approach(g,center:Vector3,nose:Vector3,meters:float):
	var p=g.pilot
	p.heading=nose
	p.yaw=atan2(nose.x,-nose.z)
	p.gamma=asin(nose.y)
	p.actual=center-nose*meters
	p.d=-p.actual.z
	p.pos=Vector2(p.actual.x,p.actual.y)
	g.run.previous=p.actual
	g.run.high_water=maxf(g.run.high_water,p.d)
	g.countdown=0.

func _checkpoint_loss(g):
	_approach(g,Course.gate_center(2),-Course.gate_axis(2).z,48.)
	for n in 6:g._process(.1)
	move_stick(g,Vector2(0.,-1.))
	for n in 45:
		if g.pilot.failed:break
		g._process(.1)
	check(g.can_recover() and g.report.pending and g.run.checkpoint.gate==3 and g.pilot.passed==1,"first crossing at gate three")

func _return_to_goal(g):
	_approach(g,g.pilot.destination+Vector3.UP*(Course.FINISH_RADIUS+50.),Vector3.FORWARD,10.)
	g._process(.1)
	check(g.pilot.d>Course.END and not g.pilot.victory and not g.pilot.failed,"overflight outside finish")
	_approach(g,g.pilot.destination+Vector3.UP*85.,Vector3.BACK,190.)
	for n in 10:
		g._process(.1)
		if g.pilot.victory or g.pilot.failed:break

func practice():
	await press("settings")
	await snap("settings")
	await press("grade2")
	await press("guides0")
	if not args.has("--low-fx"):
		await press("graphics2")
		check(Profile.graphics==2 and get_tree().root.msaa_3d==Viewport.MSAA_4X or DisplayServer.get_name()=="headless","quality preset")
	await press("tab_flight")
	await press("assist")
	await press("invert_y")
	await press("sway")
	await snap("flight_config")
	await press("tab_audio")
	await press("fx_less")
	await press("music_more")
	await snap("audio_config")
	check(Profile.invert_y and not Profile.sway and Profile.grade==2 and Profile.guides==0,"input and visual settings")
	check(Profile.fx_level==7 and Profile.music_level==8 and AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Effects"))<0.,"audio bus")
	var path="user://options_test_%d.cfg"%OS.get_process_id()
	check(Profile.save_to(path),"save preferences")
	Profile.restore(path)
	check(Profile.music_level==8 and Profile.fx_level==7 and Profile.invert_y and Profile.guides==0 and not Profile.sway and not Profile.assist,"restored preferences")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	await press("back")
	await press("routes")
	await press("stage0")
	await press("fly")
	var g=get_tree().current_scene
	g.set_process(false)
	g.countdown=0.
	steer_keys(Vector2.UP,false)
	g._process(.1)
	steer_keys(Vector2.ZERO,false)
	check(g.pilot.heading.y>0.,"inverted pitch")
	Profile.invert_y=false
	Profile.guides=1
	Profile.grade=1
	Profile.software[0][Profile.Avionics.TERRAIN]=1
	g.action("retry")
	g.countdown=0.
	check(g.run.low_routes.has(4),"coastal dive")
	g.action("pause")
	await pulse(KEY_F1)
	check(not g.pilot.computer.enabled and not g.overlay.buttons.has("assist"),"paused flight controls locked")
	check(g.overlay.buttons.has("settings") and g.overlay.buttons.has("guide"),"pause tools")
	g.action("resume")
	await pulse(KEY_F1)
	check(g.pilot.computer.enabled,"flight assist on")
	await pulse(KEY_F1)
	check(not g.pilot.computer.enabled,"flight assist off")
	_checkpoint_loss(g)
	check(g.pilot.computer.spent,"terrain pull-up")
	check(Profile.credits==6200,"unpaid continuation")
	if fail:return
	var cp:Dictionary=g.run.checkpoint
	await pulse(KEY_F)
	check(g.pilot.passed==1 and g.pilot.d>Course.GATES[2] and g.run.recovered and g.crash==null and g.run.collected==cp.collected and g.run.score==cp.score,"fast recovery")
	check(g.pilot.computer.guard and g.pilot.computer.spent and not g.pilot.computer.enabled,"recovery preserves guard use and mode")
	Profile.software[0][Profile.Avionics.TERRAIN]=0
	await snap("rejoin")
	move_stick(g,Vector2(0.,-1.))
	for n in 60:
		if g.pilot.failed:break
		g._process(.1)
	check(not g.can_recover() and g.pilot.failed and Profile.credits==6200+g.payment and g.payment>0,"one chance and one payment")
	g.action("retry")
	var paid=Profile.credits
	_checkpoint_loss(g)
	g._show_result()
	await frames(9)
	await snap("retry_offer")
	await click_on(g.overlay.buttons.recover)
	_return_to_goal(g)
	check(g.pilot.victory and g.report.mask==1 and not g.report.best and Profile.record_for(0).time==0. and Profile.credits==paid+g.payment,"clock and medal exclusion")
	if fail:return
	g._show_result()
	await frames(9)
	await snap("rejoined")
	g.action("retry")
	# Approach both alternatives in opposite directions. One shared point
	# must produce one collection and a single low-route reward.
	var top:Vector3=Course.beacons[4]
	var bottom:Vector3=g.run.low_routes[4]
	_approach(g,bottom,Vector3.FORWARD,18.)
	for n in 4:g._process(.05)
	_approach(g,top,Vector3.BACK,18.)
	for n in 4:g._process(.05)
	_return_to_goal(g)
	check(g.pilot.victory and g.run.dives==1 and g.report.dive_reward==180 and g.run.collected==1,"unique low-route reward")
	if fail:return
	g._show_result()
	await frames(10)
	await snap("diver")
	# Graceful exit from a pending loss also pays it exactly once.
	g.action("retry")
	_checkpoint_loss(g)
	paid=Profile.credits
	var due:int=g.report.reward
	g.action("routes")
	await frames(14)
	check(Profile.credits==paid+due and due>0,"leaving pays salvage")
	print("RECOVERY one shot, verified save and options: ", not fail)

func free_flights():
	Profile.assist=false
	var hub=get_tree().current_scene
	var before=Profile.credits
	await snap("home")
	await press("explore")
	for id in [0,3,7]:
		await press("variant"+str(id),12)
		await snap("explore_"+str(id))
		await press("launch",12)
		var f=get_tree().current_scene
		if not f.has_method("select_flight") or not f.stage.get("free",false):
			check(false,"free scene "+str(id))
			return
		f.set_process(false)
		check(f.stage.id==id and Course.GATES.is_empty() and f.run.marks.size()==3 and not f.demo,"training state")
		print("SCOUT ",id," ",f.run.marks)
		f.countdown=0.
		check(f.flight_input.enabled and not f.pilot.navigating,"unrestricted exploration")
		for j in 16:f._process(.066)
		await frames(6)
		await snap("free"+str(id))
		await pulse(KEY_TAB)
		check(f.viewmode==4,"deck shortcut")
		for j in 24:f._process(.066)
		await frames(5)
		await snap("free_cockpit"+str(id))
		await pulse(KEY_G)
		check(f.run.target==1,"next landmark")
		await pulse(KEY_TAB)
		await pulse(KEY_ESCAPE)
		await snap("free_pause")
		var start=f.pilot.actual
		f._process(.1)
		check(start==f.pilot.actual,"pause position")
		await click_on(f.overlay.buttons.resume)
		if fail:return
		f.action("retry")
		f.countdown=0.
		# Roll the aircraft through a full circle above the valley.
		var wrapped:=false
		var prev_yaw:float=0.
		for k in 370:
			if f.pilot.failed:break
			steer_keys(Vector2(1. if k>54 else 0.,1. if k<41 else 0.),false)
			f._process(.067)
			if k==33:await snap("climb"+str(id))
			if k==97:await snap("bank"+str(id))
			if (f.pilot.yaw< -2.9 and prev_yaw>2.9):wrapped=true
			prev_yaw=f.pilot.yaw
			if wrapped and prev_yaw>-.09:break
		steer_keys(Vector2.ZERO,false)
		print("CIRCLE ",id," clock=",f.pilot.clock," position=",f.pilot.actual," heading=",prev_yaw," impact=",f.pilot.failed)
		if id==0:check(wrapped and not f.pilot.failed and absf(prev_yaw)<.2,"360 bank")
		f.action("retry")
		f.countdown=0.
		# No return director or soft ceiling, even beyond the old map limits.
		_approach(f,Vector3(3200.,1650.,-4800.),Vector3.RIGHT,0.)
		move_stick(f,Vector2(0.,.9))
		for k in 12:f._process(.1)
		check(f.pilot.actual.x>3320. and f.pilot.actual.y>1670. and absf(f.pilot.yaw-PI*.5)<.001 and not f.pilot.failed,"unrestricted axes")
		f.action("retry")
		f.countdown=0.
		# Check actual exploration trigger and idempotence separately from steering.
		var place:Vector3=f.run.marks[0].pos
		var seen:int=Profile.survey[f.stage.region]
		var cash=Profile.credits
		f.pilot.actual=place+Vector3.UP*87.
		f.pilot.d=-place.z
		f.run.previous=f.pilot.actual
		f._process(.033)
		check(not f.pilot.failed and Profile.credits==cash+(450 if not (seen&1) else 0),"one-time visit")
		cash=Profile.credits
		await snap("visit"+str(id))
		f.action("retry")
		f.countdown=0.
		f.pilot.actual=place+Vector3.UP*87.
		f.pilot.d=-place.z
		f.run.previous=f.pilot.actual
		f._process(.033)
		check(Profile.credits==cash,"duplicate landmark")
		# Nosedive into the actual ocean/ground, then verify the particle bursts and retry.
		f.action("retry")
		f.countdown=0.
		steer_keys(Vector2.UP,false)
		for k in 120:
			f._process(.05)
			if f.pilot.failed:break
		steer_keys(Vector2.ZERO,false)
		check(f.pilot.failed and f.crash and f.contact.ground_hit,"ground impact")
		if fail:return
		for j in 91:
			f._process(1./30.)
			if j==35:await snap("impact"+str(id))
			if j>=50:await frames(1)
			if j==73:await snap("ignition"+str(id))
		await snap("splash"+str(id))
		for j in 53:
			f._process(1./30.)
			await frames(1)
		await snap("ash"+str(id))
		f._show_result()
		await frames(10)
		await snap("touchdown"+str(id))
		await click_on(f.overlay.buttons.explore)
		check(get_tree().current_scene.page=="explore","return to explore")
	await press("back")
	check(Profile.credits==before+1350 and Profile.stars()==0 and Profile.selected==0 and Profile.runs==[0,0,0],"explore separate from campaign")
	var path="user://visited_%d.cfg"%OS.get_process_id()
	var mask=Profile.survey.duplicate()
	check(Profile.save_to(path),"exploration save")
	Profile.restore(path)
	check(mask==Profile.survey and Profile.free_variant==7,"exploration reload")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	await press("fly")
	var game=get_tree().current_scene
	check(game.stage.id==0 and not game.stage.get("free",false) and Course.GATES.size()==5,"normal game after free")
	game.action("home")
	await frames(16)
	print("FLIER ",not fail," destinations=",Profile.survey," cr=",Profile.credits)

func studio():
	await press("fly")
	var g=get_tree().current_scene
	g.set_process(false)
	g.reset(true)
	for i in [0,3,6]:
		if i>0:
			g.run=g.Run.new()
			g._change_course(Stages.get_stage(i),"",true)
		g.countdown=0.
		for j in 32:g._process(.1)
		await pulse(KEY_TAB)
		g.update_pose()
		var before:float=g.pilot.clock
		await pulse(KEY_F2)
		if not g.photo.active:check(false,"open photo");return
		check(g.paused and not g.hud.visible and not g.deck.visible,"enter photo from cockpit")
		g._process(.1)
		check(before==g.pilot.clock,"photo time")
		await snap("photo"+str(i))
		await pulse(KEY_H)
		for preset in [[.24,.081,13.7,39.],[1.39,.167,20.,37.],[2.45,.18,23.,34.]]:
			g.photo.yaw=preset[0]
			g.photo.pitch=preset[1]
			g.photo.reach=preset[2]
			g.photo.fov=preset[3]
			g.photo.place()
			await frames(4)
			await snap("orbit%d_%d"%[i,roundi(preset[0]*10)])
		if i==0 and DisplayServer.get_name()!="headless":
			await pulse(KEY_H)
			await pulse(KEY_G)
			await pulse(KEY_ENTER)
			await frames(3)
			var file:String=g.photo.last_file
			check(not file.is_empty() and FileAccess.file_exists(file),"capture")
			if FileAccess.file_exists(file):
				var img=Image.load_from_file(file)
				check(img.get_size()==get_window().size,"native size")
				print("PHOTO ",img.get_size())
				DirAccess.remove_absolute(file)
			await snap("saved")
		await pulse(KEY_ESCAPE)
		check(not g.paused and g.hud.visible and g.deck.visible and g.viewmode==4,"resume cockpit")
		await pulse(KEY_TAB)
		g.update_pose()
		await pulse(KEY_ESCAPE)
		await pulse(KEY_F2)
		check(g.photo.active and not g.overlay.visible,"pause open")
		await pulse(KEY_F2)
		check(g.paused and g.overlay.visible,"restore panel")
		await pulse(KEY_ESCAPE)
		check(not g.paused,"resume from photo panel")
	print("STUDIO ",not fail)

func service_station():
	await press("bench",12)
	var lab=get_tree().current_scene
	var panel=lab.panel
	var b:Dictionary=panel.buttons
	await snap("bench")
	await click_on(b[KEY_G])
	check(lab.step_id==0 and b[KEY_RIGHT].visible and not b[KEY_I].visible,"bench assembly focus")
	await click_on(b[KEY_RIGHT])
	await click_on(b[KEY_RIGHT])
	await click_on(b[KEY_TAB])
	check(lab.solo and lab.parts.M02_STEP_Flange.visible and not lab.parts.RotorLP.visible,"flange")
	await snap("flange")
	await click_on(b[KEY_G])
	await click_on(b[KEY_E])
	await frames(31)
	check(lab.amount>.98 and lab.exploded,"exploded mode")
	await snap("bench_parts")
	await click_on(b[KEY_I])
	check(not lab.start and lab.note_time>0.,"guard spinning parts")
	await snap("bench_guard")
	await click_on(b[KEY_R])
	await click_on(b[KEY_I])
	await frames(46)
	check(lab.start and lab.state.n1>.2,"start engine")
	var area:Rect2=panel.throttle.get_global_rect()
	for on in [true,false]:
		var click=InputEventMouseButton.new()
		click.button_index=MOUSE_BUTTON_LEFT
		click.pressed=on
		click.position=area.position+area.size*Vector2(.76,.5)
		get_viewport().push_input(click,true)
	await frames(32)
	check(lab.power>.56 and lab.power<.95 and not lab.drag,"mouse throttle")
	await click_on(b[KEY_3])
	var hold_boost=InputEventMouseButton.new()
	hold_boost.button_index=MOUSE_BUTTON_LEFT
	hold_boost.pressed=true
	hold_boost.position=b[KEY_SHIFT].get_global_rect().get_center()
	get_viewport().push_input(hold_boost,true)
	await frames(53)
	check(lab.hot and lab.state.burner>.6,"mouse reheat")
	await snap("bench_hot")
	hold_boost.pressed=false
	get_viewport().push_input(hold_boost,true)
	await frames(8)
	check(not lab.hot and not panel.burning and not lab.drag,"released reheat")
	await click_on(b[KEY_X])
	check(lab.unit.show_core,"inspect core")
	await click_on(b[KEY_1])
	await snap("bench_core")
	await click_on(b[KEY_ESCAPE])
	check(get_tree().current_scene.page=="home","back from lab")
	print("SERVICE ",not fail)

func performance_options():
	await press("settings")
	await press("tab_performance")
	await snap("performance")
	await press("resolution0")
	await press("fps_cap0")
	await press("fps_meter")
	await press("vsync")
	check(RenderQuality.frame_limit()==30 and Profile.fps_meter and not Profile.vsync,"frame budget controls")
	if DisplayServer.get_name()!="headless":
		check(is_equal_approx(get_window().scaling_3d_scale,.70),"70 percent scale")
	await snap("performance_eco")
	await press("resolution1")
	await press("fps_cap2")
	check(RenderQuality.frame_limit()==120,"120 budget")
	await press("fps_cap1")
	var path="user://meter_%d.cfg"%OS.get_process_id()
	check(Profile.save_to(path),"persist performance")
	Profile.restore(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(Profile.fps_meter and Profile.resolution==1 and RenderQuality.frame_limit()==60 and not Profile.vsync,"restore performance")
	await press("back")
	await press("fly")
	var g=get_tree().current_scene
	g.countdown=0.
	g.reset(true)
	await frames(72)
	await snap("meter")
	if DisplayServer.get_name()!="headless":
		check(is_equal_approx(get_window().scaling_3d_scale,.85),"85 percent scale")
		check(get_viewport().get_texture().get_image().get_size()==get_window().size,"unscaled instruments")
	print("GOVERNOR ",not fail," cap=",RenderQuality.frame_limit()," output=",get_window().size)

func details():
	await press("fly")
	var g=get_tree().current_scene
	g.set_process(false)
	g.reset(true)
	g.hide_instruments=true
	g.hud.hide()
	g.signals.hide()
	g.ship.hide()
	for thing in g.valley.landmarks:
		if thing.title!="海上保障船":continue
		var q:Vector3=thing.pos-Vector3.UP*6.5
		g.cam.fov=38.
		for i in 2:
			g.cam.position=q+[Vector3(36.,11.,35.),Vector3(-45.,33.,-24.)][i]
			g.cam.look_at(q)
			await frames(7)
			await snap("tender"+str(i))
		break
	var rotor=g.valley._rotors[0].global_position
	rotor.y=0.
	g.cam.position=rotor+Vector3(24.,16.,32.)
	g.cam.look_at(rotor+Vector3.UP*3.)
	await frames(7)
	await snap("rotor")
	var lights=0
	for mark in g.valley.landmarks:
		if mark.title!="海岬灯塔":continue
		g.cam.position=mark.pos+Vector3(-55.,6.,62.)
		g.cam.look_at(mark.pos-Vector3.UP*15.)
		await frames(7)
		await snap("lamp"+str(lights))
		lights+=1
		if lights==2:break
	g.ship.show()
	g.hud.show()
	g.hide_instruments=false
	g.countdown=0.
	for i in [0,4,8]:
		if i!=0:
			g.run=g.Run.new()
			g._change_course(Stages.get_stage(i),"",true)
			g.countdown=0.
		for j in 40:g._process(.1)
		await frames(8)
		await snap("preset%d_%d_%d_%d"%[i,0 if Profile.low_fx() else Profile.graphics,Profile.guides,Profile.grade])
	print("DETAILS ",not fail)

func benchmark():
	# Short repeatable render sample. Use 30 Hz playback, independent wall
	# deltas, no waiting on v-sync. Leave out warm-up and scene assembly.
	Engine.max_fps=0
	var started=Time.get_ticks_msec()
	await press("fly")
	var g=get_tree().current_scene
	g.set_process(false)
	g.reset(true)
	for i in [0,3,6]:
		if i>0:
			g.run=g.Run.new()
			started=Time.get_ticks_msec()
			g._change_course(Stages.get_stage(i),"",true)
		g.countdown=0.
		var init_ms=Time.get_ticks_msec()-started
		var dtimes:PackedFloat64Array=[]
		var used=0.
		var before=0
		for j in 149:
			g._process(1./30.)
			await RenderingServer.frame_post_draw
			var now=Time.get_ticks_usec()
			if j>=29:
				dtimes.append((now-before)*.001)
				used+=now-before
			before=now
		dtimes.sort()
		var fps=120000000./used
		var calls=int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var tris=int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		var vram=int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.)
		print("BENCH ",JSON.stringify({"area":i,"size":str(get_window().size),"graphics":0 if Profile.low_fx() else Profile.graphics,"prep":init_ms,"n":dtimes.size(),"fps":snappedf(fps,.1),"ms":snappedf(dtimes[59],.01),"p95":snappedf(dtimes[113],.01),"max":snappedf(dtimes[119],.01),"draw":calls,"prim":tris,"gpu_mb":vram}))

func trailer():
	await preload("res://career/showreel.gd").new().film(self)
	await frames(4)
