extends Node
## Stable, anonymous release channel. No local server, accounts or tokens.
signal changed
signal notification
const Feed=preload("res://updates/feed.gd")
const Http=preload("res://updates/http.gd")
const Store=preload("res://updates/store.gd")
const META=preload("res://brand/release.json")
const PREFS="user://updates-v1.json"
const LAST="user://release-feed.json"
const WORKING=["checking","downloading","verifying","staging","installing","permission"]
var version:String=ProjectSettings.get_setting("application/config/version","")
var build:=int(META.data.build)
var platform:=Feed.platform()
var desktop:=platform in ["windows-x86_64","linux-x86_64"]
var root:=OS.get_executable_path().get_base_dir()
var cache:=root.path_join(".falcon-update") if desktop else ProjectSettings.globalize_path("user://delivery")
var helper:=root.path_join("Nightfalcon.Update.exe" if OS.get_name()=="Windows" else "Nightfalcon.Update")
var state:="idle"
var problem:=""
var release:Dictionary={}
var bundle:Dictionary={}
var asset:Dictionary={}
var kind:="full"
var automatic:=false
var deferred:=0
var done:=0
var speed:=0.
var percent:=0
var fresh:=false
var _raw:=PackedByteArray()
var _worker:Thread
var _net:Http
var _mode:=""
var _checked:=false
var _token:=""
var _timer:=0.
var _poll:=0.
var _fallback:=false
var _closing:=false
var _android
var _java
var _prompted:=0

func _ready():
	set_process(false)
	if platform.is_empty() or Profile.isolated or OS.has_feature("falcon_lab") or OS.has_feature("falcon_open_test"):
		return
	var prefs:=Store.read(PREFS)
	automatic=prefs.get("automatic",false)==true
	deferred=int(prefs.get("deferred",0))
	var last:=Store.read_bytes(LAST)
	var trusted:=Feed.decode(last,platform)
	if not trusted.is_empty():
		_select(trusted,last)
		_restore()
		if _complete_mobile_update():
			_set_state("confirmed")
			_checked=true
	if OS.has_feature("editor"):return
	for flag in OS.get_cmdline_user_args():
		if flag.begins_with("--nf-reverted="):
			automatic=false
			_save_prefs()
			_fail("rollback")
			_checked=true

# PackageInstaller replaces the app process. The new build must match the
# previously authenticated manifest before we acknowledge it and free its APK.
func _complete_mobile_update()->bool:
	if platform!="android-arm64" or release.is_empty() or asset.is_empty():return false
	var installed:=int(release.build)
	if installed>build or (installed==build and release.version!=version):return false
	var path:=_path()
	var directory:=DirAccess.open(cache)
	if not directory or directory.is_link(path.get_file()):return false
	var bytes:=Store.length(path)
	if bytes<=0 or not Store.erase(path):return false
	return installed==build and bytes==int(asset.size)

func menu_ready():
	if Profile.isolated or OS.has_feature("editor") or platform.is_empty() or OS.has_feature("falcon_lab") or OS.has_feature("falcon_open_test"):return
	if desktop:
		for flag in OS.get_cmdline_user_args():
			if flag.begins_with("--nf-activate="):
				var token:=flag.trim_prefix("--nf-activate=")
				if token.length()==32 and token.is_valid_hex_number(false):
					var receipt:="%s/%s/%d"%[token,version,build]
					Store.put(cache.path_join("boot-"+token),receipt.to_utf8_buffer())
					_set_state("confirmed")
					_checked=true
	if not _checked:
		_checked=true
		check()
	elif state in ["confirmed","failed","ready","offered"]:notification.emit()

func _save_prefs():
	if not Profile.isolated:Store.save(PREFS,{"automatic":automatic,"deferred":deferred})

func toggle_auto():
	automatic=not automatic
	_save_prefs()
	if automatic and fresh and state=="offered":download()
	changed.emit()

func postpone():
	if not release.is_empty():deferred=int(release.build)
	_save_prefs()
	changed.emit()

func blocks(action:String)->bool:
	return Feed.blocks(release,build,action)

func newer()->bool:
	return Feed.newer(release,version,build)

func needs_attention()->bool:
	return newer() and (int(release.minimum)>build or release.policy in ["important","required"])

func alert()->bool:
	if state in ["ready","confirmed","paused","downloading","verifying","installing","staging"]:return true
	if state=="failed":return problem=="rollback" or not asset.is_empty() and newer()
	return state=="offered" and (needs_attention() or int(release.build)!=deferred)

func should_prompt()->bool:
	if needs_attention() and _prompted!=int(release.build):
		_prompted=int(release.build)
		return true
	return false

func _set_state(next:String):
	state=next
	changed.emit()

func _fail(code:String):
	problem=code
	_set_state("failed")

func _select(rel:Dictionary,raw:PackedByteArray):
	release=rel
	_raw=raw
	bundle=rel.packages[platform]
	_fallback=false
	var patch:Dictionary=bundle.get("delta",{})
	kind="delta" if desktop and int(patch.get("source",-1))==build and newer() else "full"
	asset=bundle[kind]
	done=0
	speed=0.

func _path()->String:
	return cache.path_join(asset.sha256+".pkg")

func _restore():
	if not newer():return
	if kind=="delta" and Store.length(cache.path_join(bundle.full.sha256+".pkg"))>0:
		kind="full"
		asset=bundle.full
	done=Store.length(_path())
	if done>0 and done<=int(asset.size):state="paused"

func check():
	if state in WORKING or _worker:return
	if platform.is_empty():
		_fail("platform")
		return
	problem=""
	fresh=false
	_set_state("checking")
	_start("check")

func _start(job:String):
	_mode=job
	_worker=Thread.new()
	_net=Http.new()
	_net.progress=_progress
	if _worker.start(_work.bind(job,_net,asset.duplicate(true),str(release.get("version","")),kind),Thread.PRIORITY_LOW)!=OK:
		_worker=null
		_fail("launch")
		return
	set_process(true)

func _work(job:String,net:Http,file:Dictionary,v:String,choice:String)->Dictionary:
	if job!="verify":net.detect_proxy(helper)
	if job=="check":return net.get_feed()
	var path:=cache.path_join(file.sha256+".pkg")
	if choice=="delta" and not Feed.base_matches(root,file,platform):return {"error":"base"}
	if net.cancelled():return {"error":"paused"}
	if job=="download":
		var issue:=net.download(v,file,path)
		if issue!="":return {"error":issue}
		_checking_file.call_deferred()
	if net.cancelled():return {"error":"paused"}
	if Store.length(path)!=int(file.size) or FileAccess.get_sha256(path)!=file.sha256:
		Store.erase(path)
		return {"error":"digest"}
	return {"error":""}

func _progress(total:int,rate:float):
	if state!="downloading":return
	done=total
	speed=rate
	changed.emit()

func _checking_file():
	if state=="downloading":
		done=int(asset.size)
		_set_state("verifying")

func download(full:=false,repair:=false):
	if _worker or state in WORKING or release.is_empty():return
	if repair:
		if not desktop or release.version!=version or int(release.build)!=build:return
		kind="repair"
		asset=bundle.full
	elif not newer():return
	elif full:
		kind="full"
		asset=bundle.full
	if DirAccess.make_dir_recursive_absolute(cache)!=OK:
		_fail("write")
		return
	var directory:=DirAccess.open(cache)
	if not directory or directory.is_link(_path().get_file()) or (desktop and DirAccess.open(root).is_link(".falcon-update")):
		_fail("write")
		return
	done=Store.length(_path())
	if done>int(asset.size):
		if not Store.erase(_path()):
			_fail("write")
			return
		done=0
	if not Feed.fits(cache,asset,bundle,done):
		_fail("space")
		return
	problem=""
	speed=0.
	var complete:=done==int(asset.size)
	_set_state("verifying" if complete else "downloading")
	_start("verify" if complete else "download")

func pause():
	if _worker and state=="downloading":_net.cancel()

func _checked_feed(result:Dictionary):
	if result.error!="":
		if not release.is_empty() and newer():
			problem=result.error
			_set_state("paused" if done>0 else "offered")
		else:_fail(result.error)
		return
	var data:=Feed.decode(result.body,platform)
	if data.is_empty():
		_fail("signature")
		return
	if int(data.build)<int(release.get("build",0)) or (int(data.build)==build and data.version!=version):
		_fail("version")
		return
	_select(data,result.body)
	fresh=true
	if not Profile.isolated:Store.put(LAST,_raw)
	if not newer():
		_set_state("current")
		return
	_restore()
	var partial:=done>0
	_set_state("paused" if partial else "offered")
	if done==int(asset.size) or (automatic and deferred!=int(release.build)):download()
	notification.emit()

func _complete(job:String,result:Dictionary):
	if job=="check":
		_checked_feed(result)
		return
	speed=0.
	done=Store.length(_path())
	match result.error:
		"paused":_set_state("paused")
		"base":
			_set_state("offered")
			download(true)
		"range":
			Store.erase(_path())
			_fail("range")
		"":
			_set_state("ready")
			notification.emit()
		_:
			if kind=="delta" and not _fallback and result.error in ["digest","unpublished","size"]:
				_fallback=true
				_set_state("offered")
				download(true)
			else:_fail(result.error)

func _process(dt:float):
	if _worker:
		if _worker.is_alive():return
		var result:Dictionary=_worker.wait_to_finish()
		_worker=null
		_net=null
		set_process(false)
		_complete(_mode,result)
	elif state in ["staging","installing","permission"]:
		_timer+=dt
		_poll-=dt
		if _poll>0.:return
		_poll=.2
		if desktop:_desktop_poll()
		elif _android:_android_poll()
	else:set_process(false)

func _save_before_exit()->bool:
	if Profile.isolated:return false
	if OS.has_feature("editor"):return false
	if not Profile.save_to(Profile.SAVE):return false
	var path:=ProjectSettings.globalize_path(Profile.SAVE)
	return DirAccess.copy_absolute(path,path+".pre-update")==OK

func install():
	if state!="ready" or _worker or _closing:return
	if OS.has_feature("editor") or Profile.isolated:
		_fail("editor")
		return
	if not Feed.fits(cache,asset,bundle,done):
		_fail("space")
		return
	if not _save_before_exit():
		_fail("save")
		return
	_timer=0.
	_poll=.1
	percent=0
	if platform=="android-arm64":
		_android_start()
		return
	if platform=="macos-universal":
		# Direct downloads are ad hoc. Never remove quarantine or modify
		# a signed application bundle from inside the game.
		var dest:=cache.path_join(asset.name)
		if DirAccess.rename_absolute(_path(),dest)!=OK or OS.shell_show_in_file_manager(dest)!=OK:
			_fail("write")
		else:_set_state("manual")
		return
	if not desktop or not FileAccess.file_exists(helper):
		_fail("platform")
		return
	if not Store.put(cache.path_join(Http.FEED),_raw):
		_fail("write")
		return
	_token=Crypto.new().generate_random_bytes(16).hex_encode()
	var pid:=OS.create_process(helper,["--prepare",_token,kind,str(OS.get_process_id())],false)
	if pid<=0:
		_fail("launch")
		return
	_set_state("staging")
	set_process(true)

func _desktop_poll():
	if _closing:return
	if _timer>200.:
		_fail("busy")
		return
	var result:=Store.read(cache.path_join("status.json"))
	if result.get("token")!=_token:return
	match result.get("phase",""):
		"staging":
			percent=int(result.get("percent",0))
			changed.emit()
		"ready":
			if not _save_before_exit() or not Store.put(cache.path_join("apply-"+_token),_token.to_utf8_buffer()):
				_fail("save")
				return
			_closing=true
			_set_state("installing")
			# Drain menu audio and pending resource loads just as on a normal exit.
			var menu:=get_tree().current_scene
			if menu and menu.has_method("shutdown"):
				menu.shutdown()
			else:get_tree().quit()
		"failed":
			var code:String=result.get("code","write")
			if kind=="delta" and code in ["digest","base","archive","delta"]:
				Store.erase(_path())
				_set_state("offered")
				download(true)
			else:_fail(code)

func _android_start():
	_java=Engine.get_singleton("JavaClassWrapper")
	var runtime=Engine.get_singleton("AndroidRuntime")
	if not _java or not runtime:
		_fail("platform")
		return
	_android=_java.wrap("io.github.jhj1848.falcon.FalconInstaller")
	if _java.get_exception() or not _android:
		_fail("platform")
		return
	var activity=runtime.getActivity()
	if not activity:
		_fail("launch")
		return
	_android.begin(activity,_path(),str(asset.sha256),int(release.build))
	if _java.get_exception():
		_fail("launch")
		return
	_set_state("installing")
	set_process(true)
	_android_poll()

func _android_poll():
	var status=_android.status()
	if _java.get_exception() or not status is String:
		_fail("launch")
		return
	if status=="permission":
		if state!="permission":_set_state("permission")
	elif status=="staging":
		var progress=_android.percent()
		if _java.get_exception() or progress==null:
			_fail("launch")
			return
		if percent!=progress or state!="installing":
			percent=progress
			_set_state("installing")
	elif status=="installed":_set_state("confirmed")
	elif status=="waiting":
		if percent!=100:
			percent=100
			changed.emit()
	else:_fail(status)

func _notification(what):
	# The OS can pause us for the settings screen before the first timer
	# tick. Java's guard only resumes a pending permission request.
	if what==NOTIFICATION_APPLICATION_RESUMED and _android and state in ["permission","installing"]:
		_android.resumeInstall()
		if _java.get_exception():_fail("launch")
		else:_android_poll()
	elif what==NOTIFICATION_APPLICATION_PAUSED and OS.get_name()=="Android":pause()

func _exit_tree():
	if _worker:
		_net.cancel()
		_worker.wait_to_finish()
		_worker=null
