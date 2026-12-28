extends RefCounted
## Shared by signed release feeds and the isolated offline lab.
static func read_bytes(path:String) -> PackedByteArray:
	if not FileAccess.file_exists(path): return PackedByteArray()
	var f:=FileAccess.open(path,FileAccess.READ)
	if not f or f.get_length()>2097152: return PackedByteArray()
	return f.get_buffer(f.get_length())

static func parse(bytes:PackedByteArray) -> Dictionary:
	if bytes.is_empty(): return {}
	var j:=JSON.new()
	if j.parse(bytes.get_string_from_utf8())!=OK or not j.data is Dictionary: return {}
	return j.data

static func read(path:String) -> Dictionary:
	var data:=parse(read_bytes(path))
	if data.is_empty(): data=parse(read_bytes(path+".old"))
	return data

static func authenticate(bytes:PackedByteArray,public_pem:String,app:String) -> Dictionary:
	var outer:=parse(bytes)
	if not outer.get("payload") is String or not outer.get("signature") is String: return {}
	var body:=Marshalls.base64_to_raw(outer.payload)
	var signature:=Marshalls.base64_to_raw(outer.signature)
	if body.is_empty() or signature.size()!=384: return {}
	var key:=CryptoKey.new()
	if key.load_from_string(public_pem,true)!=OK: return {}
	var hash:=HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(body)
	if not Crypto.new().verify(HashingContext.HASH_SHA256,hash.finish(),signature,key): return {}
	var result:=parse(body)
	if result.get("app")!=app or int(result.get("schema",0))!=1: return {}
	return result

static func put(path:String,bytes:PackedByteArray) -> bool:
	var a:=ProjectSettings.globalize_path(path)
	if DirAccess.make_dir_recursive_absolute(a.get_base_dir())!=OK: return false
	var t:=a+".new"
	var f:=FileAccess.open(t,FileAccess.WRITE)
	if not f: return false
	f.store_buffer(bytes)
	f.flush()
	var ok:=f.get_error()==OK
	f.close()
	if not ok or read_bytes(t)!=bytes: return false
	if FileAccess.file_exists(a):
		if FileAccess.file_exists(a+".old") and DirAccess.remove_absolute(a+".old")!=OK: return false
		if DirAccess.rename_absolute(a,a+".old")!=OK: return false
	if DirAccess.rename_absolute(t,a)==OK: return true
	if FileAccess.file_exists(a+".old"):DirAccess.rename_absolute(a+".old",a)
	return false

static func save(path:String,value:Dictionary)->bool:
	return put(path,JSON.stringify(value).to_utf8_buffer())

static func erase(path:String)->bool:
	if not FileAccess.file_exists(path):return true
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(path))==OK

static func length(path:String)->int:
	if not FileAccess.file_exists(path):return 0
	var f:=FileAccess.open(path,FileAccess.READ)
	return f.get_length() if f else 0

static func bytes(size:int)->String:
	if size<1024:return "%d B"%size
	if size<1048576:return "%.1f KiB"%(size/1024.0)
	return "%.1f MiB"%(size/1048576.0)
