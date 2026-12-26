extends Node3D
## Airfields share a level survey in metres. +Z is the threshold end.
## Each shelter faces local +Z. Its inner sill is at Z = 0, floor Y = 0.

const ROOT := "res://airfields/land/"
const FABRIC := preload("res://airfields/land/fabric.gdshader")
const STONE := "res://career/stone/"
const QUARTER_TURN := PI * .5
const DOOR_PERIOD := 57.
const CARRIAGES := [&"InnerL", &"InnerR", &"OuterL", &"OuterR",
	&"StageAL", &"StageAR", &"StageBL", &"StageBR"]
const TRAVEL := [-1., 1., -.5, .5, -1. / 3., 1. / 3., -2. / 3., 2. / 3.]

class Bay:
	var pose: Transform3D
	var racks: Array[Node3D] = []
	var phase: float
	var travel: float
	var opening: float
	var occupied_until := -1.

var solids: Array = []
var stands: Array[Transform3D] = []
var _hangars: Array[Bay] = []
var _antennas: Array[Node3D] = []
var _finish := ShaderMaterial.new()
var _elapsed := 0.
var _reduced := false
var _winter := false

func build(region: int, economy: bool) -> void:
	_winter = region == 2
	_reduced = economy
	name = "FrostLine" if _winter else "RockNest"
	_finishes()

	var direction := -1. if _winter else 1.
	var facing := Basis(Vector3.UP, direction * QUARTER_TURN)
	var field_x := 124. if _winter else -120.
	var middle := 316. if _winter else 244.
	var spacing := 114. if _winter else 92.
	var axis := Transform3D(facing, Vector3(field_x, 0., middle))
	_install("PolarBerms" if _winter else "MesaButtes", axis)
	for i in 3:
		var z := middle + (1 - i) * spacing
		_shelter(Transform3D(facing, Vector3(field_x, 0., z)), i)

	var spots := [481., 371., 261., 147.] if _winter else [375., 284., 196., 110.]
	for z: float in spots:
		stands.append(Transform3D(facing.inverse(), Vector3(98. if _winter else -94., 0., z)))
	var tower_site := Vector3(-96., 0., 409.) if _winter else Vector3(96., 0., 330.)
	_tower(Transform3D(facing.inverse(), tower_site))
	if _winter:
		_station(Transform3D(Basis.IDENTITY, Vector3(-127., 0., -233.)))
	else:
		_tunnel(Transform3D(Basis.IDENTITY, Vector3(-116., 0., -122.)))
		# Four stone buttresses lock the three cut-and-cover bays together.
		for x: float in [-137., -46., 46., 137.]:
			_box(axis, Vector3(x, 16., -32.), Vector3(19., 32., 44.))

func _finishes() -> void:
	var bed := "dark_rock" if _winter else "cliff_side"
	var cap := "snow_field_aerial" if _winter else "dry_ground_rocks"
	_finish.shader = FABRIC
	_finish.set_shader_parameter("winter", _winter)
	_finish.set_shader_parameter("reduced", _reduced)
	_finish.set_shader_parameter("runoff", load(ROOT + "runoff.png"))
	_finish.set_shader_parameter("cast_scan", load("res://surface/hangar_concrete_floor_diff_2k.jpg"))
	_finish.set_shader_parameter("stone", load(STONE + bed + "_albedo.jpg"))
	_finish.set_shader_parameter("stone_bump", load(STONE + bed + "_normal.jpg"))
	_finish.set_shader_parameter("mantle", load(STONE + cap + "_albedo.jpg"))
	_finish.set_shader_parameter("mantle_bump", load(STONE + cap + "_normal.jpg"))

func _install(asset: String, frame: Transform3D, serial := -1) -> Node3D:
	var scene: PackedScene = load(ROOT + asset + ".glb")
	var node := scene.instantiate() as Node3D
	node.name = asset + ("%02d" % (serial + 1) if serial >= 0 else "")
	node.transform = frame
	add_child(node, true)
	# GLB instances share mesh buffers. Use imported screen-size LODs inside
	# each band and stop submitting entire fastener and frame groups at range.
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var part := String(mesh.name)
		mesh.material_override = _finish
		mesh.lod_bias = .55 if _reduced else 1.16
		var distance := 1740. if _reduced else 2950.
		if part.begins_with("Code"):
			mesh.visible = part == "Code%d" % serial
			distance = 380. if _reduced else 600.
		elif part == "Close":
			mesh.visible = not _reduced
			distance = 162.
		elif part == "Trim":
			distance = 348. if _reduced else 630.
		elif part.begins_with("Stage"):
			distance = 255. if _reduced else 422.
		elif part != "Mass":
			distance = 772. if _reduced else 1300.
		mesh.visibility_range_end = distance
		mesh.visibility_range_end_margin = minf(distance * .09, 48.)
		if part != "Mass" and (part != "Trim" or _reduced):
			if not part.begins_with("Inner") and not part.begins_with("Outer"):
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

func _box(frame: Transform3D, centre: Vector3, size: Vector3) -> void:
	solids.append([frame.translated_local(centre), size])

func _lamp(at: Vector3, radius: float, tint: Color) -> void:
	if _reduced:
		return
	var light := OmniLight3D.new()
	light.position = at
	light.omni_range = radius
	light.light_color = tint
	light.light_energy = 1.35
	light.light_specular = .33
	light.distance_fade_enabled = true
	light.distance_fade_begin = 135.
	light.distance_fade_length = 65.
	add_child(light)

func _shelter(pose: Transform3D, slot: int) -> void:
	var model := _install("PolarVault" if _winter else "MesaVault", pose, slot)
	var bay := Bay.new()
	bay.pose = pose.affine_inverse()
	bay.travel = 19.2 if _winter else 17.2
	bay.phase = 20. + slot * 19.
	for key: StringName in CARRIAGES:
		bay.racks.append(model.find_child(String(key), true, false) as Node3D)
	_hangars.append(bay)
	_move_bay(bay, _cycle(bay.phase))
	_lamp(pose * Vector3(0., 9., -10.), 22., Color("ffdfa8"))
	_lamp(pose * Vector3(-4., 10., -39.), 23., Color("ccdff4"))
	var clear := 20. if _winter else 18.
	var head := 12. if _winter else 11.5
	for s: float in [-1., 1.]:
		# The door throat has no solid across it. The mechanism runs out of
		# the opening before an aircraft reaches the apron approach line.
		_box(pose, Vector3(s * (clear + 5.), 5.76, -.44), Vector3(10., 11.52, 4.))
		_box(pose, Vector3(s * 30.83, 6.2, -28.), Vector3(16.9, 12.4, 52.))
		_box(pose, Vector3(s * 30.46, 16.23, -28.), Vector3(11.85, 7.67, 44.))
	_box(pose, Vector3(0., head + 3.01, -.31), Vector3(45., 6., 3.95))
	_box(pose, Vector3(0., 20., -27.2), Vector3(49., 8.6 if _winter else 11.7, 50.))
	_box(pose, Vector3(0., 4.68, -54.2), Vector3(48., 9.5, 2.55))
	_box(pose, Vector3(0., 13., -57.6), Vector3(52., 17., 11.))
	_box(pose, Vector3(0., 5.95, -65.), Vector3(55., 12., 14.))
	_box(pose, Vector3(0., 26.5 if _winter else 32., -29.4),
		Vector3(40.5, 4.6 if _winter else 13.4, 35.))
	_box(pose, Vector3(0., 9.96, -37.), Vector3(41., 1.33, 1.42))

func _radar(frame: Transform3D, pivot: Vector3, size := 1.) -> void:
	var head := _install("Azimuth", frame.translated_local(pivot).scaled_local(Vector3.ONE * size))
	_antennas.append(head)
	_box(frame, pivot + Vector3.UP * 3.14 * size, Vector3(6.8, 5.4, 6.8) * size)

func _tower(pose: Transform3D) -> void:
	_install("PolarTower" if _winter else "MesaTower", pose)
	var axis := Vector3(6.8, 0., -2.2) if _winter else Vector3(-7.75, 0., -1.5)
	var roof := 29.1 if _winter else 25.5
	_radar(pose, axis + Vector3.UP * (roof + 13.5))
	_box(pose, axis + Vector3.UP * roof * .5, Vector3(12., roof, 12.))
	_box(pose, axis + Vector3.UP * (roof + 6.), Vector3(16.7, 12., 16.7))
	if _winter:
		_box(pose, Vector3(-11.05, 4.3, .82), Vector3(16.3, 8.6, 21.56))
	else:
		_box(pose, Vector3(8.66, 4.3, 1.14), Vector3(20.62, 8.6, 16.98))

func _station(pose: Transform3D) -> void:
	_install("IceStation", pose)
	_radar(pose, Vector3(13., 51.086, -4.), 1.30)
	_box(pose, Vector3(0., 3., 0.), Vector3(98., 6., 98.))
	_box(pose, Vector3(0., 11.1, 0.), Vector3(76., 11., 71.))
	_box(pose, Vector3(0., 19.4, 0.), Vector3(59., 6.4, 49.))
	_box(pose, Vector3(-13., 30.3, -4.), Vector3(20.5, 15., 20.5))
	_box(pose, Vector3(-13., 39.5, -4.), Vector3(13., 6., 13.))
	_box(pose, Vector3(13., 36.3, -4.), Vector3(8., 27., 8.))
	_box(pose, Vector3(12., 25.7, 12.), Vector3(16., 6., 11.))

func _tunnel(pose: Transform3D) -> void:
	_install("Spur04", pose)
	# Successive shoulders follow both sides of the arch. Keep the straight
	# 49.6 x 20 m centre passage continuously open through all 194 m.
	for s: float in [-1., 1.]:
		_box(pose, Vector3(s * 30.4, 10.17, -97.), Vector3(11.2, 20.34, 194.))
		_box(pose, Vector3(s * 28.2, 22.3, -97.), Vector3(13.6, 3.92, 194.))
		_box(pose, Vector3(s * 22.5, 25.9, -97.), Vector3(17.5, 3.28, 194.))
		_box(pose, Vector3(s * 42., 10.7, -97.), Vector3(12.4, 21.4, 184.))
	_box(pose, Vector3(-54., 9.8, -97.), Vector3(19., 19.6, 180.))
	_box(pose, Vector3(0., 31.45, -97.), Vector3(54., 7.85, 194.))
	_box(pose, Vector3(-4., 38.26, -97.), Vector3(52., 6., 184.))
	_box(pose, Vector3(-7., 46., -91.), Vector3(40., 10., 151.))
	for z: float in [-12., -95., -182.]:
		_lamp(pose * Vector3(0., 21., z), 35., Color("ffdfb5"))

func _cycle(t: float) -> float:
	var phase := fposmod(t, DOOR_PERIOD)
	return smoothstep(0., 15., phase) * (1. - smoothstep(31., 46., phase))

func _move_bay(bay: Bay, opening: float) -> void:
	bay.opening = opening
	var travel := bay.travel * opening
	for index in bay.racks.size():
		bay.racks[index].position.x = travel * TRAVEL[index]

func advance(dt: float, _wind: Vector3, _thrust: float, jet: Vector3) -> void:
	_elapsed += dt
	_finish.set_shader_parameter("seconds", _elapsed)
	for i in _antennas.size():
		_antennas[i].rotate_y(dt * (.54 if i == 0 else -.36))
	for bay in _hangars:
		var local := bay.pose * jet
		var near := absf(local.x) < 36. and absf(local.y) < 23. and local.z > -64.
		if near and local.z < 153.:
			bay.occupied_until = _elapsed + 8.
		var priority := _elapsed < bay.occupied_until
		var drive := 1. if priority else _cycle(_elapsed + bay.phase)
		var opening := move_toward(bay.opening, drive, dt * (.31 if priority else .103))
		# The last safety interlock also handles high-speed approaches that
		# skip past the normal proximity detector in one physics tick.
		if near:
			opening = maxf(opening, 1. - smoothstep(18., 120., local.z))
		if not is_equal_approx(opening, bay.opening):
			_move_bay(bay, opening)
