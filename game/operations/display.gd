extends "res://career/instrument_style.gd"

const Catalog = preload("res://operations/catalog.gd")
const Recon = preload("res://operations/camera.gd")
const OKAY := Color("89f9c9")
const SHADE := Color(.01,.035,.06,.78)

var task
var plate := backplate()
var flash := surface(SHADE, EDGE, 10)
var insignia: Texture2D

func setup(operation) -> void:
	self_modulate.a=Profile.hud_alpha
	task = operation
	game = task.game
	regular = game.hud.regular
	bold = game.hud.bold
	gauge = game.hud.gauge
	insignia = load("res://menu/icons/%s.svg" % Catalog.GLYPHS[task.id])
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()

func _process(_dt: float) -> void:
	# A paused session stops fixed updates, but the last drawing is cached.
	visible = is_instance_valid(task) and task.elapsed > 0. and not task.finished and not game.paused

func _draw() -> void:
	if Profile.hud_off or game.hide_instruments:return
	if not is_instance_valid(task) or task.finished or task.elapsed <= 0. or game.paused or game.pilot.failed:
		return
	if flight_compact and task.id == Catalog.EMERGENCY and game.airfield.on_ground():
		# On touchdown the runway owns the left readout. The deadline still
		# matters until the aircraft comes to a complete stop.
		var left: float = task.limit - task.elapsed
		begin_readouts()
		readout_text(Vector2(28., 96.), 190., stopwatch(left), 17, WARN if left < 10. else SKY)
		return
	match task.id:
		Catalog.PASSAGE:
			_portal()
		Catalog.RECON:
			_lens()
		Catalog.PURSUIT:
			_chase()
		Catalog.SHADOW:
			if task.intel.exiting:_exits()
			else:_lens()
		Catalog.FORMATION:
			_formation()
		Catalog.EMERGENCY:
			if task.faults and not game.airfield.guidance:
				_beacon(task.target, AMBER, "着陆区")
	begin_readouts()
	_meter()
	if task.intel:_exposure()
	if task.toast_until > task.elapsed:
		if flight_compact:
			readout_text(Vector2(28.,151. if task.intel else 122.),272.,task.toast,15,WARN if task.warning else OKAY,bold)
			return
		var origin := Vector2(24, 324 if task.intel else 286)
		draw_style_box(flash, Rect2(origin, Vector2(306,39)))
		L10n.draw(self,bold, origin+Vector2(12,26), task.toast, HORIZONTAL_ALIGNMENT_CENTER, 282, 16,
			WARN if task.warning else OKAY)

func _meter() -> void:
	var tint := OKAY if task.good else SKY
	var clock: float = game.pilot.clock if task.id == Catalog.GHOST else task.elapsed
	var remaining: float = task.limit - clock
	if flight_compact:
		# This is the only mission title and clock in the flight_compact layouts.
		var deadline:=WARN if remaining<10. else tint
		var show_title:bool=not immersive or task.elapsed<3.
		wash(Rect2(0.,19.,328.,85. if show_title else 64.),false,.62)
		if show_title:
			draw_texture_rect(insignia,Rect2(27.,26.,18.,18.),false,tint)
			readout_text(Vector2(53.,41.),130.,Catalog.TITLES[task.id],15,INK,bold)
		var y:=66. if show_title else 41.
		var goal:String=task.headline
		readout_text(Vector2(28.,y),266. if show_title else 157.,goal,16,INK,bold)
		readout_text(Vector2(188. if show_title else 192.,41.),89.,stopwatch(remaining),17,deadline,gauge,HORIZONTAL_ALIGNMENT_RIGHT)
		hud_rule(Vector2(28.,y+9.),Vector2(252.,y+9.),Color(INK,.26),2.)
		var fill:=clampf(task.progress,0.,1.)
		if fill>.001:hud_rule(Vector2(28.,y+9.),Vector2(28.+224.*fill,y+9.),deadline,2.)
		if not (game.airfield.guidance and task.id==Catalog.EMERGENCY):
			readout_text(Vector2(28.,y+30.),265.,task.cue,15,tint,bold)
		return
	draw_style_box(plate, Rect2(24, 145, 306, 133))
	draw_texture_rect(insignia, Rect2(43,161,21,21), false, tint)
	L10n.draw(self,bold, Vector2(74,178), Catalog.TITLES[task.id], HORIZONTAL_ALIGNMENT_LEFT, 135, 17, INK)
	L10n.draw(self,gauge, Vector2(205,179), stopwatch(remaining), HORIZONTAL_ALIGNMENT_RIGHT, 106, 19,
		WARN if remaining < 10. else tint)
	L10n.draw(self,bold, Vector2(43,209), task.headline, HORIZONTAL_ALIGNMENT_LEFT, 270, 18, INK)
	draw_rect(Rect2(43,222,268,4), EDGE)
	draw_rect(Rect2(43,222,268*clampf(task.progress,0.,1.),4), tint)
	L10n.draw(self,regular, Vector2(43,255), task.cue, HORIZONTAL_ALIGNMENT_LEFT, 270, 15, tint)

func _line(a: Vector2, b: Vector2, tint: Color, width := 1.9) -> void:
	draw_line(a,b,Color(SHADE,.67 * tint.a),width + 2.,true)
	draw_line(a,b,tint,width,true)

func _label(at: Vector2, text: String, tint: Color) -> void:
	var half:=minf(110.,.5*bold.get_string_size(L10n.ui(text),HORIZONTAL_ALIGNMENT_LEFT,-1,15).x+4.)
	at=guidance_label(at,half)
	if not at.is_finite():return
	L10n.outline(self,bold, at-Vector2(110,0), text, HORIZONTAL_ALIGNMENT_CENTER, 220, 15, 4, SHADE)
	L10n.draw(self,bold, at-Vector2(110,0), text, HORIZONTAL_ALIGNMENT_CENTER, 220, 15, tint)

# Behind-camera bearings stay meaningful even with the player's head turned.
# For an off-screen target draw a chevron instead of projecting through Z=0.
func _project(world: Vector3, tint: Color) -> Vector2:
	var eye: Camera3D = game.cam
	var center := size * .5
	var pad := Vector2(67., 137.)
	var point: Vector2
	var direction: Vector2
	if eye.is_position_behind(world):
		var local := eye.global_basis.transposed() * (world - eye.global_position)
		# A waypoint due aft calls for a reversal, not a vertical dive.
		var turn := -1. if local.x < 0. else 1.
		direction = Vector2(turn * maxf(absf(local.x), local.z), -local.y)
		if direction.length_squared() < .01:
			return center
	else:
		point = eye.unproject_position(world)
		if Rect2(pad, size - 2.*pad).has_point(point):
			return point
		direction = point - center
	direction = direction.normalized()
	var span := center - pad
	var reach := minf(span.x / maxf(.001,absf(direction.x)), span.y / maxf(.001,absf(direction.y)))
	point = center + direction * reach
	for side: float in [-1.,1.]:
		_line(point, point - direction*17. + side * direction.orthogonal()*9., tint, 2.6)
	_label(point - direction*35. + Vector2.DOWN*6., "%.0f m" % game.pilot.actual.distance_to(world), tint)
	return Vector2.INF

func _brackets(at: Vector2, half: Vector2, tint: Color) -> void:
	for sx: float in [-1.,1.]:
		for sy: float in [-1.,1.]:
			var corner := at + half*Vector2(sx,sy)
			_line(corner, corner - Vector2.RIGHT*sx*minf(21.,.55*half.x), tint)
			_line(corner, corner - Vector2.DOWN*sy*minf(21.,.55*half.y), tint)

func _beacon(world: Vector3, tint: Color, title: String) -> void:
	var point := _project(world, tint)
	if point.is_finite():
		_brackets(point, Vector2(16,16), tint)
		_label(point-Vector2(0,25), title, tint)

func _exposure() -> void:
	var intel = task.intel
	var y := (103. if immersive and task.elapsed>=3. else 123.) if flight_compact else 306.
	var x := 28. if flight_compact else 43.
	var tint := WARN if intel.exposure >= .65 else (AMBER if intel.observed else OKAY)
	if not flight_compact:draw_style_box(flash, Rect2(24,281,306,38))
	readout_text(Vector2(x,y),103.,"暴露 %d%%" % roundi(intel.exposure*100.),15,tint,bold)
	for i in 12:
		var start := Vector2(x+107.+11.*i,y-6.)
		hud_rule(start,start+Vector2(8.,0.),tint if i<intel.exposure*12. else Color(INK,.28),4.)

func _exits() -> void:
	var intel = task.intel
	if intel.crossing.is_finite():
		_beacon(intel.crossing,AMBER,"越桥参考")
	for i in 2:
		var dest: Vector3 = intel.exits[i]
		var primary: bool = i==intel.selected and not intel.crossing.is_finite()
		var tint := SKY if primary else Color(MUTED,.75)
		var point: Vector2
		if primary:
			point = _project(dest,tint)
		else:
			if game.cam.is_position_behind(dest):continue
			point = game.cam.unproject_position(dest)
			if not Rect2(100,110,size.x-200,size.y-220).has_point(point):continue
		if not point.is_finite():continue
		var half := 27. if primary else 14.
		_brackets(point,Vector2(half,half*.7),tint)
		var name_ := "低空出口" if i==0 else "山脊出口"
		_label(point-Vector2(0.,half+6.),name_+"   %.0f m" % game.pilot.actual.distance_to(dest),tint)

func _chase() -> void:
	if not task.target.is_finite():return
	var tint := OKAY if task.good else (WARN if task.wing.lost>0. else SKY)
	var point := _project(task.target,tint)
	if not point.is_finite():return
	var d: float = game.pilot.actual.distance_to(task.target)
	var radius := clampf(18.+2600./maxf(d,1.),24.,66.)
	_brackets(point,Vector2(radius,radius*.68),tint)
	var bar := Vector2.RIGHT.rotated(task.wing.bank)
	for side in [-1.,1.]:
		_line(point+bar*side*(radius+6.),point+bar*side*(radius+20.),tint)
	_label(point-Vector2(0.,radius*.7+12.),"%.0f m" % d,tint)

func _portal() -> void:
	if task.checkpoint >= task.passages.size():
		return
	var gate: Dictionary = task.passages[task.checkpoint]
	var eye: Camera3D = game.cam
	var distance: float = game.pilot.actual.distance_to(gate.pos)
	if task.checkpoint + 1 < task.passages.size() and distance < 705.:
		var next: Vector3 = task.passages[task.checkpoint+1].pos
		if not eye.is_position_behind(next):
			var pin := eye.unproject_position(next)
			var fade := 1.-smoothstep(210.,705.,distance)
			_brackets(pin, Vector2(10.,7.), Color(SKY,.68*fade))
	if distance < 39.:
		return
	var tint := Color(OKAY if task.good else AMBER, smoothstep(39.,91.,distance))
	var at := _project(gate.pos, tint)
	if not at.is_finite():
		return
	var horizontal: Vector3 = gate.frame.x * gate.radius.x
	var vertical: Vector3 = gate.frame.y * gate.radius.y
	# Project the very same corners that the swept flight test uses.
	for sx: float in [-1.,1.]:
		for sy: float in [-1.,1.]:
			var v: Vector3 = gate.pos + sx * horizontal + sy * vertical
			if not eye.is_position_behind(v):
				var point := eye.unproject_position(v)
				var leg_x := eye.unproject_position(v - sx * horizontal * .48) - point
				var leg_y := eye.unproject_position(v - sy * vertical * .66) - point
				_line(point, point + leg_x.limit_length(25.), tint)
				_line(point, point + leg_y.limit_length(25.), tint)
	if distance > 350.:
		_label(at-Vector2(0,54), "%02d    %.0f m" % [task.checkpoint+1,distance], tint)
	draw_circle(at, 2.1, tint, true, -1., true)

func _lens() -> void:
	var lens = task.camera
	var tint := OKAY if lens.ready else SKY
	var center := size*.5
	# Perspective maps an angular tolerance to a circle in screen space.
	var eye: Camera3D = game.cam
	var probe := eye.global_position - eye.global_basis.z*100. + eye.global_basis.x*100.*tan(deg_to_rad(Recon.ANGLE))
	var radius := eye.unproject_position(probe).distance_to(center)
	for arc in 4:
		# Use diagonal sectors on the visor to avoid cutting through the
		# heading index and airspeed/height readouts with the capture ring.
		var offset := arc * PI*.5 + (PI*.25 if game.viewmode==4 else 0.)
		var spread := .166 if game.viewmode==4 else .26
		draw_arc(center,radius,offset-spread,offset+spread,18,SHADE,3.5,true)
		draw_arc(center,radius,offset-spread,offset+spread,18,tint,1.5,true)
	_label(center + Vector2(0.,radius+26.), "%.0f m    /    %.1f°" % [lens.distance,lens.angle], tint)
	var at := _project(task.target,tint)
	if at.is_finite():
		_brackets(at,Vector2(24.,19.),tint)
		if lens.lock > 0.:
			draw_arc(at, 34., -PI*.5, -PI*.5+TAU*lens.lock/Recon.HOLD, 48, OKAY, 2.3, true)

func _formation() -> void:
	var leader = task.wing
	if not leader.active:
		return
	var tint := OKAY if leader.banking else (SKY if leader.aligned else AMBER)
	# Project our station a short distance ahead, not on top of the player.
	var director: Vector3 = task.target - leader._frame.z*120.
	var mark := _project(director,tint)
	if mark.is_finite():
		_brackets(mark,Vector2(26.,18.),tint)
	var eye: Camera3D = game.cam
	if eye.is_position_behind(leader.position):
		return
	var pin := eye.unproject_position(leader.position)
	if not Rect2(65,120,size.x-130,size.y-230).has_point(pin):
		return
	_label(pin-Vector2(0.,44.), "领机    %.0f m" % game.pilot.actual.distance_to(leader.position), tint)
	var bar := Vector2.RIGHT.rotated(leader.bank)
	for side: float in [-1.,1.]:
		_line(pin + side*bar*40., pin + side*bar*59., tint, 2.2)
