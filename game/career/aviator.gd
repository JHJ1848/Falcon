extends "res://pilot.gd"

# Shared performance, skills and engine. Only the explicit demonstration
# uses this script's prerecorded course and two-axis tracking controller.
var energy:=1.
var relay_free:=false
var relay_cost:=1.
var cooling:=false
var perfect:=0
var missed:=false
var _in_gate:=false
var _cruise:=145.
var _sprint:=209.
var _duration:=5.5
var _rates:=Vector2(39.,25.)
var _response:=5.6
var _brake:=8.
var _loss:=1.
var _burn:=0.
var _guidance:=1.
var fuel_ratio:=1.

func setup(_stage:Dictionary,levels:Array):
	# Engine, fin, wing, structure, canopy, sensors, tank and skin in
	# catalog order. Trim speeds are calibrated per equipped airframe.
	_cruise=[145.,149.,142.][frame_id]+(levels[0]-1)*.95+(levels[7]-1)*1.3
	_sprint=preload("res://fleet/design.gd").sprint(frame_id,levels)
	_duration=[5.5,5.1,6.35][frame_id]+.34*(levels[6]-1)
	_rates=Vector2([39.,36.,42.][frame_id]+(levels[2]-1)*.85,25.+.85*(levels[3]-1))
	_response=[5.9,5.35,6.45][frame_id]*roll_gain
	_brake=[8.5,8.,8.15][frame_id]*stability
	_loss=1.-(levels[3]-1)*.07
	_guidance=1.+.05*(levels[4]-1)+.025*(levels[5]-1)
	actual=Course.center(0.)
	heading=Course.direction(0.)
	speed=_cruise
	engine.prime(.72)

static func beacon_radius(stage_id:int,sensor_level:int)->float:
	return (6.5 if stage_id==0 else 5.)+.30*(sensor_level-1)

func add_energy(amount:float):
	energy=clampf(energy+amount,0.,1.)
	if energy>=.2:cooling=false

func max_rates()->Vector2:
	return _rates*Vector2(1.-.23*fold,1.-.16*fold)*skills.vector_gain()

func demo_input()->Vector4:
	# The demonstration follows the prerecorded guide at cruise or reheat.
	var lead=.21
	var target=Course.guide_offset(d+speed*lead)
	var command=((target-pos)/lead-vel*.45)/max_rates()
	command=command.clamp(Vector2(-1.,-1.),Vector2.ONE)
	var sweep=1. if frame_id==0 and passed<Course.GATES.size() and Course.GATES[passed]-d<315. else 0.
	return Vector4(command.x,command.y,sweep,1.)

func _drive(dt:float,trigger:float,lever:float,ramp:float,reheat_enabled:=true,draw:=1.):
	skills.tick(dt)
	if skills.active==Abilities.RECYCLE:add_energy(.17*dt)
	var surge:bool=reheat_enabled and skills.extra_speed()>0.
	var pressure=clampf((trigger-.12)/.88,0.,1.)
	if skills.active==Abilities.BRAKE:
		pressure=0.
		lever=.26
	elif surge:pressure=1.
	burn_command=surge or (reheat_enabled and pressure>0. and (relay_free or (not cooling and energy>0.)))
	if burn_command and not surge and not relay_free:
		add_energy(-dt*draw*pressure/_duration*relay_cost*(.32 if skills.active==Abilities.ECONOMY else 1.))
		if energy<=0.:cooling=true
	engine.step(dt,1. if burn_command else lever,burn_command,true,fuel_ratio*skills.fuel_ratio(),1.+skills.extra_speed()*.012)
	_burn=move_toward(_burn,pressure if burn_command else 0.,dt*ramp)

func _power(dt:float,trigger:float):
	var lever=.72 if throttle_trim<0. else throttle_trim
	_drive(dt,trigger,lever,3.6)
	aircraft_kg=7870.+2.*(engine.data.mass_kg+engine.fuel_kg)
	var trim=_cruise+(lever-.72)*49.
	var target=lerpf(trim,_sprint+skills.extra_speed(),_burn)+fold*7.5
	var braking:bool=skills.active==Abilities.BRAKE
	if braking:target=_cruise*.65
	target-=(_loss*6.*absf(bank)+15.*gamma)
	var last=speed
	var rate=63.+skills.extra_speed()*1.75 if target>speed else (83. if braking else 39.)
	speed=move_toward(speed,target,dt*rate)
	acceleration=(speed-last)/dt

func _rate(dt:float,value:float,target:float)->float:
	var gain=_brake if absf(target)<absf(value) or value*target<0. else _response
	return lerpf(value,target,1.-exp(-gain*skills.vector_gain()*dt))

func _steer(dt:float,stick:Vector2):
	var target=stick*max_rates()
	# Taper outward commands before the limit. Inward controls remain live
	# right up to the edge. There is no artificial floor over real terrain.
	if target.x*pos.x>0.:target.x*=1.-smoothstep(39.,52.,absf(pos.x))
	if target.y>0.:target.y*=1.-smoothstep(30.,40.,pos.y)
	vel.x=_rate(dt,vel.x,target.x)
	vel.y=_rate(dt,vel.y,target.y)
	pos+=vel*dt
	pos.x=clampf(pos.x,-52.,52.)
	pos.y=minf(pos.y,40.)

func _pose(dt:float,previous:Vector3):
	heading=(actual-previous).normalized()
	var previous_yaw=yaw
	yaw=atan2(heading.x,-heading.z)
	gamma=asin(heading.y)
	# Combine local steering with the bank required by the valley bend.
	var arc=Course.direction(d+30.).x-Course.direction(d-30.).x
	# Ease the roll envelope as the tips approach the deck. This still
	# permits a deliberate wing strike and does not change steering rates.
	var envelope=lerpf(.31,.91,smoothstep(7.,16.,pos.y+26.))
	var demand=clampf(.74*vel.x/_rates.x+clampf(arc*speed*speed/2440.,-.46,.46),-envelope,envelope)
	var prior=bank
	bank=move_toward(bank,demand,minf(2.65*roll_gain,9.*absf(demand-bank))*dt)
	roll_rate=(bank-prior)/dt
	roll=bank
	var load=1.+2.8*absf(bank)+.73*absf(roll_rate)+vel.y*.041
	gforce=lerpf(gforce,clampf(load,-.19,load_limit),1.-exp(-dt*8.))
	alpha=.014+.007*gforce
	aileron=move_toward(aileron,clampf(.14*roll_rate,-.32,.32),1.95*dt)
	elevator=move_toward(elevator,clampf(-.037*(gforce-1.)-gamma*.62,-.31,.21),1.2*dt)
	rudder=move_toward(rudder,clampf((yaw-previous_yaw)*.15/dt-.05*roll_rate,-.2,.2),1.5*dt)

func _portal(previous:Vector3):
	if passed>=Course.GATES.size() or Course.GATES[passed]-d>24.:return
	var axes=Course.gate_axis(passed)
	var center=Course.gate_center(passed)
	var to_plane=axes.z.dot(actual-center)
	if _in_gate:
		if to_plane < -12.:
			if events[-1].perfect:perfect+=1
			passed+=1
			_in_gate=false
		return
	if to_plane>0.:return
	var before=axes.z.dot(previous-center)
	var at_gate=previous.lerp(actual,clampf(before/maxf(.001,before-to_plane),0.,1.))
	var local=axes.transposed()*(at_gate-center)
	var half_width=Course.gate_width(passed,frame_id)
	var half_height=Course.gate_height(passed)
	var span:float=Course.SPANS[frame_id]
	if frame_id==0:span=2.67+5.23*cos(fold*.579)-3.55*sin(fold*.579)
	var projection=Vector2(span*cos(bank)+.42*absf(sin(bank)),maxf(1.45,span*absf(sin(bank))+.35))
	var side=half_width-absf(local.x)-projection.x
	var vertical=half_height-absf(local.y)-projection.y
	var clearance=minf(side,vertical)
	var clean=clearance>0.
	var precise=clean and Vector2(local.x,local.y).length()<=3.5
	events.append({"gate":passed+1,"time":clock,"clearance":clearance,
		"fold":fold,"ok":clean,"perfect":precise})
	if not clean:
		failed=true
		hit_gate=passed
		var near_x=absf(local.x)-projection.x
		var post=near_x<=half_width+Course.POST_WIDTH and absf(local.x)+projection.x>=half_width and local.y-projection.y<=half_height+Course.POST_TOP
		var beam=near_x<=half_width and absf(local.y)-projection.y<=half_height+Course.BEAM_HEIGHT
		missed=not (post or beam)
		return
	# The centre crossed. Keep sampling the same frame until the tail clears.
	_in_gate=true

func advance(dt:float,cmd:Vector4):
	if failed or victory:return
	clock+=dt
	request=cmd
	fold=move_toward(fold,clampf(cmd.z,0.,1.),dt*1.1) if frame_id==0 else 0.
	_power(dt,cmd.w)
	_steer(dt,Vector2(cmd.x,cmd.y))
	var previous=actual
	d+=speed*dt
	actual=Course.center(d)+Vector3(pos.x,pos.y,0.)
	_pose(dt,previous)
	_portal(previous)
	if d>=Course.END and not failed:victory=passed==Course.GATES.size()
