extends Control
const GLASS=preload("res://menu/glass.gdshader")
const SHADE=preload("res://menu/shade.gdshader")
const HangarAudio=preload("res://menu/hangar_audio.gd")
const MenuAudio=preload("res://menu/menu_audio.gd")
const STAGES=preload("res://career/stages.gd")
const ROUTES=preload("res://menu/routes.gd")
const LIVERIES=preload("res://menu/liveries.gd")
const SkillBadge=preload("res://systems/skill_badge.gd")
const SOFTWARE=preload("res://menu/software.gd")
const Systems=preload("res://systems/avionics.gd")
const Instruments=preload("res://career/instrument_style.gd")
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
var previous_view:TextureRect
var dissolve:Tween
var terrain_id := -1
var film:VideoStreamPlayer
var hangar_audio:HangarAudio
var menu_audio:MenuAudio
var shade:ColorRect
var screen:Control
var view:TextureRect
var models=preload("res://menu/hangar/aircraft_pool.gd").new(self)
var pending_bay:=""
var bay_meter:ColorRect
var transfer
var transferring:bool:
	get:return is_instance_valid(transfer) and transfer.waiting
var _handoff:=false
var bench=preload("res://menu/hangar/bench_controls.gd").new(self)
var page=""
var buttons={}
var part=0
var software:=false
var module:=0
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
var details_open := false
var details_caption:Label
var tray_motion:Tween
# These small glyphs appear together on the first visit to the logbook.
# Resolve them with the menu instead of issuing file reads on the click.
var icons={
	"back":preload("res://menu/icons/back.svg"),"arrow":preload("res://menu/icons/arrow.svg"),
	"launch":preload("res://menu/icons/launch.svg"),"shield":preload("res://menu/icons/shield.svg"),
	"check":preload("res://menu/icons/check.svg"),"cross":preload("res://menu/icons/cross.svg"),
	"tune":preload("res://menu/icons/tune.svg"),"wings":preload("res://menu/icons/wings.svg")
}
const Prefetch=preload("res://menu/prefetch.gd")
var prefetch:Prefetch
var board
var option_group=0
var legacy_review=false
var using_pad=false
var pointer_nav:=false
var pad_nav:=preload("res://systems/pad_navigation.gd").new()
var pad_legend:Label
var pad_shortcuts:Label
static var _last_campaign:=-1
var _last_focus:Control
var _quit_home_focus:=""
var empty_style:=StyleBoxEmpty.new()
var focus_styles:Dictionary={}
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
	Profile.activity_changed.connect(_menu_activity)
	foreground=not Profile.interrupted
	menu_cap()
	regular.font_names=PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","PingFang SC","Noto Sans CJK SC","SimHei"])
	for face in [regular,bold,mono]:face.fallbacks=[preload("res://brand/NotoSansSC-Falcon.ttf")]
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
	previous_view=TextureRect.new()
	previous_view.expand_mode=field.expand_mode
	previous_view.stretch_mode=field.stretch_mode
	previous_view.mouse_filter=Control.MOUSE_FILTER_IGNORE
	field.add_child(previous_view)
	previous_view.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	film=VideoStreamPlayer.new()
	film.expand=true
	film.stream=load("res://menu/canyon.ogv")
	film.mouse_filter=Control.MOUSE_FILTER_IGNORE
	film.loop=true
	add_child(film)
	hangar_audio=HangarAudio.new()
	add_child(hangar_audio)
	menu_audio=MenuAudio.new(hangar_audio)
	add_child(menu_audio)
	shade=ColorRect.new()
	shade.material=ShaderMaterial.new()
	shade.material.shader=SHADE
	shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	transfer=preload("res://menu/transfer.gd").new()
	transfer.hub=self
	add_child(transfer)
	part=Profile.last_part
	prefetch=Prefetch.new()
	# A scene can be replaced while a resource is still being read.
	RenderQuality.add_child(prefetch)
	tree_exiting.connect(prefetch.release)
	resized.connect(layout)
	legacy_review=args.has("--impact") or args.has("--showcase") or args.has("--hangar-test")
	using_pad=Profile.pad_hint
	pad_nav.lock_current()
	get_viewport().gui_focus_changed.connect(_remember_focus)
	Profile.input_source.changed.connect(_source_changed)
	var initial=Profile.return_page
	Profile.return_page=""
	if initial=="bay" and DisplayServer.get_name()!="headless" and not legacy_review:
		show_page("home")
		_bay_requested("bay")
	else:show_page(initial if initial in ["routes","bay","explore","pilot","operations"] else "home")
	prefetch.prepare.call_deferred()
	Updates.changed.connect(_refresh_release)
	Updates.notification.connect(_notify_release)
	Updates.menu_ready.call_deferred()
	if Profile.isolated and (args.has("--career-test") or args.has("--career-film") or args.has("--career-review")) and not get_tree().root.has_node("Review"):
		var runner=load("res://career/review.gd").new()
		runner.name="Review"
		get_tree().root.add_child.call_deferred(runner)
	elif legacy_review and not get_tree().root.has_node("Review"):
		var runner=load("res://menu/demo.gd").new()
		runner.name="Review"
		get_tree().root.add_child.call_deferred(runner)
		
var _last_safe:Rect2

func layout():
	if not is_instance_valid(screen):return
	if bench and bench.device=="mouse":bench.cancel()
	var safe:=Profile.Layout.safe(size)
	_last_safe=safe
	var ratio=minf(safe.size.x/1280.,safe.size.y/720.)
	screen.scale=Vector2.ONE*ratio
	screen.position=safe.get_center()-Vector2(640,360)*ratio
	transfer.scale=screen.scale
	transfer.position=screen.position
	if ratio>0.:shade.material.set_shader_parameter("frame_scale",size/(Vector2(1280,720)*ratio))
	if is_instance_valid(view) and view.get_parent()==self:
		view.scale=screen.scale
		view.position=screen.position
	if page=="touch_layout" and is_instance_valid(board):board.reflow()
	film.size=Vector2(1280,720)*maxf(size.x/1280.,size.y/720.)
	film.position=(size-film.size)*.5

func _notification(what):
	if what==NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready():act("back")
	if what==NOTIFICATION_WM_MOUSE_EXIT and bench:
		if bench.device=="mouse":bench.cancel()
		if is_instance_valid(view):view.end_drag()
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT,NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED] and bench:
		bench.cancel()
		if is_instance_valid(view):view.lose_focus()
	if what==NOTIFICATION_WM_CLOSE_REQUEST and is_inside_tree() and is_instance_valid(film):
		shutdown()

func _menu_activity(active:bool):
	if not is_instance_valid(film):return
	foreground=active
	if active:pad_nav.lock_current()
	elif bench:bench.cancel()
	playback()
	menu_cap()

func menu_cap():
	# The 30 fps backdrop has its own playback clock. Keep input and UI
	# presentation on the player's frame budget, including during loading.
	var cap:int=RenderQuality.frame_limit()
	if page in ["bay","look","liveries","workshop"] or Profile.touch_ui:cap=mini(60,cap)
	Engine.max_fps=cap if foreground else 8

func playback():
	menu_cap()
	var use_film=page=="home" or page=="settings" or page=="quit"
	var running=use_film and not Profile.still and foreground
	if running:
		if not film.is_playing():film.play()
		film.paused=false
	else:
		if film.is_playing():film.paused=true
	film.visible=use_film and film.is_playing()
	# Losing focus must not replace the currently selected airspace.
	if terrain_id<0:field.texture=poster if use_film else hangar
	shade.material.set_shader_parameter("home",page=="home")
	shade.material.set_shader_parameter("free_flight",page=="explore")
	shade.material.set_shader_parameter("missions",page=="operations")
	shade.material.set_shader_parameter("strength",1.32)

func flight_photo(id:int)->Texture2D:
	var path="res://menu/thumbs/route_%d.jpg"%id
	if ResourceLoader.exists(path):return load(path)
	if FileAccess.file_exists(path):
		var raw=Image.load_from_file(path)
		if raw and not raw.is_empty():return ImageTexture.create_from_image(raw)
	return poster

# Both flight selectors share one large preview. Release the previous photo
# after the dissolve so the menu never has to keep all nine photos resident.
func landscape(id:int):
	if id==terrain_id:return
	if dissolve and dissolve.is_valid():dissolve.kill()
	previous_view.texture=null
	if id>=0:
		if terrain_id>=0 and not Profile.still:
			previous_view.texture=field.texture
			previous_view.modulate.a=1.
			dissolve=create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			dissolve.tween_property(previous_view,"modulate:a",0.,.22)
			dissolve.tween_callback(func():previous_view.texture=null)
		field.texture=flight_photo(id)
	terrain_id=id

func box(parent:Control,node:Control,x,y,w,h):
	if node is BaseButton:
		if page in HangarAudio.PAGES:ScoreAudio.bind_hover(node)
		else:menu_audio.bind_pointer(node)
	node.position=Vector2(x,y)
	node.size=Vector2(w,h)
	node.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(node)
	return node

func label(parent,x,y,w,h,txt,pt=18,col=INK,font=null,align=HORIZONTAL_ALIGNMENT_LEFT):
	var t=Label.new()
	# In particular a full history page has dozens of labels. Recompute
	# each control's theme once, after all its overrides are installed.
	t.begin_bulk_theme_override()
	t.add_theme_font_override("font",regular if not font else font)
	t.add_theme_font_size_override("font_size",pt)
	t.add_theme_color_override("font_color",col)
	t.horizontal_alignment=align
	t.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	if page in ["home","explore","operations","routes"] and col!=DARK:
		t.add_theme_color_override("font_shadow_color",Color(.015,.025,.04,.58))
		t.add_theme_constant_override("shadow_offset_x",0)
		t.add_theme_constant_override("shadow_offset_y",1)
		t.add_theme_constant_override("shadow_outline_size",1)
	t.end_bulk_theme_override()
	t.clip_text=true
	box(parent,t,x,y,w,h)
	L10n.assign(t,txt)
	return t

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

func hot(b:Button,over:bool):
	if not is_instance_valid(b) or not b.is_inside_tree() or b.disabled:return
	var mat=b.get_child(0).material
	# Commit in the input event. A pointer crossing several controls within
	# one frame must not leave old highlights or delayed tweens behind.
	var focused:bool=b.has_focus() and not pointer_nav
	var high:bool=(over and pointer_nav) or focused
	if page=="home" and mat.get_shader_parameter("borderless"):b.get_child(0).visible=high
	mat.set_shader_parameter("hover",1. if high else 0.)
	mat.set_shader_parameter("edge_strength",2. if high else 1.)
	b.get_node("FocusRing").visible=focused

func _refocus(button:Button):
	hot(button,button.is_hovered())

func _pointer_nav(enabled:bool):
	if pointer_nav==enabled:return
	pointer_nav=enabled
	var viewport:=get_viewport()
	for button in [viewport.gui_get_focus_owner(),viewport.gui_get_hovered_control()]:
		if button is Button and button.has_node("FocusRing") and is_ancestor_of(button):
			_refocus(button)

func key_button(parent,id,x,y,w,h,title,glyph="",active=false,pt=19,help="",radius=20):
	var b=Button.new()
	b.name="Key_"+id
	b.accessibility_name=L10n.ui(help if title=="" else title)
	b.tooltip_text=L10n.ui(help)
	b.begin_bulk_theme_override()
	for state in ["normal","hover","pressed","disabled","focus","hover_pressed"]:
		b.add_theme_stylebox_override(state,empty_style)
	b.end_bulk_theme_override()
	box(parent,b,x,y,w,h)
	b.mouse_filter=Control.MOUSE_FILTER_STOP
	b.mouse_default_cursor_shape=CURSOR_POINTING_HAND
	b.focus_mode=Control.FOCUS_ALL
	if w>h*1.32:radius=mini(radius,14 if page!="home" else 18)
	var pane=glass(b,0,0,w,h,radius,CLEAR if active else FROST)
	if page=="home" and not active:
		pane.material.set_shader_parameter("borderless",true)
		pane.hide()
	if active:pane.material.set_shader_parameter("shine",.14)
	var ink=DARK if active else INK
	if title=="" and not glyph.is_empty():
		icon(b,glyph,(w-22)*.5,(h-22)*.5,22,22,ink)
	elif not title.is_empty():
		var left=0.
		if not glyph.is_empty():
			var compact=(page=="home" and w<145) or (page in ["bay","look"] and w<190)
			var side=20 if compact else 24
			icon(b,glyph,12 if compact else 21,(h-side)*.5,side,side,ink)
			left=41. if compact else 58.
		label(b,left,0,w-left,h,title,pt,ink,bold,HORIZONTAL_ALIGNMENT_CENTER if left==0 else HORIZONTAL_ALIGNMENT_LEFT)
	var focus_ring=box(b,Panel.new(),-3,-3,w+6,h+6)
	focus_ring.name="FocusRing"
	if not focus_styles.has(radius):
		var ring=StyleBoxFlat.new()
		ring.draw_center=false
		ring.border_color=SKY
		ring.set_corner_radius_all(radius+3)
		ring.set_border_width_all(1)
		focus_styles[radius]=ring
	focus_ring.add_theme_stylebox_override("panel",focus_styles[radius])
	focus_ring.hide()
	b.mouse_entered.connect(hot.bind(b,true))
	b.mouse_exited.connect(hot.bind(b,false))
	b.focus_entered.connect(_refocus.bind(b))
	b.focus_exited.connect(_refocus.bind(b))
	if page not in HangarAudio.PAGES:menu_audio.bind_key(b,id)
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
	if page in ["bay","look"]:
		bench.balance_label=label(bar,6,0,142,46,amount,18,INK,mono,HORIZONTAL_ALIGNMENT_CENTER)
	elif Profile.credits<1000000:
		icon(bar,"cr",18,12,22,22,SKY)
		label(bar,48,0,99,46,amount,18,INK,mono)
	else:
		label(bar,8,0,138,46,amount,16,INK,mono,HORIZONTAL_ALIGNMENT_CENTER)

func title_bar(txt,caption):
	key_button(screen,"back",45,35,52,52,"","back",false,19,"返回",26)
	label(screen,118,32,284,54,txt,31,INK,bold)
	label(screen,278,40,330,38,caption,15,MUTED,mono)

func show_page(which:String,focus=""):
	_cancel_bay()
	menu_audio.reset_input()
	var current=page
	if which=="quit":
		_quit_home_focus=""
		if current=="home":
			var origin=buttons.find_key(_last_focus)
			_quit_home_focus=origin if origin!=null else "fly"
	if page in ["bay","look","workshop"]:field.material=null
	if page=="workshop":prefetch.bench_files([])
	if page in ["bay","look"] and which!="workshop":prefetch.bench_files([])
	bench.reset()
	hangar_audio.end_fit()
	var handoff:=which in ["look","bay","liveries"]
	models.release_cards(preview_id if which=="look" else Profile.active,handoff)
	if (page in ["bay","liveries"] or (page=="look" and which=="workshop")) and is_instance_valid(view) and (handoff or not Profile.touch_ui):
		models.keep(view)
	if is_instance_valid(view) and view.get_parent()==self:
		remove_child(view)
		view.queue_free()
	page=which
	if page in ["explore","operations"] and not Profile.touch_ui:prefetch.flight(prefetch.FREE)
	if page not in ["bay","liveries"]:software=false
	if is_instance_valid(screen):
		remove_child(screen)
		screen.queue_free()
	view=null
	board=null
	_last_focus=null
	pad_legend=null
	pad_shortcuts=null
	receipt=null
	preview_help=null
	screen=Control.new()
	add_child(screen)
	screen.size=Vector2(1280,720)
	screen.mouse_filter=Control.MOUSE_FILTER_IGNORE
	layout()
	buttons.clear()
	landscape(-1)
	playback()
	match page:
		"home":home()
		"workshop":
			board=preload("res://fleet/workbench.gd").new()
			box(screen,board,0,0,1280,720)
			board.setup(self,preview_id if current=="look" else -1)
		"routes","explore":
			board=ROUTES.new() if page=="routes" else EXPLORE.new()
			box(screen,board,0,0,1280,720)
			board.setup(self)
			if page=="routes":board.last_stage=_campaign_stage()
		"updates":
			board=preload("res://updates/panel.gd").new()
			box(screen,board,0,0,1280,720)
			board.setup(self)
		"about":
			board=preload("res://menu/about.gd").new()
			box(screen,board,0,0,1280,720)
			board.setup(self)
		"pilot","operations":
			board=preload("res://pilot_log/desk.gd").new() if page=="pilot" else preload("res://operations/board.gd").new()
			box(screen,board,0,0,1280,720)
			board.setup(self)
		"liveries":
			board=LIVERIES.new()
			box(screen,board,0,0,1280,720)
			board.setup(self)
		"bay","look":bay()
		"fleet":fleet()
		"touch_layout":
			board=preload("res://menu/touch_editor.gd").new()
			box(screen,board,0,0,1280,720)
			board.setup(self)
		"pad_monitor":
			board=preload("res://menu/pad_monitor.gd").new()
			box(screen,board,0,0,1280,720)
			board.setup(self)
		"settings":
			if current=="home":option_group=0
			board=OPTIONS.new()
			box(screen,board,0,0,1280,720)
			board.setup(self,option_group)
		"buy","quit":confirm_action()
	if page in ["home","routes","explore","operations"]:
		if page=="home":
			pad_shortcuts=label(screen,770,576,459,42,"",20,SKY,bold,HORIZONTAL_ALIGNMENT_RIGHT)
		pad_legend=label(screen,770,614 if page=="home" else 672,459,42,"",17,INK,regular,HORIZONTAL_ALIGNMENT_RIGHT)
		_refresh_pad_legend()
	if focus=="":
		match page:
			"home":focus="fly"
			"touch_layout":focus="save_layout"
			"pad_monitor":focus="back"
			"workshop":focus=board.initial
			"routes","explore":focus=board.key_for(board.selected)
			"liveries":focus="paint"+str(board.selected)
			"bay","look":focus="slot"+str(selected_slot())
			"fleet":focus="plane"+str(Profile.active)
			"settings","pilot","operations","about","updates":focus=board.initial
			"buy","quit":focus="back"
	if current!=page and not Profile.still and not _handoff:
		screen.modulate.a=.78
		screen.create_tween().tween_property(screen,"modulate:a",1.,.09)
	if page=="home" and focus in MORE_KEYS:_set_more(true,focus)
	elif buttons.has(focus) and not buttons[focus].disabled:buttons[focus].grab_focus()

var playhead:ColorRect
var more_panel:Control
const MORE_KEYS := ["bench","about","sound","motion","updates"]
func _cancel_bay():
	if is_instance_valid(bay_meter):bay_meter.queue_free()
	bay_meter=null
	pending_bay=""
	if not _handoff:transfer.stop()

func _bay_requested(id:String):
	var frame:int=Profile.active if id=="bay" else id.right(1).to_int()
	prefetch.warm_airframe(frame)
	if models.ready_for(frame) or page not in ["home","fleet","buy"]:
		_open_bay(id,frame)
		return
	# A quick click can beat idle preparation. Keep the current controls
	# live and show completed stations on the command that started it.
	pending_bay=id
	var button:Button=buttons.get(id,buttons.get("back"))
	if button:bay_meter=line(button,8,button.size.y-4,2,2,SKY)
	transfer.start(frame,"战机预览" if id.begins_with("look") else "机库")
	prefetch.has_aircraft(frame)
	hangar_audio.preview()

func _open_bay(id:String,frame:int):
	if id.begins_with("look"):
		preview_id=frame
		hangar_audio.preview()
		show_page("look")
		return
	var changed:bool=frame!=Profile.active
	if id.begins_with("plane") and Profile.select(frame):hangar_audio.aircraft(changed)
	show_page("bay")
	if changed:notify_change("当前战机    /    "+Profile.catalog[frame].name)

func _prepare_bay(dt:float):
	if changing or not foreground:return
	if not pending_bay.is_empty():
		var frame:int=Profile.active if pending_bay=="bay" else pending_bay.right(1).to_int()
		var done:=models.advance(frame,bay_meter)
		transfer.track(prefetch.aircraft_progress(frame),models.finished_stations(frame))
		if done:
			_handoff=true
			_open_bay(pending_bay,frame)
			_handoff=false
			transfer.finish()
			ScoreAudio.depart(preload("res://sounds/feedback/latch.wav"),-16.)
	elif page in ["pilot","fleet"]:
		models.advance_cards()
	elif page=="home" and not Profile.touch_ui:
		models.idle(dt)

func _process(dt):
	if not menu_audio:return
	# A landscape flip can move the notch without resizing the window.
	if Profile.touch_ui and Profile.Layout.safe(size)!=_last_safe:layout()
	_prepare_bay(dt)
	var playing:=not changing and film.visible and not film.paused and film.is_playing() and hangar_audio.audible()
	menu_audio.film.mix(dt,film.stream_position,playing,page!="home")
	bench.advance(dt)
	if page=="home" and more_panel.visible and is_instance_valid(playhead):
		var length:float=film.get_stream_length()
		playhead.size.x=132.*clampf(film.stream_position/(length if length>0. else 26.4),0.,1.)
	if is_instance_valid(preview_help):
		preview_help.visible=not is_instance_valid(receipt)
		L10n.assign(preview_help,"右摇杆旋转" if using_pad else ("拖动旋转" if Profile.touch_hint else "拖动旋转    /    滚轮缩放"))
	if using_pad and foreground and is_instance_valid(view):
		var axis:=preload("res://controller.gd").shape(Profile.input_source.right_stick(),Profile.pad_deadzone,1)
		if axis!=Vector2.ZERO:view.orbit(axis*dt*Vector2(2.,1.5))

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
	# The active aircraft is also the way into the fleet. Keep the centre
	# transparent so the flight footage reads even at the smallest window.
	var insignia:=TextureRect.new()
	insignia.texture=preload("res://brand/falcon.svg")
	insignia.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	insignia.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	box(screen,insignia,52,32,60,44)
	line(screen,128,42,1,24,Color(INK,.48))
	var aircraft=key_button(screen,"fleet",141,28,230,52,"","",false,18,"战机列表",8)
	label(aircraft,13,0,73,52,f.id,17,SKY,mono)
	label(aircraft,85,0,107,52,f.name,19,INK,bold)
	icon(aircraft,"cycle",195,17,18,18,MUTED)
	aircraft.accessibility_name=L10n.ui("战机列表，当前"+f.name)
	key_button(screen,"pilot",848,28,186,52,"飞行员  Lv.%02d"%Profile.logbook.rank(),"medal",false,16,"档案与个性化",8)
	var more=key_button(screen,"more",1048,28,107,52,"","",false,16,"更多",8)
	for j in 3:line(more,14,19+j*6,13 if j==2 else 19,2,SKY)
	more_label=label(more,46,0,58,52,"更多",17,INK,bold)
	line(screen,1166,44,1,21,Color(INK,.4))
	key_button(screen,"settings",1178,28,52,52,"","gear",false,19,"系统设置",8)

	line(screen,57,504,20,2,AMBER)
	label(screen,90,486,625,36,caption,15,SKY)
	label(screen,53,519,660,64,heading,44,INK,bold)
	if Profile.result>0:
		var payout=glass(screen,481,30,318,48,8)
		icon(payout,"check",17,13,22,22,SKY)
		label(payout,54,0,252,48,"航线完成     + "+Profile.format_cr(Profile.result)+" CR",17,INK,bold)
	var go=key_button(screen,"fly",56,603,186,56,"开始飞行","launch",true,19,"",8)
	icon(go,"arrow",148,18,20,20,DARK)
	var next_x:=263
	for id in ["routes","explore","operations","bay"]:
		var text:String={"routes":"航线","explore":"自由飞行","operations":"任务","bay":"机库"}[id]
		var glyph:String={"routes":"route","explore":"jet","operations":"target","bay":"hangar"}[id]
		var span:=140 if id=="explore" else 109
		key_button(screen,id,next_x,603,span,56,text,glyph,false,17,"",8)
		next_x+=span+7
	# Explicit vertical links keep the keyboard and gamepad header reachable.
	for id in ["fly","routes","explore","operations","bay"]:
		buttons[id].focus_neighbor_top=buttons[id].get_path_to(buttons.fleet if id in ["fly","routes"] else buttons.pilot)
	for id in ["fleet","pilot","more","settings"]:
		buttons[id].focus_neighbor_bottom=buttons[id].get_path_to(go if id=="fleet" else buttons.bay)

	more_panel=glass(screen,842,96,386,355,12)
	more_panel.material.set_shader_parameter("tint",Color(.012,.042,.068,.76))
	more_panel.mouse_filter=Control.MOUSE_FILTER_STOP
	icon(more_panel,"cr",23,21,22,22,SKY)
	label(more_panel,55,10,290,44,TUNING.credits(Profile.credits),19,INK,mono)
	line(more_panel,24,61,338,1,Color(INK,.22))
	home_progress(more_panel,route)
	line(more_panel,24,149,338,1,Color(INK,.22))
	key_button(more_panel,"bench",12,159,362,53,"发动机试车","0",false,17,"",8)
	key_button(more_panel,"about",12,214,362 if Updates.platform=="" else 170,53,"关于","chip",false,17,"开发者名片与版本",8)
	if Updates.platform!="":
		key_button(more_panel,"updates",190,214,184,53,"更新中心","cycle",false,17,"检查更新与下载",8)
		var badge=key_button(screen,"release",914,91,314,48,"","",false,16,"查看版本更新",10)
		var bg=badge.get_child(0)
		bg.show()
		bg.material.set_shader_parameter("tint",Color(.025,.078,.118,.78))
		icon(badge,"cycle",15,13,22,22,SKY)
		release_text=label(badge,44,0,256,48,"",16,INK,bold,HORIZONTAL_ALIGNMENT_CENTER)
	key_button(more_panel,"sound",12,271,170,54,"开启声音" if Profile.muted else "静音","mute" if Profile.muted else "volume",false,16,"",8)
	key_button(more_panel,"motion",190,271,184,54,"播放背景" if Profile.still else "暂停背景","play" if Profile.still else "pause",false,16,"",8)
	line(more_panel,212,328,132,2,Color(INK,.23))
	playhead=line(more_panel,212,328,1,2,SKY)
	more_panel.hide()
	_refresh_release()

var release_text:Label
func _notify_release():
	if page=="home" and not changing and Updates.should_prompt():show_page("updates")

func _refresh_release():
	if page!="home" or not buttons.has("release") or not is_instance_valid(release_text):return
	var visible_now:bool=not more_panel.visible and Updates.alert()
	buttons.release.visible=visible_now
	if not visible_now:return
	var msg:String="可用更新    v%s"%Updates.release.get("version","")
	match Updates.state:
		"downloading":msg="正在下载    %d%%"%floori(100.*Updates.done/Updates.asset.size)
		"verifying":msg="正在验证安装包"
		"paused":msg="下载已暂停"
		"failed":msg="更新未完成"
		"ready":msg="已就绪    /    安装更新"
		"confirmed":msg="更新成功    v%s"%Updates.version
	L10n.assign(release_text,msg)

var more_label:Label
var more_motion:Tween
func _set_more(open:bool,focus:="bench"):
	if more_motion and more_motion.is_valid():more_motion.kill()
	more_panel.position.x=842.
	more_panel.modulate.a=1.
	more_panel.visible=open
	_refresh_pad_legend()
	_refresh_release()
	L10n.assign(more_label,"折叠" if open else "更多")
	buttons.more.accessibility_name=L10n.ui("收起更多选项" if open else "更多选项")
	buttons.more.tooltip_text=L10n.ui(buttons.more.accessibility_name)
	for id in buttons:
		if id!="more" and id not in MORE_KEYS:
			buttons[id].focus_mode=Control.FOCUS_NONE if open else Control.FOCUS_ALL
	buttons.more.focus_neighbor_bottom=buttons.more.get_path_to(buttons.bench if open else buttons.bay)
	buttons[focus if open else "more"].grab_focus()
	if open and not Profile.still:
		more_panel.position.x=868.
		more_panel.modulate.a=.3
		more_motion=more_panel.create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		more_motion.tween_property(more_panel,"position:x",842.,.17)
		more_motion.tween_property(more_panel,"modulate:a",1.,.14)

func home_progress(parent,route:int):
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
	icon(parent,"route",24,77,18,18,SKY)
	icon(parent,"medal",24,112,18,18,AMBER)
	label(parent,54,68,320,36,leg,15,INK,bold)
	label(parent,54,103,320,36,TUNING.goal(),15,MUTED)

func bay():
	var i=preview_id if page=="look" else Profile.active
	var f=Profile.catalog[i]
	details_open=false
	title_bar("战机预览" if page=="look" else "机库","")
	balance(870,38)
	key_button(screen,"fleet",1038,37,196,49,"返回战机列表" if page=="look" else "切换战机","hangar",false,17,"",24)
	bench.aircraft_title=box(screen,Control.new(),292,32,390,54)
	line(bench.aircraft_title,0,12,1,30,Color(INK,.28))
	label(bench.aircraft_title,23,0,175,54,f.id+"   "+f.name,22,INK,bold)
	label(bench.aircraft_title,186,0,115,54,f.type,15,MUTED)
	for slot in 2:
		SkillBadge.mount_loadout(bench.aircraft_title,i,slot,Rect2(303.+slot*45.,5.,43.,43.))
	var details=key_button(screen,"details",697,37,158,49,"","",false,16,"",12)
	icon(details,"tune",15,14,21,21,SKY)
	details_caption=label(details,46,0,106,49,"",16,INK,bold)
	view=models.take(self,i,0,0,1280,720)
	# A parked preview already precedes the new screen. Moving it forward to
	# screen.get_index() swaps them, putting its drag target over every button.
	if view.get_index()>screen.get_index():move_child(view,screen.get_index())
	view.position=screen.position
	view.scale=screen.scale
	view.toggle_instruments.connect(bench.toggle_instruments)
	view.mouse_filter=Control.MOUSE_FILTER_STOP
	view.setup(i,preview_part(),software)
	view.studio.backdrop(field)
	bench.display_bar()
	var demo_bench:bool=page=="look"
	key_button(screen,"workshop",263,109,165,48,"模拟装配" if demo_bench else "装配台","tune",false,17,"自由试装，不消耗资源  M" if demo_bench else "实体插件与专属系统  M",10)
	prefetch.bench_files(["rail"])
	if page=="bay":
		var style=Profile.paint[i]
		var colors=key_button(screen,"liveries",404,614,148,48,"","",false,17,"战机涂装",22)
		LIVERIES.sample(self,colors,i,style,14,15,31,18)
		label(colors,53,0,40,48,"涂装",17,INK,bold)
		label(colors,98,0,46,48,Profile.PAINT_NAMES[style],15,SKY,bold)
		colors.accessibility_name=L10n.ui("战机涂装，当前"+Profile.PAINT_NAMES[style])
	slot_bar=null
	refresh_parts()

func selected_slot()->int:
	return module if software else part

func preview_part()->int:
	return [4,5,0,6][module] if software else part

func set_details(open:bool,animate:=true):
	details_open=open
	view.details_open=open
	tray.visible=open
	var tip:="折叠" if open else ("性能" if page=="look" else "改装")
	L10n.assign(details_caption,tip+("" if Profile.touch_hint else ("   L3" if using_pad else "   F4")))
	buttons.details.accessibility_name=L10n.ui(tip+"部件详情")
	buttons.details.tooltip_text=L10n.ui(buttons.details.accessibility_name)
	if tray_motion and tray_motion.is_valid():tray_motion.kill()
	tray.position.x=908.
	tray.modulate.a=1.
	if open and animate and not Profile.still:
		tray.position.x=932.
		tray.modulate.a=.25
		tray_motion=tray.create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tray_motion.tween_property(tray,"position:x",908.,.17)
		tray_motion.tween_property(tray,"modulate:a",1.,.14)
	var dest:Button=buttons.details
	if page=="bay" and open and not buttons.upgrade.disabled:dest=buttons.upgrade
	var count:int=Systems.MODULES.size() if software else 8
	for n in count:
		var slot:Button=buttons["slot"+str(n)]
		slot.focus_neighbor_right=slot.get_path_to(buttons.center if n>=6 else dest)
	buttons.test.focus_neighbor_right=buttons.test.get_path_to(dest)
	buttons.details.focus_neighbor_bottom=buttons.details.get_path_to(dest if dest!=buttons.details else buttons.test)

func refresh_parts():
	bench.clear_details()
	var i=preview_id if page=="look" else Profile.active
	var f=Profile.catalog[i]
	if is_instance_valid(slot_bar):
		slot_bar.hide()
		tray.hide()
		slot_bar.queue_free()
		tray.queue_free()
		for n in 8:buttons.erase("slot"+str(n))
		for id in ["hardware","software","auto","manual","upgrade"]:buttons.erase(id)
	slot_bar=box(screen,Control.new(),0,0,264,720)
	var rail_y:=166 if page=="bay" else 125
	glass(slot_bar,45,rail_y,200,276 if software else 475,10,Color(.013,.042,.063,.52))
	if page=="bay":
		key_button(slot_bar,"hardware",45,109,97,48,"硬件","tune",not software,16,"硬件  Q",9)
		key_button(slot_bar,"software",148,109,97,48,"软件","chip",software,16,"飞控软件  E",9)
	var count=Systems.MODULES.size() if software else Profile.Design.NAMES.size()
	for n in count:
		var current=n==selected_slot()
		var spec=Systems.MODULES[n] if software else f.parts[n]
		var title=spec.title if software else ("吸波涂层" if n==7 else spec.name)
		var level=Profile.software[i][n] if software else Profile.levels[i][n]
		var limit=spec.prices.size() if software else Profile.Design.max_level(i)
		var h=60 if software else 51
		var y=rail_y+9+n*(66 if software else 58)
		var hint=title+"   LV.%d / %d"%[level,limit]
		var b=key_button(slot_bar,"slot"+str(n),51,y,188,h,title,spec.icon if software else str(n),current,16,hint,7)
		if not current:b.get_child(0).material.set_shader_parameter("borderless",true)
		b.accessibility_name=L10n.ui(hint)
		var ink=DARK if current else SKY
		var w=39./limit
		for k in limit:
			var step=line(b,136+k*w,h*.5-3,w-2.,6,ink if k<level else Color(ink,.24))
			if current and k==level:bench.slot_step=step
	if software:
		label(slot_bar,52,459,166,31,"起飞档位",16,SKY,bold)
		key_button(slot_bar,"auto",45,495,97,48,"自动","",Profile.assist,16,"默认辅助驾驶",9)
		key_button(slot_bar,"manual",148,495,97,48,"手动","",not Profile.assist,16,"默认自由操纵",9)
	tray=instrument(screen,908,126,326,536)
	tray.mouse_filter=Control.MOUSE_FILTER_STOP
	if software:
		software_details(i)
	else:
		hardware_details(i)
	set_details(details_open,false)
	if page=="look":return
	var upgrade=buttons.upgrade
	upgrade.focus_neighbor_left=upgrade.get_path_to(buttons["slot"+str(selected_slot())])
	buttons.center.focus_neighbor_right=buttons.center.get_path_to(buttons.liveries)
	buttons.liveries.focus_neighbor_left=buttons.liveries.get_path_to(buttons.center)
	buttons.liveries.focus_neighbor_right=buttons.liveries.get_path_to(buttons.test_mode)
	buttons.test_mode.focus_neighbor_right=buttons.test_mode.get_path_to(buttons.test)

func instrument(parent,x,y,w,h):
	var panel=Panel.new()
	panel.add_theme_stylebox_override("panel",Instruments.backplate())
	return box(parent,panel,x,y,w,h)

func software_details(i:int):
	var spec:Dictionary=Systems.MODULES[module]
	var lv:int=Profile.software[i][module]
	var price=Profile.software_cost(i,module)
	var compare=price>0
	label(tray,26,20,201,24,"FCS    /    "+spec.code,15,SKY,mono)
	label(tray,25,45,206,46,spec.title,26,INK,bold)
	icon(tray,spec.icon,247,35,48,48,SKY)
	var w=274./spec.prices.size()
	for n in spec.prices.size():bench.steps.append(line(tray,26+n*w,100,w-3,4,SKY if n<lv else Color(1,1,1,.18)))
	var diagram=SOFTWARE.new()
	diagram.frame=i
	diagram.module=module
	diagram.level=lv
	box(tray,diagram,26,123,274,132)
	label(tray,25,263,276,36,spec.desc,14,MUTED,regular,HORIZONTAL_ALIGNMENT_CENTER)
	var changes=SOFTWARE.comparison(i,module,compare)
	for n in 2:
		var y=308+n*39
		var row=changes[n]
		label(tray,26,y,274 if row[1].is_empty() else 118,33,row[0],16,INK if not row[1].is_empty() else MUTED)
		bench.metrics.append(label(tray,144,y,156,33,row[1],17,SKY,mono,HORIZONTAL_ALIGNMENT_RIGHT))
	var title="安装" if lv==0 else "升级"
	if not compare:title="已安装" if spec.prices.size()==1 else "已满级"
	upgrade_button(price,title,compare)

func hardware_details(i:int):
	var f=Profile.catalog[i]
	var p=f.parts[part]
	var lv=Profile.levels[i][part]
	var row=Profile.row(i,part)
	var limit:=Profile.Design.max_level(i)
	var compare=page=="bay" and lv<limit
	var name=[f.power+"   ×  2",f.tail,f.sweep,"钛合金框架","全景座舱","相控阵雷达","分区油箱","复合吸波层"][part]
	label(tray,26,15,208,25,"吸波涂层" if part==7 else p.name,15,SKY,bold)
	bench.level_text=label(tray,241,18,59,28,"LV."+str(lv),16,INK,mono,HORIZONTAL_ALIGNMENT_RIGHT)
	label(tray,24,41,191,43,name,24,INK,bold)
	var width:=274./limit
	for n in limit:bench.steps.append(line(tray,26+width*n,96,width-4.,4,SKY if n<lv else Color(1,1,1,.18)))
	if part==0:
		icon(tray,"engine",200,42,102,43,SKY).texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	else:icon(tray,str(part),251,41,48,44,SKY)
	label(tray,26,113,118,28,"性能",16,SKY,bold)
	label(tray,144,113,155,28,"LV.%d  →  LV.%d"%[lv,lv+1] if compare else "",14,MUTED,regular,HORIZONTAL_ALIGNMENT_RIGHT)
	var flight=TUNING.comparison(i,part,compare)
	for n in flight.size():
		var y=146+36*n
		var metric=flight[n]
		if metric[1].is_empty():
			label(tray,26,y,275,32,metric[0],15,MUTED)
		else:
			label(tray,26,y,106,32,metric[0],16,INK)
			bench.metrics.append(label(tray,132,y,168,32,metric[1],17,SKY,mono,HORIZONTAL_ALIGNMENT_RIGHT))
	line(tray,26,228,274,1,Color(1,1,1,.18))
	if limit>=6 and lv>=5:
		var tier=mini(lv+int(compare),limit)-6
		label(tray,26,235,274,28,Profile.Design.TECH[part][tier]+"   "+Profile.Design.TECH_NOTE[part][tier],13,AMBER,bold)
	else:icon(tray,"tune",26,239,20,20,MUTED)
	for n in 3:
		var stat=row.stats[n]
		var y=266+n*44
		label(tray,26,y,112,25,stat.name,15,INK)
		var val=("%d"%stat.current)+("  →  %d"%stat.next if compare else "")+(" "+stat.unit if stat.unit!="" else "")
		var value_label=label(tray,137,y,162,25,val,16,INK,mono,HORIZONTAL_ALIGNMENT_RIGHT)
		line(tray,26,y+31,274,3,Color(1,1,1,.17))
		if compare:line(tray,26,y+31,274.*stat.next/stat.max,3,Color(SKY,.35))
		var current_bar=line(tray,26,y+31,274.*stat.current/stat.max,3,SKY)
		bench.rows.append([value_label,current_bar,stat])
	if page=="look":
		var status="本机已拥有" if Profile.owned[i] else Profile.format_cr(f.price)+"  CR"
		icon(tray,"check" if Profile.owned[i] else "lock",27,470,21,21,SKY)
		label(tray,62,453,238,55,status,20,INK,bold)
		return
	upgrade_button(int(row.cr),"升级" if compare else "已满级",compare)

func upgrade_button(price:int,action:String,available:bool):
	if price>Profile.credits:
		action="余额不足"
		label(tray,27,403,272,29,"还差 %s CR"%Profile.format_cr(price-Profile.credits),16,AMBER,bold,HORIZONTAL_ALIGNMENT_CENTER)
	elif available:
		icon(tray,"cr",27,408,18,18,MUTED)
		bench.estimate=label(tray,55,402,244,30,"预计余额    "+TUNING.credits(Profile.credits-price),15,MUTED,regular,HORIZONTAL_ALIGNMENT_RIGHT)
	var upgrade=key_button(tray,"upgrade",22,446,282,66,"","up" if available else "check",true,18,"",21)
	upgrade.get_child(1).position.x=20
	bench.bind_button(upgrade,action,price,available)
	if not available or price>Profile.credits:disable(upgrade)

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
	title_bar("战机列表","F L E E T")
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
		LIVERIES.thumbnail(self,card,i)
		var look=Button.new()
		box(card,look,27,109,329,145)
		look.flat=true
		look.focus_mode=Control.FOCUS_ALL
		look.mouse_filter=Control.MOUSE_FILTER_STOP
		look.mouse_default_cursor_shape=CURSOR_POINTING_HAND
		look.tooltip_text=L10n.ui("查看"+f.name+"模型")
		look.accessibility_name=L10n.ui(look.tooltip_text)
		look.pressed.connect(act.bind("look"+str(i)))
		buttons["look"+str(i)]=look
		icon(card,"full",333,229,17,17,MUTED)
		var tips=["夜隼独有收翼加速，滚转与俯仰变慢","平飞加力速度高，适合直线冲刺","滚转灵活，持续加力时间长"]
		label(card,26,246,335,28,tips[i],16,INK,bold)
		for slot in 2:
			var spec:Dictionary=SkillBadge.Skills.KIT[2*i+slot]
			var x:=23+slot*166
			SkillBadge.mount_loadout(card,i,slot,Rect2(x,274,44,44))
			label(card,x+49,278,115,34,spec.title,15,spec.color,bold)
		line(card,26,321,332,1,Color(1,1,1,.2))
		var values=TUNING.fleet_stats(i)
		for j in 3:
			var x=26+116*j
			label(card,x,325,108,24,["平飞加力","加力时长","滚转上限"][j],15,MUTED)
			label(card,x,347,110,29,values[j],19,SKY,mono)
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
		var title=("当前战机    ·    进入机库" if selected else "切换战机") if owned else "购买      "+Profile.format_cr(f.price)+"  CR"
		var buy=key_button(card,"plane"+str(i),22,469,341,58,title,"",selected or (not owned and Profile.available(i)),17,"",19)
		buy.gui_input.connect(hangar_audio.disabled_press.bind(buy))
		if not Profile.available(i):disable(buy)

func toggle_fullscreen():
	Profile.fullscreen=get_window().mode!=Window.MODE_FULLSCREEN
	get_window().mode=Window.MODE_FULLSCREEN if Profile.fullscreen else Window.MODE_WINDOWED
	if (get_window().mode==Window.MODE_FULLSCREEN)==Profile.fullscreen:
		menu_audio.switched("full",Profile.fullscreen)

func toggle_playback(id:String):
	if id=="sound":
		Profile.muted=not Profile.muted
		Profile.apply_audio()
		menu_audio.switched(id,not Profile.muted)
	elif id=="motion":
		Profile.still=not Profile.still
		menu_audio.switched(id,not Profile.still)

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
	var i=pending
	var f=Profile.catalog[i]
	var price=int(f.price)
	var left=Profile.credits-price
	var card=instrument(screen,343,158,594,404)
	var title="购买"+f.name
	label(card,34,23,264,53,title,31,INK,bold)
	var mark=f.id
	label(card,290,28,267,44,mark,18,SKY,bold,HORIZONTAL_ALIGNMENT_RIGHT)
	var amounts=[Profile.credits,price,left]
	for j in 3:
		var x=36+183*j
		label(card,x,95,160,28,["现有余额","本次花费","购买后余额"][j],15,MUTED)
		label(card,x,123,165,37,TUNING.credits(amounts[j]),19 if amounts[j]>=1000000 else 21,SKY if j==2 else INK,mono)
	line(card,36,179,522,1,Color(1,1,1,.21))
	var mod=TUNING.first_mod(i)
	var funds="可立即升级" if left>=mod.cost else "还差 %s CR"%Profile.format_cr(mod.cost-left)
	label(card,36,198,525,34,"首改最低 %s CR（%s）    ·    %s"%[Profile.format_cr(mod.cost),mod.name,funds],18,SKY,bold)
	label(card,36,246,525,34,"新机部件从 1 级开始，原战机的改装和涂装保留。",17,INK)
	key_button(card,"back",35,309,214,62,"取消","",false,18)
	key_button(card,"accept",263,309,295,62,"购买并切换","",true,18)

func shutdown(confirmed:=false):
	if departing:
		quit_after_load=true
		return
	if changing:return
	ScoreAudio.stop_all()
	menu_audio.stop()
	if confirmed:menu_audio.confirm_exit()
	changing=true
	film.stop()
	var until=Time.get_ticks_msec()+280
	while Time.get_ticks_msec()<until:
		OS.delay_msec(8)
		await get_tree().process_frame
	await prefetch.drain()
	get_tree().quit()

func launch_operation(id:int,variant:int):
	if changing or id<0 or id>=preload("res://operations/catalog.gd").TITLES.size() or variant<0 or variant>8:return
	if id==5:
		if Profile.record_for(variant).time<=0. or not Profile.choose_stage(variant):
			hangar_audio.denied()
			return
		navigate("Flight",id)
	else:
		Profile.free_variant=variant
		navigate("FreeFlight",id)

func navigate(target,mission:=-1):
	var feature:="missions" if mission>=0 else ("exploration" if target=="FreeFlight" else ("relay" if Profile.stage_id==9 else "career"))
	if target=="Shadow":feature="career"
	if target!="Bench" and Updates.blocks(feature):
		show_page("updates")
		return
	Profile.operation=mission
	changing=true
	menu_audio.depart(target,mission)
	film.stop()
	Profile.result=0
	Profile.manual=target=="Flight"
	if Profile.manual and Profile.stage_id>=0:target="Career"
	var scene_path="res://"+target+".tscn"
	if target not in ["Career","FreeFlight"]:
		transfer.start(Profile.active,"发动机试车" if target=="Bench" else "准备起飞",false)
		open_scene.call_deferred(scene_path)
		return
	departing=true
	prefetch.flight(scene_path)
	var roam=target=="FreeFlight"
	var curtain=preload("res://career/departure.gd").new()
	curtain.present(STAGES.get_stage(Profile.free_variant if roam else Profile.stage_id),roam)
	curtain.moving=true
	await get_tree().process_frame
	var packed=await prefetch.take(scene_path)
	if packed and not quit_after_load:await curtain.warm()
	await get_tree().process_frame
	departing=false
	if quit_after_load:
		curtain.depart()
		changing=false
		shutdown()
		return
	if not packed or get_tree().change_scene_to_packed(packed)!=OK:
		curtain.depart()
		launch_failed(scene_path)

func open_scene(scene_path:String):
	departing=true
	await get_tree().process_frame
	var packed=await prefetch.take(scene_path)
	departing=false
	if quit_after_load:
		changing=false
		shutdown()
		return
	if not packed or get_tree().change_scene_to_packed(packed)!=OK:launch_failed(scene_path)

func launch_failed(scene_path:String):
	transfer.stop()
	changing=false
	ScoreAudio.departure.stop()
	hangar_audio.denied()
	playback()
	push_error("Flight scene unavailable: "+scene_path)


func act(id:String):
	if changing or id=="upgrade":return
	if page=="updates" and Updates.state in ["staging","installing","permission"]:return
	if page=="updates" and id!="back":
		menu_audio.command(page,id)
		board.act(id)
		return
	if id=="release":id="updates"
	if page in ["workshop","touch_layout","pad_monitor"]:
		board.act(id)
		return
	if page in ["bay","look"] and id=="workshop":
		bench.finish_now()
		hangar_audio.command("bay","center")
		show_page("workshop")
		return
	if not pending_bay.is_empty():
		if pending_bay==id:return
		_cancel_bay()
		if id=="back":return
	if page=="home" and (id=="more" or (id=="back" and more_panel.visible)):
		menu_audio.switched("more",not more_panel.visible)
		_set_more(not more_panel.visible)
		return
	if page in ["bay","look"]:
		bench.cancel()
		if id=="details":
			hangar_audio.command(page,"align")
			set_details(not details_open)
			buttons.details.grab_focus()
			return
		if id in ["test","test_mode"]:
			if bench.fitting<0.:
				if id=="test_mode":
					view.cycle_mode()
					hangar_audio.command(page,id)
				else:view.start_demo(false)
			return
	menu_audio.command(page,id)
	if page in ["pilot","operations","about"] and board.act(id):return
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
	if page=="routes" and id=="headstart":
		board.timing(true)
		return
	if page=="routes" and id in ["rival0","rival1","rival2"]:
		board.choose_rival(id.right(1).to_int())
		buttons.fly.grab_focus()
		return
	if page=="routes" and id=="shadow":
		buttons.shadow.grab_focus()
		board.preview(ROUTES.SHADOW)
		return
	if page=="routes" and (id.begins_with("stage") or id in ["relay","classic"]):
		var route=9 if id=="relay" else (-1 if id=="classic" else id.trim_prefix("stage").to_int())
		buttons[id].grab_focus()
		board.preview(route)
		if not Profile.unlocked(route):hangar_audio.denied()
		elif Profile.selected!=route and Profile.choose_stage(route):menu_audio.route_selected()
		return
	if page=="bay" and id in ["auto","manual"]:
		bench.finish_now()
		if Profile.assist!=(id=="auto"):hangar_audio.assist(id=="auto")
		Profile.assist=id=="auto"
		Profile.persist()
		refresh_parts()
		buttons[id].grab_focus()
		return
	if id in ["hardware","software"] or id.begins_with("slot"):
		bench.finish_now()
		var old_software=software
		var old_slot=selected_slot()
		if id in ["hardware","software"]:
			software=id=="software"
			id="slot"+str(selected_slot())
		elif software:
			module=id.right(1).to_int()
		else:
			part=id.right(1).to_int()
			if page=="bay":Profile.last_part=part
		if old_software!=software:hangar_audio.tab(software)
		elif old_slot!=selected_slot():hangar_audio.select(software,selected_slot())
		view.highlight(preview_part(),software)
		view.refresh()
		refresh_parts()
		if screen.visible:
			if not details_open:set_details(true)
			buttons[id].grab_focus()
		return
	if id=="bay" or id.begins_with("look"):
		_bay_requested(id)
		return
	if id.begins_with("plane"):
		pending=id.right(1).to_int()
		if Profile.owned[pending]:
			_bay_requested(id)
		elif Profile.available(pending):
			hangar_audio.purchase(false)
			show_page("buy","back")
		else:hangar_audio.denied()
		return
	match id:
		"back":
			match page:
				"liveries":show_page("bay","liveries")
				"look":
					part=Profile.last_part
					show_page("fleet","look"+str(preview_id))
				"buy":show_page("fleet","plane"+str(pending))
				"quit":
					if _quit_home_focus!="":show_page("home",_quit_home_focus)
					else:show_page("settings","quit")
				"home":show_page("quit","back")
				_:show_page("home",page)
		"fly":
			var route=board.selected if page=="routes" else Profile.selected
			if route==ROUTES.SHADOW:
				navigate("Shadow")
				return
			if legacy_review:Profile.stage_id=-1
			elif not Profile.choose_stage(route):
				hangar_audio.denied()
				return
			navigate("Flight")
		"bench":navigate("Bench")
		"motion","sound","full":
			if id=="full":toggle_fullscreen()
			else:toggle_playback(id)
			Profile.persist()
			if id!="full":show_page(page,id)
		"center":view.reset_view()
		"equip":board.equip()
		"fleet":
			part=Profile.last_part
			show_page("fleet")
		"accept":
			match page:
				"buy":
					var bought=Profile.select(pending)
					if bought:hangar_audio.purchase(true)
					else:hangar_audio.denied()
					_bay_requested("bay")
					if bought:notify_change("已解锁并切换至    "+Profile.catalog[pending].name)
				"quit":shutdown(true)
		_:show_page(id)

func _campaign_stage()->int:
	if Profile.selected>=0 and Profile.selected<Profile.CAREER_STAGES:_last_campaign=Profile.selected
	if _last_campaign>=0 and Profile.unlocked(_last_campaign):return _last_campaign
	# Legacy saves can point at relay or classic. Recover the last regular
	# sortie from the existing logbook without writing a selection on preview.
	for entry in Profile.logbook.history:
		if not entry.mode.begins_with("航线 "):continue
		var id:int=entry.mode.trim_prefix("航线 ").to_int()-1
		if id>=0 and id<Profile.CAREER_STAGES and Profile.unlocked(id):return id
	return 0

func _refresh_pad_legend():
	if not is_instance_valid(pad_legend):return
	pad_legend.visible=using_pad
	if page=="home":
		pad_shortcuts.visible=using_pad and not more_panel.visible
		if pad_shortcuts.visible:L10n.assign(pad_shortcuts,Profile.binding_hint("LB  主线航线     RB  无限接力"))
	if not using_pad:return
	var text:=""
	match page:
		"home":
			text="左摇杆 / 十字键  选择    A  确认    B  返回" if more_panel.visible else "左摇杆 / 十字键  选择    A  确认    B  退出"
		"routes":text="LB / RB  切换模式    A  确认    B  返回"
		"explore":text="LB / RB  切换区域    A  开始飞行    B  返回"
		"operations":text="LB / RB  切换任务    A  确认    B  返回"
	L10n.assign(pad_legend,Profile.binding_hint(text))

func _remember_focus(control:Control):
	if is_instance_valid(screen) and screen.is_ancestor_of(control):_last_focus=control

func _restore_pad_focus():
	if not screen.visible or get_viewport().gui_get_focus_owner()!=null:return
	if is_instance_valid(_last_focus) and _last_focus.is_visible_in_tree() and _last_focus.focus_mode!=FOCUS_NONE and not (_last_focus is Button and _last_focus.disabled):
		_last_focus.grab_focus()
	elif page=="home":
		buttons["bench" if more_panel.visible else "fly"].grab_focus()
	elif buttons.has("back"):
		buttons.back.grab_focus()

func _move_pad(direction:int):
	var focus:=get_viewport().gui_get_focus_owner()
	if not focus or not screen.is_ancestor_of(focus):return
	if focus is HSlider and direction in [KEY_LEFT,KEY_RIGHT]:
		focus.value+=focus.step*(1 if direction==KEY_RIGHT else -1)
		return
	var side:int={KEY_LEFT:SIDE_LEFT,KEY_RIGHT:SIDE_RIGHT,KEY_UP:SIDE_TOP,KEY_DOWN:SIDE_BOTTOM}[direction]
	var target:=focus.find_valid_focus_neighbor(side)
	if target:target.grab_focus()

func _source_changed():
	# A disconnect has no matching button-up. Never carry a pending install
	# into keyboard control or into the hands of the next controller.
	if bench and bench.device.begins_with("pad") and bench.device!="pad"+str(Profile.input_source.pad_id):
		bench.cancel()
	using_pad=Profile.pad_hint
	pad_nav.reset()
	_refresh_pad_legend()
	if is_instance_valid(board) and board.has_method("refresh_hints"):board.refresh_hints()

func _input(e):
	if changing:return
	if not foreground and (e is InputEventJoypadButton or e is InputEventJoypadMotion):
		get_viewport().set_input_as_handled()
		return
	Profile.input_source.observe(e)
	if pending_bay!="":
		var dismiss:bool=e.is_action_pressed("ui_cancel") or (e is InputEventJoypadButton and e.pressed and e.button_index==JOY_BUTTON_B)
		if (e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT or e is InputEventScreenTouch) and e.pressed:
			dismiss=transfer.CANCEL.has_point(transfer.get_global_transform_with_canvas().affine_inverse()*e.position)
		if dismiss:act("back")
		get_viewport().set_input_as_handled()
		return
	if e is InputEventMouseMotion or e is InputEventMouseButton:
		if e is InputEventMouseButton:models.idle_time=0.
		if not using_pad:_pointer_nav(true)
	elif e is InputEventKey or (using_pad and (e is InputEventJoypadButton or e is InputEventJoypadMotion)):
		_pointer_nav(false)
		if using_pad:_restore_pad_focus()
	if menu_audio and page not in HangarAudio.PAGES:menu_audio.navigation(e)
	if page=="home" and more_panel.visible and e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
		if not more_panel.get_global_rect().has_point(e.position) and not buttons.more.get_global_rect().has_point(e.position):
			_set_more(false)
			get_viewport().set_input_as_handled()
			return
	if page in ["bay","look"] and screen.visible and ((e is InputEventKey and e.keycode==KEY_F4 and not e.alt_pressed) or (e is InputEventJoypadButton and e.button_index==JOY_BUTTON_LEFT_STICK)):
		if e.is_pressed() and not e.is_echo():act("details")
		get_viewport().set_input_as_handled()
		return
	if page in ["workshop","touch_layout","pad_monitor"] and board.handle(e):
		get_viewport().set_input_as_handled()
		return
	if page in ["bay","look"] and e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_M:
		get_viewport().set_input_as_handled()
		act("workshop")
		return
	if bench.handle(e):
		get_viewport().set_input_as_handled()
		return
	# Keep native D-pad navigation. The stick uses the same focus graph, but
	# consumes all axis events so a held stick can't also fire built-in ui_*.
	if e is InputEventJoypadMotion and e.axis in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y]:
		get_viewport().set_input_as_handled()
		if using_pad and e.device==Profile.input_source.pad_id:
			var direction:=pad_nav.step(e)
			if direction:_move_pad(direction)
		return
	# Sliders handle keyboard arrows internally, but a joypad press can fall
	# through to their +/- neighbours before the slider polls the held key.
	if e is InputEventJoypadButton and e.button_index in [JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT] and get_viewport().gui_get_focus_owner() is HSlider:
		get_viewport().set_input_as_handled()
		if e.pressed:_move_pad(KEY_LEFT if e.button_index==JOY_BUTTON_DPAD_LEFT else KEY_RIGHT)
		return
	if e.is_action_pressed("ui_cancel") or (e is InputEventJoypadButton and e.pressed and e.button_index==JOY_BUTTON_B):
		get_viewport().set_input_as_handled()
		act("back")
		return
	if page=="home" and e is InputEventJoypadButton and e.button_index in [JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER]:
		get_viewport().set_input_as_handled()
		if e.pressed and not more_panel.visible:
			menu_audio.command(page,"routes")
			show_page("routes","relay" if e.button_index==JOY_BUTTON_RIGHT_SHOULDER else "stage"+str(_campaign_stage()))
		return
	if page in ["settings","pilot","operations"] and e is InputEventKey and e.pressed and not e.echo and e.keycode in [KEY_Q,KEY_E]:
		get_viewport().set_input_as_handled()
		board.cycle(-1 if e.keycode==KEY_Q else 1)
		return
	if page in ["settings","pilot","operations","routes","explore"]:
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
			elif board.selected==ROUTES.SHADOW and get_viewport().gui_get_focus_owner()==buttons.headstart:act("headstart")
			elif get_viewport().gui_get_focus_owner() in board.rivals:get_viewport().gui_get_focus_owner().pressed.emit()
			elif not buttons.fly.disabled:act("fly")
			else:hangar_audio.denied()
			return
	if page=="liveries" and accept:
		if get_viewport().gui_get_focus_owner() in board.rows:
			get_viewport().set_input_as_handled()
			if not buttons.equip.disabled:buttons.equip.grab_focus()
			elif not Profile.livery_open(board.selected):hangar_audio.denied()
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
		if page=="bay" and e.keycode in [KEY_Q,KEY_E]:
			get_viewport().set_input_as_handled()
			act("hardware" if e.keycode==KEY_Q else "software")
			return
		if page=="liveries" and e.keycode>=KEY_1 and e.keycode<=KEY_8:
			get_viewport().set_input_as_handled()
			act("paint"+str(e.keycode-KEY_1))
		if page in ["routes","explore"] and e.keycode>=KEY_1 and e.keycode<=KEY_9:
			get_viewport().set_input_as_handled()
			act(board.key_for(e.keycode-KEY_1))

func _unhandled_key_input(e):
	if not e.pressed or e.echo or changing:return
	var count=Systems.MODULES.size() if software else 8
	match e.keycode:
		KEY_ESCAPE:act("back")
		KEY_ENTER,KEY_KP_ENTER:
			if page=="home" and not more_panel.visible:act("fly")
		KEY_F11:act("full")
		KEY_LEFT,KEY_RIGHT:
			if page in ["look","bay"]:act("slot"+str(posmod(selected_slot()+(1 if e.keycode==KEY_RIGHT else -1),count)))
	if page in ["look","bay"] and e.keycode>=KEY_1 and e.keycode<KEY_1+count:act("slot"+str(e.keycode-KEY_1))

