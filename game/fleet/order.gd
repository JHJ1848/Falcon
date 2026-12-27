extends RefCounted
## A read-only estimate for the selected airframe and the exact item on the
## bench. Never install a preview in Profile. Agreement is rechecked on pay.
const Design=preload("res://fleet/design.gd")
const Depot=preload("res://fleet/depot.gd")
const Ports=preload("res://fleet/ports.gd")
var frame:=0
var slot:=-1
var unit:=""
var key:=""
var former:=""
var equipped:=false
var level:=0
var prior:=0
var goal:=1
var title:=""
var family:=""
var tone:=Color("87deff")
var action:=""
var cost:=0
var alloy:=0
var error:=""
var extra:Dictionary={}
var old:Dictionary
var fit:Dictionary
var effect:=""
var benefit:=""
var fitting:=""
var caption:=""
var warning:=""
var _proof:=0
var _sample
var _requested:=0
var _inventory
var _levels:Array

func quote(index:int,n:int,id:String="",sample=null,grade:=0):
	frame=index
	slot=n
	_sample=sample
	_requested=grade
	_inventory=sample.inventory if sample else Profile.depot
	_levels=sample.levels if sample else Profile.levels[frame]
	old=_inventory.stats(frame,_levels)
	if n<0:_module(id)
	else:_station()
	if _sample:return
	_proof=hash([frame,slot,unit,former,level,Profile.credits,Profile.depot.alloy,Profile.levels[frame],Profile.depot.stock[frame],Profile.depot.racks[frame]])

func _module(id:String):
	var spec:Array=Depot.MODULES[id]
	unit=id
	key=spec[Depot.PORT]
	title=spec[Depot.TITLE]
	former=_inventory.racks[frame].get(key,"")
	prior=_inventory.stock[frame].get(former,0)
	level=_inventory.stock[frame].get(unit,0)
	goal=clampi(_requested,1,Depot.MAX) if _sample and _requested else maxi(1,level)
	equipped=former==id and prior==goal
	family=spec[Depot.SET_ID]
	tone=Depot.TINT[spec[Depot.QUALITY_ID]]
	effect=Depot.trait_text(Depot.attributes(id,goal))
	if goal<Depot.MAX:
		benefit=Depot.trait_text(Depot.attributes(id,goal+1))
	else:benefit="插件已达强化上限"
	if _sample:_sample.project(self)
	else:_transactions(id,spec)
	var count:int=fit.set.get(family,0)
	fitting="%s %d/2   %s"%[family,count,Depot.trait_text(Depot.SETS[family])]

func _transactions(id:String,spec:Array):
	action="make" if level==0 else ("remove" if equipped else "mount")
	caption="制造" if spec[Depot.ALLOY]>0 else "购买"
	if action=="remove":caption="卸回库存"
	elif action=="mount":caption="替换" if former!="" else "装配"
	var q:Dictionary=Profile.depot.quote(Profile,frame,id,action)
	cost=q.cost
	alloy=q.metal
	error=q.error
	var check:Dictionary=Profile.depot.quote(Profile,frame,id,"mount")
	fit=check.after if not check.after.is_empty() else old
	if equipped:old=q.after if not q.after.is_empty() else old
	if action=="make" and fit.error!="":warning="装配需调整  ·  "+fit.error
	if level>0 and level<Depot.MAX:
		extra=Profile.depot.quote(Profile,frame,id,"level")

func _station():
	key=Ports.technology(frame,slot)
	unit=key
	level=_levels[slot]
	goal=mini(Design.max_level(frame),level+1)
	var standard:=slot<Design.NAMES.size()
	if _sample:
		goal=clampi(_requested if _requested else Design.max_level(frame),6 if standard else 2,Design.max_level(frame))
	prior=level if level!=goal or _sample else maxi(1,level-1)
	var threshold:=5 if standard else (0 if key=="vector" else 1)
	if prior>threshold:former=key
	action="system"
	var next:Array=_levels.duplicate()
	title=Profile.catalog[frame].parts[slot].name
	cost=Profile.row(frame,slot).cr
	if standard:
		title=Design.NAMES[slot]
		goal=maxi(goal,6)
		family=Design.TECH[slot][goal-6]
		effect=Design.TECH_NOTE[slot][goal-6]
		var stat:Dictionary=Profile.catalog[frame].parts[slot].levels[goal-1].stats[0]
		benefit=stat.name+"  "+str(stat.current)+" "+stat.unit
		if level<5 and not _sample:
			action="base"
			cost=0
			warning="在机库升至 LV.5 后开放突破"
	else:
		var info:Array=Design.SYSTEMS[key]
		var values:Array=info[4]
		effect="%s  %d → %d %s"%[info[2],values[prior-1],values[goal-1],info[3]]
		family=Design.GRADES[goal-1]
		benefit=info[5]
	next[slot]=goal
	fit=_inventory.stats(frame,next)
	if _sample:
		caption="模拟装配"
		cost=0
		error="试装机已装备" if level==goal else fit.error
		if goal>=6:tone=Color("ffbf6a") if goal==6 else Color("6affcb")
		return
	if goal==level:
		next[slot]=prior
		old=Profile.depot.stats(frame,next)
		error="已到最高等级"
	elif cost>Profile.credits:
		error="还差 %d CR"%(cost-Profile.credits)
	elif not Profile.owned[frame]:error="尚未拥有该战机"
	caption="前往机库升级" if action=="base" else ("突破" if goal>=6 else "升级")
	if goal>=6:tone=Color("ffbf6a") if goal==6 else Color("6affcb")

func execute(verb:String)->bool:
	if _sample:return verb==action and _sample.apply(self)
	if frame!=Profile.active or verb=="base":return false
	if verb=="level":
		if extra.is_empty() or extra.error!="":return false
	elif verb!=action or error!="":return false
	if _proof!=hash([frame,slot,unit,former,level,Profile.credits,Profile.depot.alloy,Profile.levels[frame],Profile.depot.stock[frame],Profile.depot.racks[frame]]):
		return false
	if slot>=0:return Profile.upgrade(frame,slot)
	return Profile.depot.trade(Profile,frame,unit,verb)
