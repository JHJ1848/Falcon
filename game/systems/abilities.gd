extends RefCounted

signal fired(slot:int)
var spare:=0

# One pair per catalog entry. Timers use flight time, including when a
# different system is selected. Neither pausing nor photography spends time.
enum { BRAKE, PULSE, RECYCLE, OVERDRIVE, ECONOMY, VECTOR }
const KIT = [
	{"title":"鹰眼减速", "duration":3.2, "cooldown":9., "color":Color("79eaff")},
	{"title":"脉冲推进", "duration":2.8, "cooldown":11., "color":Color("ffb354")},
	{"title":"冷凝回注", "duration":4., "cooldown":13., "color":Color("92baff")},
	{"title":"极限超推", "duration":2.3, "cooldown":12., "color":Color("e5a2ff")},
	{"title":"零损巡航", "duration":9., "cooldown":16., "color":Color("6fffc0")},
	{"title":"全向矢量突进", "duration":3.6, "cooldown":11., "color":Color("4bf4f5")}
]
var active := -1
var remaining := 0.
var cooldown := Vector2.ZERO
var cooldown_scale:=1.
var duration_factor:=Vector2.ONE
var reset_factor:=Vector2.ONE
var bus:=1.
var discharge:=0.
var extended:=0.
var vector_bonus:=0.
var chain_ready:=false
var extra_charge:=false
var elapsed:=0.

static func pair(frame:int)->String:
	return "Q  %s     E  %s" % [KIT[2*frame].title, KIT[2*frame+1].title]

func duration(id:int)->float:
	return KIT[id].duration*duration_factor[id%2]

func reset_time(id:int)->float:
	return KIT[id].cooldown*cooldown_scale*reset_factor[id%2]

func trigger(frame:int, slot:int)->bool:
	if cooldown[slot]>0.:
		if slot!=1 or spare<=0 or active==2*frame+slot:return false
		spare-=1
	active=2*frame+slot
	extended=0.
	elapsed=0.
	if active==VECTOR:
		discharge=bus
		bus=maxf(0.,bus-.58)
		chain_ready=true
	remaining=duration(active)
	cooldown[slot]=reset_time(active)
	fired.emit(slot)
	return true

func tick(dt:float):
	elapsed+=dt
	if active!=VECTOR:bus=minf(1.,bus+dt*(.13 if active==ECONOMY else .041))
	cooldown=(cooldown-Vector2.ONE*dt).max(Vector2.ZERO)
	remaining=maxf(0.,remaining-dt)
	if remaining<=0.: active=-1

func fuel_ratio()->float:
	match active:
		ECONOMY:return .24
		RECYCLE:return .7
		OVERDRIVE:return 1.24
	return 1.

func extra_speed()->float:
	match active:
		PULSE:return 12.
		OVERDRIVE:return 34.
	return 0.

func vector_gain()->float:
	return (1.32+.42*discharge+vector_bonus) if active==VECTOR else 1.

func precision():
	if active==ECONOMY and extended<6.:
		remaining+=1.5
		extended+=1.5
	elif active==VECTOR and chain_ready:
		chain_ready=false
		remaining+=.75
		cooldown.y=maxf(0.,cooldown.y-2.75)
		bus=minf(1.,bus+.42)
		if extra_charge:spare+=1
