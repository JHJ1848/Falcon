extends "res://career/overlay.gd"

func show_pause(_expanded:=false):
	_open(342,"pause","考核暂停","高度达到 25 米，保持平稳飞行 5 秒。",SKY)
	_rule(167)
	_label(pane,36,192,INNER,34,"保持机翼平稳，轻推鼠标修正。右键回中，Esc 继续。",16,MUTED)
	_button("resume","继续考核",36,255,219,53,true)
	_button("retry","重新起飞",267,255,215,53)
	_button("home","返回扩展中心",494,255,224,53)
	_focus_ring(["resume","retry","home"])

func show_result(data:Dictionary):
	_open(342,"wings","再试一次",str(data.reason),WARN)
	_rule(167)
	_label(pane,36,192,INNER,34,"加速至起飞提示，再轻抬机头。离地后松开鼠标，保持平稳。",16,MUTED)
	_button("retry","重新起飞",36,255,333,53,true)
	_button("home","返回扩展中心",383,255,335,53)
	_focus_ring(["retry","home"])
