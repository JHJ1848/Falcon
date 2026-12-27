extends RefCounted
## One instance per relay attempt. Never serialize the generator, loadout,
## draft or wallet to Profile. Terrain and card rolls have separate streams.
const Data=preload("res://career/relay/catalog.gd")
const Depot=preload("res://fleet/depot.gd")
const Stages=preload("res://career/stages.gd")
enum { GATES, SPRINT, CROSSWIND, CACHE, ELITE, STATION }
const EVENTS=["航门连线","限时突围","侧风走廊","失联信号","精英航线","前沿补给站"]
const TARGETS=["穿过航门","剩余时间","加力穿门","回收紫环","穿过金环","收集信标"]
const TYPE_REWARD=[1,2,2,3,3,1]
const COST=2
const STAKE=2
const SALVAGE=3
var rng:=RandomNumberGenerator.new()
var route_seed:=0
var bay=preload("res://fleet/dispatch.gd").new()
var levels:Dictionary={}
var offers:Array[String]=[]
var supplies:Dictionary={}
var evolutions:Array[String]=[]
var locked:=-1
var parts:=2
var free_rolls:=0
var paid_rolls:=0
var rescued:=false
var remaining:=0
var banked:=0
var wins:=0
var elites:=0
var picks:=0
var successes:=0
var contract:=false
var wager:=false
var opened:=false
var won_task:=false
var spoils:=0
var cache_drop:=""
var floor_grade:=0
var last_title:=""
var next_stage:Dictionary={}
var progress:=0.
var last_goal:=""

func _init(fixed_seed:int=-1):
	if fixed_seed<0:rng.randomize()
	else:rng.seed=fixed_seed
	route_seed=rng.randi_range(0,900001)

func level(id:String)->int:
	return int(levels.get(id,0))

func has(id:String)->bool:
	return levels.has(id)

func hardware(id:String,frame:=-1)->String:
	if bay.aircraft.is_empty() or id not in Data.INTERFACES:return ""
	return Data.mounted(id,bay.aircraft[frame if frame>=0 else bay.active].kit.ids)

func online(id:String,frame:=-1)->bool:
	return id not in Data.INTERFACES or hardware(id,frame)!=""

func stat(id:String)->float:
	if not levels.has(id) or not online(id):return 0.
	return Data.value(id,level(id))

func charges(id:String)->bool:
	return supplies.has(id)

func build_size()->int:
	var total:=0
	for id in levels:
		if not Data.RECIPES.has(id):total+=level(id)
	return total

func dominant()->String:
	var counts:=[0,0,0,0,0,0,0]
	if levels.is_empty():return "原装"
	for id in levels:
		counts[Data.CARDS[id][Data.SCHOOL]]+=level(id)+(3 if Data.RECIPES.has(id) else 0)
	return Data.SCHOOLS[counts.find(counts.max())]

func stage_for(index:int)->Dictionary:
	var spec:=Stages.get_stage(9,index)
	var weather_rng:=RandomNumberGenerator.new()
	weather_rng.seed=route_seed+index*10291
	var event:int
	if index==0:event=GATES
	elif (index+1)%5==0:event=STATION
	elif (index+1)%4==0:event=ELITE
	elif index==1:event=SPRINT
	else:event=weather_rng.randi_range(GATES,CACHE)
	# Geometry depends on route seed, never on how many times we redraw.
	if index>0:
		spec.seed+=route_seed
		spec.weather=weather_rng.randi_range(0,2)
	if event==CROSSWIND:spec.weather=1
	var difficulty:=minf(1.,float(index)/15.)
	var wind:=0.
	if index>1 and event!=STATION:wind=1.6+3.4*difficulty
	if event in [CROSSWIND,ELITE]:wind+=4.8
	spec["event"]=event
	spec["wind"]=wind
	spec["front"]=event in [CROSSWIND,ELITE] or (index>6 and event!=STATION and weather_rng.randf()<.39)
	spec["goal"]=[mini(spec.gate_count,2+index/4),ceili(spec.length/(162.+difficulty*20.)),
		mini(spec.gate_count,3+index/6),2+mini(index/10,2),2+mini(index/8,3),4][event]
	spec["brief"]=EVENTS[event]+"    /    "+objective(spec)
	return spec

static func objective(spec:Dictionary)->String:
	return (["穿越 %d 道航门","%d 秒内抵达","加力穿过 %d 道门","回收 %d 个紫环","穿过 %d 个金环","收集 %d 枚信标"][spec.event])%spec.goal

static func unit(spec:Dictionary)->String:
	return ["门","秒","门","环","环","枚"][spec.event]

static func metric(spec:Dictionary,p,run)->float:
	match int(spec.event):
		SPRINT:return p.clock
		ELITE,CACHE,CROSSWIND:return run.relay_hits
		STATION:return run.segment_collected
	return p.passed

func arrive(spec:Dictionary,p,run)->bool:
	if opened or spec.leg!=banked or not p.victory:return false
	progress=metric(spec,p,run)
	won_task=progress<=float(spec.goal) if spec.event==SPRINT else progress>=float(spec.goal)
	last_goal=objective(spec)
	banked+=1
	spoils=1
	floor_grade=0
	cache_drop=""
	var extra_rolls:=0
	var second:bool=spec.event==STATION
	if banked>=6:spoils+=level("credit")
	if won_task:
		wins+=1
		spoils+=int(TYPE_REWARD[spec.event])
		if spec.event==ELITE:elites+=1
		if spec.event in [ELITE,CACHE]:floor_grade=3
		if spec.event==CACHE:
			# A lost flight recorder's contents are fixed by the route.
			# Rolling cards never rerolls a black box.
			match posmod(spec.seed*7+route_seed*3,3):
				0:
					cache_drop="黑箱   /   额外零件 +3"
					spoils+=3
				1:
					cache_drop="黑箱   /   免费刷新 +2"
					extra_rolls=2
				2:
					cache_drop="黑箱   /   追加选卡"
					second=true
		if contract:
			spoils+=STAKE*3
			floor_grade=4
			successes+=1
	parts+=spoils
	contract=false
	wager=false
	next_stage=stage_for(banked)
	supplies.clear()
	locked=-1
	offers.clear()
	free_rolls=int(stat("cache"))+int(spec.event==STATION)+extra_rolls
	paid_rolls=0
	remaining=2 if second and _pool().size()>3 else 1
	if second and remaining==1:
		free_rolls+=1
		parts+=SALVAGE
		spoils+=SALVAGE
		cache_drop="补给折算   /   额外零件 +3"
	opened=true
	_deal(false)
	return true

func copies()->String:
	# Prefer a breakthrough. Ties use the installation order, so the
	# preview, confirmation and actual target always agree.
	var target:=""
	var priority:=-1
	for id:String in levels:
		var lv:=level(id)
		if lv>=Data.maximum(id) or not online(id):continue
		var score:int=lv*10+Data.CARDS[id][Data.GRADE]
		if score>priority:
			priority=score
			target=id
	return target

func can_evolve(result:String,with_id:="")->bool:
	if has(result) or (result==Data.SECRET and elites==0):return false
	for id:String in Data.RECIPES[result]:
		if not has(id) and id!=with_id:return false
	return true

func link(id:String)->String:
	if id in Data.INTERFACES:
		var unit:=hardware(id)
		return "挂载联动   /   "+str(Depot.MODULES[unit][Depot.TITLE]) if unit!="" else "等待兼容插件"
	var result:=Data.recipe(id)
	if result.is_empty() or has(result):return ""
	if result==Data.SECRET and elites==0:return "隐藏图谱  ·  完成精英目标"
	var count:=0
	for other:String in Data.RECIPES[result]:
		if has(other) or other==id:count+=1
	return ("进化  " if count==3 else "%d / 3   "%count)+str(Data.CARDS[result][Data.NAME])

func _pool()->Array[String]:
	var normal:Array[String]=[]
	var service:Array[String]=[]
	for id:String in Data.CARDS:
		if Data.RECIPES.has(id) or level(id)>=Data.maximum(id) or not online(id):continue
		if id=="copy" and copies().is_empty():continue
		if id in ["charge","field","double"]:
			if not supplies.has(id):service.append(id)
			continue
		normal.append(id)
	if normal.size()<7 or banked%5==0:normal.append_array(service)
	return normal

func _weight(id:String)->float:
	var data:Array=Data.CARDS[id]
	var grade:=Data.tier(id,level(id)+1)
	var w:float=[1.25,1.08,.71,.34,.115,.04][grade]
	w*=1.+minf(2.4,banked*.085)*float(grade)*.31
	var result:=Data.recipe(id)
	if not result.is_empty() and not has(id):
		var found:=0
		for part:String in Data.RECIPES[result]:
			if has(part):found+=1
		w*=[1.,1.75,3.65][found]
	elif has(id):w*=1.45
	if id in ["low","skim","gate"] and int(next_stage.event)==ELITE:w*=1.45
	if id=="weather" and next_stage.wind>=5.:w*=2.8
	if id=="sink" and next_stage.region==2:w*=1.8
	if id=="forge" and not has("shield"):w*=.75
	if id=="copy":w*=.72
	if id in Data.INTERFACES:w*=2.25
	if not bay.aircraft.is_empty():
		var fit:Array=bay.aircraft[bay.active].kit.ids
		if "gimbal" in fit and id in Data.RECIPES.ramjet:w*=1.68
		if "core" in fit and id in Data.RECIPES.eclipse:w*=1.72
	return w

func _draw_one(pool:Array[String],minimum:int)->String:
	var eligible:Array[String]=[]
	for id:String in pool:
		if Data.tier(id,level(id)+1)>=minimum:eligible.append(id)
	# When all cards of a grade are installed use the best remaining grade.
	if eligible.is_empty():return _draw_one(pool,minimum-1)
	var weights:=PackedFloat32Array()
	for id:String in eligible:weights.append(_weight(id))
	return eligible[rng.rand_weighted(weights)]

func _deal(refresh:bool):
	var old:=offers.duplicate()
	var pool:=_pool()
	var pin:=""
	if locked>=0:
		pin=old[locked]
		pool.erase(pin)
	offers.clear()
	var floor_used:=false
	for i in 3:
		if i==locked:
			offers.append(pin)
			continue
		var fresh:Array[String]=[]
		if refresh:
			for id:String in pool:
				if id not in old:fresh.append(id)
		var pick:=_draw_one(fresh if not fresh.is_empty() else pool,0 if floor_used or refresh else floor_grade)
		offers.append(pick)
		pool.erase(pick)
		floor_used=true

func can_roll()->bool:
	if not opened or _pool().size()<=3:return false
	return parts>=roll_cost()+(STAKE if wager else 0)

func roll_cost()->int:
	return 0 if free_rolls>0 else mini(6,COST+paid_rolls)

func reroll()->bool:
	if not can_roll():return false
	if free_rolls>0:free_rolls-=1
	else:
		parts-=roll_cost()
		paid_rolls+=1
	_deal(true)
	return true

func pin(index:int)->bool:
	if not opened or index<0 or index>=offers.size():return false
	locked=-1 if locked==index else index
	return true

func bet()->bool:
	if not opened or (not wager and parts<STAKE):return false
	wager=not wager
	return true

func _evolve()->Array[String]:
	var unlocked:Array[String]=[]
	for result:String in Data.RECIPES:
		if can_evolve(result):
			levels[result]=1
			evolutions.append(result)
			unlocked.append(result)
	return unlocked

# A selected offer is consumed synchronously. The view can play, skip or
# interrupt the ceremony without ever invoking this transaction again.
func choose(index:int)->Dictionary:
	if not opened or index< -1 or index>=offers.size():return {}
	var id:="" if index<0 else offers[index]
	if not online(id):return {}
	var copied:=""
	if id.is_empty():
		parts+=SALVAGE
		remaining=0
	else:
		if id=="copy":
			copied=copies()
			if copied.is_empty():return {}
			levels[copied]=level(copied)+1
		elif id in Data.ONCE:supplies[id]=true
		else:levels[id]=level(id)+1
		picks+=1
		remaining-=1
	var upgrades:=_evolve()
	var award:={"id":id,"copy":copied,"evolved":upgrades,"tier":0,"second":false}
	if not id.is_empty():
		award.tier=Data.tier(id,maxi(1,level(id)))
	last_title=str(Data.CARDS[id][Data.NAME]) if not id.is_empty() else "拆解补给"
	if not upgrades.is_empty():last_title=Data.CARDS[upgrades[-1]][Data.NAME]
	locked=-1
	offers.clear()
	if remaining>0 and _pool().size()>=3:
		floor_grade=0
		_deal(false)
		award.second=true
	else:
		remaining=0
		opened=false
		contract=wager
		if contract:parts-=STAKE
		wager=false
	return award

func rank_title()->String:
	if elites>=2 and evolutions.size()>=2:return "S+   空域主宰"
	if banked>=6 and not evolutions.is_empty():return "S   王牌领航"
	if banked>=4 or wins>=3:return "A   精英编队"
	if banked>=2:return "B   长航先锋"
	return "C   初试锋芒"

func summary()->Dictionary:
	return {"rating":rank_title(),"school":dominant(),"picks":picks,"links":evolutions.size(),
		"banked_m":bay.mileage,"airframe":bay.active,"by_frame":bay.completed.duplicate(),
		"objectives":wins,"elite":elites,"bonus_pct":int(stat("credit"))}
