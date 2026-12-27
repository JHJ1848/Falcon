extends "res://career/instrument_style.gd"

# Canvas coordinates match the HUD on every render scale. Each finger owns its
# initial control until release, even when it crosses another hot zone.
const Abilities=preload("res://systems/abilities.gd")
const Catalog=preload("res://operations/catalog.gd")
const Field=preload("res://airfields/airfield.gd")
const STICK_THROW:=79.
const BLUE:=Color("67ecff")
const INSET:=Color(.015,.066,.1,.72)
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
var _paths:Dictionary={}
var _zones:Dictionary={}
var _labels:Dictionary={}
var _keys:Dictionary={}
var _highlights:Dictionary={}
var _mode:=""
var _drawer:=false
var _base:=Vector2.ZERO
var _neutral:=surface(INSET,Color(SKY,.54),17,2)
var _lit:=surface(Color(.035,.26,.33,.9),BLUE,17,2)
var _hot:=surface(Color(.45,.16,.025,.92),AMBER,17,2)
var _dash:=surface(INSET,Color(SKY,.36),12)
var _glass:=surface(Color(.015,.056,.088,.42),Color(SKY,.45),11)

func drawer_visible()->bool:
	return _mode=="flight" and _drawer

func _ready():
	mouse_filter=MOUSE_FILTER_IGNORE
	hide()

func _state()->String:
	if not is_instance_valid(game) or game.leaving or not game.is_node_ready():return ""
	if not game.classic:
		if game.recording.active:return "review"
		if game.photo.active:return "" if game.photo.saving else "photo"
		if game.paused or game.transition or game.overlay.visible:return ""
	if game.demo:return "demo"
	if game.pilot.failed or game.pilot.victory:return "end"
	return "flight" if game.flight_input.enabled else ""

func clear():
	_paths.clear()
	_drawer=false
	if is_instance_valid(game):game.flight_input.release_touch()

func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:clear()
	if what==NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready() and not game.leaving:
		if _drawer:_drawer=false
		else:_key(KEY_ESCAPE)

func _process(_dt):
	var next:=_state()
	if next!=_mode:
		clear()
		_mode=next
	visible=not _mode.is_empty()
	if visible:
		_layout()
		queue_redraw()

func _pad(id:String,x:float,y:float,w:float,h:float,title:String,key:int=0,lit:=false):
	_zones[id]=Rect2(x,y,w,h)
	_labels[id]=title
	_keys[id]=key
	_highlights[id]=lit

func _layout():
	_zones.clear()
	_labels.clear()
	_keys.clear()
	_highlights.clear()
	var w:=size.x
	var h:=size.y
	_base=Vector2(150.,h-150.)
	var f=game.airfield
	if _mode in ["review","photo"]:
		_pad("exit",w-117.,112.,92.,64.,"返回",KEY_ESCAPE)
		if _mode=="review":
			_pad("play",w-117.,188.,92.,64.,"暂停" if game.recording.playing else "继续",KEY_SPACE)
			_pad("cam",w-117.,264.,92.,64.,"镜头",KEY_C)
			_pad("jump",w-117.,340.,92.,64.,"精彩",KEY_J)
		else:
			_pad("snap",w-117.,188.,92.,64.,"拍照",KEY_ENTER)
			_pad("reset",w-117.,264.,92.,64.,"复位",KEY_R)
		return
	_pad("pause",w-78.,22.,62.,66.,"返回" if game.classic else "Ⅱ",KEY_ESCAPE)
	if _mode!="flight":
		_pad("reset",w-225.,h-115.,185.,80.,"开始驾驶" if _mode=="demo" else ("重飞" if game.classic else "查看结算"),KEY_R if game.classic or _mode=="demo" else KEY_ENTER)
		return
	if not compact or _drawer:_pad("cam",w-110.,114.,88.,62.,"镜头",KEY_C)
	var auto:bool=game.pilot.computer.enabled
	_pad("assist",w-110.,187.,88.,62.,"自动" if auto else "手动",KEY_F1,auto and (not compact or _drawer))
	_pad("tools",w-110.,260.,88.,62.,"收起" if _drawer else "更多",0,_drawer)
	_pad("boost",w-203.,h-215.,162.,162.,"推力")
	_pad("brake",w-324.,h-119.,102.,80.,"制动")
	if game.airframe==0:_pad("sweep",w-324.,h-216.,102.,80.,"收翼")
	if f.phase==Field.Phase.HOLD:
		_pad("skip",w-323.,h-311.,145.,70.,"快速起飞",KEY_ENTER)
	elif f.phase==Field.Phase.PARKED:
		_pad("fuel",w-323.,h-311.,145.,70.,"补给",KEY_U)
	elif f.phase==Field.Phase.FLIGHT:
		for slot in 2:
			var which:int=game.airframe*2+slot
			var title:String=Abilities.KIT[which].title
			var count:float=game.pilot.skills.cooldown[slot]
			if count>0.:title="%.1f s"%count
			_pad("ability"+str(slot),w-324.+slot*149.,h-306.,138.,72.,title,KEY_Q if slot==0 else KEY_E,game.pilot.skills.active==which)
		var x:=277.
		if f.can_return():
			_pad("return",x,h-108.,95.,72.,"退出" if f.guidance else "进近",KEY_I,f.guidance)
			x+=105.
		if f.guidance or Profile.operation==Catalog.EMERGENCY:
			_pad("gear",x,h-108.,100.,72.,"起落架",KEY_L,f.gear_target>.5)
			_pad("flaps",x+110.,h-108.,95.,72.,"襟翼",KEY_N,f.flap_target>.5)
		elif game.expedition:
			var radio=game.expedition.encounters
			if _drawer or not compact or radio.state!=radio.IDLE or radio.selected>=0:
				_pad("radio",x,h-108.,95.,72.,"J 呼叫",KEY_J)
			if _drawer or not compact:_pad("mark",x+105.,h-108.,95.,72.,"地标",KEY_G)
		elif game.operation and Profile.operation==Catalog.RECON:
			_pad("recon",x,h-108.,110.,72.,"K 拍摄",KEY_K)
		if not game.pilot.navigating and not f.guidance and (Profile.operation==Catalog.AEROBATICS or _drawer):
			for i in 4:
				var text:String="改平" if i==2 and game.pilot.systems.trick==2 else Catalog.TRICKS[i]
				_pad("trick"+str(i),w*.5-218.+i*111.,h-228.,102.,64.,text,KEY_1+i)
	if _drawer:
		var x:=w-218.
		if not game.classic:
			_pad("review",x,114.,96.,62.,"回放",KEY_F3)
			_pad("photo",x,187.,96.,62.,"摄影",KEY_F2)
			_pad("cabin",x,260.,96.,62.,"座舱",KEY_TAB)
		else:_pad("retry",x,114.,96.,62.,"重飞",KEY_R)
		if f.phase==Field.Phase.FLIGHT and not f.guidance and Profile.operation!=Catalog.EMERGENCY:
			_pad("gear",x-113.,187.,101.,62.,"起落架",KEY_L,f.gear_target>.5)
			_pad("flaps",x-113.,260.,101.,62.,"襟翼",KEY_N,f.flap_target>.5)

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

func _input(event):
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag):return
	var state:=_state()
	if state=="" or state!=_mode:return
	var index:int=event.index
	var point:Vector2=event.position
	if event is InputEventScreenTouch:
		if not event.pressed or event.canceled:
			if not _paths.has(index):return
			_paths.erase(index)
			_sync()
		else:
			var id:=""
			for zone in _zones:
				if _zones[zone].has_point(point):
					id=zone
					break
			if id.is_empty():
				if state=="photo":id="orbit"
				elif state=="flight":id="stick" if _base.distance_to(point)<125. else "look"
				else:return
			_paths[index]=[id,point,point]
			if id=="tools":_drawer=not _drawer
			elif _keys.get(id,0)!=0:_key(_keys[id])
			_sync()
	elif _paths.has(index):
		if _paths[index][0]=="orbit":_camera_move(index,point)
		_paths[index][2]=point
		_sync()
	else:return
	get_viewport().set_input_as_handled()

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
	for touch in _paths.values():
		var at:Vector2=touch[2]
		match touch[0]:
			"stick":input.touch_stick=((at-_base)/STICK_THROW).limit_length()*Vector2(1.,-1.)
			"look":input.touch_look=((at-touch[1])/154.).limit_length()*Vector2(1.,-1.)
			"boost":input.touch_boost=true
			"sweep":input.touch_sweep=true
			"brake":input.touch_brake=true

func _draw():
	if not visible or not game:return
	if _mode=="flight":
		# Leave the touch radius and stick throw unchanged. The thumb's
		# resting area is transparent until a finger engages it.
		var active:bool=not game.flight_input.touch_stick.is_zero_approx()
		var faint:=compact and not active
		draw_circle(_base,110.,Color(INSET,.15 if faint else .53),true,-1.,true)
		for i in 4:
			var a:=PI*.5*i
			draw_arc(_base,108.,a+(.38 if faint else .06),a+(1.19 if faint else 1.51),22,Color(BLUE,.52 if faint else .64),2. if faint else 3.,true)
			var dir:=Vector2.RIGHT.rotated(a)
			draw_line(_base+dir*81.,_base+dir*99.,SKY,3.,true)
		var last:Vector2=_base+Vector2(1.,-1.)*game.flight_input.touch_stick*STICK_THROW
		if not faint:draw_arc(_base,64.,0.,TAU,54,Color(SKY,.31),1.5,true)
		var radius:=25. if faint else 34.
		draw_circle(last,radius,Color(.06,.29,.37,.48 if faint else .8),true,-1.,true)
		draw_arc(last,radius,0.,TAU,42,BLUE,2.3,true)
		draw_circle(last,6.,BLUE,true,-1.,true)
		_status()
	for id in _zones:
		var r:Rect2=_zones[id]
		var hot:bool=_highlights[id]
		for touch in _paths.values():
			if touch[0]==id:hot=true
		var center:=r.get_center()
		var color:=INK
		var pt:=19
		if id=="boost":
			var radius:=66. if compact else 80.
			draw_circle(center,radius,Color(.42,.14,.02,.83) if hot else Color(INSET,.42 if compact else .72),true,-1.,true)
			draw_arc(center,radius-1.,0.,TAU,55,AMBER,2. if compact else 3.5,true)
			draw_arc(center,radius-10.,-PI*.5,-PI*.5+TAU*clampf(game.pilot.engine.n1,0.,1.),43,AMBER,4. if compact else 6.,true)
			pt=22 if compact else 26
			color=AMBER if not hot else INK
		elif compact and _mode=="flight" and not hot:
			draw_style_box(_glass,r.grow(-6.))
		else:
			draw_style_box((_hot if id=="brake" else _lit) if hot else _neutral,r)
		if id=="sweep":
			draw_rect(Rect2(r.position+Vector2(12.,r.size.y-16.),Vector2((r.size.x-24.)*game.pilot.fold,5.)),BLUE)
		var at:=Vector2(r.position.x,center.y+pt*.36)
		if compact:readout_text(at,r.size.x,_labels[id],pt,color,bold,CENTER)
		else:draw_string(bold,at,_labels[id],CENTER,r.size.x,pt,color)

func _status():
	var p=game.pilot
	var f=game.airfield
	var h:float=maxf(0.,p.actual.y-f.deck_height(p.actual))
	var line:="%.0f km/h     %.0f m"%[p.speed*3.6,h]
	if f.phase in [Field.Phase.HOLD,Field.Phase.ROLL]:line="%.0f  /  VR  %.0f km/h"%[p.speed*3.6,f.rotate_speed*3.6]
	var y:=size.y-334.
	if compact:
		if _drawer:
			var details:="M %.2f     %.1f G     N1 %d%%"%[p.speed/343.,p.gforce,p.engine.n1*100.]
			readout_text(Vector2(27.,y-58.),290.,details,18,SKY)
			if game.operation:
				readout_text(Vector2(27.,y-83.),280.,"任务积分   %d"%game.operation.score,17,SKY,bold)
			elif not game.classic and game.stage.get("free",false):
				readout_text(Vector2(27.,y-83.),280.,"地标   %d / 3    + %d CR"%[game.run.count_marks(),game.run.paid],17,SKY,bold)
			elif not game.classic:readout_text(Vector2(27.,y-83.),280.,"积分   %d"%game.run.score,17,SKY,bold)
		if _drawer or not f.enroute or f.guidance or (game.viewmode!=4 and (not immersive or p.stalling or h<12. or game.operation)):
			wash(Rect2(0.,y+4.,266.,42.))
			readout_text(Vector2(27.,y+32.),250.,line,21,INK)
		var detail:=PackedStringArray()
		if f.enroute and f.gear>.02:detail.append("轮 %d%%"%roundi(f.gear*100.))
		if f.enroute and f.flaps>.02:detail.append("翼 %d%%"%roundi(f.flaps*100.))
		if p.systems.limited_fuel() or _drawer:detail.append("%.0f kg"%p.engine.fuel_kg)
		if not detail.is_empty():readout_text(Vector2(27.,y-9.),275.,"   ".join(detail),17,SKY,bold)
		return
	draw_style_box(_dash,Rect2(28.,y,244.,52.))
	draw_string(gauge,Vector2(28.,y+34.),line,CENTER,244.,22,INK)
	if p.systems.limited_fuel() or f.phase==Field.Phase.FLIGHT and (f.flaps>.02 or f.gear>.02):
		var status:="轮 %d%%    翼 %d%%"%[roundi(f.gear*100.),roundi(f.flaps*100.)]
		if p.systems.limited_fuel():status+="    %d kg"%roundi(p.engine.fuel_kg)
		draw_style_box(_dash,Rect2(28.,y-41.,244.,37.))
		draw_string(bold,Vector2(28.,y-16.),status,CENTER,244.,16,SKY)
