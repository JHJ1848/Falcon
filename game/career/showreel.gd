extends RefCounted
# Isolated in-engine camera takes. Each start is indexed by the process
# frame, so an editor can cut around loading work on any machine.
const Stages=preload("res://career/stages.gd")
const Course=preload("res://course.gd")
var review
var tree:SceneTree
var inspect:=false
var g
const FRAMES=[102,96,90,99,100,105,110]

func mark(label:String,count:int=0):
	print("CUT ",label," ",Engine.get_process_frames()," ",count," ",Engine.get_frames_drawn())

func film(runner):
	review=runner
	tree=review.get_tree()
	inspect=review.args.has("--inspect")
	if review.args.has("--flyover"):await scenic()
	else:await gameplay()

func _enter(stage_id:int,aircraft:int,paint:int,roam:bool=false):
	if tree.current_scene.has_method("_begin_leg"):
		g._menu("home")
		await tree.scene_changed
	Profile.owned[aircraft]=true
	Profile.active=aircraft
	Profile.paint[aircraft]=paint
	for i in range(stage_id):Profile.career_records[i].mask=7
	Profile.stage_id=stage_id
	Profile.free_variant=stage_id
	tree.current_scene.navigate("FreeFlight" if roam else "Career")
	await tree.scene_changed
	g=tree.current_scene
	g.set_process(false)
	g.demo=not roam
	g.countdown=0.
	await review.frames(11)

func scenic():
	# Legacy canyon material is spliced back between the native takes.
	var flights=[[0,0,0],[3,1,2],[8,2,4],[2,0,1],[5,1,3],[6,2,0],[1,0,0]]
	for i in FRAMES.size():
		var flight:Array=flights[i]
		await _enter(flight[0],flight[1],flight[2])
		g.hide_instruments=true
		g.hud.hide()
		g.signals.hide()
		var bridge:float=g.valley.bridges[0] if not g.valley.bridges.is_empty() else 2410.
		var distance:float=[522.,bridge-337.,1160.,bridge-366.,930.,bridge-339.,bridge-549.][i]
		while g.pilot.d<distance and not g.pilot.failed and not g.pilot.victory:g._process(.06666667)
		review.check(not g.pilot.failed and not g.pilot.victory,"approach %d"%i)
		if review.fail:return
		_lens(i,0.)
		await review.frames(6)
		print("PASS ",i," d=",g.pilot.d," span=",bridge," speed=",g.pilot.speed," end=",g.stage.length)
		mark("orbit"+str(i),FRAMES[i])
		for j in FRAMES[i]:
			g._process(1./30.)
			_lens(i,float(j)/(FRAMES[i]-1))
			if inspect:
				if j in [0,FRAMES[i]/3,2*FRAMES[i]/3,FRAMES[i]-1]:
					await review.frames(2)
					await review.snap("loop%d_%03d"%[i,j])
			else:await tree.process_frame
		review.check(not g.pilot.failed and not g.pilot.victory,"clear shot %d"%i)
		if review.fail:return
	mark("reel_end")

func _lens(i:int,t:float):
	var u=smoothstep(0.,1.,t)
	var p:Vector3=g.pilot.actual
	var a:Basis=Basis.looking_at(g.pilot.heading,Vector3.UP)
	var bank:float=g.pilot.bank
	var camera:Camera3D=g.cam
	var point:=Vector3.ZERO
	var aim:=Vector3.ZERO
	var tilt:=0.
	var lens:=45.
	match i:
		0:
			point=Vector3(-13.+12.*u,5.+4.*u,18.+14.*u)
			aim=Vector3(.25,1.24,-1.42)
			tilt=-bank*.24+.032
			lens=48.-5.*u
		1:
			point=Vector3(8.+10.*u,5.1,25.-12.*u)
			aim=Vector3(-.6,.89,-2.3)
			tilt=-bank*.31-.147
			lens=48.+6.*u
		2:
			point=Vector3(-28.+10.*u,14.-6.*u,-16.-13.*u)
			aim=Vector3(.4,1.,.3)
			tilt=-bank*.21+.115
			lens=41.-6.*u
		3:
			point=Vector3(7.-12.*u,1.2+2.2*u,18.+7.*u)
			aim=Vector3(0.,.72,-2.)
			tilt=-bank*.24+.086
			lens=50.+6.*u
		4:
			point=Vector3(22.-12.4*u,6.8-4.*u,-15.4-10.8*u)
			aim=Vector3(0.,1.31,-1.32)
			tilt=-bank*.18-.1
			lens=42.-3.*u
		5:
			point=Vector3(-15.+14.*u,6.+5.*u,23.+10.*u)
			aim=Vector3(0.,1.51,-2.6)
			tilt=-bank*.27+.087
			lens=48.+1.*u
		6:
			point=Vector3(0.-17.*u,5.+8.*u,25.+8.*u)
			aim=Vector3(0.,2.12,-2.)
			tilt=-bank*.32+.04
			lens=51.-12.*u
	var eye=p+a*point
	eye.y=maxf(eye.y,g.valley.ground_y(eye)+2.4)
	camera.position=eye
	camera.look_at(p+a*aim,Vector3.UP)
	camera.rotate_object_local(Vector3.BACK,tilt)
	camera.fov=lens

func gameplay():
	# Keep the real event sounds for editing. A single unbroken copy of the
	# game's own score is laid under the edited cuts, aligned to bar starts.
	Profile.music=false
	Profile.apply_audio()
	await review.frames(10)
	if review.args.has("--action"):await action_take()
	elif review.args.has("--expedition"):await expedition()
	else:await first_flight()
	mark("end")

func shot(label:String):
	if inspect:await review.snap("take_"+label)

func first_flight():
	mark("title")
	await review.frames(54)
	await shot("title")
	await review.press("routes")
	mark("route")
	await review.frames(55)
	await shot("route")
	await review.press("fly")
	g=tree.current_scene
	g.set_process(false)
	g.countdown=.76
	await review.frames(6)
	mark("launch")
	# Keep the gate controller outside the simulation. All steering enters
	# through the same key state sampled in the retail build.
	var top:Vector3=Course.beacons[4]
	var bottom:Vector3=g.run.low_routes[4]
	var choice:=false
	var dive:=false
	var turbo:=false
	var closing:=false
	var headup:=false
	for n in 1420:
		if g.pilot.failed or g.pilot.victory:break
		var p=g.pilot
		var d:float=p.d+.11*p.speed
		var f:Vector2=review.keyboard_line(p,.109)
		var aim:float=lerpf(0.,bottom.y-top.y,smoothstep(0.,1.,1.-absf(d+top.z)/214.))
		var correction:float=aim-p.pos.y-p.vel.y*.11
		if absf(d+top.z)<275.:f.y=signf(correction) if absf(correction)>1. else 0.
		if not headup and d>434.:
			headup=true
			mark("cabin")
			g.viewmode=4
		if not choice and -top.z-d<308.:
			choice=true
			g.viewmode=0
			mark("choose")
		if not dive and g.run.dives>0:
			dive=true
			mark("dive")
			await shot("dive")
		if not turbo and d+top.z>241.:
			turbo=true
			mark("throttle")
		if not closing and d>g.stage.length-472.:
			closing=true
			mark("last_gate")
		review.steer_keys(f,turbo)
		g._process(1./30.)
		if inspect and n in [112,166,260,380,515]:await shot("head"+str(n))
		if not inspect or n%7==0:await tree.process_frame
	review.steer_keys(Vector2.ZERO,false)
	print("ARRIVED ",g.pilot.victory," low=",g.run.dives," gates=",g.pilot.passed," seconds=",g.pilot.clock)
	review.check(dive and g.pilot.victory and g.report.dive_reward==180,"gate run with low mark")
	if review.fail:return
	mark("finish")
	for i in 106:
		g._process(1./30.)
		if i==41:mark("result")
		if i==59:await shot("result")
		await tree.process_frame
	await review.click_on(g.overlay.buttons.bay)
	mark("garage")
	await review.frames(36)
	await shot("garage")
	await review.press("slot2",23)
	await review.press("slot0",24)
	mark("upgrade")
	await review.press("upgrade",25)
	await shot("cost")
	await review.press("accept",27)
	review.check(Profile.levels[0][0]==2,"real engine upgrade")
	mark("paint")
	await review.press("liveries",18)
	await review.press("paint1",22)
	await review.press("equip",22)
	await shot("paint")
	await review.press("back",7)
	mark("fleet")
	await review.press("fleet",60)
	await shot("fleet")
	await review.frames(4)

func action_take():
	await _enter(3,1,2)
	g.demo=false
	# Pass three gates, then clip an upright with the wing of the KX-27.
	var seen:=false
	var hazard:=false
	var bridge:float=g.valley.bridges[0]
	var t:=0
	for n in 1030:
		if g.pilot.failed or g.pilot.victory:break
		var p=g.pilot
		var d:float=p.d+p.speed*.111
		var f:Vector2=review.keyboard_line(p,.111)
		var target:=4
		if d>Course.GATES[target]-475.:
			if not hazard:
				mark("obstacle")
				hazard=true
			var goal=Course.guide_offset(d)
			goal.x+=(Course.gate_width(target,1)-3.6)*smoothstep(0.,350.,d-Course.GATES[target]+477.)
			var ex:float=goal.x-p.pos.x-p.vel.x*.113
			f.x=signf(ex) if absf(ex)>1.3 else 0.
		if not seen and d>bridge-502.:
			mark("viaduct")
			seen=true
			g.viewmode=4
		if d>bridge+204.:g.viewmode=0
		review.steer_keys(f,true)
		g._process(1./30.)
		if not inspect or n%9==0:await tree.process_frame
		t+=1
	review.steer_keys(Vector2.ZERO,false)
	print("BREAK ",t," contact=",g.pilot.failed," gate=",g.pilot.passed," missed=",g.pilot.missed," retry=",g.can_recover())
	review.check(g.pilot.failed and g.crash!=null and g.can_recover(),"controlled wing impact")
	if review.fail:return
	mark("strike")
	for j in 181:
		g._process(1./30.)
		if j in [22,53,88,134,166]:await shot("strike"+str(j))
		await tree.process_frame
	mark("recover")
	g.action("recover")
	review.check(g.run.recovered and not g.crash,"checkpoint flight")
	for j in 132:
		if j==34:await shot("resume")
		review.steer_keys(review.keyboard_line(g.pilot,.11),true)
		g._process(1./30.)
		await tree.process_frame
	review.steer_keys(Vector2.ZERO,false)
	review.check(not g.pilot.failed,"rejoined safely")

func expedition():
	# The selector and input are live. This take flies the unlocked VX-09,
	# in an isolated profile, to show its different turn radius and silhouette.
	Profile.owned=[true,true,true]
	Profile.active=2
	Profile.paint[2]=1
	for i in 7:Profile.career_records[i].mask=7
	var hub=tree.current_scene
	await review.press("explore",14)
	mark("explore")
	await review.press("variant3",19)
	await review.press("variant6",35)
	await shot("explore")
	await review.press("launch",8)
	g=tree.current_scene
	g.set_process(false)
	g.countdown=0.
	g.viewmode=4
	g.update_pose()
	await review.frames(8)
	mark("free_deck")
	var hit:=false
	var target:Vector3=g.run.marks[0].pos
	print("TRACKING ",g.pilot.actual," to ",target)
	var best=INF
	for i in 387:
		if g.pilot.failed:break
		if i==132:
			g.viewmode=0
			mark("bank")
		var stick=Vector2(0.,0.)
		var delta:Vector3=target-g.pilot.actual
		best=minf(best,delta.length())
		if i<119:
			var aim:float=atan2(delta.x,maxf(80.,-delta.z))
			var gap:float=aim-g.pilot.yaw-g.pilot.bank*.112
			if not hit and delta.length()>192.:stick.x=signf(gap) if absf(gap)>.029 else 0.
			if g.run.warning_ground:stick.y=1.
		elif i<192:stick.y=1.
		elif i<250:stick.x=-1.
		elif i<305:stick.x=1.
		elif i>336:stick.x=1.
		review.steer_keys(stick,i<127)
		g._process(1./30.)
		if i in [0,64,131,155,212,249,330,385]:await shot("training"+str(i))
		if not hit and g.run.paid>0:
			hit=true
			mark("beacon")
		await tree.process_frame
	review.steer_keys(Vector2.ZERO,false)
	print("FREE_FLIGHT ",g.pilot.clock," hit=",g.pilot.failed," rewards=",g.run.paid," closest=",best)
	if g.pilot.failed:
		review.check(false,"free approach")
		return
	g.photo.open()
	g.photo.chrome=false
	mark("portrait")
	for i in 131:
		var u=smoothstep(0.,1.,i/130.)
		g.photo.reach=32.-3.*u
		g.photo.yaw=-.67-1.86*u
		g.photo.pitch=.53+.14*u
		g.photo.fov=39.
		g.photo.place()
		if i in [12,79,115]:await shot("open"+str(i))
		await tree.process_frame
	g.photo.close()
