extends RefCounted
# A batch of machined parts moving on the same hinge. Distances are in metres.
# Store the coating's metal fraction and roughness in UV2 so a single mesh can
# carry the optical bench, ceramic tiles, wire seals and their fasteners.
const FINISH := preload("res://menu/hangar/avionics_finish.gdshader")
var _positions := PackedVector3Array()
var _normals := PackedVector3Array()
var _tex := PackedVector2Array()
var _finish := PackedVector2Array()
var _colors := PackedColorArray()
var _faces := PackedInt32Array()
var _pigment := Color.WHITE
var _surface := Vector2(0.52, 0.37)

func paint(color: Color, metal := 0.56, rough := 0.38) -> void:
	_pigment = color.srgb_to_linear()
	_surface = Vector2(metal, rough)

# UV2.x above 2 marks painted surfaces. Bake the blend factors, leaving
# the colours in uniforms for swatch changes without re-cutting the frame.
func livery(body: float, metal: float, rough: float, coverage:=0., ceramic:=0., dielectric:=false) -> void:
	_pigment=Color(body,ceramic,float(dielectric),1.-coverage)
	_surface=Vector2(metal+2.,rough)

func _vertex(p: Vector3, n: Vector3, uv: Vector2) -> void:
	_positions.append(p)
	_normals.append(n)
	_tex.append(uv)
	_finish.append(_surface)
	_colors.append(_pigment)

func _indices(i: int, j: int, k: int) -> void:
	_faces.append(i)
	_faces.append(j)
	_faces.append(k)

# Row-major stations, increasing U along a rib and V along the hull.
# The first and last sample in each periodic rib coincide for the UV seam.
func skin(stations: Array, invert := false, periodic := false) -> void:
	var base := _positions.size()
	var n: int = stations.size()
	var m: int = stations[0].size()
	for row in n:
		var here: PackedVector3Array = stations[row]
		var prev: PackedVector3Array = stations[maxi(0, row - 1)]
		var next: PackedVector3Array = stations[mini(n - 1, row + 1)]
		for col in m:
			var lo := col - 1 if col > 0 else (m - 2 if periodic else 0)
			var hi := col + 1 if col < m - 1 else (1 if periodic else m - 1)
			var normal := (next[col] - prev[col]).cross(here[hi] - here[lo]).normalized()
			_vertex(here[col], -normal if invert else normal, Vector2(col / float(m - 1), row / float(n - 1)))
			if row < n - 1 and col < m - 1:
				var i := base + row * m + col
				if invert:
					_indices(i, i + m + 1, i + 1)
					_indices(i, i + m, i + m + 1)
				else:
					_indices(i, i + 1, i + m + 1)
					_indices(i, i + m + 1, i + m)

# Caps use their own normals. Centre is inside the supplied convex outline.
func cap(rim: PackedVector3Array, centre: Vector3, normal: Vector3) -> void:
	var index := _positions.size()
	_vertex(centre, normal, Vector2(0.5, 0.5))
	var flip := (rim[1] - centre).cross(rim[0] - centre).dot(normal) < 0.0
	for i in rim.size():
		_vertex(rim[i], normal, Vector2.ZERO)
		if i > 0:
			if flip:
				_indices(index, index + i + 1, index + i)
			else:
				_indices(index, index + i, index + i + 1)

func plate(points: PackedVector3Array, normal: Vector3) -> void:
	var offset := _positions.size()
	var flip := (points[2] - points[0]).cross(points[1] - points[0]).dot(normal) < 0.0
	for i in points.size():
		_vertex(points[i], normal, Vector2.ZERO)
		if i > 1:
			_indices(offset, offset + i - (0 if flip else 1), offset + i - (1 if flip else 0))

func taper(a: Vector3, b: Vector3, ra: float, rb: float, sides := 12, capped := true) -> void:
	var axial := (b - a).normalized()
	var u := axial.cross(Vector3.UP if absf(axial.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := axial.cross(u)
	var first := PackedVector3Array()
	var last := PackedVector3Array()
	for i in range(sides + 1):
		var theta := TAU * i / sides
		var ray := u * cos(theta) + v * sin(theta)
		first.append(a + ra * ray)
		last.append(b + rb * ray)
	skin([first, last], true, true)
	if capped:
		cap(first, a, -axial)
		cap(last, b, axial)

# Parallel transport along a hose or a canopy rail avoids rolled joins at the crown.
func hose(path: PackedVector3Array, radius: float, sides := 8) -> void:
	var ribs: Array = []
	var u := Vector3.ZERO
	for i in path.size():
		var t := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		if i == 0:
			u = t.cross(Vector3.UP if absf(t.y) < 0.9 else Vector3.RIGHT).normalized()
		else:
			u = u.slide(t).normalized()
		var v := t.cross(u)
		var rib := PackedVector3Array()
		for k in range(sides + 1):
			var angle := TAU * k / sides
			rib.append(path[i] + radius * (cos(angle) * u + sin(angle) * v))
		ribs.append(rib)
	skin(ribs, true, true)

# Octagonal bezel with a small edge break under the lacquer.
func bezel(at: Vector3, size: Vector3, cut: float, basis := Basis.IDENTITY, bevel := 0.0025) -> void:
	var half := size * 0.5
	var fillet := minf(bevel, minf(half.z * 0.8, minf(half.x, half.y) * 0.3))
	var ribs: Array = []
	for i in 4:
		var z := [-half.z, -half.z + fillet, half.z - fillet, half.z][i] as float
		var inset := fillet if i == 0 or i == 3 else 0.0
		var x := half.x - inset
		var y := half.y - inset
		var c := clampf(cut - inset * 0.58, 0.0001, minf(x, y) * 0.96)
		var ring := PackedVector3Array()
		for p: Vector3 in [Vector3(x - c, y, z), Vector3(-x + c, y, z), Vector3(-x, y - c, z),
				Vector3(-x, -y + c, z), Vector3(-x + c, -y, z), Vector3(x - c, -y, z),
				Vector3(x, -y + c, z), Vector3(x, y - c, z), Vector3(x - c, y, z)]:
			ring.append(at + basis * p)
		ribs.append(ring)
	for j in 3:
		skin([ribs[j], ribs[j + 1]], true, true)
	cap(ribs[0], at - basis.z * half.z, -basis.z)
	cap(ribs[3], at + basis.z * half.z, basis.z)

# All vertices for moving objects can be specified in the closed-aircraft pose.
func attach(parent: Node3D, label: String, origin := Vector3.ZERO, shader: Material = null) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _positions
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_TEX_UV] = _tex
	arrays[Mesh.ARRAY_TEX_UV2] = _finish
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _faces
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var obj := MeshInstance3D.new()
	obj.name = label
	obj.mesh = mesh
	obj.position = -origin
	if shader == null:
		shader = ShaderMaterial.new()
		shader.shader = FINISH
	obj.material_override = shader
	parent.add_child(obj)
	return obj
