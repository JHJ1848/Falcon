extends MeshInstance3D
## One opaque, GPU-articulated outlet. Local coordinates are metres relative to
## the engine axis, +Z aft. The aircraft's flight simulation owns all clocks.
const Geometry = preload("res://propulsion/flight_nozzle_geometry.gd")
const Alloy = preload("res://propulsion/flight_nozzle.gdshader")
const Pattern = preload("res://menu/hangar/engine_pattern.gd")
const Assembly = preload("res://menu/hangar/assembly.gd")
const PIVOT_Z := 5.25

# Physical exit in the unvectored nozzle frame. A plume and the moving sleeve
# rotate around the same pivot, Basis.from_euler(Vector3(pitch, yaw, 0)).
var exit_z: float
var radii: Vector2
var vector_angles := Vector2.ZERO

class Cartridge:
	var form: Pattern
	var metal: ShaderMaterial
	var meshes: Array[ArrayMesh] = [null, null, null]

	func _init(frame: int, level: int) -> void:
		# Reuse the exact hangar stations and loft functions. Its deferred
		# machine jobs are never run, so no display meshes enter the flight.
		form = Pattern.new(frame, level, Assembly.new(true))
		metal = ShaderMaterial.new()
		metal.shader = Alloy
		var stud := form.anchor()
		metal.set_shader_parameter(&"mount", Vector4(form.hinge_r+.045, form.hinge_z, form.reach, PIVOT_Z))
		metal.set_shader_parameter(&"section", Vector4(form.aspect.x, form.aspect.y, level, frame))
		metal.set_shader_parameter(&"leaf_tan", tan(PI/form.count))
		metal.set_shader_parameter(&"barrel", Vector3(Geometry.ram_length(form),
				.25 if frame == 2 else 1., form.count/TAU))
		metal.set_shader_parameter(&"link", Vector4(form.hinge_r+.082, form.hinge_z-Geometry.HEEL,
				form.hinge_r+stud.x, form.hinge_z+stud.z))

	func prepare(budget: bool) -> void:
		# Bake before take-off. No procedural mesh work on a camera cut.
		for lod in range(1 if budget else 0, meshes.size()):
			if meshes[lod] == null:
				meshes[lod] = Geometry.new().build(form, lod)

# One shape + finish shared by port, starboard and every matching wingman.
# Only the actuator, shaft, temperature and vector angle belong to an instance.
static var _parts: Dictionary[int, Cartridge] = {}
var _kit: Cartridge
var _budget: bool
var _side: float
var _lod := -1
var _last_angles := Vector2.INF

func setup(frame: int, level: int, side: float, budget: bool) -> void:
	frame = clampi(frame, 0, 2)
	level = clampi(level, 1, preload("res://fleet/design.gd").max_level(frame))
	_side = signf(side)
	_budget = budget
	_lod = -1
	_last_angles = Vector2.INF
	vector_angles = Vector2.ZERO
	var key := frame*10 + level
	if not _parts.has(key):
		_parts[key] = Cartridge.new(frame, level)
	_kit = _parts[key]
	_kit.prepare(budget)
	material_override = _kit.metal
	# Include the swept volume at maximum deflection. The hydraulic cylinders
	# are stored in unit coordinates and reconstructed by the vertex stage.
	custom_aabb = AABB(Vector3(-1.28, -1.28, 4.58), Vector3(2.56, 2.56, 2.36))
	pose(0., 0., 0., 0., 0., 0., 80.)

func _detail(pixels: float) -> void:
	# Hysteresis prevents a formation hovering at a transition from toggling
	# meshes every frame. Even the silhouette LOD retains a working iris.
	var next := 1
	if pixels < (14. if _lod == 2 else 10.):
		next = 2
	elif not _budget and pixels > (33. if _lod == 0 else 42.):
		next = 0
	if next == _lod:
		return
	_lod = next
	mesh = _kit.meshes[next]
	cast_shadow = SHADOW_CASTING_SETTING_ON if next == 0 else SHADOW_CASTING_SETTING_OFF

func pose(stamp: float, actuator: float, power: float, hot: float, wet: float, phase: float, pixels: float) -> void:
	var form := _kit.form
	var a := clampf(actuator, 0., 1.)
	# The short annular nozzle has a direct linkage. The long divergent
	# leaves use a progressive cam. VX side leaves lead the shielded lips.
	var angle := -.074 + .189*a
	if form.frame == 1:
		angle = -.058 + .166*a*(.78+.22*a)
	elif form.frame == 2:
		angle = -.065 + .194*a*(1.19-.19*a)
	var second := angle*.76 if form.frame == 2 else angle
	var pivot := form.hinge_r+.045
	var tip := form.lip+.009*form.level-pivot
	# Distance to the crown, excluding the recessed interleaf seals. Allow
	# for the cooling gap so the stream does not clip the articulated lip.
	exit_z = form.hinge_z + form.reach*cos(angle) - tip*sin(angle)
	radii = form.aspect * Vector2(
			pivot + tip*cos(angle) + form.reach*sin(angle) - .071,
			pivot + tip*cos(second) + form.reach*sin(second) - .071)
	# A replay seek needs the historic lip, without submitting intermediate frames.
	if pixels <= 0.: return
	_detail(pixels)
	set_instance_shader_parameter(&"stroke", Vector4(angle, -.45*angle, -phase+.113*_side, 2.61*stamp+_side))
	var detail := smoothstep(13., 38., pixels)
	set_instance_shader_parameter(&"combustion", Vector4(power, hot, wet, detail))
	if form.frame == 2 and vector_angles != _last_angles:
		_last_angles = vector_angles
		set_instance_shader_parameter(&"gimbal", Vector4(cos(vector_angles.x), sin(vector_angles.x),
				cos(vector_angles.y), sin(vector_angles.y)))
