extends SceneTree
## Standalone geometry check. Uses raw GLBs, without starting the game,
## the Godot import process, autoloads, renderer, or player profiles.

var sources: Array[PackedScene] = []
var failures := 0
var spins := 0
var max_error := 0.
var max_knee_error := 0.
var max_hook_error := 0.


func _init() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func scene(path: String, shell := false) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	state.set_handle_binary_image_mode(GLTFState.HANDLE_BINARY_IMAGE_MODE_EMBED_AS_UNCOMPRESSED)
	var flags := GLTFDocument.IMPORT_FLAG_DISCARD_MESHES_AND_MATERIALS if shell else GLTFDocument.IMPORT_FLAG_GENERATE_TANGENT_ARRAYS
	if doc.append_from_file(path, state, flags) != OK:
		printerr("Cannot load ", path)
		quit(1)
		return null
	return doc.generate_scene(state)


func source(path: String) -> void:
	var collection := scene(path)
	var pack := PackedScene.new()
	check(pack.pack(collection) == OK, "packing " + path)
	pack.take_over_path("res://airfields/gear/" + path.get_file())
	sources.append(pack)
	collection.free()


func floor_error(part: MeshInstance3D, xf: Transform3D, height: float) -> void:
	var mesh := part.mesh
	check(mesh.get_surface_count() == 1, "one surface " + part.name)
	var material := mesh.surface_get_material(0) as StandardMaterial3D
	check(material != null and material.normal_texture != null and material.albedo_texture != null
			and material.roughness_texture != null and material.ao_texture != null, "PBR maps " + part.name)
	var data := mesh.surface_get_arrays(0)
	var actual := INF
	for v in data[Mesh.ARRAY_VERTEX]:
		var y: float = xf.basis.x.y*v.x + xf.basis.y.y*v.y + xf.basis.z.y*v.z + xf.origin.y
		actual = minf(actual, y)
	var error := absf(actual + height)
	max_error = maxf(max_error, error)
	check(error < .00015, "ground %s: %.6f" % [part.name, error])


func inspect_pose(unit, frame: int) -> void:
	var main_r: float = unit.RADIUS[frame]
	check(unit.is_in_group("undercarriage"), "contact exclusion")
	for load_value in [0., .65, 1.]:
		var h: float = unit.HEIGHT[frame] + (.65 - load_value)*unit.TRAVEL[frame]
		unit.pose(1., load_value, 0., 0., 0., 0.)
		for strut in unit._struts:
			var station: Node3D = strut.wheel.get_parent()
			var transform: Transform3D = station.transform * strut.wheel.transform
			var x: float = .137 if strut.nose else unit.TRACK[frame]
			var z: float = unit.NOSE_Z[frame] if strut.nose else unit.MAIN_Z[frame]
			var r: float = unit.NOSE_RADIUS if strut.nose else main_r
			check(absf(absf(transform.origin.x)-x)<.00001 and absf(transform.origin.z-z)<.00001
					and absf(transform.origin.y+h-r)<.00001, "wheel centre " + station.name)
			floor_error(strut.wheel,transform,h)
			if strut.nose:
				floor_error(strut.twin,station.transform*strut.twin.transform,h)
	for j in range(21):
		var t := .05 * j
		unit.pose(t, t, t, t, t, 1.-2.*t)
		unit.hook(t)
		for strut in unit._struts:
			if t <= .15:
				for node in strut.moving:
					check(not node.visible, "stowed geometry " + node.name)
				check(strut.wheel.position.y > 0., "wheel folded into bay")
				continue
			var knee1: Vector3 = strut.upper.transform * Vector3(0.,0.,.397)
			var knee2: Vector3 = strut.lower.transform * Vector3(0.,0.,.397)
			var separation := knee1.distance_to(knee2)
			max_knee_error = maxf(max_knee_error, separation)
			check(separation < .00001, "scissor pin")
			var spacing: float = strut.drag.barrel.position.distance_to(strut.drag.rod.position) / strut.drag.length_scale
			check(spacing > .93 and spacing < 1.754, "drag link travel")
		var pull: float = unit._pull.barrel.position.distance_to(unit._pull.rod.position)
		var lift: float = unit._lift.barrel.position.distance_to(unit._lift.rod.position)
		check(pull>.4 and pull<.71 and lift>.59 and lift<1.10, "hook / brake actuator")
	var tip: Vector3 = unit._hook_shoe.get_parent().transform * unit._hook_shoe.position
	var wire_error := tip.distance_to(Vector3(0., -unit.HEIGHT[frame] + .04, 6.3))
	max_hook_error = maxf(max_hook_error, wire_error)
	check(wire_error < .00001, "wire contact")
	unit.pose(1., .65, 1., 0., 0., 0.)
	for strut in unit._struts:
		var r: float = unit.NOSE_RADIUS if strut.nose else main_r
		var angle := Vector3.UP.signed_angle_to(strut.wheel.basis.y, Vector3.RIGHT)
		check(absf(angle + main_r/r)<.00001, "forward roll")
		spins += 1
		if strut.nose:
			check(strut.wheel.basis.y.is_equal_approx(strut.twin.basis.y), "twin synchronization")
			spins += 1
	if frame == 0:
		check(unit._native.size()==2, "existing NF flap joints")
		for f in unit._native:
			var neutral := Basis(f.axis, .1)
			f.part.basis = neutral
			f.apply(1.)
			f.apply(1.)
			check(f.part.basis.is_equal_approx(Basis(f.axis, .59)), "NF aileron + flap")
			f.apply(0.)
			check(f.part.basis.is_equal_approx(neutral), "NF aileron recovery")
	else:
		check(unit._fowlers.size()==2*frame, "Fowler panel count")
		for f in unit._fowlers:
			check(f.wing != null, "wing reference")
			f.apply(1.)
			check(f.panel.position.y<-.08 and f.panel.position.z>.26, "Fowler track travel")


func _run() -> void:
	var converter := GLTFDocumentExtensionConvertImporterMesh.new()
	GLTFDocument.register_gltf_document_extension(converter)
	var path := OS.get_cmdline_user_args()[0].replace("\\","/")
	var game := path.get_base_dir().get_base_dir()
	for file in ["gear.glb","gear_lite.glb","parked.glb"]:
		source(path.path_join(file))
	var gear_type := load(path.path_join("gear.gd")) as GDScript
	for frame in range(3):
		var shell_file: String = ["Nightfalcon.glb","menu/KX27.glb","menu/VX09.glb"][frame]
		var ship := scene(game.path_join(shell_file),true)
		var unit = gear_type.new()
		ship.add_child(unit)
		for economy in [true,false]:
			unit.build(frame,economy)
			inspect_pose(unit,frame)
		unit.build_parked(frame)
		floor_error(unit._kit,unit._kit.transform,unit.HEIGHT[frame])
		ship.free()
	GLTFDocument.unregister_gltf_document_extension(converter)
	print("Frames 3 | rotating wheels ",spins," | max errors in metres: floor ",max_error,
			" knee ",max_knee_error," hook ",max_hook_error," | failures ",failures)
	quit(0 if failures==0 else 1)
