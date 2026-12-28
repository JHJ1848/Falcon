extends "res://career/instrument_style.gd"
## This editor shares the runtime's canvas, hit tests, dial renderer and
## placement solver. All edits remain in the draft until explicit save.
const Face=preload("res://systems/touch_face.gd")
const Abilities=preload("res://systems/abilities.gd")
const NAMES={"stick":"操纵杆","boost":"推力","brake":"制动","sweep":"收翼","pause":"暂停","cam":"镜头","tools":"更多"}
const Badge=preload("res://systems/skill_badge.gd")
var badges:={}
var hub
var draft:Dictionary
var selected:="stick"
var bounds:Rect2
var boxes:Dictionary
var panel:Control
var values:={}
var finger_id:=-1
var offset:Vector2
var original:Rect2
var original_cfg:Vector4

func setup(menu):
	hub=menu
	for slot in 2:
		var id:="ability"+str(slot)
		badges[id]=Badge.mount(self,Profile.active,slot,Rect2())
	draft=Profile.touch_layout.duplicate(true)
	panel=hub.glass(self,0,0,326,610,20,Color(.014,.042,.068,.94))
	hub.label(panel,18,9,226,42,"触控布局",23,INK,bold)
	hub.key_button(panel,"back",256,7,56,51,"","cross",false,16,"取消",16)
	hub.label(panel,18,53,292,27,"拖动控件，空出航线与告警区域",15,MUTED)
	for i in 3:
		hub.key_button(panel,"preset"+str(i+2),14+i*101,88,96,54,["双指","三指","四指"][i],"",false,17,"",12)
	hub.key_button(panel,"hand",14,151,146,55,"右手推力","",false,16,"",12)
	hub.key_button(panel,"float",166,151,146,55,"固定摇杆","",false,16,"",12)
	values.nameplate=hub.label(panel,15,218,296,32,"",17,SKY,bold,HORIZONTAL_ALIGNMENT_CENTER)
	for i in 3:
		var id:String=["scale","alpha","gain"][i]
		var y:=260+i*68
		hub.key_button(panel,id+"-1",14,y,61,60,"−","",false,24,"",14)
		hub.label(panel,78,y,170,27,["按钮大小","不透明度","摇杆灵敏度"][i],15,MUTED,regular,HORIZONTAL_ALIGNMENT_CENTER)
		values[id]=hub.label(panel,78,y+25,170,33,"",20,INK,gauge,HORIZONTAL_ALIGNMENT_CENTER)
		hub.key_button(panel,id+"+1",251,y,61,60,"+","",false,22,"",14)
	hub.line(panel,15,474,296,1,Color(SKY,.26))
	hub.key_button(panel,"reset_layout",14,488,143,61,"恢复默认","",false,16,"",12)
	hub.key_button(panel,"save_layout",165,488,147,61,"保存","check",true,17,"",12)
	values.info=hub.label(panel,15,557,296,37,"",14,MUTED,regular,HORIZONTAL_ALIGNMENT_CENTER)
	reflow()

func reflow():
	if not is_instance_valid(panel):return
	# The rest of the hangar is a fixed 16:9 stage. Undo that stage here.
	scale=Vector2.ONE/hub.screen.scale
	position=-hub.screen.position*scale
	size=hub.size
	bounds=Layout.safe(size)
	panel.scale=Vector2.ONE*minf(1.,(bounds.size.y-14.)/610.)
	panel.position=bounds.get_center()-panel.size*panel.scale*.5
	finger_id=-1
	_rebuild()

func _name(id:String)->String:
	if id.begins_with("ability"):return Abilities.KIT[Profile.active*2+int(id.right(1))].title
	return NAMES[id]

func _rebuild():
	boxes=Layout.arrange(bounds,draft)
	if boxes.is_empty():
		# A temporary small window must not erase the saved custom offsets.
		boxes=Layout.arrange(bounds,Layout.DEFAULTS)
	_refresh()

func _refresh():
	for id in badges:
		var badge:Badge=badges[id]
		badge.visible=boxes.has(id)
		if not badge.visible:continue
		badge.place(boxes[id],draft.controls.get(id,Layout.NORMAL).w)
		badge.press(id==selected and finger_id>=0)
	var v:Vector4=draft.controls.get(selected,Layout.NORMAL)
	L10n.assign(values.nameplate,_name(selected))
	values.scale.text="%d%%"%roundi(v.z*100.)
	values.alpha.text="%d%%"%roundi(v.w*100.)
	L10n.assign(values.gain,"%.1f ×"%draft.gain)
	L10n.assign(values.info,"%d × %d    /    %s"%[bounds.size.x,bounds.size.y,"安全区"])
	L10n.assign(hub.buttons.hand.get_child(1),"左手推力" if draft.left else "右手推力")
	L10n.assign(hub.buttons.float.get_child(1),"动态摇杆" if draft.floating else "固定摇杆")
	for i in [2,3,4]:
		var b:Button=hub.buttons["preset"+str(i)]
		b.get_child(0).material.set_shader_parameter("borderless",draft.preset!=i)
		b.get_child(1).add_theme_color_override("font_color",SKY if draft.preset==i else MUTED)
	queue_redraw()

func act(id:String):
	if id=="back" or id=="save_layout":
		if id=="save_layout":
			Profile.touch_layout=Layout.clean(draft)
			Profile.persist()
		hub.show_page("settings","custom_layout")
		return
	if finger_id!=-1:return
	match id:
		"reset_layout":draft=Layout.DEFAULTS.duplicate(true)
		"hand":draft.left=not draft.left
		"float":draft.floating=not draft.floating
		"preset2","preset3","preset4":
			draft.preset=int(id.right(1))
			for key in draft.controls:
				var old:Vector4=draft.controls[key]
				draft.controls[key]=Vector4(-1.,-1.,old.z,old.w)
		_:
			var amount:=.1*int(id.right(2))
			var cfg:Vector4=draft.controls.get(selected,Layout.NORMAL)
			if id.begins_with("gain"):draft.gain=clampf(draft.gain+amount,.5,1.8)
			elif id.begins_with("scale"):cfg.z=clampf(cfg.z+amount,Layout.MIN_SIZE,Layout.MAX_SIZE)
			elif id.begins_with("alpha"):cfg.w=clampf(cfg.w+amount,.32,1.)
			draft.controls[selected]=cfg
	hub.menu_audio.preset("hud_size")
	_rebuild()

func _move(point:Vector2):
	var taken:=Layout.reserved(bounds)
	taken.append(Layout.telemetry(bounds,draft))
	for id in boxes:
		if id!=selected:taken.append(boxes[id])
	var zone:=Layout.place(bounds,point-offset,original.size.x,taken)
	if not zone.has_area():return
	boxes[selected]=zone
	var unit:Vector2=(zone.get_center()-bounds.position)/bounds.size
	var v:=original_cfg
	v.x=1.-unit.x if draft.left else unit.x
	v.y=unit.y
	draft.controls[selected]=v
	if badges.has(selected):badges[selected].place(zone,v.w)
	queue_redraw()

func handle(e:InputEvent)->bool:
	var mouse:=e is InputEventMouse
	if mouse and e.device==InputEvent.DEVICE_ID_EMULATION:return false
	if not (e is InputEventScreenTouch or e is InputEventScreenDrag or e is InputEventMouseMotion or e is InputEventMouseButton):return false
	if e is InputEventMouseButton and e.button_index!=MOUSE_BUTTON_LEFT:return false
	var finger:int=99 if mouse else e.index
	if e is InputEventScreenTouch or e is InputEventMouseButton:
		if not e.pressed or e.canceled:
			if finger_id!=finger:return false
			if e.canceled:
				draft.controls[selected]=original_cfg
				boxes[selected]=original
			finger_id=-1
			_refresh()
			return true
		if finger_id!=-1:return false
		for id in boxes:
			if not boxes[id].has_point(e.position):continue
			finger_id=finger
			selected=id
			original=boxes[id]
			original_cfg=draft.controls.get(id,Layout.NORMAL)
			offset=e.position-original.get_center()
			hub.menu_audio.grab_slider()
			_refresh()
			return true
	elif finger_id==finger:
		_move(e.position)
		return true
	return false

func _notification(what):
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT]:finger_id=-1

func _draw():
	if not is_instance_valid(panel):return
	draw_rect(Rect2(Vector2.ZERO,size),Color(.003,.019,.037,.44))
	draw_rect(bounds.grow(-2.),Color(SKY,.38),false,1.3)
	for rect:Rect2 in Layout.reserved(bounds)+[Layout.telemetry(bounds,draft)]:
		draw_rect(rect,Color(SKY,.046))
		draw_rect(rect,Color(SKY,.16),false,1.)
	for id in boxes:
		var box:Rect2=boxes[id]
		var cfg:Vector4=draft.controls.get(id,Layout.NORMAL)
		var selected_now:bool=id==selected
		var tint:=AMBER if id=="boost" else SKY
		if id=="stick":Face.stick(self,box.get_center(),box.size.x*.46,Vector2.ZERO,cfg.w)
		elif not badges.has(id):
			var label:="" if id in ["cam","tools","pause"] else _name(id)
			Face.button(self,id,box,selected_now,label,tint,.72 if id=="sweep" else -1.,cfg.w)
		draw_rect(box,Color(PHOSPHOR if selected_now else SKY,.82 if selected_now else .20),false,1.6 if selected_now else 1.)
