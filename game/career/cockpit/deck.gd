extends Node3D
# All children are in eye space. Only draw the avionics texture when this
# station is actually in use. There is no independent _process callback.
const Housing = preload("res://career/cockpit/structure.gd")
const Avionics = preload("res://career/cockpit/display.gd")
var controls := preload("res://career/cockpit/hotas.gd").new()
var visor := preload("res://career/cockpit/visor.gd").new()
var optics:=preload("res://career/cockpit/optics.gd").new()
var sensor:=preload("res://career/cockpit/sensor.gd").new()
var standby:=ShaderMaterial.new()
var sensor_mode:=0
var inspecting:=false
var focus:=0.
var game
var mode := 0
var atlas := SubViewport.new()
var display := Avionics.new()
var combiner := ShaderMaterial.new()
var _interval := 1. / 30.
var _elapsed := 1.

func setup(flight):
	game = flight
	mode = Profile.cockpit_mode
	if get_node("/root/Profile").low_fx(): _interval = 1. / 20.
	atlas.name = "Avionics"
	atlas.disable_3d = true
	atlas.size = Vector2i(1000,400) if Profile.low_fx() else Vector2i(1600,640)
	atlas.render_target_update_mode = SubViewport.UPDATE_DISABLED
	atlas.gui_disable_input = true
	atlas.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	add_child(atlas)
	display.scale = Vector2(atlas.size) / Vector2(800.,320.)
	atlas.add_child(display)
	display.aviation=game.cockpit_aviation
	display.set_palette(Profile.logbook.instrument_colors(game.airframe))
	var lcd:=optics.panel(atlas)
	combiner.shader = preload("res://career/cockpit/combiner.gdshader")
	standby.shader=preload("res://career/cockpit/standby.gdshader")
	Housing.new().build(self, lcd, combiner if mode==1 else null,standby)
	controls.build(self)
	optics.install(self,game.sun,atlas)
	add_child(sensor)
	add_child(visor)
	visibility_changed.connect(_changed)
	advance(0.)

func suspend():
	set_inspection(false)
	visor.hide()
	sensor.clear()
	atlas.render_target_update_mode=SubViewport.UPDATE_DISABLED

func _changed():
	controls.reset()
	visor.hide()
	_elapsed = 1.
	if not is_visible_in_tree():
		suspend()
		focus=0.
		sensor_mode=0

func set_inspection(on:bool):
	if inspecting==on:return
	inspecting=on
	display.pad_focus(on and Profile.pad_hint)
	if on:
		sensor_mode=0
		game.flight_input.clear_pointer()
	if Profile.touch_ui or Profile.isolated or DisplayServer.get_name()=="headless":return
	if on:Input.mouse_mode=Input.MOUSE_MODE_CONFINED
	elif game.flight_input.enabled and game.get_window().has_focus():
		Input.mouse_mode=Input.MOUSE_MODE_CAPTURED if Profile.steering_mode==Profile.Steering.DIRECT else Input.MOUSE_MODE_CONFINED

func cycle_sensor():
	set_inspection(false)
	sensor_mode=(sensor_mode+1)%3

func cycle_layout():
	display.cycle_layout()
	_elapsed=1.

func panel_uv(screen_position:Vector2)->Vector2:
	# Reverse the camera projection against the actual 3-D LCD plane.
	var camera:Camera3D=game.cam
	var inv:=global_transform.affine_inverse()
	var eye:Vector3=inv*camera.project_ray_origin(screen_position)
	var ray:Vector3=inv.basis*camera.project_ray_normal(screen_position)
	if ray.z>=-.001:return Vector2.INF
	var plane:=Housing.LCD_Z*.001
	var p:=eye+ray*((-plane-eye.z)/ray.z)
	var projected:=Vector2(p.x,-p.y)*(Housing.FOCAL/plane)-Vector2(0.,Housing.EYE_RISE)
	return (projected-Housing.DISPLAY.position)/Housing.DISPLAY.size

func panel_button(button:int)->bool:
	if not inspecting:return false
	if button==JOY_BUTTON_B:
		set_inspection(false)
		return true
	if display.navigate_panel(button):
		_elapsed=1.
		return true
	return false

func panel_input(e:InputEvent)->bool:
	if not inspecting:return false
	var mouse:=e is InputEventMouseButton
	var touch:=e is InputEventScreenTouch
	if not mouse and not touch:return e is InputEventMouseMotion
	if not e.pressed:return mouse
	if mouse and e.button_index==MOUSE_BUTTON_RIGHT:
		set_inspection(false)
		return true
	if mouse and e.button_index!=MOUSE_BUTTON_LEFT:return true
	var hit:=press_at(e.position)
	return mouse or hit

func press_at(at:Vector2)->bool:
	if not inspecting or focus<.6:return false
	var hit:bool=display.panel_press(panel_uv(at))
	if hit:_elapsed=1.
	return hit

func advance(dt:float):
	if not is_visible_in_tree(): return
	controls.advance(game.pilot, dt)
	if inspecting and (display.pad_slot>=0)!=Profile.pad_hint:display.pad_focus(Profile.pad_hint)
	optics.update(self)
	# The visor must track every head movement even when the LCD runs at 20 Hz.
	var active:=sensor_mode if not (game.hide_instruments or game.paused or game.crash or game.pilot.failed or game.pilot.victory) else 0
	sensor.sample(self,active)
	visor.sensor_mode=active
	visor.sample(display, basis, game)
	_elapsed += dt
	if _elapsed < _interval: return
	_elapsed = fposmod(_elapsed, _interval)
	var p = game.pilot
	var height:float=p.actual.y-game.airfield.deck_height(p.actual)
	if game.airfield.on_ground():height=0.
	display.sample(p,height,game.run,game.ship.global_basis.orthonormalized())
	display.navigation(game)
	standby.set_shader_parameter("attitude",Vector2(display.roll,display.pitch))
	atlas.render_target_update_mode = SubViewport.UPDATE_ONCE

func _exit_tree():
	set_inspection(false)
	optics.detach()
