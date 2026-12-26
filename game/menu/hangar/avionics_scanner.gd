extends RefCounted
# A dielectric shell on two sliding pins, a removable RF rack and an
# electronically steered test field. Geometry is local to the hangar only.
const Fab := preload("res://menu/hangar/fabrication.gd")
const Loft := preload("res://menu/hangar/avionics_loft.gd")
const Stencils := preload("res://menu/hangar/avionics_stencils.gd")
const FIELD := preload("res://menu/hangar/avionics_field.gdshader")
const FINISH := preload("res://menu/hangar/avionics_finish.gdshader")
const GASKET := Color("151e23")
const DARK := Color("303b40")
const INOX := Color("96a1a2")
const STEEL_SHADE := Color("677880")
const BRASS := Color("ac8451")
const CERAMIC := Color("c3bfb0")
const FLANGE := -5.676
const RACK := Vector3(0.0, 0.047, -5.798)
const MERIDIANS := 84
# Cross-section at axial stations from the three donor aircraft. The first
# station is invariant under refit. VX uses a broad, faceted chine cross-section.
const PROFILE := [
	[1.0, 0.961, 0.903, 0.817, 0.714, 0.606, 0.492, 0.376, 0.255, 0.127, 0.022],
	[1.0, 0.966, 0.919, 0.856, 0.78, 0.695, 0.593, 0.476, 0.344, 0.197, 0.03],
	[1.0, 0.937, 0.861, 0.78, 0.691, 0.598, 0.495, 0.378, 0.25, 0.133, 0.032]
]
const CHINE := [
	Vector2(0, 1), Vector2(0.32, 1), Vector2(0.56, 0.862), Vector2(0.93, 0.237),
	Vector2(1, 0), Vector2(0.774, -0.536), Vector2(0.373, -0.99), Vector2(0, -1)
]
var _root: Node3D
var _frame: int
var _grade: int
var _skin: ShaderMaterial
var _length: float
var _width: float
var _pivot: Vector3
var _arm: Node3D
var _dome: Node3D
var _pins: Array[Node3D] = []
var _latches: Array[Node3D] = []
var _rack: Node3D
var _antenna: Node3D
var _field: Node3D
var _beam: Node3D
var _guard: Node3D
var _return: MeshInstance3D
var _tile_finish: ShaderMaterial
var _traces: Array[ShaderMaterial] = []
var _scan_angle: float
var _reach: float

func build(host: Node3D, frame: int, level: int, surface: ShaderMaterial, jobs) -> void:
	_root = host
	_frame = frame
	_grade = level
	_skin = surface
	_length = [2.894, 4.142, 2.984][frame] + [0.165, 0.138, 0.109][frame] * (level - 1)
	_width = 0.826 if frame == 2 else 0.711
	_scan_angle = deg_to_rad([28.0, 21.0, 36.0][frame] + 2.2 * (level - 1))
	_reach = [2.054, 2.416, 1.98][frame] + 0.129 * (level - 1)
	_pivot = Vector3(_width + 0.023, -0.014 if frame == 2 else 0.011, FLANGE)
	_arm = Fab.hinge(host, _pivot)
	_arm.name = "ExtractionSlide"
	_dome = Fab.hinge(_arm, Vector3.ZERO)
	_dome.name = "RadomeHinge"
	_rack = Fab.hinge(host, RACK)
	_rack.name = "SensorRack"
	_antenna = Fab.hinge(_rack, Vector3.ZERO)
	_antenna.name = "AESA"
	_laminate(surface, jobs)
	jobs.add(_service_ring)
	jobs.add(_hardpoints)
	_transceiver(jobs)
	jobs.add(_test_field)

func _station(t: float) -> Vector4:
	var idx := clampi(int(t * 10), 0, 9)
	var scale: Array = PROFILE[_frame]
	var k := cubic_interpolate(scale[idx], scale[idx + 1], scale[maxi(0, idx - 1)],
		scale[mini(10, idx + 2)], t * 10.0 - idx)
	var shoulder := sin(PI * t) * (1.0 - t)
	var factor := [0.0, 0.034, 0.029, 0.071, 0.089][_grade - 1] as float
	var w := _width * (k + factor * shoulder)
	var y := lerpf(-0.028 if _frame == 2 else 0.005, -0.13, pow(t, 1.244))
	var top := (0.401 if _frame == 2 else 0.389) * (k + 0.124 * shoulder)
	var lower := (0.319 if _frame == 2 else 0.306) * (k + 0.293 * shoulder)
	return Vector4(w, top, lower, y)

func _point(s: Vector4, t: float, angle: float, trim := 0.0) -> Vector3:
	var x: float
	var y: float
	if _frame == 2:
		var u := wrapf(angle, -PI, PI)
		var v := absf(u) * 7.0 / PI
		var i := mini(int(v), 6)
		var k: Vector2 = CHINE[i].lerp(CHINE[i + 1], v - i)
		x = k.x * signf(u)
		y = k.y
	else:
		x = signf(sin(angle)) * pow(absf(sin(angle)), 0.956)
		var exponent := 1.279 if cos(angle) > 0.0 else 1.105
		y = signf(cos(angle)) * pow(absf(cos(angle)), exponent)
	return Vector3((s.x + trim) * x, s.w + ((s.y if y >= 0.0 else s.z) + trim) * y, FLANGE - t * _length)

func _at(t: float, angle: float, pad := 0.0) -> Vector3:
	return _point(_station(t), t, angle, pad)

func _ring(t: float, trim := 0.0) -> PackedVector3Array:
	var s := _station(t)
	var result := PackedVector3Array()
	for i in range(MERIDIANS + 1):
		result.append(_point(s, t, TAU * i / MERIDIANS, trim))
	return result

func _mount(t: float, theta: float) -> Basis:
	var x := (_at(t, theta + 0.001) - _at(t, theta - 0.001)).normalized()
	var forward := _at(minf(t + 0.002, 1.0), theta) - _at(maxf(t - 0.002, 0.0), theta)
	var y := x.cross(forward).normalized()
	return Basis(x, y, x.cross(y))

func _laminate(surface: ShaderMaterial, jobs) -> void:
	var shell := Loft.new()
	var outer: Array = []
	var inner: Array = []
	for start in [0, 14, 28]:
		jobs.add(_stations.bind(outer, inner, start))
	jobs.add(_fairing.bind(shell, outer))
	jobs.add(_liner.bind(shell, outer, inner))
	jobs.add(_bonds.bind(shell))
	jobs.add(_tip.bind(shell))
	jobs.add(_optics.bind(shell))
	jobs.add(shell.attach.bind(_dome, "DielectricFairing", _pivot, surface))

func _stations(outer: Array, inner: Array, start: int) -> void:
	for i in range(start, mini(start + 14, 41)):
		var t := i / 40.0
		outer.append(_ring(t))
		if i < 37:
			inner.append(_ring(t, -0.024 + 0.011 * t))

func _fairing(shell: Loft, outer: Array) -> void:
	var body:float = [0.3, 0.13, 0.72][_frame]
	# The dielectric nose admits less pigment than the rest of the cowling.
	shell.livery(body, 0.14 + 0.018 * _grade, 0.555 - 0.015 * _grade, 0.41, 0., true)
	shell.skin(outer, true, true)
	shell.cap(outer[-1], Vector3(0, -0.13, FLANGE - _length), Vector3.FORWARD)

func _liner(shell: Loft, outer: Array, inner: Array) -> void:
	shell.paint(Color("4a483e"), 0.08, 0.63)
	shell.skin(inner, false, true)
	shell.cap(inner[-1], Vector3(0, _station(0.9).w, FLANGE - _length * 0.9), Vector3.BACK)
	shell.paint(GASKET, 0.08, 0.59)
	shell.skin([outer[0], inner[0]], false, true)
	for t: float in [0.023, 0.176, 0.385, 0.594, 0.801]:
		shell.paint(Color("706c5d"), 0.21, 0.48)
		var web := -0.024 + 0.011 * t
		shell.skin([_ring(t - 0.005, web + 0.001), _ring(t - 0.003, web - 0.013),
			_ring(t + 0.003, web - 0.013), _ring(t + 0.005, web + 0.001)], false, true)

func _bonds(shell: Loft) -> void:
	var body:float = [0.3, 0.13, 0.72][_frame]
	# Copper braid on the inner surface and very fine lightning diverter
	# strips bonded to the outer skin. These follow the actual section loft.
	for k in 6:
		var a := TAU * (k + 0.5) / 6.0
		var path := PackedVector3Array()
		var bond := PackedVector3Array()
		for j in 26:
			var t := 0.006 + j * 0.033
			path.append(_at(t, a, -0.03 + 0.012 * t))
			bond.append(_at(t, a, 0.001))
		shell.paint(Color("927252"), 0.8, 0.36)
		shell.hose(path, 0.006, 6)
		shell.livery(body, 0.4, 0.42, 0., .25)
		shell.hose(bond, 0.0031, 5)
	shell.livery(0., 0.33, 0.39)
	shell.skin([_ring(0.0, 0.006), _ring(0.005, 0.011), _ring(0.034, 0.011),
		_ring(0.036, 0.002)], true, true)
	shell.paint(INOX, 0.82, 0.31)
	shell.hose(_ring(0.032, 0.011), 0.005, 6)
	for k in 26:
		var theta := TAU * k / 26.0
		var p := _at(0.018, theta, 0.01)
		var n := _mount(0.018, theta).y
		shell.taper(p - n * 0.004, p + n * 0.004, 0.009, 0.007, 8)


func _tip(shell: Loft) -> void:
	# Bonded erosion shield with a narrow isolation joint over the tip.
	shell.livery(0.12, 0.32, 0.421, 0.22)
	shell.skin([_ring(0.914, 0.0005), _ring(0.916, 0.0024), _ring(0.957, 0.002),
			_ring(0.993, 0.0017), _ring(1., 0.0005)], true, true)
	shell.paint(STEEL_SHADE, 0.69, 0.32)
	shell.hose(_ring(0.916, 0.0024), 0.0023, 6)
	var tip := Vector3(0.0, -0.13, FLANGE - _length)
	if _frame == 1:
		# Supersonic interceptor air-data probe with static ports.
		shell.paint(INOX, 0.9, 0.27)
		shell.taper(tip + Vector3.BACK * 0.084, tip + Vector3.FORWARD * 0.133, 0.041, 0.019, 24)
		shell.taper(tip + Vector3.FORWARD * 0.132, tip + Vector3.FORWARD * 0.633, 0.019, 0.008, 20)
		shell.paint(GASKET, 0.26, 0.52)
		for k in 3:
			var port := tip + Vector3.FORWARD * (0.234 + k * 0.039)
			shell.taper(port, port + Vector3.FORWARD * 0.007, 0.0174 - 0.00079 * k, 0.0174 - 0.00079 * k)
		if _grade >= 4:
			for k in 4:
				var normal := Vector3(cos(PI * 0.5 * k), sin(PI * 0.5 * k), 0)
				var a := tip + Vector3.FORWARD * 0.142
				shell.paint(STEEL_SHADE, 0.8, 0.28)
				shell.taper(a, a + normal * 0.061 + Vector3.BACK * 0.014, 0.007, 0.006, 8)
	else:
		shell.livery(0., 0.47, 0.33)
		shell.taper(tip + Vector3.BACK * 0.034, tip + Vector3.FORWARD * 0.022, 0.022, 0.006)

func _optics(shell: Loft) -> void:
	for side: float in [-1.0, 1.0]:
		var theta: float = side * [1.28, 1.33, 1.096][_frame]
		var t := 0.108
		var basis := _mount(t, theta)
		var port := _at(t, theta, 0.0)
		shell.livery(0., 0.33, 0.43)
		shell.bezel(port, Vector3(0.092, 0.033, 0.219), 0.011, basis)
		shell.paint(STEEL_SHADE, 0.78, 0.32)
		shell.taper(port + basis.y * 0.016, port + basis.y * 0.022, 0.027, 0.021)
		shell.paint(GASKET, 0.16, 0.44)
		shell.taper(port + basis.y * 0.022, port + basis.y * 0.024, 0.012, 0.012)
		if _grade >= 2:
			# Two discrete side-looking receiver windows, with a milled perimeter.
			t = [0.198, 0.184, 0.241][_frame]
			theta = side * [0.95, 1.103, 0.77][_frame]
			basis = _mount(t, theta)
			port = _at(t, theta)
			var size := 0.052 if _frame == 2 else 0.083
			shell.livery(0., 0.51, 0.37)
			shell.bezel(port, Vector3(0.184, size, 0.358), 0.029, basis, 0.012)
			var lens := port + basis.y * size * 0.49
			shell.paint(DARK, 0.56, 0.25)
			shell.taper(lens, lens + basis.y * 0.027, 0.075, 0.061, 12)
			shell.paint(Color("284658"), 0.62, 0.091)
			shell.taper(lens + basis.y * 0.027, lens + basis.y * 0.033, 0.052, 0.046, 24)
			shell.paint(Color("526864"), 0.49, 0.12)
			shell.taper(lens + basis.y * 0.033, lens + basis.y * 0.035, 0.026, 0.021, 24)
		if _grade >= 4:
			# Broadband flank apertures. VX recesses the window into each chine.
			theta = side * [1.89, 1.992, 2.08][_frame]
			t = [0.223, 0.278, 0.193][_frame]
			basis = _mount(t, theta)
			var pos := _at(t, theta)
			var length: float = _length * [0.268, 0.226, 0.241][_frame]
			var raised := 0.029 if _frame == 2 else 0.049
			shell.livery(0., 0.35, 0.4)
			shell.bezel(pos, Vector3(0.149, raised * 2.0, length), 0.025, basis, 0.019)
			shell.paint(Color("172c36"), 0.45, 0.24)
			shell.bezel(pos + basis.y * raised, Vector3(0.095, 0.013, length * 0.68), 0.005, basis)
			shell.paint(STEEL_SHADE, 0.66, 0.32)
			for k in 3:
				shell.bezel(pos + basis.y * (raised + 0.007) + basis.z * ((k - 1) * length * 0.176),
					Vector3(0.097, 0.009, 0.013), 0.004, basis)
	if _grade >= 3:
		# The forward EO housing shares the datum of the ceramic skin. Its
		# facets wrap a large tracking objective and a separate narrow-FOV optic.
		var t := [0.158, 0.125, 0.132][_frame] as float
		var basis := _mount(t, PI)
		var p := _at(t, PI) - basis.y * 0.019
		var w := 0.315 if _grade < 5 else 0.407
		var h := [0.191, 0.173, 0.146][_frame] as float
		var z: float = _length * [0.168, 0.135, 0.163][_frame]
		var fairing: Array = []
		for dimension: Vector3 in [Vector3(0.59, 0.21, -0.63), Vector3(0.87, 0.85, -0.39),
				Vector3(1, 1, -0.16), Vector3(0.94, 0.91, 0.26), Vector3(0.57, 0.16, 0.69)]:
			var station := p + basis.z * dimension.z * z
			var u := basis.x * w * 0.5 * dimension.x
			var v := basis.y * h * dimension.y
			fairing.append(PackedVector3Array([station - u - basis.y * 0.036, station - u + v * 0.54,
				station - u * 0.59 + v, station + u * 0.59 + v, station + u + v * 0.54,
				station + u - basis.y * 0.036]))
		shell.livery(0., 0.52, 0.4)
		for j in 4:
			if j == 1:
				shell.paint(Color("18313b"), 0.61, 0.12)
			elif j == 2:
				shell.paint(STEEL_SHADE, 0.53, 0.32)
			shell.skin([fairing[j], fairing[j + 1]])
		shell.plate(fairing[0], -basis.z)
		shell.plate(fairing[4], basis.z)
		for side: float in [-1.0, 1.0]:
			var at := p + basis.x * w * 0.192 * side + basis.y * h * 0.51 - basis.z * z * 0.438
			var axis := (basis.y * 0.62 - basis.z * 0.78).normalized()
			var r := w * (0.136 if side < 0 else 0.098)
			shell.paint(GASKET, 0.25, 0.29)
			shell.taper(at - axis * 0.051, at + axis * 0.027, r * 1.2, r, 20)
			shell.paint(Color("315664") if side < 0 else Color("786241"), 0.61, 0.12)
			shell.taper(at + axis * 0.026, at + axis * 0.032, r * 0.85, r * 0.7, 24)
	if _grade == 5:
		# Flush top fairing carries a paired optical warning head.
		var t := [0.115, 0.104, 0.089][_frame] as float
		var basis := _mount(t, 0.0)
		var top := _at(t, 0.0)
		shell.livery(1., 0.48, 0.37)
		shell.bezel(top, Vector3(0.269, 0.119, 0.425), 0.043, basis, 0.017)
		for side: float in [-1.0, 1.0]:
			var port := top + basis.x * side * 0.061 + basis.y * 0.027 - basis.z * 0.155
			var rear := (basis.z - basis.y * 0.449).normalized()
			shell.paint(GASKET, 0.22, 0.34)
			shell.taper(port, port - 0.087 * rear, 0.056, 0.042, 12)
			shell.paint(Color("385863"), 0.68, 0.097)
			shell.taper(port - 0.087 * rear, port - 0.094 * rear, 0.036, 0.033, 20)

func _service_ring() -> void:
	var bulkhead := Loft.new()
	var lip := _ring(0.0, 0.012)
	var back := PackedVector3Array()
	var front := PackedVector3Array()
	var inside := PackedVector3Array()
	for point: Vector3 in lip:
		back.append(point + Vector3.BACK * 0.088 + Vector3(point.x, point.y, 0) * 0.01)
		front.append(point + Vector3.BACK * 0.015)
		inside.append(Vector3(point.x * 0.94, point.y * 0.93, FLANGE + 0.007))
	bulkhead.livery(0., 0.59, 0.34)
	bulkhead.skin([back, front, inside], true, true)
	bulkhead.paint(GASKET, 0.12, 0.51)
	bulkhead.cap(inside, Vector3(0.0, 0.041, FLANGE + 0.007), Vector3.FORWARD)
	bulkhead.hose(inside, 0.012, 6)
	bulkhead.paint(INOX, 0.87, 0.28)
	bulkhead.hose(front, 0.006, 6)
	for k in 24:
		var pos := _at(0, TAU * (k + 0.5) / 24.0, -0.032)
		var stud := pos + Vector3.BACK * 0.006
		bulkhead.paint(BRASS if k % 6 == 1 else INOX, 0.83, 0.24)
		bulkhead.taper(stud, stud + Vector3.FORWARD * 0.011, 0.011, 0.009, 6)
	for side: float in [-1.0, 1.0]:
		var anchor := Vector3(0.507 * side, 0.039, -5.662)
		bulkhead.paint(STEEL_SHADE, 0.73, 0.29)
		bulkhead.bezel(anchor, Vector3(0.144, 0.213, 0.143), 0.047)
		for i in 4:
			var a := anchor + Vector3(side * 0.011, -0.064 + i * 0.044, -0.076)
			bulkhead.paint(BRASS if i == 1 else INOX, 0.82, 0.36)
			bulkhead.taper(a, a + Vector3.FORWARD * 0.019, 0.015, 0.011, 8)
	var plate := Vector3(0, 0.306, FLANGE)
	bulkhead.paint(STEEL_SHADE, 0.68, 0.34)
	bulkhead.bezel(plate, Vector3(0.192, 0.064, 0.024), 0.008)
	var id_card := QuadMesh.new()
	id_card.size = Vector2(0.177, 0.056)
	var label := Fab.mesh_node(_root, id_card, Stencils.plate(_frame, _grade, false), plate + Vector3.FORWARD * 0.013)
	label.rotation.y = PI
	label.set_meta("no_scan", true)
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bulkhead.attach(_root, "PressureBulkhead",Vector3.ZERO,_skin)

func _hardpoints() -> void:
	var anchor := Loft.new()
	var slider := Loft.new()
	var bracket := Loft.new()
	var hinge := _pivot + Vector3(0.015, 0, 0)
	for side: float in [-1.0, 1.0]:
		var p := _pivot + Vector3(-0.017, side * 0.054, 0.018)
		anchor.livery(0., 0.54, 0.39)
		anchor.bezel(p + Vector3(-0.035, 0, 0.113), Vector3(0.153, 0.088, 0.221), 0.024)
		anchor.paint(STEEL_SHADE, 0.74, 0.31)
		anchor.taper(p, p + Vector3.BACK * 0.211, 0.027, 0.031, 16)
		var pin := Fab.beam(_root, p, p + Vector3.FORWARD * 0.026, 0.015, Fab.metal(INOX, 0.82, 0.21))
		_pins.append(pin)
		slider.paint(DARK, 0.81, 0.34)
		slider.bezel(p + Vector3.RIGHT * 0.02, Vector3(0.069, 0.039, 0.061), 0.008)
		slider.taper(hinge + Vector3.UP * side * 0.041, hinge + Vector3.UP * side * 0.089, 0.025, 0.025, 16)
	bracket.paint(STEEL_SHADE, 0.88, 0.29)
	bracket.taper(hinge - Vector3.UP * 0.038, hinge + Vector3.UP * 0.038, 0.033, 0.033, 20)
	bracket.bezel(_pivot + Vector3(-0.035, 0, -0.041), Vector3(0.12, 0.064, 0.096), 0.011)
	slider.paint(INOX, 0.87, 0.22)
	slider.taper(hinge - Vector3.UP * 0.101, hinge + Vector3.UP * 0.101, 0.019, 0.019, 14)
	anchor.attach(_root, "SlideSockets",Vector3.ZERO,_skin)
	slider.attach(_arm, "DualGuideYoke", _pivot)
	bracket.attach(_dome, "RadomeTrunnion", _pivot)
	for a: float in [-0.76, -1.79, 2.448]:
		var point := _at(0.0, a, 0.008)
		var latch := Fab.hinge(_root, point + Vector3.BACK * 0.082)
		latch.basis = _mount(0.0, a)
		var shoe := Loft.new()
		shoe.paint(STEEL_SHADE, 0.66, 0.37)
		shoe.bezel(Vector3(0, 0.009, -0.052), Vector3(0.059, 0.028, 0.139), 0.009)
		shoe.paint(INOX, 0.82, 0.29)
		shoe.taper(Vector3(-0.038, 0, 0), Vector3(0.038, 0, 0), 0.014, 0.014)
		shoe.attach(latch, "OverCentreCam")
		latch.set_meta("rest", latch.basis)
		_latches.append(latch)

func _rim_point(a: float) -> Vector2:
	var p := Vector2(sin(a), cos(a))
	if _frame == 1:
		p.y = clampf(1.095 * p.y, -1.0, 1.0)
	elif _frame == 2:
		# The flying-wing aperture uses the available width under the chines.
		var q := p.abs()
		p /= maxf(maxf(q.x, q.y), 0.628 * (q.x + q.y))
	return p

func _ellipse(rx: float, ry: float, z: float, antenna := true) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i in 61:
		var a := TAU * i / 60.0
		var p := _rim_point(a) if antenna else Vector2(sin(a), cos(a))
		points.append(Vector3(p.x * rx, p.y * ry, z))
	return points

func _transceiver(jobs) -> void:
	var feed := Loft.new()
	var w := 0.378 + 0.015 * _grade + (0.027 if _frame == 2 else 0.0)
	var h := 0.184 + 0.008 * _grade
	jobs.add(_cold_plate)
	jobs.add(_flange.bind(w,h))
	jobs.add(_tiles.bind(feed,w,h,false))
	jobs.add(_tiles.bind(feed,w,h,true))
	_tile_finish = ShaderMaterial.new()
	_tile_finish.shader = FINISH
	jobs.add(feed.attach.bind(_antenna, "TransmitReceiveTiles", Vector3.ZERO, _tile_finish))

func _cold_plate() -> void:
	var frame := Loft.new()
	# Four long service rails remain captured by the bulkhead during removal.
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			var axis := Vector3(0.337 * sx, 0.104 * sy, 0.5)
			frame.paint(INOX, 0.88, 0.26)
			frame.taper(axis, axis + Vector3.FORWARD * 0.545, 0.015, 0.015, 12)
			frame.paint(DARK, 0.78, 0.29)
			frame.taper(axis + Vector3.FORWARD * 0.344, axis + Vector3.FORWARD * 0.535, 0.027, 0.027)
	frame.paint(STEEL_SHADE, 0.72, 0.38)
	frame.bezel(Vector3(0, 0, 0.051), Vector3(0.723, 0.29, 0.132), 0.066)
	frame.paint(GASKET, 0.29, 0.46)
	frame.bezel(Vector3(0, 0, 0.137), Vector3(0.626, 0.254, 0.073), 0.029)
	for i in range(5 + _grade):
		var p := Vector3(-0.303 + 0.606 * i / (4 + _grade), 0, 0.052)
		frame.paint(STEEL_SHADE if i % 2 else INOX, 0.73, 0.32)
		frame.bezel(p, Vector3(0.018, 0.321, 0.109), 0.006)
	for side: float in [-1.0, 1.0]:
		var hose := PackedVector3Array()
		for j in 17:
			var a := PI * (j / 16.0 - 0.5)
			hose.append(Vector3(side * (0.281 + 0.065 * cos(a)), sin(a) * 0.152, 0.077 + 0.132 * cos(a)))
		frame.paint(BRASS, 0.78, 0.35)
		frame.hose(hose, 0.012)
	frame.attach(_rack, "ColdPlateAndGuides")

func _flange(w:float,h:float) -> void:
	var sink := Loft.new()
	# A three-stage machined rim shields the edge modules. Face tiles stand
	# proud of a separate graphite backplane, so oblique views show real relief.
	var ring := [_ellipse(w - 0.034, h - 0.034, 0.029), _ellipse(w, h, -0.002),
		_ellipse(w, h, -0.067), _ellipse(w - 0.013, h - 0.013, -0.079),
		_ellipse(w - 0.025, h - 0.025, -0.079), _ellipse(w - 0.025, h - 0.025, -0.063)]
	sink.paint(DARK, 0.79, 0.35)
	sink.skin([ring[0], ring[1], ring[2]], true, true)
	sink.cap(ring[0], Vector3(0, 0, 0.029), Vector3.BACK)
	sink.paint(INOX, 0.84, 0.28)
	sink.skin([ring[2], ring[3], ring[4], ring[5]], true, true)
	sink.paint(GASKET, 0.35, 0.43)
	sink.cap(ring[5], Vector3(0, 0, -0.063), Vector3.FORWARD)
	sink.paint(BRASS, 0.77, 0.29)
	sink.hose(_ellipse(w - 0.031, h - 0.031, -0.069), 0.006, 6)
	for i in 30:
		var a := TAU * i / 30.0
		var p := _rim_point(a)
		var bolt := Vector3((w - 0.019) * p.x, (h - 0.019) * p.y, -0.082)
		sink.paint(DARK if i % 5 else BRASS, 0.79, 0.31)
		sink.taper(bolt, bolt + Vector3.BACK * 0.008, 0.004, 0.006, 6)
	sink.attach(_antenna, "ApertureFlange")

func _tiles(feed:Loft,w:float,h:float,upper:bool) -> void:
	var pitch := [0.046, 0.04, 0.036, 0.033, 0.029][_grade - 1] as float
	var radius := pitch * 0.475
	var rows := ceili(h / (pitch * 0.866))
	var cols := ceili(w / pitch)
	for row in range(0 if upper else -rows, rows + 1 if upper else 0):
		for col in range(-cols, cols + 1):
			var x := (col + 0.5 * (row & 1)) * pitch
			var y := row * pitch * 0.866
			var xy := Vector2(x / (w - 0.041 - radius), y / (h - 0.041 - radius))
			var footprint := _rim_point(atan2(xy.x, xy.y))
			if xy.length_squared() > footprint.length_squared():
				continue
			var group := posmod(row + 2 * col, 7)
			var p := Vector3(x, y, -0.064)
			var dye: Color = [BRASS, Color("b5976e"), Color("908971")][_frame]
			var divider := posmod(row, 5) == 0 or posmod(col, 7) == 0
			var finish := dye.lerp(DARK, 0.56) if divider else dye.lerp(STEEL_SHADE, group * 0.052)
			feed.paint(finish, 0.62, 0.409)
			feed.taper(p, p + Vector3.FORWARD * 0.012, radius, radius * 0.91, 6)
			if _grade >= 3 and group == 0:
				feed.paint(Color("e7ca8f"), 0.76, 0.25)
				feed.taper(p + Vector3.FORWARD * 0.012, p + Vector3.FORWARD * 0.015, radius * 0.5, radius * 0.4, 6)

func _signal(kind: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = FIELD
	mat.set_shader_parameter("geometry", kind)
	mat.set_shader_parameter("tint", [Color("69c6d6"), Color("71bde9"), Color("70cdb5")][_frame])
	mat.render_priority = 4 if kind == 2 else (1 if kind == 1 else 2)
	_traces.append(mat)
	return mat

func _test_field() -> void:
	_field = Fab.hinge(_antenna, Vector3.FORWARD * 0.093)
	# Deliberate depression in the virtual test bay keeps the scan below the
	# hinged radome at full extension and away from the camera-facing skin.
	_field.rotation.x = -0.291 - 0.031 * _frame
	_field.name = "ElectronicSteeringTest"
	_field.set_meta("no_scan", true)
	_beam = Fab.hinge(_field, Vector3.ZERO)
	var grid := Loft.new()
	var fan: Array = []
	for n in range(3):
		var ring := PackedVector3Array()
		var r: float = _reach * [0.017, 0.497, 1.0][n]
		for i in 33:
			var azimuth := lerpf(-_scan_angle, _scan_angle, i / 32.0)
			ring.append(Vector3(r * sin(azimuth), 0.0, -r * cos(azimuth)))
		fan.append(ring)
	grid.skin(fan)
	var sheet := grid.attach(_field, "RangeGates", Vector3.ZERO, _signal(1))
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lobe := Loft.new()
	var frustum: Array = []
	for i in 9:
		var a := i * 0.125
		var width := [0.24, 0.17, 0.305][_frame] as float
		width *= 1.0 - 0.072 * (_grade - 1)
		var half_span := lerpf(0.126, width, a) * (1.0 + 0.19 * sin(a * PI))
		frustum.append(_ellipse(half_span, half_span * 0.65, -a * _reach, false))
	lobe.skin(frustum, true, true)
	var field_mesh := lobe.attach(_beam, "MainLobe", Vector3.ZERO, _signal(0))
	field_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _grade == 5:
		_guard = Fab.hinge(_field, Vector3.ZERO)
		_guard.name = "CounterScanningGuardBeam"
		var secondary := Fab.mesh_node(_guard, field_mesh.mesh, _signal(3))
		secondary.scale = Vector3(0.67, 0.53, 0.96)
		secondary.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad := QuadMesh.new()
	quad.size = Vector2(0.624, 0.624)
	_return = Fab.mesh_node(_beam, quad, _signal(2), Vector3.FORWARD * _reach * 0.876)
	_return.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func coupling() -> Transform3D:
	var pad := Vector3(0, -.184 - .008 * _grade, -.035)
	return _antenna.global_transform.translated_local(pad)

func readout() -> String:
	if not _beam.visible:
		return "雷达罩 %.1f°" % absf(rad_to_deg(_dome.rotation.y))
	return "波束方位 %+.1f°" % rad_to_deg(_beam.rotation.y)

func drive(_dt: float, _activity: float, power: float, cycle: float, fitting: float) -> void:
	var response := 1.0 + (_grade - 1) * 0.047
	var latch := smoothstep(0.018, 0.061, power)
	var extract := smoothstep(0.043, 0.104, power)
	var opening := smoothstep(0.088, 0.235, power)
	var out := smoothstep(0.181, 0.25, power)
	var search := smoothstep(0.272, 0.48, power)
	var track := smoothstep(0.52, 0.734, power)
	var locked := smoothstep(0.818, 0.959, power)
	var removal := 0.0
	if fitting >= 0.0:
		latch = smoothstep(0.02, 0.084, fitting) * (1.0 - smoothstep(0.783, 0.846, fitting))
		extract = smoothstep(0.055, 0.142, fitting) * (1.0 - smoothstep(0.731, 0.797, fitting))
		opening = smoothstep(0.126, 0.315, fitting) * (1.0 - smoothstep(0.578, 0.754, fitting))
		out = smoothstep(0.238, 0.311, fitting) * (1.0 - smoothstep(0.562, 0.657, fitting))
		removal = smoothstep(0.29, 0.42, fitting) * (1.0 - smoothstep(0.42, 0.572, fitting))
		search = 0.0
		track = 0.0
		locked = 0.0
	for latch_node in _latches:
		var base: Basis = latch_node.get_meta("rest")
		latch_node.basis = base * Basis(Vector3.RIGHT, 1.0 * latch)
	var travel := [0.28, 0.331, 0.374][_frame] * extract as float
	_arm.position = _pivot + Vector3.FORWARD * travel
	for i in 2:
		var p := _pivot + Vector3(-0.017, (2 * i - 1) * 0.054, 0.018)
		var distance := 0.026 + travel
		_pins[i].position = p + Vector3.FORWARD * distance * 0.5
		_pins[i].scale.y = distance
	_dome.rotation.y = -deg_to_rad([96.0, 91.0, 94.0][_frame]) * opening - 0.015 * sin(opening * TAU)
	_rack.position = RACK + Vector3.FORWARD * (0.285 + 0.023 * _grade) * out
	_antenna.position = Vector3.FORWARD * 0.38 * removal
	_antenna.rotation.x = (0.079 + 0.037 * _frame) * out + 0.186 * removal
	var rate: float = cycle * [2.81, 3.34, 2.51][_frame] * response
	var oscillation := sin(rate)
	if _frame == 1:
		# Nearly constant angular velocity during the interceptor's search.
		oscillation = asin(0.984 * sin(rate)) * 0.712
	elif _frame == 2:
		# Dwell on alternating sectors instead of following the NF sweep.
		oscillation = 0.73 * tanh(2.51 * sin(rate)) + 0.26 * sin(rate * 3.0)
	var aim := lerpf(oscillation, 0.32 + 0.105 * sin(cycle * 3.15) * (1.0 - locked), track)
	# The backplate stays stationary: only the emitted principal lobe scans.
	_beam.rotation.y = -aim * _scan_angle
	_beam.rotation.x = (0.028 * _frame + 0.046 * sin(cycle * 2.07) * (1.0 - locked)) * search
	_beam.scale.x = lerpf(1.44, 0.89, locked)
	if _guard:
		_guard.rotation.y = lerpf(oscillation * _scan_angle, _beam.rotation.y, track)
		_guard.visible = track < 1.0
	_field.visible = search > 0.006
	_return.visible = track > 0.01
	_tile_finish.set_shader_parameter("feed_position", aim * 0.42)
	_tile_finish.set_shader_parameter("test_power", search)
	for shader in _traces:
		shader.set_shader_parameter("signal_power", search)
		shader.set_shader_parameter("tracked", track)
		shader.set_shader_parameter("locked", locked)
		shader.set_shader_parameter("elapsed", cycle * response)
