extends "res://career/instrument_style.gd"

const Course = preload("res://course.gd")
const BACK = Color(.012, .031, .049, .59)
const TRACK = Color(.81, .91, 1., .28)
const SHADOW = Color(.01, .025, .035, .64)
var panel := surface(BACK, Color(EDGE,.20), 12)
var chip := surface(Color(.012,.032,.049,.67),Color(EDGE,.20),11)
var fade_chip := surface(BACK, EDGE, 12)
var pause_button := Button.new()
var _measured_at:=0
var _frame_count:=0
var _measured_fps:=0

func _ready():
	mouse_filter = MOUSE_FILTER_IGNORE
	pause_button.icon = preload("res://menu/icons/pause.svg")
	pause_button.expand_icon = true
	pause_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_button.add_theme_constant_override("icon_max_width", 21)
	pause_button.add_theme_stylebox_override("normal", chip)
	pause_button.add_theme_stylebox_override("hover", surface(NIGHT, SKY, 12))
	pause_button.add_theme_stylebox_override("pressed", surface(Color("345669"), SKY, 12))
	pause_button.accessibility_name = "暂停飞行"
	pause_button.tooltip_text = "暂停飞行  Esc"
	pause_button.focus_mode = FOCUS_NONE
	pause_button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	pause_button.pressed.connect(func(): game.action("pause"))
	add_child(pause_button)
	pause_button.set_anchors_preset(PRESET_TOP_RIGHT)
	pause_button.offset_left = -70
	pause_button.offset_right = -24
	pause_button.offset_top = 21
	pause_button.offset_bottom = 67

func _text(x:float, y:float, w:float, value:String, pt:int, color:Color = INK, font:Font = null, align:int = HORIZONTAL_ALIGNMENT_LEFT):
	draw_string(regular if not font else font, Vector2(x, y), value, align, w, pt, color)

func _draw():
	if not game or not game.pilot or not game.run: return
	var p = game.pilot
	var flying:bool = not (game.paused or game.crash or p.failed or p.victory)
	pause_button.visible = flying
	if not flying:
		_measured_at=0
		_measured_fps=0
		return
	var ground:float = game.valley.ground_y(p.actual)
	var height:float = maxf(0., p.actual.y - ground)
	_route(p, game.stage, game.run)
	_gate(p)
	if Profile.fps_meter:
		# Count rendered flight frames only. The engine-wide FPS gauge also
		# includes time spent loading terrain and can show 1–2 on takeoff.
		var now:=Time.get_ticks_usec()
		if _measured_at==0:
			_measured_at=now
			_frame_count=0
		else:_frame_count+=1
		if now-_measured_at>460000:
			_measured_fps=roundi(_frame_count*1000000./(now-_measured_at))
			_measured_at=now
			_frame_count=0
		draw_style_box(chip,Rect2(24,105,91,30))
		var fps_label:="%d  FPS"%_measured_fps if _measured_fps else "–  FPS"
		_text(29,126,81,fps_label,16,INK,gauge,HORIZONTAL_ALIGNMENT_CENTER)
	if game.prefer_mouse:
		var a:Vector2=game.pointer_anchor
		var pull:Vector2=(game.pointer-a).limit_length(108.)
		draw_arc(a,108.,0.,TAU,64,Color(INK,.23),1.1,true)
		draw_circle(a,4.,Color(INK,.65),true,-1.,true)
		_stroke(a,a+pull,SKY,.63,1.8)
		draw_circle(a+pull,12.,Color(BACK,.52),true,-1.,true)
		draw_arc(a+pull,12.,0.,TAU,32,SKY,1.9,true)
	if game.viewmode!=4:_dials(p, height)
	_prompts(p, game.stage, game.run, height)

func _route(p, stage:Dictionary, run):
	var mid := size.x * .5
	draw_style_box(panel, Rect2(24, 21, 284, 78))
	_text(41, 49, 186, route_name(stage), 18, INK, bold)
	_text(220, 49, 70, "%02d / %02d" % [p.passed, stage.gate_count], 16, SKY, gauge, HORIZONTAL_ALIGNMENT_RIGHT)
	var progress := clampf(p.d / float(stage.length), 0., 1.)
	draw_rect(Rect2(42, 61, 248, 3), TRACK)
	draw_rect(Rect2(42, 61, 248 * progress, 3), SKY)
	for gate in Course.GATES:
		var x:float = 42. + 248. * gate / stage.length
		draw_rect(Rect2(x - 1, 59, 2, 7), SKY if p.d >= gate else MUTED)
	_text(41, 86, 142, "依次穿过航门" if p.passed < stage.gate_count else "飞向终点", 14, MUTED)
	_text(191, 86, 99, "%.2f km" % (maxf(0, stage.length - p.d) * .001), 16, INK, gauge, HORIZONTAL_ALIGNMENT_RIGHT)

	draw_style_box(chip, Rect2(mid - 105, 21, 210, 46))
	_text(mid - 93, 52, 99, stopwatch(p.clock), 25, INK, gauge, HORIZONTAL_ALIGNMENT_CENTER)
	draw_rect(Rect2(mid + 13, 32, 1, 24), EDGE)
	if run.recovered:
		_text(mid + 16, 50, 84, "复飞", 16, AMBER, bold, HORIZONTAL_ALIGNMENT_CENTER)
	elif stage.relay:
		_text(mid + 17, 50, 83, "%.1f km" % ((game.relay_distance + p.d) * .001), 17, SKY, gauge, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		_text(mid + 16, 50, 84, "≤ %.1fs" % stage.par, 16, SKY if p.clock <= stage.par else MUTED, gauge, HORIZONTAL_ALIGNMENT_CENTER)
	if is_finite(run.delta) and not stage.relay:
		draw_style_box(chip, Rect2(mid - 59, 73, 118, 29))
		_text(mid - 58, 93, 116, "较最佳  %+.2f s" % run.delta, 14, SKY if run.delta <= 0 else AMBER, regular, HORIZONTAL_ALIGNMENT_CENTER)

	var x := size.x - 280.
	draw_style_box(panel, Rect2(x, 21, 198, 78))
	_text(x + 17, 52, 46, "得分", 15, MUTED)
	_text(x + 57, 54, 123, str(run.score), 26, INK, gauge, HORIZONTAL_ALIGNMENT_RIGHT)
	draw_arc(Vector2(x + 25, 78), 6.2, 0., TAU, 22, AMBER, 2.2, true)
	draw_circle(Vector2(x + 25, 78), 1.8, AMBER)
	_text(x + 40, 84, 52, "信标", 15, MUTED)
	var collected := "%d / %d" % [run.collected, stage.quota] if not stage.relay else str(run.collected)
	if not stage.relay and run.collected>=stage.quota:
		collected = str(run.collected)
		_stroke(Vector2(x+112,79),Vector2(x+116,83),AMBER,1.,2.)
		_stroke(Vector2(x+116,83),Vector2(x+125,72),AMBER,1.,2.)
	_text(x + 84, 85, 96, collected, 19, AMBER, gauge, HORIZONTAL_ALIGNMENT_RIGHT)
	if run.chain >= 2:
		draw_style_box(chip, Rect2(x + 82, 106, 116, 33))
		_text(x + 83, 129, 114, "%d  连击" % run.chain, 16, AMBER, bold, HORIZONTAL_ALIGNMENT_CENTER)

# Only mark the four corners of the gate. Fade before the frame would sweep across the cockpit.
func _gate(p):
	var i:int = p.passed
	if i >= Course.GATES.size(): return
	var cam:Camera3D = game.cam
	var target:Vector3 = Course.gate_center(i)
	if cam.is_position_behind(target): return
	var dist:float = Course.GATES[i] - p.d
	if dist < 32.: return
	var opacity := smoothstep(32., 110., dist)
	var point := cam.unproject_position(target)
	var safe := point.clamp(Vector2(68, 161), size - Vector2(68, 167))
	if safe.distance_squared_to(point) > 1.:
		var arrow := (point - safe).normalized()
		for side in [-1, 1]:
			_stroke(safe, safe - arrow * 13. + arrow.orthogonal() * 8. * side, SKY, opacity)
		return
	var axes:Basis = Course.gate_axis(i)
	var w:Vector3 = axes.x * Course.gate_width(i, game.airframe)
	var h:Vector3 = axes.y * Course.gate_height(i)
	var top := point.y
	for sx in [-1, 1]:
		for sy in [-1, 1]:
			var corner:Vector3 = target + w * sx + h * sy
			if cam.is_position_behind(corner): return
			var c := cam.unproject_position(corner)
			top = minf(top, c.y)
			var across := cam.unproject_position(corner - w * sx) - c
			var down := cam.unproject_position(corner - h * sy) - c
			_stroke(c, c + across.limit_length(11.), SKY, opacity)
			_stroke(c, c + down.limit_length(9.), SKY, opacity)
	# Where the aircraft would cross after releasing the stick. Account for
	# the short braking travel of the two rate axes, not world-space yaw.
	var strength := opacity * (1. - smoothstep(320., 560., dist))
	if strength > 0.:
		var offset:Vector2 = p.pos + p.vel * minf(.12, dist / maxf(1., p.speed))
		var crossing := Course.center(Course.GATES[i]) + Vector3(offset.x, offset.y, 0.)
		if not cam.is_position_behind(crossing):
			var mark := cam.unproject_position(crossing)
			draw_arc(mark, 4.5, 0., TAU, 20, Color(SHADOW, strength * .68), 3.7, true)
			draw_arc(mark, 4.5, 0., TAU, 20, Color(INK, strength), 1.7, true)
			for s in [-1, 1]:
				_stroke(mark + Vector2(s * 5, 0), mark + Vector2(s * 15, 0), INK, strength)
			_stroke(mark + Vector2(0, -5), mark + Vector2(0, -10), INK, strength)
	if top > 145.:
		var tag := Vector2(point.x - 37, top - 13)
		var caption := "%d m" % roundi(dist)
		draw_string_outline(gauge, tag, caption, HORIZONTAL_ALIGNMENT_CENTER, 74, 16, 4, Color(SHADOW, opacity * .8))
		draw_string(gauge, tag, caption, HORIZONTAL_ALIGNMENT_CENTER, 74, 16, Color(INK, opacity))

func _stroke(a:Vector2, b:Vector2, color:Color, opacity:float, width:float=2.):
	draw_line(a, b, Color(SHADOW, opacity * .66), width+2., true)
	draw_line(a, b, Color(color, opacity), width, true)

func _dials(p, height:float):
	var base := size.y - 128.
	var right := size.x - 218.
	draw_style_box(panel, Rect2(24, base, 194, 104))
	draw_style_box(panel, Rect2(right, base, 194, 104))
	_text(41, base + 26, 128, "空速", 15, MUTED)
	_text(41, base + 68, 104, "%.0f" % (p.speed * 3.6), 42, INK, gauge)
	_text(137, base + 66, 61, "km/h", 17, MUTED, gauge)
	var energy:float = clampf(p.energy, 0., 1.)
	var state := "冷却" if p.cooling else "加力"
	_text(41, base + 92, 42, state, 14, WARN if p.cooling else AMBER)
	for j in 12:
		var r := Rect2(80 + 10 * j, base + 82, 8, 8)
		draw_rect(r, TRACK)
		r.size.x *= clampf(12 * energy - j, 0., 1.)
		draw_rect(r, WARN if p.cooling else AMBER)
	var color := WARN if height < 6. else INK
	_text(right + 17, base + 26, 122, "离地高度", 15, MUTED)
	_text(right + 16, base + 68, 112, "%.1f" % height if height < 100 else "%.0f" % height, 39, color, gauge)
	_text(right + 119, base + 66, 26, "m", 18, MUTED, gauge)
	_text(right + 17, base + 92, 132, ("低空掠行" if game.stage.get("free",false) else "低空补能") if game.run.low else "升降  %+.1f m/s" % (p.speed * sin(p.gamma)), 14, AMBER if game.run.low else MUTED)
	for j in 9:
		var width := 13 if j % 2 == 0 else 7
		draw_rect(Rect2(right + 177 - width, base + 18 + j * 8, width, 1.5), MUTED)
	var mark := Vector2(right + 163, base + 82. - 64. * clampf(height / 80., 0., 1.))
	draw_colored_polygon(PackedVector2Array([mark, mark + Vector2(-8, -5), mark + Vector2(-8, 5)]), WARN if height < 6 else SKY)

func _message(value:String, y:float, color:Color = INK, font_size:int = 16, opacity:float = 1.):
	var width := ceilf(bold.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x) + 38.
	var x := (size.x - width) * .5
	fade_chip.bg_color = Color(BACK, BACK.a * opacity)
	fade_chip.border_color = Color(EDGE, EDGE.a * opacity)
	draw_style_box(fade_chip, Rect2(x, y, width, 40))
	_text(x, y + 26., width, value, font_size, Color(color, opacity), bold, HORIZONTAL_ALIGNMENT_CENTER)

func _plan(p,stage:Dictionary,run,height:float)->String:
	var pad:bool = game.controller.device >= 0
	var pitch_up="S" if Profile.invert_y else "W"
	var pitch_down="W" if Profile.invert_y else "S"
	var last_axis="向上" if not Profile.invert_y else "向下"
	var recover=("左摇杆"+last_axis if pad else pitch_up)+"   拉起"
	if game.demo:return "航线演示     Y   接管重飞" if pad else "航线演示     R   接管重飞"
	if height<5.5:return recover+"    近地警告"
	if game.countdown>0. and run.recovered:return "从第 %d 道航门后复飞    ·    本局不计时限"%p.passed
	if p.clock-run.last_dive<1.26:
		return recover+"    回到主航线" if height<15. else "低空挑战完成    ·    抵达终点另奖 180 CR"
	if game.countdown>0. or (p.clock<3.1 and stage.id==0):
		if pad:return "左摇杆    调整方向      RT    加力"
		if game.prefer_mouse or game.pointer_boost:return "左键拖动调整方向    ·    右键加力"
		return "A / D    横移      %s / %s    抬升与下降      Shift    加力"%[pitch_up,pitch_down]
	var fork:int=run.index if run.low_routes.has(run.index) else run.index+1
	if run.low_routes.has(fork):
		var gap:float=-run.low_routes[fork].z-p.d
		if gap<480. and gap>0.:
			if height<12.:return "瞄准双标    ·    通过后拉起"
			if gap>132.:return "选线    上方常规信标    ·    下方双标加力 +25%"
	if p.passed<Course.GATES.size():
		var gap:float=Course.GATES[p.passed]-p.d
		var look:float=clampf(gap,.0,p.speed*1.45)
		var near_lesson=stage.id==0 and p.passed>=2
		var cue_at:float=p.d+look if near_lesson else Course.GATES[p.passed]
		var aim:Vector2=Course.guide_offset(cue_at)-(p.pos+p.vel*.118)
		var tolerance:float=Course.gate_width(p.passed,game.airframe)-Course.SPANS[game.airframe]
		var ax:=absf(aim.x)
		var ay:=absf(aim.y)
		if gap>50. and (near_lesson or gap<390.+p.warning_range) and (Profile.assist or near_lesson):
			if ax>(3.9 if near_lesson else tolerance*.79) and ax>ay:
				var dir="左" if aim.x<0. else "右"
				if game.prefer_mouse:return "向"+dir+"拖动    对准航门"
				var key=("A" if aim.x<0. else "D")
				return "摇杆向"+dir+"轻推" if pad else "轻点 "+key+" 向"+dir+"横移    松开后保持航向"
			if ay>(5.4 if near_lesson else 7.) and p.clock-run.last_dive>1.2:
				return recover if aim.y>0. else ("摇杆下降" if pad else pitch_down+"   降低高度")
			if near_lesson and absf(p.vel.x)>4.:return "松开摇杆    保持航向" if pad else "松开方向键    保持航向"
	if Profile.guides==0 and stage.id!=0:return ""
	if stage.id==0 and p.passed==0:return "对准航门中心    金色信标补充加力"
	if stage.id==0 and p.passed==1 and not p.burn_command and p.energy>.32:
		return "按住 RT 开启加力" if pad else "按住 Shift 开启加力"
	if p.frame_id==0 and p.fold>.45:return "主翼收拢"
	if p.throttle_trim>=0.:return "手动油门  %d%%    Q   自动巡航"%roundi(p.throttle_trim*100.)
	return ""

func _prompts(p, stage:Dictionary, run, height:float):
	if game.countdown>0.:
		var origin:=Vector2(size.x*.5,size.y*.27)
		draw_circle(origin,34,BACK,true,-1.,true)
		draw_arc(origin,34,-PI*.5,-PI*.5+TAU*fposmod(game.countdown,1.),64,SKY,2.,true)
		_text(origin.x-36,origin.y+13,72,str(ceili(game.countdown)),36,INK,gauge,HORIZONTAL_ALIGNMENT_CENTER)
	var message:=_plan(p,stage,run,height)
	if not message.is_empty():
		var accent:=WARN if height<5.5 else AMBER if message.contains("双标") else INK
		_message(message,size.y*.644 if game.viewmode==4 else size.y-78.,accent)
	if run.notice!="" and run.notice_age<1.5 and game.countdown<=0.:
		_message(run.notice,119.,AMBER if p.clock-run.last_dive<1.5 else SKY,17,1.-smoothstep(1.06,1.5,run.notice_age))
