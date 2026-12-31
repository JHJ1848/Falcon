extends RefCounted

# Sites and corridors remain fixed for the sortie, independent of instrument selection.
# Only the marker changes when cycling. Flying through either exit counts.
const Course = preload("res://course.gd")
const EXIT_RADIUS := 335.
const DIRECT_CEILING := 145.
const RIDGE_CEILING := 560.
const DIRECT_REWARD := 900
var exiting := false
var crossing := Vector3.INF
var _bridge := Vector3.INF
var exits: Array[Vector3] = []
var selected := 0
var exposure := 0.
var peak := 0.
var observed := false
var clearance := 0.
var completed := -1
var distance := INF
var _samplers: Array[Vector3] = []
var _next_scan := 0.
var _seen_rate := 0.
var _coating := 1.
var _entry := INF
var _previous := Vector3.INF
var _route_sign := 1.

func setup(game, camera) -> void:
	if camera.sites.size() < 2:return
	_bridge = camera.sites.back().pos
	for site in camera.sites:
		var sensor: Vector3 = site.pos
		sensor.y = maxf(sensor.y, game.valley.ground_y(sensor)) + 55.
		_samplers.append(sensor)
	var level := int(Profile.levels[game.airframe][7])
	_coating = 1. - .045 * clampi(level-1,0,6)
	_route_sign = -1. if game.stage.weather == 1 else 1.

func cycle(camera) -> bool:
	if exiting:
		selected = 1-selected
		return true
	if camera.site != 0 or camera.sites.size() != 2:return false
	camera.sites.reverse()
	camera.checked = -1.
	camera.ready = false
	camera.lock = 0.
	return true

func start_egress(game, last_site:Vector3) -> void:
	exiting = true
	# Completing the objectives in reverse order opens the return valley.
	var pilot_pos: Vector3 = game.pilot.actual
	var sign_z := -1. if last_site.is_equal_approx(_bridge) else 1.
	for i in 2:
		var depth := -last_site.z - sign_z * (1750. if i==0 else 2530.)
		var at := Course.center(depth)
		if i == 1:at.x += _route_sign*1170.
		at.y = maxf(game.valley.ground_y(at), 0.) + (91. if i==0 else 278.)
		exits.append(at)
	_entry = pilot_pos.distance_to(exits[0])
	_previous = pilot_pos

func _exposed(terrain, at: Vector3) -> bool:
	for point in _samplers:
		var d := at.distance_to(point)
		if d > 1720.:continue
		var samples := maxi(2,ceili(d / 48.))
		var clear := true
		for i in range(1,samples):
			var ray := at.lerp(point,float(i)/samples)
			if ray.y < terrain.ground_y(ray)+4.:
				clear = false
				break
		if clear:return true
	return false

func step(game, time: float, dt: float) -> void:
	var p = game.pilot
	var at: Vector3 = p.actual
	clearance = at.y-game.valley.ground_y(at)
	if time >= _next_scan:
		_next_scan = time+.1
		# Masking behind terrain and low, quiet flight both break contact.
		var burner: float = p.engine.burner
		var presence := smoothstep(65.,220.,clearance) + .68*burner
		observed = presence > .04 and _exposed(game.valley,at)
		_seen_rate = .104*presence*_coating if observed else -.095
	exposure = clampf(exposure+dt*_seen_rate,0.,1.)
	peak = maxf(peak,exposure)
	if not exiting:return
	distance = at.distance_to(exits[selected])
	# A low exit can lie behind a bridge. Advertise a clear line over the
	# central span before requesting a descent. Either side remains open.
	crossing = Vector3.INF
	var exit: Vector3 = exits[selected]
	var dz := exit.z - at.z
	if absf(dz)>1.:
		var t := (_bridge.z-at.z)/dz
		if t>0. and t<1. and absf(at.z-_bridge.z)<1350.:
			var intercept := at.lerp(exit,t)
			if absf(intercept.x-_bridge.x)<420. and intercept.y<_bridge.y+55.:
				crossing = _bridge + Vector3.UP*52.
	for i in 2:
		var delta := at - _previous
		var flat := Vector2(delta.x,delta.z)
		var gap := exits[i]-_previous
		var k := clampf(Vector2(gap.x,gap.z).dot(flat)/maxf(.00001,flat.length_squared()),0.,1.)
		var near := _previous.lerp(at,k)
		if Vector2(near.x-exits[i].x,near.z-exits[i].z).length_squared() > EXIT_RADIUS*EXIT_RADIUS:continue
		var height: float = near.y-game.valley.ground_y(near)
		if height >= 0. and height <= (DIRECT_CEILING if i==0 else RIDGE_CEILING):
			completed = i
			break
	_previous = at

func fraction() -> float:
	return .72 + .27 * clampf(1.-distance/maxf(_entry,1.),0.,1.)

func cue() -> String:
	if crossing.is_finite():return "先越过桥面，再下降"
	if observed and exposure>.56:return "降低高度，松开加力"
	if clearance > (DIRECT_CEILING if selected==0 else RIDGE_CEILING):
		return "降至离地 145 米内" if selected==0 else "降至离地 560 米内"
	return "低空出口    +900 分" if selected==0 else "山脊出口    离地 560 米内"

func payout() -> int:
	return 1050 + roundi(900.*(1.-peak)) + (DIRECT_REWARD if completed==0 else 0)
