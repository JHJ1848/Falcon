extends RefCounted
# Real-time location mix. All layers are registered on the parent soundstage
# so pause, mute, restarts and the shutdown audio barrier apply to them too.
const CUES={
	"plume":preload("res://sounds/Plume.ogg"),
	"lightoff":preload("res://sounds/Lightoff.ogg"),
	"slip":preload("res://sounds/Slip.ogg"),
	"bridge":preload("res://sounds/Underpass.ogg")
}
var rig
var hot:=false
var lit_at:=-10.
var crossed:=false
var rumble:=0.
var heat:=0.
var boost_voice:=.9

func bind(host):
	rig=host
	for id in CUES:
		var player:=AudioStreamPlayer.new()
		player.bus="Effects"
		rig.add_child(player)
		player.stream=CUES[id]
		player.stream.loop=id in ["slip","plume"]
		player.volume_db=-82.
		rig.layers[id]=player
		if player.stream.loop:player.play()

func reset():
	hot=false
	crossed=false
	heat=0.
	rumble=0.
	lit_at=-10.
	for k in ["lightoff","bridge"]:rig.layers[k].stop()
	for k in ["slip","plume"]:rig.layers[k].volume_db=-82.

func drive(p,dt:float,view:int):
	var game=rig.get_parent()
	var valid:bool=not p.failed and not p.victory and not rig.muted
	var speed:=smoothstep(106.,232.,p.speed)
	var altitude:float=p.actual.y-game.valley.ground_y(p.actual)
	var pressure:float=1.-smoothstep(3.,21.,altitude)
	var region:int=game.stage.region
	var distance:float=INF if game.valley.bridges.is_empty() else game.valley.bridges[0]-p.d
	var closed:float=exp(-absf(distance)*.017)
	var pitch:=.91+speed*.14
	if valid and not crossed and distance<p.speed*1.54/pitch and distance>0.:
		crossed=true
		rig.strike("bridge",.69,pitch)
	if valid and p.burn_command and not hot and p.clock>lit_at+1.03:
		boost_voice=[1.,1.13,.86][game.airframe]
		rig.strike("lightoff",.38 if view not in [2,4] else .27,boost_voice)
		lit_at=p.clock
	hot=p.burn_command
	var amount:float=p.engine.burner if valid else 0.
	heat=lerpf(heat,amount,1.-exp(-dt*(5.3 if amount>heat else 9.2)))
	rumble=lerpf(rumble,pressure,1.-exp(-dt*8.7))
	var cabin:=.54 if view in [2,4] else 1.
	rig.set_layer("plume",(.28+.059*closed)*cabin*heat,boost_voice*(.935+speed*.081))
	rig.set_layer("slip",(.41*rumble+.10*closed)*(.77+speed*.35)*cabin,[1.08,.88,1.22][region]*(.78+speed*.38))
	if not valid:
		for k in ["lightoff","bridge"]:rig.layers[k].volume_db=move_toward(rig.layers[k].volume_db,-80.,165.*dt)
