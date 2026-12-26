extends Control
# Logical rectangles in a single 2x render target, shared with the physical apertures.
const Course = preload("res://course.gd")
const LEFT = Rect2(2, 2, 188, 94)
const CENTRE = Rect2(194, 2, 244, 128)
const RIGHT = Rect2(442, 2, 188, 94)
const FAN = Rect2(634, 2, 86, 86)
const LOAD = Rect2(724, 2, 86, 86)
const CRT = Color("14262d")
const INK = Color("ddfff7")
const DIM = Color("b2d6d3")
const LINE = Color("49797e")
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

func _init():
	digits.font_names = PackedStringArray(["Bahnschrift", "Consolas", "Segoe UI"])
	digits.font_weight = 600
	captions.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC"])
	captions.font_weight = 600
	mouse_filter = MOUSE_FILTER_IGNORE

func sample(p, clearance:float,run=null):
	speed = p.speed * 3.6
	energy = p.energy
	cooling = p.cooling
	agl = maxf(0., clearance)
	vertical = p.speed * sin(p.gamma)
	pitch = p.gamma
	roll = p.bank
	heading = fposmod(rad_to_deg(p.yaw), 360.)
	n1 = p.engine.n1
	load_g = p.gforce
	next = p.passed + 1 if p.passed < Course.GATES.size() else 0
	distance = maxf(0., (Course.GATES[next - 1] if next else Course.END) - p.d)
	free_title=""
	if Course.stage.get("free",false) and run:
		free_title="地标  %02d"%(run.target+1) if run.target>=0 else "航程"
		distance=run.marks[run.target].pos.distance_to(p.actual) if run.target>=0 else run.traveled
	queue_redraw()

func _ink(x:float, y:float, w:float, text:String, pt:int, col:Color = INK, cjk:bool = false, align:int = HORIZONTAL_ALIGNMENT_LEFT):
	# Rasterize the actual 2x glyph. Scaling a 1x cached font up to the
	# render target and then down in the cockpit softens the smaller labels.
	draw_set_transform(_origin, 0., Vector2(.5, .5))
	draw_string(captions if cjk else digits, Vector2(x, y) * 2., text, align, w * 2., pt * 2, col)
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
	var caution := not left and agl < 6.
	var tint := ALERT if caution else INK
	_ink(12, 20, 100, "空速" if left else "离地高度", 15, DIM, true)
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
