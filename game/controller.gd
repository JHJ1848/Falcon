extends RefCounted
## Physical axis order follows the SDL gamepad mapping used by Godot.
## Only the most recently actuated gamepad owns flight and vibration.
const TRIGGER_FLOOR:=.04
const RETRY_HOLD:=.7
const SHORTCUT_HOLD:=.24
var device: int = -1:
	set(value):
		if value==device:return
		reset()
		_block_stick=false
		_block_look=false
		_block_accel=false
		_block_brake=false
		_block_sweep=false
		device=value
var enabled:bool:
	get:return Profile.pad_vibration
var tone:=0.
var prev_pass:=0
var prev_fold:=0.
var cooldown:=0.
var _block_stick:=false
var _block_look:=false
var _block_accel:=false
var _block_brake:=false
var _block_sweep:=false
var modifier:=false
var chord_used:=false
var modifier_age:=0.
var retrying:=false
var retry_age:=0.

func release_pad():
	device=-1

func cancel_shortcuts():
	modifier=false
	chord_used=false
	modifier_age=0.
	retrying=false
	retry_age=0.

func reset():
	tone=0.
	prev_pass=0
	prev_fold=0.
	cooldown=0.
	cancel_shortcuts()
	if device>=0 and not Profile.isolated and Input.get_connected_joypads().has(device):Input.stop_joy_vibration(device)

func toggle():
	Profile.pad_vibration=not Profile.pad_vibration
	if not enabled:reset()
	Profile.persist()

## Remap magnitude once, preserve heading and constrain overshoot to the unit disk.
static func shape(raw:Vector2,dead:float,curve:int)->Vector2:
	if not raw.is_finite():return Vector2.ZERO
	var radius:=raw.length()
	var center:=clampf(dead,0.,.95)
	if radius<=center:return Vector2.ZERO
	var travel:=minf(1.,(radius-center)/(1.-center))
	var weight:=.4 if curve==1 else .72 if curve==2 else 0.
	var gain:=lerpf(travel,travel*travel*travel,weight)
	return raw*(gain/radius)

static func trigger(raw:float)->float:
	if not is_finite(raw):return 0.
	return clampf((raw-TRIGGER_FLOOR)/(1.-TRIGGER_FLOOR),0.,1.)

## Opening a new leg or closing a menu is not a new press. Resume each
## control separately on its next neutral sample, even at a low frame rate.
func guard_held():
	cancel_shortcuts()
	if device<0:return
	_block_stick=Profile.input_source.left_stick().length()>Profile.pad_deadzone
	_block_look=Profile.input_source.right_stick().length()>Profile.pad_deadzone
	_block_accel=Input.get_joy_axis(device,JOY_AXIS_TRIGGER_RIGHT)>TRIGGER_FLOOR
	_block_brake=Input.get_joy_axis(device,JOY_AXIS_TRIGGER_LEFT)>TRIGGER_FLOOR
	_block_sweep=Input.is_joy_button_pressed(device,JOY_BUTTON_A)

func observe(e:InputEvent):
	if device<0 or e.device!=device:return
	if e is InputEventJoypadButton and e.button_index==JOY_BUTTON_A:
		if not e.pressed:_block_sweep=false
	elif e is InputEventJoypadMotion:
		match e.axis:
			JOY_AXIS_TRIGGER_LEFT:
				if e.axis_value<=TRIGGER_FLOOR:_block_brake=false
			JOY_AXIS_TRIGGER_RIGHT:
				if e.axis_value<=TRIGGER_FLOOR:_block_accel=false
			JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y:
				if _block_stick and Profile.input_source.left_stick().length()<=Profile.pad_deadzone:_block_stick=false
			JOY_AXIS_RIGHT_X,JOY_AXIS_RIGHT_Y:
				if _block_look and Profile.input_source.right_stick().length()<=Profile.pad_deadzone:_block_look=false

func consume_confirm():
	_block_sweep=true

func axes()->Vector4:
	if device<0:return Vector4.ZERO
	var stick:=shape(Profile.input_source.left_stick(),Profile.pad_deadzone,Profile.pad_curve)
	var power:=trigger(Input.get_joy_axis(device,JOY_AXIS_TRIGGER_RIGHT))
	var fold:=Input.is_joy_button_pressed(device,JOY_BUTTON_A)
	if stick==Vector2.ZERO:_block_stick=false
	if power==0.:_block_accel=false
	if not fold:_block_sweep=false
	if _block_stick:stick=Vector2.ZERO
	return Vector4(stick.x,-stick.y,float(fold and not _block_sweep and not modifier),0. if _block_accel else power)

func brake()->float:
	if device<0:return 0.
	var value:=trigger(Input.get_joy_axis(device,JOY_AXIS_TRIGGER_LEFT))
	if value==0.:_block_brake=false
	return 0. if _block_brake else value

func look()->Vector2:
	if device<0:return Vector2.ZERO
	var aim:=shape(Profile.input_source.right_stick(),Profile.pad_deadzone,1)
	if aim==Vector2.ZERO:_block_look=false
	return Vector2.ZERO if _block_look else Vector2(aim.x,-aim.y)

static func response(g:float,rate:float,speed:float,impulse:float)->Vector2:
	var stress=clampf((g-1.)/5.92,0.,1.)
	var fast=clampf((speed-154.)/112.,0.,1.)
	var weak=.024*fast+.077*absf(rate)+.122*stress+.27*impulse
	var strong=.021*fast+.219*stress+.49*impulse
	return Vector2(clampf(weak,0.,.56),clampf(strong,0.,.66))
func drive(p,dt:float):
	if not enabled or device<0 or Profile.isolated:return
	if not Input.get_connected_joypads().has(device):
		return
	tone=maxf(0.,tone-4.9*dt)
	if p.passed!=prev_pass:tone=.77
	if (p.fold>=.9999 and prev_fold<.9999) or (p.fold<=0. and prev_fold>0.):tone=.52
	prev_fold=p.fold;prev_pass=p.passed
	cooldown-=dt
	if cooldown>0:return
	cooldown=.05
	var pulse=response(p.gforce,p.roll_rate,p.speed,tone)
	if pulse.x+ pulse.y<.027:return
	Input.start_joy_vibration(device,pulse.x,pulse.y,.077)
