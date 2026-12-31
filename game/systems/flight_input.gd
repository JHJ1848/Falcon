extends RefCounted

# Every movement steers immediately, even with no buttons down. Motion is in
# the project's stretched canvas units, independent of render resolution.
const TRAVEL := 156.
const DEADZONE := .055
const DRAG_TRAVEL := 108.
var _dragging := false
var _anchor := Vector2.ZERO
var touch_stick := Vector2.ZERO
var touch_boost := false
var touch_sweep := false
var touch_brake := false
var touch_look := Vector2.ZERO

static func rotate_hint()->String:
	var down:=Profile.invert_y
	if Profile.pad_hint:return "左摇杆下拉" if down else "左摇杆上推"
	if Profile.touch_hint:return "摇杆下拉" if down else "摇杆上推"
	match Profile.steering_mode:
		Profile.Steering.KEYBOARD:return "按 S" if down else "按 W"
		Profile.Steering.DRAG:return "左键下拖" if down else "左键上拖"
	return "鼠标下移" if down else "鼠标上移"

static func power_hint()->String:
	if Profile.touch_hint:return "按住推力"
	return ["按住左键","按住 Shift","按住右键"][Profile.steering_mode]

static func launch_hint(deck:bool)->String:
	if Profile.touch_hint:return "按住推力弹射起飞" if deck else "按住推力滑跑"
	var lever:="按住 RT" if Profile.pad_hint else power_hint()
	return ("%s    弹射起飞" if deck else "%s    推进")%lever

static func hint(assist:bool)->String:
	if Profile.touch_hint:return "摇杆操纵    按住推力加速    松杆回中"
	if Profile.pad_hint:return "左摇杆微调    LB 手动接管" if assist else "左摇杆转向    RT 加力"
	match Profile.steering_mode:
		Profile.Steering.KEYBOARD:return "WASD 驾驶    Shift 加力    F1 切档"
		Profile.Steering.DRAG:return "左键拖动    右键加力    松开回中"
	return "鼠标微调    F1 手动接管" if assist else "鼠标转向    左键加力    右键回中"

static func describe(rows:Array,airframe:=0):
	if Profile.touch_hint:
		var extra:=rows.size()==10
		rows.assign([["摇杆","控制转弯与俯仰"],["滑动空白处","环顾，松开复位"],
			["推力","按住加速"],["制动","按住减速"],["镜头","切换视角"],["更多 · 飞控","切换辅助驾驶"],
			["收翼","点按收放" if Profile.sweep_toggle else "按住收翼"],["技能","轻触释放，显示冷却"]])
		if airframe!=0:rows[6]=["更多 · 座舱","切换至驾驶舱"]
		if extra:rows.append_array([["进近 / 补给","返航引导 / 停稳补给"],["更多","呼叫、地标、特技与襟翼"]])
		return
	if Profile.steering_mode==Profile.Steering.DIRECT:return
	rows[0]=["WASD","操纵 / 方向键备用"] if Profile.steering_mode==Profile.Steering.KEYBOARD else ["左键拖动","操纵 / 松开回中"]
	rows[1]=["Alt + WASD","偏转视角"]
	rows[2]=["右键 / Shift","按住加力"]

func release_touch():
	touch_stick=Vector2.ZERO
	touch_look=Vector2.ZERO
	touch_sweep=false
	touch_brake=false
	touch_boost=false
var enabled := false
var pointer := Vector2.ZERO
var stick := Vector2.ZERO
var look := Vector2.ZERO
var boost := false
var _captured := false

func set_flying(on:bool):
	enabled=on
	_dragging=false
	release_touch()
	pointer=Vector2.ZERO
	stick=Vector2.ZERO
	boost=false
	look=Vector2.ZERO
	if _captured and not on:
		Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
		_captured=false
	elif on and not _captured and not Profile.touch_ui and not Profile.isolated and DisplayServer.get_name()!="headless":
		Input.mouse_mode=Input.MOUSE_MODE_CAPTURED if Profile.steering_mode==Profile.Steering.DIRECT else Input.MOUSE_MODE_CONFINED
		_captured=true

func clear_pointer():
	pointer=Vector2.ZERO
	boost=false
	_dragging=false

func handle(event:InputEvent):
	if not enabled:return
	# Discard emulated drags and sub-threshold mouse jitter while the pad
	# has control. A deliberate mouse event has already changed the source.
	if event is InputEventMouse and Profile.pad_hint:return
	var scheme:int=Profile.steering_mode
	if event is InputEventMouse and Profile.touch_ui:
		if event.device==InputEvent.DEVICE_ID_EMULATION or not Profile.Layout.preview.is_empty():return
	if event is InputEventMouseMotion:
		if scheme==Profile.Steering.DIRECT:
			var delta:Vector2=event.relative*Vector2(1.,-1.)/TRAVEL
			pointer=(pointer+delta).clamp(-Vector2.ONE,Vector2.ONE)
		elif _dragging:
			pointer=(event.position-_anchor).limit_length(DRAG_TRAVEL)*Vector2(1.,-1.)/DRAG_TRAVEL
	elif event is InputEventMouseButton:
		if scheme==Profile.Steering.DIRECT:
			if event.button_index==MOUSE_BUTTON_LEFT:boost=event.pressed
			elif event.button_index==MOUSE_BUTTON_RIGHT and event.pressed:pointer=Vector2.ZERO
		elif event.button_index==MOUSE_BUTTON_RIGHT:boost=event.pressed
		elif scheme==Profile.Steering.DRAG and event.button_index==MOUSE_BUTTON_LEFT:
			_dragging=event.pressed
			_anchor=event.position
			pointer=Vector2.ZERO
	elif event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y] and absf(event.axis_value)>.23:
		_dragging=false
		pointer=Vector2.ZERO

func _axis(value:float)->float:
	return signf(value)*maxf(0.,absf(value)-DEADZONE)/(1.-DEADZONE)

func sample(pad:Vector4)->Vector4:
	if not enabled:return Vector4.ZERO
	var arrows:=Vector2(
		int(Input.is_key_pressed(KEY_RIGHT))-int(Input.is_key_pressed(KEY_LEFT)),
		int(Input.is_key_pressed(KEY_UP))-int(Input.is_key_pressed(KEY_DOWN)))
	if Profile.steering_mode!=Profile.Steering.DIRECT and not Input.is_key_pressed(KEY_ALT):
		arrows+=_wasd()
	if arrows!=Vector2.ZERO and not _dragging:pointer=Vector2.ZERO
	if _dragging:stick=pointer
	else:stick=Vector2(_axis(pointer.x),_axis(pointer.y))+arrows+Vector2(pad.x,pad.y)
	if touch_stick!=Vector2.ZERO:stick=touch_stick
	stick=stick.clamp(-Vector2.ONE,Vector2.ONE)
	if Profile.invert_y:stick.y=-stick.y
	var sweep:=maxf(pad.z,float(touch_sweep or Input.is_key_pressed(KEY_SPACE)))
	var thrust:=maxf(pad.w,float(boost or touch_boost or Input.is_key_pressed(KEY_SHIFT)))
	return Vector4(stick.x,stick.y,sweep,thrust)

func _wasd()->Vector2:
	return Vector2(int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),
		int(Input.is_key_pressed(KEY_W))-int(Input.is_key_pressed(KEY_S)))

func glance(cam:Camera3D,mode:int,at:Vector3,terrain,dt:float,survey:=false,focus:=0.,pad_view:=Vector2.ZERO)->Basis:
	var target:=Vector2.ZERO
	if enabled:
		target=pad_view if Profile.pad_hint else touch_look
		if Profile.steering_mode==Profile.Steering.DIRECT or Input.is_key_pressed(KEY_ALT):target+=_wasd()
	if focus>0.:target=target.lerp(Vector2(0.,-1.),focus)
	var pace:float=Profile.pad_look_speed if Profile.pad_hint and focus<=0. else 1.
	look=look.lerp(target,1.-exp(-minf(dt,.1)*9.5*pace))
	if look.length_squared()<.000001:return Basis.IDENTITY
	var yaw:float=-look.x*deg_to_rad(104. if survey else 48. if mode==4 else 33.)
	var pitch:float=look.y*deg_to_rad(78. if survey else lerpf(28.,30.5,focus) if mode==4 else 14.)
	var offset:=Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,pitch)
	# Orbit the chase camera around the jet. On fixed mounts only the
	# viewing direction moves. Neither transform feeds the flight integrator.
	if mode==0:
		var arm:Vector3=cam.position-at
		var next:Vector3=at+cam.basis*offset*cam.basis.transposed()*arm
		if terrain.has_method("ground_y"):next.y=maxf(next.y,terrain.ground_y(next)+2.5)
		cam.position=next
	cam.basis=cam.basis*offset
	return offset
