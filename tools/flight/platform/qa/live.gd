extends Node
## Runs in a throwaway installation. A publisher process releases two new manifests
## while this client stays in one uninterrupted game session.
const ID:="reviewflight"
var tests:=0
var faults:=0
var f
func expect(ok:bool,what:String):
	tests+=1
	print("OK " if ok else "FAIL ",what)
	if not ok:faults+=1
func _ready():exercise.call_deferred()
func publication(tag:String,epoch:int)->bool:
	Wings.V.put("user://await-"+tag+".json","{}".to_utf8_buffer())
	var found:bool=await f.until(func():return FileAccess.file_exists("user://sent-"+tag+".json"),20000)
	expect(found,"publisher signaled revision "+tag)
	if not found:return false
	await f.click("update")
	await f.click("check")
	var ok:bool=await f.until(func():return not Wings.wire.checking and int(Wings.db.manifest.epoch)==epoch)
	expect(ok,"running client adopted epoch "+str(epoch))
	return ok
func exercise():
	if not OS.get_user_data_dir().replace("\\","/").contains("/test-product-"):
		get_tree().quit(1)
		return
	f=load(get_script().resource_path.get_base_dir().path_join("journey.gd")).new()
	add_child(f)
	f.test=self
	f.wire=Wings.wire
	f.db=Wings.db
	var d=Wings.db
	await f.until(func():return Wings.wire.online)
	var epoch:=int(d.manifest.epoch)
	expect(not d.modules.has(ID),"module absent from stock and initial signed catalog")
	f.host_profile=f.fingerprint()
	await f.click("extensions")
	await f.until(f.center)
	Wings.lab("carrier")
	if not await publication("one",epoch+1):
		get_tree().quit(1)
		return
	expect(d.status(ID)=="download" and not d.available(ID),"new mission discovered without previous install")
	if not Wings.install("wing") or not await f.installed("wing"):
		get_tree().quit(1)
		return
	await f.crew_sortie(ID)
	if faults:
		get_tree().quit(1)
		return
	if not await publication("two",epoch+2):
		get_tree().quit(1)
		return
	expect(d.status(ID)=="update" and d.available(ID),"can use old version before update")
	await f.click("modes")
	await f.click("prev")
	await f.click("manage")
	await f.click("upgrade")
	if not await f.installed(ID):
		get_tree().quit(1)
		return
	expect(d.installed(ID).version=="1.1.0" and Wings.module_data(ID).record.best==1000,"new PCK retains badge")
	await f.click("primary")
	var launched:bool=await f.until(func():return f.scene() and f.scene().get("_in_lesson")==true,13000)
	if launched:
		expect(f.scene().contract.medal=="新版本验收" and f.scene().scene_file_path.ends_with("/r2/Main.tscn"),"switched scene namespace and rules in process")
		await f.exit_module()
	else:expect(false,"updated scene missing")
	if f.center():
		await f.click("back")
		await f.until(func():return f.scene()!=null and f.scene().scene_file_path==Wings.MENU)
		await f.frames(5)
	print("LAB RESULT ",tests," checks / ",faults," failures")
	if faults:get_tree().quit(1)
	else:f.scene().shutdown()
