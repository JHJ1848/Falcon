extends RefCounted
# Coordinated point-mass flight. SI units, right bank positive, altitude +Y.
# Parameters are for this fictional airframe. Not an aircraft performance model.
const G=9.80665
const EngineModel=preload("res://propulsion/engine_state.gd")
const Abilities=preload("res://systems/abilities.gd")
var skills=Abilities.new()
# Identical linked throttles for the two engines in the corridor build.
var engine=EngineModel.new()
var burn_command=false
var throttle_trim=-1.
var aircraft_kg:=11410.
var frame_id:=0
var roll_gain:=1.
var load_limit:=6.92
var drag_factor:=1.
var stability:=1.
var warning_range:=0.
var reference_mode:=false
func _init():
    engine.prime((.92-.0625)/.9375)
const DT=1./120.
const BANK_KEYS=[
    [0.,0.],[1.42,0.],[3.12,-67.],[3.78,-67.],[5.47,69.],[6.03,69.],
    [7.84,-72.],[8.49,-72.],[10.36,73.],[11.27,73.],[13.18,-69.],
    [14.13,-69.],[15.4,0.],[16.85,0.],[18.27,76.],[18.93,76.],
    [20.71,-71.],[21.13,-71.],[22.39,0.],[23.65,0.],[25.6,32.],[30.,4.]
]
const HEIGHT_KEYS=[[0.,9.6],[2.,9.6],[4.73,23.],[7.56,11.],[10.5,24.],[13.5,11.],[16.4,18.],[18.57,11.5],[21.62,25.]]
var clock:=0.
var actual:=Vector3(0,9.6,0)
var speed:=154.
var bank:=0.
var gamma:=0.
var yaw:=0.
var roll_rate:=0.
var gforce:=1.
var acceleration:=0.
var fold:=0.
var aileron:=0.
var elevator:=0.
var rudder:=0.
var heading:=Vector3.FORWARD
var d:=0.
var request:=Vector4.ZERO
var pos:=Vector2.ZERO
var vel:=Vector2.ZERO
var roll:=0.
var alpha:=0.
static func sample(keys,t:float)->float:
    for i in range(1,keys.size()):
        if t<=keys[i][0]:
            return lerpf(keys[i-1][1],keys[i][1],smoothstep(keys[i-1][0],keys[i][0],t))
    return keys[-1][1]
func profile()->Vector4:
    var mu=deg_to_rad(sample(BANK_KEYS,clock))
    var height=sample(HEIGHT_KEYS,clock)
    var climb=clampf((height-actual.y)*.72+(sample(HEIGHT_KEYS,clock+.22)-height)/.22,-19.,19.)
    var path=asin(clampf(climb/speed,-.29,.29))
    if clock>21.62:path=.644*smoothstep(21.62,25.72,clock)
    var sweep=1. if clock>=12.65 and clock<17.66 else 0.
    return Vector4(mu,path,sweep,.92 if clock<20.1 else 1.)
func integrate(dt:float,order:Vector4):
    clock+=dt
    skills.tick(dt)
    request=order
    # A finite actuator bandwidth prevents instantaneous reversals.
    var response=roll_gain*skills.vector_gain()
    var roll_demand=clampf(7.63*skills.vector_gain()*(order.x-bank),-2.18*response,2.18*response)
    var roll_acc=clampf((roll_demand-roll_rate)*11.,-6.82,6.82)
    roll_rate+=roll_acc*dt
    bank=clampf(bank+roll_rate*dt,-1.345,1.345)
    var load=(cos(gamma)+speed*clampf((order.y-gamma)*4.1,-.13,.25)/G)/maxf(.204,cos(bank))
    gforce=move_toward(gforce,clampf(load,-.19,load_limit),8.3*dt)
    var rho=exp(-actual.y/8900.)
    # Mass-specific axial thrust, parasitic drag, induced drag and gravity.
    var q=maxf(.3,rho*speed*speed/40000.)
    var drag=4.85*q*(1.-.095*fold)*(1. if reference_mode else drag_factor)+.172*gforce*gforce/q
    # Legacy guidance supplies a desired dry thrust fraction. A player
    # lever takes precedence. Nominal initial mass includes both fuel loads.
    var lever=clampf((order.w-.0625)/.9375,0.,1.) if throttle_trim<0. else throttle_trim
    if skills.active==Abilities.BRAKE:
        lever=.16
        burn_command=false
        drag+=maxf(0.,minf(17.,(speed-112.)*.7))
    elif skills.extra_speed()>0.:burn_command=true
    engine.step(dt,1. if burn_command else lever,burn_command,true,skills.fuel_ratio(),1.+skills.extra_speed()*.012)
    aircraft_kg=7870.+2.*(engine.data.mass_kg+engine.fuel_kg)
    var mass=11410.-2.*engine.used if reference_mode else aircraft_kg
    acceleration=(2000.*engine.thrust/mass-drag-G*sin(gamma))
    speed=maxf(90.,speed+acceleration*dt)
    var turn=G*gforce*sin(bank)/(speed*maxf(.39,cos(gamma)))
    var pitch=G*(gforce*cos(bank)-cos(gamma))/speed
    yaw+=turn*dt
    gamma+=pitch*dt
    heading=Vector3(sin(yaw)*cos(gamma),sin(gamma),-cos(yaw)*cos(gamma))
    actual+=heading*speed*dt
    d=-actual.z
    # Independent trailing edges, differential tail and yaw damper.
    aileron=move_toward(aileron,clampf((roll_acc*.047+roll_rate*.095)/q,-.357,.357),1.54*dt)
    elevator=move_toward(elevator,clampf(-.044*(gforce-1.)/q-.29*pitch,-.32,.199),.97*dt)
    rudder=move_toward(rudder,clampf(-.047*roll_rate+.19*turn,-.21,.21),1.24*dt)
    alpha=clampf(.019*gforce/q,.003,.161)
    fold=move_toward(fold,order.z,dt*.315) if frame_id==0 or reference_mode else 0.

