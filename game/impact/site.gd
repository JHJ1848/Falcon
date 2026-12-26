extends StaticBody3D
# Spread the collision patch over the approach. Use the actual terrain grid,
# with the long half of the patch along the incoming velocity (also in a turn).
var _first:=0
var _end:=0
var _strip:=0
var _verts:=PackedVector3Array()
var _low:=0.
var _high:=0.

func setup(valley,at:Vector3,ahead:Vector3):
	name="ImpactSite"
	collision_layer=2
	collision_mask=4
	_low=minf(at.x,ahead.x)-94.
	_high=maxf(at.x,ahead.x)+94.
	_verts=valley.ground
	_strip=valley.STRIP
	_first=0
	_end=_verts.size()-_strip
	while _first<_end and _verts[_first+_strip+_strip/2].z>maxf(at.z,ahead.z)+94.:_first+=_strip
	while _end>_first and _verts[_end-_strip+_strip/2].z<minf(at.z,ahead.z)-94.:_end-=_strip
	for pair in valley.structures:
		var tr=pair[0]
		var dims=pair[1]
		var near:=Geometry3D.get_closest_point_to_segment(tr.origin,at,ahead)
		if near.distance_to(tr.origin)>.5*dims.length()+96.:continue
		var box=BoxShape3D.new()
		box.size=dims
		var collider=CollisionShape3D.new()
		collider.shape=box
		collider.transform=tr
		add_child(collider)

func prepare(finish:bool):
	if _first>=_end:return
	var limit:=_end if finish else mini(_end,_first+_strip*8)
	var triangles=PackedVector3Array()
	for row in range(_first,limit,_strip):
		for k in range(row,row+_strip-1):
			var a=_verts[k]
			var b=_verts[k+1]
			var c=_verts[k+_strip]
			var d=_verts[k+_strip+1]
			if maxf(b.x,d.x)<_low:continue
			if minf(a.x,c.x)>_high:break
			triangles.append(a)
			triangles.append(c)
			triangles.append(b)
			triangles.append(b)
			triangles.append(c)
			triangles.append(d)
	_first=limit
	if not triangles.is_empty():
		var ground=ConcavePolygonShape3D.new()
		ground.backface_collision=true
		ground.set_faces(triangles)
		var shape=CollisionShape3D.new()
		shape.shape=ground
		add_child(shape)
