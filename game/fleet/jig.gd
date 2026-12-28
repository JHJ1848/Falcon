extends RefCounted
## The flight installation and the inspection jig share the same surveyed
## transform. Only this jig has separate moving piece groups.
const Ports=preload("res://fleet/ports.gd")
const Cartridge=preload("res://fleet/cartridge.gd")
const Studio=preload("res://menu/hangar/studio.gd")
const Finish=preload("res://career/aircraft_finish.gd")
const PHASES=["聚焦安装位","开启检修盖","脱开连接器","对准导轨","推入设备舱","液压锁定","母线供电","舱盖复位","系统自检"]
const STARTS=[0.,.086,.176,.31,.46,.666,.747,.82,.922]
var studio:=Studio.new()
var fitted:=preload("res://fleet/installed.gd").new()
var frame:=0
var display:TextureRect
var viewport:SubViewport
var lens:Camera3D
var ship:Node3D
var prefetch
var mockup
var sites:Array[Dictionary]=[]
var dock:=""
var unit:=""
var previous:=""
var shown:=1
var prior:=1
var ready:=false
var failed:=false
var solo:=false
var compare:=false
var cutaway:=false
var spread:=false
var survey:=false
var testing:=false
var action:=""
var zoom:=1.
var yaw:=-.8
var pitch:=.61
var pan:=Vector2.ZERO
var clock:=0.
var focus:=0.
var separation:=0.
var section:=0.
var pull:=0.
var pose:=Transform3D.IDENTITY
var aim:=Vector3.ZERO
var radius:=0.
var opening:=0.
var light:OmniLight3D
var _last_tick:=-1.
var _coating:=1
const Powerplant=preload("res://menu/hangar/engine.gd")
const Jobs=preload("res://menu/hangar/assembly.gd")
var _motor:Powerplant
var _mount:Jobs
var _grade:=-1
var _stage:=0

func _power(level:int):
	if frame!=2 or _grade==level:return
	_grade=level
	if _motor:_motor.free()
	_motor=Powerplant.new()
	ship.add_child(_motor)
	_mount=Jobs.new(true)
	_motor.hide()
	_motor.setup(ship,frame,0,level,Finish._palette(frame,Profile.paint[frame]),_mount)

func _assemble()->bool:
	var levels:Array=mockup.levels if mockup else Profile.levels[frame]
	match _stage:
		0:
			if not prefetch.has_aircraft(frame):return false
			ship=load(Profile.AIRFRAMES[frame]).instantiate()
			viewport.add_child(ship)
			ship.hide()
		1:
			_coating=levels[7]
			Finish.apply(ship,frame,levels,Profile.paint[frame])
		2:
			fitted.fit(ship,frame,levels,"",mockup.inventory if mockup else null)
			for a in fitted.anchors.get(dock,[]):a.hide()
			_power(levels[0])
		3:
			if _mount:
				_mount.build(2900)
				if not _mount.finished():return false
				_mount=null
				_motor.show()
			ship.visible=not solo
		_:return true
	_stage+=1
	return false

func readout()->float:
	return (_stage+prefetch.bench_progress()+float(ready))/6.

func setup(window,control:Control,index:int,sample=null):
	mockup=sample
	frame=index
	prefetch=window.prefetch
	display=window.box(control,TextureRect.new(),0,0,1280,720)
	viewport=SubViewport.new()
	display.add_child(viewport)
	studio.backdrop(window.field)
	studio.open(display,viewport,frame,true)
	# The full-size hangar preview also owns a floor/reflection pair.
	# At macro range the work light and one MSAA viewport are sufficient.
	resize()
	display.get_viewport().size_changed.connect(resize)
	prefetch.warm_airframe(frame)
	lens=Camera3D.new()
	lens.fov=27.
	lens.near=.027
	lens.far=140.
	viewport.add_child(lens)
	lens.position=Vector3(12.,10.,18.)
	lens.look_at(Vector3.ZERO)
	lens.current=true
	light=OmniLight3D.new()
	light.light_color=Color("ffddbc")
	light.omni_range=2.23
	light.omni_attenuation=1.58
	light.light_energy=0.
	viewport.add_child(light)

func resize():
	if not is_instance_valid(display) or not display.is_inside_tree():return
	var s:=clampf(display.get_screen_transform().get_scale().x,.85,1. if Profile.low_fx() else (1.65 if studio.fine else 1.35))
	viewport.size=Vector2i((display.size*.5*s).ceil())*2
	viewport.msaa_3d=Viewport.MSAA_2X if not studio.fine else Viewport.MSAA_4X

func choose(key:String,id:String,grade:int,old:String,old_grade:int):
	var moved:=key!=dock
	dock=key
	unit=id
	previous=old
	shown=grade
	prior=old_grade
	ready=false
	failed=false
	compare=false
	survey=false
	action=""
	testing=false
	focus=0.
	if moved:
		yaw=.78 if key in ["nose","fusion","radome"] else .91
		pitch=.74
		zoom=1.
		pan=Vector2.ZERO
		solo=false
		cutaway=false
		spread=false
		separation=0.
		section=0.
	pose=Ports.pose(frame,key)
	for station in sites:station.home.free()
	sites.clear()
	for port in fitted.anchors:
		for node in fitted.anchors[port]:node.visible=port!=key
	prefetch.bench_files(["rail",id,old])

func _populate():
	if not prefetch.bench_ready():return
	var rail:PackedScene=prefetch.bench_asset("rail")
	var part:PackedScene=prefetch.bench_asset(unit)
	var last:PackedScene=prefetch.bench_asset(previous) if previous!="" else null
	if not rail or not part or (previous!="" and not last):
		failed=true
		return
	for side:float in ([1.,-1.] if Ports.paired(frame,dock) else [1.]):
		var home:=Node3D.new()
		home.transform=Ports.pose(frame,dock,side)
		viewport.add_child(home)
		var bed:=Cartridge.new()
		bed.setup(home,rail,"rail",frame,1)
		var payload:=Cartridge.new()
		payload.setup(home,part,unit,frame,shown)
		var outline:=Cartridge.new()
		outline.setup(home,part,unit,frame,shown,true)
		var retired:Cartridge
		if last:
			retired=Cartridge.new()
			retired.setup(home,last,previous,frame,prior)
		sites.append({"home":home,"bed":bed,"item":payload,"ghost":outline,"old":retired})
	ready=true

func begin(verb:String,grade:int):
	compare=false
	action=verb
	shown=grade
	survey=false
	testing=false
	solo=verb=="make" or (verb=="level" and previous!=unit)
	separation=0.
	section=0.
	cutaway=false
	spread=false
	zoom=1.
	pan=Vector2.ZERO
	yaw=.97
	pitch=.64
	for site in sites:
		site.item.grade(grade)
		site.ghost.grade(grade)

func commit():
	action=""
	solo=false
	# Keep the mounted copy in the manifest even while its close-up takes
	# its place. Changing the selected station must reveal it again.
	if _stage<4:
		_stage=1 if ship else 0
		return
	var current:Array=mockup.levels if mockup else Profile.levels[frame]
	_power(current[0])
	if _mount:_stage=3
	if mockup or not fitted.matches(frame):
		var levels:Array=mockup.levels if mockup else Profile.levels[frame]
		if _coating!=levels[7]:
			_coating=levels[7]
			Finish.apply(ship,frame,levels,Profile.paint[frame])
		fitted.fit(ship,frame,levels,"",mockup.inventory if mockup else null)
		for a in fitted.anchors.get(dock,[]):a.hide()
		fitted.update(clock,0.,0.,-1,true)

func which_step(t:float)->int:
	for i in range(STARTS.size()-1,-1,-1):
		if t>=STARTS[i]:return i
	return 0

func phase(t:float)->String:
	var i:=which_step(t)
	if action=="remove" and i>=3:
		return ["退出滑轨","回收插件","回收液压杆","关闭接口","舱盖复位","机体自检"][i-3]
	if action in ["make","level"] and solo and i<3:return "校准工装"
	if previous!="" and i==3:return "取出旧组件"
	return PHASES[i]

func orbit(delta:Vector2):
	yaw-=delta.x
	pitch=clampf(pitch+delta.y,-1.45,1.48)

func reset_view():
	yaw=.92
	pitch=.74
	zoom=1.
	pan=Vector2.ZERO
	cutaway=false
	spread=false
	compare=false
	survey=false
	solo=false
	testing=false

func _camera(dt:float,t:float):
	var normal:=pose.basis.orthonormalized()
	var s:=pose.basis.get_scale().abs()
	var entire:=survey and t<0.
	var extend:=smoothstep(.19,.39,t)*(1.-smoothstep(.52,.75,t))
	var offset:=Vector3(0.,.12+.31*separation+.09*extend,.4*extend)
	var target:=pose*offset
	if entire:target=Vector3.ZERO
	var factor:=maxf(s.z,.74*s.x)
	var distance:float=(4.54*factor+1.48*separation+1.53*extend)*zoom
	if entire:distance=(54. if frame==2 else 46.)*zoom
	if not ready:distance=maxf(distance,6.)
	if solo and t<0.:distance*=.85
	var damping:=1.-exp(-dt*8.85)
	if Profile.still:damping=1.
	var dir:=Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))
	var up:=normal.y
	if entire:up=Vector3.UP
	else:dir=normal*dir
	var basis:=Basis.looking_at(-dir,up)
	var speed:=minf(1.,damping*1.5)
	aim=aim.lerp(target+basis*Vector3(pan.x,pan.y,0.)*distance*.08,damping)
	var old:=lens.basis.get_rotation_quaternion()
	lens.basis=Basis(old.slerp(basis.get_rotation_quaternion(),speed))
	if radius==0.:radius=25.
	radius=lerpf(radius,distance,damping)
	lens.position=aim+lens.basis.z*radius
	studio.update(lens,aim,0.,0.,1.)
	var pulse:=smoothstep(.69,.77,t)*(1.-smoothstep(.81,1.,t))
	light.position=target+dir*1.08+up*.47+normal.x*(.39+.12*sin(clock*.64))
	light.light_energy=.52+.84*pulse
	light.light_color=Color("ffddbc").lerp(Color("80eaff"),pulse)
	if studio.background:
		studio.background.set_shader_parameter("blur",0. if Profile.low_fx() else lerpf(4.7,1.8,pull))

func _frame(site:Dictionary,t:float,primary:bool):
	var running:=t>=0.
	var remove:=action=="remove"
	var empty:=compare and (previous=="" or (previous==unit and prior==shown))
	var isolated:=solo and not running
	var old:Cartridge=site.old
	var bed:Cartridge=site.bed
	var item:Cartridge=site.item
	var ghost:Cartridge=site.ghost
	var retire:=running and (remove or (old!=null and not solo))
	var bench:=not running and (spread or cutaway or isolated)
	site.home.visible=(primary or not solo) and not empty
	if not site.home.visible:return
	var lock:=smoothstep(.082,.173,t)*(1.-smoothstep(.648,.764,t)) if running else float(bench)
	var open:=smoothstep(.087,.232,t)*(1.-smoothstep(.812,.94,t)) if running else float(bench)
	opening=open
	var discharge:=smoothstep(.71,.816,t)*(1.-smoothstep(.84,.971,t))
	var powered:=smoothstep(.725,.888,t) if running else 1.
	var stroke:=powered*(.5+.5*sin(clock*2.98)) if testing else discharge
	var load_factor:=1.63 if shown>=6 else 1.
	bed.root.visible=not isolated
	bed.drive(clock,open,lock,powered,discharge,separation,section)
	if old:
		old.root.visible=compare or (retire and t<.46)
		if old.root.visible:
			old.slide(smoothstep(.206,.454,t))
			old.drive(clock,0.,0.,1.-smoothstep(.129,.188,t),0.,separation,section)
	var seat:=smoothstep(.432 if retire else .314,.671,t)
	ghost.root.visible=running and not remove and t>=.205 and seat<.932
	ghost.drive(clock,0.,0.,1.,.25,0.,0.)
	item.root.visible=not compare and not remove and (not running or t>=(.443 if retire else .316))
	if item.root.visible:
		item.slide(1.-seat if running else 0.)
		item.drive(clock,stroke,0.,powered,discharge*load_factor,separation,section)

func tick(dt:float,t:float):
	clock+=dt
	if _stage<4 and not _assemble():return
	if not ready and not failed:_populate()
	focus=minf(1.,focus+dt*2.4)
	var speed:=1. if Profile.still else minf(1.,dt*3.91)
	separation=move_toward(separation,float(spread),speed)
	section=move_toward(section,float(cutaway),speed*1.49)
	pull=move_toward(pull,float(survey),speed)
	ship.visible=not solo
	if ready and (t>=0. or not Profile.low_fx() or clock-_last_tick>.03):
		_last_tick=clock
		for i in sites.size():_frame(sites[i],t,i==0)
		fitted.update(clock,0.,0.,-1)
	_camera(dt,t)
