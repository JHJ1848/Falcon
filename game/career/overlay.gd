extends "res://career/instrument_style.gd"

const Reference=preload("res://career/flight_reference.gd")
var _reference:=false
var _from_guide:=false
const PANEL_WIDTH = 754
const INSET = 36
const INNER = PANEL_WIDTH - 2 * INSET
const LABELS = {
	"build":"构筑图谱", "settings":"系统设置", "guide":"玩法与操控",
	"resume": "继续飞行", "retry": "重新起飞", "next": "下一航线",
	"relay": "无限接力", "routes": "选择航线", "home": "主菜单",
	"operations":"选择任务", "replay":"飞行回放", "explore": "更换空域", "bay": "机库", "finish": "返航结算", "recover": "复飞此段"
}
var buttons := {}
var pane:Panel
var _focus_order:Array=[]
var _last_focus:String
var _hint_updates:Array[Callable]=[]
var draft
var pause_rail:=false
const RAIL_ICONS = {"resume":"play", "settings":"gear", "guide":"control", "retry":"cycle",
	"routes":"route", "operations":"target", "explore":"jet", "finish":"hangar", "home":"back", "build":"orbit"}

func _ready():
	process_mode = PROCESS_MODE_ALWAYS
	# Reuse the flight fonts so opening the report doesn't rebuild CJK fallbacks.
	regular=game.hud.regular
	bold=game.hud.bold
	gauge=game.hud.gauge
	hide()
	resized.connect(_layout)
	Profile.input_source.changed.connect(_source_changed)
	# The parent becomes visible before its buttons when a replay closes.
	visibility_changed.connect(_restore_focus,CONNECT_DEFERRED)

func _source_changed():
	for refresh in _hint_updates:refresh.call()
	_restore_focus()

func _watch_hint(refresh:Callable):
	_hint_updates.append(refresh)
	refresh.call()

func _device_hint(field:Label,keyboard:String,pad:String,touch:String=""):
	_watch_hint(func():
		var value:=pad if Profile.pad_hint else (touch if Profile.touch_hint else keyboard)
		field.visible=not value.is_empty()
		L10n.assign(field,Profile.binding_hint(value)))

func _draw():
	if draft and draft.visible:return
	if pause_rail:
		wash(Rect2(size.x-490.,0.,490.,size.y),true,.42)
	else:
		draw_rect(Rect2(Vector2.ZERO, size), Color(.011, .022, .041, .46))

var _last_safe:Rect2

func _process(_dt):
	if visible and Profile.touch_ui and Layout.safe(size)!=_last_safe:_layout()

func _layout():
	var area:=Layout.safe(size)
	_last_safe=area
	if draft:draft.fit(size)
	if not pane:return
	pane.scale = Vector2.ONE * minf(area.size.x / 1280., area.size.y / 720.)
	pane.position = (area.get_center() - pane.size * pane.scale * .5).round()
	if pause_rail:pane.position.x=roundf(area.end.x-(pane.size.x+32.)*pane.scale.x)

func close_panel():
	hide()
	if draft:draft.dismiss()
	_focus_order.clear()
	_last_focus=""
	_hint_updates.clear()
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
	_label(pane,74,25,360,30,"经典飞行" if game.classic else route_name(game.stage),17,accent,bold)
	if symbol not in ["pause","gear"]:
		_label(pane, 460, 25, 258, 30, str(game.stage.area) if not game.stage.relay else "无限接力", 16, MUTED, regular, HORIZONTAL_ALIGNMENT_RIGHT)
	_label(pane, 34, 62, 452, 59, heading, 37, INK, bold)
	var description:=_label(pane, 36, 124, INNER, 30, detail, 17, MUTED)
	pane.modulate.a = .33
	create_tween().bind_node(pane).tween_property(pane, "modulate:a", 1., .17).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	return description

func _place(parent:Control, widget:Control, x:float, y:float, w:float, h:float):
	widget.position = Vector2(x, y)
	widget.size = Vector2(w, h)
	widget.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(widget)

func _label(parent:Control, x:float, y:float, w:float, h:float, value:String, pt:int, col:Color = INK, font:Font = null, align:int = HORIZONTAL_ALIGNMENT_LEFT)->Label:
	var label := Label.new()
	label.clip_text = true
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment = align
	label.add_theme_font_size_override("font_size", pt)
	label.add_theme_font_override("font", regular if not font else font)
	label.add_theme_color_override("font_color", col)
	_place(parent, label, x, y, w, h)
	L10n.assign(label,value)
	return label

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
	b.accessibility_name = L10n.ui(caption)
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
	L10n.assign(b,caption)
	b.focus_mode = FOCUS_ALL
	b.mouse_filter = MOUSE_FILTER_STOP
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	ScoreAudio.bind_hover(b)
	b.pressed.connect(_activate.bind(id))
	b.focus_entered.connect(func():_last_focus=id)
	buttons[id] = b
	return b

func _activate(id:String):
	if not visible or not buttons.has(id):return
	if id=="settings":
		_from_guide=_reference
		Reference.settings(self)
	elif id=="close_settings":
		show_pause(_from_guide)
		buttons.settings.grab_focus()
	elif id in Reference.OPTIONS:Reference.adjust(self,id)
	elif id=="build":show_build()
	elif id=="guide" or id=="fold":
		var opening:=id=="guide"
		show_pause(opening)
		buttons["fold" if opening else "guide"].grab_focus()
	elif game.classic:
		match id:
			"home":game.exit_classic()
			"retry":game.reset(false)
			"resume":game.pause_classic(false)
	else:
		game.action(id)

func _actions(ids:Array):
	var width := floorf((INNER - 12. * (ids.size() - 1)) / ids.size())
	for i in ids.size():
		var id:String = ids[i]
		_button(id, LABELS[id], INSET + i * (width + 12.), pane.size.y - 87, width, 53, i == 0)
	var order:=ids.duplicate()
	if buttons.has("settings"):order.append("settings")
	if buttons.has("fold"):order.append("fold")
	_focus_ring(order)

func _focus_ring(ids:Array):
	_focus_order=ids.duplicate()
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
	var legend:=_label(pane,14,pane.size.y-29,pane.size.x-28,22,"",14,MUTED,regular,HORIZONTAL_ALIGNMENT_CENTER)
	var hint:="左摇杆 / 十字键  选择    A  确认    B  返回"
	if not game.classic and game.result_shown and not game.operation and not game.stage.get("shadow",false):
		hint="左摇杆 / 十字键  选择    A  确认    X  回放    B  返回"
	_device_hint(legend,"",hint)
	buttons[ids[0]].grab_focus()

func _restore_focus():
	if not Profile.pad_hint or not is_visible_in_tree() or not pane:return
	if get_viewport().gui_get_focus_owner() in buttons.values():return
	var last:Button=buttons.get(_last_focus)
	if last and last.is_visible_in_tree() and not last.disabled and last.focus_mode!=FOCUS_NONE:last.grab_focus()
	else:pad_move(KEY_DOWN)

# Resolve only this panel's enabled controls. The pause rail and the row of
# report actions loop in either axis. Grids keep the nearest column.
func pad_move(key:int)->bool:
	if not pane or not is_visible_in_tree() or key not in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN]:return false
	var rows:={}
	var first:Button
	for id in _focus_order:
		var b:Button=buttons[id]
		if b.disabled or not b.is_visible_in_tree() or b.focus_mode==FOCUS_NONE:continue
		if not first:first=b
		var y:=b.position.y
		if not rows.has(y):rows[y]=[]
		rows[y].append(b)
	if not first:return false
	var current:=get_viewport().gui_get_focus_owner()
	if not current or not rows.has(current.position.y) or current not in rows[current.position.y]:
		first.grab_focus()
		return true
	var direction:=-1 if key in [KEY_LEFT,KEY_UP] else 1
	var row:Array=rows[current.position.y]
	if rows.size()==1 or (key in [KEY_LEFT,KEY_RIGHT] and row.size()>1):
		row[posmod(row.find(current)+direction,row.size())].grab_focus()
	else:
		var levels:=rows.keys()
		levels.sort()
		var next_y=levels[posmod(levels.find(current.position.y)+direction,levels.size())]
		var x:=current.get_rect().get_center().x
		var target:Button=rows[next_y][0]
		for b:Button in rows[next_y]:
			if absf(b.get_rect().get_center().x-x)<absf(target.get_rect().get_center().x-x):target=b
		target.grab_focus()
	return true

func _metric(x:int, y:int, title:String, value:String, width:int = 161, color:Color = INK):
	_label(pane, x, y, width, 26, title, 15, MUTED)
	_label(pane, x, y + 26, width, 37, value, 26, color, gauge)

func back()->bool:
	if buttons.has("close_settings"):
		_activate("close_settings")
		return true
	if buttons.has("fold"):
		_activate("fold")
		return true
	return false

# Keep pause actions accessible while leaving the flight in view. The full
# shortcut reference is shared with the original, always-expanded layout.
func _pause_rail(title:String,metric:String,actions:Array):
	close_panel()
	pause_rail=true
	var order:=actions.duplicate()
	order.insert(1,"guide")
	order.insert(2,"settings")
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
	_focus_ring(order)
	if not Profile.still:
		pane.modulate.a=.38
		pane.create_tween().tween_property(pane,"modulate:a",1.,.12)

func pause_actions(expanded:bool,title:String,metric:String,actions:Array,goal:String):
	_reference=expanded or not compact
	if _reference:Reference.guide(self,actions,goal)
	else:_pause_rail(title,metric,actions)

func show_pause(expanded:=false):
	if game.classic:
		pause_actions(expanded,"经典飞行","",["resume","retry","home"],"穿过航门，抵达航线终点")
		return
	var stage:Dictionary=game.stage
	var tasks=preload("res://operations/catalog.gd")
	var actions:=["resume","finish","retry","routes","home"] if stage.relay else ["resume","retry","operations" if game.operation else "routes","home"]
	var goal:String=tasks.GOALS[Profile.operation] if game.operation else "收集信标，穿过航门，尽快抵达终点"
	var title:String=tasks.TITLES[Profile.operation] if game.operation else route_name(stage)
	if game.relay_drive:
		actions.insert(1,"build")
	pause_actions(expanded,title,stopwatch(game.pilot.clock,true),actions,goal)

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
	var replay:=_label(pane,526,274,191,32,"",16,SKY,bold,HORIZONTAL_ALIGNMENT_RIGHT)
	_device_hint(replay,"F3    精彩回放","X    精彩回放")
	_actions(["retry","operations","bay","home"])
