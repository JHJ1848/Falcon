extends RefCounted
## IDs are stable within a run. The art slot is explicit so balancing the
## draw pool never changes the mapping to the offline-machined atlas.
enum { NAME, SCHOOL, GRADE, STAT, VALUES, UNIT, NOTE, ART }
const SCHOOLS := ["极速","续航","低空","时域","生存","超频","后勤"]
const RARITY := ["普通","精良","稀有","史诗","传奇","神话"]
const COLORS := [Color("e2eaf2"),Color("67e5a2"),Color("57bbff"),Color("c49bff"),Color("ffcc64"),Color("ff6437")]
const CARDS := {
	"thrust": ["极限推力",0,0,"加力极速",[12,24,40]," m/s","提高双发加力的目标空速",0],
	"vector": ["矢量喷口",0,1,"转向响应",[12,24,42],"%","喷口随舵偏转，强化滚转与俯仰",1],
	"tank": ["加力延长",0,0,"加力时长",[18,36,60],"%","等量储能维持更久的连续加力",2],
	"redline": ["红区超频",5,2,"高温增速",[18,36,59]," m/s","热量过半生效，加力消耗多 25%",3],
	"foil": ["层流翼面",0,1,"机动阻力",[-20,-40,-68],"%","减轻转弯和拉升造成的速度损失",4],
	"brake": ["动能回收",1,1,"每减速 10 m/s",[3,6,10],"%","松开加力减速时回收储能",5],
	"cell": ["蓄能舱",1,0,"起始储能",[70,85,100],"%","每段出发时补充加力储能",6],
	"regen": ["节能巡航",1,1,"巡航回充",[3,6,10],"%/s","非加力状态持续恢复储能",7],
	"magnet": ["信标吸附",1,0,"收集半径",[1.25,2.5,4]," m","扩大普通信标的有效范围",8],
	"low": ["地效增压",2,1,"贴地增速",[14,28,46]," m/s","离地低于 15 m 自动开启",9],
	"skim": ["掠地取能",2,0,"低空回充",[6,12,20],"%/s","贴地 15 m 内前进即可回充",10],
	"gate": ["穿门脉冲",2,2,"过门增速",[16,32,52]," m/s","穿门增速 3 秒，精准穿门延至 5 秒",11],
	"shield": ["偏转护盾",4,2,"每段护盾",[1,2]," 次","抵消碰撞并弹回安全航迹",12],
	"forge": ["自愈装甲",4,2,"修复所需精准门",[3,2,1]," 道","累计精准穿门，可独立生成一层护盾",13],
	"phoenix": ["绝境复燃",4,4,"致命救援",[1]," 次","全局一次 · 脱险并恢复储能与技能",14],
	"scanner": ["航门预判",3,1,"预判距离",[650,1000,1600]," m","标出下一道门与预计穿越落点",15],
	"clock": ["危险时隙",3,2,"减速幅度",[-35,-50,-65],"%","低空接近地形时减速，每 8 秒一次",16],
	"rewind": ["时序回溯",3,4,"回溯航迹",[2]," 秒","每段首次碰撞倒回安全位置",17],
	"delay": ["并行航电",3,0,"技能冷却",[-10,-20,-35],"%","同时缩短 Q 与 E 的冷却时间",18],
	"reserve": ["双路点火",5,3,"额外点火",[1,2]," 次","每段可在 E 冷却时再次发动",19],
	"surge": ["联动电容",5,2,"释放 Q 回充",[18,32,50],"%","恢复储能并按比例缩短 E 剩余冷却",20],
	"weather": ["逆风涡轮",2,2,"风中回充",[4,8,14],"%/s","抵消侧风偏移并在风区持续充能",21],
	"sink": ["低温换热",4,1,"散热速率",[4,7,11],"%/s","降低热量，进入雪岭时散热翻倍",22],
	"risk": ["薄翼竞速",5,1,"航段得分",[25,50,85],"%","减轻机体，调平稳定性降低 20%",23],
	"credit": ["军需合同",6,2,"返航补贴",[10,20],"%","第 6 段起，每段每级另得 1 零件",24],
	"cache": ["备件仓",6,3,"免费刷新",[1,2]," 次","每次进入补给站重置免费次数",25],
	"copy": ["精密复刻",6,3,"复制强化",[1]," 层","获得后立刻升级标出的现有部件",26],
	"charge": ["液氢快充",1,1,"出发储能",[100],"%","下段满能量，前 6 秒加力不消耗",27],
	"field": ["临时力场",4,2,"额外护盾",[1]," 次","仅下段增加一层护盾",28],
	"double": ["竞速委托",6,2,"下段倍率",[2]," 倍","仅下段得分翻倍，不改变结算上限",29],
	"ramjet": ["超燃冲压引擎",0,5,"二级加力",[30]," m/s","全加力叠加冲压推力与赤金马赫环",30],
	"cycle": ["闭环永动",1,4,"免耗时间",[2]," 秒","每收集一枚信标，短时加力免耗",31],
	"razor": ["掠袭风暴",2,4,"贴地爆发",[36]," m/s","低空累计 150 m，增速 4 秒并回充",32],
	"chrono": ["零时锁定",3,5,"精准重置",[2]," 技能","精准穿门立即重置 Q 和 E 的冷却",33],
	"bulwark": ["守望阵列",4,4,"护盾再生",[12]," 秒","自动恢复一层护盾，上限再加一层",34],
	"eclipse": ["日蚀核心",5,5,"超频爆发",[52]," m/s","发动 E 后爆发 4 秒，期间加力免耗",35],
	"slipjet": ["矢量回弹",0,2,"出弯增速",[22,36]," m/s","压坡 45° 半秒，回正后增速 3 秒",36],
	"blackstart": ["涡芯超频",5,3,"持续增速",[31,49]," m/s","连续加力 3 秒触发，额外发热",37],
	"crossfeed": ["信标配油",1,2,"燃油回收",[4,7],"%","每收集 5 枚信标，回补真实燃油",38],
	"guidelink": ["空中接驳",1,2,"对接余量",[1.5,3]," m","绿环提前指引，允许加力对接",39],
	"cryobank": ["余热回路",3,2,"冷却加速",[75,150],"%","收油散热时加速冷却 Q 技能",40],
	"divejet": ["掠地脉冲",2,3,"每段上限",[1,2]," 次","15 m 内贴地每 500 m 补一次 E",41],
}
# One interface can be supplied by several airframes and physical parts.
const INTERFACES := {
	"slipjet":["gimbal","puffer"],
	"blackstart":["core","augment"],
	"crossfeed":["bus","ferry"],
	"guidelink":["radar","ir","survey","computer"],
	"cryobank":["radiator","cryo"],
	"divejet":["compressor","fin","pulse"],
}

static func for_part(part:String)->String:
	for id:String in INTERFACES:
		if part in INTERFACES[id]:return id
	return ""

static func mounted(id:String,units:Array)->String:
	for part:String in INTERFACES[id]:
		if part in units:return part
	return ""

const RECIPES := {
	"ramjet":["vector","thrust","tank"],
	"cycle":["cell","regen","magnet"],
	"razor":["low","skim","gate"],
	"chrono":["scanner","clock","delay"],
	"bulwark":["shield","forge","sink"],
	"eclipse":["redline","risk","reserve"],
}
const ONCE := ["charge","field","double","copy"]
const SECRET := "eclipse"

static func maximum(id:String)->int:
	return CARDS[id][VALUES].size()

static func value(id:String,level:int)->float:
	if level<=0:return 0.
	return float(CARDS[id][VALUES][mini(level,maximum(id))-1])

static func tier(id:String,level:int)->int:
	return mini(5,int(CARDS[id][GRADE])+int(level>=3))

static func formatted(id:String,level:int)->String:
	var v:=value(id,level)
	if level==0 and id=="cell":v=45.
	if level==0 and id=="double":v=1.
	var digits:=str(int(v)) if is_equal_approx(roundf(v),v) else str(v)
	return digits+CARDS[id][UNIT]

static func recipe(id:String)->String:
	for result:String in RECIPES:
		if id in RECIPES[result]:return result
	return ""
