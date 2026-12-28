extends "res://updates/store.gd"
## All durable platform state is isolated from Profile.SAVE and old chapter files.
const Key = preload("res://platform/public.gd")
const STATE := "user://platform.json"
const CHANNEL := "user://channel.json"
const STORE := "user://content/"
const MODULES := "user://modules/"
const SCHEMA := 2

static func signed(bytes:PackedByteArray) -> Dictionary:
	return authenticate(bytes,Key.PEM,"falcon.windows")

static func at_least(installed:String,need:String)->bool:
	var current:=installed.split(".")
	var minimum:=need.split(".")
	for i in 3:
		var a:=int(current[i]) if i<current.size() else 0
		var b:=int(minimum[i]) if i<minimum.size() else 0
		if a!=b:return a>b
	return true

static func load_state()->Dictionary:
	var d:=read(STATE)
	if d.is_empty() and (FileAccess.file_exists(STATE) or FileAccess.file_exists(STATE+".old")):return {}
	if int(d.get("schema",1))>SCHEMA:return {}
	if int(d.get("schema",1))==1:
		for id in d.get("installed",{}):
			if d.installed[id] is String:d.installed[id]={"version":d.installed[id],"enabled":true}
		d.schema=2
	var defaults:={"installed":{},"queue":[],"qualifications":{},"retired":[],"fleet":"A","auto":false,
		"deferred":"","last":"","played":{},"receipts":{},"trials":{},"cleared":{},"history":[]}
	for key in defaults:
		if not d.has(key):d[key]=defaults[key]
		if typeof(d[key])!=typeof(defaults[key]):return {}
	return d
