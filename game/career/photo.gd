extends "res://career/instrument_style.gd"
# Orbit and free camera. Flight stays at the same 120 Hz sample, and the
# screenshot reads the real viewport after the photo controls have cleared.
var active := false
var saving := false
var chrome := true
var guide := false
var free_lens := false
var eye := Vector3.ZERO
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
	game.disarm_controls()
	game._muffle(true)
	game.valley.set_process(false)
	game._exit_cabin()
	game.hud.hide()
	game.signals.hide()
	_basis=game.flight_axes()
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
	free_lens=false
	yaw=-.81
	pitch=.213
	reach=30. if game.airframe==2 else 26.
	fov=36.
	roll=0.
	pan=Vector2.ZERO
	place()

func switch_lens():
	if free_lens:
		reset_lens()
		return
	free_lens=true
	eye=game.cam.position
	var front:Vector3=-game.cam.basis.z
	yaw=atan2(-front.x,-front.z)
	pitch=asin(clampf(front.y,-1.,1.))
	roll=0.
	place()

func _floor(at:Vector3)->float:
	return game.airfield.deck_height(at)+.47

func place():
	pitch=clampf(pitch,-1.49,1.49)
	reach=clampf(reach,13.5 if game.airframe==2 else 11.8,109.)
	fov=clampf(fov,15.,82.)
	if free_lens:
		eye=_base+(eye-_base).limit_length(1600.)
		eye.y=maxf(_floor(eye),eye.y)
		game.cam.near=.085
		game.cam.fov=fov
		game.cam.position=eye
		game.cam.basis=Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,pitch)
		game.jets.refocus(game.cam)
		queue_redraw()
		return
	var normal:=_basis*Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))
	var at:=_base+normal*reach
	# Keep a long lens clear of the valley floor even at a low grazing angle.
	for j in [1.,.82,.62,.44,.27]:
		var floor_y:float=_floor(_base.lerp(at,j))
		at.y=maxf(at.y,_base.y+(floor_y-_base.y)/j)
	var cam:Camera3D=game.cam
	cam.near=.15
	cam.fov=fov
	cam.position=at
	cam.look_at(_base,Vector3.UP)
	cam.rotate_object_local(Vector3.BACK,roll)
	cam.rotate_object_local(Vector3.UP,pan.x*deg_to_rad(fov))
	cam.rotate_object_local(Vector3.RIGHT,pan.y*deg_to_rad(fov))
	game.jets.refocus(cam)
	queue_redraw()

func close():
	if saving:return
	active=false
	set_process(false)
	hide()
	game.cam.near=.17
	game.update_camera(_basis)
	if not game.demo:game.airfield.camera()
	game.apply_glance()
	game.jets.refocus(game.cam)
	game.paused=_had_pause
	if _had_pause:
		game.overlay.show()
		if game.overlay.buttons.has("resume"):game.overlay.buttons.resume.grab_focus()
	else:
		game.arm_controls()
		game._muffle(false)
		game.valley.set_process(true)
	game.signals.visible=not game.hide_instruments
	game.hud.visible=not game.hide_instruments
	game.hud.queue_redraw()

func _process(dt):
	if Profile.interrupted:return
	var speed:=minf(dt,.087)*(0.33 if Input.is_key_pressed(KEY_SHIFT) else 1.)
	var motion:=Input.get_vector("ui_left","ui_right","ui_down","ui_up")
	var zoom:=float(Input.is_key_pressed(KEY_Q))-float(Input.is_key_pressed(KEY_E))
	var tilt:=float(Input.is_key_pressed(KEY_A))-float(Input.is_key_pressed(KEY_D))
	var stick:=Vector2.ZERO
	if Profile.pad_hint:
		var pad=game.controller
		var axes:Vector4=pad.axes()
		stick=Vector2(axes.x,axes.y)
		motion=pad.look()*Profile.pad_look_speed
		zoom+=pad.brake()-axes.w
		tilt+=float(Input.is_joy_button_pressed(pad.device,JOY_BUTTON_LEFT_SHOULDER))-float(Input.is_joy_button_pressed(pad.device,JOY_BUTTON_RIGHT_SHOULDER))
	if free_lens:
		var travel:=float(Input.is_key_pressed(KEY_S))-float(Input.is_key_pressed(KEY_W))
		var stride:Vector3=game.cam.basis*Vector3(stick.x-tilt,0.,travel-stick.y)+Vector3.UP*zoom
		var pace:=96. if Input.is_key_pressed(KEY_SHIFT) else (2.2 if Input.is_key_pressed(KEY_CTRL) else 17.)
		if stride.length_squared()>.001 or motion.length_squared()>.001:
			eye+=stride.limit_length(1.)*pace*minf(dt,.087)
			yaw-=motion.x*minf(dt,.087)*1.36
			pitch+=motion.y*minf(dt,.087)*1.15
			place()
	elif motion.length_squared()>0. or zoom!=0. or tilt!=0. or stick!=Vector2.ZERO:
		pan=(pan+stick*speed*.49).clamp(Vector2(-.67,-.4),Vector2(.67,.4))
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
			KEY_F:switch_lens()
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
			JOY_BUTTON_X:switch_lens()
			JOY_BUTTON_DPAD_UP:guide=not guide;queue_redraw()
			JOY_BUTTON_DPAD_DOWN:chrome=not chrome;queue_redraw()
	if e is InputEventMouseButton:
		if e.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:_drag=e.button_index if e.pressed else 0
		elif e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			var factor:=pow(.89 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1./.89,clampf(e.factor,.1,4.))
			if free_lens:fov*=factor
			else:reach*=factor
			place()
	elif e is InputEventMouseMotion and _drag!=0:
		if free_lens:
			yaw-=e.relative.x*deg_to_rad(fov)/maxf(size.y,1.)
			pitch-=e.relative.y*deg_to_rad(fov)/maxf(size.y,1.)
		elif _drag==MOUSE_BUTTON_LEFT:
			yaw-=e.relative.x*.006
			pitch+=e.relative.y*.005
		else:
			pan=(pan+Vector2(e.relative.x,e.relative.y)/size.y).clamp(Vector2(-.67,-.4),Vector2(.67,.4))
		place()

func capture():
	if saving or not active or DisplayServer.get_name()=="headless":return
	saving=true
	if is_instance_valid(game.touch_deck):game.touch_deck.hide()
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
	_message=("已保存 %d × %d"+("" if Profile.touch_ui else "     O   查看照片"))%[img.get_width(),img.get_height()] if ok else "写入失败，请检查磁盘空间。"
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
		L10n.draw(self,regular,Vector2(cx-176,55),_message,HORIZONTAL_ALIGNMENT_CENTER,352,16,INK)
	if not chrome:return
	var area:=Layout.safe(size)
	var w:=minf(1122.,area.size.x-38.)
	var left:=area.get_center().x-.5*w
	var y:=area.end.y-81.
	draw_style_box(_box,Rect2(left,y,w,56))
	L10n.draw(self,bold,Vector2(left+19,y+34),"自由" if free_lens else "摄影",HORIZONTAL_ALIGNMENT_LEFT,50,17,INK)
	var data:="%.0f°   ·   %.1f m"%[fov,eye.distance_to(_base) if free_lens else reach]
	L10n.draw(self,gauge,Vector2(left+73,y+34),data,HORIZONTAL_ALIGNMENT_LEFT,145,17,SKY)
	var text:="F 自由镜头   左拖 环绕   右拖 构图   滚轮 远近   Q/E 视角   A/D 旋转   G 网格   R 复位   H 隐藏   Enter 拍照   Esc 返回"
	if free_lens:text="F 环绕   WASD 移动   Q/E 升降   Shift 快   Ctrl 慢   拖动 转向   滚轮 变焦   G 网格   H 隐藏   Enter 拍照   Esc 返回"
	if Profile.touch_hint:text="单指环绕     双指缩放     轻触拍照保存画面"
	elif Profile.pad_hint:
		text="右摇杆  环顾    LT / RT  变焦    X  镜头    A  拍照    Y  复位    B  返回"
		if free_lens:text="左摇杆  移动    右摇杆  环顾    LT / RT  升降    X  镜头    A  拍照    B  返回"
	L10n.draw(self,regular,Vector2(left+198,y+34),Profile.binding_hint(text),HORIZONTAL_ALIGNMENT_RIGHT,w-220,16,INK)
