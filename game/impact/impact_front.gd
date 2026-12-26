extends Node3D
# The thin low-flight wake remains independent. These heavier sheets, the
# ground scar and debris strikes exist only for a confirmed surface contact.
const PRINT = preload("res://impact/impact_print.gdshader")
const EJECTA = preload("res://impact/impact_front.gdshader")
const NOISE = preload("res://impact/turbulence.tres")
enum Terrain { SEA, GRAVEL, ICE }
var region := Terrain.GRAVEL
var forward := Vector3.FORWARD
var right := Vector3.RIGHT
var travel := 0.
var power := 1.
var impulse := 1.
var water := false
var _valley
var _point:Vector3
var _economy:bool
var _rng := RandomNumberGenerator.new()
var _materials:Array[ShaderMaterial] = []
var _jets := MultiMesh.new()
var _shadow_hold:Array[MeshInstance3D] = []
var _limit := 0
var _next := 0.
var _last := 0.
var _root:MeshInstance3D
var _burst:MultiMeshInstance3D

static func eligible(flight, hit) -> bool:
	if flight.classic or not hit.ground_hit or hit.gate >= 0: return false
	return absf(hit.point.y - flight.valley.ground_y(hit.point)) < 2.2

func setup(flight, hit):
	_valley = flight.valley
	_point = hit.point
	_point.y = _valley.ground_y(_point)
	region = flight.stage.region
	# A coastline can have exposed rock shelves above sea level.
	if region == Terrain.SEA and absf(_point.y) > .04: region = Terrain.GRAVEL
	water = region == Terrain.SEA
	_economy = get_node("/root/Profile").low_fx()
	_rng.seed = int(flight.stage.seed) + roundi(absf(_point.z) * 11.)
	var p = flight.pilot
	forward = Vector3(p.heading.x, 0., p.heading.z).normalized()
	if forward.length_squared() < .5: forward = Vector3.FORWARD
	right = forward.cross(Vector3.UP)
	power = clampf(p.heading.slide(hit.normal).length() * p.speed / 170., .50, 1.42)
	impulse = clampf(sqrt(maxf(0., -p.heading.dot(hit.normal) * p.speed / 23.)), .34, 1.55)
	travel = [6.3, 3.1, 5.2][region] * power / (.83 + .17 * impulse)
	_surface()
	_sheets(hit.side)
	advance(0., 0.)

func displacement(sim_time:float) -> Vector3:
	var offset := forward * travel * (1. - exp(-sim_time * 26.))
	offset.y = _valley.ground_y(_point + offset) - _point.y
	# Keep the rigid hull out of the collision mesh until the fracture takes over.
	return offset

func _shader(shader:Shader, order:int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.render_priority = order
	mat.set_shader_parameter("region", region)
	mat.set_shader_parameter("field", NOISE)
	mat.set_shader_parameter("economy", _economy)
	mat.set_shader_parameter("impulse", impulse)
	mat.set_shader_parameter("power", power)
	_materials.append(mat)
	return mat

func _surface():
	# Sample the same surveyed heights as the aircraft. UVs are metres along
	# the track, so the disturbance does not slide when the camera swings.
	var across := 2 if water else (13 if _economy else 21)
	var rows := 2 if water else (17 if _economy else 27)
	var points := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for j in rows:
		for i in across:
			var local := Vector2(56. * i / (across - 1) - 28., 68. * j / (rows - 1) - 29.)
			var point := _point + right * local.x + forward * local.y
			point.y = .055 if water else _valley.ground_y(point) + .076
			points.append(point)
			uv.append(local)
			if not i or not j: continue
			var n := j * across + i
			idx.append_array(PackedInt32Array([n, n - 1, n - across, n - 1, n - 1 - across, n - across]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_root = MeshInstance3D.new()
	_root.name = "PressureFootprint"
	_root.mesh = mesh
	_root.material_override = _shader(PRINT, -3)
	_root.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_root)

func _sheets(side:float):
	var count := 60 if _economy else 122
	_limit = 3 if _economy else 6
	var mesh := QuadMesh.new()
	mesh.subdivide_depth = 2 if _economy else 4
	_jets.transform_format = MultiMesh.TRANSFORM_3D
	_jets.use_custom_data = true
	_jets.mesh = mesh
	_jets.instance_count = count + _limit * 12
	_jets.visible_instance_count = 0
	_burst = MultiMeshInstance3D.new()
	_burst.name = "Ejecta"
	_burst.multimesh = _jets
	_burst.extra_cull_margin = 49.
	_burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := _shader(EJECTA, 1)
	mat.set_shader_parameter("inbound", forward)
	_burst.material_override = mat
	add_child(_burst)
	for i in count:
		# Two opposing sheets peel off the airframe. A second lower fan
		# sweeps back over its underside when the tanks let go.
		var second := i % 5 < 2
		var outward := 1. if i % 2 else -1.
		var longitudinal := _rng.randf_range(-.76, .85) if not second else _rng.randf_range(-1.6, .37)
		var dir := (outward * right + forward * longitudinal).normalized()
		var at := _point + forward * _rng.randf_range(-1.3, travel)
		if second: at -= forward * 4.5
		at += right * _rng.randf_range(-1.6, 1.6)
		at.y = _valley.ground_y(at)
		var kind := 0 if i % 7 == 0 else (1 if i % 7 == 1 else 2)
		var strength := _rng.randf_range(.67, 1.19) * (1. + .12 * side * outward)
		_emit(at, dir, kind + (3 if second else 0), strength, 0.)

func _emit(at:Vector3, dir:Vector3, kind:int, strength:float, born:float):
	var index := _jets.visible_instance_count
	var basis := Basis(dir, Vector3.UP, dir.cross(Vector3.UP))
	_jets.set_instance_transform(index, Transform3D(basis, at))
	_jets.set_instance_custom_data(index, Color(_rng.randf(), strength, kind, born))
	_jets.visible_instance_count = index + 1

func strike(body, now:float, speed:float):
	if _limit <= 0 or now < _next or speed < 13.: return
	var at:Vector3 = body.global_position
	var ground:float = _valley.ground_y(at)
	if absf(at.y - ground) > 2.4 or (water and ground > .04): return
	at.y = ground
	_limit -= 1
	_next = now + .095
	_last = now
	var velocity:Vector3 = body.linear_velocity
	velocity.y = 0.
	for i in 12:
		var a := _rng.randf_range(0., TAU)
		var dir := (Vector3(cos(a), 0., sin(a)) + velocity.normalized() * .71).normalized()
		_emit(at, dir, 6 if i < 3 else 8, clampf(speed / 60., .35, 1.), now)

func fragment_shadow(mesh:MeshInstance3D):
	if water:
		# All newly split pieces still share the original silhouette at the
		# moment of detonation. Let the surface foam interrupt that shadow.
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_shadow_hold.append(mesh)

func advance(sim_time:float, after:float):
	if after > .28 and not _shadow_hold.is_empty():
		for mesh in _shadow_hold:
			if is_instance_valid(mesh): mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_shadow_hold.clear()
	_root.visible = sim_time < (3.1 if water else 5.2)
	_burst.visible = after < 2.34 or after - _last < .92
	if not _root.visible and not _burst.visible: return
	for mat in _materials:
		mat.set_shader_parameter("sim_time", sim_time)
		mat.set_shader_parameter("after", after)
