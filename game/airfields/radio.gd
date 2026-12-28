extends Node
# All cues route through the game's Effects bus. Captions also work when muted.
var _locale := ""
var callout:AudioStreamPlayer
var tires:AudioStreamPlayer
var impact:AudioStreamPlayer
var boom:AudioStreamPlayer
var cues:Dictionary={}
var caption:=""
var remaining:=0.
var time:=0.
var queue:Array[String]=[]
var timeout:Dictionary={}
var last_played:=""
const CUES={
	"boot":[preload("res://fleet/audio/boot.wav"),-22.],
	"catapult":[preload("res://fleet/audio/catapult.wav"),-11.],
	"retract":[preload("res://fleet/audio/sweep.wav"),-18.],
	"line":[preload("res://fleet/audio/pass.wav"),-11.5],
	"vector":[preload("res://fleet/audio/surge.wav"),-13.],
	"economy":[preload("res://fleet/audio/contacts.wav"),-15.]}
var accents:Array[AudioStreamPlayer]=[]
var last_accent:=0

func effect(id:String,ratio:=1.):
	if accents.is_empty() or Profile.muted or Profile.fx_level<=0:return
	var v:=accents[last_accent]
	last_accent=(last_accent+1)%accents.size()
	v.stop()
	v.stream=CUES[id][0]
	v.volume_db=CUES[id][1]
	v.pitch_scale=ratio
	v.play()

func _player(db:float,clip:AudioStream=null) -> AudioStreamPlayer:
	var pl:=AudioStreamPlayer.new()
	pl.bus=&"Effects"
	pl.stream=clip
	pl.volume_db=db
	add_child(pl)
	return pl

func _ready():
	for i in 3:accents.append(_player(-18.))
	callout=_player(-5.)
	L10n.changed.connect(_language)
	_language()
	var loop:AudioStreamWAV=preload("res://airfields/radio/rolling.wav").duplicate()
	loop.loop_mode=AudioStreamWAV.LOOP_FORWARD
	loop.loop_begin=0
	loop.loop_end=loop.get_length()*loop.mix_rate
	tires=_player(-40.,loop)
	impact=_player(-4.,preload("res://airfields/radio/touchdown.wav"))
	boom=_player(-4.,preload("res://airfields/radio/sonic.wav"))

func _language():
	if _locale!=L10n.voice_locale:
		_locale=L10n.voice_locale
		var path:="res://airfields/radio/"+("zh/" if _locale=="zh" else "")
		for key in L10n.calls:cues[key]=load(path+key+".wav")
		if remaining>0. and not last_played.is_empty():
			var held:=callout.stream_paused
			_play(last_played)
			callout.stream_paused=held
	if remaining>0.:caption=L10n.caption(last_played)

func pause(on:bool):
	for player in accents:player.stream_paused=on
	for player in [callout,tires,impact,boom]:player.stream_paused=on

func reset():
	for player in accents:player.stop()
	for player in [callout,tires,impact,boom]:player.stop()
	last_played=""
	time=0.
	queue.clear()
	timeout.clear()
	caption=""
	remaining=0.

func say(key:String,priority:=false,cooldown:=3.):
	if not L10n.calls.has(key) or time<timeout.get(key,-1.):return
	timeout[key]=time+cooldown
	if priority:
		queue.clear()
		callout.stop()
		remaining=0.
	if remaining<=0.:_play(key)
	elif queue.size()<2:queue.append(key)

func _play(key:String):
	last_played=key
	callout.stream=cues[key]
	caption=L10n.caption(key)
	remaining=maxf(1.24,callout.stream.get_length()+.24)
	callout.play()

func advance(dt:float,speed:float,brake:float):
	time+=dt
	remaining-=dt
	if remaining<=0.:
		caption=""
		if not queue.is_empty():_play(queue.pop_front())
	if speed>1.:
		if not tires.playing:tires.play()
		tires.volume_db=lerpf(-39.,-10.,smoothstep(1.,80.,speed))+brake*2.
		tires.pitch_scale=.58+clampf(speed/121.,0.,1.)
	elif tires.playing:tires.stop()
