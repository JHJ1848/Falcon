extends Control
## Desktop-only overlay loaded by mobile_preview.gd, outside game/ and all exports.
const TOUCH={KEY_F6:"boost",KEY_F7:"sweep",KEY_F8:"ability0",KEY_F9:"ability1"}
const STEER={KEY_I:Vector2.UP,KEY_J:Vector2.LEFT,KEY_K:Vector2.DOWN,KEY_L:Vector2.RIGHT}
var layout
var show_zones:=true
var held:={}
var stick:=Vector2.ZERO
var contacts:={}
var radius_box:=StyleBoxFlat.new()
var last_area:Rect2

func _ready():
	mouse_filter=MOUSE_FILTER_IGNORE
	layout=load("res://systems/hud_layout.gd")
	radius_box.bg_color=Color.BLACK
	radius_box.set_corner_radius_all(16)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _process(_dt):
	if not layout:return
	var area:Rect2=layout.safe(size)
	if last_area!=area or show_zones or not contacts.is_empty():
		last_area=area
		queue_redraw()

func _notification(what):
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		held.clear()
		stick=Vector2.ZERO
		contacts.clear()

func _deck():
	var game=get_tree().current_scene
	if not is_instance_valid(game) or not "touch_deck" in game:return null
	return game.touch_deck

func _input(e):
	if e is InputEventScreenTouch:
		if not e.pressed or e.canceled:contacts.erase(e.index)
		else:contacts[e.index]=e.position
		queue_redraw()
	elif e is InputEventScreenDrag:
		contacts[e.index]=e.position
		queue_redraw()
	if not e is InputEventKey or not layout:return
	if e.keycode in [KEY_F5,KEY_F10]:
		if e.pressed and not e.echo:
			if e.keycode==KEY_F5:show_zones=not show_zones
			else:
				layout.reverse=not layout.reverse
				# Same resolution but opposite insets. Trigger all layout subscribers.
				get_viewport().size_changed.emit()
				var scene=get_tree().current_scene
				if scene is Control:scene.resized.emit()
				if is_instance_valid(scene) and "overlay" in scene and is_instance_valid(scene.overlay):
					scene.overlay.resized.emit()
				if is_instance_valid(scene) and "panel" in scene and scene.panel is Control:scene.panel.resized.emit()
			queue_redraw()
		get_viewport().set_input_as_handled()
		return
	var deck=_deck()
	if not is_instance_valid(deck) or not deck.visible or deck._mode!="flight":return
	var key:int=e.keycode
	if key not in STEER and key not in TOUCH:return
	get_viewport().set_input_as_handled()
	if e.echo:return
	if key in TOUCH:
		var id:String=TOUCH[key]
		if e.pressed and not deck._zones.has(id):return
		var n:=32+TOUCH.keys().find(key)
		var pos:Vector2=deck._zones[id].get_center() if e.pressed else contacts.get(n,Vector2.ZERO)
		touch.call_deferred(n,pos,e.pressed)
		return
	if e.pressed:held[key]=true
	else:held.erase(key)
	var dir:=Vector2.ZERO
	for button in held:dir+=STEER[button]
	var center:Vector2=deck._main.stick.get_center()
	if stick==Vector2.ZERO and dir!=Vector2.ZERO:touch.call_deferred(37,center,true)
	stick=dir.limit_length()*deck._main.stick.size.x*.31
	if dir==Vector2.ZERO:touch.call_deferred(37,center,false)
	else:move_contact.call_deferred(37,center+stick)

func touch(index:int,at:Vector2,down:bool):
	var press:=InputEventScreenTouch.new()
	press.index=index
	press.pressed=down
	press.position=at
	get_viewport().push_input(press,true)

func move_contact(index:int,at:Vector2):
	var drag:=InputEventScreenDrag.new()
	drag.index=index
	drag.position=at
	drag.relative=at-Vector2(contacts.get(index,at))
	get_viewport().push_input(drag,true)

func _draw():
	if not layout:return
	var area:Rect2=layout.safe(size)
	var id:String=layout.preview
	var side:float=1. if layout.reverse else 0.
	var edge:=size.x*side
	var s:float=1. if side==0. else -1.
	if id in ["iphone-mini","iphone-island","iphone-max"]:
		var notch:=id=="iphone-mini"
		var x:=edge+s*(5. if notch else 35.)
		var len_y:=280. if notch else 230.
		draw_style_box(radius_box,Rect2(x-(50. if notch else 30.),(size.y-len_y)*.5,100. if notch else 60.,len_y))
	elif id=="android":draw_circle(Vector2(edge+s*20.,size.y*.5),13.,Color.BLACK)
	if area.end.y<size.y-2.:
		var p:=Vector2(size.x*.5,(area.end.y+size.y)*.5)
		draw_line(p-Vector2(132,0),p+Vector2(132,0),Color.BLACK,8.,true)
		draw_line(p-Vector2(132,0),p+Vector2(132,0),Color.WHITE,5.,true)
	if id!="iphone-se":
		var r:=55. if id.begins_with("iphone") else 28.
		for corner in [Vector2.ZERO,Vector2.RIGHT,Vector2.DOWN,Vector2.ONE]:
			var dir:Vector2=Vector2.ONE-corner*2.
			var far:Vector2=corner*size
			var pts:=PackedVector2Array([far])
			for j in range(17):
				var a:=PI*.5*j/16.
				pts.append(far+dir*r*(Vector2.ONE-Vector2(cos(a),sin(a))))
			draw_colored_polygon(pts,Color.BLACK)
	if not show_zones:return
	draw_rect(area.grow(-1.),Color("71efdbba"),false,1.6)
	var deck=_deck()
	if is_instance_valid(deck) and deck.visible:
		for rect:Rect2 in deck._zones.values():draw_rect(rect,Color("8eeaffa6"),false,1.)
	for pos in contacts.values():
		draw_circle(pos,25.,Color("f9c16944"))
		draw_arc(pos,25.,0.,TAU,40,Color("ffd58f"),2.,true)
