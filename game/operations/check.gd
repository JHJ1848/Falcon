extends SceneTree

# godot --headless --path game --script res://operations/check.gd -- --career-sim
# Mission logic only. No gameplay scenes, image capture or pilot files.
const Course = preload("res://course.gd")
const Stages = preload("res://career/stages.gd")
const Catalog = preload("res://operations/catalog.gd")
const Index = preload("res://career/free/world_index.gd")

class Field extends Node3D:
	var bridges: Array[float] = [4000.]
	var structures := []
	var _rotors := []
	var region := 0
	var economy := true
	var rock := ShaderMaterial.new()
	var gear := 1.
	var guidance := true
	func ground_y(_at: Vector3) -> float:
		return 0.
	func landing_target() -> Vector3:
		return Vector3.BACK * 900.

class Session extends RefCounted:
	var pilot
	var cam := Camera3D.new()
	var valley := Field.new()
	var hud: Control
	var airfield := valley
	var airframe := 0
	var stage := {"weather":0}
	var paused := false
	var signals: Object
	var radio: Object
	var calls: Array[String] = []
	var controller := {"tone": 0.}
	var run := {"marks": [], "record": PackedVector4Array(), "delta": 0.}
	var count := 0
	var result := false
	var faults := 0
	func pulse(_volume: float, _pitch: float, _mechanical := false) -> void:
		pass
	func say(line: String) -> void:
		calls.append(line)
	func trigger_emergency() -> void:
		faults += 1
	func finish_operation(won: bool, _score: int, _detail: String) -> void:
		count += 1
		result = won

var mock := Session.new()
var task
var errors := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, reason: String) -> void:
	if not ok:
		push_error(reason)
		errors += 1

func _begin(id: int) -> void:
	mock.count = 0
	mock.calls.clear()
	mock.pilot.clock = 0.
	mock.pilot.actual = Course.center(500.) + Vector3.UP * 89.
	mock.pilot.heading = Vector3.FORWARD
	mock.pilot.bank = 0.
	mock.pilot.speed = 145.
	mock.pilot.failed = false
	mock.pilot.victory = false
	task.begin(mock,id)
	_expect(task.score == 0 and not task.finished and task.elapsed == 0., "restart state")
	_expect(mock.calls.is_empty(), "premature radio")
	if id == Catalog.FORMATION or id == Catalog.GHOST:
		_expect(not task.wing.visible, "premature aircraft")

func _step(dt: float) -> void:
	mock.pilot.clock += dt
	task.step(dt)

func _result(success: bool) -> void:
	_expect(mock.count == 1 and task.finished, "missing completion %d" % task.id)
	task.abort("duplicate")
	_step(.01)
	_expect(mock.count == 1 and mock.result == success, "settlement %d" % task.id)
	if success:
		_expect(task.score >= 3000, "score %d" % task.id)

func _intersects(index: Index, a: Vector3, b: Vector3) -> bool:
	var nearby: Array[Index.Obstacle] = []
	var count := ceili(a.distance_to(b) / 9.)
	for i in count:
		var first := a.lerp(b, float(i) / count)
		var last := a.lerp(b, float(i+1) / count)
		index.nearby(first, nearby)
		for obj in nearby:
			var start := index.undeform(obj, obj.inv * first)
			var end := index.undeform(obj, obj.inv * last)
			if not obj.surface.intersect_segment(start,end).is_empty():
				return true
	return false

func _clearance() -> void:
	var index := Index.new()
	index.build(mock.valley)
	for opening in mock.valley.get_meta(&"slalom"):
		if opening.title == "桥梁下方":
			continue
		var at: Vector3 = opening.pos
		var axis: Basis = opening.frame
		for x: float in [-11., 0., 11.]:
			var origin := at + axis.x * x
			_expect(not _intersects(index,origin + axis.z*120.,origin - axis.z*120.), "wing clearance " + opening.title)
		for sign_x: float in [-1.,1.]:
			_expect(_intersects(index,at,at + axis.x*sign_x*142.), "pillar " + opening.title)
		if opening.title != "岩隙":
			_expect(_intersects(index,at,at + Vector3.UP*160.), "roof " + opening.title)

func _run() -> void:
	var profile = root.get_node("Profile")
	if not profile.isolated or DisplayServer.get_name() != "headless":
		push_error("Run only with --headless and -- --career-sim")
		quit(2)
		return
	var board: GDScript = load("res://operations/board.gd")
	_expect(board.can_instantiate(), "board")
	var op: GDScript = load("res://operations/operations.gd")
	if not op.can_instantiate():
		quit(2)
		return
	task = op.new()
	root.add_child(task)
	root.add_child(mock.cam)
	root.add_child(mock.valley)
	mock.signals = mock
	mock.radio = mock
	var stage := Stages.get_stage(0)
	stage.free = true
	stage.length = 9000.
	Course.setup(stage)
	mock.pilot = load("res://career/free/pilot.gd").new()
	profile.configure(mock.pilot)
	mock.pilot.setup(stage, profile.levels[0])
	Catalog.build_slalom(mock.valley)
	Catalog.build_slalom(mock.valley)
	_expect(mock.valley.get_meta(&"slalom").size() == 5, "seeded openings")
	_clearance()

	_begin(Catalog.LOW)
	_step(2.)
	_expect(task.score == 0, "too high")
	mock.pilot.actual.y = 16.
	for i in 660:
		_step(.05)
	_result(true)
	_begin(Catalog.LOW)
	_step(66.)
	_result(false)

	_begin(Catalog.PASSAGE)
	for gate in task.passages:
		mock.pilot.actual = gate.pos + gate.frame.z*75.
		_step(.1)
		mock.pilot.actual = gate.pos - gate.frame.z*75.
		_step(.1)
	_result(true)
	_begin(Catalog.PASSAGE)
	var one: Dictionary = task.passages[0]
	mock.pilot.actual = one.pos + one.frame.z + one.frame.x*62.
	_step(.1)
	mock.pilot.actual -= one.frame.z * 2.
	_step(.1)
	_result(false)

	_begin(Catalog.AEROBATICS)
	_step(.2)
	for i in 8:
		task.trick(0)
	_expect(mock.count == 0, "repetition")
	task.trick(1)
	task.trick(3)
	_result(true)
	_begin(Catalog.EMERGENCY)
	task.landed(0.,0.)
	_expect(mock.count == 0 and mock.faults == 0, "pre-fault landing")
	_step(5.1)
	_step(1.)
	task.landed(1.9,.02)
	_expect(mock.faults == 1, "single emergency")
	_result(true)

	for region in 9:
		stage = Stages.get_stage(region)
		stage.free = true
		stage.length = 9000.
		Course.setup(stage)
		mock.airframe = region % 3
		_begin(Catalog.FORMATION)
		for i in 800:
			_step(.05)
			if task.finished:
				break
			mock.pilot.actual = task.wing.station
			mock.pilot.heading = -task.wing._frame.z
			mock.pilot.bank = task.wing.bank
		_result(true)
		_expect(mock.calls == ["join", "ready", "sync"], "formation radio order")
	_begin(Catalog.FORMATION)
	for i in 310:
		_step(.05)
	_result(false)
	_expect(mock.calls.has("break"), "lost formation")

	_begin(Catalog.GHOST)
	_step(.1)
	_result(false)
	mock.run.record = PackedVector4Array([Vector4(0,0,0,0), Vector4(0,0,-3000,20.)])
	_begin(Catalog.GHOST)
	_step(20.2)
	_result(false)
	_begin(Catalog.GHOST)
	_step(10.)
	mock.pilot.victory = true
	_step(9.)
	_result(true)

	mock.run.marks = [{"title": "灯塔", "pos": Vector3(0.,101.,-1000.)},
		{"title": "大桥", "pos": Vector3(0.,70.,-3000.)}]
	_begin(Catalog.RECON)
	mock.cam.position = Vector3(0.,70.,-500.)
	mock.pilot.actual = mock.cam.position
	_step(.1)
	task.command(KEY_K)
	_expect(task.camera.site == 0, "shutter before lock")
	for i in 2:
		mock.cam.position = Vector3(0.,70.,-500.-2000.*i)
		mock.pilot.actual = mock.cam.position
		_step(.4)
		task.command(KEY_K)
	_result(true)

	# A complete exposure set is cargo, not immediate success.
	for exit_id in 2:
		_begin(Catalog.SHADOW)
		if exit_id==1:task.command(KEY_G) # Ignored until airborne.
		for i in 2:
			mock.cam.position = Vector3(0.,70.,-500.-2000.*i)
			mock.pilot.actual = mock.cam.position
			_step(.4)
			task.command(KEY_K)
		_expect(mock.count==0 and task.intel.exiting,"must extract")
		task.command(KEY_K)
		_expect(mock.count==0 and task.camera.site==2,"no duplicate shutter")
		if exit_id==1:task.command(KEY_G)
		mock.pilot.actual=task.intel.exits[exit_id]
		_step(.05)
		_result(true)
	_begin(Catalog.SHADOW)
	_step(.05)
	task.command(KEY_G)
	_expect(task.camera.sites.front().title=="大桥","player-selected order")
	mock.pilot.actual=Vector3(0,310.,-1000.)
	for i in 110:_step(.1)
	_result(false)
	_begin(Catalog.SHADOW)
	_expect(task.intel.exposure==0. and not task.intel.exiting,"fresh sortie")
	_step(166.)
	_result(false)

	mock.signals = null
	mock.radio = null
	task.free()
	mock.cam.free()
	mock.valley.free()
	print("Operations checks: ", errors, " failures")
	quit(1 if errors else 0)
