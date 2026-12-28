extends RefCounted

const HOLD := .27
const NEAR := 180.
const FAR := 1050.
const MIN_HEIGHT := 55.
const MAX_HEIGHT := 400.
const ANGLE := 14.

var sites: Array[Dictionary] = []
var site := 0
var distance := 0.
var angle := 0.
var altitude := 0.
var lock := 0.
var ready := false
var hint := ""
var quality := 0.
var checked := -1.
var clear := false
var file := ""

func select(marks: Array) -> void:
	# The survey point is raised above the structure for fly-bys. Aim back
	# at the actual light, antenna or station when composing a photograph.
	var near: Dictionary = marks[0].duplicate()
	near.pos -= Vector3.UP * 31.
	sites = [near, marks[1].duplicate()]

func evaluate(game, dt: float, shutter := false) -> void:
	var pilot = game.pilot
	var eye: Camera3D = game.cam
	var point: Vector3 = sites[site].pos
	var ray := point - eye.global_position
	angle = rad_to_deg(ray.angle_to(-eye.global_basis.z))
	distance = point.distance_to(pilot.actual)
	altitude = pilot.actual.y - game.valley.ground_y(pilot.actual)
	hint = ""
	if distance > FAR:
		hint = "接近目标至 1 050 米内"
	elif distance < NEAR:
		hint = "过近，重新进场"
	elif altitude < MIN_HEIGHT:
		hint = "爬升至离地 55 米"
	elif altitude > MAX_HEIGHT:
		hint = "降低至离地 400 米"
	elif angle > ANGLE:
		hint = "转动视角，让目标入框"
	elif absf(pilot.bank) > deg_to_rad(40.):
		hint = "改平机翼，稳定取景"
	else:
		# Refresh at 10 Hz while acquiring, then test the actual shutter ray.
		if shutter or pilot.clock >= checked:
			clear = _visible(game.valley, eye.global_position, point)
			checked = pilot.clock + .1
		if not clear:
			hint = "目标被山体遮挡"
	var valid := hint.is_empty()
	lock = minf(HOLD, lock + dt) if valid else 0.
	ready = lock >= HOLD
	if valid:
		hint = ("轻触拍摄" if Profile.touch_hint else ("R3   拍摄" if Profile.pad_hint else "K   拍摄")) if ready else "保持取景…"
	var framing := 1. - clampf(angle/ANGLE, 0., 1.)
	var range_quality := 1. - clampf(absf(distance-485.)/565., 0., 1.)
	var stable := 1. - clampf(absf(pilot.bank)/.7, 0., 1.)
	quality = .45*framing + .35*range_quality + .2*stable

func _visible(terrain, origin: Vector3, point: Vector3) -> bool:
	var count := ceili(origin.distance_to(point)/24.)
	for i in range(1, count):
		var sample := origin.lerp(point, float(i)/count)
		if sample.y < terrain.ground_y(sample) + 1.:
			return false
	return true

# Only called from a physical shutter command. Save the last displayed frame
# (including its sight and flight telemetry), not the next simulation tick.
func expose(game) -> bool:
	if not ready:
		return false
	if not Profile.isolated:
		if DisplayServer.get_name() == "headless":
			return false
		var frame: Image = game.get_viewport().get_texture().get_image()
		if not frame or frame.is_empty():
			return false
		var album := ProjectSettings.globalize_path("user://Album")
		if DirAccess.make_dir_recursive_absolute(album) != OK:
			return false
		var stamp := Time.get_datetime_string_from_system().replace(":", "-")
		var path := album.path_join("NF_RECON_%02d_%d_%s_%d.jpg" % [game.stage.id+1, site+1, stamp, Time.get_ticks_msec()])
		if FileAccess.file_exists(path) or frame.save_jpg(path, .94) != OK:
			return false
		file = path
		if is_instance_valid(game.photo):
			game.photo.last_file = path
	site += 1
	checked = -1.
	lock = 0.
	ready = false
	return true
