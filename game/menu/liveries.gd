extends Control

const FINISH=preload("res://career/aircraft_finish.gd")
const AMBER=Color("ffbb66")
var hub
var frame:int
var selected:int=-1
var title:Label
var assist:Label
var action:Button
var action_text:Label
var progress:ColorRect
var flags:Array=[]
var rows:Array=[]

# Draw the same body, panel and trim colours as the aircraft material.
class Swatch extends Control:
	var colors:Array
	func _draw():
		var w=size.x
		var h=size.y
		var cut=h*.28
		var a=w*.43
		var b=w*.72
		var shell=PackedVector2Array([Vector2(cut,0),Vector2(w,0),Vector2(w-cut,h),Vector2(0,h)])
		draw_colored_polygon(shell,colors[0])
		draw_colored_polygon(PackedVector2Array([Vector2(a+cut,0),Vector2(b+cut,0),Vector2(b,h),Vector2(a,h)]),colors[1])
		draw_colored_polygon(PackedVector2Array([Vector2(b+cut,0),Vector2(w,0),Vector2(w-cut,h),Vector2(b,h)]),colors[2])
		shell.append(shell[0])
		draw_polyline(shell,Color(1,1,1,.48),1.,true)

static func sample(menu,parent:Control,i:int,id:int,x:int,y:int,w:int,h:int):
	var chip=Swatch.new()
	chip.colors=FINISH.swatches(i,id)
	menu.box(parent,chip,x,y,w,h)

func setup(menu):
	hub=menu
	frame=Profile.active
	var aircraft=Profile.catalog[frame]
	hub.title_bar("战机涂装","L I V E R Y")
	var medals=hub.glass(self,1054,36,180,48,24)
	hub.icon(medals,"medal",19,13,22,22,AMBER)
	hub.label(medals,52,0,48,48,"勋章",16,hub.INK,hub.bold)
	hub.label(medals,100,0,76,48,"%02d / 27"%Profile.stars(),17,hub.INK,hub.mono)

	hub.view=hub.PREVIEW.new()
	hub.box(self,hub.view,25,80,832,592)
	hub.view.mouse_filter=Control.MOUSE_FILTER_STOP
	hub.view.setup(frame,-1)
	hub.label(self,69,131,509,32,aircraft.id+"    /    "+aircraft.name,19,hub.MUTED,hub.bold)
	title=hub.label(self,66,160,523,69,"",44,hub.INK,hub.bold)
	hub.preview_help=hub.label(self,68,604,289,48,"",16,hub.INK)
	var reset=hub.key_button(self,"center",697,604,137,48,"复位","orbit",false,16,"复位视角",22)

	var panel=hub.glass(self,862,112,372,550,28,hub.SOLID)
	hub.label(panel,24,12,163,44,"涂装款式",21,hub.INK,hub.bold)
	hub.label(panel,177,12,168,44,"仅改变外观",15,hub.MUTED,hub.regular,HORIZONTAL_ALIGNMENT_RIGHT)
	for index in Profile.PAINT_NAMES.size():
		var name_text=Profile.PAINT_NAMES[index]
		var b=hub.key_button(panel,"paint"+str(index),20,66+67*index,332,56,"","",false,18,"",17)
		sample(hub,b,frame,index,17,14,76,28)
		hub.label(b,109,0,80,56,name_text,19,hub.INK,hub.bold)
		var open=Profile.livery_open(index)
		b.accessibility_name=name_text if open else "%s，需 %d 枚勋章"%[name_text,Profile.PAINT_NEED[index]]
		if open:
			flags.append(hub.label(b,196,0,116,56,"",15,hub.SKY,hub.bold,HORIZONTAL_ALIGNMENT_RIGHT))
		else:
			flags.append(null)
			hub.icon(b,"lock",224,19,18,18,hub.MUTED)
			hub.icon(b,"medal",257,18,19,19,AMBER)
			hub.label(b,281,0,34,56,"%02d"%Profile.PAINT_NEED[index],17,hub.INK,hub.mono)
		b.focus_entered.connect(preview.bind(index))
		rows.append(b)
	assist=hub.label(panel,24,402,324,35,"",16,hub.INK)
	hub.line(panel,24,444,324,3,Color(1,1,1,.2))
	progress=hub.line(panel,24,444,0,3,AMBER)
	action=hub.key_button(panel,"equip",20,469,332,60,"","",true,19,"",20)
	action_text=hub.label(action,0,0,332,60,"",19,hub.DARK,hub.bold,HORIZONTAL_ALIGNMENT_CENTER)
	for i in rows.size():
		var row=rows[i]
		row.focus_neighbor_left=row.get_path_to(reset)
		row.focus_neighbor_top=row.get_path_to(hub.buttons.back if i==0 else rows[i-1])
		if i+1<rows.size():row.focus_neighbor_bottom=row.get_path_to(rows[i+1])
	hub.buttons.back.focus_neighbor_right=hub.buttons.back.get_path_to(rows[0])
	preview(Profile.paint[frame])

func preview(index:int):
	if selected==index:return
	selected=index
	hub.view.show_paint(index)
	title.text=Profile.PAINT_NAMES[index]
	title.modulate.a=.48
	title.create_tween().tween_property(title,"modulate:a",1.,.14)
	update_state()

func update_state():
	var equipped=Profile.paint[frame]
	var open=Profile.livery_open(selected)
	var installed=equipped==selected
	var need=Profile.PAINT_NEED[selected]
	var count=Profile.stars()
	var current=rows[selected]
	for i in rows.size():
		var pane=rows[i].get_child(0).material
		pane.set_shader_parameter("tint",Color(.055,.245,.347,.9) if selected==i else Color(.025,.059,.089,.78))
		if flags[i]:flags[i].text="已应用" if equipped==i else "已解锁"
	if not open:
		assist.text="再获 %d 枚勋章即可解锁"%(need-count)
		action_text.text="尚未解锁"
	elif installed:
		assist.text="已解锁全部 %d 款涂装"%rows.size()
		for i in rows.size():
			if Profile.PAINT_NEED[i]>count:
				need=Profile.PAINT_NEED[i]
				assist.text="再获 %d 枚勋章解锁「%s」"%[need-count,Profile.PAINT_NAMES[i]]
				break
		action_text.text="已应用"
	else:
		assist.text="已解锁，可免费应用于"+Profile.catalog[frame].name
		action_text.text="应用涂装"
	progress.size.x=324. if count>=need else 324.*count/need
	progress.color=hub.SKY if count>=need else AMBER
	action.accessibility_name=action_text.text
	action.disabled=installed or not open
	action.mouse_default_cursor_shape=Control.CURSOR_ARROW if action.disabled else Control.CURSOR_POINTING_HAND
	action.modulate.a=.62 if action.disabled else 1.
	action.focus_neighbor_top=action.get_path_to(current)
	action.focus_neighbor_left=action.get_path_to(current)
	hub.buttons.center.focus_neighbor_right=hub.buttons.center.get_path_to(current)
	current.focus_neighbor_right=current.get_path_to(current if action.disabled else action)
	rows.back().focus_neighbor_bottom=rows.back().get_path_to(rows[0] if action.disabled else action)

func equip():
	if action.disabled or not Profile.equip_paint(selected):return
	rows[selected].grab_focus()
	update_state()
	flags[selected].modulate.a=0.
	flags[selected].create_tween().tween_property(flags[selected],"modulate:a",1.,.2)
