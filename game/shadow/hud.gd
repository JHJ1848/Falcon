extends "res://career/instruments.gd"

const GREEN:=Color("93eec4")


func _draw():
	super._draw()
	if not game or not game.capture or game.paused or Profile.hud_off or game.pilot.failed:return
	if game.airfield.enroute or not game._started or game.prelaunch<=0.:return
	var status:="放行倒计时  %.1f s"%game.prelaunch
	readout_text(Vector2(size.x*.5-160.,size.y*.30),320.,status,19,AMBER,bold,HORIZONTAL_ALIGNMENT_CENTER)

func _route(p,_stage:Dictionary,_run):
	if not game.airfield.enroute:return
	var echoing:bool=game.opponent!=null
	var leading:bool=echoing and game.split>0.
	var tint:=GREEN if leading else (AMBER if echoing else SKY)
	var done:bool=game.rival_finished
	begin_readouts()
	wash(Rect2(0,15,316,111),false,.62)
	var title:="首趟记录"
	if echoing:title="影机已归航" if done else ("领先" if leading else "落后")
	readout_text(Vector2(26,43),111,title,16,tint,bold)
	var value:=stopwatch(game.race_time,true) if not echoing else "%.2f s"%absf(game.split)
	readout_text(Vector2(137,44),121,value,22,tint,gauge,HORIZONTAL_ALIGNMENT_RIGHT)
	var progress:float=p.progress()
	hud_rule(Vector2(28,60),Vector2(257,60),Color(INK,.36),2.)
	if progress>.001:hud_rule(Vector2(28,60),Vector2(28.+229.*progress,60),SKY,2.2)
	if echoing:
		var trace=game.opponent
		var idx:=mini(int((game.race_time+game.lead)*trace.HZ),trace.points.size()-1)
		var frac:=clampf(1.-(trace.position(idx).distance_to(p.destination)-Course.FINISH_RADIUS)/maxf(1.,p.start_range-Course.FINISH_RADIUS),0.,1.)
		var pin:=Vector2(28.+frac*229.,60.)
		draw_colored_polygon(PackedVector2Array([pin+Vector2(-5,-8),pin+Vector2(5,-8),pin+Vector2(0,-1)]),AMBER)
	draw_circle(Vector2(28.+229.*progress,60.),4.,INK,true,-1,true)
	var pace=game.pace
	var hot:bool=p.systems.heat>.78 or pace.venting
	var accent:=WARN if hot else (GREEN if pace.band>0 else SKY)
	var tag:="排温过高" if hot else ("增压  %d"%pace.band if pace.band>0 else "蓄压")
	if pace.venting:tag="已泄压"
	elif pace.reserve>.01 and not hot:
		tag="储备 %.1f s"%pace.reserve
		accent=GREEN
	readout_text(Vector2(26,88),100,tag,15,accent,bold)
	for i in 3:
		var x:=129.+44.*i
		var energy:=clampf(pace.charge*3.-i,0.,1.)
		hud_rule(Vector2(x,82.),Vector2(x+38.,82.),Color(INK,.24),5.)
		if energy>.01:hud_rule(Vector2(x,82.),Vector2(x+38.*energy,82.),accent,5.)
	readout_text(Vector2(26,113),110,"EGT  %d%%"%roundi(p.systems.heat*100.),14,WARN if hot else MUTED,gauge)
	hud_rule(Vector2(129.,108.),Vector2(255.,108.),Color(INK,.24),2.)
	if p.systems.heat>.01:
		hud_rule(Vector2(129.,108.),Vector2(129.+126.*p.systems.heat,108.),WARN if hot else AMBER,2.)
	hud_rule(Vector2(227.,104.),Vector2(227.,112.),INK,1.)
	end_readouts()
	if echoing and is_instance_valid(game.echo) and game.echo.visible:
		_mark_echo(game.echo.position)
	if echoing and not done and is_instance_valid(game.echo):_draw_radar(p)
	_draw_fork(p)
	if game.flow>.07 and game.viewmode==0:
		# Thin, intermittent peripheral streaks. Never paint over the cockpit.
		for i in 12:
			var f:=fposmod(p.clock*(1.21+.07*i)+i*.618,1.)
			var side:=1. if i%2 else -1.
			var v:=Vector2(side*size.x*.5,size.y*(.49-fposmod(i*.371,1.)))
			var at:=size*.5+v*(.74+.27*f)
			draw_line(at,at+v*(.026+.08*f)*game.flow,Color(SKY,.20*game.flow*sin(PI*f)),1.25,true)

func _draw_radar(p):
	# Body-forward is -Z. Use relative velocity rather than the redraw interval
	# so the readout stays accurate after a pause or a camera cut.
	var delta:Vector3=game.echo.position-p.actual
	var closing:float=(p.track_velocity()-game.echo.recorded_velocity).dot(delta.normalized())
	var local:Vector3=game.flight_axes().inverse()*delta
	var bearing:=Vector2(local.x,local.z)
	var gap:=delta.length()
	var origin:=Vector2(Layout.safe(size).end.x-67.,118.)
	var radius:=39.
	var minimal:=immersive or size.x<750.
	var tone:=WARN if closing>25. else AMBER
	if not minimal:wash(Rect2(origin.x-186.,origin.y-50.,size.x-origin.x+186.,100.),true,.58)
	draw_circle(origin,radius,Color(HUD_SHADE,.46),true,-1,true)
	for scalar:float in [.5,1.]:
		draw_arc(origin,radius*scalar,0.,TAU,56,Color(INK,.36),1.,true)
	for axis:Vector2 in [Vector2.UP,Vector2.LEFT,Vector2.RIGHT,Vector2.DOWN]:
		draw_line(origin+axis*10.,origin+axis*radius,Color(INK,.24),1.,true)
	draw_colored_polygon(PackedVector2Array([origin+Vector2(0,-8),origin+Vector2(-5,6),origin+Vector2(0,3),origin+Vector2(5,6)]),SKY)
	var offset:=clampf(sqrt(bearing.length()/450.)*radius,9.,radius-3.)
	var marker:=origin+bearing.normalized()*offset
	if gap<8.:
		draw_arc(origin,12.,0.,TAU,28,tone,2.,true)
	else:
		draw_circle(marker,5.2,HUD_SHADE,true,-1,true)
		draw_circle(marker,3.4,tone,true,-1,true)
		if gap>450.:
			var a:=bearing.angle()
			draw_arc(origin,radius+2.,a-.16,a+.16,8,tone,2.,true)
	if minimal:return
	var status:="迫近" if closing>3. else ("拉开" if closing< -3. else "并行")
	if absf(closing)<=3. and gap>24.:status="距离稳定"
	if gap<8.:status="交汇"
	var x:=origin.x-177.
	readout_text(Vector2(x,origin.y-19.),124.,game.rival_title,14,MUTED,bold,HORIZONTAL_ALIGNMENT_RIGHT)
	readout_text(Vector2(x,origin.y+6.),124.,"%d m"%roundi(gap),21,tone,gauge,HORIZONTAL_ALIGNMENT_RIGHT)
	readout_text(Vector2(x,origin.y+29.),124.,status,14,INK,bold,HORIZONTAL_ALIGNMENT_RIGHT)

func route_rect()->Rect2:
	return Rect2(data_origin()+Vector2(18.,134.),Vector2(260.,47.))

func _draw_fork(p):
	var lane=game.lines
	if not lane:return
	var d:float=lane.distance(p)
	if d>lane.OFFER or d< -52. or (not p.computer.enabled and p.actual.y>95.):return
	var active:bool=lane.selected or not p.computer.enabled
	var accent:=GREEN if active else SKY
	var box:=route_rect()
	var title:String=L10n.ui(lane.TITLES[lane.index])
	var suffix:="5–16 m"
	if lane.available(p):
		var key:="R3" if Profile.pad_hint else "G"
		if Profile.touch_hint:key=L10n.ui("轻触")
		var verb:="切回高线" if active else "选低线"
		suffix=key+"   "+L10n.ui(verb)
	if lane.available(p) or active:
		draw_style_box(chip,box)
		readout_text(box.position+Vector2(12,29),box.size.x-24.,title+"    /    "+suffix,16,accent,bold,HORIZONTAL_ALIGNMENT_CENTER)
	if d>860. or (not active and d<lane.COMMIT):return
	var camera:Camera3D=game.cam
	var dist:float=lane.stations[lane.index]
	for offset:float in [-52.,52.]:
		var at:Vector3=lane.target(dist+offset,1. if lane.index==0 else -1.)
		if camera.is_position_behind(at):continue
		for side:float in [-1.,1.]:
			var pt:=at+Vector3.RIGHT*side*16.
			var top:=camera.unproject_position(pt+Vector3.UP*4.5)
			var bottom:=camera.unproject_position(pt-Vector3.UP*6.5)
			if not Rect2(Vector2.ZERO,size).has_point(top):continue
			var col:=Color(accent,.89 if offset<0. else .48)
			hud_rule(top,bottom,col,1.7)
			for v in [top,bottom]:hud_rule(v,v-Vector2(7.*side,0.),col,1.7)

func _mark_echo(point:Vector3):
	var eye:Camera3D=game.cam
	if eye.is_position_behind(point):return
	var p:=eye.unproject_position(point)
	if not Rect2(48.,120.,size.x-96.,size.y-250.).has_point(p):return
	var gap:float=point.distance_to(game.pilot.actual)
	if gap<26.:return
	var extent:=clampf(4100./gap,11.,47.)
	for side:float in [-1.,1.]:
		var tip:=p+Vector2(side*extent,0)
		hud_rule(tip,tip+Vector2(6.*side,-7.),AMBER,2.)
		hud_rule(tip,tip+Vector2(6.*side,7.),AMBER,2.)

func _route_title(_time:float):
	pass

func _plan(p,stage:Dictionary,run,height:float)->String:
	if height<5.5 or p.stalling or p.computer.pullup>0.:return super._plan(p,stage,run,height)
	if game.pace.venting:return "过热泄压    松开加力，冷却后重新蓄压"
	if p.systems.heat>.78:return "松开加力，让发动机冷却"
	if game.pace.buffeting:return "机体过载    松杆展翼，等待载荷回落" if p.frame_id==0 else "机体过载    松杆减小坡度"
	if p.progress()>.88:return "进入归航区    %d m"%Course.FINISH_RADIUS
	if p.throttle_trim==0. and not p.burn_command and not Profile.touch_hint and not Profile.pad_hint:return "T  自动巡航    /    按住加力冲刺"
	if immersive and p.clock>5.:return ""
	if p.clock<3.5:return "穿越航门或低于 15 米飞行可蓄压"
	if game.pace.charge>.22 and not p.burn_command and not p.cooling and p.systems.heat<.65:return "按住加力，释放增压"
	return ""

func _crossed(_pilot):
	var result:Dictionary=game.report
	if result.is_empty() or Profile.hud_off:return
	var k:=1. if Profile.still else smoothstep(.0,.24,game.elapsed)
	var fade:=k*(1.-smoothstep(game.finish_length()-.25,game.finish_length(),game.elapsed))
	var at:=Vector2(size.x*.065,size.y*.72)
	var tint:=GREEN if result.won else (SKY if result.first else AMBER)
	var title:String=result.reason
	var value:=stopwatch(result.seconds,true)
	if result.arrived and not result.first:value="%+.2f s"%result.delta
	wash(Rect2(0.,at.y-76.,at.x+488.,155.),false,.7*fade)
	readout_text(at+Vector2(0.,-21.),425.,title,25,Color(INK,fade),bold)
	hud_rule(at,at+Vector2(306.*k,0.),Color(tint,fade),2.5)
	readout_text(at+Vector2(0.,49.),340.,value,41,Color(tint,fade),gauge)
