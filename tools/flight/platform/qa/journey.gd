extends Node
## Runs only with an isolated QA profile. This file is excluded from player packages.
var test
var wire
var db
var host_profile:Dictionary={}
var events:Array=[]
func check(ok:bool,label:String):
	test.expect(ok,label)
func scene():
	return get_tree().current_scene
func frames(n:=3):
	for i in n:await get_tree().process_frame
func until(wanted:Callable,timeout:=17000)->bool:
	var start:=Time.get_ticks_msec()
	while not wanted.call() and Time.get_ticks_msec()-start<timeout:await get_tree().process_frame
	return wanted.call()
func center()->bool:
	return scene()!=null and scene().scene_file_path==Wings.CENTER
func deck()->bool:
	return scene()!=null and "premium_ready" in scene() and scene().premium_ready and scene().hangar
func click(id:String):
	await frames(2)
	var s=scene()
	var keys:Dictionary=s.ui.controls if "ui" in s else s.buttons
	if not keys.has(id) or not is_instance_valid(keys[id]) or keys[id].disabled or not keys[id].is_visible_in_tree():
		check(false,"missing button "+id+" scene "+s.scene_file_path+" actions="+str(keys.keys()))
		return
	var b=keys[id]
	var point:Vector2=b.get_global_transform_with_canvas()*(b.size*.5)
	for down in [true,false]:
		var e:=InputEventMouseButton.new()
		e.button_index=MOUSE_BUTTON_LEFT
		e.position=point
		e.global_position=point
		e.pressed=down
		get_tree().root.push_input(e,true)
	await frames()
func installed(id:String)->bool:
	var ok:bool=await until(func():return wire.find_job(id).is_empty() or wire.find_job(id).status=="failed",40000)
	check(ok and wire.find_job(id).is_empty() and not db.installed(id).is_empty(),"install "+id+" "+str(wire.find_job(id).get("error","")))
	await frames()
	return ok and not db.installed(id).is_empty()
func fingerprint()->Dictionary:
	var data:={}
	for key in Wings.FLIGHT_KEYS:data[key]=Profile.get(key)
	return data
func exit_module():
	scene().close_player()
	check(await until(center,6000),"return to extension center")
	await frames(4)
	check(Wings.active=="" and not Wings.active_scene and fingerprint()==host_profile,"host input and flight profile restored")
func academy():
	await click("primary")
	check(scene().modal=="gate","locked mission opens the real progression path")
	await click("qualify")
	check(await until(func():return scene()!=null and scene().scene_file_path==Wings.ACADEMY,6500),"academy scene")
	if not scene() or scene().scene_file_path!=Wings.ACADEMY:return
	var a=scene()
	a.set_process(false)
	a.action("pause")
	check(a.paused and a.overlay.buttons.has("home") and not a.flight_input.enabled,"pause isolates academy controls")
	a.action("resume")
	var throttle:=InputEventMouseButton.new()
	throttle.button_index=MOUSE_BUTTON_LEFT
	throttle.pressed=true
	get_tree().root.push_input(throttle,true)
	check(a.flight_input.boost,"mouse press starts manual throttle")
	for i in 120*50:
		if i%4==0:a.airfield.advance(1./30.)
		if (a.airfield.vr or a.airfield.enroute) and a.pilot.actual.y<80. and i%34==0:
			var motion:=InputEventMouseMotion.new()
			motion.relative=Vector2(0,-60)
			get_tree().root.push_input(motion,true)
		if throttle.pressed and a.grade>2.:
			throttle.pressed=false
			get_tree().root.push_input(throttle,true)
		a._simulate(a.input_vector())
		if a.passed or a.pilot.failed:break
	check(not throttle.pressed and not a.flight_input.boost,"release stops thrust input")
	print("ACADEMY ",a.airfield.phase," ",a.pilot.actual," ",a.grade," ",a.airfield.failure)
	check(a.passed and db.state.qualifications.get("carrier")=="academy" and Wings.module_data("academy").completed,"five seconds of stable flight")
	await frames()
	if a.passed:await click("return")
	else:a.close_player()
	check(await until(center,6000),"certified pilot back on wing page")
	await frames()
	check(db.status("wing")=="ready" and scene().item=="wing" and fingerprint()==host_profile,"qualification opens mission and restores base")
func play_photo(g,twice:=false):
	g.set_process(false)
	g.prefs.assisted=true
	g.command(KEY_R if g.book.evidence else KEY_ENTER)
	var m=g.book
	var phases:=[]
	var roll:=false
	var airtime_payment:=false
	var intercept=g.get("encounter")
	if intercept:intercept.on_launch(35)
	for tick in 120*195:
		if not phases.has(m.phase):phases.append(m.phase)
		if m.phase==g.P.REPORT:break
		if tick%4==0:g.airfield.advance(1./30.)
		if m.phase==g.P.SEARCH and g.can_scan():g.command(KEY_E)
		elif m.phase==g.P.FOCUS and g.can_shoot():g.command(KEY_SPACE)
		elif m.phase==g.P.CHOICE:
			g.cues.tick(g,.64)
			g.panel.advance(.65)
			g.command(KEY_J if twice else KEY_I)
		if m.threat==g.T.TRACK and m.threat_time<6.5 and not roll:
			roll=true
			g.command(KEY_1)
		g.advance_flight(g.controls_for(Vector2.ZERO,true,false),true,false)
		if intercept and tick%4==3:intercept.tick(1./30.)
		if g.pilot.failed:g._finish_leg_once()
		if m.phase!=g.P.REPORT and m.payment:airtime_payment=true
	print("PROOF ",phases," result ",m.reason," credits ",m.payment," saved=",m.saved," file=",m.log_path)
	check(m.phase==g.P.REPORT and m.payment==(1850 if twice else 650) and not airtime_payment and g.airfield.phase==g.airfield.Phase.PARKED,"success only on physical return")
	check(db.chapter.proof>0 and db.qualification("combat") and Wings.module_data("wing").completed,"proof credit unlocks combat")
func challenge(g):
	g.set_process(false)
	g.prefs.assisted=true
	check(g.dispatch()=="crew","airspace has an independent deck brief")
	g.command(KEY_ENTER)
	var b=g.book
	var e=g.encounter
	var old_credits:int=b.credits
	check(e.active and not g.is_sar and b.phase==g.P.LAUNCH,"default Enter starts recon in airspace after proof")
	e.on_launch(35)
	var issued:=false
	var burst:=false
	var decoy:=false
	var locks:=0
	var new_lock:=true
	for tick in 120*193:
		if b.phase==g.P.REPORT:break
		if tick%4==0:g.airfield.advance(1./30.)
		if b.phase==g.P.SEARCH and g.can_scan():g.command(KEY_E)
		elif b.phase==g.P.FOCUS and g.can_shoot():g.command(KEY_SPACE)
		elif b.phase==g.P.CHOICE:
			e.tick(.016)
			g.cues.tick(g,.64)
			g.panel.advance(.65)
			g.command(KEY_J)
		var state=e.snapshot()
		if state.level==3 and state.can_q and b.phase==g.P.LISTEN:
			g.command(KEY_Q)
			issued=e.armed
		if b.threat==g.T.TRACK:
			if new_lock:
				new_lock=false
				locks+=1
			if locks==1 and not burst and state.level==5 and b.threat_time<6.:
				g.command(KEY_Q)
				burst=e.q_left==0
			if locks==2 and not decoy and state.level==5 and b.threat_time<5.:
				g.command(KEY_G)
				decoy=e.g_left==0
		else:new_lock=true
		g.advance_flight(g.controls_for(Vector2.ZERO,true,false),true,false)
		if tick%4==3:e.tick(1./30.)
		if g.pilot.failed:g._finish_leg_once()
	e.tick(.02)
	print("CHALLENGE tracks ",locks," offer ",issued," bonus ",e.bonus_paid," landing ",b.payment," total ",b.credits)
	check(issued and burst and decoy and locks==2,"risk challenge uses two distinct responses")
	check(e.bonus_paid==350 and b.payment==2200 and b.credits==old_credits+2200,"airspace reward only on arrest")
func open_wing():
	await click("primary")
	check(await until(deck,9000),"wing loaded from registered PCK")
	if not deck():return false
	await frames()
	var g=scene()
	check(g.presentation.inventory.size()==5 and not g.get("encounter") and not g.prefs.assisted,"scope P1 manual and five presentation modules")
	check(g.wing.planes.size()==2 and g.flight_audio.clips.size()==16,"two wingmen and full audio")
	return true
func model_lab():
	await click("fleet")
	check(scene().item=="fleetB" and db.status("fleetB")=="purchase","unowned B")
	await click("model")
	await click("pair")
	check(scene().second,"switch remote preview profile")
	await click("primary")
	await click("trial")
	check(db.rights.remaining("fleetB")>0 and not db.rights.owns(db.modules.fleetB),"trial separated from ownership")
	await click("primary")
	if not await installed("fleetB"):return
	await click("primary")
	check(db.state.fleet=="B","B selected")
	await click("lab")
	await click("expire")
	await until(func():return db.state.fleet=="A",2500)
	check(db.status("fleetB")=="purchase" and db.state.fleet=="A","expiry drops back to A without removing files")
	await click("primary")
	await click("bundle")
	check(db.rights.owns(db.modules.fleetC) and db.status("fleetB")=="ready","bundle grants both variants")
	await click("lab")
	await click("forget")
	check(db.status("fleetB")=="purchase","clear cache only")
	await click("lab")
	await click("restore")
	check(db.status("fleetB")=="ready","restore ledger")
	var path:String=db.location(db.files["fleetB.pck"])
	var f:=FileAccess.open(path,FileAccess.READ_WRITE)
	var first:=f.get_8()
	f.seek(0)
	f.store_8(first^1)
	f.close()
	await click("manage")
	await click("verify")
	check(db.status("fleetB")=="corrupt","full digest catches same-size damage")
	await click("primary")
	if not await installed("fleetB"):return
	check(db.verify("fleetB"),"repair")
	await click("primary")
	await click("home")
func crew_sortie(module_id:="crew"):
	var original:Dictionary=db.chapter.duplicate(true)
	await click("modes")
	await click("prev")
	check(scene().item==module_id,"data-only entry discovered by catalog")
	if scene().item!=module_id:return
	await click("primary")
	if not await installed(module_id):return
	await click("primary")
	check(await until(func():return scene()!=null and scene().get("_in_lesson")==true and not scene().hangar,9000),"module enters independent training")
	if Wings.active!=module_id or not scene().get("_in_lesson"):return
	var g=scene()
	g.set_process(false)
	check(g.trial and g.is_sar and g.contract.medal=="双翼归队","rules read from extension")
	g.command(KEY_F)
	var s=g.sar
	var b=g.book
	var tasked:=false
	var armed:=false
	for tick in 120*320:
		if b.phase==g.P.REPORT:break
		if tick%4==0:g.airfield.advance(1./30.)
		if b.phase!=g.P.LAUNCH:
			match s.phase:
				g.S.FIND:
					if not tasked:
						g.command(KEY_TAB)
						g.command(KEY_2)
						tasked=true
				g.S.MARK:
					if s.can_tag():g.command(KEY_SPACE)
				g.S.VERIFY:
					if s.in_band() and s.check_time==0.:g.command(KEY_E)
				g.S.JOIN:
					if not armed:
						g.command(KEY_3)
						armed=true
					if s.can_join():g.command(KEY_E)
				g.S.TRANSFER:
					if s.can_deliver():g.command(KEY_E)
		g.advance_flight(g.controls_for(Vector2.ZERO,true,false),true,false)
		if g.pilot.failed:g._finish_leg_once()
	print("CREW report ",g.submitted,"  step ",s.phase,"  cause ",b.reason)
	check(g.submitted.get("passed",false) and s.scan_link and s.auto_cover and b.payment==0,"scout, escort and landing in one run")
	var stats:=Wings.module_data(module_id)
	check(stats.completed and stats.record.best==1000 and db.chapter==original,"crew badge in module only")
	if b.phase==g.P.REPORT:
		g.command(KEY_ENTER)
		check(g.trial and g.is_sar and g.submitted.is_empty(),"replay stays in lesson")
	await exit_module()
	check(db.chapter==original,"drill didn't alter the real story")
	await click("home")

func exercise(owner):
	test=owner
	if not OS.get_user_data_dir().replace("\\","/").contains("/test-"):
		check(false,"QA needs a test- profile")
		return
	db=Wings.db
	wire=Wings.wire
	Wings.lifecycle.connect(func(id,step):events.append(id+"."+step))
	await frames(9)
	check(db.state.installed.is_empty() and db.status("wing")=="download" and db.status("race")=="ready","clean installation")
	host_profile=fingerprint()
	await click("extensions")
	check(await until(center,6000),"extensions from main menu with pointer")
	if not center():return
	await frames(2)
	check(scene().item=="wing" and scene().modal=="","featured chapter")
	if OS.get_cmdline_user_args().has("--drill"):
		Wings.lab("carrier")
		if not Wings.install("wing") or not await installed("wing"):return
		await crew_sortie()
		if center():
			await click("back")
			await until(func():return scene()!=null and scene().scene_file_path==Wings.MENU)
			await frames(8)
		return
	await click("model")
	check(scene().media=="model","interactive 3D before purchase")
	await click("film")
	check(scene().films and scene().films.is_playing(),"native reel")
	await click("film")
	await click("manage")
	check(scene().modal=="manage","metadata modal")
	await click("dismiss")
	await click("primary")
	var partial:=await until(func():return int(wire.find_job("wing").get("done",0))>=2097152,6000)
	if not partial:
		check(false,"first chunks "+str(wire.find_job("wing")))
		return
	await click("downloads")
	await click("toggle_wing")
	var done:int=wire.find_job("wing").done
	await frames(7)
	check(wire.find_job("wing").status=="paused" and int(wire.find_job("wing").done)==done,"pause with partial file")
	await click("home")
	await click("tile_airspace")
	await click("primary")
	if not await installed("airspace"):return
	check(db.status("airspace")=="dependency","missing prerequisite prevented launch")
	await click("primary")
	check(scene().item=="wing","dependency navigation")
	await click("primary")
	if not await installed("wing"):return
	check(db.status("wing")=="locked" and db.installed("wing").version=="1.0.0","download and access decoupled")
	var dropped:Dictionary=db.manifest.duplicate(true)
	for m in dropped.modules.duplicate():
		if m.id=="wing":dropped.modules.erase(m)
		else:m.depends=[]
	check(not db.accept(dropped),"installed module cannot disappear from a live channel")
	var altered:Dictionary=db.manifest.duplicate(true)
	altered.files["deck.pck"].sha="0".repeat(64)
	check(not db.accept(altered),"same installed version cannot be silently replaced")
	await academy()
	if not db.available("wing"):return
	await click("manage")
	await click("enable")
	check(db.status("wing")=="disabled" and not Wings.can_play("wing"),"disable")
	await click("primary")
	check(db.enabled("wing"),"enable")
	if not await open_wing():return
	play_photo(scene())
	scene().command(KEY_ENTER)
	check(scene().is_sar and not scene().trial,"next chapter enters real rescue")
	scene()._set_pause(true)
	scene()._set_pause(false)
	await exit_module()
	if db.chapter.proof==0:return
	check(db.status("wing")=="update" and db.available("airspace"),"new release and airspace")
	var revision:Dictionary=db.latest("wing")
	check(db.bytes_needed(revision)<4096,"reuse unchanged shared chapter assets")
	await click("manage")
	await click("upgrade")
	if not await installed("wing"):return
	check(db.installed("wing").version=="1.1.0","update persisted")
	var badge_base:int=Profile.logbook.xp
	if not await open_wing():return
	check(Wings.earnings.bonus==80 and scene().book.credits==650,"new chapter config with old ledger")
	play_photo(scene(),true)
	await exit_module()
	check(Wings.module_data("wing").awards.get("pair")==true and Profile.logbook.xp==badge_base+80,"1.1 double evidence badge")
	var pending:=Wings.module_data("wing")
	pending.awards.pair="pending"
	Wings.V.save(Wings._module_save("wing"),pending)
	Wings._redeem_badge()
	check(Profile.logbook.xp==badge_base+80 and Wings.module_data("wing").awards.pair==true,"recovered award receipt cannot double pay")
	Wings.lab("carrier")
	Wings.lab("combat")
	Wings.lab("reset")
	check(db.state.qualifications.carrier=="academy" and db.state.qualifications.combat=="recon","earned qualifications survive lab reset")
	await model_lab()
	await click("tile_airspace")
	await click("primary")
	check(await until(deck,9000),"dependent high-risk mission")
	if not deck():return
	check(Wings.in_airspace() and scene().encounter and scene().commands_ui and scene().flight_audio.traffic,"P2 has traffic and command wheel")
	check(Wings.wing_models().ends_with("/B"),"activated B in actual flight")
	var xp_before:int=Profile.logbook.xp
	var credits_before:int=db.chapter.credits
	challenge(scene())
	await exit_module()
	check(Profile.logbook.xp==xp_before and db.chapter.credits==credits_before+2200,"badge only once, airspace bonus visible in center")
	await crew_sortie()
	if not center():return
	await click("tile_wing")
	var copy:Dictionary=db.chapter.duplicate()
	await click("manage")
	await click("uninstall")
	await click("remove")
	check(db.status("wing")=="download" and db.status("airspace")=="dependency" and db.rights.owns(db.modules.fleetB),"uninstall preserves ownership and suspends dependents")
	await click("primary")
	if not await installed("wing"):return
	if not await open_wing():return
	check(scene().book.credits==copy.credits and scene().book.evidence==2,"reload after uninstall preserves evidence")
	await exit_module()
	check(events.has("wing.start") and events.has("wing.released") and events.has("wing.pause") and events.has("wing.resume"),"lifecycle signals")
	await click("update")
	if wire.newer():
		await click("defer")
		check(db.state.deferred==wire.core().version,"snooze")
		await click("defer")
		await click("primary")
		check(await until(func():return wire.staged(),30000),"core update staged")
		await click("primary")
		check(scene().modal=="restart","safe restart confirmation")
		await click("dismiss")
	await click("home")
	await click("back")
	check(await until(func():return scene()!=null and scene().scene_file_path==Wings.MENU,6000),"menu after all unloads")
	await frames(2)
