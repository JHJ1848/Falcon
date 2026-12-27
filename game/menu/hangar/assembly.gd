extends RefCounted
## Build the next grade in small, ordered operations while the old one unlocks.
## Work stays on the scene thread. A skipped animation drains the very same
## sequence before showing the new grade. The ledger never depends on rendering.
var _pending:Array[Callable]=[]
var _tools:Array[RefCounted]=[]
var _split:bool

func _init(split:=false) -> void:
	_split=split

func add(job:Callable) -> void:
	if not _split:
		job.call()
		return
	# A method reference is weak. Keep a local loft tool alive until its
	# final attach call, even after the last job using it as an argument.
	var tool:=job.get_object()
	if tool is RefCounted and not _tools.has(tool):_tools.append(tool)
	_pending.append(job)

func finished() -> bool:
	return _pending.is_empty()

func build(budget_usec:int=0) -> void:
	var started:=Time.get_ticks_usec()
	while not _pending.is_empty():
		var job:Callable=_pending.pop_front()
		job.call()
		if budget_usec>0 and Time.get_ticks_usec()-started>=budget_usec:break
	if _pending.is_empty():_tools.clear()
