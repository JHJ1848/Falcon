extends Node
const clips=[preload("res://propulsion/rotor.ogg"),preload("res://propulsion/whine.ogg"),preload("res://propulsion/jet.ogg"),preload("res://propulsion/roar.ogg")]
var players=[]
var muted=false
var effects=[]
var extension=0.
var direction=0
var _flight
var relay_pitch:=1.

# Only Flight opts in. The test stand retains its original four dry/wet
# loops, its carriage sounds and its own start/stop and orbit controls.
func configure_flight(frame:int,level:int) -> void:
	if not _flight:
		_flight=preload("res://propulsion/flight_voice.gd").new()
		_flight.bind(self)
	_flight.configure(frame,level)

func flight_mix(heat:float,damage:float,kick:float,speed:float) -> void:
	if _flight:
		_flight.sample(heat,damage,kick,speed)

func carriage(stage):
	if muted:
		for p in effects:p.stop()
	var delta=int(signf(stage-extension))
	if delta!=0 and delta!=direction:
		strike(0,.49,.77 if delta>0 else .92)
	if (extension<.38 and stage>=.38) or (extension>.38 and stage<=.38):
		strike(1,.27,1.21 if delta>0 else 1.08)
	if delta!=0 and (stage==0. or stage==1.):
		strike(1,.52 if delta<0 else .34,.79 if delta<0 else .94)
	extension=stage
	direction=delta
func strike(index,gain,pitch):
	if muted:return
	var p=effects[index]
	p.volume_db=linear_to_db(gain)
	p.pitch_scale=pitch
	p.play()
func _ready():
	for clip in [preload("res://sounds/hydraulic.ogg"),preload("res://sounds/lock.ogg")]:
		var fx=AudioStreamPlayer.new()
		fx.bus="Effects"
		add_child(fx)
		fx.stream=clip
		fx.stream.loop=false
		effects.append(fx)
	for clip in clips:
		var pl=AudioStreamPlayer.new()
		pl.bus="Effects"
		add_child(pl)
		pl.stream=clip
		pl.stream.loop=true
		pl.volume_db=-80.
		players.append(pl)
func drive(s,dt,side=0.,master=.9):
	if _flight:
		_flight.drive(s,dt,side,0. if muted else master)
		return
	var a=clampf(side,-1.,1.)
	var lp=s.n1
	var hp=s.n2
	var hot=s.burner
	var t=s.thrust/s.data.wet_kN
	var gains=[(.3+.10*lp)*lp*(1.-.31*a),hp*(.165+.124*hp)*(1.-.49*a),(.19+.32*t)*t*(1.+.31*a),(.115*t+.45*hot)*(1.+.19*a)]
	var pitch=[.61+.63*lp,.61+.75*hp,.75+.32*lp,.78+.27*hot]
	for i in range(players.size()):
		var pl=players[i]
		var g=0. if muted else master*gains[i]
		if g>.0002 and not pl.playing:pl.play()
		var value=lerpf(db_to_linear(pl.volume_db),g,1.-exp(-dt*18.))
		pl.volume_db=linear_to_db(maxf(.00001,value))
		pl.pitch_scale=pitch[i]
		if pl.playing and value<.0001 and g<.0001:pl.stop()
func stop_all():
	_flight=null
	for p in players+effects:
		p.stop()
		p.stream=null
	players.clear()
	effects.clear()
func _exit_tree():
	stop_all()

