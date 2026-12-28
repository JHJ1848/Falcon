extends SceneTree
## Off-screen art and interaction checks. Run with -- --career-sim [--touch-ui].
var destination:=""
var tasks:=0
var errors:=0
var profile
var pilot

func _initialize():
	call_deferred("_run")
func expect(ok:bool,label:String):
	tasks+=1
	if not ok:
		errors+=1
		push_error(label)
func frame(label:String,viewport:Viewport=null):
	if not destination:return
	for tick in 5:await RenderingServer.frame_post_draw
	if not viewport:viewport=root
	expect(viewport.get_texture().get_image().save_png(destination.path_join(label+".png"))==OK,label)

func _run():
	profile=root.get_node("Profile")
	if not profile.isolated or not OS.get_cmdline_user_args().has("--career-sim"):
		quit(2)
		return
	profile.muted=true
	profile.still=true
	profile.graphics=1
	profile.owned=[true,true,true]
	profile.fps_meter=true
	if DisplayServer.get_name()!="headless":
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--evidence="):
				destination=arg.trim_prefix("--evidence=")
				DirAccess.make_dir_recursive_absolute(destination)
			elif arg.begins_with("--pixels="):
				var dims:=arg.trim_prefix("--pixels=").split("x")
				root.max_size=Vector2i(8192,8192)
				root.borderless=true
				root.size=Vector2i(int(dims[0]),int(dims[1]))
	await artwork()
	await hud()
	for n in 6:await process_frame
	print("FLIGHT FEEDBACK / ",tasks," checks ",errors," failures")
	quit(1 if errors else 0)

func artwork():
	var badge=load("res://systems/skill_badge.gd")
	var surface:=SubViewport.new()
	surface.size=Vector2i(816,506)
	surface.disable_3d=true
	surface.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(surface)
	var bg:=ColorRect.new()
	bg.size=surface.size
	bg.color=Color("07141e")
	surface.add_child(bg)
	for i in 6:
		expect(badge.ART[i].get_size()==Vector2(256,256),"texture size")
		for row in 5:
			var pixels:int=[120,96,96,72,48][row]
			var y:int=[6,135,241,348,438][row]
			var plate=badge.mount(bg,i/2,i%2,Rect2(68+i*136-pixels*.5,y,pixels,pixels),"" if row in [0,4] else "QE"[i%2],2 if row==1 else 0)
			plate.watch(false)
			if row==1:plate.update_state(.77,true,false,false,2.4)
			if row==2:plate.update_state(.41,false,true,false,3.2)
			if row==3:plate.update_state(.85,false,true,false,1.2)
			expect(plate.texture==badge.ART[i],"bound ability art")
	await frame("skills",surface)
	if destination:
		var art:=surface.get_texture().get_image()
		for i in 6:
			var lit:=0
			for y in range(440,484,2):
				for x in range(46+i*136,90+i*136,2):
					if art.get_pixel(x,y).v>.5:lit+=1
			expect(lit>20,"48px rendered "+str(i))
	surface.queue_free()
	await process_frame

func hud():
	profile.active=0
	profile.quick_start=false
	profile.assist=true
	profile.manual=true
	profile.stage_id=3
	profile.hud_layout=profile.HudLayout.COMPACT
	change_scene_to_file("res://Career.tscn")
	await scene_changed
	var game=current_scene
	game.set_process(false)
	pilot=game.pilot
	var display=game.flight_display
	var touch=game.touch_deck
	var phone:bool=profile.touch_ui
	var key:="touch" if phone else "desktop"
	game.arm_controls()
	display.sample()
	if phone:touch._process(0.)
	var ui=touch if phone else display
	expect(ui.badges.size()==2 and not ui.badges[0].visible,"hold hides ineligible controls")
	game.airfield.fast_start()
	for tick in 4400:
		if game.airfield.enroute or pilot.failed:break
		game._simulate(Vector4.ZERO)
	expect(game.airfield.enroute and not pilot.failed,"on route")
	pilot.throttle_trim=-1.
	for i in 540:
		game._simulate(Vector4(.12,0.,0.,0.))
		if pilot.failed:break
	game.update_pose()
	game.signals.update(game)
	expect(game.signals.is_visible_in_tree() and game.signals.guide.hoops.is_visible_in_tree(),"guideway armed after takeoff")
	game.arm_controls()
	game.use_system(KEY_Q)
	display.sample()
	if phone:touch._process(0.)
	var plate=ui.badges[0]
	expect(plate.visible and plate._last==2,"actual activation")
	pilot.skills.tick(3.6)
	game.use_system(KEY_E)
	pilot.skills.tick(.84)
	display.sample()
	if phone:touch._process(0.)
	expect(plate._last==1 and ui.badges[1]._last==2,"cooling and active")
	var t=game.run.tally
	t.reset()
	t.award("精准穿越",500,6,t.Cue.PRECISE)
	t.award("连续穿门",250,6)
	t.award("低空奖励",115,6,t.Cue.STREAM)
	t.award("低空奖励",5,6,t.Cue.STREAM)
	t.advance(.24)
	game.hud.queue_redraw()
	expect(t.rows.size()==3 and t.total==870 and is_equal_approx(t.shown,870.),"3 merged rows +870")
	var pos:Vector2=t.anchor(game.hud.size,false,touch.score_exclusions() if phone else [],false)
	expect(pos.is_finite() and absf(pos.y/game.hud.size.y-.85)<.09,"score anchor")
	await frame(key)
	if phone:
		touch._drawer=true
		touch._process(0.)
		var moved:Vector2=t.anchor(game.hud.size,false,touch.score_exclusions(),true)
		expect(moved.is_finite() and moved.y<pos.y,"score clears extended tools")
		touch._drawer=false
		touch._process(0.)
	t.advance(1.3)
	expect(t.rows.is_empty() and t.total==0,"expire")
	pilot.skills.tick(19.)
	display.sample()
	if phone:touch._process(0.)
	expect(plate._last==0 and plate._motion.w>0.,"ready wave")
	if not phone:
		display.slide=1.
		display.drawer_open=true
		display.sample()
		await frame("console")
		profile.steering_mode=profile.Steering.DRAG
		var click:=InputEventMouseButton.new()
		click.button_index=MOUSE_BUTTON_LEFT
		click.pressed=true
		click.position=plate.get_global_rect().get_center()
		root.push_input(click,true)
		expect(pilot.skills.active==0 and not game.flight_input._dragging,"pointer click isolated")
	game.action("pause")
	expect(game.paused and game.overlay.buttons.has("guide") and not game.overlay.buttons.has("assist"),"pause rail")
	game.overlay.buttons.guide.pressed.emit()
	await frame("guide")
	game.overlay.buttons.settings.pressed.emit()
	await frame("settings")
	game.overlay.buttons.close_settings.pressed.emit()
	game.overlay.buttons.resume.pressed.emit()
	expect(not game.paused,"reference returns without losing focus")
	# The flight test covers the actual round trip. Place the HUD in
	# service here to review the 5 channels in both input layouts.
	var a=game.airfield
	a.phase=a.Phase.PARKED
	pilot.speed=0.
	pilot.energy=.10
	pilot.engine.fuel_kg=a._fuel*.1
	expect(a.command(KEY_U),"turnaround")
	for i in 167:a._service(pilot,1./120.)
	display.sample()
	if phone:touch._process(0.)
	game.hud.queue_redraw()
	game.airport_display.queue_redraw()
	await frame("service")
	for i in 229:a._service(pilot,1./120.)
	game.airport_display.queue_redraw()
	await frame("checked")
	game.release_scene()
	game.queue_free()
	await process_frame
