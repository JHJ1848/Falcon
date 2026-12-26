extends Node3D
const Assembly=preload("res://menu/hangar/assembly.gd")
## The canopy and nose share a pressure-shell opening on the imported GLBs.
## Only the two independent rotating subassemblies are replaced during refit.
const Finish := preload("res://menu/hangar/finish.gd")
const Shell := preload("res://menu/hangar/avionics_shell.gd")
const Station := preload("res://menu/hangar/avionics_station.gd")
const Scanner := preload("res://menu/hangar/avionics_scanner.gd")
var _assembly
var _surface := ShaderMaterial.new()
var _idle := false
var _activity := 0.0
var _command := 0.0
var _release_start := 0.0
var _release_power := 0.0
var _gain := 0.0

func setup(ship: Node3D, frame: int, slot: int, level: int, palette: Array, jobs:=Assembly.new()) -> void:
	Shell.prepare(ship, frame)
	_gain = 0.017 * (level - 1)
	_assembly = Station.new() if slot == 4 else Scanner.new()
	_surface.shader = preload("res://menu/hangar/avionics_finish.gdshader")
	_surface.set_shader_parameter("micro",Finish.pack_surfaces())
	repaint(palette)
	_assembly.build(self, frame, level, _surface, jobs)
	jobs.add(drive.bind(0.,0.,0.,0.,-1.))

func repaint(palette: Array) -> void:
	_surface.set_shader_parameter("cured", palette[4] if palette.size() > 4 else palette[1])
	_surface.set_shader_parameter("body_tone",palette[0])
	_surface.set_shader_parameter("panel_tone",palette[1])

func coupling(_side:int) -> Transform3D:
	return _assembly.coupling()

func readout() -> String:
	return _assembly.readout()

func surface_finish() -> ShaderMaterial:
	return _surface

func drive(dt: float, activity: float, power: float, cycle: float, fitting: float) -> void:
	var inactive := power <= 0.0 and activity <= 0.0 and fitting < 0.0
	if _idle and inactive:
		return
	# A high-power stop must leave time for the rack to seat and the hood to
	# close. Shed the electronic load first, then use the rest of the release
	# envelope for hydraulic travel. This also handles interruption mid-lift.
	if activity < _activity and _release_start == 0.0:
		_release_start = _activity
		_release_power = _command
	elif activity >= _activity or fitting >= 0.0:
		_release_start = 0.0
	_activity = activity
	_command = power
	if _release_start > 0.0:
		var fraction := activity / _release_start
		var hydraulic := minf(_release_power, 0.25)
		var load := (_release_power - hydraulic) * smoothstep(0.79, 1.0, fraction)
		power = minf(power, hydraulic * minf(1.0, fraction / 0.79) + load)
	# Faster response inside each stage, without entering the next manual mode.
	var substage := fposmod(power * 4.0, 1.0)
	_assembly.drive(dt, activity, power + _gain * substage * (1.0 - substage), cycle, fitting)
	_idle = inactive
