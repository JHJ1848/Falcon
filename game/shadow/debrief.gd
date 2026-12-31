extends RefCounted
# A rolling, local set of attempts, not a second progression or payout system.
const Store=preload("res://updates/store.gd")
const PATH:="user://shadow_attempts.json"
const LIMIT:=40
var manual:=0.
var flying:=0.
var low_m:=0.
var hot:=0.
var first_vent:=-1.
var passes:=PackedFloat32Array()
var counters:=0
var checkpoint:=0.
var sections:=PackedFloat32Array()
var _sent:=false
var _end_ms:=-1
var _retry_ms:=-1
var _retry:=false
var _first_input:=false
var _taken_off:=false
var attempts:Array=[]

func begin(retry:bool):
	_retry=retry
	_retry_ms=-1
	manual=0.
	flying=0.
	low_m=0.
	hot=0.
	first_vent=-1.
	passes.clear()
	sections.clear()
	checkpoint=0.
	counters=0
	_first_input=false
	_taken_off=false
	_sent=false

func start():
	if _first_input:return
	_first_input=true
	if _retry and _end_ms>=0:_retry_ms=Time.get_ticks_msec()-_end_ms

func sample(p,ground:float,pace,dt:float):
	_taken_off=true
	flying+=dt
	if not p.computer.enabled:manual+=dt
	if p.actual.y-ground<15.:low_m+=p.speed*dt
	if p.systems.heat>.78:hot+=dt
	if pace.venting and first_vent<0.:first_vent=p.progress()

func mark(delta:float):
	sections.append(delta-checkpoint)
	checkpoint=delta

func advice(game,data:Dictionary)->String:
	if data.arrived and not data.saved:return data.reason
	if not data.arrived:
		if game.pilot.failed and game.airfield.failure!="":return game.airfield.failure
		if game.pilot.failed and game.contact.ground_hit:return "触地前减小坡度，提前拉起"
		return data.reason
	if first_vent>=0.:
		return "航程 %d%% 触发泄压，下次提前松开加力"%roundi(first_vent*100.)
	if game.pace.peak_strain>.56:return "重载转弯损失增压，入弯前松开加力"
	if game.opponent and sections.size()==4:
		var worst:=sections.find(Array(sections).min())
		if sections[worst]<-.07:return "第 %d 段丢失 %.2f 秒，查看回放"%[worst+1,-sections[worst]]
	if game.lines.wins==0:return "走桥下或风场低线，可额外蓄压"
	return "两段低线均已通过" if game.lines.wins==2 else "再试另一段掠海航线"

func log_attempt(game,status:String):
	if _sent or not _first_input:return
	_sent=true
	_end_ms=Time.get_ticks_msec()
	var result:Dictionary=game.report
	var row:={"start":"deck" if game.capture.deck_start else "air","aircraft":game.airframe,
		"rival":game.contest.mode if game.opponent else -1,"lead":game.lead,"status":status,
		"seconds":snappedf(game.race_time,.001),"airborne":_taken_off,"peak_kmh":roundi(game.pilot.peak_speed*3.6),
		"manual_pct":roundi(100.*manual/maxf(.001,flying)),"low_m":roundi(low_m),"hot_s":snappedf(hot,.01),
		"first_vent":first_vent,"max_strain":game.pace.peak_strain,"gates":game.pilot.passed,"low_routes":game.lines.mask,
		"passes":Array(passes),"lost_lead":counters,"sectors":Array(sections),"retry":_retry,"retry_ms":_retry_ms,
		"reason":result.get("reason",""),"margin":result.get("delta",0.),"award":result.get("reward",0)}
	if not Profile.isolated and attempts.is_empty():
		var old=Store.read(PATH).get("attempts",[])
		if old is Array:attempts=old.slice(-LIMIT)
	attempts.append(row)
	while attempts.size()>LIMIT:attempts.pop_front()
	if not Profile.isolated:Store.save(PATH,{"version":1,"attempts":attempts})
