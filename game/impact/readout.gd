extends Control
var crash
var font:Font
var plate=preload("res://career/instrument_style.gd").backplate()
const REJOIN=preload("res://menu/icons/route.svg")
const RETRY=preload("res://menu/icons/cycle.svg")
const REPORT=preload("res://menu/icons/medal.svg")
const DEMO=preload("res://menu/icons/play.svg")
const BACK=preload("res://menu/icons/back.svg")
var amber=Color("ffbd74")
func _ready():
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	font=crash.game.hud.bold

func _action(x:float,y:float,glyph:Texture2D,key:String,title:String):
	if Profile.pad_hint:key=Profile.input_source.cap(key)
	draw_texture_rect(glyph,Rect2(x,y+14.,22,22),false,Color("91eaff"))
	L10n.draw(self,font,Vector2(x+28.,y+31.),key,HORIZONTAL_ALIGNMENT_LEFT,44,15,amber)
	L10n.draw(self,font,Vector2(x+31.+maxf(14.,font.get_string_size(L10n.ui(key),HORIZONTAL_ALIGNMENT_LEFT,-1,15).x),y+31.),title,HORIZONTAL_ALIGNMENT_LEFT,56,16)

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
		if not crash.game.cam.is_position_behind(mark) and t>.04:
			var weight=smoothstep(.04,.19,t)*(1.-smoothstep(crash.BURST-.14,crash.BURST,t))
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
				L10n.draw(self,font,tag+Vector2(0,28),crash.contact.name,HORIZONTAL_ALIGNMENT_CENTER,109,17,amber)
		draw_style_box(plate,Rect2(38,35,139,49))
		draw_texture_rect(preload("res://menu/icons/target.svg"),Rect2(56,48,22,22),false,amber)
		L10n.draw(self,font,Vector2(87,66),"%.2f×"%crash.rate,HORIZONTAL_ALIGNMENT_LEFT,75,18,amber)
	elif t<crash.BURST+.14:
		var power=1.-smoothstep(0.,.14,t-crash.BURST)
		draw_rect(Rect2(0,0,w,h),Color(1.,.82,.61,power*.26))
	if Profile.touch_ui and not Profile.pad_hint:return # The touch deck owns the recovery controls.
	var pad=Profile.pad_hint
	if not crash.game.classic:
		var recover:bool=crash.game.can_recover()
		if t>=6.2 or t<(.43 if recover else crash.BURST+.4):return
		var width:=371. if recover else 266.
		var x:float=(w-width)*.5
		var y:float=h-91.
		draw_style_box(plate,Rect2(x,y,width,50))
		x+=24.
		if recover:
			_action(x,y,REJOIN,"A" if pad else "F","复飞")
			x+=105.
		_action(x,y,RETRY,"Y" if pad else "R","重飞")
		_action(x+105.,y,REPORT,"B" if pad else "Enter","结算")
	elif t>crash.BURST+1.85:
		var width:=262. if pad else 369.
		var x:float=(w-width)*.5
		var y:float=h-94.+(1.-smoothstep(crash.BURST+1.85,crash.BURST+2.12,t))*20.
		draw_style_box(plate,Rect2(x,y,width,50))
		_action(x+24.,y,RETRY,"Start" if pad else "R","重飞")
		_action(x+(151. if pad else 129.),y,DEMO,"Y" if pad else "P","演示")
		if not pad:_action(x+234.,y,BACK,"Esc","主菜单")
