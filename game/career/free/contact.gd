extends "res://impact/contact.gd"

# No portal assumptions. The aircraft is already posed, including sweep and
# ailerons, before this detector runs at the 120 Hz flight step.
const Index = preload("res://career/free/world_index.gd")
const SKIN := 0.025
var terrain_id: int
var _world: Index
var _near: Array[Index.Obstacle] = []
var _ship: Node3D
var _last := Vector3.INF
var _last_pose := {}
var _ground_center := Vector3.INF
var _high_ground := INF
var _pullback := Vector3.ZERO
var _time := INF
var _limits: Array[AABB] = []

func bind(game):
	_ship = game.ship
	assemblies.clear()
	_limits.clear()
	super.bind(game)
	for info in assemblies:
		_limits.append(info[1].get_aabb())
		var center := Vector3.ZERO
		for vertex: Vector3 in info[3]:
			center += vertex
		info.append(center / float(info[3].size()))
	terrain_id = game.valley.get_instance_id()
	_world = Index.new()
	_world.build(game.valley)
	reset_hit()

func reset_hit() -> void:
	if _world:
		_world.clear_motion()
	group = null
	touched_root = null
	wing_hit = ""
	name = ""
	ground_hit = false
	gate = -1
	normal = Vector3.UP
	point = Vector3.ZERO
	pivot = Vector3.ZERO
	axis = Basis.IDENTITY
	side = 1.0
	_time = INF
	_pullback = Vector3.ZERO
	_last = Vector3.INF
	_last_pose.clear()
	_ground_center = Vector3.INF

# Conservative high-water mark over the entire aircraft and the next few
# steps. Include both endpoints of each heightfield span, even at cliff lips.
func _max_height(terrain, at: Vector3) -> float:
	if at.distance_squared_to(_ground_center) < 144.0:
		return _high_ground
	_ground_center = at
	var ground: PackedVector3Array = terrain.ground
	if ground.is_empty():
		_high_ground = INF
		return INF
	var row := floori((terrain.approach - at.z) / terrain.STEP)
	var spread := ceili(28.0 / terrain.STEP) + 1
	var stride: int = terrain.STRIP
	_high_ground = -INF
	for j in range(clampi(row - spread, 0, terrain.rows - 1), clampi(row + spread, 0, terrain.rows - 1) + 1):
		var start := j * stride
		var lo := start
		var hi := start + stride - 1
		while hi - lo > 1:
			var mid := (lo + hi) >> 1
			if ground[mid].x < at.x - 30.0:
				lo = mid
			else:
				hi = mid
		for i in range(lo, start + stride):
			_high_ground = maxf(_high_ground, ground[i].y)
			if ground[i].x > at.x + 30.0:
				break
	return _high_ground

func obstacle_top(at: Vector3) -> float:
	return _world.obstacle_top(at)

func touches_world(p, terrain) -> bool:
	if touched_root:
		return true
	var at: Vector3 = p.actual
	var delta := at - _last if _last.is_finite() else Vector3.ZERO
	_last = at
	if delta.length_squared() > 36.0:
		# A practice respawn or reposition is not a sweep across the map.
		delta = Vector3.ZERO
		_last_pose.clear()
	var ceiling := _max_height(terrain, at)
	_world.nearby(at, _near)
	if at.y > ceiling + 13.0 and _near.is_empty():
		_last_pose.clear()
		return false
	for i in assemblies.size():
		var part: Array = assemblies[i]
		var mesh: MeshInstance3D = part[1]
		var pose := mesh.global_transform
		var previous: Transform3D = _last_pose.get(i, pose.translated(-delta))
		_last_pose[i] = pose
		var box := pose * _limits[i]
		if box.position.y <= ceiling + SKIN:
			_ground(part, pose, previous, terrain, ceiling)
		if not _near.is_empty():
			var swept := box.merge(previous * _limits[i]).grow(SKIN)
			for obstacle in _near:
				if obstacle.bounds.grow(-Index.MARGIN).intersects(swept):
					_scenery(part, pose, previous, obstacle)
	return touched_root != null

func _record(root: Node3D, t: float, pos: Vector3, n: Vector3, correction: Vector3, floor_hit: bool) -> void:
	if t >= _time:
		return
	_time = t
	touched_root = root
	point = pos
	normal = n
	_pullback = correction
	ground_hit = floor_hit

func _ground(part: Array, pose: Transform3D, previous: Transform3D, terrain, ceiling: float) -> void:
	for v: Vector3 in part[3]:
		var q := pose * v
		if q.y > ceiling + SKIN:
			continue
		var y: float = terrain.ground_y(q)
		if q.y > y + SKIN:
			continue
		var before := previous * v
		var above: float = before.y - terrain.ground_y(before) - SKIN
		var depth := y + SKIN - q.y
		var t := above / (above + depth) if above > 0.0 else 0.0
		if t >= _time:
			continue
		var hit := before.lerp(q, t)
		hit.y = terrain.ground_y(hit)
		var dx: float = terrain.ground_y(hit - Vector3.RIGHT * 0.3) - terrain.ground_y(hit + Vector3.RIGHT * 0.3)
		var dz: float = terrain.ground_y(hit - Vector3.BACK * 0.3) - terrain.ground_y(hit + Vector3.BACK * 0.3)
		var n := Vector3(dx, 0.6, dz).normalized()
		_record(part[0], t, hit, n, hit - q, true)

func _scenery(part: Array, pose: Transform3D, old: Transform3D, item: Index.Obstacle) -> void:
	var inv := item.inv
	var tr := inv * pose
	var from := (item.previous_inv if item.motion else inv) * old
	var surface := item.surface
	var mid: Vector3 = tr * part[4]
	if item.is_rock:
		mid = _world.undeform(item, mid)
	for v: Vector3 in part[3]:
		var a := from * v
		var b := tr * v
		if item.is_rock:
			a = _world.undeform(item, a)
			b = _world.undeform(item, b)
		var crossing := surface.intersect_segment(a, b)
		var swept := not crossing.is_empty()
		if not swept and _time > 1.0:
			crossing = surface.intersect_segment(b, mid)
		if crossing.is_empty():
			continue
		var local: Vector3 = crossing.position
		var t := clampf(a.distance_to(local) / maxf(0.000001, a.distance_to(b)), 0.0, 1.0) if swept else 1.0
		if t >= _time:
			continue
		var hit := (old * v).lerp(pose * v, t)
		if not swept:
			var fraction := clampf(local.distance_to(b) / maxf(0.00001, b.distance_to(mid)), 0.0, 1.0)
			hit = (pose * v).lerp(pose * part[4], fraction)
		var local_n: Vector3 = crossing.normal
		if item.is_rock:
			local_n = _world.rock_normal(item, inv * hit, local_n)
		var n := (inv.basis.transposed() * local_n).normalized()
		if n.dot(pose.origin - old.origin) > 0.0:
			n = -n
		_record(part[0], t, hit, n, hit - pose * v if swept else Vector3.ZERO, false)
	# A narrow cable may cross the interior of a broad wing with no hull
	# vertex inside it. Trace its centreline back through the aircraft mesh.
	if item.rod != Vector3.ZERO and _time > 1.0:
		var part_inv := tr.affine_inverse()
		var skin: TriangleMesh = part[1].mesh.generate_triangle_mesh()
		var cut := skin.intersect_segment(part_inv * item.rod, part_inv * -item.rod)
		if not cut.is_empty():
			var hit: Vector3 = pose * cut.position
			var line := (pose.basis * part_inv.basis * item.rod).normalized()
			var n := (old.origin - pose.origin).slide(line).normalized()
			if n.is_zero_approx():
				n = pose.basis.z.normalized()
			_record(part[0], 1.0, hit, n, Vector3.ZERO, false)

func resolve(game):
	if not touched_root:
		return
	group = touched_root
	var p = game.pilot
	var heading: Vector3 = p.heading
	var up := Vector3.UP if absf(heading.y) < 0.999 else _ship.global_basis.y
	axis = Basis.looking_at(heading, up)
	_ship.global_position += _pullback
	_pullback = Vector3.ZERO
	pivot = point
	var local := _ship.to_local(point)
	side = -1.0 if local.x < 0.0 else 1.0
	var id := String(group.name)
	var prefix := "左" if side < 0.0 else "右"
	name = "机身"
	if id.begins_with("Wing"):
		wing_hit = id
		name = prefix + "主翼"
	elif id.begins_with("Rudder"):
		name = prefix + ("舵面" if p.frame_id == 2 else "尾翼")
	elif id.begins_with("Radome") or id.begins_with("Keel"):
		name = "机头" if local.z < -3.0 else "机腹"
	elif id.begins_with("Canopy"):
		name = "驾驶舱"
	elif id.begins_with("Cowling") or id.begins_with("Turbine") or group in game.outlets:
		name = prefix + "发动机"
	elif id.begins_with("Intake"):
		name = prefix + "进气道"
