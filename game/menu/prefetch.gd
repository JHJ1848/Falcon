extends Node
## A menu owns the cache. Only data is loaded in workers, never live nodes.
## Keep the two flight scripts in order because one inherits from the other.
const CAREER := "res://Career.tscn"
const FREE := "res://FreeFlight.tscn"
# Allocate the two shared flight meshes before the reader can encounter
# them. Allocating mesh RIDs on a worker can race with hangar assembly.
const FLIGHT_MESHES := [preload("res://impact/fractures.res"),preload("res://systems/sidestick.glb")]
var _kept:Dictionary={}
var _pending:Array[String]=[]
var _optional:Array[String]=[]
var _reader:=Thread.new()
var _flight:=""
var _next:=""
var _closing:=false

func _ready():
	set_process(false)

func prepare():
	if _closing or Profile.touch_ui:return
	_request(Profile.AIRFRAMES[Profile.active])
	for id in [0,3,6]:
		_request("res://menu/thumbs/route_%d.jpg"%id)
	for i in Profile.catalog.size():
		if preload("res://menu/liveries.gd").stock_card(i):
			_request("res://menu/thumbs/air_%d_%d.webp"%[i,Profile.paint[i]])
	# Read the last selected cover and small workshop icons in spare slots.
	# Do not make an early launch or quit wait for the whole list.
	for id in [Profile.selected,Profile.free_variant]:
		if id>=0 and id<9 and id%3!=0:
			_optional.append("res://menu/thumbs/route_%d.jpg"%id)
	for glyph in ["orbit","lock","full","play","up","engine","1","2","3","4","5","6","7"]:
		_optional.append("res://menu/icons/"+glyph+".svg")
	set_process(true)
	if _flight.is_empty():flight(CAREER)

func _request(path:String):
	if _kept.has(path) or path in _pending:return
	if ResourceLoader.load_threaded_request(path,"",false)==OK:
		_pending.append(path)
		set_process(true)

func flight(path:String):
	if _kept.has(path) or _flight==path:return
	if not _flight.is_empty():
		_next=path
		return
	# The engine's pooled loader leaves temporary script objects alive on
	# exit for these inherited scenes. Use a single joinable loader instead.
	_flight=path
	if _reader.start(ResourceLoader.load.bind(path),Thread.PRIORITY_LOW)==OK:
		set_process(true)
	else:
		_kept[path]=load(path)
		_flight=""

func has_aircraft(i:int)->bool:
	var path:String=Profile.AIRFRAMES[i]
	if _kept.has(path):return true
	_request(path)
	# A refused background request still has the normal synchronous path.
	return path not in _pending

func take(path:String)->PackedScene:
	_optional.clear()
	_next=""
	flight(path)
	while path==_flight or path==_next:
		await get_tree().process_frame
	return _kept.get(path) as PackedScene

func drain():
	_optional.clear()
	_next=""
	while is_processing():await get_tree().process_frame

func release():
	# Leave the reader alive until it can be joined without blocking a
	# scene-tree notification. Its packed scenes are no longer needed.
	_closing=true
	_optional.clear()
	_next=""
	_kept.clear()
	if not is_processing():queue_free()

func _process(_dt):
	for i in range(_pending.size()-1,-1,-1):
		var path:=_pending[i]
		if ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:continue
		_pending.remove_at(i)
		var asset:=ResourceLoader.load_threaded_get(path)
		_kept[path]=asset
	if _reader.is_started() and not _reader.is_alive():
		var packed=_reader.wait_to_finish()
		if packed:_kept[_flight]=packed
		_flight=""
		if not _next.is_empty():
			var next:=_next
			_next=""
			flight(next)
	if not _optional.is_empty() and _pending.size()<2:_request(_optional.pop_front())
	set_process(not _optional.is_empty() or not _pending.is_empty() or _reader.is_started())
	if _closing and not is_processing():queue_free()

func _exit_tree():
	# Pair every request even on a quick exit to the test stand or OS.
	if _reader.is_started():_reader.wait_to_finish()
	for path in _pending:ResourceLoader.load_threaded_get(path)
	_pending.clear()
