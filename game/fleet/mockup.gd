extends RefCounted
## The aircraft showroom has its own racks and grade array. No profile
## transaction, currency, save call or selected-aircraft change is available.
const Depot=preload("res://fleet/depot.gd")
var inventory:=Depot.new()
var levels:Array
var frame:int

func _init(index:int):
	frame=index
	reset()

func reset():
	levels=Profile.levels[frame].duplicate()
	inventory.racks[frame]=Profile.depot.racks[frame].duplicate()
	inventory.stock[frame]=Profile.depot.stock[frame].duplicate()

func project(q):
	var rack:Dictionary=inventory.racks[frame].duplicate()
	var items:Dictionary=inventory.stock[frame].duplicate()
	var remove:bool=q.former==q.unit and q.prior==q.goal
	rack[q.key]=q.unit
	items[q.unit]=q.goal
	q.fit=inventory.stats(frame,levels,rack,items)
	q.action="remove" if remove else "mount"
	q.caption="卸下试件" if remove else "模拟装配"
	if remove:
		rack.erase(q.key)
		q.old=inventory.stats(frame,levels,rack,items)
	q.error=q.old.error if remove else q.fit.error

func apply(q)->bool:
	if q.frame!=frame or q.error!="":return false
	if q.slot>=0:
		levels[q.slot]=q.goal
	elif q.action=="remove":
		inventory.racks[frame].erase(q.key)
	else:
		inventory.racks[frame][q.key]=q.unit
		inventory.stock[frame][q.unit]=q.goal
	return true
