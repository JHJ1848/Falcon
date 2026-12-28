extends RefCounted

const Finish = preload("res://menu/hangar/finish.gd")
const Gear = preload("res://menu/hangar/gear.gd")
const OVERHEAD := preload("res://menu/hangar/overhead.gdshader")
const CONTACT := preload("res://menu/hangar/apron.gdshader")
const ROOF := preload("res://menu/hangar/clerestory.gdshader")
const DECK := preload("res://menu/hangar/epoxy.gdshader")
const MATTE := preload("res://menu/hangar/catcher.gdshader")
const STUDIO := preload("res://propulsion/studio.hdr")
const PHOTO := preload("res://menu/hangar.png")
var background:ShaderMaterial
var clerestory:ShaderMaterial
var roof:MeshInstance3D
var apron:ShaderMaterial
var extension:MeshInstance3D
var shadow:ShaderMaterial
var bounce:ShaderMaterial
var task_light:OmniLight3D
var key:DirectionalLight3D
var deck_light:DirectionalLight3D
var mirror:SubViewport
var reflected_lens:Camera3D
var low:bool
var fine:bool
static var _vault:Sky
var receivers:Node3D

# Each unique shader can create a new rendering pipeline. Keep the receiver
# nodes in the sleeping viewport and prepare one per assembly budget.
func prepare(viewport:SubViewport,frame:int,jobs):
	receivers=Node3D.new()
	receivers.hide()
	viewport.add_child(receivers)
	jobs.add(_clerestory)
	jobs.add(_apron.bind(frame))
	jobs.add(_matte)
	jobs.add(_contact.bind(frame))

func _clerestory():
	clerestory=_ground(receivers,ROOF,8.91,-14)
	clerestory.set_shader_parameter("metal",Finish.pack_surfaces())

func _apron(frame:int):
	apron=_ground(receivers,DECK,Gear.DECK-.012,-13)
	apron.set_shader_parameter("slab",preload("res://surface/hangar_concrete_floor_diff_2k.jpg"))
	apron.set_shader_parameter("patina",Finish.pack_surfaces())
	apron.set_shader_parameter("side",[9.65,8.58,12.7][frame])
	apron.set_shader_parameter("steer",Gear.NOSE[frame])
	apron.set_shader_parameter("axle",Gear.MAIN[frame])

func _matte():
	shadow=_ground(receivers,MATTE,Gear.DECK,-12)

func _contact(frame:int):
	bounce=_ground(receivers,CONTACT,Gear.DECK+.004,-11)
	bounce.set_shader_parameter("bogie",Gear.MAIN[frame])
	bounce.set_shader_parameter("nose_leg",Gear.NOSE[frame])
	bounce.set_shader_parameter("twin",frame==2)
	bounce.set_shader_parameter("span",[7.9,6.8,10.7][frame])

func backdrop(field:TextureRect) -> void:
	background=ShaderMaterial.new()
	background.shader=preload("res://menu/hangar/backdrop.gdshader")
	field.material=background

func open(display:TextureRect, viewport:SubViewport, frame:int, portrait:bool) -> void:
	low=Profile.low_fx()
	fine=Profile.graphics==2 and not low
	viewport.own_world_3d=true
	viewport.transparent_bg=true
	viewport.audio_listener_enable_3d=true
	viewport.msaa_3d=Viewport.MSAA_2X if low else (Viewport.MSAA_8X if fine else Viewport.MSAA_4X)
	if Profile.touch_ui:viewport.msaa_3d=Viewport.MSAA_DISABLED if low else Viewport.MSAA_2X
	viewport.screen_space_aa=Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.mesh_lod_threshold=.56 if low else .16
	viewport.anisotropic_filtering_level=Viewport.ANISOTROPY_8X if Profile.touch_ui else Viewport.ANISOTROPY_16X
	viewport.use_debanding=not low and not Profile.touch_ui
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	display.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	display.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	resize(display,viewport)
	display.texture=viewport.get_texture()
	# Cache the HDR cubemap across pages, never modify the gameplay environment.
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color(0,0,0,0)
	env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
	if not _vault:
		_vault=Sky.new()
		_vault.radiance_size=Sky.RADIANCE_SIZE_512
		_vault.process_mode=Sky.PROCESS_MODE_INCREMENTAL
		var material:=ShaderMaterial.new()
		material.shader=OVERHEAD
		material.set_shader_parameter("panorama",STUDIO)
		material.set_shader_parameter("bay",PHOTO)
		_vault.sky_material=material
	env.sky=_vault
	env.ambient_light_energy=.54
	env.tonemap_mode=Environment.TONE_MAPPER_ACES
	env.tonemap_exposure=.61
	env.tonemap_white=6.45
	env.ssao_enabled=not low and not Profile.touch_ui and RenderingServer.get_current_rendering_method()!="mobile"
	env.ssao_radius=.68
	env.ssao_intensity=2.15
	env.ssao_power=1.56
	env.ssao_detail=.73
	env.ssao_sharpness=.88
	env.ssao_light_affect=.32
	env.ssao_ao_channel_affect=.4
	var world:=WorldEnvironment.new()
	world.environment=env
	viewport.add_child(world)
	key=_lamp(viewport,Vector3(-4.7,11.,-4.0),Color("fff1df"),.95)
	key.shadow_enabled=true
	key.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance=92.
	key.shadow_bias=.026
	key.shadow_normal_bias=.62
	key.shadow_blur=1.65
	key.light_angular_distance=0. if low else 1.35
	key.light_cull_mask=3
	_lamp(viewport,Vector3(6.,4.8,7.8),Color("a3cfff"),.825)
	_lamp(viewport,Vector3(7.,1.6,-4.),Color("b4d3f2"),.235)
	_lamp(viewport,Vector3(-8.,1.,4.5),Color("ffaa68"),.47)
	deck_light=_lamp(viewport,Vector3(-1.7,-6.,-4.3),Color("adc4d3"),.148)
	task_light=OmniLight3D.new()
	task_light.omni_range=6.5
	task_light.omni_attenuation=1.45
	task_light.light_color=Color("c4e9ff")
	task_light.light_energy=0.
	task_light.light_cull_mask=1
	viewport.add_child(task_light)
	if portrait and receivers:
		receivers.queue_free()
		receivers=null
		shadow=null
		bounce=null
	if not portrait:
		var mount:=Node3D.new()
		viewport.add_child(mount)
		Gear.build(mount,frame)
		if not receivers:
			prepare(viewport,frame,preload("res://menu/hangar/assembly.gd").new())
		receivers.show()
		if fine and not Profile.touch_ui:_reflection(viewport,env)

# Mirror the real moving geometry around the horizontal deck. A smaller
# camera shares the World3D and excludes the receiver to avoid feedback.
func _reflection(viewport:SubViewport, env:Environment) -> void:
	mirror=SubViewport.new()
	mirror.name="DeckReflection"
	mirror.size=Vector2i(640,360)
	mirror.transparent_bg=true
	mirror.mesh_lod_threshold=2.
	mirror.render_target_update_mode=SubViewport.UPDATE_DISABLED
	viewport.add_child(mirror)
	reflected_lens=Camera3D.new()
	reflected_lens.cull_mask=1
	reflected_lens.environment=env.duplicate()
	reflected_lens.environment.ssao_enabled=false
	reflected_lens.environment.tonemap_exposure=.81
	mirror.add_child(reflected_lens)
	reflected_lens.current=true
	bounce.set_shader_parameter("reflected",mirror.get_texture())
	bounce.set_shader_parameter("scuff",preload("res://impact/turbulence.tres"))

func _reflect(camera:Camera3D, amount:float) -> void:
	var visible:=amount>.02 and camera.position.y>Gear.DECK+.11
	bounce.set_shader_parameter("polish",amount if visible else 0.)
	mirror.render_target_update_mode=SubViewport.UPDATE_ALWAYS if visible else SubViewport.UPDATE_DISABLED
	if not visible:return
	var flip:=Basis.FLIP_Y
	var virtual_eye:=camera.position
	virtual_eye.y=2.*Gear.DECK-virtual_eye.y
	reflected_lens.transform=Transform3D(flip*camera.basis*flip,virtual_eye)
	reflected_lens.fov=camera.fov
	reflected_lens.near=camera.near
	reflected_lens.far=camera.far

func resize(display:Control, viewport:SubViewport) -> void:
	# Keep canvas coordinates for input, render at native or supersampled resolution.
	var native:=display.get_screen_transform().get_scale().abs().x
	var tile:=Vector2(display.get_window().size)/Vector2(1280.,720.)
	native=maxf(native,minf(tile.x,tile.y))
	var scale:float=clampf(native*(1.32 if fine else 1.15),1.75 if fine else 1.36,3. if fine else 2.25)
	if low:scale=clampf(native,.9,1.18)
	elif Profile.touch_ui:scale=clampf(native,1.,1.66 if fine else 1.35)
	var wanted:=Vector2i((display.size*scale/2.).ceil())*2
	if viewport.size!=wanted:viewport.size=wanted

func _lamp(parent:Node, at:Vector3, tint:Color, strength:float) -> DirectionalLight3D:
	var light:=DirectionalLight3D.new()
	parent.add_child(light)
	light.position=at
	light.look_at(Vector3.ZERO)
	light.light_color=tint
	light.light_energy=strength
	light.light_cull_mask=1
	return light

func _ground(parent:Node, shader:Shader, height:float, priority:int) -> ShaderMaterial:
	var material:=ShaderMaterial.new()
	material.shader=shader
	material.render_priority=priority
	var surface:=PlaneMesh.new()
	surface.size=Vector2.ONE*(294. if shader==ROOF else (164. if shader==DECK else 52.))
	var floor_plane:=MeshInstance3D.new()
	if shader==ROOF:
		roof=floor_plane
		roof.visible=false
	if shader==DECK:
		extension=floor_plane
		floor_plane.visible=false
	floor_plane.layers=2
	floor_plane.mesh=surface
	floor_plane.material_override=material
	floor_plane.position.y=height
	floor_plane.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(floor_plane)
	return material

func update(camera:Camera3D, anchor:Vector3, pulse:float, heat:float, mix_amount:float) -> void:
	var view:Vector3=(camera.position-anchor).normalized()
	task_light.position=anchor+Vector3.UP*1.4+view*2.65
	task_light.light_energy=(.46+pulse*2.2) if shadow else 0.
	if not shadow:return
	# Keep the original low camera composition and gradually reveal the
	# surveyed three-dimensional extension of the deck under the aircraft.
	var up:=smoothstep(.05,.432,-camera.basis.z.y)
	if background:
		var pit:=smoothstep(.05,5.09,Gear.DECK-camera.position.y)
		background.set_shader_parameter("pit",pit)
		var blur:=0. if low else 5.2*(1.-smoothstep(.0,.85,mix_amount))
		background.set_shader_parameter("blur",blur)
	roof.visible=up>.05
	clerestory.set_shader_parameter("entry",lerpf(1.08,-.51,up))
	var down:=smoothstep(.366,.727,camera.basis.z.y)
	var entry:=lerpf(1.08,-.58,down)
	# Past the sides of the photographic plate, even a level lens can
	# see a wheel. Keep a continuous apron under those contact points.
	var elevation:=smoothstep(Gear.DECK+.01,Gear.DECK+.68,camera.position.y)
	extension.visible=entry<1. or elevation>.0
	apron.set_shader_parameter("present",elevation)
	apron.set_shader_parameter("entry",entry)
	shadow.set_shader_parameter("entry",entry)
	bounce.set_shader_parameter("entry",entry)
	# The photographic deck ends at the horizon. Fade its two receivers when
	# inspecting the underside or when that horizon is out of frame.
	var influence:=elevation*(.69+.31*mix_amount)
	if mirror:_reflect(camera,influence)
	deck_light.light_energy=.121+.456*(1.-smoothstep(-6.,1.,camera.position.y))
	shadow.set_shader_parameter("floor_mix",maxf(down,influence))
	bounce.set_shader_parameter("floor_mix",maxf(down,influence))
	bounce.set_shader_parameter("wake",heat)
