extends "res://career/free/session.gd"
## A short qualification using the same aircraft, field and 120 Hz integrator as free flight.
const Style=preload("res://platform/skin.gd")
const REQUIRED=5.
var ui:=Style.new()
var grade:=0.
var passed:=false
var _badge:Panel
var _label:Label
var _bar:ProgressBar
var _layer:Control
var _finish_board:Panel
var _skip_warp:=false
func select_flight():
	super.select_flight()
	stage.name="离舰考核"
func create_panel():
	return preload("res://platform/academy_panel.gd").new()
func arm_controls():
	super.arm_controls()
	if flight_input.enabled and not Profile.touch_ui and DisplayServer.get_name()!="headless":
		_skip_warp=Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED
		Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
func disarm_controls():
	super.disarm_controls()
	if not Profile.touch_ui:Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	_skip_warp=false
func input_vector():
	var command=super.input_vector()
	flight_input.pointer*=exp(-3.6*STEP)
	return command
func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready() and not leaving and not passed and is_instance_valid(overlay) and not overlay.visible and not paused and not pilot.failed:action("pause")

func _ready():
	Profile.steering_mode=Profile.Steering.DIRECT
	Profile.quick_start=false
	Profile.free_variant=0
	Profile.survey=[7,7,7]
	super._ready()
	get_window().title="夜隼   /   飞行学院   ·   离舰考核"
	var layer:=CanvasLayer.new()
	layer.layer=12
	add_child(layer)
	_layer=Control.new()
	layer.add_child(_layer)
	_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_badge=ui.pane(_layer,0,0,360,54,Color("051724e5"))
	_label=ui.text(_badge,10,0,340,48,"",17,Style.SKY,true,HORIZONTAL_ALIGNMENT_CENTER)
	_bar=ui.bar(_badge,14,45,332,3,0.)
	_layer.resized.connect(_place)
	_place()
	_hint()
func _place():
	if not _layer:return
	_badge.position=Vector2((_layer.size.x-360.)*.5,26.)
	if _finish_board:_finish_board.position=(_layer.size-_finish_board.size)*.5
func _hint():
	if not _badge:return
	_badge.visible=not paused and not pilot.failed and not passed and not leaving
	if not _badge.visible:return
	if not airfield.enroute:
		var throttle:String="按住 RT" if controller.device>=0 else flight_input.power_hint()
		var lift:String=("左杆下拉" if Profile.invert_y else "左杆上推") if controller.device>=0 else flight_input.rotate_hint()
		_label.text="离舰考核    /    "+throttle+"加速" if not airfield.vr else "现在抬头    /    "+lift
	elif pilot.actual.y<25.:_label.text="轻抬机头    /    高度达到 25 米"
	elif absf(pilot.bank)>.56:_label.text="左右修正    /    回正机翼"
	elif absf(pilot.gamma)>.42:_label.text="收小俯仰    /    平稳爬升"
	else:_label.text="保持平稳    /    %.1f 秒"%maxf(0.,REQUIRED-grade)
	_bar.value=grade/REQUIRED
func _simulate(command:Vector4):
	super._simulate(command)
	if passed or pilot.failed or not airfield.enroute:return
	if pilot.actual.y>=25. and absf(pilot.bank)<=.56 and absf(pilot.gamma)<=.42 and pilot.speed>45.:
		grade+=STEP
	else:grade=0.
	if grade>=REQUIRED:
		passed=true
		Wings.certify()
		_award.call_deferred()
func reset(auto:bool):
	grade=0.
	super.reset(auto)
func _award():
	if leaving or not is_inside_tree():return
	paused=true
	disarm_controls()
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	_muffle(true)
	signals.pulse(-8.,1.12,true)
	_badge.hide()
	ui.rule(_layer,0,0,8192,4320,Color("03121e74"))
	_finish_board=ui.pane(_layer,0,0,482,249,Color("081e2df7"),14,Style.EDGE,14)
	_place()
	ui.icon(_finish_board,"medal",32,29,25,Style.GOLD)
	ui.text(_finish_board,69,21,365,39,"飞行学院     /     考核通过",16,Style.GOLD,true)
	ui.text(_finish_board,31,66,420,53,"舰载资格已取得",31,Style.INK,true)
	ui.text(_finish_board,33,123,427,39,"现在可以驾驶 XF-42，前往海燕平台。",17,Style.MUTED)
	var b:=ui.button(_finish_board,"return",32,179,419,46,"前往第二个回波",_return,"primary")
	b.grab_focus()
func _process(dt):
	if passed:return
	super._process(dt)
	_hint()
func _return():
	if leaving:return
	Wings.focus_id="wing"
	Wings.section="home"
	release_scene()
	Wings.leave_module()
func _input(event):
	if _skip_warp and event is InputEventMouseMotion:
		_skip_warp=false
		if event.relative.length()>240.:
			get_viewport().set_input_as_handled()
			return
	if passed:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER,KEY_KP_ENTER,KEY_ESCAPE]:
			get_viewport().set_input_as_handled()
			_return()
		return
	super._input(event)
func _unhandled_key_input(event):
	if not passed:super._unhandled_key_input(event)
func _unhandled_input(event):
	if not passed:super._unhandled_input(event)
func action(id:String):
	if id in ["home","bay","routes","explore","operations","pilot"]:_return()
	elif not passed:
		super.action(id)
		if id in ["pause","resume"]:Wings.module_pause(paused)
func _menu(_page:String):_return()
func close_player(_status=0):_return()
func _exit_tree():
	super._exit_tree()
	Wings.detach(self)
