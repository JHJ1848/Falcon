extends SceneTree
# godot --headless --audio-driver Dummy --path game --script ../tools/flight/verify_jets.gd -- --career-sim
# Render state only. No screenshots, real profile changes or benchmark thresholds.
const DT := 1. / 60.
var profile
var failures := 0
var checks := 0
var jets_script: Script
var engine_script: Script

func _initialize():
	_suite.call_deferred()

func check(ok: bool, name: String):
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", name)

func _suite():
	profile = root.get_node("Profile")
	if not profile.isolated or not OS.get_cmdline_user_args().has("--career-sim"):
		printerr("Requires -- --career-sim")
		quit(2)
		return
	# Headless starts with a 64 x 64 window. Match the game's native
	# viewport for the projection-dependent nozzle detail checks.
	if DisplayServer.get_name()=="headless": root.size = Vector2i(1280,720)
	profile.muted = true
	profile.dynamic_weather = false
	jets_script = load("res://propulsion/flight_jets.gd")
	engine_script = load("res://propulsion/engine_state.gd")
	for frame in 3:
		for budget in [false,true]:
			var last := 0.
			for level in range(1,preload("res://fleet/design.gd").max_level(frame)+1):
				var length := _kit(frame,level,budget)
				check(length > last, "wet length %d / %d / %s" % [frame,level,budget])
				last = length
	for frame in 3:
		_skills(frame)
	await _sortie(false)
	await _sortie(true)
	print("FLIGHT JETS  ", checks, " checks, ", failures, " failures")
	quit(1 if failures else 0)

func _kit(frame:int, level:int, budget:bool) -> float:
	var label := "%d-%d budget=%s " % [frame,level,budget]
	var body := Node3D.new()
	root.add_child(body)
	var rig = jets_script.new()
	body.add_child(rig)
	rig.setup(frame,level,budget)
	var engine = engine_script.new()
	engine.prime(.72)
	var left = rig.channels[0]
	var right = rig.channels[1]
	var kick := 0.
	var dry := 0.
	var length := 0.
	for n in 120:
		var wet := n >= 10
		engine.step(DT,1. if wet else .72,wet,true)
		var fan := Vector4(engine.plume(),engine.n1,engine.n2,engine.actuator)
		var state := Vector4(engine.burner,.51,0.,engine.temp)
		var controls := Vector4(6. if frame==2 else 0.,1.2,4.1,0.)
		body.position += Vector3(sin(.01*n),0.,-2.9)
		rig.fly(n*DT,null,fan,state,engine.low_phase,177.,true,controls)
		kick = maxf(kick,rig.burn.kick)
		if n==9:dry = rig.burn.length_m.x
		if n>=90:length += rig.burn.length_m.x/30.
	check(dry>0. and length>dry*1.9 and kick>.85,label+"dry / lightoff / reheat")
	check(left.nozzle.mesh == right.nozzle.mesh and left.fire != right.fire,label+"shared mesh, independent power")
	check(left.stream.visible and right.stream.visible and rig.wake._stream.is_visible_in_tree(),label+"two plumes + history")
	check((left.haze==null)==budget and (left.glow==null)==budget,label+"budget")
	check((rig.burn.steering[0].distance_to(rig.burn.steering[1])>.05)==(frame==2),label+"vectoring")
	if frame==2:
		for sample in 21:
			left.nozzle.pose(3.,sample*.05,.8,.67,.9,.5,38.)
			var r:Vector2=left.nozzle.radii
			check(r.x/r.y>=1.10 and r.x/r.y<=1.2,label+"outlet %d"%sample)
		var flow:Vector2=right.fire.get_shader_parameter("shape")
		check(flow.is_equal_approx(right.nozzle.radii/right.nozzle.radii.x),label+"jet root")
	var cells:int = rig.wake._count
	rig.refocus(null)
	check(cells==rig.wake._count and cells>10,label+"freeze")
	body.hide()
	check(not rig.wake._stream.is_visible_in_tree(),label+"hidden carrier")
	body.show()
	engine.fuel_kg = 0.
	engine.step(DT,1.,true,true)
	rig.fly(2.,null,Vector4(engine.plume(),engine.n1,engine.n2,engine.actuator),
			Vector4(engine.burner,.66,0.,engine.temp),engine.low_phase,177.,true)
	check(not left.stream.visible and not right.stream.visible and rig.burn.hot.x>.1,label+"fuel cutoff / residual heat")
	rig.reset()
	check(rig.wake._count==0 and not rig.distress.visible,label+"reset")
	body.free()
	return length

func _skills(frame: int):
	var b = load("res://propulsion/flight_burn.gd").new(frame,5)
	var skills = load("res://systems/abilities.gd").new()
	var e = engine_script.new()
	e.prime(.72)
	var peaks := 0
	var last := 0.
	var peak_length := 0.
	var steering := 0.
	for i in 244:
		if i==4:skills.trigger(frame,1)
		if i==160:skills.active=-1
		var wet:bool = skills.active>=0
		e.step(DT,1. if wet else .54,wet,true)
		var fan := Vector4(e.plume(skills.extra_speed()),e.n1,e.n2,e.actuator)
		b.sample(i*DT,fan,Vector4(e.burner,.31,0.,e.temp),215.,Vector4(skills.active+1,2.,4.,.03))
		if b.kick>.31 and last<=.31:peaks+=1
		last=b.kick
		peak_length=maxf(peak_length,b.length_m.y)
		steering=maxf(steering,b.steering[1].length())
	check(peaks>=3 if frame==0 else peaks==1,"light-off and pulse count %d"%frame)
	check((steering>.1)==(frame==2) and b.steering[1].length()<.001,"gimbal return %d"%frame)
	check(b.length_m.y<peak_length*.48 and b.overload<.02,"throttle release %d"%frame)

func _sortie(advanced: bool):
	profile.quick_start = true
	profile.advanced = advanced
	profile.active = 0
	profile.operation = -1
	profile.free_variant = 0
	profile.graphics = 2
	profile.levels[0][0] = 4
	var game = load("res://FreeFlight.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.disarm_controls()
	var p = game.pilot
	var rig = game.jets
	var replay = game.recording
	var system = p.systems
	# Start with clearance over the route, drive all heat with the normal lever.
	p.actual.y += 218.
	p.pos.y = p.actual.y
	check(rig.burn.grade==4 and rig.burn.frame==0,"equipped engine")
	var warning := false
	var interrupted := false
	var locked_at := -1.
	var seen_smoke := false
	var coast := Vector2.ZERO
	for i in 780:
		for step in 2:
			# Throttle detent is dry up to 70%. Use sustained partial reheat.
			game._simulate(Vector4(0.,0.,0.,.82 if i>24 else 0.))
			replay.sample(DT*.5)
		game.update_pose()
		if rig.burn.damage>0. and rig.burn.damage<1.:
			warning = true
			interrupted = interrupted or rig.burn.power.x < .13
		seen_smoke = seen_smoke or rig.distress.visible
		if system.thermal_lock and locked_at<0.:locked_at = replay._clock
		if locked_at>0. and replay._clock>locked_at+.52:
			coast = rig.burn.hot
			break
	check(not p.failed and locked_at>0.,"thermal trip")
	check(warning==advanced and interrupted==advanced and seen_smoke==advanced,"hot-section warning / misfire / soot")
	check(system.left_out==advanced and (rig.burn.power.x==0.)==advanced and rig.burn.power.y>.3,"independent right engine")
	if advanced:
		var fuel:float = p.engine.fuel_kg
		var stamp:float = rig.burn.time
		var smoke:int = rig.distress._cloud_index
		game.viewmode = 4
		game.update_pose()
		check(not rig.visible,"flight deck hides own aircraft")
		game.photo.open()
		game.photo.fov = 20.
		game.photo.place()
		check(rig.visible and rig.channels[0].nozzle._lod==0,"photographic close-up")
		game.photo.switch_lens()
		game.photo.eye = p.actual + Vector3(80.,100.,870.)
		game.photo.place()
		check(rig.channels[0].nozzle._lod==2,"distant silhouette")
		game.photo.close()
		check(not rig.visible and rig.burn.time==stamp and rig.distress._cloud_index==smoke,"frozen emission")
		game.viewmode = 0
		game.update_pose()
		replay.open()
		replay.playing = false
		replay.seek(locked_at+.5)
		var ghost = replay._jets
		check(ghost.burn.damage==1. and ghost.burn.hot.distance_to(coast)<.1,"seek restores heat")
		check(ghost.wake._count>5 and ghost.distress.visible,"seek restores smoke and history")
		replay.seek(2.)
		check(ghost.burn.damage==0. and not ghost.distress.visible,"rewind clears later fault")
		replay.close()
		check(p.engine.fuel_kg==fuel and system.left_out,"replay did not change flight")
		check(rig.visible and not ghost.is_visible_in_tree(),"resume player only")
		var leader = load("res://operations/wing.gd").new()
		game.add_child(leader)
		leader.create(game,false)
		for i in 25:
			leader.lead(p,game.valley,DT)
			leader._process(DT)
		var other = leader._jets
		check(other.burn.grade==rig.burn.grade and other.channels[1].haze==null,"formation budget")
		check(other.burn.power.x>0. and rig.burn.power.x==0.,"isolated wingman power")
		leader.free()
	game.release_scene()
	game.queue_free()
	await process_frame
