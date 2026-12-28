extends Control
## Overlay remains independent from the retiring page. Only measurements provided
## by the resource queue and the aircraft's assembly stations advance the gauge.
const SHAPES=[preload("res://menu/thumbs/air_0_0.webp"),preload("res://menu/thumbs/air_1_0.webp"),preload("res://menu/thumbs/air_2_0.webp")]
const BLUE=Color("7de0ff")
const ICE=Color("ddecf5")
const CANCEL=Rect2(851,192,61,57)
var frame:=0
var caption:=""
var amount:=0.
var phase:=0.
var release:=-1.
var waiting:=false
var hub
var rich:=true

func _ready():
	size=Vector2(1280.,720.)
	z_index=52
	mouse_filter=MOUSE_FILTER_IGNORE
	stop()

func start(index:int,title:String,loader:=true):
	frame=index
	caption=title
	amount=0.
	phase=0.
	release=-1.
	waiting=true
	rich=loader
	modulate.a=1.
	pivot_offset=Vector2.ZERO
	set_process(true)
	show()
	queue_redraw()

func stop():
	hide()
	waiting=false
	set_process(false)

func finish():
	if not waiting:return
	waiting=false
	amount=1.
	release=0.
	queue_redraw()

func _process(dt):
	if release>=0.:
		release+=minf(.033,dt)
		modulate.a=1.-smoothstep(0.,.19,release)
		if release>=.19:
			stop()
			return
	phase+=minf(.05,dt)
	queue_redraw()

func track(files:float,station:int):
	# One resource checkpoint, eight fitted stations and a final scene handoff.
	amount=maxf(amount,(files+minf(8.,station))*.10)

func _draw():
	var middle:=Vector2(640.,360.)
	var edge:=1.-smoothstep(0.,.2,maxf(0.,release))
	var left:=Vector2(365.,190.)
	var box:=Rect2(left,Vector2(550.,340.))
	draw_rect(Rect2(-1400,-800,4080,2320),Color(.009,.029,.051,.68))
	draw_rect(box,Color(.021,.06,.096,.97))
	draw_rect(box,Color(.35,.74,.96,.30),false,1.2)
	for i in 11:
		var at:=Vector2(390.+i*50.,255.)
		draw_line(at,at+Vector2(0.,198.),Color(BLUE,.056))
	for i in 5:
		var at:=Vector2(390.,255.+i*49.)
		draw_line(at,at+Vector2(500.,0.),Color(BLUE,.056))
	var photo:Texture2D=SHAPES[frame]
	var sz:=Vector2(503.,503.*photo.get_height()/photo.get_width())
	var picture:=Rect2(middle-sz*.5,sz)
	draw_texture_rect(photo,picture,false,Color(.51,.77,.86,.46))
	var lead:=clampf((amount+.02)*sz.x,1.,sz.x)
	draw_texture_rect_region(photo,Rect2(picture.position,Vector2(lead,sz.y)),
		Rect2(0,0,photo.get_width()*lead/sz.x,photo.get_height()),Color(.83,1.,1.,.99))
	var x:=picture.position.x+lead
	for i in 8:
		var a:=Vector2(x-5.*i,255.)
		draw_line(a,a+Vector2(0.,194.),Color(BLUE,(.18 if i==0 else .05)*(1.-i/8.)),5.)
	draw_line(Vector2(x,253.),Vector2(x,450.),Color(BLUE,.88),1.25,true)
	var travel:=0. if Profile.still else fmod(phase*.84,1.)
	var tracer:=Vector2(390.,260.+travel*176.)
	draw_line(tracer,tracer+Vector2(500,0),Color(BLUE,.19*sin(travel*PI)),1.)
	for dx in [-1,1]:
		for dy in [-1,1]:
			var at:=middle+Vector2(275.*dx,170.*dy)
			var travel_out:=30.*(1.-edge)
			at.x+=travel_out*dx
			draw_line(at,at+Vector2(-dx*45.,0),BLUE,2.)
			draw_line(at,at+Vector2(0,-dy*14.),BLUE,2.)
	L10n.draw(self,hub.bold,Vector2(391,231),caption,HORIZONTAL_ALIGNMENT_LEFT,310.,19,ICE)
	var back:=rich and waiting
	L10n.draw(self,hub.mono,Vector2(722,231),Profile.catalog[frame].id,HORIZONTAL_ALIGNMENT_RIGHT,125. if back else 167.,19,BLUE)
	if back:
		var at:=CANCEL.get_center()
		var ink:=ICE if CANCEL.has_point(get_local_mouse_position()) else BLUE
		for dy in [-1.,1.]:
			var arm:=Vector2(8.,dy*8.)
			draw_line(at-arm,at+arm,ink,1.8,true)
	var secondary:="载入战机" if amount<.1 else ("机械装配" if amount<.90 else "系统自检")
	if not rich:secondary="正在装载精密组件"
	L10n.draw(self,hub.bold,Vector2(391,481),secondary,HORIZONTAL_ALIGNMENT_LEFT,352.,16,BLUE)
	if rich or not waiting:
		L10n.draw(self,hub.mono,Vector2(761,481),"%03d%%"%floori(100.*amount),HORIZONTAL_ALIGNMENT_RIGHT,128.,21,ICE)
	for i in 40:
		var part:=clampf(amount*40.-i,0.,1.) if rich or not waiting else (1.-smoothstep(.04,.2,absf(i/40.-travel)))
		draw_rect(Rect2(391.+12.5*i,498.,10.4,5.),Color(.15,.28,.36).lerp(BLUE,part))
