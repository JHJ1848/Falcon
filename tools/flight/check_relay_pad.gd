extends SceneTree
## --headless --fixed-fps 30 --script ../tools/flight/check_relay_pad.gd -- --career-sim
## Drive the production Career viewport. The seed, maintenance condition,
## controller names and special offers are fixtures. Actions go through input.
var profile
var game
var draft
var build
var checks:=0
var failed:=0

func _initialize():
	call_deferred("_suite")

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL ",label)

func _button(id:int,down:bool):
	var e:=InputEventJoypadButton.new()
	e.device=0
	e.button_index=id
	e.pressed=down
	root.push_input(e,true)

func _tap(id:int):
	_button(id,true)
	_button(id,false)

func _axis(id:int,value:float):
	var e:=InputEventJoypadMotion.new()
	e.device=0
	e.axis=id
	e.axis_value=value
	root.push_input(e,true)

func _tilt(id:int,value:float):
	_axis(id,value)
	_axis(id,0.)

func _picked(i:int)->bool:
	return draft.aim==i and draft.cards[i].has_focus()

func _fly()->bool:
	var a=game.airfield
	for tick in 4200:
		if a.enroute or game.pilot.failed:break
		game._simulate(Vector4.ZERO if a.expedite else Vector4(0.,float(a.vr),0.,1.))
	game.pilot.throttle_trim=-1.
	for tick in 14000:
		if game.pilot.failed or game.pilot.victory:break
		game._simulate(Vector4(0.,0.,0.,float(game.stage.leg>0 and tick%1320<525)))
	check(game.pilot.victory and not game.pilot.failed,"fly leg %d"%game.stage.leg)
	return game.pilot.victory

func _supply()->bool:
	game._finish_leg_once()
	_tap(JOY_BUTTON_A)
	var ready:bool=game.supply and draft.visible and draft.phase==draft.OFFERS and build.opened
	check(ready and _picked(0),"arrival opens a focused draft without picking")
	return ready

func _legends():
	var input=profile.input_source
	input._pad_name="DualSense"
	input.changed.emit()
	check(draft.controls.roll.text.begins_with("□") and draft.controls.build.text.begins_with("R1"),"Sony toolbar")
	check(draft.cards[0]._icons[0]._key=="R1" and draft.cards[0]._icons[1]._key=="R3","Sony skill badges")
	var offers:String=profile.binding_hint(draft.PAD_OFFERS)
	check("×" in offers and "○" in offers and "△" in offers and "L1" in offers,"Sony actions")
	input._pad_name="Nintendo Switch Pro Controller"
	input.changed.emit()
	check(draft.controls.roll.text.begins_with("Y") and draft.controls.build.text.begins_with("R "),"Nintendo toolbar")
	check(draft.cards[0]._icons[0]._key=="R" and draft.cards[0]._icons[1]._key=="R3","Nintendo skill badges")
	check("B 确认" in profile.binding_hint(draft.PAD_OFFERS) and "A 返回" in profile.binding_hint(draft.PAD_CHART),"Nintendo accept and back")
	check("Y 补油" in profile.binding_hint(draft.service.PAD_SERVICE) and "X 维修" in profile.binding_hint(draft.service.PAD_SERVICE),"Nintendo service")
	profile.interface_language=2
	profile.apply_language()
	input.changed.emit()
	check("B Confirm" in profile.binding_hint(draft.PAD_OFFERS) and "A Back" in profile.binding_hint(draft.PAD_CHART),"translate before controller substitution")
	check("Y Fuel" in profile.binding_hint(draft.service.PAD_SERVICE) and "R Build" in profile.binding_hint(draft.service.PAD_SERVICE),"English service bindings")
	check(draft._caption.begins_with("Pass 2 gates") and draft._caption.ends_with("parts"),"localized stage goal and reward")
	check("Reroll" in draft.controls.roll.text and "Build map" in draft.controls.build.text,"English toolbar")
	profile.interface_language=1
	profile.apply_language()
	input._pad_name=""
	input.changed.emit()

func _switch_devices():
	var mouse:=InputEventMouseMotion.new()
	mouse.position=draft.cards[0].get_global_rect().get_center()
	mouse.relative=Vector2(15.,0.)
	root.push_input(mouse,true)
	check(not profile.pad_hint and draft.controls.roll.text.begins_with("R "),"mouse restores keyboard hints")
	for down in [true,false]:
		var click:=InputEventMouseButton.new()
		click.position=mouse.position
		click.button_index=MOUSE_BUTTON_RIGHT
		click.pressed=down
		root.push_input(click,true)
	check(build.locked==0,"right click locks")
	for down in [true,false]:
		var key:=InputEventKey.new()
		key.keycode=KEY_L
		key.pressed=down
		root.push_input(key,true)
	check(build.locked==-1,"keyboard unlocks")
	for down in [true,false]:
		var touch:=InputEventScreenTouch.new()
		touch.position=Vector2(2.,2.)
		touch.pressed=down
		root.push_input(touch,true)
	check(profile.touch_hint and draft.controls.roll.text.begins_with("刷新") and draft.cards[0]._icons[0]._key=="","touch drops shortcuts")
	_tap(JOY_BUTTON_BACK)
	check(profile.pad_hint and draft.controls.roll.text.begins_with("X ") and draft.cards[0]._icons[0]._key=="RB","pad restores shortcuts")

func _offers():
	# Deterministic preview, one station-style free roll and a known keeper.
	build.offers.assign(["delay","vector","tank"])
	build.free_rolls=1
	draft._offers(true)
	_legends()
	_switch_devices()
	_tilt(JOY_AXIS_RIGHT_X,1.)
	_tilt(JOY_AXIS_TRIGGER_RIGHT,1.)
	_axis(JOY_AXIS_LEFT_X,.27)
	check(_picked(0),"right stick, trigger and drift ignored")
	_axis(JOY_AXIS_LEFT_X,.81)
	_axis(JOY_AXIS_LEFT_X,.96)
	_axis(JOY_AXIS_LEFT_Y,.9)
	check(_picked(1),"held diagonal gives one step")
	_axis(JOY_AXIS_LEFT_X,0.)
	_axis(JOY_AXIS_LEFT_Y,0.)
	_button(JOY_BUTTON_DPAD_RIGHT,true)
	_button(JOY_BUTTON_DPAD_RIGHT,true)
	_button(JOY_BUTTON_DPAD_RIGHT,false)
	check(_picked(2),"held cross gives one step")
	_tap(JOY_BUTTON_DPAD_RIGHT)
	check(_picked(0),"right wraps")
	_tap(JOY_BUTTON_DPAD_LEFT)
	_tilt(JOY_AXIS_LEFT_X,-.92)
	check(_picked(1),"cross and stick reach all three cards")
	_button(JOY_BUTTON_Y,true)
	_button(JOY_BUTTON_Y,true)
	_button(JOY_BUTTON_Y,false)
	check(build.locked==1 and draft.cards[1].locked,"one lock per hold")
	var wallet:int=build.parts
	_button(JOY_BUTTON_X,true)
	_button(JOY_BUTTON_X,true)
	_button(JOY_BUTTON_X,false)
	check(build.free_rolls==0 and build.parts==wallet and build.offers[1]=="vector" and _picked(1),"reroll keeps lock, focus and price")
	_tap(JOY_BUTTON_Y)
	check(build.locked==-1,"unlock after reroll")
	_tap(JOY_BUTTON_LEFT_SHOULDER)
	check(build.wager and build.parts==wallet,"reserve contract")
	_tap(JOY_BUTTON_LEFT_SHOULDER)
	check(not build.wager,"undo contract")
	_tap(JOY_BUTTON_LEFT_SHOULDER)
	_tap(JOY_BUTTON_RIGHT_SHOULDER)
	check(draft.phase==draft.CHART and not draft.chart.inventory,"build map")
	var origin:int=draft.chart.cursor
	_tilt(JOY_AXIS_LEFT_Y,.92)
	check(draft.chart.cursor==posmod(origin+4,draft.chart.rows.size()),"move map by stick")
	_tap(JOY_BUTTON_RIGHT_SHOULDER)
	check(draft.chart.inventory and draft.chart.rows.size()==36,"equipment page")
	origin=draft.chart.cursor
	_tap(JOY_BUTTON_DPAD_UP)
	check(draft.chart.cursor==posmod(origin-6,draft.chart.rows.size()),"browse inventory by cross")
	_button(JOY_BUTTON_B,true)
	_button(JOY_BUTTON_B,true)
	_button(JOY_BUTTON_B,false)
	check(draft.phase==draft.OFFERS and _picked(1) and build.wager,"back preserves focus and contract")
	_button(JOY_BUTTON_A,true)
	_button(JOY_BUTTON_A,true)
	check(draft.phase==draft.PRESS and build.picks==1 and build.has("vector") and build.contract,"choose once and commit contract")
	check(draft.controls.skip.text.begins_with("A "),"skip prompt")
	for i in 10:await process_frame
	_button(JOY_BUTTON_A,true)
	_button(JOY_BUTTON_A,false)
	check(draft.phase==draft.SERVICE and draft.controls.deploy.has_focus() and not game.transition,"a hold cannot deploy after animation")

func _service():
	var bay=build.bay
	var wallet:int=build.parts
	_tap(JOY_BUTTON_X)
	_tap(JOY_BUTTON_Y)
	check(bay.service and bay.repair and bay.cost()==2 and build.parts==wallet,"preview both orders without spending")
	_tap(JOY_BUTTON_RIGHT_SHOULDER)
	check(draft.phase==draft.CHART,"same map shortcut in service")
	_tap(JOY_BUTTON_B)
	check(draft.phase==draft.SERVICE and bay.cost()==2,"map preserves orders")
	_tap(JOY_BUTTON_LEFT_SHOULDER)
	check(draft.phase==draft.CHART,"legacy service map shortcut")
	_tap(JOY_BUTTON_B)
	_tap(JOY_BUTTON_B)
	_tilt(JOY_AXIS_LEFT_Y,.83)
	check(not draft.service.confirm and draft.controls.deploy.has_focus() and bay.cost()==2,"navigation cancels return without clearing orders")
	_tilt(JOY_AXIS_LEFT_X,-.85)
	check(bay.selection==1 and bay.cost()==0,"switch aircraft and skip locked tail")
	_tap(JOY_BUTTON_DPAD_RIGHT)
	check(bay.selection==0,"cross switches back")
	_tilt(JOY_AXIS_LEFT_Y,.83)
	check(draft.controls.fuel.has_focus(),"stick selects service action")
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_A)
	check(bay.service and bay.repair,"confirm actions by focus")
	_tap(JOY_BUTTON_DPAD_RIGHT)
	check(bay.selection==1 and draft.controls.deploy.has_focus(),"new aircraft ready")
	_tap(JOY_BUTTON_X)
	check(bay.service and bay.cost()==1 and build.parts==wallet,"fuel the replacement aircraft")
	_tap(JOY_BUTTON_A)
	for i in 30:
		await process_frame
		if not game.transition:break
	check(not game.transition and not game.supply and not game.overlay.visible and game.stage.leg==1,"deploy to next leg")
	check(game.airframe==1 and profile.active==0 and game.run.build==build and build.picks==1,"loadout handed off once")
	check(build.parts==wallet-1 and bay.cost()==0 and is_equal_approx(bay.tanks[1],1.),"one charge on deployment")

func _salvage():
	var wallet:int=build.parts
	_tilt(JOY_AXIS_LEFT_Y,.9)
	if draft.controls.roll.has_focus():_tap(JOY_BUTTON_DPAD_RIGHT)
	check(draft.controls.salvage.has_focus(),"reach salvage with toolbar")
	_tap(JOY_BUTTON_A)
	check(build.parts==wallet+build.SALVAGE and build.picks==1 and draft.phase==draft.PRESS,"salvage, no extra card")
	_tap(JOY_BUTTON_A)
	check(draft.phase==draft.SERVICE,"skip to service")
	_button(JOY_BUTTON_B,true)
	_button(JOY_BUTTON_B,true)
	check(draft.service.confirm and game.supply and game.report.is_empty(),"holding back cannot settle")
	_button(JOY_BUTTON_B,false)
	_tap(JOY_BUTTON_A)
	check(game.result_shown and game.report.get("legs",0)==2 and not draft.visible,"confirm safe return after two legs")

func _bonus():
	# Force the station and evolution branches without replaying five legs.
	game.reset(false)
	build=game.run.build
	if not _fly():return
	game.stage.event=build.STATION
	build.levels={"tank":1,"vector":1}
	if not _supply():return
	build.offers.assign(["thrust","reserve","low"])
	draft._offers(true)
	_tap(JOY_BUTTON_A)
	for i in 7:await process_frame
	check(draft.phase==draft.FUSION and build.has("ramjet"),"fusion")
	_button(JOY_BUTTON_A,true)
	_button(JOY_BUTTON_A,true)
	_button(JOY_BUTTON_A,false)
	check(draft.phase==draft.OFFERS and build.remaining==1 and build.picks==1,"skip does not spend bonus pick")
	build.free_rolls=0
	var wallet:int=build.parts
	var price:int=build.roll_cost()
	_tap(JOY_BUTTON_X)
	check(build.parts==wallet-price and build.paid_rolls==1 and _picked(0),"pay once for a reroll")
	_tap(JOY_BUTTON_X)
	check(build.parts==wallet-price and draft.controls.roll.disabled,"insufficient funds")
	_tap(JOY_BUTTON_DPAD_DOWN)
	check(draft.controls.salvage.has_focus(),"skip unavailable roll")
	_tap(JOY_BUTTON_Y)
	check(_picked(0) and build.locked==0,"lock from toolbar returns to last card")
	_button(JOY_BUTTON_B,true)
	_button(JOY_BUTTON_B,true)
	_button(JOY_BUTTON_B,false)
	check(draft.controls.finish.has_focus() and game.supply,"return preview")
	_tap(JOY_BUTTON_DPAD_UP)
	check(_picked(2) and game.report.is_empty(),"continue after return preview")
	_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_B)
	check(game.supply and draft.controls.finish.has_focus(),"navigation to Finish does not arm Back")
	_tap(JOY_BUTTON_B)
	check(game.result_shown and game.report.get("legs",0)==1 and not draft.visible,"double back from offers")

func _suite():
	profile=root.get_node("Profile")
	if not profile.isolated or not OS.get_cmdline_user_args().has("--career-sim") or DisplayServer.get_name()!="headless":
		quit(2)
		return
	profile._reset_defaults()
	profile.career_records[0].mask=1
	profile.stage_id=profile.RELAY_ID
	profile.owned=[true,true,false]
	profile.quick_start=true
	profile.manual=true
	profile.assist=true
	profile.graphics=0
	profile.still=true
	profile.interface_language=1
	profile.apply_language()
	change_scene_to_file("res://Career.tscn")
	await scene_changed
	game=current_scene
	game.set_process(false)
	draft=game.overlay.draft
	build=game.run.build
	build.route_seed=19
	build.rng.seed=99
	if _fly():
		game.pilot.engine.fuel_kg=build.bay.aircraft[0].fuel*.21
		build.bay.tanks[1]=.48
		if _supply():
			await _offers()
			if draft.phase==draft.SERVICE:await _service()
			if game.stage.leg==1 and _fly() and _supply():_salvage()
	await _bonus()
	print("RELAY PAD ",checks," checks, ",failed," failures")
	game.close_player(1 if failed else 0)
