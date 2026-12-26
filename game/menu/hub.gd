extends Control
const GLASS=preload("res://menu/glass.gdshader")
const SHADE=preload("res://menu/shade.gdshader")
const PREVIEW=preload("res://menu/preview.gd")
const STAGES=preload("res://career/stages.gd")
const ROUTES=preload("res://menu/routes.gd")
const LIVERIES=preload("res://menu/liveries.gd")
const TUNING=preload("res://menu/tuning.gd")
const OPTIONS=preload("res://menu/options.gd")
const EXPLORE=preload("res://menu/explore.gd")
const AMBER=Color("ffbb66")
const INK=Color("f6fbff")
const MUTED=Color("c3d2db")
const SKY=Color("a5e8ff")
const DARK=Color("0c2432")
const FROST=Color(.026,.058,.085,.64)
const SOLID=Color(.022,.052,.083,.72)
const CLEAR=Color(.855,.919,.943,.91)
var field:TextureRect
var film:VideoStreamPlayer
var flight_sound:AudioStreamPlayer
var tap:AudioStreamPlayer
var shade:ColorRect
var screen:Control
var view:SubViewportContainer
var page=""
var buttons={}
var part=0
var preview_id=-1
var regular=SystemFont.new()
var bold=SystemFont.new()
var mono=SystemFont.new()
var pending=-1
var changing=false
var departing=false
var quit_after_load=false
var foreground=true
var tray:Control
var slot_bar:Control
var icons={}
var board
var option_group=0
var legacy_review=false
var using_pad=false
var receipt:Control
var preview_help:Label
var poster=preload("res://menu/poster.jpg")
var hangar=preload("res://menu/hangar.png")

func _ready():
	var args=OS.get_cmdline_user_args()
	for arg in ["--film","--guide","--still","--test-stand","--verify-flight"]:
		if args.has(arg):
			get_tree().change_scene_to_file.call_deferred("res://Bench.tscn")
			return
	if args.has("take"):
		get_tree().change_scene_to_file.call_deferred("res://Flight.tscn")
		return
	get_tree().auto_accept_quit=false
	get_window().min_size=Vector2i(800,450)
	Engine.max_fps=30
	regular.font_names=PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC","SimHei"])
	bold.font_names=regular.font_names
	bold.font_weight=700
	mono.font_names=PackedStringArray(["Bahnschrift","Segoe UI","Arial"])
	mono.font_weight=600
	field=TextureRect.new()
	field.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	field.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	field.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(field)
	field.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	film=VideoStreamPlayer.new()
	film.expand=true
	film.stream=load("res://menu/canyon.ogv")
	film.mouse_filter=Control.MOUSE_FILTER_IGNORE
	film.loop=true
	add_child(film)
	flight_sound=AudioStreamPlayer.new()
	flight_sound.bus="Effects"
	flight_sound.stream=preload("res://sounds/airstream.ogg")
	flight_sound.stream.loop=true
	flight_sound.volume_db=-24
	add_child(flight_sound)
	tap=AudioStreamPlayer.new()
	tap.bus="Effects"
	tap.stream=preload("res://sounds/lock.ogg")
	tap.volume_db=-19
	tap.pitch_scale=1.46
	add_child(tap)
	shade=ColorRect.new()
	shade.material=ShaderMaterial.new()
	shade.material.shader=SHADE
	shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	part=Profile.last_part
	resized.connect(layout)
	legacy_review=args.has("--impact") or args.has("--showcase") or args.has("--hangar-test")
	using_pad=not Input.get_connected_joypads().is_empty()
	var initial=Profile.return_page
	Profile.return_page=""
	show_page(initial if initial in ["routes","bay","explore"] else "home")
	if Profile.isolated and (args.has("--career-test") or args.has("--career-film") or args.has("--career-review")) and not get_tree().root.has_node("Review"):
		var runner=load("res://career/review.gd").new()
		runner.name="Review"
		get_tree().root.add_child.call_deferred(runner)
	elif legacy_review and not get_tree().root.has_node("Review"):
		var runner=load("res://menu/demo.gd").new()
		runner.name="Review"
		get_tree().root.add_child.call_deferred(runner)
		
func layout():
	if not is_instance_valid(screen):return
	var ratio=minf(size.x/1280.,size.y/720.)
	screen.scale=Vector2.ONE*ratio
	screen.position=(size-Vector2(1280,720)*ratio)*.5
	film.size=Vector2(1280,720)*maxf(size.x/1280.,size.y/720.)
	film.position=(size-film.size)*.5

func _notification(what):
	if what==NOTIFICATION_WM_CLOSE_REQUEST and is_inside_tree() and is_instance_valid(film):
		shutdown()
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT or what==NOTIFICATION_APPLICATION_FOCUS_IN:
		if not is_instance_valid(film) or Profile.isolated:return
		foreground=what==NOTIFICATION_APPLICATION_FOCUS_IN
		playback()
		Engine.max_fps=30 if foreground else 8

func playback():
	var use_film=page=="home" or page=="settings" or page=="quit"
	var running=use_film and not Profile.still and foreground
	if running:
		if not film.is_playing():film.play()
		film.paused=false
		if not flight_sound.playing:flight_sound.play()
	else:
		if film.is_playing():film.paused=true
		flight_sound.stop()
	film.visible=use_film and film.is_playing()
	field.texture=poster if use_film else hangar
	if page=="explore" and is_instance_valid(board) and board.selected>=0:
		field.texture=board.photos[board.selected]
	shade.material.set_shader_parameter("strength",.97 if page in ["home","explore"] else 1.32)

func box(parent:Control,node:Control,x,y,w,h):
	parent.add_child(node)
	node.position=Vector2(x,y)
	node.size=Vector2(w,h)
	node.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return node

func label(parent,x,y,w,h,txt,pt=18,col=INK,font=null,align=HORIZONTAL_ALIGNMENT_LEFT):
	var t=Label.new()
	t.text=txt
	t.add_theme_font_override("font",regular if not font else font)
	t.add_theme_font_size_override("font_size",pt)
	t.add_theme_color_override("font_color",col)
	t.horizontal_alignment=align
	t.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	if page in ["home","explore"] and col!=DARK:
		t.add_theme_color_override("font_shadow_color",Color(.015,.025,.04,.27))
		t.add_theme_constant_override("shadow_offset_x",0)
		t.add_theme_constant_override("shadow_offset_y",1)
		t.add_theme_constant_override("shadow_outline_size",1)
	t.clip_text=true
	return box(parent,t,x,y,w,h)

func icon(parent,id,x,y,w,h,col=INK):
	var tex=TextureRect.new()
	if not icons.has(id):icons[id]=load("res://menu/icons/%s.svg"%id)
	tex.texture=icons[id]
	tex.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.modulate=col
	return box(parent,tex,x,y,w,h)

func line(parent,x,y,w,h,color):
	var n=ColorRect.new()
	n.color=color
	return box(parent,n,x,y,w,h)

func glass(parent,x,y,w,h,r=24,tint=FROST):
	var pane=ColorRect.new()
	var mat=ShaderMaterial.new()
	mat.shader=GLASS
	mat.set_shader_parameter("span",Vector2(w,h))
	mat.set_shader_parameter("radius",float(r))
	mat.set_shader_parameter("hover",0.)
	mat.set_shader_parameter("edge_strength",1.)
	if page=="home":
		tint=Color(.879,.945,.965,.79) if tint==CLEAR else Color(.016,.05,.077,.36)
		mat.set_shader_parameter("frost",2.35)
		mat.set_shader_parameter("shine",.25)
		mat.set_shader_parameter("edge_strength",.83)
	mat.set_shader_parameter("tint",tint)
	pane.material=mat
	return box(parent,pane,x,y,w,h)

func hot(b,over):
	if not is_instance_valid(b) or not b.is_inside_tree() or b.disabled:return
	var mat=b.get_child(0).material
	var high=over or b.has_focus() or b.is_hovered()
	var prev=b.get_meta("glow") if b.has_meta("glow") else null
	if prev and prev.is_valid():prev.kill()
	var glow=b.create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	b.set_meta("glow",glow)
	glow.tween_property(mat,"shader_parameter/hover",1. if high else 0.,.12)
	glow.tween_property(mat,"shader_parameter/edge_strength",2. if high else 1.,.12)
	b.get_node("FocusRing").visible=b.has_focus()

func key_button(parent,id,x,y,w,h,title,glyph="",active=false,pt=19,help="",radius=20):
	var b=Button.new()
	b.name="Key_"+id
	b.accessibility_name=help if title=="" else title
	b.tooltip_text=help
	for state in ["normal","hover","pressed","disabled","focus","hover_pressed"]:
		b.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	box(parent,b,x,y,w,h)
	b.mouse_filter=Control.MOUSE_FILTER_STOP
	b.mouse_default_cursor_shape=CURSOR_POINTING_HAND
	b.focus_mode=Control.FOCUS_ALL
	if w>h*1.32:radius=mini(radius,14 if page!="home" else 18)
	var pane=glass(b,0,0,w,h,radius,CLEAR if active else FROST)
	if active:pane.material.set_shader_parameter("shine",.14)
	var ink=DARK if active else INK
	if title=="" and not glyph.is_empty():
		icon(b,glyph,(w-22)*.5,(h-22)*.5,22,22,ink)
	elif not title.is_empty():
		var left=0.
		if not glyph.is_empty():
			icon(b,glyph,21,(h-24)*.5,24,24,ink)
			left=58.
		label(b,left,0,w-left,h,title,pt,ink,bold,HORIZONTAL_ALIGNMENT_CENTER if left==0 else HORIZONTAL_ALIGNMENT_LEFT)
	var focus_ring=box(b,Panel.new(),-3,-3,w+6,h+6)
	focus_ring.name="FocusRing"
	var ring=StyleBoxFlat.new()
	ring.draw_center=false
	ring.border_color=SKY
	ring.set_corner_radius_all(radius+3)
	ring.set_border_width_all(1)
	focus_ring.add_theme_stylebox_override("panel",ring)
	focus_ring.hide()
	b.mouse_entered.connect(hot.bind(b,true))
	b.mouse_exited.connect(hot.bind(b,false))
	b.focus_entered.connect(hot.bind(b,true))
	b.focus_exited.connect(hot.bind(b,false))
	b.pressed.connect(act.bind(id))
	buttons[id]=b
	return b

func disable(b):
	b.disabled=true
	b.mouse_default_cursor_shape=CURSOR_ARROW
	b.modulate=Color(1,1,1,.58)

func balance(x,y):
	var bar=glass(screen,x,y,154,46,23)
	var amount=TUNING.credits(Profile.credits)
	if Profile.credits<1000000:
		icon(bar,"cr",18,12,22,22,SKY)
		label(bar,48,0,99,46,amount,18,INK,mono)
	else:
		label(bar,8,0,138,46,amount,16,INK,mono,HORIZONTAL_ALIGNMENT_CENTER)

func title_bar(txt,caption):
	key_button(screen,"back",45,35,52,52,"","back",false,19,"返回",26)
	label(screen,118,32,284,54,txt,31,INK,bold)
	label(screen,278,40,330,38,caption,15,MUTED,mono)

func show_page(which:String,focus=""):
	var current=page
	page=which
	# Release the part overlay before another viewport reuses the aircraft meshes.
	if is_instance_valid(view):
		for mesh in view.highlighted:mesh.material_overlay=null
	if is_instance_valid(screen):
		remove_child(screen)
		screen.queue_free()
	view=null
	board=null
	receipt=null
	preview_help=null
	screen=Control.new()
	add_child(screen)
	screen.size=Vector2(1280,720)
	screen.mouse_filter=Control.MOUSE_FILTER_IGNORE
	layout()
	buttons.clear()
	playback()
	match page:
		"home":home()
		"routes","explore":
			board=ROUTES.new() if page=="routes" else EXPLORE.new()
			box(screen,board,0,0,1280,720)
			board.setup(self)
		"liveries":
			board=LIVERIES.new()
			box(screen,board,0,0,1280,720)
			board.setup(self)
		"bay","look":bay()
		"fleet":fleet()
		"settings":
			if current=="home":option_group=0
			board=OPTIONS.new()
			box(screen,board,0,0,1280,720)
			board.setup(self,option_group)
		"upgrade","buy","quit":confirm_action()
	if focus=="":
		match page:
			"home":focus="fly"
			"routes","explore":focus=board.key_for(board.selected)
			"liveries":focus="paint"+str(board.selected)
			"bay","look":focus="slot"+str(part)
			"fleet":focus="plane"+str(Profile.active)
			"settings":focus=board.initial
			"upgrade","buy","quit":focus="back"
	if buttons.has(focus) and not buttons[focus].disabled:buttons[focus].grab_focus()
	if current!="" and current!=page:
		screen.modulate.a=.28
		create_tween().bind_node(screen).tween_property(screen,"modulate:a",1.,.17).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

var playhead:ColorRect
func _process(dt):
	if page=="home" and is_instance_valid(playhead):
		var length:float=film.get_stream_length()
		playhead.size.x=88.*clampf(film.stream_position/(length if length>0. else 26.4),0.,1.)
	if is_instance_valid(preview_help):
		preview_help.visible=not is_instance_valid(receipt)
		preview_help.text="右摇杆旋转" if using_pad else "拖动旋转    /    滚轮缩放"
	if using_pad and is_instance_valid(view):
		var pads=Input.get_connected_joypads()
		if pads.is_empty():return
		var axis=Vector2(Input.get_joy_axis(pads[0],JOY_AXIS_RIGHT_X),Input.get_joy_axis(pads[0],JOY_AXIS_RIGHT_Y))
		if axis.length()>.22:
			view.auto_turn=false
			view.yaw+=axis.x*dt*2.
			view.pitch=clampf(view.pitch+axis.y*dt*1.5,-1.32,1.53)
			view.refresh()

func home():
	var f=Profile.catalog[Profile.active]
	var route=-1 if legacy_review else Profile.selected
	var heading="裂谷穿行"
	var caption="01    /    C A N Y O N    R U N"
	if route==9:
		heading="无限接力"
		var best=Profile.record_for(9).distance
		caption="跨区飞行    /    最远  %.2f km"%(best*.001) if best>0 else "跨区飞行    /    挑战最远航程"
	elif route>=0:
		var stage=STAGES.get_stage(route)
		heading=stage.name
		caption="%02d   /   09      %s     ·     %.2f km     ·     %d 道航门"%[route+1,stage.area,stage.length*.001,stage.gate_count]
	# A single baseline for the header, the primary action and the playback strip.
	icon(screen,"wings",55,40,53,43)
	line(screen,126,49,1,25,Color(1,1,1,.48))
	label(screen,147,35,83,51,f.id,20,SKY,mono)
	label(screen,223,34,136,52,f.name,23,INK,bold)
	balance(958,38)
	key_button(screen,"sound",1124,38,46,46,"","mute" if Profile.muted else "volume",false,19,"开启声音" if Profile.muted else "静音",23)
	key_button(screen,"settings",1182,38,46,46,"","gear",false,19,"系统设置",23)
	line(screen,58,491,27,2,SKY)
	label(screen,99,475,664,34,caption,16,INK)
	label(screen,52,506,720,75,heading,53,INK,bold)
	if not legacy_review:home_progress(route)
	if Profile.result>0:
		var payout=glass(screen,634,38,310,46,23)
		icon(payout,"check",21,13,22,22,SKY)
		label(payout,60,0,237,48,"航线完成     + "+Profile.format_cr(Profile.result)+" CR",17,INK,bold)
	var go=key_button(screen,"fly",56,601,211,64,"开始飞行","launch",true,20,"",22)
	icon(go,"arrow",163,20,24,24,DARK)
	for j in 5:
		var id=["routes","explore","bay","fleet","bench"][j]
		key_button(screen,id,279+j*158,601,146,64,["选择航线","自由飞行","战机配置","战机机库","动力试车"][j],["route","jet","tune","hangar","0"][j],false,17,"",22)
	key_button(screen,"motion",1182,610,46,46,"","play" if Profile.still else "pause",false,19,"播放背景" if Profile.still else "暂停背景",23)
	line(screen,1074,632,88,2,Color(1,1,1,.33))
	playhead=line(screen,1074,632,1,2,INK)

func home_progress(route:int):
	var pending_id=0
	while pending_id<9 and (Profile.record_for(pending_id).mask&1)!=0:pending_id+=1
	var leg=""
	if pending_id<9:
		if pending_id==route and route<8:
			leg="通关解锁    ·    %02d  %s"%[route+2,STAGES.get_stage(route+1).name]
		elif pending_id==route:
			leg="最终航线    ·    抵达终点完成生涯"
		else:
			leg="下一航线    ·    %02d  %s"%[pending_id+1,STAGES.get_stage(pending_id).name]
	elif Profile.stars()<27:
		leg="生涯通关    ·    勋章  %d / 27"%Profile.stars()
	else:
		leg="生涯全勋章    ·    27 / 27"
	var panel=glass(screen,826,476,401,102,23)
	panel.material.set_shader_parameter("tint",Color(.015,.043,.072,.63))
	icon(panel,"route",23,19,21,21,SKY)
	icon(panel,"medal",23,62,21,21,AMBER)
	label(panel,58,8,325,42,leg,17,INK,bold)
	label(panel,58,50,326,43,TUNING.goal(),16,INK)

func bay():
	var i=preview_id if page=="look" else Profile.active
	var f=Profile.catalog[i]
	if page=="look":title_bar("战机预览","P R E V I E W")
	else:title_bar("战机配置","L O A D O U T")
	balance(870,38)
	key_button(screen,"fleet",1038,37,196,49,"返回机库" if page=="look" else "切换战机","hangar",false,17,"",24)
	label(screen,295,131,580,30,f.call+"     /     "+f.type,15,MUTED,mono)
	label(screen,292,158,563,64,f.id+"   "+f.name,41,INK,bold)
	view=PREVIEW.new()
	box(screen,view,237,111,670,540)
	view.mouse_filter=Control.MOUSE_FILTER_STOP
	view.setup(i,part)
	key_button(screen,"center",391 if page=="bay" else 497,614,142,48,"复位","orbit",false,16,"复位视角",22)
	if page=="bay":
		var style=Profile.paint[i]
		var colors=key_button(screen,"liveries",547,614,204,48,"","",false,17,"战机涂装",22)
		LIVERIES.sample(self,colors,i,style,20,14,49,20)
		label(colors,82,0,50,48,"涂装",17,INK,bold)
		label(colors,137,0,59,48,Profile.PAINT_NAMES[style],15,SKY,bold)
		colors.accessibility_name="战机涂装，当前"+Profile.PAINT_NAMES[style]
	preview_help=label(screen,274,553,592,42,"",15,INK,regular,HORIZONTAL_ALIGNMENT_CENTER)
	slot_bar=null
	refresh_parts()

func refresh_parts():
	var i=preview_id if page=="look" else Profile.active
	var f=Profile.catalog[i]
	var p=f.parts[part]
	var lv=Profile.levels[i][part]
	var row=Profile.row(i,part)
	var compare=page=="bay" and lv<5
	if is_instance_valid(slot_bar):
		slot_bar.hide()
		tray.hide()
		slot_bar.queue_free()
		tray.queue_free()
	slot_bar=box(screen,Control.new(),0,0,240,720)
	for n in 8:
		var slot_name="吸波涂层" if n==7 else f.parts[n].name
		var b=key_button(slot_bar,"slot"+str(n),45,129+67*n,195,55,slot_name,str(n),n==part,17,"",18)
		label(b,140,0,50,55,"LV."+str(Profile.levels[i][n]),14,DARK if n==part else MUTED,mono)
	tray=glass(screen,908,126,326,536,29,SOLID)
	var name=[f.power+"   ×  2",f.tail,f.sweep,"钛合金框架","全景座舱","相控阵雷达","分区油箱","复合吸波层"][part]
	label(tray,26,14,208,25,p.name+"   /   "+p.titles,14,SKY,bold)
	label(tray,241,12,59,28,"LV."+str(lv),16,INK,mono,HORIZONTAL_ALIGNMENT_RIGHT)
	label(tray,24,41,191,43,name,24,INK,bold)
	for n in 5:line(tray,26+55*n,96,50,4,SKY if n<lv else Color(1,1,1,.18))
	if part==0:icon(tray,"engine",200,42,102,43,SKY)
	else:icon(tray,str(part),251,41,48,44,SKY)
	label(tray,26,113,118,28,"生涯飞行",16,SKY,bold)
	label(tray,144,113,155,28,"当前  →  升级后" if compare else "当前配置",14,MUTED,regular,HORIZONTAL_ALIGNMENT_RIGHT)
	var flight=TUNING.comparison(i,part,compare)
	for n in flight.size():
		var y=146+36*n
		var metric=flight[n]
		if metric[1].is_empty():
			label(tray,26,y,275,32,metric[0],15,MUTED)
		else:
			label(tray,26,y,106,32,metric[0],16,INK)
			label(tray,132,y,168,32,metric[1],17,SKY,mono,HORIZONTAL_ALIGNMENT_RIGHT)
	line(tray,26,228,274,1,Color(1,1,1,.18))
	label(tray,26,236,207,27,"工程参数",15,MUTED,bold)
	for n in 3:
		var stat=row.stats[n]
		var y=266+n*44
		label(tray,26,y,112,25,stat.name,15,INK)
		var val=("%d"%stat.current)+("  →  %d"%stat.next if compare else "")+(" "+stat.unit if stat.unit!="" else "")
		label(tray,137,y,162,25,val,16,INK,mono,HORIZONTAL_ALIGNMENT_RIGHT)
		line(tray,26,y+31,274,3,Color(1,1,1,.17))
		var gain=line(tray,26,y+31,274.*stat.current/stat.max,3,SKY)
		line(tray,26,y+31,274.*stat.current/stat.max,3,MUTED)
		if compare:
			gain.create_tween().tween_property(gain,"size:x",274.*stat.next/stat.max,.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if page=="look":
		var status="本机已拥有" if Profile.owned[i] else Profile.format_cr(f.price)+"  CR"
		icon(tray,"check" if Profile.owned[i] else "lock",27,470,21,21,SKY)
		label(tray,62,453,238,55,status,20,INK,bold)
		return
	var price=int(row.cr)
	var action="升级"+p.name if lv<5 else "已满级"
	if price>Profile.credits:
		action="余额不足"
		label(tray,27,403,272,29,"还差 %s CR"%Profile.format_cr(price-Profile.credits),16,AMBER,bold,HORIZONTAL_ALIGNMENT_CENTER)
	elif lv<5:
		label(tray,27,403,272,29,"升级后余额    "+TUNING.credits(Profile.credits-price),15,MUTED,regular,HORIZONTAL_ALIGNMENT_CENTER)
	var upgrade=key_button(tray,"upgrade",22,446,282,66,action,"up",true,18,"",21)
	if lv<5: label(upgrade,146,0,112,66,Profile.format_cr(price)+" CR",18,DARK,mono,HORIZONTAL_ALIGNMENT_RIGHT)
	if lv==5 or price>Profile.credits:disable(upgrade)
	var linked=buttons.center if upgrade.disabled else upgrade
	for n in 8:
		var slot=buttons["slot"+str(n)]
		slot.focus_neighbor_right=slot.get_path_to(buttons.center if n>=6 else linked)
	upgrade.focus_neighbor_left=upgrade.get_path_to(buttons["slot"+str(part)])
	buttons.center.focus_neighbor_right=buttons.center.get_path_to(buttons.liveries)
	buttons.liveries.focus_neighbor_left=buttons.liveries.get_path_to(buttons.center)
	buttons.liveries.focus_neighbor_right=buttons.liveries.get_path_to(buttons.fleet if upgrade.disabled else upgrade)

func notify_change(text:String):
	if is_instance_valid(receipt):receipt.queue_free()
	receipt=glass(screen,299,554,541,47,22,SOLID)
	icon(receipt,"check",23,13,21,21,SKY)
	label(receipt,55,0,466,47,text,17,INK,bold,HORIZONTAL_ALIGNMENT_CENTER)
	receipt.modulate.a=0.
	var t=receipt.create_tween()
	t.tween_property(receipt,"modulate:a",1.,.14)
	t.tween_interval(2.35)
	t.tween_property(receipt,"modulate:a",0.,.3)
	t.tween_callback(receipt.queue_free)

func fleet():
	title_bar("战机机库","F L E E T")
	balance(1080,38)
	for i in 3:
		var f=Profile.catalog[i]
		var selected=i==Profile.active
		var owned=Profile.owned[i]
		var card=glass(screen,45+402*i,115,385,550,31,Color(.038,.117,.166,.60) if selected else Color(.025,.058,.087,.65))
		label(card,27,21,258,28,f.id+"     /     "+f.call,16,SKY if selected else MUTED,mono)
		label(card,25,54,115,55,f.name,36,INK,bold)
		label(card,135,62,190,41,f.type,16,MUTED)
		icon(card,"check" if owned else "lock",330,26,23,23,SKY if owned else MUTED)
		var jet=TextureRect.new()
		jet.texture=load("res://menu/thumbs/air_%d_%d.webp"%[i,Profile.paint[i]])
		jet.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		jet.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		box(card,jet,0,78,385,209)
		var look=Button.new()
		box(card,look,27,109,329,145)
		look.flat=true
		look.focus_mode=Control.FOCUS_ALL
		look.mouse_filter=Control.MOUSE_FILTER_STOP
		look.mouse_default_cursor_shape=CURSOR_POINTING_HAND
		look.tooltip_text="查看"+f.name+"模型"
		look.accessibility_name=look.tooltip_text
		look.pressed.connect(act.bind("look"+str(i)))
		buttons["look"+str(i)]=look
		icon(card,"full",333,229,17,17,MUTED)
		var tips=["夜隼独有收翼加速，横移与升降变慢","平飞加力速度高，适合直线冲刺","横移灵活，持续加力时间长"]
		label(card,26,255,335,38,tips[i],17,INK,bold)
		line(card,26,301,332,1,Color(1,1,1,.2))
		var values=TUNING.fleet_stats(i)
		for j in 3:
			var x=26+116*j
			label(card,x,312,108,24,["平飞加力","加力时长","横移速度"][j],15,MUTED)
			label(card,x,337,110,29,values[j],19,SKY,mono)
		line(card,26,379,332,1,Color(1,1,1,.2))
		var cond="本机已通关 %d 次"%Profile.runs[i]
		var budget="已应用「%s」涂装"%Profile.PAINT_NAMES[Profile.paint[i]]
		if not owned:
			var prior=Profile.catalog[i-1].name
			cond="驾驶%s通关    %d / %d 次"%[prior,mini(Profile.runs[i-1],f.need),f.need]
			if not Profile.owned[i-1]:cond="先解锁%s，再驾驶它通关 %d 次"%[prior,f.need]
			budget=TUNING.budget(i)
		label(card,26,391,337,29,cond,16,INK)
		label(card,26,423,337,27,budget,15,AMBER if not owned and Profile.credits<f.price else MUTED)
		var title=("当前战机    ·    查看配置" if selected else "切换战机") if owned else "购买      "+Profile.format_cr(f.price)+"  CR"
		var buy=key_button(card,"plane"+str(i),22,469,341,58,title,"",selected or (not owned and Profile.available(i)),17,"",19)
		if not Profile.available(i):disable(buy)

func toggle_fullscreen():
	Profile.fullscreen=get_window().mode!=Window.MODE_FULLSCREEN
	get_window().mode=Window.MODE_FULLSCREEN if Profile.fullscreen else Window.MODE_WINDOWED

func confirm_action():
	if page!="quit":
		confirm_spending()
		return
	var card=glass(screen,374,199,532,320,32,SOLID)
	label(card,38,39,451,54,"退出游戏",32,INK,bold)
	label(card,40,107,452,50,"下次进入时将保留当前进度。",19,MUTED)
	key_button(card,"back",35,212,185,67,"取消","",false,18)
	key_button(card,"accept",235,212,261,67,"退出","",true,18)

func confirm_spending():
	var buying=page=="buy"
	var i=pending if buying else Profile.active
	var f=Profile.catalog[i]
	var price=int(f.price if buying else Profile.row(i,part).cr)
	var left=Profile.credits-price
	var card=glass(screen,343,158,594,404,32,SOLID)
	var title="购买"+f.name if buying else "升级"+f.parts[part].name
	var level=Profile.levels[i][part]
	label(card,34,23,264,53,title,31,INK,bold)
	var mark=f.id if buying else "%s   /   LV.%d  →  LV.%d"%[f.name,level,level+1]
	label(card,290,28,267,44,mark,18,SKY,bold,HORIZONTAL_ALIGNMENT_RIGHT)
	var amounts=[Profile.credits,price,left]
	for j in 3:
		var x=36+183*j
		label(card,x,95,160,28,["现有余额","本次花费","购买后余额" if buying else "升级后余额"][j],15,MUTED)
		label(card,x,123,165,37,TUNING.credits(amounts[j]),19 if amounts[j]>=1000000 else 21,SKY if j==2 else INK,mono)
	line(card,36,179,522,1,Color(1,1,1,.21))
	if buying:
		var mod=TUNING.first_mod(i)
		var funds="可立即升级" if left>=mod.cost else "还差 %s CR"%Profile.format_cr(mod.cost-left)
		label(card,36,198,525,34,"首改最低 %s CR（%s）    ·    %s"%[Profile.format_cr(mod.cost),mod.name,funds],18,SKY,bold)
		label(card,36,246,525,34,"新机部件从 1 级开始，原战机的改装和涂装保留。",17,INK)
	else:
		var changes=TUNING.comparison(i,part,true)
		for n in changes.size():
			var metric=changes[n]
			var y=196+47*n
			if metric[1].is_empty():
				label(card,36,y,523,38,metric[0],17,MUTED)
			else:
				label(card,36,y,244,38,metric[0],18,INK)
				label(card,278,y,280,38,metric[1],21,SKY,mono,HORIZONTAL_ALIGNMENT_RIGHT)
	key_button(card,"back",35,309,214,62,"取消","",false,18)
	key_button(card,"accept",263,309,295,62,"购买并切换" if buying else "确认升级","",true,18)

func shutdown():
	if departing:
		quit_after_load=true
		return
	if changing:return
	ScoreAudio.stop_all()
	changing=true
	film.stop()
	for source in [tap,flight_sound]:
		source.stop()
		source.stream=null
	var until=Time.get_ticks_msec()+280
	while Time.get_ticks_msec()<until:
		OS.delay_msec(8)
		await get_tree().process_frame
	get_tree().quit()

func navigate(target):
	changing=true
	film.stop()
	tap.stop()
	flight_sound.stop()
	Profile.result=0
	Profile.manual=target=="Flight"
	if Profile.manual and Profile.stage_id>=0:target="Career"
	var scene_path="res://"+target+".tscn"
	if target not in ["Career","FreeFlight"]:
		get_tree().change_scene_to_file.call_deferred(scene_path)
		return
	departing=true
	var roam=target=="FreeFlight"
	var curtain=preload("res://career/departure.gd").new()
	curtain.present(STAGES.get_stage(Profile.free_variant if roam else Profile.stage_id),roam)
	await get_tree().process_frame
	await curtain.warm()
	await get_tree().process_frame
	var packed=load(scene_path)
	departing=false
	if quit_after_load:
		curtain.depart()
		changing=false
		shutdown()
		return
	if not packed or get_tree().change_scene_to_packed(packed)!=OK:
		changing=false
		curtain.depart()
		playback()
		push_error("Flight scene unavailable: "+scene_path)


func act(id:String):
	if changing:return
	tap.play()
	if page=="settings" and id not in ["back","quit"]:
		board.select_option(id)
		return
	if page=="explore":
		if id.begins_with("variant"):
			buttons[id].grab_focus()
			board.preview(id.right(1).to_int())
			return
		if id=="launch":
			Profile.free_variant=board.selected
			Profile.persist()
			navigate("FreeFlight")
			return
	if page=="liveries" and id.begins_with("paint"):
		buttons[id].grab_focus()
		board.preview(id.right(1).to_int())
		return
	if page=="routes" and (id.begins_with("stage") or id in ["relay","classic"]):
		var route=9 if id=="relay" else (-1 if id=="classic" else id.trim_prefix("stage").to_int())
		buttons[id].grab_focus()
		board.preview(route)
		if Profile.unlocked(route) and Profile.selected!=route:Profile.choose_stage(route)
		return
	if id.begins_with("slot"):
		part=id.right(1).to_int()
		if page=="bay":Profile.last_part=part
		view.highlight(part)
		view.refresh()
		refresh_parts()
		buttons[id].grab_focus()
		return
	if id.begins_with("look"):
		preview_id=id.right(1).to_int()
		show_page("look")
		return
	if id.begins_with("plane"):
		pending=id.right(1).to_int()
		if Profile.owned[pending]:
			var changed=Profile.active!=pending
			Profile.select(pending)
			show_page("bay")
			if changed:notify_change("当前战机    /    "+Profile.catalog[pending].name)
		elif Profile.available(pending):show_page("buy","back")
		return
	match id:
		"back":
			match page:
				"liveries":show_page("bay","liveries")
				"upgrade":show_page("bay","upgrade")
				"look":
					part=Profile.last_part
					show_page("fleet","look"+str(preview_id))
				"buy":show_page("fleet","plane"+str(pending))
				"quit":show_page("settings","quit")
				"home":show_page("quit","back")
				_:show_page("home",page)
		"fly":
			var route=board.selected if page=="routes" else Profile.selected
			if legacy_review:Profile.stage_id=-1
			elif not Profile.choose_stage(route):return
			navigate("Flight")
		"bench":navigate("Bench")
		"motion","sound","full":
			if id=="motion":Profile.still=not Profile.still
			if id=="sound":
				Profile.muted=not Profile.muted
				Profile.apply_audio()
			if id=="full":toggle_fullscreen()
			Profile.persist()
			if id!="full":show_page(page,id)
		"center":view.reset_view()
		"equip":board.equip()
		"fleet":
			part=Profile.last_part
			show_page("fleet")
		"accept":
			match page:
				"upgrade":
					var gear=Profile.catalog[Profile.active].parts[part]
					var delta=TUNING.comparison(Profile.active,part,true)[0]
					var ok=Profile.upgrade(Profile.active,part)
					show_page("bay","slot"+str(part))
					if ok:
						notify_change("%s   LV.%d      /      %s   %s"%[gear.name,Profile.levels[Profile.active][part],delta[0],delta[1]])
				"buy":
					var bought=Profile.select(pending)
					show_page("bay")
					if bought:notify_change("已解锁并切换至    "+Profile.catalog[pending].name)
				"quit":shutdown()
		_:show_page(id)

func _input(e):
	if changing:return
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value)>.25):using_pad=true
	elif e is InputEventKey or e is InputEventMouseButton:using_pad=false
	if e.is_action_pressed("ui_cancel") or (e is InputEventJoypadButton and e.pressed and e.button_index==JOY_BUTTON_B):
		get_viewport().set_input_as_handled()
		act("back")
		return
	if page=="settings":
		if e is InputEventKey and e.pressed and not e.echo and e.keycode in [KEY_Q,KEY_E]:
			get_viewport().set_input_as_handled()
			board.cycle(-1 if e.keycode==KEY_Q else 1)
			return
		if e is InputEventJoypadButton and e.pressed and e.button_index in [JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER]:
			get_viewport().set_input_as_handled()
			board.cycle(-1 if e.button_index==JOY_BUTTON_LEFT_SHOULDER else 1)
			return
	var pad_accept=e is InputEventJoypadButton and e.button_index==JOY_BUTTON_A
	if pad_accept and not e.pressed:
		get_viewport().set_input_as_handled()
		return
	var accept=pad_accept or e.is_action_pressed("ui_accept")
	if page in ["routes","explore"] and accept:
		if get_viewport().gui_get_focus_owner()!=buttons.back:
			get_viewport().set_input_as_handled()
			if page=="explore":act("launch")
			elif not buttons.fly.disabled:act("fly")
			return
	if page=="liveries" and accept:
		if get_viewport().gui_get_focus_owner() in board.rows:
			get_viewport().set_input_as_handled()
			if not buttons.equip.disabled:buttons.equip.grab_focus()
			return
	if pad_accept:
		var focused=get_viewport().gui_get_focus_owner()
		get_viewport().set_input_as_handled()
		if focused is Button and not focused.disabled:focused.pressed.emit()
		return
	if page=="bay" and ((e is InputEventJoypadButton and e.pressed and e.button_index==JOY_BUTTON_Y) or (e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_L)):
		get_viewport().set_input_as_handled()
		act("liveries")
		return
	if e is InputEventKey and e.pressed and not e.echo:
		if page=="liveries" and e.keycode>=KEY_1 and e.keycode<=KEY_5:
			get_viewport().set_input_as_handled()
			act("paint"+str(e.keycode-KEY_1))
		if page in ["routes","explore"] and e.keycode>=KEY_1 and e.keycode<=KEY_9:
			get_viewport().set_input_as_handled()
			act(board.key_for(e.keycode-KEY_1))

func _unhandled_key_input(e):
	if not e.pressed or e.echo or changing:return
	match e.keycode:
		KEY_ESCAPE:act("back")
		KEY_ENTER,KEY_KP_ENTER:
			if page=="home":act("fly")
		KEY_F11:act("full")
		KEY_LEFT,KEY_RIGHT:
			if page in ["look","bay"]:act("slot"+str(posmod(part+(1 if e.keycode==KEY_RIGHT else -1),8)))
	if page in ["look","bay"] and e.keycode>=KEY_1 and e.keycode<=KEY_8:act("slot"+str(e.keycode-KEY_1))

