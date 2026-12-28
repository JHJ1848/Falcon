extends SceneTree
# Always use -- --career-sim. Live mode reads the stable feed without credentials.
const Feed=preload("res://updates/feed.gd")
const Http=preload("res://updates/http.gd")
const Store=preload("res://updates/store.gd")
var errors:=0
var passed:=0
var ctl
var opts:=OS.get_cmdline_user_args()

func _initialize():
	call_deferred("_run")

func expect(ok:bool,name:String):
	if ok:passed+=1
	else:
		errors+=1
		print("FAIL ",name)

func option(prefix:String,default:="")->String:
	for arg in opts:
		if arg.begins_with(prefix+"="):return arg.substr(prefix.length()+1)
	return default

func until(states:Array,seconds:int):
	var deadline:=Time.get_ticks_msec()+seconds*1000
	while ctl.state not in states and ctl.state!="failed" and Time.get_ticks_msec()<deadline:
		await create_timer(.08).timeout
	print("STATE ",ctl.state," ",ctl.problem," kind=",ctl.kind," bytes=",ctl.done)
	expect(ctl.state in states,"wait for "+str(states))

func check_resume_tail():
	var path:=OS.get_cache_dir().path_join("falcon-part-"+Crypto.new().generate_random_bytes(12).hex_encode())
	expect(Http.resume_offset(path,0)==0,"empty download")
	expect(Http.resume_offset(path,5)<0,"disappeared partial")
	# AVD power loss left a 522232-byte prefix padded to a 524288-byte page boundary.
	var prefix:=PackedByteArray()
	prefix.resize(522232)
	prefix.fill(77)
	var padded:=prefix.duplicate()
	padded.resize(524288)
	expect(Store.put(path,padded),"write torn page fixture")
	var offset:=Http.resume_offset(path,padded.size())
	expect(offset==prefix.size() and Store.length(path)==padded.size(),"retry zero tail without truncating the file")
	expect(Http.range_ok("bytes 522232-2653606/2653607",offset,2653607),"range uses recovered offset")
	expect(Http.resume_offset(path,padded.size()+1)<0,"short tail read")
	var file:=FileAccess.open(path,FileAccess.READ_WRITE)
	if file and offset==prefix.size():
		file.seek(offset)
		var data:=PackedByteArray()
		data.resize(4096)
		data.fill(64)
		file.store_buffer(data)
		file.close()
		prefix.append_array(data)
		expect(Store.read_bytes(path)==prefix,"resume overwrites only the torn suffix")
		expect(Http.resume_offset(path,prefix.size())==prefix.size(),"clean resume")
	else:expect(false,"open partial")
	Store.erase(path)
	var zeros:=PackedByteArray()
	zeros.resize(81920)
	expect(Store.put(path,zeros) and Http.resume_offset(path,zeros.size())==16384,"bounded retry for legitimate padding")
	Store.erase(path)

func check_mobile_receipt():
	var path:=OS.get_cache_dir().path_join("falcon-test-"+Crypto.new().generate_random_bytes(12).hex_encode())
	var phone=load("res://updates/service.gd").new()
	phone.platform="android-arm64"
	phone.cache=path
	phone.asset={"sha256":"0".repeat(64),"size":4}
	phone.release={"build":phone.build+1,"version":phone.version}
	var file:String=phone._path()
	expect(Store.put(file,"test".to_utf8_buffer()),"mobile test package")
	expect(not phone._complete_mobile_update() and Store.length(file)==4,"retain pending APK")
	phone.release.build=phone.build
	phone.release.version="0.0.99"
	expect(not phone._complete_mobile_update() and Store.length(file)==4,"retain on wrong version")
	phone.release.version=phone.version
	expect(phone._complete_mobile_update() and not FileAccess.file_exists(file),"installed APK removed")
	expect(not phone._complete_mobile_update(),"acknowledge replacement only once")
	phone.free()
	DirAccess.remove_absolute(path)

func _run():
	if not root.get_node("Profile").isolated or not opts.has("--career-sim"):
		quit(3)
		return
	root.get_node("Profile").muted=true
	root.get_node("Profile").still=true
	check_resume_tail()
	check_mobile_receipt()
	ctl=root.get_node("Updates")
	expect(not ctl._checked and ctl.state=="idle","no implicit request in QA")
	expect(not ctl._save_before_exit(),"no access to player profile")
	expect(Feed.number("0.10.0")>Feed.number("0.9.999"),"numeric versions")
	for bad in ["01.1.1","1.-1.2","a.b.c","1.0","1.1.2-rc","1.2.3.4"]:
		expect(Feed.number(bad)==-1,"invalid "+bad)
	for bad in ["http://github.com","https://github.com.evil/","https://user@github.com/","https://github.com@host/","https://localhost:8080/test","https://github.com/\n"]:
		expect(not Http.allowed(bad),"redirect guard")
	expect(Http.allowed(Http.ROOT),"https")
	expect(Http.range_ok("bytes 8-9/10",8,10),"valid range")
	expect(not Http.range_ok("bytes 7-9/10",8,10),"bad offset")
	expect(not Http.range_ok("bytes 8-9/11",8,10),"wrong total")
	var test={"build":1003,"version":"0.1.0","minimum":1001,"affected":["relay"],"policy":"optional"}
	expect(Feed.newer(test,"0.1.0-rc.2",1002),"rc to stable")
	expect(not Feed.newer(test,"0.1.0",1003),"no repeat")
	expect(not Feed.newer(test,"0.2.0",1002),"no semver downgrade")
	expect(not Feed.blocks(test,1002,"relay"),"optional")
	test.policy="important"
	expect(not Feed.blocks(test,1002,"relay"),"important")
	test.policy="required"
	expect(Feed.blocks(test,1002,"relay") and not Feed.blocks(test,1002,"career"),"only incompatible modes")
	expect(not Feed.blocks(test,1003,"relay"),"no restriction once current")
	expect(Feed.decode(JSON.stringify(test).to_utf8_buffer(),ctl.platform).is_empty(),"reject unsigned feed")
	change_scene_to_file("res://menu/Menu.tscn")
	await scene_changed
	var hub=current_scene
	hub.act("more")
	hub.act("updates")
	await process_frame
	expect(hub.page=="updates" and hub.buttons.has("release_do"),"menu entry")
	hub.act("release_next")
	hub.act("release_prev")
	hub.act("release_auto")
	expect(ctl.automatic,"auto enabled")
	hub.act("release_auto")
	expect(not ctl.automatic,"manual")
	hub.act("back")
	expect(hub.page=="home" and hub.more_panel.visible,"menu focus")
	var signed:=option("--feed")
	var home:=option("--install-root")
	if not home.is_empty():
		ctl.root=home
		ctl.helper=home.path_join("Nightfalcon.Update.exe")
		ctl.cache=home.path_join(".falcon-update")
	if opts.has("--legacy"):
		ctl.version="0.1.0-rc.2"
		ctl.build=1002
	if not option("--target").is_empty():
		ctl.platform=option("--target")
		ctl.desktop=ctl.platform in ["windows-x86_64","linux-x86_64"]
	if signed!="" or opts.has("--live-release"):
		hub.act("updates")
		if signed!="":
			var bytes:=Store.read_bytes(signed)
			var corrupted:=Store.parse(bytes)
			corrupted.signature=("B" if corrupted.signature.begins_with("A") else "A")+corrupted.signature.substr(1)
			ctl._checked_feed({"error":"","body":JSON.stringify(corrupted).to_utf8_buffer()})
			expect(ctl.problem=="signature" and not ctl.newer() and not ctl.blocks("career"),"tamper leaves play available")
			for t in Feed.SUFFIX:expect(not Feed.decode(bytes,t).is_empty(),"signed target "+t)
			ctl._checked_feed({"error":"","body":bytes})
		else:
			ctl.check()
			await until(["offered","paused","current","ready"],90)
		expect(ctl.fresh and ctl.newer()==opts.has("--legacy"),"signed release selection")
		print("FEED ",ctl.release.get("version")," ",ctl.platform," ",ctl.kind," ",ctl.asset.get("name"))
		if opts.has("--download") and ctl.newer():
			if ctl.state!="ready":ctl.download(opts.has("--full"))
			if opts.has("--interrupt"):
				while ctl.state=="downloading" and ctl.done<262144:await create_timer(.05).timeout
				ctl.pause()
				await until(["paused"],20)
				var before:int=ctl.done
				expect(before>0 and before<int(ctl.asset.size),"durable partial")
				print("RESUME ",before)
				ctl.download()
			await until(["ready"],1200)
			expect(ctl.state=="ready" and FileAccess.get_sha256(ctl._path())==ctl.asset.sha256,"final hash")
	hub.queue_free()
	for _i in 10:await process_frame
	print("UPDATES ",passed," passed, ",errors," failed")
	quit(int(errors>0))
