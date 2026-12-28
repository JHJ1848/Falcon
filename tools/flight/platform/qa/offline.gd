extends Node
## Installed only as a temporary autoload in an isolated executable copy.
var checks:=0
var bad:=0
func check(b,why):
	checks+=1
	if not b:bad+=1
	print("OK " if b else "FAIL ",why)
func _ready():
	run.call_deferred()
func frames(count:=3):
	for i in count:await get_tree().process_frame
func run():
	if not OS.get_user_data_dir().replace("\\","/").contains("/test-product-"):
		get_tree().quit(15)
		return
	await frames(8)
	var db=Wings.db
	var v=Wings.V
	var menu=get_tree().current_scene
	check(not Wings.wire.online and not Wings.wire.checking,"startup without service")
	check(is_instance_valid(menu) and "extensions" in menu.buttons and "fly" in menu.buttons,"base game and expansion entry")
	check(db.available("academy") and db.available("race") and not db.available("wing"),"no dependencies needed in base")
	check(not ResourceLoader.exists("res://qa/flow.gd"),"test scripts not distributed")
	var altered=v.parse(v.read_bytes("res://platform/stock.json"))
	altered.signature=("A" if altered.signature[0]!="A" else "B")+altered.signature.substr(1)
	check(v.signed(JSON.stringify(altered).to_utf8_buffer()).is_empty(),"altered signature rejected by client")
	var mismatched:Dictionary=db.manifest.duplicate(true)
	for m in mismatched.modules:
		if m.id=="wing":m.depends=["airspace"]
	check(not db.accept(mismatched) and db.modules.wing.depends.is_empty(),"circular dependency rejected")
	var sample:Dictionary=db.manifest.duplicate(true)
	for m in sample.modules:
		if m.id=="wing":m.min_host="9.9.9"
	check(db.accept(sample) and db.status("wing")=="incompatible" and db.available("race"),"incompatible extension blocked")
	var entry="user://modules/wing/progress.json"
	v.save(entry,{"schema":1,"flights":8,"completed":true})
	check(Wings.module_data("wing").flights==8 and Wings.module_data("wing").has("awards"),"module migrated from 1")
	v.save(entry,{"schema":99,"flights":70})
	check(Wings.module_data("wing").is_empty() and v.read(entry).flights==70,"future module untouched")
	v.save(v.STATE,{"schema":1,"installed":{"wing":"1.0.0"}})
	check(v.load_state().installed.wing.enabled,"schema 1 install migration")
	v.save(v.STATE,{"schema":20})
	check(v.load_state().is_empty() and v.read(v.STATE).schema==20,"future state preserved")
	menu.buttons.extensions.pressed.emit()
	await get_tree().scene_changed
	await frames()
	var c=get_tree().current_scene
	check(c.section=="home","offline catalog")
	c.select("modes")
	await frames()
	c.swap("race")
	await frames()
	c.primary()
	await get_tree().scene_changed
	await frames()
	check(get_tree().current_scene.page=="routes","base route page from offline catalog")
	print("LAB RESULT ",checks," checks / ",bad," failures")
	if bad:get_tree().quit(1)
	else:get_tree().current_scene.shutdown()
