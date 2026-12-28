extends TextureRect
## Full-resolution hangar render target. Flight keeps the light factory rig.
## The source of truth for every fitted part is Profile.levels[airframe].
signal toggle_instruments

const Assembly = preload("res://menu/hangar/assembly.gd")
const ENGINE = preload("res://menu/hangar/engine.gd")
const AERO = preload("res://menu/hangar/aero.gd")
const SERVICE = preload("res://menu/hangar/service.gd")
const INSTRUMENTS = preload("res://menu/hangar/avionics.gd")
const LAMINATE = preload("res://menu/hangar/laminate.gd")
const UNITS = [ENGINE,AERO,AERO,SERVICE,INSTRUMENTS,INSTRUMENTS,SERVICE,LAMINATE]
const Sound = preload("res://menu/hangar/foley.gd")
const Studio = preload("res://menu/hangar/studio.gd")
const Finish = preload("res://menu/hangar/finish.gd")
const Inspection = preload("res://menu/hangar/inspection.gd")
const Cycle = preload("res://menu/hangar/test_cycle.gd")
const Fixtures = preload("res://menu/hangar/fixtures.gd")
const Framing = preload("res://menu/hangar/framing.gd")

var yaw:=-.68
var pitch:=.38
var zoom:=1.
var dragging:=false
var panning:=false
var rig:Node3D
var retro=preload("res://fleet/installed.gd").new()
var bench_time:=0.
var lens:Camera3D
var airframe:int
var auto_turn:=true
var paint_mode:=false
var shown_paint:=-1
var shown_serial:=-2
var viewport:SubViewport
var current:=-1
var units:Array=[]
var highlighted:Array=[]
var installed_levels:Array
var studio:=Studio.new()
var surface:=Finish.new()
var focus:Inspection
var camera:=Framing.new()
var demo:=Cycle.new()
var sounds:Sound
var station:Fixtures
var charge:=0.
var fitting:=-1.
var _replaced:=false
var _staged:Node3D
var _build:Assembly
var _software:=false
var _settling:=0.
var _arrival:=0.
var _zoom_to:=1.
var _resize_time:=0.
var _drag_delta:=Vector2.ZERO
var _drag_target:=Vector2.ZERO
var _needs_tick:PackedByteArray
var _thumb:=false
var _last_echo:=0.
var clean:=false
var openness:=0.
var details_open:=true
var side_space:=0.

# Keep at most one parked airframe. The studio, cameras, audio and full
# resolution targets are created only when the user actually enters.
var _assembly:Assembly
var assembled:=0
var _economy:bool

func _init_model(i:int) -> void:
	airframe=i
	installed_levels=Profile.levels[i].duplicate()
	_economy=Profile.low_fx()
	units.resize(8)
	_needs_tick.resize(8)
	viewport=SubViewport.new()
	viewport.own_world_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(viewport)

func matches(i:int) -> bool:
	return airframe==i and installed_levels==Profile.levels[i] and _economy==Profile.low_fx() and (not rig or _assembly!=null or retro.matches(i))

func refresh_equipment() -> void:
	# The detached aircraft has no camera or inspector. Keep its assembled
	# wings, gear and interiors and queue just the changed production parts.
	if not rig or lens or not complete() or retro.matches(airframe):return
	var changed:Array[int]=[]
	for slot in 8:
		var now:int=Profile.levels[airframe][slot]
		if Profile.Design.production(slot,installed_levels[slot])!=Profile.Design.production(slot,now):
			changed.append(slot)
	installed_levels=Profile.levels[airframe].duplicate()
	retro.fit(rig,airframe,installed_levels)
	if changed.is_empty():return
	_assembly=Assembly.new(true)
	for slot in changed:_fit_unit(slot,_assembly)
	_assembly.add(surface.bind_moving.bind(units,installed_levels[7]))
	if 7 in changed:_assembly.add(surface.set_grade.bind(Profile.Design.trim(installed_levels[7])))

func prepare(i:int) -> void:
	_init_model(i)
	_assembly=Assembly.new(true)
	shown_paint=Profile.paint[i]
	shown_serial=Profile.logbook.serial(i)
	_assembly.add(_mount)
	_assembly.add(_paint_rig)
	_assembly.add(_equipment)
	_assembly.add(_assemble.bind(0))

func _mount() -> void:
	rig=load(Profile.AIRFRAMES[airframe]).instantiate()
	viewport.add_child(rig)

func _paint_rig():
	surface.apply(rig,airframe,shown_paint,installed_levels[7],shown_serial)

func _equipment():
	retro.fit(rig,airframe,installed_levels)

func _assemble(slot:int) -> void:
	assembled=slot
	if slot<8:
		_fit_unit(slot,_assembly)
		_assembly.add(_assemble.bind(slot+1))
	else:
		surface.bind_moving(units,installed_levels[7])
		Studio.Gear.prepare(airframe,_assembly)
		if size.x==0. or size.x>=512.:studio.prepare(viewport,airframe,_assembly)

func complete() -> bool:
	return viewport!=null and _assembly==null

func advance_build(budget_usec:int) -> bool:
	if _assembly:
		_assembly.build(budget_usec)
		if _assembly.finished():_assembly=null
	return not _assembly

func recover(previous) -> void:
	_init_model(previous.airframe)
	previous.focus.clear()
	shown_paint=previous.shown_paint
	# A pilot may have sampled an uninstalled number or livery.
	shown_serial=-2 if previous.paint_mode else previous.shown_serial
	surface=previous.surface
	retro=previous.retro
	surface.set_echo(0.)
	rig=previous.rig
	rig.reparent(viewport,false)
	for i in 8:
		var unit=previous.units[i]
		unit.drive(0.,0.,0.,0.,-1.)
		unit.reparent(viewport,false)
		units[i]=unit

func setup(i:int, part:int, software:bool=false) -> void:
	if not viewport:_init_model(i)
	advance_build(0)
	paint_mode=part<0
	_thumb=paint_mode and size.x<512.
	_software=software
	mouse_default_cursor_shape=Control.CURSOR_DRAG
	studio.open(self,viewport,airframe,paint_mode)
	lens=Camera3D.new()
	lens.fov=25.
	lens.near=.064
	lens.far=180.
	viewport.add_child(lens)
	lens.current=true
	focus=Inspection.new()
	viewport.add_child(focus)
	focus.open()
	if not paint_mode:
		var comp:=ShaderMaterial.new()
		comp.shader=preload("res://menu/hangar/compose.gdshader")
		material=comp
		station=Fixtures.new()
		viewport.add_child(station)
		sounds=Sound.new()
		viewport.add_child(sounds)
		sounds.setup(i)
	camera.setup(i)
	if rig:units[0].set_plume()
	refinish()
	current=part
	if not paint_mode:
		camera.survey(self)
		# First establish the whole aircraft before the automatic cut-in.
		focus.select(rig,units,i,current)
		highlighted=focus.tracked
		demo.select(current,false,installed_levels[current],airframe)
		if not software:_arrival=1.12
	camera_pose()
	get_viewport().size_changed.connect(_queue_resize)
	if _thumb:viewport.render_target_update_mode=SubViewport.UPDATE_ONCE

func _queue_resize() -> void:
	_resize_time=.14

func refinish() -> void:
	show_paint(Profile.paint[airframe])

func show_paint(id:int, serial:int=-2) -> void:
	var number:int=Profile.logbook.serial(airframe) if serial==-2 else serial
	if id==shown_paint and number==shown_serial:return
	shown_paint=id
	shown_serial=number
	focus.clear()
	if not rig:
		_mount()
		_paint_rig()
		_equipment()
		for slot in 8:_fit_unit(slot)
	else:
		surface.repaint(airframe,id,number)
		for unit in units:unit.repaint(surface.palette)
	surface.bind_moving(units,installed_levels[7])
	if current>=0:focus.select(rig,units,airframe,current)
	if _thumb:viewport.render_target_update_mode=SubViewport.UPDATE_ONCE

func _fit_unit(slot:int, jobs:=Assembly.new()) -> void:
	if units[slot]:
		units[slot].drive(0.,0.,0.,0.,-1.)
		units[slot].free()
	var unit
	if _staged and slot==current:
		_build.build()
		unit=_staged
		_staged=null
		_build=null
		unit.visible=true
	else:
		unit=UNITS[slot].new()
		viewport.add_child(unit)
		unit.setup(rig,airframe,slot,Profile.Design.production(slot,installed_levels[slot]),surface.palette,jobs)
	units[slot]=unit
	unit.name="Station"+str(slot)
	jobs.add(unit.drive.bind(0.,0.,0.,0.,-1.))
	_needs_tick[slot]=0

func highlight(part:int, software:bool=false) -> void:
	if paint_mode:return
	_software=software
	_arrival=0.
	_settling=0.
	current=part
	focus.select(rig,units,airframe,current)
	highlighted=focus.tracked
	demo.select(current,not software,installed_levels[current],airframe)
	_zoom_to=1.
	camera.focus(self,current)

func mode_name() -> String:
	return demo.label()

func cycle_mode() -> void:
	if fitting>=0.:return
	_arrival=0.
	demo.next()
	_frame_demo()

func start_demo(held:bool) -> void:
	if fitting>=0.:return
	_arrival=0.
	demo.begin(held)
	_frame_demo()

func _frame_demo() -> void:
	if camera.pilot_view!=demo.cockpit() or camera.inlet_view!=demo.intake() or (auto_turn and not camera.closeup):
		camera.focus(self,current)

func release_demo(sustained:bool) -> void:
	demo.release(sustained)

func testing() -> bool:
	return demo.run

func status_text() -> String:
	if current<0:return ""
	if not demo.run and demo.activity[current]<=.05:
		return "虚拟测试    /    "+demo.phase_name(airframe) if demo.mode==0 else "虚拟测试    /    "+demo.label()
	var phase:=demo.phase_name(airframe)
	if current!=7 and demo.run:
		phase+="    ·    "+units[current].readout()
	elif current==7 and demo.power[7]>.67:
		phase+="    ·    相对回波 %d%%"%roundi(100.*units[7].return_ratio)
	return "虚拟测试    /    "+phase

func start_charge() -> void:
	if not _software:station.prepare(current)
	_arrival=0.
	demo.stop()
	if auto_turn or camera.pilot_view:camera.focus(self,current,true)

func set_charge(amount:float) -> void:
	charge=amount

func install(software:bool, index:int, level:int) -> void:
	_software=software
	_replaced=false
	charge=0.
	fitting=0.
	demo.stop()
	if not software:
		_build=Assembly.new(true)
		_staged=UNITS[index].new()
		_staged.visible=false
		viewport.add_child(_staged)
		_staged.setup(rig,airframe,index,Profile.Design.production(index,level),surface.palette,_build)

func fitting_status() -> String:
	return Fixtures.phase(current,fitting)

func set_fitting(t:float) -> void:
	fitting=t
	if _software:return
	if _build and t<.42:_build.build(1900)
	if not _replaced and t>=.42:
		focus.clear()
		installed_levels[current]=Profile.levels[airframe][current]
		retro.fit(rig,airframe,installed_levels)
		demo.configure(installed_levels[current],airframe)
		_fit_unit(current)
		camera.survey(self)
		surface.bind_moving(units,installed_levels[7])
		focus.select(rig,units,airframe,current)
		_replaced=true
	if current==7:
		var grade:float=Profile.levels[airframe][7]-2+smoothstep(.26,.82,t)
		surface.set_grade(minf(4.,grade)*.25+maxf(0.,grade-4.)*.067)

func end_fit() -> void:
	station.hide()
	studio.bounce.set_shader_parameter("service_jack",Vector3.ZERO)
	fitting=-1.
	_settling=.44
	units[current].drive(0.,0.,0.,0.,-1.)
	if current==7:surface.set_grade(Profile.Design.trim(installed_levels[7]))

func camera_pose() -> void:
	var feedback:=focus.vibration
	if current==0 and not paint_mode and Profile.shake and not Profile.still:
		feedback+=units[0].rumble()
	camera.aim(self,feedback)

func toggle_clean() -> void:
	clean=not clean
	_arrival=0.
	focus.clean=clean
	dragging=false
	panning=false

func _process(dt:float) -> void:
	if not is_instance_valid(lens):return
	if not paint_mode and side_space!=float(not details_open):
		side_space=move_toward(side_space,float(not details_open),dt*4.7 if not Profile.still else 1.)
		material.set_shader_parameter("side_space",smoothstep(0.,1.,side_space))
	if not paint_mode and openness!=float(clean):
		openness=move_toward(openness,float(clean),dt*3.2 if not Profile.still else 1.)
		material.set_shader_parameter("openness",smoothstep(0.,1.,openness))
	if _resize_time>0.:
		_resize_time=maxf(0.,_resize_time-dt)
		if _resize_time==0.:studio.resize(self,viewport)
	if _arrival>0.:
		_arrival=maxf(0.,_arrival-dt)
		if _arrival==0.:start_demo(false)
	demo.tick(dt)
	bench_time+=dt
	retro.update(bench_time,demo.power[0],sin(bench_time*2.)*demo.activity[2],-1)
	for i in 8:
		var motion:=demo.activity[i]>.0 or (fitting>=0. and i==current and not _software)
		if not motion and i!=0 and not _needs_tick[i]:continue
		var stage:=fitting if i==current and not _software else -1.
		units[i].drive(dt,demo.activity[i],demo.power[i],demo.cycles[i],stage)
		_needs_tick[i]=int(motion)
	if current==7 or demo.activity[7]>0. or _last_echo>0.:
		_last_echo=demo.activity[7]
		surface.set_echo(_last_echo)
	if not paint_mode:
		if fitting>=0. and not _software:
			station.drive(current,units[current],fitting)
			studio.bounce.set_shader_parameter("service_jack",station.contact_patch)
		focus.step(dt,charge,fitting,camera.tool_point(current),units[7],_software)
		var power:float=units[0].thrust() if current==0 else demo.power[current]
		sounds.mix_step(dt,current,installed_levels[current],demo.activity[current],power,
			demo.cycles[current],charge,fitting,camera.anchor(current))
	if auto_turn:
		var live:=demo.run or fitting>=0. or charge>0. or _settling>0. or clean
		camera.tick(self,dt,live,demo.cycles[7],units[0].thrust())
		_zoom_to=zoom
	else:
		zoom=lerpf(zoom,_zoom_to,1.-exp(-dt*15.))
		var motion:=_drag_target-_drag_delta
		var dr:=motion*(1.-exp(-dt*25.))
		_drag_delta+=dr
		yaw+=dr.x
		pitch=clampf(pitch+dr.y,-1.47,1.52)
		if camera.pilot_view:
			yaw=-PI+clampf(angle_difference(-PI,yaw),-1.266,1.266)
			pitch=clampf(pitch,-.58,1.212)
	_settling=maxf(0.,_settling-dt)
	camera_pose()
	studio.update(lens,camera.target if camera.inlet_view or fitting>=0. else camera.anchor(current),maxf(charge,sin(maxf(0.,fitting)*PI)),
		units[0].heat(),smoothstep(3.,14.,camera.width*zoom))

func reset_view() -> void:
	dragging=false
	panning=false
	_arrival=0.
	demo.stop()
	_drag_delta=Vector2.ZERO
	_drag_target=Vector2.ZERO
	if paint_mode:
		yaw=-.73
		pitch=.46
		zoom=1.
		camera.shift=Vector3.ZERO
		auto_turn=true
	else:camera.wide(self)
	refresh()

func refresh() -> void:
	_zoom_to=zoom
	camera_pose()
	viewport.render_target_update_mode=SubViewport.UPDATE_ONCE if _thumb else SubViewport.UPDATE_ALWAYS

func end_drag() -> void:
	dragging=false
	panning=false
	_drag_target=_drag_delta

func lose_focus() -> void:
	end_drag()
	if demo.latched:demo.stop()

func _manual() -> void:
	_arrival=0.
	if auto_turn:
		_zoom_to=zoom
		auto_turn=false
		_drag_delta=Vector2.ZERO
		_drag_target=Vector2.ZERO

func orbit(delta:Vector2) -> void:
	_manual()
	_drag_target+=delta

func _gui_input(e:InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_LEFT:
			if e.pressed and e.double_click and not paint_mode:
				toggle_instruments.emit()
				accept_event()
				return
			dragging=e.pressed
			if dragging:_manual()
		elif e.button_index in [MOUSE_BUTTON_MIDDLE,MOUSE_BUTTON_RIGHT]:
			panning=e.pressed
			if panning:_manual()
		elif e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			_manual()
			var ratio:=pow(.89 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1./.89,maxf(.5,e.factor))
			if camera.pilot_view:_zoom_to=clampf(_zoom_to*ratio,.5,1.365)
			else:_zoom_to=clampf(_zoom_to*ratio,maxf(.12,2.1/camera.width),maxf(1.45,25./camera.width))
		accept_event()
	if e is InputEventMouseMotion:
		if dragging:orbit(e.relative*Vector2(.0085,.0076))
		if panning:
			var basis:=lens.transform.basis
			var delta:Vector3=(basis.y*e.relative.y-basis.x*e.relative.x)*camera.width*zoom/camera.field(self)
			camera.shift=(camera.shift+delta).limit_length(.118 if camera.pilot_view else 12.)
