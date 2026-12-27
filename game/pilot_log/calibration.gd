extends RefCounted

# User-fitted changes are measured from the equipped hardware. A license is
# permanent on one airframe. Only one map in each row can be flown at a time.
const Skills=preload("res://systems/abilities.gd")
const Avionics=preload("res://systems/avionics.gd")
enum {ENGINE, AERO, FUEL, SKILL_Q, SKILL_E}
const STATIONS=["动力","气动","燃油","Q","E"]
const ICONS=["engine","wings","6","cycle","launch"]
const BASE_COST=[1250,950,1100,1350,1550]
const RANKS=[[1,2],[1,3],[2,3],[2,4],[3,5]]
const MAPS=[
	["标准推力","冲刺喷注","长航巡弋"],
	["标准翼面","滚转优先","进近增升"],
	["标准油路","持续供油","快充回路"],
	["标准程序","延长激活","快速周转"],
	["标准程序","延长激活","快速周转"]
]
# NF combines short sprints with low-speed handling, KX has the largest
# high-end gain, and VX trades top speed for roll authority and endurance.
const SPRINT_GAIN=[12,16,10]
const WET_PENALTY=[18,21,16]
const LEAN_GAIN=[12,10,16]
const ROLL_GAIN=[14,11,19]
const LIFT_GAIN=[5,4,6]
const BOOST_GAIN=[1.25,1.10,1.60]
const DURATION_FACTOR=[1.,1.25,.88]
const RESET_FACTOR=[1.,1.12,.82]
const STOCK=[0,0,0,0,0]

static func title(frame:int,station:int)->String:
	if station<SKILL_Q:return STATIONS[station]
	return STATIONS[station]+"  "+Skills.KIT[frame*2+station-SKILL_Q].title

static func price(station:int,option:int)->int:
	return 0 if option==0 else BASE_COST[station]+(option-1)*450

static func required(station:int,option:int)->int:
	return 1 if option==0 else RANKS[station][option-1]

static func roll_factor(frame:int,option:int)->float:
	if option==1:return 1.+ROLL_GAIN[frame]*.01
	return .93 if option==2 else 1.

static func skill_cd(frame:int,slot:int,option:int,scheduler:int)->float:
	return Skills.KIT[frame*2+slot].cooldown*RESET_FACTOR[option]*(1.-scheduler*Avionics.REDUCTION)

static func skill_time(frame:int,slot:int,option:int)->float:
	return Skills.KIT[frame*2+slot].duration*DURATION_FACTOR[option]

static func recharge_factor(option:int)->float:
	return 1.15 if option==2 else 1.

# The profile has just made an independent engine data copy. Never mutate
# the shared JSON or the six stock skill definitions in the process.
static func dry_ratio(frame:int,maps:Array)->float:
	return 1.-LEAN_GAIN[frame]*.01 if maps[ENGINE]==2 else 1.

static func configure(p,frame:int,maps:Array):
	var engine=p.engine
	if maps[ENGINE]==1:
		engine.data.tsfc_wet*=1.+WET_PENALTY[frame]*.01
	elif maps[ENGINE]==2:
		var ratio:=dry_ratio(frame,maps)
		engine.data.tsfc_wet*=ratio
		engine.data.tsfc_dry*=ratio
	if "computer" in p:
		p.computer.recharge*=recharge_factor(maps[FUEL])
	for slot in 2:
		var option:int=maps[SKILL_Q+slot]
		p.skills.duration_factor[slot]=DURATION_FACTOR[option]
		p.skills.reset_factor[slot]=RESET_FACTOR[option]

static func sprint_delta(frame:int,maps:Array)->float:
	var engine:float=SPRINT_GAIN[frame] if maps[ENGINE]==1 else (-5. if maps[ENGINE]==2 else 0.)
	return engine-(6. if maps[FUEL]==1 else 0.)

static func duration_delta(frame:int,maps:Array)->float:
	if maps[FUEL]==1:return BOOST_GAIN[frame]
	return -.6 if maps[FUEL]==2 else 0.

static func stall_delta(frame:int,option:int)->float:
	return -float(LIFT_GAIN[frame]) if option==2 else 0.

# Aviator.setup has already established the wing, tank and drag baselines.
static func handling(p,maps:Array):
	var i:int=p.frame_id
	p._sprint+=sprint_delta(i,maps)
	p._duration+=duration_delta(i,maps)
	if maps[AERO]==1:p._loss*=1.18
	elif maps[AERO]==2:
		p._clean_stall+=stall_delta(i,maps[AERO])
		p.stall_speed=p._clean_stall

# Benefits and costs use the same constants as the integrator. Signed
# differences avoid implying a total top speed for a plane in a dive.
static func trade(frame:int,station:int,option:int)->Array:
	if option==0:return ["原厂参数","无额外损耗"]
	match station:
		ENGINE:
			if option==1:return ["加力上限  +%.1f km/h"%(SPRINT_GAIN[frame]*3.6),"加力油耗  +%d%%"%WET_PENALTY[frame]]
			return ["全程油耗  −%d%%"%LEAN_GAIN[frame],"加力上限  −18 km/h"]
		AERO:
			if option==1:return ["滚转速率  +%d%%"%ROLL_GAIN[frame],"机动阻力  +18%"]
			return ["失速临界  −%.1f km/h"%(LIFT_GAIN[frame]*3.6),"滚转速率  −7%"]
		FUEL:
			if option==1:return ["连续加力  +%.2f s"%BOOST_GAIN[frame],"加力上限  −21.6 km/h"]
			return ["能量恢复  +15%","连续加力  −0.60 s"]
		_:
			if option==1:return ["生效时长  +25%","技能冷却  +12%"]
			return ["技能冷却  −18%","生效时长  −12%"]
