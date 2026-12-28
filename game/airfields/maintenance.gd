extends RefCounted
## Panel and service orders use the same silhouettes. All animation follows
## the airfield clock, including pause and the final 420 ms latch.
const BLUE=Color("89e5ff")
const GREEN=Color("85f8cc")
const DIM=Color("7795a6")
const TRACK=Color("30475a")
const CHECK=preload("res://menu/icons/check.svg")

static func panel(c,p,field,safe:Rect2):
	var t:float=field.refuel
	var k:=minf(1.,safe.size.x/930.)
	var y:=safe.position.y+safe.size.y*(.62 if c.game.viewmode==4 else .84)
	if Profile.touch_ui and c.game.touch_deck.drawer_visible():y=minf(y,safe.end.y-280.)
	var at:=Vector2(safe.get_center().x,y).round()
	var box:=Rect2(at-Vector2(199.,48.)*k,Vector2(398,96)*k)
	c.draw_style_box(c.readout,box)
	var levels:=[clampf(p.engine.fuel_kg/maxf(1.,field._fuel),0.,1.),
		smoothstep(.04,.50,t),smoothstep(.12,.65,t),p.energy,
		1. if field.checked else minf(.96,smoothstep(.69,.88,t))]
	for i in 5:
		var loc:=at+Vector2((i-2)*76.,-8.)*k
		var u:float=levels[i]
		var complete:=u>=.999
		var ink:=GREEN if complete else (BLUE if u>.001 else DIM)
		var width:=54.*k
		var bar:=Rect2(loc+Vector2(-27.,29.)*k,Vector2(width,4.*k))
		c.draw_rect(bar,TRACK)
		if u>0.:c.draw_rect(Rect2(bar.position,Vector2(u*width,bar.size.y)),ink)
		symbol(c,i,loc,1.14*k,ink,u,t)
		if complete:
			c.draw_texture_rect(CHECK,Rect2(loc+Vector2(15.,-22.)*k,Vector2.ONE*13.*k),false,ink)
		if i<4:c.draw_line(loc+Vector2(38.,-12.)*k,loc+Vector2(38.,14.)*k,Color(DIM,.38))
	if field.checked:
		var wave:=clampf((t-.88)/.12,0.,1.)
		c.draw_rect(box.grow(11.*wave),Color(GREEN,.85*(1.-wave)),false,1.6,true)
		c.draw_line(box.position+Vector2(18,1),Vector2(box.end.x-18.,box.position.y+1.),Color(GREEN,.82),2.)

static func symbol(c:CanvasItem,id:int,at:Vector2,k:float,ink:Color,u:=1.,t:=0.):
	c.draw_set_transform(at,0.,Vector2.ONE*k)
	match id:
		0: # Pump and sight glass
			c.draw_polyline(PackedVector2Array([Vector2(-12,13),Vector2(-12,-11),Vector2(-10,-13),Vector2(2,-13),Vector2(4,-11),Vector2(4,13)]),ink,2.,true)
			c.draw_line(Vector2(-15,13),Vector2(7,13),ink,2.,true)
			c.draw_rect(Rect2(-9,-10,10,6),ink)
			if u>0.:c.draw_rect(Rect2(-9,10-11*u,10,11*u),ink)
			c.draw_polyline(PackedVector2Array([Vector2(4,0),Vector2(7,0),Vector2(9,2),Vector2(9,7),Vector2(11,9),Vector2(13,7),Vector2(13,-5),Vector2(7,-11)]),ink,2.,true)
			c.draw_line(Vector2(12,-5),Vector2(10,-2),ink,2.,true)
		1: # Open wrench
			c.draw_polyline(PackedVector2Array([Vector2(1,-4),Vector2(0,-9),Vector2(3,-13),Vector2(8,-14),Vector2(5,-10),Vector2(5,-6),Vector2(9,-6),Vector2(14,-10),Vector2(13,-4),Vector2(9,0),Vector2(4,0),Vector2(-8,13),Vector2(-12,13),Vector2(-14,10),Vector2(-13,7),Vector2(1,-4)]),ink,2.,true)
			c.draw_circle(Vector2(-10,9),1.3,ink)
		2:
			c.draw_arc(Vector2.ZERO,14.,0.,TAU,36,ink,1.7,true)
			c.draw_circle(Vector2.ZERO,3.1,ink)
			for blade in 9:
				var d:=TAU*blade/9.+minf(t,.65)*14.
				c.draw_colored_polygon(PackedVector2Array([Vector2.from_angle(d)*4.,Vector2.from_angle(d+.32)*12.,Vector2.from_angle(d+.68)*11.,Vector2.from_angle(d+.28)*5.]),ink)
		3:
			var bolt:=PackedVector2Array([Vector2(7,-15),Vector2(2,-3),Vector2(11,-3),Vector2(-6,15),Vector2(-2,3),Vector2(-11,3),Vector2(7,-15)])
			c.draw_colored_polygon(bolt,Color(ink,.1+.83*u))
			c.draw_polyline(bolt,ink,1.8,true)
		4:
			for r in [7.,14.]:c.draw_arc(Vector2.ZERO,r,0.,TAU,40,ink,1.5,true)
			var angle:=TAU*u-PI*.5
			c.draw_line(Vector2.ZERO,Vector2.from_angle(angle)*15.,ink,2.,true)
			if u>0.:c.draw_arc(Vector2.ZERO,9.,angle-.99,angle,12,Color(ink,.36),8.,true)
			c.draw_circle(Vector2(7,-6),2.,ink)
			c.draw_circle(Vector2(-6,3),1.6,ink)
	c.draw_set_transform(Vector2.ZERO)
