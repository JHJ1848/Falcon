extends RefCounted

# Part of the garage save. The book owns no files, currency or live scene
# references. Profile commits it with the corresponding reward and run token.
const Tune=preload("res://pilot_log/calibration.gd")
const RANK_XP=[0,140,350,640,1000,1440,1980,2620,3380,4280,5330,6580]
const RANK_TITLES=["学员","见习飞行员","飞行员","资深飞行员","分队长","领航员","飞行教官","中队长","试飞员","首席试飞员","王牌飞行员","夜隼指挥官"]
const ASSIGNMENTS=preload("res://operations/catalog.gd").TITLES
const PAY=[1450,1650,1600,1900,1600,1750,1550,1950,2300]
const FIRST_BONUS=850
const HISTORY_LIMIT=16
const MAX_VALUE=2147483000
enum {FLAME, PANEL, SERIAL}
const PLUMES=["原厂焰","冰蓝","翡翠","绛紫","日蚀","鎏金"]
const COLORS=[Color(1,1,1,0),Color("58ccff"),Color("43ffb1"),Color("bf84ff"),Color("ff6443"),Color("ffbd31")]
const PANELS=["夜航青","琥珀","极光","霜蓝","紫罗兰"]
const PALETTES=[
	["ddfff7","b2d6d3","49797e","14262d"],
	["fff0bc","f9ce92","ae7c45","302119"],
	["dcffca","afe1a8","53996c","112b26"],
	["ebf7ff","aacdff","6188b5","112138"],
	["f6ebff","d4bcff","8c70b2","251c38"]]
const GATES=[[1,2,4,7,10,12],[1,2,4,8,11],[2]]
const FACTORY_NUMBERS=[1,27,9]

var xp:=0
var sites:=0
var landing_zones:=0
var landings:=0
var clean_landings:=0
var history:Array=[]
var fleet:Array=[]
var _operations:Array=[]
var _events:Array=[]

func _init():
	for i in 3:
		fleet.append({"maps":Tune.STOCK.duplicate(),"licenses":[1,1,1,1,1],"flame":0,"panel":0,"serial":-1,
			"sorties":0,"distance":0.,"seconds":0.})
	for i in ASSIGNMENTS.size():_operations.append(_blank())
	for i in 6:_events.append(_blank())

func _blank()->Dictionary:
	return {"attempts":0,"wins":0,"best":0,"xp":0,"credits":0}

func rank()->int:
	return RANK_XP.bsearch(xp,false)

func award(points:int):
	xp=clampi(xp+maxi(0,points),0,MAX_VALUE)

func operation(id:int)->Dictionary:
	return _operations[id].duplicate() if id>=0 and id<_operations.size() else _blank()

func event(id:int)->Dictionary:
	return _events[id].duplicate() if id>=0 and id<_events.size() else _blank()

func bounty(id:int)->int:
	if id<0 or id>=PAY.size():return 0
	return PAY[id]+(FIRST_BONUS if _operations[id].wins==0 else 0)

func discovered(region:int,index:int)->bool:
	return region in [0,1,2] and index in [0,1] and sites&(1<<(region*2+index))!=0

func resolve(id:int,won:bool,points:int,local_event:bool)->Dictionary:
	var record:Dictionary=_events[id] if local_event else _operations[id]
	var score:=clampi(points,0,9999 if local_event else MAX_VALUE)
	var first:bool=won and record.wins==0
	var best:bool=won and (first or record.best<score)
	var cr:=0
	var gain:=0
	record.attempts=mini(MAX_VALUE,record.attempts+1)
	if won:
		if local_event:
			cr=450 if first else 150
			gain=90 if first else 32
		else:
			cr=bounty(id)+mini(600,score/25)
			gain=105+mini(50,score/200)+(90 if first else 0)
		record.wins=mini(MAX_VALUE,record.wins+1)
		record.best=maxi(record.best,score)
		record.xp=mini(MAX_VALUE,record.xp+gain)
		record.credits=mini(MAX_VALUE,record.credits+cr)
		award(gain)
	return {"reward":cr,"xp":gain,"won":won,"score":score,"first":first,"best":best,"duplicate":false}

# One row per completed sortie. Discoveries and timed side objectives are
# credited independently; they must never double-count the time or distance.
func log_flight(frame:int,mode:String,won:bool,seconds:float,distance:float,cr:int,points:int):
	var craft:Dictionary=fleet[frame]
	craft.sorties=mini(MAX_VALUE,craft.sorties+1)
	craft.distance=minf(1.e9,craft.distance+maxf(0.,distance))
	craft.seconds=minf(1.e9,craft.seconds+maxf(0.,seconds))
	history.push_front({"frame":frame,"mode":mode,"won":won,"seconds":maxf(0.,seconds),
		"distance":maxf(0.,distance),"cr":cr,"xp":points})
	if history.size()>HISTORY_LIMIT:history.pop_back()

func return_home(frame:int,region:int,distance:float,seconds:float,clean:bool)->Dictionary:
	var first:bool=landing_zones&(1<<region)==0
	landing_zones|=1<<region
	landings=mini(MAX_VALUE,landings+1)
	if clean:clean_landings=mini(MAX_VALUE,clean_landings+1)
	var gain:=45+(20 if clean else 0)
	var cr:=250+(100 if clean else 0)
	award(gain)
	log_flight(frame,["海岸返航","盆地返航","雪岭返航"][region],true,seconds,distance,cr,gain)
	return {"reward":cr,"xp":gain,"won":true,"score":0,"first":first,"best":false,"duplicate":false}

func _bits(n:int)->int:
	var count:=0
	while n>0:
		n&=n-1
		count+=1
	return count

func surveyed(p)->int:
	return _bits(p.survey[0])+_bits(p.survey[1])+_bits(p.survey[2])

func wins(local_event:=false,distinct:=false)->int:
	var count:=0
	for record in (_events if local_event else _operations):
		count+=int(record.wins>0) if distinct else int(record.wins)
	return count

func badges(p)->Array:
	var mastery:=0
	for i in 3:mastery+=int(p.runs[i]>0)
	return [
		["破晓","完成首项任务","launch",mini(1,wins()),1],
		["全能飞行员","任意七类任务各取一胜","medal",mini(7,wins(false,true)),7],
		["三栖飞行员","三款机型均完赛或完成任务","wings",mastery,3],
		["制图员","发现全部常规地标","director",surveyed(p),9],
		["寻踪者","发现全部隐藏地标","director",_bits(sites),6],
		["绝境应援","六类限时事件各取一胜","cycle",wins(true,true),6],
		["归航","三片空域各返航一次","shield",_bits(landing_zones),3],
		["轻触跑道","五次完美返航","shield",mini(5,clean_landings),5],
		["大满贯","集齐生涯航线勋章","medal",p.stars(),27]
	]

func map_price(frame:int,station:int,option:int)->int:
	if fleet[frame].licenses[station]&(1<<option):return 0
	return Tune.price(station,option)

func roll_factor(frame:int)->float:
	return Tune.roll_factor(frame,fleet[frame].maps[Tune.AERO])

func recharge_factor(frame:int)->float:
	return Tune.recharge_factor(fleet[frame].maps[Tune.FUEL])

func skill_cooldown(frame:int,slot:int,scheduler:int)->float:
	return Tune.skill_cd(frame,slot,fleet[frame].maps[Tune.SKILL_Q+slot],scheduler)

func configure(p,frame:int):
	Tune.configure(p,frame,fleet[frame].maps)

func apply_handling(p):
	Tune.handling(p,fleet[p.frame_id].maps)

func can_equip(kind:int,choice:int)->bool:
	if kind==SERIAL:return choice==-1 or (choice>=0 and choice<=99 and rank()>=GATES[SERIAL][0])
	return kind in [FLAME,PANEL] and choice>=0 and choice<GATES[kind].size() and rank()>=GATES[kind][choice]

func serial(frame:int)->int:
	return fleet[frame].serial

func apply_plume(material:ShaderMaterial,frame:int,preview:=-1):
	var index:int=preview if preview>=0 else fleet[frame].flame
	material.set_shader_parameter("plume_color",COLORS[index])

func instrument_colors(frame:int,preview:=-1)->Dictionary:
	var colors:Array=PALETTES[preview if preview>=0 else fleet[frame].panel]
	return {"ink":Color(colors[0]),"dim":Color(colors[1]),"line":Color(colors[2]),"crt":Color(colors[3])}

func _read_stats(raw,records:Array,p):
	if not raw is Array:return
	for i in mini(raw.size(),records.size()):
		if not raw[i] is Dictionary:continue
		var row:Dictionary=records[i]
		for field in row:
			row[field]=maxi(0,p._safe_int(raw[i].get(field,0)))
		row.wins=mini(row.wins,row.attempts)
		if row.wins==0:
			row.best=0
			row.xp=0
			row.credits=0

func _load_frame(craft:Dictionary,data:Dictionary,p):
	for key in ["distance","seconds"]:
		craft[key]=maxf(p._clean_float(data.get(key,0.)),0.)
	craft.sorties=maxi(0,p._safe_int(data.get("sorties",0)))
	for kind in 3:
		var key:String=["flame","panel","serial"][kind]
		var option:int=p._safe_int(data.get(key,craft[key]),craft[key])
		if can_equip(kind,option):craft[key]=option
	var licenses=data.get("licenses",[])
	var maps=data.get("maps",[])
	if not licenses is Array or not maps is Array:return
	for station in mini(Tune.STOCK.size(),mini(licenses.size(),maps.size())):
		var value:int=p._safe_int(licenses[station])
		if value>=1 and value<=7:craft.licenses[station]=value|1
		var option:int=p._safe_int(maps[station])
		if option in [1,2] and craft.licenses[station]&(1<<option) and rank()>=Tune.required(station,option):
			craft.maps[station]=option

func restore(cfg:ConfigFile,p):
	if not cfg.has_section("logbook"):
		# No time, distance or landing totals exist in legacy profiles.
		var completed:int=p.runs[0]+p.runs[1]+p.runs[2]
		award(mini(completed,40)*100+p.stars()*35+surveyed(p)*70)
		return
	for field in ["xp","landings","clean_landings","sites","landing_zones"]:
		var value:int=p._safe_int(cfg.get_value("logbook",field,0))
		if (field=="sites" and value>63) or (field=="landing_zones" and value>7):continue
		set(field,maxi(0,value))
	clean_landings=mini(landings,clean_landings)
	_read_stats(cfg.get_value("logbook","operations",[]),_operations,p)
	_read_stats(cfg.get_value("logbook","events",[]),_events,p)
	for i in 3:
		var data=cfg.get_value("logbook","airframe_%d"%i,{})
		if data is Dictionary:_load_frame(fleet[i],data,p)
	var log_rows=cfg.get_value("logbook","history",[])
	if not log_rows is Array:return
	for i in mini(log_rows.size(),HISTORY_LIMIT):
		var row=log_rows[i]
		if not row is Dictionary or not row.get("mode") is String:continue
		history.append({"frame":clampi(p._safe_int(row.get("frame")),0,2),"mode":row.mode.substr(0,10),
			"won":p._safe_bool(row.get("won"),false),"seconds":maxf(0.,p._clean_float(row.get("seconds"))),
			"distance":maxf(0.,p._clean_float(row.get("distance"))),"cr":maxi(0,p._safe_int(row.get("cr"))),
			"xp":maxi(0,p._safe_int(row.get("xp")))})

func save_to(cfg:ConfigFile):
	for field in ["xp","landings","clean_landings","sites","landing_zones","history"]:
		cfg.set_value("logbook",field,get(field))
	cfg.set_value("logbook","operations",_operations)
	cfg.set_value("logbook","events",_events)
	for i in 3:cfg.set_value("logbook","airframe_%d"%i,fleet[i])
