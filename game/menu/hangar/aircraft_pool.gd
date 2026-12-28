extends RefCounted
## The fleet, pilot, paint and workshop pages share one parked aircraft.
## Current page cards may have other models. Only the selected one survives.
const Preview=preload("res://menu/preview.gd")
var menu
var parked:Preview
var cards:Dictionary={}
var idle_time:=0.

func _init(hub):
	menu=hub

func _park(model:Preview):
	if parked:parked.queue_free()
	parked=model
	parked.hide()
	parked.mouse_filter=Control.MOUSE_FILTER_IGNORE
	if parked.get_parent():parked.reparent(menu,false)
	else:menu.add_child(parked)
	parked.set_process(false)

func keep(model:Preview):
	if not model.matches(model.airframe) or model.fitting>=0.:return
	if model.lens:
		# Discard the old camera, sound sources and large render targets.
		_park(Preview.new())
		parked.recover(model)
	else:
		# Keep the unfinished queue as well, including on a fast Back.
		_park(model)

func release_cards(frame:int,handoff:=false):
	if cards.has(frame) and (handoff or not Profile.touch_ui):keep(cards[frame].model)
	cards.clear()

func service(frame:int,budget_usec:int=0):
	if not parked or parked.airframe!=frame:return
	parked.advance_build(budget_usec)
	if not parked.matches(frame) and parked.complete():
		parked.refresh_equipment()
		if budget_usec<=0:parked.advance_build(0)

func take(parent:Control,frame:int,x:int,y:int,w:int,h:int) -> Preview:
	if menu.page=="bay":service(frame)
	var display:Preview
	if parked and parked.matches(frame):
		display=parked
		parked=null
		display.show()
		display.set_process(true)
		if parent==menu:
			display.position=Vector2(x,y)
			display.size=Vector2(w,h)
			return display
		menu.remove_child(display)
	else:
		display=Preview.new()
	return menu.box(parent,display,x,y,w,h)

func card(parent:Control,frame:int,rect:Rect2i,activate:Callable):
	var model:=take(parent,frame,rect.position.x,rect.position.y,rect.size.x,rect.size.y)
	model.set_process(false)
	if not model.viewport:model.prepare(frame)
	var entry:={"model":model,"activate":activate,"line":null}
	cards[frame]=entry
	if model.complete():
		_show(entry)
	else:
		entry.line=menu.line(parent,rect.position.x+rect.size.x*.22,rect.end.y-6,2,2,menu.SKY)

func _show(entry:Dictionary):
	var model:Preview=entry.model
	if entry.line:entry.line.queue_free()
	model.set_process(true)
	model.setup(model.airframe,-1)
	entry.activate.call(model)

func advance_cards():
	# Never run three assembly queues against the same frame budget.
	for frame in cards:
		var entry:Dictionary=cards[frame]
		var model:Preview=entry.model
		if model.lens:continue
		if not menu.prefetch.has_aircraft(frame):return
		if model.advance_build(3600):_show(entry)
		else:entry.line.size.x=maxf(2.,model.size.x*.56*model.assembled/9.)
		return

func finished_stations(frame:int)->int:
	var model:Preview=cards[frame].model if cards.has(frame) else parked
	if not model or not model.matches(frame):return 0
	return 9 if model.complete() else model.assembled

func ready_for(frame:int) -> bool:
	if cards.has(frame):return cards[frame].model.complete()
	return parked and parked.matches(frame) and parked.complete()

func idle(dt:float):
	if ready_for(Profile.active):return
	idle_time+=dt
	if idle_time>=.18:advance(Profile.active)

func advance(frame:int,meter:ColorRect=null) -> bool:
	if not menu.prefetch.has_aircraft(frame):return false
	var model:Preview
	if cards.has(frame):
		model=cards[frame].model
	else:
		if not parked or not parked.matches(frame):
			_park(Preview.new())
			parked.prepare(frame)
		model=parked
	var done:=model.advance_build(5600 if meter else 1850)
	if meter:meter.size.x=maxf(2.,(meter.get_parent().size.x-16.)*model.assembled/9.)
	return done
