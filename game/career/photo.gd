extends "res://career/instrument_style.gd"
# Native orbit camera. Flight stays at the same 120 Hz sample, and the
# screenshot reads the real viewport after the photo controls have cleared.
var active := false
var saving := false
var chrome := true
var guide := false
var last_file := ""
var yaw := 0.
var pitch := 0.
var reach := 26.
var fov := 38.
var roll := 0.
var pan := Vector2.ZERO
var _drag := 0
var _had_pause := false
var _message := ""
var _until := 0
var _basis:Basis
var _base:Vector3
var _box := surface(Color(.013,.027,.042,.78),Color(.84,.9,1.,.24),12)

func _ready():
	mouse_filter=MOUSE_FILTER_IGNORE
	set_process(false)
	hide()

func open():
	if active or game.result_shown or game.supply or game.crash or game.transition or game.pilot.failed or game.pilot.victory:return
	_had_pause=game.paused
	if _had_pause:game.overlay.hide()
	game.paused=true
	game.prefer_mouse=false
	game.pointer_boost=false
	game._muffle(true)
	game.valley.set_process(false)
	game._exit_cabin()
	game.hud.hide()
	game.signals.hide()
	_basis=Basis.looking_at(game.pilot.heading,Vector3.UP)
	_base=game.pilot.actual
	active=true
	chrome=true
	guide=false
	_drag=0
	_until=0
	show()
	set_process(true)
	reset_lens()

func reset_lens():
	yaw=-.81
	pitch=.213
	reach=30. if game.airframe==2 else 26.
	fov=36.
	roll=0.
	pan=Vector2.ZERO
	place()

func place():
	pitch=clampf(pitch,-1.49,1.49)
	reach=clampf(reach,13.5 if game.airframe==2 else 11.8,109.)
	fov=clampf(fov,15.,82.)
	var normal:=_basis*Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))
	var at:=_base+normal*reach
	# Keep a long lens clear of the valley floor even at a low grazing angle.
	for j in [1.,.82,.62,.44,.27]:
		var floor_y:float=game.valley.ground_y(_base.lerp(at,j))+.63
		at.y=maxf(at.y,_base.y+(floor_y-_base.y)/j)
	var cam:Camera3D=game.cam
	cam.near=.15
	cam.fov=fov
	cam.position=at
	cam.look_at(_base,Vector3.UP)
	cam.rotate_object_local(Vector3.BACK,roll)
	cam.rotate_object_local(Vector3.UP,pan.x*deg_to_rad(fov))
	cam.rotate_object_local(Vector3.RIGHT,pan.y*deg_to_rad(fov))
	queue_redraw()

func close():
	if saving:return
	active=false
	set_process(false)
	hide()
	game.cam.near=.17
	game.update_camera(_basis)
	game.paused=_had_pause
	if _had_pause:
		game.overlay.show()
		if game.overlay.buttons.has("resume"):game.overlay.buttons.resume.grab_focus()
	else:
		game._muffle(false)
		game.valley.set_process(true)
	game.signals.visible=not game.hide_instruments
	game.hud.visible=not game.hide_instruments
	game.hud.queue_redraw()

func _process(dt):
	var speed:=minf(dt,.087)*(0.33 if Input.is_key_pressed(KEY_SHIFT) else 1.)
	var motion:=Input.get_vector("ui_left","ui_right","ui_down","ui_up")
	var zoom:=float(Input.is_key_pressed(KEY_Q))-float(Input.is_key_pressed(KEY_E))
	var tilt:=float(Input.is_key_pressed(KEY_A))-float(Input.is_key_pressed(KEY_D))
	if motion.length_squared()>0. or zoom!=0. or tilt!=0.:
		yaw+=motion.x*speed*1.26
		pitch+=motion.y*speed*1.15
		fov+=zoom*speed*33.
		roll+=tilt*speed*.91
		place()
	if _until>0 and Time.get_ticks_msec()>_until:
		_until=0
		queue_redraw()

func handle(e:InputEvent):
	if saving:return
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_F2,KEY_ESCAPE:close()
			KEY_H:chrome=not chrome;queue_redraw()
			KEY_G:guide=not guide;queue_redraw()
			KEY_R:reset_lens()
			KEY_F12,KEY_ENTER,KEY_KP_ENTER:capture()
			KEY_O:
				if not Profile.isolated and not last_file.is_empty():
					OS.shell_show_in_file_manager(last_file)
	if e is InputEventJoypadButton and e.pressed:
		match e.button_index:
			JOY_BUTTON_B,JOY_BUTTON_START:close()
			JOY_BUTTON_A:capture()
			JOY_BUTTON_Y:reset_lens()
	if e is InputEventMouseButton:
		if e.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:_drag=e.button_index if e.pressed else 0
		elif e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			reach*=pow(.89 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1./.89,clampf(e.factor,.1,4.))
			place()
	elif e is InputEventMouseMotion and _drag!=0:
		if _drag==MOUSE_BUTTON_LEFT:
			yaw-=e.relative.x*.006
			pitch+=e.relative.y*.005
		else:
			pan=(pan+Vector2(e.relative.x,e.relative.y)/size.y).clamp(Vector2(-.67,-.4),Vector2(.67,.4))
		place()

func capture():
	if saving or not active or DisplayServer.get_name()=="headless":return
	saving=true
	hide()
	await RenderingServer.frame_post_draw
	if not is_inside_tree():return
	var img:=get_viewport().get_texture().get_image()
	var dir:=ProjectSettings.globalize_path("user://Album")
	if Profile.isolated:
		dir=OS.get_executable_path().get_base_dir() if OS.has_feature("template") else ProjectSettings.globalize_path("res://../work")
	var name:="NF_%02d_%s_%06d.png"%[game.stage.id+1,Time.get_datetime_string_from_system().replace(":","-"),Time.get_ticks_msec()%1000000]
	var target:=dir.path_join(name)
	var ok:=DirAccess.make_dir_recursive_absolute(dir)==OK and not FileAccess.file_exists(target) and img.save_png(target)==OK
	if ok:last_file=target
	_message="已保存 %d × %d     O   查看照片"%[img.get_width(),img.get_height()] if ok else "写入失败，请检查磁盘空间。"
	_until=Time.get_ticks_msec()+3700
	show()
	saving=false
	queue_redraw()

func _draw():
	if not active:return
	if guide:
		for i in [1.,2.]:
			var u:float=i/3.
			draw_line(Vector2(size.x*u,0),Vector2(size.x*u,size.y),Color(INK,.27),1.)
			draw_line(Vector2(0,size.y*u),Vector2(size.x,size.y*u),Color(INK,.27),1.)
	var cx:=size.x*.5
	if _until>0:
		draw_style_box(_box,Rect2(cx-178,27,356,43))
		draw_string(regular,Vector2(cx-176,55),_message,HORIZONTAL_ALIGNMENT_CENTER,352,16,INK)
	if not chrome:return
	var w:=minf(1122.,size.x-38.)
	var left:=cx-.5*w
	var y:=size.y-81.
	draw_style_box(_box,Rect2(left,y,w,56))
	draw_string(bold,Vector2(left+19,y+34),"摄影",HORIZONTAL_ALIGNMENT_LEFT,50,17,INK)
	var data:="%.0f°   ·   %.1f m"%[fov,reach]
	draw_string(gauge,Vector2(left+73,y+34),data,HORIZONTAL_ALIGNMENT_LEFT,145,17,SKY)
	var text:="左拖 环绕   右拖 构图   滚轮 远近   Q/E 视角   A/D 旋转   G 网格   R 复位   H 隐藏   Enter 拍照   Esc 返回"
	draw_string(regular,Vector2(left+198,y+34),text,HORIZONTAL_ALIGNMENT_RIGHT,w-220,16,INK)