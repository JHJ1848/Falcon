extends RefCounted
## Cut ruled, cambered skins at rib stations. All points are in airframe
## coordinates so liveries, deflections and the two halves agree at rest.
## One draw per movable assembly, including pins, ferrules and bearing seats.

enum { SKIN, PANEL, EDGE, FLAP, BRAKE, CARBON, SEAL, ALLOY, STEEL, TITANIUM,
	INSULATOR, OXIDE, RED_LENS, GREEN_LENS, TIP, GRILLE, GLOVE, COLLAR }

class Rib:
	var nose:Vector3
	var chord:float
	var depth:float
	var normal:Vector3

	func _init(point:Vector3, length:float, thickness:float, n:Vector3=Vector3.UP):
		nose = point
		chord = length
		depth = thickness
		normal = n.normalized()

	func between(other:Rib, u:float) -> Rib:
		return Rib.new(nose.lerp(other.nose,u), lerpf(chord,other.chord,u),
			lerpf(depth,other.depth,u), normal.lerp(other.normal,u))

	func cut(other:Rib, marks:Vector2, u:float) -> float:
		# Linear distances, not chord fractions. This keeps the revolute
		# hinge straight even when the outboard chord is much shorter.
		return lerpf(marks.x*chord,marks.y*other.chord,u)/lerpf(chord,other.chord,u)

	func point(v:float, side:float=0.) -> Vector3:
		# Finite trailing gauge. The split drag rudders use the very same
		# section as the wing, including the small camber at the hinge line.
		var t := clampf(v,0.,1.)
		var camber := .16*t*(1.-t)*maxf(0.,normal.y)
		var gauge := 5.*(.2969*sqrt(t) - .126*t - .3516*t*t + .2843*t*t*t - .1015*t*t*t*t)
		return nose + Vector3.BACK*(chord*t) + normal*(depth*(camber + side*(.022+.96*gauge)))

var pos := PackedVector3Array()
var norm := PackedVector3Array()
var uv := PackedVector2Array()
var features := PackedVector2Array()
var color := PackedColorArray()
var idx := PackedInt32Array()

func _vert(p:Vector3, n:Vector3, metal:int, coords:Vector2=Vector2.ZERO, dims:Vector2=Vector2.ZERO):
	pos.append(p)
	norm.append(n)
	uv.append(coords)
	features.append(dims)
	color.append(Color(float(metal)/255.,0.,0.,1.))

func _quad(a:int, b:int, c:int, d:int, outside:Vector3):
	if (pos[b]-pos[a]).cross(pos[c]-pos[a]).dot(outside) < 0.:
		idx.append_array(PackedInt32Array([a,b,c,a,c,d]))
	else:
		idx.append_array(PackedInt32Array([a,c,b,a,d,c]))

func _wall(a:Vector3, b:Vector3, c:Vector3, d:Vector3, exterior:Vector3, metal:int):
	var n := (b-a).cross(d-a).normalized()
	if n.dot(exterior)<0.:
		n = -n
	var k := pos.size()
	_vert(a,n,metal)
	_vert(b,n,metal)
	_vert(c,n,metal)
	_vert(d,n,metal)
	_quad(k,k+1,k+2,k+3,n)

# Front/rear are chord fractions at inboard (x) and outboard (y) rib.
# A normal wing has layers [-1,1]; split drag rudders use two half sections.
func loft(a:Rib, b:Rib, front:Vector2, rear:Vector2, metal:int,
		layers:=Vector2(-1.,1.), rows:int=5, steps:int=14):
	var start := pos.size()
	var width := steps+1
	var plane := width*(rows+1)
	var axis := b.point(.4)-a.point(.4)
	var reach := axis.slide(Vector3.BACK).length()
	for face in 2:
		var layer := layers[face]
		var sign_face := -1. if face==0 else 1.
		for i in rows+1:
			var u := float(i)/rows
			var rib := a.between(b,u)
			var low := a.cut(b,front,u)
			var high := a.cut(b,rear,u)
			var expected := rib.normal*sign_face
			for j in steps+1:
				# Denser at the leading edge and hinges for rounded reflections.
				var v := .5-.5*cos(PI*float(j)/steps)
				var t := lerpf(low,high,v)
				var p := rib.point(t,layer)
				var k := pos.size()
				_vert(p,expected,metal,Vector2(u,v),Vector2(reach,rib.chord*(high-low)))
				if i>0 and j>0:
					_quad(k-width-1,k-1,k,k-width,expected)
		var base := start+face*plane
		for i in rows+1:
			for j in steps+1:
				var k := base+i*width+j
				var span := pos[k+width if i<rows else k]-pos[k-width if i>0 else k]
				var chord := pos[k+1 if j<steps else k]-pos[k-1 if j>0 else k]
				var n := span.cross(chord).normalized()
				norm[k] = -n if n.dot(norm[k])<0. else n
	# Actual side walls and conductive seals, visible when yaw or drag opens.
	for edge in 2:
		var dir := -1. if edge==0 else 1.
		for j in steps:
			var k := start+edge*rows*width+j
			_wall(pos[k],pos[k+1],pos[k+1+plane],pos[k+plane],axis*dir,CARBON)
		for i in rows:
			var k := start+i*width+edge*steps
			var lip := EDGE if edge==0 and front.is_zero_approx() else SEAL
			_wall(pos[k],pos[k+width],pos[k+width+plane],pos[k+plane],Vector3.BACK*dir,lip)

# Turned hardware between two arbitrary drill centres, with circular closure.
func pin(a:Vector3, b:Vector3, radius:float, metal:int, end_radius:float=-1., steps:int=12):
	if end_radius < 0.:
		end_radius = radius
	var length := a.distance_to(b)
	if length < .00001:
		return
	var axis := (b-a)/length
	var v := axis.cross(Vector3.UP if absf(axis.y)<.9 else Vector3.RIGHT).normalized()
	var w := axis.cross(v)
	var base := pos.size()
	for i in steps:
		var ang := TAU*i/steps
		var r := v*cos(ang)+w*sin(ang)
		var n := (r+axis*((radius-end_radius)/length)).normalized()
		_vert(a+r*radius,n,metal)
		_vert(b+r*end_radius,n,metal)
		_vert(a+r*radius,-axis,metal)
		_vert(b+r*end_radius,axis,metal)
	_vert(a,-axis,metal)
	_vert(b,axis,metal)
	var end := pos.size()-2
	for i in steps:
		var k := base+i*4
		var m := base+((i+1)%steps)*4
		_quad(k,m,m+1,k+1,norm[k])
		idx.append_array(PackedInt32Array([end,k+2,m+2,end+1,m+3,k+3]))

# A captive pin with a recessed bearing and two anti-fretting shoulders.
func bearing(center:Vector3, axis:Vector3, radius:float, length:float):
	var h := axis*(length*.5)
	pin(center-h,center+h,radius,STEEL)
	for s in [-1.,1.]:
		pin(center+h*(.7*s),center+h*(.89*s),radius*1.06,TITANIUM,radius*1.05)
		pin(center+h*(.89*s),center+h*(1.04*s),radius*1.05,ALLOY,radius*.83)
		pin(center+h*(1.04*s),center+h*(1.11*s),radius*.45,SEAL,-1.,8)

# A real strain blend shape keeps the selection pass and depth prepass
# coincident. Its Jacobian rotates the normals as the cantilever bends.
static func deflection(x:float, flex:Vector3) -> float:
	var arm := maxf(0.,absf(x)-flex.x)*flex.y
	return flex.z*arm*arm

func bake(flex:=Vector3.ZERO) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pos
	arrays[Mesh.ARRAY_NORMAL] = norm
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = features
	arrays[Mesh.ARRAY_COLOR] = color
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	var shapes:Array[Array] = []
	if flex.z>0.:
		# Godot encodes each blend normal as a unit vector. An intended
		# zero delta would decode as (0,0,-1), corrupting the reflections
		# at the rigid root. Supply a complete normalized second pose.
		var loaded := PackedVector3Array()
		var bent_normals := PackedVector3Array()
		loaded.resize(pos.size())
		bent_normals.resize(pos.size())
		for i in pos.size():
			var x := pos[i].x
			var slope := 2.*flex.z*maxf(absf(x)-flex.x,0.)*flex.y*flex.y*signf(x)
			loaded[i] = pos[i]+Vector3.UP*deflection(x,flex)
			var n := norm[i]
			bent_normals[i] = (n-Vector3.RIGHT*(n.y*slope)).normalized()
		var shape := []
		shape.resize(Mesh.ARRAY_MAX)
		shape[Mesh.ARRAY_VERTEX] = loaded
		shape[Mesh.ARRAY_NORMAL] = bent_normals
		mesh.add_blend_shape("Load")
		mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
		shapes.append(shape)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,shapes)
	return mesh
