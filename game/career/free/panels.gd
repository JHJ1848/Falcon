extends "res://career/overlay.gd"

func show_pause(expanded:=false):
	var mission:bool=game.operation!=null
	var tasks=preload("res://operations/catalog.gd")
	var actions:=["resume","retry","operations" if mission else "explore","home"]
	var title:String=tasks.TITLES[Profile.operation] if mission else game.stage.area
	var goal:String=tasks.GOALS[Profile.operation] if mission else "寻找地标与限时事件，返回机场落地补给"
	pause_actions(expanded,title,"%.2f km"%(game.run.traveled*.001),actions,goal)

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
