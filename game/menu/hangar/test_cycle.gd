extends RefCounted
## One virtual test stand, separated from the flight model and the purchase path.
const MODES := [
	["全程","启动","喷射","加力","过载","冷却","进气","怠速"],
	["全程","偏航","配平","联动","高速"],
	["全程","襟翼","滚转","减速","涡流"],
	["全程","解锁","开舱","散热","应力"],
	["全程","升盖","通电","校准","自检","舱内"],
	["全程","开罩","搜索","跟踪","锁定"],
	["全程","接驳","开阀","注油","输送"],
	["全程","照射","散射","吸收","回波"]
]
const DESCRIPTIONS := [
	["双转子待机","涡轮启动","稳定喷射","加力燃烧","极限过载","停机冷却","进气道检查","怠速运转"],
	["方向控制","方向舵偏转","配平调节","舵面联动","高速气流"],
	["机翼控制","襟翼展开","副翼联动","减速板升起","翼尖凝结"],
	["机体结构","检修锁解锁","设备舱开启","百叶散热","应力分布"],
	["航电自检","舱盖升起","仪表通电","视轴校准","平视显示自检","舱内巡检"],
	["相控阵","雷达罩展开","电子扫描","目标跟踪","目标锁定"],
	["供油系统","加油接口伸出","阀门开启","燃油注入","油路输送"],
	["复合蒙皮","入射波","表面散射","吸收测量","回波分析"]
]
var activity:=PackedFloat32Array()
var power:=PackedFloat32Array()
var cycles:=PackedFloat32Array()
var slot:=-1
var mode:=0
var delay:=0.
var run:=false
var latched:=false
var _elapsed:=0.
var _duration:=0.
var _initial:=0.
var _time_factor:=1.

func _init() -> void:
	activity.resize(8)
	power.resize(8)
	cycles.resize(8)

func select(index:int, start:bool, level:int, frame:int) -> void:
	stop()
	slot=index
	mode=0
	configure(level,frame)
	if start:begin(false)

func configure(level:int, frame:int) -> void:
	_time_factor=1.+float(level-1)*.037+[0.,.058,-.033][frame]

func begin(held:bool, wait:float=0.) -> void:
	if slot<0:return
	run=true
	delay=wait
	latched=held
	_elapsed=0.
	_duration=6.5 if slot==0 and mode==0 else (4.62 if mode==0 else 3.88)
	_initial=power[slot]
	if activity[slot]<=.001:cycles[slot]=0.

func release(sustained:bool) -> void:
	latched=false
	if sustained:stop()

func stop() -> void:
	delay=0.
	latched=false
	run=false

func intake() -> bool:
	return slot==0 and mode==6

func cockpit() -> bool:
	return slot==4 and mode==5

func next() -> void:
	mode=posmod(mode+1,MODES[slot].size())
	begin(false)

func label() -> String:
	return MODES[slot][mode] if slot>=0 else ""

func phase_name(frame:int) -> String:
	if slot<0:return ""
	var step:=0
	if run or activity[slot]>.05:
		if slot==0 and run and mode in [6,7]:return DESCRIPTIONS[0][mode]
		if cockpit() and run:return DESCRIPTIONS[4][5]
		if slot!=0 and (not run or not latched and _elapsed>=_duration-.66):return "机构复位"
		var scale:=power[slot]
		step=clampi(roundi(scale*4.) if slot in [1,2] else ceili(scale*4.-.055),1,4)
		if slot==0:
			if mode==5 or (not run or mode==0 and _elapsed>=5. and not latched):step=5
			elif scale>=.86:step=4
			elif scale>=.59:step=3
			elif scale>=.31:step=2
			else:step=1
		if slot==1 and frame==2 and step==1:return "分裂式方向舵"
	return DESCRIPTIONS[slot][step]

func _program(t:float) -> float:
	var engine:=slot==0
	if engine and mode==7:
		return lerpf(_initial,.129,smoothstep(0.,.953,t*_time_factor))
	if intake():
		return lerpf(_initial,.295,smoothstep(0.,1.26,t*_time_factor))
	if cockpit():
		return lerpf(_initial,1.,smoothstep(0.,1.83,t*_time_factor))
	if mode==5:
		if latched:t=fmod(t,4.4)
		return lerpf(_initial,.57,smoothstep(0.,.59,t))*(1.-smoothstep(.69,2.16,t))
	if mode!=0:
		var target:float=[0.,.24,.50,.80,1.][mode] if engine else mode*.25
		return lerpf(_initial,target,smoothstep(.0,(.45+.29*mode)/_time_factor,t))
	if engine:
		var s:=t*_time_factor
		var power_step:=lerpf(_initial,.235,smoothstep(.05,1.,s))
		power_step=lerpf(power_step,.505,smoothstep(1.03,1.78,s))
		power_step=lerpf(power_step,.79,smoothstep(2.29,2.94,s))
		power_step=lerpf(power_step,1.,smoothstep(3.48,4.09,s))
		if not latched and t>5.:power_step*=1.-smoothstep(5.,6.38,t)
		return power_step
	return lerpf(_initial,0.,smoothstep(.0,.46,t))+smoothstep(.0,3.24,t*_time_factor)

func tick(dt:float) -> void:
	if delay>0.:delay=maxf(0.,delay-dt)
	for i in 8:
		if i!=slot or not run or delay>0.:
			activity[i]=move_toward(activity[i],0.,dt*2.58)
			power[i]=move_toward(power[i],0.,dt*2.88)
			continue
		cycles[i]+=dt
		_elapsed+=dt
		if not latched and _elapsed>=_duration:
			stop()
			activity[i]=0.
			power[i]=0.
			continue
		var engage:=minf(1.,activity[i]+dt*2.82)
		var release_amount:=1. if latched else 1.-smoothstep(_duration-.66,_duration,_elapsed)
		activity[i]=minf(engage,release_amount)
		power[i]=clampf(_program(_elapsed),0.,1.)*release_amount
