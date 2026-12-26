extends "res://career/instrument_style.gd"

const Course=preload("res://course.gd")
const Abilities=preload("res://systems/abilities.gd")
const CYAN=Color("5ee6ff")
const DARK=Color("061824")
const OUTLINE=Color(.39,.8,.95,.5)
const RAILS=[Color("4eafff"),Color("55eeff"),Color("e1ffff")]
const Stick=preload("res://systems/stick_view.gd")
var model:Stick
var mask:=ColorRect.new()
var shader:=ShaderMaterial.new()
var axes:=Vector2.ZERO
var thrust:=false
var time:=0.
var plate:=surface(Color(.013,.047,.076,.74),Color(EDGE,.32),12)
var bezel:=backplate()
var keycap:=surface(DARK,CYAN,5)

func _ready():
	mouse_filter=MOUSE_FILTER_IGNORE
	if not Profile.touch_ui:
		model=Stick.new()
		add_child(model)
	add_child(mask)
	mask.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mask.mouse_filter=MOUSE_FILTER_IGNORE
	mask.z_index=-1
	shader.shader=preload("res://systems/flight_mask.gdshader")
	shader.set_shader_parameter("economy_fx",Profile.low_fx())
	mask.material=shader
	hide()

func sample():
	visible=game.flight_input.enabled and not (game.pilot.failed or game.pilot.victory)
	if not is_visible_in_tree():return
	axes=game.flight_input.stick
	thrust=game.flight_input.boost or game.pilot.burn_command
	time=game.airfield.time if game.airfield else game.pilot.clock
	if not Profile.touch_ui:model.drive(axes,thrust)
	_mask(game.pilot.skills,game.pilot.engine.burner)
	queue_redraw()

func _mask(skills,burn:float):
	var id:int=skills.active
	var amount:=burn*.27
	var start:=0.
	var color:=AMBER
	if id>=0:
		var info:Dictionary=Abilities.KIT[id]
		var age:float=skills.duration(id)-skills.remaining
		amount=smoothstep(0.,.13,age)*smoothstep(0.,.42,skills.remaining)
		start=1.-smoothstep(0.,.6,age)
		color=info.color
	mask.visible=amount>.002
	if not mask.visible:return
	shader.set_shader_parameter("system_id",id)
	shader.set_shader_parameter("tint",color)
	shader.set_shader_parameter("strength",amount)
	shader.set_shader_parameter("phase",time if Profile.shake else 0.)
	shader.set_shader_parameter("ignition",start if Profile.shake else 0.)

func _draw():
	if not game:return
	_edge(Vector2(size.x*.5,0.),0.,size.x,axes.y)
	_edge(Vector2(size.x*.5,size.y),PI,size.x,-axes.y)
	_edge(Vector2(0.,size.y*.5),-PI*.5,size.y,-axes.x)
	_edge(Vector2(size.x,size.y*.5),PI*.5,size.y,axes.x)
	draw_set_transform(Vector2.ZERO)
	if game.pilot.navigating and (not game.airfield or game.airfield.enroute):_finish(game.pilot)
	if Profile.touch_ui:return
	_pointer()
	draw_set_transform(Vector2(size.x-122.,size.y*.5))
	_console()
	draw_set_transform(Vector2.ZERO)

# The cursor and edge strips read the same stick signal, with no mouse button
# requirement. Leave the centre unobstructed at neutral.
func _pointer():
	if axes.length_squared()<.001:return
	var origin:=size*Vector2(.5,.425)
	var point:=origin+Vector2(axes.x,-axes.y)*minf(128.,size.y*.17)
	draw_dashed_line(origin,point,Color(DARK,.6),3.,5.,true,true)
	draw_dashed_line(origin,point,Color(CYAN,.74),1.2,5.,true,true)
	draw_circle(origin,2.,INK,true,-1.,true)
	draw_circle(point,8.,Color(DARK,.65),true,-1.,true)
	for i in 4:
		var start:=PI*.5*i+.18
		draw_arc(point,7.,start,start+1.21,10,CYAN,1.9,true)
	draw_circle(point,1.8,INK,true,-1.,true)

func _finish(p):
	var goal:Vector3=p.destination
	var camera:Camera3D=game.cam
	var relative:Vector3=camera.to_local(goal)
	var behind:=relative.z>=-.01
	var origin:=size*.5
	var aim:Vector2
	if behind:
		# Point towards the shorter turn, even when the marker is behind the
		# camera. Projecting a rear target would mirror the steering cue.
		aim=origin+Vector2(size.x if relative.x>=0. else -size.x,0.)
	else:aim=camera.unproject_position(goal)
	var lower:=size.y*(.55 if game.viewmode==4 else .72)
	var at:=aim.clamp(Vector2(110.,166.),Vector2(size.x-300.,lower))
	var offscreen:=behind or aim.distance_squared_to(at)>1.
	var offset:Vector3=goal-p.actual
	var distance:=offset.length()
	var ink:=AMBER if offscreen else CYAN
	var label:="终点  "+("%.2f km"%(distance*.001) if distance>=1000. else "%d m"%ceili(distance))
	if absf(offset.y)>Course.FINISH_RADIUS:
		label+=("  ↑" if offset.y>0. else "  ↓")+"%d m"%roundi(absf(offset.y))
	var width:=bold.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x+22.
	var anchor:=at+Vector2(-width*.5,-52.)
	draw_style_box(plate,Rect2(anchor,Vector2(width,27.)))
	_type(anchor.x,anchor.y+19.,width,label,15,ink,bold,HORIZONTAL_ALIGNMENT_CENTER)
	draw_circle(at,16.,Color(DARK,.72),true,-1.,true)
	if offscreen:
		var angle:=(aim-at).angle()
		var dir:=Vector2.RIGHT.rotated(angle)
		var side:=dir.orthogonal()
		draw_polyline(PackedVector2Array([at-dir*4.+side*8.,at+dir*7.,at-dir*4.-side*8.]),ink,3.,true)
		return
	var points:=PackedVector2Array()
	for i in 5:points.append(at+Vector2.UP.rotated(PI*.5*i)*19.)
	draw_polyline(points,DARK,4.,true)
	draw_polyline(points,ink,2.,true)
	# Checkered pennant inside the target reticle.
	draw_line(at+Vector2(-6.,-7.),at+Vector2(-6.,8.),INK,1.7,true)
	for x in 4:
		for y in 3:
			if (x+y)%2==0:draw_rect(Rect2(at+Vector2(x*3.-5.,y*3.-7.),Vector2(3.,3.)),INK)

# Work in the top edge's coordinate system. Each band gets its own
# shoulders, travelling highlights and a pair of cut-in arrowheads.
func _edge(origin:Vector2,angle:float,span:float,force:float):
	if force<=.001:return
	draw_set_transform(origin,angle)
	var tiers:=1+int(force>=.34)+int(force>=.68)
	for tier in tiers:
		var y:=2.5+tier*7.
		var reach:=span*(.26+.105*force-.042*tier)
		var ink:Color=RAILS[tier]
		for side in [-1.,1.]:
			var a:=Vector2(side*21.,y)
			var b:=Vector2(side*(reach-25.),y)
			var c:=Vector2(side*(reach-17.),y+5.)
			var path:=PackedVector2Array([a,b,c,Vector2(side*reach,y+5.)])
			draw_polyline(path,Color(DARK,.70),5.4,true)
			draw_polyline(path,Color(ink,.19),10.,true)
			draw_polyline(path,Color(ink,.89),2.7,true)
			var pulse:=fposmod(time*.94+float(tier)*.19,1.) if Profile.shake else .45
			var x:=lerpf(26.,reach-60.,pulse)
			draw_line(Vector2(x*side,y),Vector2((x+28.)*side,y),INK,2.,true)
			for i in 4:
				var start:=Vector2((reach+5.+7.*i)*side,y+7.)
				draw_line(start,start+Vector2(3.*side,-5.),Color(ink,.94-.18*i),3.,true)
		var arrow:=PackedVector2Array([Vector2(-15.,y+5.),Vector2(0.,y),Vector2(15.,y+5.)])
		draw_polyline(arrow,Color(DARK,.7),5.,true)
		draw_polyline(arrow,ink,3.,true)

func _type(x:float,y:float,w:float,value:String,pt:int,tint:Color,font:Font,align:=HORIZONTAL_ALIGNMENT_LEFT):
	draw_string(font,Vector2(x,y),value,align,w,pt,tint)

func _console():
	draw_style_box(bezel,Rect2(-94,-186,188,370))
	var computer=game.pilot.computer
	var hue:=CYAN if computer.enabled else AMBER
	var mode:=preload("res://menu/icons/director.svg") if computer.enabled else preload("res://menu/icons/manual.svg")
	draw_texture_rect(mode,Rect2(-75,-166,21,21),false,hue)
	_type(-49,-150,42,"自动" if computer.enabled else "手动",16,hue,bold)
	_type(-7,-150,32,"LB" if game.controller.device>=0 else "F1",15,INK,gauge)
	if computer.guard:
		var tint:=AMBER if computer.pullup>0. else (Color(MUTED,.46) if computer.spent else CYAN)
		draw_texture_rect(preload("res://menu/icons/shield.svg"),Rect2(42,-166,20,20),false,tint)
		_type(64,-150,13,"0" if computer.spent else "1",14,tint,gauge)
	else:
		draw_texture_rect(preload("res://menu/icons/launch.svg"),Rect2(54,-166,21,21),false,AMBER if thrust else MUTED)
	var center:=Vector2(0,-60)
	draw_circle(center,73.,Color(DARK,.59),true,-1.,true)
	for side in [-1.,1.]:
		for i in range(-7,8):
			var dir:=Vector2(side,0.).rotated(i*.145)
			var length:=9. if i%3==0 else 4.
			draw_line(center+dir*(78.-length),center+dir*78.,OUTLINE,1.35,true)
		draw_arc(center,66.,side*PI*.5-.71,side*PI*.5+.71,28,OUTLINE,1.,true)
	draw_texture_rect(model.get_texture(),Rect2(center-Vector2.ONE*87.,Vector2.ONE*174.),false)
	# Independent traces show the signs even when the grip is foreshortened.
	var dot:=Vector2(axes.x*62.,-axes.y*64.)
	for edge in [-1.,1.]:
		var x:float=edge*80.
		draw_line(center+Vector2(x,0.),center+Vector2(x,dot.y),CYAN,2.,true)
		draw_rect(Rect2(x-2.,center.y+dot.y-2.,4.,4.),INK)
	draw_line(Vector2(-62,36),Vector2(62,36),OUTLINE,1.)
	draw_line(Vector2(0,36),Vector2(dot.x,36),CYAN,2.)
	draw_rect(Rect2(dot.x-2.,33,4,6),INK)
	if game.airframe==0:_sweep()
	else:
		_type(-76,69,76,"X  %+d"%roundi(axes.x*100.),15,SKY,gauge)
		_type(0,69,76,"Y  %+d"%roundi(axes.y*100.),15,SKY,gauge,HORIZONTAL_ALIGNMENT_RIGHT)
	for slot in 2:_ability(slot,96.+slot*40.)

func _sweep():
	# Drive both directions from the actuator, including a mid-stroke release.
	var amount:float=clampf(game.pilot.fold,0.,1.)
	var moving:bool=absf(game.pilot.request.z-amount)>.001
	var color:=AMBER if moving else (CYAN if amount>.99 else MUTED)
	draw_texture_rect(preload("res://menu/icons/sweep.svg"),Rect2(-76,46,21,21),false,color)
	_type(-48,62,78,"A" if game.controller.device>=0 else "SPACE",14,INK,gauge)
	_type(25,62,51,"%d%%"%roundi(100.*amount),15,color,gauge,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in 12:
		var x:float=-76.+13.*i
		draw_rect(Rect2(x,72.,9.,5.),EDGE)
		draw_rect(Rect2(x,72.,9.*clampf(amount*12.-i,0.,1.),5.),color)

func _ability(slot:int,y:float):
	var skills=game.pilot.skills
	var id:int=game.airframe*2+slot
	var spec:Dictionary=Abilities.KIT[id]
	var active:bool=skills.active==id
	var left:float=skills.remaining if active else skills.cooldown[slot]
	var ready:bool=left<=0. and game.skills_available()
	var hue:Color=spec.color if active or ready else MUTED
	var fill:float=left/skills.duration(id) if active else 1.-left/skills.reset_time(id)
	keycap.bg_color=hue if active else DARK
	keycap.border_color=Color(hue,.96 if ready or active else .34)
	draw_style_box(keycap,Rect2(-76,y,26,26))
	_type(-76,y+19.,26,"QE"[slot],17,DARK if active else hue,gauge,HORIZONTAL_ALIGNMENT_CENTER)
	_type(-42,y+16.,72,spec.title,15,hue if active else INK,bold)
	if left>0.:
		_type(26,y+16.,50,"%.1fs"%left,13,hue,gauge,HORIZONTAL_ALIGNMENT_RIGHT)
	else:
		draw_texture_rect(preload("res://menu/icons/check.svg") if ready else preload("res://menu/icons/lock.svg"),Rect2(59,y+1,17,17),false,hue)
	draw_rect(Rect2(-42,y+23,118,2.5),EDGE)
	draw_rect(Rect2(-42,y+23,118*fill,2.5),hue)
