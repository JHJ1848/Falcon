extends "res://career/instrument_style.gd"
# Local rolling recorder. Only presentation data is replayed: no controller
# callbacks, physics steps, career timers, discoveries or reward writes.
const HZ:=20
const MAX_FRAMES:=HZ*150
const CAMERAS:=["追踪","伴飞","机鼻","翼尖","定点掠过"]
const RATES:=[.25,.5,1.,2.]
const FlightJets=preload("res://propulsion/flight_jets.gd")
var active:=false
var cursor:=0.
var rate:=2
var mount:=0
var playing:=true
var chrome:=true
var frames:Array=[]
var highlights:Array[Dictionary]=[]
var _tick:=0
var _clock:=0.
var _first:=0
var _had_pause:=false
var _last_gate:=0
var _last:={}
var _restore:Array=[]
var _ghost:Node3D
var _legs
var _jets:FlightJets
var _fittings=preload("res://fleet/installed.gd").new()
var _wings:Array=[]
var _panel:=backplate()
var _flyby:=Vector3.ZERO
var _spot:=-1
var _message:=""
var _stop:=0.
var _was_landed:=false

func attach(session):
	game=session
	regular=game.hud.regular
	bold=game.hud.bold
	gauge=game.hud.gauge
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()
	set_process(false)

func retire_model():
	if is_instance_valid(_ghost):_ghost.free()
	_ghost=null
	_wings.clear()

func reset():
	frames.clear()
	highlights.clear()
	_clock=0.
	_first=0
	_tick=0
	_last_gate=game.pilot.passed
	_was_landed=false
	_spot=-1
	if not game.demo:sample(0.)

func mark(title:String,lead:=2.):
	if not highlights.is_empty() and highlights[-1].title==title and _clock-highlights[-1].t<.5:return
	highlights.append({"title":title,"t":_clock,"lead":lead})
	while highlights.size()>34:highlights.pop_front()

func sample(dt:float):
	if active:return
	_clock+=dt
	if _clock*HZ+.00001<_tick:return
	_tick+=1
	var p=game.pilot
	var a=game.airfield
	if p.passed>_last_gate:
		_last_gate=p.passed
		mark("航门 %02d"%p.passed,2.)
	if not _was_landed and a.phase==a.Phase.LANDING:
		_was_landed=true
		mark("接地",3.5)
	var basis:Basis=game.flight_axes()*Basis(Vector3.BACK,-p.bank)*Basis(Vector3.RIGHT,p.alpha)
	if p.systems.trick>=0:basis=p.systems.body
	var now:=[Transform3D(basis,p.actual),Vector4(p.speed,p.fold,p.bank,p.gforce),
		Vector4(a.gear,a.compression,a.wheel,a.brake),Vector4(a.flaps,a.steering,a.hook,p.aileron),
		Vector4(p.engine.plume(p.skills.extra_speed()),p.engine.n1,p.engine.n2,p.engine.actuator),
		Vector4(p.engine.burner,p.systems.heat,p.systems.engine_stress(),p.engine.temp),
		p.engine.low_phase,not a.on_ground() and p.actual.y-a.deck_height(p.actual)>5.,
		Vector4(p.skills.active+1,p.roll_rate,p.gforce,p.rudder),p.elevator-p.aileron]
	if frames.size()<MAX_FRAMES:frames.append(now)
	else:
		frames[_first%MAX_FRAMES]=now
		_first+=1
	while not highlights.is_empty() and highlights[0].t<_first/float(HZ):highlights.pop_front()

func _clone():
	# A relay handover retires the previous ghost and all its hardpoints.
	# Reopening a recording can reuse its meshes, rig and shader instances.
	if is_instance_valid(_ghost):
		_ghost.show()
		return
	var i:int=game.airframe
	_ghost=load(Profile.AIRFRAMES[i]).instantiate()
	game.add_child(_ghost)
	preload("res://career/aircraft_finish.gd").apply(_ghost,i,Profile.levels[i],Profile.paint[i])
	for s in [-1,1]:
		var suffix:="L" if s<0 else "R"
		_wings.append(_ghost.find_child("Wing"+suffix,true,false))
	_jets=FlightJets.new()
	_ghost.add_child(_jets)
	_jets.setup(i,Profile.levels[i][0],Profile.low_fx())
	_fittings.fit(_ghost,i,Profile.levels[i])
	_legs=preload("res://airfields/gear/gear.gd").new()
	_ghost.add_child(_legs)
	_legs.build(i,Profile.low_fx())

func open():
	if active or game.demo or game.transition or game.supply:return
	if frames.size()<8:
		game.airfield.tip("还没有足够的飞行记录")
		return
	active=true
	_had_pause=game.paused
	game.paused=true
	game._muffle(true)
	game.valley.set_process(false)
	var cam:Camera3D=game.cam
	_last={"tr":cam.global_transform,"view":cam.fov,"mask":cam.cull_mask,"near":cam.near}
	for item in [game.hud,game.ship,game.signals,game.overlay,game.deck,game.wash,game.crash,game.surface_fx,game.operation]+game.trails:
		if is_instance_valid(item):
			_restore.append([item,item.visible])
			item.hide()
	if game.crash:
		_restore.append([game.crash.hud,game.crash.hud.visible])
		game.crash.hud.hide()
	game.disarm_controls()
	_clone()
	cursor=maxf(_first/float(HZ),_end()-10.)
	_flyby=Vector3.ZERO
	playing=true
	chrome=true
	rate=2
	mount=0
	_message=""
	_spot=-1
	show()
	set_process(true)
	_restore_jets()
	_render()

func close():
	if not active:return
	hide()
	set_process(false)
	active=false
	_ghost.hide()
	_jets.reset()
	var cam:Camera3D=game.cam
	cam.global_transform=_last.tr
	cam.cull_mask=_last.mask
	cam.fov=_last.view
	cam.near=_last.near
	for entry in _restore:
		if is_instance_valid(entry[0]):entry[0].visible=entry[1]
	_restore.clear()
	game.paused=_had_pause
	if not _had_pause:
		game._muffle(false)
		game.valley.set_process(true)
		game.arm_controls()
		if not game.pilot.failed and not game.pilot.victory:game.update_pose()
	elif game.overlay.visible and game.overlay.buttons.has("resume"):
		game.overlay.buttons.resume.grab_focus()

func _end()->float:
	return (_first+frames.size()-1)/float(HZ)

func seek(value:float):
	cursor=clampf(value,_first/float(HZ),_end())
	_flyby=Vector3.ZERO
	_restore_jets()
	_render()

func _restore_jets():
	# Only the previous three seconds affect the hot metal, wake and smoke.
	# Index by recorded time, including after the 150 s buffer has wrapped.
	_jets.reset()
	var tick:=floori(cursor*HZ+.00001)
	for n in range(maxi(_first,tick-3*HZ),tick):
		var row:Array=frames[n%MAX_FRAMES]
		_ghost.transform=row[0]
		_jets.history(n/float(HZ),row[4],row[5],row[1].x,row[7],row[8])

func _cycle_camera():
	mount=(mount+1)%CAMERAS.size()
	_flyby=Vector3.ZERO
	_render()

func handle(e:InputEvent):
	if e is InputEventJoypadButton and e.pressed:
		match e.button_index:
			JOY_BUTTON_B,JOY_BUTTON_START:close()
			JOY_BUTTON_X:_cycle_camera()
			JOY_BUTTON_A:
				if cursor>=_end():seek(0.)
				playing=not playing
			JOY_BUTTON_DPAD_LEFT:seek(cursor-.05)
			JOY_BUTTON_DPAD_RIGHT:seek(cursor+.05)
			JOY_BUTTON_DPAD_UP:rate=mini(rate+1,3)
			JOY_BUTTON_DPAD_DOWN:rate=maxi(rate-1,0)
			JOY_BUTTON_Y:chrome=not chrome
			JOY_BUTTON_LEFT_SHOULDER:seek(cursor-4.)
			JOY_BUTTON_RIGHT_SHOULDER:seek(cursor+4.)
			JOY_BUTTON_RIGHT_STICK:_next_highlight()
		if active:queue_redraw()
		return
	if e is InputEventMouseButton and e.pressed:
		if e.button_index==MOUSE_BUTTON_LEFT and e.position.y>Layout.safe(size).end.y-105.:
			var area:=Layout.safe(size)
			seek(lerpf(_first/float(HZ),_end(),clampf((e.position.x-area.position.x-59.)/(area.size.x-118.),0.,1.)))
		elif e.button_index==MOUSE_BUTTON_RIGHT:close()
	if not e is InputEventKey or not e.pressed:return
	match e.keycode:
		KEY_F3,KEY_ESCAPE:close()
		KEY_C:_cycle_camera()
		KEY_SPACE:
			if cursor>=_end():seek(0.)
			playing=not playing
		KEY_LEFT:seek(cursor-(.05 if e.shift_pressed else 3.))
		KEY_RIGHT:seek(cursor+(.05 if e.shift_pressed else 3.))
		KEY_UP:rate=mini(rate+1,3)
		KEY_DOWN:rate=maxi(rate-1,0)
		KEY_HOME:seek(0.)
		KEY_H:chrome=not chrome
		KEY_J:_next_highlight()
	if active:queue_redraw()

func _next_highlight():
	if highlights.is_empty():seek(_end()-6.)
	else:
		_spot=posmod(_spot+1,highlights.size())
		var item:Dictionary=highlights[_spot]
		seek(item.t-item.lead)
		_message=item.title
		_stop=cursor+item.lead+2.
	playing=true

func _process(dt):
	if playing:
		cursor=minf(_end(),cursor+minf(dt,.1)*RATES[rate])
		if cursor>=_end():playing=false
		_render()

func _render():
	var tick:=clampi(floori(cursor*HZ+.00001),_first,_first+frames.size()-1)
	var a:Array=frames[tick%MAX_FRAMES]
	var b:Array=frames[(tick+1)%MAX_FRAMES] if tick<_first+frames.size()-1 else a
	var t:=clampf(cursor*HZ-tick,0.,1.)
	_ghost.transform=a[0].interpolate_with(b[0],t)
	var state:Vector4=a[1].lerp(b[1],t)
	var gear:Vector4=a[2].lerp(b[2],t)
	var flap:Vector4=a[3].lerp(b[3],t)
	var fan:Vector4=a[4].lerp(b[4],t)
	var thermal:Vector4=a[5].lerp(b[5],t)
	var command:Vector4=a[8].lerp(b[8],t)
	# Shutdown and skill transitions happen at recorded ticks. Interpolating
	# their identifiers would invent a partial failure or an unrelated skill.
	if a[5].z>=1. or b[5].z>=1.:thermal.z=a[5].z
	command.x=a[8].x
	for i in 2:
		if game.airframe==0:_wings[i].basis=Basis(Vector3.UP,(1.-2.*i)*.579*state.y)
	_legs.pose(gear.x,gear.y,gear.z,gear.w,flap.x,flap.y)
	_legs.hook(flap.z)
	var at:=_ghost.position
	var axes:=_ghost.basis
	var cam:Camera3D=game.cam
	var offset:Vector3=[Vector3(1.,7.,33.),Vector3(-28.,6.,7.),Vector3(12.,3.,-25.),Vector3(12.,2.1,4.),Vector3(27.,3.,-128.)][mount]
	var pos:=at+axes*offset
	if mount==4:
		if _flyby.is_zero_approx() or _flyby.distance_to(at)>193.:_flyby=pos
		pos=_flyby
	pos.y=maxf(pos.y,game.airfield.deck_height(pos)+1.17)
	cam.position=pos
	cam.near=.15
	var up:=Vector3.UP if mount==4 else axes.y
	var aim:=at+axes.y*(2.9 if mount==0 else .7)
	if absf(up.dot((aim-pos).normalized()))>.996:up=axes.x
	cam.look_at(aim,up)
	cam.fov=clampf(1780./maxf(1.,pos.distance_to(at)),13.,68.) if mount==4 else [56.,47.,56.,76.][mount]
	_jets.fly(cursor,cam,fan,thermal,lerp_angle(a[6],b[6],t),state.x,a[7],command)
	_fittings.update(cursor,thermal.x,lerpf(a[9],b[9],t),roundi(command.x)-1,true,state.x,thermal.y)
	queue_redraw()

func _draw():
	if not active or not chrome:return
	var area:=Layout.safe(size)
	draw_set_transform(area.position)
	var w:=area.size.x-118.
	var y:=area.size.y-76.
	draw_style_box(_panel,Rect2(36.,y-20.,area.size.x-72.,80.))
	draw_rect(Rect2(59.,y,w,3.),EDGE)
	var start:=_first/float(HZ)
	var length:=maxf(.01,_end()-start)
	draw_rect(Rect2(59.,y,w*(cursor-start)/length,3.),SKY)
	for point in highlights:
		draw_rect(Rect2(57.+w*(point.t-start)/length,y-5.,4.,12.),AMBER)
	var label:String="回放   /   "+CAMERAS[mount]+"     %.2fx     %05.1f / %05.1f s"%[RATES[rate],cursor-start,length]
	L10n.draw(self,bold,Vector2(59.,y+35.),label,HORIZONTAL_ALIGNMENT_LEFT,476.,17,INK)
	var help:="Space  "+("暂停" if playing else "播放")+"     C  镜头     J  精彩片段     ← →  跳转     ↑ ↓  倍速     Esc  返回"
	if Profile.touch_hint:help="轻触进度条跳转     轻触精彩查看关键时刻"
	elif Profile.pad_hint:help="A  播放 / 暂停    X  镜头    LB / RB  跳转    R3  精彩    B  返回"
	L10n.draw(self,regular,Vector2(469.,y+35.),Profile.binding_hint(help),HORIZONTAL_ALIGNMENT_RIGHT,w-410.,16,MUTED)
	if cursor<_stop and not _message.is_empty():L10n.draw(self,bold,Vector2(0.,71.),_message,HORIZONTAL_ALIGNMENT_CENTER,area.size.x,25,AMBER)
