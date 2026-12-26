extends RefCounted
# Only a player who actuates a physical pad enters gamepad mode.
var device: int = -1
var enabled=true
var tone=0.
var prev_pass=0
var prev_fold=0.
var cooldown=0.
func release_pad():
    if device>=0 and Input.get_connected_joypads().has(device):Input.stop_joy_vibration(device)
    device=-1
func reset():
    tone=0.;prev_pass=0;prev_fold=0.;cooldown=0.
    if device>=0 and Input.get_connected_joypads().has(device):Input.stop_joy_vibration(device)
func toggle():
    enabled=not enabled
    if not enabled:reset()
static func axis(x:float)->float:
    return signf(x)*clampf((absf(x)-.18)/.82,0.,1.)
func axes()->Vector4:
    if device<0:return Vector4.ZERO
    if not Input.get_connected_joypads().has(device):
        device=-1
        return Vector4.ZERO
    return Vector4(axis(Input.get_joy_axis(device,JOY_AXIS_LEFT_X)),
        -axis(Input.get_joy_axis(device,JOY_AXIS_LEFT_Y)),
        float(Input.is_joy_button_pressed(device,JOY_BUTTON_A)),
        clampf(Input.get_joy_axis(device,JOY_AXIS_TRIGGER_RIGHT),0.,1.))
static func response(g:float,rate:float,speed:float,impulse:float)->Vector2:
    var stress=clampf((g-1.)/5.92,0.,1.)
    var fast=clampf((speed-154.)/112.,0.,1.)
    var weak=.024*fast+.077*absf(rate)+.122*stress+.27*impulse
    var strong=.021*fast+.219*stress+.49*impulse
    return Vector2(clampf(weak,0.,.56),clampf(strong,0.,.66))
func drive(p,dt:float):
    if not enabled or device<0:return
    if not Input.get_connected_joypads().has(device):
        device=-1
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
