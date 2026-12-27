extends RefCounted
## The order of the original eight stations is part of hangar_v1.cfg.
## Extra stations have stable string keys and may be added independently.
const GRADES=["原厂型","改良型","强化型","高性能型","精英型","实验型","原型突破型"]
const FRAMES=[
	{"limit":5,"systems":[],"ports":["back","root"],"kg":214,"kw":30,"heat":22,"burn":1.00,"mass":7870.,"eco":141.},
	{"limit":6,"systems":["intake","bleed"],"ports":["back","root","tip","jet"],"kg":350,"kw":51,"heat":36,"burn":1.26,"mass":7460.,"eco":152.},
	{"limit":7,"systems":["cycle","vector","morph","skin","thermal","fusion"],"ports":["back","root","tip","jet","nose","belly","core"],"kg":595,"kw":74,"heat":49,"burn":.77,"mass":8940.,"eco":138.}]
# ID, name, dock, metric, unit, per-tier values, effect, first price
const SYSTEMS={
	"intake":["冲压进气道","root","高速增推","m/s",[0,3,6,10,14,22],"超过 170 m/s 后渐进增推，实验型降低加力油耗",2250],
	"bleed":["旁通冷却器","back","加力散热","%/s",[0,1,2,3,4,6],"长时间加力时分流散热，实验型增大热余量",1900],
	"cycle":["变循环引擎","jet","巡航节油","%",[0,3,6,9,12,17,23],"低油门切换外涵道，实验型全加力增加推力",2850],
	"vector":["分布式矢推","belly","突进转向","%",[0,5,10,15,20,29,42],"矢量突进响应增强，突破后精准穿门返还次数",2700],
	"morph":["变形翼面","tip","低速升力","%",[0,3,5,8,11,16,22],"低速降低失速线，高速收拢以减少诱导阻力",2350],
	"skin":["智能蒙皮","root","减小侧风","%",[0,8,16,23,30,43,62],"抵消侧风，突破后云中导流降温",2100],
	"thermal":["热管理阵列","back","持续散热","%/s",[0,1,2,3,4,6,8],"散热与机载热预算同步增加，突破后提早解除热锁",2300],
	"fusion":["融合感知","nose","航门预判","m",[0,240,390,520,650,830,1100],"融合前视地形与穿门预测，突破后扩大补给捕捉范围",2400]}
const SOCKETS={"back":"机背","root":"翼根","tip":"翼尖","jet":"喷口","nose":"机头","belly":"机腹","core":"内舱"}
const NAMES=["引擎","舵面","主翼","机身","驾驶舱","机头","油箱","涂层"]
const FIT=["jet","tip","root","core","back","nose","belly","root"]
const TECH=[
	["二次点火","脉冲冲压"],["主动配平","反偏航阻尼"],["升力增稳","翼缘控制"],["减载梁","过载分配"],
	["任务调度","双路复位"],["阵列预警","合成孔径"],["分仓供油","余压回收"],["层流表皮","自适应降阻"]]
const TECH_NOTE=[
	["加力后段额外增加 9 m/s","加力后段额外增加 18 m/s"],
	["释放转向后加强调平","加强调平并抵消 18% 侧风"],
	["临近失速时降低失速线 3 m/s","临近失速时降低失速线 6 m/s"],
	["高过载阻力降低 15%","高过载阻力降低 30%"],
	["双技能冷却缩短 8%","双技能冷却缩短 16%"],
	["解锁 450 m 穿门预判","解锁 820 m 穿门预判"],
	["低于四分之一油量时节油 12%","低于四分之一油量时节油 24%"],
	["巡航油耗降低 4%","巡航油耗降低 8%"]]

static func max_level(frame:int)->int:return FRAMES[frame].limit
static func sprint(frame:int,levels:Array)->float:
	return [209.,221.,205.][frame]+(levels[0]-1)*3.1+(levels[7]-1)*1.35

# No manoeuvre, active skill or transient relay boost. Keep the redline
# estimate and actual power law identical across the hangar and service.
static func trim_speed(kit:Dictionary,burner:float,speed:float,wear:=0.)->float:
	return kit.sys_intake*smoothstep(170.,205.,speed)+kit.reheat*burner-kit.drag*.39-wear*11.

static func redline(baseline:float,kit:Dictionary,wear:=0.)->float:
	var at:=baseline+trim_speed(kit,1.,205.,wear)
	return minf(baseline+36.,baseline+trim_speed(kit,1.,at,wear))

static func trim(level:int)->float:
	return .25*float(mini(level-1,4))+.067*maxi(0,level-5)

# Grades six and seven retain the production airframe under a separate
# experimental installation. The engine has a complete new hot section.
static func production(slot:int,level:int)->int:
	return level if slot==0 or slot==7 else mini(5,level)

static var catalog:Array=expand(preload("res://menu/catalog.json").data)
static func count(frame:int)->int:return NAMES.size()+FRAMES[frame].systems.size()
static func station(frame:int,index:int)->String:return FRAMES[frame].systems[index-NAMES.size()]
static func dock(frame:int,index:int)->String:
	return FIT[index] if index<NAMES.size() else SYSTEMS[station(frame,index)][1]

static func expand(source:Array)->Array:
	var fleet:=source.duplicate(true)
	for f in fleet.size():
		var cap:=max_level(f)
		for p:Dictionary in fleet[f].parts:
			var rows:Array=p.levels
			while rows.size()<cap:
				var before:Dictionary=rows[-1]
				var trial:Dictionary=before.duplicate(true)
				before.cr=roundi(float(rows[-2].cr)*1.32/50.)*50
				for n in before.stats.size():
					var a:Dictionary=before.stats[n]
					var next:Dictionary=trial.stats[n]
					var delta:=maxi(1,int(a.current-rows[-2].stats[n].current))
					a.next=int(a.current)+delta
					if a.unit=="%":a.next=mini(100,int(a.next))
					next.current=a.next
					next.next=a.next
					for r in rows:r.stats[n].max=maxi(int(r.stats[n].max),int(a.next))
					next.max=a.max
				rows.append(trial)
		for key:String in FRAMES[f].systems:
			var spec:Array=SYSTEMS[key]
			var rows:=[]
			for n in cap:
				var i:=mini(n+1,cap-1)
				var cost:=0 if n==cap-1 else roundi(float(spec[6])*(1.+.45*n+.073*n*n)/50.)*50
				rows.append({"cr":cost,"stats":[{"name":spec[2],"unit":spec[3],"current":spec[4][n],"next":spec[4][i],"max":spec[4][-1]}]})
			fleet[f].parts.append({"name":spec[0],"key":key,"levels":rows})
	return fleet

static func system_value(f:int,levels:Array,id:String,as_level:=false)->float:
	var index:int=FRAMES[f].systems.find(id)+NAMES.size()
	if index<NAMES.size() or index>=levels.size():return 0.
	var n:int=levels[index]
	return n if as_level else float(SYSTEMS[id][4][n-1])

static func stock(f:int)->Array:
	var levels:=[]
	levels.resize(count(f))
	levels.fill(1)
	return levels
