extends RefCounted

# Always inspect a detached pilot. Never swap the player's airframe, levels,
# active stage or Course just to calculate a preview in the hangar.
const Endurance=preload("res://fleet/endurance.gd")
const AVIATOR=preload("res://career/free/pilot.gd")

static func pilot(i:int,levels:Array):
	var trial=AVIATOR.new()
	Profile.configure(trial,i)
	trial.kit=Profile.depot.stats(i,levels)
	trial.engine.fuel_kg=trial.kit.fuel*.5
	trial.roll_gain=(1.+.025*(levels[2]-1))*Profile.logbook.roll_factor(i)
	trial.stability=1.+.04*(levels[1]-1)
	trial.setup({"free":true},levels)
	return trial

static func redline(p)->float:
	return Profile.Design.redline(p._sprint,p.kit)

static func fitted_speed(i:int,kit:Dictionary)->float:
	var base:float=Profile.Design.sprint(i,kit.stages)+Profile.logbook.Tune.sprint_delta(i,Profile.logbook.fleet[i].maps)
	return Profile.Design.redline(base+kit.speed,kit)

static func fleet_stats(i:int)->Array:
	var a=pilot(i,Profile.levels[i])
	return ["%.0f km/h"%(redline(a)*3.6),"%.2f s"%a._duration,"%.0f°/s"%rad_to_deg(a.roll_limit())]

static func comparison(i:int,part:int,upgrade:bool)->Array:
	var levels=Profile.levels[i]
	var trial=levels.duplicate()
	if upgrade:trial[part]=mini(Profile.Design.max_level(i),trial[part]+1)
	var now=pilot(i,levels)
	var after=pilot(i,trial) if upgrade else null
	var rows=[]
	match part:
		0,7:
			rows.append(metric("平飞加力","%.0f","km/h",redline(now)*3.6,redline(after)*3.6 if after else null))
			rows.append(metric("巡航速度","%.0f","km/h",(now._cruise-now.kit.drag*.39)*3.6,(after._cruise-after.kit.drag*.39)*3.6 if after else null))
		1:
			rows.append(metric("回中响应","%.2f","/s",now.bank_response(),after.bank_response() if after else null))
			rows.append(["数值越高，松开转向后机翼回正越快",""])
		2:
			rows.append(metric("最大坡度","%.2f","°",rad_to_deg(now._bank_limit),rad_to_deg(after._bank_limit) if after else null))
			rows.append(metric("滚转上限","%.1f","°/s",rad_to_deg(now.roll_limit()),rad_to_deg(after.roll_limit()) if after else null))
		3:
			rows.append(metric("俯仰速率","%.2f","°/s",rad_to_deg(now.pitch_limit()),rad_to_deg(after.pitch_limit()) if after else null))
			rows.append(metric("机动阻力","%.0f","%",now._loss*100.,after._loss*100. if after else null))
		4,5:
			if part==5:
				var stage=Profile.selected
				rows.append(metric("首关拾取半径" if stage==0 else "信标拾取半径","%.1f","m",AVIATOR.beacon_radius(stage,levels[5])+now.kit.radius,AVIATOR.beacon_radius(stage,trial[5])+after.kit.radius if after else null))
			var reach:float=[445.,680.,900.][Profile.guides]
			rows.append(metric("信标显示距离","%.1f","m",reach*now._guidance,reach*after._guidance if after else null))
			if part==4:rows.append(["提前发现信标，便于规划飞行路线",""])
		6:
			rows.append(metric("加力时长","%.2f","s",now._duration,after._duration if after else null))
			rows.append(metric("经济航程","%.1f","km",Endurance.range_km(i,now.kit),Endurance.range_km(i,after.kit) if after else null))
	return rows

static func metric(title:String,pattern:String,unit:String,value:float,next)->Array:
	var text=pattern%value
	if next!=null:text+="  →  "+pattern%next
	return [title,text+" "+unit]

static func first_mod(i:int)->Dictionary:
	var cheapest=2147483647
	var item=""
	for p in Profile.catalog[i].parts:
		var cost=int(p.levels[0].cr)
		if cost>0 and cost<cheapest:
			cheapest=cost
			item=p.name
	return {"cost":cheapest,"name":item}

static func credits(amount:int)->String:
	var digits=str(amount)
	for index in range(digits.length()-3,0,-3):
		digits=digits.insert(index,",")
	return digits+" CR"

static func budget(i:int)->String:
	var remaining=Profile.credits-int(Profile.catalog[i].price)
	if remaining<0:return "购买还差  %s CR"%Profile.format_cr(-remaining)
	var mod=first_mod(i)
	var info="可升级"+mod.name if remaining>=mod.cost else "首改还差 %s CR"%Profile.format_cr(mod.cost-remaining)
	return "购后余 %s    ·    "%credits(remaining)+info

static func goal()->String:
	for i in range(1,Profile.catalog.size()):
		if Profile.owned[i]:continue
		var f=Profile.catalog[i]
		var shortage=int(f.price)-Profile.credits
		var runs=maxi(0,int(f.need)-Profile.runs[i-1])
		if runs>0:return "解锁%s    ·    %s再完赛或完成任务 %d 次"%[f.name,Profile.catalog[i-1].name,runs]
		if shortage>0:return "解锁%s    ·    还差 %s CR"%[f.name,Profile.format_cr(shortage)]
		return "可在战机列表解锁%s    ·    %s CR"%[f.name,Profile.format_cr(f.price)]
	var count=Profile.stars()
	for i in Profile.PAINT_NEED.size():
		if count<Profile.PAINT_NEED[i]:
			return "涂装「%s」    ·    还差 %d 枚勋章"%[Profile.PAINT_NAMES[i],Profile.PAINT_NEED[i]-count]
	for i in Profile.PAINT_RANK.size():
		if Profile.logbook.rank()<Profile.PAINT_RANK[i]:
			return "涂装「%s」    ·    飞行员 Lv.%d"%[Profile.PAINT_NAMES[i+Profile.PAINT_NEED.size()],Profile.PAINT_RANK[i]]
	return "全部机型及涂装已解锁"
