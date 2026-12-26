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

func _init():
	regular.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC", "SimHei"])
	bold.font_names = regular.font_names
	bold.font_weight = 700
	gauge.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Arial"])
	gauge.font_weight = 600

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
