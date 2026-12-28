extends SceneTree
## Render optional rear-elevation evidence in an isolated profile.
var failures:=0
var target:String
func _initialize():run.call_deferred()
func check(ok:bool,label:String):
	if ok:return
	failures+=1
	push_error(label)

func capture(viewport:Viewport,filename:String):
	if not target:return
	for frame in 4:await RenderingServer.frame_post_draw
	var pic=viewport.get_texture().get_image()
	check(pic.save_png(target.path_join(filename+".png"))==OK,"capture "+filename)

func run():
	var profile=root.get_node("Profile")
	if not profile.isolated or not OS.get_cmdline_user_args().has("--career-sim"):
		quit(2)
		return
	if DisplayServer.get_name()!="headless":
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--evidence="):
				target=arg.trim_prefix("--evidence=")
				DirAccess.make_dir_recursive_absolute(target)
	profile.active=2
	profile.owned[2]=true
	profile.graphics=2
	profile.muted=true
	for grade in range(1,8):
		profile.levels[2][0]=grade
		var model=load("res://menu/preview.gd").new()
		model.size=Vector2(1280,720)
		root.add_child(model)
		model.prepare(2)
		model.setup(2,-1)
		model.set_process(false)
		model.viewport.size=Vector2i(1280,720)
		model.viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		model.lens.position=Vector3(0.,.075,14.)
		model.lens.look_at(Vector3(0.,0.,5.6))
		var engine=model.units[0]
		check(engine._tool.level==grade,"grade")
		var unit=engine._instances[0]
		check(unit.rotor.scale.is_equal_approx(Vector3.ONE) and unit.guide.global_basis.get_scale().is_equal_approx(Vector3.ONE),"shaft and stator")
		if grade==1 or grade==7:
			await capture(model.viewport,"hangar-L"+str(grade))
		for power in [.25,.5,.98]:
			for tick in 65:
				engine.drive(1./60.,1.,power,0.,-1.)
			var shape:Vector2=unit.jet.get_shader_parameter("shape")
			var ratio:=shape.x/shape.y
			check(ratio>=1.1 and ratio<=1.2,"hangar discharge")
			if grade==7:
				await capture(model.viewport,"burn-L7-"+str(int(power*100)))
		model.free()
	var bench=load("res://Bench.tscn").instantiate()
	root.add_child(bench)
	bench.set_process(false)
	bench.yaw=1.55
	bench.elev=.06
	bench.dist=6.9
	bench.target=7.35
	bench.update_model(0.)
	check(bench.stand.channels.size()==1,"one active test unit")
	check(bench.steps[17].objects.size()==20,"L7 assembly count")
	await capture(root,"bench-L7")
	bench.inspect(17,true)
	bench.update_model(.017)
	check(bench.stand.visible and not bench.unit.petals[0][0].is_visible_in_tree(),"M07 replacement")
	bench.inspect(-1)
	bench.view(3)
	bench.power=1.
	bench.start=true
	bench.hot=true
	bench.state.prime(1.)
	for tick in 130:
		bench.elapsed+=1./60.
		bench.state.step(1./60.,1.,true,true)
		bench.update_model(.01667)
	check(bench.stand.channels[0].stream.visible,"test burn")
	await capture(root,"bench-lit-L7")
	bench.queue_free()
	for i in 5:await process_frame
	print("AX-80S 7 grades / 3 power settings / M07, failures=",failures)
	quit(1 if failures else 0)
