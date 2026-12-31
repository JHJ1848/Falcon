extends RefCounted

# Stored separately from the eight mechanical parts. Prices are indexed by
# current level. The basic flight director is installed on every airframe.
const Course=preload("res://course.gd")
enum { DIRECTOR, TERRAIN, SCHEDULER, RECOVERY }
const DEFAULTS=[1,0,0,0]
const MODULES=[
	{"title":"智能领航","icon":"director","code":"NAV","prices":[0,1400,2400,4400],
		"desc":"稳姿防抖，升级增强弯道预测与地形预判"},
	{"title":"地形保护","icon":"shield","code":"GPWS","prices":[1800],
		"desc":"预测触地时自动拉起，每次起飞限一次"},
	{"title":"技能调度","icon":"cycle","code":"SYNC","prices":[1200,2200],
		"desc":"缩短两项机型技能的冷却时间"},
	{"title":"能量回收","icon":"cell","code":"REGEN","prices":[900,1750],
		"desc":"松开加力后，加快能量恢复"}
]
const GAIN=[0.,7.,8.5,10.,12.]
const RESPONSE=[0.,.28,.22,.17,.15]
const RECHARGE=.25
const REDUCTION=.10
var enabled:=false
var level:=1
var guard:=false
var spent:=false
var pullup:=0.
var recharge:=1.
var yaw_rate:=0.
var pitch_rate:=0.
var relay_authority:=1.
var _next_probe:=0.
var _trim:=Vector2.ZERO
var intent:=Vector2.ZERO
var _owned:=Vector2.ZERO
var _blend:=Vector2.ZERO
var _release:=Vector2.ZERO
var _clearance:=0.
var _next_scan:=-1.
var scan_range:=0.
# Optional course supplied by an activity. It is sampled at the same
# lookahead distances as the normal flight director, never during free flight.
var alternate_guide:Callable

func _guide(d:float)->Vector3:
	return alternate_guide.call(d) if alternate_guide.is_valid() else Course.guide(d)

func configure(active:bool,software:Array,skills):
	enabled=active
	level=software[DIRECTOR]
	guard=software[TERRAIN]>0
	recharge=1.+RECHARGE*software[RECOVERY]
	skills.cooldown_scale=1.-REDUCTION*software[SCHEDULER]

func toggle():
	enabled=not enabled
	reset_guidance()
	pullup=0.

func reset_guidance():
	_trim=Vector2.ZERO
	intent=Vector2.ZERO
	_owned=Vector2.ZERO
	_blend=Vector2.ZERO
	_release=Vector2.ZERO
	_clearance=0.
	_next_scan=-1.
	yaw_rate=0.
	pitch_rate=0.

static func turn_limit(tier:int)->float:
	return .74+.09*tier

# Probe the predicted nose and the low wing ahead of the aircraft. An upgrade
# grants one pull-up, never a teleport or immunity to solid obstacles.
func watch(p,terrain):
	if not guard or spent or p.clock<_next_probe:return
	_next_probe=p.clock+.033
	var nose:Vector3=p.heading
	var side:=nose.cross(Vector3.UP).normalized()
	var span:float=Course.SPANS[p.frame_id]
	var tip:=side*span*signf(p.bank)
	var drop:=span*absf(sin(p.bank))
	var horizon:=.31+maxf(0.,-p.gamma)*.44
	for step in range(1,4):
		var at:Vector3=p.actual+nose*(p.speed*horizon*step/3.)
		var front:=at+nose*7.6
		if front.y>terrain.ground_y(front)+1.3 and at.y>terrain.ground_y(at+tip)+drop+1.1:continue
		spent=true
		pullup=.94
		return

# Rate feedback and steering intent run at the physics rate. Small control
# excursions move a reference track, never the aircraft or the camera.
func _command(raw:Vector2,dt:float):
	for axis in 2:
		var a:=absf(raw[axis])
		# Half travel is a deliberate manoeuvre on a stick or touchscreen.
		# A short dwell after release avoids an immediate counter-command
		# between keyboard taps. Fine inputs still trim the route.
		var manual:=a>(.28 if _owned[axis]>0. else .48)
		_release[axis]=.23 if manual else maxf(0.,_release[axis]-dt)
		_owned[axis]=float(manual)
		var dead:=.048 if absf(intent[axis])<.024 else .023
		var t:=clampf((a-dead)/(.81-dead),0.,1.)
		var goal:=signf(raw[axis])*lerpf(t*t,t,.55)
		var k:float=GAIN[level]*(1.+2.3*smoothstep(.42,.94,a))
		intent[axis]=lerpf(intent[axis],goal,1.-exp(-dt*k))
		if a<dead and absf(intent[axis])<.001:intent[axis]=0.
		var rate:=47. if manual else 4.5
		_blend[axis]=lerpf(_blend[axis],float(_release[axis]>0.),1.-exp(-dt*rate))
		if _blend[axis]<.001:_blend[axis]=0.
		_trim[axis]=lerpf(_trim[axis],intent[axis],1.-exp(-dt*(GAIN[level]+6.)))

func _terrain(p,dt:float,lead:float)->float:
	if not p.systems.field or Course.stage.is_empty():return 0.
	if p.clock>=_next_scan:
		_next_scan=p.clock+.055
		var terrain=p.systems.field.game.valley
		var span:float=Course.SPANS[p.frame_id]*(1.-.19*p.fold)
		var side:Vector3=p.heading.cross(Vector3.UP).normalized()*span
		var drop:float=absf(sin(p.bank))*span
		var n:=1+int(level>=3)+int(level==4 or scan_range>0.)
		_clearance=0.
		for i in n:
			var d:=minf(Course.END,p.d+lead*(1.+.66*i)+scan_range*.085*i)
			var point:=_guide(d)
			if n==1 and point.y>=Course.altitude(d)-10.:break
			point.x+=_trim.x*9.
			var terrain_y:float=terrain.ground_y(point+side*signf(p.bank))+drop
			if n==3:
				terrain_y=maxf(terrain_y,maxf(terrain.ground_y(point+side),terrain.ground_y(point-side)))
			_clearance=maxf(_clearance,terrain_y+2.8-point.y-_trim.y*5.)
	return _clearance

func tracks_course(p)->bool:
	# A missed finish or a deliberate reversal is not an instruction to
	# fly a U-turn. Resume tracking on a forward heading over the course.
	return enabled and p.navigating and p.d<Course.END and p.heading.z<-.32 and not p.airspace.recovering

func direct(p,stick:Vector2,dt:float)->Vector2:
	if pullup>0.:
		pullup=maxf(0.,pullup-dt)
		return Vector2(0.,1.)
	if not enabled or p.stalling:return stick
	_command(stick,dt)
	if not tracks_course(p):
		yaw_rate=0.
		pitch_rate=0.
		return Vector2(lerpf(intent.x*.81,stick.x,_blend.x),lerpf(intent.y*.61,stick.y,_blend.y))
	var speed:=maxf(p.speed,55.)
	var limit:float=turn_limit(level)*relay_authority*p.skills.vector_gain()
	var lead:=clampf(speed*(.22+.037*level)+speed*speed*.00040,28.,167.)
	var d:float=p.d
	var here:=_guide(d)
	var ahead:=_guide(d+lead)
	var next:=_guide(d+lead*2.)
	var slope:Vector3=(ahead-here)/lead
	var curve:Vector3=(next-2.*ahead+here)/(lead*lead)
	# Tangent and curvature feed-forward plus a bounded cross-track PD
	# correction. Preview is continuous through gates, even at high speed.
	slope-=.5*lead*curve
	var ease:=smoothstep(0.,maxf(lead*1.4,45.),Course.END-d)
	var offset:=_trim*Vector2(9.,5.)*ease
	offset.y+=_terrain(p,dt,lead)
	var error:=Vector2(here.x-p.actual.x,here.y-p.actual.y)+offset
	var omega:=3.5+.36*level
	var yaw:=atan(slope.x)+atan2(error.x*omega*.52-p.systems.slip.x*p.gust_factor,speed)
	var pitch:=atan2(slope.y,sqrt(1.+slope.x*slope.x))+atan2(error.y*omega*.52-p.systems.slip.y*p.gust_factor,speed)
	var fwd:float=clampf(-p.heading.z,.0,1.)*speed
	var yaw_cmd:=wrapf(yaw-p.yaw,-PI,PI)*2.*omega+curve.x*fwd/(1.+slope.x*slope.x)
	var elev_cmd:float=(pitch-p.gamma)*2.*omega+curve.y*fwd
	yaw_cmd=clampf(yaw_cmd,-limit,limit)
	elev_cmd=clampf(elev_cmd,-.61*relay_authority,.78*relay_authority)
	var authority:=clampf(164./speed,.63,1.2)
	# An emphatic input releases just the requested axis. Until it eases
	# back below the release threshold no opposing command can leak in.
	if _owned.x>0. and yaw_cmd*stick.x<0.:yaw_cmd=0.
	if _owned.y>0. and elev_cmd*stick.y<0.:elev_cmd=0.
	yaw_cmd=lerpf(yaw_cmd,stick.x*limit*.66*authority,_blend.x)
	elev_cmd=lerpf(elev_cmd,stick.y*p.pitch_limit()*authority,_blend.y)
	yaw_rate=move_toward(yaw_rate,yaw_cmd,dt*(6.8+14.*_owned.x))
	pitch_rate=move_toward(pitch_rate,elev_cmd,dt*(5.6+12.*_owned.y))
	var bank:=atan2(yaw_rate*speed,p.G*p._turn_gain)
	return Vector2(clampf(bank/p._bank_limit,-.83,.83),0.)
