extends Control
## Game symbology. A helmet frame follows the eye, a combiner frame follows
## the cockpit. World cues always project into the selected frame first.
const Director=preload("res://systems/director.gd")
const INK_SHADER:Shader=preload("res://career/cockpit/visor_ink.gdshader")
const FOCUS=477.736
const GREEN=Color("70f7a2")
const WARN=Color("70f7a2")
static var _combiner_aperture:=PackedVector2Array([
	Vector2(-104.,161.),Vector2(-129.,66.),Vector2(-129.,-59.),Vector2(-122.,-71.),
	Vector2(-100.,-79.),Vector2(-60.,-83.),Vector2(0.,-85.),Vector2(60.,-83.),
	Vector2(100.,-79.),Vector2(122.,-71.),Vector2(129.,-59.),Vector2(129.,66.),Vector2(104.,161.)
])
var _font:Font
var _frame:=Basis.IDENTITY
var _anchor:=Basis.IDENTITY
var _glass:=false
var _level:=0.
var _face:=0.
var _nose:=Vector2.ZERO
var _fpm:=Vector2.ZERO
var _roll:=0.
var _v:=0.
var _speed:=0.
var _height:=0.
var _climb:=0.
var _g:=0.
var _aoa:=0.
var _alert:=""
var _scale:=1.
var _fade:=1.
var _minimal:=false
var _ink:ShaderMaterial
# 0 normal, 1 helmet NVC night vision, 2 DAS infrared. The host owns the image layer below this visor.
var sensor_mode:=0
var aviation:=false

func _init():
	mouse_filter=MOUSE_FILTER_IGNORE
	var digits:=SystemFont.new()
	digits.font_names=PackedStringArray(["Bahnschrift","Consolas","Segoe UI"])
	digits.font_weight=550
	digits.fallbacks=[preload("res://brand/NotoSansSC-Falcon.ttf")]
	_font=digits
	_ink=ShaderMaterial.new()
	_ink.shader=INK_SHADER
	material=_ink
	hide()

static func project_ray(direction:Vector3)->Vector2:
	if direction.z>=-.001:return Vector2.INF
	return Vector2(direction.x,-direction.y)*FOCUS/(-direction.z)

func sample(panel,deck:Basis,flight):
	visible=not (Profile.hud_off or flight.hide_instruments or flight.paused or flight.crash or flight.pilot.failed or flight.pilot.victory)
	if not visible:return
	_glass=Profile.cockpit_mode==1
	aviation=panel.aviation
	_anchor=deck if _glass else Basis.IDENTITY
	var down:=asin(clampf(deck.y.z,-1.,1.))
	_fade=1.-smoothstep(.14,.32,down) if not _glass and sensor_mode==0 else 1.
	if _glass:_fade=1.-smoothstep(.62,.81,acos(clampf(_anchor.z.z,-1.,1.)))
	if _fade<.01:
		hide()
		return
	self_modulate.a=Profile.hud_alpha*_fade
	_minimal=Profile.hud_layout==Profile.HudLayout.IMMERSIVE
	var cam:Camera3D=flight.cam
	_scale=get_viewport_rect().size.y/(2.*tan(deg_to_rad(cam.fov)*.5)*FOCUS)
	_frame=cam.global_basis.orthonormalized()*_anchor
	var body:Basis=flight.ship.global_basis.orthonormalized()
	var p=flight.pilot
	_ink.set_shader_parameter("sensor_mode",clampi(sensor_mode,0,2))
	var velocity:Vector3=p.track_velocity() if p.has_method(&"track_velocity") else p.heading*p.speed
	var relative:=_frame.transposed()
	_nose=project_ray(relative*(-body.z))
	_fpm=project_ray(relative*velocity.normalized()) if velocity.length_squared()>4. else Vector2.INF
	_roll=Director.attitude(body,_frame).z
	_level=Director.world_angle(_frame,_level)
	_v=asin(clampf(-_frame.z.y,-1.,1.))
	_face=fposmod(rad_to_deg(atan2(-_frame.z.x,_frame.z.z)),360.) if not _glass else fposmod(rad_to_deg(p.yaw),360.)
	_speed=p.speed*3.6
	_height=maxf(0.,p.actual.y-flight.airfield.deck_height(p.actual)) if not flight.airfield.on_ground() else 0.
	_climb=velocity.y
	_g=p.gforce
	_aoa=rad_to_deg(p.alpha)
	_alert=""
	if p.stalling:_alert="STALL"
	elif _climb < -6. and _height+_climb*1.55<5. and not flight.airfield.on_ground():_alert="PULL UP"
	elif body.y.y<-.15:_alert="INV"
	queue_redraw()

func _screen(pt:Vector2)->Vector2:
	if _glass and not Geometry2D.is_point_in_polygon(pt,_combiner_aperture):return Vector2.INF
	return project_ray(_anchor*Vector3(pt.x,-pt.y,-FOCUS)) if _glass else pt

func _line(a:Vector2,b:Vector2,col:Color=GREEN,w:=1.25):
	var x:=_screen(a)
	var y:=_screen(b)
	if not x.is_finite() or not y.is_finite():return
	var halo:=Color(col.r,col.g,col.b,col.a*.11)
	draw_line(x,y,halo,w+1.8,true)
	draw_line(x,y,col,w+0.15,true)

func _text(at:Vector2,caption:String,pt:int=14,col:Color=GREEN):
	var measured:=_font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x
	var box_width:=measured+7.
	if _glass:
		var half_x:=box_width*.5
		var half_y:=pt*.56
		for corner in [Vector2(-half_x,-half_y),Vector2(half_x,-half_y),Vector2(-half_x,half_y),Vector2(half_x,half_y)]:
			if not Geometry2D.is_point_in_polygon(at+corner,_combiner_aperture):return
	var center:=_screen(at)
	if not center.is_finite():return
	var start:=center+Vector2(-box_width*.5,pt*.34)
	var halo:=Color(col.r,col.g,col.b,col.a*.12)
	draw_string_outline(_font,start,caption,HORIZONTAL_ALIGNMENT_LEFT,box_width,pt,1,halo)
	draw_string(_font,start,caption,HORIZONTAL_ALIGNMENT_LEFT,box_width,pt,col)

func _ladder():
	if absf(_v)>1.515:return
	var centre:=roundi(rad_to_deg(_v)/5.)
	var span:=61. if _glass else 83.
	for i in range(centre-3,centre+4):
		var angle:=i*5
		if absi(angle)>=90:continue
		var y:=Director.tick_y(_v,angle,FOCUS)
		if absf(y)>span:continue
		var ink:=Color(GREEN,(1.-smoothstep(span*.75,span,absf(y)))*(.92 if i==0 else .72))
		for s:float in [-1.,1.]:
			var a:=Vector2(s*25.,y).rotated(_level)
			var b:=Vector2(s*(59. if i==0 else 44.),y).rotated(_level)
			if absf(b.y)>span:continue
			if _fpm.is_finite() and Geometry2D.get_closest_point_to_segment(_fpm,a,b).distance_to(_fpm)<12.:continue
			if i>=0:_line(a,b,ink)
			else:
				_line(a,a.lerp(b,.38),ink)
				_line(a.lerp(b,.62),b,ink)
			if i==0:continue
			_line(b,b+Vector2(0.,signf(i)*4.).rotated(_level),ink)
			if not _minimal and s>0 and absf(b.y)<span-13.:
				_text(b+Vector2(14.,0.).rotated(_level),str(angle),14,ink)

func _flight_marks():
	var limit:=Vector2(66.,61.) if _glass else Vector2(104.,83.)
	var markers_merged:=false
	if _nose.is_finite() and _fpm.is_finite():
		var nose_off:=absf(_nose.x)>limit.x or absf(_nose.y)>limit.y
		var path_off:=absf(_fpm.x)>limit.x or absf(_fpm.y)>limit.y
		markers_merged=nose_off and path_off and _nose.normalized().dot(_fpm.normalized())>.985
	if _nose.is_finite() and not markers_merged:
		if absf(_nose.x)<limit.x and absf(_nose.y)<limit.y:
			for s:float in [-1.,1.]:
				var a:=_nose+Vector2(s*4.,0.).rotated(_roll)
				var b:=_nose+Vector2(s*10.,4.).rotated(_roll)
				_line(a,b)
				_line(b,_nose+Vector2(s*16.,0.).rotated(_roll))
				_line(_nose+Vector2(s*16.,0.).rotated(_roll),_nose+Vector2(s*25.,0.).rotated(_roll))
		elif not _glass:_edge_cue(_nose,limit)
	if not _fpm.is_finite():return
	if absf(_fpm.x)>limit.x or absf(_fpm.y)>limit.y:
		if not _glass:_edge_cue(_fpm,limit)
		return
	var centre:=_screen(_fpm)
	if not centre.is_finite():return
	var halo:=Color(GREEN.r,GREEN.g,GREEN.b,GREEN.a*.12)
	draw_arc(centre,6.,0.,TAU,24,halo,3.5,true)
	draw_arc(centre,6.,0.,TAU,24,GREEN,1.7,true)
	for delta in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP]:
		_line(_fpm+delta*5.,_fpm+delta*(9. if delta.y else 13.))

func _edge_cue(point:Vector2,limit:Vector2):
	if point.length_squared()<.001:return
	var reach:=minf(limit.x/maxf(absf(point.x),.001),limit.y/maxf(absf(point.y),.001))*.94
	var tip:=point*reach
	var direction:=point.normalized()
	for side:float in [-1.,1.]:
		_line(tip,tip-direction*7.+direction.orthogonal()*side*4.5,GREEN,1.15)

func _heading():
	var y:=-57. if _glass else -96.
	var factor:=4.3 if _glass else 6.3
	var middle:=roundi(_face/5.)
	for i in range(middle-3,middle+4):
		var x:=(i*5.-_face)*factor
		if absf(x)>factor*14.:continue
		_line(Vector2(x,y),Vector2(x,y-(9. if i%2==0 else 5.5)),GREEN,1.45)
		if i%2==0:_text(Vector2(x,y-17.),"%02d"%posmod(i/2,36),15)
	for s:float in [-1.,1.]:_line(Vector2(0.,y+2.),Vector2(s*4.,y+7.))

func _sensor_status():
	if sensor_mode<=0:return
	var label:="NV" if sensor_mode==1 else "DAS"
	var at:=Vector2(-116.,-74.) if not _glass else Vector2(76.,132.)
	_text(at,label,12,GREEN)

func _tape(side:float,value:float,unit:String):
	var mid:=Vector2(side*(94. if _glass else 140.),0.)
	var half:=Vector2(24. if _glass else 28.,12.)
	var a:=mid-half
	var b:=mid+half
	_line(a,Vector2(b.x,a.y))
	_line(Vector2(b.x,a.y),b)
	_line(b,Vector2(a.x,b.y))
	_line(Vector2(a.x,b.y),a)
	_text(mid,str(roundi(value)),21 if value<999.5 else (17 if value<9999.5 else 14))
	_text(mid+Vector2(0,-25),unit,14)
	if _minimal or _glass:return
	var step:=(10. if side<0 else 50.) if aviation else (20. if side<0 or value>250. else 10.)
	var pos:=roundi(value/step)
	for i in range(maxi(0,pos-5),pos+6):
		var y:=(value/step-i)*13.
		if absf(y)>64. or absf(y)<15.:continue
		var edge:=Vector2(side*111.,y)
		_line(edge,edge+Vector2(side*(10. if i%2==0 else 5.),0.),Color(GREEN,.9),1.3)
	var climb_label:="%+d FPM"%roundi(_climb*60./.3048) if aviation else "%+d M/S"%roundi(_climb)
	_text(mid+Vector2(0,29),"M %.2f"%(_speed/3.6/343.) if side<0 else climb_label,13 if aviation and side>0 else 15)

func _draw():
	draw_set_transform(get_viewport_rect().size*.5,0.,Vector2.ONE*_scale)
	if not _minimal:_ladder()
	_heading()
	_tape(-1.,_speed/1.852 if aviation else _speed,"KT" if aviation else "KM/H")
	_tape(1.,_height/.3048 if aviation else _height,"AGL FT" if aviation else "AGL M")
	_flight_marks()
	_sensor_status()
	if not _alert.is_empty():_text(Vector2(0,79),_alert,18,WARN)
	if not _glass and not _minimal:
		_text(Vector2(-125.,87.),"%.1f G"%_g,15)
		_text(Vector2(125.,87.),"AOA %.1f"%_aoa,15)
