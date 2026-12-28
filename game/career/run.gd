extends RefCounted
# Scoring uses swept crossings on the fixed simulation clock. Playback or
# rendering frame rate cannot change the combo, reward, or sampled record.
const Course = preload("res://course.gd")
const SAMPLE_D = 12. # Legacy distance-sampled traces.
const MAX_SAMPLES := 3600
var sample_step := .1
var closest_ranges := PackedFloat32Array()
var high_water := 0.
var build
var relay_hits:=0
var taken := {}
const Tally=preload("res://career/tally.gd")
var tally:=Tally.new()
var gate_chain:=0
var last_portal:=-1
var race_points:=true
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

func begin(spec:Dictionary, game, _perk:String):
	stage = spec
	race_points=Profile.operation<0
	gate_chain=0
	last_portal=-1
	total = Course.beacons.size()
	previous = game.pilot.actual
	taken.clear()
	high_water = 0.
	previous_t = 0.
	index = 0
	gates = 0
	segment_time = 0.
	segment_collected = 0
	relay_hits = 0
	low = false
	last_beacon = -99.
	last_gate = -99.
	last_loss = -99.
	notice_age = 99.
	radius = preload("res://career/aviator.gd").beacon_radius(spec.id, Profile.levels[game.airframe][5])
	if "kit" in game.pilot:radius+=game.pilot.kit.get("radius",0.)
	multiplier = 1.
	_low_routes(game)
	history.clear()
	sample_step=.1
	history.append(Vector4(previous.x,previous.y,previous.z,0.))
	isolated = Profile.isolated
	if not spec.relay and (Profile.ghost or Profile.operation==5):
		saved_id = "trail_%d_%d_v2"%[stage.id,stage.seed]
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

func _read_trace(key:String):
	if isolated:return reviews.get(key)
	var path = "user://"+key+".bin"
	if FileAccess.file_exists(path):
		var file = FileAccess.open(path, FileAccess.READ)
		if file and file.get_length()<64000:return file.get_var(false)
	return null

func _read_best(best:float):
	if best<=0.:return
	var data=_read_trace(saved_id)
	if data==null:
		# Previous releases sampled x, y, clock, bank at fixed -Z intervals.
		data=_read_trace("trail_%d_%d_v1"%[stage.id,stage.seed])
		if not data is PackedVector4Array or data.size()!=ceili(stage.length/SAMPLE_D)+1:return
		data=data.duplicate()
		for i in data.size():
			var v:Vector4=data[i]
			data[i]=Vector4(v.x,v.y,-minf(i*SAMPLE_D,stage.length),v.z)
	if not data is PackedVector4Array or data.size()<2 or absf(data[-1].w-best)>.05:return
	var before:=-1.
	var destination:=Course.finish()
	var ranges:=PackedFloat32Array()
	var nearest:=-INF
	for v:Vector4 in data:
		if not v.is_finite() or v.w<=before:return
		before=v.w
		# First arrival at each range, including records with a detour.
		nearest=maxf(nearest,-Vector3(v.x,v.y,v.z).distance_to(destination))
		ranges.append(nearest)
	closest_ranges=ranges
	record=data

func save_record(p):
	if stage.relay or not p.victory:return
	if saved_id.is_empty():saved_id="trail_%d_%d_v2"%[stage.id,stage.seed]
	var end:=Vector4(p.actual.x,p.actual.y,p.actual.z,p.clock)
	if p.clock-history[-1].w<.001:history[-1]=end
	else:history.append(end)
	if isolated:
		reviews[saved_id] = history.duplicate()
		return
	var path = "user://"+saved_id+".bin"
	var f = FileAccess.open(path,FileAccess.WRITE)
	if f: f.store_var(history)

func announce(message:String):
	notice = message
	notice_age = 0.

func add_points(amount:int,label:="穿越航门",links:=0,tone:=Tally.Cue.NORMAL) -> int:
	var gain := roundi(amount*multiplier)
	score += gain
	# Ghost mode has its own score. Do not mix the two accounts.
	if race_points:
		tally.award(label,mini(gain,amount),links,tone)
		if gain>amount:tally.award("接力加成",gain-amount,links,tone)
	return gain

func advance(p, terrain):
	var dt:float = p.clock-previous_t
	notice_age += dt
	segment_time = p.clock
	var dist:=maxf(0.,p.d-high_water)
	high_water=maxf(high_water,p.d)
	low = p.actual.y-terrain.ground_y(p.actual) < 10.
	if low and not p.failed:
		var prev := floori(skim/25.)
		skim += dist
		p.add_energy(.11*dt)
		if floori(skim/25.) > prev: add_points(20,"低空飞行",0,Tally.Cue.STREAM)
	# The cursor follows the aircraft in both directions. Missing a beacon
	# does not consume it. The high and low alternatives share one award.
	while index<total and p.d>=-Course.beacons[index].z:
		_beacon(p,index)
		index+=1
	while index>0 and p.d< -Course.beacons[index-1].z:
		index-=1
		_beacon(p,index)
	if not p.failed and p.passed > gates:
		gates = p.passed
		last_gate = p.clock
		last_perfect = p.events[-1].perfect
		var event:Dictionary=p.events[-1]
		var gate_id:int=event.get("gate",gates)
		gate_chain=gate_chain+1 if last_portal+1==gate_id else 1
		last_portal=gate_id
		var label:="连续穿门" if gate_chain>1 else "穿越航门"
		if last_perfect:label="精准穿越"
		elif event.get("near_edge",false):label="极限擦障"
		add_points(500 if last_perfect else 250,label,maxi(gate_chain,chain),Tally.Cue.PRECISE if last_perfect else (Tally.Cue.LINK if gate_chain>1 else Tally.Cue.NORMAL))
		if not stage.relay and not recovered and p.navigating:
			checkpoint={"gate":p.events[-1].gate,"seen":p.gates_seen,"taken":taken.duplicate(),"high_water":high_water,
				"heading":p.heading,"passed":gates,"energy":p.energy,"time":p.clock,"d":p.d,"perfect":p.perfect,"index":index,
				"score":score,"dives":dives,"skim":skim,"collected":collected,"chain":chain,"max_chain":max_chain,"events":p.events.duplicate(true)}
	if not stage.relay and not recovered and p.navigating:
		_track(p)
	previous=p.actual
	previous_t=p.clock

func _beacon(p,i:int):
	if taken.has(i) or p.failed:return
	var at:Vector3=Course.beacons[i]
	if is_equal_approx(previous.z,p.actual.z):return
	var crossing:=previous.lerp(p.actual,clampf((at.z-previous.z)/(p.actual.z-previous.z),0.,1.))
	var alternative:bool=low_routes.has(i) and crossing.distance_to(low_routes[i])<=minf(radius,4.6)
	if alternative:at=low_routes[i]
	if crossing.distance_to(at)>radius:
		if chain>=3:
			last_loss=p.clock
		if race_points:tally.close_chain(chain)
		chain=0
		return
	taken[i]=true
	last_target=at
	last_beacon=p.clock
	chain+=1
	collected+=1
	segment_collected+=1
	max_chain=maxi(max_chain,chain)
	p.add_energy(.077)
	add_points(100+mini(chain-1,10)*25,"获得信标",chain,Tally.Cue.LINK if chain>=2 else Tally.Cue.NORMAL)
	if alternative:
		dives+=1
		p.add_energy(.25)
		add_points(550,"低空穿越",chain,Tally.Cue.PRECISE)
		last_dive=p.clock
	elif not stage.relay and collected==stage.quota:announce("信标目标达成")

func _track(p):
	# Recording by time preserves reversals and passes beyond the finish.
	# Thin very long flights in place to keep memory and file size bounded.
	if p.clock-history[-1].w>=sample_step-.0001:
		if history.size()>=MAX_SAMPLES:
			for i in MAX_SAMPLES/2:history[i]=history[i*2]
			history.resize(MAX_SAMPLES/2)
			sample_step*=2.
		history.append(Vector4(p.actual.x,p.actual.y,p.actual.z,p.clock))
	if record.is_empty():return
	var key:float=-p.actual.distance_to(p.destination)
	var j:=closest_ranges.bsearch(key)
	if j<=0 or j>=record.size():
		delta=INF
		return
	var alpha:=inverse_lerp(closest_ranges[j-1],closest_ranges[j],key)
	delta=p.clock-lerpf(record[j-1].w,record[j].w,alpha)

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
	taken=cp.taken
	high_water=cp.high_water
	p.gates_seen=cp.seen
	var i:int=cp.gate-1
	var axis:=Course.gate_axis(i).z
	p.heading=axis if axis.dot(cp.heading)>0. else -axis
	p.actual=Course.gate_center(i)+p.heading*52.+Vector3.UP*12.
	p.d=-p.actual.z
	p.clock=cp.time+52./p.speed
	p.pos=Vector2(p.actual.x,p.actual.y)
	p.vel=Vector2(p.heading.x,p.heading.y)*p.speed
	p.yaw=atan2(p.heading.x,-p.heading.z)
	p.gamma=asin(p.heading.y)
	previous=p.actual
	previous_t=p.clock
	segment_time=p.clock
	score=cp.score
	gate_chain=0
	last_portal=-1
	dives=cp.dives
	chain=cp.chain
	max_chain=cp.max_chain
	skim=cp.skim
	collected=cp.collected
	segment_collected=cp.collected
	index=cp.index
	while index<total and p.d>=-Course.beacons[index].z:index+=1
	while index>0 and p.d< -Course.beacons[index-1].z:index-=1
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
	var progress:float=p.progress() if p.navigating else clampf(p.d/stage.length,0.,1.)
	if won and not stage.relay:progress=1.
	return {"run_id":uid, "recovered":recovered, "won":won, "score":score, "chain":max_chain,
		"collected":collected, "dives":dives, "skim":skim, "seconds":time_done+(0. if banked else p.clock),
		"distance":distance_done+(0. if banked else progress*stage.length), "legs":legs,
		"reason":reason, "perfect":perfect_done+(0 if banked else p.perfect)}
