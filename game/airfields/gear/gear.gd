extends Node3D
## Aircraft coordinates, in metres. At rest all four tyre treads touch
## y = -HEIGHT. Dynamics and the offline GLB assembler share these values.
const HEIGHT = [2.28, 2.36, 2.32]
const TRAVEL = [0.28, 0.31, 0.30]
const RADIUS = [0.385, 0.410, 0.400]
const NOSE_Z = [-4.50, -4.76, -4.38]
const MAIN_Z = [1.38, 1.48, 1.34]
const TRACK = [2.18, 2.21, 2.22] # Centreline to main tyre
const NOSE_RADIUS := 0.274
const PARK_LOAD := 0.65
const TYRE_R := 0.385
const LINK := 0.397
const LIFT_AXIS := Vector3.RIGHT
const HOOK_HOME := 2.345
const HOOK_RUN := 3.45

# Each hydraulic pair has two fixed-length solids. Their outer ends stay
# pinned to the clevises, and the piston slides inside the barrel.
class Cylinder:
	var barrel: Node3D
	var rod: Node3D
	var length_scale: float

	func _init(parent: Node3D, label: String, ratio: float = 1.0) -> void:
		var prefix := String(parent.name) + label
		barrel = parent.get_node(prefix + "Cylinder")
		rod = parent.get_node(prefix + "Piston")
		length_scale = ratio

	func align(a: Vector3, b: Vector3) -> void:
		var d := b - a
		var axis := Basis(Vector3.RIGHT, atan2(-d.y, d.z))
		axis.z *= length_scale
		barrel.transform = Transform3D(axis, a)
		rod.transform = Transform3D(axis, b)


class Strut:
	var nose: bool
	var base_y: float
	var inner: Node3D
	var outer: Node3D
	var inner_shut: Basis
	var outer_shut: Basis
	var crown: Node3D
	var sleeve: Node3D
	var axle: Node3D
	var wheel: Node3D
	var twin: Node3D
	var upper: Node3D
	var lower: Node3D
	var drag: Cylinder
	var moving: Array[Node3D] = []
	var exposed := true

	func _init(station: Node3D, is_nose: bool) -> void:
		nose = is_nose
		base_y = station.position.y
		var key := String(station.name)
		inner = station.get_node(key + "Inner")
		outer = station.get_node(key + "Outer")
		if nose:
			var well: Node3D = station.get_node(key + "Well")
			inner_shut = well.basis * Basis.from_scale(Vector3(-1., 1., 1.))
			outer_shut = well.basis
		else:
			inner_shut = Basis.IDENTITY
			outer_shut = Basis.IDENTITY
		crown = station.get_node(key + "Crown")
		sleeve = station.get_node(key + "Sleeve")
		axle = station.get_node(key + "Axle")
		wheel = station.get_node(key + "Wheel")
		upper = station.get_node(key + "Upper")
		lower = station.get_node(key + "Lower")
		drag = Cylinder.new(station, "Drag", 1.235 if nose else 1.0)
		moving = [crown, sleeve, axle, wheel, upper, lower, drag.barrel, drag.rod]
		if nose:
			twin = station.get_node(key + "WheelL")
			moving.append(twin)

	func doors(extension: float) -> void:
		var spread := smoothstep(0.015, 0.26, extension)
		inner.basis = inner_shut * Basis(Vector3.BACK, deg_to_rad(78. if nose else -84.) * spread)
		outer.basis = outer_shut * Basis(Vector3.BACK, deg_to_rad(78. if nose else 82.) * spread)
		# Once completely nested, the liner occludes the strut. Stop
		# submitting its surfaces and shadow casters while the doors close.
		var uncover := extension > 0.15
		if uncover != exposed:
			exposed = uncover
			for part in moving:
				part.visible = uncover


class Fowler:
	var base: Node3D
	var mount: Transform3D
	var panel: Node3D
	var wing: Node3D

	func _init(station: Node3D, shell_wing: Node3D) -> void:
		base = station
		mount = base.transform
		panel = station.get_node(String(station.name) + "Panel")
		wing = shell_wing

	func apply(amount: float) -> void:
		if wing != null:
			# Same pivot and bending as the current parent aircraft wing.
			var pivot := wing.position
			base.transform = Transform3D(wing.basis, pivot - wing.basis * pivot) * mount
		panel.transform = Transform3D(Basis(Vector3.RIGHT, .50 * amount), Vector3(0., -.083, .265) * amount)


class NativeFlap:
	var part: Node3D
	var axis: Vector3
	var from_shell: Basis
	var applied: Basis

	func _init(existing: Node3D, side: float) -> void:
		part = existing
		axis = Vector3(1., -.036 * side, .308 * side).normalized()
		from_shell = part.basis
		applied = from_shell

	func apply(amount: float) -> void:
		# NF already has articulated ailerons. Compose with the flight
		# controller and avoid compounding when the pose is sampled twice.
		if not part.basis.is_equal_approx(applied):
			from_shell = part.basis
		applied = Basis(axis, .49 * amount) * from_shell
		part.basis = applied


static var _parked_asset: PackedScene
var _kit: Node3D
var _frame: int
var _struts: Array[Strut] = []
var _fowlers: Array[Fowler] = []
var _native: Array[NativeFlap] = []
var _panel: Node3D
var _lift: Cylinder
var _hook_arm: Node3D
var _hook_shoe: Node3D
var _pull: Cylinder
var _last_extension := -1.
var _last_brake := -1.
var _last_hook := -1.


func _init() -> void:
	add_to_group("undercarriage")


func _mount(source: PackedScene, label: String, frame: int) -> void:
	for leaf in _native:
		leaf.apply(0.)
	_native.clear()
	_fowlers.clear()
	_struts.clear()
	if _kit != null:
		_kit.free()
	_pull = null
	_last_extension = -1.
	_last_brake = -1.
	_last_hook = -1.
	_frame = frame
	var collection := source.instantiate()
	_kit = collection.get_node(label + str(frame))
	collection.remove_child(_kit)
	collection.free()
	_kit.position = Vector3.ZERO
	add_child(_kit)


func build_parked(frame: int) -> void:
	# Static visitors use a single merged surface and skip all pose code.
	if _parked_asset == null:
		_parked_asset = load("res://airfields/gear/parked.glb")
	_mount(_parked_asset, "Park", frame)
	var gear_mesh := _kit as MeshInstance3D
	gear_mesh.visibility_range_end = 560.
	gear_mesh.visibility_range_end_margin = 30.


func build(frame: int, economy: bool) -> void:
	var source: PackedScene = load("res://airfields/gear/gear_lite.glb") if economy else load("res://airfields/gear/gear.glb")
	_mount(source, "Kit", frame)
	var suffix := str(frame)
	for name_tag in ["Port", "Star", "Nose"]:
		_struts.append(Strut.new(_kit.get_node(name_tag + suffix), name_tag == "Nose"))
	var speed: Node3D = _kit.get_node("Speed" + suffix)
	_panel = speed.get_node("Speed" + suffix + "Panel")
	_lift = Cylinder.new(speed, "Lift")
	var tail: Node3D = _kit.get_node("Hook" + suffix)
	_hook_arm = tail.get_node("Hook" + suffix + "Arm")
	_hook_shoe = tail.get_node("Hook" + suffix + "Point")
	_pull = Cylinder.new(tail, "Pull")
	var aircraft := get_parent()
	for side in ["L", "R"]:
		if frame == 0:
			var flap := aircraft.find_child("Flap" + side, true, false) as Node3D if aircraft else null
			if flap:
				_native.append(NativeFlap.new(flap, -1. if side == "L" else 1.))
		else:
			var wing := aircraft.find_child("Wing" + side, true, false) as Node3D if aircraft else null
			for strip in range(1 if frame == 1 else 2):
				var station: Node3D = _kit.get_node("Fowler" + side + str(strip) + suffix)
				_fowlers.append(Fowler.new(station, wing))
	pose(1., PARK_LOAD, 0., 0., 0., 0.)
	hook(0.)

func _leg(strut: Strut, extension: float, height: float, roll: float, steer: float) -> void:
	var nose := strut.nose
	var folded := 1. - smoothstep(.18 if nose else .16, 1. if nose else .95, extension)
	var hinge := Basis(LIFT_AXIS, deg_to_rad(-98. if nose else 98.) * folded)
	var yaw := -24. * steer * smoothstep(.75, 1., extension) if nose else 88. * folded
	var steering := hinge * Basis(Vector3.UP, deg_to_rad(yaw))
	var main_radius: float = RADIUS[_frame]
	var radius := NOSE_RADIUS if nose else main_radius
	var length := height - radius + strut.base_y
	var hub := hinge * Vector3(0., -length, 0.)
	strut.crown.basis = hinge
	strut.sleeve.transform = Transform3D(hinge, hub)
	strut.axle.transform = Transform3D(steering, hub)
	var spin := steering * Basis(LIFT_AXIS, -fposmod(roll * main_radius / radius, TAU))
	spin = spin * Basis.from_scale(Vector3.ONE * (radius / TYRE_R))
	var seat := steering.x * (.137 if nose else .245)
	strut.wheel.transform = Transform3D(spin, hub + seat)
	if nose:
		spin.x = -spin.x
		strut.twin.transform = Transform3D(spin, hub - seat)

	# Pin centres are .397 m apart on both arms. Solve the common knee
	# before applying the retraction hinge. No link stretches on touchdown.
	var top := Vector3(0., -.927 if nose else -.694, .107)
	var foot := Vector3(0., (.340 if nose else .172) - length, .107)
	var half_drop := (top.y - foot.y) * .5
	var knee := atan2(half_drop, sqrt(maxf(0., LINK * LINK - half_drop * half_drop)))
	strut.upper.transform = Transform3D(hinge * Basis(LIFT_AXIS, knee), hinge * top)
	strut.lower.transform = Transform3D(hinge * Basis(LIFT_AXIS, -knee), hinge * foot)
	if nose:
		strut.drag.align(Vector3(0., -.303, 2.107), hinge * Vector3(0., -.810, .110))
	else:
		strut.drag.align(Vector3(0., -.247, -1.680), hinge * Vector3(0., -.648, -.110))


## Called after the parent poses the wing controls. wheel_angle is positive
## forward displacement in radians of the main wheel. The nose tyre is smaller.
func pose(extension: float, compression: float, wheel_angle: float, brake: float, flap: float, steer: float) -> void:
	if _struts.is_empty():
		return
	var travel: float = TRAVEL[_frame]
	var height: float = HEIGHT[_frame] + (PARK_LOAD - clampf(compression, 0., 1.)) * travel
	var e := clampf(extension, 0., 1.)
	var needs_pose := e > .15 or _last_extension > .15
	if e != _last_extension:
		for strut in _struts:
			strut.doors(e)
		_last_extension = e
	if needs_pose:
		for strut in _struts:
			_leg(strut, e, height, wheel_angle, clampf(steer, -1., 1.))
	var b := clampf(brake, 0., 1.)
	if b != _last_brake:
		var deck := Basis(LIFT_AXIS, .125)
		_panel.basis = Basis(LIFT_AXIS, .125 - .79 * b)
		_lift.align(deck * Vector3(0., -.095, .679), _panel.basis * Vector3(0., -.097, 1.32))
		_last_brake = b
	var deflection := clampf(flap, 0., 1.)
	for leaf in _native:
		leaf.apply(deflection)
	for strip in _fowlers:
		strip.apply(deflection)


## At full deployment HookPoint coincides with the wire solver's contact
## (0, -HEIGHT[frame] + .04, 6.30) in aircraft space.
func hook(extension: float) -> void:
	var t := clampf(extension, 0., 1.)
	if _pull == null or t == _last_hook:
		return
	_last_hook = t
	var drop: float = HEIGHT[_frame] - .04 - .721
	var angle := lerpf(-.215, atan2(drop, HOOK_RUN), t)
	var length := lerpf(HOOK_HOME, sqrt(HOOK_RUN * HOOK_RUN + drop * drop), t)
	var axis := Basis(LIFT_AXIS, angle)
	_hook_arm.basis = axis
	_hook_shoe.transform = Transform3D(axis, axis.z * length)
	_pull.align(Vector3(.103, .035, .65), axis * Vector3(.103, 0., 1.129))
