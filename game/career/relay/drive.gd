extends RefCounted
## Temporary equipment on a newly configured pilot. All clocks are simulation
## clocks; menus, photo mode and replay never spend power or consume charges.
const Data=preload("res://career/relay/catalog.gd")
const Build=preload("res://career/relay/loadout.gd")
const Course=preload("res://course.gd")
var game
var b:Build
var shields:=0
var capacity:=0
var rewinds:=0
var repair:=0
var recharge:=0.
var free_until:=0.
var gate_until:=0.
var skim_until:=0.
var over_until:=0.
var invincible:=0.
var slowed_until:=0.
var slow_ready:=0.
var slow:=1.
var arm_ratio:=0.
var wind:=0.
var storm:=false
var front:=0.
var gust:=Vector3.ZERO
var agl:=0.
var _sample:=0.
var _safe:Array[Dictionary]=[]
var _low_metres:=0.
var _speed:=0.
var _gates:=0
var _beacons:=0
var _last_probe:=0.
var _was_hot:=false
var _event_ping:=false
var _prev_command:=false
var _tint:=Color.WHITE
var flash:=0.
var hit:=0.
var title:=""
var title_until:=0.
var alert:=""
var scanner:=0.
var sound_pitch:=1.
var force:=0.
const RING_RADIUS:=3.68
var rings:=PackedVector3Array()
var collected:=0
var _origin:=Vector3.ZERO
var interfaces=preload("res://career/relay/interfaces.gd").new()
var corridor=preload("res://career/relay/corridor.gd").new()

func install(host,build:Build):
	game=host
	b=build
	var p=host.pilot
	var run=host.run
	var stage:Dictionary=host.stage
	corridor.plan(p,stage)
	interfaces.connect_to(self)
	if stage.leg>0:
		p.energy=1. if b.charges("charge") else (b.stat("cell")*.01 if b.has("cell") else .45)
		if b.charges("charge"):free_until=6.
	p.cooling=false
	p._sprint+=b.stat("thrust")
	p._duration*=1.+b.stat("tank")*.01
	p._loss*=1.+b.stat("foil")*.01
	p.relay_drive_installed=true
	var authority:=1.+.01*b.stat("vector")
	p.roll_gain*=authority
	p._response*=authority
	p._turn_gain*=authority
	p._rates.y+=(authority-1.)*26.
	p.computer.relay_authority*=authority
	if b.has("risk"):p.stability*=.8
	p.skills.reset_factor*=1.+b.stat("delay")*.01
	p.skills.spare=int(b.stat("reserve"))
	p.skills.fired.connect(_skill)
	run.radius+=b.stat("magnet")
	run.multiplier=(1.+b.stat("risk")*.01)*(2. if b.charges("double") else 1.)
	capacity=int(b.stat("shield"))+int(b.charges("field"))+int(b.has("bulwark"))
	shields=capacity
	# Repair can build its first plate even before a shield is installed.
	if b.has("forge"):capacity=maxi(capacity,1)
	rewinds=int(b.has("rewind"))
	scanner=maxf(b.stat("scanner"),p.kit.get("scan",0.))
	sound_pitch=1.+.022*b.level("thrust")+.048*int(b.has("ramjet"))+.033*int(b.has("redline"))
	arm_ratio=clampf((b.level("thrust")+.55*b.level("tank")+b.level("redline"))*.105,0.,.56)
	wind=stage.wind+ (3.6 if b.contract else 0.)
	storm=stage.front or b.contract
	if b.contract:
		# The wager is paid at take-off. Success is measured at the finish.
		run.multiplier*=1.25
	if stage.event in [Build.ELITE,Build.CACHE]:
		# Midway between the gates, inside the director's ±9 m trim.
		# These are optional projected targets, not solid obstacles.
		for i in Course.GATES.size():
			var target:=Course.guide(Course.GATES[0]*(.5+i))
			var side:=1. if posmod(i+stage.seed,2)==0 else -1.
			target.x+=side*(7.35 if stage.event==Build.ELITE else 6.45)
			if stage.event==Build.CACHE:target.y+=2.95
			target.y=maxf(target.y,game.valley.ground_y(target)+5.)
			rings.append(target)
	launched(p)

func launched(p):
	_safe.clear()
	_origin=p.actual
	p.computer.reset_guidance()
	_save(p)
	var stage:Dictionary=game.stage
	announce(Build.EVENTS[stage.event]+"  /  "+Build.objective(stage),Color("b3eaff"),3.)

func announce(text:String,tint:Color,duration:=1.55,cue:=""):
	title=text
	_tint=tint
	title_until=game.pilot.clock+duration
	if cue!="":
		flash=.6
		alert=cue
		if game.relay_fx:game.relay_fx.cue(cue)

func _skill(slot:int):
	var p=game.pilot
	if slot==0 and b.has("surge"):
		var gain:=b.stat("surge")*.01
		p.add_energy(gain)
		p.skills.cooldown.y*=1.-gain
		announce("联动回充   +%d%%"%roundi(100*gain),Color("79ffd0"),1.2,"link")
	if slot==1 and b.has("eclipse"):
		var linked:bool="core" in p.kit.ids
		over_until=p.clock+(6. if linked else 4.)
		free_until=maxf(free_until,over_until)
		announce("日蚀过载   /   6 s  +52 m/s" if linked else "日蚀核心   /   +52 m/s",Data.COLORS[5],1.6,"ignite")

func _save(p):
	_safe.append({"time":p.clock,"at":p.actual,"heading":p.heading,"speed":p.speed,"bank":p.bank})
	if _safe.size()>26:_safe.pop_front()
	_sample=p.clock+.10

func before(p,dt:float):
	var t:float=p.clock
	_origin=p.actual
	var s=p.systems
	flash=maxf(0.,flash-dt)
	hit=maxf(0.,hit-dt)
	if t>=_last_probe:
		_last_probe=t+.05
		agl=p.actual.y-game.valley.ground_y(p.actual)
		if b.has("clock") and t>=slow_ready:
			var nose:Vector3=p.actual+p.heading*p.speed*.44
			var ahead:float=nose.y-game.valley.ground_y(nose)
			if ahead<8. and (ahead<agl or agl<9.):
				slowed_until=t+.83
				slow_ready=t+8.
				announce("危险时隙   /   拉起",Data.COLORS[3],1.15,"time")
	slow=1.+b.stat("clock")*.01 if t<slowed_until else 1.
	if t>=_sample and t>=invincible and s.trick<0 and agl>1.5:_save(p)
	if wind>0.:
		if storm:
			# Fixed weather bands. Long stages meet a succession of fronts.
			var periods:=maxi(1,roundi(Course.END/14500.))
			var fraction:float=fposmod(p.d/Course.END*periods,1.)
			front=1.-smoothstep(.045,.177,minf(absf(fraction-.29),absf(fraction-.71)))
		var k:=wind*lerpf(.57,1.,front) if storm else wind
		gust=Vector3(.78*sin(t*1.5)+.22*sin(t*3.2),.26*cos(1.89*t),.23)*k
		s.slip=Vector3.ZERO if b.has("weather") else gust*(.47 if p.computer.enabled else 1.)
		if b.has("weather"):p.add_energy(b.stat("weather")*.01*dt)
	_speed=p.speed
	p.relay_free=t<free_until and not s.thermal_lock
	var hot:bool=s.heat>=.5 and not s.thermal_lock and b.has("redline")
	p.relay_cost=1.25 if b.has("redline") else 1.
	var extra:float=interfaces.thrust(self,p,dt)
	if hot:extra+=b.stat("redline")
	if agl<15.:extra+=b.stat("low")
	if t<gate_until:extra+=b.stat("gate")
	if t<skim_until:extra+=b.stat("razor")
	if t<over_until:extra+=b.stat("eclipse")
	if b.has("ramjet") and p.engine.burner>.87:extra+=b.stat("ramjet")
	if hot and not _was_hot:announce("红区超频",Data.COLORS[5],1.1,"ignite")
	_was_hot=hot
	var lit:bool=b.has("ramjet") and p.engine.burner>.87
	if lit and not _prev_command:announce("超燃冲压   /   二级加力",Data.COLORS[4],1.1,"ignite")
	_prev_command=lit
	p.relay_speed=extra
	force=clampf(extra/65.,0.,1.)
	if b.has("bulwark") and shields<capacity:
		recharge+=dt
		if recharge>=b.stat("bulwark"):_repair()

func _repair():
	if shields>=capacity:return
	shields+=1
	repair=0
	recharge=0.
	announce("护盾恢复    +1",Data.COLORS[2],1.35,"link")

func after(p,run,dt:float,metres:float):
	var s=p.systems
	corridor.advance(p,self)
	if not rings.is_empty():_intercept(p,run)
	var cooling:=.01*b.stat("sink")*(2. if game.stage.region==2 else 1.)
	s.heat=maxf(0.,s.heat-cooling*dt)
	# The normal career leaves thermal protection to free flight. Relays
	# can regenerate energy indefinitely, so the existing temperature
	# interlock now limits one continuous burn without inflicting damage.
	if s.heat>=.985 and not s.thermal_lock:
		s.thermal_lock=true
		announce("热保护    /    暂停加力",Data.COLORS[5],1.65,"time")
	if not p.burn_command:
		var recovered:=maxf(0.,_speed-p.speed)*.001*b.stat("brake")
		p.add_energy(.01*b.stat("regen")*dt+recovered)
	if agl<15. and metres>0.:
		p.add_energy(.01*b.stat("skim")*dt)
		if b.has("razor"):
			_low_metres+=metres
			if _low_metres>=150.:
				_low_metres-=150.
				p.add_energy(.20)
				if p.clock>=skim_until:announce("掠袭风暴   /   +36 m/s",Data.COLORS[4],1.25,"ignite")
				skim_until=p.clock+4.
	interfaces.recover(self,p,dt,run.segment_collected,_beacons)
	if run.segment_collected>_beacons:
		_beacons=run.segment_collected
		if b.has("cycle"):
			if p.clock>=free_until:announce("闭环永动   /   加力免耗",Data.COLORS[1],1.25,"link")
			free_until=maxf(free_until,p.clock+b.stat("cycle"))
	if p.passed>_gates:
		_gates=p.passed
		var precise:bool=p.events[-1].perfect
		if game.stage.event==Build.CROSSWIND and p.burn_command and p.engine.burner>.50:
			run.relay_hits+=1
			announce("加力过门    +%d"%run.add_points(180),Data.COLORS[1],1.1,"gate")
		if b.has("gate"):
			gate_until=p.clock+(5. if precise else 3.)
			announce("穿门脉冲    +%d m/s"%roundi(b.stat("gate")),Data.COLORS[2],1.1,"gate")
		if precise:
			if "gimbal" in p.kit.ids and b.has("ramjet"):
				p.add_energy(.12)
				p.skills.cooldown.y=maxf(0.,p.skills.cooldown.y-2.)
				announce("矢量返推   /   储能 +12%   E -2 s",Data.COLORS[4],1.1,"link")
			if b.has("forge") and shields<capacity:
				repair+=1
				if repair>=b.stat("forge"):_repair()
			if b.has("chrono"):
				p.skills.cooldown=Vector2.ZERO
				announce("零时锁定    Q / E 就绪",Data.COLORS[3],1.35,"time")
	var spec:Dictionary=game.stage
	if not _event_ping and Build.metric(spec,p,run)>=spec.goal:
		_event_ping=true
		if spec.event==Build.SPRINT:
			if not p.victory:announce("挑战超时    继续飞往终点",Color("ffba70"))
		else:announce("航段目标达成",Color("97f7cb"),1.2,"link")

func _intercept(p,run):
	var dz:float=p.actual.z-_origin.z
	if absf(dz)<.00001:return
	for i in rings.size():
		var target:=rings[i]
		if collected&(1<<i) or absf(target.z-p.actual.z)>absf(dz):continue
		var u:float=(target.z-_origin.z)/dz
		if u<0. or u>1. or _origin.lerp(p.actual,u).distance_squared_to(target)>RING_RADIUS*RING_RADIUS:continue
		collected|=1<<i
		run.relay_hits+=1
		p.add_energy(.12)
		var elite:bool=game.stage.event==Build.ELITE
		var pts:int=run.add_points(450 if elite else 320)
		announce(("精英光环" if elite else "解密信号")+"    +%d"%pts,Data.COLORS[4 if elite else 3],1.15,"gate")

func protect(p,contact)->bool:
	# Never rewind the ledger, clock, fuel, cooldowns or RNG. The trace
	# contains only flight poses. Awarded gates/beacons stay single-use.
	if rewinds<=0 and shields<=0 and (not b.has("phoenix") or b.rescued):return false
	if game.relay_fx:game.relay_fx.impact(contact.point)
	var delay:=.75
	var name:="偏转护盾"
	var color:=Data.COLORS[2]
	var cue:="shield"
	if rewinds>0:
		rewinds-=1
		name="时序回溯"
		delay=b.stat("rewind")
		color=Data.COLORS[3]
		cue="time"
	elif shields>0:shields-=1
	else:
		b.rescued=true
		p.add_energy(1.)
		p.skills.cooldown=Vector2.ZERO
		name="绝境复燃"
		color=Data.COLORS[4]
		cue="ignite"
	var point:Dictionary=_safe.front()
	for snap:Dictionary in _safe:
		if snap.time>p.clock-delay:break
		point=snap
	p.actual=point.at
	p.heading=point.heading
	p.speed=point.speed
	p.bank=point.bank
	if delay<1.:
		# A deflection diverts the jet up, out of a repeated terrain strike.
		p.actual.y=maxf(p.actual.y+10.,game.valley.ground_y(p.actual)+21.)
		p.heading.y=maxf(p.heading.y,.16)
		p.heading=p.heading.normalized()
		p.speed=clampf(p.speed,120.,p._cruise)
		p.bank=0.
	p.roll=p.bank
	p.d=-p.actual.z
	p.pos=Vector2(p.actual.x,p.actual.y)
	p.vel=Vector2(p.heading.x,p.heading.y)*p.speed
	p.yaw=atan2(p.heading.x,-p.heading.z)
	p.gamma=asin(p.heading.y)
	p._pitch_rate=0.
	p.roll_rate=0.
	p.computer.reset_guidance()
	p.systems.trick=-1
	p.stalling=false
	p.failed=false
	p.missed=false
	game.run.previous=p.actual
	_origin=p.actual
	game.run.index=0
	while game.run.index<Course.beacons.size() and p.d>=-Course.beacons[game.run.index].z:game.run.index+=1
	contact.reset_hit()
	game.paths=[[],[]]
	_safe.clear()
	_save(p)
	_last_probe=0.
	invincible=p.clock+.48
	hit=.8
	announce(name,color,1.45,cue)
	return true
