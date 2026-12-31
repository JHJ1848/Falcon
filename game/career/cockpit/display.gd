extends Control
# One continuous 5:2 display. All portals are fed by the current flight.
const Course = preload("res://course.gd")
const SURFACE=Vector2(800,320)
const Plan = preload("res://menu/hangar/aero_plan.gd")
const CYAN=Color("75d8df")
const LIME=Color("7ee59a")
# The game keeps its simulation units. Only the flight display converts them.
var aviation:=false
func _speed_value(kmh:float)->float:
	return kmh/1.852 if aviation else kmh
func _height_value(m:float)->float:
	return m/.3048 if aviation else m
func _range_label(m:float)->String:
	return ("%.2f NM"%(m/1852.)) if aviation else ("%.2f KM"%(m*.001) if m>=1000. else "%d M"%roundi(m))

var terrain_patch:ImageTexture
var _build:Image
var _scan:=0
var _building_at:=Vector2.ZERO
var _building_extent:=0.
var _source_id:=0
var _map_at:=Vector2.ZERO
var _map_extent:=0.
var _here:=Vector2.ZERO
var _fuel:=0.
var _flow:=0.
var _capacity:=0.
var _heat:=0.
var _range:=0.
var _lever:=0.
var _alpha:=0.
var _n2:=-1.
var _nozzle:=-1.
var _burn:=-1.
var _flaps:=-1.
var _controls:=Vector3.INF
var _sweep:=0.
var _frame_id:=-1
var _ribs:=PackedVector2Array()
var _hinges:=PackedVector2Array()
var _mission:=""
var _completion:=-1.
var _gs:=-1.
var _mass:=-1.
var _mode:=""
var _reheat:=false
var _elapsed:=0.
var _track_angle:=0.
var _aux:=["",""]
var _exits:=PackedVector2Array()
var CRT := Color("14262d")
var INK := Color("ddfff7")
var DIM := Color("b2d6d3")
var LINE := Color("49797e")
const GOLD = Color("ffc270")
const ALERT = Color("ff7955")
var digits := SystemFont.new()
var captions := SystemFont.new()
var speed := 0.
var agl := 0.
var vertical := 0.
var pitch := 0.
var roll := 0.
var heading := 0.
var n1 := 0.
var load_g := 0.
var next := 0
var free_title:=""
var distance := 0.
var taxi := false
var advisory := ""
var warning := false
var pips := PackedVector2Array()
var track := Vector2.INF
var base := Vector2.INF
var nav_scale := 2000.
var radar_on := false
var gear_state := ""
var mach := 0.

func set_palette(colors:Dictionary):
	INK=colors.ink
	DIM=colors.dim
	LINE=colors.line
	CRT=colors.crt
	queue_redraw()

func _init():
	set_palette(Profile.logbook.instrument_colors(Profile.active))
	digits.font_names = PackedStringArray(["Bahnschrift", "Consolas", "Segoe UI"])
	digits.font_weight = 600
	captions.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC"])
	for face in [captions,digits]:face.fallbacks=[preload("res://brand/NotoSansSC-Falcon.ttf")]
	captions.font_weight = 600
	mouse_filter = MOUSE_FILTER_IGNORE

func sample(p, clearance:float,run,body:Basis):
	speed = p.speed * 3.6
	agl = maxf(0., clearance)
	# The panel is physically mounted: use the body datum without chase-camera compensation.
	# The recorded-course pilot advances along -Z at p.speed. The free
	# integrator also includes crosswind and vertical gusts in track_velocity.
	vertical = p.track_velocity().y if p.has_method("track_velocity") else p.speed * p.heading.y / maxf(.01, -p.heading.z)
	pitch=asin(clampf(-body.z.y,-1.,1.))
	roll=-preload("res://systems/director.gd").roll_of(body,-roll)
	heading = fposmod(rad_to_deg(p.yaw), 360.)
	n1 = p.engine.n1
	_mass = p.aircraft_kg
	_n2 = p.engine.n2
	_nozzle = p.engine.actuator
	_burn = p.engine.burner
	_controls = Vector3(p.aileron, p.elevator, p.rudder) * (180. / PI)
	_sweep = .579 * p.fold if p.frame_id == 0 else 0.
	if _frame_id != p.frame_id:
		_planform(p.frame_id)
	load_g = p.gforce
	_alpha = rad_to_deg(p.alpha)
	_fuel = p.engine.fuel_kg*2.
	_flow = p.engine.flow*2.
	_heat = p.engine.temp
	_lever = p.engine.demand
	_reheat = p.engine.burner>.05
	_mode = p.engine.label
	_elapsed = p.clock
	mach = p.speed/343.
	_here = Vector2(p.actual.x,p.actual.z)
	var vel:Vector3=p.track_velocity() if p.has_method("track_velocity") else p.heading*p.speed
	_gs = Vector2(vel.x,vel.z).length()*3.6 if p.has_method("track_velocity") else -1.
	_track_angle = wrapf(atan2(vel.x,-vel.z)-p.yaw,-PI,PI) if vel.length_squared()>4. else 0.
	next = p.passed + 1 if p.passed < Course.GATES.size() else 0
	distance = maxf(0., (Course.GATES[next - 1] if next else Course.END) - p.d)
	free_title=""
	if p.navigating:
		next=0
		distance=p.destination.distance_to(p.actual)
	elif Course.stage.get("free",false) and run:
		free_title="地标  %02d"%(run.target+1) if run.target>=0 else "航程"
		distance=run.marks[run.target].pos.distance_to(p.actual) if run.target>=0 else run.traveled
	queue_redraw()

# Heading-up map. Points outside the selected range provide only a bearing
# at the rim. The moving approach fix is different from the destination.
func _offset(p,pos:Vector3)->Vector2:
	if not pos.is_finite():return Vector2.INF
	var delta:Vector3=pos-p.actual
	return Vector2(delta.x,delta.z).rotated(-p.yaw)/nav_scale

func navigation(game):
	var p=game.pilot
	var field=game.airfield
	radar_on=not game.demo and is_instance_valid(field)
	track=Vector2.INF
	pips.clear()
	_exits.clear()
	warning=false
	for slot in 2:
		_aux[slot]=""
		if game.skills_available() and (not Profile.touch_ui or Profile.pad_hint):
			var t:float=p.skills.cooldown[slot]
			var key:String=game.pad_controls.skill_cap(slot) if Profile.pad_hint and is_instance_valid(game.pad_controls) else "QE"[slot]
			_aux[slot]=key+"  "+("ON" if p.skills.active==game.airframe*2+slot else ("%.0f"%ceilf(t) if t>.0 else "RDY"))
	advisory=""
	_mission=""
	_completion=-1.
	_flaps=-1.
	if not radar_on:
		# Recorded flights have no airport avionics. They still have a
		# terrain mesh, a fuel budget and a real next gate on their route.
		base=Vector2.INF
		nav_scale=2000.
		_capacity=p.kit.get("fuel",0.)
		_range=-1.
		taxi=false
		if game.demo:
			var gate:float=Course.GATES[next-1] if next else Course.END
			track=_offset(p,Course.guide(gate))
			for i in range(p.passed,mini(p.passed+3,Course.GATES.size())):
				pips.append(_offset(p,Course.guide(Course.GATES[i])))
			if DisplayServer.get_name()!="headless":_survey(game.valley)
		return
	_flaps=field.flaps
	if game.operation and game.operation.id>=0:
		_mission=OPERATIONS[game.operation.id]
		_score=game.operation.score
		_remaining=maxf(0.,game.operation.limit-game.operation.elapsed) if game.operation.limit>0. else -1.
		_completion=game.operation.progress
	_capacity=p.endurance.capacity
	_range=p.endurance.metres
	taxi=field.on_ground()
	var config:float=field.gear
	gear_state="锁定" if config>.96 else ("收起" if config<.04 else "收放")
	advisory=p.systems.fault()
	if p.stalling:advisory="失速"
	elif p.systems.heat>.83:advisory="高温"
	elif p.endurance.alert>0:advisory=["","低油量","航程不足","燃油临界","滑翔"][p.endurance.alert]
	elif field.guidance and field.recovery.final and agl<60. and config<.96:advisory="放轮"
	warning=not advisory.is_empty()
	var focus:=Vector3.INF
	nav_scale=500. if taxi or field.guidance and field.recovery.final else 2000.
	base=_offset(p,field.landing_target())
	if field.guidance:
		focus=field.recovery.marker
		free_title="进近"
		distance=field.recovery._left
	elif not field.enroute:
		focus=Course.guide(0.)
		free_title="起点"
	elif taxi:
		free_title="停机" if p.speed<1. else "滑跑"
		distance=maxf(0.,field.position.z+field.half-p.actual.z)
	elif p.navigating:
		focus=p.destination
		free_title="终点"
		for i in range(p.passed,mini(p.passed+3,Course.GATES.size())):
			pips.append(_offset(p,Course.guide(Course.GATES[i])))
	elif game.stage.get("free",false):
		for mark in game.run.marks:pips.append(_offset(p,mark.pos))
		if game.run.target>=0:focus=game.run.marks[game.run.target].pos
		if game.expedition:
			var signal_pos:Vector3=game.expedition.encounters.nav_point()
			if signal_pos.is_finite():
				focus=signal_pos
				free_title="信标"
		if game.operation and game.operation.target.is_finite():
			focus=game.operation.target
			free_title="目标"
		if not focus.is_finite():
			focus=field.landing_target()
			free_title="基地"
	if game.operation and game.operation.wing and game.operation.wing.visible:
		pips.append(_offset(p,game.operation.wing.position))
	if focus.is_finite() and not field.guidance:distance=p.actual.distance_to(focus)
	track=_offset(p,focus)
	if game.operation and game.operation.intel and game.operation.intel.exiting:
		for exit_site in game.operation.intel.exits:_exits.append(_offset(p,exit_site))
	if DisplayServer.get_name()!="headless":_survey(game.valley)

# Incremental terrain chart. Sample the same mesh as collision. Keep the last
# image until a full replacement is ready, even while flying over tile edges.
func _survey(valley):
	if not valley or not valley.has_method("ground_y"):return
	if _source_id!=valley.get_instance_id():
		_source_id=valley.get_instance_id()
		terrain_patch=null
		_build=null
	var side:=96 if Profile.low_fx() else 192
	if not _build:
		if terrain_patch and is_equal_approx(_map_extent,nav_scale*2.1) and _map_at.distance_to(_here)<nav_scale*.4:return
		_build=Image.create(side,side,false,Image.FORMAT_RGB8)
		_building_at=_here
		_building_extent=nav_scale*2.1
		_scan=0
	var step:=_building_extent*2./side
	var end:=mini(_scan+(4 if Profile.low_fx() else 9),side)
	for j in range(_scan,end):
		var at:=_building_at+Vector2(.5-side*.5,j+.5-side*.5)*step
		var last:=0.
		for i in side:
			var h:float=valley.ground_y(Vector3(at.x,0.,at.y))
			var tint:=Color("163748") if h<.4 else Color("1d3935").lerp(Color("70533d"),clampf(h/310.,0.,1.))
			var slope:=clampf((h-last)/step,-.6,.6) if i else 0.
			if h>10. and i>0 and floori(h/50.)!=floori(last/50.):tint=tint.lightened(.095)
			_build.set_pixel(i,j,tint*(.89+.63*slope))
			at.x+=step
			last=h
	_scan=end
	if end==side:
		if terrain_patch and terrain_patch.get_width()==side:terrain_patch.update(_build)
		else:terrain_patch=ImageTexture.create_from_image(_build)
		_map_at=_building_at
		_map_extent=_building_extent
		_build=null

func _ink(x:float,y:float,w:float,text:String,pt:int,col:Color=INK,align:int=HORIZONTAL_ALIGNMENT_LEFT,cjk:=false):
	draw_set_transform_matrix(_page_transform.scaled_local(Vector2(.5,.5)))
	if cjk:L10n.draw(self,captions,Vector2(x,y)*2.,text,align,w*2.,pt*2,col)
	else:draw_string(digits,Vector2(x,y)*2.,text,align,w*2.,pt*2,col)
	draw_set_transform_matrix(_page_transform)

func _line(a:Vector2,b:Vector2,col:Color=LINE,width:=1.5):
	draw_line(a,b,col,width,true)

func _number(x:float,y:float,w:float,text:String,pt:int=18,col:Color=INK):
	_ink(x,y,w,text,pt,col,HORIZONTAL_ALIGNMENT_RIGHT)

# Public PCD references (Lockheed Martin JSF18-502, figs. 16/18):
# four quarter-width portals, a mixed layout, or two half-width portals.
# These presets and touch gestures are specific to this flight simulator.
enum { ENG, FLT, MAP, FCS, MSN }
const PAGES := ["ENG","FLT","MAP","FCS","MSN"]
const ORIGIN := [0.,200.,400.,600.,0.]
const OPERATIONS := ["LOW PASS","SLALOM","AEROBATICS","EMERGENCY","FORMATION","TIME TRIAL","SURVEY","PURSUIT","COVERT SURVEY"]
const ALERTS := {"失速":"STALL","高温":"OVERHEAT","低油量":"LOW FUEL","航程不足":"FUEL RANGE","燃油临界":"FUEL CRIT","滑翔":"GLIDE","放轮":"GEAR DOWN","左发失效":"L ENG OUT","支柱受损":"STRUT","左翼受损":"L WING","右翼受损":"R WING","液压降级":"HYDRAULICS"}
const FIXES := {"进近":"APP","着陆进近":"APP","起点":"START","停机":"PARK","滑跑":"ROLL","终点":"FINISH","信标":"BEACON","目标":"OBJ","基地":"BASE","航程":"DIST"}
var layout_index:int = 0
var pad_slot:=-1

func pad_focus(active:bool):
	var selected: int=_visible_slots()[0] if active else -1
	if pad_slot!=selected:
		pad_slot=selected
		queue_redraw()

func navigate_panel(button:int)->bool:
	var slots:=_visible_slots()
	if pad_slot not in slots:pad_slot=slots[0]
	var index:=slots.find(pad_slot)
	var wide:bool=_expanded[pad_slot/2]>=0
	var width:=400. if wide else 200.
	var left:=float(pad_slot/2*400 if wide else pad_slot*200)
	match button:
		JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT:
			var delta:=1 if button==JOY_BUTTON_DPAD_RIGHT else -1
			pad_slot=slots[posmod(index+delta,slots.size())]
		JOY_BUTTON_DPAD_UP:
			cycle_layout()
			pad_slot=_visible_slots()[0]
		JOY_BUTTON_A:
			panel_press(Vector2(left+width*.5,150.)/SURFACE)
		JOY_BUTTON_DPAD_DOWN,JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER:
			var position_x:=.08 if button==JOY_BUTTON_LEFT_SHOULDER else .92 if button==JOY_BUTTON_RIGHT_SHOULDER else .5
			panel_press(Vector2(left+width*position_x,306.)/SURFACE)
			# Keep the selected instrument under focus as it moves. The
			# opposite shoulder then undoes the swap in a single press.
			if button!=JOY_BUTTON_DPAD_DOWN:
				var step:=1 if button==JOY_BUTTON_RIGHT_SHOULDER else -1
				pad_slot=slots[posmod(index+step,slots.size())]
		_:return false
	queue_redraw()
	return true
var _order := [ENG,FLT,MAP,FCS,MSN]
# Index of the portal assigned the full half, or -1 for two smaller views.
var _expanded := [-1,-1]
var _page_transform := Transform2D.IDENTITY
var _score := 0
var _remaining := -1.

func layout_state()->Array:
	return [layout_index,_order.duplicate(),_expanded.duplicate()]

func restore_layout(state:Array):
	if state.is_empty():return
	layout_index=state[0]
	_order=state[1].duplicate()
	_expanded=state[2].duplicate()
	queue_redraw()

func cycle_layout() -> void:
	layout_index = (layout_index+1)%3
	match layout_index:
		0:
			_order=[ENG,FLT,MAP,FCS,MSN]
			_expanded=[-1,-1]
		1:
			_order=[FLT,MSN,MAP,FCS,ENG]
			_expanded=[-1,2]
		2:
			_order=[ENG,FLT,FCS,MAP,MSN]
			_expanded=[0,2]
	queue_redraw()

func _visible_slots() -> Array[int]:
	var slots:Array[int]=[]
	for half in 2:
		if _expanded[half]>=0:
			slots.append(_expanded[half])
		else:
			slots.append(half*2)
			slots.append(half*2+1)
	return slots

func panel_press(uv:Vector2) -> bool:
	if not uv.is_finite() or uv.x<0. or uv.x>1. or uv.y<0. or uv.y>1.:
		return false
	var pt:=uv*SURFACE
	if pt.y<42.:
		cycle_layout()
		return true
	var quarter:=mini(3,floori(pt.x/200.))
	var half:=quarter/2
	var wide:bool=_expanded[half]>=0
	var slot:int=_expanded[half] if wide else quarter
	var width:=400. if wide else 200.
	var local_x:=pt.x-(half*400. if wide else slot*200.)
	if pt.y>=291.:
		# The chevrons exchange neighbouring visible pages. The centre
		# tab pulls the next hidden page into the current portal.
		var other:=4
		var slots:=_visible_slots()
		if absf(local_x-width*.5)>width*.27:
			var step:=(1 if local_x>width*.5 else -1)
			other=slots[posmod(slots.find(slot)+step,slots.size())]
		else:
			for offset in range(1,PAGES.size()+1):
				var candidate:=_order.find(posmod(_order[slot]+offset,PAGES.size()))
				if candidate not in slots:
					other=candidate
					break
		var prior:int=_order[slot]
		_order[slot]=_order[other]
		_order[other]=prior
	else:
		_expanded[half]=-1 if wide else slot
		layout_index=int(_expanded[0]>=0)+int(_expanded[1]>=0)
	queue_redraw()
	return true

func _draw():
	draw_rect(Rect2(Vector2.ZERO,SURFACE),CRT.darkened(.81))
	_system_strip()
	var readouts:=_secondary_data()
	for slot in _visible_slots():
		var wide:bool=_expanded[slot/2]>=0
		var left:=float(slot/2*400 if wide else slot*200)
		var page:int=_order[slot]
		var zoom:=1.23 if wide else 1.
		# Each drawing retains its own native 200-unit frame and aspect.
		_page_transform=Transform2D(0.,Vector2.ONE*zoom,0.,Vector2(left-ORIGIN[page]*zoom,42.-42.*zoom))
		draw_set_transform_matrix(_page_transform)
		match page:
			ENG:_engine()
			FLT:_attitude()
			MAP:_chart()
			FCS:_flight_controls()
			MSN:_mission_page()
		_page_transform=Transform2D.IDENTITY
		draw_set_transform_matrix(_page_transform)
		_subportal(left,page,wide,readouts)
		if slot==pad_slot and Profile.pad_hint:
			draw_rect(Rect2(left+2.,44.,396. if wide else 196.,273.),GOLD,false,2.)
		if left>0.:_line(Vector2(left,42),Vector2(left,319),DIM,1.)
	_line(Vector2(0,42),Vector2(800,42),DIM,1.)

func _center(x:float,y:float,w:float,value:String,pt:int,col:Color=INK,cjk:=false):
	_ink(x-w*.5,y,w,value,pt,col,HORIZONTAL_ALIGNMENT_CENTER,cjk)

func _bearing()->String:
	if not track.is_finite() or track.is_zero_approx():return "---"
	return "%03d°"%posmod(roundi(heading+rad_to_deg(atan2(track.x,-track.y))),360)

func _fix()->String:
	if free_title.begins_with("地标"):return "FIX "+free_title.right(2)
	return FIXES.get(free_title,"GATE %02d"%next if next else "FINISH")

func _dist()->String:
	return _range_label(distance)

func _clock(seconds:float)->String:
	return "%02d:%02d"%[int(seconds/60.),int(seconds)%60]

func _gear()->String:
	if not radar_on:return "---"
	return "DN" if gear_state=="锁定" else ("UP" if gear_state=="收起" else "TRANS")

func _system_strip():
	draw_rect(Rect2(0,0,800,42),CRT.darkened(.65))
	for x in [122.,200.,321.,400.,477.,548.,661.,747.]:
		_line(Vector2(x,2),Vector2(x,40),LINE,1.)
	# Compact power and gear indications stay visible even on full-size maps.
	var c:=Vector2(23,21)
	draw_arc(c,15.,2.2,7.2,30,DIM,1.2,true)
	_line(c,c+Vector2.RIGHT.rotated(2.2+5.*n1)*15.,LIME,1.8)
	_center(23,36,30,"N1",9,CYAN)
	_ink(45,16,72,"%.1f %%"%(100.*n1),14,LIME)
	_ink(45,33,74,_mode,12,GOLD if _reheat else INK)
	var low:=_capacity>0. and _fuel<.18*_capacity
	_ink(129,15,67,"FUEL KG",11,CYAN)
	_ink(129,33,50,str(roundi(_fuel)),17,GOLD if low else LIME)
	if _capacity>0.:
		var ratio:=clampf(_fuel/_capacity,0.,1.)
		draw_rect(Rect2(183,6,10,29),DIM,false,1.)
		draw_rect(Rect2(185,33.-25.*ratio,6,25.*ratio),GOLD if low else LIME)
	if warning:
		draw_rect(Rect2(201,2,119,38),ALERT.darkened(.31))
		_center(261,27,117,ALERTS.get(advisory,"CAUTION"),15,Color.WHITE)
	else:
		_ink(209,15,106,"GEAR     "+_gear(),13,GOLD if gear_state=="收放" else LIME)
		_ink(209,33,106,"FLAP     %d %%"%roundi(_flaps*100.) if _flaps>=0. else "FLAP     ---",12,INK)
	_center(360,15,76,"KT" if aviation else "KM/H",11,CYAN)
	_center(360,35,76,str(roundi(_speed_value(speed))),20,LIME)
	_center(438,15,70,"AGL FT" if aviation else "AGL M",11,CYAN)
	_center(438,35,70,str(roundi(_height_value(agl))),20,LIME)
	_center(512,15,68,"HDG",11,CYAN)
	_center(512,34,68,"%03d°"%posmod(roundi(heading),360),18,LIME)
	_center(604,15,106,_fix(),12,CYAN)
	_center(604,34,106,_dist(),16,INK)
	_center(704,15,80,"MSN" if _completion>=0. else "TIME",11,CYAN)
	_center(704,34,80,"%d %%"%floori(_completion*100.) if _completion>=0. else _clock(_elapsed),16,LIME)
	# The layout key shows the current half-screen splits.
	draw_rect(Rect2(757,9,33,23),DIM,false,1.)
	for half in 2:
		var x:=757.+half*16.5
		if _expanded[half]>=0:draw_rect(Rect2(x+2.,11,12.5,19),Color(CYAN,.35))
		else:_line(Vector2(x+8.25,9),Vector2(x+8.25,32),CYAN,1.)
	_line(Vector2(773.5,9),Vector2(773.5,32),DIM,1.2)

func _engine():
	_ink(8,58,76,"ENG",13,CYAN)
	_number(82,58,109,_mode,14,GOLD if _reheat else LIME)
	# One linked engine model. Six measured channels, no invented L/R split.
	var values:=[n1*100.,_n2*100.,_heat,_lever*100.,_nozzle*100.,_burn*100.]
	for i in 6:
		var y:=78.+i*28.
		var v:float=values[i]
		var tint:=GOLD if _reheat and i>=3 else LIME
		_ink(8,y+4.,58,["N1 %","N2 %","TEMP °C","THR %","NOZ %","AB %"][i],11,CYAN)
		if v<0.:
			_number(135,y+5.,55,"---",14,DIM)
			continue
		var ratio:=clampf(v/(900. if i==2 else 100.),0.,1.)
		_line(Vector2(68,y),Vector2(133,y),LINE,1.)
		for j in 5:
			var x:=68.+16.25*j
			_line(Vector2(x,y-5.),Vector2(x,y+5.),DIM,1.)
		if ratio>.001:draw_rect(Rect2(68,y-2.,65.*ratio,4),tint)
		var tip:=Vector2(68.+ratio*65.,y-3.)
		draw_colored_polygon(PackedVector2Array([tip,tip+Vector2(-3,-5),tip+Vector2(3,-5)]),INK)
		_number(137,y+5.,54,"%.1f"%v if i<2 else str(roundi(v)),15,tint)

func _mission_page():
	_ink(8,58,185,_mission if _completion>=0. else "NAV LOG",14,CYAN)
	var rows:=[["FIX",_fix()],["BRG",_bearing()],["DIST",_dist()],["TIME",_clock(_elapsed)]]
	if _completion>=0.:
		rows.append(["SCORE",str(_score)])
		if _remaining>=0.:rows.append(["LEFT",_clock(_remaining)])
		draw_rect(Rect2(9,218,130,6),LINE)
		draw_rect(Rect2(9,218,130.*clampf(_completion,0.,1.),6),LIME)
		_number(140,227,52,"%d %%"%floori(_completion*100.),15,LIME)
	else:
		rows.append(["RNG","%.1f KM"%(_range*.001) if _range>=0. else "---"])
		rows.append(["FUEL","%d KG"%roundi(_fuel)])
	for i in rows.size():
		var y:=81.+i*23.
		_ink(9,y,66,rows[i][0],12,DIM)
		_number(72,y,117,rows[i][1],15,LIME)
		_line(Vector2(9,y+5.),Vector2(190,y+5.),LINE,1.)

func _attitude():
	_ink(207,58,48,"FLT",13,CYAN)
	_number(311,58,82,"M %.2f"%mach,14,LIME)
	var c:=Vector2(300,143)
	var r:=59.
	var down:=Vector2.DOWN.rotated(-roll)
	var right:=Vector2.RIGHT.rotated(-roll)
	var offset:=rad_to_deg(pitch)*2.42
	var horizon:=c+down*offset
	# A monochrome horizon and dashed negative pitch bars remain legible
	# in unusual attitudes without a filled civilian sky/ground sphere.
	if absf(offset)<r:
		var dx:=sqrt(maxf(0.,r*r-offset*offset))
		_line(horizon-right*dx,horizon+right*dx,LIME,1.4)
	for i in range(-17,18):
		if i==0:continue
		var h:=(rad_to_deg(pitch)-i*5.)*2.42
		if absf(h)>46.:continue
		var at:=c+down*h
		for side:float in [-1.,1.]:
			var end:=at+right*side*(20. if i%2==0 else 11.)
			if i<0:draw_dashed_line(at+right*side*4.,end,LIME,1.2,3.)
			else:_line(at+right*side*4.,end,LIME,1.2)
			if i%2==0:
				_line(end,end+down*signf(i)*3.,INK,1.)
				if absf(h)<35.:
					var label:=at+right*side*31.
					_center(label.x,label.y+3.5,19,str(absi(i*5)),10,INK)
	draw_arc(c,r,-PI*.84,-PI*.16,36,DIM,1.,true)
	for deg in [-60,-45,-30,-20,-10,0,10,20,30,45,60]:
		var d:=Vector2.UP.rotated(deg_to_rad(deg))
		_line(c+d*61.,c+d*(70. if deg%30==0 else 66.),DIM,1.3)
	var pointer:=c-down*58.
	draw_colored_polygon(PackedVector2Array([pointer,pointer+down*8.+right*5.,pointer+down*8.-right*5.]),INK)
	for side:float in [-1.,1.]:
		var p:=c+Vector2(12.*side,0.)
		var wing:=PackedVector2Array([c+Vector2(40.*side,0.),p,p+Vector2(0.,5.)])
		draw_polyline(wing,Color.BLACK,4.5,true)
		draw_polyline(wing,INK,1.8,true)
	draw_circle(c,3.5,LIME,false,1.45,true)
	_tape(203.,_speed_value(speed),20. if aviation else 50.,"KT" if aviation else "KM/H",-1.)
	_tape(357.,_height_value(agl),(100. if aviation else 50.) if agl>200 else (50. if aviation else 20.),"AGL FT" if aviation else "AGL M",1.)
	_center(248,229,90,"%.1f G"%load_g,14,LIME)
	_center(349,229,96,"AOA %+.1f°"%_alpha,13,LIME)

func _tape(x:float,num:float,step:float,unit:String,side:float):
	var mid:=x+20.
	_center(mid,85,43,unit,11,CYAN)
	var k:=roundi(num/step)
	for i in range(maxi(0,(k-3)*2), (k+3)*2+1):
		var y:=143.+(num/step-i*.5)*23.
		if y<92. or y>198. or absf(y-143.)<14.:continue
		var edge:=Vector2(x+(37. if side<0. else 3.),y)
		_line(edge,edge+Vector2(side*(5. if i%2==0 else 2.),0.),DIM,1.)
		if i%2==0:_center(mid+side*3.,y+4.,33,str(roundi(i*.5*step)),11,DIM)
	var c:=Vector2(mid,143)
	var border:=PackedVector2Array()
	for v in [Vector2(-19,-12),Vector2(16,-12),Vector2(16,-5),Vector2(21,0),Vector2(16,5),Vector2(16,12),Vector2(-19,12),Vector2(-19,-12)]:
		border.append(c+Vector2(-side*v.x,v.y))
	draw_colored_polygon(border,Color("050910"))
	draw_polyline(border,INK,1.35,true)
	_center(mid+side,149,37,str(roundi(num)),18 if num<999.5 else 14,LIME)

func _chart():
	var c:=Vector2(500,142)
	var r:=84.
	var yaw:=deg_to_rad(heading)
	if terrain_patch and _map_at.distance_to(_here)+nav_scale*1.66<_map_extent:
		var pts:=PackedVector2Array()
		var coords:=PackedVector2Array()
		for v in [Vector2(-98,-98),Vector2(98,-98),Vector2(98,98),Vector2(-98,98)]:
			pts.append(c+v)
			coords.append(Vector2(.5,.5)+(_here-_map_at+v.rotated(yaw)*nav_scale/r)/(_map_extent*2.))
		draw_colored_polygon(pts,Color(.78,.82,.80),coords,terrain_patch)
	for radius in [r*.5,r]:draw_arc(c,radius,0.,TAU,80,Color(DIM,.7),1.,true)
	for i in 72:
		var n:=Vector2.UP.rotated(i*PI/36.-yaw)
		_line(c+n*r,c+n*(r-(7. if i%6==0 else 4. if i%2==0 else 2.)),DIM,1.)
		if i%6==0:
			var at:=c+n*(r-14.)
			_center(at.x,at.y+4.,20,["N","E","S","W"][i/18] if i%18==0 else str(i/2),11,INK)
	for dot in pips:
		if dot.is_finite() and dot.length_squared()<1.:draw_circle(c+dot*r,3.5,CYAN,false,1.6,true)
	for dot in _exits:
		if dot.is_finite():draw_circle(c+dot.limit_length(1.)*r,6.,LIME,false,1.8,true)
	if base.is_finite():
		var pt:=c+base.limit_length(1.)*r
		draw_rect(Rect2(pt-Vector2(4.,4.),Vector2(8.,8.)),INK,false,1.4)
	if track.is_finite() and not track.is_zero_approx():
		var pt:=c+track.limit_length(1.)*r
		draw_dashed_line(c,pt,GOLD,1.7,5.)
		draw_polyline(PackedVector2Array([pt+Vector2.UP*6.,pt+Vector2.RIGHT*5.,pt+Vector2.DOWN*6.,pt+Vector2.LEFT*5.,pt+Vector2.UP*6.]),GOLD,1.9,true)
	_line(c,c+Vector2.UP.rotated(_track_angle)*31.,LIME,1.7)
	var own:=PackedVector2Array()
	for v in [Vector2(-10,4),Vector2(0,-9),Vector2(10,4),Vector2(0,1),Vector2(-10,4)]:own.append(c+v)
	draw_colored_polygon(own,Color.BLACK)
	draw_polyline(own,INK,1.8,true)
	_ink(407,58,47,"MAP",13,CYAN)
	_number(535,58,59,_range_label(nav_scale),11,INK)

# Read the stock GLB wing stations once. The schematic uses the aircraft's
# physical hinge and the same sweep angle as the 3D flight model.
func _planform(frame:int):
	_frame_id=frame
	_ribs.clear()
	_hinges.clear()
	var stations:=Plan.wing(frame,1,1.)
	for i in stations.size():
		var rib=stations[i]
		var point:=Vector2(rib.nose.x,rib.nose.z)
		_ribs.append(point)
		_hinges.append(point+Vector2.DOWN*rib.chord*Plan.hinge(frame,i,1))
	for i in range(stations.size()-1,-1,-1):
		var rib=stations[i]
		_ribs.append(Vector2(rib.nose.x,rib.nose.z+rib.chord))

func _flight_controls():
	if _frame_id<0:_planform(Profile.active)
	_ink(608,58,79,"FCS",13,CYAN)
	_number(689,58,102,"FLAP %d %%"%roundi(_flaps*100.) if _flaps>=0. else "",12,LIME)
	if _aux[0]!="":
		_ink(608,79,68,_aux[0],11,DIM)
		_number(724,79,68,_aux[1],11,DIM)
	var c:=Vector2(700,141)
	var pivot:=Vector2(2.67,.68)
	var scale_m:=7.4
	for side:float in [-1.,1.]:
		var xy:=Vector2(side,1.)*scale_m
		for points in [_ribs,_hinges]:
			var line:=PackedVector2Array()
			for station:Vector2 in points:
				line.append(c+xy*(pivot+(station-pivot).rotated(_sweep)))
			draw_polyline(line,DIM,1.2,true)
		var hull:=PackedVector2Array()
		for pt in [Vector2(0,-9),Vector2(.74,-6.3),Vector2(.98,-3.1),Vector2(1.92,-1.5),Vector2(2.2,3.6),Vector2(1.64,5.8),Vector2(.38,5.8),Vector2(0,4.9)]:
			hull.append(c+pt*xy)
		draw_polyline(hull,INK,1.25,true)
		if _frame_id!=2:
			var tail:=PackedVector2Array()
			for v in [Vector2(2.1,3.5),Vector2(4.5,5.8),Vector2(4.5,6.4),Vector2(1.75,6.)]:tail.append(c+v*xy)
			draw_polyline(tail,DIM,1.2,true)
		_line(c+Vector2(.53,1.1)*xy,c+Vector2(.53,4.6)*xy,LINE,1.1)
		_line(c+Vector2(1.49,1.1)*xy,c+Vector2(1.49,4.6)*xy,LINE,1.1)
	if radar_on and gear_state!="收起":
		for v in [Vector2(0,-22),Vector2(-12,8),Vector2(12,8)]:
			if gear_state=="锁定":draw_circle(c+v,3.6,LIME,true,-1.,true)
			else:draw_circle(c+v,3.6,GOLD,false,1.2,true)
	if _controls.is_finite():
		for i in 3:
			var x:=636.+i*64.
			_center(x,213,60,["AIL","ELEV","RUD"][i],11,CYAN)
			_center(x,231,62,"%+.1f°"%_controls[i],14,LIME)
			var zero:=Vector2(x,198.)
			_line(zero-Vector2(15,0),zero+Vector2(15,0),LINE,1.)
			_line(zero-Vector2(0,3),zero+Vector2(0,3),DIM,1.)
			var mark:=zero+Vector2(clampf(_controls[i]*.7,-15.,15.),0.)
			_line(mark-Vector2(0,5),mark+Vector2(0,5),LIME,2.)

func _tenth(value:float)->String:
	return "%+.1f"%(0. if absf(value)<.05 else value)

func _secondary_data()->Array:
	return [
		[["FF KG/S","%.2f"%_flow],["RNG NM" if aviation else "RNG KM","%.1f"%(_range/(1852. if aviation else 1000.)) if _range>=0. else "---"]],
		[["BANK",_tenth(rad_to_deg(roll))+"°"],["PITCH",_tenth(rad_to_deg(pitch))+"°"]],
		[["BRG",_bearing()],["GS KT" if aviation else "GS KM/H",str(roundi(_speed_value(_gs))) if _gs>=0. else "---"]],
		[["V/S FPM" if aviation else "V/S M/S",str(roundi(vertical*60./.3048)) if aviation else _tenth(vertical)],["MASS KG",str(roundi(_mass)) if _mass>0. else "---"]],
		[["HDG","%03d°"%posmod(roundi(heading),360)],["TIME",_clock(_elapsed)]]
	]

func _subportal(left:float,page:int,wide:bool,readouts:Array):
	var cells:Array=readouts[page]
	var width:=400. if wide else 200.
	if wide:
		_line(Vector2(left+248,42),Vector2(left+248,290),LINE,1.)
		var extra:=[["FUEL KG",str(roundi(_fuel))],["RNG KM",readouts[ENG][1][1]]]
		if page==MAP:
			extra=[["NAV",_fix()],["DIST",_dist()],["TRK","%03d°"%posmod(roundi(heading+rad_to_deg(_track_angle)),360)]]
		elif page==FCS:
			extra=[["GEAR",_gear()],["AOA",_tenth(_alpha)+"°"],["LOAD","%.1f G"%load_g]]
		elif page==FLT:
			extra=[readouts[FCS][0],readouts[MAP][0],readouts[MAP][1]]
		elif page==ENG:
			extra=[extra[0],["MASS KG",readouts[FCS][1][1]],["MODE",_mode]]
		cells=cells+extra
		for i in cells.size():
			var y:=60.+i*48.
			_center(left+324,y,141,cells[i][0],11,CYAN)
			_center(left+324,y+22,141,cells[i][1],18,LIME)
			_line(Vector2(left+255,y+29),Vector2(left+393,y+29),LINE,1.)
	else:
		_line(Vector2(left,241),Vector2(left+width,241),DIM,1.)
		_line(Vector2(left+100,241),Vector2(left+100,291),LINE,1.)
		for i in 2:
			var x:=left+i*100.+50.
			_center(x,257,94,cells[i][0],11,CYAN)
			_center(x,279,94,cells[i][1],17,LIME)
	_line(Vector2(left,291),Vector2(left+width,291),LINE,1.)
	var mid:=left+width*.5
	for side:float in [-1.,1.]:
		var point:=Vector2(mid+side*48.,319)
		_line(point,point+Vector2(-6.*side,-24),DIM,1.)
		_line(point+Vector2(-6.*side,-24),Vector2(mid,295),DIM,1.)
		var tip:=Vector2(mid+side*(width*.5-12.),305.)
		var edge:=tip-Vector2(side*12.,0.)
		draw_polyline(PackedVector2Array([tip,edge+Vector2.UP*8.,edge+Vector2.DOWN*8.,tip]),CYAN,1.15,true)
	_center(mid,313,74,PAGES[page],13,LIME)
