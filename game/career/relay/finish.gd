extends RefCounted
## Shop and blueprint typography, punched aluminium, projection optics.
const Data=preload("res://career/relay/catalog.gd")
const ADDONS=preload("res://career/relay/addons.png")
const ATLAS=preload("res://career/relay/parts.png")
const INK=Color("f4f9ff")
const MUTED=Color("abbfd2")
const CYAN=Color("7ee4ff")
const STEEL=Color("1e3548")
const DARK=Color("07111d")
const WARM=Color("ffbe73")
const MINT=Color("84f8cd")
const CELL:=Vector2(544.,336.)

static func halo()->GradientTexture2D:
	var light:=GradientTexture2D.new()
	light.width=128
	light.height=128
	var g:=Gradient.new()
	g.offsets=PackedFloat32Array([0.,.38,.72,1.])
	g.colors=PackedColorArray([Color.WHITE,Color(1.,1.,1.,.52),Color(1.,1.,1.,.11),Color.TRANSPARENT])
	light.gradient=g
	light.fill=GradientTexture2D.FILL_RADIAL
	light.fill_from=Vector2(.5,.5)
	light.fill_to=Vector2(.5,1.)
	return light

static func glow(c:CanvasItem,texture:Texture2D,at:Vector2,diameter:Vector2,tint:Color):
	c.draw_texture_rect(texture,Rect2(at-diameter*.5,diameter),false,tint)

static func text(c:CanvasItem,face:Font,x:float,y:float,w:float,value:String,pt:int,ink:Color=INK,alignment:=HORIZONTAL_ALIGNMENT_LEFT):
	c.draw_string(face,Vector2(x,y),value,alignment,w,pt,ink)

static func part(c:CanvasItem,id:String,at:Vector2,width:float,ink:=Color.WHITE):
	var index:int=Data.CARDS[id][Data.ART]
	var dims:=Vector2(width,width*CELL.y/CELL.x)
	var atlas:=ADDONS if index>=36 else ATLAS
	if index>=36:index-=36
	var region:=Rect2(Vector2(index%6,index/6)*CELL,CELL)
	c.draw_texture_rect_region(atlas,Rect2(at-dims*.5,dims),region,ink)

static func shell(c:CanvasItem,box:Rect2,tint:Color,edge:Color,cut:=12.,stroke:=1.):
	var a:=box.position
	var b:=box.end
	var shape:=PackedVector2Array([a+Vector2(cut,0),Vector2(b.x-4.,a.y),Vector2(b.x,a.y+4.),b-Vector2(0,cut),
		b-Vector2(cut,0.),Vector2(a.x+4.,b.y),Vector2(a.x,b.y-4.),a+Vector2(0,cut)])
	c.draw_colored_polygon(shape,tint)
	if edge.a>0.:
		shape.append(shape[0])
		c.draw_polyline(shape,edge,stroke,true)

static func bolt(c:CanvasItem,at:Vector2):
	c.draw_circle(at+Vector2(0,1),3.,Color("437087"))
	c.draw_circle(at,3.,Color("030b13"))
	c.draw_line(at-Vector2(1,1),at+Vector2(1,1),MUTED,1.,true)

static func lock(c:CanvasItem,at:Vector2,locked:bool,tint:Color):
	var pin:=at+Vector2(0.,-2.)
	if locked:c.draw_arc(pin,5.,-PI,0.,16,tint,2.,true)
	else:c.draw_arc(pin-Vector2(0.,2.),5.,-PI,-.08,16,tint,2.,true)
	var box:=Rect2(at.x-7.,at.y-2.,14.,10.)
	if locked:c.draw_rect(box,tint)
	else:c.draw_rect(box,tint,false,1.65,true)
	c.draw_circle(at+Vector2(0.,2.8),1.6,DARK if locked else tint)

static func pips(c:CanvasItem,at:Vector2,tint:Color,level:int,maximum:int,preview:bool):
	for i in maximum:
		var fill:=tint if i<level else Color(tint,.18)
		var x:=at.x+i*18.
		c.draw_rect(Rect2(x,at.y,14.,4.),fill)
		if preview and i==level:
			c.draw_rect(Rect2(x,at.y,14.,4.),tint,false,1.)
