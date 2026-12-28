extends SceneTree
## Desktop simulation and optional wall-clock benchmark. Run via mobile.py.
## External script so the instrumentation and shortcuts never ship in the game.
var profile
var cap:=0
var seconds:=30.
var tier:=0
var frames:=PackedInt64Array()
var samples:=[]
var pipelines:=[]
var last_compile:=[]
var phases:={}
var contacts:={}
var rotated:=false
var burst:=false
var thrust:=false
var rejected:=false
var start:int
var first_airborne:=-1.
var input_usec:=0
var quality

func option(key:String,default_value:String)->String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--"+key+"="):return arg.get_slice("=",1)
	return default_value

func _initialize():
	cap=int(option("bench","0"))
	if cap:
		root.unfocusable=true
		# Windows may constrain the initial client rectangle to the desktop.
		# Permit full-size offscreen simulation without changing the monitor.
		var target:=option("pixels","").split("x")
		if target.size()==2:
			root.max_size=Vector2i(8192,8192)
			root.borderless=true
			root.size=Vector2i(int(target[0]),int(target[1]))
	start=Time.get_ticks_usec()
	call_deferred("run")

func run():
	profile=root.get_node("Profile")
	quality=root.get_node("RenderQuality")
	if not profile.isolated or not profile.touch_ui or profile.Layout.preview.is_empty():
		push_error("Use mobile.py with a valid device")
		quit(2)
		return
	var lang:=option("language","system")
	profile.interface_language=["system","zh","en"].find(lang)
	profile.apply_language()
	profile.operation=-1
	profile.free_variant=int(option("map","0"))
	profile.quick_start=false
	profile.fps_meter=true
	profile.hud_layout=int(option("hud","0"))
	tier=int(option("tier","0"))
	seconds=float(option("seconds","30"))
	profile.graphics=tier
	profile.resolution=tier
	profile.fps_cap=[30,60,120].find(cap) if cap else 1
	quality.apply_preset()
	Engine.max_fps=quality.frame_limit()
	if not cap:
		var glass_path:String=get_script().resource_path.get_base_dir()+"/preview_glass.gd"
		var layer:=CanvasLayer.new()
		layer.layer=120
		root.add_child(layer)
		var glass=load(glass_path).new()
		layer.add_child(glass)
		scene_changed.connect(func():root.move_child(layer,-1))
		print("F5 guides | F10 landscape | IJKL stick | F6 thrust | F7 sweep | F8 / F9 skills")
	var initial:="res://FreeFlight.tscn" if cap or option("start","menu")=="flight" else "res://menu/Menu.tscn"
	if change_scene_to_file(initial)!=OK:
		quit(2)
		return
	await scene_changed
	if not cap:return
	var game=current_scene
	await RenderingServer.frame_post_draw
	var first_frame:=(Time.get_ticks_usec()-start)/1e6
	var deck=game.touch_deck
	if DisplayServer.get_name()=="headless" or not is_instance_valid(deck):
		push_error("A rendering device and touch controls are required")
		quit(2)
		return
	var idle:=Time.get_ticks_usec()
	while Time.get_ticks_usec()-idle<2000000 or not deck._zones.has("boost"):
		await process_frame
		if Time.get_ticks_usec()-idle>8000000:
			push_error("Touch deck did not initialize")
			quit(2)
			return
	var begin:=Time.get_ticks_usec()
	var prev:=begin
	var last_sample:=-1.
	var time:=0.
	var rising_terrain:bool=game.stage.region!=0
	var extended:=false
	var updates:=Engine.get_frames_drawn()
	var launch:=Time.get_ticks_usec()
	touch(31,deck._zones.boost.get_center(),true)
	input_usec=Time.get_ticks_usec()-launch
	thrust=game.flight_input.touch_boost
	touch(32,deck._main.stick.get_center(),true)
	while time<seconds:
		await process_frame
		var now:=Time.get_ticks_usec()
		time=(now-begin)/1e6
		frames.append(now-prev)
		prev=now
		var counts:=[Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS),
			Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH),
			Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE),
			Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW),
			Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION)]
		if counts!=last_compile:
			pipelines.append([time,frames.size()]+counts)
			last_compile=counts
		var field=game.airfield
		var phase:String=field.Phase.keys()[field.phase]
		if not phases.has(phase):phases[phase]=time
		if time-last_sample>=.5:
			last_sample=time
			samples.append([time,phase,game.pilot.speed*3.6,game.pilot.actual.y,
				Performance.get_monitor(Performance.MEMORY_STATIC),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
		if not rotated and field.vr:
			move_contact(32,deck._main.stick.get_center()+Vector2.UP*55.)
			rotated=true
		if rotated and field.phase==field.Phase.CLIMB and contacts.has(32):
			touch(32,deck._main.stick.get_center(),false)
		if field.enroute and first_airborne<0:first_airborne=time
		if first_airborne>0. and not burst and deck._zones.has("ability1") and deck._zones.has("sweep"):
			# Real viewport events, bound to the current hitboxes. No physics skip.
			touch(32,deck._main.stick.get_center(),true)
			move_contact(32,deck._main.stick.get_center()+Vector2(13.,-24.))
			touch(33,deck._zones.sweep.get_center(),true)
			touch(34,deck._zones.ability1.get_center(),true)
			var cmd:Vector4=game.input_vector()
			burst=cmd.y>.08 and cmd.x>.04 and cmd.z>.5 and cmd.w>.5 and game.pilot.skills.active==1
			if not burst:
				rejected=true
				break
		elif burst and time-first_airborne>.45 and contacts.has(33):
			for index in [33,34]:touch(index,contacts[index],false)
			# Keep climbing over the first ridge, then centre the stick.
			move_contact(32,deck._main.stick.get_center()+Vector2.UP*(90. if rising_terrain else 46.))
		# Mountain departures need full control authority before the first ridge.
		if burst and rising_terrain and time-first_airborne>1.25 and not extended:
			touch(33,deck._zones.sweep.get_center(),true)
			touch(33,contacts[33],false)
			extended=true
		if burst and contacts.has(32) and game.pilot.actual.y>750.:
			touch(32,contacts[32],false)
		if burst and time-first_airborne>3. and contacts.has(31):touch(31,contacts[31],false)
		if game.pilot.failed or game.paused:
			rejected=true
			break
	var info={"driver":RenderingServer.get_current_rendering_driver_name(),
		"renderer":RenderingServer.get_current_rendering_method(),"gpu":RenderingServer.get_video_adapter_name(),
		"pixel_width":root.size.x,"pixel_height":root.size.y,"canvas":str(root.get_visible_rect().size),
		"scale":root.scaling_3d_scale,"msaa":root.msaa_3d,"cap":cap,"tier":tier,
		"load_seconds":first_frame,"begin_at":begin/1e6,"duration":time,"frames_drawn":Engine.get_frames_drawn()-updates,
		"phases":phases,"max_static":Performance.get_monitor(Performance.MEMORY_STATIC_MAX),
		"contacts_ok":thrust and rotated and burst and (not rising_terrain or extended),"input_dispatch_us":input_usec,"failed":rejected,
		"last_position":str(game.pilot.actual),"last_agl":game.pilot.actual.y-game.valley.ground_y(game.pilot.actual),
		"samples":samples,"pipelines":pipelines,"frame_us":Array(frames)}
	var cycles:=int(option("cycles","0"))
	if cycles>0 and not rejected:
		info["switches"]=await switch_stands(cycles)
		info["failed"]=info.switches.size()!=3*cycles
	print("FALCON_REPORT ",JSON.stringify(info))
	current_scene.close_player(int(info.failed or not info.contacts_ok))

# Keep one process and one renderer alive. Compare like-for-like idle stands,
# separate from the takeoff frame series and from menu / network timings.
func switch_stands(cycles:int)->Array:
	var rows:=[]
	for index in cycles*3:
		var airframe:=index%3
		var begin:=Time.get_ticks_usec()
		for id:int in contacts.keys():touch(id,contacts[id],false)
		var old:WeakRef=weakref(current_scene)
		current_scene.release_scene()
		profile.active=airframe
		profile.owned[airframe]=true
		profile.free_variant=airframe*3
		if change_scene_to_file("res://FreeFlight.tscn")!=OK:break
		await scene_changed
		await RenderingServer.frame_post_draw
		var painted:=Time.get_ticks_usec()
		while Time.get_ticks_usec()-painted<2000000:await process_frame
		var next=current_scene
		if old.get_ref() or next.airframe!=airframe or next.airfield.region!=airframe or next.pilot.failed:
			push_error("Scene switch or previous scene release failed")
			break
		rows.append({"at":Time.get_ticks_usec()/1e6,"airframe":airframe,"map":profile.free_variant,
			"switch_seconds":(painted-begin)/1e6,"static_bytes":Performance.get_monitor(Performance.MEMORY_STATIC),
			"video_bytes":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),
			"nodes":get_node_count(),"orphans":Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
			"resources":Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)})
	return rows

func touch(index:int,at:Vector2,down:bool):
	var e:=InputEventScreenTouch.new()
	e.index=index
	e.pressed=down
	e.position=at
	if down:contacts[index]=at
	else:contacts.erase(index)
	root.push_input(e,true)

func move_contact(index:int,at:Vector2):
	var e:=InputEventScreenDrag.new()
	e.index=index
	e.position=at
	e.relative=at-Vector2(contacts[index])
	contacts[index]=at
	root.push_input(e,true)
