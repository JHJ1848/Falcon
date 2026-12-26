extends Control
var crash
var font=SystemFont.new()
var plate=StyleBoxFlat.new()
var white=Color("f7f8f6")
var amber=Color("ffbd74")
func _ready():
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	font.font_names=PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC"])
	font.font_weight=600
	plate.bg_color=Color(.018,.035,.05,.61)
	plate.border_color=Color(.90,.94,1.,.33)
	plate.set_border_width_all(1)
	plate.set_corner_radius_all(16)

func text(x,y,txt,pt,col=Color.WHITE):
	draw_string(font,Vector2(x,y),txt,HORIZONTAL_ALIGNMENT_LEFT,-1,pt,col)

func _draw():
	if not is_instance_valid(crash):return
	var t=crash.age
	var k=minf(size.x/1280.,size.y/720.)
	var w=size.x/k
	var h=size.y/k
	draw_set_transform(Vector2.ZERO,0.,Vector2.ONE*k)
	if t<crash.BURST:
		var mark=crash.mark()
		var pos=crash.game.cam.unproject_position(mark)/k
		if not crash.game.cam.is_position_behind(mark) and t>.19:
			var weight=smoothstep(.19,.58,t)*(1.-smoothstep(1.87,crash.BURST,t))
			var a=Color(1.,.72,.39,weight)
			var r=lerpf(58.,31.,smoothstep(.18,.74,t))+sin(t*6.)*1.9
			for j in 4:
				draw_arc(pos,r,j*PI*.5+.18,(j+1)*PI*.5-.18,30,a,2.1,true)
			draw_circle(pos,3.6,a)
			var side=1. if pos.x<w*.5 else -1.
			var elbow=pos+Vector2(side*(r+61.),-76.)
			var start=elbow+Vector2(58.*side,0)
			draw_polyline(PackedVector2Array([pos+(elbow-pos).normalized()*r,elbow,start]),a,1.5,true)
			var tag=Vector2(start.x-(109 if side<0 else 0),start.y-21)
			if weight>.14:
				draw_style_box(plate,Rect2(tag,Vector2(109,42)))
				draw_string(font,tag+Vector2(0,28),crash.contact.name,HORIZONTAL_ALIGNMENT_CENTER,109,17,amber)
		draw_style_box(plate,Rect2(38,35,211,48))
		text(55,65,"撞击瞬间",16,white)
		text(148,66,"%.3f×"%crash.rate,18,amber)
	elif t<crash.BURST+.14:
		var power=1.-smoothstep(0.,.14,t-crash.BURST)
		draw_rect(Rect2(0,0,w,h),Color(1.,.82,.61,power*.26))
	if not crash.game.classic:
		if t>.43 and t<6.2 and crash.game.can_recover():
			var pad=crash.game.controller.device>=0
			draw_style_box(plate,Rect2(w*.5-193.,h-91.,386,48))
			text(w*.5-165.,h-61.,"A    复飞此段       Y    重新起飞       B    查看结算" if pad else "F    复飞此段       R    重新起飞       Enter    结算",16)
		elif t>crash.BURST+.4 and t<6.2:
			draw_style_box(plate,Rect2(w*.5-143.,h-91.,286,48))
			text(w*.5-119.,h-61.,"R    重新起飞      Enter    结算",16)
		return
	if t>crash.BURST+1.85:
		var x=w*.5-202.
		var y=h-104.+(1.-smoothstep(crash.BURST+1.85,crash.BURST+2.12,t))*20.
		draw_style_box(plate,Rect2(x,y,404,59))
		text(x+23,y+36,"R   重新起飞",17)
		text(x+156,y+36,"P   演示",16,Color("d4e0e7"))
		text(x+265,y+36,"Esc   主菜单",16,Color("d4e0e7"))

