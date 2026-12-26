extends Node3D
# Static waterline strips; geometry is built once, not a per-frame depth pass.
# Keep collision and free-flight indexing independent of the wet edge.
const WIDTH=392.
var groups={}
var faces={}
var mat:ShaderMaterial
var economy:bool
var observed:Node3D

func attach(level):
	observed=level
	economy=level.economy
	mat=ShaderMaterial.new()
	mat.shader=preload("res://career/scenery/waterline.gdshader")
	mat.set_shader_parameter("waves",level.water.get_shader_parameter("waves"))
	mat.set_shader_parameter("economy",economy)
	level.add_child(self)
	# The bridge and the three tiers of scanned cliffs are added by the caller
	# immediately after Stations. Gather their final transforms once, at idle.
	call_deferred("_finish")

func round_body(at:Vector3,radius:float,width:float):
	if absf(at.y)>.2:return
	var points=PackedVector2Array()
	var count=12 if economy else 20
	for j in count:
		points.append(Vector2(at.x,at.z)+Vector2.from_angle(TAU*j/count)*radius)
	_emit(points,width)

func pier(origin:Vector3,axis:Basis,dims:Vector2):
	var corners=PackedVector2Array()
	for point in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
		var q=point*dims*.5
		var p=origin+axis*Vector3(q.x,0.,q.y)
		corners.append(Vector2(p.x,p.z))
	_emit(corners,clampf(dims.x*.49,1.71,5.55))

func vessel(pose:Transform3D,sections:Array):
	var rim=PackedVector2Array()
	# Interpolate the submerged chine and the first red strake at y=0.
	var ratio=lerpf(.85,.94,.2/.97)
	for q in sections:
		for s in [-1.,1.]:
			var p=pose*Vector3(q[1]*ratio*s,0.,q[0])
			if s<0.:rim.append(Vector2(p.x,p.z))
			else:rim.insert(0,Vector2(p.x,p.z))
	_emit(rim,4.72)

func reef(mesh:Mesh,pose:Transform3D):
	# Cut the coarse silhouette against the actual plane. The low tier contains
	# 220-720 triangles; it is used once for all visual distances.
	if not faces.has(mesh):faces[mesh]=mesh.get_faces()
	var vertices:PackedVector3Array=faces[mesh]
	var cut=PackedVector2Array()
	var row=pose.basis.transposed().y
	var altitude=-pose.origin.y
	for i in range(0,vertices.size(),3):
		var a=vertices[i]
		var b=vertices[i+1]
		var c=vertices[i+2]
		var h0=row.dot(a)
		var h1=row.dot(b)
		var h2=row.dot(c)
		if minf(h0,minf(h1,h2))>altitude or maxf(h0,maxf(h1,h2))<altitude:continue
		if (h0<altitude)!=(h1<altitude):
			var p=pose*a.lerp(b,(altitude-h0)/(h1-h0))
			cut.append(Vector2(p.x,p.z))
		if (h1<altitude)!=(h2<altitude):
			var p=pose*b.lerp(c,(altitude-h1)/(h2-h1))
			cut.append(Vector2(p.x,p.z))
		if (h2<altitude)!=(h0<altitude):
			var p=pose*c.lerp(a,(altitude-h2)/(h0-h2))
			cut.append(Vector2(p.x,p.z))
	if cut.size()<3:return
	var outline=Geometry2D.convex_hull(cut)
	if outline.size()<4:return
	outline.resize(outline.size()-1)
	var size=pose.basis.get_scale().length()
	_emit(outline,clampf(size*.172,1.7,6.75))

func _emit(rim:PackedVector2Array,span:float):
	var center=Vector2.ZERO
	for p in rim:center+=p
	center/=rim.size()
	var key=Vector2i(floori(center.x/WIDTH),floori(center.y/WIDTH))
	if not groups.has(key):
		var tool=SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		groups[key]=tool
	var tool:SurfaceTool=groups[key]
	var outs=PackedVector2Array()
	var n=rim.size()
	for i in n:
		var a=(rim[i]-rim[(i+n-1)%n]).normalized()
		var b=(rim[(i+1)%n]-rim[i]).normalized()
		var normal=(a+b).normalized().orthogonal()
		if normal.dot(rim[i]-center)<0.:normal=-normal
		outs.append(normal)
	# Distance from the hard edge and seaward normal are interpolated across
	# the apron, giving each hull side its own breaking angle.
	for i in n:
		var j=(i+1)%n
		for k in [0,1,2,2,1,3]:
			var idx=j if k%2==1 else i
			var outward=outs[idx]
			var downstream=maxf(0.,outward.dot(Vector2(.79,-.613)))
			var d=-.22 if k<2 else span*(1.48+downstream*2.16)
			var p=rim[idx]+outward*d
			tool.set_uv(Vector2(d,span))
			tool.set_uv2(outward)
			tool.set_normal(Vector3.UP)
			tool.add_vertex(Vector3(p.x,.016,p.y))

func _finish():
	if not is_inside_tree():return
	for node in observed.get_children():
		if not node is MultiMeshInstance3D:continue
		var batch:MultiMesh=node.multimesh
		if not batch or not batch.use_custom_data:continue
		if not node.material_override is ShaderMaterial or node.material_override.shader!=preload("res://career/escarpment/scan.gdshader"):continue
		# Only the last (low-poly) tier has its visibility cap above the first
		# two tiers and casts no directional shadows at full quality.
		if node.visibility_range_begin==0.:continue
		if not economy and node.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:continue
		for i in batch.instance_count:
			var tr=batch.get_instance_transform(i)
			if tr.origin.y>=-.01 or tr.origin.y+tr.basis.y.y<.16:continue
			if economy and tr.basis.x.length()<17.:continue
			reef(batch.mesh,tr)
	for key in groups:
		var patch=MeshInstance3D.new()
		patch.mesh=groups[key].commit()
		patch.material_override=mat
		patch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		patch.visibility_range_end=1020. if economy else 1610.
		add_child(patch)
	groups.clear()
	faces.clear()
