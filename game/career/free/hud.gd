extends "res://career/instruments.gd"
# Compass and target bracket share the in-flight type, scale and contrast.
# A bearing is always relative to the aircraft, even with a reverse camera.
func _compass(p,run):
	if game.airfield.guidance:return # ILS takes over navigation.
	var mid:=size.x*.5
	var hdg:=fposmod(rad_to_deg(p.yaw),360.)
	if not immersive and game.viewmode!=4:
		# Major lines every 30 degrees. Only the central heading is numeric.
		for tick in range(floori(hdg/5.)-8,floori(hdg/5.)+10):
			var x:float=(tick*5.-hdg)*3.4
			if absf(x)>143. or absf(x)<35.:continue
			var major:=tick%6==0
			var ink:=Color(SKY,1.-smoothstep(108.,150.,absf(x)))
			hud_rule(Vector2(mid+x,27.),Vector2(mid+x,37. if major else 32.),ink,1.5 if major else 1.)
			if tick%18==0:
				readout_text(Vector2(mid+x-14.,52.),28.,"NESW"[posmod(tick,72)/18],14,ink,gauge,HORIZONTAL_ALIGNMENT_CENTER)
		readout_text(Vector2(mid-35.,41.),70.,"%03d°"%(roundi(hdg)%360),20,PHOSPHOR,gauge,HORIZONTAL_ALIGNMENT_CENTER)
	if game.operation or run.target<0:return
	# In the helmet, the course and distance are on the PCD. Avoid putting
	# arcade labels over the real estate of the visor or the map reader.
	if game.viewmode==4 and is_instance_valid(game.deck) and game.deck.mode==0:return
	var mark:Dictionary=run.marks[run.target]
	var delta:Vector3=mark.pos-p.actual
	var turn:=wrapf(atan2(delta.x,-delta.z)-p.yaw,-PI,PI)
	var tint:=SKY if (run.surveyed & (1<<run.target))!=0 else AMBER
	var dist:=delta.length()
	var label:String=mark.title+"    "+("%.2f km"%(dist*.001) if dist>=1e3 else "%d m"%roundi(dist))
	if absf(turn)>.18:label=("←  " if turn<0. else "→  ")+label
	var y:=26. if immersive or game.viewmode==4 else 54.
	if not immersive and game.viewmode!=4:
		var index:=Vector2(mid+clampf(rad_to_deg(turn)*3.4,-143.,143.),17.)
		for side in [-1.,1.]:hud_rule(index+Vector2(side*4.,0.),index+Vector2.DOWN*4.,tint)
	if not immersive or Profile.guides>0:hud_note(label,y,tint,15)

func _route(p,stage:Dictionary,run):
	if flight_compact:
		_compass(p,run)
		if Profile.touch_ui and not game.operation and not game.expedition and not immersive:
			begin_readouts()
			readout_text(Vector2(28.,42.),240.,stage.area,17,INK,bold)
			readout_text(Vector2(28.,67.),256.,"地标   %d / 3    + %d CR"%[run.count_marks(),run.paid],15,SKY)
			end_readouts()
		return
	draw_style_box(panel,Rect2(24,21,248,77))
	_text(41,50,200,stage.area,20,INK,bold)
	_text(41,82,200,("自由飞行" if not game.operation else preload("res://operations/catalog.gd").TITLES[Profile.operation])+"    /    %.2f km"%(run.traveled*.001),15,MUTED)
	var x:=size.x-315.
	draw_style_box(panel,Rect2(x,21,232,77))
	if game.operation:
		_text(x+17,49,132,"任务积分",16,INK,bold)
		_text(x+99,49,116,str(game.operation.score),18,SKY,gauge,HORIZONTAL_ALIGNMENT_RIGHT)
		_text(x+17,81,178,"完成奖励",14,MUTED)
		_text(x+94,82,121,"+ %d CR"%Profile.logbook.bounty(Profile.operation),18,AMBER,gauge,HORIZONTAL_ALIGNMENT_RIGHT)
	else:
		_text(x+17,49,132,"航线地标",16,INK,bold)
		_text(x+139,49,76,"%d / 3"%run.count_marks(),17,SKY,gauge,HORIZONTAL_ALIGNMENT_RIGHT)
		_text(x+17,81,178,"本次发现",14,MUTED)
		_text(x+94,82,121,"+ %d CR"%run.paid,18,AMBER,gauge,HORIZONTAL_ALIGNMENT_RIGHT)
	var mid:=size.x*.5
	var heading:=fposmod(rad_to_deg(p.yaw),360.)
	draw_style_box(chip,Rect2(mid-193.,21.,386.,48.))
	for tick in range(floori(heading/10.)-7,floori(heading/10.)+9):
		var offset:float=2.48*(tick*10.-heading)
		if absf(offset)>179. or absf(offset)<46.:continue
		var h:float=8. if tick%3==0 else 5.
		draw_line(Vector2(mid+offset,28.),Vector2(mid+offset,28.+h),MUTED,1.5,true)
		var value:=posmod(tick*10,360)
		if tick%3==0:
			var label:String={0:"N",90:"E",180:"S",270:"W"}.get(value,str(value))
			_text(mid+offset-17.,56.,34.,label,14,INK,gauge,HORIZONTAL_ALIGNMENT_CENTER)
	_text(mid-49.,53.,98.,"%03d°"%(roundi(heading)%360),24,SKY,gauge,HORIZONTAL_ALIGNMENT_CENTER)
	if run.target>=0 and not game.operation and not game.airfield.guidance:
		var mark:Dictionary=run.marks[run.target]
		var delta:Vector3=mark.pos-p.actual
		var turn:float=wrapf(atan2(delta.x,-delta.z)-p.yaw,-PI,PI)
		var side:float=signf(turn)
		var playhead:float=mid+clampf(rad_to_deg(turn)*2.48,-179.,179.)
		if absf(turn)>.13:
			draw_colored_polygon(PackedVector2Array([Vector2(playhead,67.),Vector2(playhead-5.,61.),Vector2(playhead+5.,61.)]),AMBER)
		var axis:String="" if absf(turn)<.23 else ("偏右  " if side>0 else "偏左  ")
		var acquired:bool=(run.surveyed & (1<<run.target))!=0
		var dist:float=delta.length()
		var distance:String="%.2f km"%(dist*.001) if dist>=1e3 else "%d m"%roundi(dist)
		var desc:String=axis+mark.title+"    "+distance
		_message(desc,79.,SKY if acquired else AMBER,15,.96)

func _gate(p):
	var run=game.run
	if run.target<0 or Profile.guides==0 or game.operation or game.airfield.guidance:return
	var mark:Dictionary=run.marks[run.target]
	var eye=game.cam
	var helmet:bool=game.viewmode==4 and is_instance_valid(game.deck) and game.deck.mode==0
	if helmet and (game.deck.inspecting or game.deck.sensor_mode!=0):return
	var at:Vector3=mark.pos
	if eye.is_position_behind(at):return
	var point:Vector2=eye.unproject_position(at)
	var edge:=size.y*(.668 if game.viewmode==4 else .79)
	if not Rect2(52,145,size.x-104,edge-145).has_point(point):return
	var scale_:float=1. if Profile.guides==1 else 1.4
	var tint:=SKY if (run.surveyed & (1<<run.target))!=0 else AMBER
	if helmet:
		tint=Color("80f2ac")
		scale_*=.72
	var radius:float=clampf(10.+1640./maxf(20.,p.actual.distance_to(at)),10.,23.)*scale_
	for i in 4:
		var dir:=Vector2.RIGHT.rotated(i*PI*.5)
		var a:=point+dir*radius
		for sign_ in [-1.,1.]:
			var b:=point+dir.rotated(sign_*PI*.25)*radius*.74
			_stroke(a,b,tint,.93,1.7)
	draw_circle(point,2.3,tint,true,-1,true)
	var diff:float=at.y-p.actual.y
	if absf(diff)>150. and not helmet:
		var hint:String=("↑ " if diff>0. else "↓ ")+"%d m"%roundi(absf(diff))
		var label:=guidance_label(point+Vector2(radius+61.,6.),56.)-Vector2(56.,0.)
		if not label.is_finite():return
		L10n.outline(self,regular,label,hint,HORIZONTAL_ALIGNMENT_LEFT,112,15,4,SHADOW)
		L10n.draw(self,regular,label,hint,HORIZONTAL_ALIGNMENT_LEFT,112,15,tint)

func _prompts(p,_stage:Dictionary,run,height:float):
	var y:float=prompt_y()
	var pad:bool=Profile.pad_hint
	var up:String=game.flight_input.rotate_hint()
	if game.airfield.guidance or game.airfield.waiting_exit:return
	if p.computer.pullup>0.:
		_message("地形保护   ↑   自动拉起",y,AMBER,18)
	elif p.stalling:
		_message("失速    ·    放低机头，恢复油门",y,WARN,18)
	elif run.warning_ground or height<8.:
		_message("地形接近    "+up+"  紧急拉起",y,WARN,18)
	elif p.airspace.warning:
		_message(_airspace_prompt(p),y,AMBER,17)
	elif game.operation:return
	elif run.notice_age<2.35:
		_message(run.notice,y,SKY)
	elif immersive:return
	elif game.viewmode!=4 and p.clock<(2.2 if compact else 7.):
		var axes:String="LB 切换驾驶    RB 切地标" if pad else game.flight_input.hint(p.computer.enabled)
		_message(axes,y,INK)
	elif not compact and p.throttle_trim>=0.:
		_message("手动油门  %d%%    T   自动巡航"%roundi(p.throttle_trim*100.),y,INK)
	elif not compact and p.clock<14. and game.viewmode==0:
		_message("进近返航    ·    更多 · 呼叫" if Profile.touch_hint else ("X    座舱视角" if pad else "I   进近返航    ·    J   侦听呼叫    ·    Esc   查看操作"),y,MUTED)
	elif run.count_marks()==3 and run.target<0 and p.clock-run.last_ping<6.:
		_message("已集齐 3 个航线地标",y,AMBER)
