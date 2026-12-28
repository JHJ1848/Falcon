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

# Only stock jets match the packaged cards. Upgraded hardware, pilot
# markings and custom finishes render once from the actual equipment.
static func stock_card(i:int)->bool:
	return Profile.paint[i]<Profile.PAINT_NEED.size() and Profile.logbook.serial(i)==-1 and Profile.levels[i].count(1)==Profile.levels[i].size() and Profile.depot.racks[i].is_empty()

static func thumbnail(menu,card:Control,i:int):
	var style:int=Profile.paint[i]
	if stock_card(i):
		var jet=TextureRect.new()
		jet.texture=load("res://menu/thumbs/air_%d_%d.webp"%[i,style])
		jet.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		jet.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		menu.box(card,jet,0,78,385,209)
	else:
		menu.models.card(card,i,Rect2i(0,78,385,209),_pose)

static func _pose(model):
	model.auto_turn=false
	model.yaw=-.92
	model.pitch=.38
	model.zoom=.84
	model.refresh()
	model.set_process(false)

func _rank_style(index:int)->bool:
	return index>=Profile.PAINT_NEED.size()

func _requirement(index:int)->int:
	if _rank_style(index):return Profile.PAINT_RANK[index-Profile.PAINT_NEED.size()]
	return Profile.PAINT_NEED[index]

func _progress(index:int)->int:
	return Profile.logbook.rank() if _rank_style(index) else Profile.stars()

func _hint(index:int)->String:
	var style:String=Profile.PAINT_NAMES[index]
	if _rank_style(index):return "飞行员达到 Lv.%d 解锁「%s」"%[_requirement(index),style]
	return "再获 %d 枚勋章解锁「%s」"%[_requirement(index)-Profile.stars(),style]

func setup(menu):
	hub=menu
	frame=Profile.active
	var aircraft=Profile.catalog[frame]
	hub.title_bar("战机涂装","L I V E R Y")
	var medals=hub.glass(self,1054,36,180,48,24)
	hub.icon(medals,"medal",19,13,22,22,AMBER)
	hub.label(medals,52,0,48,48,"勋章",16,hub.INK,hub.bold)
	hub.label(medals,100,0,76,48,"%02d / 27"%Profile.stars(),17,hub.INK,hub.mono)

	hub.view=hub.models.take(self,frame,25,80,832,592)
	hub.view.mouse_filter=Control.MOUSE_FILTER_STOP
	hub.view.setup(frame,-1)
	hub.label(self,69,131,509,32,aircraft.id+"    /    "+aircraft.name,19,hub.MUTED,hub.bold)
	title=hub.label(self,66,160,523,69,"",44,hub.INK,hub.bold)
	hub.preview_help=hub.label(self,68,604,289,48,"",16,hub.INK)
	var reset=hub.key_button(self,"center",697,604,137,48,"复位","orbit",false,16,"复位视角",22)

	var panel=hub.instrument(self,862,104,372,580)
	hub.label(panel,24,6,163,44,"涂装款式",21,hub.INK,hub.bold)
	hub.label(panel,177,6,168,44,"飞行员  Lv.%02d"%Profile.logbook.rank(),16,hub.SKY,hub.bold, HORIZONTAL_ALIGNMENT_RIGHT)
	hub.line(panel,24,303,324,1,Color(1,1,1,.25))
	for index in Profile.PAINT_NAMES.size():
		var name_text=Profile.PAINT_NAMES[index]
		var y=51+50*index+(9 if _rank_style(index) else 0)
		var b=hub.key_button(panel,"paint"+str(index),20,y,332,44,"","",false,18,"",15)
		sample(hub,b,frame,index,17,10,76,24)
		hub.label(b,109,0,80,44,name_text,18,hub.INK,hub.bold)
		var open=Profile.livery_open(index)
		b.accessibility_name=L10n.ui(name_text if open else _hint(index))
		if open:
			flags.append(hub.label(b,196,0,116,44,"",15,hub.SKY,hub.bold,HORIZONTAL_ALIGNMENT_RIGHT))
		else:
			flags.append(null)
			hub.icon(b,"lock",222,13,18,18,hub.MUTED)
			if _rank_style(index):hub.label(b,248,0,32,44,"Lv.",15,hub.SKY,hub.mono)
			else:hub.icon(b,"medal",257,12,19,19,AMBER)
			hub.label(b,281,0,34,44,"%02d"%_requirement(index),17,hub.INK,hub.mono)
		b.focus_entered.connect(preview.bind(index))
		rows.append(b)
	assist=hub.label(panel,24,458,324,35,"",16,hub.INK)
	hub.line(panel,24,496,324,3,Color(1,1,1,.2))
	progress=hub.line(panel,24,496,0,3,AMBER)
	action=hub.key_button(panel,"equip",20,514,332,48,"","",true,19,"",20)
	action.gui_input.connect(hub.hangar_audio.disabled_press.bind(action))
	action_text=hub.label(action,0,0,332,48,"",19,hub.DARK,hub.bold,HORIZONTAL_ALIGNMENT_CENTER)
	for i in rows.size():
		var row=rows[i]
		row.focus_neighbor_left=row.get_path_to(reset)
		row.focus_neighbor_top=row.get_path_to(hub.buttons.back if i==0 else rows[i-1])
		if i+1<rows.size():row.focus_neighbor_bottom=row.get_path_to(rows[i+1])
	hub.buttons.back.focus_neighbor_right=hub.buttons.back.get_path_to(rows[0])
	preview(Profile.paint[frame])

func preview(index:int):
	if selected==index:return
	if selected>=0:hub.hangar_audio.swatch(index)
	selected=index
	hub.view.show_paint(index)
	L10n.assign(title,Profile.PAINT_NAMES[index])
	title.modulate.a=.48
	title.create_tween().tween_property(title,"modulate:a",1.,.14)
	update_state()

func update_state():
	var equipped=Profile.paint[frame]
	var open=Profile.livery_open(selected)
	var installed=equipped==selected
	var need=_requirement(selected)
	var count=_progress(selected)
	var current=rows[selected]
	for i in rows.size():
		var pane=rows[i].get_child(0).material
		pane.set_shader_parameter("tint",Color(.055,.245,.347,.9) if selected==i else Color(.025,.059,.089,.78))
		if flags[i]:L10n.assign(flags[i],"已应用" if equipped==i else "已解锁")
	if not open:
		L10n.assign(assist,_hint(selected))
		L10n.assign(action_text,"尚未解锁")
	elif installed:
		L10n.assign(assist,"已解锁全部 %d 款涂装"%rows.size())
		for i in rows.size():
			if not Profile.livery_open(i):
				need=_requirement(i)
				count=_progress(i)
				L10n.assign(assist,_hint(i))
				break
		L10n.assign(action_text,"已应用")
	else:
		L10n.assign(assist,"已解锁，可免费应用于"+Profile.catalog[frame].name)
		L10n.assign(action_text,"应用涂装")
	progress.size.x=324. if count>=need else 324.*count/need
	progress.color=hub.SKY if count>=need else AMBER
	action.accessibility_name=L10n.ui(action_text.text)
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
	hub.hangar_audio.painted()
	rows[selected].grab_focus()
	update_state()
	flags[selected].modulate.a=0.
	flags[selected].create_tween().tween_property(flags[selected],"modulate:a",1.,.2)
