extends SceneTree
## Regenerate after replacing any airframe GLB. Only the edited preview surfaces
## are stored, with source indices rather than duplicate paints and textures.
func _initialize():
	call_deferred("_run")

func _run():
	var profile=root.get_node("Profile")
	if not profile.isolated:
		quit(2)
		return
	var finish=load("res://menu/hangar/finish.gd")
	var shell=load("res://menu/hangar/avionics_shell.gd")
	var errors:=0
	for frame in 3:
		var ship:Node3D=load(profile.AIRFRAMES[frame]).instantiate()
		var original:={}
		for part:MeshInstance3D in ship.find_children("SM_*","MeshInstance3D",true,false):
			original[part.name]=part.mesh
			if part.name.begins_with("SM_Cowling"):finish._bare_deck(part,1)
			elif part.name=="SM_Spine":finish._bare_deck(part,3)
		shell.prepare(ship,frame)
		var data:=Resource.new()
		for part:MeshInstance3D in ship.find_children("SM_*","MeshInstance3D",true,false):
			var mesh:=part.mesh
			var stock:Mesh=original[part.name]
			if mesh==stock:continue
			var index:=PackedInt32Array()
			var source:=0
			for i in mesh.get_surface_count():
				while source<stock.get_surface_count() and stock.surface_get_material(source)!=mesh.surface_get_material(i):
					source+=1
				if source>=stock.get_surface_count():
					push_error("Cannot map "+str(part.name))
					quit(1)
					return
				index.append(source)
				source+=1
				mesh.surface_set_material(i,null)
			mesh.set_meta("source_layers",index)
			data.set_meta(part.name,mesh)
		var path:="res://menu/hangar/shell_%d.res"%frame
		if "--write" in OS.get_cmdline_user_args():
			if ResourceSaver.save(data,path,ResourceSaver.FLAG_COMPRESS)!=OK:errors+=1
		var baked:Resource=ResourceLoader.load(path,"",ResourceLoader.CACHE_MODE_IGNORE)
		for id in data.get_meta_list():
			var cut:Mesh=data.get_meta(id)
			var stored:Mesh=baked.get_meta(id)
			if stored.get_meta("source_layers")!=cut.get_meta("source_layers"):errors+=1
			for i in cut.get_surface_count():
				if cut.surface_get_arrays(i)!=stored.surface_get_arrays(i):errors+=1
		print(path," / ",data.get_meta_list()," / ",FileAccess.get_size(path))
		ship.free()
	print("PREVIEW SURFACES / ",errors," mismatches")
	quit(1 if errors else 0)
