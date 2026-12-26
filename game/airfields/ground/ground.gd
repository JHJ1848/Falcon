extends Node3D
# The centre of the load-bearing runway is the local datum. All CAD sections
# and obstacle extents refer to the same datum, in metres, with 36 facing -Z.
const KIT := preload("res://airfields/ground/apron.glb")
const PAVING := preload("res://airfields/ground/paving.gdshader")
const SERVICE := preload("res://airfields/ground/equipment.gdshader")
const CONCRETE := preload("res://surface/hangar_concrete_floor_diff_2k.jpg")
const CIRCUIT_RADIUS := 7.5
const ROAD_CENTRE := 43.0
const TYRE := .626

var solids: Array = []
var stands: Array[Transform3D] = [] # The hangar plan supplies the aircraft slots.
var traffic: Array = []

class Patrol:
	var root: Node3D
	var tyres: MultiMesh
	var distant_tyres: MultiMesh
	var radius: float
	var track: float
	var axles: PackedFloat32Array
	var chainage: float
	var turn: float
	var index: int

var _catalog: Dictionary[String, Mesh] = {}
var _surface := ShaderMaterial.new()
var _equipment := ShaderMaterial.new()
var _cones: Array[MeshInstance3D] = []
var _traffic: Array[Patrol] = []
var _ice: bool
var _economy: bool
var _apron: float
var _tower: float
var _half: float
var _time := 0.0
var _datum := Transform3D.IDENTITY

func build(region: int, economy: bool) -> void:
	_ice = region == 2
	_economy = economy
	_half = 600.0 if _ice else 500.0
	_apron = 1.0 if _ice else -1.0
	_tower = -_apron
	var kit := KIT.instantiate()
	for part: MeshInstance3D in kit.find_children("*", "MeshInstance3D", true, false):
		_catalog[part.name] = part.mesh
	kit.free()
	_surface.shader = PAVING
	_equipment.shader = SERVICE
	_surface.set_shader_parameter("concrete", CONCRETE)
	_equipment.set_shader_parameter("grain", CONCRETE)
	var path := "res://career/stone/" + ("snow_field_aerial" if _ice else "dry_ground_rocks")
	var sediment: Texture2D = load(path + "_albedo.jpg")
	var relief: Texture2D = load(path + "_normal.jpg")
	for mat in [_surface, _equipment]:
		mat.set_shader_parameter("half_length", _half)
		mat.set_shader_parameter("winter", _ice)
		mat.set_shader_parameter("economy", _economy)
		mat.set_shader_parameter("sediment", sediment)
		mat.set_shader_parameter("relief", relief)
	_survey()
	_roadbed()
	_lighting()
	_service()
	_drift()
	_vehicle("Tender", Transform3D.IDENTITY, 71.0)
	_vehicle("Tug", Transform3D.IDENTITY, 4.0 * _half - 284.0 + TAU * CIRCUIT_RADIUS - 179.0)
	advance(.0, Vector3(-5.2, .14, -3.8) if _ice else Vector3(2.3, .1, -2.6), .0, Vector3.ZERO)

func _survey() -> void:
	_datum = global_transform
	var inverse := _datum.affine_inverse()
	_surface.set_shader_parameter("site_from_world", inverse)
	_equipment.set_shader_parameter("site_from_world", inverse)

func _pose(x: float, z: float, yaw := 0.0, y := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z))

func _obstacle(space: Transform3D, size: Vector3, offset := Vector3.ZERO) -> void:
	solids.append([space.translated_local(offset + Vector3.UP * size.y * .5), size])

# Batch identical parts, with hand-picked exterior shells beyond the switch
# distance. The GLB importer additionally provides index-buffer LODs.
func _batch(id: String, poses: Array, limit := 0.0, shadows := true,
		parent: Node3D = self, start := 0.0) -> MultiMesh:
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.mesh = _catalog[id]
	mesh.instance_count = poses.size()
	for i in poses.size():
		mesh.set_instance_transform(i, poses[i])
	var group := MultiMeshInstance3D.new()
	group.name = id
	group.multimesh = mesh
	group.material_override = _surface if id in ["Pavement", "RedDeck", "IceDeck"] else _equipment
	group.visibility_range_begin = start
	group.visibility_range_end = limit
	if not shadows:
		group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(group)
	return mesh

func _lod(id: String, poses: Array, cutoff: float, reach: float, parent: Node3D = self) -> void:
	var split := cutoff * (.61 if _economy else 1.0)
	_batch(id, poses, split, true, parent)
	_batch(id + "Far", poses, reach, false, parent, split)

func _roadbed() -> void:
	_batch("IceDeck" if _ice else "RedDeck", [Transform3D.IDENTITY], 0.0, false)
	# Segmenting each drain run lets Godot cull the individual grate bars.
	# The structural troughs and lip beneath them remain at every distance.
	var slabs: Array[Transform3D] = []
	for from_z in range(-int(_half), int(_half), 100):
		var grates: Array[Transform3D] = []
		for i in 10:
			slabs.append(_pose(0.0, from_z + 5.0 + i * 10.0))
		for side in [-26.885, 26.885]:
			for i in 50:
				grates.append(_pose(side, from_z + 1.0 + i * 2.0))
		_batch("Grate", grates, 87.0 if _economy else 141.0, false)
	_batch("Pavement", slabs, 0.0, false)

func _lighting() -> void:
	var row: Array[Transform3D] = []
	var edges: Array[Transform3D] = []
	var thresholds: Array[Transform3D] = []
	var racks: Array[Transform3D] = []
	var slope: Array[Transform3D] = []
	var taxi: Array[Transform3D] = []
	for z in range(10 - int(_half), int(_half), 20):
		var d := _half - absf(z)
		if absf(d - (109.5 if z > 0 else 53.5)) > 11.5:
			row.append(_pose(.0, z))
		for side in [-1.0, 1.0]:
			edges.append(_pose(side * 23.72, z, 0.0, -.009))
	for end: float in [-1.0, 1.0]:
		var yaw := PI if end < 0.0 else 0.0
		for x in range(-21, 22, 3):
			thresholds.append(_pose(x, end * (_half - 1.86), yaw))
		for i in 6:
			var rack := _pose(.0, end * (_half + 9.0 + i * 15.0), yaw, -.09)
			racks.append(rack)
			_obstacle(rack, Vector3(9.3, .96, .43))
		for i in 4:
			slope.append(_pose(_apron * (31.2 + i * 1.9), end * (_half - 175.0), yaw, -.089))
	for z in range(149 if _ice else 115, int(_half) - 92, 22):
		taxi.append(_pose(_apron * 39.43, z))
	for z: float in ([100.0, 545.0] if _ice else [66.0, 445.0]):
		var s := signf(z - _half * .5)
		for i in 4:
			taxi.append(_pose(_apron * (31.0 + 9.6 * i), z + s * (13.0 - i * i * .81)))
	_batch("Can", row, 1120., false)
	_batch("EdgeCan", edges, 1350., false)
	_batch("TaxiLight", taxi, 710., false)
	_batch("Threshold", thresholds, 1750., false)
	_batch("Rack", racks, 1860., true)
	_batch("Papi", slope, 1830., true)
	var code := "SignK" if _ice else "SignA"
	for i in 2:
		var z := _half - 90.0 if i == 0 else (132.0 if _ice else 98.0)
		var sign_pose := _pose(33.7 * _apron, z, -_apron * (1.1 if i == 0 else PI - 1.1), -.08)
		_batch(code + str(i + 1), [sign_pose], 570.)
		_obstacle(sign_pose, Vector3(3.8, 1.4, .48))
	for base: Transform3D in [_pose(33.4 * _apron, _half - 116.0, .0, -.078),
			_pose(59.4 * _tower, -_half + 113.0, .0, -.078)]:
		_batch("Mast", [base], 880.)
		_obstacle(base, Vector3(.53, 7.96, .53))
		var cone := MeshInstance3D.new()
		cone.name = "WindSleeve"
		cone.mesh = _catalog["Sock"]
		cone.material_override = _equipment
		cone.extra_cull_margin = 4.3
		cone.position = base.origin + Vector3.UP * 7.5
		cone.visibility_range_end = 780.
		add_child(cone)
		_cones.append(cone)

func _service() -> void:
	# All collection, return and delivery pipes meet in the same frame.
	var frame := _pose(_tower * 136.0, 146.0, PI if _ice else .0)
	var tanks: Array[Transform3D] = []
	for z: float in [-32.0, 0.0, 32.0]:
		var vessel := frame * _pose(.0, z)
		tanks.append(vessel)
		_obstacle(vessel, Vector3(15.94, 11.1, 15.94))
		_obstacle(vessel, Vector3(5.0, 2.1, 5.0), Vector3.UP * 11.1)
		_obstacle(vessel, Vector3(7.0, 2.38, 2.5), Vector3(-12.35, .0, .1))
	for side: float in [-1.0, 1.0]:
		_obstacle(frame * _pose(side * 12.22, .0), Vector3(.58, 1.07, 99.64))
		_obstacle(frame * _pose(.0, side * 49.58), Vector3(24.0, 1.07, .62))
	_obstacle(frame * _pose(-16.0, .0), Vector3(1.27, 2.46, 85.9))
	var pump := frame * _pose(-29.05, -2.293)
	_obstacle(pump, Vector3(5.67, 4.14, 7.76))
	_obstacle(frame * _pose(-21.3, -2.293), Vector3(10.6, 1.02, 1.9))
	_lod("Tank", tanks, 350., 1920.)
	_lod("Bund", [frame], 310., 1420.)
	_lod("Pump", [pump], 205., 870.)
	var plant: Array[Transform3D] = []
	var guards: Array[Transform3D] = []
	for z: float in [94., 103., 112., 181.]:
		var unit := _pose(95.0 * _tower, z, PI if _ice else .0)
		plant.append(unit)
		_obstacle(unit, Vector3(3.0, 3.85, 6.2))
		for side: float in [-1., 1.]:
			guards.append(unit * _pose(-2.5, side * 2.8))
	for x: float in [71., 79.]:
		for z: float in [67., 83., 212., 228.]:
			guards.append(_pose(x * _tower, z))
	for z: float in ([501., 244.] if _ice else [396., 211.]):
		var unit := _pose(81.0 * _apron, z, PI * .5 * _apron)
		plant.append(unit)
		_obstacle(unit, Vector3(3.0, 3.85, 6.2))
	_lod("Power", plant, 260., 740.)
	_batch("Post", guards, 312.)
	var lights: Array[Transform3D] = [
		_pose(74.6 * _tower, 49., _tower * .81),
		_pose(74.6 * _tower, 246., _tower * 2.47),
		_pose(77.0 * _apron, 112. if _ice else 79., _apron * .39),
		_pose(76.5 * _apron, _half - 63., _apron * 2.81),
		_pose(113.0 * _apron, _half - 69., -_apron * 2.44)]
	for lamp in lights:
		_obstacle(lamp, Vector3(.73, 14.84, .73))
		_obstacle(lamp, Vector3(4.2, 1.1, 1.12), Vector3.UP * 13.72)
		if not _economy:
			var face := Transform3D(Basis.looking_at(Vector3(.0, -.41, .91)), Vector3(.0, 14.44, .34))
			_spot(self, lamp * face, 56., 35., 9.7)
	_lod("Flood", lights, 440., 1250.)
	_vehicle("Tug", _pose(78.6 * _apron, 353. if _ice else 266., PI * .5 * _apron))
	if _ice:
		_vehicle("Sprayer", _pose(78.0, 403., PI * .5))
		_vehicle("Sprayer", _pose(-86.0, 197., PI))
	else:
		_vehicle("Tender", _pose(83.0, 187., -.21))

func _spot(parent: Node3D, pose: Transform3D, reach: float, cone: float, intensity: float) -> void:
	var beam := SpotLight3D.new()
	beam.transform = pose
	beam.light_color = Color("ffeac3")
	beam.light_energy = intensity
	beam.light_specular = .64
	beam.spot_range = reach
	beam.spot_angle = cone
	beam.spot_attenuation = .82
	beam.distance_fade_enabled = true
	beam.distance_fade_begin = 2.6 * reach
	beam.distance_fade_length = 1.15 * reach
	parent.add_child(beam)

func _drift() -> void:
	# Loose shoulder deposits sit on the graded ground, with breaks at
	# crossings and service entrances. Seeds are independent of game RNG.
	var rng := RandomNumberGenerator.new()
	rng.seed = 37011 if _ice else 16217
	var banks := [[], []]
	for side: float in [-1., 1.]:
		var z := -_half
		while z < _half - 7.0:
			z += rng.randf_range(8., 13.) if _ice else rng.randf_range(16., 28.)
			if side == _apron:
				var exit := 100.0 if _ice else 66.0
				if absf(z - exit) < 27.0 or absf(z - _half + 55.0) < 28.0:
					continue
				if absf(absf(z) - (_half - 175.0)) < 8.0:
					continue
			var width := rng.randf_range(.40, .61) if side == _tower else rng.randf_range(.72, 1.22)
			var height := rng.randf_range(.51, 1.11) if _ice else rng.randf_range(.25, .48)
			var size := Vector3(width, height, rng.randf_range(.66, 1.39))
			var space := _pose(side * rng.randf_range(28.61, 29.01), z, rng.randf_range(-.066, .066), -.081)
			banks[rng.randi_range(0, 1)].append(space.scaled_local(size))
	for i in 2:
		for z in range(54, 254, 19):
			var space := _pose(_tower * (159.6 + i * 2.3), z, rng.randf_range(-.13, .13), -.08)
			banks[i].append(space.scaled_local(Vector3(1.5, 1.49 if _ice else .83, 1.83)))
		_batch("Drift" if i == 0 else "DriftB", banks[i], 1030. if _economy else 1550.)

func _vehicle(id: String, pose: Transform3D, station := -1.0) -> void:
	var car := Patrol.new()
	car.root = Node3D.new()
	car.root.name = id + ("Patrol" if station >= .0 else "Standby")
	car.root.transform = pose
	add_child(car.root)
	var box: Vector3
	match id:
		"Tender":
			car.axles = PackedFloat32Array([-3.14, 1.54, 3.31])
			car.radius = TYRE
			car.track = 1.27
			box = Vector3(3.12, 3.24, 10.48)
		"Tug":
			car.axles = PackedFloat32Array([-1.33, 1.38])
			car.radius = .406
			car.track = .986
			box = Vector3(2.42, 2.47, 5.07)
		"Sprayer":
			car.axles = PackedFloat32Array([-2.65, 2.47])
			car.radius = .531
			car.track = 1.122
			box = Vector3(2.66, 3.19, 8.18)
			# Segments on the raised boom, clear space below the basket.
			var arm := pose * _pose(.0, 2.76, .0, 6.72)
			arm.basis *= Basis(Vector3.RIGHT, deg_to_rad(-42.0))
			solids.append([arm, Vector3(1.2, 1.1, 9.03)])
			_obstacle(pose, Vector3(1.8, 1.42, 1.75), Vector3(0., 9.66, 6.58))
	_lod(id, [Transform3D.IDENTITY], 198., 772., car.root)
	var hub: Array[Transform3D] = []
	for axis in car.axles:
		for side in [-1.0, 1.0]:
			hub.append(_pose(car.track * side, axis, PI if side < 0.0 else 0.0, car.radius)
				.scaled_local(Vector3.ONE * (car.radius / TYRE)))
	var split := 74.0 if _economy else 129.0
	car.tyres = _batch("Wheel", hub, split, true, car.root)
	car.distant_tyres = _batch("WheelFar", hub, 772., false, car.root, split)
	if station < .0:
		_obstacle(pose, box)
		return
	if not _economy:
		var nose := Vector3(.0, 1.64, -5.01) if id == "Tender" else Vector3(.0, .76, -2.46)
		var lens := Transform3D(Basis.looking_at(Vector3(.0, -.11, -1.0)), nose)
		_spot(car.root, lens, 25.0, 29., 4.25)
	car.index = traffic.size()
	traffic.append([pose, box])
	car.chainage = station
	_traffic.append(car)

func mobile_bodies() -> Array:
	var result := []
	for car in _traffic:
		var size: Vector3 = traffic[car.index][1]
		result.append([car.root, size, Vector3.UP * size.y * .5])
	return result

func _drive(car: Patrol, dt: float) -> void:
	# Closed racetrack, driven by distance, with matched tangent and slower
	# turns. Both drivers share the speed law, maintaining their separation.
	var south := _half - 50.0
	var north := -_half + 92.0
	var straight := south - north
	var leg := straight + PI * CIRCUIT_RADIUS
	var d := fmod(car.chainage, leg)
	var speed := lerpf(3.79, 9.18, smoothstep(.0, 22.0, minf(d, straight - d)))
	var step_m := speed * dt
	car.chainage = fmod(car.chainage + step_m, 2.0 * leg)
	d = fmod(car.chainage, leg)
	var direction := 1.0 if car.chainage < leg else -1.0
	var turn := maxf(.0, d - straight) / CIRCUIT_RADIUS
	var x := ROAD_CENTRE - direction * CIRCUIT_RADIUS * cos(turn)
	var z := south - minf(d, straight) if direction > .0 else north + minf(d, straight)
	z -= direction * CIRCUIT_RADIUS * sin(turn)
	var yaw := -_tower * (turn + (PI if direction < .0 else .0))
	var pose := _pose(x * _tower, z, yaw)
	car.root.transform = pose
	traffic[car.index][0] = pose.translated_local(Vector3.UP * traffic[car.index][1].y * .5)
	car.turn = fmod(car.turn - step_m / car.radius, TAU)
	var roll := Basis(Vector3.RIGHT, car.turn)
	var steer := -.524 * _tower * (1.0 - smoothstep(.0, 3.0, minf(d, straight - d)))
	var index := 0
	for axle in car.axles:
		for side: float in [-1.0, 1.0]:
			var front := steer if axle < .0 else .0
			var wheel := Basis(Vector3.UP, front) * roll * Basis(Vector3.UP, PI if side < .0 else .0)
			var hub := Transform3D(wheel.scaled(Vector3.ONE * (car.radius / TYRE)),
				Vector3(side * car.track, car.radius, axle))
			car.tyres.set_instance_transform(index, hub)
			car.distant_tyres.set_instance_transform(index, hub)
			index += 1

func advance(dt: float, wind: Vector3, thrust: float, jet: Vector3) -> void:
	if global_transform != _datum:
		_survey()
	_time = fmod(_time + dt, 3600.0)
	_equipment.set_shader_parameter("phase", _time)
	var breeze := Vector2(wind.x, wind.z)
	for cone in _cones:
		var offset := cone.position - jet
		var wash := thrust * (1.0 - smoothstep(0., 76., offset.length())) * 6.0
		var flow := breeze + Vector2(offset.x, offset.z).normalized() * wash
		cone.set_instance_shader_parameter("wind_speed", flow.length())
		if flow.length_squared() > .01:
			var heading := atan2(-flow.y, flow.x) + .052 * sin(_time * 1.73 + cone.position.z)
			cone.rotation.y = lerp_angle(cone.rotation.y, heading, 1.0 - exp(-dt * 3.9)) if dt > .0 else heading
	for car in _traffic:
		_drive(car, dt)
