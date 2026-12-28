extends Node
# Opt-in, isolated Godot review. Drive the same Buttons, keys and flight scenes as a player.
var fail=false
var movie=false
func _ready():
	var args=OS.get_cmdline_user_args()
	movie=args.has("--showcase")
	if not Profile.isolated:return
	Profile.quick_start=true # This suite tests existing in-flight impact cases.
	if args.has("--impact"):await impact()
	elif movie:await showcase()
	else:await checks()

func check(value,reason):
	if not value:
		push_error("Review failed: "+reason)
		fail=true

func frames(count):
	for i in count:await get_tree().process_frame

func key(k,down=true):
	var e=InputEventKey.new()
	e.keycode=k
	e.pressed=down
	Input.parse_input_event(e)
	await frames(2)

func pulse(k):
	await key(k)
	await key(k,false)
	await frames(5)

func press(id,wait=10):
	var hub=get_tree().current_scene
	await wait_for_page(hub)
	if hub.has_method("_set_more") and hub.page=="home" and id!="more" and ((id in hub.MORE_KEYS)!=hub.more_panel.visible):
		await press("more")
	var b=hub.buttons[id]
	check(not b.disabled,"disabled "+id)
	var pt=b.get_global_rect().get_center()
	var pointer=InputEventMouseMotion.new()
	pointer.position=pt
	# Deliver one coherent click into the viewport. Mixing native pointer updates between
	# a synthetic press and release can drag the virtual cursor off the selected button.
	get_viewport().push_input(pointer,true)
	for down in [true,false]:
		var click=InputEventMouseButton.new()
		click.position=pt
		click.button_index=MOUSE_BUTTON_LEFT
		click.pressed=down
		get_viewport().push_input(click,true)
	await frames(wait+3)
	if id in ["fly","launch"] and OS.get_cmdline_user_args().has("--departures"):return
	await wait_for_page(hub)

# Real loading duration varies with the shader cache and the worker budget.
# Preserve the same viewport clicks, even when assembly outlasts a fixed delay.
func wait_for_page(hub):
	var tree=get_tree()
	var until:=Time.get_ticks_msec()+30000
	var waited:=false
	while is_instance_valid(hub) and hub.is_inside_tree() and hub.has_method("_set_more") and (hub.changing or hub.transferring):
		if Time.get_ticks_msec()>=until:
			check(false,"menu load timed out")
			return
		waited=true
		await tree.process_frame
	if not tree.current_scene:await tree.scene_changed
	if waited or not is_instance_valid(hub) or hub!=tree.current_scene:await frames(3)

# Drive the production gesture, including release after commit. A simple tap
# still exercises cancellation and must leave the account unchanged.
func hold_upgrade():
	var hub=get_tree().current_scene
	var target:Button=hub.buttons.upgrade
	var pos=target.get_global_rect().get_center()
	var before=Profile.credits
	await press("upgrade",1)
	check(Profile.credits==before,"tap cannot spend")
	for down in [true,false]:
		var click=InputEventMouseButton.new()
		click.position=pos
		click.button_index=MOUSE_BUTTON_LEFT
		click.pressed=down
		get_viewport().push_input(click,true)
		if down:await get_tree().create_timer(1.12).timeout
	check(Profile.credits<before,"hold committed")
	await get_tree().create_timer(2.10).timeout

func snap(id):
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var target=OS.get_executable_path().get_base_dir() if OS.has_feature("template") else ProjectSettings.globalize_path("res://../work")
	var image=get_viewport().get_texture().get_image()
	print("FRAME ",id," ",image.save_png(target.path_join("ng_"+id+".png")))

# Exercise unbuttoned relative motion through the same viewport as the player.
func move_stick(game,axes:Vector2):
	var input=game.flight_input
	var target:Vector2=axes*(1.-input.DEADZONE)+axes.sign()*input.DEADZONE
	var event:=InputEventMouseMotion.new()
	event.relative=(target-input.pointer)*Vector2(1.,-1.)*input.TRAVEL
	get_viewport().push_input(event,true)

func fly_over_ridge(game,top:float):
	var p=game.pilot
	var range_left:float=p.actual.distance_to(p.destination)
	var altitude:=lerpf(p.destination.y+65.,top,smoothstep(500.,2100.,range_left))
	var climb:=clampf((altitude-p.actual.y-p.speed*p.heading.y*.46)/230.,-.52,.71)
	# A real runway exit retains the current heading. Steer toward the
	# finish instead of assuming the initial bearing already points at it.
	var turn:=0.
	if p.has_method("track_velocity"):
		var line:Vector3=p.destination-p.actual
		var course:Vector3=p.track_velocity()
		turn=clampf(angle_difference(atan2(course.x,-course.z),atan2(line.x,-line.z))*6.,-.79,.79)
	move_stick(game,Vector2(turn if absf(turn)>.002 else 0.,climb if absf(climb)>.01 else 0.))

func checks():
	# These laps deliberately bypass every gate using unrestricted steering.
	Profile.assist=false
	var hub=get_tree().current_scene
	await frames(12)
	check(hub.film.is_playing() and hub.film.stream_position>.05,"video playback")
	await snap("home")
	if OS.has_feature("template"):
		await frames(797)
		print("LOOP ",hub.film.stream_position)
		check(hub.film.is_playing() and hub.film.stream_position<2. and hub.film.stream_position>0.,"loop")
	await press("motion")
	var t=hub.film.stream_position
	await frames(6)
	check(absf(hub.film.stream_position-t)<.01,"pause")
	await press("motion")
	await press("sound")
	check(Profile.muted,"mute")
	await press("sound")
	await press("bay")
	await snap("bay")
	for n in 8:
		await press("slot"+str(n),1)
		check(hub.part==n and hub.view.highlighted.size()>0,"highlight "+str(n))
	await snap("coating")
	await press("slot0")
	await hold_upgrade()
	check(Profile.credits==4750 and Profile.levels[0][0]==2,"upgrade")
	await press("fleet")
	check(hub.buttons.plane1.disabled and not Profile.select(1),"locked")
	await snap("fleet")
	for i in [1,2]:
		await press("look"+str(i))
		check(hub.view.airframe==i and Profile.active==0,"preview")
		await snap("look"+str(i))
		await press("back")
	await press("back")
	await press("settings")
	await snap("settings")
	await pulse(KEY_ESCAPE)
	await press("bench")
	await snap("stand")
	await pulse(KEY_ESCAPE)
	for i in 3:
		if i>0:
			await press("fleet")
			await press("plane"+str(i))
			await press("accept")
			check(Profile.active==i and Profile.levels[i][0]==1 and Profile.levels[0][0]==2,"per-model gear")
			await press("back")
		await press("fly")
		var game=get_tree().current_scene
		check(not game.demo and game.airframe==i,"launch")
		await snap("launch"+str(i))
		for lap in [2,3,1][i]:
			if lap>0:await pulse(KEY_R)
			var old=Profile.credits
			game.set_process(false)
			for tick in 550:
				fly_over_ridge(game,620.)
				game._process(.1)
				if tick%10==0:await frames(1)
				if game.pilot.failed or game.pilot.victory:break
			game.set_process(true)
			await frames(6)
			print("FLIGHT ",i," ",lap," ",game.pilot.passed," ",game.pilot.narrow_clearance," ",game.payment," ",Profile.credits)
			check(game.pilot.victory and game.pilot.passed==0 and not game.pilot.failed and game.payment==Profile.credits-old and game.payment>0,"rewarded lap")
			if fail:break
		if i==0:await snap("reward")
		await pulse(KEY_ESCAPE)
		if fail:break
	await press("fleet")
	await snap("unlocked")
	var file="user://review_"+str(OS.get_process_id())+".cfg"
	Profile.save_to(file)
	var saved=Profile.credits
	Profile.credits=0
	Profile.active=0
	Profile.restore(file)
	check(Profile.credits==saved and Profile.active==2 and Profile.levels[0][0]==2 and Profile.runs==[2,3,1],"save/load")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	print("NATIVE_REVIEW ",not fail," runs=",Profile.runs," credits=",Profile.credits)
	get_tree().current_scene.shutdown()

func showcase():
	await frames(152)
	await snap("turn")
	await frames(33)
	await press("bay",49)
	await press("slot2",29)
	await press("slot7",34)
	await press("slot0",31)
	await hold_upgrade()
	await press("fleet",51)
	await press("look1",47)
	await press("back",16)
	await press("look2",49)
	await press("back",17)
	await press("back",23)
	await press("bench",27)
	await pulse(KEY_I)
	await key(KEY_W)
	await frames(28)
	await key(KEY_W,false)
	await pulse(KEY_ESCAPE)
	await frames(27)
	await press("fly",110)
	await snap("course")
	await frames(78)
	await leave_classic()
	await frames(29)
	print("NATIVE_SHOWCASE_COMPLETE")
	get_tree().current_scene.shutdown()

func check_shards(fx,primary,tracked):
	# The largest child reuses its parent's rigid body. Count distinct new bodies too.
	var split={}
	var shards={}
	var original_ids=primary.values()
	var moving=0
	for body in fx.debris:
		if body.generation!=1:continue
		var source=String(body.source_tag)
		check(primary.has(source),"unknown source "+source)
		split[source]=split.get(source,0)+1
		shards[body.get_instance_id()]=true
		var geometry=false
		var hull=false
		for node in body.get_children():
			if node is MeshInstance3D and node.is_visible_in_tree() and node.mesh is ArrayMesh and node.mesh.get_surface_count()>0:geometry=true
			if node is CollisionShape3D and node.shape and not node.disabled:hull=true
		check(geometry and hull and body.collision_layer!=0 and body.collision_mask!=0,"shard mesh and collider "+body.name)
		check(not body.freeze and body.initial.is_finite() and body.initial.length_squared()>0.,"shard velocity "+body.name)
		if body.get_instance_id() not in original_ids and body.linear_velocity.length_squared()>.01:moving+=1
	var f=fx.fracture
	print("FRACTURE primary=",primary.size()," events=",f.events," impacts=",f.impacts," shards=",shards.size()," moving_new=",moving," total=",fx.debris.size())
	check(primary.size()==f.primary_count and split.size()==f.events and shards.size()==f.shards,"fracture counts")
	check(moving>0 and fx.debris.size()==primary.size()+shards.size()-split.size(),"additional moving rigid bodies")
	for source in split:check(split[source]>=2 and shards.has(primary.get(source)),"incomplete split "+source)
	print("FOLLOW_SPLIT ",tracked," age=",f.follow_age," pieces=",split.get(tracked,0))
	check(f.follow_age>fx.BURST+1.9 and f.follow_age<=fx.age and split.get(tracked,0)>=2,"tracked assembly split")
	check(is_instance_valid(fx.lead) and fx.lead.get_instance_id()==primary.get(tracked) and fx.lead.source_tag==tracked,"tracking retained shard")

func check_trail(fx,id):
	var samples=0
	for carrier in fx.embers:
		if carrier.piece==fx.lead and carrier.mesh.is_visible_in_tree() and carrier.mesh.mesh and carrier.mesh.mesh.get_surface_count()>0:
			samples=carrier.history.size()
	var framed=is_instance_valid(fx.lead) and fx.game.cam.is_position_in_frustum(fx.lead.global_position)
	print("TRAIL ",id," samples=",samples," framed=",framed)
	check(samples>=2 and framed,"tracking smoke "+id)

# Start the isolated impact checks on short, reproducible final approaches.
func impact_approach(game,variant:int):
	var p=game.pilot
	var course=game.Course
	var axis:Basis=course.gate_axis(course.NARROW)
	p.heading=-axis.z
	p.actual=course.gate_center(course.NARROW)+axis*Vector3(10. if variant==1 else 0.,0.,92.)
	if variant==2:
		p.actual=Vector3(0.,11.,-218.)
		p.gamma=-.17
		p.bank=-.66
		p.heading=Vector3(0.,sin(p.gamma),-cos(p.gamma))
		move_stick(game,Vector2(-.51,-.2))
	else:
		p.gamma=asin(p.heading.y)
		move_stick(game,Vector2(0.,p.gamma/deg_to_rad(54.)))
	p.yaw=atan2(p.heading.x,-p.heading.z)
	p.d=-p.actual.z
	p.pos=Vector2(p.actual.x,p.actual.y)
	game.update_pose()

func impact():
	Profile.assist=false
	var args=OS.get_cmdline_user_args()
	var stills=not args.has("--record")
	var variant=1 if args.has("--kx-test") else (2 if args.has("--vx-test") else 0)
	if variant>0:Profile.active=variant
	await frames(24)
	await snap("glass")
	if not stills:
		await frames(122)
		await snap("glass_turn")
		await frames(10)
	await press("fly",9)
	var game=get_tree().current_scene
	impact_approach(game,variant)
	for j in 630:
		if game.crash:break
		await frames(1)
	if not game.crash:
		push_error("Expected contact on the test approach")
		game.close_player(3)
		return
	var fx=game.crash
	print("CONTACT ",game.pilot.d," gate ",fx.contact.gate," mesh ",fx.contact.group.name," point ",fx.hit_local)
	if variant==0:check(fx.contact.gate==3 and fx.contact.name.ends_with("主翼"),"wing contact")
	if variant==1:check(fx.contact.gate==3 and fx.contact.name=="机头","nose contact")
	if variant==2:check(fx.contact.ground_hit and fx.hit_local.x< -7.,"terrain tip contact")
	var funds=Profile.credits
	var primary={}
	var tracked=""
	var burst:float=fx.BURST
	for info in [[.1,"approach"],[.28,"brake"],[.46,"detail"],[burst+.01,"spark"],[burst+.24,"burst"],
			[burst+.52,"fire"],[burst+.82,"smoke"],[burst+1.2,"plume"],[burst+1.9,"chase"],[burst+2.22,"debris"],[burst+3.1,"split"],[burst+3.6,"after"],[burst+4.5,"rest"]]:
		while fx.age<info[0]:await frames(1)
		if info[1]=="detail":check(is_equal_approx(fx.rate,fx.SLOW),"local clock")
		if info[1]=="spark":
			var forward:=0.
			var mass:=0.
			for body in fx.debris:
				primary[String(body.name)]=body.get_instance_id()
				forward+=body.mass*body.initial.dot(game.pilot.heading)
				mass+=body.mass
			check(mass>0. and forward>mass*game.pilot.speed*.60,"forward inertia")
		if info[1]=="burst":
			check(fx.exploded and fx.blast.is_visible_in_tree() and fx.blast.material_override.get_shader_parameter("life")>0.,"main blast")
		if info[1] in ["chase","debris","split","after","rest"]:check_trail(fx,info[1])
		if info[1]=="chase" and is_instance_valid(fx.lead):
			tracked=String(fx.lead.name)
			check(fx.lead.generation==0 and fx.fracture.follow_age==0. and primary.get(tracked)==fx.lead.get_instance_id(),"intact tracking target")
		if info[1]=="split":
			check(fx.debris.size()>12 and not game.ship.visible,"separated")
			check_shards(fx,primary,tracked)
		if stills or info[1] in ["detail","smoke","debris","split"]:await snap(info[1])
	print("COLLISIONS environment=",fx.contacts," component=",fx.cross_contacts," initial=",fx.debris[0].initial," hulls=",game.contact.assemblies.size())
	check(fx.contacts>0 and fx.cross_contacts>0,"rigid contacts")
	print("BREAKUP ",fx.debris.size()," ",fx.contact.name," slow rate ",fx.SLOW," credits ",Profile.credits)
	check(Profile.credits==funds,"no crash reward")
	await pulse(KEY_R)
	check(not game.crash and not is_instance_valid(fx) and game.ship.is_visible_in_tree() and not game.pilot.failed and game.hud.visible,"reset")
	await frames(27)
	await snap("retry")
	if stills and variant==0:
		game.set_process(false)
		impact_approach(game,variant)
		while not game.pilot.failed and game.pilot.clock<4.:game._process(.1)
		game.set_process(true)
		await frames(15)
		await pulse(KEY_P)
		check(not game.crash and game.demo and game.ship.visible,"interrupt")
	await leave_classic()
	print("CRASH_REVIEW ",not fail)
	get_tree().current_scene.shutdown()

func leave_classic():
	var flight=get_tree().current_scene
	await pulse(KEY_ESCAPE)
	# Escape opens Pause on a live flight. The demo and result screens
	# already returned to the hangar on the first key press.
	if is_instance_valid(flight) and flight.classic_paused:
		flight.exit_classic()
		await get_tree().scene_changed
		await frames(4)
	check(get_tree().current_scene.has_method("shutdown"),"left classic")
