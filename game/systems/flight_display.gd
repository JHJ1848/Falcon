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
var drawer_open := false
var slide := 0.
var _mode_until := 0.
var _auto := false

func _ready():
	mouse_filter=MOUSE_FILTER_IGNORE
	drawer_open=not compact
	slide=float(drawer_open)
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

func _unhandled_input(event:InputEvent):
	if not is_visible_in_tree() or Profile.touch_ui or not game.flight_input.enabled:return
	var key:bool = event is InputEventKey and event.keycode==KEY_F4 and not event.alt_pressed
	var mouse:bool = event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_MIDDLE
	var pad:bool = event is InputEventJoypadButton and event.button_index==JOY_BUTTON_LEFT_STICK
	if not (key or mouse or pad) or not event.is_pressed() or event.is_echo():return
	if pad:game.controller.device=event.device
	drawer_open=not drawer_open
	get_viewport().set_input_as_handled()

func sample():
	visible=game.flight_input.enabled and not (game.pilot.failed or game.pilot.victory)
	if not is_visible_in_tree():return
	axes=game.flight_input.stick
	thrust=game.flight_input.boost or game.pilot.burn_command
	if game.airfield and game.airfield.time<time:_mode_until=0.
	time=game.airfield.time if game.airfield else game.pilot.clock
	if not Profile.touch_ui:
		if _auto!=game.pilot.computer.enabled:
			_auto=game.pilot.computer.enabled
			_mode_until=time+1.9
		var dest:=float(drawer_open)
		slide=dest if Profile.still or not Profile.shake else move_toward(slide,dest,6.*get_process_delta_time())
		if slide>0.:model.drive(axes,thrust)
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
	var goal_mark:=Vector2.INF
	if game.pilot.navigating and (not game.airfield or game.airfield.enroute):goal_mark=_finish(game.pilot)
	if Profile.touch_ui:return
	_pointer()
	var offset:=smoothstep(0.,1.,slide)
	if compact and game.airfield and game.airfield.phase==game.airfield.Phase.FLIGHT:_flight_data(game.pilot,goal_mark)
	if slide<.01:_transients(game.pilot)
	if not immersive or slide>0. or time<5.:
		var tab:=Vector2(size.x-20.-offset*216.,size.y*.5)
		wash(Rect2(tab-Vector2(26,19),Vector2(46,38)),true,.56)
		var dir:=1. if drawer_open else -1.
		for side in [-1.,1.]:
			hud_rule(tab+Vector2(dir*3.,-8.),tab+Vector2(-dir*2.,-8.+side*4.),SKY)
		readout_text(tab+Vector2(-16,13),32,"L3" if game.controller.device>=0 else "F4",14,INK,gauge,HORIZONTAL_ALIGNMENT_CENTER)
	if slide<=0.:return
	draw_set_transform(Vector2(size.x+102.-offset*224.,size.y*.5))
	if compact:_summary(game.pilot)
	_console()
	draw_set_transform(Vector2.ZERO)

func _flight_data(p,goal_mark:Vector2):
	if game.viewmode==4:return # The two physical tapes already carry these values.
	var ground:float=game.airfield.deck_height(p.actual)
	var agl:float=maxf(0.,p.actual.y-ground)
	var velocity:Vector3=p.heading*p.speed+p.systems.slip
	if not immersive and game.viewmode==0 and Profile.guides>0 and not game.airfield.guidance and not game.operation:
		# The velocity vector includes slip. A head turn moves the cue off the
		# nose; the marker is never glued to the camera or the mouse cursor.
		var eye:Camera3D=game.cam
		var target:Vector3=eye.global_position+velocity
		if not eye.is_position_behind(target):
			var at:=eye.unproject_position(target)
			if Rect2(120.,116.,size.x-240.,size.y-256.).has_point(at) and at.distance_squared_to(goal_mark)>28.*28.:
				draw_arc(at,5.,0.,TAU,24,Color(HUD_SHADE,.7),3.5,true)
				draw_arc(at,5.,0.,TAU,24,PHOSPHOR,1.45,true)
				for dir:Vector2 in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP]:
					hud_rule(at+dir*5.,at+dir*(10. if dir.y else 15.),PHOSPHOR)
	if immersive and not drawer_open and agl>12. and not (game.airfield.guidance or p.stalling or thrust or p.cooling or game.operation):return
	var base:=size.y-47.
	var right:=size.x-30.
	var speed_ink:=WARN if p.stalling else INK
	var alt_ink:=WARN if agl<6. else INK
	var slow:bool=game.airfield.guidance
	var power:Color=WARN if p.cooling else (AMBER if thrust else PHOSPHOR)
	for side in [false,true]:
		wash(Rect2(size.x-202. if side else 0.,base-38.,202.,62.),side,.54)
	readout_text(Vector2(27.,base),84,"%.0f"%(p.speed*3.6),31,speed_ink)
	readout_text(Vector2(105.,base-1.),53,"km/h",15,MUTED)
	# The power line is the available afterburner reserve, not the throttle.
	hud_rule(Vector2(30.,base+12),Vector2(144.,base+12),Color(INK,.34),2.)
	var reserve:float=clampf(p.energy,0.,1.)
	if reserve>.001:hud_rule(Vector2(30.,base+12),Vector2(30.+reserve*114.,base+12),power,2.)
	if p.cooling or thrust or p.throttle_trim>=0.:
		var detail:String="冷却" if p.cooling else ("加力" if thrust else "THR %d%%"%roundi(p.throttle_trim*100.))
		readout_text(Vector2(155.,base+16.),96,detail,14,power)
	var height:="%.1f" % agl if agl<100. else "%.0f"%agl
	readout_text(Vector2(right-175.,base),119,height,30,alt_ink,gauge,HORIZONTAL_ALIGNMENT_RIGHT)
	readout_text(Vector2(right-51.,base-2.),51,"m AGL",14,MUTED,gauge,HORIZONTAL_ALIGNMENT_RIGHT)
	var sink:=WARN if slow and velocity.y < -6. else PHOSPHOR
	readout_text(Vector2(right-114.,base+17.),114,"%+.1f m/s"%velocity.y,14,sink,gauge,HORIZONTAL_ALIGNMENT_RIGHT)

# When folded away there are no empty Q/E slots, no idle actuator bar and
# no status popups for an unchanged control. Warnings have their own lane.
func _transients(p):
	var y:=size.y*.30 if game.viewmode==4 else size.y*.5+52.
	var x:=size.x-180.
	if time<_mode_until and _mode_until-time<=1.9:
		readout_text(Vector2(x,y),148,("LB" if game.controller.device>=0 else "F1")+("   自动" if _auto else "   手动"),15,PHOSPHOR if _auto else AMBER,bold,HORIZONTAL_ALIGNMENT_RIGHT)
		y+=28.
	if game.airframe==0 and (p.fold>.001 or p.request.z>.001):
		draw_set_transform(Vector2(size.x-110.,y-62.))
		wash(Rect2(-116.,40.,226.,46.),true,.67)
		_sweep()
		draw_set_transform(Vector2.ZERO)
		y+=42.
	for slot in 2:
		var id:int=game.airframe*2+slot
		var active:bool=p.skills.active==id
		var left:float=p.skills.remaining if active else p.skills.cooldown[slot]
		if left<=0.:continue
		var tint:Color=Abilities.KIT[id].color if active else MUTED
		var fraction:float=left/p.skills.duration(id) if active else 1.-left/p.skills.reset_time(id)
		var name_:String=Abilities.KIT[id].title if active else "冷却"
		readout_text(Vector2(x,y),148,"%s   %s   %.1f"%["QE"[slot],name_,left],15,tint,bold,HORIZONTAL_ALIGNMENT_RIGHT)
		hud_rule(Vector2(x+22.,y+7.),Vector2(x+148.,y+7.),Color(INK,.3))
		hud_rule(Vector2(x+22.,y+7.),Vector2(x+22.+126.*fraction,y+7.),tint)
		y+=30.

func _summary(p):
	var f=game.airfield
	var first:="M %.2f      %+.1f G"%[p.speed/343.,p.gforce]
	var second:="N1 %d%%      %.0f kg"%[roundi(p.engine.n1*100.),p.engine.fuel_kg]
	if f.phase!=f.Phase.FLIGHT:first=["CV–18   /   PRI","118.35   MHz","119.45   MHz"][f.region]
	# A single pane runs flush to the screen edge. Keep the stick, engine
	# and flight information on the same glass, separated by two hairlines.
	var edge:=Color(HUD_SHADE,.57)
	var inner:=Color(HUD_SHADE,.82)
	draw_polygon(PackedVector2Array([Vector2(-96,-244),Vector2(122,-244),Vector2(122,244),Vector2(-96,244)]),
		PackedColorArray([edge,inner,inner,edge]))
	draw_line(Vector2(-96,-244),Vector2(-96,244),Color(PHOSPHOR,.36),1.)
	for side in [-1.,1.]:
		var end:=Vector2(-96,side*244.)
		draw_line(end,end+Vector2(18,0),PHOSPHOR,1.5)
		draw_line(Vector2(-78,side*184.),Vector2(79,side*184.),Color(PHOSPHOR,.27),1.)
	readout_text(Vector2(-88,-222),176,first,16,SKY,gauge,HORIZONTAL_ALIGNMENT_CENTER)
	readout_text(Vector2(-88,-201),176,second,15,INK,gauge,HORIZONTAL_ALIGNMENT_CENTER)
	var extra:="%.1f kN    %.2f kg/s"%[2.*p.engine.thrust,2.*p.engine.flow]
	var status:="HDG %03d°     %+.1f°"%[roundi(fposmod(rad_to_deg(p.yaw),360.))%360,rad_to_deg(p.bank)]
	if game.operation:
		extra="任务积分   %d"%game.operation.score
		status="完成奖励   + %d CR"%Profile.logbook.bounty(Profile.operation)
	elif not game.classic and game.stage.get("free",false):
		extra=game.stage.area+"    %.2f km"%(game.run.traveled*.001)
		status="地标   %d / 3     + %d CR"%[game.run.count_marks(),game.run.paid]
	elif not game.classic:
		extra=route_name(game.stage)
		status="%d   /   "%game.run.score+("接力  %.1f km"%((game.relay_distance+game.pilot.progress()*game.stage.length)*.001) if game.stage.relay else "≤ %.1f s"%game.stage.par)
	readout_text(Vector2(-90,210),180,extra,15,INK,bold,HORIZONTAL_ALIGNMENT_CENTER)
	readout_text(Vector2(-90,231),180,status,14,SKY,regular,HORIZONTAL_ALIGNMENT_CENTER)

# The cursor and edge strips read the same stick signal, with no mouse button
# requirement. Leave the centre unobstructed at neutral.
func _pointer():
	if axes.length_squared()<.001:return
	var origin:=size*Vector2(.5,.425)
	var point:=origin+Vector2(axes.x,-axes.y)*minf(128.,size.y*.17)
	if compact:
		var dir:=(point-origin).normalized()
		for sign_ in [-1.,1.]:
			hud_rule(point,point-5.*dir+sign_*dir.orthogonal()*5.,PHOSPHOR,1.6)
		if not immersive:draw_circle(origin,1.8,Color(INK,.88),true,-1.,true)
		return
	draw_dashed_line(origin,point,Color(DARK,.6),3.,5.,true,true)
	draw_dashed_line(origin,point,Color(CYAN,.74),1.2,5.,true,true)
	draw_circle(origin,2.,INK,true,-1.,true)
	draw_circle(point,8.,Color(DARK,.65),true,-1.,true)
	for i in 4:
		var start:=PI*.5*i+.18
		draw_arc(point,7.,start,start+1.21,10,CYAN,1.9,true)
	draw_circle(point,1.8,INK,true,-1.,true)

func _finish_mark(at:Vector2,aim:Vector2,offscreen:bool,offset:Vector3,distance:float):
	var tint:=AMBER if offscreen else SKY
	if offscreen:
		var dir:=(aim-at).normalized()
		for side in [-1.,1.]:
			hud_rule(at+dir*5.,at-dir*5.+dir.orthogonal()*side*7.,tint,2.)
	else:
		for side in [-1.,1.]:
			for vertical in [-1.,1.]:
				hud_rule(at+Vector2(side*10.,0.),at+Vector2(0.,vertical*10.),tint)
	if immersive and not offscreen and distance>550.:return
	var label:="%.2f km"%(distance*.001) if distance>=1000. else "%d m"%ceili(distance)
	if absf(offset.y)>Course.FINISH_RADIUS:
		label+=("  ↑" if offset.y>0. else "  ↓")+"%d"%roundi(absf(offset.y))
	readout_text(at+Vector2(-98.,-18.),196,label,15,tint,gauge,HORIZONTAL_ALIGNMENT_CENTER)

func _finish(p)->Vector2:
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
	var inset:=maxf(120.+slide*186.,236. if Profile.touch_ui else 0.)
	var upper:=166.
	if compact:
		# Keep a clamped distance label below stacked radio and fault text.
		upper=maxf(upper,notice_top()+(74. if game.airfield and game.airfield.time<game.airfield.hint_until else 42.))
	var at:=aim.clamp(Vector2(110.,upper),Vector2(size.x-inset,lower))
	var offscreen:=behind or aim.distance_squared_to(at)>1.
	var offset:Vector3=goal-p.actual
	var distance:=offset.length()
	var ink:=AMBER if offscreen else CYAN
	if compact:
		_finish_mark(at,aim,offscreen,offset,distance)
		return at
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
		return at
	var points:=PackedVector2Array()
	for i in 5:points.append(at+Vector2.UP.rotated(PI*.5*i)*19.)
	draw_polyline(points,DARK,4.,true)
	draw_polyline(points,ink,2.,true)
	# Checkered pennant inside the target reticle.
	draw_line(at+Vector2(-6.,-7.),at+Vector2(-6.,8.),INK,1.7,true)
	for x in 4:
		for y in 3:
			if (x+y)%2==0:draw_rect(Rect2(at+Vector2(x*3.-5.,y*3.-7.),Vector2(3.,3.)),INK)
	return at

# Work in the top edge's coordinate system. Each band gets its own
# shoulders, travelling highlights and a pair of cut-in arrowheads.
func _edge(origin:Vector2,angle:float,span:float,force:float):
	if force<=.001:return
	draw_set_transform(origin,angle)
	var tiers:=1+int(force>=.34)+int(force>=.68)
	if compact:
		for tier in tiers:
			var reach:=span*(.085+.055*force-.015*tier)
			var y:=2.+tier*4.
			var ink:=Color(RAILS[tier],(.46 if immersive else .70)+force*.22)
			for side in [-1.,1.]:
				var from:=Vector2(side*32.,y)
				var to:=Vector2(side*reach,y)
				hud_rule(from,to,ink,1.6)
				hud_rule(to,to+Vector2(side*7.,4.),ink,1.6)
		return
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
	if not compact:draw_style_box(bezel,Rect2(-94,-186,188,370))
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
	readout_text(Vector2(-48,62),78,"A" if game.controller.device>=0 else "SPACE",14,INK)
	readout_text(Vector2(25,62),51,"%d%%"%roundi(100.*amount),15,color,gauge,HORIZONTAL_ALIGNMENT_RIGHT)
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
