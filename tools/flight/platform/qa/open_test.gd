extends Node
var f
var faults:=0
var tests:=0
func expect(ok:bool,label:String):
	tests+=1
	if not ok:faults+=1
	print("OK " if ok else "FAIL ",label)
func _ready():run.call_deferred()
func run():
	if not OS.get_user_data_dir().replace("\\","/").contains("/test-open-"):
		get_tree().quit(3)
		return
	f=load(get_script().resource_path.get_base_dir().path_join("journey.gd")).new()
	add_child(f)
	f.test=self
	f.db=Wings.db
	f.wire=Wings.wire
	if not f.db or not f.wire:
		print("FAIL no open edition")
		get_tree().quit(4)
		return
	await check_game()
	print("OPEN RESULT ",tests," checks / ",faults," failures")
	if f.scene() and f.scene().has_method("shutdown"):f.scene().shutdown()
	else:get_tree().quit(faults)
func capture(name:String):
	if DisplayServer.get_name()=="headless":return
	await get_tree().create_timer(.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("APPDATA")+"/"+name+".png")
func check_game():
	var db=Wings.db
	var wire=Wings.wire
	await f.frames(15)
	expect(await f.until(func():return wire.online,8000),"signed local depot")
	if not wire.online:return
	expect(db.rights.open_test and not wire.newer(),"test access / no cross-build delta")
	f.host_profile=f.fingerprint()
	await capture("home")
	await f.click("extensions")
	expect(await f.until(f.center,6000),"main menu to center")
	if not f.center():return
	await f.frames(4)
	await capture("center")
	if DisplayServer.get_name()!="headless":
		await f.click("back")
		await f.frames(12)
		return
	if OS.get_cmdline_user_args().has("--restart-check"):
		expect(Wings.preview_plan().is_empty() and db.chapter.proof>0,"relaunch retained installs and proof")
		expect(db.state.receipts.is_empty() and not db.rights.owns(db.modules.fleetB),"no permanent grants on restart")
		await f.click("back")
		await f.frames(12)
		return
	expect(db.state.qualifications.is_empty() and db.chapter.proof==0,"fresh pilot")
	expect(db.status("polar")=="future" and db.status("deep")=="future","planned content skipped")
	expect(not f.scene().ui.controls.has("lab"),"no sandbox grants")
	expect(Wings.preview_plan("crew")==["wing","crew"],"dependency plan")
	var all:=Wings.preview_plan()
	expect(all.size()==5 and all.front()=="wing" and Wings.plan_bytes(all)>141000000,"five extensions")
	print("DATA ",Wings.plan_bytes(all)," ",all)
	await f.click("get_all")
	expect(f.scene().section=="downloads","batch click opens downloads")
	expect(not Wings.download_preview(),"duplicate batch blocked")
	for id in all:
		if not await f.installed(id):return
		expect(Wings.can_play(id),"ready without a purchase or qualification "+id)
	expect(db.installed("wing").version=="1.1.0","latest mission")
	expect(db.state.receipts.is_empty() and db.state.trials.is_empty() and db.state.qualifications.is_empty(),"no fake unlocks")
	expect(not db.rights.owns(db.modules.fleetB) and not db.rights.owns(db.modules.fleetC),"temporary equipment")
	var store=load("res://platform/rights.gd").new(db.state,false)
	expect(not store.can_use(db.modules.fleetB) and store.can_use(db.modules.wing),"promotion off restores access rules")
	await f.click("home")
	await f.click("tile_fleetB")
	await f.click("primary")
	expect(db.state.fleet=="B","equip B")
	await f.click("next")
	await f.click("primary")
	expect(db.state.fleet=="C","equip C")
	await f.click("manage")
	expect(not f.scene().ui.controls.has("order"),"no trial or order prompt")
	await f.click("dismiss")
	await f.click("home")
	await f.click("tile_airspace")
	await f.click("primary")
	expect(await f.until(f.deck,13000),"airspace from fresh profile")
	if not f.deck():return
	expect(Wings.in_airspace() and Wings.wing_models().ends_with("/C") and f.scene().encounter!=null,"C and encounter")
	await f.exit_module()
	await f.click("tile_wing")
	await f.click("primary")
	expect(await f.until(f.deck,13000),"story deck")
	if not f.deck():return
	f.play_photo(f.scene())
	f.scene().command(KEY_ENTER)
	expect(f.scene().is_sar and not f.scene().trial,"photo leads to rescue")
	await f.exit_module()
	await f.click("tile_crew")
	await f.click("primary")
	expect(await f.until(func():return f.scene()!=null and f.scene().get("_in_lesson")==true,13000),"independent crew training")
	if Wings.active!="crew":return
	await f.exit_module()
	Wings.uninstall("crew")
	Wings.uninstall("wing")
	expect(db.status("airspace")=="dependency","removing base disables dependent tasks")
	expect(Wings.install("crew"),"single install requests prerequisite")
	if not await f.installed("wing"):return
	if not await f.installed("crew"):return
	expect(Wings.can_play("airspace") and db.chapter.proof>0,"dependency restored with progress")
	await f.click("back")
	expect(await f.until(func():return f.scene()!=null and f.scene().scene_file_path==Wings.MENU,7000),"back to main menu")
	await f.frames(8)
