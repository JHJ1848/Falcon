extends RefCounted
## In-flight pages share the pause panel so restoring focus never resumes flight.
const Badge=preload("res://systems/skill_badge.gd")
const Missions=preload("res://operations/catalog.gd")
const TIPS=[
	"降低空速，收紧转弯","短时提速，冲出弯道",
	"回收储能，降低油耗","提高极速，额外耗油",
	"节油巡航，精准穿门续时","瞬间变向，精准穿门连锁"]
const OPTIONS={
	"hud_layout":["飞行仪表",["标准","极简","专业","关闭"]],
	"course_aids":["航线引导",["关闭","中心线","参考环","两者"]],
	"hud_size":["仪表尺寸",["80%","100%","118%"]],
	"hud_opacity":["仪表透明度",["60%","80%","100%"]],
	"shake":["镜头震动",["关闭","开启"]],
	"muted":["游戏声音",["开启","关闭"]],
	"fps_meter":["显示实时帧率",["关闭","开启"]],
	"subtitle_language":["无线电字幕",["跟随界面","中文","English","关闭"]],
	"sweep_toggle":["轻触收翼",["关闭","开启"]],
	"speed_lens":["速度镜头",["关闭","开启"]],
	"hold_pitch":["手动俯仰保持",["关闭","开启"]],
	"cockpit_mode":["座舱显示",["全景头显","组合平显"]]}
const TRAIT=["director","route","full","hide","orbit","volume","tune","manual","sweep","director","control","full"]

static func settings(ui):
	ui._open(585,"gear","系统设置","更改即时生效，返回后继续飞行")
	ui._rule(167)
	var ids:=[]
	for id in OPTIONS:
		if id=="sweep_toggle" and not Profile.touch_ui:continue
		if id in ["fps_meter","hold_pitch","speed_lens","cockpit_mode"] and ui.game.classic:continue
		var i:=ids.size()
		var x:=36.+(i%2)*349.
		var y:=174.+floorf(i/2.)*53.
		var b:Button=ui._button(id,"",x,y,333,49)
		ui._icon(b,TRAIT[OPTIONS.keys().find(id)],14,13,23,ui.SKY)
		ui._label(b,46,5,155,39,OPTIONS[id][0],16,ui.INK,ui.bold)
		ui._label(b,203,5,113,39,"",16,ui.PHOSPHOR,ui.bold,HORIZONTAL_ALIGNMENT_RIGHT)
		describe(b,id)
		ids.append(id)
	ui._button("close_settings","返回",549,498,169,55,true)
	var hint:Label=ui._label(ui.pane,36,504,496,40,"",15,ui.MUTED)
	ui._device_hint(hint,"","主菜单 → 系统设置 → 手柄    调整摇杆与振动")
	ui._focus_ring(ids+["close_settings"])

static func describe(button:Button,id:String):
	var field:Label=button.get_child(-1)
	var value:String=OPTIONS[id][1][int(Profile.get(id))]
	L10n.assign(field,value)
	button.accessibility_name=L10n.ui(OPTIONS[id][0])+"   "+L10n.ui(value)

static func adjust(ui,id:String):
	var now=Profile.get(id)
	if now is bool:Profile.set(id,not now)
	else:Profile.set(id,(now+1)%OPTIONS[id][1].size())
	if id=="muted":Profile.apply_audio()
	if id=="subtitle_language":Profile.apply_language()
	Profile.persist()
	var g=ui.game
	if id=="hold_pitch" and "hold_pitch" in g.pilot:g.pilot.hold_pitch=Profile.hold_pitch
	for surface in [g.hud,g.flight_display,g.airport_display]:
		surface.self_modulate.a=Profile.hud_alpha
		surface.queue_redraw()
	describe(ui.buttons[id],id)

static func pad_rows(g)->Array:
	var mission:int=Profile.operation if g.operation else -1
	var ground:="快速起飞 / 停稳补给" if mission<0 and g.airfield.can_return() else "快速起飞"
	if g.airframe==0:ground="按住收翼 · "+ground
	var special:=["RB / R3","机型技能"]
	if g.expedition:special=["RB / R3","切换地标 / 搜索与呼叫"]
	elif mission==Missions.SHADOW:special=["RB / R3","切换目标 / 拍摄"]
	elif mission==Missions.RECON:special=["R3","拍摄"]
	elif mission>=0:special=["Back + X","切换至驾驶舱"]
	elif not g.classic and g.stage.get("shadow",false):special=["R3","辅助驾驶选线"]
	var keys:=[["左摇杆","调整方向"],["右摇杆","环顾，松开复位"],
		["RT / LT","推力 / 制动"],["LB / L3","切换驾驶模式 / 侧栏"],
		["X","切换视角"],["Start / B","暂停 / 继续"],
		["A",ground],["Y","长按 0.7 秒重新起飞"],
		["Back","点按切换振动，按住查看快捷键"],special]
	if mission not in [Missions.AEROBATICS,Missions.EMERGENCY]:
		if g.airfield.can_return():
			keys.append_array([["↑ / ↓","请求进近 / 起落架"],["← / →","襟翼 / 快速起飞"]])
		else:
			keys.append_array([["↓ / ←","起落架 / 襟翼"],["→","快速起飞"]])
	if mission>=0:keys.append(["",Missions.tip(mission,true,false)])
	return keys

static func rows(g)->Array:
	if Profile.pad_hint:return pad_rows(g)
	var keys:=[["移动鼠标","操纵 / 右键回中"],["WASD","偏转视角"],["左键 / Shift","按住加力"],
		["X / Z / T","增油 / 减油 / 自动油门"],["C","切换视角"],["F1 / F4","切换驾驶模式 / 侧栏"],
		["R","重新起飞"],["空格","按住收翼"] if g.airframe==0 else ["P","自动演示"]]
	if not g.classic:
		keys[4]=["C / Tab","切换视角 / 座舱"]
		keys[6]=["F2 / F3","摄影 / 回放"]
		if g.expedition or g.operation:
			keys.append_array([["I / U","进近引导 / 停稳补给"],["L / N / Ctrl","起落架 / 襟翼 / 制动"]])
	g.flight_input.describe(keys,g.airframe)
	if not g.classic and (g.expedition or g.operation):
		if g.operation:
			keys.resize(8)
			keys.append(["",Missions.tip(Profile.operation,false,Profile.touch_hint)])
		elif not Profile.touch_hint:keys[7]=["J / G","搜索与呼叫 / 切换地标"]
	if not g.classic and g.viewmode==4 and not Profile.touch_hint:
		keys[4]=["Tab / F6","离舱 / 头显与平显"]
		keys[5]=["F1 / F4 / F10","驾驶 / 侧栏 / 仪表单位"]
		keys[6]=["F7 / F8 / F9","视像 / 分屏 / 点按仪表"]
	return keys

static func guide(ui,actions:Array,objective:String):
	var detail:Label=ui._open(588,"pause","玩法与操控",objective)
	if "build" in actions:
		ui._device_hint(detail,"B   构筑图谱     /     局内强化保留至本次返航",
			"暂停菜单 → 构筑图谱    /    局内强化保留至本次返航","更多 · 构筑    /    局内强化保留至本次返航")
	elif not ui.game.classic and ui.game.stage.get("shadow",false):
		ui._device_hint(detail,objective,"掠海穿过两组低标可补能。辅助驾驶按 R3 选线，手动档自行压低。",objective)
	ui._rule(162)
	ui._rule(362)
	var bindings:=Control.new()
	ui._place(ui.pane,bindings,0,0,ui.pane.size.x,ui.pane.size.y)
	ui._watch_hint(_show_bindings.bind(ui,bindings))
	ui._button("settings","系统设置",447,13,128,48)
	if ui.compact:ui._button("fold","收起说明",592,13,126,48)
	ui._actions(actions)

# Rebuild the read-only part only. Mouse and touch capture, focus and the
# selected action survive when another controller takes over mid-page.
static func _show_bindings(ui,bindings:Control):
	for item in bindings.get_children():item.free()
	var g=ui.game
	var keys:=rows(g)
	var spacing:=35 if keys.size()<=10 else (31 if keys.size()<=12 else 27)
	for i in keys.size():
		var x:=36+(i%2)*349
		var y:=(177 if keys.size()<=10 else 168)+floori(i/2.)*spacing
		var first:=Profile.binding_hint(keys[i][0])
		var offset:=(90 if Profile.pad_hint else 112) if first else 0
		if first:ui._label(bindings,x,y,offset-4,mini(30,spacing),first,16,ui.SKY,ui.bold)
		ui._label(bindings,x+offset,y,331-offset if first else 680,mini(30,spacing),Profile.binding_hint(keys[i][1]),16)
	for slot in 2:
		var x:=36+slot*349
		var id:int=g.airframe*2+slot
		var skill=g.pilot.skills
		var ink:Color=skill.KIT[id].color
		var key:="" if Profile.touch_ui or Profile.touch_hint else "QE"[slot]
		var title:String=skill.KIT[id].title
		if Profile.pad_hint:
			key=g.pad_controls.skill_cap(slot)
			if key.begins_with("+"):
				title=Profile.input_source.cap("Back")+" + "+key.substr(1)+"   "+L10n.ui(title)
				key=""
		Badge.mount(bindings,g.airframe,slot,Rect2(x,380,89,89),key)
		ui._label(bindings,x+100,382,230,29,title,19,ink,ui.bold)
		ui._label(bindings,x+100,412,232,26,TIPS[id],15)
		ui._label(bindings,x+100,440,231,26,L10n.ui("持续")+" %.1f s    "%skill.duration(id)+L10n.ui("冷却")+" %.1f s"%skill.reset_time(id),14,ui.MUTED,ui.gauge)
