extends "res://career/aviator.gd"

# Player flight always uses one world-space integrator, even during a handoff.
var systems=preload("res://systems/handling.gd").new()
var computer=preload("res://systems/avionics.gd").new()
var destination:=Vector3.ZERO
var start_range:=0.
var gates_seen:=0
var stalling:=false
var stall_speed:=0.
var _clean_stall:=0.
var _bank_limit:=0.
var _pitch_rate:=0.
var _idle_time:=0.
var _turn_gain:=0.
var relay_speed:=0.
var relay_drive_installed:=false
var gust_factor:=1.
var tuned:=false
var vector_impulse:=0.
var morph:=0.
var peak_speed:=0.

func setup(stage:Dictionary,levels:Array):
	super.setup(stage,levels)
	navigating=not stage.get("free",false)
	d=0. if navigating else 500.
	actual=Course.center(d)+Vector3.UP*89.
	gamma=0.
	yaw=0.
	if navigating:
		destination=Course.finish()
		if computer.enabled:actual=Course.guide(0.)
		start_range=actual.distance_to(destination)
		var toward:=Course.guide(5.)-actual if computer.enabled else destination-actual
		yaw=atan2(toward.x,-toward.z)
		if computer.enabled:gamma=asin(toward.normalized().y)
	heading=Vector3(sin(yaw)*cos(gamma),sin(gamma),-cos(yaw)*cos(gamma))
	pos=Vector2(actual.x,actual.y)
	vel=Vector2(heading.x,heading.y)*speed
	_bank_limit=deg_to_rad([73.,71.,74.][frame_id]+.35*(levels[2]-1))
	_clean_stall=[74.,78.,69.][frame_id]-1.25*(levels[2]-1)
	stall_speed=_clean_stall
	_turn_gain=[1.72,1.68,1.74][frame_id]+.022*(levels[3]-1)
	Profile.logbook.apply_handling(self)
	if not tuned and not kit.is_empty():
		tuned=true
		_sprint+=kit.speed
		_duration*=1.+kit.capacity*.01
		_loss*=maxf(.51,1.-kit.loss*.01)
		roll_gain*=1.+kit.roll*.01
		_response*=1.+kit.roll*.01
		_turn_gain*=1.+kit.steer*.01
		_rates.y+=kit.steer*.17
		_clean_stall-=maxi(0,levels[2]-5)*3.+kit.sys_morph*.31
		_guidance*=1.+kit.scan*.00022
		gust_factor=clampf(1.-kit.wind*.01,.12,1.)
		computer.relay_authority=1.+kit.steer*.01
		computer.scan_range=kit.scan
		skills.reset_factor*=maxf(.50,1.-kit.reset*.01)
		skills.vector_bonus=kit.vector*.01
		skills.extra_charge=kit.lv_vector>=6
		endurance.install(self)

func assisted(lateral:float,vertical:float,sweep:float,boost:float)->Vector4:
	# Guidance is applied once inside the fixed-step attitude update.
	return Vector4(lateral,vertical,sweep,boost)

func roll_limit()->float:
	return 2.18*roll_gain*(1.-.17*fold)*skills.vector_gain()

func pitch_limit()->float:
	return (.42+.013*(_rates.y-25.))*(1.-.22*fold)*skills.vector_gain()

func bank_response()->float:
	return 4.3*stability*(1.23 if tuned and kit.stages[1]>=6 else 1.)*(1.27 if skills.active==Abilities.ECONOMY else 1.)

func _propulsion(dt:float,trigger:float):
	var trim=.72 if throttle_trim<0. else throttle_trim
	fuel_ratio=endurance.ratio(self,dt)
	if systems.thermal_lock:trim=minf(trim,.67)
	_drive(dt,trigger,trim,3.2,not systems.thermal_lock and engine.fuel_kg>0.)
	endurance.update(self,dt)
	if skills.active==Abilities.ECONOMY and not burn_command and absf(bank)<.42 and absf(gamma)<.16:
		add_energy(.115*dt)
	if engine.fuel_kg<=0.:
		# No thrust command, skill or flight director can maintain level
		# flight with empty tanks. Preserve the kinetic energy of the dive.
		burn_command=false
		acceleration=-G*sin(gamma)-(.8+.000077*speed*speed+.57*absf(bank))
		speed=maxf(29.,speed+acceleration*dt)
		systems.adjust_speed(self,dt)
		return
	if burn_command:
		_idle_time=0.
	else:
		# Recovery is independent of the route. Dry flight cools the afterburner
		# faster, so levelling out between manoeuvres buys another burst.
		_idle_time+=dt
		if _idle_time>1.15:
			add_energy(dt*(.045+.04*cos(bank)*cos(gamma))*computer.recharge)
	aircraft_kg=(Profile.Design.FRAMES[frame_id].mass+kit.mass if tuned else 7870.)+2.*(engine.data.mass_kg+engine.fuel_kg)
	var lever=clampf((engine.n2-.55)/.45,0.,1.)
	var dry=lerpf(58.,_cruise,lever/.72) if lever<.72 else _cruise+92.*(lever-.72)
	var target=lerpf(dry,_sprint+skills.extra_speed(),_burn*engine.burner)+8.*fold+relay_speed
	# A dive trades height for speed. Induced drag increases under load;
	# swept wings improve top speed but need a higher approach speed.
	var drag=_loss*(.16*maxf(0.,gforce*gforce-1.)+.85*absf(_pitch_rate))
	if tuned:
		morph=move_toward(morph,smoothstep(104.,196.,speed),dt*1.9)
		drag*=1.-kit.sys_morph*.013*morph
		if absf(gforce)>3.5:drag*=1.-maxi(0,kit.stages[3]-5)*.15
		target+=Profile.Design.trim_speed(kit,engine.burner,speed,endurance.wear)
	if skills.active==Abilities.VECTOR:
		var direction:=Vector2(request.x,request.y).limit_length()
		vector_impulse=lerpf(vector_impulse,direction.length(),1.-exp(-dt*24.))
		var surge:float=(15.+skills.discharge*17.+(kit.thrust if tuned else 0.))*(.47+.53*vector_impulse)
		target+=surge
		drag*=.18
	else:vector_impulse=move_toward(vector_impulse,0.,dt*4.)
	var gain=lerpf(.245,.68,_burn)
	var braking:bool=skills.active==Abilities.BRAKE
	if braking:
		target=maxf(_cruise*.68,stall_speed+14.)
		gain=1.9
	elif skills.extra_speed()>0.:gain=1.95
	elif skills.active==Abilities.VECTOR:gain=2.05
	acceleration=clampf((target-speed)*gain-G*1.37*sin(gamma)-drag,-58. if braking else -27.,41.+2.*skills.extra_speed())
	if tuned:acceleration/=1.+.00043*kit.mass
	# Preserve momentum as a timed burst ends instead of clipping the
	# aircraft to its unmodified ceiling on the very next tick.
	var ceiling:=minf(408.,_sprint+36.+relay_speed) if navigating else 382.
	if skills.active==Abilities.VECTOR:ceiling+=48.
	if relay_drive_installed or frame_id==2:ceiling=maxf(ceiling,speed-58.*dt)
	speed=clampf(speed+acceleration*dt,42.,ceiling)
	systems.adjust_speed(self,dt)

func _attitude(dt:float,stick:Vector2):
	var rescue:bool=computer.pullup>0.
	var guided:bool=computer.enabled and navigating and not stalling and not rescue
	stick=computer.direct(self,stick,dt)
	var max_bank=_bank_limit
	var target_bank=stick.x*(max_bank-.105*fold)
	var roll_speed=roll_limit()
	if stalling:
		target_bank*=.18
		roll_speed*=.68
	var gain=_response if absf(stick.x)>.04 else bank_response()
	var demand=clampf((target_bank-bank)*gain,-roll_speed,roll_speed)
	roll_rate=lerpf(roll_rate,demand,1.-exp(-dt*15.))
	bank=clampf(bank+roll_rate*dt,-max_bank,max_bank)
	roll=bank

	# Separate entry and exit speeds prevent a low-speed oscillation. In
	# a stall the nose falls, the wings unload and steering authority decays.
	stall_speed=_clean_stall+fold*11.+15.*sin(bank)**2
	if systems.field:stall_speed-=systems.field.flaps*15.
	if stalling:
		if speed>stall_speed+12. and gamma<.06:stalling=false
	elif speed<stall_speed:
		stalling=true
	var authority=smoothstep(stall_speed-18.,stall_speed+30.,speed)
	var pitch_angle=deg_to_rad(54. if stick.y>0. else 50.)
	var target_gamma=stick.y*pitch_angle
	var pitch_gain=2.4
	var max_pitch=pitch_limit()*lerpf(.55,1.,authority)*clampf(152./speed,.69,1.15)
	if stalling:
		target_gamma=deg_to_rad(-15.+3.*minf(stick.y,0.))
		pitch_gain=2.5
		max_pitch=.55
	var pitch=clampf((target_gamma-gamma)*pitch_gain,-max_pitch,max_pitch)
	if rescue:
		_pitch_rate=clampf((.32-gamma)*6.,0.,1.85)
	elif guided and not stalling:
		_pitch_rate=computer.pitch_rate
	else:
		_pitch_rate=lerpf(_pitch_rate,pitch,1.-exp(-dt*9.))
	if endurance.glide>0.:
		var sink:float=lerpf(-.24,-.059,smoothstep(55.,167.,speed))
		_pitch_rate=lerpf(_pitch_rate,minf(_pitch_rate,(sink-gamma)*2.5),endurance.glide)
	gamma=clampf(gamma+_pitch_rate*dt,-.94,1.)

	# Coordinated turn, compressed radius for a compact training map.
	var lateral=_turn_gain*tan(bank)*(1.-.18*fold)*authority*skills.vector_gain()
	lateral=clampf(lateral,-load_limit+.3,load_limit-.3)
	if stalling:lateral*=.24
	var turn=lateral*G/(speed*maxf(.66,cos(gamma)))
	if guided and not stalling:turn=computer.yaw_rate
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

func track_velocity()->Vector3:
	return heading*speed+systems.slip*gust_factor

func advance(dt:float,cmd:Vector4):
	if failed or victory:return
	clock+=dt
	cmd=systems.controls(self,cmd,dt)
	request=cmd
	fold=move_toward(fold,request.z,dt*1.1) if frame_id==0 else 0.
	_propulsion(dt,request.w)
	peak_speed=maxf(peak_speed,speed)
	if systems.trick>=0:systems.maneuver(self,dt,Vector2(request.x,request.y))
	elif systems.field and systems.field.guidance and computer.enabled:
		systems.field.recovery.fly(self,dt)
	else:_attitude(dt,Vector2(request.x,request.y))
	var previous=actual
	actual+=track_velocity()*dt
	systems.after(self,dt)
	d=-actual.z
	pos=Vector2(actual.x,actual.y)
	vel=Vector2(heading.x,heading.y)*speed
	if navigating:
		_score_gates(previous)
		var nearest:=Geometry3D.get_closest_point_to_segment(destination,previous,actual)
		victory=nearest.distance_squared_to(destination)<=Course.FINISH_RADIUS**2

func progress()->float:
	var remaining:=actual.distance_to(destination)-Course.FINISH_RADIUS
	return clampf(1.-remaining/maxf(1.,start_range-Course.FINISH_RADIUS),0.,1.)

func _score_gates(previous:Vector3):
	# Count each opening once, even after a U-turn or a non-sequential pass.
	for i in Course.GATES.size():
		if gates_seen & (1<<i) or absf(d-Course.GATES[i])>40.:continue
		var center:=Course.gate_center(i)
		var axes:=Course.gate_axis(i)
		var before:=axes.z.dot(previous-center)
		var after:=axes.z.dot(actual-center)
		if before*after>0. or is_equal_approx(before,after):continue
		var at:=previous.lerp(actual,before/(before-after))
		var local:=axes.transposed()*(at-center)
		var margin:=minf(Course.gate_width(i,frame_id)-absf(local.x),Course.gate_height(i)-absf(local.y))
		if margin<=0.:continue
		gates_seen|=1<<i
		passed+=1
		var precise:=Vector2(local.x,local.y).length()<=3.5
		if precise:
			perfect+=1
			skills.precision()
		events.append({"gate":i+1,"time":clock,"clearance":margin,"fold":fold,"ok":true,"perfect":precise})
