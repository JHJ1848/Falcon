extends RefCounted
## A compact, body-referenced flight director. The world vertical is projected
## on the aircraft tangent plane. No Euler decomposition at inverted attitudes.
const Course=preload("res://course.gd")
const MINT=Color("98ffde")
const COOL=Color("7cedff")
const CAUTION=Color("ffc479")
const SHADE=Color("031522")
var last_roll:=0.
var bright:=.5

static func roll_of(body:Basis,fallback:float)->float:
	if absf(body.x.y)+absf(body.y.y)<.0001:return fallback
	return atan2(body.x.y,body.y.y)

static func bearing(body:Basis,v:Vector3)->Vector2:
	var relative:=body.transposed()*v.normalized()
	var depth:=maxf(.055,-relative.z)
	return Vector2(relative.x,-relative.y)/depth

static func sunlight(game,ray:Vector3)->float:
	# No screen capture or GPU readback. Estimate the background from the
	# viewing ray, active light, ground albedo and haze. Keep a dark keyline.
	var ice:bool=not game.classic and game.stage.region==2
	var sea:bool=not game.classic and game.stage.region==0
	var sun:DirectionalLight3D=game.sun
	var glare:=smoothstep(.74,.999,ray.dot(sun.global_basis.z))
	var sky:=smoothstep(-.17,.13,ray.y)
	var surface:=.73 if ice else (.42 if sea else .16)
	return clampf(lerpf(surface,.85,sky)*(.57+.17*sun.light_energy)+.36*glare+.12*game.pilot.engine.burner,0.,1.)

func stroke(h,a:Vector2,b:Vector2,ink:Color,width:=1.5):
	h.draw_line(a,b,Color(SHADE,(.56+.4*bright)*ink.a),width+1.6+1.5*bright,true)
	h.draw_line(a,b,ink,width,true)

func paint(h,p):
	var g=h.game
	if g.viewmode not in [0,4] or Profile.guides==0:return
	var cockpit:bool=g.viewmode==4
	var body:Basis=g.ship.global_basis.orthonormalized()
	var forward:Vector3=-body.z
	var light:=sunlight(g,forward)
	bright=lerpf(bright,light,.18)
	var pitch:=asin(clampf(forward.y,-1.,1.))
	last_roll=roll_of(body,last_roll)
	var s:float=clampf(h.size.y/822.,.77,1.38)
	var origin:Vector2=h.size*Vector2(.5,.41 if cockpit else .425)
	var minimal:bool=h.immersive or Profile.touch_ui
	var focal:=s*(492. if cockpit else 412.)
	var velocity:Vector3=p.track_velocity()
	var path:Vector2=bearing(body,velocity)*focal
	var speed_y:float=velocity.y
	var steep:bool=absf(pitch)>.77 or body.y.y<-.25
	var agl:float=p.actual.y-g.airfield.deck_height(p.actual)
	var sink:bool=speed_y < -6. and agl+speed_y*1.55<5.
	if h.immersive and not steep and not sink and p.skills.active<0 and absf(last_roll)<.35 and absf(pitch)<.18:return
	var alpha:=.66 if minimal else (.96 if cockpit else .84)
	var tint:=Color((MINT if p.skills.active==4 or cockpit else COOL).lerp(Color.WHITE,.23*(1.-bright)),alpha)
	if sink:tint=h.WARN
	var span:=82. if minimal else (133. if cockpit else 109.)
	var extent:float=(86. if minimal else (123. if cockpit else 105.))*s
	# Ladder and horizon rotate around the nose. Negative bars are broken
	# and the hooked ends of every bar bend toward the horizon.
	h.draw_set_transform(origin,last_roll)
	var pitch_degrees:=rad_to_deg(pitch)
	var interval:=5 if cockpit and not minimal else 10
	var seed:=roundi(pitch_degrees/interval)
	for idx in range(seed-4,seed+5):
		var angle:=idx*interval
		if absi(angle)>90:continue
		var y:=focal*tan(pitch-deg_to_rad(angle))
		if absf(y)>extent:continue
		var distant:=smoothstep(extent*.71,extent,absf(y))
		var ink:=Color(tint,tint.a*(1.-distant)*(.77 if angle else 1.))
		if absf(y)<9. and angle!=0:ink.a*=.52
		var a:=s*(43. if angle==0 else 31.)
		var b:=s*(span if angle==0 else (62. if angle%10==0 else 48.))
		for sign_ in [-1.,1.]:
			var start:=Vector2(a*sign_,y)
			var end:=Vector2(b*sign_,y)
			if angle>=0:
				stroke(h,start,end,ink,1.95 if not angle else 1.35)
			else:
				for t in 3:stroke(h,start.lerp(end,t*.375),start.lerp(end,t*.375+.25),ink,1.5)
			if angle:
				stroke(h,end,end+Vector2(0.,signf(angle)*6.*s),ink)
				if not minimal and angle%10==0:
					h.readout_text(end+Vector2(-42. if sign_<0 else 5.,4.),37,"%+d"%angle,13,ink,h.gauge,HORIZONTAL_ALIGNMENT_CENTER)
			else:
				stroke(h,start,start+Vector2(sign_*7.*s,5.*s),ink)
	h.draw_set_transform(origin)
	if not minimal or steep:_scale(h,extent+20.*s,s,tint,steep)
	var fixed:Color=Color("fff3c9") if not sink else h.WARN
	for sign_ in [-1.,1.]:
		stroke(h,Vector2(sign_*27.*s,0.),Vector2(sign_*13.*s,0.),fixed,2.05)
		stroke(h,Vector2(sign_*13.*s,0.),Vector2(sign_*7.*s,6.*s),fixed,2.05)
	h.draw_circle(Vector2.ZERO,2.*s,fixed)
	var at:=path.limit_length(extent*.91)
	var ink:=CAUTION if path.length()>extent*.91 else MINT
	h.draw_arc(at,6.1*s,0.,TAU,24,Color(SHADE,.9),4.7,true)
	h.draw_arc(at,6.1*s,0.,TAU,24,ink,1.75,true)
	for v in [Vector2.UP,Vector2.LEFT,Vector2.RIGHT]:
		stroke(h,at+v*6.*s,at+v*s*(12. if v.y else 17.),ink,1.95)
	if not minimal and (absf(speed_y)>2. or cockpit):
		h.readout_text(Vector2(span*s+12.,5.),88,"%+.1f"%speed_y,14,h.WARN if sink else tint)
	if sink or steep:
		var instruction:="拉起" if sink else ("倒飞" if body.y.y<0. else "%+.0f°"%pitch_degrees)
		h.readout_text(Vector2(-46.,extent+22.),92.,instruction,16,h.WARN if sink else CAUTION,h.bold,HORIZONTAL_ALIGNMENT_CENTER)
	if p.navigating and not minimal:
		var line:Vector3=p.destination-p.actual
		if p.computer.enabled and p.d<Course.END-245.:
			line=Course.guide(maxf(0.,p.d)+212.)-p.actual
		var error:=atan2(forward.x*line.z-forward.z*line.x,forward.x*line.x+forward.z*line.z)
		var x:=clampf(error*235.,-72.,72.)*s
		var y:=-(extent+11.*s)
		for sign_ in [-1.,1.]:stroke(h,Vector2(x,y),Vector2(x+sign_*4.*s,y+5.*s),CAUTION,1.9)
	h.draw_set_transform(Vector2.ZERO)

func _scale(h,r:float,s:float,ink:Color,steep:bool):
	for deg in [-60,-45,-30,-20,-10,0,10,20,30,45,60]:
		var dir:=Vector2.UP.rotated(deg_to_rad(deg))
		var length:=10. if deg%30==0 else 5.
		stroke(h,dir*r,dir*(r+length*s),Color(ink,.74),1.65)
	var roll:=wrapf(-last_roll,-PI,PI)
	var dir:=Vector2.UP.rotated(clampf(roll,-PI/3.,PI/3.))
	var color:=CAUTION if absf(roll)>PI/3. else ink
	for side in [-1.,1.]:stroke(h,dir*(r-2.),dir.rotated(side*.04)*(r-9.),color,2.)
	if steep or absf(roll)>PI/3.:
		h.readout_text(Vector2(-41.,-r-14.),82.,"%+d°"%roundi(rad_to_deg(roll)),14,color,h.gauge,HORIZONTAL_ALIGNMENT_CENTER)
