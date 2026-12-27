extends RefCounted
## Purchased modules are permanent and serialized per airframe. Each rail
## holds one module. A replacement is checked as a whole before any debit.
const Design=preload("res://fleet/design.gd")
const QUALITY=["量产","精制","实验","原型"]
const TINT=[Color("b4d1df"),Color("69eac0"),Color("89bcff"),Color("ffbf6a")]
enum { TITLE, PORT, QUALITY_ID, MASS, POWER, HEAT, DRAG, COST, KM, ALLOY, FAMILY, SET_ID, TRAITS }
const MODULES={
	"bus":["峰值储能舱","back",0,70,3,3,1,1600,0,0,"","远航",{"supply":15,"capacity":12}],
	"radiator":["百叶散热阵列","back",1,54,6,2,2,2150,0,0,"","破云",{"dissipate":14,"cool":3}],
	"ferry":["贴体油箱","root",0,121,2,1,4,1850,0,0,"","远航",{"fuel":240}],
	"compressor":["双级增压器","root",1,91,16,13,1,2650,0,0,"compress","破云",{"speed":14,"cost":9}],
	"puffer":["姿控喷嘴","tip",1,58,14,8,2,2800,0,0,"","灵翼",{"roll":14,"steer":12}],
	"fin":["自适应端板","tip",0,37,4,1,0,1700,0,0,"","远航",{"economy":7,"loss":10}],
	"gimbal":["偏转尾套","jet",2,118,19,15,1,3500,8,1,"","灵翼",{"steer":22,"loss":15}],
	"augment":["再燃环","jet",2,105,17,17,0,4000,16,2,"compress","破云",{"speed":24,"cost":15}],
	"radar":["相控阵列","nose",1,76,15,9,0,2800,0,0,"scan","远航",{"scan":850,"radius":1.0}],
	"ir":["红外前视仪","nose",2,46,10,5,1,3250,16,1,"","灵翼",{"scan":480,"wind":32}],
	"pulse":["埋入式脉冲器","belly",2,107,26,17,0,4300,25,2,"","灵翼",{"thrust":31,"vector":18}],
	"survey":["航测吊舱","belly",1,60,11,6,2,2500,0,0,"scan","远航",{"radius":2.5,"rescue":28}],
	"core":["超导能源核","core",3,146,2,16,0,6500,45,4,"","破云",{"supply":34,"reset":13}],
	"cryo":["低温循环泵","core",2,92,10,1,0,4300,25,2,"","远航",{"dissipate":21,"cool":5,"economy":6}],
	"computer":["并行飞控机","core",3,70,23,12,0,5800,35,3,"","灵翼",{"reset":19,"steer":11,"scan":520}]}
const TRAIT={
	"supply":["供电"," kW"],"capacity":["加力时长","%"],"dissipate":["散热余量"," kW"],"cool":["主动降温","%/s"],
	"fuel":["载油"," kg"],"speed":["加力"," m/s"],"cost":["加力油耗","%"],"roll":["滚转","%"],
	"steer":["转向","%"],"economy":["节油","%"],"loss":["减少阻力","%"],"scan":["预判"," m"],"wind":["抗风","%"],
	"radius":["信标"," m"],"thrust":["突进"," m/s"],"vector":["矢推","%"],"rescue":["补给范围","%"],"reset":["冷却缩减","%"]}
const SETS={"远航":{"economy":8},"灵翼":{"roll":9,"loss":8},"破云":{"speed":9,"cool":2}}
const CONFLICTS={"compress":"增压回路互斥","scan":"探测总线互斥"}
const MAX:=3
var stock:=[{},{},{}]
var racks:=[{},{},{}]
var alloy:=0
var distance:=0.

func write(cfg:ConfigFile):
	cfg.set_value("depot","alloy",alloy)
	cfg.set_value("depot","distance",distance)
	for i in racks.size():
		cfg.set_value("depot","store%d"%i,stock[i])
		cfg.set_value("depot","ports%d"%i,racks[i])

func read(cfg:ConfigFile,p):
	alloy=clampi(p._safe_int(cfg.get_value("depot","alloy",0)),0,999999)
	# A pre-workshop save only has the best run. Once the ledger exists
	# never credit failed partial legs a second time on reload.
	var legacy:float=p.record_for(9).distance
	distance=p._clean_float(cfg.get_value("depot","distance",legacy))
	for i in racks.size():
		var stored=cfg.get_value("depot","store%d"%i,{})
		var rail=cfg.get_value("depot","ports%d"%i,{})
		if stored is Dictionary:
			for key:String in MODULES:
				if not stored.has(key) or not fits(i,key):continue
				var amount:int=clampi(p._safe_int(stored[key]),0,MAX)
				if amount>0:stock[i][key]=amount
		if not rail is Dictionary:continue
		# Restore power and cooling suppliers together with consumers.
		for port:String in Design.FRAMES[i].ports:
			var id=rail.get(port,"")
			if id is String and stock[i].has(id) and MODULES[id][PORT]==port:racks[i][port]=id
		# An invalid loadout goes back to the shelf. Inventory never vanishes.
		if stats(i,p.levels[i]).error!="":racks[i].clear()

static func fits(frame:int,id:String)->bool:
	return frame>=0 and frame<Design.FRAMES.size() and MODULES.has(id) and MODULES[id][PORT] in Design.FRAMES[frame].ports

static func options(port:String)->Array[String]:
	var result:Array[String]=[]
	for id:String in MODULES:
		if MODULES[id][PORT]==port:result.append(id)
	return result

static func trait_text(pair:Dictionary)->String:
	var words:=PackedStringArray()
	for k:String in pair:
		var spec:Array=TRAIT[k]
		words.append("%s +%s%s"%[spec[0],str(snappedf(pair[k],.1)),spec[1]])
	return "   ".join(words)

static func attributes(id:String,lv:int)->Dictionary:
	var row:Array=MODULES[id]
	var gains:Dictionary=row[TRAITS].duplicate()
	for key in gains:
		if key!="cost":gains[key]=snappedf(gains[key]*(1.+.23*(lv-1)),.1)
	return gains

func stats(i:int,levels:Array,rack:Variant=null,store:Variant=null)->Dictionary:
	if rack==null:rack=racks[i]
	if store==null:store=stock[i]
	var f:Dictionary=Design.FRAMES[i]
	var heat_cap:float=f.heat+Design.system_value(i,levels,"thermal")*2.+Design.system_value(i,levels,"bleed")*1.5
	var state:={"mass":0.,"weight_limit":float(f.kg)+float(levels[3]-1)*8.,
		"power":0.,"watts":float(f.kw)+float(levels[4]-1)*1.5,"heat":0.,"cooler":heat_cap,
		"drag":0.,"set":{},"active":[],"ids":rack.values(),"error":""}
	for key in TRAIT:state[key]=0.
	var families:={}
	for port in rack:
		var id:String=rack[port]
		var r:Array=MODULES[id]
		var lv:int=store.get(id,1)
		if port!=r[PORT] or not fits(i,id):state.error="接口不兼容"
		if r[FAMILY]!="":
			if families.has(r[FAMILY]):state.error=CONFLICTS[r[FAMILY]]
			families[r[FAMILY]]=true
		state.mass+=r[MASS]
		state.drag+=r[DRAG]
		state.power+=r[POWER]+(lv-1)
		state.heat+=r[HEAT]+(lv-1)
		state.set[r[SET_ID]]=state.set.get(r[SET_ID],0)+1
		var traits:=attributes(id,lv)
		for k in traits:state[k]+=traits[k]
	for name:String in state.set:
		if state.set[name]<2:continue
		state.active.append(name)
		for k in SETS[name]:state[k]+=SETS[name][k]
	state.watts+=state.supply
	state.cooler+=state.dissipate
	if state.error=="":
		if state.mass>state.weight_limit:state.error="机体超重"
		elif state.power>state.watts:state.error="供电不足"
		elif state.heat>state.cooler:state.error="散热不足"
	state.fuel+=float(levels[6]-1)*65.+float([960,840,1340][i])
	for key in Design.SYSTEMS:
		state["sys_"+key]=Design.system_value(i,levels,key)
		state["lv_"+key]=int(Design.system_value(i,levels,key,true))
	state.scan=maxf(state.scan,state.sys_fusion)
	if levels[5]>5:state.scan=maxf(state.scan,450. if levels[5]==6 else 820.)
	if state.lv_fusion>=6:state.rescue+=15.*(state.lv_fusion-5)
	state.reheat=9.*maxi(0,levels[0]-5)+8.*maxi(0,state.lv_cycle-5)
	state.reset+=maxi(0,levels[4]-5)*8.
	state.economy+=maxi(0,levels[7]-5)*4.
	state.wind+=int(levels[1]>=7)*18.+state.sys_skin
	state.vector+=state.sys_vector
	state.cool+=state.sys_thermal
	state.speed-=state.drag*.55+state.mass*.006
	state.stages=levels.duplicate()
	return state

func quote(p,i:int,id:String,action:String)->Dictionary:
	var q:={"cost":0,"metal":0,"error":"","after":{},"rack":{},"items":{}}
	if not fits(i,id) or not p.owned[i] or action not in ["make","mount","remove","level"]:
		q.error="接口不兼容"
		return q
	var row:Array=MODULES[id]
	var port:String=row[PORT]
	q.rack=racks[i].duplicate()
	q.items=stock[i].duplicate()
	var lv:int=q.items.get(id,0)
	match action:
		"make":
			q.cost=row[COST]
			q.metal=row[ALLOY]
			if lv>0:q.error="已经拥有"
			elif distance<row[KM]*1000.:q.error="接力累计 %d km 解锁"%row[KM]
			q.items[id]=1
		"level":
			if lv<=0:q.error="尚未制造"
			elif lv>=MAX:q.error="强化已满"
			q.cost=roundi(row[COST]*(.5+.35*lv)/50.)*50
			q.metal=1 if lv==2 else 0
			q.items[id]=mini(MAX,lv+1)
		"mount":
			if lv<=0:q.error="尚未制造"
			elif q.rack.get(port,"")==id:q.error="已装配"
			q.rack[port]=id
		"remove":
			if q.rack.get(port,"")!=id:q.error="未装配"
			q.rack.erase(port)
	q.after=stats(i,p.levels[i],q.rack,q.items)
	if q.error=="":q.error=q.after.error
	if q.error=="" and q.metal>alloy:q.error="缺少合金 ×%d"%(q.metal-alloy)
	if q.error=="" and q.cost>p.credits:q.error="还差 %d CR"%(q.cost-p.credits)
	return q

func trade(p,i:int,id:String,action:String)->bool:
	var q:=quote(p,i,id,action)
	if q.error!="":return false
	p.credits-=q.cost
	alloy-=q.metal
	racks[i]=q.rack
	stock[i]=q.items
	p.persist()
	return true

func earn(legs:int,metres:float,elite:int)->Dictionary:
	# No rewards for restarts before the finish or for replaying a receipt.
	var before:=distance
	if legs<=0:return {"materials":0,"prints":[]}
	distance+=maxf(0.,metres)
	var amount:=mini(16,legs+maxi(0,elite))
	alloy=mini(999999,alloy+amount)
	var prints:=[]
	for id:String in MODULES:
		var at:float=MODULES[id][KM]*1000.
		if before<at and distance>=at:prints.append(MODULES[id][TITLE])
	return {"materials":amount,"prints":prints}
