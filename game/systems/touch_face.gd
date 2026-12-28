extends RefCounted
## One vector dial for the touch deck and its layout workbench. Icon textures
## are reused from the hangar. No file I/O or style allocation on touch-down.
const BLUE=Color("6feaff")
const AMBER=Color("ffbb66")
const INK=Color("f6fbff")
const NIGHT=Color("061824")
const SYMBOLS={
	"pause":preload("res://menu/icons/pause.svg"),
	"tools":preload("res://menu/icons/tune.svg"),
	"sweep":preload("res://menu/icons/sweep.svg"),
	"trim":preload("res://menu/icons/engine.svg"),
	"assist":preload("res://menu/icons/director.svg"),
	"manual":preload("res://menu/icons/manual.svg"),
	"return":preload("res://menu/icons/route.svg"),
	"boost":preload("res://menu/icons/up.svg"),
	"review":preload("res://menu/icons/play.svg"),
	"photo":preload("res://menu/icons/target.svg"),
	"cabin":preload("res://menu/icons/jet.svg"),
	"mark":preload("res://menu/icons/route.svg"),
	"flaps":preload("res://menu/icons/wings.svg"),
	"radio":preload("res://menu/icons/volume.svg"),
	"recon":preload("res://menu/icons/target.svg"),
	"exit":preload("res://menu/icons/back.svg"),
	"reset":preload("res://menu/icons/cycle.svg"),
	"retry":preload("res://menu/icons/cycle.svg"),
	"report":preload("res://menu/icons/medal.svg"),
	"play":preload("res://menu/icons/play.svg")
}

static func _glyph(h,id:String,center:Vector2,d:float,col:Color):
	if SYMBOLS.has(id):
		h.draw_texture_rect(SYMBOLS[id],Rect2(center-Vector2.ONE*d*.5,Vector2.ONE*d),false,col)
		return
	var points:=PackedVector2Array()
	match id:
		"cam":
			points=PackedVector2Array([Vector2(-10,-6),Vector2(-4,-6),Vector2(-2,-9),Vector2(3,-9),Vector2(5,-6),Vector2(10,-6),Vector2(10,8),Vector2(-10,8),Vector2(-10,-6)])
			h.draw_arc(center+Vector2(0,d/24.),d*.18,0.,TAU,24,col,2.,true)
		"brake":
			for i in 3:
				var x:float=(i-1)*d*.23
				h.draw_line(center+Vector2(x,-.26*d),center+Vector2(x,.26*d),col,2.8,true)
			for angle in [0.,PI]:h.draw_arc(center,d*.46,angle-.68,angle+.68,14,col,2.,true)
		"gear":
			h.draw_arc(center+Vector2.DOWN*d*.19,d*.23,0.,TAU,24,col,2.,true)
			points=PackedVector2Array([Vector2(-6,-9),Vector2(6,-9),Vector2(0,-9),Vector2(0,4)])
	for i in points.size():points[i]=center+points[i]*(d/24.)
	if not points.is_empty():h.draw_polyline(points,col,2.1,true)

static func button(h,id:String,box:Rect2,lit:bool,caption:String,tint:Color,progress:float,opacity:float):
	var center:=box.get_center()
	var header:=id in ["pause","cam","tools"]
	var radius:=minf(box.size.x,box.size.y)*(.353 if header else .443)
	var a:=clampf(opacity+.14*float(lit),.25,1.)
	var accent:=Color(tint,a)
	var ink:=Color(INK,a)
	var rim:=Color(tint,(.9 if lit else .51)*a)
	var fill:=NIGHT.lerp(tint,.235 if lit else .018)
	var size:=radius*(.92 if header else .74)
	var symbol:="manual" if id=="assist" and not lit else id
	var icon:bool=SYMBOLS.has(symbol) or symbol in ["cam","brake","gear"]
	h.draw_circle(center,radius,Color(fill,(.84 if lit else .54)*a),true,-1.,true)
	h.draw_arc(center,radius,0.,TAU,48,rim,1.3,true)
	for angle in [PI*.75,-PI*.25]:
		h.draw_arc(center,radius+3.,angle-.29,angle+.29,11,accent,2.2 if lit else 1.35,true)
	if progress>=0.:
		h.draw_arc(center,radius-4.,0.,TAU,48,Color(NIGHT,a*.72),3.,true)
		if progress>.001:h.draw_arc(center,radius-4.,-PI*.5,-PI*.5+TAU*clampf(progress,0.,1.),48,accent,3.3,true)
	if icon:_glyph(h,symbol,center+Vector2.UP*radius*(.0 if caption.is_empty() else .21),size,accent if lit or id=="boost" else ink)
	if not caption.is_empty():
		var y:=center.y+radius*(.57 if icon else .13)
		var font_size:=clampi(roundi(radius*.36),14,19)
		var w:=radius*1.75
		h.readout_text(Vector2(center.x-w*.5,y),w,caption,font_size,accent if lit else ink,h.bold,HORIZONTAL_ALIGNMENT_CENTER)

static func stick(h,base:Vector2,r:float,axis:Vector2,a:float):
	var active:=axis.length_squared()>.0001
	var alpha:=minf(1.,a*(1.12 if active else .86))
	h.draw_circle(base,r,Color(NIGHT,alpha*(.39 if active else .18)),true,-1.,true)
	for i in 4:
		var angle:=i*PI*.5
		var dir:=Vector2.RIGHT.rotated(angle)
		h.draw_arc(base,r,angle+.19,angle+1.38,20,Color(BLUE,alpha*.58),1.55,true)
		h.draw_line(base+dir*(r-12.),base+dir*(r+3.),Color(INK,alpha*.86),2.,true)
	var at:=base+axis*Vector2(1.,-1.)*r*.75
	if active:
		h.draw_line(base,at,Color(BLUE,alpha*.55),2.5,true)
		h.draw_arc(base,r*.68,0.,TAU,44,Color(INK,alpha*.22),1.,true)
	var cap:=r*(.275 if active else .22)
	h.draw_circle(at,cap,Color("123a50",alpha*.73),true,-1.,true)
	h.draw_arc(at,cap,0.,TAU,32,Color(BLUE,alpha),2.,true)
	h.draw_circle(at,4.5,Color(INK,alpha),true,-1.,true)
