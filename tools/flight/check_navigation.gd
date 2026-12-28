extends SceneTree
# --path game --script ../tools/flight/check_navigation.gd -- --career-sim --touch-ui
# Use --rendering-method mobile --rendering-driver vulkan for the optional
# --measure-beacons pass. Samples are differenced in RAM; no captures saved.
const Course=preload("res://course.gd")
const Stages=preload("res://career/stages.gd")
const Way=preload("res://career/guideway.gd")
var failed:=0
var cases:=0
var profile

func _initialize():
	call_deferred("_suite")

func check(ok:bool,label:String):
	cases+=1
	if not ok:
		print("FAIL ",label)
		failed+=1

func _geometry():
	var way:=Way.new()
	root.add_child(way)
	for stage in range(-1,11):
		Course.setup(Stages.get_stage(mini(9,stage),24 if stage==10 else 0))
		way.reset(2)
		var lane:=way.hoops
		var r:=Vector2(Course.gate_width(1,2),Course.gate_height(1)).length()
		var prior:=Vector3.RIGHT
		var tight:=0
		var open:=0
		for i in lane.samples.size():
			var pose:Transform3D=lane.samples[i]
			var d:float=lane.distance[i]
			check(pose.origin.distance_to(Course.guide(d))<.02,"on course")
			check((-pose.basis.z).normalized().dot(Way.tangent(d))>.999,"normal")
			check(prior.dot(pose.basis.x)>0. and pose.basis.determinant()>0.,"smooth")
			check(absf(pose.basis.x.length()/r-1.24)<.001,"clearance")
			prior=pose.basis.x
			if Way.spacing(d)<115.:tight+=1
			else:open+=1
		check(open>0 and tight>0,"adaptive spacing %s"%stage)
		for m in 4:
			way.follow(500.,m)
			check(way.hoops.visible==(m>=2) and way.axis.visible==(m%2==1),"mode %d"%m)
		for d in [10.,3500.,Course.END-100.,500.]:
			way.follow(d,3)
			for rail in [way.hoops,way.axis]:
				check(rail.multimesh.visible_instance_count>0 and rail.multimesh.visible_instance_count<Way.CAPACITY,"distance cull")
	Course.setup({"id":0,"free":true,"length":5000.,"seed":1,"rank":0})
	way.reset(0)
	way.follow(0.,3)
	check(not way.hoops.visible and not way.axis.visible,"no forced route in exploration")
	way.free()

func _luma(pic:Image,x:int,y:int)->float:
	return pic.get_pixel(x,y).get_luminance()

func _measure(g,quality:int,d:float,mode:int,blocked:bool):
	# Look down the local tangent; the aperture is unchanged at all distances.
	var i:=1
	var at:Vector3=Course.beacons[i]
	var pos:Vector3=at-Course.direction(-at.z)*d
	pos.y+=d*.05
	g.cam.fov=60.
	g.cam.position=pos
	g.cam.look_at(at)
	g.pilot.actual=pos
	g.pilot.d=-pos.z
	g.run.index=i
	profile.guides=mode
	g.signals.reset()
	g.signals.update(g)
	for n in range(1,6):g.signals.rings[n].hide()
	var marker=g.signals.rings[0]
	check(marker.visible and marker.position==at,"live signal")
	var block:=MeshInstance3D.new()
	if blocked:
		block.mesh=BoxMesh.new()
		block.mesh.size=Vector3(66.,66.,6.)
		block.position=pos.lerp(at,.77)
		g.add_child(block)
	marker.hide()
	for f in 4:await RenderingServer.frame_post_draw
	var a:=root.get_texture().get_image()
	marker.show()
	for f in 3:await RenderingServer.frame_post_draw
	var b:=root.get_texture().get_image()
	var x:=a.get_width()/2
	var y:=a.get_height()/2
	var radius:=ceili(maxf(24.,y*g.run.radius*1.5/(d*tan(deg_to_rad(g.cam.fov)*.5))))
	var peak:=0.
	var count:=0
	var bg:=0.
	for row in range(y-radius,y+radius):
		for col in range(x-radius,x+radius):
			var original:=_luma(a,col,row)
			var delta:=absf(original-_luma(b,col,row))
			bg+=original
			peak=maxf(peak,delta)
			if delta>.12:count+=1
	print("OPTICAL ",g.stage.region," q=",quality," mode=",mode," distance=",d," occluded=",blocked," background=%.3f peak=%.3f pixels=%d"%[bg/(4.*radius*radius),peak,count])
	if not blocked and d<100.:check(count<radius*radius*1.45,"open aperture")
	check(count<4 if blocked else (count>=26 and peak>=.24),"visible silhouette / occlusion")
	block.free()

func _measure_all():
	if DisplayServer.get_name()=="headless" or not profile.touch_ui:
		check(false,"real renderer and touch layout needed")
		return
	print("BACKEND ",RenderingServer.get_current_rendering_method()," ",RenderingServer.get_video_adapter_name())
	profile.owned=[true,true,true]
	profile.course_aids=0
	for k in 9:profile.career_records[k].mask=1
	for q in 3:
		profile.graphics=q
		profile.resolution=q
		root.get_node("RenderQuality").apply_preset()
		for id in [1,4,7]:
			profile.active=id/3
			profile.stage_id=id
			profile.manual=true
			profile.quick_start=true
			change_scene_to_file("res://Career.tscn")
			await scene_changed
			var g=current_scene
			g.set_process(false)
			g.hud.hide()
			g.ship.hide()
			if g.touch_deck:g.touch_deck.hide()
			for n in 5:await RenderingServer.frame_post_draw
			for distance in [65.,240.,510.]:await _measure(g,q,distance,1,false)
			if id==4:
				await _measure(g,q,330.,0,false)
				await _measure(g,q,655.,2,false)
				await _measure(g,q,240.,1,true)
			profile.guides=1

func _suite():
	profile=root.get_node("Profile")
	if not profile.isolated or not OS.get_cmdline_user_args().has("--career-sim"):
		quit(3)
		return
	_geometry()
	if OS.get_cmdline_user_args().has("--measure-beacons"):await _measure_all()
	print("NAVIGATION ",cases," checks, ",failed," failures")
	quit(1 if failed else 0)
