extends "res://career/overlay.gd"

func show_pause():
	var pad:bool=game.controller.device>=0
	_open(523,"pause","自由飞行","贴近地标 185 m 内自动记录，每个地标首次发现可获得 450 CR。")
	_label(pane,472,66,246,50,"%.2f km"%(game.run.traveled*.001),29,SKY,gauge,HORIZONTAL_ALIGNMENT_RIGHT)
	_rule(166)
	var keys=[
		["A / D","倾斜转弯"],["W / S","下降 / 抬升" if Profile.invert_y else "抬升 / 下降"],
		["Shift","按住加力"],["Z / X / Q","减油 / 增油 / 自动"],
		["P","自动改平"],["G","切换地标"],
		["C / Tab","镜头 / 座舱"],["H / M","仪表 / 静音"],
		["R","重新起飞"],["Esc","返回飞行"]
	]
	if pad:
		keys=[["左摇杆","倾斜与俯仰"],["RT","按住加力"],["LB","自动改平"],["RB","切换地标"],
			["X","切换镜头"],["Y","重新起飞"],["Start","返回飞行"],["B","返回飞行"]]
	for i in keys.size():
		var x:=36+(i%2)*349
		var y:=181+floori(i/2.)*35
		_label(pane,x,y,110,30,keys[i][0],17,SKY,bold)
		_label(pane,x+112,y,215,30,keys[i][1],16)
	var tip:="训练燃油无限，松开加力后逐步恢复。"
	if game.airframe==0:tip+=("按住 A 收翼。" if pad else "按住空格收翼。")
	if not pad:tip+="    F2   摄影"
	_label(pane,36,375,INNER,34,tip,16,MUTED)
	_actions(["resume","retry","explore","home"])

func show_result(data:Dictionary):
	var run=game.run
	_open(429,"wings","试飞结束",data.reason+"    ·    已记录地标保留，重新起飞可继续探索。",WARN)
	_label(pane,443,64,276,50,"+ %d CR"%run.paid,29,AMBER,gauge,HORIZONTAL_ALIGNMENT_RIGHT)
	_rule(172)
	_metric(36,191,"航程","%.2f km"%(run.traveled*.001))
	_metric(215,191,"用时",stopwatch(game.pilot.clock,true))
	_metric(394,191,"最高空速","%.0f km/h"%(3.6*run.top_speed))
	_metric(566,191,"地标进度","%d / 3"%run.count_marks())
	_label(pane,36,273,INNER,30,"接近山体前提前拉起，按 P 恢复平飞。" if game.controller.device<0 else "接近山体前提前拉起，按 LB 恢复平飞。",16,MUTED)
	_actions(["retry","explore","bay","home"])
