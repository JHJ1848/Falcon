extends Control
# Logical rectangles in a single 2x render target, shared with the physical apertures.
const Course = preload("res://course.gd")
const LEFT = Rect2(2, 2, 188, 94)
const CENTRE = Rect2(194, 2, 244, 128)
const RIGHT = Rect2(442, 2, 188, 94)
const FAN = Rect2(634, 2, 86, 86)
const LOAD = Rect2(724, 2, 86, 86)
var CRT := Color("14262d")
var INK := Color("ddfff7")
var DIM := Color("b2d6d3")
var LINE := Color("49797e")
const GOLD = Color("ffc270")
const ALERT = Color("ff7955")
var digits := SystemFont.new()
var captions := SystemFont.new()
var _origin := Vector2.ZERO
var speed := 0.
var agl := 0.
var energy := 0.
var vertical := 0.
var pitch := 0.
var roll := 0.
var heading := 0.
var n1 := 0.
var load_g := 0.
var next := 0
var free_title:=""
var distance := 0.
var cooling := false
var taxi := false
var advisory := ""
var warning := false
var pips := PackedVector2Array()
var track := Vector2.INF
var base := Vector2.INF
var nav_scale := 2000.
var radar_on := false
var gear_state := ""
var mach := 0.

func set_palette(colors:Dictionary):
	INK=colors.ink
	DIM=colors.dim
	LINE=colors.line
	CRT=colors.crt
	queue_redraw()

func _init():
	set_palette(Profile.logbook.instrument_colors(Profile.active))
	digits.font_names = PackedStringArray(["Bahnschrift", "Consolas", "Segoe UI"])
	digits.font_weight = 600
	captions.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC"])
	for face in [captions,digits]:face.fallbacks=[preload("res://brand/NotoSansSC-Falcon.ttf")]
	captions.font_weight = 600
	mouse_filter = MOUSE_FILTER_IGNORE

func sample(p, clearance:float,run,body:Basis):
	speed = p.speed * 3.6
	energy = p.energy
	cooling = p.cooling
	agl = maxf(0., clearance)
	# The panel is physically mounted: use the body datum without chase-camera compensation.
	vertical=p.track_velocity().y
	pitch=asin(clampf(-body.z.y,-1.,1.))
	roll=-preload("res://systems/director.gd").roll_of(body,-roll)
	heading = fposmod(rad_to_deg(p.yaw), 360.)
	n1 = p.engine.n1
	load_g = p.gforce
	next = p.passed + 1 if p.passed < Course.GATES.size() else 0
	distance = maxf(0., (Course.GATES[next - 1] if next else Course.END) - p.d)
	free_title=""
	if p.navigating:
		next=0
		distance=p.destination.distance_to(p.actual)
	elif Course.stage.get("free",false) and run:
		free_title="地标  %02d"%(run.target+1) if run.target>=0 else "航程"
		distance=run.marks[run.target].pos.distance_to(p.actual) if run.target>=0 else run.traveled
	queue_redraw()

# Heading-up map. Points outside the selected range provide only a bearing
# at the rim. The moving approach fix is different from the destination.
func _offset(p,pos:Vector3)->Vector2:
	if not pos.is_finite():return Vector2.INF
	var delta:Vector3=pos-p.actual
	return Vector2(delta.x,delta.z).rotated(-p.yaw)/nav_scale

func navigation(game):
	var p=game.pilot
	var field=game.airfield
	radar_on=not game.demo and is_instance_valid(field)
	if not radar_on:return
	taxi=field.on_ground()
	mach=p.speed/343.
	var config:float=field.gear
	gear_state="锁定" if config>.96 else ("收起" if config<.04 else "收放")
	advisory=p.systems.fault()
	if p.stalling:advisory="失速"
	elif p.systems.heat>.83:advisory="高温"
	elif p.endurance.alert>0:advisory=["","低油量","航程不足","燃油临界","滑翔"][p.endurance.alert]
	elif field.guidance and field.recovery.final and agl<60. and config<.96:advisory="放轮"
	warning=not advisory.is_empty()
	var focus:=Vector3.INF
	pips.clear()
	nav_scale=500. if taxi or field.guidance and field.recovery.final else 2000.
	base=_offset(p,field.landing_target())
	if field.guidance:
		focus=field.recovery.marker
		free_title="进近"
		distance=field.recovery._left
	elif not field.enroute:
		focus=Course.guide(0.)
		free_title="起点"
	elif taxi:
		free_title="停机" if p.speed<1. else "滑跑"
		distance=maxf(0.,field.position.z+field.half-p.actual.z)
	elif p.navigating:
		focus=p.destination
		free_title="终点"
		for i in range(p.passed,mini(p.passed+3,Course.GATES.size())):
			pips.append(_offset(p,Course.guide(Course.GATES[i])))
	elif game.stage.get("free",false):
		for mark in game.run.marks:pips.append(_offset(p,mark.pos))
		if game.run.target>=0:focus=game.run.marks[game.run.target].pos
		if game.expedition:
			var signal_pos:Vector3=game.expedition.encounters.nav_point()
			if signal_pos.is_finite():
				focus=signal_pos
				free_title="信标"
		if game.operation and game.operation.target.is_finite():
			focus=game.operation.target
			free_title="目标"
		if not focus.is_finite():
			focus=field.landing_target()
			free_title="基地"
	if game.operation and game.operation.wing and game.operation.wing.visible:
		pips.append(_offset(p,game.operation.wing.position))
	if focus.is_finite() and not field.guidance:distance=p.actual.distance_to(focus)
	track=_offset(p,focus)

func _radar():
	var origin:=Vector2(184.,64.)
	var r:=34.
	for range_factor:float in [.5,1.]:
		draw_arc(origin,r*range_factor,0.,TAU,64,LINE,1.1,true)
	for i in 12:
		var n:=Vector2.UP.rotated(i*PI/6.)
		draw_line(origin+n*r,origin+n*(r-(6. if i%3==0 else 2.5)),DIM,1.3,true)
	var north:=Vector2.UP.rotated(-deg_to_rad(heading))
	draw_line(origin+north*r,origin+north*(r+4.),INK,2.3,true)
	for dot in pips:
		if dot.is_finite() and dot.length_squared()<=1.:draw_circle(origin+dot*r,2.,DIM)
	if base.is_finite():
		var pt:=origin+base.limit_length(1.)*r
		draw_rect(Rect2(pt-Vector2(3.,3.),Vector2(6.,6.)),DIM,false,1.4)
	if track.is_finite() and not track.is_zero_approx():
		var pt:=origin+track.limit_length(1.)*r
		var v:=track.normalized()
		draw_line(origin,pt,Color(GOLD,.42),1.,true)
		draw_polyline(PackedVector2Array([pt-v*4.+v.orthogonal()*4.,pt+v*2.,pt-v*4.-v.orthogonal()*4.]),GOLD,2.2,true)
	draw_polyline(PackedVector2Array([origin+Vector2(-5.,4.),origin+Vector2(0.,-4.),origin+Vector2(5.,4.)]),INK,2.,true)
	var label:="%.1f km"%(distance*.001) if distance>=1000. else "%d m"%roundi(distance)
	_ink(130,20,109,free_title+"  "+label,13,INK,true,HORIZONTAL_ALIGNMENT_CENTER)
	_ink(131,120,107,advisory if warning else "轮架  "+gear_state,14,ALERT if warning else DIM,true,HORIZONTAL_ALIGNMENT_CENTER)

func _ink(x:float, y:float, w:float, text:String, pt:int, col:Color = INK, cjk:bool = false, align:int = HORIZONTAL_ALIGNMENT_LEFT):
	# Rasterize the actual 2x glyph. Scaling a 1x cached font up to the
	# render target and then down in the cockpit softens the smaller labels.
	draw_set_transform(_origin, 0., Vector2(.5, .5))
	L10n.draw(self,captions if cjk else digits, Vector2(x, y) * 2., text, align, w * 2., pt * 2, col)
	draw_set_transform(_origin)

func _draw():
	for zone in [LEFT, RIGHT, CENTRE]:
		_origin = zone.position
		draw_set_transform(_origin)
		draw_rect(Rect2(Vector2.ZERO, zone.size), CRT)
		draw_rect(Rect2(0, 0, zone.size.x, 2), LINE)
		if zone == CENTRE: _director()
		else: _tape(zone == LEFT)
	_dial(FAN, "N1", "%.0f" % (100. * n1), n1)
	_dial(LOAD, "G", "%.1f" % load_g, load_g / 6.5)
	draw_set_transform(Vector2.ZERO)

func _tape(left:bool):
	var caution := not left and agl < 6. and not taxi
	var tint := ALERT if caution else INK
	_ink(12, 20, 100, "空速" if left else "离地高度", 15, DIM, true)
	if radar_on:
		_ink(92,21,68,"M %.2f"%mach if left else "%03d°"%(roundi(heading)%360),15,DIM,false,HORIZONTAL_ALIGNMENT_RIGHT)
	_ink(10, 63, 112, "%.0f" % speed if left else "%.1f" % agl, 42 if left else 38, tint)
	_ink(107, 60, 51, "km/h" if left else "m", 16, DIM)
	var scalar := speed / 960. if left else agl / 86.
	for i in 13:
		var width := 12 if i % 3 == 0 else 6
		draw_rect(Rect2(179 - width, 12 + i * 5, width, 1.1), LINE if i % 3 else DIM)
	var cursor := Vector2(166, 72. - 60. * clampf(scalar, 0., 1.))
	draw_colored_polygon(PackedVector2Array([cursor, cursor + Vector2(-7, 4), cursor + Vector2(-7, -4)]), tint)
	if left:
		_ink(11, 85, 34, "冷却" if cooling else "加力", 13, GOLD, true)
		for i in 15:
			draw_rect(Rect2(44 + i * 6, 76, 4.5, 8), GOLD if energy * 15. > i else LINE)
		_ink(132, 86, 48, "%d%%" % roundi(energy * 100.), 15, GOLD, false, HORIZONTAL_ALIGNMENT_RIGHT)
	else:
		_ink(11, 85, 47, "升降", 13, DIM, true)
		_ink(50, 86, 114, "%+.1f  m/s" % vertical, 16, tint)

func _director():
	var centre := Vector2(63, 65)
	var radius := 46.
	draw_set_transform(CENTRE.position + centre, -roll)
	draw_circle(Vector2.ZERO, radius, Color("326983"), true, -1, true)
	var y := clampf(pitch * 94., -45., 45.)
	var extent := acos(y / radius)
	var earth := PackedVector2Array()
	for i in 35:
		var angle := lerpf(-extent, extent, i / 34.)
		earth.append(Vector2(sin(angle), cos(angle)) * radius)
	draw_colored_polygon(earth, Color("86573a"))
	draw_line(earth[0], earth[-1], INK, 1.45, true)
	for i in [-2, -1, 1, 2]:
		var dy:float = y + i * 10.
		if absf(dy) > 35.: continue
		var w := 17 if i % 2 == 0 else 9
		draw_line(Vector2(-w, dy), Vector2(w, dy), INK, 1.2, true)
	draw_set_transform(CENTRE.position + centre)
	draw_arc(Vector2.ZERO, radius, 0., TAU, 80, LINE, 1.4, true)
	for i in range(-6, 7):
		var unit := Vector2.UP.rotated(i * PI / 18.)
		draw_line(unit * 49., unit * (55. if i % 3 == 0 else 52.), DIM, 1.4, true)
	var bug := Vector2.UP.rotated(-roll)
	draw_colored_polygon(PackedVector2Array([bug * 48., bug * 40. + bug.orthogonal() * 4., bug * 40. - bug.orthogonal() * 4.]), GOLD)
	for side in [-1, 1]:
		draw_polyline(PackedVector2Array([Vector2(32 * side, 0), Vector2(12 * side, 0), Vector2(8 * side, 5)]), GOLD, 3., true)
	draw_circle(Vector2.ZERO, 2.4, GOLD)
	draw_set_transform(CENTRE.position)
	draw_rect(Rect2(125, 14, 1, 101), LINE)
	if radar_on:
		_radar()
		return
	_ink(139, 26, 98, free_title if free_title!="" else ("航门  %02d" % next if next else "终点"), 15, DIM, true)
	_ink(137, 63, 101, "%d m" % roundi(distance), 24, INK)
	draw_rect(Rect2(139, 75, 91, 1), LINE)
	_ink(139, 100, 39, "航向", 14, DIM, true)
	_ink(174, 102, 62, "%03d°" % (roundi(heading) % 360), 19, INK)

func _dial(zone:Rect2, title:String, value:String, fraction:float):
	_origin = zone.get_center()
	draw_set_transform(_origin)
	draw_circle(Vector2.ZERO, 44, Color("1a2225"))
	for i in 31:
		var unit := Vector2.UP.rotated(deg_to_rad(i * 9. - 135.))
		draw_line(unit * 38., unit * (30. if i % 5 == 0 else 34.), DIM if i < 28 else ALERT, 1.4, true)
	var needle := Vector2.UP.rotated(deg_to_rad(270. * clampf(fraction, 0., 1.) - 135.))
	draw_line(-needle * 6., needle * 33., INK, 2.4, true)
	draw_circle(Vector2.ZERO, 4.8, LINE)
	draw_circle(Vector2.ZERO, 2.7, Color("a4aaa8"))
	_ink(-19, -11, 38, title, 11, DIM, false, HORIZONTAL_ALIGNMENT_CENTER)
	_ink(-22, 24, 44, value, 14, INK, false, HORIZONTAL_ALIGNMENT_CENTER)
