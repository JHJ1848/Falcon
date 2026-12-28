extends SceneTree
## godot --headless --path game --resolution 1280x720 --script ../tools/flight/verify_relay.gd -- --career-sim
## Uses the real Career scene; all overrides and stage unlocks are isolated.
var profile
var data
var builds
var passed:=0
var failed:=0

func _initialize():
	call_deferred("_test")

func check(value:bool,caption:String):
	if value:passed+=1
	else:
		failed+=1
		printerr("FAIL ",caption)

func _test():
	profile=root.get_node("Profile")
	if not profile.isolated or not OS.get_cmdline_user_args().has("--career-sim"):
		printerr("Requires --career-sim")
		quit(2)
		return
	data=load("res://career/relay/catalog.gd")
	builds=load("res://career/relay/loadout.gd")
	_deck()
	_settlement()
	profile._reset_defaults()
	profile.career_records[0].mask=1
	profile.stage_id=profile.RELAY_ID
	profile.owned=[true,true,true]
	profile.quick_start=true
	profile.manual=true
	profile.assist=true
	profile.graphics=0
	profile.still=false
	var credits:int=profile.credits
	change_scene_to_file("res://Career.tscn")
	await scene_changed
	var g=current_scene
	g.set_process(false)
	var initial:Array=profile.levels.duplicate(true)
	var software:Array=profile.software.duplicate(true)
	check(g.stage.relay and g.relay_drive!=null and g.run.build.banked==0,"route 9 launch")
	check(g.relay_fx.voices.size()==7 and g.relay_fx.SAMPLES.size()==17,"pooled one-shot audio")
	await _supply(g)
	check(profile.credits==credits,"no permanent payment between legs")
	var b=g.run.build
	var expected:int=g.run.legs
	g.action("pause")
	g.action("finish")
	check(g.report.legs==expected and g.result_shown and g.report.reward>0,"return to debrief")
	check(g.report.relay_summary.links==1 and g.report.relay_summary.picks==2,"build delivered to debrief")
	check(profile.record_for(9).distance==g.run.distance_done and profile.record_for(9).score==g.run.score,"personal best")
	g.overlay.buttons.build.pressed.emit()
	g.overlay.draft._action("back")
	g.action("finish")
	g._keep_relay()
	check(profile.credits==credits+g.report.reward,"return exactly once")
	g.action("retry")
	check(g.run.build!=b and g.run.build.levels.is_empty() and g.run.build.parts==2 and g.relay_drive.wind==0.,"new run")
	check(g.jets.relay_span==1. and g.prop_sound.relay_pitch==1. and not g.relay_fx.shell.visible,"factory jet restored")
	if "--long" in OS.get_cmdline_user_args():
		_long(g)
		g.reset(false)
	_interfaces(g)
	await _effects(g)
	check(profile.levels==initial and profile.software==software,"permanent equipment unchanged")
	g.reset(true)
	check(g.demo and not g.relay_drive and g.run.build==null,"demo isolated")
	g.reset(false)
	g._change_course(g._new_route(0,false),"",false)
	check(not g.stage.relay and g.run.build==null and g.relay_drive==null and not g.pilot.relay_drive_installed,"career unchanged")
	check(g.pilot.skills.spare==0 and g.run.multiplier==1. and g.jets.relay_vector==0. and g.relay_foil==0.,"no residual buffs")
	print("RELAY CHECKS  ",passed," passed  ",failed," failed")
	g.close_player(0 if failed==0 else 1)

func _deck():
	var p={"clock":10.,"passed":10,"perfect":10,"victory":true}
	var r={"segment_collected":15,"relay_hits":10}
	var a=builds.new(71)
	var b=builds.new(71)
	check(data.CARDS.size()==42 and data.RECIPES.size()==6,"complete catalogue")
	var tiles:={}
	for key:String in data.CARDS:
		var row:Array=data.CARDS[key]
		var tile:int=row[data.ART]
		check(tile>=0 and tile<42 and not tiles.has(tile) and data.value(key,1)!=0. and data.maximum(key)>0,key+" distinct art and value")
		tiles[tile]=true
	var stage=a.stage_for(0)
	check(a.arrive(stage,p,r) and b.arrive(stage,p,r) and a.offers==b.offers,"seeded draw")
	check(not a.arrive(stage,p,r) and not a.pin(3) and a.choose(3).is_empty(),"atomic stop")
	var first=a.offers[0]
	check(a.pin(0) and a.reroll() and a.offers[0]==first and a.roll_cost()==3,"pin persists, cost escalates")
	check(a.stage_for(6)==b.stage_for(6),"route independent of rerolls")
	check(a.bet() and not a.can_roll() and not a.reroll() and a.bet() and a.bet(),"reserved stake")
	a.choose(0)
	check(not a.opened and a.level(first)==1 and a.contract and a.parts==0 and a.choose(0).is_empty(),"one choice only")
	check(a.arrive(a.next_stage,p,r) and a.successes==1 and a.parts==9 and a.floor_grade==4,"winning wager")
	check(data.tier(a.offers[0],a.level(a.offers[0])+1)>=4,"premium guarantee")
	var wallet:int=a.parts
	a.choose(-1)
	check(a.parts==wallet+builds.SALVAGE and a.picks==1,"salvage closes draft")
	b.bet()
	b.choose(0)
	p.clock=99.
	b.arrive(b.next_stage,p,r)
	check(not b.won_task and b.parts==3 and b.successes==0,"missed sprint loses stake only")
	p.clock=10.
	b.levels={"vector":1,"tank":1}
	b.offers.assign(["thrust","delay","low"])
	var change=b.choose(0)
	check(change.evolved==["ramjet"] and b.has("vector") and b.has("tank"),"combined evolution")
	b.levels={"tank":2,"thrust":1}
	b.arrive(b.next_stage,p,r)
	b.offers[0]="copy"
	var target=b.copies()
	var copy=b.choose(0)
	check(copy.copy==target and b.level(target)==3 and data.tier(target,3)==data.tier(target,1)+1,"replication and breakthrough")
	var special=builds.new(2)
	special.levels={"reserve":1,"risk":1,"redline":1}
	check(not special.can_evolve("eclipse"),"black project initially closed")
	special.elites=1
	check(special.can_evolve("eclipse"),"black project open after elite")
	var chest:={}
	for seed_value in 3:
		var lost=builds.new(172+seed_value)
		var spec=lost.stage_for(0)
		spec.event=builds.CACHE
		spec.seed=seed_value
		lost.arrive(spec,p,r)
		chest[lost.cache_drop]=true
	check(chest.size()==3,"three black box outcomes")
	var full=builds.new(19)
	var valid:=true
	for n in 130:
		var spec=full.stage_for(n)
		valid=valid and spec.region==n%3 and full.arrive(spec,p,r)
		if not valid:break
		if n==4:check(full.remaining==2 and full.free_rolls>0,"station bonus pick")
		if n%2==0 and full.can_roll():
			var prev:int=full.parts
			var cost:int=full.roll_cost()
			full.pin(1)
			valid=valid and full.reroll() and prev-full.parts==cost
		var n_drafts:=0
		while full.opened and n_drafts<3:
			n_drafts+=1
			var ids:Array=full.offers
			if ids.size()!=3 or ids[0]==ids[1] or ids[0]==ids[2] or ids[1]==ids[2]:
				valid=false
				break
			var next_id:String=ids[0]
			if full.choose(0).is_empty() or full.level(next_id)>data.maximum(next_id):valid=false
		if not valid:break
	check(valid and full.evolutions.size()==6 and full.banked==130,"long run, distinct offers, no pool exhaustion")
	check(full._pool().size()<=3 and not full.can_roll() and full.levels.size()==32,"supply-only endgame")

func _settlement():
	profile.career_records[0].mask=1
	var spec=builds.new(404).stage_for(0)
	var cfg={"run_id":"relay:credit","won":true,"distance":5200.,"legs":1,"relay_summary":{"bonus_pct":20}}
	var got=profile.settle(spec,cfg)
	check(got.reward==2779 and got.relay_credit==463,"safe return credit contract")
	check(profile.settle(spec,cfg).reward==0,"duplicate settlement refused")
	var loss=profile.settle(spec,{"run_id":"relay:loss","won":false,"distance":5200.,"legs":1,"relay_summary":{"bonus_pct":20}})
	check(loss.reward==2316 and loss.get("relay_credit",0)==0,"loss forfeits safe-return bonus")
	var cap=profile.settle(spec,{"run_id":"relay:cap","won":true,"distance":45000.,"legs":7,"dives":5,"relay_summary":{"bonus_pct":20}})
	check(cap.reward==9000 and cap.dive_reward==0 and cap.relay_credit==0,"9000 CR cap without negative bonuses")

func _key(code:int):
	for down in [true,false]:
		var e:=InputEventKey.new()
		e.keycode=code
		e.pressed=down
		root.push_input(e,true)

func _click(button:Button,mouse:=MOUSE_BUTTON_LEFT):
	var point:=button.get_global_rect().get_center()
	var move:=InputEventMouseMotion.new()
	move.position=point
	root.push_input(move,true)
	for down in [true,false]:
		var e:=InputEventMouseButton.new()
		e.position=point
		e.pressed=down
		e.button_index=mouse
		root.push_input(e,true)

func _transition(g):
	for i in (10 if DisplayServer.get_name()=="headless" else 480):
		await process_frame
		if not g.transition:break
	check(not g.transition and not g.supply and not g.overlay.visible,"departure closes terminal")

func _launch(g):
	var a=g.airfield
	check(a.phase==a.Phase.HOLD and g.pilot.speed==0. and a.gear==1. and not a.enroute,"physical start on deck")
	var seen:={}
	for step in 4200:
		if a.enroute or g.pilot.failed:break
		seen[a.phase]=true
		if g.pilot.clock!=0.:break
		g._simulate(Vector4.ZERO if a.expedite else Vector4(0.,float(a.vr),0.,1.))
	# An unattended test leg explicitly selects autothrottle after rotation.
	g.pilot.throttle_trim=-1.
	check(seen.has(a.Phase.ROLL) and seen.has(a.Phase.CLIMB) and a.enroute and g.pilot.clock==0. and not g.pilot.failed,"real departure before scoring")

func _supply(g):
	var b=g.run.build
	var d=g.overlay.draft
	b.route_seed=19
	b.rng.seed=99
	_key(KEY_B)
	check(g.paused and d.source=="flight" and d.visible,"B opens build in flight")
	_key(KEY_B)
	check(not g.paused and not d.visible,"B resumes flight directly")
	_launch(g)
	for n in 12000:
		if g.pilot.failed or g.pilot.victory:break
		g._simulate(Vector4.ZERO)
	check(g.pilot.victory and g.pilot.passed>=2,"real route and gate scoring")
	g._finish_leg_once()
	g._finish_leg_once()
	g._show_result()
	await process_frame
	check(b.banked==1 and g.run.legs==1 and d.visible and b.won_task,"one stop per leg")
	var loader=g._standby
	check(is_instance_valid(loader) and not loader.visible and loader.spec==b.next_stage,"next region prepared behind the draft")
	# Headless skips full terrain loads. Exercise the actual queue with
	# small resident assets including a pick before the next frame.
	var held:Array=loader.held
	var stub:=DisplayServer.get_name()=="headless"
	if stub:loader._load_batches(["res://career/relay/audio/hover.wav","res://career/relay/audio/appear.wav","res://career/relay/audio/lock.wav"])
	check(loader.moving and held.size()<=1,"background request budget")
	var before:float=g.pilot.clock
	var original=b.offers[1]
	_click(d.cards[1].keeper)
	_key(KEY_R)
	check(b.locked==1 and b.offers[1]==original and b.parts==2 and b.picks==0,"mouse lock then keyboard redraw")
	_key(KEY_P)
	_key(KEY_B)
	check(d.phase==d.CHART and g.supply and not g.demo and d.chart.rows.size()==24,"draft modal isolation")
	_key(KEY_TAB)
	check(d.chart.rows.size()==36,"inspect equipment")
	_key(KEY_ESCAPE)
	g._process(.05)
	check(g.pilot.clock==before and b.locked==1 and d.phase==d.OFFERS,"chart preserves stop")
	# Known offers let the test exercise input, assembly and skip regardless of balancing.
	b.offers.assign(["delay","vector","reserve"])
	d._offers(true)
	var first=d.cards[0]
	var spare=d.cards[2]
	check(first._icons[0].visible and first._icons[1].visible and spare._icons[0]._id==2*g.airframe+1 and not spare._icons[1].visible,"airframe skill preview")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--proof="):
			for i in 20:await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(arg.trim_prefix("--proof="))
	var press:=InputEventMouseButton.new()
	press.button_index=MOUSE_BUTTON_LEFT
	press.position=first.get_global_rect().get_center()
	press.pressed=true
	root.push_input(press,true)
	first.step(.45,true)
	press.pressed=false
	root.push_input(press,true)
	check(first._expanded and not b.has("delay") and d.phase==d.OFFERS,"hold for details never installs")
	b.offers.assign(["shield","vector","charge"])
	d._offers(true)
	check(d.cards[2].preview=="45%  →  100%","charge compares actual departure energy")
	_click(d.cards[1])
	check(b.has("vector") and d.phase==d.PRESS,"select by mouse")
	d.select(0)
	_key(KEY_SPACE)
	check(d.phase==d.SERVICE and not g.transition and b.bay.ready,"aircraft service after choice")
	var old_parts:int=b.parts
	_key(KEY_M)
	check(b.bay.repair and b.parts==old_parts,"service projection")
	d.service.animate(.6)
	check(d.service.indicators[b.bay.selection].y==1.,"repair indicator matches projection")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--proof="):
			for i in 5:await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(arg.trim_prefix("--proof=").get_basename()+"-service.png")
	_key(KEY_2)
	check(b.bay.cost()==0 and b.bay.selection==1,"airframe clears uncommitted order")
	_key(KEY_B)
	_key(KEY_ESCAPE)
	check(d.phase==d.SERVICE,"service survives chart")
	_key(KEY_SPACE)
	check(g._standby==null and loader.visible and loader.get_parent() is CanvasLayer,"reuse the prepared departure on a quick pick")
	await _transition(g)
	check(held.size()==3 if stub else (held.size()>10 and held.has(load(profile.AIRFRAMES[1]))),"quick pick completes the queued batches exactly once")
	if g.stage.leg!=1:return
	check(g.airframe==1 and profile.active==0 and g.relay_fx.shell.get_parent()==g.ship,"swap to KX without changing profile")
	check(is_equal_approx(g.pilot.energy,.45) and g.stage.region==1,"energy assigned on deck at basin")
	_launch(g)
	check(g.pilot.computer.relay_authority>1. and g.jets.relay_vector>0. and b.picks==1,"selection installed once")
	check(g.pilot.engine.used>0. and g.pilot.energy>=0. and g.pilot.energy<=1.,"physical basin departure")
	g.action("pause")
	g.overlay.buttons.build.pressed.emit()
	check(g.paused and d.visible and d.source=="pause","pause chart")
	_key(KEY_ESCAPE)
	g.action("resume")
	b.levels.tank=1
	var chain:int=g.run.max_chain
	for i in 13000:
		if g.pilot.failed or g.pilot.victory:break
		g._simulate(Vector4(0.,0.,0.,float(i%1320<525)))
	check(g.pilot.victory and g.pilot.perfect>0 and g.run.max_chain>=chain,"full basin leg with a loaded card and retained combo record")
	if not g.pilot.victory:return
	g._finish_leg_once()
	g._show_result()
	b.offers.assign(["thrust","delay","clock"])
	d._offers(true)
	check(d.cards[0].fusion and d.cards[0].link.contains("超燃"),"fusion preview")
	_key(KEY_1)
	d._process(.48)
	await process_frame
	check(d.phase==d.FUSION and b.has("ramjet") and b.picks==2,"automatic fusion")
	d._process(.55)
	await process_frame
	d.skip()
	d.skip()
	_key(KEY_3)
	_key(KEY_SPACE)
	await _transition(g)
	check(g.airframe==2 and profile.active==0 and b.level("vector")==1 and g.controls.size()==2,"swap to VX with one copy")
	_launch(g)
	check(g.stage.leg==2 and g.stage.region==2 and g.relay_drive.b.has("ramjet"),"hand-off to snow")
	check(g.jets.relay_span>1. and g.prop_sound.relay_pitch>1. and g.relay_fx._color_mode==3,"evolved plume and mixer")
	check(g.jets.channels[0].fire.get_shader_parameter("relay_core")==1,"secondary shock cells")
	var p=g.pilot
	for i in 15000:
		if p.failed or p.victory:break
		var thrust:=0.
		for gate in g.Course.GATES:
			if gate-p.d> -24. and gate-p.d<255.:thrust=1.
		g._simulate(Vector4(0.,0.,0.,thrust))
	check(g.stage.event==builds.CROSSWIND and g.run.relay_hits>=g.stage.goal and p.victory,"timed afterburner through crosswind gates")
	if p.victory:
		g._finish_leg_once()
		g._show_result()
		d._action("salvage")
		d.skip()
		var charge:float=b.bay.tanks[0]
		_key(KEY_1)
		_key(KEY_SPACE)
		await _transition(g)
		check(g.airframe==0 and b.bay.completed==[1,1,1] and is_equal_approx(g.pilot.engine.fuel_kg*2.,charge*b.bay.aircraft[0].fuel) and b.has("ramjet"),"return to NF with ledger, fuel and evolutions intact")
	check(g.stage.event==builds.ELITE and g.relay_drive.rings.size()==g.stage.gate_count,"elite targets")

func _long(g):
	# Exercise the longest corridor with the stock long-range airframe.
	# 53 km requires more than a minute of trace storage and 54 mask bits.
	var b=g.run.build
	b.route_seed=77
	b.bay.active=2
	g._change_course(b.stage_for(15),"",false)
	_launch(g)
	var p=g.pilot
	var maximum:=0.
	for i in 56000:
		if p.failed or p.victory:break
		var tremor:=.026*sin(.09*i)
		g._simulate(Vector4(tremor,-tremor,0.,0.))
		maximum=maxf(maximum,p.actual.distance_to(g.Course.guide(p.d)))
	print("LONG  ",g.stage.length," m  gates ",p.passed,"/",g.Course.GATES.size(),"  peak offset ",maximum," m  remaining ",p.endurance.kg," kg  d ",p.d)
	check(g.stage.length>=50000. and p.victory and not p.failed and p.endurance.kg>0.,"maximum distance, terrain, wind and reserves")
	check(g.Course.GATES.size()==54 and p.perfect>=50 and maximum<5.,"high gate mask and continuous guidance")
	check(g.relay_drive.corridor.index==7,"all seven tanker lanes crossed")

func _interfaces(g):
	var b=g.run.build
	var p=g.pilot
	var f=g.relay_drive
	var bay=b.bay
	var stock:int=bay.active
	var ids:Array=bay.aircraft[2].kit.ids.duplicate()
	var depot=load("res://fleet/depot.gd")
	for unit:String in depot.MODULES:
		var link:String=data.for_part(unit)
		check(link!="" and data.mounted(link,[unit])==unit,"interface "+unit)
	var normal:Array=b._pool()
	bay.aircraft[2].kit.ids=["gimbal","core","ferry","radar","radiator","pulse"]
	bay.active=2
	var with_kit:Array=b._pool()
	for id:String in data.INTERFACES:
		check(id not in normal and id in with_kit and b.link(id).contains("联动"),"dedicated pool "+id)
		b.levels[id]=1
	bay.active=0
	check(b.stat("divejet")==0. and b.level("divejet")==1 and b.copies()=="" and not bay.links(0,b).is_empty(),"mismatched cards sleep but retain levels")
	bay.active=2
	check(b.stat("divejet")==1. and b.copies()!="","restored after returning to matching frame")
	var bus=f.interfaces
	bus.connect_to(f)
	p.bank=.95
	bus.thrust(f,p,.54)
	p.bank=0.
	check(bus.thrust(f,p,.01)==22.,"vector exit pulse")
	p.burn_command=true
	bus.thrust(f,p,2.99)
	var heat:float=p.systems.heat
	check(bus.thrust(f,p,.02)==53. and p.systems.heat>heat,"sustained hot thrust costs heat")
	var lane=f.corridor
	var pos:Vector3=p.actual
	var d:float=p.d
	p.engine.fuel_kg=p.endurance.capacity*.25
	for i in range(11):
		p.d=lane.starts[0]+lane.SPAN*i*.1
		p.actual=lane.center(p.d)
		lane.advance(p,f)
	check(lane.fuelled==1 and lane.assisted and lane.radius>=6. and is_equal_approx(p.endurance.kg,p.endurance.capacity*.79),"guided refuel under power")
	p.burn_command=false
	p.systems.heat=.35
	p.skills.cooldown.x=10.
	f.agl=9.
	p.d=501.
	bus.recover(f,p,1.,5,4)
	var reached:float=p.endurance.kg
	check(is_equal_approx(reached,p.endurance.capacity*.83) and is_equal_approx(p.skills.cooldown.x,9.25),"crossfeed and retained heat accelerate Q")
	p.d=0.
	bus.recover(f,p,.1,5,5)
	p.d=540.
	bus.recover(f,p,.1,5,5)
	check(p.skills.spare==1 and is_equal_approx(p.endurance.kg,reached),"no free E or refuel from replay")
	bay.aircraft[2].kit.ids=ids
	bay.active=stock
	p.d=d
	p.actual=pos
	b.levels.clear()

func _effects(g):
	var b=g.run.build
	var stock=g.pilot
	var radius:float=g.run.radius
	for id:String in data.CARDS:
		if id not in data.ONCE:b.levels[id]=1
	g._change_course(b.stage_for(0),"",false)
	_launch(g)
	var p=g.pilot
	var f=g.relay_drive
	var run=g.run
	check(p._sprint==stock._sprint+12. and p._duration>stock._duration and p._loss<stock._loss,"thrust, endurance and drag")
	check(p.bank_response()<stock.bank_response() and p.roll_limit()>stock.roll_limit() and p.pitch_limit()>stock.pitch_limit(),"vectoring and handling risk")
	check(f.scanner==650. and run.radius==radius+1.25 and is_equal_approx(run.multiplier,1.25),"navigation and score mods")
	check(f.shields==2 and f.rewinds==1 and g.relay_fx.shell.visible and g.relay_foil>0.,"shield capacity and camber")
	check(p.skills.reset_time(0)<stock.skills.reset_time(0) and p.skills.spare==1,"skill hardware")
	for i in 408:g._simulate(Vector4.ZERO)
	var d:float=p.d
	var t:float=p.clock
	var mark:float=run.high_water
	var score:int=run.score
	var taken:int=run.taken.size()
	p.actual.y=g.valley.ground_y(p.actual)-1.
	g.contact.reset_hit()
	g._simulate(Vector4.ZERO)
	check(not p.failed and f.rewinds==0 and f.shields==2 and p.d<d-120. and p.clock>t,"physical collision rewinds position only")
	for n in 200:g._simulate(Vector4.ZERO)
	check(run.high_water==mark and run.score==score and run.taken.size()==taken,"replayed distance cannot farm score or beacons")
	check(f.protect(p,g.contact) and f.shields==1 and f.hit>0.,"shield intercepts")
	p.energy=.05
	check(p.skills.trigger(g.airframe,1) and f.over_until>p.clock,"eclipse ignition")
	check(not p.skills.trigger(g.airframe,1) and p.skills.spare==1,"cannot waste reserve while firing")
	var wait:float=p.skills.cooldown.y
	check(p.skills.trigger(g.airframe,0) and p.energy>.2 and p.skills.cooldown.y<wait,"Q surge reduces E wait")
	check(p.skills.trigger(g.airframe,1) and p.skills.spare==0,"extra E charge")
	p.systems.heat=.76
	p.engine.burner=1.
	f.before(p,g.STEP)
	check(p.relay_free and p.relay_speed>=100. and p.relay_cost==1.25,"overdrive, hot section and ramjet")
	var fuel:float=p.energy
	p._drive(.05,1.,.72,3.2)
	check(is_equal_approx(fuel,p.energy),"timed free boost")
	f.free_until=0.
	f.recharge=11.998
	f.before(p,g.STEP)
	check(f.shields==f.capacity,"passive shield regeneration")
	f.shields=0
	f.repair=2
	p.passed+=1
	p.events.append({"perfect":true})
	run.segment_collected+=1
	p.burn_command=false
	p.energy=.2
	p.speed-=10.
	var heat:float=p.systems.heat
	f.after(p,run,1.,10.)
	check(p.energy>=.259 and p.systems.heat<heat,"braking, dry cruise and cooling")
	check(p.skills.cooldown==Vector2.ZERO and f.shields==1 and f.gate_until>=p.clock+5. and f.free_until>p.clock,"perfect gate, repair, chrono, beacon loop")
	p.actual.y=g.valley.ground_y(p.actual)+4.
	# The previous shield test left the nose pitched up, clear of terrain.
	# A real warning requires projected flight into the ground.
	p.heading=Vector3(0.,-.18,-1.).normalized()
	f._last_probe=0.
	f.slow_ready=0.
	f.wind=6.
	p.energy=.11
	f.before(p,.25)
	check(f.slow<1. and f.agl<15.,"predict terrain strike")
	check(p.relay_speed>=14. and p.energy>.11 and p.systems.slip==Vector3.ZERO,"ground effect and turbine")
	var prev:float=p.energy
	f.after(p,run,.25,150.)
	check(p.energy>prev+.19 and f.skim_until==p.clock+4.,"low-altitude storm")
	f.shields=0
	check(f.protect(p,g.contact) and b.rescued and p.energy==1. and not f.protect(p,g.contact),"single-use rescue")
	b.supplies={"charge":true,"double":true,"field":true}
	var next=b.stage_for(1)
	g._change_course(next,"",false)
	check(g.pilot.energy==1. and g.relay_drive.free_until==6. and g.run.multiplier==2.5 and g.relay_drive.capacity==3,"three temporary benefits")
	b.supplies.clear()
	b.contract=true
	g._change_course(b.stage_for(3),"",false)
	check(is_equal_approx(g.pilot.energy,.7) and g.relay_drive.capacity==2,"single-leg expiry")
	check(is_equal_approx(g.run.multiplier,1.5625) and g.relay_drive.wind>g.stage.wind,"wager cost and reward")
	var ring:Vector3=g.relay_drive.rings[0]
	g.relay_drive._origin=ring+Vector3.BACK
	g.pilot.actual=ring+Vector3.FORWARD
	g.relay_drive._intercept(g.pilot,g.run)
	g.relay_drive._intercept(g.pilot,g.run)
	check(g.run.relay_hits==1,"projected target is single use")
	g.relay_fx.sync(.017)
	check(not g.relay_fx._rings[0].visible,"collected ring retires")
	g.pilot.d=.29*g.Course.END
	g.relay_drive.before(g.pilot,g.STEP)
	g.relay_fx.sync(.016)
	check(g.relay_drive.front>.95 and g.world.fog_density>g.relay_fx._base_density and g.relay_fx._particles.visible,"weather front follows course")
	g.pilot.systems.heat=.996
	g.relay_drive.after(g.pilot,g.run,g.STEP,0.)
	check(g.pilot.systems.thermal_lock,"excess heat limits continuous boost")
	g.pilot.systems.heat=.57
	g.pilot.systems.after(g.pilot,g.STEP)
	check(not g.pilot.systems.thermal_lock,"cooling restores boost")
	profile.still=true
	b.banked=4
	b.bay.stops=4
	b.contract=false
	g._change_course(b.stage_for(4),"",false)
	check(not g.relay_fx._particles.visible and not g.relay_fx._rings[0].visible,"weather and markers clear on handoff")
	g.pilot.victory=true
	g._finish_leg_once()
	g._show_result()
	var draft=g.overlay.draft
	check(b.remaining==2 and draft.cards[0].intro==1.,"reduced motion and free station draw")
	var count:int=b.picks
	_key(KEY_RIGHT)
	_key(KEY_ENTER)
	draft.skip()
	check(b.picks==count+1 and b.opened and draft.can_choose() and b.remaining==1,"one pick remains at station")
	_key(KEY_X)
	draft.skip()
	_key(KEY_SPACE)
	await _transition(g)
	check(g.stage.leg==5 and b.picks==count+1,"station salvage consumes remaining picks")
	await process_frame
	g.pilot.victory=true
	g._finish_leg_once()
	g._show_result()
	var standby=g._standby
	if DisplayServer.get_name()=="headless":standby._load_batches(["res://career/relay/audio/hover.wav","res://career/relay/audio/appear.wav"])
	var pending:Array=standby.held
	g.action("finish")
	for i in 8:
		await process_frame
		if not is_instance_valid(standby):break
	check(g._standby==null and not is_instance_valid(standby) and pending.is_empty() and g.result_shown,"return clears unused next region")
