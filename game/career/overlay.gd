extends "res://career/instrument_style.gd"

const PANEL_WIDTH = 754
const INSET = 36
const INNER = PANEL_WIDTH - 2 * INSET
const LABELS = {
	"build":"构筑图谱",
	"resume": "继续飞行", "retry": "重新起飞", "next": "下一航线",
	"relay": "无限接力", "routes": "选择航线", "home": "主菜单",
	"operations":"选择任务", "replay":"飞行回放", "explore": "更换空域", "bay": "机库", "finish": "返航结算", "recover": "复飞此段"
}
var buttons := {}
var pane:Panel
var draft
var pause_rail:=false
const RAIL_ICONS = {"resume":"play", "assist":"director", "guide":"control", "retry":"cycle",
	"routes":"route", "operations":"target", "explore":"jet", "finish":"hangar", "home":"back", "build":"orbit"}

func _ready():
	process_mode = PROCESS_MODE_ALWAYS
	# Reuse the flight fonts so opening the report doesn't rebuild CJK fallbacks.
	regular=game.hud.regular
	bold=game.hud.bold
	gauge=game.hud.gauge
	hide()
	resized.connect(_layout)

func _draw():
	if draft and draft.visible:return
	if pause_rail:
		wash(Rect2(size.x-490.,0.,490.,size.y),true,.42)
	else:
		draw_rect(Rect2(Vector2.ZERO, size), Color(.011, .022, .041, .46))

func _layout():
	if draft:draft.fit(size)
	if not pane: return
	pane.scale = Vector2.ONE * minf(size.x / 1280., size.y / 720.)
	pane.position = ((size - pane.size * pane.scale) * .5).round()
	if pause_rail:pane.position.x=roundf(size.x-(pane.size.x+32.)*pane.scale.x)

func close_panel():
	hide()
	if draft:draft.dismiss()
	buttons.clear()
	pause_rail=false
	if pane:
		pane.hide()
		pane.queue_free()
		pane = null

func _open(height:int, symbol:String, heading:String, detail:String, accent:Color = SKY):
	close_panel()
	pane = Panel.new()
	pane.size = Vector2(PANEL_WIDTH, height)
	pane.mouse_filter = MOUSE_FILTER_IGNORE
	pane.add_theme_stylebox_override("panel",backplate())
	add_child(pane)
	_layout()
	show()
	queue_redraw()
	_icon(pane, symbol, 36, 27, 26, accent)
	_label(pane, 74, 25, 440, 30, route_name(game.stage), 17, accent, bold)
	if compact and symbol=="pause":
		_button("fold","收起说明",592,13,126,48)
	else:
		_label(pane, 460, 25, 258, 30, str(game.stage.area) if not game.stage.relay else "无限接力", 16, MUTED, regular, HORIZONTAL_ALIGNMENT_RIGHT)
	_label(pane, 34, 62, 452, 59, heading, 37, INK, bold)
	_label(pane, 36, 124, INNER, 30, detail, 17, MUTED)
	pane.modulate.a = .33
	create_tween().bind_node(pane).tween_property(pane, "modulate:a", 1., .17).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _place(parent:Control, widget:Control, x:float, y:float, w:float, h:float):
	widget.position = Vector2(x, y)
	widget.size = Vector2(w, h)
	widget.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(widget)

func _label(parent:Control, x:float, y:float, w:float, h:float, value:String, pt:int, col:Color = INK, font:Font = null, align:int = HORIZONTAL_ALIGNMENT_LEFT):
	var label := Label.new()
	label.text = value
	label.clip_text = true
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment = align
	label.add_theme_font_size_override("font_size", pt)
	label.add_theme_font_override("font", regular if not font else font)
	label.add_theme_color_override("font_color", col)
	_place(parent, label, x, y, w, h)

func _icon(parent:Control, id:String, x:float, y:float, side:float, color:Color):
	var icon := TextureRect.new()
	icon.texture = load("res://menu/icons/%s.svg" % id)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.modulate = color
	_place(parent, icon, x, y, side, side)

func _rule(y:int):
	var rule := ColorRect.new()
	rule.color = EDGE
	_place(pane, rule, INSET, y, INNER, 1)

func _button(id:String, caption:String, x:float, y:float, w:float, h:float, primary:bool = false) -> Button:
	var b := Button.new()
	b.name = id
	b.text = caption
	b.accessibility_name = caption
	b.add_theme_font_override("font", bold)
	b.add_theme_font_size_override("font_size", 17)
	var bg := Color("d9eff8") if primary else Color(.16, .26, .33, .50)
	var text_color := NIGHT if primary else INK
	for key in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(key, text_color)
	b.add_theme_stylebox_override("normal", surface(bg, EDGE, 14))
	b.add_theme_stylebox_override("hover", surface(bg.lightened(.13), SKY, 14))
	b.add_theme_stylebox_override("pressed", surface(bg.darkened(.12), SKY, 14))
	var ring := surface(Color.TRANSPARENT, SKY, 18, 2)
	ring.set_expand_margin_all(4.)
	b.add_theme_stylebox_override("focus", ring)
	_place(pane, b, x, y, w, h)
	b.focus_mode = FOCUS_ALL
	b.mouse_filter = MOUSE_FILTER_STOP
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	ScoreAudio.bind_hover(b)
	b.pressed.connect(_activate.bind(id))
	buttons[id] = b
	return b

func _activate(id:String):
	if not visible or not buttons.has(id):return
	if id=="build":show_build()
	elif id=="guide" or id=="fold":
		var opening:=id=="guide"
		show_pause(opening)
		buttons["fold" if opening else "guide"].grab_focus()
	else:
		game.action(id)

func _actions(ids:Array):
	var width := floorf((INNER - 12. * (ids.size() - 1)) / ids.size())
	for i in ids.size():
		var id:String = ids[i]
		_button(id, LABELS[id], INSET + i * (width + 12.), pane.size.y - 87, width, 53, i == 0)
	_focus_ring(ids+["fold"] if buttons.has("fold") else ids)

func _focus_ring(ids:Array):
	for i in ids.size():
		var b:Button = buttons[ids[i]]
		var prev := b.get_path_to(buttons[ids[i - 1]])
		var following := b.get_path_to(buttons[ids[(i + 1) % ids.size()]])
		b.focus_neighbor_left = prev
		b.focus_neighbor_right = following
		b.focus_neighbor_top = prev
		b.focus_neighbor_bottom = following
		b.focus_next = following
		b.focus_previous = prev
	buttons[ids[0]].grab_focus()

func _metric(x:int, y:int, title:String, value:String, width:int = 161, color:Color = INK):
	_label(pane, x, y, width, 26, title, 15, MUTED)
	_label(pane, x, y + 26, width, 37, value, 26, color, gauge)

func _mode_button():
	if game.demo:return
	var b:=_button("assist","",312,67,158,46)
	b.tooltip_text="切换驾驶模式"
	b.pressed.connect(_mode_label)
	_mode_label()
	b.focus_neighbor_bottom=b.get_path_to(buttons.resume)
	buttons.resume.focus_neighbor_top=buttons.resume.get_path_to(b)

func _mode_label():
	var b:Button=buttons.assist
	var key:="LB    " if game.controller.device>=0 else ("" if Profile.touch_ui else "F1    ")
	b.text=key+("自动档" if game.pilot.computer.enabled else "手动档")
	b.accessibility_name="切换驾驶模式，当前"+b.text

# Keep pause actions accessible while leaving the flight in view. The full
# shortcut reference is shared with the original, always-expanded layout.
func _pause_rail(title:String,metric:String,actions:Array):
	close_panel()
	pause_rail=true
	var order:=actions.duplicate()
	order.insert(1,"guide")
	if not game.demo:order.insert(1,"assist")
	pane=Panel.new()
	pane.size=Vector2(308.,132.+56.*order.size())
	pane.mouse_filter=MOUSE_FILTER_IGNORE
	pane.add_theme_stylebox_override("panel",surface(Color(HUD_SHADE,.82),Color(SKY,.21),14))
	add_child(pane)
	_layout()
	show()
	queue_redraw()
	_icon(pane,"pause",25,22,18,PHOSPHOR)
	_label(pane,53,15,112,32,"飞行暂停",16,PHOSPHOR,bold)
	_label(pane,165,15,118,32,metric,16,SKY,gauge,HORIZONTAL_ALIGNMENT_RIGHT)
	_label(pane,24,49,260,44,title,24,INK,bold)
	for index in order.size():
		var id:String=order[index]
		var b:=_button(id,LABELS.get(id,"操控说明"),20.,104.+56.*index,268.,48.,index==0)
		if index!=0:b.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		_icon(b,RAIL_ICONS[id],16,14,20,NIGHT if index==0 else SKY)
		if id=="assist":
			b.tooltip_text="切换驾驶模式"
			b.pressed.connect(_mode_label)
			_mode_label()
	_focus_ring(order)
	if not Profile.still:
		pane.modulate.a=.38
		pane.create_tween().tween_property(pane,"modulate:a",1.,.12)

func show_pause(expanded:=false):
	var stage:Dictionary = game.stage
	var actions:=["resume", "finish", "retry", "routes", "home"] if stage.relay else ["resume", "retry", "operations" if game.operation else "routes", "home"]
	if game.relay_drive:actions.insert(1,"build")
	if compact and not expanded:
		var title:String=preload("res://operations/catalog.gd").TITLES[Profile.operation] if game.operation else route_name(stage)
		_pause_rail(title,stopwatch(game.pilot.clock,true),actions)
		return
	var pad:bool = game.controller.device >= 0
	var tip := "自动档跟随航线，手动档自由飞行"
	if game.relay_drive:tip="B   构筑图谱     /     局内强化保留至本次返航"
	_open(478, "pause", "飞行暂停", tip)
	_label(pane, 509, 66, 209, 50, stopwatch(game.pilot.clock, true), 29, SKY, gauge, HORIZONTAL_ALIGNMENT_RIGHT)
	_rule(173)
	var controls := [
		["移动鼠标", "操纵 / 右键回中"], ["WASD", "偏转视角"],
		["左键 / Shift", "按住加力"], ["X / Z / T", "增油 / 减油 / 自动"],
		["C / Tab", "切换视角 / 座舱"], ["F4 / H / M", "侧栏 / 仪表 / 静音"],
		["R", "重新起飞"], ["空格", "按住收翼"] if game.airframe == 0 else ["P", "自动演示"]
	]
	game.flight_input.describe(controls)
	if pad:
		controls[0] = ["左摇杆", "调整方向"]
		controls[1] = ["Start", "继续飞行"]
		controls[2][0] = "RT"
		controls[3] = ["Y", "重新起飞"]
		controls[4] = ["X", "切换视角"]
		controls[5] = ["L3", "仪表侧栏"]
		controls[6] = ["Back", "振动开关"]
		if game.airframe == 0: controls[7][0] = "A"
	for i in controls.size():
		var x := 36 + (i % 2) * 352
		var y := 188 + floori(i / 2.) * 35
		_label(pane, x, y, 104, 30, controls[i][0], 16, SKY, bold)
		_label(pane, x + 112, y, 218, 30, controls[i][1], 16)
	var extra := preload("res://systems/abilities.gd").pair(game.airframe)+"     ·     P   航线演示     ·     F2   摄影    F3   回放"
	if Profile.touch_ui:extra = preload("res://systems/abilities.gd").pair(game.airframe).replace("Q  ","").replace("E  ","") + ("    ·    长按收翼" if game.airframe==0 else "")
	if pad:extra = "Y   重新起飞    ·    B   返回    ·    左摇杆   调整方向"
	_label(pane,36,331,INNER,34,extra,15,MUTED)
	_actions(actions)
	_mode_button()

func prepare_relay():
	if draft:return
	draft=load("res://career/relay/console.gd").new()
	add_child(draft)
	draft.setup(self)
	_layout()

func show_supply(_next_stage:Dictionary):
	close_panel()
	show()
	draft.present("supply")
	_layout()
	queue_redraw()

func show_build(shortcut:=false):
	if not draft or not game.relay_drive:return
	close_panel()
	show()
	draft.present("flight" if shortcut else ("result" if game.result_shown else "pause"))
	_layout()
	queue_redraw()

func _medal(index:int, title:String, goal:String, active:bool, fresh:bool):
	var x := 36 + index * 231
	var box := Panel.new()
	var fill := Color(.21, .44, .52, .40) if active else Color(.025, .06, .09, .40)
	box.add_theme_stylebox_override("panel", surface(fill, SKY if active else EDGE, 13))
	_place(pane, box, x, 280, 220, 82)
	_icon(box, "medal", 12, 23, 36, AMBER if active else Color(.73, .81, .86, .53))
	_label(box, 56, 11, 113, 29, title, 17, INK if active else MUTED, bold)
	_label(box, 56, 41, 161, 27, goal, 14, MUTED)
	if fresh:
		_label(box, 164, 12, 48, 26, "新获", 14, AMBER, bold)
	elif active:
		_icon(box, "check", 180, 15, 20, SKY)

func show_result(data:Dictionary):
	var stage:Dictionary = game.stage
	var won:bool = data.won
	var relay:bool = stage.relay
	var reason := str(data.get("reason", ""))
	var heading := "航线完成" if won else "航线未完成"
	var note := reason if reason != "" else "调整航向后重新起飞"
	if relay:
		heading = "接力结束"
		note = "完成 %d 段    ·    %s" % [data.legs, reason if reason != "" else "安全返航"]
	elif won:
		note = "已抵达终点"
		if data.get("unlocked_id", -1) >= 0:
			note = "已解锁第 %02d 条航线" % (data.unlocked_id + 1)
		elif stage.id == 8: note = "已抵达生涯最后一条航线的终点"
	if data.get("best", false): note += "    ·    " + ("最远里程" if relay else "最佳用时") + "更新"
	if data.get("paint_unlock",-1)>0:
		note += "    ·    解锁「%s」涂装"%Profile.PAINT_NAMES[data.paint_unlock]
	var pending:bool=data.get("pending",false)
	if pending:
		note=reason+"    ·    可从第 %d 门后复飞一次，保留通关和收集奖励"%game.run.checkpoint.gate
		heading="航段失误"
	elif data.get("recovered",false):
		heading="复飞完成" if won else "复飞结束"
	var summary:Dictionary=data.get("relay_summary",{})
	if not summary.is_empty():heading=summary.rating
	_open(547 if not summary.is_empty() else 479, "wings" if won or relay else "route", heading, note, SKY if won or relay else WARN)
	_label(pane, 437, 62, 281, 53, ("离场 +%d CR" if pending else "+ %d CR") % data.get("reward", 0), 25 if pending else 30, AMBER, gauge, HORIZONTAL_ALIGNMENT_RIGHT)
	if data.get("relay_credit",0)>0:
		_label(pane,434,102,284,22,"含军需补贴   + %d CR"%data.relay_credit,14,AMBER,regular,HORIZONTAL_ALIGNMENT_RIGHT)
	elif data.get("dive_reward",0)>0:
		_label(pane,454,102,264,22,"含低空双标奖励   + %d CR"%data.dive_reward,14,AMBER,regular,HORIZONTAL_ALIGNMENT_RIGHT)
	_rule(173)
	_metric(36, 191, "飞行得分", str(data.score), 169, SKY)
	_metric(214, 191, "累计里程" if relay else "飞行用时", "%.2f km" % (data.distance * .001) if relay else stopwatch(data.seconds, true))
	_metric(393, 191, "收集信标", str(data.collected))
	_metric(566, 191, "最高连击", "× %d" % data.chain)
	if relay:
		_rule(269)
		_metric(36, 287, "飞行用时", stopwatch(data.seconds, true))
		_metric(214, 287, "精准过门", str(data.perfect))
		_metric(393, 287, "低空掠行", "%.0f m" % data.skim)
		_metric(566, 287, "完成航段", str(data.legs))
	else:
		var mask:int = data.get("mask", 0)
		var earned:int = data.get("earned", 0)
		_medal(0, "抵达终点", "自由选线", mask & 1 != 0, earned & 1 != 0)
		_medal(1, "信标收集", "收集 %d 枚信标" % stage.quota, mask & 2 != 0, earned & 2 != 0)
		_medal(2, "限时冲刺", "复飞不计时限" if data.get("recovered",false) else "%.1f 秒内抵达" % stage.par, mask & 4 != 0, earned & 4 != 0)
	var actions := ["retry", "bay", "routes", "home"]
	if not summary.is_empty():
		var record:Dictionary=Profile.record_for(9)
		_rule(363)
		_label(pane,36,374,INNER,29,"%s   /   强化 %d     进化 %d     目标 %d     精英 %d"%[summary.school,summary.picks,summary.links,summary.objectives,summary.elite],17,SKY,bold)
		var rewards:="合金 +%d"%summary.get("materials",0)
		var prints:Array=summary.get("prints",[])
		if not prints.is_empty():rewards+="     新蓝图 ×%d"%prints.size()
		_label(pane,36,405,INNER,27,"最远 %.2f km    最高分 %d    %s    局内强化已清空"%[record.distance*.001,record.score,rewards],15,MUTED)
		actions.insert(1,"build")
	if pending:actions.push_front("recover")
	if won and not relay: actions.push_front("next" if stage.id < 8 else "relay")
	_actions(actions)

func show_operation(data:Dictionary):
	var task=preload("res://operations/catalog.gd")
	var id:int=Profile.operation
	var accent:Color=SKY if data.won else WARN
	var title:String=task.TITLES[id]+("   ·   达成" if data.won else "   ·   失败")
	_open(433,task.GLYPHS[id],title,data.reason,accent)
	_label(pane,462,62,256,55,"+ %s CR"%Profile.format_cr(data.reward),27,AMBER,gauge,HORIZONTAL_ALIGNMENT_RIGHT)
	_rule(172)
	_metric(36,192,"任务得分","%d"%data.score)
	_metric(215,192,"飞行时间",stopwatch(data.seconds,true))
	_metric(394,192,"航程","%.2f km"%(data.distance*.001))
	_metric(566,192,"飞行经验","+%d XP"%data.xp,150,accent)
	var tag:String="首次达成" if data.get("first",false) else ("刷新最佳" if data.get("best",false) else "挑战记录已更新")
	if not data.won:tag=task.GOALS[id]
	_label(pane,36,274,500,32,tag,16,MUTED)
	_label(pane,526,274,191,32,"F3    精彩回放",16,SKY,bold,HORIZONTAL_ALIGNMENT_RIGHT)
	_actions(["retry","operations","bay","home"])
