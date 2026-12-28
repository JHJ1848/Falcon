extends "res://career/instrument_style.gd"

const Sites=preload("res://expedition/reserve.gd")
const Events=preload("res://expedition/encounters.gd")
const ACTIVE=Color("7affd6")
const SHADE=Color(.01,.015,.022,.74)
const LINE=Color(.62,.80,.87,.28)
var host
var _panel:=backplate()
var _key:=surface(Color(.08,.21,.27,.87),Color(SKY,.68),4)
var _at:=Vector2(24.,147.)

func _ready():
	mouse_filter=MOUSE_FILTER_IGNORE
	self_modulate.a=Profile.hud_alpha
	regular=game.hud.regular
	bold=game.hud.bold
	gauge=game.hud.gauge

func _process(_dt:float):
	# The main simulation stops on pause. Its overlay can still open and
	# close, including during a replay, so visibility follows the actual UI.
	visible=is_instance_valid(host) and host.on_station and not host.silent()
	if visible:queue_redraw()

func _button()->String:
	if Profile.touch_hint:return "•"
	return "R3" if Profile.pad_hint else "J"

func _text(x:float,y:float,w:float,s:String,pt:int,tint:Color,font:Font,right:=false):
	if flight_compact:
		readout_text(_at+Vector2(x,y),w,s,pt,tint,font,HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT)
		return
	L10n.draw(self,font,_at+Vector2(x,y),s,HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT,w,pt,tint)

func _keycap(y:float):
	draw_style_box(_key,Rect2(_at+Vector2(15.,y-17.),Vector2(23.,22.)))
	L10n.draw(self,gauge,_at+Vector2(15.,y),_button(),HORIZONTAL_ALIGNMENT_CENTER,23,14,SKY)

func _symbol(center:Vector2,id:int,color:Color):
	var at:=_at+center
	if id==0:
		draw_arc(at,9.,0.,TAU,28,color,2.,true)
		for i in 4:
			var normal:=Vector2.RIGHT.rotated(i*PI*.5+.78)
			draw_line(at+normal*4.,at+normal*10.,color,3.,true)
	elif id==1 or id==5:
		draw_circle(at,2.4,color)
		for side in [0.,PI]:
			for radius in [5.7,10.]:
				draw_arc(at,radius,side-.78,side+.78,8,color,1.8,true)
	elif id==2:
		for sign_ in [-1.,1.]:
			draw_line(at+Vector2(sign_*4.,-9.),at+Vector2(sign_*9.,9.),color,1.9,true)
		draw_dashed_line(at+Vector2.UP*8.,at+Vector2.DOWN*9.,color,1.7,4.)
	elif id==3:
		draw_arc(at+Vector2.UP*2.,9.,PI,TAU,17,color,1.8,true)
		for sign_ in [-1.,1.]:
			draw_line(at+Vector2(sign_*9.,-2.),at+Vector2(sign_*2.,5.),color,1.3,true)
		draw_rect(Rect2(at+Vector2(-4.,5.),Vector2(8.,5.)),color)
	elif id==4:
		draw_arc(at,9.,PI,TAU,16,color,2.,true)
		for sign_ in [-1.,1.]:
			var point:Vector2=at+Vector2.RIGHT*9.*sign_
			draw_line(point,point+Vector2.DOWN*8.,color,2.,true)
		draw_line(at+Vector2(-9.,8.),at+Vector2(9.,8.),color,1.5,true)

func _wind(y:float):
	var climate=host.weather
	var wind:Vector3=host.wind
	if not climate.enabled:
		_text(18.,y,237.,"空域稳定",14,MUTED,regular)
		return
	var center:=_at+Vector2(28.,y-5.)
	var dir:=Vector2.UP.rotated(atan2(wind.x,-wind.z)-game.pilot.yaw)
	draw_line(center-dir*8.,center+dir*8.,SKY,1.8,true)
	for sign_ in [-1.,1.]:
		draw_line(center+dir*8.,center+dir.rotated(sign_*1.35)*5.,SKY,1.8,true)
	var tint:=WARN if host.cloud>.41 or wind.length()>10. else MUTED
	_text(47.,y,145.,"%.1f m/s   ·   %s"%[wind.length(),climate.label],14,tint,regular)
	var minute:=floori(climate.hour*60.)
	_text(195.,y,67.,"%02d:%02d"%[minute/60,minute%60],15,SKY,gauge,true)

func _navigation(at:Vector3,color:Color,y:float):
	var delta:Vector3=at-game.pilot.actual
	var bearing:=wrapf(atan2(delta.x,-delta.z)-game.pilot.yaw,-PI,PI)
	var degrees:=absf(rad_to_deg(bearing))
	var aim:=_at+Vector2(27.,y-5.)
	var dir:=Vector2.UP.rotated(bearing)
	var arrow:=PackedVector2Array([aim+dir*10.,aim+dir.rotated(2.58)*8.8,aim-dir*4.,aim+dir.rotated(-2.58)*8.8])
	draw_colored_polygon(arrow,color)
	var range_m:=delta.length()
	_text(45.,y,58.,"%03d°"%roundi(degrees),16,color,gauge)
	_text(95.,y,89.,"%.2f km"%(range_m*.001) if range_m>=1e3 else "%d m"%roundi(range_m),16,INK,gauge)
	var up:="↑" if delta.y>=0. else "↓"
	_text(175.,y,87.,"%s %d m"%[up,roundi(absf(delta.y))],15,SKY,regular,true)
	if Profile.guides==0:return
	var cam=game.cam
	var edge:=Rect2(66.,126.,size.x-134.,size.y*(.671 if game.viewmode==4 else .79)-126.)
	if cam.is_position_behind(at):return
	var center:Vector2=cam.unproject_position(at)
	if not edge.has_point(center) or Rect2(_at,Vector2(285.,128.)).has_point(center):return
	var radius:=clampf(9.+1640./maxf(40.,range_m),9.,25.)*(1.35 if Profile.guides==2 else 1.)
	for i in 4:
		var a:=.47+float(i)*PI*.5
		draw_arc(center,radius,a-.28,a+.28,10,SHADE,4.8,true)
		draw_arc(center,radius,a-.28,a+.28,10,color,2.,true)
	draw_circle(center,2.1,color)
	var tip:=center+Vector2.UP*radius
	draw_colored_polygon(PackedVector2Array([tip,tip+Vector2(-4.,-8.),tip+Vector2(4.,-8.)]),color)

func _drop(at:Vector3,color:Color):
	if not at.is_finite() or Profile.guides==0:return
	var cam=game.cam
	if cam.is_position_behind(at):return
	var center:Vector2=cam.unproject_position(at)
	if not Rect2(20.,130.,size.x-40.,size.y-210.).has_point(center):return
	for i in 2:
		var axis:=Vector2.RIGHT.rotated(i*.5*PI)
		draw_line(center-axis*9.,center+axis*9.,SHADE,4.6,true)
		draw_line(center-axis*9.,center+axis*9.,color,1.9,true)

func _bar(t:float,tint:Color):
	var start:=_at+Vector2(17.,108.)
	draw_line(start,start+Vector2.RIGHT*245.,LINE,3.)
	if t>.002:draw_line(start,start+Vector2.RIGHT*245.*clampf(t,0.,1.),tint,3.)

func _draw():
	if Profile.hud_off:return
	if not host or not host.on_station or host.silent():return
	var task=host.encounters
	var idle:bool=task.state==Events.IDLE and task.selected<0
	_at=Vector2(11.,12.) if flight_compact else Vector2(24.,147.)
	if Profile.touch_ui:_at+=data_origin()
	var expanded:bool=game.touch_deck.drawer_visible() if Profile.touch_ui else (not flight_compact or game.flight_display.drawer_open)
	var wind_alert:bool=host.weather.enabled and (host.cloud>.41 or host.wind.length()>10.)
	if flight_compact:
		if idle and not expanded:
			if Profile.touch_ui and not immersive:
				_text(16.,30.,245.,game.stage.area,17,INK,bold)
				_text(16.,55.,253.,"地标   %d / 3    + %d CR"%[game.run.count_marks(),game.run.paid],15,SKY,regular)
				if wind_alert:_wind(83.)
				elif game.pilot.clock<4.:_text(16.,83.,255.,"更多 · 呼叫    搜索隐藏地标",15,INK,bold)
				return
			if wind_alert:
				wash(Rect2(_at+Vector2(-11.,7.),Vector2(305.,39.)))
				_wind(32.)
			elif not immersive and game.pilot.clock<4.:
				_keycap(30.)
				_text(48.,30.,180.,"搜索隐藏地标",15,INK,bold)
			return
		var h:=76. if idle or (task.state==Events.IDLE and not (expanded or wind_alert)) else 122.
		wash(Rect2(_at+Vector2(-11.,6.),Vector2(305.,h-6.)),false,.63)
	else:
		draw_style_box(_panel,Rect2(_at,Vector2(280.,76. if idle else 122.)))
	if task.state==Events.IDLE:
		var done:=int(host.known[0])+int(host.known[1])
		_keycap(29.)
		if idle:
			_text(48.,29.,150.,"搜索隐藏地标",15,INK,bold)
			_text(190.,29.,72.,"%d / 2"%done,16,SKY,gauge,true)
			_wind(59.)
			return
		var slot:int=task.selected
		var found:bool=host.known[slot]
		var name_id:int=host.region*2+slot
		_text(48.,29.,146.,Sites.TITLES[name_id],16,INK,bold)
		_text(188.,29.,75.,"已记录" if found else "+%d CR"%Profile.SITE_REWARD,14,SKY if found else AMBER,regular,true)
		_navigation(task.nav_point(),SKY if found else ACTIVE,58.)
		if flight_compact and not (expanded or wind_alert):return
		draw_line(_at+Vector2(18.,73.),_at+Vector2(260.,73.),LINE,1.)
		_wind(101.)
		return
	var color:=ACTIVE
	if task.state==Events.OFFER:color=AMBER
	if task.state==Events.REPORT and not task.success:color=WARN
	_symbol(Vector2(26.,24.),task.id,color)
	_text(47.,30.,136.,task.headline,16,INK,bold)
	if task.state==Events.REPORT:
		_text(185.,30.,78.,str(task.score),18,color,gauge,true)
		_text(18.,62.,245.,task.hint,17,color,bold)
		_wind(99.)
		return
	_text(192.,30.,70.,"%.1f s"%task.remaining,17,WARN if task.remaining<7. else color,gauge,true)
	if task.state==Events.OFFER:
		_keycap(62.)
		_text(47.,62.,137.,"接收   ·   "+task.hint,14,INK,regular)
		_text(190.,62.,72.,"+%d CR"%task.credit,15,color,gauge,true)
		_navigation(task.nav_point(),color,92.)
		_bar(task.fraction,color)
		return
	if task.id==3:
		color=ACTIVE if task.wide<=Events.DROP_RADIUS else AMBER
		_drop(task.projection,color)
	_navigation(task.nav_point(),color,56.)
	_text(18.,86.,244.,task.hint.replace("J   ",_button()+"   "),14,color,bold)
	_text(162.,113.,100.,task.readout(),14,INK,regular,true)
	var start:=_at+Vector2(17.,107.)
	draw_line(start,start+Vector2.RIGHT*138.,LINE,3.)
	if task.fraction>.01:draw_line(start,start+Vector2.RIGHT*138.*task.fraction,color,3.)
