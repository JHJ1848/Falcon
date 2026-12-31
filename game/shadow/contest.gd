extends RefCounted
# One frozen reference for the entire flight. Switching a target affects only
# the next launch. The most recent finish, PB and factory run are independent.
const Tape=preload("res://shadow/tape.gd")
enum Rival { LAST, BEST, TEST }
const NAMES:=["上局影机","个人最佳","标准试飞员"]
static var choice:int=Rival.LAST

var last:Tape
var record:Tape
var standard:Tape
var personal:=0.
var cache:={}
var mode:int=Rival.LAST

func _load(deck:bool,pb:bool,destination:Vector3)->Tape:
	var tape:=Tape.new()
	tape.deck_start=deck
	tape.record_slot=pb
	if cache.has(tape.path):return cache[tape.path]
	if not tape.restore(destination):return null
	cache[tape.path]=tape
	return tape

func arm(deck:bool,airframe:int,destination:Vector3)->Tape:
	last=_load(deck,false,destination)
	record=_load(deck,true,destination)
	# v1 stored a time even on a slower last flight. Never manufacture a
	# trajectory for that time, or erase it when a different opponent is used.
	personal=last.best if last else 0.
	if record and (personal<=0. or record.time()<personal):personal=record.time()
	if last and absf(last.time()-personal)<.001 and (not record or record.time()>personal+.001):
		_keep_record(last,destination)
	elif record and record.time()>personal+.001:
		record=null
	var trial:=Tape.new()
	trial.deck_start=deck
	var path:="res://shadow/pilot_%s_%d.bin"%["deck" if deck else "air",airframe]
	standard=null
	if FileAccess.file_exists(path) and trial.parse(Tape._read(path),destination) and trial.aircraft==airframe:
		standard=trial
	mode=choice
	match mode:
		Rival.TEST:return standard
		Rival.BEST:return record
		_:return last

func _keep_record(tape:Tape,destination:Vector3)->bool:
	var pb:=Tape.new()
	pb.deck_start=tape.deck_start
	pb.record_slot=true
	if not pb.parse(tape.payload(),destination):return false
	record=pb
	cache[pb.path]=pb
	return pb.store(destination)

func save(tape:Tape,seconds:float,destination:Vector3)->bool:
	tape.best=minf(personal,seconds) if personal>0. else seconds
	if not tape.parse(tape.payload(),destination):return false
	var pb_ok:=true
	if absf(seconds-tape.best)<.001:
		pb_ok=_keep_record(tape,destination)
	last=tape
	cache[tape.path]=tape
	personal=tape.best
	return tape.store(destination) and pb_ok

func target(tier:int)->float:
	return standard.time()-Tape.LEADS[tier] if standard else 0.

func available(index:int)->bool:
	match index:
		Rival.TEST:return standard!=null
		Rival.BEST:return record!=null
		_:return true
