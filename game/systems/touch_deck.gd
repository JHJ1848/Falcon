extends "res://career/instrument_style.gd"
## Capture by finger ID, not by current position. Lift/cancel releases only
## that finger; changing camera or tapping a skill never clears another input.
const Badge=preload("res://systems/skill_badge.gd")
var badges:Array[Badge]=[]
const Catalog=preload("res://operations/catalog.gd")
const Field=preload("res://airfields/airfield.gd")
const Face=preload("res://systems/touch_face.gd")
var _paths:Dictionary={}
var _zones:Dictionary={}
var _labels:Dictionary={}
var _keys:Dictionary={}
var _highlights:Dictionary={}
var _progress:Dictionary={}
var _colors:Dictionary={}
var _mode:=""
var _drawer:=false
var _base:=Vector2.ZERO
var _bounds:=Rect2()
var _main:Dictionary={}
var _dock:Array=[]
var _latched:=false
var _stick_finger:=-1
var _pilot_id:=0
var label_exclusions:Array=[]
var _tray:=surface(Color(.012,.04,.062,.81),Color(SKY,.27),20)

func drawer_visible()->bool:
	return _mode=="flight" and _drawer

func _ready():
	mouse_filter=MOUSE_FILTER_IGNORE
	for i in 2:
		var badge:=Badge.new()
		add_child(badge)
		badge.hide()
		badges.append(badge)
	hide()

func _state()->String:
	if not is_instance_valid(game) or game.leaving or not game.is_node_ready() or Profile.pad_hint:return ""
	if not game.classic:
		if game.recording.active:return "review"
		if game.photo.active:return "" if game.photo.saving else "photo"
		if game.paused or game.transition or game.overlay.visible:return ""
	if game.classic and game.classic_paused:return ""
	if game.demo:return "demo"
	if game.pilot.failed or game.pilot.victory:return "end"
	return "flight" if game.flight_input.enabled else ""

func clear():
	if Profile.pad_hint:_latched=false
	_paths.clear()
	_stick_finger=-1
	if _main.has("stick"):_base=_main.stick.get_center()
	_drawer=false
	if is_instance_valid(game):game.flight_input.release_touch()

func _notification(what):
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED]:clear()
	if what==NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready() and not game.leaving:
		if _drawer:_drawer=false
		else:_key(KEY_ESCAPE)

func _process(_dt):
	var next:=_state()
	if next!=_mode:
		clear()
		_mode=next
	visible=not _mode.is_empty()
	if not visible:return
	var area:=Layout.safe(size)
	if _bounds!=area or _main.is_empty():
		_bounds=area
		_main=Layout.arrange(_bounds,Profile.touch_layout)
		if _main.is_empty():_main=Layout.arrange(_bounds,Layout.DEFAULTS)
		if _main.is_empty():return
		label_exclusions=Layout.reserved(_bounds)
		# The precise director projection already accounts for cockpit position.
		label_exclusions.remove_at(3)
		label_exclusions.append(Layout.telemetry(_bounds,Profile.touch_layout))
		label_exclusions.append_array(_main.values())
		if _stick_finger<0:_base=_main.stick.get_center()
	var who:int=game.pilot.get_instance_id()
	if _pilot_id!=who or game.airfield.phase!=Field.Phase.FLIGHT or not Profile.sweep_toggle:
		_latched=false
		_pilot_id=who
	_layout()
	for slot in badges.size():
		var id:="ability"+str(slot)
		var badge:=badges[slot]
		badge.visible=_zones.has(id)
		if not badge.visible:continue
		badge.live(game.pilot,game.airframe,slot)
		var alpha:float=Profile.touch_layout.controls.get(id,Layout.NORMAL).w
		badge.place(_zones[id],minf(1.,alpha+.12*float(_pressed(id))))
		badge.press(_pressed(id))
	if _mode=="flight":_sync()
	queue_redraw()

func _pad(id:String,r:Rect2,title:="",key:=0,lit:=false,meter:=-1.,ink:=SKY):
	_zones[id]=r
	_labels[id]=title
	_keys[id]=key
	_highlights[id]=lit
	_progress[id]=meter
	_colors[id]=ink

func _tool(id:String,label:String,key:int,on:=false):
	_dock.append([id,label,key,on])

func _place_tools():
	var total:=_dock.size()
	if total==0:return
	var box:=Layout.dock(_bounds)
	if _mode in ["review","photo"]:box.position.y-=104.
	for i in total:
		var count:=mini(5,total-(i/5)*5)
		var at:=box.get_center()+Vector2((i%5-(count-1)*.5)*97.,-97.*(i/5))
		var item:Array=_dock[i]
		_pad(item[0],Rect2(at-Vector2.ONE*44.,Vector2.ONE*88.),item[1],item[2],item[3])

# Navigation labels avoid even the folded utility tray. Points own that strip
# when it is empty and yield only to controls currently on screen.
func score_exclusions()->Array:
	var active:=_zones.values()
	if _bounds.has_area():active.append(Layout.telemetry(_bounds,Profile.touch_layout))
	return active

func _layout():
	for map in [_zones,_labels,_keys,_highlights,_progress,_colors]:map.clear()
	_dock.clear()
	var f=game.airfield
	var p=game.pilot
	if _mode in ["review","photo"]:
		_tool("exit","返回",KEY_ESCAPE)
		if _mode=="review":
			_tool("play","暂停" if game.recording.playing else "继续",KEY_SPACE)
			_tool("cam","镜头",KEY_C)
			_tool("jump","精彩",KEY_J)
		else:
			_tool("snap","拍照",KEY_ENTER)
			_tool("reset","复位",KEY_R)
		_place_tools()
		return
	if _mode=="end":
		if game.classic:
			_tool("exit","主菜单",KEY_ESCAPE)
			_tool("play","演示",KEY_P)
		elif p.failed and game.can_recover() and game.report.get("pending",false):
			_tool("return","复飞",KEY_F)
		if p.failed or game.classic:_tool("retry","重飞",KEY_R)
		if not game.classic:_tool("report","查看结算",KEY_ENTER)
		_place_tools()
		return
	_pad("pause",_main.pause,"",KEY_ESCAPE)
	if _mode!="flight":
		_tool("reset","开始驾驶",KEY_R)
		_place_tools()
		return
	_pad("cam",_main.cam,"",KEY_C)
	_pad("tools",_main.tools,"",0,_drawer)
	if f.phase in [Field.Phase.HOLD,Field.Phase.ROLL,Field.Phase.CLIMB,Field.Phase.FLIGHT]:
		_pad("boost",_main.boost,"推力",0,false,p.engine.n1,AMBER)
	if f.phase in [Field.Phase.ROLL,Field.Phase.FLIGHT,Field.Phase.LANDING] and not f.catapult:
		_pad("brake",_main.brake,"制动",0,false,f.brake,WARN)
	if f.phase==Field.Phase.FLIGHT:
		if game.airframe==0:
			var moving:bool=p.fold>.005 and p.fold<.995
			var label:String="%d%%"%roundi(100.*p.fold) if moving else ("已收翼" if p.fold>=.995 else "收翼")
			_pad("sweep",_main.sweep,label,0,_latched or p.fold>.005,p.fold,PHOSPHOR)
		for slot in 2:
			var id:="ability"+str(slot)
			_pad(id,_main[id],"",KEY_Q if slot==0 else KEY_E)
		if not _drawer:
			if f.can_return():_tool("return","退出" if f.guidance else "进近",KEY_I,f.guidance)
			if f.guidance or Profile.operation==Catalog.EMERGENCY:
				_tool("gear","起落架",KEY_L,f.gear_target>.5)
				_tool("flaps","襟翼",KEY_N,f.flap_target>.5)
			elif game.expedition:
				var radio=game.expedition.encounters
				if radio.state!=radio.IDLE or radio.selected>=0:_tool("radio","投放" if radio.state==radio.LIVE and radio.id==3 else "呼叫",KEY_J)
			elif game.operation and Profile.operation==Catalog.RECON:_tool("recon","拍摄",KEY_K)
			elif game.operation and Profile.operation==Catalog.SHADOW:
				var intel=game.operation.intel
				if not intel.exiting:_tool("recon","拍摄",KEY_K)
				if intel.exiting or game.operation.camera.site==0:
					_tool("mark","换出口" if intel.exiting else "换目标",KEY_G)
			if Profile.operation==Catalog.AEROBATICS:_tricks()
	elif f.phase==Field.Phase.PARKED and not _drawer:_tool("fuel","补给",KEY_U)
	if _drawer:
		var auto:bool=p.computer.enabled
		_tool("assist","自动" if auto else "手动",KEY_F1,auto)
		if not f.guidance and f.phase in [Field.Phase.HOLD,Field.Phase.ROLL,Field.Phase.CLIMB,Field.Phase.FLIGHT]:
			_tool("trim","A/T",KEY_T,p.throttle_trim<0.)
		if not game.classic:
			_tool("review","回放",KEY_F3)
			_tool("photo","摄影",KEY_F2)
			_tool("cabin","座舱",KEY_TAB,game.viewmode==4)
			if game.viewmode==4 and is_instance_valid(game.deck):
				_tool("hmd","视像",KEY_F7,game.deck.sensor_mode>0)
				_tool("pcd","仪表",KEY_F9,game.deck.inspecting)
		else:_tool("retry","重飞",KEY_R)
		if f.phase==Field.Phase.FLIGHT:
			_tool("gear","起落架",KEY_L,f.gear_target>.5)
			_tool("flaps","襟翼",KEY_N,f.flap_target>.5)
			if game.expedition:
				_tool("radio","呼叫",KEY_J)
				_tool("mark","地标",KEY_G)
			if not game.classic and game.stage.get("relay",false):_tool("build","构筑",KEY_B)
			if not p.navigating and not f.guidance and not f.waiting_exit:
				_tool("stunts","特技",0,_stunts)
				if _stunts:
					_dock.clear()
					_tricks()
					_tool("stunts","返回",0,true)
	_place_tools()

var _stunts:=false

func _tricks():
	for i in 4:
		var label:String="改平" if i==2 and game.pilot.systems.trick==2 else Catalog.TRICKS[i]
		_tool("trick"+str(i),label,KEY_1+i,game.pilot.systems.trick==i)

func _key(code:int):
	var e:=InputEventKey.new()
	e.pressed=true
	e.keycode=code
	if not game.classic:
		if game.recording.active:
			game.recording.handle(e)
			return
		if game.photo.active:
			game.photo.handle(e)
			return
		if code==KEY_F3:
			game.recording.open()
			return
		if code==KEY_F2:
			game.photo.open()
			return
	game._unhandled_key_input(e)


func _capture(at:Vector2,index:int)->String:
	for id in _zones:
		if _zones[id].has_point(at):return id
	if _mode=="flight" and not game.classic and game.viewmode==4 and is_instance_valid(game.deck) and game.deck.inspecting:
		if game.deck.press_at(at):return "avionics"
	if _mode=="photo":return "orbit"
	if _mode!="flight":return ""
	var pad:Rect2=_main.stick
	var floating:bool=Profile.touch_layout.floating
	var local:Vector2=(at-_bounds.position)/_bounds.size
	var in_sector:bool=_bounds.has_point(at) and local.y>.34 and (local.x>.58 if Profile.touch_layout.left else local.x<.42)
	if _stick_finger<0 and (pad.has_point(at) or (floating and in_sector)):
		_stick_finger=index
		_base=pad.get_center()
		if floating:
			var taken:=Layout.reserved(_bounds)
			taken.append(Layout.telemetry(_bounds,Profile.touch_layout))
			taken.append_array(_zones.values())
			var spot:=Layout.place(_bounds,at,pad.size.x,taken)
			if spot.has_area():_base=spot.get_center()
		return "stick"
	return "look"

func _input(event):
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag):return
	if Profile.interrupted or game.leaving:return
	if Profile.pad_hint and event is InputEventScreenTouch and event.pressed:
		game.observe_device(event)
		_process(0.)
	if _mode=="" or _main.is_empty() or _state()!=_mode:return
	game.observe_device(event)
	var index:int=event.index
	var point:Vector2=event.position
	if event is InputEventScreenTouch:
		if not event.pressed or event.canceled:
			if not _paths.has(index):return
			_paths.erase(index)
			if index==_stick_finger:
				_stick_finger=-1
				_base=_main.stick.get_center()
		else:
			if _paths.has(index):return
			var id:=_capture(point,index)
			if id.is_empty():return
			var was_down:=_pressed(id)
			_paths[index]=[id,point,point]
			if not was_down:
				if id=="sweep" and Profile.sweep_toggle:
					_latched=not _latched
				elif id=="tools":
					_drawer=not _drawer
					_stunts=false
				elif id=="stunts":_stunts=not _stunts
				elif _keys.get(id,0)!=0:
					if id not in Layout.MAIN:_drawer=false
					_key(_keys[id])
				if id in ["tools","cam","assist","stunts"] and game.radio:game.radio.effect("economy",1.2)
				if _mode=="flight" and _state()==_mode:_layout()
	elif _paths.has(index):
		if _paths[index][0]=="orbit":_camera_move(index,point)
		_paths[index][2]=point
	else:return
	if _mode=="flight":_sync()
	queue_redraw()
	get_viewport().set_input_as_handled()

func _pressed(id:String)->bool:
	for index in _paths:
		if _paths[index][0]==id:return true
	return false

func _camera_move(index:int,point:Vector2):
	if not game.photo.active or game.photo.saving:return
	var before:Vector2=_paths[index][2]
	var photo=game.photo
	for other in _paths:
		if other!=index and _paths[other][0]=="orbit":
			var pivot:Vector2=_paths[other][2]
			var ratio:=clampf(before.distance_to(pivot)/maxf(8.,point.distance_to(pivot)),.7,1.4)
			if photo.free_lens:photo.fov*=ratio
			else:photo.reach*=ratio
			photo.place()
			return
	photo.yaw-=(point.x-before.x)*.006
	photo.pitch+=(point.y-before.y)*.005*(-1. if photo.free_lens else 1.)
	photo.place()


func _sync():
	var input=game.flight_input
	input.release_touch()
	if not input.enabled:return
	var airborne:bool=game.airfield.phase==Field.Phase.FLIGHT
	input.touch_sweep=airborne and _latched and Profile.sweep_toggle
	for index in _paths:
		var path:Array=_paths[index]
		var at:Vector2=path[2]
		match path[0]:
			"stick":
				var travel:float=_main.stick.size.x*.375
				# The visual pad may shift away from a cutout. Start at neutral under the finger.
				var center:Vector2=path[1] if Profile.touch_layout.floating else _base
				input.touch_stick=((at-center)*Profile.touch_layout.gain/travel).limit_length()*Vector2(1.,-1.)
			"look":input.touch_look=((at-path[1])/154.).limit_length()*Vector2(1.,-1.)
			"boost":input.touch_boost=_zones.has("boost")
			"sweep":
				if not Profile.sweep_toggle:input.touch_sweep=airborne
			"brake":input.touch_brake=_zones.has("brake")

func _draw():
	if not visible or not game or _main.is_empty():return
	var options:Dictionary=Profile.touch_layout.controls
	if _mode=="flight":
		var r:float=_main.stick.size.x*.46
		Face.stick(self,_base,r,game.flight_input.touch_stick,options.get("stick",Layout.NORMAL).w)
		if not Profile.hud_off:_status()
	if _mode=="classic_pause":
		draw_rect(_bounds,Color(.01,.04,.065,.34))
		hud_note("暂停",_bounds.get_center().y-18.,INK,21)
	if _drawer or _mode=="classic_pause":
		var box:=Layout.dock(_bounds)
		if _dock.size()>5:box=box.grow_side(SIDE_TOP,97.)
		draw_style_box(_tray,box)
	for id in _zones:
		if id.begins_with("ability"):continue
		var hot:bool=_highlights[id] or _pressed(id)
		Face.button(self,id,_zones[id],hot,_labels[id],_colors[id],_progress[id],options.get(id,Layout.NORMAL).w)

func _status():
	var p=game.pilot
	var f=game.airfield
	var agl:float=maxf(0.,p.actual.y-f.deck_height(p.actual))
	var box:=Layout.telemetry(_bounds,Profile.touch_layout)
	var at:=box.position+Vector2(22.,41.)
	var speed:="%.0f"%[p.speed*3.6]
	var height:="%.0f m"%agl
	var runway:bool=f.phase in [Field.Phase.HOLD,Field.Phase.ROLL]
	if runway:height="VR %.0f"%[f.rotate_speed*3.6]
	var ink:=Color(INK,Profile.hud_alpha)
	var tint:=Color(AMBER if runway else (WARN if agl<7. else PHOSPHOR),Profile.hud_alpha)
	wash(Rect2(box.position+Vector2(0.,10.),Vector2(box.size.x,66.)),Profile.touch_layout.left,.61*Profile.hud_alpha)
	readout_text(at,66.,speed,26,Color(WARN,ink.a) if p.stalling else ink)
	readout_text(at+Vector2(64.,-1.),50.,"km/h",14,ink)
	readout_text(at+Vector2(111.,0.),126.,height,22,tint,gauge,HORIZONTAL_ALIGNMENT_RIGHT)
	_engine_bars(p,at,ink.a)
	var detail:=""
	if f.enroute and (f.gear>.02 or f.flaps>.02):detail="轮 %d%%    翼 %d%%"%[roundi(f.gear*100.),roundi(f.flaps*100.)]
	elif _drawer or not compact:detail="M %.2f    %.1f G    N1 %d%%"%[p.speed/343.,p.gforce,p.engine.n1*100.]
	if detail!="":readout_text(at-Vector2(0.,29.),250.,detail,15,Color(SKY,ink.a))
	elif p.throttle_trim<0.:readout_text(at-Vector2(0.,29.),54.,"A/T",15,Color(SKY,ink.a))

# N1 is the power button rim. These two bars stay opposite the throttle
# hand, including mirrored layouts. Heat is the actual protection state.
func _engine_bars(p,at:Vector2,alpha:float):
	var sys=p.systems
	var trip:float=.985 if p.relay_drive_installed else .94
	var heat:float=sys.heat
	var color:=INK.lerp(AMBER,smoothstep(.42,.72,heat)).lerp(Color("ff523d"),smoothstep(.72,.86,heat))
	var level:=heat
	var value:="%.0f °C"%p.engine.temp
	if sys.thermal_lock:
		color=Color("ffae65")
		level=clampf((trip-heat)/(trip-sys.thermal_reset(p)),0.,1.)
		value="冷却 %d%%"%floori(100.*level)
	elif heat>=.8:
		color.a=.77+.23*sin(game.airfield.time*TAU*2.)
	_dial(at+Vector2.DOWN*11.,"AB",p.energy,"%.0f%%"%(p.energy*100.),Color("50defe"),alpha)
	_dial(at+Vector2.DOWN*27.,"EGT",level,value,color,alpha)
	if not sys.thermal_lock:
		var x:=at.x+35.+130.*trip
		hud_rule(Vector2(x,at.y+23.),Vector2(x,at.y+31.),Color(WARN,alpha),1.)

func _dial(at:Vector2,id:String,part:float,value:String,ink:Color,alpha:float):
	ink.a*=alpha
	var start:=at+Vector2.RIGHT*35.
	readout_text(at+Vector2.DOWN*5.,34.,id,14,ink)
	hud_rule(start,start+Vector2.RIGHT*130.,Color(INK,.29*alpha),3.5)
	if part>.001:hud_rule(start,start+Vector2.RIGHT*(130.*part),ink,3.5)
	readout_text(at+Vector2(165.,5.),76.,value,14,ink,gauge,HORIZONTAL_ALIGNMENT_RIGHT)
