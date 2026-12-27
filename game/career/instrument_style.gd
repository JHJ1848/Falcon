extends Control
# Shared instrument typography. Keep the numeric readouts independent of CJK fallback metrics.
const INK = Color("f6fbff")
const MUTED = Color("c3d2db")
const SKY = Color("a5e8ff")
const AMBER = Color("ffbb66")
const WARN = Color("ff946e")
const NIGHT = Color("0c2432")
const EDGE = Color(.79, .91, 1., .28)

var game
var regular := SystemFont.new()
var bold := SystemFont.new()
var gauge := SystemFont.new()

var compact: bool:
	get: return Profile.hud_layout != Profile.HudLayout.FULL

var immersive: bool:
	get: return Profile.hud_layout == Profile.HudLayout.IMMERSIVE

func _init():
	regular.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC", "SimHei"])
	for face in [regular,bold,gauge]:face.fallbacks=[preload("res://brand/NotoSansSC-Falcon.ttf")]
	bold.font_names = regular.font_names
	bold.font_weight = 700
	gauge.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Arial"])
	gauge.font_weight = 600

# Keep text opaque over both snow and rock. Only the local contrast wash
# fades into the scene. This avoids a screen copy / blur pass in flight.
const HUD_SHADE := Color("06141f")
const PHOSPHOR := Color("a4f4df")

func readout_text(pos:Vector2, width:float, value:String, pt:int, ink:Color = INK, face:Font = null, align := HORIZONTAL_ALIGNMENT_LEFT):
	var font := face if face else gauge
	var at := pos.round()
	draw_string_outline(font, at, value, align, width, pt, 4, Color(HUD_SHADE, .82 * ink.a))
	draw_string(font, at, value, align, width, pt, ink)

func hud_rule(a:Vector2, b:Vector2, tint:Color, width:=1.5):
	draw_line(a, b, Color(HUD_SHADE, .75 * tint.a), width + 2., true)
	draw_line(a, b, tint, width, true)

# A graduated, open-ended strip aligned to the edge of the windscreen.
func wash(rect:Rect2, right:=false, alpha:=.55):
	var outer := rect.end.x if right else rect.position.x
	var inner := rect.position.x if right else rect.end.x
	var ink := Color(HUD_SHADE, alpha)
	var clear := Color(HUD_SHADE, 0.)
	var top := Vector2(outer, rect.position.y)
	var end := Vector2(inner, rect.position.y)
	var dy := Vector2.DOWN * rect.size.y
	draw_polygon(PackedVector2Array([top, end, end+dy, top+dy]), PackedColorArray([ink,clear,clear,ink]))

func hud_note(value:String, top:float, tint:Color = INK, pt:=16, opacity:=1.):
	if value.is_empty() or opacity <= 0.:return
	var w := ceilf(bold.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, pt).x)
	var mid := size.x * .5
	var half := w * .5 + 20.
	var h := pt + 14.
	wash(Rect2(mid - half, top, half, h), true, .59 * opacity)
	wash(Rect2(mid, top, half, h), false, .59 * opacity)
	readout_text(Vector2(mid-w*.5,top + pt + 5.),w,value,pt,Color(tint,tint.a*opacity),bold,HORIZONTAL_ALIGNMENT_CENTER)

func notice_top() -> float:
	# One shared stack for radio, system faults and points / route messages.
	var y := 88.
	if game.radio and not game.radio.caption.is_empty():y += 32.
	var systems = game.pilot.systems
	if systems.thermal_lock or systems.heat > .72 or not systems.fault().is_empty():y += 32.
	return y

static func backplate() -> StyleBoxTexture:
	# Stretch only the middle of the instrument. Keep bezel cuts and ticks crisp.
	var style:=StyleBoxTexture.new()
	style.texture=preload("res://menu/backplate.svg")
	style.texture_margin_left=56.
	style.texture_margin_right=56.
	style.texture_margin_top=24.
	style.texture_margin_bottom=24.
	return style

static func surface(bg:Color, border:Color, radius:int, stroke:int = 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(stroke)
	style.set_corner_radius_all(radius)
	return style

static func stopwatch(seconds:float, precise:bool = false) -> String:
	var ticks := maxi(0, roundi(seconds * (100 if precise else 10)))
	var whole := floori(ticks / (100.0 if precise else 10.0))
	var fraction := "%02d" % (ticks % 100) if precise else str(ticks % 10)
	return "%02d:%02d.%s" % [floori(whole / 60.0), whole % 60, fraction]

static func route_name(stage:Dictionary) -> String:
	if stage.relay:
		return "接力 %02d    %s" % [stage.leg + 1, stage.area]
	return "%02d    %s" % [stage.id + 1, stage.name]
