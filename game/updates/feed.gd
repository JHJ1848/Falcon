extends RefCounted
const Store=preload("res://updates/store.gd")
const Key=preload("res://updates/release_key.gd")
const SUFFIX={"windows-x86_64":"Windows-x86_64.zip","linux-x86_64":"Linux-x86_64.zip",
	"android-arm64":"Android-arm64-preview.apk","macos-universal":"macOS-universal.zip"}
const ID="io.github.jhj1848.falcon"

static func platform()->String:
	match OS.get_name():
		"Windows":return "windows-x86_64" if Engine.get_architecture_name()=="x86_64" else ""
		"Linux":return "linux-x86_64" if Engine.get_architecture_name()=="x86_64" else ""
		"Android":return "android-arm64" if Engine.get_architecture_name()=="arm64" else ""
		"macOS":return "macos-universal"
	return ""

static func executable(target:String)->String:
	return "Nightfalcon.exe" if target=="windows-x86_64" else "Nightfalcon.x86_64"

static func number(v:String)->int:
	var parts:=v.split(".")
	if parts.size()!=3:return -1
	var result:=0
	for part in parts:
		if not part.is_valid_int() or str(int(part))!=part or int(part)<0 or int(part)>99999:return -1
		result=result*100000+int(part)
	return result

static func valid(file:Variant)->bool:
	if not file is Dictionary or not file.get("sha256") is String:return false
	return file.sha256.length()==64 and file.sha256.is_valid_hex_number(false) and int(file.get("size",0))>0 and int(file.size)<=4294967296

static func decode(raw:PackedByteArray,target:String)->Dictionary:
	var rel:=Store.authenticate(raw,Key.PEM,ID)
	if rel.get("channel")!="stable" or rel.get("policy") not in ["optional","important","required"]:return {}
	var version:=str(rel.get("version",""))
	if number(version)<0 or int(rel.get("minimum",0))<=0 or int(rel.get("build",0))<int(rel.minimum):return {}
	if not rel.get("affected") is Array or not rel.get("history") is Array or rel.history.is_empty():return {}
	if rel.policy=="required" and rel.affected.is_empty():return {}
	if not rel.get("packages") is Dictionary or not target in SUFFIX:return {}
	var bundle:Dictionary=rel.packages.get(target,{})
	if not valid(bundle.get("full")):return {}
	var name:String="Nightfalcon-v"+version+"-"+SUFFIX[target]
	if bundle.full.get("name")!=name:return {}
	if bundle.has("delta"):
		var patch:Dictionary=bundle.delta
		var source:=int(patch.get("source",0))
		if not valid(patch) or source<=0 or source>=int(rel.build) or not patch.get("base") is Dictionary:return {}
		if patch.get("name")!=name.replace(".zip","-from-%d.delta.zip"%source):return {}
		for file in [executable(target),"Nightfalcon.pck"]:
			if not valid(patch.base.get(file)):return {}
	if target in ["windows-x86_64","linux-x86_64"]:
		if not bundle.get("files") is Dictionary or bundle.files.size()>32:return {}
		for f in bundle.files.values():
			if not valid(f):return {}
		if not bundle.files.has("Nightfalcon.pck") or not bundle.files.has(executable(target)):return {}
	for row in rel.history:
		if not row is Dictionary or not row.get("zh") is String or not row.get("en") is String:return {}
	if rel.history[0].get("version")!=version or int(rel.history[0].get("build",0))!=int(rel.build):return {}
	return rel

static func newer(rel:Dictionary,current:String,build:int)->bool:
	if rel.is_empty():return false
	var prev:=number(current)
	return int(rel.build)>build and (number(rel.version)>prev or (prev==-1 and current.begins_with(rel.version+"-rc.")))

static func blocks(rel:Dictionary,build:int,action:String)->bool:
	if rel.is_empty() or int(rel.build)<=build:return false
	if int(rel.minimum)<=build and rel.policy!="required":return false
	return "flight" in rel.affected or action in rel.affected

static func base_matches(root:String,asset:Dictionary,target:String)->bool:
	for name in [executable(target),"Nightfalcon.pck"]:
		var path:=root.path_join(name)
		var before:Dictionary=asset.base[name]
		if Store.length(path)!=int(before.size) or FileAccess.get_sha256(path)!=before.sha256:return false
	return true

static func fits(folder:String,asset:Dictionary,package:Dictionary,done:int)->bool:
	var directory:=DirAccess.open(folder)
	if not directory:return false
	var need:=maxi(0,int(asset.size)-done)+100663296
	# Allow room for staging plus a non-hardlinked backup. Android needs
	# a second copy for PackageInstaller and space to unpack the APK.
	if package.has("files"):
		for file in package.files.values():need+=2*int(file.size)
	else:need+=2*int(asset.size)
	return directory.get_space_left()>=need
