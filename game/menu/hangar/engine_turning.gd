extends RefCounted
## Small lathe / ruled-surface builder. Metres, +Z points aft.
## UV.x selects a finish, UV.y is the local thermal load (cold 0, liner 1).
## The index order is Godot's clockwise order, opposed to the geometric normal.
enum { STEEL, HONED, NICKEL, BLUED, CARBON, SOOT, CERAMIC, TI, BRASS, FLAME, COLD, CASE, TILE, RED, FAN }

var _pos := PackedVector3Array()
var _norm := PackedVector3Array()
var _spec := PackedVector2Array()
var _idx := PackedInt32Array()

func finish() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _pos
	arrays[Mesh.ARRAY_NORMAL] = _norm
	arrays[Mesh.ARRAY_TEX_UV] = _spec
	arrays[Mesh.ARRAY_INDEX] = _idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _quad(a:int, b:int, c:int, d:int) -> void:
	_idx.push_back(a)
	_idx.push_back(c)
	_idx.push_back(b)
	_idx.push_back(a)
	_idx.push_back(d)
	_idx.push_back(c)

func _point(p:Vector3, n:Vector3, spec:Vector2) -> void:
	_pos.push_back(p)
	_norm.push_back(n)
	_spec.push_back(spec)

func face(a:Vector3, b:Vector3, c:Vector3, d:Vector3, finish_id:int, load:float=0.0) -> void:
	var normal := (c-a).cross(d-b).normalized()
	var mark := Vector2(finish_id,load)
	var start := _pos.size()
	_point(a,normal,mark)
	_point(b,normal,mark)
	_point(c,normal,mark)
	_point(d,normal,mark)
	_quad(start,start+1,start+2,start+3)

# Smooth across a continuous profile, sharp on the edges of each separate patch.
func skin(rows:Array, finish_id:int, load:float=0., reverse:bool=false) -> void:
	var total:int = rows.size()
	var stride:int = rows[0].size()
	var mark := Vector2(finish_id,load)
	for i in total:
		var points:PackedVector3Array = rows[i]
		var before:PackedVector3Array = rows[maxi(0,i-1)]
		var after:PackedVector3Array = rows[mini(total-1,i+1)]
		for j in stride:
			var tangent := points[mini(stride-1,j+1)]-points[maxi(0,j-1)]
			var n := tangent.cross(after[j]-before[j]).normalized()
			var k := _pos.size()
			_point(points[j],-n if reverse else n,mark)
			if i>0 and j>0:
				if reverse: _quad(k-1,k,k-stride,k-stride-1)
				else: _quad(k-stride-1,k-stride,k,k-1)

# An annular band with independently elliptical ends. The tangents are evaluated
# analytically, so specular lines run across the seam even at close inspection.
func band(z0:float, r0:float, z1:float, r1:float, finish_id:int, load:float=0.,
		sides:int=80, e0:Vector2=Vector2.ONE, e1:Vector2=Vector2.ONE) -> void:
	var mark := Vector2(finish_id,load)
	var start := _pos.size()
	for i in sides:
		var theta := TAU*i/sides
		var x := cos(theta)
		var y := sin(theta)
		var p := Vector3(x*e0.x*r0,y*e0.y*r0,z0)
		var q := Vector3(x*e1.x*r1,y*e1.y*r1,z1)
		_point(p,Vector3(-y*e0.x,x*e0.y,0.).cross(q-p).normalized(),mark)
		_point(q,Vector3(-y*e1.x,x*e1.y,0.).cross(q-p).normalized(),mark)
		var k := start+i*2
		var j := start+((i+1)%sides)*2
		_quad(k,j,j+1,k+1)

# Outer mating rings may follow the exit profile. Cylinders and the
# rotating assembly always keep their own circular cross sections.
var section := Vector2.ONE

func turn(points:Array, finish_id:int, load:float=0., sides:int=80) -> void:
	for i in range(1,points.size()):
		var p:Vector2 = points[i-1]
		var q:Vector2 = points[i]
		band(p.x,p.y,q.x,q.y,finish_id,load,sides,section,section)

# Raised land with bevels. The two exposed faces carry different finishes.
func land(z:float, r:float, width:float, rise:float, finish_id:int, load:float=0.,
		edge:int=HONED, sides:int=80) -> void:
	var bevel := minf(width*.24,absf(rise)*.72)
	band(z,r,z+bevel,r+rise,edge,load,sides,section,section)
	band(z+bevel,r+rise,z+width-bevel,r+rise,finish_id,load,sides,section,section)
	band(z+width-bevel,r+rise,z+width,r,edge,load,sides,section,section)

# Captive hinge pins, hydraulic rods and cooling passages, with the tangent
# axis chosen from the least-aligned component. Closed on both ends.
func pin(a:Vector3, b:Vector3, radius:float, finish_id:int, sides:int=12, load:float=0.) -> void:
	var axis := (b-a).normalized()
	var u := axis.cross(Vector3.UP if absf(axis.y)<.87 else Vector3.RIGHT).normalized()
	var v := axis.cross(u)
	var mark := Vector2(finish_id,load)
	var start := _pos.size()
	for i in sides:
		var theta := TAU*i/sides
		var radial := u*cos(theta)+v*sin(theta)
		var point := radial*radius
		_point(a+point,radial,mark)
		_point(b+point,radial,mark)
		_point(a+point,-axis,mark)
		_point(b+point,axis,mark)
		var k := start+i*4
		var j := start+((i+1)%sides)*4
		_quad(k,j,j+1,k+1)
		if i>0 and i<sides-1:
			_idx.append_array(PackedInt32Array([start+2,k+2,j+2, start+3,j+3,k+3]))

# An eight-corner planform extruded along local X, with a narrow milled rim.
# Used on the YZ tangent plane of the nozzle, local Y across, local Z aft.
func shoe(origin:Vector3, size:Vector3, bevel:float, finish_id:int, slope:float=0.,
		edge:int=HONED, load:float=0.) -> void:
	var s := size*.5
	var c := minf(bevel,minf(s.y,s.z)*.65)
	var f := minf(c*.35,s.x*.45)
	var rings := []
	for h in 3:
		var x:float = [-s.x,s.x-f,s.x][h]
		var y := s.y-(f if h==2 else 0.)
		var z := s.z-(f if h==2 else 0.)
		var row := PackedVector3Array()
		for q:Vector2 in [Vector2(-y+c,-z),Vector2(y-c,-z),Vector2(y,-z+c),
				Vector2(y,z-c),Vector2(y-c,z),Vector2(-y+c,z),Vector2(-y,z-c),Vector2(-y,-z+c)]:
			row.append(origin+Vector3(x+q.y*slope,q.x,q.y))
		rings.push_back(row)
	for h in 2:
		var lo:PackedVector3Array = rings[h]
		var hi:PackedVector3Array = rings[h+1]
		for i in 8:
			var j := (i+1)%8
			face(lo[i],lo[j],hi[j],hi[i],edge if h==1 else finish_id,load)
	for h in [0,2]:
		var row:PackedVector3Array = rings[h]
		for i in 3:
			if h==2: face(row[i],row[i+1],row[6-i],row[7-i],finish_id,load)
			else: face(row[7-i],row[6-i],row[i+1],row[i],finish_id,load)
