extends RefCounted
## Input prompts are independent of the platform and of the list of paired devices.
## A held trigger, a resting axis or mouse emulation must not steal the last touch.
signal changed
signal pad_lost(id:int)
enum Kind { POINTER, TOUCH, PAD }
var source:=Kind.POINTER
var pad_id:=-1
var _pad_name:=""
# A generic Bluetooth or translated XInput endpoint can hide the printed caps.
# Only presentation changes; all events keep the same SDL physical positions.
var label_style:=0
const LABEL_STYLES=["","Xbox","DualSense","Nintendo"]
const DUAL={"RT":"R2","LT":"L2","RB":"R1","LB":"L1","A":"×","B":"○","X":"□","Y":"△"}
const SWITCH={"RT":"ZR","LT":"ZL","LB":"L","RB":"R","A":"B","B":"A","X":"Y","Y":"X"}
# Godot JoyButton codes refer to physical positions, not the printed letter.
static var buttons:=RegEx.create_from_string("(?<![A-Za-z0-9])(LT|RT|LB|RB|R3|L3|A|B|X|Y)(?![A-Za-z0-9])")

## SDL may expose a DualShock/DualSense as just "Wireless Controller".
## Prefer the mapped name, then use vendor metadata. A virtual XInput pad
## reports the layout received by the game, even when the host remaps it.
static func model_hint(mapped:String,info:Dictionary)->String:
	if info.has("xinput_index"):return "Xbox"
	var name:=mapped+" "+str(info.get("raw_name",""))
	match info.get("vendor_id",0):
		0x054c:return "PlayStation "+name
		0x057e:return "Nintendo "+name
		0x045e:return "Xbox"
	return name.strip_edges()

static func cap_for(model:String,key:String)->String:
	var id:=model.to_lower()
	for hint in ["dualshock","dualsense","playstation","ps4","ps5"]:
		if hint in id:
			if key=="Start":return "Options"
			if key=="Back":return "Create" if "dualsense" in id or "ps5" in id else "Share"
			return DUAL.get(key,key)
	if "nintendo" in id or "switch pro" in id:
		if key=="Start":return "+"
		if key=="Back":return "−"
		return SWITCH.get(key,key)
	if "xbox" in id and "360" not in id:
		if key=="Start":return "Menu"
		if key=="Back":return "View"
	return key

func label_model(detected:String)->String:
	return detected if label_style==0 else LABEL_STYLES[label_style]

func cap(key:String)->String:
	return cap_for(label_model(_pad_name),key)

func legend(text:String)->String:
	if source!=Kind.PAD or label_model(_pad_name).is_empty():return text
	var hits:=buttons.search_all(text)
	# Simultaneous substitutions matter for Nintendo A/B and X/Y.
	hits.reverse()
	for hit in hits:
		var key:=hit.get_string()
		var label:=cap(key)
		if label!=key:text=text.left(hit.get_start())+label+text.substr(hit.get_end())
	# "B  Back" in translated help is an action, not the View button.
	# Replace only a standalone binding or a modifier in a chord.
	if text in ["Start","Back"]:return cap(text)
	return text.replace("Back + ",cap("Back")+" + ").replace("Start / ",cap("Start")+" / ")

var _axes:={}

func init(mobile:bool):
	source=Kind.TOUCH if mobile else Kind.POINTER
	pad_id=-1
	_pad_name=""
	_axes.clear()

func disconnect_pad(id:int,connected:bool,mobile:bool):
	if connected:return
	_axes.erase(id)
	if pad_id==id:
		init(mobile)
		changed.emit()
		pad_lost.emit(id)

func left_stick()->Vector2:
	if source!=Kind.PAD or pad_id<0:return Vector2.ZERO
	return Vector2(Input.get_joy_axis(pad_id,JOY_AXIS_LEFT_X),Input.get_joy_axis(pad_id,JOY_AXIS_LEFT_Y))

func right_stick()->Vector2:
	if source!=Kind.PAD or pad_id<0:return Vector2.ZERO
	return Vector2(Input.get_joy_axis(pad_id,JOY_AXIS_RIGHT_X),Input.get_joy_axis(pad_id,JOY_AXIS_RIGHT_Y))

func observe(e:InputEvent)->bool:
	var next:=source
	if e is InputEventScreenTouch:
		if not e.pressed or e.canceled:return false
		next=Kind.TOUCH
	elif e is InputEventScreenDrag:
		if e.relative.length_squared()<1.:return false
		next=Kind.TOUCH
	elif e is InputEventMouse:
		if e.device==InputEvent.DEVICE_ID_EMULATION or not preload("res://systems/hud_layout.gd").preview.is_empty():return false
		if e is InputEventMouseMotion and e.relative.length_squared()<9.:return false
		if e is InputEventMouseButton and not e.pressed:return false
		next=Kind.POINTER
	elif e is InputEventKey and e.pressed and not e.echo:
		next=Kind.POINTER
	elif e is InputEventJoypadButton and e.pressed:
		next=Kind.PAD
	elif e is InputEventJoypadMotion:
		if e.device<0 or not is_finite(e.axis_value):return false
		var trigger:bool=e.axis in [JOY_AXIS_TRIGGER_LEFT,JOY_AXIS_TRIGGER_RIGHT]
		if not trigger and e.axis not in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y,JOY_AXIS_RIGHT_X,JOY_AXIS_RIGHT_Y]:return false
		var value:float=maxf(e.axis_value,0.) if trigger else absf(e.axis_value)
		if not _axes.has(e.device):_axes[e.device]={}
		var held:Dictionary=_axes[e.device]
		if value<.16:held.erase(e.axis)
		if value<(.26 if trigger else .34) or held.has(e.axis):return false
		held[e.axis]=true
		next=Kind.PAD
	else:return false
	if next==Kind.PAD and e.device<0:return false
	var id:=e.device if next==Kind.PAD else -1
	var switched:=next!=source or id!=pad_id
	source=next
	pad_id=id
	if switched:
		_pad_name=model_hint(Input.get_joy_name(id),Input.get_joy_info(id)) if id>=0 and id in Input.get_connected_joypads() else ""
		changed.emit()
	return switched
