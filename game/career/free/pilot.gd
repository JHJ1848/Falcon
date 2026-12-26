extends "res://career/aviator.gd"

# Free flight has no course-relative integrator. The course supplies a spawn
# point; heading and airspeed alone determine subsequent world-space motion.
const CEILING:=1520.
var boundary_turn:=false
var stalling:=false
var autolevel:=false
var stall_speed:=0.
var _clean_stall:=0.
var _bank_limit:=0.
var _pitch_rate:=0.
var _idle_time:=0.
var _turn_gain:=0.

func setup(stage:Dictionary,levels:Array,assist:bool):
	super.setup(stage,levels,assist)
	d=500.
	actual=Course.center(d)+Vector3.UP*89.
	gamma=deg_to_rad(-2.)
	heading=Vector3(0.,sin(gamma),-cos(gamma))
	pos=Vector2(actual.x,actual.y)
	vel=Vector2(0.,speed*heading.y)
	_bank_limit=deg_to_rad([73.,71.,74.][frame_id]+.35*(levels[2]-1))
	_clean_stall=[74.,78.,69.][frame_id]-1.25*(levels[2]-1)
	stall_speed=_clean_stall
	_turn_gain=[1.72,1.68,1.74][frame_id]+.022*(levels[3]-1)

func assisted(lateral:float,vertical:float,sweep:float,boost:float)->Vector4:
	var stick=Vector2(lateral,vertical).clamp(-Vector2.ONE,Vector2.ONE)
	stick*=Vector2.ONE*.62+stick.abs()*.38
	return Vector4(stick.x,stick.y,clampf(sweep,0.,1.),clampf(boost,0.,1.))

func demo_input()->Vector4:
	# A free-flight demonstration is hands off, never a recorded racing line.
	return Vector4.ZERO

func _propulsion(dt:float,trigger:float):
	var trim=.72 if autolevel or throttle_trim<0. else throttle_trim
	var pressure=clampf((trigger-.12)/.88,0.,1.)
	burn_command=pressure>0. and not cooling and energy>0.
	if burn_command:
		_idle_time=0.
		add_energy(-dt*pressure/_duration)
		if energy<=0.:cooling=true
	else:
		# Training has no beacons. Unloaded dry flight cools the afterburner
		# faster, so levelling out between manoeuvres buys another burst.
		_idle_time+=dt
		if _idle_time>1.15:
			add_energy(dt*(.045+.04*cos(bank)*cos(gamma)))
	# Infinite practice fuel: retain actual flow, spool, nozzle and exhaust
	# simulation, but don't quietly shut down halfway through a long session.
	var fuel=engine.fuel_kg
	engine.step(dt,1. if burn_command else trim,burn_command,true)
	engine.fuel_kg=fuel
	aircraft_kg=7870.+2.*(engine.data.mass_kg+fuel)
	_burn=move_toward(_burn,pressure if burn_command else 0.,dt*3.2)
	var lever=clampf((engine.n2-.55)/.45,0.,1.)
	var dry=lerpf(58.,_cruise,lever/.72) if lever<.72 else _cruise+92.*(lever-.72)
	var target=lerpf(dry,_sprint,_burn*engine.burner)+8.*fold
	# A dive trades height for speed. Induced drag increases under load;
	# swept wings improve top speed but need a higher approach speed.
	var drag=_loss*(.16*maxf(0.,gforce*gforce-1.)+.85*absf(_pitch_rate))
	var gain=lerpf(.245,.68,_burn)
	if boundary_turn:
		# Bleed excess speed under the automatic director. Low-speed
		# recovery retains normal cruise thrust and stall behaviour.
		target=minf(target,119.)
		gain=1.15
	acceleration=clampf((target-speed)*gain-G*1.37*sin(gamma)-drag,-58. if boundary_turn else -27.,41.)
	speed=clampf(speed+acceleration*dt,42.,_sprint+36.)

func _attitude(dt:float,stick:Vector2):
	var level=autolevel or _assist or boundary_turn
	var roll_damping=5.1 if level else 2.15
	var max_bank=maxf(_bank_limit,deg_to_rad(74.5)) if boundary_turn else _bank_limit
	var target_bank=stick.x*(max_bank-.105*fold)
	var roll_speed=2.18*roll_gain*(1.-.17*fold)
	if stalling:
		target_bank*=.18
		roll_speed*=.68
	var gain=_response if absf(stick.x)>.04 else roll_damping*stability
	var demand=clampf((target_bank-bank)*gain,-roll_speed,roll_speed)
	roll_rate=lerpf(roll_rate,demand,1.-exp(-dt*15.))
	bank=clampf(bank+roll_rate*dt,-max_bank,max_bank)
	roll=bank

	# Separate entry and exit speeds prevent a low-speed oscillation. In
	# a stall the nose falls, the wings unload and steering authority decays.
	stall_speed=_clean_stall+fold*11.+15.*sin(bank)**2
	if stalling:
		if speed>stall_speed+12. and gamma<.06:stalling=false
	elif speed<stall_speed:
		stalling=true
	var authority=smoothstep(stall_speed-18.,stall_speed+30.,speed)
	var pitch_limit=deg_to_rad(54. if stick.y>0. else 50.)
	var target_gamma=stick.y*pitch_limit
	var trim_rate=1.51 if level else .44
	var pitch_gain=2.4 if absf(stick.y)>.03 else trim_rate*stability
	var max_pitch=(.42+.013*(_rates.y-25.))*(1.-.22*fold)
	max_pitch*=lerpf(.55,1.,authority)*clampf(152./speed,.69,1.15)
	if stalling:
		target_gamma=deg_to_rad(-15.+3.*minf(stick.y,0.))
		pitch_gain=2.5
		max_pitch=.55
	elif not level:
		target_gamma-=.105*sin(bank)**2
	# Integrate the climb arc still required to level the jet, plus the
	# pitch actuator lag. This also covers auto-level and boundary turns.
	if gamma>0. and actual.y>CEILING-600.:
		var headroom=CEILING-actual.y
		var rise=speed*(1.-cos(gamma))
		var delay=.21*speed*sin(gamma)
		if headroom<rise/max_pitch+delay+16.:
			target_gamma=minf(target_gamma,0.)
			pitch_gain=4.6
			max_pitch=maxf(max_pitch,minf(.92,rise/maxf(1.,headroom-delay-8.)))
	var pitch=clampf((target_gamma-gamma)*pitch_gain,-max_pitch,max_pitch)
	_pitch_rate=lerpf(_pitch_rate,pitch,1.-exp(-dt*9.))
	gamma=clampf(gamma+_pitch_rate*dt,-.94,1.)

	# Coordinated turn, compressed radius for a compact training map.
	var lateral=_turn_gain*tan(bank)*(1.-.18*fold)*authority
	lateral=clampf(lateral,-load_limit+.3,load_limit-.3)
	if stalling:lateral*=.24
	var turn=lateral*G/(speed*maxf(.66,cos(gamma)))
	yaw=wrapf(yaw+turn*dt,-PI,PI)
	heading=Vector3(sin(yaw)*cos(gamma),sin(gamma),-cos(yaw)*cos(gamma))
	var load=cos(gamma)+speed*_pitch_rate/G
	var normal_load=clampf(load/maxf(.27,cos(bank)),-1.25,load_limit)
	gforce=lerpf(gforce,normal_load,1.-exp(-dt*6.7))
	var incidence=.014+.009*gforce+.052*(1.-authority)
	alpha=lerpf(alpha,.164 if stalling else incidence,1.-exp(-dt*6.))
	aileron=move_toward(aileron,clampf(.15*roll_rate,-.34,.34),dt*1.82)
	elevator=move_toward(elevator,clampf(-.61*_pitch_rate-.015*gforce,-.32,.20),dt*1.3)
	rudder=move_toward(rudder,clampf(.23*turn-.044*roll_rate,-.21,.21),dt*1.35)

func advance(dt:float,cmd:Vector4):
	if failed or victory:return
	clock+=dt
	request=Vector4.ZERO if autolevel else cmd
	fold=move_toward(fold,request.z,dt*1.1) if frame_id==0 else 0.
	_propulsion(dt,request.w)
	_attitude(dt,Vector2(request.x,request.y))
	actual+=heading*speed*dt
	d=-actual.z
	pos=Vector2(actual.x,actual.y)
	vel=Vector2(heading.x,heading.y)*speed
