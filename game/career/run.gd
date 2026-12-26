extends RefCounted
# Scoring uses swept crossings on the fixed simulation clock. Playback or
# rendering frame rate cannot change the combo, reward, or sampled record.
const Course = preload("res://course.gd")
const SAMPLE_D = 12.
var score := 0
var chain := 0
var max_chain := 0
var collected := 0
var total := 0
var skim := 0.
var low := false
var index := 0
var notice := ""
var notice_age := 99.
var segment_time := 0.
var segment_collected := 0
var radius := 5.
var multiplier := 1.
var gates := 0
var delta := INF
var previous := Vector3.ZERO
var previous_t := 0.
var record := PackedVector4Array()
var history := PackedVector4Array()
var uid := ""
var last_beacon := -99.
var last_gate := -99.
var last_perfect := false
var last_loss := -99.
var distance_done := 0.
var time_done := 0.
var perfect_done := 0
var legs := 0
var saved_id := ""
var low_routes := {}
var dives := 0
var last_target := Vector3.ZERO
var last_dive := -99.
var checkpoint := {}
var recovered := false
var stage:Dictionary
var isolated:bool
static var reviews := {}

func _init():
	uid = "%s-%d-%d"%[str(Time.get_unix_time_from_system()),OS.get_process_id(),Time.get_ticks_usec()]

func begin(spec:Dictionary, game, perk:String):
	stage = spec
	total = Course.beacons.size()
	previous = Course.center(0.)
	previous_t = 0.
	index = 0
	gates = 0
	segment_time = 0.
	segment_collected = 0
	low = false
	last_beacon = -99.
	last_gate = -99.
	last_loss = -99.
	notice_age = 99.
	radius = preload("res://career/aviator.gd").beacon_radius(spec.id, Profile.levels[game.airframe][5])
	if perk == "magnet": radius += 2.5
	multiplier = 1.5 if perk == "risk" else 1.
	_low_routes(game)
	history.clear()
	history.append(Vector4(previous.x, previous.y, 0., 0.))
	isolated = Profile.isolated
	if not spec.relay and Profile.ghost:
		saved_id = "trail_%d_%d_v1"%[stage.id,stage.seed]
		_read_best(Profile.record_for(stage.id).time)

# An optional low mark shares a scoring plane with one standard beacon.
# One pass earns at most one link. Leave the normal path intact for first clears.
func _low_routes(game):
	low_routes={}
	last_dive=-99.
	if not "valley" in game or not is_instance_valid(game.valley):return
	var limit:=1+int(stage.rank>=1)+int(stage.rank>=6)
	var last:=-5
	for k in range(1,stage.gate_count):
		if k-last<2:continue
		var ix:=k*3+1
		var top:Vector3=Course.beacons[ix]
		var floor_y:float=game.valley.ground_y(top)
		if top.y-floor_y<20. or top.y-floor_y>31.:continue
		# The alternative rounds must be reachable from two adjacent
		# ordinary marks without digging the wingtips into the bank.
		if absf(Course.beacons[ix-1].y-floor_y-8.)>23. or absf(Course.beacons[ix+1].y-floor_y-8.)>23.:continue
		low_routes[ix]=Vector3(top.x,floor_y+7.7,top.z)
		last=k
		if low_routes.size()>=limit:break

func _read_best(best:float):
	if best <= 0.: return
	var data = null
	if isolated:
		data = reviews.get(saved_id)
	else:
		var path = "user://"+saved_id+".bin"
		if FileAccess.file_exists(path):
			var f = FileAccess.open(path, FileAccess.READ)
			if f and f.get_length() < 64000: data = f.get_var(false)
	if not data is PackedVector4Array or data.size() < 2: return
	if absf(data[-1].z-best) > .05 or data.size() != ceili(stage.length/SAMPLE_D)+1: return
	var before = -1.
	for v in data:
		if not v.is_finite() or v.z <= before or v.z>180.: return
		before = v.z
	record = data

func save_record(p):
	if stage.relay or not p.victory: return
	if saved_id.is_empty(): saved_id = "trail_%d_%d_v1"%[stage.id,stage.seed]
	# Write a final sample at the true finish for a non-integral interval.
	var end = Vector4(p.actual.x,p.actual.y,p.clock,p.bank)
	if history.size() == ceili(stage.length/SAMPLE_D)+1: history[-1] = end
	else: history.append(end)
	if isolated:
		reviews[saved_id] = history.duplicate()
		return
	var path = "user://"+saved_id+".bin"
	var f = FileAccess.open(path,FileAccess.WRITE)
	if f: f.store_var(history)

func announce(message:String):
	notice = message
	notice_age = 0.

func add_points(amount:int) -> int:
	var gain = roundi(amount*multiplier)
	score += gain
	return gain

func advance(p, terrain):
	var dt:float = p.clock-previous_t
	notice_age += dt
	segment_time = p.clock
	var dist:float = p.d + previous.z
	low = p.actual.y-terrain.ground_y(p.actual) < 10.
	if low and not p.failed:
		var prev := floori(skim/25.)
		skim += dist
		p.add_energy(.11*dt)
		if floori(skim/25.) > prev: add_points(20)
	if index < total and p.d >= -Course.beacons[index].z:
		var at:Vector3 = Course.beacons[index]
		var fraction := clampf((previous.z-at.z)/maxf(.001,dist),0.,1.)
		var crossing:=previous.lerp(p.actual,fraction)
		var alternative:bool=low_routes.has(index) and crossing.distance_to(low_routes[index])<=minf(radius,4.6)
		if alternative:at=low_routes[index]
		if alternative or crossing.distance_to(at)<=radius:
			last_target=at
			last_beacon = p.clock
			chain += 1
			collected += 1
			segment_collected += 1
			max_chain = maxi(max_chain,chain)
			p.add_energy(.077)
			var points := add_points(100+mini(chain-1,10)*25)
			if alternative:
				dives+=1
				p.add_energy(.25)
				points+=add_points(550)
				last_dive=p.clock
				announce("低空穿越    +%d    加力 +25%%"%points)
			elif chain in [3,5,10,15,20,25,30] or chain%10==0: announce("%d 连击    +%d"%[chain,points])
			elif not stage.relay and collected == stage.quota: announce("信标目标达成")
		else:
			if chain >= 3:
				last_loss = p.clock
				announce("连击结束    × %d"%chain)
			chain = 0
		index += 1
	if p.passed > gates:
		gates = p.passed
		last_gate = p.clock
		last_perfect = p.events[-1].perfect
		var pts := add_points(500 if last_perfect else 250)
		announce(("精准穿越" if last_perfect else "穿越航门")+"    +%d"%pts)
		if not stage.relay and not recovered and gates<stage.gate_count:
			checkpoint={"passed":gates,"energy":p.energy,"time":p.clock,"d":p.d,"perfect":p.perfect,"index":index,
				"score":score,"dives":dives,"skim":skim,"collected":collected,"chain":chain,"max_chain":max_chain,"events":p.events.duplicate(true)}
	if not stage.relay:
		if recovered:
			previous = p.actual
			previous_t = p.clock
			return
		var mark := history.size()*SAMPLE_D
		if mark <= p.d and mark < stage.length:
			var alpha := clampf((mark+previous.z)/maxf(.001,dist),0.,1.)
			var point := previous.lerp(p.actual,alpha)
			history.append(Vector4(point.x,point.y,lerpf(previous_t,p.clock,alpha),p.bank))
		if not record.is_empty() and p.d > 80.:
			var j := mini(floori(p.d/SAMPLE_D),record.size()-2)
			var interval := minf(SAMPLE_D,stage.length-j*SAMPLE_D)
			delta = p.clock - lerpf(record[j].z,record[j+1].z,clampf((p.d-j*SAMPLE_D)/interval,0.,1.))
	previous = p.actual
	previous_t = p.clock

# A single practice continuation restores only banked gates, never the
# collectibles and credit of the failed section. Timed records require a clean run.
func resume_at_gate(p):
	var cp=checkpoint
	recovered=true
	record.clear()
	history.clear()
	gates=cp.passed
	p.passed=gates
	p.perfect=cp.perfect
	p.events=cp.events
	p.energy=cp.energy
	p.cooling=p.energy<.01
	p.d=Course.GATES[gates-1]+52.
	p.clock=cp.time+(p.d-cp.d)/p.speed
	p.pos=Course.guide_offset(p.d)
	p.actual=Course.guide(p.d)
	p.heading=Course.direction(p.d)
	p.yaw=atan2(p.heading.x,-p.heading.z)
	p.gamma=asin(p.heading.y)
	previous=p.actual
	previous_t=p.clock
	segment_time=p.clock
	score=cp.score
	dives=cp.dives
	chain=cp.chain
	max_chain=cp.max_chain
	skim=cp.skim
	collected=cp.collected
	segment_collected=cp.collected
	index=cp.index
	notice_age=99.
	last_beacon=-99.
	last_loss=-99.
	last_gate=-99.
	low=false
	delta=INF
	checkpoint={}

func bank_leg(p):
	distance_done += stage.length
	time_done += p.clock
	perfect_done += p.perfect
	legs += 1

func stats(p,won:bool,reason:String) -> Dictionary:
	var banked:bool = stage.relay and legs > stage.leg
	return {"run_id":uid, "recovered":recovered, "won":won, "score":score, "chain":max_chain,
		"collected":collected, "dives":dives, "skim":skim, "seconds":time_done+(0. if banked else p.clock),
		"distance":distance_done+(0. if banked else minf(p.d,stage.length)), "legs":legs,
		"reason":reason, "perfect":perfect_done+(0 if banked else p.perfect)}
