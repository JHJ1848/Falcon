extends SceneTree
## Integration at the Godot event and polling boundary. Logical pad IDs only:
## no native driver, physical motor, latency, or transport is simulated.
const P:=14
const OTHER:=15
const A:=JOY_BUTTON_A
const B:=JOY_BUTTON_B
const X:=JOY_BUTTON_X
const Y:=JOY_BUTTON_Y
const LB:=JOY_BUTTON_LEFT_SHOULDER
const RB:=JOY_BUTTON_RIGHT_SHOULDER
const L3:=JOY_BUTTON_LEFT_STICK
const R3:=JOY_BUTTON_RIGHT_STICK
const BACK:=JOY_BUTTON_BACK
const MENU:=JOY_BUTTON_START
const UP:=JOY_BUTTON_DPAD_UP
const DOWN:=JOY_BUTTON_DPAD_DOWN
const LEFT:=JOY_BUTTON_DPAD_LEFT
const RIGHT:=JOY_BUTTON_DPAD_RIGHT
const RT:=JOY_AXIS_TRIGGER_RIGHT
const LT:=JOY_AXIS_TRIGGER_LEFT
const LX:=JOY_AXIS_LEFT_X
const LY:=JOY_AXIS_LEFT_Y
const RX:=JOY_AXIS_RIGHT_X
const RY:=JOY_AXIS_RIGHT_Y
var profile
var g
var failed:=0
var checks:=0
var samples:=0
var sent:=0

func _initialize():
	call_deferred("_run")

func check(ok:bool,msg:String)->bool:
	checks+=1
	if not ok:
		failed+=1
		printerr("PAD INTEGRATION FAIL ",msg)
	return ok

func send(e:InputEvent):
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	sent+=1

func press(k:int,down:bool,id:=P):
	var e:=InputEventJoypadButton.new()
	e.device=id
	e.button_index=k
	e.pressed=down
	send(e)

func tap(k:int,id:=P):
	press(k,true,id)
	press(k,false,id)

func chord(k:int):
	press(BACK,true)
	tap(k)
	press(BACK,false)

func axis(k:int,value:float,id:=P):
	var e:=InputEventJoypadMotion.new()
	e.device=id
	e.axis=k
	e.axis_value=value
	send(e)

func center(id:=P):
	for k in [LX,LY,RX,RY,LT,RT]:axis(k,0.,id)

func frames(n:=1):
	for i in n:g._process(1./30.)

func scene(path:String)->bool:
	for i in 90:
		await process_frame
		if current_scene and current_scene.scene_file_path==path:
			g=current_scene
			if path!="res://menu/Menu.tscn":g.set_process(false)
			await process_frame
			return check(true,path)
	return check(false,"scene timed out "+path)

func bench():
	var pad=load("res://controller.gd")
	var hint=profile.InputSource
	check(hint.cap_for(hint.model_hint("Wireless Controller",{"vendor_id":0x054c}),"A")=="×","Sony vendor fallback")
	check(hint.cap_for(hint.model_hint("DualSense",{"xinput_index":0}),"A")=="A","XInput virtual mapping takes precedence")
	check(hint.cap_for("DualSense","Back")=="Create" and hint.cap_for("DualShock 4","Start")=="Options","Sony auxiliary buttons")
	check(hint.cap_for("Nintendo Switch Pro","Back")=="−" and hint.cap_for("Nintendo Switch Pro","A")=="B","Nintendo labels preserve positions")
	check(hint.cap_for("Xbox One","Back")=="View" and hint.cap_for("Xbox 360","Start")=="Start","Xbox generations")
	check(hint.cap_for("Generic","Y")=="Y","unidentified controller")
	for dead in [.05,.15,.30]:
		for curve in 3:
			var within:=true
			var follows:=true
			var reaches:=true
			for i in 32:
				var dir:=Vector2.from_angle(TAU*i/32.)
				var last:=0.
				for j in 111:
					var r:=j/100.
					var v:Vector2=pad.shape(r*dir,dead,curve)
					within=within and v.is_finite() and v.length()<=1.00001 and (r>dead or v.length()<.00001)
					follows=follows and absf(dir.cross(v))<.00001 and dir.dot(v)+.00001>=last
					reaches=reaches and (r<1. or v.distance_to(dir)<.00001)
					last=v.length()
					samples+=1
			check(within,"dead zone / output bound")
			check(follows,"monotone response / heading")
			check(reaches,"full travel / rim clipping")
	check(is_equal_approx(pad.shape(Vector2(.575,0.),.15,1).x,.35),"standard curve half travel")
	check(is_equal_approx(pad.shape(Vector2(.575,0.),.15,2).x,.23),"fine curve half travel")
	check(pad.trigger(-1.)==0. and pad.trigger(.04)==0. and is_equal_approx(pad.trigger(.52),.5) and pad.trigger(1.1)==1.,"analog trigger")
	check(pad.trigger(NAN)==0. and pad.shape(Vector2(0.,INF),.15,1)==Vector2.ZERO,"invalid samples safe")
	check(pad.response(1.,0.,0.,0.)==Vector2.ZERO,"idle feedback")
	var impact:Vector2=pad.response(14.,3.,350.,2.)
	check(impact.is_equal_approx(Vector2(.56,.66)),"motor limits")
	print("PAD BENCH ",samples," radial samples")

func controls():
	var p=g.pilot
	var pad=g.controller
	axis(LT,.52)
	frames(6)
	check(is_equal_approx(g.airfield.brake,.5) and g.airfield.on_ground(),"analog wheel brake 50%")
	axis(RT,1.)
	frames(5)
	check(p.speed==0.,"brake overrides runway thrust")
	center()
	frames(6)
	check(g.airfield.brake==0.,"brake release")
	tap(A)
	frames(3)
	check(g.airfield.enroute and g.flight_input.enabled,"quick launch")
	axis(LT,.76)
	axis(RT,1.)
	frames(2)
	check(is_equal_approx(p.retard,.75) and not p.burn_command,"airborne throttle retard")
	var trim:float=p.throttle_trim
	center()
	frames(2)
	check(p.retard==0. and p.throttle_trim==trim,"trim restored")
	axis(LY,-.81)
	var y:float=g.input_vector().y
	profile.invert_y=true
	check(y>.4 and is_equal_approx(g.input_vector().y,-y),"invert pitch")
	profile.invert_y=false
	axis(LX,1.)
	axis(LY,1.)
	var raw:Vector4=g.input_vector()
	check(Vector2(raw.x,raw.y).is_equal_approx(Vector2(1.,-1.).normalized()),"diagonal cap")
	center()
	axis(RX,.85)
	frames(4)
	check(g.flight_input.look.x>.1 and g.input_vector()==Vector4.ZERO,"view independent of steering")
	center()
	frames(19)
	check(g.flight_input.look.length()<.01,"spring return")
	var open:bool=g.flight_display.drawer_open
	tap(L3)
	check(g.flight_display.drawer_open!=open,"L3 HUD drawer")
	tap(L3)
	tap(RB)
	check(p.skills.active==0 and p.skills.cooldown.x>0.,"ability 1")
	tap(R3)
	check(p.skills.active==1 and p.skills.cooldown.y>0.,"ability 2")
	chord(L3)
	check(p.throttle_trim!=trim and g.flight_display.drawer_open==open,"modifier throttle does not toggle HUD")
	chord(L3)
	var vibration:bool=profile.pad_vibration
	tap(BACK)
	check(profile.pad_vibration!=vibration and pad.enabled==profile.pad_vibration,"toggle vibration")
	tap(BACK)
	press(BACK,true)
	frames(9)
	check(g.pad_controls._state=="chords" and pad.modifier,"hold guide shown")
	press(BACK,false)
	check(profile.pad_vibration==vibration and not pad.modifier,"hold does not toggle vibration")
	press(Y,true)
	frames(11)
	check(g.pad_controls._state=="retry","pending restart meter")
	tap(MENU)
	press(Y,false)
	frames(28)
	check(g.paused and not pad.retrying and p==g.pilot,"pause cancels retry")
	tap(B)

func cockpit():
	var p=g.pilot
	var mode:int=profile.cockpit_mode
	chord(X)
	frames(2)
	if not check(g.viewmode==4 and is_instance_valid(g.deck),"enter cockpit directly"):return
	chord(LEFT)
	frames(1)
	check(profile.cockpit_mode!=mode,"cycle combiner")
	chord(UP)
	check(profile.cockpit_mode==0 and g.deck.sensor_mode==1,"vision mode")
	var aviation:bool=g.cockpit_aviation
	chord(DOWN)
	check(g.cockpit_aviation!=aviation,"toggle instrument units")
	var display=g.deck.display
	var layout:int=display.layout_index
	chord(RIGHT)
	check(display.layout_index!=layout,"cycle PCD layout")
	chord(A)
	frames(2)
	check(g.deck.inspecting and display.pad_slot>=0 and g.pad_controls._state=="inspect","panel focus")
	var start:int=display.pad_slot
	tap(RIGHT)
	check(display.pad_slot!=start,"next visible portal")
	tap(LEFT)
	check(display.pad_slot==start,"previous visible portal")
	var old=display.layout_state()
	tap(LB)
	check(old!=display.layout_state() and p.computer.enabled,"swap without switching to manual")
	tap(RB)
	check(old==display.layout_state(),"reverse swap")
	tap(DOWN)
	check(old!=display.layout_state(),"next hidden page")
	old=display.layout_state()
	press(A,true)
	check(old!=display.layout_state() and g.input_vector().z==0.,"expand portal without sweeping")
	press(A,false)
	tap(A)
	check(old==display.layout_state(),"collapse portal")
	tap(B)
	check(not g.deck.inspecting and not g.paused,"exit inspection only")
	chord(X)
	frames(1)
	check(g.viewmode==0 and not g.deck.visible,"return to chase")
	for i in 2:
		chord(R3)
		if not check(g.photo.active and g.paused,"open photo #"+str(i)):return
		tap(X)
		var pos:Vector3=g.photo.eye
		axis(LX,.76)
		g.photo._process(.05)
		center()
		check(g.photo.free_lens and g.photo.eye!=pos,"photo movement")
		tap(UP)
		check(g.photo.guide,"photo grid")
		tap(B)
		check(not g.photo.active and not g.paused,"close photo")
		chord(Y)
		if not check(g.recording.active and g.paused and not g.controller.retrying,"open replay #"+str(i)):return
		tap(A)
		tap(X)
		tap(UP)
		check(not g.recording.playing and g.recording.mount==1 and g.recording.rate==3,"replay controls")
		tap(RB)
		tap(R3)
		check(g.recording.playing and g.recording.cursor<g.recording._end(),"replay highlights")
		tap(B)
		check(not g.recording.active and not g.paused and g.pilot==p and g.flight_input.enabled,"exit replay safely")
	check(profile.pad_vibration,"no vibration toggle from chords")

func touch_switch():
	var deck=g.touch_deck
	deck._process(.01)
	check(not deck.visible and deck._mode.is_empty(),"pad hides touch targets")
	# parse_input_event expects window pixels. The touch controls are in
	# logical canvas coordinates even for an 800 x 450 test window.
	var pixels:Transform2D=root.get_final_transform()
	var finger:=InputEventScreenTouch.new()
	finger.index=1
	finger.pressed=true
	finger.position=pixels*Vector2(640.,347.)
	send(finger)
	check(profile.touch_hint and deck.visible and deck._mode=="flight","first touch restores deck")
	finger=finger.duplicate()
	finger.pressed=false
	send(finger)
	var stick:=InputEventScreenTouch.new()
	stick.index=1
	stick.pressed=true
	stick.position=pixels*deck._main.stick.get_center()
	send(stick)
	var drag:=InputEventScreenDrag.new()
	drag.index=1
	drag.relative=pixels.basis_xform(Vector2(52.,-13.))
	drag.position=stick.position+drag.relative
	send(drag)
	var touch:Vector4=g.input_vector()
	check(touch.x>.3 and touch.y>.05,"touch stick reaches pilot "+str([touch,deck._paths,deck._mode,stick.position,deck._main.stick,deck._base]))
	axis(LX,-.84)
	deck._process(.01)
	check(profile.pad_hint and not deck.visible and deck._paths.is_empty() and g.input_vector().x<-.45,"pad takes over without stale fingers")
	stick=stick.duplicate()
	stick.pressed=false
	send(stick)
	center()
	check(g.input_vector()==Vector4.ZERO,"late touch release is harmless")

func interruptions():
	var pad=g.controller
	axis(LX,.83)
	var motion:=InputEventMouseMotion.new()
	motion.relative=Vector2(1,0)
	send(motion)
	check(profile.pad_hint and g.input_vector().x>.45,"ignore mouse jitter")
	motion=InputEventMouseMotion.new()
	motion.relative=Vector2(-30.,0.)
	send(motion)
	check(not profile.pad_hint and pad.device==-1 and g.input_vector().x<0.,"mouse takes over")
	axis(LX,.95)
	check(not profile.pad_hint,"held axis cannot steal focus")
	axis(LX,0.)
	axis(RT,.83)
	check(pad.device==P and g.input_vector().x==0.,"real deflection clears mouse steering")
	axis(LX,.92,OTHER)
	check(pad.device==OTHER and g.input_vector().x>.7 and g.input_vector().w==0.,"one flight owner at a time")
	Input.joy_connection_changed.emit(P,false)
	check(not g.paused and pad.device==OTHER,"inactive unplug ignored")
	center(P)
	press(Y,true,OTHER)
	frames(5)
	Input.joy_connection_changed.emit(OTHER,false)
	check(g.paused and g.overlay.visible and not profile.pad_hint and pad.device<0,"active disconnect pauses")
	check(g.input_vector()==Vector4.ZERO and not pad.retrying and pad.tone==0.,"clear disconnected input")
	press(Y,false,OTHER)
	center(OTHER)
	Input.joy_connection_changed.emit(P,true)
	check(g.paused,"reconnection requires explicit resume")
	axis(LX,.76)
	axis(RT,.89)
	axis(LT,.42)
	axis(RX,.75)
	tap(MENU)
	check(not g.paused and g.input_vector()==Vector4.ZERO and pad.look()==Vector2.ZERO and pad.brake()==0.,"all axes guarded after resume")
	center()
	axis(LX,.8)
	check(g.input_vector().x>.45,"resume after neutral")
	center()
	press(BACK,true)
	frames(10)
	profile._activity(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	profile._activity(Node.NOTIFICATION_APPLICATION_PAUSED)
	press(BACK,false)
	tap(A)
	profile._activity(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	check(profile.interrupted and g.paused and not pad.modifier,"focus cannot override suspension")
	profile._activity(Node.NOTIFICATION_APPLICATION_RESUMED)
	check(not profile.interrupted and g.paused and not g.flight_input.enabled,"foreground keeps pause")
	tap(A)
	check(not g.paused and g.flight_input.enabled,"resume with A")
	tap(BACK)
	check(not profile.pad_vibration,"lost release does not eat next tap")
	tap(BACK)

func missions():
	var free:="res://FreeFlight.tscn"
	for op in [-1,8]:
		g.release_scene()
		profile.operation=op
		profile.free_variant=0
		profile.manual=true
		profile.quick_start=true
		change_scene_to_file(free)
		if not await scene(free):return
		frames(12)
		if op<0:
			var prev:int=g.run.target
			tap(RB)
			check(g.run.target!=prev and g.pilot.skills.active<0,"RB changes landmark")
		else:
			var first=g.operation.camera.sites[0].pos
			tap(RB)
			check(g.operation.camera.sites[0].pos!=first,"recon changes target")
			tap(R3)
			check(g.pilot.skills.active<0 and g.operation.camera.site==0,"R3 cannot fake a photo out of range")
		chord(LB)
		check(g.pilot.skills.active==0 and g.pilot.computer.enabled,"context ability 1")
		chord(RB)
		check(g.pilot.skills.active==1,"context ability 2")

## No synthetic rewards, pilot transforms or direct physics commands. Fix
## only the random seed and the isolated save's unlocks. The fifth stop
## must grant its station bonus through the actual card and service panels.
func endurance():
	profile.career_records[0].mask=profile.MEDAL_FINISH
	profile.owned=[true,true,true]
	profile.quick_start=true
	tap(RB)
	tap(A)
	if not await scene("res://Career.tscn"):return
	var loadout=g.run.build
	var draft=g.overlay.draft
	loadout.route_seed=19
	loadout.rng.seed=99
	var bank:int=profile.credits
	var km:=0.
	var earned:=0
	for leg in 5:
		if not check(g.stage.leg==leg and not g.supply and g.flight_input.enabled and not g.transition,"ready leg "+str(leg+1)):return
		if leg==3:check(g.stage.event==loadout.ELITE,"elite leg")
		if leg==4:check(g.stage.event==loadout.STATION,"supply station")
		axis(RT,.7312)
		for i in 1900:
			# Standard cruise, plus short boosts on the time trial.
			if leg==1 and g.airfield.enroute and i%110 in [0,42]:
				axis(RT,1. if i%110==0 else .7312)
			g._process(.1)
			if g.pilot.failed or g.pilot.victory:break
		center()
		var p=g.pilot
		km+=g.stage.length*.001
		print("PAD LEG ",leg+1," frame=",g.airframe," time=",snappedf(p.clock,.01)," gates=",p.passed,"/",g.stage.gate_count," distance=",p.d," result=",p.victory," ",g.airfield.failure)
		if not check(p.victory and not p.failed and g.report.is_empty(),"reached supply without early settlement"):return
		press(A,true)
		if not check(g.supply and draft.visible and draft.phase==draft.OFFERS and loadout.picks==earned,"gate opens offers only"):return
		await process_frame
		press(A,false)
		check(profile.credits==bank and loadout.banked==leg+1,"leg banked only in run")
		if leg==0:
			tap(RIGHT)
			tap(Y)
			var kept:String=loadout.offers[1]
			tap(X)
			check(loadout.locked==1 and loadout.offers[1]==kept and draft.aim==1,"lock and reroll first offer")
			tap(Y)
			press(Y,true)
			profile._activity(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
			press(Y,false)
			profile._activity(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
			tap(Y)
			check(loadout.locked==-1,"release outside the window cannot jam lock")
			Input.joy_connection_changed.emit(P,false)
			check(g.supply and loadout.picks==0,"unplug in supply does not choose a card")
			Input.joy_connection_changed.emit(P,true)
			tap(RB)
			check(draft.phase==draft.CHART,"enter build after reconnect")
			tap(B)
			check(draft.phase==draft.OFFERS and draft.aim==1,"back to previous card")
		var picks:int=loadout.remaining
		if leg==4:check(picks==2,"station bonus granted")
		for choice in picks:
			if not check(draft.phase==draft.OFFERS and draft.can_choose(),"card available"):return
			tap(A)
			earned+=1
			check(loadout.picks==earned,"accept exactly one perk")
			if draft.phase in [draft.PRESS,draft.FUSION]:tap(A)
		if not check(draft.phase==draft.SERVICE and draft.controls.deploy.has_focus(),"ready for dispatch"):return
		if leg==4:
			tap(B)
			check(draft.service.confirm and not g.result_shown,"return confirmation")
			Input.joy_connection_changed.emit(P,false)
			Input.joy_connection_changed.emit(P,true)
			tap(B)
			check(draft.service.confirm and not g.result_shown,"after disconnect, return still needs fresh confirmation")
			tap(A)
			break
		tap(RIGHT)
		var expected: int=(leg+1)%3
		check(loadout.bay.selection==expected,"rotate to next unlocked airframe")
		var old_parts:int=loadout.parts
		if loadout.bay.tanks[expected]<.88 and old_parts>0:tap(X)
		var cost:int=loadout.bay.cost()
		press(A,true)
		for i in 120:
			await process_frame
			if not g.transition:break
		check(g.input_vector().z==0.,"deploy press does not sweep the new aircraft")
		press(A,false)
		check(g.airframe==expected and loadout.bay.cost()==0 and loadout.parts==old_parts-cost,"deployed once, charged once")
		check(profile.active==0 and g.run.build==loadout and loadout.picks==earned,"loadout survives transfer, hangar unaffected")
	check(g.result_shown and g.report.get("legs",0)==5 and g.report.get("won",false),"voluntary five-leg cash out")
	check(profile.credits>bank and profile.credits==bank+g.payment,"single cash award")
	var after:int=profile.credits
	frames(20)
	check(profile.credits==after and g.report.get("relay_summary",{}).get("picks",0)==earned,"cash and acquisitions stable")
	print("PAD ENDURANCE legs=",g.report.get("legs",0)," picks=",earned," km=",snappedf(km,.01)," credits=",after-bank)

func _run():
	profile=root.get_node("Profile")
	if not profile.isolated or not OS.get_cmdline_user_args().has("--career-sim") or DisplayServer.get_name()!="headless" or P in Input.get_connected_joypads() or OTHER in Input.get_connected_joypads():
		quit(2)
		return
	bench()
	profile.still=true
	profile.graphics=0
	profile.muted=true
	profile.manual=true
	profile.quick_start=false
	profile.interface_language=1
	profile.apply_language()
	var home:="res://menu/Menu.tscn"
	var career:="res://Career.tscn"
	change_scene_to_file(home)
	if not await scene(home):return finish()
	if OS.get_cmdline_user_args().has("--pad-endurance"):
		await endurance()
		return finish()
	tap(RB)
	check(g.page=="routes" and g.board.selected==9 and g.buttons.fly.disabled,"home relay lock")
	tap(B)
	tap(LB)
	check(g.board.selected==0 and not g.buttons.fly.disabled,"home campaign shortcut")
	tap(A)
	if not await scene(career):return finish()
	controls()
	if profile.touch_ui:touch_switch()
	cockpit()
	interruptions()
	tap(MENU)
	tap(UP)
	if not check(g.overlay.buttons.home.has_focus(),"home selected from pause"):return finish()
	tap(A)
	if not await scene(home):return finish()
	# The route suite earns this medal by flying all nine routes. Only the
	# mixed-device test seeds it to avoid duplicating two whole playthroughs.
	profile.career_records[0].mask=profile.MEDAL_FINISH
	profile.quick_start=true
	tap(RB)
	check(g.board.selected==9 and not g.buttons.fly.disabled,"home unlocked relay preview")
	tap(A)
	if not await scene(career):return finish()
	check(g.stage.relay and g.flight_input.enabled and g.airfield.expedite,"relay starts from home")
	# Relay quick launch is an accelerated takeoff, not a teleport.
	for i in 450:
		frames()
		if g.airfield.enroute or g.pilot.failed:break
	check(g.airfield.enroute and not g.pilot.failed,"relay departure crosses the line")
	tap(RB)
	check(g.pilot.skills.active==0,"relay skills")
	await missions()
	finish()

func finish():
	print("PAD INTEGRATION ",checks," checks, ",failed," failures, samples=",samples," events=",sent)
	if is_instance_valid(g) and g.has_method("close_player"):g.close_player(1 if failed else 0)
	else:quit(1 if failed else 0)
