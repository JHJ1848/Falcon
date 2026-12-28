extends Node
## Exercise the same disk and HTTP jobs across three independent Windows game boots.
var tests:=0
var faults:=0
var d
var w
var previous:int=0
var gap:int=0
func _ready():run.call_deferred()
func check(value:bool,why:String):
	tests+=1
	print("OK " if value else "FAIL ",why)
	if not value:faults+=1
func until(wanted:Callable,limit:=18000)->bool:
	var at:=Time.get_ticks_msec()
	while not wanted.call() and Time.get_ticks_msec()-at<limit:await get_tree().process_frame
	return wanted.call()
func on_chunk(id:String,done:int,_all:int):
	if id=="wing" and gap==0:gap=done-previous
func run():
	if not OS.get_user_data_dir().replace("\\","/").contains("/test-product-"):
		get_tree().quit(14)
		return
	d=Wings.db
	w=Wings.wire
	await until(func():return w.online,10000)
	check(w.online and w.newer(),"signed patch discovered")
	var flags:=OS.get_cmdline_user_args()
	var part:String=d.location(d.files["deck.pck"])+".part"
	if flags.has("--first"):
		check(Wings.install("wing"),"initial queue")
		check(await until(func():return w.find_job("wing").get("done",0)>=4194304),"four ranges received")
		w.pause("wing")
		var job=w.find_job("wing")
		check(job.status=="paused" and job.done==Wings.V.length(part),"pause durable range offset")
		d.state.auto=true
		d.save()
	elif flags.has("--second"):
		var job=w.find_job("wing")
		check(job.get("status","")=="paused","pause survived restart")
		previous=Wings.V.length(part)
		check(previous>=4194304 and previous==w.counts(job).x,"file length is authoritative")
		check(await until(func():return w.staged()),"auto download staged without restart")
		w.progress.connect(on_chunk)
		w.resume("wing")
		check(await until(func():return gap>0) and gap==w.WINDOW,"resume offset advances by one block")
		w.cancel("wing")
		check(w.find_job("wing").is_empty() and not FileAccess.file_exists(part),"cancel removes unneeded partials")
		check(Wings.install("airspace"),"enqueue missing file from signed catalog")
		check(await until(func():return w.find_job("airspace").get("status","")=="failed") and w.find_job("airspace").retries==3,"bounded retries after missing remote")
	else:
		check(await until(func():return w.queue.is_empty()),"resume after remote returns")
		check(d.verify("airspace") and d.status("airspace")=="dependency","installed and waiting for prerequisite")
		check(w.staged() and d.host_version=="1.0.0","installation requires confirmation")
	print("LAB RESULT ",tests," checks / ",faults," failures")
	if faults:get_tree().quit(1)
	else:get_tree().current_scene.shutdown()
