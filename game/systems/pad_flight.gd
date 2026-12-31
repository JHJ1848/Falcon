extends "res://career/instrument_style.gd"
## Button priority: menus > readout focus > flight. Only the player pressing
## Back / View can open the shortcuts. No simulated keyboard input is sent.
const Navigation=preload("res://systems/pad_navigation.gd")
const DIR={JOY_BUTTON_DPAD_UP:KEY_UP,JOY_BUTTON_DPAD_DOWN:KEY_DOWN,
	JOY_BUTTON_DPAD_LEFT:KEY_LEFT,JOY_BUTTON_DPAD_RIGHT:KEY_RIGHT}
const DECK_KEYS={JOY_BUTTON_DPAD_UP:KEY_F7,JOY_BUTTON_DPAD_DOWN:KEY_F10,
	JOY_BUTTON_DPAD_LEFT:KEY_F6,JOY_BUTTON_DPAD_RIGHT:KEY_F8}
var _stick:=Navigation.new()
var _panel:Control
var _message:=""
var _time_left:=0.
var _state:=""
var _sheet:=surface(Color("091924f5"),Color("637884"),14)
var _keycap:=surface(Color("213849"),Color("698495"),6)
var _held:={}
var _owner:=-1

func _ready():
	mouse_filter=MOUSE_FILTER_IGNORE
	Profile.input_source.pad_lost.connect(_on_lost)
	Profile.activity_changed.connect(_activity)
	hide()

func _activity(active:bool):
	if active:return
	_held.clear()
	_stick.reset()
	game.controller.cancel_shortcuts()
	_display("")

func airfield_key(button:int):
	match button:
		JOY_BUTTON_DPAD_UP:game.airfield.command(KEY_I)
		JOY_BUTTON_DPAD_DOWN:game.airfield.command(KEY_L)
		JOY_BUTTON_DPAD_LEFT:game.airfield.command(KEY_N)
		JOY_BUTTON_DPAD_RIGHT:game.airfield.command(KEY_ENTER)

func _on_lost(id:int):
	if game.leaving or game.controller.device!=id:return
	game.controller.release_pad()
	_stick.reset()
	_held.clear()
	if game.pilot.failed or game.pilot.victory or game.demo:return
	if game.classic:
		if not game.classic_paused:game.pause_classic(true)
	elif not game.paused and not game.supply and not game.transition:
		game.action("pause")
	notify("手柄已断开，请重新连接或改用键鼠")

func notify(text:String):
	_message=text
	_time_left=2.4
	_display("notice")

func _display(id:String):
	if _state==id and id not in ["retry","notice"]:return
	_state=id
	visible=not id.is_empty()
	queue_redraw()

func _lock_panel():
	if is_instance_valid(_panel) and _panel.visible:
		_stick.lock_current()
		game.controller.cancel_shortcuts()
		if _time_left<=0.:_display("")

func watch(panel:Control):
	_panel=panel
	panel.visibility_changed.connect(_lock_panel)
	_lock_panel()

func skill_cap(slot:int)->String:
	if not game.classic and (game.expedition or game.operation or game.stage.get("shadow",false)):
		return "+"+Profile.input_source.cap("LB" if slot==0 else "RB")
	return Profile.input_source.cap("RB" if slot==0 else "R3")

func _menu(e:InputEvent)->bool:
	var code:=0
	if e is InputEventJoypadMotion:
		code=_stick.step(e)
	elif e is InputEventJoypadButton and e.pressed:
		code=DIR.get(e.button_index,0)
		match e.button_index:
			JOY_BUTTON_A:
				game.controller.consume_confirm()
				var focus:=get_viewport().gui_get_focus_owner()
				if focus is Button and _panel.is_ancestor_of(focus) and focus.is_visible_in_tree() and not focus.disabled:
					focus.pressed.emit()
				else:_panel.pad_move(KEY_DOWN)
			JOY_BUTTON_X:
				if not game.classic and game.result_shown:game.recording.open()
			JOY_BUTTON_B,JOY_BUTTON_START:
				if not game.classic:game._menu_key()
				elif not _panel.back():game.pause_classic(false)
	if code:_panel.pad_move(code)
	return true

func _chord(key:int):
	match key:
		JOY_BUTTON_LEFT_SHOULDER:game.use_system(KEY_Q)
		JOY_BUTTON_RIGHT_SHOULDER:game.use_system(KEY_E)
		JOY_BUTTON_LEFT_STICK:game.use_system(KEY_T)
		JOY_BUTTON_X:
			if not game.classic:
				if is_instance_valid(game.deck):game.deck.set_inspection(false)
				game.viewmode=0 if game.viewmode==4 else 4
		JOY_BUTTON_Y:
			if not game.classic:game.recording.open()
		JOY_BUTTON_RIGHT_STICK:
			if not game.classic:game.photo.open()
		JOY_BUTTON_A:
			game.controller.consume_confirm()
			if not game.classic:
				game.viewmode=4
				game.cockpit_action(KEY_F9)
		_:
			if key in DECK_KEYS and not game.classic and game.viewmode==4:
				game.cockpit_action(DECK_KEYS[key])

## A modal (chart, photo, replay) can consume the release of its opening
## button. Retire it here, before any modal receives the event.
func observe_release(e:InputEvent):
	if _owner!=game.controller.device:
		_owner=game.controller.device
		_held.clear()
		_stick.reset()
	if e is InputEventJoypadButton and not e.pressed and e.device==_owner:
		_held.erase(e.button_index)

func handle(e:InputEvent)->bool:
	if not (e is InputEventJoypadButton or e is InputEventJoypadMotion):return false
	if Profile.interrupted or e.device<0:return true
	var pad=game.controller
	if e.device!=pad.device:return true
	if e is InputEventJoypadButton and e.pressed:
		if _held.has(e.button_index):return true
		_held[e.button_index]=true
	if _panel and _panel.visible:return _menu(e)
	if not game.classic and game.transition:return true
	if not e is InputEventJoypadButton:return false
	var key:int=e.button_index
	if not e.pressed:
		if key==JOY_BUTTON_BACK and pad.modifier:
			var tapped:bool=not pad.chord_used and pad.modifier_age<pad.SHORTCUT_HOLD
			pad.cancel_shortcuts()
			_display("")
			if tapped:
				pad.toggle()
				notify("手柄振动已开启" if pad.enabled else "手柄振动已关闭")
		elif key==JOY_BUTTON_Y:
			pad.retrying=false
			pad.retry_age=0.
			if _state=="retry":_display("")
		return true
	if not game.classic and is_instance_valid(game.deck) and game.deck.inspecting and not pad.modifier:
		if game.deck.panel_button(key):
			if key==JOY_BUTTON_A:pad.consume_confirm()
			return true
		if key==JOY_BUTTON_X:game.deck.set_inspection(false)
	if key==JOY_BUTTON_BACK:
		if game.flight_input.enabled:
			pad.cancel_shortcuts()
			pad.modifier=true
		return true
	if pad.modifier and key!=JOY_BUTTON_START:
		pad.chord_used=true
		_chord(key)
		if _state=="chords":queue_redraw()
		return true
	if key==JOY_BUTTON_Y:
		if game.pilot.failed or game.pilot.victory or game.demo:
			game.reset(game.classic and not game.demo)
		elif game.flight_input.enabled:
			pad.retrying=true
			pad.retry_age=0.
		return true
	if not game.classic and game.demo and key==JOY_BUTTON_A:
		pad.consume_confirm()
		game.reset(false)
		return true
	if key==JOY_BUTTON_A and (game.airfield.phase in [game.airfield.Phase.HOLD,game.airfield.Phase.PARKED] or game.pilot.failed or game.pilot.victory):
		pad.consume_confirm()
	if key in [JOY_BUTTON_RIGHT_SHOULDER,JOY_BUTTON_RIGHT_STICK] and game.flight_input.enabled:
		if game.classic or not (game.operation or game.expedition or game.stage.get("shadow",false)):
			game.use_system(KEY_Q if key==JOY_BUTTON_RIGHT_SHOULDER else KEY_E)
			return true
	return false

## Called in real frame time, before any slow motion or physics substeps.
func advance(dt:float)->bool:
	var pad=game.controller
	_time_left=maxf(0.,_time_left-dt)
	if not game.flight_input.enabled or Profile.interrupted or not Profile.pad_hint:
		pad.cancel_shortcuts()
	if pad.retrying:
		pad.retry_age+=minf(dt,.12)
		_display("retry")
		if pad.retry_age>=pad.RETRY_HOLD:
			pad.cancel_shortcuts()
			_display("")
			game.reset(false)
			return true
	elif pad.modifier:
		pad.modifier_age+=minf(dt,.12)
		if pad.modifier_age>=pad.SHORTCUT_HOLD:_display("chords")
	elif game.flight_input.enabled and not game.classic and is_instance_valid(game.deck) and game.deck.inspecting and Profile.pad_hint:
		_display("inspect")
	elif _time_left>0.:
		if _state!="notice":_display("notice")
	elif visible:_display("")
	return false

func _draw():
	if _state=="":return
	var bounds:Rect2=Layout.safe(size)
	var pad=game.controller
	if _state=="chords":
		var pairs:=[["LB","技能一"],["RB","技能二"],["L3","自动油门"]]
		if not game.classic:
			pairs.append_array([["X","切换座舱"],["A","聚焦主屏"],["Y","回放"],["R3","摄影"]])
			if game.viewmode==4:
				pairs.append_array([["↑","夜视 / 透视"],["↓","仪表单位"],["←","显示方式"],["→","主屏布局"]])
		var width:=minf(286.,bounds.size.x*.38)
		var box:=Rect2(bounds.position+Vector2(22.,(bounds.size.y-72.-36.*pairs.size())*.5),Vector2(width,72.+36.*pairs.size()))
		draw_style_box(_sheet,box)
		readout_text(box.position+Vector2(18.,33.),width-36.,"手柄快捷操作",18,INK,bold)
		for i in pairs.size():
			var here:=box.position+Vector2(17.,54.+i*36.)
			draw_style_box(_keycap,Rect2(here,Vector2(46,27)))
			readout_text(here+Vector2(0,19),46.,Profile.input_source.cap(pairs[i][0]),15,PHOSPHOR,bold,HORIZONTAL_ALIGNMENT_CENTER)
			readout_text(here+Vector2(60.,19.),width-89.,pairs[i][1],16,INK,regular)
		return
	var message:=_message
	if _state=="retry":message=Profile.binding_hint("按住 Y 重新起飞")
	if _state=="inspect":message=Profile.binding_hint("← →  选窗口    A  放大    ↓  换页    LB / RB  换位    ↑  布局    B  退出")
	var width:=minf(806. if _state=="inspect" else 392.,bounds.size.x-40.)
	var y:=bounds.end.y-70. if _state=="inspect" else bounds.position.y+22.
	var box:=Rect2(Vector2(bounds.get_center().x-width*.5,y),Vector2(width,49.))
	draw_style_box(_sheet,box)
	readout_text(box.position+Vector2(12.,30.),width-24.,message,16,INK,bold,HORIZONTAL_ALIGNMENT_CENTER)
	if _state=="retry":
		var start:=box.position+Vector2(16.,42.)
		draw_line(start,start+Vector2((width-32.)*minf(1.,pad.retry_age/pad.RETRY_HOLD),0.),AMBER,3.)
