extends RefCounted
## Signed descriptors, durable installation and live registration are distinct.
## No player-supplied paths or scene names participate in mounting.
const V = preload("res://platform/vault.gd")
const Storefront = preload("res://platform/rights.gd")
var state:Dictionary
var modules:Dictionary={}
var files:Dictionary={}
var rights:Storefront
var mounted:Dictionary={}
var invalid:Dictionary={}
var host_version:String
var manifest:Dictionary={}
var save_blocked:=false
var last_error:=""
var chapter:Dictionary={}

const MODULE_API:="1.0.1"
func _init(preview:=false):
	state=V.load_state()
	host_version=ProjectSettings.get_setting("application/config/version")
	if state.is_empty():
		# Do not overwrite a future or unreadable save. The menu and base aircraft remain usable.
		save_blocked=true
		state={"installed":{},"queue":[],"qualifications":{},"retired":[],"fleet":"A","auto":false,
			"deferred":"","last":"","played":{},"receipts":{},"trials":{},"cleared":{},"history":[]}
	rights=Storefront.new(state,preview)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(V.STORE))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(V.MODULES+"wing"))
	refresh_chapter()
func refresh_chapter():
	var cfg:=ConfigFile.new()
	var file:=V.MODULES+"wing/homecoming_v1.cfg"
	chapter={"proof":0,"pilot":0,"xp":0,"credits":0}
	if FileAccess.file_exists(file) and cfg.load(file)==OK:
		chapter.proof=clampi(int(cfg.get_value("chapter","proof",0)),0,2)
		chapter.pilot=clampi(int(cfg.get_value("chapter","pilot",0)),0,2)
		chapter.xp=int(cfg.get_value("echo","xp",0))
		chapter.credits=int(cfg.get_value("echo","credits",0))
func save()->bool:
	if save_blocked or not V.save(V.STATE,state):
		last_error="无法写入扩展档案，原有数据已保留"
		return false
	return true
func _walk(key:String,all:Dictionary,path:Array,seen:Dictionary)->bool:
	if key in path or not all.has(key):return false
	if seen.has(key):return true
	for item in all[key].depends:
		if not item is String or not _walk(item,all,path+[key],seen):return false
	seen[key]=true
	return true
func accept(data:Dictionary)->bool:
	if not data.get("files") is Dictionary or not data.get("modules") is Array:return false
	if data.modules.is_empty() or data.modules.size()>512 or not data.get("bundles",{}) is Dictionary:return false
	if int(data.get("epoch",-1))<int(manifest.get("epoch",0)):return false
	var names:=RegEx.create_from_string("^[a-zA-Z][a-zA-Z0-9_-]{0,60}$")
	var hashes:=RegEx.create_from_string("^[a-f0-9]{64}$")
	var semver:=RegEx.create_from_string("^[0-9]{1,6}[.][0-9]{1,6}[.][0-9]{1,6}$")
	var all:Dictionary={}
	for name in data.files:
		var obj=data.files[name]
		if not obj is Dictionary or not names.search(str(name).get_basename()) or not str(name).ends_with(".pck"):return false
		if obj.get("name")!=name or not hashes.search(str(obj.get("sha",""))) or int(obj.get("size",0))<1:return false
	if data.has("core"):
		var c=data.core
		if not c is Dictionary or c.get("name")!="core.delta" or int(c.get("size",0))<1:return false
		if not c.get("base") is String or not c.get("version") is String or int(c.get("installed",0))<1:return false
		if not semver.search(c.base) or not semver.search(c.version) or V.at_least(c.base,c.version):return false
		for field in ["sha","target","source"]:
			if not hashes.search(str(c.get(field,""))):return false
	for item in data.modules:
		if not item is Dictionary or not names.search(str(item.get("id",""))) or all.has(item.id):return false
		if not item.get("versions") is Array or not item.get("depends") is Array:return false
		for key in ["title","group","tagline","cover","model","summary","price","min_host","includes","reward","icon"]:
			if not item.get(key) is String:return false
		if not names.search(item.cover) or not names.search(item.icon) or not semver.search(item.min_host):return false
		if item.id=="core" or not item.get("released") is bool or int(item.get("save_version",0))<1:return false
		if item.group not in ["modes","campaigns","fleet","maps"]:return false
		if item.get("kind")=="base" and item.id not in ["academy","race","free"]:return false
		if item.get("gate") not in ["open","carrier","combat"]:return false
		if item.get("kind") not in ["mission","base","model"]:return false
		if item.get("license") not in ["dlc","included","free"]:return false
		if item.released and item.kind!="base" and item.versions.is_empty():return false
		var versions:={}
		for v in item.versions:
			if not v is Dictionary or not v.get("version") is String or not v.get("files") is Array or v.files.is_empty() or versions.has(v.version):return false
			if not semver.search(v.version) or (versions.size() and V.at_least(versions.keys().back(),v.version)):return false
			if not v.get("entry","") is String or not v.get("config","") is String:return false
			for n in v.files:
				if not data.files.has(n):return false
			for key in ["entry","config"]:
				var path:String=v.get(key,"")
				if not path.is_empty() and (not path.begins_with("res://packs/"+item.id+"/") or path.contains("..")):return false
			if item.kind=="mission" and not v.get("entry","").ends_with(".tscn"):return false
			versions[v.version]=true
		all[item.id]=item
	for id in ["academy","race","free"]:
		if not all.has(id) or all[id].kind!="base" or not all[id].released:return false
	for offer in data.get("bundles",{}):
		if not names.search(offer) or all.has(offer) or not data.bundles[offer] is Array:return false
		for key in data.bundles[offer]:
			if not all.has(key) or all[key].license!="dlc" or not all[key].released:return false
	var seen:={}
	for id in all:
		if not _walk(id,all,[],seen):return false
	# The local release catalog contains historical descriptors for offline saves and rollback.
	for id in state.installed:
		var prior:=installed(id)
		# Future-only or unknown records stay untouched when booting a base-only build.
		if prior.is_empty():continue
		if not all.has(id):return false
		var keep:=false
		for v in all[id].versions:
			if v.version!=prior.version:continue
			if v.files!=prior.files or v.get("entry","")!=prior.get("entry","") or v.get("config","")!=prior.get("config",""):return false
			for file in v.files:
				if files[file].sha!=data.files[file].sha:return false
			keep=true
		if not keep:return false
	manifest=data
	modules=all
	files=data.files
	rights.offers=data.get("bundles",{})
	return true

func location(obj:Dictionary)->String:
	return "user://core.delta" if obj.name=="core.delta" else V.STORE+obj.sha+".pck"
func digest_ok(obj:Dictionary)->bool:
	var path:=location(obj)
	return V.length(path)==int(obj.size) and FileAccess.get_sha256(path)==obj.sha
func version(id:String,tag:String)->Dictionary:
	if not modules.has(id):return {}
	for v in modules[id].versions:
		if v.version==tag:return v
	return {}
func installed(id:String)->Dictionary:
	var entry=state.installed.get(id,{})
	return version(id,entry.get("version","")) if entry is Dictionary else {}
func enabled(id:String)->bool:
	return not installed(id).is_empty() and state.installed[id].get("enabled",false)
func latest(id:String)->Dictionary:
	var versions:Array=modules[id].versions
	if versions.is_empty():return {}
	# Lab roll-out: the first mission has the launch contract; returning exposes the new one.
	if not rights.open_test and modules[id].get("rollout","")=="after_first_sortie" and installed(id).get("version",versions.front().version)==versions.front().version and not state.played.has(id) and not state.get("release_wave",false):
		return versions.front()
	return versions.back()
func unpack_size(rev:Dictionary)->int:
	var total:=0
	for name in rev.files:total+=int(files[name].size)
	return total
func bytes_needed(rev:Dictionary)->int:
	var total:=0
	for name in rev.files:
		var path:=location(files[name])
		if V.length(path)!=int(files[name].size) or invalid.has(files[name].sha):
			total+=maxi(0,int(files[name].size)-V.length(path+".part"))
	return total
func qualification(gate:String)->bool:
	if rights.open_test and gate in ["carrier","combat"]:return true
	match gate:
		"carrier":return state.qualifications.has("carrier") or Profile.stars()>0 or Profile.logbook.rank()>=2
		"combat":return state.qualifications.has("combat") or chapter.proof>0 or Profile.logbook.wins()>0
	return gate=="open"
func gate_text(id:String)->String:
	if rights.free_preview(modules[id]):return "测试期开放，保留正常剧情进度"
	match modules[id].gate:
		"carrier":return "通过离舰考核、完成一条航线或达到飞行等级 2"
		"combat":return "带回首份照片，或完成一次主游戏专项任务"
	return "默认开放"
func compatible(id:String)->bool:
	# RC tags describe the game build, independently of the module protocol.
	return V.at_least(MODULE_API if rights.open_test else host_version,modules[id].min_host)
func broken(id:String)->bool:
	var current:=installed(id)
	if current.is_empty():return false
	for n in current.files:
		var obj:Dictionary=files[n]
		if invalid.has(obj.sha) or V.length(location(obj))!=int(obj.size):return true
	return false
func dependency(id:String)->String:
	for key in modules[id].depends:
		if status(key) not in ["ready","update"]:return key
	return ""
func status(id:String)->String:
	if not modules.has(id):return "unknown"
	var item:Dictionary=modules[id]
	if not item.released:return "future"
	if not compatible(id):return "incompatible"
	if item.kind=="base":return "ready"
	if not rights.can_use(item):return "purchase"
	if broken(id):return "corrupt"
	if installed(id).is_empty():return "download"
	if not enabled(id):return "disabled"
	if dependency(id)!="":return "dependency"
	if not qualification(item.gate):return "locked"
	return "update" if installed(id).version!=latest(id).version else "ready"
func available(id:String)->bool:
	return status(id) in ["update","ready"]
func verify(id:String)->bool:
	var rev:=installed(id)
	if rev.is_empty():return false
	for name in rev.files:
		var obj:Dictionary=files[name]
		if digest_ok(obj):invalid.erase(obj.sha)
		else:invalid[obj.sha]=true
	return not broken(id)
func _mount(rev:Dictionary)->bool:
	# Immutable versions and replace_files=false prevent a live expansion from shadowing the host.
	for name in rev.files:
		var obj:Dictionary=files[name]
		if not digest_ok(obj):
			invalid[obj.sha]=true
			last_error="文件校验失败，请检查并修复"
			return false
		if not mounted.has(obj.sha):
			if not ProjectSettings.load_resource_pack(ProjectSettings.globalize_path(location(obj)),false):
				invalid[obj.sha]=true
				last_error="无法载入已签名资源包"
				return false
			mounted[obj.sha]=true
		invalid.erase(obj.sha)
	return true
func register(id:String)->bool:
	if not available(id):return false
	if modules[id].kind=="base":return true
	for key in modules[id].depends:
		if not register(key):return false
	return _mount(installed(id))
func _referenced(sha:String)->bool:
	for id in state.installed:
		for name in installed(id).get("files",[]):
			if files[name].sha==sha:return true
	return false
func retire(rev:Dictionary):
	for name in rev.get("files",[]):
		var obj:Dictionary=files[name]
		if _referenced(obj.sha): continue
		if not V.erase(location(obj)) and not state.retired.has(obj.sha):state.retired.append(obj.sha)
		invalid.erase(obj.sha)
	if not state.retired.is_empty():save()
func collect():
	var list:Array=state.retired.duplicate()
	for sha in list:
		if not sha is String or sha.length()!=64 or not sha.is_valid_hex_number(false):continue
		if _referenced(sha) or V.erase(V.STORE+sha+".pck"):state.retired.erase(sha)
	if state.retired.size()!=list.size():save()
func commit(id:String,rev:Dictionary)->bool:
	if save_blocked or not modules.has(id) or not rights.can_use(modules[id]) or not compatible(id):return false
	for name in rev.files:
		if not digest_ok(files[name]):return false
	var previous:=installed(id)
	var old:Dictionary=state.installed.duplicate(true)
	state.installed[id]={"version":rev.version,"enabled":previous.is_empty() or enabled(id)}
	if not save():
		state.installed=old
		return false
	retire(previous)
	return true
func uninstall(id:String)->bool:
	var prev:=installed(id)
	if prev.is_empty():return false
	var old:Dictionary=state.installed[id]
	var fleet:String=state.fleet
	state.installed.erase(id)
	if id=="fleet"+fleet:state.fleet="A"
	if not save():
		state.installed[id]=old
		state.fleet=fleet
		return false
	retire(prev)
	return true
func toggle(id:String,on:bool)->bool:
	if installed(id).is_empty():return false
	var old:Dictionary=state.installed[id].duplicate(true)
	state.installed[id].enabled=on
	if save():return true
	state.installed[id]=old
	return false
