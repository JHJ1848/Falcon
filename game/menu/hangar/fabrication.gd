extends RefCounted
## Mechanical stock in metres. Mesh resources are immutable. Only node poses move.
static var _stock := {}

static func metal(color:Color, metallic:float=0.68, roughness:float=0.36) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metallic
	mat.roughness = roughness
	mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat

static func mesh_node(parent:Node3D, mesh:Mesh, mat:Material, at:Vector3=Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	parent.add_child(node)
	return node

static func hinge(parent:Node3D, at:Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = at
	parent.add_child(node)
	return node

static func beam(parent:Node3D, a:Vector3, b:Vector3, radius:float, mat:Material, sides:int=12) -> MeshInstance3D:
	if not _stock.has(sides):
		var rod := CylinderMesh.new()
		rod.height = 1.
		rod.top_radius = 1.
		rod.bottom_radius = 1.
		rod.radial_segments = sides
		rod.rings = 1
		_stock[sides] = rod
	var node := mesh_node(parent, _stock[sides], mat, (a+b)*.5)
	var length := a.distance_to(b)
	if length > .000001:
		node.quaternion = Quaternion(Vector3.UP,(b-a)/length)
	node.scale = Vector3(radius, maxf(length, .000001), radius)
	return node

static func ring(parent:Node3D, at:Vector3, radius:float, tube_radius:float, mat:Material, sides:int=40) -> MeshInstance3D:
	var key := Vector2(roundf(10000.*tube_radius/radius),sides)
	if not _stock.has(key):
		var torus := TorusMesh.new()
		torus.outer_radius = 1. + tube_radius/radius
		torus.inner_radius = maxf(.001,1. - tube_radius/radius)
		torus.rings = sides
		torus.ring_segments = 10
		_stock[key] = torus
	var node := mesh_node(parent, _stock[key], mat, at)
	node.rotation.x = PI*.5
	node.scale = Vector3.ONE*radius
	return node

static func batch(parent:Node3D, source:Mesh, mat:Material, poses:Array) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = source
	multimesh.instance_count = poses.size()
	for i in poses.size():
		multimesh.set_instance_transform(i,poses[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = multimesh
	node.material_override = mat
	parent.add_child(node)
	return node

static func block(parent:Node3D, at:Vector3, dimensions:Vector3, mat:Material, bevel:float=0.) -> MeshInstance3D:
	if bevel <= .00001:
		if not _stock.has("block"):
			_stock.block = BoxMesh.new()
		var block_node := mesh_node(parent, _stock.block, mat, at)
		block_node.scale = dimensions
		return block_node
	var key := Vector4(dimensions.x,dimensions.y,dimensions.z,bevel)
	if not _stock.has(key):
		_stock[key] = _milled(dimensions,bevel)
	return mesh_node(parent, _stock[key], mat, at)

# Project edge and corner strips onto cylindrical fillets and spherical blends.
# Explicit shared normals carry strip-light reflections across face boundaries.
static func _milled(dimensions:Vector3, bevel:float) -> ArrayMesh:
	var extent := dimensions*.5
	var radius := minf(bevel, extent[extent.min_axis_index()]*.95)
	var core := extent-Vector3.ONE*radius
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for axis in 3:
		var u := (axis+1)%3
		var v := (axis+2)%3
		for side in [-1,1]:
			var base := positions.size()
			for row in 6:
				for col in 6:
					var p := Vector3.ZERO
					p[axis] = extent[axis]*side
					p[u] = _strip(core[u],radius,col)*side
					p[v] = _strip(core[v],radius,row)
					var center := p.clamp(-core,core)
					var n := (p-center).normalized()
					positions.append(center+n*radius)
					normals.append(n)
					if row > 0 and col > 0:
						var i := base + row*6 + col
						indices.append_array(PackedInt32Array([i-7,i-1,i,i-7,i,i-6]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result

static func _strip(core:float, radius:float, index:int) -> float:
	match index:
		0: return -core-radius
		1: return -core-radius*.414214
		2: return -core
		3: return core
		4: return core+radius*.414214
	return core+radius
