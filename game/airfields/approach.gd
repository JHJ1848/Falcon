extends RefCounted
# A short curved intercept is planned from the live position and heading.
# Sample arc/line/arc tangents for four turn combinations. A terrain profile
# raises the pattern over ridges before the runway's reciprocal radial.
const SLOPE:=.06116 # tan(3.5 degrees)
const SPACING:=19.
var field
var path:=PackedVector3Array()
var next:=0
var runway:=Vector3.ZERO
var marker:=Vector3.ZERO
var distance:=0.
var lateral:=0.
var deviation:=0.
var aim_speed:=0.
var final:=false
var flare:=false
var _touched_gear:=false
var _touched_flap:=false
var _next_probe:=0.
var _left:=0.
var _lengths:=PackedFloat32Array()
var _input:=Vector4.ZERO
var _last_gear_warning:=-99.

func _point(a:Vector2)->Vector3:
	return Vector3(a.x,0.,a.y)

func _arc(points:PackedVector3Array,center:Vector2,from:Vector2,angle:float):
	var n:=maxi(1,ceili(absf(angle)*from.length()/SPACING))
	for i in range(1,n+1):points.append(_point(center+from.rotated(i*angle/n)))

func _line(points:PackedVector3Array,b:Vector2):
	var a:=points[-1]
	var t:=_point(b)
	var n:=maxi(1,ceili(a.distance_to(t)/SPACING))
	for i in range(1,n+1):points.append(a.lerp(t,float(i)/n))

func _pattern(a:Vector2,f:Vector2,end:Vector2,r:float,sa:float,sb:float)->PackedVector3Array:
	var points:=PackedVector3Array()
	var first:=a+f.orthogonal()*(-sa*r)
	var second:=end+Vector2.LEFT*sb*r
	var d:=second-first
	if d.length()<=absf((sb-sa)*r)+.1:return points
	var theta:=d.angle()-asin((sb-sa)*r/d.length())
	var right:=Vector2.from_angle(theta+PI*.5)
	points.append(_point(a))
	_arc(points,first,a-first,sa*fposmod(sa*(theta-f.angle()),TAU))
	_line(points,second-right*sb*r)
	_arc(points,second,-right*sb*r,sb*fposmod(sb*(PI*.5-theta),TAU))
	return points

func _glide(range_m:float)->float:
	# Blend to a flatter terminal descent for the flare. Wheels reach the
	# threshold at about 2 m/s sink rate with the oleos fully extended.
	var slope:=lerpf(.024,SLOPE,smoothstep(0.,118.,range_m))
	return runway.y+.17+maxf(-1.,range_m*slope)

func _height(at:Vector3)->float:
	return maxf(field.game.valley.ground_y(at),field.game.contact.obstacle_top(at))

# The height map deliberately includes roofs. Wait until the tail has
# cleared the exit before planning the first climbing turn under an arch.
func in_passage(at:Vector3)->bool:
	if field.region==1:
		var vault:Vector3=at-field.position-Vector3(-116.,0.,-219.)
		return absf(vault.z)<121. and absf(vault.x)<25. and vault.y<27.5
	if field.region==2:
		var survey=field.game.expedition
		if survey and not survey.sites.is_empty():
			var ice:Vector3=at-survey.sites[0]
			return absf(ice.z)<preload("res://expedition/reserve.gd").PASS_HALF+24. and absf(ice.x)<31. and ice.y<41.
	return false

func begin():
	var p=field.game.pilot
	runway=field.landing_target()
	_touched_gear=false
	_touched_flap=false
	final=false
	flare=false
	_next_probe=field.time
	if p.computer.enabled:p.throttle_trim=-1.
	p.computer.pullup=0.
	var a:=Vector2(p.actual.x,p.actual.z)
	var f:=Vector2(sin(p.yaw),-cos(p.yaw))
	var r:float=clampf(p.speed*2.57,295.,665.)
	var end:=Vector2(0.,-1280.)
	var lowest:=INF
	var best:=PackedVector3Array()
	var direct:bool=p.heading.z>.89 and absf(p.actual.x)<54. and p.actual.z<runway.z-180. and p.actual.z> -1240.
	direct=direct and p.actual.y-_glide(runway.z-p.actual.z)<.18*(runway.z-p.actual.z)
	if direct:
		best.append(_point(a))
	else:
		for s in [-1.,1.]:
			for t in [-1.,1.]:
				var candidate:=_pattern(a,f,end,r,s,t)
				if candidate.is_empty():continue
				var cost:=candidate.size()*SPACING
				# Prefer the turn with the gentler escape climb. A short arc
				# pointed straight through a wall should never win on length.
				for i in range(0,mini(56,candidate.size()),3):
					var h:=_height(candidate[i])
					cost+=maxf(0.,h+48.-p.actual.y-i*SPACING*.41)*6.
				if cost<lowest:
					best=candidate
					lowest=cost
	path=best
	_line(path,Vector2(0.,runway.z))
	# Add a descending orbit if the runway is close but far below us.
	# Keep the actual heading at both ends and leave room for the flare.
	var distance_xz:=0.
	for i in range(1,path.size()):distance_xz+=path[i-1].distance_to(path[i])
	var need:float=(p.actual.y-runway.y-175.)/.34+910.-distance_xz
	if need>0. and not direct:
		var holding:=PackedVector3Array([_point(a)])
		var turns:=maxi(1,ceili(need/(TAU*r)))
		var radius:=maxf(r,need/(TAU*minf(4.,turns)))
		var center:=a-f.orthogonal()*radius
		_arc(holding,center,a-center,TAU*mini(turns,4))
		holding.append_array(path.slice(1))
		path=holding
	_lengths.resize(path.size())
	_lengths[-1]=0.
	for i in range(path.size()-2,-1,-1):_lengths[i]=_lengths[i+1]+path[i].distance_to(path[i+1])
	for i in path.size():
		var at:=path[i]
		var h:float=_glide(_lengths[i])
		if _lengths[i]>850.:
			var terrain:=0.
			for off in [-27.,0.,27.]:
				terrain=maxf(terrain,_height(at+Vector3.RIGHT*off))
			var guard:=smoothstep(850.,1350.,_lengths[i])
			h=maxf(h,terrain+72.*guard+6.)
			h=maxf(h,lerpf(_glide(_lengths[i]),runway.y+235.,guard))
		path[i].y=h
	# Propagate clearance requirements along the flight instead of trying
	# to pitch up for the first time directly over the offending summit.
	for i in range(path.size()-2,-1,-1):
		path[i].y=maxf(path[i].y,path[i+1].y-(_lengths[i]-_lengths[i+1])*.36)
	path[0].y=maxf(path[0].y,p.actual.y)
	for i in range(1,path.size()):
		path[i].y=maxf(path[i].y,path[i-1].y-(_lengths[i-1]-_lengths[i])*.37)
	next=0
	_track(p)

func _track(p):
	# Monotonic progress avoids jumping across the turn on a figure eight.
	var a:=Vector2(p.actual.x,p.actual.z)
	while next<path.size()-2:
		var b:=Vector2(path[next].x,path[next].z)
		var c:=Vector2(path[next+1].x,path[next+1].z)
		if a.distance_squared_to(c)>a.distance_squared_to(b):break
		next+=1
	var ix:=next
	var lead:float=clampf(p.speed*.91,64.,155.)
	while ix<path.size()-1 and _lengths[next]-_lengths[ix]<lead:ix+=1
	marker=path[ix]
	_left=_lengths[next]
	distance=runway.z-p.actual.z
	final=_left<1450. and p.heading.z>.6
	flare=final and distance<96.
	lateral=p.actual.x
	deviation=p.actual.y-_glide(distance)
	if final and distance<810.:
		marker=Vector3(0.,_glide(distance-lead),p.actual.z+lead)
		if flare:marker.y=runway.y+.17+.024*(distance-lead)

func override(key:int):
	if key==KEY_L:_touched_gear=true
	if key==KEY_N:_touched_flap=true

func inputs(p,cmd:Vector4,_dt:float)->Vector4:
	if field.time>=_next_probe:
		_next_probe=field.time+.041
		_track(p)
	if _left<1420.:
		if not Profile.advanced and p.computer.enabled:
			if not _touched_gear and Profile.operation!=3:field.gear_target=1.
			if not _touched_flap:field.flap_target=1.
		if field.gear_target<.5 and field.time-_last_gear_warning>6.:
			field.game.radio.say("gear",true,5.)
			_last_gear_warning=field.time
		if _left<250. and field.gear_target<.5 and p.computer.enabled:
			field.game.radio.say("waveoff",true)
			field.tip("未放轮  /  复飞后重新按 I",4.)
			field.guidance=false
			p.throttle_trim=field._return_trim
			p.gamma=maxf(.09,p.gamma)
			field.game.flight_input.pointer=Vector2(0.,.26)
			return cmd
	_input=cmd
	var approach:float=field.rotate_speed-3. if field.region==0 else field.rotate_speed-6.
	aim_speed=lerpf(approach,113.,smoothstep(350.,1600.,_left))
	if not p.computer.enabled:return cmd
	var changes:float=.12*cmd.w-.08*field.brake
	var trim:float=(aim_speed-58.)*.72/maxf(p._cruise-58.,1.)+.16
	if p.systems.left_out:trim+=.06
	p.throttle_trim=clampf(trim+changes,.16,.84)
	return Vector4(cmd.x,cmd.y,0.,0.)

func speed(p,dt:float):
	if not p.computer.enabled or p.engine.fuel_kg<=0.:return
	var extra:float=8.*_input.w-7.*field.brake
	var desired:float=aim_speed+extra
	if Profile.advanced:
		desired+=clampf((field.gear+field.flaps)*-2.+7.-field.brake*5.,-3.,10.)
	var rate:float=10.6 if Profile.advanced else 17.
	p.speed=move_toward(p.speed,desired,dt*rate)

func fly(p,dt:float):
	var aim:Vector3=marker-p.actual
	var horizontal:=maxf(1.,Vector2(aim.x,aim.z).length())
	var authority:float=clampf(p.speed/80.,.52,1.)
	var aim_yaw:=atan2(aim.x,-aim.z)
	var aim_gamma:=atan2(aim.y,horizontal)
	var correction:=1.-smoothstep(0.,500.,distance) if final else 0.
	if final and distance<550.:
		aim_yaw=PI+clampf(p.actual.x*.024,-.23,.23)
		var error:float=_glide(distance)-p.actual.y
		var target_slope:=lerpf(.024,SLOPE,smoothstep(16.,95.,distance))
		aim_gamma=clampf(-target_slope+error*.026,-.176,.16)
		if distance<32.:aim_gamma=clampf(-.024+error*.023,-.054,-.013)
	aim_yaw+=_input.x*lerpf(.114,.018,correction)
	aim_gamma+=_input.y*lerpf(.08,.013,correction)
	var rate:=clampf(wrapf(aim_yaw-p.yaw,-PI,PI)*2.92,-.56,.56)
	var vertical:=clampf((clampf(aim_gamma,-.52,.73)-p.gamma)*3.74,-.49,.63)
	p.yaw=wrapf(p.yaw+rate*dt,-PI,PI)
	p.gamma+=vertical*dt*authority
	var target_bank:float=clampf(atan2(rate*p.speed,p.G*1.85),-1.16,1.16)
	p.roll_rate=clampf((target_bank-p.bank)*4.,-2.,2.)
	p.bank+=p.roll_rate*dt
	p.roll=p.bank
	p.alpha=move_toward(p.alpha,.044+.051*field.flaps+(.019 if flare else 0.),dt*.23)
	p.gforce=lerpf(p.gforce,clampf((1.+p.speed*vertical/p.G)/maxf(.34,cos(p.bank)),-.78,p.load_limit),1.-exp(-dt*4.7))
	p.aileron=clampf(p.roll_rate*.12,-.32,.32)
	p.elevator=clampf(-vertical*.61-p.gforce*.018,-.31,.22)
	p.rudder=rate*.23
	p.stall_speed=p._clean_stall+11.*sin(p.bank)**2-field.flaps*15.
	p.stalling=p.speed<p.stall_speed-3.
	if p.stalling:p.gamma=move_toward(p.gamma,-.2,dt*.26)
	p.heading=Vector3(sin(p.yaw)*cos(p.gamma),sin(p.gamma),-cos(p.yaw)*cos(p.gamma))
