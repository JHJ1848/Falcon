extends RefCounted
## One dispatch ledger per run. Only aircraft state travels on individual
## tails. Card levels, combinations, claims and score live on the sortie.
const Endurance=preload("res://fleet/endurance.gd")
var active:=0
var selection:=0
var tanks:=[1.,1.,1.]
var wear:=[0.,0.,0.]
var spent:=[false,false,false]
var completed:=[0,0,0]
var stops:=0
var mileage:=0.
var ready:=false
var service:=false
var repair:=false
var aircraft:=[]
var previous:={}

func start(frame:int):
	active=frame
	selection=frame
	aircraft.clear()
	for i in Profile.catalog.size():
		var kit:Dictionary=Profile.depot.stats(i,Profile.levels[i])
		var levels:Array=Profile.levels[i]
		var trim:float=Profile.logbook.Tune.sprint_delta(i,Profile.logbook.fleet[i].maps)
		var speed:float=Profile.Design.sprint(i,levels)+kit.speed+trim
		aircraft.append({"kit":kit,"speed":speed,"fuel":kit.fuel,"idle":Endurance.range_km(i,kit)})

func apply(p):
	if aircraft.is_empty():start(p.frame_id)
	p.engine.fuel_kg=aircraft[active].fuel*.5*tanks[active]
	p.endurance.depart(p,wear[active])
	p.computer.spent=spent[active]
	p._sprint-=wear[active]*6.

func dock(p,stage:Dictionary,run):
	if ready or stops!=stage.leg:return
	completed[active]+=1
	stops+=1
	mileage+=stage.length
	previous={"frame":active,"distance":stage.length,"time":p.clock,"peak":p.peak_speed,"perfect":p.perfect,
		"chain":run.max_chain,"fuel":p.engine.fuel_kg*2.,"score":run.score}
	spent[active]=p.computer.spent
	var free:float=.54 if stage.leg%5==4 else .18
	tanks[active]=clampf(p.engine.fuel_kg*2./aircraft[active].fuel+free,.28,1.)
	wear[active]=clampf(wear[active]+.038+p.systems.heat*.16+stage.length*.000004,0.,1.)
	selection=active
	service=false
	repair=false
	ready=true

func choose_frame(i:int):
	if not ready or i<0 or i>=aircraft.size() or not Profile.owned[i] or i==selection:return
	selection=i
	service=false
	repair=false

func cost()->int:return int(service)+int(repair)

func reserve(i:int)->float:
	return minf(1.,tanks[i]+(.52 if service and i==selection else 0.))

func damage(i:int)->float:
	return 0. if repair and i==selection else float(wear[i])

func redline(i:int,build)->float:
	var wear_rate:=damage(i)
	var sprint:float=aircraft[i].speed+build.stat("thrust")-6.*wear_rate
	return Profile.Design.redline(sprint,aircraft[i].kit,wear_rate)

func estimate(i:int)->float:
	return reserve(i)*aircraft[i].idle/(1.+.24*damage(i))

func order(kind:String,available:int)->bool:
	if not ready:return false
	if kind=="fuel" and (service or (tanks[selection]<.998 and available>cost())):
		service=not service
		return true
	if kind=="repair" and (repair or (wear[selection]>.001 and available>cost())):
		repair=not repair
		return true
	return false

func deploy(build)->bool:
	if not ready or build.opened or not Profile.owned[selection] or build.parts<cost():return false
	active=selection
	tanks[active]=reserve(active)
	wear[active]=damage(active)
	build.parts-=cost()
	service=false
	repair=false
	ready=false
	return true

func links(i:int,build)->PackedStringArray:
	var names:=PackedStringArray()
	var modules:Array=aircraft[i].kit.ids
	var active_cards:=0
	var dormant:=0
	var available:=0
	for id:String in build.Data.INTERFACES:
		var online:bool=build.online(id,i)
		if online:available+=1
		if not build.has(id):continue
		if online:active_cards+=1
		else:dormant+=1
	if available>0:names.append("专属   %d 在役 / %d 兼容"%[active_cards,available])
	if dormant>0:names.append("%d 休眠"%dormant)
	if "gimbal" in modules:names.append("矢量返推" if build.has("ramjet") else "偏转尾套  +  超燃冲压")
	if "core" in modules:names.append("日蚀过载" if build.has("eclipse") else "能源核  +  日蚀核心")
	return names
