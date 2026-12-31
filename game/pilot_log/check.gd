extends SceneTree
# Run only under --headless --script res://pilot_log/check.gd -- --career-sim.
# The optional --pilot-ui pass exercises menu actions with no visible window.
var p
var failed:=false
var path:String

func _initialize():
	call_deferred("_run")

func _expect(ok:bool,what:String):
	if not ok:
		push_error("Pilot check failed / "+what)
		failed=true

func _run():
	p=root.get_node("Profile")
	if not p.isolated or not OS.get_cmdline_user_args().has("--career-sim"):
		quit(2)
		return
	path="user://pilot-check-%d-%d.cfg"%[OS.get_process_id(),Time.get_ticks_usec()]
	_legacy()
	_rewards()
	_calibration()
	_round_trip()
	_malformed()
	if OS.get_cmdline_user_args().has("--pilot-ui"):
		await _menu()
	for suffix in ["",".bak",".pending"]:
		var file:=ProjectSettings.globalize_path(path+suffix)
		if FileAccess.file_exists(file):DirAccess.remove_absolute(file)
	if not failed:print("PILOT_LOG_OK")
	quit(1 if failed else 0)

func _legacy():
	p.restore("")
	_expect(p.logbook.rank()==1 and p.operation==-1 and not p.quick_start and not p.advanced and p.dynamic_weather,"defaults")
	_expect(not p.equip_style(2,8) and not p.equip_map(4,1) and not p.equip_paint(7),"rank gates")
	var cfg:=ConfigFile.new()
	cfg.set_value("pilot","credits",12000)
	cfg.set_value("pilot","survey",[3,0,0])
	cfg.set_value("pilot","paint",[1,0,0])
	cfg.set_value("career","record_0",{"mask":7,"time":61.8,"runs":1})
	cfg.set_value("NF-01","runs",1)
	cfg.set_value("NF-01","parts",[3,2,1,1,1,1,3,1])
	cfg.set_value("NF-01","software",[2,1,1,0])
	_expect(cfg.save(path)==OK,"legacy fixture")
	p.restore(path)
	_expect(p.paint[0]==1 and p.stars()==3 and p.credits==12000 and p.levels[0][0]==3 and p.software[0][1]==1,"legacy equipment")
	_expect(p.logbook.xp==345 and p.logbook.history.is_empty(),"migrate only known totals")
	_expect(p.update_ghost(0,54.) and not p.update_ghost(0,54.) and not p.update_ghost(1,33.),"ghost record only")
	_expect(p.save_to(path),"profile commit")
	p.restore(path)
	_expect(p.logbook.xp==345 and p.record_for(0).time==54.,"migration once")

func _rewards():
	_expect(p.visit(0,2)==450 and p.visit(0,2)==0,"standard discovery")
	_expect(p.discover_site(2,1)==650 and p.discover_site(2,1)==0 and p.logbook.discovered(2,1),"hidden site once")
	_expect(p.event_result("storm",2,5,false,300).reward==0,"event failure")
	_expect(p.event_result("storm",2,5,true,300).duplicate,"event replay token")
	_expect(p.event_result("storm2",2,5,true,400).reward==450,"event first win")
	_expect(p.event_result("storm3",2,5,true,230).reward==150 and p.logbook.event(5).best==400,"event repeat")
	_expect(p.event_result("bad",0,3,true,9999).reward==0,"region check")
	var bounty:int=p.logbook.bounty(1)
	var cash:int=p.credits
	var a:Dictionary=p.settle_operation(1,"canyon",true,4100,62.,3890.,1)
	_expect(a.reward==bounty+164 and a.first and a.best and p.credits==cash+a.reward,"operation earnings")
	_expect(p.settle_operation(1,"canyon",true,5400).duplicate and p.record_landing("canyon",1,3000.,120.).duplicate,"one payout")
	_expect(p.settle_operation(1,"fail",false,7200).reward==0 and p.logbook.operation(1).best==4100,"only wins count as best")
	_expect(p.settle_operation(1,"faster",true,5300).best and p.logbook.operation(1).attempts==3,"operation best")
	_expect(p.runs[0]==3,"wins progress airframes")
	_expect(p.record_landing("short",1,100.,20.).reward==0 and p.record_landing("safe",1,5000.,52.,true).reward==350,"return threshold")
	_expect(p.logbook.clean_landings==1 and p.logbook.fleet[0].distance==8890.,"flight stats")
	var stats:={"run_id":"route","won":true,"seconds":45.,"distance":6100.,"score":6000}
	var stage:={"id":0,"quota":3,"par":47.,"length":6100.}
	_expect(p.settle(stage,stats).xp==115 and p.settle(stage,stats).xp==0,"career payment once")
	_expect(p.settle_operation(1,"route",true,8000).duplicate,"mixed mode replay")
	for i in 24:p.settle_operation(i%7,"test-%d"%i,true,7900+i,45.,6100.,i%3)
	_expect(p.logbook.history.size()==16 and p.logbook.wins(false,true)==7,"history and distinct wins")

func _calibration():
	p.logbook.award(8000)
	var pilot=load("res://career/free/pilot.gd")
	var normal=pilot.new()
	p.configure(normal)
	normal.setup({"free":true},p.levels[0])
	var cash:int=p.credits
	_expect(p.equip_map(0,1) and p.equip_map(0,0) and p.equip_map(0,1) and cash-p.credits==1250,"permanent license")
	_expect(p.equip_map(1,2) and p.equip_map(2,2) and p.equip_map(3,2) and p.equip_map(4,1),"fit package")
	var test=pilot.new()
	p.configure(test)
	var wet:float=test.engine.data.tsfc_wet
	p.configure(test)
	_expect(is_equal_approx(test.engine.data.tsfc_wet,wet),"reconfigure without compounding")
	test.setup({"free":true},p.levels[0])
	_expect(is_equal_approx(test._sprint-normal._sprint,12.) and is_equal_approx(test._duration-normal._duration,-.6),"speed and endurance")
	_expect(is_equal_approx(test._clean_stall-normal._clean_stall,-5.) and test.roll_limit()<normal.roll_limit(),"approach map")
	_expect(test.engine.data.tsfc_wet>normal.engine.data.tsfc_wet and test.computer.recharge>normal.computer.recharge,"engine and recovery")
	_expect(test.skills.trigger(0,0) and is_equal_approx(test.skills.remaining,3.2*.88) and is_equal_approx(test.skills.cooldown.x,9.*.9*.82),"Q quick reset")
	_expect(test.skills.trigger(0,1) and is_equal_approx(test.skills.remaining,2.8*1.25) and is_equal_approx(test.skills.cooldown.y,11.*.9*1.12),"E overdrive")
	_expect(p.equip_style(0,4) and p.equip_style(1,2) and p.equip_style(2,86) and p.equip_paint(7),"unlocked styles")
	for frame in range(1,3):
		p.owned[frame]=true
		p.active=frame
		_expect(p.logbook.fleet[frame].maps==p.Logbook.Tune.STOCK and p.paint[frame]==0,"per-frame maps")
		_expect(p.equip_map(0,2) and p.equip_map(2,1) and p.equip_map(3,1),"alternate frame maps")
		var other=pilot.new()
		p.configure(other)
		other.setup({"free":true},p.levels[frame])
		var stock_sprint:float=[209.,221.,205.][frame]
		_expect(is_equal_approx(other._sprint,stock_sprint-11.),"engine and fuel map costs stack once")
		_expect(other.skills.trigger(frame,0) and is_equal_approx(other.skills.remaining,other.skills.KIT[2*frame].duration*1.25),"airframe-specific skill")
		_expect(other.engine.data.tsfc_dry<other.engine.SPEC.data.tsfc_dry,"lean cruise")
	p.active=0
	_expect(not p.equip_style(2,100) and not p.equip_map(3,4) and p.logbook.serial(1)==-1,"range and per-plane independence")
	var finish=load("res://career/aircraft_finish.gd")
	for code in [0,10,23,45,67,89,99]:
		_expect(finish._serial(0,code) is ImageTexture,"number %02d"%code)
	_expect(finish._serial(1,86)==finish._serial(0,86),"serial texture cache")
	var material:=ShaderMaterial.new()
	material.shader=load("res://exhaust.gdshader")
	p.logbook.apply_plume(material,0)
	_expect(material.get_shader_parameter("plume_color")==p.logbook.COLORS[4],"exhaust color")

func _round_trip():
	p.operation=3
	p.advanced=true
	p.quick_start=true
	p.cockpit_mode=1
	p.hold_pitch=true
	p.speed_lens=false
	p.dynamic_weather=false
	var xp:int=p.logbook.xp
	var cash:int=p.credits
	_expect(p.save_to(path),"save")
	p.restore(path)
	_expect(p.operation==-1 and p.advanced and p.quick_start and not p.dynamic_weather,"temporary operation and flight preferences")
	_expect(p.cockpit_mode==1 and p.hold_pitch and not p.speed_lens,"cockpit and controls round-trip")
	_expect(p.settle_operation(1,"faster",true,10000).duplicate and p.logbook.xp==xp and p.credits==cash,"replay after restart")
	_expect(p.logbook.serial(0)==86 and p.paint[0]==7 and p.logbook.map_price(0,0,1)==0 and p.logbook.fleet[0].panel==2,"persistence")
	_expect(p.logbook.event(5).wins==2 and p.logbook.discovered(2,1) and p.logbook.history.size()==16,"event archive")

func _malformed():
	var cfg:=ConfigFile.new()
	cfg.set_value("pilot","credits",300)
	cfg.set_value("pilot","cockpit_mode",-19)
	cfg.set_value("logbook","airframe_0",{"licenses":[-1,7],"maps":[2,2],"serial":876,"flame":100,"panel":"?"})
	cfg.set_value("logbook","history",[{"frame":-1},"bad"])
	cfg.set_value("logbook","xp",-10)
	cfg.set_value("logbook","operations",[{"attempts":-5,"wins":9999,"best":9999}])
	_expect(cfg.save(path)==OK,"invalid fixture")
	p.restore(path)
	_expect(p.cockpit_mode==0,"invalid display mode")
	_expect(p.logbook.rank()==1 and p.logbook.serial(0)==-1 and p.logbook.fleet[0].maps[0]==0 and p.logbook.history.is_empty(),"sanitize")
	_expect(p.logbook.operation(0).best==0 and not p.equip_map(0,1) and p.credits==300,"invalid stats and missing funds")

func _menu():
	var desk=load("res://pilot_log/desk.gd")
	_expect(desk!=null and desk.can_instantiate(),"pilot menu scripts")
	if not desk or not desk.can_instantiate():return
	var menu=load("res://menu/Menu.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	menu.act("pilot")
	var board=menu.board
	_expect(menu.page=="pilot" and board!=null,"pilot entry")
	if not board:return
	menu.act("ledger1")
	menu.act("ledger2")
	_expect(board.ledger==2,"operation and event reports")
	board.cycle(1)
	board.cycle(1)
	menu.act("rack0")
	menu.act("map1")
	_expect(menu.buttons.fit.disabled,"upgrade gate")
	p.credits=30000
	p.logbook.award(10000)
	menu.act("map1")
	menu.act("fit")
	_expect(p.logbook.fleet[0].maps[0]==1,"buy through UI")
	board.cycle(1)
	menu.act("sample2")
	menu.act("install")
	await process_frame
	menu.act("style1")
	menu.act("sample3")
	menu.act("install")
	await process_frame
	menu.act("style2")
	menu.act("tens+")
	menu.act("install")
	await process_frame
	_expect(p.logbook.fleet[0].flame==2 and p.logbook.fleet[0].panel==3 and p.logbook.serial(0)==11,"customize through UI")
	menu.act("back")
	_expect(menu.page=="home","back to main menu")
	menu.show_page("liveries")
	menu.board.preview(7)
	menu.board.equip()
	_expect(p.paint[0]==7 and menu.board.rows.size()==8,"new liveries")
	menu.show_page("fleet")
	await process_frame
	menu.queue_free()
	await process_frame
