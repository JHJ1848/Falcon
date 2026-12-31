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

static func rows(g)->Array:
	var keys:=[["移动鼠标","操纵 / 右键回中"],["WASD","偏转视角"],["左键 / Shift","按住加力"],
		["X / Z / T","增油 / 减油 / 自动油门"],["C","切换视角"],["F1 / F4","切换驾驶模式 / 侧栏"],
		["R","重新起飞"],["空格","按住收翼"] if g.airframe==0 else ["P","自动演示"]]
	if Profile.pad_hint:
		keys=[["左摇杆","调整方向"],["Start","继续飞行"],["RT","按住加力"],["Y","重新起飞" if not g.classic else "自动演示"],
			["X","切换视角"],["LB / L3","切换驾驶模式 / 侧栏"],["Back","振动开关"],["A","按住收翼"] if g.airframe==0 else ["LT","制动"]]
	elif not g.classic:
		keys[4]=["C / Tab","切换视角 / 座舱"]
		keys[6]=["F2 / F3","摄影 / 回放"]
		if g.expedition or g.operation:
			keys.append_array([["I / U","进近引导 / 停稳补给"],["L / N / Ctrl","起落架 / 襟翼 / 制动"]])
	if not Profile.pad_hint:g.flight_input.describe(keys,g.airframe)
	if not g.classic and (g.expedition or g.operation):
		if Profile.pad_hint:
			keys.append_array([["R3","侦听呼叫 / 拍摄"],["十字键 ↑","进近引导"]])
		if g.operation:
			keys.resize(8)
			keys.append(["",Missions.tip(Profile.operation,Profile.pad_hint,Profile.touch_hint)])
		elif not Profile.touch_hint and not Profile.pad_hint:keys[7]=["J / G","搜索与呼叫 / 切换地标"]
	if not g.classic and g.viewmode==4 and not Profile.pad_hint and not Profile.touch_hint:
		keys[4]=["Tab / F6","离舱 / 头显与平显"]
		keys[5]=["F1 / F4 / F10","驾驶 / 侧栏 / 仪表单位"]
		keys[6]=["F7 / F8 / F9","视像 / 分屏 / 点按仪表"]
	return keys

static func guide(ui,actions:Array,objective:String):
	var g=ui.game
	var keys:=rows(g)
	ui._open(588,"pause","玩法与操控",objective)
	ui._rule(162)
	for i in keys.size():
		var x:=36+(i%2)*349
		var y:=177+floori(i/2.)*35
		var first:=Profile.binding_hint(keys[i][0])
		var offset:=112 if first else 0
		if first:ui._label(ui.pane,x,y,108,30,first,16,ui.SKY,ui.bold)
		ui._label(ui.pane,x+offset,y,331-offset if first else 680,30,Profile.binding_hint(keys[i][1]),16)
	ui._rule(362)
	for slot in 2:
		var x:=36+slot*349
		var id:int=g.airframe*2+slot
		var skill=g.pilot.skills
		var ink:Color=skill.KIT[id].color
		Badge.mount(ui.pane,g.airframe,slot,Rect2(x,380,89,89),"" if Profile.touch_ui else "QE"[slot])
		ui._label(ui.pane,x+100,382,230,29,skill.KIT[id].title,19,ink,ui.bold)
		ui._label(ui.pane,x+100,412,232,26,TIPS[id],15)
		ui._label(ui.pane,x+100,440,231,26,L10n.ui("持续")+" %.1f s    "%skill.duration(id)+L10n.ui("冷却")+" %.1f s"%skill.reset_time(id),14,ui.MUTED,ui.gauge)
	ui._button("settings","系统设置",447,13,128,48)
	ui._actions(actions)
