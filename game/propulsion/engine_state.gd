extends RefCounted
# Single-engine flight-game approximation. Normalised shaft speeds, thrust kN,
# TSFC in kg/(N h), fuel flow in kg/s. No thermodynamic solver.
const SPEC=preload("res://propulsion/spec.json")
var data:Dictionary=SPEC.data
var spool_gain:=1.
var n1:=0.0
var n2:=0.0
var burner:=0.0
var actuator:=0.0
var thrust:=0.0
var flow:=0.0
var used:=0.0
var temp:=20.0
var low_phase:=0.0
var high_phase:=0.0
var demand:=0.0
var enabled:=false
var reheat_request:=false
var fuel_kg:=480.0
var label: String:
	get:
		if fuel_kg<=0:return "FUEL OUT"
		if not enabled:return "STOP" if n1<.01 else "COAST"
		if n2<.54:return "START"
		if burner>.05:return "REHEAT"
		if demand<.025:return "IDLE"
		return "DRY"

# Keep a short train of shock cells at idle. Actual shutdown or fuel loss
# extinguishes the jet even while the shafts are still coasting.
func plume(extra_speed:=0.)->float:
	if not enabled or fuel_kg<=0.:return 0.
	return smoothstep(.28,.54,n2)*lerpf(.32+.19*n1,.90+.1*minf(1.,extra_speed/12.),burner)

func prime(power:float):
	enabled=true
	demand=clampf(power,0.,1.)
	n1=sqrt(.0625+.9375*demand)
	n2=.55+.45*demand
	temp=335.+467.*demand
	actuator=.12+.51*(1.-demand)
	burner=0.
	step(0.,power,false,true)

func step(dt:float,lever:float,reheat:bool,run:bool,fuel_ratio:=1.,thrust_gain:=1.):
	enabled=run and fuel_kg>0.
	demand=clampf(lever,0.,1.) if enabled else 0.
	reheat_request=enabled and reheat
	var target2:float=.55+.45*demand if enabled else 0.
	n2=move_toward(n2,target2,dt*(.66 if enabled else .32))
	var target1:float=sqrt(.0625+.9375*demand)*smoothstep(.08,.54,n2) if enabled else 0.
	n1=move_toward(n1,target1,dt*(.57*spool_gain if enabled else .255))
	var lit:bool=reheat_request and demand>=.94 and n2>=.96 and n1>=.955
	burner=move_toward(burner,1.0 if lit else 0.0,dt*(2.45 if lit else 3.7))
	var area:float=(.12+.51*(1.-demand)) if enabled else 0.
	actuator=move_toward(actuator,lerpf(area,1.,burner),dt*1.47)
	var dry:float=float(data.dry_kN)*n1*n1
	thrust=(dry+(float(data.wet_kN)-float(data.dry_kN))*burner)*smoothstep(.18,.54,n2) if enabled else 0.
	var tsfc=lerpf(data.tsfc_dry,data.tsfc_wet,burner)
	thrust*=thrust_gain
	flow=thrust*tsfc/3.6*fuel_ratio
	if dt>0. and flow*dt>fuel_kg:
		var ratio=fuel_kg/(flow*dt)
		thrust*=ratio
		flow=fuel_kg/dt
	var consumption=minf(fuel_kg,flow*dt)
	used+=consumption
	fuel_kg=maxf(0.,fuel_kg-consumption)
	var temp_goal:float=20.+(315.+467.*demand+65.*burner)*smoothstep(.14,.54,n2) if enabled else 20.
	temp=lerpf(temp,temp_goal,1.-exp(-dt*(1.39 if enabled else .51)))
	# Optical slowdown keeps blades readable in a 30 fps camera.
	low_phase=fposmod(low_phase+dt*n1*2.51,TAU)
	high_phase=fposmod(high_phase+dt*n2*2.37,TAU)

