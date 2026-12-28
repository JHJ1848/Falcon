extends "res://packs/wing/common/homecoming/refit/presentation.gd"
## A real module. Only this package knows the criteria and debrief for this exercise.
const CrewPanel=preload("res://packs/crew/r1/debrief.gd")
var contract:Dictionary={}
var submitted:Dictionary={}
var _last_step:=-1
var _scout_sent:=false
var _shield_armed:=false
var _in_lesson:=false

func _ready():
	panel=CrewPanel.new()
	super._ready()
	contract=Wings.rules(self)
	get_window().title="夜隼    /    双座协同    ·    海上接应"
	_begin_training.call_deferred()

func _begin_training():
	if leaving or not is_inside_tree():return
	_in_lesson=true
	_start(true,true)

func _start(_search:bool,_practice:=false):
	_last_step=-1
	_scout_sent=false
	_shield_armed=false
	submitted.clear()
	# The chapter's practice ledger never reads or writes the story receipt.
	super._start(true,true)
	if is_sar:mission.announce("教官    先手动起飞，离舰后切到后席。按 F 可辅助起飞。",5.5)

func _to_deck(rebuild:bool):
	if _in_lesson:
		close_player()
		return
	super._to_deck(rebuild)

func command(key:int):
	if _in_lesson and not paused and not watching and is_sar and rear and mission.phase not in [P.REPORT,P.LAUNCH,P.APPROACH]:
		if key==KEY_2:_scout_sent=true
		if key==KEY_3 and sar.phase in [S.JOIN,S.ESCORT]:_shield_armed=true
	super.command(key)

func _flight_step(holding:bool,eject:bool):
	super._flight_step(holding,eject)
	if not is_sar or mission.phase==P.REPORT or not sar or _last_step==sar.phase:return
	_last_step=sar.phase
	match sar.phase:
		S.FIND:mission.announce(contract.scout,6.)
		S.JOIN:mission.announce(contract.cover,6.)
		S.TRANSFER:mission.announce(contract.arrival,5.)

func _finish(result:Sortie.Outcome,cause:String):
	var before:int=mission.phase
	super._finish(result,cause)
	if before==P.REPORT or mission.phase!=P.REPORT or not is_sar or not sar:return
	var scout:=_scout_sent and (sar.scan_link or sar.guide_link)
	var cover:=_shield_armed and sar.auto_cover
	var landed:bool=book.outcome==O.RESCUE and airfield.phase==airfield.Phase.PARKED
	var grade:=(int(scout)+int(cover))*int(contract.value_per_task)+int(landed)*int(contract.value_on_landing)
	var passed:bool=scout and cover and landed
	var record:=Wings.module_data(Wings.active).get("record",{}) as Dictionary
	var best:=maxi(grade,int(record.get("best",0)))
	var saved:=Wings.record_result(self,{"best":best,"last":grade,"scout":scout,"cover":cover,"landed":landed},passed)
	submitted={"scout":scout,"cover":cover,"landed":landed,"passed":passed,"score":grade,"best":best,"saved":saved}
	if passed and saved:cues.play("accept")
	panel.queue_redraw()
