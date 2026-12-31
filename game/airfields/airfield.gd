extends Node3D
# The same wheel model drives launch, recovery and service. Flight remains on
# the game's 120 Hz clock; p.clock only advances beyond the original start.
const Site = preload("res://airfields/site_plan.gd")
const Course = preload("res://course.gd")
const Facility = preload("res://airfields/facility.gd")
enum Phase { HOLD, ROLL, CLIMB, FLIGHT, LANDING, PARKED, SERVICE }
var game
var region:int
var frame:int
var facility
var recovery=preload("res://airfields/approach.gd").new()
var phase:=Phase.FLIGHT
var enroute:=true
var expedite:=false
var guidance:=false
var waiting_exit:=false
var half:=0.
var width:=0.
var start_z:=0.
var rotate_speed:=0.
var gear:=0.
var gear_target:=0.
var flaps:=0.
var flap_target:=0.
var brake:=0.
var steering:=0.
var wheel:=0.
var compression:=0.
var hook:=0.
var time:=0.
var pitch_up:=0.
var thrust:=0.
var vr:=false
var failure:=""
var hint:=""
var hint_until:=0.
var refuel:=0.
var catapult:=false
var cable:=false
var _arrest_at:=-59.7
var impact_sink:=0.
var impact_bank:=0.
var clean:=false
var award:=0
var sortie_time:=0.
var _departure_yaw:=0.
var _fuel:=0.
var _return_trim:=0.
var _lift_time:=-99.
var _shuttle_time:=-99.
var _gear_time:=-99.
var _intro_fade:=0.
var _startup:=false
var _array:MultiMeshInstance3D
var _landing_lights:ShaderMaterial
var _impact_time:=-99.
var _skip:Dictionary
var _braking:=false
var _pedal:=0.
var _wind:=Vector3.ZERO
var _warn_at:=0.
var _arrival_fuel:=0.
var _arrival_charge:=0.
var _arrival_heat:=0.
var checked:=false
const LOCK=preload("res://sounds/feedback/latch.wav")

func build(session):
	game=session
	region=1 if game.classic else game.stage.region
	frame=game.airframe
	half=Site.half_length(region)
	start_z=112. if region==0 else half-72.
	width=16. if region==0 else 23.
	position=Site.origin(region)
	_departure_yaw=atan2(Course.axis(750.),750.)
	facility=Facility.new()
	add_child(facility)
	facility.assemble(game.valley,region,frame)
	_nav_array()
	recovery.field=self

func begin(full:bool):
	var p=game.pilot
	expedite=false
	time=0.
	_warn_at=0.
	guidance=false
	waiting_exit=false
	gear=0.
	gear_target=0.
	flaps=0.
	flap_target=0.
	brake=0.
	steering=0.
	wheel=0.
	compression=0.
	hook=0.
	thrust=.72
	pitch_up=0.
	vr=false
	failure=""
	hint=""
	hint_until=0.
	_lift_time=-99.
	_shuttle_time=-99.
	_gear_time=-99.
	_intro_fade=0.
	_startup=false
	_impact_time=-99.
	refuel=0.
	award=0
	cable=false
	catapult=false
	_braking=false
	_pedal=0.
	clean=false
	impact_sink=0.
	impact_bank=0.
	sortie_time=0.
	_fuel=p.engine.fuel_kg
	phase=Phase.FLIGHT
	enroute=true
	game.radio.reset()
	if _array:_array.hide()
	if game.demo:return
	p.systems.initialize(self)
	rotate_speed=roundf(p._clean_stall+([2.,5.,9.][region]))
	if not full:return
	_skip={"at":p.actual,"speed":p.speed,"heading":p.heading,"yaw":p.yaw,"gamma":p.gamma,"d":p.d}
	phase=Phase.HOLD
	enroute=false
	p.throttle_trim=0.
	p.engine.prime(0.)
	p.speed=0.
	p.yaw=0.
	p.gamma=0.
	p.bank=0.
	p.alpha=0.
	p.heading=Vector3.FORWARD
	p.actual=position+Vector3(0.,Site.HEIGHT[frame],start_z)
	p.burn_command=false
	thrust=0.
	flaps=.56
	flap_target=.56
	gear=1.
	gear_target=1.
	compression=Site.PARK_LOAD
	if _array:
		_array.show()
		_landing_lights.set_shader_parameter("clock",0.)
	_sync(p)
	game.radio.say("deck" if region==0 else "launch")

func fast_start():
	if phase!=Phase.HOLD or game.demo:return
	if not game.classic and game.stage.relay:
		# Advance the actual launch controller at double rate. All wheel,
		# catapult, stall, timing-line and contact tests are still live.
		expedite=true
		game.flight_input.pointer=Vector2.ZERO
		return
	var p=game.pilot
	p.actual=_skip.at
	p.speed=_skip.speed
	p.yaw=_skip.yaw
	p.gamma=_skip.gamma
	p.heading=_skip.heading
	p.throttle_trim=-1.
	p.engine.prime(.72)
	_sync(p)
	begin(false)
	game.flight_input.pointer=Vector2.ZERO
	game.route_started()

func tip(message:String,duration:=2.):
	hint=message
	hint_until=time+duration

func on_ground()->bool:
	return phase in [Phase.HOLD,Phase.ROLL,Phase.LANDING,Phase.PARKED,Phase.SERVICE]

func deck_height(at:Vector3)->float:
	var q:=at-position
	if absf(q.x)<width and q.z>=-half and q.z<=(162. if region==0 else half):return position.y
	return game.valley.ground_y(at)

func landing_target()->Vector3:
	return position+Vector3(0.,Site.HEIGHT[frame],-102. if region==0 else -half+145.)

func can_return()->bool:
	return not game.classic and not game.demo and not game.pilot.navigating and Profile.operation in [-1,3]

func set_guidance(on:bool):
	if not can_return() or phase!=Phase.FLIGHT:return
	waiting_exit=on and recovery.in_passage(game.pilot.actual)
	if waiting_exit:
		tip("保持直飞    出洞后引导返航",4.)
		return
	guidance=on
	if on:
		hint_until=0.
		_return_trim=game.pilot.throttle_trim
		recovery.begin()
		game.flight_input.pointer=Vector2.ZERO
		game.radio.say("inbound" if Profile.operation<0 else "divert")
	else:
		game.pilot.throttle_trim=_return_trim
		tip("进近引导关闭")

func command(key:int)->bool:
	if game.demo:return false
	var p=game.pilot
	match key:
		KEY_ENTER,KEY_KP_ENTER:
			if phase!=Phase.HOLD:return false
			fast_start()
		KEY_U:
			if phase!=Phase.PARKED or Profile.operation>=0:return false
			phase=Phase.SERVICE
			_arrival_fuel=p.engine.fuel_kg
			_arrival_charge=p.energy
			_arrival_heat=p.systems.heat
			refuel=0.
			checked=false
			hint_until=0.
		KEY_I:
			if not can_return() or phase!=Phase.FLIGHT:return false
			if p.systems.trick>=0:tip("先退出特技")
			else:set_guidance(not (guidance or waiting_exit))
		KEY_L,KEY_N:
			if phase!=Phase.FLIGHT:return false
			if key==KEY_L:
				gear_target=1.-gear_target
			else:flap_target=1.-flap_target
			if guidance:recovery.override(key)
		KEY_1,KEY_2,KEY_3,KEY_4:
			if phase!=Phase.FLIGHT or p.navigating or guidance or waiting_exit:return false
			p.systems.initiate(p,key-KEY_1)
		_:return false
	return true

func _sync(p):
	p.d=-p.actual.z
	p.pos=Vector2(p.actual.x,p.actual.y)
	p.vel=Vector2(p.heading.x,p.heading.y)*p.speed
	p.roll=p.bank

func _ground_power(p,dt:float,demand:float,braked:bool):
	p.spool(dt,demand,braked)
	p.systems.update_thermal(p,dt)
	thrust=clampf((p.engine.n1-.25)/.75,0.,1.)

func _wheels(p,dt:float,weight:float):
	var distance:float=p.speed*dt
	wheel+=distance/Site.RADIUS[frame]
	var joint:float=sin((p.actual.z-position.z)*TAU/(5. if region==0 else 6.))
	var speed_weight:=smoothstep(2.,70.,p.speed)
	var pulse:=exp(-pow((joint-.97)*13.,2.))*.092*speed_weight
	var decel:=.12*brake*speed_weight
	var depth:=Site.PARK_LOAD*weight+decel+pulse+.32*exp(-maxf(0.,time-_impact_time)*4.)*cos((time-_impact_time)*19.)
	compression=lerpf(compression,clampf(depth,0.,1.),1.-exp(-dt*28.))
	var raised:float=(Site.PARK_LOAD-compression)*Site.TRAVEL[frame]+Site.MAIN_Z[frame]*sin(pitch_up)
	raised-=(Site.HEIGHT[frame]-Site.RADIUS[frame])*(1.-cos(pitch_up))
	p.actual.y=position.y+Site.HEIGHT[frame]+raised
	p.alpha=pitch_up
	p.elevator=move_toward(p.elevator,-pitch_up*1.6,dt*.85)
	p.rudder=steering*.16
	p.aileron=move_toward(p.aileron,0.,dt)
	p.bank=move_toward(p.bank,0.,dt*1.8)
	p.gforce=1.+pulse
	_sync(p)

func _roll(p,dt:float,cmd:Vector4):
	var demand:=cmd.w if not _braking else 0.
	_ground_power(p,dt,demand,_braking)
	demand=p.engine.demand
	if region==0:
		if demand>.62 and thrust>.91 and not catapult:
			_shuttle_time=time
			game.radio.effect("catapult",1.-.035*frame)
			catapult=true
			phase=Phase.ROLL
	elif thrust>.26 and demand>.15:
		phase=Phase.ROLL
	if phase==Phase.HOLD:
		p.acceleration=0.
		_wheels(p,dt,1.)
		return
	var friction:float=.008*p.speed+1.08+15.8*brake
	var drive:float=p.specific_thrust()*(.945 if region==2 else 1.)
	if catapult:
		# A committed shuttle cannot be cancelled by lifting the finger.
		# It adds finite work over the track and releases at the bow.
		var travel:float=start_z-(p.actual.z-position.z)
		drive+=8.4*(1.-smoothstep(199.,215.,travel))
		friction=.4
	var prior:float=p.speed
	p.speed=maxf(0.,p.speed+dt*(drive-friction-.00014*p.speed*p.speed))
	p.acceleration=(p.speed-prior)/dt
	var assist:bool=p.computer.enabled or expedite
	var side:float=p.actual.x-position.x
	steering=move_toward(steering,cmd.x,dt*3.) if region!=0 else 0.
	var turn:=steering*(.147 if not assist else .04)-side*(.013 if assist else .004)
	p.yaw=lerpf(p.yaw,clampf(turn,-.20,.20),1.-exp(-dt*3.4))
	p.heading=Vector3(sin(p.yaw),0.,-cos(p.yaw))
	p.actual+=p.heading*p.speed*dt
	var left:float=p.actual.z-position.z+half
	if p.speed>=rotate_speed and not vr:
		vr=true
		game.radio.say("rotate",true)
	if p.speed<rotate_speed-6.:vr=false
	var pull:=maxf(0.,cmd.y)
	var pitch:=.19*sqrt(pull) if vr else 0.
	pitch_up=move_toward(pitch_up,pitch,dt*(.37 if region==0 else .248))
	var lift:float=(p.speed/rotate_speed)**2*(.37+.21*flaps+6.15*pitch_up)
	_wheels(p,dt,1.-clampf(lift,0.,1.))
	if absf(side)>width-2.45 or left<5.:
		_fail("冲出跑道" if region!=0 else "未能离舰")
		return
	if vr and p.speed>=rotate_speed and lift>=1. and pitch_up>.066 and (region!=0 or p.actual.z-position.z<=-93.):
		phase=Phase.CLIMB
		_lift_time=time
		p.gamma=pitch_up*.74
		p.alpha=pitch_up-p.gamma
		p.heading=Vector3(sin(p.yaw)*cos(p.gamma),sin(p.gamma),-cos(p.yaw)*cos(p.gamma))
		_sync(p)
		game.controller.tone=.52
	elif p.speed<.01 and demand<.1 and not catapult:
		phase=Phase.HOLD
		p.acceleration=0.

func _climb(p,dt:float,cmd:Vector4):
	var age:=time-_lift_time
	p._propulsion(dt,0. if _braking else cmd.w)
	p.systems.update_thermal(p,dt)
	p.check_stall()
	thrust=clampf((p.engine.n1-.25)/.75,0.,1.)
	var goal:=Course.guide(0.)
	# The runway is outside the timed section. Blend into the very first
	# course tangent without moving the aircraft at the timing line.
	var forward:Vector3=(Course.guide(8.)-goal).normalized()
	var far:float=maxf(0.,p.actual.z)
	var lead:=clampf(far,45.,180.)
	var assist:bool=p.computer.enabled or expedite
	var dest_y:float=goal.y+(48. if not p.navigating else 0.)
	var slope:=clampf((dest_y-p.actual.y)/lead,-.12,.14)
	var offset:=clampf((goal.x-p.actual.x)/lead,-.27,.27)
	var blend:=1.-smoothstep(0.,85.,far) if p.navigating else 0.
	var pitch:float=lerpf(slope,asin(forward.y),blend)
	var heading:float=lerpf(offset,atan2(forward.x,-forward.z),blend)
	if not p.navigating:heading=lerpf(heading,_departure_yaw,1.-smoothstep(0.,253.,far))
	if assist:
		pitch+=cmd.y*.061*minf(1.,far/200.)
		heading+=cmd.x*.073*minf(1.,far/200.)
	else:
		pitch=cmd.y*.52
		heading=p.yaw+cmd.x*.6
	var clearance:float=p.actual.y-position.y-Site.HEIGHT[frame]
	if age<.82:
		pitch=maxf(pitch,.094+cmd.y*.05)
	elif assist and clearance<3.5:pitch=maxf(pitch,.04)
	if p.stalling:
		pitch=deg_to_rad(-15.)
		game.radio.say("stall",false,6.)
	var turn:=clampf(wrapf(heading-p.yaw,-PI,PI)*2.9,-.46,.46)
	p.yaw=wrapf(p.yaw+turn*dt,-PI,PI)
	var prior:float=p.gamma
	p.gamma=move_toward(p.gamma,pitch,dt*(.55 if p.stalling else .38))
	p._pitch_rate=(p.gamma-prior)/dt
	p.alpha=lerpf(p.alpha,.035,1.-exp(-dt*4.))
	var bank_before:float=p.bank
	p.bank=move_toward(p.bank,turn*1.23,dt*1.4)
	p.roll_rate=(p.bank-bank_before)/dt
	p.elevator=lerpf(p.elevator,-.05,1.-exp(-dt*3.))
	p.heading=Vector3(sin(p.yaw)*cos(p.gamma),sin(p.gamma),-cos(p.yaw)*cos(p.gamma))
	p.gforce=1.+.74*exp(-age*3.4)-.28*exp(-pow((age-.49)*4.,2.))
	p.actual+=p.heading*p.speed*dt
	p.actual+=_wind*dt*(.13 if assist else .6)*smoothstep(0.,2.,age)
	if clearance>4. and gear_target>0.:
		gear_target=0.
		_gear_time=time
		flap_target=0.
		game.radio.say("climb")
		game.radio.effect("retract",1.+.07*frame)
	_sync(p)
	if p.actual.y<=deck_height(p.actual)+1. or far>position.z+half+40.:
		_fail("爬升不足")
		return
	if p.actual.z>0.:return
	enroute=true
	expedite=false
	phase=Phase.FLIGHT
	p.clock=0.
	game.route_started()

func _fail(reason:String):
	failure=reason
	game.pilot.failed=true
	# A runway excursion is a failed sortie, not an invented portal collision.
	game.pilot.missed=true

func _actuators(p,dt:float):
	var pressure:=.52 if p.systems.hydraulics else 1.
	gear=move_toward(gear,gear_target,dt*.54*pressure)
	flaps=move_toward(flaps,flap_target,dt*.72*pressure)
	hook=move_toward(hook,1. if region==0 and enroute and gear_target>.5 else 0.,dt*1.03)
	if not on_ground():compression=move_toward(compression,0.,dt*3.6)
	var automatic:=phase==Phase.LANDING and (not Profile.advanced or cable)
	brake=move_toward(brake,1. if automatic else _pedal,dt*3.6)
	if phase==Phase.FLIGHT:thrust=clampf((p.engine.n1-.25)/.75,0.,1.)

# True consumes the fixed step. No scoring, skill costs, checkpoint probes
# or ghost samples can run before the player physically crosses z=0.
func before_step(dt:float,cmd:Vector4)->bool:
	if game.demo:return false
	var digital:bool=game.flight_input.touch_brake or Input.is_key_pressed(KEY_CTRL)
	_pedal=0. if catapult else (1. if digital else game.controller.brake())
	_braking=_pedal>0.
	game.pilot.retard=_pedal if phase==Phase.FLIGHT and not guidance and not digital else 0.
	if expedite and not enroute:
		if absf(cmd.y)>.6 or absf(cmd.x)>.6 or _braking:
			expedite=false
		else:
			cmd.w=1.
			if phase!=Phase.CLIMB:cmd.y=.91
			_step(dt,cmd)
			if not enroute and not game.pilot.failed:_step(dt,cmd)
			return true
	return _step(dt,cmd)

func _step(dt:float,cmd:Vector4)->bool:
	time+=dt
	var p=game.pilot
	_actuators(p,dt)
	p.request=cmd
	if enroute:sortie_time+=dt
	if waiting_exit and not p.failed and not recovery.in_passage(p.actual):set_guidance(true)
	match phase:
		Phase.HOLD,Phase.ROLL:_roll(p,dt,cmd)
		Phase.CLIMB:
			catapult=false
			_climb(p,dt,cmd)
			# Sweep the airframe once outside the cleared takeoff corridor.
			if not p.failed and not game.classic and absf(p.actual.x-position.x)>12.:
				game._pose_shell(false)
				if game.contact.touches_world(p,game.valley):p.failed=true
		Phase.LANDING:_rollout(p,dt,cmd)
		Phase.PARKED,Phase.SERVICE:
			_ground_power(p,dt,0.,true)
			_wheels(p,dt,1.)
			if phase==Phase.SERVICE:
				_service(p,dt)
		_:return false
	return true

# All five indicators use the simulation clock. Top off the tank through
# dispatch so the idling engines cannot invalidate the final inspection.
func _service(p,dt:float):
	refuel=minf(1.,refuel+dt/3.5)
	p.engine.fuel_kg=lerpf(_arrival_fuel,_fuel,smoothstep(0.,.59,refuel))
	p.energy=maxf(p.energy,lerpf(_arrival_charge,1.,smoothstep(.21,.74,refuel)))
	var sys=p.systems
	sys.service(refuel,_arrival_heat)
	if not checked and refuel>=.88:
		checked=sys.undamaged() and not sys.thermal_lock and sys.heat<.01 and p.energy>=.999 and p.engine.fuel_kg>=_fuel*.999
		if checked:
			game.radio.say("supply")
			ScoreAudio.depart(LOCK,-11.)
	if refuel>=1. and checked:
		phase=Phase.PARKED
		game.call_deferred("rearm")

func check_landing(p,dt:float):
	if game.demo or p.failed or phase!=Phase.FLIGHT:return
	var q:Vector3=p.actual-position
	if absf(q.x)>width+1. or q.z< -half or q.z>(162. if region==0 else half):return
	if q.y>Site.HEIGHT[frame]+(Site.PARK_LOAD*Site.TRAVEL[frame]) or p.heading.y>.025:return
	if not can_return():
		_fail("触及跑道")
		return
	impact_sink=absf(p.speed*p.heading.y)
	impact_bank=absf(p.bank)
	if gear<.96:_fail("起落架未锁定")
	elif absf(q.x)>width-3. or p.heading.z<.96:_fail("未对正跑道")
	elif p.speed>107. or p.speed<43.:_fail("接地速度超限")
	elif impact_sink>7.4 or impact_bank>deg_to_rad(15.):_fail("接地冲击过大")
	elif region==0 and (q.z> -39.7 or hook<.94):_fail("错过阻拦索")
	elif q.z>half-88.:_fail("剩余跑道不足")
	if p.failed:return
	phase=Phase.LANDING
	_arrest_at=-59.7 if q.z<=-59.7 else (-49.7 if q.z<=-49.7 else -39.7)
	guidance=false
	waiting_exit=false
	_impact_time=time
	clean=impact_sink<=2.6 and impact_bank<=deg_to_rad(5.) and p.systems.undamaged()
	if impact_sink>4.8:p.systems.damage_strut()
	pitch_up=clampf(p.alpha+p.gamma,0.,.124)
	p.gamma=0.
	p.stalling=false
	p.roll_rate=0.
	game.radio.impact.play()
	game.controller.tone=.73
	_wheels(p,dt,1.)

func _rollout(p,dt:float,cmd:Vector4):
	p.clock+=dt
	_ground_power(p,dt,0.,true)
	var q:Vector3=p.actual-position
	if region==0 and q.z>=_arrest_at:cable=true
	var stop:=23. if cable else (1.74+10.8*brake+minf(2.1,p.speed*.026))
	if p.systems.strut:stop*=.79
	p.acceleration=-stop
	p.speed=maxf(0.,p.speed-stop*dt)
	steering=move_toward(steering,cmd.x,dt*3.6)
	var target:float=PI+clampf(q.x*.021-steering*.043,-.13,.13)
	p.yaw=lerp_angle(p.yaw,target,1.-exp(-dt*3.))
	p.heading=Vector3(sin(p.yaw),0.,-cos(p.yaw))
	p.actual+=p.heading*p.speed*dt
	pitch_up=move_toward(pitch_up,0.,dt*.12)
	_wheels(p,dt,1.)
	if absf(q.x)>width-2.45 or q.z>half-7.:
		_fail("着陆冲出跑道")
		return
	if p.speed>0.:return
	phase=Phase.PARKED
	p.acceleration=0.
	p.heading=Vector3.BACK
	p.yaw=PI
	game.radio.say("landed")
	if Profile.operation==3:game.operation.landed(impact_sink,impact_bank)
	elif Profile.operation<0:
		var paid:Dictionary=Profile.record_landing(game.run.uid,region,game.run.traveled,p.clock,clean)
		award=paid.get("reward",0)
		game.run.paid+=award

func advance(dt:float):
	var p=game.pilot
	if _array and _array.visible:
		if enroute or p.failed:_array.hide()
		else:_landing_lights.set_shader_parameter("clock",time)
	if not enroute and not _startup and time>.035:
		_startup=true
		game.radio.effect("boot",1.+.04*region)
	if expedite or phase!=Phase.HOLD or thrust>.06 or Profile.still or p.request.w>.1:
		_intro_fade=minf(1.,_intro_fade+dt*3.85)
	if game.expedition:
		game.expedition.advance(dt)
		_wind=game.expedition.wind
	else:
		_wind=[Vector3(4.9,.08,-4.2),Vector3(2.3,.1,-2.6),Vector3(-5.2,.14,-3.8)][region]
		_wind.x+=sin(time*.39)*1.31
	if phase==Phase.FLIGHT and not guidance and not game.demo and not p.failed and not p.victory and time>=_warn_at:
		_warn_at=time+.10
		if p.systems.trick<0 and p.heading.y<-.035 and gear<.1:
			var ahead:Vector3=p.actual+p.heading*p.speed*.91
			if ahead.y<deck_height(ahead)+3.8:game.radio.say("pull",false,5.5)
	facility.animate(dt,_wind,thrust,p.actual-position)
	game.radio.advance(dt,p.speed if on_ground() and not p.failed else 0.,brake)

func pose():
	game.gear_model.pose(gear,compression,wheel,brake,flaps,steering)
	game.gear_model.hook(hook)


func camera():
	var p=game.pilot
	var cam:Camera3D=game.cam
	var elapsed:=time-_lift_time
	if p.systems.trick>=0:
		if game.viewmode==4:cam.basis=game.ship.basis*Basis(Vector3.RIGHT,-.051)
		elif game.viewmode==0 and p.systems.trick==1:
			var b:Basis=p.systems.body
			cam.position=p.actual+b*Vector3(1.,8.,37.)
			cam.look_at(p.actual+b*Vector3(0.,5.3,-2.),b.y)
		return
	var blend:=1. if phase!=Phase.FLIGHT else 1.-smoothstep(0.,2.6,elapsed)
	if phase==Phase.CLIMB:blend=1.-smoothstep(1.,3.4,elapsed)
	if blend<=0.:return
	var v:=smoothstep(0.,140.,p.speed)
	var lift:=smoothstep(0.,1.44,elapsed) if phase==Phase.CLIMB else 0.
	var shaking:=Profile.shake and on_ground()
	var hop:=exp(-maxf(0.,time-_impact_time)*4.2)*sin((time-_impact_time)*21.)
	var rumble:=Vector3(sin(time*63.),cos(time*81.)+sin(p.actual.z*1.034),cos(time*77.))
	rumble*=.012*thrust+.065*v if shaking else 0.
	var axes:Basis=game.flight_axes()
	var strike:=maxf(0.,time-_shuttle_time)
	var punch:=exp(-strike*5.)*float(Profile.shake)
	rumble.z+=.55*punch*cos(23.*strike)
	if game.viewmode==4:
		cam.position+=axes*rumble*.22
		cam.rotate_object_local(Vector3.RIGHT,pitch_up*.69 if on_ground() else 0.)
		cam.fov+=v*2.2*blend
	elif game.viewmode==0 and phase!=Phase.FLIGHT:
		# Offset at rest, pull back down the centreline with acceleration.
		# Follow with a small vertical lag as the struts unload.
		var onset:=smoothstep(0.,78.,p.speed)
		var distance:=lerpf(25. if frame!=2 else 29.,36.,onset)
		var arm:=Vector3(3.32*(1.-onset),4.41+onset*1.94,distance)
		arm.y+=lift*.89-.88*exp(-pow((elapsed-.5)*3.5,2.))
		if Profile.shake:arm.y+=hop*.43
		var eye:Vector3=p.actual+axes*(arm+rumble)
		eye.y=maxf(eye.y,deck_height(eye)+1.16)
		var target:Vector3=p.actual+axes*Vector3(0.,1.71+onset*2.68,-4.)
		var lens_angle:=54.4+onset*8.2+thrust*2.5+lift*1.8+punch*5.4
		if not Profile.still and not expedite and not game.classic:
			var opening:=(1.-_intro_fade)*(1.-smoothstep(1.66,2.48,time))
			if opening>0.:
				# Three different approach directions; throttle breaks the
				# move immediately and never waits for a title or a timer.
				var outer:Vector3=[Vector3(-28.,15.,39.),Vector3(21.,13.,47.),Vector3(-19.,10.,43.)][region]
				var inwards:=smoothstep(.19,1.27,time)
				var close:=Vector3(-2.49 if region!=1 else 2.49,1.04,11.35+frame*.44)
				var inspect:=outer.lerp(close,inwards)
				var align:=Vector3(0.,.45,2.19).lerp(Vector3(-1.4 if region!=1 else 1.4,.25,5.21),inwards)
				eye=eye.lerp(p.actual+axes*inspect,opening)
				target=target.lerp(p.actual+axes*align,opening)
				lens_angle=lerpf(lens_angle,43.-inwards*6.,opening)
			if phase==Phase.CLIMB and p.computer.enabled:
				var age:=time-_gear_time
				var capture:=smoothstep(.01,.44,age)*(1.-smoothstep(.66,1.43,age))
				capture*=1.-smoothstep(.1,.6,Vector2(p.request.x,p.request.y).length())
				var s:=1. if region==0 else -1.
				eye=eye.lerp(p.actual+axes*Vector3(6.3*s,-2.41,9.37),capture)
				target=target.lerp(p.actual+axes*Vector3(.97*s,-.64,.77),capture)
				lens_angle=lerpf(lens_angle,40.,capture)
			eye.y=maxf(eye.y,deck_height(eye)+.79)
		var view:=Basis.looking_at((target-eye).normalized(),Vector3.UP)
		cam.position=cam.position.lerp(eye,blend)
		cam.basis=cam.basis.slerp(view,blend)
		cam.fov=lerpf(cam.fov,lens_angle,blend)
	else:cam.position.y=maxf(cam.position.y,deck_height(cam.position)+.28)

func _nav_array():
	# Recessed parallel sequencing strips. Per-instance coordinates keep
	# both sides in lockstep over an actual launch, including fast start.
	var total:int=[20,36,44][region]
	var pitch:float=(start_z+half-12.)/(total-1.)
	var lateral:float=[3.18,8.06,8.06][region]
	var lamp:=CylinderMesh.new()
	lamp.top_radius=.094
	lamp.bottom_radius=.126
	lamp.height=.025
	lamp.radial_segments=10
	lamp.rings=0
	var lights:=MultiMesh.new()
	lights.transform_format=MultiMesh.TRANSFORM_3D
	lights.use_custom_data=true
	lights.mesh=lamp
	lights.instance_count=2*total
	for k in total:
		for side in 2:
			var offset:=Vector3(lateral*(2*side-1),.027,start_z-k*pitch)
			var xform:=Transform3D(Basis.from_scale(Vector3(1.,1.,2.12)),offset)
			lights.set_instance_transform(k*2+side,xform)
			lights.set_instance_custom_data(k*2+side,Color(float(k)/(total-1.),float(k>total-4),float(region==2),1.))
	_landing_lights=ShaderMaterial.new()
	_landing_lights.shader=preload("res://airfields/launch_lights.gdshader")
	_array=MultiMeshInstance3D.new()
	_array.name="RunwaySequencer"
	_array.multimesh=lights
	_array.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_array.material_override=_landing_lights
	_array.hide()
	add_child(_array)
