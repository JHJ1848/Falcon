extends RefCounted
## Hangar-only input capture. Buying a plane still uses the fleet confirmation.
const HOLD_SECONDS := .90
const FIT_SECONDS := 2.15
const PREVIEW_HOLD := .36
const FILL := preload("res://menu/hangar/hold.gdshader")
const Tuning := preload("res://menu/tuning.gd")
const Software := preload("res://menu/software.gd")
const Modules := preload("res://systems/avionics.gd")

var hub
var gesture := ""
var device := ""
var elapsed := 0.
var fill := 0.
var fitting := -1.
var quote: Array = []
var meter: ShaderMaterial
var aircraft_title: Control
var caption: Label
var price_label: Label
var balance_label: Label
var estimate: Label
var slot_step: ColorRect
var demo_label: Label
var mode_label: Label
var detail: Label
var status: Label
var rows := []
var metrics := []
var steps := []
var previous: Array = []
var earned := ""
var level_text: Label
var preflight_text := ""
var time_to_clear := 0.
var _rejection := 0.

func _init(menu) -> void:
	hub = menu

func reset() -> void:
	cancel()
	fitting = -1.
	fill = 0.
	quote.clear()
	clear_details()
	aircraft_title = null
	demo_label = null
	mode_label = null
	balance_label = null
	status = null
	detail = null
	time_to_clear = 0.
	_rejection = 0.

func clear_details() -> void:
	meter = null
	caption = null
	price_label = null
	estimate = null
	slot_step = null
	level_text = null
	rows.clear()
	metrics.clear()
	steps.clear()

func display_bar() -> void:
	var center_x := 282 if hub.page=="bay" else 353
	hub.key_button(hub.screen,"center",center_x,614,112,48,"复位","orbit",false,16,"复位视角",17)
	var mode: Button = hub.key_button(hub.screen,"test_mode",562,614,139,48,"","",false,16,"切换测试阶段  T",17)
	hub.icon(mode,"cycle",16,14,20,20,hub.SKY)
	mode_label = hub.label(mode,42,0,87,48,"全程",16,hub.INK,hub.bold,HORIZONTAL_ALIGNMENT_CENTER)
	var play: Button = hub.key_button(hub.screen,"test",711,614,161,48,"","",false,16,"点按演示，长按持续运行  V",17)
	hub.icon(play,"play",17,14,20,20,hub.SKY)
	demo_label = hub.label(play,39,0,111,48,"功能演示",16,hub.INK,hub.bold,HORIZONTAL_ALIGNMENT_CENTER)
	if hub.page=="look":
		mode.position.x = 475
		play.position.x = 624
	status = hub.label(hub.screen,281,551,591,29,"",16,hub.SKY,hub.bold,HORIZONTAL_ALIGNMENT_CENTER)
	detail = hub.label(hub.screen,275,579,604,24,"",14,hub.MUTED,hub.regular,HORIZONTAL_ALIGNMENT_CENTER)
	for line in [status, detail]:
		line.add_theme_color_override("font_shadow_color",Color(.0,.015,.024,.94))
		line.add_theme_constant_override("shadow_outline_size",3)
	update_bar()

func update_bar() -> void:
	var display = hub.view
	if not is_instance_valid(display) or not is_instance_valid(status):return
	var showing := not is_instance_valid(hub.receipt)
	if is_instance_valid(aircraft_title):aircraft_title.visible=not display.camera.pilot_view
	status.visible = showing
	detail.visible = showing
	var colour:Color=hub.AMBER if _rejection>0. else hub.SKY
	if status.get_theme_color("font_color")!=colour:status.add_theme_color_override("font_color",colour)
	var playing: bool = display.testing()
	L10n.assign(mode_label,display.mode_name())
	L10n.assign(demo_label,"持续运行" if gesture=="test" and elapsed>=PREVIEW_HOLD else ("重新演示" if playing else "功能演示"))
	if fitting>=0.:
		L10n.assign(status,"正在写入飞控程序" if hub.software else display.fitting_status())
	elif gesture=="upgrade":
		L10n.assign(status,"长按升级    %d%%     /     松开取消"%int(fill*100.))
	elif _rejection>0.:
		L10n.assign(status,"已满级" if quote.size()==5 and quote[4]<=0 else "余额不足，未扣款")
	elif time_to_clear>0.:
		L10n.assign(status,earned)
	else:
		L10n.assign(status,display.status_text())
	detail.visible = showing and not (playing or fitting>=0. or not gesture.is_empty() or time_to_clear>0.)
	L10n.assign(detail,"右摇杆旋转    /    L3 侧栏" if hub.using_pad else ("滑动旋转    /    轻触部件查看性能" if Profile.touch_ui else "拖动旋转    /    滚轮缩放    /    双击隐藏界面"))

func bind_button(button:Button, action:String, price:int, available:bool) -> void:
	var pane := ColorRect.new()
	meter = ShaderMaterial.new()
	meter.shader = FILL
	pane.material = meter
	hub.box(button,pane,0,0,282,66)
	button.move_child(pane,1)
	preflight_text = ("长按"+action) if available and price<=Profile.credits else action
	caption = hub.label(button,54,0,96 if available else 193,66,preflight_text,18,hub.DARK,hub.bold)
	if available:
		price_label = hub.label(button,142,0,121,66,Tuning.credits(price),18,hub.DARK,hub.mono,HORIZONTAL_ALIGNMENT_RIGHT)
	button.accessibility_name = L10n.ui(preflight_text + ("  "+Tuning.credits(price) if available else ""))
	if available and price<=Profile.credits:
		button.tooltip_text = L10n.ui("按住 0.9 秒，松开或移出取消")

func _quote() -> Array:
	var frame: int = Profile.active
	var index: int = hub.selected_slot()
	var soft: bool = hub.software
	var level: int = Profile.software[frame][index] if soft else Profile.levels[frame][index]
	var price: int = Profile.software_cost(frame,index) if soft else int(Profile.row(frame,index).cr)
	return [frame,soft,index,level,price]

func _begin(id:String, source:String) -> void:
	if fitting>=0. or not gesture.is_empty():return
	time_to_clear = 0.
	_rejection = 0.
	gesture = id
	device = source
	elapsed = 0.
	if id=="test":
		hub.view.start_demo(true)
	else:
		quote = _quote()
		fill = 0.
		hub.view.start_charge()
		hub.hangar_audio.hold(0.,hub.software,hub.selected_slot())

func _release() -> void:
	if gesture=="test":
		hub.view.release_demo(elapsed>=PREVIEW_HOLD)
		gesture = ""
	elif gesture=="upgrade":
		cancel()

func cancel() -> void:
	if gesture=="upgrade":
		hub.hangar_audio.cancel_hold()
		if is_instance_valid(caption):L10n.assign(caption,preflight_text)
	elif gesture=="test" and is_instance_valid(hub.view):
		hub.view.release_demo(true)
	gesture = ""
	device = ""
	elapsed = 0.

# Capture the initiating device, including keyboard and pad releases. A Button's
# normal pressed signal must not buy anything, including after a drag back inside.
func handle(e:InputEvent) -> bool:
	if hub.page not in ["bay","look"]:return false
	if e is InputEventKey and e.keycode==KEY_H:
		if e.pressed and not e.echo:toggle_instruments()
		return true
	if hub.view.clean:
		# A hidden button cannot acquire a pointer or pay for anything. Only
		# inspection shortcuts remain active until the instruments are back.
		if e.is_action_pressed("ui_cancel") or (e is InputEventJoypadButton and e.button_index==JOY_BUTTON_B and e.pressed):
			toggle_instruments()
			return true
		if e is InputEventKey and e.keycode==KEY_V:
			if not e.echo:
				if e.pressed:_begin("test","key"+str(KEY_V))
				elif gesture=="test":_release()
			return true
		if e is InputEventMouseButton or e is InputEventMouseMotion:return false
		if e is InputEventKey and (e.keycode==KEY_T or e.keycode in [KEY_LEFT,KEY_RIGHT,KEY_F11] or e.keycode>=KEY_1 and e.keycode<=KEY_8):
			if e.keycode==KEY_T:
				if e.pressed and not e.echo:hub.act("test_mode")
				return true
			return false
		return e is InputEventKey or e is InputEventJoypadButton
	if e is InputEventMouseMotion and device=="mouse" and not gesture.is_empty():
		if not hub.buttons[gesture].get_global_rect().has_point(e.position):cancel()
		return true
	var id := ""
	var source := ""
	var down := false
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		source = "mouse"
		down = e.pressed
		if down:
			for target in ["upgrade","test"]:
				if hub.buttons.has(target) and hub.buttons[target].is_visible_in_tree() and hub.buttons[target].get_global_rect().has_point(e.position):
					id = target
					break
	elif e is InputEventKey and e.keycode in [KEY_V,KEY_T,KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:
		if e.keycode==KEY_T:
			if e.pressed and not e.echo:hub.act("test_mode")
			return true
		source = "key"+str(e.keycode)
		down = e.pressed
		if e.echo:return source==device
		if e.keycode==KEY_V:id="test"
	elif e is InputEventJoypadButton and e.button_index==JOY_BUTTON_A:
		source = "pad"+str(e.device)
		down = e.pressed
	else:
		return false
	if not down:
		if source!=device:return false
		_release()
		device = ""
		return true
	if source!="mouse" and id.is_empty():
		var focused = hub.get_viewport().gui_get_focus_owner()
		for target in ["upgrade","test"]:
			if hub.buttons.has(target) and hub.buttons[target].is_visible_in_tree() and hub.buttons[target]==focused:id=target
	if id.is_empty():return false
	if source=="mouse" and (hub.view.dragging or hub.view.panning):return true
	# A request to test takes priority over any incomplete purchase. No
	# second device can pay while a sustained test is held down.
	if not gesture.is_empty():
		if id=="test" and gesture=="upgrade":cancel()
		else:return true
	var button:Button = hub.buttons[id]
	if button.disabled or fitting>=0.:
		if id=="upgrade" and fitting<0.:
			quote=_quote()
			_rejection=1.25
			hub.hangar_audio.denied()
		return true
	button.grab_focus()
	_begin(id,source)
	return true

func toggle_instruments() -> void:
	cancel()
	hub.view.toggle_clean()
	hub.screen.visible=not hub.view.clean
	if hub.screen.visible:
		hub.buttons["slot"+str(hub.selected_slot())].grab_focus()

func _commit() -> void:
	# Re-check the exact displayed price and level at the commit boundary.
	if quote!=_quote() or hub.page!="bay" or not hub.buttons.upgrade.is_visible_in_tree() or quote[4]<=0:
		cancel()
		if hub.page=="bay":hub.refresh_parts()
		return
	var frame:int=quote[0]
	var index:int=quote[2]
	var next_level:int=quote[3]+1
	var soft:bool=quote[1]
	previous = Software.comparison(frame,index,true) if soft else Tuning.comparison(frame,index,true)
	var success:bool=Profile.upgrade_software(frame,index) if soft else Profile.upgrade(frame,index)
	if not success:
		cancel()
		hub.hangar_audio.denied()
		_rejection=1.25
		hub.refresh_parts()
		return
	gesture=""
	fill=0.
	fitting=0.
	hub.hangar_audio.installed(soft,index,next_level)
	hub.view.install(soft,index,next_level)
	L10n.assign(caption,"安装中" if soft else "改装中")
	L10n.assign(price_label,"LV.%d"%next_level)
	hub.buttons.upgrade.disabled = true
	if is_instance_valid(balance_label):L10n.assign(balance_label,Tuning.credits(Profile.credits))
	if is_instance_valid(estimate):L10n.assign(estimate,"已扣除    "+Tuning.credits(quote[4]))
	var title:String = Modules.MODULES[index].title if soft else ("吸波涂层" if index==7 else Profile.catalog[frame].parts[index].name)
	earned = "%s  LV.%d    /    %s  %s"%[title,next_level,previous[0][0],previous[0][1]]

func _roll(k:float) -> void:
	for row in rows:
		var stat:Dictionary=row[2]
		var value := lerpf(float(stat.current),float(stat.next),k)
		L10n.assign(row[0],"%d"%roundi(value)+(" "+stat.unit if stat.unit!="" else ""))
		row[1].size.x = 274.*value/stat.max
	for n in mini(metrics.size(),previous.size()):
		var text:String=previous[n][1]
		var pair:=text.split("  →  ")
		if pair.size()!=2:continue
		var unit_index:=pair[1].find(" ")
		if unit_index<0:continue
		var decimals:=pair[0].get_slice(".",1).length() if "." in pair[0] else 0
		var format:="%%.%df"%decimals
		L10n.assign(metrics[n],format%lerpf(pair[0].to_float(),pair[1].to_float(),k)+pair[1].substr(unit_index))
	if steps.size()>quote[3]:
		steps[quote[3]].color=Color(1,1,1,.18).lerp(hub.SKY,k)
	if is_instance_valid(slot_step):slot_step.color=Color(hub.DARK,.24).lerp(hub.DARK,k)
	if is_instance_valid(level_text):
		L10n.assign(level_text,"LV.%d"%(int(quote[3])+int(k>.36)))
		level_text.modulate=Color.WHITE.lerp(hub.SKY,sin(PI*k))
		level_text.scale=Vector2.ONE*(1.+.09*sin(PI*k))

func finish_now() -> void:
	cancel()
	_rejection=0.
	fill=0.
	time_to_clear=0.
	hub.view.set_charge(0.)
	if fitting>=0.:
		hub.hangar_audio.end_fit()
		hub.view.set_fitting(1.)
		fitting=-1.
		hub.view.end_fit()

func advance(dt:float) -> void:
	if hub.page not in ["bay","look"] or not is_instance_valid(hub.view):return
	var fit_delta:=dt
	time_to_clear=maxf(0.,time_to_clear-dt)
	_rejection=maxf(0.,_rejection-dt)
	if not gesture.is_empty():
		if device!="mouse" and device!="key"+str(KEY_V) and not hub.buttons[gesture].has_focus():
			cancel()
		else:elapsed+=dt
	if gesture=="upgrade":
		fill = minf(1.,elapsed/HOLD_SECONDS)
		hub.view.set_charge(fill)
		hub.hangar_audio.hold(fill,hub.software,hub.selected_slot())
		if fill>=1.:
			# The first part of this frame still belongs to the held gesture.
			fit_delta=clampf(elapsed-HOLD_SECONDS,0.,dt)
			_commit()
	elif fill>0.:
		fill=move_toward(fill,0.,dt*5.7)
		hub.view.set_charge(fill)
	if fitting>=0.:
		fitting=minf(1.,fitting+fit_delta/(.92 if hub.software else FIT_SECONDS))
		hub.view.set_fitting(fitting)
		hub.hangar_audio.fittings.advance(fitting,hub.hangar_audio.audible())
		if fitting>.69:_roll(smoothstep(.69,.985,fitting))
		if fitting>=1.:
			hub.view.end_fit()
			fitting=-1.
			time_to_clear=2.4
			hub.refresh_parts()
			var focus:Button=hub.buttons.upgrade
			if focus.disabled or not hub.details_open:focus=hub.buttons["slot"+str(hub.selected_slot())]
			if hub.screen.visible:focus.grab_focus()
	if is_instance_valid(meter):
		meter.set_shader_parameter("fill",fill)
		meter.set_shader_parameter("lock",fitting)
	update_bar()
