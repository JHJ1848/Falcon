extends "res://career/escarpment/cliffs.gd"

# Scoring planes and the collision mesh share the same local frame. Scans are
# instanced through the terrain's LOD pipeline so the flight index sees them.
static func build(level) -> void:
	if level.has_meta(&"slalom"):
		return
	var relief := new()
	relief._passages(level)

func _passages(level) -> void:
	terrain = level
	region = terrain.region
	economy = terrain.economy
	rng.seed = Course.stage.seed + 53417
	# Reuse the existing scan materials, including each region's rock layers.
	for model in [BLUFF, RIDGE]:
		var lods: Array = [null] if economy else []
		var paint: ShaderMaterial
		for chunk in terrain.get_children():
			if not chunk is MultiMeshInstance3D or not chunk.multimesh.use_custom_data:
				continue
			if not chunk.material_override is ShaderMaterial or chunk.material_override.shader != SCAN:
				continue
			if not is_equal_approx(chunk.material_override.get_shader_parameter("inverse_mean"), INVERSE_MEAN[model]):
				continue
			# The base class emits a complete LOD set, near to far, per batch.
			paint = chunk.material_override
			lods.append(chunk.multimesh.mesh)
			if lods.size() == 3:
				break
		# A region with no rock of this type still needs both shapes.
		if lods.size() < 3:
			var asset := load("res://career/escarpment/" + NAMES[model] + ".res")
			lods = asset.get_meta("levels")
			paint = ShaderMaterial.new()
			paint.shader = SCAN
			paint.set_shader_parameter("atlas", asset.get_meta("albedo"))
			paint.set_shader_parameter("stone_data", asset.get_meta("pbr"))
			paint.set_shader_parameter("inverse_mean", INVERSE_MEAN[model])
			paint.set_shader_parameter("strata", terrain.rock.get_shader_parameter("rock"))
			paint.set_shader_parameter("cover", terrain.rock.get_shader_parameter("floor_map"))
			paint.set_shader_parameter("region", region)
			paint.set_shader_parameter("economy", economy)
		assets.append(lods)
		paints.append(paint)
	var course: Array[Dictionary] = []
	course.append(_opening("岩隙", _station(1370.), 34., 25., false))
	course.append(_opening("天然石拱", _station(2590.), 29., 20., true))
	for d: float in terrain.bridges:
		course.append({"title": "桥梁下方", "pos": Course.center(d) + Vector3.UP * 7.,
			"frame": Basis.IDENTITY, "radius": Vector2(41., 24.)})
	course.append(_opening("双岩洞 · 入口", _station(5030.), 28., 19., true))
	course.append(_opening("双岩洞 · 出口", _station(5790.), 26., 18., true))
	terrain.set_meta(&"slalom", course)

# Keep the feet of both pillars clear of the original harbour, quarry and
# observatory. A smaller shift is preferred when both candidates are clear.
func _station(nominal: float) -> float:
	var best := -INF
	var chosen := nominal
	for j in range(-5, 6):
		var d := nominal + 31. * j
		var quality := 150.
		for item in terrain.structures:
			var pivot: Vector3 = item[0].origin
			var radius: Vector3 = item[1] * .5
			if absf(pivot.x - Course.axis(d)) <= 128. + maxf(radius.x, radius.z):
				quality = minf(quality, absf(-pivot.z - d) - maxf(radius.z, radius.x))
		quality -= absf(j) * 6.
		if quality > best:
			best = quality
			chosen = d
	return chosen

func _opening(title: String, d: float, half: float, rise: float, roof: bool) -> Dictionary:
	var center := Course.center(d)
	center.y = maxf(center.y, terrain.ground_y(center) + 27.)
	if not roof:
		center.y += 12.
	var toward := Course.direction(d)
	toward.y = 0.
	var axes := Basis.looking_at(toward.normalized(), Vector3.UP)
	var boulders := [[], []]
	for side: float in [-1., 1.]:
		var reach := 62.
		var x := side * (half + 9. + reach * .5)
		var anchor := center + axes.x * x
		anchor.y = minf(terrain.ground_y(anchor), center.y - 42.) - 15.
		var height := center.y - anchor.y + rng.randf_range(77., 115.)
		var facing := axes * Basis(Vector3.UP, -side * PI * .5)
		_rock(boulders[RIDGE], anchor, facing, Vector3(87., height, reach))
		# Offset ledges interlock at the shoulders, with a broader talus below.
		_rock(boulders[BLUFF], anchor + axes.z * (side * 21.) + axes.x * (side * 6.),
			facing, Vector3(66., height * .83, reach + 15.))
		_rock(boulders[BLUFF], anchor - axes.z * (side * 32.) + axes.x * (side * 8.),
			facing, Vector3(76., height * .61, reach + 24.))
	if roof:
		# The scans have an open rock bed. Intersect a downward-facing scan
		# with the upper cap so the underside is textured and collidable too.
		var crown := center + Vector3.UP * (rise + 32.)
		var width := half * 2. + 121.
		_rock(boulders[BLUFF], crown - Vector3.UP * 12., axes, Vector3(width, 52., 75.))
		_rock(boulders[BLUFF], crown, axes * Basis(Vector3.RIGHT, PI), Vector3(width, 21., 73.))
		_rock(boulders[RIDGE], crown - axes.z * 9., axes, Vector3(width * .8, 67., 54.))
	for model in [BLUFF, RIDGE]:
		_batch(model, boulders[model])
	return {"title": title, "pos": center, "frame": axes, "radius": Vector2(half, rise)}

func _rock(batch: Array, at: Vector3, axes: Basis, size: Vector3) -> void:
	var tint := Color(rng.randf_range(-.37,.37), rng.randf() * TAU, rng.randf_range(.91, 1.07), 0.)
	batch.append([Transform3D(axes * Basis.from_scale(size), at), tint])
