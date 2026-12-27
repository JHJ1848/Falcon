extends RefCounted
## Each transient fires on the corresponding mechanical travel threshold,
## including when a slow frame crosses more than one index.
const CUES=[
	preload("res://fleet/audio/index.wav"),preload("res://fleet/audio/unseal.wav"),
	preload("res://fleet/audio/unplug.wav"),preload("res://fleet/audio/slide.wav"),
	preload("res://fleet/audio/ram.wav"),preload("res://fleet/audio/latch.wav"),
	preload("res://fleet/audio/contacts.wav"),preload("res://fleet/audio/seat.wav"),
	preload("res://fleet/audio/verified.wav")]
const STATIONS=[
	preload("res://fleet/audio/turbine.wav"),preload("res://fleet/audio/servo.wav"),
	preload("res://fleet/audio/sweep.wav"),preload("res://fleet/audio/frame.wav"),
	preload("res://fleet/audio/boot.wav"),preload("res://fleet/audio/scan.wav"),
	preload("res://fleet/audio/pump.wav"),preload("res://fleet/audio/cure.wav"),
	preload("res://fleet/audio/write.wav"),preload("res://fleet/audio/vector.wav"),
	preload("res://fleet/audio/thermal.wav")]
const PEAK=[preload("res://fleet/audio/experiment.wav"),preload("res://fleet/audio/prototype.wav")]
const ROLE={"intake":0,"bleed":10,"cycle":0,"vector":9,"morph":2,"skin":7,"thermal":10,"fusion":5,
	"bus":4,"radiator":10,"ferry":6,"compressor":0,"puffer":9,"fin":1,"gimbal":1,"augment":0,
	"radar":5,"ir":5,"pulse":9,"survey":4,"core":4,"cryo":10,"computer":8}
const TIMING=[.0,.112,.198,.31,.42,.692,.761,.817,.915]
const STEPS_DB=[-22.,-18.,-18.,-17.,-16.,-13.,-20.,-16.,-18.]
var track:Array[AudioStreamPlayer]=[]
var index:=0
var station:=-1
var tier:=0
var cursor:=0

func bind(owner:Node):
	for i in 5:
		var voice:=AudioStreamPlayer.new()
		voice.bus=&"Effects"
		owner.add_child(voice)
		track.append(voice)

func play(clip:AudioStream,db:float,rate:=1.):
	var v:=track[index]
	index=(index+1)%track.size()
	v.stop()
	v.stream=clip
	v.pitch_scale=rate
	v.volume_db=db
	v.play()

func legacy(soft:bool,slot:int,level:int):
	station=8 if soft else slot
	tier=level
	cursor=0

func advance(progress:float,audible:bool):
	if station<0:return
	while cursor<TIMING.size() and progress>=TIMING[cursor]:
		if audible:
			var fine:=1.+.019*(tier-1)
			if cursor==1 and station!=8:play(CUES[1],-25.,fine)
			if cursor==4:play(STATIONS[station],-18.8 if station!=8 else -21.,fine)
			if cursor==5 and tier>=6:play(PEAK[tier-6],-16.)
			if cursor==7 and tier>=3 and station!=8:play(CUES[5],-22.,fine)
			if cursor==8:play(CUES[8],-23.,fine)
		cursor+=1
	if progress>=1.:station=-1

func joint(k:int,slot:int,lv:int,operation:String,part:String):
	var center:int=ROLE.get(part,clampi(slot,0,8))
	var pitch:=.965+.016*lv+.005*float(center%4)
	var removal:=operation=="remove"
	var cue:=k
	if removal and k==6:cue=2
	play(CUES[cue],STEPS_DB[k],pitch*(.88 if removal else 1.))
	if k==4:play(STATIONS[center],-18.,pitch)
	if k==6 and lv>=6 and not removal:play(PEAK[lv-6],-14.7)

func stop():
	station=-1
	for v in track:v.stop()
