extends Node3D
const Rig=preload("res://propulsion/rig.gd")
const Shaft=preload("res://propulsion/engine_state.gd")
const Audio=preload("res://propulsion/engine_audio.gd")
var unit=Rig.new()
var state=Shaft.new()
var mixer=Audio.new()
var panel=preload("res://propulsion/panel.gd").new()
var cam=Camera3D.new()
var start=false
var power=0.
var hot=false
var exploded=false
var amount=0.
var yaw=-.67
var elev=.31
var dist=13.25
var target=3.56
var acc=0.
var manual=true
var tick=0
var filming=false
var smoke=false
var tour=false
var testmode=false
var heat:MeshInstance3D
var trail:MeshInstance3D
var recorder
var active_camera=1
var from_angle=0.
var drag=false
var elapsed=0.
var busy=false
var note=""
var note_time=0.
var config=ConfigFile.new()
const BUILD=preload("res://propulsion/assembly.json")
var steps=BUILD.data
var step_id=-1
var solo=false
var parts={}
const Jets=preload("res://propulsion/flight_jets.gd")
var stand:Jets
var model_id:="AX-72A"
var hidden_ax72: Array=[]

func _attach_ax80():
	var level:int=Profile.levels[2][0]
	model_id="AX-80S  •  L%d"%level
	var inspection_light:=OmniLight3D.new()
	inspection_light.omni_range=4.6
	inspection_light.light_color=Color("dae8ff")
	inspection_light.light_energy=.64
	inspection_light.position.z=9.33
	add_child(inspection_light)
	var carrier:Node3D=unit.modules[6][0]
	hidden_ax72=carrier.find_children("*","MeshInstance3D",true,false)
	steps=steps.duplicate(true)
	stand=Jets.new()
	carrier.add_child(stand)
	stand.position.z=-float(Shaft.SPEC.data.inlet_z_m)
	stand.setup(2,level,Profile.low_fx(),false,true)
	var leaves:int=stand.channels[0].nozzle._kit.form.count
	steps[17].zh="%d 组矢量调节片"%leaves
	steps[17].en="%d vectoring petals"%leaves
	steps[17].objects.resize(leaves)
	_refresh_module()

func _refresh_module():
	# The replacement rides the real M07 rail when the stages separate.
	# During guided assembly the fixed structure and moving leaves are
	# inspected independently. No AX-72 hardware may reappear underneath.
	for part in hidden_ax72:part.hide()
	stand.visible=step_id<0 or (step_id>=16 and (not solo or step_id<=17))
	var nozzle=stand.channels[0].nozzle
	nozzle.set_instance_shader_parameter(&"assembly_step",1. if step_id==16 else (2. if step_id==17 and solo else 0.))

func inspect(idx:int,isolate:bool=false):
	step_id=idx
	solo=isolate
	note_time=0.
	unit.set_core(false)
	for part in parts.values():part.visible=idx==-1
	if stand:_refresh_module()
	if idx==-1:
		view(1)
		return
	var bounds=AABB()
	var first=true
	for i in range(idx if solo else 0,idx+1):
		if stand and steps[i].module=="M07":
			var nozzle=stand.channels[0].nozzle
			var hull:AABB=nozzle.global_transform*nozzle.custom_aabb
			bounds=hull if first else bounds.merge(hull)
			first=false
			continue
		for tag in steps[i].objects:
			var node=parts[tag]
			node.visible=true
			var box=node.global_transform*node.get_aabb()
			bounds=box if first else bounds.merge(box)
			first=false
	var aft=steps[idx].module=="M07"
	yaw=(.91 if aft else -.91) if solo or idx<5 else -.53
	elev=.23
	target=bounds.get_center().z
	dist=maxf(7.3,maxf(bounds.size.y*3.78,bounds.size.z*1.85)+.4)
	if not testmode:mixer.strike(1,.145,.98 if isolate else 1.16)
func _ready():
	var args=OS.get_cmdline_user_args()
	filming=args.has("--film")
	smoke=args.has("--still")
	tour=args.has("--guide")
	testmode=args.has("--test-stand")
	if filming or smoke or tour:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	manual=not filming and not tour
	Profile.activity_changed.connect(_bench_activity)
	if not filming and not smoke and not tour and not Profile.isolated:Engine.max_fps=RenderQuality.frame_limit()
	get_tree().auto_accept_quit=false
	get_window().min_size=Vector2i(800,450)
	var env=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("16212b")
	env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
	env.sky=Sky.new()
	var mat=PanoramaSkyMaterial.new()
	mat.panorama=preload("res://propulsion/studio.hdr")
	mat.energy_multiplier=.205
	env.sky.sky_material=mat
	env.ambient_light_energy=.72
	env.tonemap_mode=Environment.TONE_MAPPER_ACES
	env.tonemap_exposure=.8
	var world=WorldEnvironment.new()
	world.environment=env
	add_child(world)
	for spec in [[Vector3(-1.,2.,-1.),Color("edf4ff"),1.56],[Vector3(1.,1.,.7),Color("fbe7cd"),2.3],[Vector3(-.65,-.3,1.),Color("ced8ea"),.54]]:
		var sun=DirectionalLight3D.new()
		add_child(sun)
		sun.position=spec[0]
		sun.look_at(Vector3.ZERO)
		sun.light_color=spec[1]
		sun.light_energy=spec[2]*.71
		sun.light_specular=.48
		if spec[2]>1.:
			sun.shadow_enabled=true
			sun.directional_shadow_max_distance=31.
			sun.shadow_bias=.046
			sun.shadow_normal_bias=.7
	add_child(unit)
	unit.load_unit()
	for part in unit.visual.find_children("*","MeshInstance3D",true,false):
		parts[String(part.name)]=part
	add_child(mixer)
	add_child(cam)
	cam.current=true
	cam.fov=25.4
	cam.near=.05
	cam.far=70
	var wall=MeshInstance3D.new()
	wall.mesh=QuadMesh.new()
	wall.mesh.size=Vector2(158.,48.)
	wall.position.z=-58.
	wall.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wall.material_override=ShaderMaterial.new()
	wall.material_override.shader=preload("res://propulsion/cyclorama.gdshader")
	cam.add_child(wall)
	if Profile.active==2 and not testmode:_attach_ax80()
	else:add_burner()
	var layer=CanvasLayer.new()
	add_child(layer)
	panel.bench=self
	layer.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	if filming:
		recorder=FileAccess.open("res://../work/bench_trace.csv",FileAccess.WRITE)
		recorder.store_line("frame,lever,n1,n2,ab,area,thrust_kN,fuel_kg_s,exposure")
	if testmode:call_deferred("verify")
	if args.has("--verify-flight"):call_deferred("key",KEY_F)
	update_model(0.)
func add_burner():
	heat=MeshInstance3D.new()
	heat.mesh=SphereMesh.new()
	heat.scale=Vector3(1.14,1.14,.22)
	heat.position.z=6.28
	var core=ShaderMaterial.new()
	core.shader=preload("res://combustion.gdshader")
	heat.material_override=core
	add_child(heat)
	trail=MeshInstance3D.new()
	var m=BoxMesh.new()
	m.size=Vector3(1.76,1.76,9.)
	trail.mesh=m
	trail.custom_aabb=AABB(Vector3(-.88,-.88,0.),m.size)
	trail.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail.position.z=state.data.length_m-.032
	var jet=ShaderMaterial.new()
	jet.shader=preload("res://exhaust.gdshader")
	jet.set_shader_parameter("budget",Profile.low_fx())
	jet.set_shader_parameter("turbulence",preload("res://impact/turbulence.tres"))
	trail.material_override=jet
	add_child(trail)
func view(i):
	active_camera=i
	var a=[[0,0,0,0],[-.67,.31,13.25,3.56],[-1.31,.15,7.61,.28],[1.08,.24,8.95,6.72],[.02,.07,14.9,3.72]][i]
	yaw=a[0];elev=a[1];dist=a[2];target=a[3]
func message(msg):
	note=msg;note_time=2.
func key(k):
	if k==KEY_G:
		if start or amount>.001 or exploded or maxf(state.n1,state.n2)>.003:
			message("先停机并合拢各级组件，按 R 可直接复位。")
		else:inspect(-1 if step_id>=0 else 0)
		return
	if step_id>=0:
		match k:
			KEY_LEFT:inspect(maxi(step_id-1,0),solo)
			KEY_RIGHT:inspect(mini(step_id+1,steps.size()-1),solo)
			KEY_TAB:inspect(step_id,not solo)
			KEY_R:inspect(-1)
			KEY_ESCAPE,KEY_M,KEY_F:pass
			_:message("按 G 返回试车状态。");return
		if k in [KEY_LEFT,KEY_RIGHT,KEY_TAB]:return
	match k:
		KEY_I:
			if amount>.001 or exploded:message("先按 E 合拢各级组件。");return
			if state.fuel_kg<=0.:message("燃油已耗尽，按 R 补充。");return
			start=not start
			if not start:power=0.
		KEY_E:
			if state.n1>.003 or state.n2>.003 or start:
				message("请先按 I 停机，等待两组转子停止。")
				return
			exploded=not exploded
			view(4)
		KEY_X:unit.set_core(not unit.show_core)
		KEY_1,KEY_2,KEY_3,KEY_4:view(k-KEY_0)
		KEY_M:
			Profile.muted=not Profile.muted
			Profile.apply_audio()
			Profile.persist()
		KEY_R:
			state=Shaft.new();power=0.;start=false;hot=false;exploded=false;amount=0.
			unit.set_core(false);view(1);note_time=0.
		KEY_F:
			if not busy:
				busy=true
				mixer.stop_all()
				Profile.manual=not OS.get_cmdline_user_args().has("--verify-flight")
				get_tree().change_scene_to_file.call_deferred("res://Flight.tscn")
		KEY_ESCAPE:
			busy=true
			mixer.stop_all()
			get_tree().change_scene_to_file.call_deferred("res://menu/Menu.tscn")
func shutdown(status:=0):
	if busy:return
	busy=true
	ScoreAudio.stop_all()
	mixer.stop_all()
	var until=Time.get_ticks_msec()+285
	while Time.get_ticks_msec()<until:
		OS.delay_msec(8)
		await get_tree().process_frame
	get_tree().quit(status)
func _notification(what):
	if what==NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready():key(KEY_ESCAPE)
	if what==NOTIFICATION_WM_CLOSE_REQUEST and is_inside_tree():shutdown()

func _bench_activity(active:bool):
	if not is_node_ready():return
	if not active:
		drag=false
		panel.burning=false
	if not Profile.isolated:Engine.max_fps=RenderQuality.frame_limit() if active else 10

func _input(e):
	if not manual or testmode or busy:return
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode==KEY_F11:
			Profile.fullscreen=get_window().mode!=Window.MODE_FULLSCREEN
			get_window().mode=Window.MODE_FULLSCREEN if Profile.fullscreen else Window.MODE_WINDOWED
			Profile.persist()
			get_viewport().set_input_as_handled()
		elif e.keycode in [KEY_ESCAPE,KEY_M,KEY_I,KEY_E,KEY_X,KEY_G,KEY_F,KEY_R,KEY_1,KEY_2,KEY_3,KEY_4] or (step_id>=0 and e.keycode in [KEY_LEFT,KEY_RIGHT,KEY_TAB]):
			get_viewport().set_input_as_handled()
			key(e.keycode)
			panel.refresh()
	if e is InputEventJoypadButton and e.pressed:
		if e.button_index==JOY_BUTTON_B:
			get_viewport().set_input_as_handled()
			key(KEY_ESCAPE)
		elif not get_viewport().gui_get_focus_owner():
			panel.buttons[KEY_I if step_id<0 else KEY_RIGHT].grab_focus()
			get_viewport().set_input_as_handled()
	if e is InputEventMouseButton and not e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
		drag=false
		panel.burning=false
	if e is InputEventMouseMotion and drag:
		active_camera=0
		yaw+=e.relative.x*.007
		elev=clampf(elev+e.relative.y*.006,-1.49,1.49)

func _unhandled_input(e):
	if not manual or testmode or busy:return
	if e is InputEventMouseButton and e.pressed:
		if e.button_index==MOUSE_BUTTON_LEFT:drag=true
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			dist=clampf(dist*(.9 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1.11),3.95,25.)

func advance(dt):
	acc+=dt
	while acc>=1./120.-.00000001:
		amount=move_toward(amount,1. if exploded else 0.,1./144.)
		state.step(1./120.,power,hot,start)
		acc-=1./120.
func update_model(dt):
	unit.pose(state,amount)
	mixer.carriage(amount)
	var jet:float=state.plume()
	if stand:
		if stand.visible:
			var fan:=Vector4(jet if amount<.001 else 0.,state.n1,state.n2,state.actuator)
			var levels:=Vector4(state.burner,0.,0.,state.temp)
			stand.fly(elapsed,cam,fan,levels,state.low_phase,0.,false,Vector4(0.,0.,1.,0.))
	else:_ax72_plume(jet)
	var center=Vector3(0.,0.,target)
	var factor=maxf(1.,1.76/get_viewport().get_visible_rect().size.aspect())
	cam.position=center+Vector3(-cos(yaw)*cos(elev),sin(elev),sin(yaw)*cos(elev))*(dist+amount*2.2)*factor
	cam.look_at(center)
	cam.v_offset=-.035*dist
	mixer.drive(state,dt,sin(yaw))
	panel.refresh()

func _ax72_plume(jet:float):
	heat.visible=jet>.055 and amount<.001
	heat.material_override.set_shader_parameter("throttle",jet)
	heat.material_override.set_shader_parameter("stamp",elapsed)
	trail.visible=heat.visible
	trail.material_override.set_shader_parameter("power",jet)
	trail.material_override.set_shader_parameter("stamp",elapsed)

func sequence(t):
	# Mechanical inspection, cold start, dry and reheat, shutdown.
	exploded=t>=.60 and t<2.63
	start=t>=4.1 and t<13.6
	power=0. if not start else smoothstep(5.4,8.45,t)*(1.-.85*smoothstep(11.6,13.2,t))
	hot=t>9.05 and t<11.65
	unit.set_core(t>=1.86 and t<3.8)
	if t<4.1:
		view(4);yaw=lerpf(-.43,.29,t/4.1);elev=.22
	elif t<7.6:
		view(2);yaw=-1.31-.44*(t-4.1)/3.5;dist=7.9-.155*(t-4.1)
	elif t<12.35:
		view(3);yaw=.73+.13*(t-7.6);dist=9.15;target=7.18
	else:
		view(1);yaw=.68-.16*(t-12.35);dist=14.8
func _process(dt):
	if busy or testmode:return
	if tour:
		var ix=int(tick/24)
		if tick%24==0:
			var focus=ix in [2,18]
			var current=ix-int(ix>=3)-int(ix>=19)
			inspect(current,focus)
		yaw+=.005
		update_model(1./30.)
		tick+=1
		OS.delay_msec(20)
		if tick==22*24:shutdown()
		return
	if smoke:
		var ids=["stand","split","cutaway","lip","hot","flange","rotors","guide"]
		var ix=int(tick/9)
		if ix==1:view(4);amount=1.
		if ix==2:amount=0.;unit.set_core(true)
		if ix==3:view(2);unit.set_core(false)
		if ix==4:view(3);power=1.;state.prime(1.);state.step(1.,1.,true,true)
		if ix==5 and tick%9==0:key(KEY_R);inspect(2,true)
		if ix==6 and tick%9==0:inspect(10)
		if ix==7 and tick%9==0:inspect(17,true)
		update_model(0.)
		if tick%9==7:
			var snap=get_viewport().get_texture().get_image()
			snap.save_png("res://../checks/"+ids[ix]+".png")
		tick+=1
		if tick>=ids.size()*9:shutdown()
		return
	dt=minf(.06,dt)
	if filming:
		dt=1./30.
		sequence(tick/30.)
		OS.delay_msec(24)
	else:
		var axis=float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP))-float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN))
		if start:power=clampf(power+axis*dt*.59,0.,1.)
		hot=panel.burning or Input.is_key_pressed(KEY_SHIFT)
		if start and hot:power=1.
	elapsed+=dt;note_time=maxf(0.,note_time-dt)
	advance(dt)
	update_model(dt)
	if filming:
		recorder.store_line("%d,%.5f,%.5f,%.5f,%.5f,%.5f,%.5f,%.5f,%.5f"%[tick,power,state.n1,state.n2,state.burner,state.actuator,state.thrust,state.flow,amount])
		tick+=1
		if tick==465:
			recorder.close();shutdown()
func verify():
	var ok=unit.petals.size()==18 and unit.modules.size()==7 and unit.moving.size()==4 and unit.service.size()==25
	key(KEY_G);key(KEY_I)
	ok=ok and step_id==0 and not start and parts.RotorLP.visible and not parts.RotorHP.visible
	key(KEY_RIGHT);key(KEY_RIGHT);key(KEY_TAB)
	ok=ok and parts.M02_STEP_Flange.visible and not parts.RotorLP.visible
	key(KEY_TAB)
	for i in range(17):key(KEY_RIGHT)
	for part in parts.values():ok=ok and part.visible
	key(KEY_G)
	ok=ok and step_id==-1
	key(KEY_E);advance(1.3);key(KEY_I);ok=ok and not start and amount==1.
	key(KEY_E);advance(1.3);key(KEY_I);advance(1.6);update_model(.04)
	ok=ok and state.label=="IDLE" and mixer.players[0].playing
	key(KEY_E);ok=ok and not exploded
	power=1.;advance(2.);update_model(.03)
	var dry=state.thrust
	var before=unit.petals[0][0].basis
	hot=true;advance(1.2);update_model(.03)
	var wet=state.thrust
	ok=ok and is_equal_approx(dry,72.) and is_equal_approx(wet,106.) and state.flow>5. and not before.is_equal_approx(unit.petals[0][0].basis)
	key(KEY_X);ok=ok and not unit.shells[0].visible
	key(KEY_I);advance(5.);update_model(.05)
	ok=ok and state.n1==0. and state.thrust==0.
	state.fuel_kg=.1;state.prime(1.);state.step(2.,1.,true,true);state.step(.1,1.,true,true)
	ok=ok and state.thrust==0. and state.fuel_kg==0.
	print("BENCH_QA ",JSON.stringify({"ok":ok,"petals":unit.petals.size(),"rotors":unit.moving.size(),"service":unit.service.size(),"dry":dry,"wet":wet,"sound":mixer.players.size(),"effects":mixer.effects.size(),"guide":steps.size()}))
	shutdown(0 if ok else 2)

