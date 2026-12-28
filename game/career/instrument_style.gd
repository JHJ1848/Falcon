extends Control
# Shared instrument typography. Keep the numeric readouts independent of CJK fallback metrics.
const INK = Color("f6fbff")
const MUTED = Color("c3d2db")
const SKY = Color("a5e8ff")
const AMBER = Color("ffbb66")
const WARN = Color("ff946e")
const NIGHT = Color("0c2432")
const EDGE = Color(.79, .91, 1., .28)

const Layout=preload("res://systems/hud_layout.gd")
var game
# A professional touch HUD keeps the same small footprint; its extra
# telemetry lives in the instrument drawer and along the stick.
var flight_compact:bool:
	get:return compact or Profile.touch_ui

func data_origin()->Vector2:
	return Layout.safe(size).position if Profile.touch_ui else Vector2.ZERO

func begin_readouts():
	draw_set_transform(data_origin())

func end_readouts():
	draw_set_transform(Vector2.ZERO)

func guidance_label(pos:Vector2,half_width:float)->Vector2:
	var blocked:Array=[]
	if Profile.touch_ui and is_instance_valid(game.touch_deck):
		blocked=game.touch_deck.label_exclusions
	return Layout.label_point(size,pos,game.viewmode==4,half_width,blocked)

func prompt_y()->float:
	if game and game.run and game.run.tally.age<game.run.tally.LIFE:
		return Layout.safe(size).position.y+size.y*(.255 if game.viewmode==4 else .30)
	if not Profile.touch_ui:return size.y*.644 if game.viewmode==4 else size.y-78.
	var open:bool=is_instance_valid(game.touch_deck) and game.touch_deck.drawer_visible()
	return Layout.safe(size).end.y-(250. if open else 156.)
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
	if is_instance_valid(game) and self!=game.get("touch_deck"):
		pt=maxi(12,roundi(pt*[.86,1.,1.10][Profile.hud_size]))
	var at := pos.round()
	L10n.outline(self,font, at, value, align, width, pt, 4, Color(HUD_SHADE, .82 * ink.a))
	L10n.draw(self,font, at, value, align, width, pt, ink)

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

# Draw the actual shoulder / face button only on gamepad instructions.
# Keep prose and accessibility labels in the original language catalog.
const PadSource=preload("res://systems/input_source.gd")

func pad_callout(line:String,mid:float,baseline:float,limit:float,pt:int,ink:Color)->bool:
	if not Profile.pad_hint or not PadSource.buttons.search(line):return false
	var value:=L10n.ui(line)
	var hit:=PadSource.buttons.search(value)
	if not hit:return false
	var key:=hit.get_string()
	var cap:=Profile.input_source.cap(key)
	var text_size:=L10n.fit(bold,value,limit-18.,pt)
	var before:=Profile.input_source.legend(value.left(hit.get_start()))
	var after:=Profile.input_source.legend(value.substr(hit.get_end()))
	var a:=bold.get_string_size(before,HORIZONTAL_ALIGNMENT_LEFT,-1,text_size).x
	var b:=bold.get_string_size(after,HORIZONTAL_ALIGNMENT_LEFT,-1,text_size).x
	var radius:=text_size*.65
	var button:=radius*(1. if key.length()==1 else 1.47)
	var center:=Vector2(mid+(a-b)*.5,baseline-text_size*.37)
	var x:=center.x-button-3.-a
	var edge:=Color(SKY,ink.a)
	var fill:=Color(NIGHT,ink.a*.95)
	if a+b+button*2.+6.>limit+2.:return false
	if key.length()==1 or key.ends_with("3"):
		draw_circle(center,button,fill)
		draw_arc(center,button,0.,TAU,24,edge,1.25,true)
	else:
		var corners:=PackedVector2Array()
		var side:float=-1. if key.begins_with("L") else 1.
		for p in [Vector2(-1,-1),Vector2(.48,-1),Vector2(.9,-.62),Vector2(1,.88),Vector2(-1,.88)]:
			corners.append(center+Vector2(button*side,radius)*p)
		draw_colored_polygon(corners,fill)
		corners.append(corners[0])
		draw_polyline(corners,edge,1.2,true)
	draw_string(bold,Vector2(x,baseline),before,HORIZONTAL_ALIGNMENT_LEFT,-1,text_size,ink)
	draw_string(bold,Vector2(center.x+button+3.,baseline),after,HORIZONTAL_ALIGNMENT_LEFT,-1,text_size,ink)
	draw_string(bold,center+Vector2(-button,radius*.42),cap,HORIZONTAL_ALIGNMENT_CENTER,button*2.,maxi(11,text_size-3),edge)
	return true

func hud_note(value:String, top:float, tint:Color = INK, pt:=16, opacity:=1.):
	if value.is_empty() or opacity <= 0.:return
	var w := ceilf(bold.get_string_size(L10n.ui(value), HORIZONTAL_ALIGNMENT_LEFT, -1, pt).x)
	var mid := size.x * .5
	if Profile.touch_ui:
		var area:=Layout.safe(size)
		mid=area.get_center().x
		w=minf(430.,w)
		top+=area.position.y if top<220. else 0.
	if Profile.pad_hint and PadSource.buttons.search(value):w+=18.
	var half := w * .5 + 20.
	var h := pt + 14.
	wash(Rect2(mid - half, top, half, h), true, .59 * opacity)
	wash(Rect2(mid, top, half, h), false, .59 * opacity)
	if pad_callout(value,mid,top+pt+5.,w,pt,Color(tint,tint.a*opacity)):return
	readout_text(Vector2(mid-w*.5,top + pt + 5.),w,Profile.binding_hint(value),pt,Color(tint,tint.a*opacity),bold,HORIZONTAL_ALIGNMENT_CENTER)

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
