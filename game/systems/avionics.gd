extends RefCounted

# Stored separately from the eight mechanical parts. Prices are indexed by
# current level. The basic flight director is installed on every airframe.
const Course=preload("res://course.gd")
enum { DIRECTOR, TERRAIN, SCHEDULER, RECOVERY }
const DEFAULTS=[1,0,0,0]
const MODULES=[
	{"title":"智能领航","icon":"director","code":"NAV","prices":[0,1400,2400],
		"desc":"辅助档跟随航线，自由飞行时稳住姿态"},
	{"title":"地形保护","icon":"shield","code":"GPWS","prices":[1800],
		"desc":"预测触地时自动拉起，每次起飞限一次"},
	{"title":"技能调度","icon":"cycle","code":"SYNC","prices":[1200,2200],
		"desc":"缩短两项机型技能的冷却时间"},
	{"title":"能量回收","icon":"cell","code":"REGEN","prices":[900,1750],
		"desc":"松开加力后，加快能量恢复"}
]
const GAIN=[0.,5.,6.5,8.]
const RESPONSE=[0.,.28,.22,.17]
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
var _next_probe:=0.
var _trim:=Vector2.ZERO

func configure(active:bool,software:Array,skills):
	enabled=active
	level=software[DIRECTOR]
	guard=software[TERRAIN]>0
	recharge=1.+RECHARGE*software[RECOVERY]
	skills.cooldown_scale=1.-REDUCTION*software[SCHEDULER]

func toggle():
	enabled=not enabled
	_trim=Vector2.ZERO
	pullup=0.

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

# Predict a point on the guide, offset by at most 9 m sideways and 5 m up
# or down. Commands are angular rates. Position always integrates from the
# aircraft's actual velocity, including after re-engaging far off course.
func direct(p,stick:Vector2,dt:float)->Vector2:
	if pullup>0.:
		pullup=maxf(0.,pullup-dt)
		return Vector2(0.,1.)
	if not enabled or p.stalling:return stick
	var gain:float=GAIN[level]
	if not p.navigating:
		# No route in exploration. Keep the heading free and damp the stick.
		_trim=_trim.lerp(stick,1.-exp(-gain*dt))
		return _trim*Vector2(.54,.28)
	var lead:float=RESPONSE[level]
	var offset:=stick*Vector2(9.,5.)
	_trim=_trim.lerp(offset,1.-exp(-gain*dt))
	var distance:float=p.speed*lead
	var target:=Course.guide(minf(p.d+distance,Course.END))
	# In the optional low line, offset the centre of the director by the
	# actual vertical reach of the low wing. Manual trim still applies.
	if p.systems.field and not Course.stage.is_empty() and target.y<Course.altitude(p.d+distance)-10.:
		var span:float=Course.SPANS[p.frame_id]*(1.-.19*p.fold)
		var tip:Vector3=target+p.heading.cross(Vector3.UP).normalized()*span*signf(p.bank)
		var limit_y:float=p.systems.field.game.valley.ground_y(tip)+span*absf(sin(p.bank))+2.55
		target.y=maxf(target.y,limit_y)
	if p.d+distance<Course.END:target+=Vector3(_trim.x,_trim.y,0.)
	var aim:Vector3=target-p.actual
	var azimuth:=atan2(aim.x,-aim.z)
	var elevation:=atan2(aim.y,Vector2(aim.x,aim.z).length())
	var limit:=turn_limit(level)
	yaw_rate=clampf(wrapf(azimuth-p.yaw,-PI,PI)*gain,-limit,limit)
	pitch_rate=clampf((elevation-p.gamma)*gain,-.61,.78)
	# Bank into the bend proportionally to the requested lateral acceleration.
	var bank:=atan2(yaw_rate*p.speed,p.G*p._turn_gain)
	return Vector2(clampf(bank/p._bank_limit,-.78,.78),0.)
