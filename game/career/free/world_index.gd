extends RefCounted
# Static free-flight scenery, indexed only once. The renderer's raw transform
# lists also work on headless builds where MultiMesh readback is unavailable.
const CELL := 48.0
const MARGIN := 16.0

class Obstacle:
	var bounds: AABB
	var inv: Transform3D
	var surface: TriangleMesh
	var motion: Node3D
	var mount := Transform3D.IDENTITY
	var previous_inv: Transform3D
	var last_tick := -1
	var is_rock := false
	var rake: float
	var weathering: Color
	var rod := Vector3.ZERO

var cells := {}
var _surfaces := {}
var _tick := 0
var _box := BoxMesh.new()
var _patrols: Array[Obstacle] = []

func nearby(at: Vector3, out: Array[Obstacle]) -> void:
	out.clear()
	_tick += 1
	var key := Vector2i(floori(at.x / CELL), floori(at.z / CELL))
	# Patrol vehicles change cells during a flight. Refresh their narrow
	# phase only close to the aircraft; no grid rebuild is necessary.
	for item in _patrols:
		if item.motion.global_position.distance_squared_to(at) > 35. * 35.:continue
		var pose := item.motion.global_transform * item.mount
		item.bounds = (pose * _box.get_aabb()).grow(MARGIN)
		if item.bounds.has_point(at):
			_track(item, pose)
			out.append(item)
	if not cells.has(key):
		return
	for item: Obstacle in cells[key]:
		if item.bounds.has_point(at):
			if item.motion:_track(item, item.motion.global_transform)
			out.append(item)

func _track(item: Obstacle, pose: Transform3D) -> void:
	var live := pose.affine_inverse()
	item.previous_inv = item.inv if item.last_tick == _tick - 1 else live
	item.inv = live
	item.last_tick = _tick

# For approach planning only. A tall bridge, moving wind-turbine rotor
# sweep or the snow over an avalanche gallery is absent from the height map.
# Bounds already include 16 m of lateral margin for the widest aircraft.
func obstacle_top(at: Vector3) -> float:
	var key := Vector2i(floori(at.x / CELL), floori(at.z / CELL))
	var top := -INF
	if not cells.has(key):return top
	for item: Obstacle in cells[key]:
		var box := item.bounds
		if at.x >= box.position.x and at.x <= box.end.x and at.z >= box.position.z and at.z <= box.end.z:
			top = maxf(top, box.end.y - MARGIN)
	return top

func clear_motion() -> void:
	_tick += 1

func _index(item: Obstacle, world: AABB) -> void:
	item.bounds = world.grow(MARGIN)
	var lo := item.bounds.position / CELL
	var hi := item.bounds.end / CELL
	for x in range(floori(lo.x), floori(hi.x) + 1):
		for z in range(floori(lo.z), floori(hi.z) + 1):
			var key := Vector2i(x,z)
			if not cells.has(key):
				cells[key] = []
			cells[key].append(item)

func _triangles(mesh: Mesh) -> TriangleMesh:
	if not _surfaces.has(mesh):
		_surfaces[mesh] = mesh.generate_triangle_mesh()
	return _surfaces[mesh]

func _static(mesh: Mesh, pose: Transform3D, shape: TriangleMesh, bounds: AABB) -> void:
	var world := pose * bounds
	if world.size.length_squared() < 0.15:
		return
	var item := Obstacle.new()
	item.inv = pose.affine_inverse()
	item.surface = shape
	if mesh is BoxMesh or mesh is CylinderMesh:
		var long := (pose.basis.get_scale().abs() * bounds.size).max_axis_index()
		item.rod[long] = bounds.size[long] * 0.5
	_index(item, world)

func build(terrain) -> void:
	var rendered := {}
	for node in terrain.get_children():
		if not node is MultiMeshInstance3D or not node.has_meta(&"flight_instances"):
			continue
		var mesh: Mesh = node.multimesh.mesh
		var list: Array = node.get_meta(&"flight_instances")
		var bounds := mesh.get_aabb()
		if node.multimesh.use_custom_data:
			# The escarpment stores the same pair for each LOD, with metadata
			# only on the near batch. Its shader adjusts the top quarter.
			for pair in list:
				var tr: Transform3D = node.global_transform * pair[0]
				var rock := Obstacle.new()
				rock.inv = tr.affine_inverse()
				rock.is_rock = true
				rock.surface = _triangles(mesh)
				rock.weathering = pair[1]
				rock.rake = sin(rock.weathering.g * 1.71)
				_index(rock, tr * AABB(Vector3(-0.5,0,-0.5),Vector3(1,1.27,1)))
			continue
		var shape := _triangles(mesh)
		var primitive := mesh is BoxMesh or mesh is CylinderMesh or mesh is SphereMesh
		for local: Transform3D in list:
			var pose: Transform3D = node.global_transform * local
			_static(mesh, pose, shape, bounds)
			if primitive:
				rendered[pose.origin] = true
	# Prefer the rendered taper on a tower to the legacy rectangular proxy.
	for spec in terrain.structures:
		var basis: Transform3D = spec[0]
		if not rendered.has(basis.origin):
			_static(_box, basis.scaled_local(spec[1]), _triangles(_box), _box.get_aabb())
	if terrain.has_meta(&"apron_traffic"):
		for spec in terrain.get_meta(&"apron_traffic"):
			var patrol := Obstacle.new()
			patrol.motion = spec[0]
			patrol.mount = Transform3D(Basis.from_scale(spec[1]), spec[2])
			patrol.surface = _triangles(_box)
			_patrols.append(patrol)
	for hub: MeshInstance3D in terrain._rotors:
		var blade := Obstacle.new()
		blade.motion = hub
		blade.surface = _triangles(hub.mesh)
		var hub_pose := hub.global_transform
		_index(blade, hub_pose * AABB(Vector3(-52,-52,-4),Vector3(104,104,8)))

# Invert the escarpment vertex shader instead of constructing a separate
# 35,400-face BVH for every transformed rock while flying. Y is a quadratic
# for bluffs and crags. Solve the tapered ridge crown iteratively.
func undeform(item: Obstacle, p: Vector3) -> Vector3:
	var c := item.weathering
	var q := p
	var ratio := 0.37 + 0.24 * c.r
	var pitch := 0.3 * item.rake * p.x - 0.26 * absf(p.x)
	for i in (4 if c.a > 0.5 and p.y > 0.18 else 1):
		var crown := smoothstep(0.23, 1.0, q.y) if c.a > 0.5 else 0.0
		var taper := crown * ratio
		q.x = (p.x - item.rake * 0.36 * taper) / (1.0 - taper)
		var y := p.y - pitch * crown
		var b := 1.0 + 0.19 * q.x * c.r
		var a := 0.056 * sin(7.2 * q.x + c.g)
		q.y = 2.0 * y / maxf(0.15, b + sqrt(maxf(0.0, b * b + 4.0 * a * y)))
	return q


# Map the triangle normal as a covector through the inverse scan warp.
# Evaluate the derivative only on actual contact.
func rock_normal(item: Obstacle, pos: Vector3, n: Vector3) -> Vector3:
	var p := undeform(item, pos)
	var dx := (undeform(item, pos + Vector3.RIGHT * 0.0005) - p) * 2000.0
	var dy := (undeform(item, pos + Vector3.UP * 0.0005) - p) * 2000.0
	return Vector3(dx.dot(n), dy.dot(n), n.z)
