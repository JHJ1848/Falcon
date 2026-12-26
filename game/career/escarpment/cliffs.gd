extends RefCounted

const Course = preload("res://course.gd")
const SCAN = preload("res://career/escarpment/scan.gdshader")
const BLUFF = 0
const RIDGE = 1
const CRAG = 2
const NAMES = ["bluff", "ridge", "crag"]
const INVERSE_MEAN = [13.0, 9.05, 7.62]
const TILE := 274.0
const CLEARANCE := [76.0, 112.0, 76.0]

var terrain
var region: int
var economy: bool
var rng := RandomNumberGenerator.new()
var assets := []
var paints := []
var groups := {}
var excluded := {}

static func populate(level) -> void:
	var builder := new()
	builder._build(level)

func _build(level) -> void:
	terrain = level
	region = terrain.region
	economy = terrain.economy
	rng.seed = Course.stage.seed + 941713
	# A small spatial index for the towers, hulls and structures placed earlier.
	for item in terrain.structures:
		var at: Vector3 = item[0].origin
		var size: Vector3 = item[1]
		var radius := Vector2(size.x, size.z).length() * 0.5 + 5.0
		if region == 0 and size.y > 60.0:
			radius = 54.0
		var bucket := floori(-at.z / TILE)
		if not excluded.has(bucket):
			excluded[bucket] = []
		excluded[bucket].append(Vector3(at.x, radius, at.z))
	for model in 3:
		var asset := load("res://career/escarpment/" + NAMES[model] + ".res")
		var mat := ShaderMaterial.new()
		mat.shader = SCAN
		mat.set_shader_parameter("atlas", asset.get_meta("albedo"))
		mat.set_shader_parameter("stone_data", asset.get_meta("pbr"))
		mat.set_shader_parameter("inverse_mean", INVERSE_MEAN[model])
		mat.set_shader_parameter("strata", terrain.rock.get_shader_parameter("rock"))
		mat.set_shader_parameter("cover", terrain.rock.get_shader_parameter("floor_map"))
		mat.set_shader_parameter("region", region)
		mat.set_shader_parameter("economy", economy)
		assets.append(asset.get_meta("levels"))
		paints.append(mat)
	for s in [-1.0, 1.0]:
		var d := -118.0 + rng.randf_range(0.0, 52.0)
		while d < Course.END + 1000.0:
			var x := _toe(d, s)
			if x > 0.0:
				_outcrop(d, x, s)
			d += rng.randf_range(51.0, 93.0)
	for key in groups:
		_batch(key.z, groups[key])

func _point(d: float, lateral: float) -> Vector3:
	return Vector3(Course.axis(d) + lateral, 0.0, -d)

# Pick the first sustained break of slope, not just a small rise in the sand.
func _toe(d: float, side: float) -> float:
	var sea := region == 0
	var datum := 0.0 if sea else Course.altitude(d) - 26.0
	var x := 96.0 if sea else 128.0
	var prev := datum
	while x < 675.0:
		var height: float = terrain.ground_y(_point(d, x * side))
		if sea:
			if height >= 1.0:
				return x - 13.0
		elif height - datum > 18.0 and height - prev > 8.5:
			return x - 18.0
		prev = height
		x += 18.0
	return -1.0

func _outcrop(d: float, x: float, side: float) -> void:
	var coast := region == 0
	var p := _point(d, side * x)
	var y: float = terrain.ground_y(p)
	var rise: float = terrain.ground_y(p + Vector3.RIGHT * side * 58.0) - y
	var slope := clampf(rise, 0.0, 175.0)
	var wide: bool = rng.randf() < [0.77, 0.51, 0.2][region]
	var width := rng.randf_range(101.0, 181.0) if wide else rng.randf_range(61.0, 128.0)
	var depth := width * (rng.randf_range(0.27, 0.44) if wide else rng.randf_range(0.44, 0.76))
	var height := width * (rng.randf_range(0.22, 0.45) if wide else rng.randf_range(0.6, 1.13))
	height = minf(height, 14.0 + slope * 0.83) if coast else minf(height * 1.36, slope + 32.0)
	# Recess the scan's back into the rising terrain, presenting its surveyed
	# face to the valley. Positive Z points slightly up-course to the camera.
	var outward := Vector3(-side, 0.0, rng.randf_range(-0.29, 0.76)).normalized()
	var size := Vector3(width, height, depth)
	_place(BLUFF if wide else RIDGE, p, size, outward)
	if rise > 53.0 and rng.randf() < 0.68:
		var crest := _point(d + rng.randf_range(-39.0, 39.0), side * (x + rng.randf_range(36.0, 78.0)))
		var tall := rng.randf_range(81.0, 161.0)
		var relief := Vector3(tall, minf(slope * 1.28, tall * rng.randf_range(0.79, 1.38)), tall * 0.62)
		# Break long runs of identical jagged ridges with broad strata. Embed
		# the upper outcrop into the same rock bed as the primary face.
		var upper := RIDGE
		if fmod(absf(crest.z * 0.347 + crest.x * 0.109), 1.0) < 0.44:
			upper = BLUFF
			relief.x *= 1.35
			relief.y *= 0.76
		_place(upper, crest, relief, outward.rotated(Vector3.UP, rng.randf_range(-0.4, 0.4)), y + height * 0.49)
	# A shallow apron of detached blocks breaks up the continuous wall. In
	# open water keep the centre of broad bays clear of isolated rocky stacks.
	if x > 440.0 or rng.randf() < 0.2:
		return
	var apron := maxf(CLEARANCE[region] + 20.0, x - rng.randf_range(19.0, 69.0))
	var scale := rng.randf_range(14.0, 43.0)
	for j in rng.randi_range(2, 5):
		var at := _point(d + rng.randf_range(-43.0, 43.0), side * (apron + rng.randf_range(-14.0, 14.0)))
		var length := scale * rng.randf_range(0.38, 1.18)
		var h := length * rng.randf_range(0.3, 0.89)
		var block := Vector3(length, h, length * rng.randf_range(0.54, 1.12))
		_place(CRAG, at, block, outward.rotated(Vector3.UP, rng.randf_range(-1.05, 1.05)))

func _place(model: int, at: Vector3, size: Vector3, normal: Vector3, bed_limit := INF) -> void:
	var basis := Basis(Vector3.UP.cross(normal), Vector3.UP, normal) * Basis.from_scale(size)
	var rx := (absf(basis.x.x) + absf(basis.z.x)) * 0.5
	var rz := (absf(basis.x.z) + absf(basis.z.z)) * 0.5
	var bucket := floori(-at.z / TILE)
	# Bound the entire footprint against the meandering course, including
	# between samples (max course slope < 0.34, sample spacing <= 12 m).
	var n := ceili(rz / 6.0)
	for j in n + 1:
		var d := -at.z - rz + 2.0 * rz * j / n
		if absf(at.x - Course.axis(d)) < CLEARANCE[region] + rx + 2.1:
			return
	for b in range(bucket - 1, bucket + 2):
		if not excluded.has(b):
			continue
		for reserved: Vector3 in excluded[b]:
			if absf(at.x - reserved.x) < rx + reserved.y and absf(at.z - reserved.z) < rz + reserved.y:
				return
	# Bury the lowest rim as well as the rear. On steep slopes a single
	# centre height can leave the nose or either corner suspended in the air.
	var floor_y := minf(terrain.ground_y(at), bed_limit)
	for across in [-0.44, 0.0, 0.44]:
		var a: Vector3 = at + basis.x * across
		floor_y = minf(floor_y, terrain.ground_y(a + basis.z * 0.41))
		floor_y = minf(floor_y, terrain.ground_y(a - basis.z * 0.34))
	at.y = floor_y - size.y * rng.randf_range(0.23, 0.38)
	var side := 1 if at.x > Course.axis(-at.z) else -1
	var key := Vector3i(bucket, side, model)
	if not groups.has(key):
		groups[key] = []
	var weathering := Color(rng.randf_range(-1.0, 1.0), rng.randf() * TAU, rng.randf_range(0.87, 1.13), 1.0 if model == RIDGE else 0.0)
	groups[key].append([Transform3D(basis, at), weathering])

func _batch(model: int, instances: Array) -> void:
	var limits := Vector3(410.0, 920.0, 2240.0) if model != CRAG else Vector3(243.0, 530.0, 1120.0)
	if economy:
		limits *= 0.76
	var bounds := AABB(Vector3(-0.5, 0.0, -0.5), Vector3(1.0, 1.27, 1.0))
	var box: AABB = instances[0][0] * bounds
	for pair in instances:
		box = box.merge(pair[0] * bounds)
	var near := 0.0
	for lod in range(1 if economy else 0, 3):
		var batch := MultiMesh.new()
		batch.mesh = assets[model][lod]
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_custom_data = true
		batch.instance_count = instances.size()
		for i in instances.size():
			batch.set_instance_transform(i, instances[i][0])
			batch.set_instance_custom_data(i, instances[i][1])
		batch.custom_aabb = box
		var chunk := MultiMeshInstance3D.new()
		chunk.multimesh = batch
		chunk.material_override = paints[model]
		chunk.visibility_range_begin = near
		chunk.visibility_range_end = limits[lod]
		if lod == 2 or economy:
			chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if near==0. and Course.stage.get("free",false):chunk.set_meta(&"flight_instances",instances)
		terrain.add_child(chunk)
		near = limits[lod]
