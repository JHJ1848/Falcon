extends Node
# All cues route through the game's Effects bus. Captions also work when muted.
const LINES := {
	"launch":"塔台   隼一，允许起飞。", "deck":"舰桥   隼一，甲板已清空，允许弹射。",
	"climb":"塔台   正爬升，收起起落架。", "inbound":"塔台   隼一，允许着陆。",
	"landed":"塔台   欢迎返航，夜隼。", "divert":"塔台   允许优先降落。",
	"complete":"指挥   任务完成，干得漂亮。", "missed":"指挥   任务结束，返回基地。",
	"supply":"地勤   燃油、液压检查完毕。", "waveoff":"塔台   复飞！立即复飞！",
	"join":"僚机   隼二，正在加入编队。", "ready":"僚机   二号机就位。",
	"sync":"僚机   稳住，保持航向。", "break":"僚机   失去目视，我会绕回来。",
	"rotate":"机载   抬轮。", "gear":"机载   检查起落架。",
	"stall":"机载   失速，压低机头。", "heat":"机载   发动机温度高。",
	"engine":"机载   左发故障。", "pull":"机载   拉起！拉起！"
}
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
	for key in LINES:cues[key]=load("res://airfields/radio/"+key+".wav")
	callout=_player(-5.)
	var loop:AudioStreamWAV=preload("res://airfields/radio/rolling.wav").duplicate()
	loop.loop_mode=AudioStreamWAV.LOOP_FORWARD
	loop.loop_begin=0
	loop.loop_end=loop.get_length()*loop.mix_rate
	tires=_player(-40.,loop)
	impact=_player(-4.,preload("res://airfields/radio/touchdown.wav"))
	boom=_player(-4.,preload("res://airfields/radio/sonic.wav"))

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
	if not LINES.has(key) or time<timeout.get(key,-1.):return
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
	caption=LINES[key]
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
