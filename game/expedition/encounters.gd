extends RefCounted
# One radio at a time. Discovery, optional transmissions and the G compass
# are separate. Only accepted missions can record a failed attempt.
const Sites=preload("res://expedition/reserve.gd")
const OFFER_SECONDS:=16.
const CHECK_LENGTH:=300.
const ORBIT_ANGLE:=2.0943951
const DROP_RADIUS:=47.5
const DROP_DRAG:=1.06
const SINK_SPEED:=22.
const CAST_LIMIT:=3
const SAMPLE_LENGTH:=154.
const OBSERVATION_SPEED:=700./3.6
const APPROACH:=[0.,0.,264.,0.,105.,0.]
enum {IDLE, OFFER, LIVE, REPORT}

var world
var state:=IDLE
var id:=-1
var selected:=-1
var remaining:=0.
var allowance:=0.
var fraction:=0.
var headline:=""
var hint:=""
var success:=false
var stage:=0
var tries:=0
var projection:=Vector3.INF
var wide:=INF
var score:=0
var credit:=0
var xp:=0
var _origin:=Vector3.ZERO
var _objects:Array[Node3D]=[]
var _rng:=RandomNumberGenerator.new()
var _timer:=0.
var _number:=0
var _last:=-1
var _uid:=""
var _before:=Vector3.ZERO
var _side:=1.
var _route_sign:=1
var _route_angle:=0.
var _route_radius:=600.
var _arc:=0.
var _lost:=0.
var _quality:=0.
var _velocity:=Vector3.ZERO
var _start:=Vector3.ZERO
var _drift:=Vector3.ZERO
var _flight:=0.
var _elapsed:=0.
var _airborne:=false
var _landing:=Vector3.ZERO
var _read_after:=0.
var _rafts:=[false,false]
var _raft_base:Array[Vector3]=[Vector3.ZERO,Vector3.ZERO]
var _balloon_altitude:=368.
var _tangent:=false

func bind(host):
	world=host
	_rng.randomize()
	# Load the current sector's props at the same time as the landscape.
	for asset in [["raft","raft"],["crate"],["balloon"]][world.region]:
		var node:Node3D=world.prop(asset)
		node.hide()
		_objects.append(node)
	reset()

func reset():
	_hide()
	state=IDLE
	_timer=_rng.randf_range(12.,22.)
	selected=-1
	_last=-1
	id=-1
	_uid=""

func _hide():
	for node in _objects:node.hide()
	_airborne=false
	projection=Vector3.INF

func _offer(slot:int):
	id=world.region*2+slot
	_last=slot
	_origin=world.sites[slot]
	if id==3:_origin.z+=12.
	state=OFFER
	headline=Sites.EVENTS[id]
	hint=Sites.TITLES[id]
	remaining=OFFER_SECONDS
	allowance=OFFER_SECONDS
	fraction=1.
	credit=450 if Profile.logbook.event(id).wins==0 else 150
	world.chime(.99)

func _accept():
	var pos:Vector3=world.game.pilot.actual
	_number+=1
	_uid="%d/%d/%d/%d"%[OS.get_process_id(),Time.get_ticks_usec(),_number,id]
	# A sortie far from its base still has enough time for a turn and climb.
	allowance=clampf(54.+pos.distance_to(_origin)/114.,58.,186.)
	if id in [1,3,4]:allowance+=22.
	remaining=allowance
	state=LIVE
	_before=pos
	_side=1. if pos.z>=_origin.z else -1.
	_route_angle=_rng.randf_range(-PI,PI)
	_route_radius=_rng.randf_range(500.,720.)
	_route_sign=_pick_route_sign()
	fraction=0.
	stage=0
	tries=0
	_arc=0.
	_lost=0.
	_tangent=false
	_elapsed=0.
	_read_after=.1
	_quality=0.
	wide=INF
	match id:
		0:
			_rafts=[false,false]
			for i in 2:
				# Pick a new line of approach in the sheltered sound. Even
				# both end points stay clear of the helideck and jacket.
				var bow:=1. if i==0 else -1.
				var point:=Vector3(_rng.randf_range(-177.,-151.),.65,bow*_rng.randf_range(202.,285.))
				_raft_base[i]=_origin+point
				_objects[i].position=_raft_base[i]
				_status_light(_objects[i],false)
				_objects[i].show()
			stage=_closer_raft(pos)
		5:
			_balloon_altitude=_rng.randf_range(340.,402.)
			_objects[0].position=_origin+Vector3(_rng.randf_range(-135.,-28.),_balloon_altitude,_rng.randf_range(120.,204.))
			_objects[0].show()
	_update_instruction(pos)
	world.chime(1.14)

func _pick_route_sign()->int:
	var route:=1 if _rng.randf()<.5 else -1
	var wind:Vector2=Vector2(world.wind.x,world.wind.z)
	if id==1:
		# Start at a new point on the array, then prefer the into-wind turn.
		var tangent:=Vector2(-sin(_route_angle),cos(_route_angle))
		var along:=wind.dot(tangent)
		if absf(along)>1.2:route=-1 if along>0. else 1
	elif id in [2,4] and absf(world.wind.z)>1.2:
		# Enter the straight course into the prevailing wind.
		route=1 if world.wind.z>0. else -1
	return route

func key():
	if state==LIVE:
		if id==3 and not _airborne:_release()
	elif state==OFFER:
		_accept()
	else:
		selected=posmod(selected+2,3)-1
		world.chime(1.05 if selected!=-1 else .83)

func _status_light(raft:Node3D,scanned:bool):
	for part in raft.find_children("*","MeshInstance3D",true,false):
		part.set_instance_shader_parameter("confirmed",1. if scanned else 0.)

func _conclude(won:bool,reason:String):
	if state!=LIVE:return
	state=REPORT
	success=won
	var time_bonus:=maxf(0.,remaining)/allowance
	score=clampi(roundi(3000.+5000.*time_bonus+1999.*clampf(_quality,0.,1.)),0,9999) if won else roundi(fraction*2000.)
	var paid:Dictionary=Profile.event_result(_uid,world.region,id,won,score)
	credit=paid.reward
	xp=paid.xp
	if won:
		world.game.run.paid+=credit
		if selected==id%2:selected=-1
		world.highlight(Sites.EVENTS[id])
		if world.game.radio:world.game.radio.say("complete")
		world.chime(1.32)
		headline=Sites.EVENTS[id]+("  ·  纪录" if paid.best else "  ·  完成")
		hint="+%d CR      +%d XP"%[credit,xp]
	else:
		headline=Sites.EVENTS[id]+"  ·  中止"
		hint=reason
		world.chime(.76)
	remaining=5.4
	# A scanned beacon turns green. Leave the craft in the pilot's view
	# until the debrief clears instead of erasing it mid-pass.
	if id!=0 or not won:_hide()

func abort():
	if state==LIVE:_conclude(false,"航次结束")
	_hide()
	state=IDLE
	_timer=_rng.randf_range(14.,25.)

func tick(dt:float,radio_silent:bool):
	var p=world.game.pilot
	var pos:Vector3=p.actual
	if state==IDLE:
		if radio_silent:return
		_timer-=dt
		if _timer<=0.:
			var slot:int=selected
			if slot<0:slot=1-_last if _last>=0 else _rng.randi_range(0,1)
			_offer(slot)
		return
	if state==OFFER and radio_silent:
		_timer=8.
		state=IDLE
		return
	remaining-=dt
	if state==REPORT or state==OFFER:
		if remaining<=0.:
			_hide()
			_timer=_rng.randf_range(26.,43.) if state==REPORT else _rng.randf_range(20.,32.)
			state=IDLE
		elif state==OFFER:fraction=remaining/allowance
		return
	if remaining<=0.:
		_conclude(false,"已超出任务时限")
		return
	_elapsed+=dt
	var local:=pos-_origin
	var prev:=_before-_origin
	var meters:=pos.distance_to(_before)
	_before=pos
	# Checkpoints, debug teleports and respawns cannot complete a crossing.
	if meters>maxf(9.,dt*410.):
		if id in [1,2,4]:
			stage=0
			_arc=0.
			fraction=0.
			_quality=0.
		return
	match id:
		0:_rescue(pos,p.speed)
		1:_orbit(local,prev,dt)
		2:_inspect(local,prev)
		3:_supply(local)
		4:_tunnel(local,prev)
		5:_sample(pos,meters,dt)
	_read_after-=dt
	if state==LIVE and _read_after<=0.:
		_update_instruction(pos)
		_read_after=.067

func _closer_raft(pos:Vector3)->int:
	if _rafts[0]:return 1
	if _rafts[1]:return 0
	return 0 if pos.distance_squared_to(_objects[0].position)<pos.distance_squared_to(_objects[1].position) else 1

func _rescue(pos:Vector3,speed:float):
	for i in 2:
		var boat:=_objects[i]
		var drift:=Vector3(world.wind.x*.72+4.2*sin(_elapsed*.29+2.1*i),0.,world.wind.z*.72+6.1*sin(_elapsed*.21+2.7*i))
		boat.position=_raft_base[i]+drift+Vector3.UP*(.65+.28*sin(_elapsed*2.36+3.*i))
		boat.rotation=Vector3(.075*sin(_elapsed*2.1),i*1.36,.06*cos(_elapsed*3.))
		if _rafts[i] or speed>OBSERVATION_SPEED or pos.y>110.:continue
		var off:=boat.position-pos
		var d:=Vector2(off.x,off.z).length()
		if d>104.:continue
		_rafts[i]=true
		_status_light(boat,true)
		fraction+=.5
		_quality+=.5*(1.-d/104.)
		if fraction>=1.:
			_conclude(true,"")
			return
		world.chime(1.11)
	stage=_closer_raft(pos)

func _orbit(local:Vector3,prev:Vector3,dt:float):
	var cur:=Vector2(local.x,local.z)
	var old:=Vector2(prev.x,prev.z)
	var radius:=cur.length()
	var turn:=old.angle_to(cur)
	# A straight fly-by changes the bearing too. Only integrate the arc
	# while flying roughly tangent to the array and along the displayed route.
	_tangent=absf(cur.normalized().dot((cur-old).normalized()))<.73
	if _tangent and radius>=240. and radius<=960. and local.y>=70. and local.y<=405.:
		var route_turn:=turn*_route_sign
		_arc=maxf(0.,_arc+route_turn)
		_lost=0.
		_quality=maxf(0.,_quality+route_turn*(1.-absf(radius-600.)/360.)/ORBIT_ANGLE)
	else:
		_lost+=dt
		if _lost>.65:
			_arc=move_toward(_arc,0.,dt*.53)
			_quality=move_toward(_quality,0.,dt*.24)
	fraction=minf(1.,_arc/ORBIT_ANGLE)
	if fraction>=1.:_conclude(true,"")

func _inspect(local:Vector3,prev:Vector3):
	if absf(local.x)<=39. and absf(local.z)<=Sites.RUN_HALF and local.y>=3. and local.y<=70.:
		if stage==0:
			# Wind selects the recommended threshold in nav_point(), but both
			# runway directions remain valid for pilots approaching from either end.
			stage=1
			_side=1. if local.z<=prev.z else -1.
		var along:float=(prev.z-local.z)*_side
		fraction=clampf(fraction+along/CHECK_LENGTH,0.,1.)
		_quality+=along/CHECK_LENGTH*(1.-absf(local.x)/39.)
		if fraction>=1.:_conclude(true,"")
	else:
		stage=0
		fraction=0.
		_quality=0.

func _tunnel(local:Vector3,prev:Vector3):
	if stage==0:
		for sign_ in [-1.,1.]:
			if prev.z*sign_>=Sites.PASS_HALF and local.z*sign_<Sites.PASS_HALF and _in_portal(local):
				stage=1
				_side=sign_
				world.chime(1.08)
				break
	if stage==1:
		if not _in_portal(local) or _side*local.z>Sites.PASS_HALF:
			stage=0
			fraction=0.
			_quality=0.
			return
		fraction=clampf(.5-.5*local.z*_side/Sites.PASS_HALF,0.,1.)
		_quality+=absf(prev.z-local.z)*(.5/Sites.PASS_HALF)*(1.-absf(local.x)/31.)
		if fraction>=1.:_conclude(true,"")

func _in_portal(at:Vector3)->bool:
	return at.y>.2 and (at.x/31.)**2+(maxf(0.,at.y-16.)/25.)**2<=1.

func _sample(pos:Vector3,meters:float,dt:float):
	var pod:=_objects[0]
	# The sondes drift in the same air mass as the jet. Keep the measured
	# payload below the envelope at the HUD marker.
	var t:=_elapsed
	pod.position+=world.wind*dt*.54
	pod.position.y=_origin.y+_balloon_altitude+56.*sin(.117*t)
	pod.rotation.z=.045*sin(t*.91)
	var d:=pos.distance_to(pod.position)
	if d<Sites.SAMPLE_RADIUS and world.game.pilot.speed<=OBSERVATION_SPEED:
		fraction=minf(1.,fraction+meters/SAMPLE_LENGTH)
		_quality+=meters/SAMPLE_LENGTH*(1.-d/Sites.SAMPLE_RADIUS)
		if fraction>=1.:_conclude(true,"")

# Analytic drag trajectory. The HUD, the dropped package and the award all
# use the same release conditions including the wind at release time.
func _arc_at(t:float)->Vector3:
	var terminal:=Vector3(_drift.x,-SINK_SPEED,_drift.z)
	return _start+terminal*t+(_velocity-terminal)*((1.-exp(-DROP_DRAG*t))/DROP_DRAG)

func _forecast():
	var p=world.game.pilot
	_start=p.actual-Vector3.UP*2.9
	_velocity=p.heading*p.speed+world.wind
	_drift=world.wind
	var h:float=p.actual.y-_origin.y
	wide=INF
	projection=Vector3.INF
	if h<65. or h>355. or _start.distance_squared_to(_origin)>1.69e6:return
	# Bisection works even in a steep climb at the release point.
	var a:=0.
	var b:=38.
	for i in 13:
		var t:=(a+b)*.5
		if _arc_at(t).y>_origin.y+1.25:a=t
		else:b=t
	_flight=(a+b)*.5
	_landing=_arc_at(_flight)
	projection=_landing
	wide=projection.distance_to(_origin+Vector3.UP*1.25)

func _release():
	_forecast()
	if not is_finite(wide):
		world.chime(.82)
		world.game.run.announce("靠近补给区    1.3 km 内    ·    相对高度 65–355 m")
		return
	tries+=1
	_airborne=true
	_elapsed=0.
	_objects[0].position=_start
	_objects[0].show()
	world.chime(.94)

func _supply(local:Vector3):
	if not _airborne:
		if local.length_squared()<1.8e6:
			_forecast()
		else:
			projection=Vector3.INF
			wide=INF
		return
	var pkg:=_objects[0]
	pkg.scale=Vector3.ONE*lerpf(.17,1.,smoothstep(0.,.68,_elapsed))
	pkg.rotation=Vector3(.16*sin(_elapsed*1.6),.57*_elapsed,.14*cos(_elapsed*1.9))
	pkg.position=_arc_at(minf(_elapsed,_flight))
	fraction=clampf(_elapsed/_flight,0.,1.)
	if _elapsed<_flight and pkg.position.y>world.game.valley.ground_y(pkg.position)+1.:return
	if _elapsed>=_flight and wide<=DROP_RADIUS:
		_quality=(1.-wide/DROP_RADIUS)*maxf(.25,1.-.23*(tries-1))
		_conclude(true,"")
		return
	pkg.hide()
	_airborne=false
	fraction=0.
	if tries>=CAST_LIMIT:
		_conclude(false,"投送偏离    %d m"%roundi(wide))
	else:
		world.game.run.announce("货舱偏离    %d m    ·    剩余 %d 箱"%[roundi(wide),CAST_LIMIT-tries])
		world.chime(.78)

func nav_point()->Vector3:
	if state!=LIVE and state!=OFFER:
		return world.anchor(selected) if selected>=0 else Vector3.INF
	if state==OFFER:return world.anchor(id%2)
	match id:
		0:return _objects[stage].position+Vector3.UP*59.
		1:return _origin+Vector3(cos(_route_angle)*_route_radius,170.,sin(_route_angle)*_route_radius)
		2,4:
			var p:Vector3=world.game.pilot.actual-_origin
			var alt:=34. if id==2 else 17.
			var side:float=_side if stage==1 else float(_route_sign)
			var end:float=APPROACH[id]
			# From abeam, aim outside the rock wall first. The cue then walks
			# to the mouth and through to the far threshold.
			if stage==0 and absf(p.x)>132. and absf(p.z)<end+520.:
				return _origin+Vector3(0.,alt+34.,side*(end+620.))
			return _origin+Vector3(0.,alt,side*end*(1. if stage==0 else -1.))
		3:return _origin+Vector3.UP*1.25
		5:return _objects[0].position
	return Vector3.INF

func _update_instruction(pos:Vector3):
	var local:=pos-_origin
	match id:
		0:hint="掠过救生艇   ≤110 m   ≤700 km/h"
		1:
			var r:=roundi(Vector2(local.x,local.z).length())
			hint="环绕 120°    半径 240–960 m"
			if r<1060 and (local.y<70. or local.y>405.):hint="相对站高 70–405 m    %s"%("↑" if local.y<70. else "↓")
			elif r>=240 and r<=960 and not _tangent:hint="侧对天线绕行    R %d m"%r
			elif r>=240 and r<=960:hint="环绕 %d / 120°    R %d m"%[roundi(absf(rad_to_deg(_arc))),r]
		2:hint="沿中线连续飞越   3–70 m"
		3:
			var drop:="轻触投放" if Profile.touch_hint else ("R3   投放" if Profile.pad_hint else "J   投放")
			if _airborne:hint="货箱下降    %.1f s"%maxf(0.,_flight-_elapsed)
			elif wide<=DROP_RADIUS:hint=drop+"    预计偏差 %d m"%roundi(wide)
			elif is_finite(wide):hint="对准投放圈    偏差 %d m"%roundi(wide)
			else:hint=drop+"    离平台 65–355 m"
		4:hint="保持水平    穿出洞口" if stage==1 else "从任一端穿越    中线高 17 m"
		5:hint="掠过探空仪   R 162 m   ≤700 km/h"

func readout()->String:
	match id:
		0:return "%d / 2"%roundi(fraction*2.)
		1:return "%s %d° / 120°"%["↻" if _route_sign>0 else "↺",roundi(fraction*120.)]
		2:return "%d / 300 m"%roundi(fraction*CHECK_LENGTH)
		3:return "%d / 3 箱"%(CAST_LIMIT-tries)
		4:return "%d / 210 m"%roundi(fraction*210.)
		5:return "%d / 154 m"%roundi(fraction*SAMPLE_LENGTH)
	return ""
