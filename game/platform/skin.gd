extends RefCounted
## Geometry is in the hangar's 1280 x 720 safe frame, scaled once at the root.
const INK := Color("f6fbff")
const MUTED := Color("bfd0dc")
const SKY := Color("a5e8ff")
const MINT := Color("9ce6d4")
const GOLD := Color("ffbf72")
const DANGER := Color("ff9e87")
const DEEP := Color("0a202e")
const BASE := Color("061522")
const EDGE := Color("a4c5d532")
const GLASS := Color("112b3cde")
var regular:=SystemFont.new()
var bold:=SystemFont.new()
var mono:=SystemFont.new()
var sound:Callable
var controls:Dictionary={}

func _init():
	for f in [regular,bold,mono]:
		f.font_names=PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC","SimHei"])
		f.fallbacks=[preload("res://brand/NotoSansSC-Falcon.ttf")]
	bold.font_weight=700
	mono.font_names=PackedStringArray(["Bahnschrift","Segoe UI","Arial"])
	mono.font_weight=600

func place(p:Node,c:Control,x:float,y:float,w:float,h:float)->Control:
	c.position=Vector2(x,y)
	c.size=Vector2(w,h)
	c.mouse_filter=Control.MOUSE_FILTER_IGNORE
	p.add_child(c)
	return c
func style(color:Color,r:int=10,edge:=Color.TRANSPARENT,shadow:=0)->StyleBoxFlat:
	var s:=StyleBoxFlat.new()
	s.bg_color=color
	s.set_corner_radius_all(r)
	if edge.a>0.:
		s.border_color=edge
		s.set_border_width_all(1)
	if shadow>0:
		s.shadow_size=shadow
		s.shadow_offset=Vector2(0,4)
		s.shadow_color=Color("0009105a")
	return s
func pane(p:Node,x,y,w,h,color:=GLASS,r:=12,edge:=EDGE,shadow:=0)->Panel:
	var c:=Panel.new()
	c.add_theme_stylebox_override("panel",style(color,r,edge,shadow))
	place(p,c,x,y,w,h)
	return c
func rule(p:Node,x,y,w,h:=1,c:=EDGE):
	var line:=ColorRect.new()
	line.color=c
	place(p,line,x,y,w,h)
func text(p:Node,x,y,w,h,value,pt:=17,color:=INK,strong:=false,align:=HORIZONTAL_ALIGNMENT_LEFT,wrap:=false)->Label:
	var l:=Label.new()
	l.text=str(value)
	l.add_theme_font_override("font",bold if strong else regular)
	l.add_theme_font_size_override("font_size",pt)
	l.add_theme_color_override("font_color",color)
	l.add_theme_constant_override("line_spacing",4)
	l.clip_text=true
	l.vertical_alignment=VERTICAL_ALIGNMENT_TOP if wrap else VERTICAL_ALIGNMENT_CENTER
	l.horizontal_alignment=align
	if wrap:l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	place(p,l,x,y,w,h)
	return l
func icon(p:Node,name:String,x,y,px,color:=SKY)->TextureRect:
	var t:=TextureRect.new()
	t.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var path:="res://menu/icons/%s.svg"%name
	t.texture=load(path) if ResourceLoader.exists(path) else preload("res://menu/icons/wings.svg")
	t.modulate=color
	place(p,t,x,y,px,px)
	return t
func photo(p:Node,key:String,x,y,w,h,modulate:=Color.WHITE)->TextureRect:
	var t:=TextureRect.new()
	t.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var path:="res://platform/media/"+key+".png"
	if ResourceLoader.exists(path):t.texture=load(path)
	else:t.texture=preload("res://menu/hangar.png")
	t.modulate=modulate
	place(p,t,x,y,w,h)
	return t
func gradient(p:Node,x,y,w,h,from:Color,to:Color,horizontal:=false):
	var g:=Gradient.new()
	g.colors=PackedColorArray([from,to])
	var map:=GradientTexture2D.new()
	map.gradient=g
	map.fill_to=Vector2.RIGHT if horizontal else Vector2.DOWN
	map.width=256 if horizontal else 2
	map.height=2 if horizontal else 256
	var view:=TextureRect.new()
	view.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	view.texture=map
	place(p,view,x,y,w,h)
func button(p:Node,id:String,x,y,w,h,label:String,action:Callable,theme:="normal",glyph:="",font_size:=16,disabled:=false)->Button:
	var c:=Button.new()
	c.name="Action_"+id
	c.accessibility_name=label
	c.flat=false
	c.text=""
	c.focus_mode=Control.FOCUS_ALL
	var fill:=Color("122f42e0")
	var edge:=EDGE
	var hovered:=Color("245064")
	var down:=Color("18394d")
	var ink:=INK
	match theme:
		"primary":
			fill=MINT
			ink=DEEP
			hovered=Color("c6fff1")
			down=Color("7ac8b7")
		"active":
			fill=Color("23526a")
			edge=Color("7bd8eb66")
			hovered=Color("2e6277")
			ink=SKY
		"nav":
			fill=Color.TRANSPARENT
			edge=Color.TRANSPARENT
			hovered=Color("204359a9")
			ink=MUTED
		"danger":ink=DANGER
		"over":
			fill=Color("071621eb")
			hovered=Color("213d50")
	var focus:=style(Color.TRANSPARENT,9,SKY)
	focus.set_expand_margin_all(2)
	focus.set_border_width_all(2)
	for key in ["normal","hover","pressed","disabled","focus"]:
		var s=focus if key=="focus" else style({"normal":fill,"hover":hovered,"pressed":down,"disabled":Color("172936")}.get(key,fill),8,edge)
		c.add_theme_stylebox_override(key,s)
	c.disabled=disabled
	if disabled:ink=Color("8ca6b3")
	place(p,c,x,y,w,h)
	c.mouse_filter=Control.MOUSE_FILTER_STOP
	c.mouse_default_cursor_shape=Control.CURSOR_ARROW if disabled else Control.CURSOR_POINTING_HAND
	if not glyph.is_empty():
		var inset:float=(w-21)*.5 if label=="" else (15 if theme in ["active","nav"] else 13)
		icon(c,glyph,inset,(h-21)*.5,21,ink)
	if label!="":
		var left:=46 if glyph!="" else 4
		var caption:=text(c,left,0,w-left-4,h,label,font_size,ink,theme in ["primary","active"],HORIZONTAL_ALIGNMENT_LEFT if glyph!="" else HORIZONTAL_ALIGNMENT_CENTER)
		caption.name="Caption"
	if sound.is_valid():
		c.mouse_entered.connect(sound.bind("hover"))
		c.button_down.connect(sound.bind("press"))
		c.pressed.connect(sound.bind("confirm"))
	if action.is_valid():c.pressed.connect(action)
	controls[id]=c
	return c
func bar(p:Node,x,y,w,h,v:float)->ProgressBar:
	var bar:=ProgressBar.new()
	bar.min_value=0.
	bar.max_value=1.
	bar.step=.0001
	bar.value=v
	bar.show_percentage=false
	bar.add_theme_stylebox_override("background",style(Color("344958"),3))
	bar.add_theme_stylebox_override("fill",style(MINT,3))
	place(p,bar,x,y,w,h)
	return bar
