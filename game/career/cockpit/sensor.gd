extends ColorRect
## Helmet imagery. Day uses the main camera. Night amplifies the pilot view.
## The see-through mode renders *only* exterior geometry across the limited
## angular field of the visor. No six-camera capture or heat simulation.
const INTERIOR=preload("res://career/cockpit/optics.gd").INTERIOR
const VERTICAL:=30.
const HORIZONTAL:=40.
var mode:=0
var exterior:SubViewport
var eye:Camera3D
var film:=ShaderMaterial.new()

func _init():
	name="SensorImage"
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	z_index=-50
	film.shader=preload("res://career/cockpit/sensor.gdshader")
	material=film
	hide()

func _allocate(cam:Camera3D):
	exterior=SubViewport.new()
	exterior.name="ExteriorOnly"
	exterior.world_3d=cam.get_world_3d()
	exterior.render_target_update_mode=SubViewport.UPDATE_DISABLED
	exterior.gui_disable_input=true
	exterior.positional_shadow_atlas_size=0
	exterior.size=Vector2i(432,318) if Profile.low_fx() else Vector2i(816,600)
	add_child(exterior)
	eye=Camera3D.new()
	eye.name="Sightline"
	eye.keep_aspect=Camera3D.KEEP_HEIGHT
	eye.fov=VERTICAL
	eye.near=.3
	eye.far=cam.far
	exterior.add_child(eye)
	eye.current=true
	film.set_shader_parameter("outside",exterior.get_texture())

func clear():
	mode=0
	hide()
	if is_instance_valid(exterior):exterior.render_target_update_mode=SubViewport.UPDATE_DISABLED

func sample(host,desired:int):
	if desired==0 or DisplayServer.get_name()=="headless":
		if mode!=0:clear()
		return
	mode=desired
	var cam:Camera3D=host.game.cam
	var viewport_size:=cam.get_viewport().get_visible_rect().size
	var projection:=viewport_size.y / tan(deg_to_rad(cam.fov*.5))
	size=projection*Vector2(tan(deg_to_rad(HORIZONTAL*.5)),tan(deg_to_rad(VERTICAL*.5)))
	position=(viewport_size-size)*.5
	if mode==2:
		if not is_instance_valid(exterior):_allocate(cam)
		eye.cull_mask=cam.cull_mask & ~INTERIOR
		eye.global_transform=cam.global_transform
		exterior.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	elif is_instance_valid(exterior):
		exterior.render_target_update_mode=SubViewport.UPDATE_DISABLED
	film.set_shader_parameter("distributed",mode==2)
	film.set_shader_parameter("night_gain",1.-smoothstep(.33,1.7,host.game.sun.light_energy))
	film.set_shader_parameter("pixel_step",Vector2.ONE/Vector2(exterior.size) if mode==2 else Vector2.ONE/viewport_size)
	film.set_shader_parameter("economy",Profile.low_fx())
	show()
