extends RefCounted
# Capture real viewport textures, including each equipped livery. There is
# no release-time dependency on authoring tools or external image services.
const Preview=preload("res://menu/preview.gd")
const Course=preload("res://course.gd")
const Stages=preload("res://career/stages.gd")
var destination:String
var playback

func make(review):
	if not OS.has_feature("editor") or not Profile.isolated:return
	playback=review
	destination=ProjectSettings.globalize_path("res://../work/plates")
	DirAccess.make_dir_recursive_absolute(destination)
	Profile.graphics=2
	RenderQuality.apply_preset()
	if not review.args.has("--only-maps"):
		await _portraits()
	if not review.args.has("--only-planes"):
		await _sorties()

func _portraits():
	for plane in 3:
		var preview:=Preview.new()
		preview.position=Vector2(0.,0.)
		preview.size=Vector2(1040,560)
		playback.add_child(preview)
		preview.setup(plane,-1)
		preview.auto_turn=false
		preview.pitch=.48
		preview.yaw=-.88
		preview.zoom=[.69,.74,.64][plane]
		preview.camera_pose()
		preview.lens.h_offset=[.7,0.,.92][plane]
		preview.viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		await playback.frames(5)
		for livery in 5:
			preview.show_paint(livery)
			preview.viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
			await playback.frames(3)
			await RenderingServer.frame_post_draw
			var shot:Image=preview.viewport.get_texture().get_image()
			var bounds:=shot.get_used_rect()
			playback.check(bounds.position.x>0 and bounds.position.y>0 and bounds.end.x<shot.get_width() and bounds.end.y<shot.get_height(),"visible full wing")
			shot.fix_alpha_edges()
			var path:=destination.path_join("air_%d_%d.webp"%[plane,livery])
			playback.check(shot.save_webp(path,true,.948)==OK,"write plane")
			print("PORTRAIT ",plane," ",livery," ",bounds)
		preview.free()
		await playback.frames(2)

func _sorties():
	await playback.press("routes")
	await playback.press("stage0")
	await playback.press("fly")
	var g=playback.get_tree().current_scene
	g.set_process(false)
	g.demo=true
	for id in 9:
		if id>0:
			g.run=g.Run.new()
			g._change_course(Stages.get_stage(id),"",true)
		g.countdown=0.
		g.hud.hide()
		g.signals.hide()
		g.hide_instruments=true
		g.ship.hide()
		for trail in g.trails:trail.hide()
		var d:float=g.valley.bridges[0] if not g.valley.bridges.is_empty() else 1660.
		# [station, eye x,y, lookahead, target x,y, lens]
		var marks=[
			[124.,-24.,72.,356.,26.,26.,47.],
			[364.,48.,96.,635.,-85.,36.,54.],
			[1150.,-35.,63.,495.,68.,67.,49.],
			[d-574.,-35.,112.,720.,0.,26.,45.],
			[d-323.,28.,57.,460.,-34.,49.,56.],
			[.68*Course.END,-22.,144.,602.,66.,47.,51.],
			[.81*Course.END,95.,133.,745.,-83.,49.,46.],
		]
		for i in marks.size():
			var m=marks[i]
			var eye:=Course.center(m[0])+Vector3(m[1],m[2]-26.,0.)
			eye.y=maxf(eye.y,g.valley.ground_y(eye)+38.)
			g.cam.position=eye
			g.cam.fov=m[6]
			g.cam.look_at(Course.center(m[0]+m[3])+Vector3(m[4],m[5]-26.,0.))
			await playback.frames(4 if i==0 else 2)
			await RenderingServer.frame_post_draw
			var shot:Image=playback.get_viewport().get_texture().get_image()
			# Camera crops are downsampled by Godot to exactly twice card resolution.
			shot.resize(768,432,Image.INTERPOLATE_LANCZOS)
			var path:=destination.path_join("route_%d_%d.jpg"%[id,i])
			playback.check(shot.save_jpg(path,.947)==OK,"route cover")
		print("REGION ",id," ",marks.size()," candidates")
