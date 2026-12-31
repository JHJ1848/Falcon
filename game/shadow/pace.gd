extends RefCounted

# Stored boost is earned once, on the outward pass. It only changes thrust
# during actual reheat; the stock engine still limits fuel, EGT and acceleration.
var charge:float=0.
var assist:float=0.
# A low-line boost can be banked with a full normal pressure gauge. It
# accelerates the engine target only while lit, never the aircraft directly.
var reserve:=0.
var surge:=0.
var venting:bool=false
var highest:float=0.
var last_gate:int=0
var band:int=0
var peak_band:int=0
var distance:float=0.
var strain:float=0.
var buffeting:bool=false
var peak_strain:float=0.
var _handling_scale:float=1.

func advance(p:Variant,ground:float,dt:float,trigger:float)->void:
	var advance_m:float=clampf(p.d-highest,0.,p.speed*dt*1.1)
	highest=maxf(highest,p.d)
	distance+=p.speed*dt
	if p.actual.y-ground<15. and p.speed>110.:
		charge+=advance_m/975.
	if p.passed>last_gate:
		last_gate=p.passed
		charge+=.36 if p.events[-1].perfect else .24
	# Thermal protection vents boost pressure. Release the trigger once the
	# engine has cooled to re-arm. Normal flight controls are never disabled.
	if p.systems.thermal_lock:
		venting=true
		reserve=0.
	elif trigger<.5:venting=false
	charge=0. if venting else clampf(charge,0.,1.)
	var active:bool=_strain_active(p)
	var load_target:float=_strain_target(p,trigger) if active else 0.
	strain=move_toward(strain,load_target,dt*(.92 if load_target>strain else 1.48))
	peak_strain=maxf(peak_strain,strain)
	buffeting=active and strain>=.34
	# Sustained high-G reheat bleeds the stored burst. Releasing power stops
	# the extra drain, while unloading or extending the wing lets strain unwind.
	if active and p.burn_command and trigger>.5:
		charge=maxf(0.,charge-dt*.055*strain*clampf(trigger,0.,1.))
	var lit:bool=p.burn_command and not p.systems.thermal_lock and p.engine.burner>.35
	var target:float=charge*74.*p.engine.burner if lit else 0.
	assist=move_toward(assist,target,dt*(28. if lit else 23.))
	var discharge:=lit and reserve>0.
	if discharge:reserve=maxf(0.,reserve-dt)
	surge=move_toward(surge,32.*p.engine.burner if discharge else 0.,dt*(60. if discharge else 42.))
	p.relay_speed=assist+surge
	if lit:
		charge=maxf(0.,charge-dt*(.034+.038*charge))
		# The boost trades sustained full power for a stronger short sprint.
		# Keep normal thermal protection and advanced engine damage in charge.
		p.systems.heat=minf(1.,p.systems.heat+dt*.075*smoothstep(12.,60.,assist))
	band=3 if assist>=42. else (2 if assist>=18. else (1 if assist>3. else 0))
	peak_band=maxi(peak_band,band)

func filter_command(p:Variant,command:Vector4,dt:float)->Vector4:
	var active:bool=_strain_active(p)
	var target_scale:float=1.
	if active:
		target_scale=1.-.30*smoothstep(.16,.92,strain)
	_handling_scale=lerpf(_handling_scale,target_scale,1.-exp(-maxf(0.,dt)*9.))
	if not active:return command
	# The flight director keeps its own steering authority. Manual stick input
	# stays responsive under strain and is never replaced or forced to unload.
	command.x*=_handling_scale
	command.y*=lerpf(1.,_handling_scale,.42)
	return command

func _strain_active(p:Variant)->bool:
	if not p.navigating or p.computer.enabled or p.systems.trick>=0:return false
	var field:Variant=p.systems.field
	return field!=null and field.enroute and not field.guidance

func _strain_target(p:Variant,trigger:float)->float:
	var speed_pressure:float=smoothstep(150.,225.,p.speed)
	var load_ceiling:float=maxf(3.8,minf(6.1,p.load_limit-.4))
	var load_pressure:float=smoothstep(3.15,load_ceiling,absf(p.gforce))
	var sweep_pressure:float=lerpf(.45,1.,smoothstep(.16,.84,p.fold)) if p.frame_id==0 else .70
	var power_pressure:float=lerpf(.25,1.,clampf(trigger,0.,1.))
	return speed_pressure*load_pressure*sweep_pressure*power_pressure
