extends Node
## One bounded range at a time. A paused job has no open request, so the next one can run.
const V = preload("res://platform/vault.gd")
const Registry = preload("res://platform/registry.gd")
const WINDOW := 1048576
signal refreshed
signal progress(id:String, done:int, total:int)
signal message(text:String)
signal completed(id:String)
var db:Registry
var catalog_request:HTTPRequest
var chunk:HTTPRequest
var link:=""
var online:=false
var checking:=false
var retries:=0
var queue:Array
var _job_plan:Dictionary={} # content digests checked during the current queue entry
var active:Dictionary={}
var target:Dictionary={}
var offset:=0
var amount:=0
var verify_thread:Thread
var wait_until:=0
var last_check:=""
var service_pid:=-1
var _stopping:=false

func start(reg:Registry):
	db=reg
	queue=db.state.queue
	for job in queue.duplicate():
		if not job is Dictionary or not job.has_all(["id","tag","status","error"]) or not job.id is String or not job.tag is String:
			queue.erase(job)
		else:
			job.status="paused" if job.status=="paused" else "waiting"
			job.retries=0
			job.erase("done")
			job.erase("total")
	catalog_request=_client(2097152)
	catalog_request.request_completed.connect(_catalog)
	chunk=_client(WINDOW)
	chunk.request_completed.connect(_part)
	check(true)
func _client(limit:int)->HTTPRequest:
	var r:=HTTPRequest.new()
	r.use_threads=true
	r.download_chunk_size=262144
	r.max_redirects=0
	r.body_size_limit=limit
	r.timeout=7.
	r.accept_gzip=false
	add_child(r)
	return r
func check(first:=false):
	if checking or _stopping:return
	checking=true
	retries=0
	if service_pid<=0 or not OS.is_process_running(service_pid):
		var service:=OS.get_executable_path().get_base_dir().path_join("FlightService.exe")
		if OS.has_feature("editor"):
			service=ProjectSettings.globalize_path("res://../../Windows/FlightService.exe").simplify_path()
		if not FileAccess.file_exists(service) or not DirAccess.dir_exists_absolute(service.get_base_dir().path_join("Depot")):
			_offline("离线 · 本地发布库未连接",first)
			return
		var port:=randi_range(21000,46500)
		link="http://127.0.0.1:%d/"%port
		service_pid=OS.create_process(service,PackedStringArray(["serve",str(OS.get_process_id()),str(port)]))
		if service_pid<0:
			_offline("离线 · 本地发布服务无法启动",first)
			return
	refreshed.emit()
	_request_catalog()
func _request_catalog():
	if _stopping:return
	if catalog_request.request(link+"catalog.json")!=OK:_connection_lost()
func _connection_lost():
	if retries<4:
		retries+=1
		get_tree().create_timer(.18*retries).timeout.connect(_request_catalog)
	else:_offline("未连接发布服务，可继续使用已有内容")
func _offline(info:String,quiet:=false):
	online=false
	checking=false
	last_check=info
	if not quiet:message.emit(info)
	refreshed.emit()
func _catalog(result:int,code:int,_headers:PackedStringArray,body:PackedByteArray):
	if _stopping:return
	if result!=HTTPRequest.RESULT_SUCCESS or code!=200:
		_connection_lost()
		return
	var catalog:=V.signed(body)
	if catalog.is_empty() or not db.accept(catalog):
		_offline("版本清单签名或格式无效，保留上次的内容")
		return
	if not V.put(V.CHANNEL,body):
		_offline("无法写入版本清单，请检查磁盘空间")
		return
	online=true
	checking=false
	last_check="本地发布库已连接"
	for job in queue.duplicate():
		if _files(job).is_empty():queue.erase(job)
	_clean_patch()
	db.save()
	refreshed.emit()
	if db.state.auto and db.state.deferred!=str(core().get("version","")) and newer() and not staged():
		enqueue("core")
func core()->Dictionary:
	if db.rights.open_test:return {} # The lab delta targets another binary.
	return db.manifest.get("core",{})
func newer()->bool:
	return not core().is_empty() and core().get("base")==db.host_version and not V.at_least(db.host_version,core().version)
func staged()->bool:
	return newer() and db.state.get("patch","")==core().sha and V.length("user://core.delta")==int(core().size)
func _clean_patch():
	db.state.erase("patch")
	if newer() and db.digest_ok(core()):db.state.patch=core().sha
func _files(job:Dictionary)->Array:
	if job.id=="core":return [core()] if newer() and job.tag==core().version else []
	var result:=[]
	for name in db.version(job.id,job.tag).get("files",[]):result.append(db.files[name])
	return result
func find_job(id:String)->Dictionary:
	for job in queue:
		if job.id==id:return job
	return {}
func enqueue(id:String,repair:=false)->bool:
	if db.save_blocked or not find_job(id).is_empty():return false
	if not online:
		message.emit("下载需要连接本地发布库，请先检查更新")
		check()
		return false
	var tag:String
	if id=="core":
		if not newer() or staged():return false
		tag=core().version
	else:
		if not db.modules.has(id):return false
		var m:Dictionary=db.modules[id]
		if m.kind=="base" or not m.released or not db.compatible(id) or not db.rights.can_use(m):return false
		var rev:=db.installed(id) if repair else db.latest(id)
		if rev.is_empty():return false
		tag=rev.version
	var job:={"id":id,"tag":tag,"status":"waiting","error":"","retries":0,"planned":[]}
	for obj in _files(job):
		if V.length(db.location(obj))!=int(obj.size) or db.invalid.has(obj.sha):job.planned.append(obj.sha)
	if not _fits(job):
		message.emit("磁盘空间不足，先卸载闲置扩展再试")
		return false
	queue.append(job)
	if not db.save():
		queue.erase(job)
		message.emit(db.last_error)
		return false
	refreshed.emit()
	return true

func _fits(job:Dictionary)->bool:
	var dir:=DirAccess.open(ProjectSettings.globalize_path("user://"))
	if not dir:return false
	var available:int=dir.get_space_left()
	var required:=0
	var reserved:={}
	for token in queue+[job]:
		for obj in _files(token):
			if reserved.has(obj.sha):continue
			reserved[obj.sha]=true
			var path:=db.location(obj)
			if V.length(path)==int(obj.size) and not db.invalid.has(obj.sha):continue
			required+=maxi(0,int(obj.size)-V.length(path+".part"))
	return available==0 or available>required+8388608
func counts(job:Dictionary)->Vector2i:
	# Count every originally missing file throughout the job. Otherwise e.g. the
	# last tiny contract resets the meter after the large shared deck has arrived.
	var total:=0
	var done:=0
	for obj in _files(job):
		var path:=db.location(obj)
		var complete:=V.length(path)==int(obj.size) and not db.invalid.has(obj.sha)
		if complete and not obj.sha in job.get("planned",[]):continue
		total+=int(obj.size)
		done+=int(obj.size) if complete else mini(int(obj.size),V.length(path+".part"))
	return Vector2i(done,total)
func _drop_request():
	chunk.cancel_request()
	active={}
	target={}
	wait_until=0
	_job_plan.clear()
func pause(id:String):
	var j:=find_job(id)
	if j.is_empty() or j.status=="verifying":return
	if active.get("id")==id:_drop_request()
	j.status="paused"
	db.save()
	refreshed.emit()
func resume(id:String):
	var j:=find_job(id)
	if j.is_empty() or j.status not in ["failed","paused"]:return
	j.status="waiting"
	j.error=""
	j.retries=0
	db.save()
	if not online:check()
	refreshed.emit()
func cancel(id:String):
	var j:=find_job(id)
	if j.is_empty() or j.status=="verifying":return
	if active.get("id")==id:_drop_request()
	queue.erase(j)
	for obj in _files(j):
		var keep:=false
		for other in queue:
			if obj in _files(other):keep=true
		if keep: continue
		V.erase(db.location(obj)+".part")
		if id!="core" and not db._referenced(obj.sha):V.erase(db.location(obj))
	db.save()
	refreshed.emit()
func _fail(reason:String,temporary:=false):
	if active.is_empty():return
	if temporary and int(active.retries)<3:
		active.retries=int(active.retries)+1
		active.status="retrying"
		wait_until=Time.get_ticks_msec()+int(active.retries)*450
	else:
		active.status="failed"
		active.error=reason
		message.emit(reason)
		_job_plan.clear()
		active={}
		target={}
	db.save()
	refreshed.emit()
func _process(_dt):
	if _stopping:return
	if verify_thread:
		if verify_thread.is_alive():return
		var pass_hash:bool=verify_thread.wait_to_finish()
		verify_thread=null
		_verified(pass_hash)
		return
	if not online:return
	if not active.is_empty():
		if active.status=="retrying" and Time.get_ticks_msec()>=wait_until:
			active.status="downloading"
			_next_part()
		return
	for j in queue:
		if j.status=="waiting":
			active=j
			_next_file()
			return

func _next_file():
	var list:=_files(active)
	if list.is_empty():
		_fail("发布内容已变更，请取消后重新选择")
		return
	for obj in list:
		if _job_plan.has(obj.sha) and V.length(db.location(obj))==int(obj.size):continue
		if db.digest_ok(obj):
			_job_plan[obj.sha]=true
			db.invalid.erase(obj.sha)
			continue
		target=obj
		if not active.get("planned") is Array:active.planned=[]
		if not active.planned.has(obj.sha):active.planned.append(obj.sha)
		db.invalid[obj.sha]=true
		var at:=db.location(obj)+".part"
		if V.length(at)>int(obj.size):V.erase(at)
		var counts_now:=counts(active)
		active.total=counts_now.y
		active.done=counts_now.x
		active.status="downloading"
		refreshed.emit()
		_next_part()
		return
	var id:String=active.id
	if id=="core":
		db.state.patch=core().sha
		if not db.save():
			db.state.erase("patch")
			_fail(db.last_error)
			return
	elif not db.commit(id,db.version(id,active.tag)):
		_fail("安装未完成，请检查权益或磁盘空间")
		return
	queue.erase(active)
	_job_plan.clear()
	active={}
	target={}
	db.state.history.push_front({"id":id,"date":Time.get_datetime_string_from_system(false,true),"version":core().version if id=="core" else db.installed(id).version})
	if db.state.history.size()>10:db.state.history.resize(10)
	db.save()
	completed.emit(id)
	refreshed.emit()

func _next_part():
	if active.is_empty() or _stopping:return
	var path:=db.location(target)+".part"
	offset=V.length(path)
	amount=mini(WINDOW,int(target.size)-offset)
	if amount==0:
		active.status="verifying"
		verify_thread=Thread.new()
		if verify_thread.start(_hash.bind(path,target.sha))!=OK:
			verify_thread=null
			_fail("无法启动校验线程")
		refreshed.emit()
		return
	var h:=PackedStringArray(["Range: bytes=%d-%d"%[offset,offset+amount-1]])
	if chunk.request(link+target.name,h)!=OK:_fail("无法建立下载连接",true)
func _part(result:int,code:int,headers:PackedStringArray,body:PackedByteArray):
	if active.is_empty() or active.status!="downloading" or _stopping:return
	var expected:="bytes %d-%d/%d"%[offset,offset+amount-1,int(target.size)]
	var actual:=""
	for line in headers:
		if line.to_lower().begins_with("content-range:"):actual=line.get_slice(":",1).strip_edges()
	if result!=HTTPRequest.RESULT_SUCCESS or code!=206 or actual!=expected or body.size()!=amount:
		_fail("下载中断，进度已保留",true)
		return
	var path:=db.location(target)+".part"
	var f:=FileAccess.open(path,FileAccess.READ_WRITE if offset else FileAccess.WRITE)
	if not f or f.get_length()!=offset:
		_fail("无法写入下载目录")
		return
	f.seek_end()
	f.store_buffer(body)
	f.flush()
	var ok:=f.get_error()==OK and f.get_length()==offset+amount
	f.close()
	if not ok:
		_fail("写入不完整，请检查可用空间")
		return
	active.retries=0
	active.done=int(active.done)+amount
	progress.emit(active.id,active.done,active.total)
	_next_part()
func _hash(file:String,digest:String)->bool:
	return FileAccess.get_sha256(file)==digest
func _verified(ok:bool):
	var dest:=db.location(target)
	if not ok:
		V.erase(dest+".part")
		active.done=counts(active).x
		_fail("文件校验未通过，错误内容已丢弃")
		return
	var path:=ProjectSettings.globalize_path(dest)
	# A new revision has a new content address. A known corrupt object may be replaced.
	if FileAccess.file_exists(path) and not V.erase(path):
		_fail("文件正在使用，请重启后重试")
		return
	if DirAccess.rename_absolute(path+".part",path)!=OK:
		_fail("安装写入失败，已保留校验文件")
		return
	db.invalid.erase(target.sha)
	_job_plan[target.sha]=true
	target={}
	# The same job stays active until the complete revision is committed.
	_next_file()
func shutdown():
	_stopping=true
	if catalog_request:catalog_request.cancel_request()
	if chunk:chunk.cancel_request()
	if verify_thread:
		verify_thread.wait_to_finish()
		verify_thread=null
func _exit_tree():shutdown()
