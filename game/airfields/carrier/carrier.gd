extends Node3D
## 海隼号 CV-18. All poses in flight-deck metres, +Y up and -Z for launch.
## This script owns presentation and static contact bounds. The flight model
## remains the sole authority on thrust, gear, touchdown and arrestment.

const COATING = preload("res://airfields/carrier/marine.gdshader")
const SURFACE = preload("res://airfields/carrier/deck.gdshader")
const APPROACH = preload("res://airfields/carrier/approach.gdshader")
const GLIDE = preload("res://airfields/carrier/glideslope.gdshader")
const VAPOR = preload("res://airfields/carrier/vapor.gdshader")
const WATERLINE = preload("res://career/scenery/waterline.gd")
const STRAKES = [
	[-149.,.022],[-143.,.118],[-132.,.283],[-120.,.43],[-105.,.612],
	[-88.,.765],[-66.,.882],[-38.,.976],[-11.,1.],[16.,1.],[48.,.99],
	[81.,.95],[109.,.91],[133.,.84],[151.,.776],[157.,.674]]
const CATWALKS = [
	[-26.,-74.,30.],[-28.,22.,128.],[-26.,128.,38.],
	[48.94,105.,46.],[55.97,-1.,71.],[48.94,-95.,28.]]
const LANDING_AID := Vector3(-20.76,0.,-88.6)
const WIRES = [-66.,-56.,-46.]
const HOOK := 6.30
const RELEASE := -93.
const START := 112.
const SLOT_START := 108.
const SLOT_END := -98.

var solids: Array = []
var stands: Array[Transform3D] = []
var _budget := false
var _mesh: Dictionary = {}
var _paint: ShaderMaterial
var _lamps: ShaderMaterial
var _lens: ShaderMaterial
var _mist: ShaderMaterial
var _vents: MultiMeshInstance3D
var _grain: Texture2D
var _clock := 0.
var _frame_y := 2.28
var _front_wheel := -4.50

var _radar: MeshInstance3D
var _sock: MeshInstance3D
var _tug: MeshInstance3D
var _wheels: Array[MeshInstance3D] = []
var _platforms: Array[MeshInstance3D] = []
var _doors: Array[MeshInstance3D] = []
var _splash: MeshInstance3D
var _pistons: Array[MeshInstance3D] = []
var _shuttle: MeshInstance3D
var _bridle: MeshInstance3D
var _cables: Array[MeshInstance3D] = []
var _jacks: Array[MeshInstance3D] = []

var _first := true
var _last_z := START
var _latched := false
var _detached := -100.
var _raised := 0.
var _next_vent := 0
var _last_vent := -100.
var _inbound := false
var _wire_level := 0.
var _caught := -1
var _tip := Vector3.ZERO
var _hold := 0.
var _recover := false


func build(economy: bool, frame: int = -1) -> void:
	_budget = economy
	var profile := get_node_or_null("/root/Profile")
	if frame<0:frame=clampi(int(profile.get("active")),0,2) if profile else 0
	var gear = load("res://airfields/gear/gear.gd")
	_frame_y = gear.HEIGHT[frame]
	_front_wheel = gear.NOSE_Z[frame]
	_grain = load("res://airfields/carrier/marine.png")
	_load_groups("Tideway")
	_load_groups("FlightSystems")
	_paint = _material(COATING)
	_lamps = _material(APPROACH)
	_lens = _material(GLIDE)
	_structure()
	_equipment()
	_repeated_hardware()
	_lighting()
	_catapult()
	_foam()
	_bounds()
	_mesh.clear()


func _load_groups(asset: String) -> void:
	var packed: PackedScene = load("res://airfields/carrier/%s.glb" % asset)
	var imported := packed.instantiate()
	# All mesh transforms in the transport GLB are identity. The local frames
	# for moving parts are the original CAD hinge, axle or slew-ring origins.
	for item: MeshInstance3D in imported.find_children("*","MeshInstance3D",true,false):
		_mesh[String(item.name)] = item.mesh
	imported.free()


func _material(program: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = program
	if program == SURFACE or program == COATING or program == VAPOR:
		mat.set_shader_parameter("wear",_grain)
	if program == SURFACE or program == COATING:
		mat.set_shader_parameter("economy",_budget)
	return mat


func _view_limit(item: GeometryInstance3D, metres: float, shadows: bool) -> void:
	item.visibility_range_end = metres * (.67 if _budget else 1.)
	item.visibility_range_end_margin = minf(48.,metres*.09)
	if not shadows:
		item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _part(key: String, at: Vector3, limit: float, shadows: bool = true,
		parent: Node3D = null) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.name = key
	item.mesh = _mesh[key]
	item.material_override = _paint
	item.position = at
	_view_limit(item,limit,shadows)
	if parent:
		parent.add_child(item)
	else:
		add_child(item)
	return item


func _instances(key: String, poses: Array[Transform3D], limit: float,
		params: PackedColorArray = PackedColorArray(), mat: ShaderMaterial = null) -> void:
	if poses.is_empty():return
	var group := MultiMesh.new()
	group.mesh = _mesh[key]
	group.transform_format = MultiMesh.TRANSFORM_3D
	group.use_custom_data = not params.is_empty()
	group.instance_count = poses.size()
	for i in poses.size():
		group.set_instance_transform(i,poses[i])
		if group.use_custom_data:group.set_instance_custom_data(i,params[i])
	var item := MultiMeshInstance3D.new()
	item.name = key
	item.multimesh = group
	item.material_override = mat if mat else _paint
	_view_limit(item,limit,false)
	add_child(item)


func _structure() -> void:
	var hull := _material(COATING)
	hull.set_shader_parameter("hull_plating",true)
	var glazing := _material(COATING)
	glazing.set_shader_parameter("bridge_glass",true)
	var deck := _material(SURFACE)
	deck.set_shader_parameter("plan",load("res://airfields/carrier/deck_plan.png"))
	_part("Keel",Vector3.ZERO,2550.,false).material_override = hull
	_part("Shell",Vector3.ZERO,5800.).material_override = hull
	_part("Island",Vector3.ZERO,5200.).material_override = hull
	_part("Glass",Vector3.ZERO,4300.).material_override = glazing
	_part("Deck",Vector3.ZERO,5800.).material_override = deck
	_part("Rails",Vector3.ZERO,1830.,false)
	_part("Frames",Vector3.ZERO,1540.,not _budget)
	_part("Skin",Vector3.ZERO,532.,false)
	_part("Lifelines",Vector3.ZERO,538.,false)
	_radar = _part("Radar",Vector3(40.,33.7,-5.1),1800.,not _budget)
	for z in [-66.,66.]:
		_platforms.append(_part("Lift",Vector3(56.92,0.,z),1900.))
		for side in [-1.,1.]:
			_doors.append(_part("Shutter",Vector3(18.7,-6.,z+5.18*side),594.,false))
	for z in [98.2,67.7,-68.,-98.5]:
		var yaw := .88 if z>0. else PI-.88
		stands.append(Transform3D(Basis(Vector3.UP,yaw),Vector3(33.6,0.,z)))
	_lift_motion()


func _equipment() -> void:
	var pole := Vector3(-20.54,0.,72.)
	_part("Mast",pole,916.)
	_sock = _part("Sock",pole+Vector3.UP*6.78,916.)
	_sock.rotation = Vector3(.39,.73,0.)
	_part("Datum",LANDING_AID,1190.)
	for side in [-1.,1.]:
		_part("Plant",Vector3(41.65,0.,32.*side),621.)
		_part("Power",Vector3(35.46,0.,31.94*side),621.)
	var tender := _part("Tender",Vector3(26.9,0.,30.7),734.)
	tender.rotation.y = .12
	_tug = _part("Tug",Vector3(18.78,0.,88.),644.)
	for s in [-1.,1.]:
		for z in [-2.142,1.48,2.841]:
			var ty := _part("TenderWheel",Vector3(s*1.25,.574,z),734.,false,tender)
			if s<0.:ty.rotation.y = PI
		for z in [-1.446,1.446]:
			var wh := _part("TugWheel",Vector3(s*1.17,.424,z),644.,false,_tug)
			_wheels.append(wh)
	_patrol()


func _repeated_hardware() -> void:
	var posts: Array[Transform3D] = []
	var nets: Array[Transform3D] = []
	for walk in CATWALKS:
		var x: float = walk[0]
		var side := signf(x)
		var yaw := 0. if x>0. else PI
		var start: float = walk[1]-walk[2]*.5
		var count := ceili(walk[2]/2.38)
		for i in count+1:
			var z: float = start+walk[2]*float(i)/count
			posts.append(Transform3D(Basis(Vector3.UP,yaw),Vector3(x+side*.85,-1.626,z)))
		var bays := floori(walk[2]/2.925)
		for i in bays:
			var z: float = walk[1]+(float(i)-float(bays-1)*.5)*2.925
			nets.append(Transform3D(Basis(Vector3.UP,yaw),Vector3(x-side,-.391,z)))
	_instances("Net",nets,378.)
	_instances("Stanchion",posts,304.)
	# Spatial chunks prevent the full 300 m of drains, cleats and pad eyes
	# drawing whenever the camera looks back at one end of the rail.
	for section in 6:
		var clamps: Array[Transform3D] = []
		var drains: Array[Transform3D] = []
		var anchors: Array[Transform3D] = []
		for i in 50:
			var z := -149.5+section*50.+i
			for side in [-1.,1.]:
				if z>=-140. and z<=146.:
					drains.append(Transform3D(Basis.IDENTITY,Vector3(15.35*side,.013,z)))
				if z>=-118. and z<=121. and i%2==0:
					clamps.append(Transform3D(Basis.IDENTITY,Vector3(.389*side,-.01,z)))
				if i%5==0 and z>=-139. and z<=148.:
					for u in [4.74,10.31,20.87]:
						if u>20. and z < -111.:continue
						anchors.append(Transform3D(Basis.IDENTITY,Vector3(side*u,.003,z)))
			if i%5==0 and z>=-110. and z<=133.:
				for x in [23.5,30.5,37.5,44.5]:
					if absf(z)<21. and x>31.:continue
					anchors.append(Transform3D(Basis.IDENTITY,Vector3(x,.003,z)))
		_instances("RailLocks",clamps,123.)
		_instances("Drain",drains,143.)
		_instances("Anchor",anchors,117.)


func _lighting() -> void:
	var bases: Array[Transform3D] = []
	var lights := PackedColorArray()
	var recessed := Basis.from_scale(Vector3(1.,.41,1.))
	for z in range(-145,146,5):
		for s in [-1.,1.]:
			bases.append(Transform3D(recessed,Vector3(14.61*s,.011,z)))
			var color := Color(.54,.863,1.) if absf(z)<115. else Color(1.,.52,.072)
			color.a = (150.+z)/312.
			lights.append(color)
	for z in [-148.,157.]:
		for x in range(-14,15,2):
			bases.append(Transform3D(recessed,Vector3(x,-.004,z)))
			var color := Color(.065,1.,.54) if z<0. else Color(1.,.037,.014)
			color.a = (150.+z)/312.
			lights.append(color)
	_instances("Inset",bases,308.)
	_instances("Optic",bases,1540.,lights,_lamps)
	bases.clear()
	lights.clear()
	for s in [-1.,1.]:
		for j in 5:
			bases.append(Transform3D(Basis.IDENTITY,LANDING_AID+Vector3(s*(.91+j*.566),2.65,-.67)))
			lights.append(Color(0.,0.,0.))
		for j in 3:
			bases.append(Transform3D(Basis.IDENTITY,LANDING_AID+Vector3(s*(2.23+(j-1)*.51),3.42,-.487)))
			lights.append(Color(2.,0.,0.))
	for j in 7:
		bases.append(Transform3D(Basis.IDENTITY,LANDING_AID+Vector3(0.,2.65+(j-3)*.433,-.793)))
		lights.append(Color(1.,float(j),0.))
	_instances("Lens",bases,1360.,lights,_lens)

func _catapult() -> void:
	_shuttle = _part("Carriage",Vector3(0.,0.,START+_front_wheel-.28),198.,false)
	_bridle = _part("Bridle",Vector3(0.,.07,0.),156.,false,_shuttle)
	_splash = _part("Deflector",Vector3(0.,-.009,124.20),552.)
	for s in [-1.,1.]:
		_pistons.append(_part("Ram",Vector3(5.16*s,0.,127.),257.,false))
	for z in WIRES:
		for s in [-1.,1.]:
			_cables.append(_part("Wire",Vector3(16.04*s,0.,z),364.,false))
			_jacks.append(_part("Jack",Vector3(11.64*s,0.,z),164.,false))
	_update_deflector()
	_draw_cables()
	_mist = _material(VAPOR)
	var group := MultiMesh.new()
	group.mesh = QuadMesh.new()
	group.transform_format = MultiMesh.TRANSFORM_3D
	group.use_custom_data = true
	group.instance_count = 42 if _budget else 84
	for i in group.instance_count:
		group.set_instance_transform(i,Transform3D(Basis.IDENTITY,Vector3(0.,.07,_vent_z(i,group.instance_count))))
		group.set_instance_custom_data(i,Color(-100.,0.,0.,0.))
	_vents = MultiMeshInstance3D.new()
	_vents.name = "Steam manifold"
	_vents.multimesh = group
	_vents.material_override = _mist
	_vents.extra_cull_margin = 9.
	_vents.visible = true
	_view_limit(_vents,421.,false)
	add_child(_vents)


func _foam() -> void:
	# Reuse the active sea spectrum and the same wave shader as the freighters.
	var node := get_parent()
	var spectrum: Texture2D
	while node:
		if "water" in node and node.get("water") is ShaderMaterial:
			spectrum = node.get("water").get_shader_parameter("waves")
			break
		node = node.get_parent()
	if spectrum == null:
		var field := FileAccess.get_file_as_bytes("res://career/scenery/swell.bin")
		var ocean := Image.create_from_data(512,512,false,Image.FORMAT_RGBA8,field)
		ocean.generate_mipmaps()
		spectrum = ImageTexture.create_from_image(ocean)
	var foam := ShaderMaterial.new()
	foam.shader = preload("res://career/scenery/waterline.gdshader")
	foam.set_shader_parameter("waves",spectrum)
	foam.set_shader_parameter("economy",_budget)
	# Interpolate the two native boot topping sections where y=-18 exactly.
	var ratio := .56/1.04
	var width := lerpf(20.8,20.91,ratio)
	var length_scale := lerpf(.97,.972,ratio)
	var rim := PackedVector2Array()
	for section in STRAKES:
		rim.append(Vector2(10.-section[1]*width,section[0]*length_scale))
		rim.insert(0,Vector2(10.+section[1]*width,section[0]*length_scale))
	var builder := WATERLINE.new()
	builder._emit(rim,5.39)
	for strips: SurfaceTool in builder.groups.values():
		var contact := MeshInstance3D.new()
		contact.name = "Bow foam"
		contact.mesh = strips.commit()
		contact.position.y = -18.
		contact.material_override = foam
		_view_limit(contact,1490.,false)
		add_child(contact)
	builder.free()


func _solid(center: Vector3, dimensions: Vector3, yaw: float = 0.) -> void:
	solids.append([Transform3D(Basis(Vector3.UP,yaw),center),dimensions])


func _bounds() -> void:
	# Strip cross sections follow the clipped bow, sponsons and stern. The top
	# of the load-bearing deck is exactly 35 mm below the tyre contact plane.
	for area in [
			[-150.,-144.,-16.8,27.],[-144.,-128.,-20.8,33.],
			[-128.,-110.,-21.6,41.],[-110.,-91.,-22.5,48.],
			[-91.,-58.,-25.,48.],[-58.,-40.,-25.,48.],
			[-40.,40.,-27.,55.],[40.,93.,-27.,48.],[93.,131.,-25.,48.],
			[131.,148.,-25.,44.],[148.,154.,-23.,41.],[154.,162.,-21.,34.]]:
		_solid(Vector3((area[2]+area[3])*.5,-.80,(area[0]+area[1])*.5),
			Vector3(area[3]-area[2],1.53,area[1]-area[0]))
	for i in STRAKES.size()-1:
		var start: Array = STRAKES[i]
		var end: Array = STRAKES[i+1]
		_solid(Vector3(10.,-10.22,(start[0]+end[0])*.49),
			Vector3((start[1]+end[1])*21.3,17.34,(end[0]-start[0])*.98))
	_solid(Vector3(41.,6.65,0.),Vector3(12.4,13.30,35.7))
	_solid(Vector3(41.,18.1,-6.46),Vector3(17.28,9.6,20.7))
	_solid(Vector3(41.,18.84,10.94),Vector3(10.44,11.63,13.59))
	_solid(Vector3(40.,31.1,-5.1),Vector3(6.17,16.56,6.28))
	_solid(Vector3(41.,33.5,7.),Vector3(1.85,23.7,2.16))
	_solid(Vector3(-20.54,3.4,72.),Vector3(.34,6.8,.34))
	_solid(LANDING_AID+Vector3.UP*2.31,Vector3(7.16,1.78,.94))
	_solid(LANDING_AID+Vector3.UP*2.21,Vector3(1.08,4.42,1.02))
	_solid(Vector3(26.9,1.45,30.7),Vector3(3.,2.9,7.4),.12)
	for s in [-1.,1.]:
		_solid(Vector3(41.65,1.33,s*32.),Vector3(7.12,2.66,2.52))
		_solid(Vector3(35.46,1.11,s*31.94),Vector3(2.22,2.22,4.04))


func _lift_motion() -> void:
	for i in _platforms.size():
		# Hold both mechanical stops. The hangar door only opens after the
		# trolley reaches deck -1 and closes before the lift starts up again.
		var t := fposmod(_clock+float(i)*27.+7.,54.)
		var down := smoothstep(5.,16.,t)*(1.-smoothstep(32.,43.,t))
		var open := smoothstep(16.,20.,t)*(1.-smoothstep(27.,31.,t))
		_platforms[i].position.y = -10.14*down
		var z := _platforms[i].position.z
		_doors[i*2].position.z = z-5.18-open*10.34
		_doors[i*2+1].position.z = z+5.18+open*10.34


func mobile_bodies() -> Array:
	var size := _tug.mesh.get_aabb()
	return [[_tug, size.size, size.get_center()]]

func _patrol() -> void:
	# Aircraft tractors work both forward and reverse along the safe lane.
	# Analytic arc length keeps rolling speed in phase at each turnaround.
	var z := 4.+109.*cos(_clock*.048+.616)
	_tug.position.z = z
	var spin := (z-4.)/.424
	for i in _wheels.size():
		_wheels[i].basis = Basis(Vector3.RIGHT,spin)*Basis(Vector3.UP,PI if i<2 else 0.)


func _between(item: Node3D, a: Vector3, b: Vector3) -> void:
	var span := b-a
	var axis := span.normalized()
	var x := axis.cross(Vector3.FORWARD if absf(axis.z)<.93 else Vector3.RIGHT).normalized()
	item.transform = Transform3D(Basis(x,span,x.cross(axis)),a)


func _update_deflector() -> void:
	_splash.rotation.x = -.769*smoothstep(0.,1.,_raised)
	for i in _pistons.size():
		var x := -5.16 if i==0 else 5.16
		var pin := _splash.transform*Vector3(x,-.207,3.11)
		_between(_pistons[i],Vector3(x,-.265,128.44),pin)


func _vent_z(index: int, count: int) -> float:
	return lerpf(SLOT_START,SLOT_END,float(index)/float(count-1))


func _bleed(z: float, thrust: float) -> void:
	var group := _vents.multimesh
	while _next_vent<group.instance_count and z<=_vent_z(_next_vent,group.instance_count):
		if thrust>.16 or z<SLOT_START-8.:
			var noise := fposmod(float(_next_vent)*.61803399,1.)
			group.set_instance_custom_data(_next_vent,Color(_clock,noise,0.,0.))
			_last_vent = _clock
		_next_vent += 1


func _launch(dt: float, jet: Vector3, speed: float, thrust: float, wind: Vector3) -> void:
	var at_rest := absf(jet.z-START)<.34 and absf(jet.x)<.23 and absf(jet.y-_frame_y)<.206
	# A fast start or a route reset can replace the aircraft pose in one tick.
	# A jump across the rail must never activate every steam jet at once.
	if not _first and absf(jet.z-_last_z)>86.:
		_latched = false
		_detached = -100.
		_last_vent = -100.
		_inbound = false
		_caught = -1
		_recover = false
		_wire_level = 0.
		_raised = 0.
		_update_deflector()
		_draw_cables()
	if not _latched and at_rest and (_first or absf(speed)<1.):
		_latched = true
		_next_vent = 0
		_inbound = false
		_caught = -1
		_recover = false
	if _latched:
		_shuttle.position = Vector3(0.,0.,maxf(jet.z,RELEASE)+_front_wheel-.28)
		_bridle.rotation.x = 0.
		_bleed(_shuttle.position.z,thrust)
		if jet.z<=RELEASE or jet.y>_frame_y+.22 or absf(jet.x)>.43 or jet.z>START+.7:
			_latched = false
			_detached = _clock
	if not _latched:
		# Collapse into the slot before the empty piston travels aft. Neither
		# the approach nor the rollout can reacquire a moving nose gear.
		var elapsed := _clock-_detached
		_bridle.rotation.x = 1.21*smoothstep(.0,.21,elapsed)
		_shuttle.position.y = -.126*smoothstep(.082,.36,elapsed)
		if elapsed>.83:
			_shuttle.position.z = move_toward(_shuttle.position.z,116.25,12.7*dt)
	var target := 1. if _latched and jet.z>76. and thrust>.19 else 0.
	var prev := _raised
	_raised = move_toward(_raised,target,dt*(.83 if target>.5 else .51))
	if _raised!=prev:_update_deflector()
	# Untouched slots carry time -100 and collapse to a point. Submit the
	# empty manifold during setup so it is ready for the first catapult stroke.
	_vents.visible = _first or _clock-_last_vent < 2.4
	if _vents.visible:
		_mist.set_shader_parameter("clock",_clock)
		_mist.set_shader_parameter("wind",Vector2(wind.x,wind.z))

func _draw_cables() -> void:
	var y := lerpf(-.022,.142,_wire_level)
	for i in WIRES.size():
		var z: float = WIRES[i]
		var center := _tip if _caught==i else Vector3(0.,y,z)
		for j in 2:
			var side := -1. if j==0 else 1.
			var n := i*2+j
			_between(_cables[n],Vector3(16.04*side,y,z),center)
			_jacks[n].visible = _wire_level>.15 and i!=_caught
			if _jacks[n].visible:
				_between(_jacks[n],Vector3(11.64*side,-.047,z),Vector3(11.64*side,y,z))


func _recovery(dt: float, jet: Vector3, speed: float) -> void:
	var arriving := jet.z< -132. and jet.z> -1440. and absf(jet.x)<228. and jet.y<165.
	if not _latched and arriving and (speed>.11 or _first):
		_inbound = true
	if jet.z>121. or jet.y>175. or speed< -5. or jet.z< -1510.:
		_inbound = false
	_lamps.set_shader_parameter("inbound",1. if _inbound else 0.)
	var old_level := _wire_level
	var moving := _caught>=0
	_wire_level = move_toward(_wire_level,1. if _inbound else 0.,dt*1.38)
	if _inbound:
		# Match approach.gd's _glide, including the extended oleo allowance,
		# for both manual and computer-assisted approaches to station -102.
		var d := -102.-jet.z
		var slope := lerpf(.024,.06116,smoothstep(0.,118.,d))
		var expected := _frame_y+.17+maxf(-1.,d*slope)
		var offset := (jet.y-expected)/maxf(.45,d*.00575)
		_lens.set_shader_parameter("ball",clampf(3.+offset,0.,6.))
		_lens.set_shader_parameter("wave_off",d>9. and (offset< -2.4 or absf(jet.x)>12.+d*.061))
		if _caught<0 and speed>.1 and absf(jet.x)<14. and absf(jet.y-_frame_y)<.356:
			for i in WIRES.size():
				var threshold: float = WIRES[i]+HOOK
				if _last_z<=threshold and jet.z>=threshold:
					_caught = i
					_hold = 0.
					_recover = false
					break
		if _caught<0 and jet.z> -37.:
			_inbound = false
	else:
		_lens.set_shader_parameter("ball",3.)
		_lens.set_shader_parameter("wave_off",false)
	if _caught>=0:
		if not _recover:
			_tip = Vector3(clampf(jet.x,-14.,14.),clampf(jet.y-_frame_y+.04,.045,.26),jet.z-HOOK)
			_hold = _hold+dt if absf(speed)<1.4 else 0.
			if _hold>.92 or absf(jet.y-_frame_y)>.47 or not _inbound or jet.z>110.:
				_recover = true
				_inbound = false
		else:
			var rest := Vector3(0.,-.022,WIRES[_caught])
			_tip = _tip.move_toward(rest,23.*dt)
			if _tip.distance_squared_to(rest)<.001:
				_caught = -1
				_recover = false
	if old_level!=_wire_level or moving or _caught>=0:_draw_cables()


func advance(dt: float, wind: Vector3, thrust: float, jet: Vector3) -> void:
	_clock += dt
	_radar.rotation.y = fposmod(_clock*.86,TAU)
	_lift_motion()
	_patrol()
	var crosswind := Vector2(wind.x,wind.z)
	var strength := clampf(crosswind.length()/11.,0.,1.)
	var heading := atan2(crosswind.x,crosswind.y) if strength>.015 else .71
	var flutter := sin(_clock*3.3)*.059 + sin(_clock*5.9)*.031
	var yaw := lerp_angle(_sock.rotation.y,heading+flutter,1.-exp(-dt*2.8))
	_sock.rotation = Vector3(lerpf(1.14,.091,strength)+flutter*.81,yaw,0.)
	var speed := (jet.z-_last_z)/maxf(dt,.0001) if not _first else 0.
	_launch(dt,jet,speed,thrust,wind)
	_recovery(dt,jet,speed)
	_last_z = jet.z
	_first = false
