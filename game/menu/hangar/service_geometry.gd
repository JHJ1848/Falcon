extends RefCounted
## Immutable sheet-metal batches, in metres. Substrate/roughness and linear
## colour travel with each vertex so a machined assembly only takes one draw.
const ALLOY = preload("res://menu/hangar/service_alloy.gdshader")
static var _solid:ShaderMaterial

class Batch:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	var shades := PackedColorArray()
	var properties := PackedVector2Array()
	var stock := Vector2(-1.0,-1.0)
	var pigment := Color.WHITE

	func point(p:Vector3, n:Vector3, tex:Vector2 = Vector2.ZERO, rest_xy:Vector2 = Vector2.ZERO):
		vertices.append(p)
		normals.append(n)
		uv.append(tex)
		if stock.x>=0.0:
			shades.append(pigment)
			properties.append(stock)
		else:
			properties.append(rest_xy)

	func triangle(i:int, j:int, k:int):
		# Godot uses clockwise front faces.
		if (vertices[j]-vertices[i]).cross(vertices[k]-vertices[i]).dot(normals[i]) > 0.0:
			indices.append(i)
			indices.append(k)
			indices.append(j)
		else:
			indices.append(i)
			indices.append(j)
			indices.append(k)

	func quad(i:int, j:int, k:int, l:int):
		triangle(i, j, k)
		triangle(i, k, l)

	func face(a:Vector3, b:Vector3, c:Vector3, d:Vector3, n:Vector3):
		var i := vertices.size()
		point(a, n)
		point(b, n)
		point(c, n)
		point(d, n)
		quad(i, i+1, i+2, i+3)

	func commit(mesh:ArrayMesh, mat:Material):
		if indices.is_empty():
			return
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_INDEX] = indices
		if not shades.is_empty():
			arrays[Mesh.ARRAY_COLOR] = shades
		arrays[Mesh.ARRAY_TEX_UV2] = properties
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count()-1, mat)

var _batches := {}

func _metal(mat:Material) -> Batch:
	if mat is StandardMaterial3D:
		if not _solid:
			_solid = ShaderMaterial.new()
			_solid.shader = ALLOY
		var stock:Material=mat.get_meta("swatch",_solid)
		if not _batches.has(stock):
			_batches[stock] = Batch.new()
		var target:Batch = _batches[stock]
		target.stock = Vector2(mat.metallic,mat.roughness)
		target.pigment = mat.albedo_color.srgb_to_linear()
		if mat.has_meta("mix_index"):target.pigment.a=mat.get_meta("mix_index")
		return target
	if not _batches.has(mat):
		_batches[mat] = Batch.new()
	return _batches[mat]

func finish(parent:Node3D, label:String) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	for mat in _batches:
		_batches[mat].commit(mesh, mat)
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	parent.add_child(node)
	_batches.clear()
	return node

# Patches share the same analytic surface across apertures. UV.x measures
# transverse station and UV.y distance down the fuselage, including moving lids.
func patch(mat:Material, shape:Callable, u0:float, u1:float, z0:float, z1:float,
		nu:int, nz:int, origin:Vector3 = Vector3.ZERO, inside:bool = false):
	var b := _metal(mat)
	var start := b.vertices.size()
	var stride := nu+1
	for j in nz+1:
		var z := lerpf(z0, z1, float(j)/nz)
		for i in nu+1:
			var u := lerpf(u0, u1, float(i)/nu)
			var position:Vector3 = shape.call(u,z)
			b.point(position-origin,Vector3.ZERO,Vector2(u,z),Vector2(position.x,position.y))
	for j in nz+1:
		for i in nu+1:
			var v := start+j*stride+i
			var du := b.vertices[v+int(i<nu)] - b.vertices[v-int(i>0)]
			var dz := b.vertices[v+stride*int(j<nz)] - b.vertices[v-stride*int(j>0)]
			b.normals[v] = (dz.cross(du) if not inside else du.cross(dz)).normalized()
			if i < nu and j < nz:
				b.quad(v, v+1, v+1+stride, v+stride)

func wall(mat:Material, a:Vector3, b:Vector3, c:Vector3, d:Vector3, toward:Vector3):
	var n := (b-a).cross(c-a).normalized()
	_metal(mat).face(a,b,c,d,n if n.dot(toward)>0.0 else -n)

# A small shear/frustum bevel catches the long ceiling reflections without
# costing a separate node for every stiffener, rib, clamp or micro switch.
func panel(mat:Material, center:Vector3, size:Vector3, corner:float = .01,
		bevel:float = .002, axes:Basis = Basis.IDENTITY):
	var p := _metal(mat)
	var w := size.x*.5
	var d := size.z*.5
	var h := size.y*.5
	var chamfer := clampf(corner,.0001,.94*minf(w,d))
	var edge := clampf(bevel,.00005,.75*minf(h,minf(w,d)))
	var points := [
		Vector2(-w+chamfer,-d),Vector2(w-chamfer,-d),Vector2(w,-d+chamfer),Vector2(w,d-chamfer),
		Vector2(w-chamfer,d),Vector2(-w+chamfer,d),Vector2(-w,d-chamfer),Vector2(-w,-d+chamfer)]
	var top := p.vertices.size()
	var bottom := top+8
	var inset := Vector2(1.0-edge/w,1.0-edge/d)
	for q:Vector2 in points:
		p.point(center+axes*Vector3(q.x*inset.x,h,q.y*inset.y),axes.y)
	for q:Vector2 in points:
		p.point(center+axes*Vector3(q.x,-h,q.y),-axes.y)
	for i in 8:
		var j := (i+1)%8
		if i>0 and i<7:
			p.triangle(top,top+i,top+j)
			p.triangle(bottom,bottom+i,bottom+j)
		var a := p.vertices[bottom+i]
		var b := p.vertices[bottom+j]
		var inner := axes.y*(2.0*h-edge)
		var n := axes.y.cross(b-a).normalized()
		p.face(a,b,b+inner,a+inner,n)
		p.face(a+inner,b+inner,p.vertices[top+j],p.vertices[top+i],(axes.y+n).normalized())

# Lathe an annular cross-section around a real axis. Consecutive points are
# (axial distance,radius). Duplicate the first point at the end to close a ring.
func turn(mat:Material, at:Vector3, axis:Vector3, profile:Array, count:int = 24):
	var b := _metal(mat)
	var n := axis.normalized()
	var dx := n.cross(Vector3.RIGHT if absf(n.x)<.95 else Vector3.UP).normalized()
	var dy := n.cross(dx)
	var base := b.vertices.size()
	for i in count:
		var phase := TAU*i/count
		var radial := dx*cos(phase)+dy*sin(phase)
		for j in profile.size()-1:
			var a:Vector2 = profile[j]
			var c:Vector2 = profile[j+1]
			var normal := (radial*(c.x-a.x)-n*(c.y-a.y)).normalized()
			b.point(at+n*a.x+radial*a.y,normal)
			b.point(at+n*c.x+radial*c.y,normal)
	var stride := 2*(profile.size()-1)
	for i in count:
		var p := base+i*stride
		var q := base+((i+1)%count)*stride
		for j in range(0,stride,2):
			b.quad(p+j,p+j+1,q+j+1,q+j)

func ring(mat:Material, at:Vector3, axis:Vector3, outer:float, inner:float, thick:float, count:int = 28):
	var h := thick*.5
	var r := minf(.22*thick,.25*(outer-inner))
	turn(mat,at,axis,[Vector2(-h,inner),Vector2(-h,outer-r),Vector2(-h+r,outer),
		Vector2(h-r,outer),Vector2(h,outer-r),Vector2(h,inner+r),Vector2(h-r,inner),Vector2(-h,inner)],count)

func rod(mat:Material, a:Vector3, b:Vector3, radius:float, count:int = 12):
	var p := _metal(mat)
	var n := (b-a).normalized()
	var dx := n.cross(Vector3.RIGHT if absf(n.x)<.95 else Vector3.UP).normalized()
	var dy := n.cross(dx)
	var start := p.vertices.size()
	for i in count:
		var phase := TAU*i/count
		var radial := dx*cos(phase)+dy*sin(phase)
		p.point(a+radial*radius,radial)
		p.point(b+radial*radius,radial)
		p.point(a+radial*radius,-n)
		p.point(b+radial*radius,n)
	for i in count:
		var j := start+i*4
		var k := start+((i+1)%count)*4
		p.quad(j,k,k+1,j+1)
		if i>0 and i<count-1:
			p.triangle(start+2,j+2,k+2)
			p.triangle(start+3,j+3,k+3)

# Flush hex drive with a washer and dark centre. Kept in the parent batch.
func fastener(head:Material, well:Material, at:Vector3, up:Vector3, radius:float = .009):
	rod(well,at-up*.002,at+up*.0017,radius*1.21,10)
	rod(head,at+up*.0017,at+up*.0036,radius,10)
	rod(well,at+up*.0036,at+up*.0041,radius*.46,6)

# Continuous bent tubing with matching cross sections at corners. Used for
# short loom bundles and sealed lines where bar-by-bar cylinders leave gaps.
func pipe(mat:Material, path:Array, radius:float, count:int = 10):
	var b := _metal(mat)
	var base := b.vertices.size()
	var dx := Vector3.RIGHT
	var length := 0.0
	for j in path.size():
		var pos:Vector3 = path[j]
		var axis:Vector3 = (path[mini(j+1,path.size()-1)]-path[maxi(0,j-1)]).normalized()
		if absf(axis.dot(dx))>.995:
			dx = Vector3.UP if absf(axis.y)<.95 else Vector3.BACK
		var dy := axis.cross(dx).normalized()
		dx = dy.cross(axis)
		if j>0:
			length += pos.distance_to(path[j-1])
		for i in count:
			var angle := TAU*i/count
			var radial := dx*cos(angle)+dy*sin(angle)
			b.point(pos+radius*radial,radial,Vector2(float(i)/count,length))
		if j>0:
			for i in count:
				var v := base+(j-1)*count+i
				var w := base+(j-1)*count+(i+1)%count
				b.quad(v,w,w+count,v+count)
