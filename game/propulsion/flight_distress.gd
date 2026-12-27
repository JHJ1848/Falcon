extends Node3D
## Left hot-section failure. World-space emissions age only on the flight clock.
## A bounded pair of instanced draws survives orbit/slow motion without inheriting
## the aircraft's next roll. Healthy engines do not update any GPU buffers.
const SOOT = preload("res://propulsion/flight_distress_soot.gdshader")
const METAL = preload("res://propulsion/flight_distress_sparks.gdshader")
const FLOW = preload("res://impact/fuel.tres")
const STOP := .965
const GAP := .245
const EXPIRED := -1e10

class Parcel:
	var birth:float = EXPIRED
	var origin:Vector3
	var velocity:Vector3
	var wind:Vector3
	var slip:Vector3
	var axis:Vector3
	var tau:float
	var lifetime:float
	var width:float
	var heat:float
	var density:float
	var seed:float

var _clouds:Array[Parcel] = []
var _cinders:Array[Parcel] = []
var _smoke:MultiMeshInstance3D
var _sparks:MultiMeshInstance3D
var _ash:ShaderMaterial
var _economy := false
var _cadence := .026
var _hot_bias := 1.0
var _plume_width := .42
var _seed := 0.0
var _cloud_index := 0
var _spark_index := 0
var _batch := 0
var _last := EXPIRED
var _nozzle := Vector3.ZERO
var _axis := Vector3.BACK
var _damage := 0.0
var _next := 0.0
var _started := EXPIRED
var _end := EXPIRED
var _last_pixels := 0.0
var _pending_velocity := false
var _nominal := 0.0
var _last_power := 0.0
var _last_miss := EXPIRED
var _last_spray := EXPIRED

func setup(frame:int, level:int, budget:bool) -> void:
	_economy = budget
	_cadence = .049 if budget else .026
	var model := clampi(frame,0,2)
	var refinement := clampf((level-1)*.25,0.0,1.0)
	_hot_bias = [1.0,1.11,.88][model]*(1.0-.116*refinement)
	_plume_width = [.40,.365,.439][model]+.031*refinement
	_seed = 73.0*model+11.0*level+.372
	if not _smoke:
		_smoke = _pool("PortSoot",SOOT,BoxMesh.new())
		_sparks = _pool("HotFragments",METAL,QuadMesh.new())
		_ash = _smoke.material_override as ShaderMaterial
		_ash.set_shader_parameter("flow",FLOW)
	_ash.set_shader_parameter("economy",budget)
	_clouds.clear()
	_cinders.clear()
	_smoke.multimesh.instance_count = 24 if budget else 46
	_sparks.multimesh.instance_count = 8 if budget else 18
	for i in _smoke.multimesh.instance_count:
		_clouds.append(Parcel.new())
	for i in _sparks.multimesh.instance_count:
		_cinders.append(Parcel.new())
	reset()

func _pool(label:String, shader:Shader, mesh:Mesh) -> MultiMeshInstance3D:
	if mesh is BoxMesh:
		mesh.size = Vector3(2.0,2.0,2.0)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = mesh
	var group := MultiMeshInstance3D.new()
	group.name = label
	group.multimesh = batch
	group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var material := ShaderMaterial.new()
	material.shader = shader
	material.render_priority = 4 if shader==METAL else 0
	group.material_override = material
	add_child(group)
	return group

func reset() -> void:
	_last = EXPIRED
	_end = EXPIRED
	_started = EXPIRED
	_last_miss = EXPIRED
	_last_spray = EXPIRED
	_last_power = 0.0
	_nominal = 0.0
	_pending_velocity = false
	_damage = 0.0
	_next = 0.0
	_cloud_index = 0
	_spark_index = 0
	_batch = 0
	for parcel in _clouds:
		parcel.birth = EXPIRED
	for fleck in _cinders:
		fleck.birth = EXPIRED
	_hide()

func _hide() -> void:
	if _smoke:
		_smoke.multimesh.visible_instance_count = 0
		_sparks.multimesh.visible_instance_count = 0
		_smoke.visible = false
		_sparks.visible = false
	visible = false

func feed(stamp:float, port:Vector3, severity:float, power:float, speed:float, heat:float, pixels:float) -> void:
	if not _smoke:
		return
	if not is_finite(stamp) or not port.is_finite() or not is_finite(speed+severity+heat+power+pixels):
		reset()
		return
	speed = clampf(speed,0.0,550.0)
	severity = clampf(severity,0.0,1.0)
	power = clampf(power,0.0,1.0)
	heat = clampf(heat,0.0,1.0)
	var dt := stamp-_last
	# Rewinds, checkpoint teleports, hard cuts and restarts cannot connect
	# two unrelated flight paths. Preserve existing particles during a pause.
	if _last!=EXPIRED and (dt<0.0 or dt>GAP or port.distance_to(_nozzle)>7.0+dt*(speed*1.65+25.0)):
		reset()
	var initial := _last==EXPIRED
	if initial:
		dt = 0.0
	if severity<=.001 and stamp>_end:
		if visible:
			_hide()
		_last = stamp
		_nozzle = port
		_damage = 0.0
		_started = EXPIRED
		_last_power = power
		_nominal = power
		_pending_velocity = false
		return
	if not initial and dt==0.0 and _damage==severity and port.is_equal_approx(_nozzle) and _last_pixels==pixels:
		return
	var direction := global_basis.z.normalized()
	if direction.length_squared()<.9:
		direction = Vector3.BACK
	if initial or _damage<=.001:
		_axis = direction
	var velocity := (port-_nozzle)/dt if dt>.00001 else Vector3.ZERO
	velocity = velocity.limit_length(speed*1.26+28.0)
	if _pending_velocity and dt>.00001:
		# The first replay sample after a seek has no motion derivative.
		# Backfill its launch velocity on arrival of the next sensor sample.
		for p in _clouds:
			if p.birth!=EXPIRED:
				_set_inertia(p,velocity,speed)
		for p in _cinders:
			if p.birth!=EXPIRED:
				_set_inertia(p,velocity,speed)
		_pending_velocity = false
	if severity>.001:
		if _damage<=.001 or (severity>=STOP)!=(_damage>=STOP):
			# Seeking into an already failed engine should not replay the
			# impact burst. An observed transition always starts at full heat.
			_started = stamp-(3.1 if initial and severity>=STOP and stamp>.4 else 0.0)
			_next = stamp
			_batch = 0
			_last_miss = EXPIRED
			_last_spray = EXPIRED
			_pending_velocity = initial
		_nominal = maxf(power,_nominal*exp(-.75*dt))
		if severity<STOP and _nominal>.1 and power<_nominal*.77 and _last_power-power>.036 and stamp-_last_miss>.103:
			_last_miss = stamp
		while _next<=stamp+.000001:
			var f := clampf((_next-_last)/dt,0.0,1.0) if dt>.00001 else 1.0
			var axis := _axis.lerp(direction,f).normalized()
			if axis.length_squared()<.8:
				axis = direction
			_discharge(_next,_nozzle.lerp(port,f),axis,velocity,severity,lerpf(_last_power,power,f),speed,heat)
			_next += _cadence
			_batch += 1
	else:
		_started = EXPIRED
	_last = stamp
	_axis = direction
	_nozzle = port
	_damage = severity
	_last_power = power
	_last_pixels = pixels
	if pixels<.32:
		if visible:
			_hide()
		return
	# Translation stays close to the vehicle even on a large airfield. Instance
	# bases are inertial, cancelling subsequent banking of the parent aircraft.
	var world := Transform3D(Basis.IDENTITY,port)
	var emitter := global_transform.affine_inverse()*world
	_smoke.transform = emitter
	_sparks.transform = emitter
	_ash.set_shader_parameter("emitter",port)
	_present(_clouds,_smoke,stamp,port,pixels,false)
	_present(_cinders,_sparks,stamp,port,pixels,true)
	visible = _smoke.visible or _sparks.visible

func _rand(value:float) -> float:
	return fposmod(sin(value*41.1427+_seed)*43758.5453,1.0)

func _pulse(time:float, start:float, width:float) -> float:
	return 1.0-smoothstep(0.0,width,absf(time-start))

func _set_inertia(p:Parcel, velocity:Vector3, speed:float) -> void:
	p.velocity += velocity
	p.wind = p.axis*maxf(0.0,speed-velocity.length())
	p.slip = p.wind-velocity

func _discharge(t:float, pos:Vector3, axis:Vector3, velocity:Vector3, severity:float,
		power:float, speed:float, heat:float) -> void:
	var age := maxf(0.0,t-_started)
	var n := float(_batch)
	var rnd := _rand(n+79.3)
	var next_rnd := _rand(n+26.8)
	var failure := severity>=STOP
	var smoke:float
	var ignition:float
	var pulse:float
	if failure:
		# Unburned residue coughs briefly, then the engine only windmills.
		# Continued thrust or heat from the healthy side cannot relight it.
		pulse = _pulse(age,.027,.097)+.70*_pulse(age,.247,.067)+.45*_pulse(age,.652,.083)+.24*_pulse(age,1.24,.055)
		smoke = .142+.72*exp(-age*.66)+.11*pulse
		ignition = _hot_bias*(.64+.36*heat)*pulse*exp(-age*.58)
	else:
		# Follow real left-channel thrust gaps from the combustion model.
		# A secondary cough still reads on a steady, partially starved run.
		var beat := fposmod(age,.497)
		var cough := _pulse(beat,.14,.061)+.52*_pulse(beat,.328,.050)
		var dip := smoothstep(.16,.82,1.0-power/maxf(.10,_nominal)) if _nominal>.1 else 0.0
		var delayed := maxf(0.0,t-_last_miss)
		var flare := 1.0-smoothstep(.029,.116,delayed) if t>=_last_miss else 0.0
		pulse = minf(1.0,(.21 if delayed<.27 else .82)*cough + .31*dip + .82*flare)
		smoke = severity*(.24+.39*heat+.22*pulse)*(.69+.31*power)
		ignition = _hot_bias*smoothstep(.17,.90,severity)*(.46+.54*heat)*pulse
	if smoke<.012:
		return
	# A particle inherits airframe momentum at release, then drag transfers it
	# into the surrounding air. A little axis-aligned slip covers static tests.
	var ref := Vector3.UP if absf(axis.y)<.96 else Vector3.RIGHT
	var right := ref.cross(axis).normalized()
	var up := axis.cross(right)
	var spin := n*.552+next_rnd*1.52
	var radial := right*cos(spin)+up*sin(spin)
	var jet := 9.7+7.3*rnd+11.8*ignition+(0.0 if failure else 18.0*power)
	var p := _clouds[_cloud_index]
	_cloud_index = (_cloud_index+1)%_clouds.size()
	p.birth = t
	p.origin = pos+axis*.20+radial*(.055+.118*rnd)
	p.axis = axis
	p.tau = .171+.018*next_rnd-.035*smoothstep(90.0,310.0,speed)
	p.velocity = axis*jet+radial*(1.0+1.72*next_rnd)
	_set_inertia(p,velocity,speed)
	p.lifetime = minf(1.094, .227+82.0/maxf(35.0,speed))*(.93+.07*next_rnd)
	p.width = _plume_width*(.86+.22*rnd)
	p.heat = clampf(ignition,0.0,1.0)
	p.density = smoke*(.77+.23*next_rnd)
	p.seed = rnd
	_end = maxf(_end,t+p.lifetime)
	# Emit a short spray per combustion stumble, never a continuous fountain.
	var burst := false
	if failure:
		burst = age<_cadence*.75 or (age>=.21 and age<.21+_cadence) or (age>=.62 and age<.62+_cadence)
	else:
		var beat := fposmod(age,.497)
		burst = (t>=_last_miss and t-_last_miss<_cadence) or (beat>=.119 and beat<.119+_cadence)
	if not burst or ignition<.10 or t-_last_spray<.127:
		return
	_last_spray = t
	var number := clampi(ceili((6.0+3.0*rnd)*ignition),1,4 if _economy else 8)
	for i in number:
		var k := n*11.0+i
		var yaw := TAU*_rand(k+191.0)
		var r := right*cos(yaw)+up*sin(yaw)
		var q := _cinders[_spark_index]
		_spark_index = (_spark_index+1)%_cinders.size()
		q.birth = t
		q.seed = _rand(k+33.0)
		q.axis = axis
		q.origin = pos+axis*.22+r*(.18+.20*q.seed)
		q.tau = .054+.082*_rand(k+173.1)
		q.velocity = axis*(17.0+29.0*q.seed)+r*(2.0+7.8*_rand(k+31.6))
		_set_inertia(q,velocity,speed)
		q.lifetime = (.194+.142*_rand(k+56.7))*(1.0-.22*smoothstep(128.0,314.0,speed))
		q.width = .010+.009*q.seed
		q.heat = minf(1.0,ignition)
		q.density = .53+.41*q.seed

func _present(pool:Array[Parcel], group:MultiMeshInstance3D, stamp:float, port:Vector3,
		pixels:float, spark:bool) -> void:
	var mesh := group.multimesh
	var count := 0
	var bounds := AABB()
	var extent := 0.0
	var lod := smoothstep(.33,4.8,pixels)
	for p in pool:
		var age := stamp-p.birth
		if age<0.0 or age>=p.lifetime:
			continue
		var fraction := age/p.lifetime
		var damping := exp(-age/p.tau)
		var carried := p.tau*(1.0-damping)
		# Integrate drag in world space. Align streaks to velocity relative
		# to the emitting aircraft rather than the current camera heading.
		var drift := p.velocity-p.wind
		var center := p.origin-port+drift*carried+p.wind*age
		var tangent := drift*damping+p.slip
		var radius:float
		var half_length:float
		var alpha:float
		var temperature:float
		if spark:
			center.y -= 4.905*age*age
			tangent.y -= 9.81*age
			radius = clampf(maxf(p.width,1.79/maxf(pixels,1.0)),.014,.087)
			half_length = clampf(tangent.length()*.0027,.108,.57)
			alpha = p.density*(1.0-smoothstep(.17,1.0,fraction))*lod
			temperature = p.heat*(1.0-fraction)
		else:
			var curl := age*(1.8+2.7*p.seed)
			var phase := p.seed*TAU+age*4.13
			center += Vector3(sin(phase)*.29,.44+age*.61,cos(phase)*.23)*curl
			radius = p.width*1.22+age*(2.57+1.17*p.seed)
			var travel := tangent.length()*_cadence
			half_length = maxf(radius*1.12,.44*radius+travel*.795)
			var overlap := clampf((travel+.12)/radius,.24,1.52)
			var deposit := .72 if _economy else .65
			alpha = p.density*deposit*overlap*(1.0-smoothstep(.1,1.0,fraction))*lod
			temperature = p.heat*exp(-age*14.1)
		if alpha<.0015:
			continue
		var forward := tangent.normalized() if tangent.length_squared()>.01 else p.axis
		var ref := Vector3.UP if absf(forward.y)<.96 else Vector3.RIGHT
		var side := ref.cross(forward).normalized()
		var transform_basis := Basis(side*radius,forward.cross(side)*radius,forward*half_length)
		mesh.set_instance_transform(count,Transform3D(transform_basis,center))
		mesh.set_instance_custom_data(count,Color(fraction,alpha,temperature,p.seed))
		extent = maxf(extent,half_length+radius)
		bounds = bounds.expand(center)
		count += 1
	mesh.visible_instance_count = count
	if count>0:
		mesh.custom_aabb = bounds.grow(extent)
	group.visible = count>0
