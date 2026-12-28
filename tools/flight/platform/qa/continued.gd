extends Node
## Boot the updated release with the remote depot absent and play a registered chapter.
var count:=0
var faults:=0
func expect(ok:bool,what:String):
	count+=1
	if not ok:faults+=1
	print("OK " if ok else "FAIL ",what)
func _ready():
	if not OS.get_user_data_dir().replace("\\","/").contains("/test-product-"):return
	var flow=load(get_script().resource_path.get_base_dir().path_join("journey.gd")).new()
	add_child.call_deferred(flow)
	await flow.ready
	flow.test=self
	flow.db=Wings.db
	flow.wire=Wings.wire
	await flow.frames(20)
	var db=Wings.db
	expect(db.host_version=="1.0.1" and not Wings.wire.online,"updated host disconnected from depot")
	expect(db.state.qualifications.get("carrier")=="academy" and db.state.qualifications.get("combat")=="recon","earned gates retained")
	expect(db.installed("wing").get("version")=="1.1.0" and db.state.fleet=="B" and db.rights.owns(db.modules.fleetB),"release, active equipment and order")
	expect(Profile.recent_settlements.has(Wings.BADGE_TOKEN) and Profile.logbook.xp==80,"badge and host experience retained")
	flow.host_profile=flow.fingerprint()
	await flow.click("resume_module")
	expect(await flow.until(flow.deck,13000),"offline click continues wing with no executable handoff")
	if flow.deck():
		var deck=get_tree().current_scene
		expect(Wings.active=="wing" and deck.book.credits==4700 and deck.book.evidence==2 and Wings.wing_models().ends_with("/B"),"latest progress restored in actual cockpit")
		rescue(deck)
		await flow.exit_module()
		expect(db.chapter.pilot==2 and db.state.qualifications.has("rescue") and db.chapter.credits==7700,"pilot home and payout committed to the same offline chapter")
		await flow.click("back")
		await flow.until(func():return get_tree().current_scene!=null and get_tree().current_scene.scene_file_path==Wings.MENU)
	print("LAB RESULT ",count," checks / ",faults," failures")
	if faults>0:get_tree().quit(1)
	else:get_tree().current_scene.shutdown()

func rescue(g):
	g.set_process(false)
	g.prefs.assisted=true
	g.command(KEY_ENTER)
	expect(g.is_sar and not g.trial and g.sar.voice,"dual evidence opens real rescue without replay")
	if not g.is_sar:return
	var s=g.sar
	var b=g.book
	var steps:=[]
	var rolled:=false
	var early:=false
	for tick in 120*310:
		if b.phase==g.P.REPORT:break
		if tick%4==0:g.airfield.advance(1./30.)
		if not steps.has(s.phase):steps.append(s.phase)
		if b.phase!=g.P.LAUNCH:
			match s.phase:
				g.S.FIND:
					if s.can_inspect():g.command(KEY_E)
				g.S.MARK:
					if s.can_tag():g.command(KEY_SPACE)
				g.S.VERIFY:
					if s.in_band() and s.check_time==0.:g.command(KEY_E)
				g.S.JOIN:
					if s.can_join():g.command(KEY_E)
				g.S.ESCORT:
					if b.threat==g.T.TRACK and b.threat_time<6.5 and not rolled:
						rolled=true
						g.command(KEY_1)
				g.S.TRANSFER:
					if s.can_deliver():g.command(KEY_E)
		g.advance_flight(g.controls_for(Vector2.ZERO,true,false),true,false)
		if g.pilot.failed:g._finish_leg_once()
		if b.phase!=g.P.REPORT and b.payment>0:early=true
	print("SEARCH AND RESCUE ",steps," ",b.reason," payment ",b.payment," total ",b.credits)
	expect(steps.size()==9 and s.safe and s.identified and s.aboard,"all rescue phases including escort and transfer")
	expect(not early and b.payment==3000 and b.person==2 and g.airfield.phase==g.airfield.Phase.PARKED,"SAR reward only after rescue and landing")
