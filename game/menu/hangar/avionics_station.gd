extends RefCounted
# Pressure vessel, canopy lift and collimator. The aft hinge, seat rails and
# optical bench stay referenced to the original fuselage in every trim.
const Fab := preload("res://menu/hangar/fabrication.gd")
const Loft := preload("res://menu/hangar/avionics_loft.gd")
const Controls := preload("res://menu/hangar/avionics_controls.gd")
const Stencils := preload("res://menu/hangar/avionics_stencils.gd")
const GLASS := preload("res://menu/hangar/avionics_canopy.gdshader")
const DISPLAY := preload("res://menu/hangar/avionics_display.gdshader")
const DARK := Color("242c31")
const RUBBER := Color("14191b")
const STEEL := Color("68757b")
const TITANIUM := Color("aaa698")
const SAFETY := Color("ce923c")
const HINGE := Vector3(0, 1.021, -0.832)
const REAR := -0.839
const FORWARD := -5.29
const DASH := Vector3(0, 0.745, -3.732)
const COLLIMATOR := Vector3(0, 0.925, -3.616)
# z, half width, sill elevation, crown. The pressure seal meets the original
# titanium shoulders and rises around the existing radio spine.
const SECTIONS := [
	Vector4(-5.29, 0.051, 0.454, 0.501), Vector4(-5.02, 0.2, 0.485, 0.646),
	Vector4(-4.44, 0.344, 0.549, 0.928), Vector4(-3.74, 0.494, 0.643, 1.266),
	Vector4(-3.11, 0.595, 0.722, 1.487), Vector4(-2.38, 0.655, 0.787, 1.55),
	Vector4(-1.83, 0.663, 0.844, 1.51), Vector4(-1.43, 0.655, 0.909, 1.415),
	Vector4(-1.06, 0.599, 0.974, 1.318), Vector4(-0.839, 0.536, 1.025, 1.252)
]
var _root: Node3D
var _frame: int
var _grade: int
var _arch_z: float
var _hood: Node3D
var _bench: Node3D
var _projector: Node3D
var _lamps: Array[ShaderMaterial] = []
var _jacks: Array = []
var _locks: Array[Node3D] = []
var _trackers: Array[Node3D] = []
var _flood: OmniLight3D
var _camber := 1.0
var _rake := 1.0
var _rise := 0.0

func build(host: Node3D, frame: int, level: int, surface: ShaderMaterial, jobs) -> void:
	_root = host
	_frame = frame
	_grade = level
	_arch_z = [-3.831, -3.958, -3.755][frame] - 0.021 * (level - 1)
	_camber = [1.0, 0.935, 1.052][frame]
	_rake = [1.0, 0.976, 0.77][frame]
	_rise = [0.0, -0.021, -0.048][frame] + [0.0, 0.014, 0.043, 0.058, 0.071][level - 1]
	_hood = Fab.hinge(host, HINGE)
	_hood.name = "CanopyCarriage"
	_bench = Fab.hinge(host, DASH)
	_bench.name = "InstrumentCradle"
	_projector = Fab.hinge(_bench, COLLIMATOR - DASH)
	_projector.name = "HUDCombiner"
	var fixed := Loft.new()
	var moving := Loft.new()
	jobs.add(_sill.bind(fixed))
	jobs.add(_pressure_hull.bind(fixed))
	jobs.add(_lift_frame.bind(fixed, moving))
	jobs.add(_glaze.bind(host, FORWARD, _arch_z, Vector3.ZERO, true))
	jobs.add(_glaze.bind(_hood, _arch_z + 0.006, REAR, HINGE, false))
	jobs.add(_seat.bind(fixed))
	jobs.add(_side_controls.bind(fixed))
	for side:float in [-1.,1.]:
		jobs.add(Controls.pedestal.bind(host,side,Vector3(.313*side,.549,-3.006)))
	jobs.add(_monitoring.bind(fixed, moving))
	jobs.add(Controls.brow.bind(_bench,frame,level))
	jobs.add(_consoles)
	jobs.add(fixed.attach.bind(host, "PressureVessel", Vector3.ZERO, surface))
	jobs.add(moving.attach.bind(_hood, "BondedFrame", HINGE, surface))
	_flood = OmniLight3D.new()
	_flood.position = Vector3(0, 0.948, -3.311)
	_flood.light_color = [Color("99ded9"), Color("aaddef"), Color("9ddbb9")][frame]
	_flood.omni_range = 1.03
	_flood.light_size = 0.085
	_flood.light_specular = 0.0
	_flood.light_energy = 0
	_root.add_child(_flood)

func _section(z: float) -> Vector3:
	var i := 0
	while i < SECTIONS.size() - 2 and SECTIONS[i + 1].x < z:
		i += 1
	var a: Vector4 = SECTIONS[i]
	var b: Vector4 = SECTIONS[i + 1]
	var t := clampf((z - a.x) / (b.x - a.x), 0.0, 1.0)
	var before: Vector4 = SECTIONS[maxi(i - 1, 0)]
	var after: Vector4 = SECTIONS[mini(i + 2, SECTIONS.size() - 1)]
	var d1 := (b - before) * (b.x - a.x) / (b.x - before.x)
	var d2 := (after - a) * (b.x - a.x) / (after.x - a.x)
	var p := a.lerp(b, t * t * (3.0 - 2.0 * t)) + t * (1.0 - t) * (d1 * (1.0 - t) - d2 * t)
	var relief := smoothstep(-5.2, -3.85, z) * (1.0 - smoothstep(-1.94, -1.0, z))
	var width := p.y * (1.0 + (_camber - 1.0 + 0.0045 * (_grade - 1)) * relief)
	return Vector3(width, p.z, p.w + relief * _rise)

func _rib(z: float, pad := 0.0, count := 40) -> PackedVector3Array:
	var profile := _section(z)
	var curve := PackedVector3Array()
	for i in range(count + 1):
		var a := PI * (i / float(count) - 0.5)
		var x := signf(sin(a)) * pow(absf(sin(a)), _rake) * (profile.x + pad)
		var y := profile.y + pow(maxf(cos(a), 0.0), _rake) * (profile.z - profile.y + pad)
		curve.append(Vector3(x, y, z))
	return curve

func _glaze(parent: Node3D, start: float, end: float, origin: Vector3, fixed: bool) -> void:
	var rows: Array = []
	var n := 28 if fixed else 50
	for i in range(n + 1):
		rows.append(_rib(lerpf(start, end, i / float(n))))
	var pane := Loft.new()
	pane.skin(rows)
	var film := ShaderMaterial.new()
	film.shader = GLASS
	film.set_shader_parameter("transmitted", [Color("374d58"), Color("3f5261"), Color("364349")][_frame])
	film.set_shader_parameter("oxide", [Color("c89963"), Color("779faf"), Color("bda776")][_frame])
	film.set_shader_parameter("laminate", (_grade - 1) * 0.25)
	film.set_shader_parameter("windscreen", 1.0 if fixed else 0.0)
	film.render_priority = 5
	var panel := pane.attach(parent, "Windscreen" if fixed else "LaminatedCanopy", origin, film)
	panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	panel.set_meta("no_scan", true)

func _sill(fixed: Loft) -> void:
	for side: float in [-1.0, 1.0]:
		var gasket := PackedVector3Array()
		var shoulders: Array = []
		var section: Array = []
		for i in 57:
			var z := lerpf(FORWARD, REAR, i / 56.0)
			var p := _section(z)
			var point := Vector3(side * p.x, p.y, z)
			gasket.append(point - Vector3.UP * 0.013)
			var lower := point - Vector3.UP * 0.281
			var lip := point + Vector3(side * 0.043, -0.043, 0)
			shoulders.append(PackedVector3Array([
				point + Vector3(-side * 0.037, -0.017, 0),
				point + Vector3(side * 0.013, -0.008, 0), lip,
				lower + Vector3(side * 0.094, 0, 0)]))
			var inner_x := minf(0.355, p.x * 0.85)
			section.append(PackedVector3Array([Vector3(side * inner_x, 0.132, z),
				Vector3(side * inner_x, p.y - 0.036, z),
				Vector3(side * p.x, p.y - 0.016, z)]))
			if i % 3 == 0 and i > 5:
				var axis := Vector3(side * 0.83, 0.56, 0)
				fixed.paint(TITANIUM, 0.89, 0.32)
				fixed.taper(lip - axis * 0.008, lip + axis * 0.003, 0.011, 0.008, 8)
		fixed.livery(0., 0.31, 0.48, 0.37)
		fixed.skin(shoulders, side < 0)
		fixed.paint(RUBBER, 0.07, 0.59)
		fixed.skin(section, side < 0)
		fixed.hose(gasket, 0.018)
		var pivot := Vector3(side * 0.525, HINGE.y, HINGE.z)
		fixed.paint(STEEL, 0.74, 0.3)
		fixed.bezel(pivot + Vector3(0, -0.055, 0.013), Vector3(0.112, 0.15, 0.185), 0.033)
		fixed.paint(TITANIUM, 0.84, 0.22)
		fixed.taper(pivot - Vector3.RIGHT * 0.081, pivot + Vector3.RIGHT * 0.081, 0.037, 0.037, 24)

func _pressure_hull(fixed: Loft) -> void:
	fixed.paint(RUBBER, 0.11, 0.58)
	fixed.bezel(Vector3(0, 0.139, -3.134), Vector3(0.795, 0.066, 1.733), 0.037)
	fixed.bezel(Vector3(0, 0.4, -3.966), Vector3(0.752, 0.555, 0.068), 0.022)
	fixed.bezel(Vector3(0, 0.515, -2.326), Vector3(0.767, 0.776, 0.068), 0.039)
	var anti_glare: Array = []
	for i in 13:
		var z := lerpf(-4.8, -3.743, i / 12.0)
		var s := _section(z)
		var width := s.x * 0.9
		var height := s.y + (s.z - s.y) * 0.47
		anti_glare.append(PackedVector3Array([Vector3(-width, s.y - 0.07, z),
			Vector3(-width * 0.81, height * 0.96, z), Vector3(0, height, z),
			Vector3(width * 0.81, height * 0.96, z), Vector3(width, s.y - 0.07, z)]))
	fixed.paint(DARK, 0.18, 0.67)
	fixed.skin(anti_glare)
	fixed.hose(anti_glare.back(), 0.016)
	fixed.paint(RUBBER, 0.09, 0.62)
	var shroud: Array = []
	for i in 9:
		var z := lerpf(-2.347, -1.4, i / 8.0)
		var p := _section(z)
		var h := lerpf(0.95, 1.239, i / 8.0)
		shroud.append(PackedVector3Array([Vector3(-p.x, p.y - 0.059, z), Vector3(-0.398, h - 0.047, z),
			Vector3(0, h, z), Vector3(0.398, h - 0.047, z), Vector3(p.x, p.y - 0.059, z)]))
	fixed.skin(shroud)
	fixed.hose(shroud[0], 0.02)
	for i in 7:
		var z := -2.24 + i * 0.086
		var h := 0.953 + (z + 2.347) * 0.305
		fixed.paint(STEEL, 0.67, 0.34)
		fixed.bezel(Vector3(0, h + 0.005, z), Vector3(0.556, 0.026, 0.039), 0.009, Basis(Vector3.RIGHT, -0.3))

func _lift_frame(fixed: Loft, moving: Loft) -> void:
	# Pressure-bonded windows share one seal, supported on the moving hoop.
	var cap := _rib(FORWARD)
	cap.append(Vector3(0.046, 0.41, FORWARD))
	cap.append(Vector3(-0.046, 0.41, FORWARD))
	fixed.livery(0., 0.52, 0.36)
	fixed.plate(cap, Vector3.FORWARD)
	fixed.hose(_rib(FORWARD), 0.012)
	moving.livery(0., 0.52, 0.36)
	moving.plate(_rib(REAR), Vector3.BACK)
	var width := [0.092, 0.1, 0.08, 0.069, 0.054][_grade - 1] as float
	fixed.paint(RUBBER, 0.05, 0.45)
	fixed.hose(_rib(_arch_z), 0.019)
	moving.paint(DARK, 0.59, 0.33)
	moving.hose(_rib(_arch_z + 0.024), 0.024)
	moving.livery(0., 0.39, 0.4, 0.35)
	moving.skin([_rib(_arch_z + 0.016, 0.014), _rib(_arch_z + 0.024, 0.027),
		_rib(_arch_z + width, 0.027), _rib(_arch_z + width + 0.012, 0.008)])
	moving.paint(STEEL, 0.86, 0.21)
	moving.hose(_rib(_arch_z + width, 0.026), 0.006, 6)
	var rear_start := [ -1.32, -1.416, -1.56, -1.665, -1.795 ][_grade - 1] as float
	var rear: Array = []
	for i in 14:
		var z := lerpf(rear_start, REAR, i / 13.0)
		rear.append(_rib(z, 0.009 + 0.012 * smoothstep(rear_start, rear_start + 0.07, z)))
	moving.livery(1., 0.267, 0.507, .78)
	moving.skin(rear)
	_carriage_panel(moving, rear_start)
	moving.livery(0., 0.52, 0.33)
	moving.hose(_rib(rear_start, 0.012), 0.017)
	moving.hose(_rib(REAR, 0.003), 0.023)
	for side: float in [-1.0, 1.0]:
		_caution(side, rear_start)
		var rail := PackedVector3Array()
		var rim: Array = []
		for k in 37:
			var z := lerpf(_arch_z + 0.02, REAR, k / 36.0)
			var p := _section(z)
			var a := Vector3(side * p.x, p.y, z)
			rail.append(a)
			var high := 0.052 + 0.079 * smoothstep(rear_start - 0.3, REAR, z)
			rim.append(PackedVector3Array([a + Vector3(0, high, 0), a + Vector3(side * 0.019, high - 0.018, 0),
				a + Vector3(side * 0.018, 0.006, 0), a - Vector3(side * 0.023, 0, 0)]))
		moving.livery(0., 0.36, 0.4, 0.45)
		moving.skin(rim, side < 0.0)
		moving.paint(RUBBER, 0.1, 0.52)
		moving.hose(rail, 0.016)
		for k in range(3, 33, 4):
			var pos := rail[k] + Vector3(side * 0.018, 0.022, 0.0)
			moving.paint(TITANIUM, 0.83, 0.28)
			moving.taper(pos, pos + Vector3(side * 0.006, 0, 0), 0.008, 0.006, 8)
		var shoe := rail[5] + Vector3(-side * 0.033, 0, 0)
		var lock := Fab.hinge(_root, shoe)
		lock.name = "PortLatch" if side < 0 else "StarboardLatch"
		var jaw := Loft.new()
		jaw.paint(STEEL, 0.74, 0.31)
		jaw.bezel(Vector3(0, 0.005, 0.012), Vector3(0.055, 0.073, 0.118), 0.009)
		jaw.paint(SAFETY, 0.29, 0.41)
		jaw.bezel(Vector3(0, 0.044, 0.035), Vector3(0.042, 0.012, 0.039), 0.006)
		jaw.attach(lock, "LatchCam")
		_locks.append(lock)
		var from := Vector3(side * 0.64, 0.805, -1.52)
		var to := rail[18] - Vector3(side * 0.031, 0.005, 0)
		var barrel := Fab.beam(_root, from, to, 0.027, Fab.metal(DARK, 0.65, 0.3))
		var rod := Fab.beam(_root, from, to, 0.015, Fab.metal(TITANIUM, 0.89, 0.19))
		_jacks.append([from, to, barrel, rod])
		fixed.paint(STEEL, 0.8, 0.28)
		fixed.taper(from - Vector3.RIGHT * 0.045, from + Vector3.RIGHT * 0.045, 0.04, 0.04)
		moving.paint(TITANIUM, 0.87, 0.25)
		moving.taper(to - Vector3.RIGHT * 0.038, to + Vector3.RIGHT * 0.038, 0.035, 0.035)
		if _grade >= 2:
			# A second seal, safety grip and over-centre release are carried by the lid.
			var grip := PackedVector3Array([rail[9], rail[10] - Vector3(side * 0.085, 0.026, 0),
				rail[13] - Vector3(side * 0.085, 0.026, 0), rail[14]])
			moving.paint(RUBBER, 0.12, 0.63)
			moving.hose(grip, 0.016)
			moving.paint(STEEL, 0.69, 0.31)
			moving.hose(_rib(rear_start + 0.082, 0.024).slice(0 if side < 0 else 20,
				21 if side < 0 else 41), 0.006)
	if _grade >= 4:
		# Fine explosive fracture tape, bonded to the outside of the canopy.
		for side: float in [-1.0, 1.0]:
			var strips := PackedVector3Array()
			for k in range(17):
				var z := lerpf(_arch_z + 0.12, rear_start, k / 16.0)
				var a := side * (0.306 + 0.045 * (k % 2))
				var p := _section(z)
				strips.append(Vector3(side * pow(absf(sin(a)), _rake) * (p.x + 0.004),
					p.y + pow(cos(a), _rake) * (p.z - p.y + 0.004), z))
			moving.paint(Color("c1b794"), 0.43, 0.46)
			moving.hose(strips, 0.0033, 5)

func _roof(z: float, angle: float, pad: float) -> Vector3:
	var p := _section(z)
	return Vector3(signf(angle) * pow(absf(sin(angle)), _rake) * (p.x + pad),
		p.y + pow(cos(angle), _rake) * (p.z - p.y + pad), z)

func _roof_basis(z: float, angle: float) -> Basis:
	var across := (_roof(z, angle + 0.002, 0.021) - _roof(z, angle - 0.002, 0.021)).normalized()
	var aft := _roof(z + 0.002, angle, 0.021) - _roof(z - 0.002, angle, 0.021)
	var up := aft.cross(across).normalized()
	return Basis(across, up, across.cross(up))

func _carriage_panel(moving: Loft, start: float) -> void:
	var rows: Array = []
	var perimeter := PackedVector3Array()
	var width: float = [0.399, 0.338, 0.445][_frame]
	var length := REAR - start - 0.193
	for i in 13:
		var t := i / 12.0
		var z := start + 0.123 + t * length
		var span := width * (1.0 - 0.31 * t - (0.068 if i == 0 or i == 12 else 0.0))
		var row := PackedVector3Array()
		for j in 17:
			var angle := lerpf(-span, span, j / 16.0)
			row.append(_roof(z, angle, 0.026))
			if (i == 1 or i == 11) and (j == 1 or j == 15):
				var normal := _roof_basis(z, angle).y
				moving.paint(TITANIUM, 0.81, 0.3)
				moving.taper(row[j], row[j] + normal * 0.005, 0.011, 0.008, 8)
		rows.append(row)
	perimeter.append_array(rows[0])
	for i in range(1, 12):
		perimeter.append(rows[i][-1])
	for j in range(16, -1, -1):
		perimeter.append(rows[12][j])
	for i in range(11, -1, -1):
		perimeter.append(rows[i][0])
	moving.livery(.72, 0.261, 0.536, 0.52)
	moving.skin(rows)
	moving.paint(RUBBER, 0.2, 0.59)
	moving.hose(perimeter, 0.005, 6)

func _caution(side: float, rear_start: float) -> void:
	var panel := Loft.new()
	var rows: Array = []
	for j in 7:
		var row := PackedVector3Array()
		for i in 13:
			var z := rear_start + 0.121 + 0.263 * (i / 12.0 if side < 0 else 1.0 - i / 12.0)
			var p := _section(z)
			var a := 0.77 + (j / 6.0 - 0.5) * 0.177
			row.append(Vector3(side * pow(sin(a), _rake) * (p.x + 0.026),
				p.y + pow(cos(a), _rake) * (p.z - p.y + 0.026), z))
		rows.append(row)
	panel.skin(rows)
	var stencil := panel.attach(_hood, "SeatWarning", HINGE, Stencils.plate(_frame, _grade, true))
	stencil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stencil.set_meta("no_scan", true)

func _seat(fixed: Loft) -> void:
	# Narrow ejection bucket. The shoulder restraints, leg straps and D-ring
	# are drawn separately from the back pad, including their steel keepers.
	var rake := Basis(Vector3.RIGHT, [0.171, 0.218, 0.155][_frame])
	var origin := Vector3(0, 0.785, -2.57)
	fixed.paint(DARK, 0.62, 0.38)
	fixed.bezel(origin, Vector3(0.468, 0.81, 0.153), 0.066, rake, 0.012)
	fixed.bezel(Vector3(0, 0.343, -2.827), Vector3(0.486, 0.145, 0.58), 0.034)
	fixed.paint(Color("454d43"), 0.03, 0.75)
	fixed.bezel(origin - rake.z * 0.107, Vector3(0.365, 0.691, 0.088), 0.05, rake, 0.018)
	fixed.bezel(Vector3(0, 0.44, -2.841), Vector3(0.42, 0.099, 0.523), 0.046, Basis.IDENTITY, 0.019)
	fixed.paint(DARK, 0.35, 0.48)
	fixed.bezel(origin + rake.y * 0.478, Vector3(0.345, 0.22, 0.232), 0.041, rake, 0.019)
	fixed.paint(Color("323a36"), 0.08, 0.73)
	fixed.bezel(origin + rake.y * 0.476 - rake.z * 0.125, Vector3(0.289, 0.172, 0.051), 0.031, rake, 0.016)
	for side: float in [-1.0, 1.0]:
		var lower := origin + rake * Vector3(side * 0.218, -0.56, 0.06)
		var upper := origin + rake * Vector3(side * 0.218, 0.43, 0.06)
		fixed.paint(STEEL, 0.81, 0.32)
		fixed.taper(lower, upper, 0.021, 0.021)
		fixed.paint(RUBBER, 0.15, 0.67)
		fixed.bezel(origin + rake * Vector3(side * 0.204, 0.185, -0.037),
			Vector3(0.051, 0.38, 0.214), 0.021, rake, 0.012)
		var tape: Array = []
		for p: Vector3 in [Vector3(0.106, 0.38, 0.019), Vector3(0.11, 0.379, -0.153),
				Vector3(0.116, 0.252, -0.167), Vector3(0.095, -0.129, -0.171),
				Vector3(0.084, -0.26, -0.171), Vector3(0.026, -0.273, -0.29)]:
			var mid := origin + rake * Vector3(p.x * side, p.y, p.z)
			tape.append(PackedVector3Array([mid - Vector3.RIGHT * 0.027, mid + Vector3.RIGHT * 0.027]))
		fixed.paint(Color("8a866b"), 0.05, 0.69)
		fixed.skin(tape, true)
		fixed.paint(TITANIUM, 0.83, 0.34)
		fixed.bezel(origin + rake * Vector3(side * 0.111, 0.134, -0.172),
			Vector3(0.068, 0.062, 0.012), 0.009, rake)
		fixed.paint(DARK, 0.53, 0.42)
		fixed.bezel(origin + rake * Vector3(side * 0.111, 0.134, -0.182),
			Vector3(0.049, 0.025, 0.01), 0.006, rake)
	for k in 14:
		var a := PI * k / 14.0
		var b := PI * (k + 1) / 14.0
		var base := Vector3(0, 0.474, -3.073)
		fixed.paint(RUBBER if k % 2 else SAFETY, 0.22, 0.6)
		fixed.taper(base + Vector3(0.057 * cos(a), 0.069 * sin(a), 0),
			base + Vector3(0.057 * cos(b), 0.069 * sin(b), 0), 0.009, 0.009, 8, false)

func _side_controls(fixed: Loft) -> void:
	for side: float in [-1.0, 1.0]:
		var p := Vector3(side * 0.313, 0.549, -3.006)
		fixed.paint(DARK, 0.34, 0.48)
		fixed.bezel(p, Vector3(0.124, 0.24, 0.99), 0.018)
		fixed.paint(RUBBER, 0.19, 0.59)
		for panel in 3:
			var pos := p + Vector3(0.0, 0.122, -0.335 + panel * 0.335)
			fixed.bezel(pos, Vector3(0.115, 0.019, 0.322), 0.009)
		var handle := p + Vector3(0, 0.128, 0.026)
		fixed.paint(STEEL, 0.6, 0.39)
		if side > 0:
			# The right grip has a corrugated rubber gaiter and thumb switch.
			for i in 5:
				var a := handle + Vector3.UP * (0.016 * i)
				fixed.taper(a, a + Vector3.UP * 0.016, 0.049 - 0.0045 * i, 0.04 - 0.0045 * i)
			handle += Vector3.UP * 0.076
			fixed.paint(RUBBER, 0.13, 0.63)
			fixed.taper(handle, handle + Vector3(0, 0.122, -0.034), 0.028, 0.034)
			fixed.bezel(handle + Vector3(0.0, 0.127, -0.034), Vector3(0.079, 0.064, 0.058), 0.013)
			fixed.paint(Color("9f3730"), 0.14, 0.43)
			fixed.taper(handle + Vector3(0, 0.15, -0.034), handle + Vector3(0, 0.168, -0.034), 0.013, 0.011)
		else:
			for i: float in [-1.0, 1.0]:
				var a := handle + Vector3.RIGHT * (i * 0.028)
				fixed.paint(STEEL, 0.76, 0.29)
				fixed.taper(a, a + Vector3(0, 0.104, -0.053), 0.015, 0.01)
				fixed.paint(DARK, 0.21, 0.47)
				fixed.bezel(a + Vector3(0, 0.103, -0.053), Vector3(0.047, 0.047, 0.105), 0.012)

func _monitoring(fixed: Loft, moving: Loft) -> void:
	# The tracking heads sit in the rail, not on the transparent shell.
	if _grade < 2:
		return
	for side: float in [-1.0, 1.0]:
		var p := _section(-1.888)
		var port := Vector3(side * (p.x + 0.016), p.y + 0.012, -1.888)
		var facing := Vector3(side, 0.089, -0.325).normalized()
		moving.livery(0., 0.49, 0.32)
		moving.bezel(port, Vector3(0.118, 0.135, 0.392), 0.041, Basis(Vector3.RIGHT, -0.14), 0.018)
		moving.paint(STEEL, 0.81, 0.24)
		moving.taper(port, port + facing * 0.068, 0.066, 0.049, 24)
		moving.paint(Color("122328"), 0.57, 0.13)
		moving.taper(port + facing * 0.068, port + facing * 0.075, 0.04, 0.034, 28)
		if _grade >= 3:
			# Track the helmet fiducials from inboard of the forward bow.
			var a := _rib(_arch_z + 0.066, -0.045)[9 if side < 0 else 31]
			moving.paint(RUBBER, 0.14, 0.5)
			moving.bezel(a, Vector3(0.116, 0.064, 0.07), 0.019, Basis(Vector3.BACK, -side * 0.72))
			moving.paint(Color("59757c"), 0.62, 0.14)
			moving.taper(a, a + Vector3.BACK * 0.041, 0.022, 0.017, 16)
		if _grade >= 4:
			# Blended flush IR apertures flanking the bullet-resistant windscreen.
			var offset := -4.539 - _frame * 0.072
			var q := _section(offset)
			var at := Vector3((q.x + 0.077) * side, q.y - 0.007, offset)
			var basis := Basis(Vector3.UP, -side * 0.345) * Basis(Vector3.RIGHT, 0.224)
			fixed.livery(1., 0.38, 0.44, .78)
			fixed.bezel(at, Vector3(0.158, 0.148, 0.305), 0.047, basis, 0.023)
			var pivot := Fab.hinge(_root, at - basis.z * 0.146)
			pivot.name = "HelmetReferencePort" if side < 0 else "HelmetReferenceStarboard"
			pivot.basis = basis
			pivot.set_meta("rest", basis)
			var head := Loft.new()
			head.paint(STEEL, 0.72, 0.28)
			head.taper(Vector3.BACK * 0.018, Vector3.FORWARD * 0.034, 0.066, 0.053, 22)
			head.paint(RUBBER, 0.28, 0.33)
			head.taper(Vector3.FORWARD * 0.034, Vector3.FORWARD * 0.043, 0.049, 0.045, 22)
			head.paint(Color("1b3442"), 0.55, 0.13)
			head.taper(Vector3.FORWARD * 0.043, Vector3.FORWARD * 0.052, 0.041, 0.031, 24)
			head.attach(pivot, "Objective")
			if _grade == 5:
				_trackers.append(pivot)
		if _grade == 5:
			var position := _roof(-1.373, side * 1.144, 0.027)
			var mount := _roof_basis(-1.373, side * 1.144)
			moving.livery(0., 0.41, 0.4, 0.4)
			moving.bezel(position, Vector3(0.133, 0.083, 0.417), 0.03, mount, 0.015)
			moving.paint(Color("2d4550"), 0.64, 0.11)
			moving.bezel(position + mount.y * 0.042, Vector3(0.094, 0.012, 0.269), 0.005, mount)

func _display(parent: Node3D, at: Vector3, dimensions: Vector2, kind: int, basis: Basis) -> void:
	var material := ShaderMaterial.new()
	material.shader = DISPLAY
	material.set_shader_parameter("instrument", kind)
	material.set_shader_parameter("aspect", dimensions.aspect())
	material.set_shader_parameter("phosphor", [Color("7ce8cd"), Color("73e9f8"), Color("a2edbe")][_frame])
	material.render_priority = 3 if kind == 3 else 1
	var quad := QuadMesh.new()
	quad.size = dimensions
	var layer := Fab.mesh_node(parent, quad, material, at)
	layer.basis = basis
	layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layer.set_meta("no_scan", true)
	_lamps.append(material)

func _consoles() -> void:
	var mount := Loft.new()
	mount.paint(DARK, 0.43, 0.46)
	var glass_rake := Basis(Vector3.RIGHT, -0.18)
	mount.bezel(Vector3.ZERO, Vector3(0.723, 0.333, 0.183), 0.038, glass_rake, 0.017)
	mount.paint(RUBBER, 0.13, 0.62)
	mount.bezel(Vector3(0, 0.168, -0.005), Vector3(0.735, 0.038, 0.257), 0.016)
	var panoramic := _grade >= 3
	for i in 3:
		var w := [0.266, 0.155, 0.155][i] as float
		var x := [0.0, -0.238, 0.238][i] as float
		var h := 0.188 if i == 0 else 0.158
		if panoramic:
			w = 0.324 if i == 0 else 0.163
			x *= 1.067
			h = 0.194 + (_grade - 3) * 0.01
		var p := glass_rake * Vector3(x, 0.009, 0.113)
		var face := glass_rake * Basis(Vector3.UP, -x * (0.17 if panoramic else 0.37))
		mount.paint(RUBBER, 0.22, 0.5)
		mount.bezel(p, Vector3(w + 0.02, h + 0.024, 0.049), 0.006, face)
		_display(_bench, p + face.z * 0.026, Vector2(w, h), i, face)
		Controls.bezel(mount,_bench,p,face,w,h,i)
	mount.paint(STEEL, 0.64, 0.38)
	mount.taper(COLLIMATOR - DASH - Vector3.RIGHT * 0.178, COLLIMATOR - DASH + Vector3.RIGHT * 0.178, 0.019, 0.019)
	mount.attach(_bench, "BezelAndBus")
	_service_rails()
	var width := 0.208 + 0.016 * _grade
	var height := 0.157 + 0.009 * _grade
	_display(_projector, Vector3.UP * (height * 0.5 + 0.009), Vector2(width, height), 3, Basis.IDENTITY)
	var arms := Loft.new()
	arms.paint(STEEL, 0.75, 0.32)
	for side: float in [-1.0, 1.0]:
		var x := side * 0.5 * width
		arms.taper(Vector3(x, 0, 0), Vector3(x, height + 0.013, 0), 0.009, 0.004, 8)
	arms.taper(Vector3(-width * 0.5, height + 0.009, 0), Vector3(width * 0.5, height + 0.009, 0), 0.004, 0.004, 8)
	arms.attach(_projector, "CollimatorBrackets")

var _calibration := 0.0

# A diagonal pair of telescoping rail cartridges carries the instrument slab
# above the sill. The inner stages travel with the bus, under the two bezels.
func _service_rails() -> void:
	var sleeve := Loft.new()
	var slider := Loft.new()
	var axis := Vector3(0, .307, .209).normalized()
	for side:float in [-1.,1.]:
		var at := Vector3(side * .324, -.096, -.042)
		var exit := DASH + at - axis * .037
		sleeve.paint(DARK, .65, .4)
		sleeve.taper(exit-axis*.49,exit,.032,.032,16)
		sleeve.paint(TITANIUM, .77, .28)
		sleeve.taper(exit-axis*.062,exit,.038,.038,16)
		for k in 3:
			var p := exit-axis*(.012+k*.018)
			sleeve.paint(SAFETY if k == 1 else RUBBER,.44,.37)
			sleeve.taper(p-axis*.008,p,.039,.039,16)
		slider.paint(TITANIUM,.82,.23)
		slider.taper(at-axis*.453,at,.021,.021,16)
		slider.paint(STEEL,.64,.3)
		slider.bezel(at,Vector3(.066,.059,.081),.008)
		slider.paint(SAFETY,.44,.31)
		slider.taper(at-Vector3.RIGHT*.042,at+Vector3.RIGHT*.042,.017,.017,10)
	sleeve.attach(_root,"InstrumentGuideSleeves")
	slider.attach(_bench,"WithdrawalRails")

func readout() -> String:
	return "舱盖 %.1f°    /    校准 %d%%" % [rad_to_deg(_hood.rotation.x), roundi(100.0 * _calibration)]

func drive(_dt: float, _activity: float, power: float, cycle: float, fitting: float) -> void:
	var response := 1.0 + (_grade - 1) * 0.042
	var latch := smoothstep(0.016, 0.066, power)
	var lift := smoothstep(0.052, 0.247, power)
	var current := smoothstep(0.274, 0.494, power)
	var align := smoothstep(0.515, 0.736, power)
	var ready := smoothstep(0.81, 0.963, power)
	var withdrawal := 0.0
	if fitting >= 0.0:
		latch = smoothstep(0.012, 0.086, fitting) * (1.0 - smoothstep(0.784, 0.839, fitting))
		lift = smoothstep(0.073, 0.32, fitting) * (1.0 - smoothstep(0.58, 0.78, fitting))
		withdrawal = smoothstep(0.263, 0.42, fitting) * (1.0 - smoothstep(0.42, 0.587, fitting))
		current = smoothstep(0.57, 0.654, fitting)
		align = smoothstep(0.68, 0.786, fitting)
		ready = smoothstep(0.79, 0.876, fitting) * (1.0 - smoothstep(0.94, 1.0, fitting))
		current *= 1.0 - smoothstep(0.92, 1.0, fitting)
		align *= current
	_calibration = align
	var angle := deg_to_rad([35.0, 38.0, 29.0][_frame] + _grade * 0.61)
	# KX and VX use a short translating carriage before the main lift.
	_hood.position = HINGE + Vector3(0, 0.013 + 0.008 * _frame, -0.017 * _frame) * latch
	_hood.rotation.x = angle * lift + 0.007 * sin(PI * lift)
	_bench.position = DASH + Vector3(0, 0.307, 0.209) * withdrawal
	_projector.rotation.x = lerpf(-1.14 if _grade >= 3 else -0.42, -0.17, current)
	# Paired fifth-generation reference heads search independently and then
	# converge on the combiner's boresight during the final alignment.
	for i in _trackers.size():
		var head := _trackers[i]
		var rest: Basis = head.get_meta("rest")
		var bias := -1.0 if i == 0 else 1.0
		var pan := lerpf(0.36 * sin(3.77 * cycle + bias), bias * 0.336, ready)
		var tilt := lerpf(0.19 * cos(4.41 * cycle + bias), -0.12, ready)
		head.basis = rest * Basis(Vector3.UP, pan * align) * Basis(Vector3.RIGHT, tilt * align)
	for i in _locks.size():
		_locks[i].rotation.x = -0.96 * latch
	for pair: Array in _jacks:
		var a: Vector3 = pair[0]
		var b: Vector3 = _hood.transform * (pair[1] - HINGE)
		var length := a.distance_to(b)
		var axis := (b - a) / length
		var sleeve: MeshInstance3D = pair[2]
		var piston: MeshInstance3D = pair[3]
		var exposed := length - 0.412
		sleeve.position = a + axis * 0.21
		piston.position = b - axis * exposed * 0.5
		sleeve.quaternion = Quaternion(Vector3.UP, axis)
		piston.quaternion = sleeve.quaternion
		sleeve.scale.y = 0.42
		piston.scale.y = exposed
	_flood.light_energy = (0.25 + 0.032 * _grade) * current
	_flood.visible = current > 0.005
	for i in _lamps.size():
		var panel := _lamps[i]
		var boot := smoothstep(i * 0.152, 0.55 + i * 0.15, current)
		panel.set_shader_parameter("boot", boot)
		panel.set_shader_parameter("calibration", align)
		panel.set_shader_parameter("ready", ready)
		panel.set_shader_parameter("elapsed", cycle * response)
