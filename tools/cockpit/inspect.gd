extends SceneTree
var profile
var visual:=false
func _initialize():
	visual=DisplayServer.get_name()!="headless"
	if visual:DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	call_deferred("run")
func shot(name:String):
	if not visual:return
	for i in 5:await process_frame
	await RenderingServer.frame_post_draw
	var im=root.get_texture().get_image()
	print("CAP ",name," ",im.save_png(ProjectSettings.globalize_path("res://../work/flightdeck_"+name+".png")))
func open_sortie(id:int,region:int):
	profile.operation=id
	profile.active=region
	profile.free_variant=region*3+(2 if "--motion" in OS.get_cmdline_user_args() else 0)
	change_scene_to_file("res://FreeFlight.tscn")
	await scene_changed
	var g=current_scene
	g.set_process(false)
	await process_frame
	return g
func run():
	profile=root.get_node("Profile")
	if not profile.isolated or not visual:
		quit(2)
		return
	profile.quick_start=true
	profile.manual=true
	profile.owned=[true,true,true]
	profile.graphics=2
	profile.resolution=2
	profile.dynamic_weather=false
	profile.assist=false
	root.get_node("RenderQuality").apply_preset()
	root.get_node("L10n").configure(1,0,0)
	var g=await open_sortie(-1,0)
	profile.hud_layout=0
	g.viewmode=4
	for t in 24:g.update_pose()
	if "--motion" in OS.get_cmdline_user_args():
		await flight_check(g)
		return
	g.deck.atlas.render_target_update_mode=SubViewport.UPDATE_ONCE
	for i in 7:await process_frame
	await RenderingServer.frame_post_draw
	g.deck.atlas.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../work/cabin_lab/pilot/pcd.png"))
	for i in [[.95,-1.,"close_right"],[-.94,-1.,"close_left"],[0.,-1.,"close_pcd"]]:
		g.flight_input.touch_look=Vector2(i[0],i[1])
		g.flight_input.look=g.flight_input.touch_look
		for j in 40:g.update_pose()
		g.cam.fov=36. if i[0] else 41.
		g.deck.visor.hide()
		g.hud.hide()
		g.flight_display.hide()
		await shot(i[2])
	g.close_player(0)


# One continuous take. Only the commands and gaze are scripted. The aircraft,
# the hand/arm solves, instrument images and shadows run through the game.
func flight_check(g):
	var folder:=ProjectSettings.globalize_path("res://../work/suit/take")
	DirAccess.make_dir_recursive_absolute(folder)
	var p=g.pilot
	var fitting:bool="--fitting" in OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../work/suit/review"))
	for i in 240:
		var t:=i/30.
		var glance:=smoothstep(.22,1.20,t)*(1.-smoothstep(4.92,5.65,t))
		var shift:=smoothstep(1.85,3.45,t)
		var x:=lerpf(-.43,.41,shift)*(1.-smoothstep(4.23,5.12,t))
		if fitting:
			# Follow throttle advance, roll input and a return to the horizon.
			# Keep the actual in-game field of view and the normal glance limit.
			glance=smoothstep(.22,1.20,t)*(1.-smoothstep(6.20,7.53,t))
			x=-.43-.55*smoothstep(1.20,1.96,t)+1.90*smoothstep(2.49,4.07,t)
			x*=1.-smoothstep(4.59,5.96,t)
		else:
			if i==39 or i==89:push_key(KEY_F9)
			if i==62:push_key(KEY_F8)
			if i==165 or i==188:push_key(KEY_F7)
			if i==228:push_key(KEY_F7)
			if i>=188:
				glance=.305*smoothstep(6.28,6.84,t)*(1.-smoothstep(7.29,7.59,t))
				x=.98
		var bank:=.53*sin((t-2.82)*PI/.96) if t>=2.82 and t<4.74 else 0.
		var boost:=1. if t>=1.18 and t<2.95 else 0.
		var up:=.095 if t>=2.85 and t<3.84 else -.07 if t>=3.84 and t<4.68 else 0.
		var cmd:=Vector4(bank,up,0.,boost)
		g.flight_input.touch_look=Vector2(glance*x,-glance)
		for sub in 4:g._simulate(cmd)
		if p.failed:
			print("CONTACT ",i," ",p.actual)
			g.close_player(1)
			return
		g.airfield.advance(1./30.)
		g.update_pose()
		g.hud.queue_redraw()
		g.flight_display.queue_redraw()
		await RenderingServer.frame_post_draw
		var im=root.get_texture().get_image()
		if im.save_jpg(folder.path_join("%03d.jpg"%i),.979)!=OK:
			g.close_player(1)
			return
		if fitting and i in [67,126]:
			var label:="power" if i==67 else "roll"
			im.save_png(folder.get_base_dir().path_join("review/"+label+".png"))
		if i in [0,35,54,75,90,107,130,147,179,212,239]:
			print("POSE ",i," ",p.actual," bank ",rad_to_deg(p.bank)," power ",p.engine.demand)
			if i==35:im.save_png(ProjectSettings.globalize_path("res://../work/suit/review/sunset.png"))
			if i==107:im.save_png(ProjectSettings.globalize_path("res://../work/suit/review/turn.png"))
		await process_frame
	print("MOTION READY ",p.clock)
	g.close_player(0)

func push_key(code:int):
	var k:=InputEventKey.new()
	k.keycode=code
	k.pressed=true
	root.push_input(k,true)
	k=k.duplicate()
	k.pressed=false
	root.push_input(k,true)
