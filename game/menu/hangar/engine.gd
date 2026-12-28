extends Node3D
const Assembly=preload("res://menu/hangar/assembly.gd")
## Hangar-only twin engine rig. The flight engine and save schema are untouched.
## No animation belongs to the imported GLB: its shared resources stay immutable.
const Fab = preload("res://menu/hangar/fabrication.gd")
const Pattern = preload("res://menu/hangar/engine_pattern.gd")
const Tool = preload("res://menu/hangar/engine_turning.gd")
const ALLOY = preload("res://menu/hangar/engine_alloy.gdshader")
const HEAT = preload("res://menu/hangar/engine_refraction.gdshader")
const JET = preload("res://menu/hangar/engine_jet.gdshader")
const FIELD = preload("res://impact/turbulence.tres")
const HANGAR = preload("res://menu/hangar.png")
const Design = preload("res://fleet/design.gd")
class Unit:
	var side:float
	var front:Node3D
	var rotor:Node3D
	var housing:Node3D
	var cartridge:Node3D
	var guide:Node3D
	var ring:Node3D
	var primary:MultiMesh
	var seals:MultiMesh
	var pistons:MultiMesh
	var rods:MultiMesh
	var torch:OmniLight3D
	var reflected:OmniLight3D
	var plume:MeshInstance3D
	var haze:MeshInstance3D
	var jet:ShaderMaterial
	var heat:ShaderMaterial
	var clock:float

var _tool:Pattern
var _instances:Array[Unit] = []
var _alloy:ShaderMaterial
var _axes:Array[Basis] = []
var _angles := PackedFloat32Array()
var _pitch:Basis
var _link:Vector3
var _response:float
var _rated:float
var _economy:bool
var _plume_color := Color(1.,1.,1.,0.)
var _thermal := 0.
var _shaft := 0.
var _fuel := 0.
var _wet := 0.
var _load := 0.
var _clock := 0.
var _angle := 0.
var _aft_angle := 0.
var _ignition := 0.
var _last_fit := -1.

func setup(ship:Node3D, frame:int, _slot:int, level:int, palette:Array, jobs:=Assembly.new()) -> void:
	_tool = Pattern.new(frame,level,jobs)
	var stats:Array = Design.catalog[frame].parts[0].levels[level-1].stats
	_rated = float(stats[0].current)/240.
	_response = float(stats[1].current)/74.
	var profile := get_node_or_null("/root/Profile") if is_inside_tree() else null
	_economy = profile!=null and profile.low_fx()
	_alloy = ShaderMaterial.new()
	_alloy.shader = ALLOY
	_alloy.set_shader_parameter("field",FIELD)
	repaint(palette)
	_alloy.set_shader_parameter("insulation",.71*Design.trim(level)+.19*float(frame==2))
	_pitch = Basis(Vector3.BACK,PI/_tool.count)
	_angles.resize(_tool.count)
	_link = _tool.anchor()
	for j in _tool.count:
		_axes.append(Basis(Vector3.BACK,TAU*j/_tool.count))
	for sign_x in [-1.,1.]:
		var side := "L" if sign_x<0. else "R"
		for tag in ["Fan","Nozzle","Turbine","Intake"]:
			var original := ship.find_child("SM_"+tag+side,true,false) as MeshInstance3D
			if original==null: continue
			original.visible = false
		jobs.add(_assemble.bind(sign_x))
	jobs.add(set_plume.bind(-1))
	jobs.add(drive.bind(0.,0.,0.,0.,-1.))

func _assemble(side:float) -> void:
	_instances.append(_build(side))

func surface_finish() -> ShaderMaterial:
	return _alloy

func repaint(palette:Array) -> void:
	_alloy.set_shader_parameter("cured",Color(palette[4]) if palette.size()>4 else Color(palette[1]))
	_alloy.set_shader_parameter("casing",Color(palette[0]).lerp(Color(palette[1]),.41))

# Preview only. A negative index restores the saved finish for this airframe.
# Unlocking and purchasing remain the responsibility of Profile.
func set_plume(index:int=-1) -> void:
	if not is_inside_tree() or _instances.is_empty(): return
	var profile := get_node_or_null("/root/Profile")
	if not profile: return
	var book = profile.logbook
	if index<0 or index>=book.COLORS.size(): index = -1
	for u in _instances:
		book.apply_plume(u.jet,_tool.frame,index)
	_plume_color = _instances[0].jet.get_shader_parameter("plume_color")

func _repeat(parent:Node3D, label:String, n:int) -> MultiMesh:
	var poses := []
	for i in n:
		var basis := Basis(Vector3.BACK,TAU*i/n)
		var radial := .772 if label=="rack" else (_tool.hinge_r+.082 if label=="trunnion" else 0.)
		var offset := basis.x*radial*(_profile()-Vector3.ONE)
		poses.append(Transform3D(basis,offset))
	var group := Fab.batch(parent,_tool.machines[label],_alloy,poses)
	group.name = label
	return group.multimesh

func _profile() -> Vector3:
	return Vector3(_tool.aspect.x,_tool.aspect.y,1.)

func _build(side:float) -> Unit:
	var u := Unit.new()
	u.side = side
	u.clock = 1.3 if side>0. else 3.9
	var root := Fab.hinge(self,Vector3(Pattern.AXIS*side,0.,0.))
	root.name = "Starboard" if side>0. else "Port"
	var throat := Fab.hinge(root,Vector3.ZERO)
	throat.scale.x = side
	Fab.mesh_node(throat,_tool.machines.eyebrow,_alloy)
	Fab.mesh_node(throat,_tool.machines.shroud,_alloy)
	Fab.mesh_node(throat,_tool.machines.heat_sink,_alloy)
	var guide := Fab.hinge(throat,Pattern.FRONT_HUB)
	guide.basis = Basis(Quaternion(Vector3.BACK,Pattern.FRONT_TILT.normalized()))
	Fab.mesh_node(guide,_tool.machines.bell,_alloy)
	u.front = Fab.hinge(guide,Vector3.ZERO)
	Fab.mesh_node(u.front,_tool.machines.intake,_alloy)
	_repeat(u.front,"fan",_tool.front_count)
	Fab.mesh_node(root,_tool.machines.mount,_alloy)
	var duct := Fab.hinge(root,Vector3.ZERO)
	Fab.mesh_node(duct,_tool.machines.inner,_alloy)
	_repeat(duct,"rack",_tool.count)
	# Rotor is circular even on the low-signature AX-80S. The shroud alone
	# transitions from a circular shaft to its mildly oval exhaust profile.
	u.rotor = Fab.hinge(root,Vector3.ZERO)
	_repeat(u.rotor,"impeller",_tool.rear_count)
	Fab.mesh_node(u.rotor,_tool.machines.stem,_alloy)
	u.guide = Fab.hinge(duct,Vector3.ZERO)
	_repeat(u.guide,"stator",8+2*_tool.level)
	u.housing = Fab.hinge(duct,Vector3.ZERO)
	u.cartridge = Fab.hinge(u.housing,Vector3.ZERO)
	Fab.mesh_node(u.cartridge,_tool.machines.flange,_alloy)
	u.ring = Fab.mesh_node(u.cartridge,_tool.machines.slide,_alloy)
	_repeat(u.ring,"trunnion",_tool.count)
	var clevis := Fab.hinge(u.cartridge,Vector3.ZERO)
	var bases := _repeat(clevis,"root",_tool.count)
	for j in _tool.count:
		bases.set_instance_transform(j,Transform3D(_axes[j],(_axes[j]*Vector3(_tool.hinge_r,0.,_tool.hinge_z))*_profile()))
	u.primary = _repeat(u.cartridge,"shingle",_tool.count)
	u.seals = _repeat(u.cartridge,"seal",_tool.count)
	u.pistons = _repeat(u.cartridge,"jack",_tool.count)
	u.rods = _repeat(u.cartridge,"rod",_tool.count)
	u.torch = _bounce(root,Vector3(0.,0.,5.41),1.96,.36,Color("ff9a57"))
	u.reflected = _bounce(root,Vector3(0.,-.26,6.81),4.26,.62,Color("8cafff"))
	if _tool.frame==2:
		var jet=preload("res://propulsion/flight_jet_lite.gdshader") if _economy else preload("res://propulsion/flight_jet.gdshader")
		u.jet=_plasma(jet,side,2)
		u.jet.set_shader_parameter("design",2)
		u.jet.set_shader_parameter("pitch_m",preload("res://propulsion/flight_burn.gd").PITCH_M[2][_tool.level-1])
		u.jet.set_shader_parameter("pixel_m",54.)
	else:
		u.jet = _plasma(JET,side,2)
		u.jet.set_shader_parameter("pitch_m",[1.10,1.21][_tool.frame]+.036*(_tool.level-1))
		u.jet.set_shader_parameter("economy",_economy)
	u.jet.set_shader_parameter("stability",minf(.99,.92*Design.trim(_tool.level)))
	u.plume = _bounds(root,u.jet)
	u.heat = _plasma(HEAT,side,1)
	u.heat.set_shader_parameter("backdrop",HANGAR)
	u.heat.set_shader_parameter("bound",1.82)
	u.haze = _bounds(root,u.heat)
	return u

func _bounce(parent:Node3D, at:Vector3, radius:float, size_m:float, tint:Color) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = tint
	light.light_energy = 0.
	light.light_size = size_m
	light.omni_range = radius
	light.omni_attenuation = 1.76
	light.light_cull_mask = 1
	light.shadow_enabled = false
	parent.add_child(light)
	return light

func _plasma(shader:Shader, side:float, priority:int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.render_priority = priority
	mat.set_shader_parameter("shape",_tool.aspect)
	mat.set_shader_parameter("field",FIELD)
	mat.set_shader_parameter("noise_seed",1.43*side+_tool.frame*.24)
	return mat

func _bounds(parent:Node3D, mat:ShaderMaterial) -> MeshInstance3D:
	var volume := Fab.mesh_node(parent,BoxMesh.new(),mat)
	volume.set_meta("no_scan",true)
	volume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var limit := 1.95 if mat.shader==HEAT or _tool.frame==2 else 1.25
	volume.custom_aabb = AABB(Vector3(-limit,-limit,0.),Vector3(2.*limit,2.*limit,10.0))
	volume.visible = false
	return volume

# The tooling references the actual translating cartridge, including the
# elliptical contour of the VX flange, independently of nozzle vectoring.
func coupling(side:int) -> Transform3D:
	return _instances[side].housing.global_transform.translated_local(Vector3(0.,-.901,4.982))

func heat() -> float:
	return _thermal

func readout() -> String:
	return "双发推力 %d kN    /    转子 %d%%"%[roundi(_rated*240.*_fuel),roundi(100.*_shaft)]

# Sub-millimetre idle oscillation grows only at the top of the run.
# Opposed rotors produce a slow beat beneath the high-frequency ripple.
func rumble() -> float:
	var force:=.00041*_shaft+_load*(.0081-.00052*_tool.level)
	return force*(.47*sin(_clock*51.5+_angle)+.41*sin(_clock*63.1+_aft_angle)+.12*sin(_clock*16.7))

func thrust() -> float:
	return _fuel

func drive(dt:float, activity:float, power:float, _cycle:float, fitting:float) -> void:
	var rise := smoothstep(.773,.85,fitting)*(1.-smoothstep(.886,.99,fitting))
	var target := clampf(maxf(power,rise*.635),0.,1.)
	var running := target>.018
	var rate := (5.53*_response if running else 2.25)+.16*(_tool.level-1)
	# Fuel, shaft, variable area actuator and metal soak have independent lag.
	# Ignition is inhibited until the rotor is turning; it is cut before coast.
	_clock = fposmod(_clock+dt,600.)
	_shaft = lerpf(_shaft,sqrt(target),1.-exp(-dt*rate))
	_ignition = smoothstep(.131,.346,_shaft)
	_fuel = lerpf(_fuel,target*_ignition,1.-exp(-dt*(13.4 if running else 12.2)))
	_wet = lerpf(_wet,smoothstep(.566,.771,_fuel),1.-exp(-dt*14.6))
	_load = smoothstep(.839,.966,_fuel)
	var temperature := minf(1.,_fuel*.72+_wet*.16+_load*.19)
	var cool := 1.02+.124*_tool.level+(.20 if _tool.frame==2 else 0.)
	_thermal = lerpf(_thermal,temperature,1.-exp(-dt*(3.31 if temperature>_thermal else cool)))
	# The page snaps mechanical poses back to rest when the work order ends.
	# Do not also quench the short acceptance burn on its last video frame.
	if dt==0. and fitting<0. and activity==0. and _last_fit<.77:
		_shaft = 0.
		_thermal = 0.
		_fuel = 0.
		_wet = 0.
		_load = 0.
	_last_fit = fitting
	# Optically slow the blades for 30 Hz cameras instead of producing
	# an aliasing reversal. Opposed shafts retain inertia during shutdown.
	var delta := dt*(.265+2.72*_shaft)*24.
	_angle = fposmod(_angle+delta/_tool.front_count,TAU)
	_aft_angle = fposmod(_aft_angle+delta*1.177/_tool.rear_count,TAU)
	_alloy.set_shader_parameter("soak",_thermal)
	_alloy.set_shader_parameter("flame",_fuel)
	_alloy.set_shader_parameter("clock_s",_clock)
	var extract := smoothstep(.155,.404,fitting)*(1.-smoothstep(.425,.711,fitting))
	var unlock := smoothstep(.028,.196,fitting)*(1.-smoothstep(.679,.805,fitting))
	var knock := smoothstep(.716,.778,fitting)*(1.-smoothstep(.778,.842,fitting))
	for u in _instances:
		u.front.rotation.z = _angle+u.side*.037
		u.rotor.rotation.z = -_aft_angle+u.side*.11
		u.rotor.position.z = extract*.117
		u.guide.position.z = extract*.16
		u.housing.position.z = extract*.328-.006*knock
		u.cartridge.rotation.z = u.side*unlock*PI/_tool.count*.42
		var flow := .148*_wet-.052*smoothstep(.1,.482,_fuel)+.019*_load
		var tremor := sin(_clock*60.+u.clock)*(.00032*_shaft+.00214*_load)
		var ring_shift := -.52*flow-.103*unlock
		u.ring.position.z = ring_shift
		# Two side-specific clocking offsets prevent a visibly mirrored cycle.
		if fitting>=0. or activity>0. or _fuel>.0004 or _thermal>.002 or dt==0.:
			_iris(u,flow+tremor,ring_shift,fitting)
		_plume(u,flow)

func _iris(u:Unit, flow:float, shift:float, fitting:float) -> void:
	var heel := Vector3(_tool.hinge_r+.082,0.,_tool.hinge_z-.198+shift)
	for j in _tool.count:
		var angle := TAU*j/_tool.count
		var timing := .5+.5*sin(angle*2.+u.side)
		var order := .5+.5*cos(angle-u.side*.63) if _tool.frame==0 else timing
		if _tool.frame==2: order = absf(cos(angle))
		var unlock := smoothstep(.026+.12*order,.228+.09*order,fitting)
		var closure := smoothstep(.535+.084*order,.723+.061*order,fitting)
		var stroke := (unlock-closure)*(.255 if _tool.frame!=2 else .212)
		# Sector trim is active on the cooled high-grade cartridges. The VX's
		# upper and lower lips open more slowly than its side petals.
		var limit := 1.-Pattern.VX_LAG*absf(sin(angle)) if _tool.frame==2 else 1.
		var trim := sin(2.*angle+_clock*2.61+u.side)*.012*_wet if _tool.level>=5 else 0.
		_angles[j] = stroke+flow*limit+trim
	for j in _tool.count:
		var leaf := _leaf(_axes[j],_angles[j])
		u.primary.set_instance_transform(j,leaf)
		# A floating interleaf seal follows the less-open of its two neighbours.
		# It remains under both as the unlocking wave goes around the ring.
		var follow := minf(_angles[j],_angles[(j+1)%_tool.count])
		u.seals.set_instance_transform(j,_leaf(_pitch*_axes[j],follow))
		# Both ends of each jack stay pinned as the synchronous sleeve slides.
		var a := (_axes[j]*heel)*_profile()
		var b := leaf*_link
		var axis := (b-a).normalized()
		var tangent := _axes[j].y
		var x := tangent.cross(axis).normalized()
		tangent = axis.cross(x)
		u.pistons.set_instance_transform(j,Transform3D(Basis(x,tangent,axis*.283),a))
		u.rods.set_instance_transform(j,Transform3D(Basis(x,tangent,b-a),a))

func _leaf(axial:Basis, rotation_y:float) -> Transform3D:
	var socket := Vector3(_tool.hinge_r+.045,0.,_tool.hinge_z)
	var basis := axial*Basis(Vector3.UP,rotation_y)
	return Transform3D(basis,axial*socket-basis*Vector3(.045,0.,0.)).scaled(_profile())

func _plume(u:Unit, flow:float) -> void:
	var suppression:float = [.99,1.10,.865][_tool.frame]
	var flicker := 1.+sin(_clock*27.02+u.clock)*(.012+.044*_load)*(1.08-.067*_tool.level)
	var wet_length := 2.36+_wet*2.025+_load*.92
	var distance_m := (.415+wet_length*smoothstep(.02,.746,_fuel))*_rated*suppression*flicker
	var radius := _tool.lip+.009*_tool.level+sin(flow)*_tool.reach-.071
	var at := _tool.hinge_z+_tool.reach*cos(flow)-.315-.218*_wet
	if _tool.frame==2:
		var mouth := _tool.discharge(flow)
		radius = mouth.x
		at = mouth.z-.315-.218*_wet
		var shape := Vector2(1.,mouth.y/mouth.x)
		u.jet.set_shader_parameter("shape",shape)
		u.heat.set_shader_parameter("shape",shape)
	var warmth := maxf(_fuel,.782*_thermal)
	u.torch.visible = warmth>.006
	u.torch.light_energy = (.092*warmth+.116*_fuel)*flicker
	u.reflected.visible = _fuel>.018
	u.reflected.light_energy = _fuel*(.16+.245*_wet+.116*_load)*flicker*suppression
	u.reflected.position.z = at+minf(1.14,distance_m*.36)
	var reflected := Color("ff9658").lerp(Color("8fbaff"),smoothstep(.18,.71,_fuel))
	u.reflected.light_color = reflected.lerp(_plume_color,.65*_plume_color.a)
	u.plume.visible = _fuel>.022
	u.haze.visible = warmth>.026 and not _economy
	if u.plume.visible:
		u.plume.position.z = at
		if _tool.frame==2:
			u.jet.set_shader_parameter("lip_depth",.315+.218*_wet)
			u.jet.set_shader_parameter("power",_fuel)
			u.jet.set_shader_parameter("bound",radius*1.65)
		u.jet.set_shader_parameter("aperture",radius)
		u.jet.set_shader_parameter("span_z",distance_m)
		u.jet.set_shader_parameter("run",_fuel)
		u.jet.set_shader_parameter("phase",_clock)
		u.jet.set_shader_parameter("wet",_wet)
		u.jet.set_shader_parameter("overload",_load)
	if u.haze.visible:
		u.haze.position.z = at-.09
		u.heat.set_shader_parameter("aperture",radius)
		u.heat.set_shader_parameter("span_z",distance_m+.68+1.36*warmth)
		u.heat.set_shader_parameter("run",warmth)
		u.heat.set_shader_parameter("phase",_clock)
		u.heat.set_shader_parameter("turbulence",(.93+.57*_load)*suppression)
