extends "res://career/overlay.gd"

func show_pause(expanded:=false):
	var pad:bool=game.controller.device>=0
	var mission:bool=game.operation!=null
	var tasks=preload("res://operations/catalog.gd")
	var actions:=["resume","retry","operations" if mission else "explore","home"]
	if compact and not expanded:
		_pause_rail(tasks.TITLES[Profile.operation] if mission else game.stage.area,"%.2f km"%(game.run.traveled*.001),actions)
		return
	var hint:="J  搜索隐藏地点与限时事件    ·    G  切换地标"
	if pad:hint="R3  搜索与呼叫    ·    RB  切换地标"
	elif Profile.touch_ui:hint="更多 · 呼叫    搜索隐藏地点与限时事件"
	_open(523,"pause",tasks.TITLES[Profile.operation] if mission else "自由飞行",tasks.GOALS[Profile.operation] if mission else hint)
	_label(pane,472,66,246,50,"%.2f km"%(game.run.traveled*.001),29,SKY,gauge,HORIZONTAL_ALIGNMENT_RIGHT)
	_rule(166)
	var keys=[
		["移动鼠标","转弯与俯仰 / 右键回中"],["WASD","偏转视角，松开复位"],
		["左键 / Shift","按住加力"],["Z / X / T","减油 / 增油 / 自动"],
		["Q / E","机型技能"],["1–4","滚筒 / 筋斗 / 倒飞 / 眼镜蛇"],
		["C / Tab","镜头 / 座舱"],["I / U","进近引导 / 停稳补给"],
		["L / N / Ctrl","起落架 / 襟翼 / 制动"],["F2 / F3 / F4","摄影 / 回放 / 侧栏"]
	]
	game.flight_input.describe(keys)
	if pad:
		keys=[["左摇杆","倾斜与俯仰"],["RT","按住加力"],["RB","切换地标"],
			["X","切换镜头"],["Y / L3","重飞 / 仪表侧栏"],["十字键 ↑","进近引导"],["十字键 ↓","收放起落架"],
			["十字键 ←","襟翼"],["LT","制动"],["R3","侦听呼叫 / 拍摄"]]
	for i in keys.size():
		var x:=36+(i%2)*349
		var y:=181+floori(i/2.)*35
		_label(pane,x,y,110,30,keys[i][0],17,SKY,bold)
		_label(pane,x+112,y,215,30,keys[i][1],16)
	var tip:="Y  重新起飞    ·    A  补给    ·    R3  拍摄"
	if not pad:tip=preload("res://systems/abilities.gd").pair(game.airframe)+"     "
	if game.airframe==0:tip+=("按住 A 收翼。" if pad else "按住空格收翼。")
	if mission:tip=tasks.tip(Profile.operation,pad,Profile.touch_ui)
	elif Profile.touch_ui and not pad:
		tip="长按推力加速，滑动空白处环顾。" + (" 按住收翼可折叠机翼。" if game.airframe==0 else "")
	_label(pane,36,375,INNER,34,tip,16,MUTED)
	_actions(actions)
	_mode_button()

func show_result(data:Dictionary):
	var run=game.run
	_open(429,"wings","试飞结束",data.reason+"    ·    已记录地标保留，重新起飞可继续探索。",WARN)
	_label(pane,443,64,276,50,"+ %d CR"%run.paid,29,AMBER,gauge,HORIZONTAL_ALIGNMENT_RIGHT)
	_rule(172)
	_metric(36,191,"航程","%.2f km"%(run.traveled*.001))
	_metric(215,191,"用时",stopwatch(game.pilot.clock,true))
	_metric(394,191,"最高空速","%.0f km/h"%(3.6*run.top_speed))
	_metric(566,191,"地标进度","%d / 3"%run.count_marks())
	_label(pane,36,273,INNER,30,"留意地形高度，接近山体时提前拉起。",16,MUTED)
	_actions(["retry","explore","bay","home"])
