extends RefCounted
# The export combines the NF and VX nose cones with Keel. The VX has a second
# continuous nose/chine mesh. Separate them on each preview instance only, and
# cut a real opening through the fuselage above the ejection seat.
const WINDOW := [
	Plane(Vector3.UP, 0.16),
	Plane(Vector3.BACK, -3.97),
	Plane(Vector3.FORWARD, 2.315),
	Plane(Vector3.RIGHT, -0.369),
	Plane(Vector3.LEFT, -0.369)
]
const FLANGE := Plane(Vector3.BACK, -5.641)

# Pre-cut in tools/hangar/bake_shell.gd. The GPU has no reason to copy
# stock vertices back to the CPU for a hole shared by all paint schemes.
static func fit(ship:Node3D,frame:int):
	var data:Resource=load("res://menu/hangar/shell_%d.res"%frame)
	for key in data.get_meta_list():
		var node:=ship.find_child(String(key),true,false) as MeshInstance3D
		var cut:Mesh=data.get_meta(key)
		var indices:PackedInt32Array=cut.get_meta("source_layers")
		if not cut.surface_get_material(0):
			for i in indices.size():
				cut.surface_set_material(i,node.mesh.surface_get_material(indices[i]))
		node.mesh=cut
	ship.find_child("SM_Canopy",true,false).hide()
	if frame==1:ship.find_child("SM_Radome",true,false).hide()
	ship.set_meta("hangar_pressure_shell",true)

static func prepare(ship: Node3D, frame: int) -> void:
	if ship.has_meta("hangar_pressure_shell"):
		return
	var canopy := ship.find_child("SM_Canopy", true, false) as MeshInstance3D
	canopy.visible = false
	var keel := ship.find_child("SM_Keel", true, false) as MeshInstance3D
	_open(keel, Vector3.ZERO, false)
	var nose := ship.find_child("SM_Radome", true, false) as MeshInstance3D
	if frame == 1:
		nose.visible = false
	elif frame == 2:
		var offset := Vector3.ZERO
		var node: Node3D = nose
		while node != ship:
			offset += node.position
			node = node.get_parent_node_3d()
		_open(nose, offset, true)
	ship.set_meta("hangar_pressure_shell", true)

static func _open(instance: MeshInstance3D, offset: Vector3, twin: bool) -> void:
	var stock := instance.mesh
	var local := ArrayMesh.new()
	var layers: Array[Material] = []
	for index in stock.get_surface_count():
		var original := stock.surface_get_material(index)
		var tag := original.resource_name.trim_prefix("MAT_")
		# Remove the original shallow rescue plaque, underlay and two trim
		# rods. They intersect the cheek at several stations. Retain the two
		# continuous circumferential bands on the same steel stock.
		if not twin and (tag in ["Gunmetal", "Rescue", "Satin"] or (tag == "BluedSteel" and index == 0)):
			continue
		var surface := stock.surface_get_arrays(index)
		if twin or tag == "Titanium" or tag.begins_with("BluedSteel"):
			surface = _cut(surface, offset, twin)
		local.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface)
		local.surface_set_material(layers.size(), original)
		layers.append(instance.get_surface_override_material(index))
	instance.mesh = local
	for index in layers.size():
		instance.set_surface_override_material(index, layers[index])

# Subtract the rectangular well as a series of halfspaces. Each outside piece
# is emitted once. Keep normals continuous across every original triangle.
static func _cut(source: Array, offset: Vector3, trim_nose: bool) -> Array:
	var xyz: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = source[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = source[Mesh.ARRAY_INDEX]
	var out_xyz := PackedVector3Array()
	var out_normals := PackedVector3Array()
	var count := xyz.size() if indices.is_empty() else indices.size()
	for i in range(0, count, 3):
		var polygon := PackedVector3Array()
		for j in range(i, i + 3):
			var k := j if indices.is_empty() else indices[j]
			polygon.append(xyz[k] + offset)
			polygon.append(normals[k])
		if trim_nose:
			polygon = _clip(polygon, FLANGE)
		for plane: Plane in WINDOW:
			if polygon.size() < 6:
				break
			var distance := plane.distance_to(polygon[0])
			var low := distance
			var high := distance
			for p in range(2, polygon.size(), 2):
				var d := plane.distance_to(polygon[p])
				low = minf(low, d)
				high = maxf(high, d)
			if low >= 0.0:
				continue
			if high <= 0.0:
				_emit(polygon, out_xyz, out_normals, offset)
				break
			_emit(_clip(polygon, -plane), out_xyz, out_normals, offset)
			polygon = _clip(polygon, plane)
	var result := []
	result.resize(Mesh.ARRAY_MAX)
	result[Mesh.ARRAY_VERTEX] = out_xyz
	result[Mesh.ARRAY_NORMAL] = out_normals
	return result

static func _clip(poly: PackedVector3Array, plane: Plane) -> PackedVector3Array:
	var result := PackedVector3Array()
	var previous := poly.size() - 2
	var a := plane.distance_to(poly[previous])
	for i in range(0, poly.size(), 2):
		var b := plane.distance_to(poly[i])
		if (a < 0.0) != (b < 0.0):
			var t := a / (a - b)
			result.append(poly[previous].lerp(poly[i], t))
			result.append(poly[previous + 1].lerp(poly[i + 1], t).normalized())
		if b >= 0.0:
			result.append(poly[i])
			result.append(poly[i + 1])
		previous = i
		a = b
	return result

static func _emit(poly: PackedVector3Array, points: PackedVector3Array, normals: PackedVector3Array, offset: Vector3) -> void:
	for i in range(4, poly.size(), 2):
		if (poly[i] - poly[0]).cross(poly[i - 2] - poly[0]).length_squared() < 1e-17:
			continue
		for k in [0, i - 2, i]:
			points.append(poly[k] - offset)
			normals.append(poly[k + 1])
