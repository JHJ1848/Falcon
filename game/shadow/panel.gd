extends "res://career/overlay.gd"
const Tape=preload("res://shadow/tape.gd")
const Contest=preload("res://shadow/contest.gd")

func show_pause(expanded:=false):
	pause_actions(expanded,"追影归航",stopwatch(game.race_time,true),
		["resume","retry","routes","home"],"掠海穿过两组低标可补能。辅助驾驶按 G 或 R3 选线，手动档自行压低。")

func show_result(data:Dictionary):
	var tone:=PHOSPHOR if data.won else (SKY if data.arrived else WARN)
	var title:="航迹已保留" if game.contest.last else "未能归航"
	if data.arrived:title="航迹已生成" if data.first else ("追影成功" if data.won else "未能反超")
	if data.arrived and not data.first and data.delta==0.:title="同时抵达"
	if data.arrived and not data.saved:title="航迹未保存"
	var reason:String=data.reason
	if data.arrived and data.saved:
		if data.first:reason="本趟航迹已保存，选择对手再飞一趟。"
		elif data.won and data.reward==110:reason="追影获胜。还要快于 %.2f 秒，才能拿到本档奖金。"%data.target
		else:reason=L10n.ui(game.rival_title)+"    /    "+L10n.ui("影机提前 %.2f 秒"%game.lead if game.lead>0. else "同步起飞")
	_open(610,"cycle",title,reason,tone)
	_label(pane,460,62,258,53,"+ %d CR"%data.reward,25,AMBER,gauge,HORIZONTAL_ALIGNMENT_RIGHT)
	_rule(165)
	_metric(36,175,"本趟用时",stopwatch(data.seconds,true))
	_metric(206,175,"反超时限",stopwatch(game.deadline,true) if game.opponent else "—")
	_metric(382,175,"终点差距","%+.2f s"%data.delta if data.arrived and game.opponent else "—",160,tone)
	_metric(560,175,"最高速度","%d km/h"%roundi(game.pilot.peak_speed*3.6),160,SKY)
	_rule(249)
	_sectors()
	_label(pane,36,333,545,34,game.review.advice(game,data),16,SKY,bold)
	_device_hint(_label(pane,571,333,147,34,"",15,MUTED,bold,HORIZONTAL_ALIGNMENT_RIGHT),"F3    精彩回放","X    精彩回放")
	_rule(379)
	_label(pane,36,393,121,43,"下趟对手",17,INK,bold)
	_label(pane,36,446,300,29,"获胜奖金时限",15,MUTED)
	var trial:float=game.contest.target(3)
	var note:="刷新个人最快    " if data.best else "个人最快    "
	if data.record>0.:
		_label(pane,346,446,372,29,L10n.ui(note)+stopwatch(data.record,true),16,SKY,bold,HORIZONTAL_ALIGNMENT_RIGHT)
	var order:=[]
	for i in 3:
		var slot:="rival"+str(i)
		var label:String=Contest.NAMES[i]
		if i==0 and not game.contest.last:label="首趟记录"
		var active:bool=game.contest.available(i)
		var b:=_button(slot,label,161+i*190,393,177,43,i==Contest.choice and active)
		b.disabled=not active
		if active:order.append(slot)
		else:
			b.modulate.a=.38
			b.focus_mode=FOCUS_NONE
	var solo:bool=(Contest.choice==0 and not game.contest.last) or not game.contest.available(Contest.choice)
	for col in 4:
		var tier:int=Tape.LEAD_ORDER[col]
		var id:="lead"+str(tier)
		var offset:float=Tape.LEADS[tier]
		var x:=36+126*col
		var limit:="%.2f s"%(trial-offset) if trial>0. and not solo else "—"
		_label(pane,x,476,116,32,limit,17,AMBER,gauge,HORIZONTAL_ALIGNMENT_CENTER)
		var label:="提前 %.2f s"%offset if offset>0. else "同步起飞"
		if solo and col==0:label="立即重飞"
		var b:=_button(id,label,x,515,116,55,(col==0 if solo else tier==Tape.tier))
		b.disabled=solo and col>0
		if not b.disabled:order.append(id)
		else:
			b.modulate.a=.36
			b.focus_mode=FOCUS_NONE
	_button("bay","机库",544,515,81,55)
	_button("routes","航线",636,515,82,55)
	order.append_array(["bay","routes"])
	_focus_ring(order)
	buttons["lead3" if solo else "lead"+str(Tape.tier)].grab_focus()

func _sectors():
	var values:PackedFloat32Array=game.review.sections
	_label(pane,36,260,179,26,"单段得失" if game.opponent else "分段用时",15,MUTED)
	_label(pane,219,260,253,26,"航门  %d / %d"%[game.pilot.passed,game.stage.gate_count],15,MUTED)
	_label(pane,475,260,243,26,"低线  %d / 2"%game.lines.wins,15,MUTED,bold,HORIZONTAL_ALIGNMENT_RIGHT)
	var largest:=.1
	for value in values:largest=maxf(largest,absf(value))
	for i in 4:
		var x:=36+i*173
		var ink:=MUTED
		var stamp:="—"
		var bar:=ColorRect.new()
		bar.color=Color(INK,.14)
		_place(pane,bar,x,288,162,3)
		if i<values.size():
			var v:float=values[i]
			stamp="%+.2f s"%v if game.opponent else "%.2f s"%v
			ink=(PHOSPHOR if v>0. else AMBER) if game.opponent else INK
			var line:=ColorRect.new()
			line.color=ink
			_place(pane,line,x,288,162.*absf(v)/largest,3)
		_label(pane,x,295,50,31,"%d%%"%((i+1)*25),14,MUTED,gauge)
		_label(pane,x+44,295,117,31,stamp,18,ink,gauge,HORIZONTAL_ALIGNMENT_RIGHT)
