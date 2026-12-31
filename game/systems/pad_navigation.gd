extends RefCounted

## One focus step per deliberate left-stick deflection. A held flight
## input must return to centre before it can select a reward or a menu.
const PRESS:=.57
const RELEASE:=.31
var _device:=-1
var _xy:=Vector2.ZERO
var _held:=false

func reset():
	_device=-1
	_xy=Vector2.ZERO
	_held=false

func lock_current():
	reset()
	if Profile.pad_hint:
		_device=Profile.input_source.pad_id
		_xy=Profile.input_source.left_stick()
		_held=_xy.length_squared()>RELEASE*RELEASE

func step(e:InputEvent)->int:
	if not e is InputEventJoypadMotion or e.device<0:return 0
	if e.axis not in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y] or not is_finite(e.axis_value):return 0
	if _device!=e.device:
		reset()
		_device=e.device
	if e.axis==JOY_AXIS_LEFT_X:_xy.x=e.axis_value
	else:_xy.y=e.axis_value
	if _xy.length_squared()<=RELEASE*RELEASE:_held=false
	if _held or maxf(absf(_xy.x),absf(_xy.y))<PRESS:return 0
	_held=true
	if absf(_xy.x)>absf(_xy.y):return KEY_RIGHT if _xy.x>0. else KEY_LEFT
	return KEY_DOWN if _xy.y>0. else KEY_UP
