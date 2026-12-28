extends Node
## Flight-only effects. A single static shell, a pooled one-shot mixer and
## the aircraft's own plume materials. Nothing is loaded by hover/confirm.
const Data=preload("res://career/relay/catalog.gd")
const Build=preload("res://career/relay/loadout.gd")
const Course=preload("res://course.gd")
const AEGIS=preload("res://career/relay/aegis.gdshader")
const Weather=preload("res://expedition/weather.gd")
const SAMPLES={
	"hover":preload("res://career/relay/audio/hover.wav"),
	"appear":preload("res://career/relay/audio/appear.wav"),
	"lock":preload("res://career/relay/audio/lock.wav"),
	"roll":preload("res://career/relay/audio/roll.wav"),
	"link":preload("res://career/relay/audio/link.wav"),
	"ignite":preload("res://career/relay/audio/ignite.wav"),
	"shield":preload("res://career/relay/audio/shield.wav"),
	"time":preload("res://career/relay/audio/time.wav"),
	"gate":preload("res://career/relay/audio/gate.wav"),
	"beam":preload("res://career/relay/audio/beam.wav"),
	"evolve":preload("res://career/relay/audio/evolve.wav"),
	"pick0":preload("res://career/relay/audio/pick0.wav"),
	"pick1":preload("res://career/relay/audio/pick1.wav"),
	"pick2":preload("res://career/relay/audio/pick2.wav"),
	"pick3":preload("res://career/relay/audio/pick3.wav"),
	"pick4":preload("res://career/relay/audio/pick4.wav"),
	"pick5":preload("res://career/relay/audio/pick5.wav"),
}
var game
var drive
var voices:Array[AudioStreamPlayer]=[]
var next:=0
var shell:MeshInstance3D
var glass:=ShaderMaterial.new()
var _hover_ms:=-100
var _color_mode:=-1
var _base_dye:Color
var _reflected:Color
var _burn:=0.
var _ability:=0.
var _rings:Array[MeshInstance3D]=[]
var _hoop:=TorusMesh.new()
var _signal:=ShaderMaterial.new()
var _spray:=ShaderMaterial.new()
var _particles:MultiMeshInstance3D
var _base_density:=0.
var _base_tint:=Color.WHITE
var _drift:=Vector3.ZERO
var _terrain_id:=-1
var _lanes:Array[MeshInstance3D]=[]
var _lane_light:=ShaderMaterial.new()

func setup(host):
	game=host
	for i in 7:
		var v:=AudioStreamPlayer.new()
		v.bus=&"Effects"
		add_child(v)
		voices.append(v)
	shell=MeshInstance3D.new()
	shell.name="Aegis"
	var sphere:=SphereMesh.new()
	sphere.radius=1.
	sphere.height=2.
	sphere.radial_segments=40
	sphere.rings=18
	glass.shader=AEGIS
	sphere.material=glass
	shell.mesh=sphere
	shell.layers=1<<(game.AIRCRAFT_LAYER-1)
	shell.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.add_to_group("propulsion_effects")
	rebind()
	_signal.shader=preload("res://career/relay/beacon.gdshader")
	_hoop.inner_radius=3.52
	_hoop.outer_radius=3.84
	_hoop.rings=64
	_hoop.ring_segments=8
	_hoop.material=_signal
	var collar:=_hoop.duplicate()
	_lane_light.shader=_signal.shader
	_lane_light.set_shader_parameter(&"hue",Color("53efae"))
	collar.material=_lane_light
	for i in 5:
		var lane:=MeshInstance3D.new()
		lane.mesh=collar
		lane.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lane.rotation.x=PI*.5
		lane.hide()
		game.add_child(lane)
		_lanes.append(lane)

func rebind():
	shell.scale=Vector3(Course.SPANS[game.airframe]+2.2,3.2,11.45)
	shell.hide()
	if shell.get_parent():shell.reparent(game.ship,false)
	else:game.ship.add_child(shell)
	_base_dye=game.jets.channels[0].fire.get_shader_parameter(&"plume_color")
	_reflected=game.jets.channels[0].reflected

func cue(key:String,pitch:=1.,level:=0.):
	if Profile.muted or not SAMPLES.has(key):return
	if key=="hover":
		var now:=Time.get_ticks_msec()
		if now-_hover_ms<39:return
		_hover_ms=now
	var voice:=voices[next]
	next=(next+1)%voices.size()
	voice.stream=SAMPLES[key]
	voice.volume_db=(-13. if key=="hover" else -7. if key in ["beam","evolve","time","ignite"] else -9.)+level
	voice.pitch_scale=pitch
	voice.play()

func tune(next_drive):
	if is_instance_valid(_particles):_particles.hide()
	if game.valley.get_instance_id()==_terrain_id:
		game.world.fog_density=_base_density
		game.world.fog_light_color=_base_tint
	_terrain_id=-1
	drive=next_drive
	_color_mode=-1
	_burn=0.
	_ability=0.
	shell.hide()
	game.relay_foil=-drive.b.stat("foil")*.01 if drive else 0.
	game.jets.relay_vector=drive.b.stat("vector")/42. if drive else 0.
	game.jets.relay_span=1.
	game.prop_sound.relay_pitch=1.
	_color(0)
	for ring in _rings:ring.hide()
	for lane in _lanes:lane.hide()
	if not drive:return
	if drive.storm and Profile.dynamic_weather:
		_terrain_id=game.valley.get_instance_id()
		_base_density=game.world.fog_density
		_base_tint=game.world.fog_light_color
		_drift=Vector3.ZERO
		if not Profile.still:
			if not _particles:
				_particles=Weather.make_particles(_spray,game.stage.region,game.stage.seed,game.valley.economy)
				game.add_child(_particles)
			_spray.set_shader_parameter(&"width",[.048,.089,.122][game.stage.region])
	if not drive.rings.is_empty():
		_signal.set_shader_parameter(&"hue",Data.COLORS[4 if game.stage.event==Build.ELITE else 3])
		while _rings.size()<drive.rings.size():
			var ring:=MeshInstance3D.new()
			ring.name="RelayHoop%d"%_rings.size()
			ring.mesh=_hoop
			ring.rotation.x=PI*.5
			ring.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			game.add_child(ring)
			_rings.append(ring)
		for i in drive.rings.size():_rings[i].position=drive.rings[i]
	if game.stage.leg>0:cue("ignite",drive.sound_pitch,-3.)
	sync(0.)

func _color(mode:int):
	if _color_mode==mode:return
	_color_mode=mode
	var tint:Color=[_base_dye,Color("5ce8ff99"),Color("ff7633e0"),Color("ffb73bea"),Color("ff3b35f5")][mode]
	for unit in game.jets.channels:
		unit.fire.set_shader_parameter(&"plume_color",tint)
		unit.fire.set_shader_parameter(&"relay_core",maxi(0,mode-2))
		unit.fire.set_shader_parameter(&"pitch_m",game.jets.burn.pitch_m*[1.,.932,.89,.74,.64][mode])
		unit.reflected=tint if mode else _reflected

func sync(dt:float):
	var p=game.pilot
	if _terrain_id!=-1:_weather(p,dt)
	var b:Build=drive.b
	var hot:bool=drive.over_until>p.clock
	_ability=move_toward(_ability,drive.force,dt*4.)
	_burn=drive.arm_ratio+_ability*.32
	game.jets.relay_span=1.+_burn
	game.prop_sound.relay_pitch=drive.sound_pitch+_ability*.085
	var mode:=int(drive.arm_ratio>0.)
	if b.has("redline") and p.systems.heat>=.5 and not p.systems.thermal_lock:mode=2
	if b.has("ramjet"):mode=3
	if hot:mode=4
	_color(mode)
	shell.visible=not p.failed and (drive.shields>0 or drive.hit>0.)
	var corridor=drive.corridor
	var ahead:float=corridor.remaining(p.d)
	if ahead<corridor.sight-250.:
		_lane_light.set_shader_parameter(&"stamp",p.clock if not Profile.still else 0.)
		for i in 5:
			var lane:=_lanes[i]
			var d:float=corridor.starts[corridor.index]+i*corridor.SPAN*.25
			lane.visible=d>p.d-9.
			lane.position=corridor.center(d)
			lane.scale=Vector3.ONE*corridor.radius/3.68
	elif _lanes.back().visible:
		for lane in _lanes:lane.hide()
	if not drive.rings.is_empty():
		_signal.set_shader_parameter(&"stamp",p.clock if not Profile.still else 0.)
		for i in drive.rings.size():
			_rings[i].visible=(drive.collected&(1<<i))==0 and p.actual.distance_squared_to(drive.rings[i])<1100.*1100.
	if shell.visible:
		glass.set_shader_parameter(&"phosphor",Data.COLORS[4] if b.has("bulwark") else Data.COLORS[2])
		glass.set_shader_parameter(&"clock_s",p.clock)
		glass.set_shader_parameter(&"impulse",drive.hit/.8)

func impact(point:Vector3):
	var local:=shell.to_local(point)
	if local.length_squared()>.0001:glass.set_shader_parameter(&"impact",local.normalized())

func _weather(p,dt:float):
	var region:int=game.stage.region
	var tint:Color=Weather.HAZE[region]
	var strength:float=drive.front
	game.world.fog_density=_base_density+strength*[.00141,.00128,.00109][region]
	game.world.fog_light_color=_base_tint.lerp(tint,.85*strength)
	if not _particles:return
	_particles.visible=strength>.02 and not Profile.still
	if not _particles.visible:return
	var flow:Vector3=drive.gust-Vector3.UP*[19.,.94,3.9][region]
	_drift+=flow*dt
	_particles.position=game.cam.position.snapped(Vector3.ONE*68.)
	_spray.set_shader_parameter(&"drift",_drift)
	_spray.set_shader_parameter(&"streak",(flow-p.heading*p.speed)*.0034)
	_spray.set_shader_parameter(&"density",strength*[.44,.42,.86][region])
	_spray.set_shader_parameter(&"tint",Vector3(tint.r,tint.g,tint.b))

func hud(h):
	if not game.airfield.enroute:return
	var p=game.pilot
	var stage:Dictionary=game.stage
	var b:Build=drive.b
	var time:float=p.clock
	if drive.scanner>0.:_lead(h,p)
	if not drive.rings.is_empty():_targets(h,p)
	drive.corridor.draw(h,p,game.cam)
	if drive.flash>0. and not Profile.still:_burst(h)
	if time<drive.title_until:
		var top:float=h.notice_top()+38.
		if game.run.notice_age<1.5 or game.airfield.time<game.airfield.hint_until:top+=35.
		if not h.flight_compact:top=maxf(215.,top)
		h.hud_note(drive.title,top,drive._tint,16,minf(1.,(drive.title_until-time)*4.))
	if h.immersive and time>4. and drive.flash<=0.:return
	var count:=Build.metric(stage,p,game.run)
	var timed:bool=stage.event==Build.SPRINT
	var done:bool=count>=stage.goal
	var color:Color=h.AMBER if b.contract else h.SKY
	if done:color=h.WARN if timed else h.PHOSPHOR
	var goal:="%.1fs"%maxf(0.,stage.goal-count) if timed else "%d / %d"%[int(count),stage.goal]
	var text:String=("合约  " if b.contract else "")+Build.TARGETS[stage.event]+"   "+goal
	h.begin_readouts()
	var y:=107. if h.flight_compact else (156. if Profile.fps_meter else 130.)
	h.readout_text(Vector2(28,y),265,text,16,color,h.bold)
	if drive.wind>0. and not b.has("weather"):
		var left:=Vector2(223.,y-6.)
		var slip:float=p.systems.slip.x*p.gust_factor
		var right:=left+Vector2(42.*clampf(slip/drive.wind,-1.,1.),0.)
		h.hud_rule(left-Vector2(0,6),left+Vector2(0,6),h.SKY,1.)
		h.hud_rule(left,right,Color(h.AMBER,.84),2.)
		if absf(slip)>.8:
			for k:float in [-1.,1.]:
				h.hud_rule(right,right-Vector2(signf(slip)*5.,k*4.),h.AMBER,1.5)
	var row:=""
	if drive.capacity>0:row+="护盾 %d/%d   "%[drive.shields,drive.capacity]
	if drive.rewinds>0:row+="回溯   "
	if b.has("phoenix") and not b.rescued:row+="复燃   "
	if p.skills.spare>0:row+="E ×%d   "%p.skills.spare
	if row!="":h.readout_text(Vector2(28,y+22.),293,row,14,h.SKY,h.regular)
	var active:=""
	if p.relay_speed>0.:active+="+%d m/s   "%roundi(p.relay_speed)
	if p.relay_free:active+="免耗 %.1fs"%maxf(0.,drive.free_until-time)
	if time<3. and active=="" and b.last_title!="":active="已装配   "+b.last_title if b.last_title!="拆解补给" else "零件已回收"
	if active!="":h.readout_text(Vector2(28,y+45.),286,active,15,h.AMBER,h.bold)
	h.end_readouts()

func _burst(h):
	var u:float=1.-drive.flash/.6
	var center:Vector2=h.size*.5
	var hue:Color=drive._tint
	var radius:float=minf(h.size.x,h.size.y)*(.144+.405*sqrt(u))
	var count:=12 if Profile.low_fx() else 26
	for i in count:
		var dir:=Vector2.from_angle(TAU*i/count)
		var at:Vector2=center+dir*radius
		var reach:float=24.+76.*fmod(i*.614,1.)
		if drive.alert=="time":
			at=center+dir*(h.size.y*.56-radius*.59)
			dir=dir.orthogonal()
		elif drive.alert=="shield":dir=dir.rotated(.48)
		h.draw_line(at,at+dir*reach,Color(hue,(1.-u)*.47),1.8,true)
	if drive.alert in ["time","shield"]:
		h.draw_arc(center,radius,0.,TAU,96,Color(hue,(1.-u)*.48),3.,true)

func _targets(h,p):
	var cam:Camera3D=game.cam
	var tint:Color=Data.COLORS[4 if game.stage.event==Build.ELITE else 3]
	for i in drive.rings.size():
		var target:Vector3=drive.rings[i]
		if drive.collected&(1<<i) or cam.is_position_behind(target):continue
		var range_m:float=p.actual.distance_to(target)
		if range_m>1030. or range_m<21.:continue
		var center:=cam.unproject_position(target)
		if not Rect2(Vector2(60.,64.),h.size-Vector2(120.,130.)).has_point(center):continue
		var radius:=clampf(2700./range_m,10.,46.)
		for j in 4:h.draw_arc(center,radius,j*PI/2.-.46,j*PI/2.+.46,8,tint,2.,true)
		var side:="右" if target.x>Course.guide(-target.z).x else "左"
		h.readout_text(center-Vector2(77.,radius+11.),154.,side+"   %d m"%roundi(range_m),15,tint,h.bold,HORIZONTAL_ALIGNMENT_CENTER)
		return

func _lead(h,p):
	# Ballistic lead on the real tilted gate plane, including wind and
	# aircraft span. The diamond turns amber when the wings will not fit.
	var cam:Camera3D=game.cam
	var velocity:Vector3=p.track_velocity()
	for i in Course.GATES.size():
		if p.gates_seen&(1<<i):continue
		var at:=Course.gate_center(i)
		var offset:Vector3=at-p.actual
		var dist:=offset.length()
		if dist>drive.scanner or dist<12. or cam.is_position_behind(at) or offset.dot(velocity)<0.:continue
		var axis:=Course.gate_axis(i)
		var rate:=velocity.dot(axis.z)
		if absf(rate)<.01:continue
		var eta:=offset.dot(axis.z)/rate
		if eta<0. or eta>18.:continue
		var aim:Vector3=p.actual+velocity*eta
		var delta:Vector3=axis.transposed()*(aim-at)
		var tip:float=Course.SPANS[p.frame_id]*(1.-.19*p.fold)
		var clear:bool=absf(delta.x)+tip*absf(cos(p.bank))<Course.gate_width(i,p.frame_id) and absf(delta.y)+tip*absf(sin(p.bank))<Course.gate_height(i)
		var center:=cam.unproject_position(at)
		if not Rect2(Vector2(25,25),h.size-Vector2(50,50)).has_point(center):continue
		var tint:Color=h.PHOSPHOR if clear else h.AMBER
		var pos:=cam.unproject_position(aim) if not cam.is_position_behind(aim) else center
		pos=center+(pos-center).limit_length(120.)
		h.hud_rule(center,pos,Color(tint,.71),1.)
		for j in 4:
			var a:=Vector2.from_angle(j*PI/2.)
			h.hud_rule(pos+5.*a,pos+5.*a.orthogonal(),tint,1.7)
			h.draw_arc(center,14.,j*PI/2.-.45,j*PI/2.+.45,9,tint,2.,true)
		h.readout_text(center+Vector2(20.,-9.),111.,"%02d   %d m"%[i+1,roundi(dist)],14,tint)
		return
