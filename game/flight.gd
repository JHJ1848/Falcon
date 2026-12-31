extends Node3D
const Course=preload("res://course.gd")
const Pilot=preload("res://pilot.gd")
const FreePilot=preload("res://career/free/pilot.gd")
const Valley=preload("res://valley.gd")
var rewarded=false
var payment=0
var airframe=0
const Contact=preload("res://impact/contact.gd")
const Crash=preload("res://impact/crash.gd")
var contact=Contact.new()
var crash
var valley
const Rig=preload("res://propulsion/rig.gd")
var jets=preload("res://propulsion/flight_jets.gd").new()
var outlets=[]
var prop_sound=preload("res://propulsion/engine_audio.gd").new()
var ship:Node3D
var onboard=preload("res://fleet/installed.gd").new()
var cam:Camera3D
var pilot=Pilot.new()
var world:Environment
var sun:DirectionalLight3D
var classic=true
var course_aid
var classic_paused:=false
var classic_menu
var demo=true
var shooting=false
var soundstage
var controller=preload("res://controller.gd").new()
var flight_input=preload("res://systems/flight_input.gd").new()
var flight_display
var pad_controls
var touch_deck
var airfield
var gear_model
var radio
var operation
var expedition
var recording
var airport_display
var wash
var leaving=false
var verify=false
var captured=false
var viewmode=0
var fuel: Array[ShaderMaterial]:
	get: return jets.fuel
var hud:Control
var export_folder=""
var elapsed=0.
var accumulator=0.
var cam_style="cut"
var wings=[]
var relay_foil:=0.
var trails=[]
var _prime_vortex:=true
var paths=[[],[]]
var last_state=""
var HUD=preload("res://hud.gd")
func _ready():
	var args=OS.get_cmdline_user_args()
	shooting=args.has("take")
	if classic and not shooting:Profile.activity_changed.connect(_classic_activity)
	if not shooting and not Profile.isolated:Engine.max_fps=RenderQuality.frame_limit()
	if not shooting:add_child(prop_sound)
	else:prop_sound.free()
	if shooting:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
		export_folder=ProjectSettings.globalize_path("res://../renders/"+args[1])
		DirAccess.make_dir_recursive_absolute(export_folder)
		cam_style=args[2]
	if classic:Course.setup({})
	lighting()
	airframe=Profile.active
	if not shooting:prop_sound.configure_flight(airframe,Profile.levels[airframe][0])
	demo=not Profile.manual or shooting
	Profile.manual=true
	if classic:_classic_pilot()
	else:Profile.configure(pilot)
	build_space()
	_mount_aircraft()
	if classic and not shooting:
		course_aid=preload("res://career/guideway.gd").new()
		add_child(course_aid)
		course_aid.reset(airframe)
	if not shooting:
		radio=preload("res://airfields/radio.gd").new()
		add_child(radio)
	cam=Camera3D.new();add_child(cam);cam.current=true
	cam.near=.17;cam.far=5300.;cam.fov=59.2
	hud=HUD.new();hud.game=self
	hud.self_modulate.a=Profile.hud_alpha
	var ui=CanvasLayer.new()
	add_child(ui);ui.add_child(hud);hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not shooting:
		var pad_layer:=CanvasLayer.new()
		pad_layer.layer=12
		add_child(pad_layer)
		pad_controls=preload("res://systems/pad_flight.gd").new()
		pad_controls.game=self
		pad_layer.add_child(pad_controls)
		pad_controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		flight_display=preload("res://systems/flight_display.gd").new()
		flight_display.game=self
		flight_display.self_modulate.a=Profile.hud_alpha
		hud.add_child(flight_display)
		flight_display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		airport_display=preload("res://airfields/display.gd").new()
		airport_display.game=self
		airport_display.self_modulate.a=Profile.hud_alpha
		hud.add_child(airport_display)
		airport_display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if Profile.touch_ui:
			var touch_layer:=CanvasLayer.new()
			touch_layer.layer=10
			add_child(touch_layer)
			touch_deck=preload("res://systems/touch_deck.gd").new()
			touch_deck.game=self
			touch_layer.add_child(touch_deck)
			touch_deck.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if classic:
			classic_menu=preload("res://career/overlay.gd").new()
			classic_menu.game=self
			ui.add_child(classic_menu)
			pad_controls.watch(classic_menu)
			classic_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			open_airfield()
			airfield.begin(not demo and not Profile.quick_start)
			contact.bind(self)
			arm_controls()
	update_pose()
	if shooting:call_deferred("record",args)
	else:
		get_tree().auto_accept_quit=false
		verify=args.has("--verify-flight")
		soundstage=preload("res://acoustics.gd").new()
		add_child(soundstage)

func _mount_aircraft():
	ship=load(Profile.AIRFRAMES[airframe]).instantiate()
	add_child(ship)
	ship.name=Profile.catalog[airframe].call
	if not shooting:preload("res://career/aircraft_finish.gd").apply(ship,airframe,Profile.levels[airframe],Profile.paint[airframe])
	for key in ["WingL","WingR"]:wings.append(ship.find_child(key,true,false))
	var vortex=ShaderMaterial.new()
	vortex.shader=preload("res://propulsion/flight_vortex.gdshader")
	vortex.set_shader_parameter(&"eddies",preload("res://impact/turbulence.tres"))
	for s in [-1,1]:
		var group=[]
		for prefix in ["Flap","Stabilator","Foreplane","Yaw"]:group.append(ship.find_child(prefix+("R" if s>0 else "L"),true,false))
		controls.append(group)
		# Keep the stock, animated AX-72 convex hulls and fragment inventory
		# independent of the fitted cartridge and of cosmetic detail levels.
		var unit=Rig.new()
		ship.add_child(unit)
		unit.load_unit(true)
		unit.position=Vector3(s*pilot.engine.data.axis_x_m,0.,pilot.engine.data.inlet_z_m)
		for mesh in unit.find_children("*","MeshInstance3D",true,false):
			mesh.layers=0
			mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		outlets.append(unit)
		var vapor=MeshInstance3D.new()
		vapor.mesh=ImmediateMesh.new()
		vapor.material_override=vortex
		vapor.extra_cull_margin=.43
		vapor.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(vapor)
		trails.append(vapor)
	ship.add_child(jets)
	jets.setup(airframe,Profile.levels[airframe][0],Profile.low_fx())
	if not shooting:onboard.fit(ship,airframe,Profile.levels[airframe])
	if not shooting:
		gear_model=preload("res://airfields/gear/gear.gd").new()
		ship.add_child(gear_model)
		gear_model.build(airframe,Profile.low_fx())

func open_airfield():
	airfield=preload("res://airfields/airfield.gd").new()
	valley.add_child(airfield)
	airfield.build(self)
	if not wash:
		wash=preload("res://airfields/wash.gd").new()
		add_child(wash)
		wash.build(self)

func route_started():
	paths=[[],[]]
	if recording:recording.mark("离场",2.)

func flight_axes()->Basis:
	if absf(pilot.heading.y)<.9999:return Basis.looking_at(pilot.heading,Vector3.UP)
	return Basis.looking_at(pilot.heading,Vector3.FORWARD)

func _classic_pilot():
	pilot=Pilot.new() if demo else FreePilot.new()
	Profile.configure(pilot)
	if demo:pilot.actual=Course.center(0.)
	else:pilot.setup({"rank":0},Profile.levels[airframe])

func build_space():
	valley=Valley.new()
	valley.frame_id=airframe
	add_child(valley)

func lighting():
	var container=WorldEnvironment.new()
	add_child(container)
	world=Environment.new()
	container.environment=world
	world.background_mode=Environment.BG_SKY
	# Career supplies its own region sky before the first frame. Constructing
	# and immediately replacing this one leaves GLES radiance textures behind.
	if classic:
		var sky=Sky.new()
		var panorama=PanoramaSkyMaterial.new()
		panorama.panorama=load("res://surface/drackenstein_quarry_puresky_4k.hdr")
		sky.sky_material=panorama
		sky.radiance_size=Sky.RADIANCE_SIZE_256
		world.sky=sky
		world.sky_rotation=Vector3(0,1.06,0)
	world.background_energy_multiplier=.46
	world.ambient_light_source=Environment.AMBIENT_SOURCE_SKY;world.ambient_light_energy=.62
	world.tonemap_mode=Environment.TONE_MAPPER_ACES
	world.tonemap_exposure=.807
	world.tonemap_white=5.5
	world.fog_enabled=true
	world.fog_density=.00091
	world.fog_light_color=Color(.675,.749,.827)
	world.fog_light_energy=.893
	world.fog_sky_affect=.089
	world.fog_aerial_perspective=.327
	world.fog_sun_scatter=.185
	world.ssao_enabled=not Profile.low_fx() and RenderingServer.get_current_rendering_method()=="forward_plus"
	world.ssao_radius=1.03
	world.ssao_intensity=2.58
	world.ssao_power=1.7
	world.glow_enabled=not (Profile.touch_ui and Profile.low_fx())
	world.glow_intensity=.39
	world.glow_strength=.573
	world.glow_bloom=.003
	world.glow_hdr_threshold=1.21
	world.glow_blend_mode=Environment.GLOW_BLEND_MODE_ADDITIVE
	sun=DirectionalLight3D.new();add_child(sun)
	sun.light_color=Color(1,.91,.799);sun.light_energy=2.32
	sun.light_specular=.75
	sun.shadow_enabled=true
	sun.directional_shadow_max_distance=510
	# Allocate the first shadow cascade to the aircraft and close tracking shots.
	sun.directional_shadow_split_1=.061
	sun.directional_shadow_split_2=.175
	sun.directional_shadow_split_3=.43
	sun.directional_shadow_blend_splits=not Profile.low_fx()
	sun.directional_shadow_fade_start=.81
	sun.shadow_bias=.035
	sun.light_angular_distance=.57
	sun.rotation_degrees=Vector3(-38,-136,0)
	if not classic:return
	for i in range(13):
		var l=OmniLight3D.new();add_child(l)
		l.omni_range=31;l.light_energy=18;l.position=Vector3(0,20,-i*30)
		l.light_color=Color(.695,.833,1)
func _notification(what):
	if what==NOTIFICATION_WM_CLOSE_REQUEST and is_inside_tree() and not shooting:close_player()

func _classic_activity(active:bool):
	if not is_node_ready() or leaving:return
	if active:
		if not classic_paused:arm_controls()
	elif (Profile.touch_ui or Profile.pad_hint) and not demo and not pilot.failed and not pilot.victory:
		pause_classic(true)
	else:
		disarm_controls()
		controller.reset()
	if not Profile.isolated:Engine.max_fps=RenderQuality.frame_limit() if active else 10

# Separate from HUD visibility, including after a focus loss on mobile.
func pause_classic(stop:bool):
	if not classic or not classic_menu or (Profile.interrupted and not stop):return
	classic_paused=stop
	if stop:
		disarm_controls()
		controller.reset()
		classic_menu.show_pause()
	else:
		classic_menu.close_panel()
		arm_controls()
	radio.pause(stop)
	for player in soundstage.layers.values()+prop_sound.players+prop_sound.effects:
		player.stream_paused=stop
	if not Profile.isolated:Engine.max_fps=30 if stop else RenderQuality.frame_limit()

func exit_classic():
	release_scene()
	get_tree().change_scene_to_file.call_deferred("res://menu/Menu.tscn")

func observe_device(event:InputEvent):
	if Profile.interrupted:return
	Profile.input_source.observe(event)
	if Profile.pad_hint:
		if controller.device!=Profile.input_source.pad_id:
			flight_input.clear_pointer()
			if is_instance_valid(touch_deck):touch_deck.clear()
			controller.device=Profile.input_source.pad_id
		controller.observe(event)
	elif controller.device>=0:controller.release_pad()
	if is_instance_valid(pad_controls):pad_controls.observe_release(event)

func arm_controls():
	controller.device=Profile.input_source.pad_id
	controller.guard_held()
	flight_input.set_flying(not (classic_paused or Profile.interrupted or demo or shooting or leaving or pilot.failed or pilot.victory) and (Profile.isolated or get_window().has_focus()))

func disarm_controls():
	controller.cancel_shortcuts()
	flight_input.set_flying(false)
	if is_instance_valid(touch_deck):touch_deck.clear()
	if is_instance_valid(flight_display):flight_display.hide()

func _exit_tree():
	controller.release_pad()
	flight_input.set_flying(false)

func _input(event):
	if classic and not shooting and not leaving and is_node_ready():
		observe_device(event)
		if pad_controls.handle(event):
			get_viewport().set_input_as_handled()
			return
		flight_input.handle(event)

func skills_available()->bool:
	return flight_input.enabled and (not airfield or airfield.phase==airfield.Phase.FLIGHT)

func use_system(key:int):
	if not flight_input.enabled:return
	if key==KEY_F1:
		pilot.computer.toggle()
		flight_display.sample()
	elif key==KEY_T:
		if airfield and airfield.guidance:return
		pilot.throttle_trim=-1. if pilot.throttle_trim>=0. else 0.
		if airfield:airfield.tip("自动油门开启" if pilot.throttle_trim<0. else "自动油门关闭")
	elif skills_available():
		if pilot.systems.thermal_lock and key==KEY_E and airframe!=2:
			airfield.tip("加力冷却中")
			return
		if pilot.skills.trigger(airframe,0 if key==KEY_Q else 1) and airframe==2 and radio:
			radio.effect("economy" if key==KEY_Q else "vector",.97+.08*pilot.skills.bus)

func close_player(exit_status=0):
	if leaving:return
	disarm_controls()
	ScoreAudio.stop_all()
	leaving=true
	controller.release_pad()
	if crash:crash.stop_audio()
	if is_instance_valid(radio):radio.reset()
	if soundstage:soundstage.release_audio()
	if is_instance_valid(prop_sound):prop_sound.stop_all()
	# Allow the audio thread to retire the final stream playback before engine shutdown.
	var deadline=Time.get_ticks_msec()+250
	while Time.get_ticks_msec()<deadline:
		OS.delay_msec(6)
		await get_tree().process_frame
	get_tree().quit(exit_status)
func _unhandled_input(e):
	if not classic or shooting or leaving or verify:return
	if crash and not (e is InputEventJoypadButton and e.button_index in [JOY_BUTTON_Y,JOY_BUTTON_START,JOY_BUTTON_B]):return
	if classic_paused or Profile.interrupted:return
	var was_demo=demo
	if e is InputEventJoypadButton and e.pressed:
		match e.button_index:
			JOY_BUTTON_B:
				if not demo and not pilot.failed and not pilot.victory:pause_classic(true)
				else:exit_classic()
			JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_DOWN,JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_DPAD_UP:
				if flight_input.enabled:pad_controls.airfield_key(e.button_index)
			JOY_BUTTON_START:
				if demo or pilot.failed or pilot.victory:reset(false)
				else:pause_classic(true)
			JOY_BUTTON_X:viewmode=(viewmode+1)%4
			JOY_BUTTON_LEFT_SHOULDER:use_system(KEY_F1)
			JOY_BUTTON_A:
				if not demo and airfield.phase==airfield.Phase.HOLD:airfield.command(KEY_ENTER)
				elif not demo and airfield.phase==airfield.Phase.PARKED:airfield.command(KEY_U)
				demo=false
	elif e is InputEventJoypadMotion and e.axis in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y,JOY_AXIS_TRIGGER_RIGHT] and Profile.pad_hint and absf(e.axis_value)>.27:
		demo=false
	if was_demo and not demo:reset(false)
func _unhandled_key_input(e):
	if not classic or shooting or leaving or not e.pressed or e.echo:return
	if classic_paused:
		if e.keycode==KEY_ESCAPE:
			if not classic_menu.back():pause_classic(false)
		elif e.keycode==KEY_ENTER:pause_classic(false)
		elif e.keycode==KEY_R:reset(false)
		return
	if not crash and airfield and airfield.command(e.keycode):return
	if crash and e.keycode not in [KEY_ESCAPE,KEY_R,KEY_P,KEY_B,KEY_M,KEY_V]:return
	match e.keycode:
		KEY_ESCAPE:
			if not (demo or pilot.failed or pilot.victory):pause_classic(true)
			else:exit_classic()
		KEY_V:controller.toggle()
		KEY_R:reset(false)
		KEY_P:reset(true)
		KEY_C:viewmode=(viewmode+1)%4
		KEY_H:hud.visible=not hud.visible
		KEY_M:
			Profile.muted=not Profile.muted
			Profile.apply_audio()
			Profile.persist()
		KEY_F11:
			Profile.fullscreen=get_window().mode!=Window.MODE_FULLSCREEN
			get_window().mode=Window.MODE_FULLSCREEN if Profile.fullscreen else Window.MODE_WINDOWED
			Profile.persist()
		KEY_B:
			release_scene()
			get_tree().change_scene_to_file.call_deferred("res://Bench.tscn")
		KEY_F1,KEY_Q,KEY_E,KEY_T:use_system(e.keycode)
		KEY_Z,KEY_X,KEY_SHIFT,KEY_SPACE,KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN:
			if demo:reset(false)
func release_scene():
	disarm_controls()
	leaving=true
	controller.release_pad()
	if crash:crash.stop_audio()
	if is_instance_valid(radio):radio.reset()
	prop_sound.stop_all()
	soundstage.release_audio()

func reset(auto:bool):
	if classic_paused:pause_classic(false)
	jets.reset()
	if wash:wash.hide()
	if crash:
		crash.restore()
		crash=null
	contact=Contact.new()
	contact.bind(self)
	Profile.result=0
	demo=auto
	elapsed=0.
	accumulator=0.
	paths=[[],[]]
	_classic_pilot()
	airfield.begin(not auto and not Profile.quick_start)
	arm_controls()
	rewarded=false
	payment=0
	controller.reset()
	if soundstage:soundstage.reset()
func input_vector():
	pilot.reference_mode=demo
	if demo:return pilot.demo_input()
	if (not airfield or (airfield.phase==airfield.Phase.FLIGHT and not airfield.guidance and airfield.gear<.1)) and pilot.systems.trick<0:
		pilot.computer.watch(pilot,valley)
	var axes=flight_input.sample(controller.axes())
	var adjustment=float(Input.is_key_pressed(KEY_X))-float(Input.is_key_pressed(KEY_Z))
	if adjustment!=0 and flight_input.enabled:
		if pilot.throttle_trim<0.:pilot.throttle_trim=pilot.engine.demand
		pilot.throttle_trim=clampf(pilot.throttle_trim+adjustment*.56/120.,0.,1.)
	return axes
func _process(dt):
	if shooting or leaving:return
	if pad_controls.advance(dt) or classic_paused or Profile.interrupted:return
	if airfield:airfield.advance(dt)
	if pilot.failed or pilot.victory:
		if pilot.failed and crash:
			crash.advance(dt)
		soundstage.drive(pilot,dt,viewmode)
		prop_sound.drive(pilot.engine,dt,0.,0.)
		elapsed+=dt
		if verify and elapsed>.28:
			var good=outlets.size()==2 and outlets[0].petals.size()==18 and outlets[1].petals.size()==18 and pilot.victory and pilot.passed==5 and soundstage.next_gate==5 and soundstage.layers.turbine.playing
			print("FLIGHT_VERIFY ",JSON.stringify({"ok":good,"gates":pilot.passed,"seconds":pilot.clock,"sweep_margin":pilot.narrow_clearance,"outlets":outlets.size(),"spent_kg":pilot.engine.used*2.,"thrust_pair":pilot.engine.thrust*2.}))
			close_player(0 if good else 2)
			return
		if demo and elapsed>(6.8 if pilot.failed else 2.15):reset(true)
		return
	accumulator+=minf(dt,.12)
	while accumulator>=1./120.:
		var demand:Vector4=input_vector()
		accumulator-=1./120.
		if airfield.before_step(1./120.,demand):
			if pilot.failed:break
			continue
		pilot.advance(1./120.,demand)
		if not pilot.failed and not pilot.victory and contact.touches_terrain(pilot,valley):
			pilot.failed=true
		if pilot.navigating and not pilot.failed and not pilot.victory and contact.near_portal(pilot):
			_pose_shell(false)
			if contact.touches_portal(pilot):pilot.failed=true
		if pilot.failed or pilot.victory:break
	if pilot.victory and not pilot.failed and not demo and not rewarded:
		rewarded=true
		payment=Profile.completed(pilot.clock,pilot.d)
	update_pose()
	if demo and not pilot.failed and not pilot.victory and contact.touches_portal(pilot):pilot.failed=true
	if pilot.failed or pilot.victory:disarm_controls()
	if pilot.failed and not crash and airfield.failure.is_empty():
		crash=Crash.new()
		add_child(crash)
		crash.begin(self,contact)
	soundstage.drive(pilot,dt,viewmode)
	prop_sound.drive(pilot.engine,dt,-1. if viewmode==2 else .62,.52)
	if not demo and not crash:controller.drive(pilot,dt)
	if verify and not captured and pilot.clock>=15.8:
		captured=true
		verification_frame()
func verification_frame():
	await RenderingServer.frame_post_draw
	var image=get_viewport().get_texture().get_image()
	var out=OS.get_executable_path().get_base_dir().path_join("verify_flight.png") if OS.has_feature("template") else ProjectSettings.globalize_path("res://../checks/verify_flight.png")
	print("FLIGHT_VIEW ",image.get_size()," result ",image.save_png(out))
var controls=[]
func _pose_shell(draw_trail:bool)->Basis:
	var t:float=airfield.time if airfield and not demo else pilot.clock
	var p=pilot.actual
	var axes:=flight_axes()
	ship.position=p
	ship.basis=axes*Basis(Vector3.BACK,-pilot.bank)*Basis(Vector3.RIGHT,pilot.alpha)
	if not demo and pilot.systems.trick>=0:ship.basis=pilot.systems.body
	for k in [0,1]:
		var s=k*2-1
		var wing_angle=pilot.fold*.073+clampf((pilot.gforce-1.)*.006,-.013,.036)
		var camber=relay_foil*(.057+.031*pilot.engine.burner)
		var tip_pos=Vector3(s*5.06,-.133,4.131)
		if airframe==0:
			wings[k].basis=Basis(Vector3.UP,-s*.579*pilot.fold)*Basis(Vector3.BACK,s*(wing_angle+camber))
			var flap_axis=Vector3(1,-s*.036,s*.308).normalized()
			controls[k][0].basis=Basis(flap_axis,-s*pilot.aileron+.014*(pilot.gforce-1.))
			controls[k][1].basis=Basis(Vector3.RIGHT,pilot.elevator-s*pilot.aileron*.31)
			controls[k][2].basis=Basis(Vector3.RIGHT,-pilot.elevator*.51+s*pilot.aileron*.084)
			controls[k][3].basis=Basis(Vector3(.654*s,1.,.449).normalized(),pilot.rudder)
		else:
			wings[k].basis=Basis(Vector3.BACK,s*(camber+clampf((pilot.gforce-1.)*.003,-.009,.02)))
			tip_pos=Vector3(s*4.44,.22,4.83) if airframe==1 else Vector3(s*8.4,.21,2.65)
		if draw_trail and (not airfield or not airfield.on_ground()):
			var tip=wings[k].global_transform*tip_pos
			var condensate:=.47 if pilot.skills.active==5 else 0.
			ribbon(k,tip,t,clampf((pilot.gforce-1.55)*.126+absf(pilot.roll_rate)*.072+condensate,0,.428+condensate*.54))
		elif draw_trail and not paths[k].is_empty():
			paths[k].clear()
			trails[k].mesh.clear_surfaces()
	if draw_trail and _prime_vortex and airfield and airfield.on_ground() and DisplayServer.get_name()!="headless":
		_prime_vortex=false
		# ImmediateMesh surfaces don't exist until the first lift-off. Submit
		# one zero-area strip with the same vertex channels on the launch pad.
		var mesh:ImmediateMesh=trails[0].mesh
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		mesh.surface_set_normal(Vector3.FORWARD)
		mesh.surface_set_color(Color.TRANSPARENT)
		mesh.surface_set_uv(Vector2.ZERO)
		for vertex in 4:mesh.surface_add_vertex(p)
		mesh.surface_end()
		RenderingServer.frame_post_draw.connect(mesh.clear_surfaces,CONNECT_ONE_SHOT)
	return axes

func update_pose():
	if course_aid:
		course_aid.visible=airfield!=null and airfield.enroute and not pilot.failed
		if course_aid.visible:course_aid.follow(pilot.d,Profile.course_aids)
	var t:float=airfield.time if airfield and not demo else pilot.clock
	var axes=_pose_shell(true)
	if not shooting:
		var heat:float=pilot.systems.heat if not demo and not classic else 0.
		onboard.update(t,pilot.engine.burner,pilot.elevator-pilot.aileron,pilot.skills.active,false,pilot.speed,heat)
	if airfield:
		airfield.pose()
		prop_sound.carriage(airfield.gear)
	update_camera(axes)
	if airfield and not demo:airfield.camera()
	if airport_display:airport_display.queue_redraw()
	if not shooting:
		apply_glance()
		flight_display.sample()
	var e=pilot.engine
	for unit in outlets:unit.pose(e)
	var fan:=Vector4(e.plume(pilot.skills.extra_speed()),e.n1,e.n2,e.actuator)
	var thermal:=Vector4(e.burner,0.,0.,e.temp)
	var airborne:=true
	if not demo:
		thermal.y=pilot.systems.heat
		thermal.z=pilot.systems.engine_stress()
		if airfield:
			var clearance:float=pilot.actual.y-airfield.deck_height(pilot.actual)
			airborne=not airfield.on_ground() and clearance>5.
			wash.advance(clearance)
	var command:=Vector4(pilot.skills.active+1,pilot.roll_rate,pilot.gforce,pilot.rudder)
	jets.fly(t,cam,fan,thermal,e.low_phase,pilot.speed,airborne,command)
	if not shooting:
		prop_sound.flight_mix(maxf(thermal.y,jets.burn.overload),jets.burn.damage,jets.burn.kick,pilot.speed)
	hud.queue_redraw()

func apply_glance():
	flight_input.glance(cam,viewmode,pilot.actual,valley,get_process_delta_time(),false,0.,controller.look())

func update_camera(axes:Basis):
	var t:float=pilot.clock
	var p=pilot.actual
	var f=pilot.heading
	var d:float=pilot.d
	var distance=36.4+3.26*sin(.716*t)
	var up=7.32-pilot.gforce*.412
	var bearing=-pilot.bank*.261+pilot.roll_rate*.052
	var eye=p+axes*Vector3(pilot.roll_rate*1.201-1.61*sin(pilot.bank),up,distance)
	var target=p+Vector3.UP*3.62+f*2.76
	var lens=56.79+2.44*pilot.gforce/6.
	var side=viewmode==1 if not shooting else cam_style=="side"
	var nose=viewmode==2 if not shooting else cam_style=="nose"
	var wingcam=viewmode==3 if not shooting else cam_style=="wing"
	var passby=false
	var film=shooting and cam_style in ["cut","outro"]
	var clean=shooting and cam_style=="clean"
	if film:
		if t<2.29999:
			var u=smoothstep(0.,2.3,t)
			eye=p+axes*Vector3(2.24*(1.-u),2.61+4.34*u,16.43+20.25*u)
			target=p+Vector3(.31,1.316+2.32*u,0)
			lens=55.1+1.88*u;bearing=-.081*(1.-u)-pilot.bank*.22
		elif t>=6.133333 and t<7.633333:wingcam=true
		elif t>=10.76666 and t<11.93333:passby=true
		elif t>=17.33333 and t<19.16666:nose=true
		elif t>=20.83333 and t<22.66666:side=true
		elif t>=22.66666:
			var u=smoothstep(22.67,25.62,t)
			var a=smoothstep(25.62,30.,t)
			eye=p+axes*Vector3(6.1*u-43.*a,8.7-68.*a,35.3+38.7*u+267.*pow(a,.78))
			target=p+Vector3.UP*(3.1-56.*a)
			lens=53.+7.*u-13.*a
			bearing=lerpf(-pilot.bank*.14,-.116,a)
	if side:
		var u=sin(t*2.16)
		eye=p+axes*Vector3(15.47,3.74,12.893+7.14*u)
		target=p+Vector3.UP*1.041
		lens=68.;bearing=-.27-pilot.bank*.134
	if nose:
		var u=(t-17.32)/1.83
		eye=p+axes*Vector3(-6.61*sin(t*3.),4.613,-22.63-4.56*sin(u*PI))
		target=p+Vector3.UP*1.73;lens=60.41;bearing=pilot.bank*.187
	if wingcam:
		var local=ship.basis
		eye=p+local*Vector3(-7.22,1.996,5.19)
		target=p+local*Vector3(-2.64,.17,1.16)
		lens=72.8;bearing=-pilot.bank*.717-.062
	if passby:
		var gate=Course.GATES[2]-306.
		eye=Course.center(gate)+Basis.looking_at(Course.direction(gate),Vector3.UP)*Vector3(-18.37,-8.41,0)
		target=p+Vector3.UP*.81+f*1.35
		lens=clampf(1661./(eye.distance_to(p)+5.),14.9,57.84)
		bearing=-.087
	var hits=0.
	if pilot.navigating:
		if not pilot.events.is_empty():hits=exp(-(t-pilot.events[-1].time)*8.)
	else:
		for gate in Course.GATES:hits+=exp(-absf(d-gate-18.)*.048)
	var shake=.012+.052*hits+.010*absf(pilot.gforce-1.)+.009*absf(pilot.roll_rate)
	if not shooting and not Profile.shake:shake=0.
	if wingcam:shake*=.241
	eye+=Vector3(sin(51*t),cos(63*t),sin(47*t))*shake
	cam.position=eye;cam.look_at(target,Vector3.UP);cam.rotate_object_local(Vector3.BACK,bearing if classic or Profile.sway else 0.)
	cam.fov=lens
	if shooting:hud.visible=not clean and not (side or nose or wingcam or passby or t<2.29 or t>21.2)

func ribbon(k:int,tip:Vector3,stamp:float,force:float):
	var mesh:ImmediateMesh=trails[k].mesh
	var points:Array=paths[k]
	if points.is_empty() and force<.005:return
	if not points.is_empty() and stamp==points[0][1]:return
	mesh.clear_surfaces()
	if not points.is_empty() and stamp<points[0][1]:points.clear()
	while not points.is_empty() and stamp-points[-1][1]>.29:points.pop_back()
	if force<.005 and (points.is_empty() or points[0][2]<.005):
		if points.is_empty() or stamp-points[0][1]>.29:
			points.clear()
			return
	else:
		points.push_front([tip,stamp,force,pilot.heading])
	if points.size()<2:return
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for item in points:
		var u:float=(stamp-item[1])/.29
		mesh.surface_set_normal(item[3])
		mesh.surface_set_color(Color(1.,1.,1.,item[2]*pow(1.-u,1.65)))
		for off in [-1,1]:
			mesh.surface_set_uv(Vector2(off,u))
			mesh.surface_add_vertex(item[0])
	mesh.surface_end()

func record(args):
	var start=int(args[3]);var stop=int(args[4]);var step=int(args[5])
	var file=FileAccess.open(export_folder+"/telemetry.jsonl",FileAccess.WRITE)
	var frame=0
	var subframes=3 if args.has("shutter") else 1
	for k in range(4):await RenderingServer.frame_post_draw
	print("CAPTURE ",get_viewport().size," ",RenderingServer.get_video_adapter_name())
	while frame<stop:
		if frame>=start and (frame-start)%step==0:
			update_pose()
			await RenderingServer.frame_post_draw
			var img=get_viewport().get_texture().get_image()
			var name=export_folder+("/%04d.jpg"%frame)
			var err=img.save_jpg(name,.984)
			assert(err==OK)
			if frame%30==0:print("SHOT ",frame,"  distance ",pilot.d,"  gates ",pilot.passed)
			file.store_line(JSON.stringify({"frame":frame,"time":pilot.clock,"d":pilot.d,"position":[ship.position.x,ship.position.y,ship.position.z],"bank":pilot.bank,"fold":pilot.fold,"speed":pilot.speed,"g":pilot.gforce,"alpha":pilot.alpha,"yaw":pilot.yaw,"gamma":pilot.gamma,"roll_rate":pilot.roll_rate,"aileron":pilot.aileron,"elevator":pilot.elevator,"thrust":pilot.request.w,"passed":pilot.passed,"input":[pilot.request.x,pilot.request.y,pilot.request.z,pilot.request.w],"camera":[cam.position.x,cam.position.y,cam.position.z]}))
		for j in range(4):
			if pilot.victory:pilot.integrate(1./120.,pilot.profile())
			else:pilot.advance(1./120.,pilot.demo_input())
			if j+1<subframes and frame>=start and (frame-start)%step==0:
				update_pose()
				await RenderingServer.frame_post_draw
				var sub=get_viewport().get_texture().get_image()
				var dst=export_folder+("/%04d_%d.jpg"%[frame,j+1])
				sub.save_jpg(dst,.97)
		frame+=1
	file.close()
	print("END ",JSON.stringify(pilot.events))
	get_tree().quit()
