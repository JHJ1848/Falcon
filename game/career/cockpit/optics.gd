extends RefCounted
## A separate light mask makes the cockpit shadow map cover the instrumentation,
## not the hundreds of metres in the landscape's first directional cascade.
const Frame = preload("res://career/cockpit/structure.gd")
const INTERIOR:=1<<18
const BUBBLE=preload("res://career/cockpit/canopy.glb")
var key:DirectionalLight3D
var sky:OmniLight3D
var spill:OmniLight3D
var pane:ShaderMaterial
var lcd:ShaderMaterial
var _sun:DirectionalLight3D
var _old_mask:int
var _old_shadow:int

func panel(atlas:SubViewport)->ShaderMaterial:
	lcd=ShaderMaterial.new()
	lcd.shader=preload("res://career/cockpit/lcd.gdshader")
	lcd.set_shader_parameter("pages",atlas.get_texture())
	lcd.set_shader_parameter("touch_mask",preload("res://career/cockpit/surfaces/touch_mask.jpg"))
	lcd.set_shader_parameter("touch_normal",preload("res://career/cockpit/surfaces/touch_normal.jpg"))
	lcd.set_shader_parameter("economy",Profile.low_fx())
	return lcd

func _bounce(parent:Node3D,label:String,at:Vector3,tint:Color,radius:float)->OmniLight3D:
	var lamp:=OmniLight3D.new()
	lamp.name=label
	lamp.position=at
	lamp.light_cull_mask=INTERIOR
	lamp.light_specular=.21
	lamp.light_color=tint
	lamp.omni_range=radius
	lamp.omni_attenuation=.85
	lamp.shadow_enabled=false
	parent.add_child(lamp)
	return lamp

func install(parent:Node3D,source:DirectionalLight3D,atlas:SubViewport):
	if DisplayServer.get_name()=="headless":return
	_sun=source
	_old_mask=source.light_cull_mask
	_old_shadow=source.shadow_caster_mask
	source.light_cull_mask=_old_mask & ~INTERIOR
	source.shadow_caster_mask=_old_shadow & ~INTERIOR
	var full:bool=Profile.graphics==2 and not Profile.low_fx() and not Profile.touch_ui and RenderingServer.get_current_rendering_method()=="forward_plus"
	for m:MeshInstance3D in parent.find_children("*","MeshInstance3D",true,false):
		m.layers=INTERIOR
		if full and m.name not in [&"FlightInstruments",&"Collimator",&"StandbyAttitude"]:
			m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	key=DirectionalLight3D.new()
	key.name="CanopySun"
	key.sky_mode=DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	key.light_cull_mask=INTERIOR
	key.shadow_caster_mask=INTERIOR
	key.shadow_enabled=full
	key.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance=1.6
	key.directional_shadow_pancake_size=1.4
	key.shadow_bias=.038
	key.shadow_normal_bias=1.5
	key.shadow_opacity=.78
	key.shadow_blur=1.45
	key.light_specular=.69
	parent.add_child(key)
	sky=_bounce(parent,"Skylight",Vector3(0.,.17,-.07),Color("c5d9ef"),1.75)
	# Broad sky reflection on curved leather. Keep the LCD fill below the
	# wrist and off the lacquered console at the rear of the cockpit.
	sky.light_specular=.235
	if not Profile.low_fx():
		spill=_bounce(parent,"PanelBounce",Vector3(0.,-.264,-.443),Color("aac9d6"),.81)
		spill.light_specular=.19
		var enclosure:Node3D=BUBBLE.instantiate()
		var cap:MeshInstance3D=enclosure.find_children("*","MeshInstance3D",true,false)[0]
		cap.layers=INTERIOR
		cap.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cap.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
		pane=ShaderMaterial.new()
		pane.shader=preload("res://career/cockpit/transparency.gdshader")
		pane.render_priority=-7
		var m:float=Frame.LCD_Z*.001/Frame.FOCAL
		pane.set_shader_parameter("pcd",Vector4(Frame.LCD_Z*.001,
			(Frame.DISPLAY.position.y+Frame.EYE_RISE)*m,Frame.DISPLAY.size.x*m,Frame.DISPLAY.size.y*m))
		pane.set_shader_parameter("avionics",atlas.get_texture())
		pane.set_shader_parameter("surface_grain",preload("res://impact/turbulence.tres"))
		cap.material_override=pane
		parent.add_child(enclosure)

func update(parent:Node3D):
	if not is_instance_valid(_sun):return
	var axis:=_sun.global_basis.orthonormalized()
	var light:=parent.global_basis.transposed()*axis.z
	var day:=smoothstep(-.05,.42,axis.z.y)*clampf(_sun.light_energy/1.35,.04,1.)
	var exposure:=smoothstep(-.45,.60,light.y)
	parent.standby.set_shader_parameter("daylight",day)
	key.global_basis=axis
	key.light_color=_sun.light_color
	key.light_energy=_sun.light_energy*lerpf(.18,.69,smoothstep(-.18,.25,light.y))
	key.light_angular_distance=_sun.light_angular_distance
	sky.light_energy=lerpf(.37,.9,day)*(.68+.32*exposure)
	sky.light_color=Color("9cb8ce").lerp(Color("cedbe7"),exposure)
	sky.position=Vector3(0.,.15,-.085)+Vector3(light.x*.12,light.y*.06,light.z*.12)
	if is_instance_valid(spill):
		# The effective source is above the centreline of the display at
		# night, when the upper data strip dominates the reflected light.
		spill.position=Vector3(0.,-.146,-.324).lerp(Vector3(0.,-.264,-.443),day)
		spill.light_energy=lerpf(.65,.164,day)
	lcd.set_shader_parameter("daylight",day)
	lcd.set_shader_parameter("light_dir",light)
	if pane:
		pane.set_shader_parameter("light_dir",light)
		pane.set_shader_parameter("daylight",day)

func detach():
	if not is_instance_valid(_sun):return
	_sun.light_cull_mask=_old_mask
	_sun.shadow_caster_mask=_old_shadow
	_sun=null
