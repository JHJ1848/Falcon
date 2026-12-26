extends StaticBody3D
# Only create the local terrain patch and nearby solid pieces on impact.
# The scenery and collision triangles are generated from the same vertex buffer.
func setup(valley,at:Vector3):
	name="ImpactSite"
	collision_layer=2
	collision_mask=4
	for pair in valley.structures:
		var tr=pair[0]
		var dims=pair[1]
		var offset=tr.origin-at
		if offset.length()>minf(330.,.5*dims.length()+152.):continue
		var box=BoxShape3D.new()
		box.size=dims
		var collider=CollisionShape3D.new()
		collider.shape=box
		collider.transform=tr
		add_child(collider)
	var vertices=valley.ground
	var stride=valley.STRIP
	var triangles=PackedVector3Array()
	for row in range(0,vertices.size()-stride,stride):
		var z=vertices[row+stride/2].z
		if z>at.z+92. or z<at.z-230.:continue
		for k in range(row,row+stride-1):
			var a=vertices[k]
			if absf(a.x-at.x)>165.:continue
			var b=vertices[k+1]
			var c=vertices[k+stride]
			var d=vertices[k+stride+1]
			triangles.append(a)
			triangles.append(c)
			triangles.append(b)
			triangles.append(b)
			triangles.append(c)
			triangles.append(d)
	if not triangles.is_empty():
		var ground=ConcavePolygonShape3D.new()
		ground.backface_collision=true
		ground.set_faces(triangles)
		var shape=CollisionShape3D.new()
		shape.shape=ground
		add_child(shape)
