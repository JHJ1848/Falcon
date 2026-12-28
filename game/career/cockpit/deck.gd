extends Node3D
# All children are in eye space. Only draw the avionics texture when this
# station is actually in use. There is no independent _process callback.
const Housing = preload("res://career/cockpit/structure.gd")
const Avionics = preload("res://career/cockpit/display.gd")
var game
var atlas := SubViewport.new()
var display := Avionics.new()
var combiner := ShaderMaterial.new()
var _interval := 1. / 30.
var _elapsed := 1.

func setup(flight):
	game = flight
	if get_node("/root/Profile").low_fx(): _interval = 1. / 20.
	atlas.name = "Avionics"
	atlas.disable_3d = true
	atlas.size = Vector2i(1632, 272)
	atlas.render_target_update_mode = SubViewport.UPDATE_DISABLED
	atlas.gui_disable_input = true
	atlas.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	add_child(atlas)
	display.scale = Vector2(2., 2.)
	atlas.add_child(display)
	display.set_palette(Profile.logbook.instrument_colors(game.airframe))
	var lcd := StandardMaterial3D.new()
	lcd.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lcd.cull_mode = BaseMaterial3D.CULL_DISABLED
	lcd.albedo_texture = atlas.get_texture()
	lcd.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	lcd.disable_fog = true
	combiner.shader = preload("res://career/cockpit/combiner.gdshader")
	Housing.new().build(self, lcd, combiner)
	visibility_changed.connect(_changed)
	advance(0.)

func _changed():
	_elapsed = 1.
	if not is_visible_in_tree(): atlas.render_target_update_mode = SubViewport.UPDATE_DISABLED

func advance(dt:float):
	if not is_visible_in_tree(): return
	_elapsed += dt
	if _elapsed < _interval: return
	_elapsed = fposmod(_elapsed, _interval)
	var p = game.pilot
	var height:float=p.actual.y-game.airfield.deck_height(p.actual)
	if game.airfield.on_ground():height=0.
	display.sample(p,height,game.run,game.ship.global_basis.orthonormalized())
	display.navigation(game)
	combiner.set_shader_parameter("vertical", global_basis.transposed() * Vector3.UP)
	atlas.render_target_update_mode = SubViewport.UPDATE_ONCE
