extends SceneTree
# Run with --fixed-fps 30 --write-movie <local.avi> --script
# ../tools/operations/record_shadow.gd -- --career-sim --shadow-take
# One pass through the normal controller/physics/camera/audio pipeline.
func _initialize():
	call_deferred("_flight")

func _flight():
	var profile=root.get_node("Profile")
	var args:=OS.get_cmdline_user_args()
	if not profile.isolated or not args.has("--shadow-take"):
		quit(2)
		return
	profile.music=false
	profile.apply_audio()
	profile.assist=true
	profile.quick_start=false
	profile.active=0
	root.get_node("L10n").configure(1,1,1)
	var contest=load("res://shadow/contest.gd")
	var tape=load("res://shadow/tape.gd")
	contest.choice=contest.Rival.TEST
	tape.tier=1
	change_scene_to_file("res://Shadow.tscn")
	await scene_changed
	var g=current_scene
	var p=g.pilot
	var f=g.flight_input
	var a=g.airfield
	var auto_throttle:=false
	var ready:=-1
	var sprint:=true
	var final_frames:=0
	for n in 1700:
		if p.failed or p.victory:
			if g.result_shown:
				final_frames+=1
				if final_frames==75:break
		elif not a.enroute:
			if a.vr and ready<0:ready=n
			f.touch_boost=n>=15
			f.touch_stick=Vector2(0.,.74) if ready>=0 and n-ready>7 and a.on_ground() else Vector2.ZERO
		else:
			if not auto_throttle:
				g.use_system(KEY_T)
				auto_throttle=true
			f.touch_stick=Vector2.ZERO
			if p.systems.heat>.73:sprint=false
			elif p.systems.heat<.44:sprint=true
			f.touch_boost=(sprint or p.d>4180.) and p.clock>2.8
			f.touch_sweep=p.passed<g.Course.GATES.size() and g.Course.GATES[p.passed]-p.d<285.
			if g.lines.available(p) and not g.lines.selected and g.lines.distance(p)<990.:
				var e:=InputEventKey.new()
				e.keycode=KEY_G
				e.pressed=true
				g._input(e)
			g.viewmode=4 if p.d>2260. and p.d<3200. else 0
		await process_frame
	var passed:bool=p.victory and g.report.won and g.lines.wins==2 and g.mix.passes>0 and final_frames==75
	print("SHADOW_TAKE ",passed," t=",g.race_time," gates=",p.passed," forks=",g.lines.wins," pass_fx=",g.mix.passes," vent_fx=",g.mix.vents," lead_changes=",g.review.passes," award=",g.payment)
	g.close_player(0 if passed else 1)
