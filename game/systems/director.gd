extends RefCounted
## Concentric attitude indicator. The aircraft datum and world ladder are
## separate rotations. Positive CanvasItem angles run clockwise (screen Y down).
const Layout=preload("res://systems/hud_layout.gd")
const MINT=Color("98ffde")
const COOL=Color("7cedff")
const CAUTION=Color("ffc479")
const SHADE=Color("031522")
var last_roll:=0.
var last_datum:=0.
var last_level:=0.
var bright:=.5
var pixel:=1.

static func roll_of(body:Basis,fallback:float)->float:
	if Vector2(body.x.y,body.y.y).length_squared()<.000001:return fallback
	return atan2(body.x.y,body.y.y)

static func world_angle(view:Basis,previous:=0.)->float:
	# The screen normal to the horizon is world up projected onto the
	# camera's image plane. A head turn changes that plane, not the airframe.
	return previous+angle_difference(previous,roll_of(view,previous))

static func attitude(body:Basis,view:Basis,previous:=Vector2.ZERO)->Vector3:
	# Remove swing between the camera ray and the nose, retaining only twist
	# about the sight line. This parallel transport also works when glancing.
	# Use the result only for the datum, never to tilt the horizon a second time.
	var right:=view.x.dot(body.x)+view.y.dot(body.y)
	var down:=view.x.dot(body.y)-view.y.dot(body.x)
	var datum:=atan2(down,right) if right*right+down*down>.000001 else previous.y
	var roll:=roll_of(body,previous.x)
	return Vector3(asin(clampf(-body.z.y,-1.,1.)),
		previous.x+angle_difference(previous.x,roll),previous.y+angle_difference(previous.y,datum))

static func tick_y(pitch:float,angle:float,focal:float)->float:
	return focal*tan(pitch-deg_to_rad(angle))

static func bearing(body:Basis,v:Vector3)->Vector2:
	var relative:=body.transposed()*v.normalized()
	return Vector2(relative.x,-relative.y)/maxf(.055,-relative.z)

static func sunlight(game,ray:Vector3)->float:
	var ice:bool=not game.classic and game.stage.region==2
	var sea:bool=not game.classic and game.stage.region==0
	var sun:DirectionalLight3D=game.sun
	var glare:=smoothstep(.74,.999,ray.dot(sun.global_basis.z))
	var sky:=smoothstep(-.17,.13,ray.y)
	var surface:=.73 if ice else (.42 if sea else .16)
	return clampf(lerpf(surface,.85,sky)*(.57+.17*sun.light_energy)+.36*glare+.12*game.pilot.engine.burner,0.,1.)

func stroke(h,a:Vector2,b:Vector2,ink:Color,width:=1.):
	if ink.a<.014:return
	if bright>.25:
		h.draw_line(a,b,Color(SHADE,.39*bright*ink.a),(width+.85)*pixel,true)
	h.draw_line(a,b,ink,width*pixel,true)

func paint(h,p,goal:=Vector2.INF):
	var g=h.game
	if g.viewmode not in [0,4] or Profile.hud_off:return
	var cockpit:bool=g.viewmode==4
	var body:Basis=g.ship.global_basis.orthonormalized()
	var camera:Basis=g.cam.global_basis.orthonormalized()
	var pose:=attitude(body,camera,Vector2(last_roll,last_datum))
	var pitch:=pose.x
	last_roll=pose.y
	last_datum=pose.z
	var level:=world_angle(camera,last_level)
	last_level=level
	var bank:=absf(wrapf(last_roll,-PI,PI))
	var velocity:Vector3=p.track_velocity() if p.has_method(&"track_velocity") else p.heading*p.speed
	var agl:float=p.actual.y-g.airfield.deck_height(p.actual)
	var sink:bool=velocity.y < -6. and agl+velocity.y*1.55<5.
	var danger:=maxf(smoothstep(.55,1.15,bank),smoothstep(.4,.98,absf(pitch)))
	if sink:danger=1.
	if h.immersive and danger<.01 and bank<.32 and absf(pitch)<.16:return
	var s:=Layout.director_scale(h.size)
	var origin:=Layout.director_center(h.size,cockpit)
	# Use physical pixels for the keyline, independently of 3D render scale.
	var stretch:float=h.get_viewport().get_stretch_transform().get_scale().y
	pixel=clampf(h.size.y/1080.,.76/maxf(.5,stretch),1.45)
	bright=lerpf(bright,sunlight(g,-camera.z),.18)
	var activity:=smoothstep(.025,.36,maxf(bank,absf(pitch)))
	var alpha:=lerpf(.35+.17*activity,.94,danger)
	var tint:=Color(MINT if cockpit or p.skills.active==4 else COOL,alpha)
	if sink:tint=Color(h.WARN,alpha)
	var full:bool=Profile.hud_layout==Profile.HudLayout.FULL
	var extent:float=(59. if h.immersive else (82. if full else 74.))*s
	var span:float=(53. if h.immersive else (89. if full else 75.))*s
	var focal:=s*(325. if cockpit else 297.)
	var path:=bearing(body,velocity)*focal
	# At the vertical the local horizon is undefined. Fade the azimuthal
	# marks out before changing hemisphere and pass continuously through a pole.
	var poles:=smoothstep(1.36,1.553,absf(pitch))
	var horizon_fade:=maxf(poles,smoothstep(.985,.9998,absf(camera.z.y)))
	var pitch_deg:=rad_to_deg(pitch)
	var interval:=5 if full else 10
	var seed:=roundi(pitch_deg/interval)
	var target:=(goal-origin).rotated(-level) if goal.is_finite() else Vector2.INF
	var flight_path:=path.limit_length(extent*.88).rotated(last_datum-level)
	h.draw_set_transform(origin,level)
	for idx in range(seed-3,seed+4):
		var angle:=idx*interval
		if absi(angle)>=90:continue
		var y:=tick_y(pitch,angle,focal)
		if absf(y)>extent:continue
		var opacity:float=alpha if angle==0 else lerpf(.21+.11*activity,.82,danger)
		opacity*=(1.-smoothstep(extent*.72,extent,absf(y)))*(1.-horizon_fade)
		if opacity<.018:continue
		var ink:=Color(tint,opacity)
		var a:=s*(30. if angle==0 else 24.)
		var b:=span if angle==0 else s*(43. if angle%10==0 else 33.)
		for side:float in [-1.,1.]:
			var start:=Vector2(a*side,y)
			var finish:=Vector2(b*side,y)
			if goal.is_finite() and Geometry2D.get_closest_point_to_segment(target,start,finish).distance_to(target)<20.:continue
			if Geometry2D.get_closest_point_to_segment(flight_path,start,finish).distance_to(flight_path)<10.*s:continue
			if angle>=0:stroke(h,start,finish,ink,1.38 if angle==0 else 1.)
			else:
				for k in 2:stroke(h,start.lerp(finish,k*.59),start.lerp(finish,k*.59+.41),ink)
			if angle!=0:
				stroke(h,finish,finish+Vector2(0.,signf(angle)*3.4*s),ink)
				if side>0. and angle%10==0 and not h.immersive and (full or danger>.2):
					var label:=finish+Vector2(18.,0.)
					if label.distance_to(target)>30. and label.distance_to(flight_path)>26.*s:
						h.draw_string(h.gauge,label+Vector2(-16.,4.),"%+d"%angle,HORIZONTAL_ALIGNMENT_CENTER,32.,12,ink)
	# FPM and aircraft symbol are both body-relative, so they share one datum.
	h.draw_set_transform(origin,last_datum)
	var nose:=Color(h.WARN if sink else Color("fff3c9"),minf(1.,alpha+.12))
	for side:float in [-1.,1.]:
		stroke(h,Vector2(side*20.*s,0.),Vector2(side*10.*s,0.),nose,1.4)
		stroke(h,Vector2(side*10.*s,0.),Vector2(side*7.*s,3.*s),nose,1.4)
	var at:=path.limit_length(extent*.88)
	var fpm:=Color(CAUTION if path.length()>extent*.88 else MINT,alpha+.04)
	if velocity.dot(-body.z)>0. and goal.distance_to(origin+at.rotated(last_datum))>17.:
		h.draw_arc(at,4.4*s,0.,TAU,22,fpm,1.3*pixel,true)
		if at.length()>13.*s:
			for v in [Vector2.UP,Vector2.LEFT,Vector2.RIGHT]:
				stroke(h,at+v*4.4*s,at+v*s*(8. if v.y else 10.),fpm,1.15)
	if (full or danger>.2) and poles<.94:
		_scale(h,extent+12.*s,s,Color(tint,alpha*(1.-poles)))
	h.draw_set_transform(origin)
	if poles>.0:
		h.draw_arc(Vector2.ZERO,14.*s,0.,TAU,40,Color(CAUTION,poles*.85),1.25*pixel,true)
	if (sink or danger>.5) and (sink or goal.distance_to(origin+Vector2(0.,extent+25.))>45.):
		var instruction:="紧急拉起" if sink else ("倒飞" if body.y.y<-.15 else "%+.0f°"%pitch_deg)
		h.readout_text(Vector2(-55.,extent+26.),110.,instruction,15,h.WARN if sink else CAUTION,h.bold,HORIZONTAL_ALIGNMENT_CENTER)
	h.draw_set_transform(Vector2.ZERO)

func _scale(h,r:float,s:float,ink:Color):
	for deg in [-60,-30,0,30,60]:
		var dir:=Vector2.UP.rotated(deg_to_rad(deg))
		stroke(h,dir*r,dir*(r+(6. if deg==0 else 4.)*s),Color(ink,ink.a*.7))
	var roll:=wrapf(last_roll,-PI,PI)
	var dir:=Vector2.UP.rotated(clampf(roll,-PI/3.,PI/3.))
	var color:=Color(CAUTION,ink.a) if absf(roll)>PI/3. else ink
	for side:float in [-1.,1.]:stroke(h,dir*(r-1.),dir.rotated(side*.035)*(r-6.),color,1.3)
