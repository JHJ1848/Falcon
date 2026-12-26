extends RefCounted

# One pair per catalog entry. Timers use flight time, including when a
# different system is selected. Neither pausing nor photography spends time.
enum { BRAKE, PULSE, RECYCLE, OVERDRIVE, ECONOMY, VECTOR }
const KIT = [
	{"title":"鹰眼减速", "duration":3.2, "cooldown":9., "color":Color("79eaff")},
	{"title":"脉冲推进", "duration":2.8, "cooldown":11., "color":Color("ffb354")},
	{"title":"冷凝回注", "duration":4., "cooldown":13., "color":Color("92baff")},
	{"title":"极限超推", "duration":2.3, "cooldown":12., "color":Color("e5a2ff")},
	{"title":"巡航节能", "duration":7., "cooldown":14., "color":Color("6fffc0")},
	{"title":"矢量机动", "duration":4.5, "cooldown":10., "color":Color("4bf4f5")}
]
var active := -1
var remaining := 0.
var cooldown := Vector2.ZERO
var cooldown_scale:=1.
var duration_factor:=Vector2.ONE
var reset_factor:=Vector2.ONE

static func pair(frame:int)->String:
	return "Q  %s     E  %s" % [KIT[2*frame].title, KIT[2*frame+1].title]

func duration(id:int)->float:
	return KIT[id].duration*duration_factor[id%2]

func reset_time(id:int)->float:
	return KIT[id].cooldown*cooldown_scale*reset_factor[id%2]

func trigger(frame:int, slot:int)->bool:
	if cooldown[slot]>0.: return false
	active=2*frame+slot
	remaining=duration(active)
	cooldown[slot]=reset_time(active)
	return true

func tick(dt:float):
	cooldown=(cooldown-Vector2.ONE*dt).max(Vector2.ZERO)
	remaining=maxf(0.,remaining-dt)
	if remaining<=0.: active=-1

func fuel_ratio()->float:
	match active:
		ECONOMY:return .4
		RECYCLE:return .7
		OVERDRIVE:return 1.24
	return 1.

func extra_speed()->float:
	match active:
		PULSE:return 12.
		OVERDRIVE:return 34.
	return 0.

func vector_gain()->float:
	return 1.42 if active==VECTOR else 1.
