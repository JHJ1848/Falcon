extends RefCounted

# Register every player on the flight soundstage so pause, volume, replay and
# teardown have exactly the same audio boundary as the existing propulsion.
var rig
var jet:AudioStreamPlayer3D
var _vented:=false
var _cooldown:=0.
var _pitch:=1.
var _level:=0.
var passes:=0
var vents:=0

func bind(host):
	rig=host
	jet=AudioStreamPlayer3D.new()
	jet.bus="Effects"
	jet.stream=preload("res://shadow/Turbofan.ogg")
	jet.stream.loop=true
	jet.attenuation_model=AudioStreamPlayer3D.ATTENUATION_DISABLED
	jet.volume_db=-85.
	rig.add_child(jet)
	rig.layers["rival"]=jet
	for cue in ["vent","crosswind"]:
		var voice:=AudioStreamPlayer.new()
		voice.bus="Effects"
		voice.stream=preload("res://shadow/Pressure.ogg") if cue=="vent" else preload("res://sounds/passage.ogg")
		rig.add_child(voice)
		rig.layers[cue]=voice

func reset():
	for cue in ["rival","vent","crosswind"]:
		rig.layers[cue].stop()
		rig.layers[cue].stream_paused=false
	_vented=false
	_pitch=1.
	_level=0.
	passes=0
	vents=0
	_cooldown=0.

func feedback(pace,cabin:bool):
	if pace.venting and not _vented:
		vents+=1
		rig.strike("vent",.48 if cabin else .62,.95)
	_vented=pace.venting
	if pace.strain>.25:
		rig.set_layer("body",.16+.38*pace.strain,1.+.18*pace.strain)

func pass_by(stamp:float,gap:float,cabin:bool):
	if gap>85. or stamp<_cooldown:return
	passes+=1
	_cooldown=stamp+1.6
	rig.strike("crosswind",(.17 if cabin else .31)*(1.-.6*gap/85.),.72+.18*gap/85.)

func follow(game,dt:float):
	if not game.opponent or not game._started or game.rival_finished or game.pilot.failed or game.pilot.victory:
		if jet.playing:jet.stop()
		return
	var echo=game.echo
	var speed:Vector3=echo.recorded_velocity
	var separation:Vector3=echo.position-game.pilot.actual
	var range_m:=separation.length()
	var closing:float=(game.pilot.track_velocity()-speed).dot(separation.normalized())
	var doppler:=clampf(343./(343.-clampf(closing,-160.,125.)),.74,1.34)
	var power:=smoothstep(0.,198.,speed.length())
	var cabin:float=.54 if game.viewmode in [2,4] else 1.
	var gain:float=cabin*(.11+.48*power)/(1.+pow(range_m/68.,1.5))
	_level=lerpf(_level,gain,1.-exp(-dt*13.))
	_pitch=lerpf(_pitch,(.71+.32*power)*doppler,1.-exp(-dt*10.))
	jet.global_position=echo.position
	rig.set_layer("rival",_level,_pitch)
	if not jet.playing and range_m<900.:jet.play()
	elif jet.playing and range_m>1100.:jet.stop()
