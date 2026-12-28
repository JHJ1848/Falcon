extends RefCounted
# Supplemental flight systems. The original course speed, assists and
# time trials remain calibrated with gear and flaps up.
var field
var trick:=-1
var body:=Basis.IDENTITY
var heat:=0.
var thermal_lock:=false
var _hot_time:=0.
var _temp_warning:=false
var left_out:=false
var strut:=false
var wing:=0
var hydraulics:=false
var g_load:=0.
var sonic:=-5.
var cloud:=0.
var slip:=Vector3.ZERO
var _roll_time:=0.
var _duration:=0.
var _returning:=false
var _inverted:=0.
var _side:=1.
var _start:=Basis.IDENTITY
var _quality:=1.
var _heading:=0.
var _pitch:=0.
var _entry_bank:=0.
var _speed:=0.
var _speeding:=0.
var _g_time:=0.
var _warn:=-10.
var _supersonic:=false
var _hit:=-100.
var _emergency:=false
var _breath:=0.

func initialize(site):
	field=site
	# Each aircraft has its own instance. A runway skip can reuse this one.
	trick=-1
	heat=0.
	_hot_time=0.
	thermal_lock=false
	_temp_warning=false
	left_out=false
	strut=false
	wing=0
	hydraulics=false
	sonic=-5.
	g_load=0.
	slip=Vector3.ZERO

# The flight effects see the existing warning window and the real trip,
# independent of landing-gear or airframe damage.
func engine_stress()->float:
	return 1. if left_out else .93 * clampf(_hot_time / 1.4, 0., 1.)

func undamaged()->bool:
	return not (left_out or strut or hydraulics or wing!=0)

func service(t:float,initial_heat:float):
	heat=minf(heat,initial_heat*(1.-smoothstep(.12,.65,t)))
	if t>=.22:strut=false
	if t>=.37:hydraulics=false
	if t>=.50:wing=0
	if t>=.65:
		left_out=false
		_emergency=false
		_hot_time=0.
		_temp_warning=false
		thermal_lock=false

func fault()->String:
	if left_out:return "左发失效"
	if strut:return "支柱受损"
	if wing!=0:return "左翼受损" if wing<0 else "右翼受损"
	if hydraulics:return "液压降级"
	return ""

func damage_strut():
	strut=true
	field.tip("重着陆   /   减震支柱受损",4.)

func emergency(p,drill:=true):
	if _emergency:return
	_emergency=true
	left_out=true
	p.energy=minf(p.energy,.22)
	if drill:p.engine.fuel_kg=minf(p.engine.fuel_kg,104.)
	field.game.radio.say("engine",true)
	var request:="左发故障   /   请求优先进近" if Profile.touch_hint else ("左发故障   /   ↑  请求优先进近" if Profile.pad_hint else "左发故障   /   I  请求优先进近")
	field.tip(request if field.can_return() else "左发故障    /    右舵补偿",5.)

func limited_fuel()->bool:
	return _emergency or Profile.advanced

func initiate(p,kind:int):
	if kind==2 and trick==2:
		if _roll_time>=_duration and not _returning:
			_returning=true
			_roll_time=0.
		return
	if trick>=0 or kind<0 or kind>3:return
	if left_out:
		field.tip("单发飞行    /    特技锁定")
		return
	var needed:float=[101.,132.,102.,145.][kind]
	if p.stalling or p.speed<needed:
		field.tip("空速不足    /    先加速至 %d km/h"%ceili(needed*3.6))
		return
	if field.gear>.08 or field.flaps>.2:
		field.tip("先收起落架和襟翼")
		return
	if absf(p.gamma)>.43 or absf(p.bank)>1.04:
		field.tip("先改平，再做机动")
		return
	var agl:float=p.actual.y-field.game.valley.ground_y(p.actual)
	if agl<[21.,62.,24.,39.][kind]:
		field.tip("高度不足    /    先爬升")
		return
	trick=kind
	_roll_time=0.
	_inverted=0.
	_returning=false
	_side=-1. if p.request.x<-.02 else 1.
	_heading=p.yaw
	_pitch=p.gamma
	_entry_bank=p.bank
	_speed=p.speed
	_start=Basis.looking_at(p.heading,Vector3.UP)
	_duration=[2.47,13.2,1.20,2.56][kind]/clampf(p.roll_gain,.94,1.22)
	_quality=clampf(1.-absf(p.bank)*.32-absf(p.gamma)*.80,.58,1.)
	if kind==1:
		# A vertical circle with angular rate chosen from the airframe's
		# available normal load, rather than a rotation in a fixed position.
		_duration=TAU*p.speed/((p.load_limit-.52)*p.G*1.12)
	field.tip(["滚筒","筋斗","倒飞    /    轻触改平" if Profile.touch_hint else ("倒飞    /    ↓ 改平" if Profile.pad_hint else "倒飞    /    再按 3 恢复"),"眼镜蛇"][kind],1.6)

func _finish(p):
	var action:=trick
	trick=-1
	p.yaw=atan2(p.heading.x,-p.heading.z)
	p.gamma=asin(clampf(p.heading.y,-1.,1.))
	p.roll_rate=0.
	p.bank=0.
	p.alpha=.024
	p.roll=0.
	p._pitch_rate=0.
	if action==2 and _inverted<2.:
		field.tip("倒飞未满 2 秒")
		return
	if field.game.operation:field.game.operation.trick(action,_quality)
	if field.game.recording:field.game.recording.mark(["滚筒","筋斗","倒飞","眼镜蛇"][action],3.2)
	field.tip(["滚筒","筋斗","倒飞","眼镜蛇"][action]+"   ·   完成",1.5)

func maneuver(p,dt:float,stick:Vector2):
	_roll_time+=dt
	var u:=clampf(_roll_time/_duration,0.,1.)
	var damp:=1.-smoothstep(0.,.19,u)
	var angle:=PI*(1.-cos(PI*u))
	var rate:=PI*PI*sin(PI*u)/_duration
	var load:=1.
	var delay:=false
	var tilt:=_entry_bank*damp
	var frame:Basis=_start
	p.roll_rate=0.
	p.alpha=lerpf(p.alpha,.024,1.-exp(-dt*7.))
	match trick:
		0:
			# Barrel roll: trace a compact corkscrew rather than spinning
			# the fuselage over an unchanged velocity vector.
			tilt+=_side*angle
			p.roll_rate=rate*_side
			var around:=.075*sin(PI*u)
			frame=_start*Basis(Vector3.UP,-_side*around*sin(angle))*Basis(Vector3.RIGHT,around*cos(angle))
			load=1.+2.21*absf(sin(angle*.5))
		1:
			var arc:=TAU*u
			# The turn plane stays continuous over the poles. Roll and
			# pitch angles here are instrument readings, not Euler inputs.
			frame=_start*Basis(Vector3.RIGHT,arc)
			p.speed=move_toward(p.speed,maxf(96.,_speed-34.*sin(.5*arc)),dt*27.)
			load=cos(arc)+p.speed*TAU/(_duration*p.G)
			if cos(arc+_pitch)<0.:p.bank=PI
		2:
			tilt+=_side*(angle*.5+(PI if _returning else 0.))
			p.roll_rate=_side*rate*.5
			if not _returning and u>=1.:
				_inverted+=dt
				delay=true
			_heading+=stick.x*dt*.32
			_pitch=move_toward(_pitch,-.29*stick.y,dt*.38)
			frame=Basis(Vector3.UP,-_heading)*Basis(Vector3.RIGHT,_pitch)
			load=cos(tilt)
		3:
			var lift:=smoothstep(0.,.32,u)*(1.-smoothstep(.38,.94,u))
			p.alpha=.024+lift*1.51
			p.speed=maxf(56.,p.speed-dt*51.*lift)
			frame=_start*Basis(Vector3.RIGHT,.074*sin(PI*u))
			load=1.+3.28*sin(2.*PI*u)*lift
	p.heading=-frame.z
	p.gamma=asin(clampf(p.heading.y,-1.,1.))
	p.yaw=atan2(p.heading.x,-p.heading.z)
	p.bank=wrapf(tilt,-PI,PI) if trick!=1 or frame.y.y>0. else PI
	p.roll=p.bank
	p.gforce=lerpf(p.gforce,load,1.-exp(-dt*10.))
	p.aileron=clampf(.098*p.roll_rate,-.33,.33)
	p.elevator=clampf(-load*.047,-.29,.21)
	body=frame*Basis(Vector3.BACK,-tilt)*Basis(Vector3.RIGHT,p.alpha)
	if u>=1. and not delay:_finish(p)

func controls(p,cmd:Vector4,dt:float)->Vector4:
	if not field:return cmd
	if field.gear>.1 or field.flaps>.1 or trick>=0:cmd.z=0.
	if hydraulics:cmd.z=p.fold
	if left_out:
		cmd.x=clampf(cmd.x-.117*(1.+p.engine.burner),-1.,1.)
		cmd.w=minf(.88,cmd.w)
	if wing!=0:cmd.x=clampf(cmd.x*.63+.21*wing,-1.,1.)
	if field.time-_hit<.65:cmd.y*=.66
	if thermal_lock:cmd.w=0.
	if field.brake>.05:cmd.w=0.
	if field.guidance:cmd=field.recovery.inputs(p,cmd,dt)
	if field.game.expedition:
		var env=field.game.expedition
		cloud=env.cloud
		var strength:=1. if Profile.advanced else .56
		if p.computer.enabled:strength*=.44
		var buffeting:Vector2=env.turbulence*strength
		cmd.x=clampf(cmd.x+buffeting.x,-1.,1.)
		cmd.y=clampf(cmd.y+buffeting.y,-1.,1.)
		slip=env.wind*strength*(.09 if field.guidance and p.computer.enabled else 1.)
	return cmd

func adjust_speed(p,dt:float):
	if not field:return
	var airbrake:float=field.brake
	var drag:float=field.gear*3.1+field.flaps*3.4+airbrake*35.
	if left_out:drag+=maxf(0.,p.speed-82.)*.135+2.5
	p.speed=maxf(29. if p.engine.fuel_kg<=0. else 42.,p.speed-drag*dt)
	# Only the open sky allows a sustained supersonic dive. No gain on
	# a scored route, where the original overdrive limits stay in force.
	if not p.navigating and p.gamma<-.26 and p.burn_command and not left_out and field.gear<.05:
		_breath=minf(1.,_breath+dt*.9)
	else:_breath=maxf(0.,_breath-dt*.54)
	if _breath>0. and p.speed>182.:
		p.speed=minf(382.,p.speed+dt*65.*_breath*smoothstep(.07,.54,-p.gamma))
	if field.guidance and p.engine.fuel_kg>0.:field.recovery.speed(p,dt)

func thermal_reset(p)->float:
	return .73 if p.tuned and p.kit.lv_thermal>=6 else .61

func update_thermal(p,dt:float):
	if not field:return
	var radio=field.game.radio
	var cooling:=.038+.026*clampf(p.speed/170.,0.,1.)
	var load:float=p.engine.burner
	var extra:=0.
	if p.tuned:
		extra=p.kit.cool*.01+load*p.kit.sys_bleed*.01
		if p.kit.lv_skin>=6:extra+=cloud*.045
		if p.skills.active==p.Abilities.ECONOMY:extra+=.086
	heat=clampf(heat+dt*(.101*load*lerpf(.32,1.,smoothstep(85.,165.,p.speed))-cooling*(1.-load)+maxf(0.,p.engine.demand-.88)*.104-extra),0.,1.)
	if heat>.80 and not _temp_warning:
		_temp_warning=true
		radio.say("heat",false,10.)
		if not p.navigating:field.tip("排温过高   /   松开加力降温",2.)
	if heat<thermal_reset(p):
		_temp_warning=false
		thermal_lock=false
	if heat>=.94 and not thermal_lock and not p.relay_drive_installed:
		if Profile.advanced and not p.navigating:
			# Advanced pilots can sustain reheat at the cost of hot-section
			# damage. Reducing power within the warning window avoids it.
			_hot_time=clampf(_hot_time+dt*(1. if load>.86 else -2.),0.,2.)
			if _hot_time>=1.4:
				if not left_out:emergency(p,false)
				thermal_lock=true
		else:
			thermal_lock=true
			field.tip("温度保护   /   暂停加力",2.8)
	else:_hot_time=maxf(0.,_hot_time-2.*dt)

func after(p,dt:float):
	if not field:return
	update_thermal(p,dt)
	var radio=field.game.radio
	if p.stalling:radio.say("stall",false,6.)
	var loading:=absf(p.gforce)
	var stressed:bool=loading>p.load_limit-.26
	_g_time=clampf(_g_time+dt*(1. if stressed else -1.6),0.,8.)
	g_load=lerpf(g_load,smoothstep(4.1,7.2,loading),1.-exp(-dt*(2.5 if stressed else 1.35)))
	if not p.navigating:
		var speed_limit:=173. if field.gear>.3 else 188.
		var dirty:bool=field.gear>.3 or field.flaps>.36
		_speeding=clampf(_speeding+dt*(1. if dirty and p.speed>speed_limit else -1.5),0.,6.)
		if _speeding>1.2 and not hydraulics:field.tip("构型超速    /    收起轮架与襟翼",.8)
		if _speeding>3.5 and not hydraulics:
			hydraulics=true
			field.tip("液压降级   /   收放变慢",3.)
		if _g_time>3. and wing==0:
			wing=-1 if p.bank<0. else 1
			_hit=field.time
			field.tip(fault()+"   /   滚转能力下降",3.)
		if p.engine.fuel_kg<16. and field.time>_warn:
			_warn=field.time+12.
			field.tip("燃油不足   /   轻触进近" if Profile.touch_hint else ("燃油不足   /   ↑ 返航" if Profile.pad_hint else "燃油不足   /   I  返航"),3.)
	if p.speed>343. and not _supersonic:
		sonic=field.time
		_supersonic=true
		radio.boom.play()
		field.tip("MACH 1   /   突破音障",2.1)
		if field.game.recording:field.game.recording.mark("突破音障",1.5)
	if p.speed<318.:_supersonic=false
