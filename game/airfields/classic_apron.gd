extends RefCounted
# Extend the old quarry's first surveyed cross-section to the land base.
# The transition follows the measured canyon lip, including its irregular Z.
static func extend(terrain,shader:Material,vertices:PackedVector3Array,cols:int):
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var strips:=170
	for j in strips+1:
		var dz:=13.*j
		for i in cols:
			var first:=vertices[i]
			var x:=absf(first.x)
			var z:=first.z+dz
			var cut:=1.-smoothstep(215.,424.,x)
			cut*=1.-smoothstep(1570.,1820.,z)
			var noise:=sin(x*.021+z*.011)*15.+cos(z*.043-x*.031)*5.
			var height:=lerpf(first.y,first.y*.58+noise+68.,smoothstep(0.,830.,dz))
			height=lerpf(height,.365,cut*smoothstep(0.,32.,dz))
			st.set_color(Color(.72,.61,.47,1.))
			st.add_vertex(Vector3(first.x,height,z))
	for j in strips:
		for i in cols-1:
			var a:=j*cols+i
			for k in [a,a+1,a+cols,a+cols,a+1,a+cols+1]:st.add_index(k)
	st.generate_normals()
	var bank:=MeshInstance3D.new()
	bank.mesh=st.commit()
	bank.material_override=shader
	bank.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	terrain.add_child(bank)
