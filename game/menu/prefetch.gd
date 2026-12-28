extends Node
## A menu owns the cache. Only data is loaded in workers, never live nodes.
## Keep the two flight scripts in order because one inherits from the other.
const Ports=preload("res://fleet/ports.gd")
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
var _bench_files:Array[String]=[]
var _mounted:Dictionary={}

func _ready():
	set_process(false)

func prepare():
	if _closing or Profile.touch_ui:return
	_request(Profile.AIRFRAMES[Profile.active])
	warm_airframe(Profile.active)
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
	# The headless dummy renderer has no render thread. Its material RID
	# allocator can race a worker against procedural menu construction.
	if DisplayServer.get_name()=="headless":
		_kept[path]=load(path)
		return
	if ResourceLoader.load_threaded_request(path,"",false)==OK:
		_pending.append(path)
		set_process(true)

func flight(path:String):
	if _kept.has(path) or _flight==path:return
	if DisplayServer.get_name()=="headless":
		_kept[path]=load(path)
		return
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
	if not _mounted.has(i):warm_airframe(i)
	if _kept.has(path):return ready_to_fit(i)
	_request(path)
	# A refused background request still has the normal synchronous path.
	return path not in _pending and ready_to_fit(i)

func warm_airframe(i:int):
	_mounted[i]=Ports.preload_list(i)
	_mounted[i].append("res://menu/hangar/shell_%d.res"%i)
	for path in _mounted[i]:_request(path)

func fraction(paths:Array)->float:
	if not paths:return 1.
	var amount:=0.
	var sample:=[]
	for path:String in paths:
		if path in _pending:
			sample.clear()
			var state:=ResourceLoader.load_threaded_get_status(path,sample)
			if state==ResourceLoader.THREAD_LOAD_LOADED:amount+=1.
			elif sample:amount+=clampf(sample[0],0.,1.)
		elif _kept.has(path):amount+=1.
	return amount/paths.size()

func aircraft_progress(i:int)->float:
	return fraction([Profile.AIRFRAMES[i]]+_mounted.get(i,[]))

func bench_progress()->float:
	return fraction(_bench_files)

func ready_to_fit(i:int)->bool:
	if not _mounted.has(i):return true
	for path in _mounted[i]:
		if path in _pending:return false
	return true

# Only the current cartridge, its predecessor and the fixture are kept.
# A worker is always joined, even if the selection has already changed.
func bench_files(codes:Array):
	var keep:Array[String]=[]
	for code in codes:
		if code=="":continue
		# Prefetch the small mounted copy while the close-up is on the rail.
		# This also covers previewing a part the pilot does not own yet.
		_request("res://fleet/mounted/%s.glb"%code)
		var path:="res://fleet/units/%s.glb"%code
		if path in keep:continue
		keep.append(path)
		_request(path)
	for path in _bench_files:
		if path not in keep:_kept.erase(path)
	_bench_files=keep

func bench_ready()->bool:
	for path in _bench_files:
		if path in _pending:return false
	return true

func bench_asset(code:String)->PackedScene:
	var path:="res://fleet/units/%s.glb"%code
	if _kept.has(path):return _kept[path] as PackedScene
	if path in _pending:return null
	return load(path) as PackedScene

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
		if not path.begins_with("res://fleet/units/") or path in _bench_files:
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
