extends "res://career/instrument_style.gd"
# One set of actions serves the printed shortcuts, buttons and stick focus.
var bench
var sheet:=Control.new()
var buttons:Dictionary={}
var throttle:=HSlider.new()
var burning:=false
var _mode:=-1
var _width:=1280.
var _height:=720.
var _plate:=surface(Color(.023,.048,.071,.77),Color(EDGE,.25),19)
var _inlay:=surface(Color(.112,.167,.213,.71),Color(EDGE,.31),12)
var _hot:=surface(Color(.207,.319,.379,.82),Color(SKY,.8),12)
var _light:=surface(Color("d0ecf6"),Color(INK,.91),12)
var _light_hover:=surface(INK,SKY,12)
var _focus:=surface(Color.TRANSPARENT,SKY,13,2)
const MODE={"FUEL OUT":"燃油耗尽","STOP":"停机","COAST":"惰转","START":"启动中","REHEAT":"加力","IDLE":"慢车","DRY":"正常推力"}
const CONTROL=[KEY_I,KEY_SHIFT,KEY_E,KEY_X,KEY_G,KEY_R,KEY_M,KEY_F]
const BUILD=[KEY_LEFT,KEY_RIGHT,KEY_TAB,KEY_G]
const VIEWS=[KEY_1,KEY_2,KEY_3,KEY_4]

func _ready():
	add_child(sheet)
	sheet.mouse_filter=MOUSE_FILTER_IGNORE
	_button(KEY_ESCAPE,"返回","Esc 返回主菜单")
	buttons[KEY_ESCAPE].icon=preload("res://menu/icons/back.svg")
	buttons[KEY_ESCAPE].add_theme_constant_override("icon_max_width",19)
	buttons[KEY_ESCAPE].expand_icon=true
	for i in 4:
		_button(VIEWS[i],"%d   %s"%[i+1,["全景","进气","喷口","侧面"][i]],"切换试车镜头")
	var labels=["I   启动","Shift   加力","E   展开","X   剖视","G   装配","R   重置","M   静音","F   试飞"]
	var tips=["启停发动机","启动后按住进入加力","停机后展开或合拢各级组件","显示内部转子","逐步装配二十道工序","复位并加满燃油","开关试车台音效","进入经典裂谷试飞"]
	for i in CONTROL.size():_button(CONTROL[i],labels[i],tips[i])
	_button(KEY_LEFT,"←   上一步","回到上一步")
	_button(KEY_RIGHT,"→   下一步","装入下一个组件")
	_button(KEY_TAB,"Tab   单件查看","切换单件和累计装配")
	buttons[KEY_SHIFT].button_down.connect(func():
		burning=bench.start
		if not burning:bench.message("先启动发动机，再按住加力。"))
	buttons[KEY_SHIFT].button_up.connect(func():burning=false)
	throttle.min_value=0
	throttle.max_value=100
	throttle.step=1.
	throttle.tooltip_text=L10n.ui("油门杆   /   W 增油   S 减油")
	throttle.accessibility_name=L10n.ui("油门百分比")
	throttle.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	var rail:=surface(Color("334857"),Color.TRANSPARENT,3,0)
	rail.set_content_margin_all(2.)
	throttle.add_theme_stylebox_override("slider",rail)
	var active_rail:=surface(SKY,Color.TRANSPARENT,3,0)
	active_rail.set_content_margin_all(2.)
	throttle.add_theme_stylebox_override("grabber_area",active_rail)
	throttle.add_theme_stylebox_override("grabber_area_highlight",active_rail)
	throttle.add_theme_constant_override("center_grabber",1)
	throttle.value_changed.connect(func(v):if bench.start:bench.power=clampf(v*.01,0.,1.))
	sheet.add_child(throttle)
	resized.connect(layout)
	layout()
	refresh()

func _button(key:int,value:String,hint:String):
	var b:=Button.new()
	b.set_meta("shortcut",value)
	b.tooltip_text=L10n.ui("返回主菜单" if Profile.touch_hint and key==KEY_ESCAPE else hint)
	b.accessibility_name=b.tooltip_text
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font",bold)
	b.add_theme_font_size_override("font_size",16)
	b.add_theme_stylebox_override("focus",_focus)
	b.add_theme_stylebox_override("disabled",_inlay)
	b.add_theme_color_override("font_disabled_color",Color(MUTED,.46))
	b.focus_mode=FOCUS_ALL
	ScoreAudio.bind_hover(b)
	if key!=KEY_SHIFT:b.pressed.connect(bench.key.bind(key))
	sheet.add_child(b)
	buttons[key]=b
	_skin(key,false)

func _skin(key:int,lit:bool):
	var b:Button=buttons[key]
	if b.has_meta("selected") and b.get_meta("selected")==lit:return
	b.set_meta("selected",lit)
	b.add_theme_stylebox_override("normal",_light if lit else _inlay)
	b.add_theme_stylebox_override("hover",_light_hover if lit else _hot)
	b.add_theme_stylebox_override("pressed",_light)
	b.add_theme_color_override("font_color",NIGHT if lit else INK)
	b.add_theme_color_override("font_hover_color",NIGHT if lit else INK)
	b.add_theme_color_override("font_focus_color",NIGHT if lit else INK)
	b.add_theme_color_override("font_pressed_color",NIGHT)

func _fit(widget:Control,x:float,y:float,w:float,h:float):
	widget.position=Vector2(x,y)
	widget.size=Vector2(w,h)

func layout():
	if not is_node_ready() and buttons.is_empty():return
	var area:=Layout.safe(size)
	var ratio=minf(area.size.x/1280.,area.size.y/720.)
	if ratio<=0.:return
	sheet.position=area.position
	_width=area.size.x/ratio
	_height=area.size.y/ratio
	sheet.scale=Vector2.ONE*ratio
	sheet.size=Vector2(_width,_height)
	var build=bench.step_id>=0
	_fit(buttons[KEY_ESCAPE],30.,25.,98,47)
	for i in VIEWS.size():
		_fit(buttons[VIEWS[i]],_width-466.+111.*i,25.,103.,47.)
		buttons[VIEWS[i]].visible=not build
	for key in CONTROL:buttons[key].visible=not build
	for key in BUILD:buttons[key].visible=build or key==KEY_G
	var row=BUILD if build else CONTROL
	var width=(_width-96.+10.)/row.size()
	for i in row.size():_fit(buttons[row[i]],48.+width*i,_height-83.,width-10.,45.)
	_fit(throttle,48.,_height-128.,(_width-96.)/7.-28.,28.)
	throttle.visible=not build
	if not bench.manual or bench.filming:sheet.hide()
	queue_redraw()

func _caption(key:int,value:String):
	if Profile.touch_hint and "   " in value:value=value.get_slice("   ",1)
	L10n.assign(buttons[key],value)

var _source:=-1
func refresh():
	if _source!=Profile.input_source.source:
		_source=Profile.input_source.source
		for key in buttons:_caption(key,buttons[key].get_meta("shortcut"))
	var assemble=bench.step_id>=0
	if _mode!=int(assemble):
		_mode=int(assemble)
		layout()
	_caption(KEY_I,"I   关机" if bench.start else "I   启动")
	_caption(KEY_M,"M   开启声音" if bench.mixer.muted or Profile.muted else "M   静音")
	_caption(KEY_E,"E   合拢" if bench.exploded else "E   展开")
	_caption(KEY_X,"X   外壳" if bench.unit.show_core else "X   剖视")
	_caption(KEY_G,"G   返回试车" if assemble else "G   装配")
	_caption(KEY_TAB,"Tab   累计装配" if bench.solo else "Tab   单件查看")
	buttons[KEY_LEFT].disabled=bench.step_id<=0
	buttons[KEY_RIGHT].disabled=bench.step_id==bench.steps.size()-1
	_skin(KEY_I,not bench.start)
	_skin(KEY_SHIFT,bench.hot and bench.start)
	_skin(KEY_E,bench.exploded)
	_skin(KEY_X,bench.unit.show_core)
	_skin(KEY_RIGHT,assemble)
	for i in 4:_skin(VIEWS[i],i+1==bench.active_camera and not bench.drag)
	throttle.editable=bench.start
	throttle.set_value_no_signal(roundf(bench.power*100))
	queue_redraw()

func _line(x:float,y:float,text:String,pt:int,color:Color,font:Font,span:float=-1.,align:int=HORIZONTAL_ALIGNMENT_LEFT):
	L10n.draw(self,font,Vector2(x,y),text,align,span,pt,color)

func _bar(x:float,y:float,w:float,amount:float,tint:Color):
	draw_rect(Rect2(x,y,w,3.),Color("334857"))
	draw_rect(Rect2(x,y,clampf(amount,0.,1.)*w,3.),tint)

func _draw():
	if not bench or not is_instance_valid(bench):return
	var state=bench.state
	var w=_width
	var h=_height
	var bottom=h-207.
	draw_set_transform(sheet.position,0.,sheet.scale)
	var build=bench.step_id>=0
	var status=MODE.get(state.label,state.label)
	if build:status="单件查看" if bench.solo else "逐步装配"
	elif bench.exploded or bench.amount>.001:status="分解展示"
	elif bench.unit.show_core:status="核心剖视"
	var accent=AMBER if state.burner>.07 else SKY
	var xx:=154. if sheet.visible else 36.
	_line(xx,59.,"动力试车",28,INK,bold)
	_line(xx+156.,57.,bench.model_id,18 if bench.stand else 22,SKY,gauge)
	draw_circle(Vector2(xx+(308. if bench.stand else 266.),49.),4.,accent)
	_line(xx+(322. if bench.stand else 280.),56.,status,17,accent,regular)
	if build:_line(w-510.,56.,"当前模块     /     "+bench.steps[bench.step_id].module,18,SKY,bold,480.,HORIZONTAL_ALIGNMENT_RIGHT)
	if bench.note_time>0:
		_line(33.,111.,bench.note,17,AMBER,bold)
	elif sheet.visible:
		_line(33.,107.,"拖动旋转     ·     滚轮缩放" if not bench.start else "W / S   调节油门     ·     按住 Shift 加力",15,MUTED,regular)
	draw_style_box(_plate,Rect2(26.,bottom,w-52.,188.))
	if build:
		var j:int=bench.step_id
		var step=bench.steps[j]
		_line(48.,bottom+39.,"装配步骤   %02d / %02d"%( [j+1,bench.steps.size()] ),16,SKY,bold)
		_line(48.,bottom+78.,step.zh,25,INK,bold)
		_line(w-359.,bottom+72.,"本步共 %d 件"%step.objects.size(),16,MUTED,regular,310.,HORIZONTAL_ALIGNMENT_RIGHT)
		var spread=(w-94.)/bench.steps.size()
		for n in bench.steps.size():_bar(48.+spread*n,bottom+98.,spread-4.,1. if n<=j else 0.,SKY)
		return
	var items=[["油门","%",100*bench.power,100],["低压转速 N1","%",state.n1*100,100],["高压转速 N2","%",state.n2*100,100],
		["推力","kN",state.thrust,state.data.wet_kN],["燃油流量","kg/s",state.flow,1.05*state.data.wet_kN*state.data.tsfc_wet/3.6],
		["排气温度","°C",state.temp,960],["喷口开度","%",state.actuator*100,100]]
	var spacing=(w-72.)/items.size()
	for i in items.size():
		var a=items[i]
		var x:float=48.+spacing*i
		var c=accent if i in [0,3] else INK
		_line(x,bottom+34.,a[0],16,MUTED,regular)
		_line(x,bottom+34.,a[1],15,MUTED,gauge,spacing-28.,HORIZONTAL_ALIGNMENT_RIGHT)
		_line(x,bottom+73.,("%.2f" if i==4 else "%.1f")%a[2],29,c,gauge)
		if i>0 or not sheet.visible:_bar(x,bottom+92.,spacing-28.,a[2]/a[3],c)
	if not sheet.visible:_line(48.,h-51.,bench.model_id+"     /     动力试车      %.2f s"%bench.elapsed,17,INK,gauge)
