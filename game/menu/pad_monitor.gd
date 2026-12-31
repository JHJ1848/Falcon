extends Control
## Observe the selected physical device independently of mouse/keyboard focus.
## Read held controls once on connection, then repaint only the affected gauge.
const Controller=preload("res://controller.gd")
const Source=preload("res://systems/input_source.gd")
const KEYS={
	JOY_BUTTON_A:"A",JOY_BUTTON_B:"B",JOY_BUTTON_X:"X",JOY_BUTTON_Y:"Y",
	JOY_BUTTON_LEFT_SHOULDER:"LB",JOY_BUTTON_RIGHT_SHOULDER:"RB",JOY_BUTTON_BACK:"Back",
	JOY_BUTTON_DPAD_LEFT:"←",JOY_BUTTON_DPAD_UP:"↑",JOY_BUTTON_DPAD_DOWN:"↓",JOY_BUTTON_DPAD_RIGHT:"→",
	JOY_BUTTON_LEFT_STICK:"L3",JOY_BUTTON_RIGHT_STICK:"R3",JOY_BUTTON_START:"Start"
}
const EXIT_HOLD:=.7

class StickPlot extends Control:
	const UI=preload("res://career/instrument_style.gd")
	var raw:=Vector2.ZERO
	var response:=Vector2.ZERO
	var connected:=false
	var readout:Label
	var curve:=1

	func sample(value:Vector2,online:bool):
		connected=online
		raw=value if online and value.is_finite() else Vector2.ZERO
		response=Controller.shape(raw,Profile.pad_deadzone,curve)
		readout.text="X  %+.3f     Y  %+.3f"%[raw.x,raw.y] if online else "—"
		queue_redraw()

	func _draw():
		var center:=size*.5
		var radius:=center.x-9.
		draw_circle(center,radius,Color(UI.NIGHT,.48))
		draw_arc(center,radius,0.,TAU,72,UI.EDGE,1.5,true)
		for axis in [Vector2.RIGHT,Vector2.DOWN]:
			draw_line(center-axis*radius,center+axis*radius,UI.EDGE,1.,true)
		draw_circle(center,radius*Profile.pad_deadzone,Color(UI.SKY,.10))
		draw_arc(center,radius*Profile.pad_deadzone,0.,TAU,36,Color(UI.SKY,.45),1.,true)
		if connected:
			draw_arc(center+raw*radius,7.,0.,TAU,24,UI.AMBER,2.,true)
			draw_circle(center+response*radius,4.,UI.SKY,true,-1.,true)

var hub
var device:=-2
var nameplate:Label
var exit_hint:Label
var progress:ColorRect
var plots:Array[StickPlot]=[]
var triggers:Array=[]
var caps:Dictionary={}
var on:StyleBoxFlat
var off:StyleBoxFlat
var hold_device:=-1
var held:=0.
var last_pulse:=-1000

func setup(menu):
	hub=menu
	set_process(false)
	var panel=hub.glass(self,175,55,930,610,32,Color(.014,.04,.066,.90))
	hub.label(panel,35,21,231,54,"测试手柄",30,hub.INK,hub.bold)
	nameplate=hub.label(panel,275,27,539,43,"",18,hub.SKY,hub.bold,HORIZONTAL_ALIGNMENT_RIGHT)
	nameplate.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	nameplate.mouse_filter=MOUSE_FILTER_PASS
	hub.key_button(panel,"back",848,25,48,48,"","cross",false,18,"返回",24)
	for y in [91,332,477]:hub.line(panel,34,y,862,1,Color(1,1,1,.18))
	hub.line(panel,578,113,1,199,Color(1,1,1,.14))
	for i in 2:
		var x:=34+i*270
		hub.label(panel,x,101,252,34,["左摇杆","右摇杆"][i],18,hub.INK,hub.bold,HORIZONTAL_ALIGNMENT_CENTER)
		var plot:=StickPlot.new()
		plot.curve=Profile.pad_curve if i==0 else 1
		hub.box(panel,plot,x+48,133,156,156)
		plot.readout=hub.label(panel,x,289,252,33,"",17,hub.AMBER,hub.mono,HORIZONTAL_ALIGNMENT_CENTER)
		plots.append(plot)
		var dot=hub.box(panel,Panel.new(),610+i*144,113,14,14)
		dot.add_theme_stylebox_override("panel",hub.Instruments.surface(Color.TRANSPARENT,hub.AMBER,7,2) if i==0 else hub.Instruments.surface(hub.SKY,Color.TRANSPARENT,7,0))
		hub.label(panel,632+i*144,102,117,36,["原始输入","响应输出"][i],16,hub.AMBER if i==0 else hub.SKY,hub.bold)
		var y:=183+i*68
		var key=hub.label(panel,610,y,85,32,"",17,hub.INK,hub.bold)
		var value=hub.label(panel,751,y,141,32,"",17,hub.INK,hub.mono,HORIZONTAL_ALIGNMENT_RIGHT)
		hub.line(panel,610,y+37,282,7,Color(1,1,1,.15))
		triggers.append({"key":key,"text":value,"bar":hub.line(panel,610,y+37,0,7,hub.SKY)})
	hub.label(panel,610,142,282,32,L10n.ui("摇杆死区")+"    %d%%"%roundi(Profile.pad_deadzone*100.),16,hub.MUTED)
	on=hub.Instruments.surface(hub.SKY,hub.INK,11)
	off=hub.Instruments.surface(Color(hub.DARK,.6),Color(hub.SKY,.28),11)
	for code in KEYS:
		var i:=caps.size()
		var cap=hub.box(panel,Panel.new(),34+i%7*124,350+i/7*58,117,46)
		hub.label(cap,0,0,117,46,"",18,hub.INK,hub.bold,HORIZONTAL_ALIGNMENT_CENTER)
		caps[code]=cap
	exit_hint=hub.label(panel,35,495,624,37,"",18,hub.INK,hub.bold)
	progress=hub.line(panel,35,533,0,2,hub.SKY)
	hub.label(panel,35,541,620,35,"松开摇杆后仍有偏移时，可适当增大死区。",15,hub.MUTED)
	hub.key_button(panel,"pad_rumble",681,511,215,54,"测试振动","",false,17,"",12)
	Input.joy_connection_changed.connect(_connection)
	Profile.activity_changed.connect(_activity)
	refresh_hints()

func _connection(id:int,connected:bool):
	if not connected and id==hold_device:_cancel_hold()
	refresh_hints()

func _activity(active:bool):
	_cancel_hold()
	if active:_read_device()

func refresh_hints():
	if not is_inside_tree():return
	var pads:=Input.get_connected_joypads()
	var next:=Profile.input_source.pad_id
	if next not in pads:next=device if device in pads else (-1 if pads.is_empty() else pads[0])
	if next==device:return
	_cancel_hold()
	device=next
	var title:=Input.get_joy_name(device) if device>=0 else ""
	var model:=Source.model_hint(title,Input.get_joy_info(device)) if device>=0 else ""
	nameplate.text=title if title!="" else L10n.ui("设备名称未知" if device>=0 else "未连接手柄")
	nameplate.tooltip_text=title
	nameplate.add_theme_color_override("font_color",hub.SKY if device>=0 else hub.MUTED)
	_labels(Profile.input_source.label_model(model))
	_read_device()

func _labels(model:String):
	for code in KEYS:caps[code].get_child(0).text=Source.cap_for(model,KEYS[code])
	for i in 2:triggers[i].key.text=Source.cap_for(model,["LT","RT"][i])
	var text:=L10n.ui("长按 B 0.7 秒，或按 Start / Esc 返回")
	L10n.assign(exit_hint,text.replace(" B "," "+Source.cap_for(model,"B")+" ").replace("Start /",Source.cap_for(model,"Start")+" /"))
	var pulse:Button=hub.buttons.pad_rumble
	pulse.disabled=device<0 or not Profile.pad_vibration
	pulse.modulate.a=.55 if pulse.disabled else 1.
	pulse.mouse_default_cursor_shape=CURSOR_ARROW if pulse.disabled else CURSOR_POINTING_HAND
	pulse.accessibility_name=L10n.ui("测试振动" if Profile.pad_vibration else "振动已关闭")
	L10n.assign(pulse.get_child(1),("" if pulse.disabled else Source.cap_for(model,"X")+"    ")+pulse.accessibility_name)

func _read_device():
	for code in KEYS:_light(code,device>=0 and Input.is_joy_button_pressed(device,code))
	for i in 2:
		var value:=Vector2.ZERO
		if device>=0:value=Vector2(Input.get_joy_axis(device,2*i),Input.get_joy_axis(device,2*i+1))
		plots[i].sample(value,device>=0)
		_trigger(i,Input.get_joy_axis(device,JOY_AXIS_TRIGGER_LEFT+i) if device>=0 else 0.)

func _light(code:int,down:bool):
	if not caps.has(code):return
	var cap:Panel=caps[code]
	cap.add_theme_stylebox_override("panel",on if down else off)
	cap.get_child(0).add_theme_color_override("font_color",hub.DARK if down else hub.INK)
	cap.modulate.a=1. if device>=0 else .5

func _trigger(i:int,value:float):
	var amount:=clampf(value,0.,1.)
	triggers[i].bar.size.x=282.*amount
	triggers[i].text.text="%d%%"%roundi(amount*100.) if device>=0 else "—"

func _axis(axis:int,value:float):
	if not is_finite(value):return
	if axis in [JOY_AXIS_TRIGGER_LEFT,JOY_AXIS_TRIGGER_RIGHT]:
		_trigger(axis-JOY_AXIS_TRIGGER_LEFT,value)
	elif axis>=JOY_AXIS_LEFT_X and axis<=JOY_AXIS_RIGHT_Y:
		var plot:=plots[axis/2]
		var raw:=plot.raw
		raw[axis%2]=clampf(value,-1.,1.)
		plot.sample(raw,true)

func act(id:String):
	if id=="back":
		hub.pad_nav.lock_current()
		hub.menu_audio.command(hub.page,id)
		hub.show_page("settings","pad_monitor")
	elif id=="pad_rumble":
		if Profile.isolated or not Profile.pad_vibration or device not in Input.get_connected_joypads():return
		if Time.get_ticks_msec()-last_pulse<450:return
		last_pulse=Time.get_ticks_msec()
		Input.start_joy_vibration(device,.3,.42,.14)

func handle(e:InputEvent)->bool:
	if e is InputEventJoypadMotion:
		if device>=0 and device==e.device:_axis(e.axis,e.axis_value)
		return true
	if not e is InputEventJoypadButton:return false
	if e.device<0:return true
	if e.device==device:
		_light(e.button_index,e.pressed)
		if e.pressed and e.button_index==JOY_BUTTON_X:act("pad_rumble")
	if e.button_index==JOY_BUTTON_START and e.pressed:act("back")
	elif e.button_index==JOY_BUTTON_B:
		if e.pressed and hold_device<0:
			hold_device=e.device
			set_process(true)
		elif not e.pressed and hold_device==e.device:_cancel_hold()
	return true

func _cancel_hold():
	hold_device=-1
	held=0.
	progress.size.x=0.
	set_process(false)

func _process(dt:float):
	held+=dt
	progress.size.x=390.*minf(1.,held/EXIT_HOLD)
	if held>=EXIT_HOLD:
		_cancel_hold()
		act("back")
