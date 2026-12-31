extends "res://career/instrument_style.gd"

const Course = preload("res://course.gd")
const BACK = Color(.012, .031, .049, .59)
const TRACK = Color(.81, .91, 1., .28)
const SHADOW = Color(.01, .025, .035, .64)
var panel := backplate()
var chip := surface(Color(.012,.032,.049,.67),Color(EDGE,.20),11)
var fade_chip := surface(BACK, EDGE, 12)
var pause_button := Button.new()

func _ready():
	mouse_filter = MOUSE_FILTER_IGNORE
	pause_button.icon = preload("res://menu/icons/pause.svg")
	pause_button.expand_icon = true
	pause_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_button.add_theme_constant_override("icon_max_width", 21)
	pause_button.add_theme_stylebox_override("normal", chip)
	pause_button.add_theme_stylebox_override("hover", surface(NIGHT, SKY, 12))
	pause_button.add_theme_stylebox_override("pressed", surface(Color("345669"), SKY, 12))
	pause_button.accessibility_name = L10n.ui("暂停飞行")
	pause_button.tooltip_text = L10n.ui("暂停飞行  Esc")
	pause_button.focus_mode = FOCUS_NONE
	pause_button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	ScoreAudio.bind_hover(pause_button)
	pause_button.pressed.connect(func(): game.action("pause"))
	add_child(pause_button)
	pause_button.set_anchors_preset(PRESET_TOP_RIGHT)
	pause_button.offset_left = -70
	pause_button.offset_right = -24
	pause_button.offset_top = 21
	pause_button.offset_bottom = 67

func _text(x:float, y:float, w:float, value:String, pt:int, color:Color = INK, font:Font = null, align:int = HORIZONTAL_ALIGNMENT_LEFT):
	L10n.draw(self,regular if not font else font, Vector2(x, y), value, align, w, pt, color)

func _draw():
	if not game or not game.pilot or not game.run: return
	var p = game.pilot
	var flying:bool = not (game.paused or game.crash or p.failed or p.victory)
	pause_button.visible = flying and not game.flight_input.enabled and not Profile.touch_ui
	if not flying:
		if p.victory and not game.demo and not game.operation and not game.result_shown and not game.supply and not game.paused:
			_crossed(p)
		if p.victory and game.operation and not (Profile.hud_off or game.result_shown or game.paused):game.run.tally.paint(self)
		return
	if Profile.hud_off:return
	if not game.airfield or game.airfield.phase!=game.airfield.Phase.FLIGHT:return
	var ground:float = game.airfield.deck_height(p.actual)
	var height:float = maxf(0., p.actual.y - ground)
	_route(p, game.stage, game.run)
	if not Profile.touch_ui and p.clock<2.2 and not game.demo and not game.operation and not game.stage.get("free",false):
		_route_title(p.clock)
	if not compact and game.flight_input.enabled and not Profile.touch_ui:
		draw_style_box(chip,Rect2(size.x-70,21,46,46))
		_text(size.x-70,50,46,"Esc",15,INK,gauge,HORIZONTAL_ALIGNMENT_CENTER)
	if not p.navigating:_gate(p)
	if not compact and game.viewmode!=4 and not Profile.touch_ui:_dials(p, height)
	if not game.airfield.guidance:_prompts(p, game.stage, game.run, height)
	if game.stage.relay and game.relay_drive:game.relay_fx.hud(self)
	if not game.demo:game.run.tally.paint(self)

func _chrono(p,stage:Dictionary,run):
	if game.operation:return # Its deadline and objective replace the race counters.
	var progress:float=p.progress() if p.navigating else clampf(p.d/stage.length,0.,1.)
	if immersive and p.clock>3. and run.notice_age>1.5 and progress<.85:return
	var tint:=SKY if stage.relay or p.clock<=stage.par else AMBER
	var split:String="%.1f km"%((game.relay_distance+progress*stage.length)*.001) if stage.relay else "%d / %d"%[run.collected,stage.quota]
	wash(Rect2(0,20,256,48),false,.55)
	readout_text(Vector2(27,48),100,stopwatch(p.clock),22,INK)
	var center:=Vector2(135.,41.)
	draw_arc(center,5.5,0.,TAU,20,HUD_SHADE,3.8,true)
	draw_arc(center,5.5,0.,TAU,20,AMBER,1.8,true)
	draw_circle(center,1.7,AMBER)
	readout_text(Vector2(149,47),100,split,17,AMBER)
	hud_rule(Vector2(28,59),Vector2(216,59),Color(INK,.32),1.)
	if progress>.002:hud_rule(Vector2(28,59),Vector2(28+188.*progress,59),tint,2.)
	var info:=""
	if run.recovered:info="复飞"
	elif is_finite(run.delta) and not stage.relay:info="%+.2f s"%run.delta
	elif p.clock<3.:info=route_name(stage)
	if info!="":readout_text(Vector2(28,81),232,info,15,tint,bold)

func _route(p, stage:Dictionary, run):
	if flight_compact:
		begin_readouts()
		_chrono(p,stage,run)
		end_readouts()
		return
	var mid := size.x * .5
	draw_style_box(panel, Rect2(24, 21, 284, 78))
	_text(41, 49, 186, route_name(stage), 18, INK, bold)
	var progress:float = p.progress() if p.navigating else clampf(p.d/stage.length,0.,1.)
	var remaining:float = p.actual.distance_to(p.destination) if p.navigating else maxf(0.,stage.length-p.d)
	_text(220, 49, 70, "%d%%"%floori(progress*100.), 16, SKY, gauge, HORIZONTAL_ALIGNMENT_RIGHT)
	draw_rect(Rect2(42, 61, 248, 3), TRACK)
	draw_rect(Rect2(42, 61, 248 * progress, 3), SKY)
	draw_texture_rect(preload("res://menu/icons/target.svg"),Rect2(41,71,18,18),false,SKY)
	_text(68, 86, 108, "终点" if p.navigating else "演示", 14, MUTED)
	_text(191, 86, 99, "%.2f km" % (remaining * .001), 16, INK, gauge, HORIZONTAL_ALIGNMENT_RIGHT)

	draw_style_box(chip, Rect2(mid - 105, 21, 210, 46))
	_text(mid - 93, 52, 99, stopwatch(p.clock), 25, INK, gauge, HORIZONTAL_ALIGNMENT_CENTER)
	draw_rect(Rect2(mid + 13, 32, 1, 24), EDGE)
	if run.recovered:
		_text(mid + 16, 50, 84, "复飞", 16, AMBER, bold, HORIZONTAL_ALIGNMENT_CENTER)
	elif stage.relay:
		_text(mid + 17, 50, 83, "%.1f km" % ((game.relay_distance + progress*stage.length) * .001), 17, SKY, gauge, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		_text(mid + 16, 50, 84, "≤ %.1fs" % stage.par, 16, SKY if p.clock <= stage.par else MUTED, gauge, HORIZONTAL_ALIGNMENT_CENTER)
	if is_finite(run.delta) and not stage.relay:
		draw_style_box(chip, Rect2(mid - 59, 73, 118, 29))
		_text(mid - 58, 93, 116, "较最佳  %+.2f s" % run.delta, 14, SKY if run.delta <= 0 else AMBER, regular, HORIZONTAL_ALIGNMENT_CENTER)

	var x := size.x - 280.
	draw_style_box(panel, Rect2(x, 21, 198, 78))
	draw_texture_rect(preload("res://menu/icons/medal.svg"),Rect2(x+16,32,23,23),false,SKY)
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
	if strength > 0. and (game.viewmode not in [0,4] or point.distance_to(Layout.director_center(size,game.viewmode==4))>105.*Layout.director_scale(size)):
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
		var tag:=guidance_label(Vector2(point.x,top-13.),37.)-Vector2(37.,0.)
		if not tag.is_finite():return
		var caption := "%d m" % roundi(dist)
		L10n.outline(self,gauge, tag, caption, HORIZONTAL_ALIGNMENT_CENTER, 74, 16, 4, Color(SHADOW, opacity * .8))
		L10n.draw(self,gauge, tag, caption, HORIZONTAL_ALIGNMENT_CENTER, 74, 16, Color(INK, opacity))

func _stroke(a:Vector2, b:Vector2, color:Color, opacity:float, width:float=2.):
	draw_line(a, b, Color(SHADOW, opacity * .66), width+2., true)
	draw_line(a, b, Color(color, opacity), width, true)

func _dials(p, height:float):
	var base := size.y - 128.
	var right := size.x - 218.
	draw_style_box(panel, Rect2(24, base, 194, 104))
	draw_style_box(panel, Rect2(right, base, 194, 104))
	draw_texture_rect(preload("res://menu/icons/jet.svg"),Rect2(41,12+base,20,20),false,SKY)
	_text(69, base + 27, 88, "空速", 15, MUTED)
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
	draw_texture_rect(preload("res://menu/icons/up.svg"),Rect2(right+15,12+base,18,18),false,color)
	_text(right + 41, base + 26, 103, "离地", 15, MUTED)
	_text(right + 16, base + 68, 112, "%.1f" % height if height < 100 else "%.0f" % height, 39, color, gauge)
	_text(right + 119, base + 66, 26, "m", 18, MUTED, gauge)
	_text(right + 17, base + 92, 132, ("低空掠行" if game.stage.get("free",false) else "低空补能") if game.run.low else "升降  %+.1f m/s" % (p.speed * sin(p.gamma)), 14, AMBER if game.run.low else MUTED)
	for j in 9:
		var width := 13 if j % 2 == 0 else 7
		draw_rect(Rect2(right + 177 - width, base + 18 + j * 8, width, 1.5), MUTED)
	var mark := Vector2(right + 163, base + 82. - 64. * clampf(height / 80., 0., 1.))
	draw_colored_polygon(PackedVector2Array([mark, mark + Vector2(-8, -5), mark + Vector2(-8, 5)]), WARN if height < 6 else SKY)

func _message(value:String, y:float, color:Color = INK, font_size:int = 16, opacity:float = 1.):
	if flight_compact:
		hud_note(value,y,color,font_size,opacity)
		return
	value=Profile.binding_hint(value)
	var width := ceilf(bold.get_string_size(L10n.ui(value), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x) + 38.
	var x := (size.x - width) * .5
	fade_chip.bg_color = Color(BACK, BACK.a * opacity)
	fade_chip.border_color = Color(EDGE, EDGE.a * opacity)
	draw_style_box(fade_chip, Rect2(x, y, width, 40))
	_text(x, y + 26., width, value, font_size, Color(color, opacity), bold, HORIZONTAL_ALIGNMENT_CENTER)

func _airspace_prompt(p) -> String:
	var zone = p.airspace
	if not zone.warning:return ""
	if zone.turn==0:return "已转向空域内侧"
	var turn: String = "左转" if zone.turn < 0 else "右转"
	if zone.recovering:return "越界保护    " + turn
	if is_finite(zone.seconds_left) and zone.seconds_left<11.:
		return ("空域边界    %.1f 秒    " % zone.seconds_left) + turn
	return ("空域边界    %d m    " % maxi(0,roundi(zone.distance_m))) + turn

func _plan(p,stage:Dictionary,run,height:float)->String:
	var pad:bool=Profile.pad_hint
	var recover:String=game.flight_input.rotate_hint()+"   紧急拉起"
	if game.demo:return "航线演示    ·    轻触开始驾驶" if Profile.touch_hint else ("航线演示     A   接管重飞" if pad else "航线演示     R   接管重飞")
	if p.computer.pullup>0.:return "地形保护   ↑   自动拉起"
	if p.stalling:return "失速    ·    放低机头，恢复油门"
	if height<5.5:return recover+"    近地警告"
	if p.airspace.warning:return _airspace_prompt(p)
	if p.clock-run.last_dive<1.26:
		return recover if height<15. else "低空挑战完成    ·    抵达终点另奖 180 CR"
	if immersive:return ""
	if game.viewmode!=4 and p.clock<(2.2 if compact else 3.1) and stage.id==0:
		if pad:return "左摇杆微调    LB 手动接管" if p.computer.enabled else "左摇杆转向    RT 加力"
		return game.flight_input.hint(p.computer.enabled)
	if Profile.guides>0 and p.actual.distance_to(p.destination)<550.:
		return "终点范围    %d m    ·    任意方向进入"%Course.FINISH_RADIUS
	if not compact and p.throttle_trim>=0.:
		var trim:="手动油门  %d%%    Back + L3   自动巡航" if pad else "手动油门  %d%%    T   自动巡航"
		return trim%roundi(p.throttle_trim*100.)
	return ""

func _prompts(p, stage:Dictionary, run, height:float):
	var message:=_plan(p,stage,run,height)
	if not message.is_empty():
		var accent:=WARN if height<5.5 or (not game.demo and p.stalling) else AMBER if message.contains("双标") or (not game.demo and p.airspace.warning) else INK
		_message(message,prompt_y(),accent)
	if run.notice!="" and run.notice_age<1.5 and not (flight_compact and game.operation):
		var offset:=119.
		if not game.demo and game.radio and not game.radio.caption.is_empty():
			offset=212. if p.systems.thermal_lock or p.systems.heat>.72 or not p.systems.fault().is_empty() else 169.
		if flight_compact and not game.demo:offset=notice_top()+(32. if game.airfield.time<game.airfield.hint_until else 0.)
		_message(run.notice,offset,AMBER if p.clock-run.last_dive<1.5 else SKY,17,1.-smoothstep(1.06,1.5,run.notice_age))

func _route_title(t:float):
	var stage:Dictionary=game.stage
	var alpha:=smoothstep(.01,.23,t)*(1.-smoothstep(1.35,2.18,t))
	var x:=size.x*.5
	var y:=size.y*.246
	var advance:=1. if Profile.still else smoothstep(.0,.47,t)
	var title:String=("%02d    %s"%[stage.leg+1,stage.area]) if stage.relay else stage.name
	var stamp:="%s    /    %.1f km"%[title,stage.length*.001]
	var visible_color:=Color(SKY,alpha)
	readout_text(Vector2(x-241.,y+9.-advance*9.),482.,stamp,21,Color(INK,alpha),bold,HORIZONTAL_ALIGNMENT_CENTER)
	hud_rule(Vector2(x-71.*advance,y+12.),Vector2(x+71.*advance,y+12.),visible_color,2.)

func _crossed(p):
	var t:float=game.elapsed
	var phase:float=game.finish_length()
	var signal_time:=1.28 if Profile.still else t
	var fade:=1.-smoothstep(phase-.15,phase,t)
	var left:=size.x*.068
	var base:=size.y*.726
	var stride:=minf(179.,size.x*.184)
	var reveal:=smoothstep(.0,.31,signal_time)
	var stage:Dictionary=game.stage
	var pulse:float=0. if Profile.still else exp(-t*9.7)
	if pulse>.015:draw_rect(Rect2(Vector2.ZERO,size),Color(.72,.96,1.,.21*pulse))
	var score:="%s    /    %s"%[stage.area,("航段 %02d 完成"%(stage.leg+1)) if stage.relay else "航线完成"]
	wash(Rect2(0.,base-67.,minf(size.x,4.7*stride+left),165.),false,.62*fade*reveal)
	readout_text(Vector2(left,base-19),size.x*.8,score,27,Color(INK,reveal*fade),bold)
	hud_rule(Vector2(left,base),Vector2(left+4.*stride*reveal,base),Color(PHOSPHOR,reveal*fade),2.5)
	var values:=[stage.length*.001,p.peak_speed*3.6,p.perfect,game.run.max_chain]
	var formats:=["%.1f km","%.0f km/h","%02d","× %02d"]
	var titles:=["航程","最高速度","精准穿门","最高连击"]
	for i in 4:
		var k:=smoothstep(.11+.133*i,.51+.133*i,signal_time)
		var at:=Vector2(left+i*stride,base+38.+(1.-k)*11.)
		readout_text(at,stride-3.,formats[i]%(values[i]*k),25,Color(PHOSPHOR,k*fade))
		readout_text(at+Vector2(1.,24.),stride-3.,titles[i],14,Color(MUTED,k*fade),regular)
	if t>.47:
		var key:="轻触继续" if Profile.touch_hint else ("A  继续" if Profile.pad_hint else "Enter  继续")
		readout_text(Vector2(size.x-220.,size.y-44.),166.,key,15,Color(MUTED,fade),regular,HORIZONTAL_ALIGNMENT_RIGHT)
