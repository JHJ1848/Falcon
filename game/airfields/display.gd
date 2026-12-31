extends "res://career/instrument_style.gd"
const Site=preload("res://airfields/site_plan.gd")
const Field=preload("res://airfields/airfield.gd")
const Service=preload("res://airfields/maintenance.gd")
const MINT:=Color("86fdd1")
const MID:=HORIZONTAL_ALIGNMENT_CENTER
const RIGHT:=HORIZONTAL_ALIGNMENT_RIGHT
var plate:=backplate()
var glass:=surface(Color(.013,.033,.05,.74),Color(.58,.92,1.,.21),11)
var readout:=surface(Color(.006,.024,.044,.79),Color(.63,.81,.86,.19),16)
var vignette:=ColorRect.new()
var effect:=ShaderMaterial.new()
var _intensity:=0.
var _first_pass:=true

func _ready():
	mouse_filter=MOUSE_FILTER_IGNORE
	effect.shader=preload("res://airfields/perception.gdshader")
	vignette.material=effect
	vignette.mouse_filter=MOUSE_FILTER_IGNORE
	add_child(vignette)
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()

func _process(_dt):
	visible=game.airfield!=null and not game.demo and game.flight_input.enabled
	if not visible:return
	var p=game.pilot
	var sim=p.systems
	var at:float=game.airfield.time
	var pulse:=maxf(0.,1.-(at-sim.sonic)/1.52)
	var density:float=sim.cloud
	var speed:=smoothstep(160.,293.,p.speed)
	var low:=1.-smoothstep(3.,29.,p.actual.y-game.airfield.deck_height(p.actual))
	var streak:=speed*(.29+.71*low)
	_intensity=maxf(maxf(density,pulse),maxf(sim.g_load,streak))
	# The zero-strength pass builds the canvas pipeline before the first high-speed run.
	vignette.visible=_first_pass or _intensity>.02
	_first_pass=false
	if vignette.visible:
		effect.set_shader_parameter("time",at)
		effect.set_shader_parameter("tunnel",float(sim.g_load))
		effect.set_shader_parameter("shock",pulse)
		effect.set_shader_parameter("streak",streak if Profile.shake else 0.)
		effect.set_shader_parameter("cloud",density)

func _type(x:float,y:float,w:float,line:String,sz:=15,col:=INK,font:Font=null,align:=HORIZONTAL_ALIGNMENT_LEFT):
	L10n.draw(self,font if font else regular,Vector2(x,y),line,align,w,sz,col)

func _pill(text:String,y:float,col:Color,sz:=16):
	if flight_compact:
		hud_note(text,y,col,sz)
		return
	var w:=ceilf(bold.get_string_size(L10n.ui(text),HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x)+38.
	var x:float=(size.x-w)*.5
	draw_style_box(glass,Rect2(x,y,w,37))
	_type(x,y+24,w,text,sz,col,bold,MID)

func _draw():
	if not game.airfield or game.demo or not game.flight_input.enabled:return
	if Profile.hud_off:
		if game.radio.caption!="":hud_note(game.radio.caption,88.,SKY,15)
		return
	var f=game.airfield
	var p=game.pilot
	var center:=size.x*.5
	var pitch:float=size.y*.643 if game.viewmode==4 else size.y-100.
	if Profile.touch_ui:pitch=prompt_y()
	if f.phase!=Field.Phase.FLIGHT:
		_runway(p,f,center,pitch)
		if f.phase==Field.Phase.HOLD and f.time<1.83 and not f.expedite:
			_self_test(center,f.time)
	elif f.guidance:
		_approach(p,f,center,pitch)
	elif not p.navigating and (f.gear>.02 or f.flaps>.02 or f.brake>.02):
		_configuration(p,f,size.y-262. if game.viewmode!=4 else size.y*.49)
	if f.time<f.hint_until:
		_pill(f.hint,notice_top() if flight_compact else pitch-52.,AMBER)
	elif not p.navigating and f.enroute and p.systems.trick==2:
		_pill(("倒飞    %.1f s    ·    轻触改平" if Profile.touch_hint else ("倒飞    %.1f s    ·    ↓  改平" if Profile.pad_hint else "倒飞    %.1f s    ·    3  改平"))%p.systems._inverted,pitch-44.,MINT)
	if game.radio.caption!="":
		_pill(game.radio.caption,88. if flight_compact else 126.,SKY,15)
	if p.systems.thermal_lock or p.systems.heat>.72 or not p.systems.fault().is_empty():
		var warn:String=p.systems.fault()
		if p.systems.heat>.72:warn+="   温度 %d%%"%roundi(p.systems.heat*100.)
		if p.systems.thermal_lock:warn+="   加力冷却"
		_pill(warn.strip_edges(),notice_top()-32. if flight_compact else 169.,WARN,15)

func _configuration(p,f,y:float):
	if Profile.touch_ui:return
	if flight_compact:
		# No strip of three inactive switches in clean cruise.
		var flags:=PackedStringArray()
		if f.gear>.02 or f.gear_target>.5:flags.append("GEAR %d%%"%roundi(f.gear*100.))
		if f.flaps>.02 or f.flap_target>.5:flags.append("FLAP %d%%"%roundi(f.flaps*100.))
		if f.brake>.02:flags.append("BRK %d%%"%roundi(f.brake*100.))
		var base:=size.y-162. if game.viewmode!=4 else size.y*.54
		if not flags.is_empty():readout_text(Vector2(28.,base),336.,"    ".join(flags),15,MINT)
		return
	var lines:Array=[
		["L",("放下" if f.gear>.96 else ("收起" if f.gear<.04 else "收放")),f.gear>.96],
		["N","襟翼 %02d"%roundi(f.flaps*100.),f.flaps>.08],
		["Ctrl","制动",f.brake>.1]]
	var x:=24.
	var w:=306.
	draw_style_box(glass,Rect2(x,y,w,34.))
	for i in 3:
		var col:Color=MINT if lines[i][2] else MUTED
		_type(x+12.+i*98.,y+22.,96.,lines[i][0]+"  "+lines[i][1],14,col,bold)

func _runway(p,f,mid:float,y:float):
	if f.phase==Field.Phase.SERVICE:
		Service.panel(self,p,f,Layout.safe(size))
		return
	var deck:bool=f.region==0
	var landing:bool=f.phase>=Field.Phase.LANDING
	var climb:bool=f.phase==Field.Phase.CLIMB
	var parked:bool=f.phase>=Field.Phase.PARKED
	var here:Vector3=p.actual-f.position
	var stand:bool=f.phase==Field.Phase.HOLD
	var line:String=Site.BASES[f.region]
	var title:String="正在爬升" if climb else ("着陆滑跑" if landing else ("弹射就绪" if deck else "起飞就绪"))
	if f.phase==Field.Phase.ROLL:title="弹射" if deck else "高速滑跑"
	if parked:title="已停稳"
	var dist:float=maxf(0.,f.half+here.z) if not landing else maxf(0.,f.half-here.z)
	if not flight_compact:
		var h:=128.
		draw_style_box(plate,Rect2(24.,21.,298.,h))
		draw_texture_rect(preload("res://menu/icons/launch.svg"),Rect2(41.,37.,24.,24.),false,SKY)
		_type(75.,56.,233.,line,18,INK,bold)
		var station:String=["CV–18   /   PRI","118.35   MHz","119.45   MHz"][f.region]
		_type(43.,85.,146.,station,15,SKY,gauge)
		_type(169.,85.,134.,title,16,MINT if parked else AMBER,bold,RIGHT)
		draw_line(Vector2(42,99),Vector2(304,99),EDGE,1.)
		_type(43.,129.,126.,"航线起点" if climb else ("RWY  18" if landing else "RWY  36"),16,MUTED,bold)
		_type(174.,129.,128.,"%d  m"%roundi(maxf(0.,p.actual.z) if climb else dist),18,INK,gauge,RIGHT)
		draw_style_box(plate,Rect2(size.x-310.,21.,232.,78.))
		_type(size.x-292.,49.,90.,"N1",16,SKY,gauge)
		_type(size.x-273.,50.,174.,"%03d%%"%roundi(p.engine.n1*100.),22,INK,gauge,RIGHT)
		for i in 24:
			draw_rect(Rect2(size.x-292.+i*8.2,65.,6.,13.),(SKY if i<20 else AMBER) if p.engine.n1*24.>i else EDGE)
	var action:String
	var sub:String
	var pad:bool=Profile.pad_hint
	var color:=INK
	var u:=clampf(p.speed/f.rotate_speed,0.,1.)
	var rotate_input:String=game.flight_input.rotate_hint()
	if parked:
		action="轻触补给，再次起飞" if Profile.touch_hint else ("A" if pad else "U")+"    补给，再次起飞"
		sub=("平稳着陆" if f.clean else "安全着陆")+"     + %d CR"%f.award
		u=1.
		color=MINT
	elif landing:
		action="尾钩已接索" if f.cable else (("按住制动" if Profile.touch_hint else ("LT" if pad else "Ctrl")+"    刹车") if Profile.advanced else "自动刹车")
		sub="下沉  %.1f m/s    ·    侧倾  %.1f°"%[f.impact_sink,rad_to_deg(f.impact_bank)]
	elif climb:
		action="起落架已收起" if f.gear<.02 else "正爬升   ·   自动收轮"
		u=1.-f.gear
		sub="过线开始计时" if p.navigating and not game.stage.get("launch_timed",false) else "飞越起点，进入空域"
		if p.throttle_trim==0. and p.engine.demand<.16:sub="保持推力以爬升"
	elif f.vr:
		color=AMBER
		action=rotate_input+"    拉起"
		sub="保持抬头，直到离地"
	else:
		action=game.flight_input.launch_hint(deck)
		sub=("飞行设置可开启快速起飞" if Profile.touch_hint else ("A" if pad else "Enter")+"    快速起飞") if stand else ("弹射器已释放" if deck else ("制动" if Profile.touch_hint else ("LT" if pad else "Ctrl"))+"    中止滑跑")
		if f.brake>.2:action="制动中    /    松开 "+("制动" if Profile.touch_hint else ("LT" if pad else "Ctrl"))
		elif not stand and u>.64 and p.acceleration>0.:
			sub="准备拉起    ·    "+rotate_input
	if f.expedite:
		action="快速离场    /    "+("自动爬升" if climb else ("弹射" if deck else "滑跑"))
		sub="大幅操纵可接管"
	if flight_compact:
		_departure(p,f,mid,y,dist,u,action,sub,color,title)
		return
	var base:=y-15.
	draw_style_box(readout,Rect2(mid-244.,base-19.,488.,107.))
	if not pad_callout(action,mid,base+13.,456.,21,color):
		_type(mid-228.,base+13.,456.,Profile.binding_hint(action),21,color,bold,MID)
	if not pad_callout(sub,mid,base+69.,436.,15,MUTED):
		_type(mid-218.,base+69.,436.,Profile.binding_hint(sub),15,MUTED,regular,MID)
	for j in 34:
		var tone:=MINT if parked else (SKY if j<30 else AMBER)
		draw_rect(Rect2(mid-204.+j*12.,base+30.,9.5,7.),tone if j+1<=u*34. else EDGE)
	if not parked and not Profile.touch_ui:
		draw_style_box(plate,Rect2(24,size.y-132.,222.,108.))
		_type(43.,size.y-101.,182.,"地速" if f.on_ground() else "空速",15,MUTED)
		_type(43.,size.y-63.,124.,"%03d"%roundi(p.speed*3.6),36,INK,gauge)
		_type(160.,size.y-66.,62.,"km/h",17,MUTED,gauge)
		_type(43.,size.y-39.,190.,"VR    %.0f  km/h"%(f.rotate_speed*3.6) if not landing else "BRK    %d%%"%roundi(f.brake*100.),15,AMBER,gauge)
		_configuration(p,f,size.y-176.)

func _departure(p,f,mid:float,y:float,dist:float,u:float,action:String,sub:String,color:Color,title:String):
	var stand:bool=f.phase==Field.Phase.HOLD
	var climb:bool=f.phase==Field.Phase.CLIMB
	var landing:bool=f.phase==Field.Phase.LANDING
	var parked:bool=f.phase>=Field.Phase.PARKED
	if stand or parked or not immersive:
		begin_readouts()
		wash(Rect2(0.,20.,294.,60.),false,.56)
		readout_text(Vector2(28.,43.),256.,Site.BASES[f.region] if stand or parked else title,17,INK,bold)
		var rwy:="RWY  18" if landing else "RWY  36"
		if f.region==0:rwy="CV–18"
		var detail:=rwy+"    %d m"%roundi(dist)
		if parked:detail=title
		elif climb:detail="航线起点    %d m"%roundi(maxf(0.,p.actual.z))
		readout_text(Vector2(28.,67.),255.,detail,15,MUTED,regular)
		end_readouts()
	var top:=y-(46. if Profile.touch_ui and not stand else 10.)
	var show_sub:bool=stand or parked or (not immersive and (climb or landing or not f.vr))
	hud_note(action,top,color,19)
	if not parked and not Profile.touch_ui:
		# Keep the decision speed in the same sightline during the roll.
		var left:=mid-153.
		var speed:="%.0f km/h"%(p.speed*3.6)
		var target:="VR  %.0f"%(f.rotate_speed*3.6)
		if landing:target="BRK  %d%%"%roundi(f.brake*100.)
		elif climb:target="GEAR  %d%%"%roundi(f.gear*100.)
		readout_text(Vector2(left,top-6.),104.,speed,18,INK)
		readout_text(Vector2(mid-54.,top-6.),108.,target,16,AMBER,gauge,MID)
		readout_text(Vector2(mid+56.,top-6.),97.,"N1  %d%%"%roundi(p.engine.n1*100.),16,PHOSPHOR,gauge,RIGHT)
	if not parked:
		var start:=Vector2(mid-153.,top+40.)
		var amount:=clampf(f.brake if landing else u,0.,1.)
		hud_rule(start,start+Vector2(306.,0.),Color(INK,.4),2.)
		if amount>.002:hud_rule(start,start+Vector2(306.*amount,0.),MINT if climb or parked else color,2.5)
		if not (landing or climb or parked):
			hud_rule(start+Vector2(306.,-4.),start+Vector2(306.,4.),AMBER,2.)
	if show_sub and not (stand and Profile.touch_ui):hud_note(sub,top+46.,MUTED,15)

func _approach(p,f,mid:float,y:float):
	var a=f.recovery
	var eye:Camera3D=game.cam
	var at:Vector3=a.marker
	var center:=Vector2(mid,size.y*.431)
	if not eye.is_position_behind(at):
		var mark:=eye.unproject_position(at).clamp(Vector2(105.,162.),Vector2(size.x-260.,y-58.))
		for i in 4:
			var start:=PI*.5*i+.16
			draw_arc(mark,23.,start,start+PI*.5-.32,14,MINT,2.3,true)
		draw_circle(mark,2.4,MINT)
	if a.final:
		draw_line(center+Vector2(-75,0),center+Vector2(75,0),EDGE,1.3)
		draw_line(center+Vector2(0,-75),center+Vector2(0,75),EDGE,1.3)
		var x:float=clampf(-a.lateral*2.2,-73.,73.)
		var h:float=clampf(a.deviation*3.2,-73.,73.)
		draw_line(center+Vector2(-22,h),center+Vector2(22,h),SKY,3.,true)
		draw_line(center+Vector2(x,-22),center+Vector2(x,22),MINT,3.,true)
	var bearing:Vector3=at-p.actual
	var delta:=wrapf(atan2(bearing.x,-bearing.z)-p.yaw,-PI,PI)
	var status:String="拉平" if a.flare else ("下滑道    3.5°" if a.final else ("右转" if delta>0. else "左转")+"  %03d°"%roundi(absf(rad_to_deg(delta))))
	var detail:String="ILS   18   /   "+status+"     %.2f km"%(a._left*.001)
	_pill(detail,y,MINT)
	if f.gear_target<.5 and a._left<1430.:
		_pill(("轻触" if Profile.touch_hint else ("十字键 ↓" if Profile.pad_hint else "L"))+"    放下起落架",y-45.,AMBER,18)
	elif a.final and f.flap_target<.5:_pill(("轻触" if Profile.touch_hint else ("十字键 ←" if Profile.pad_hint else "N"))+"    放下襟翼",y-45.,AMBER)
	_configuration(p,f,size.y-168.)

func _self_test(mid:float,t:float):
	var age:=t if not Profile.still else 1.13
	var y:=size.y*.27
	var alpha:=1.-smoothstep(1.31,1.83,t)
	var p=game.pilot
	var checks:=[p.engine.fuel_kg>0.,game.airfield.gear>.98,not p.systems.thermal_lock,p.skills.active<0]
	var labels:=["FUEL","GEAR","TEMP","AVION"]
	for i in 4:
		var a:=smoothstep(i*.216,i*.216+.187,age)
		var col:=Color(MUTED,alpha*.42).lerp(Color(MINT if checks[i] else AMBER,alpha),a)
		var x:=mid-144.+72.*i
		readout_text(Vector2(x,y),66.,labels[i],14,col,gauge,MID)
		hud_rule(Vector2(x+8.,y+8.),Vector2(x+8.+50.*a,y+8.),col,2.)
