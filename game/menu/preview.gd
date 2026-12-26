extends SubViewportContainer
# Instantiate the display rig only in the fitting bay.
var yaw = -.72
var pitch = .48
var zoom = 1.
var dragging = false
var rig:Node3D
var lens:Camera3D
var airframe:int
var focus_mat:StandardMaterial3D
var highlighted=[]
var auto_turn = true
var paint_mode = false
var shown_paint = -1
var start_angle=.0
var viewport:SubViewport
const GROUPS=[["Turbine","Nozzle","Cowling","Fan"],["Rudder","Stabilator","Yaw"],["Wing","Flap","Clutch"],["Spine","Spar","Chine","Keel"],["Canopy"],["Radome"],["Shield","Intake"],["Wing","Spine","Cowling","Rudder","Keel"]]

func setup(i:int,part:int):
	airframe=i
	paint_mode=part<0
	mouse_default_cursor_shape=Control.CURSOR_DRAG
	stretch=true
	viewport=SubViewport.new()
	viewport.transparent_bg=true
	viewport.own_world_3d=true
	viewport.msaa_3d=Viewport.MSAA_2X if Profile.low_fx() else Viewport.MSAA_4X
	viewport.screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA
	viewport.mesh_lod_threshold=.38
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var env=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color(0,0,0,0)
	env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
	env.sky=Sky.new()
	var sky=PanoramaSkyMaterial.new()
	sky.panorama=preload("res://propulsion/studio.hdr")
	sky.energy_multiplier=.087
	env.sky.sky_material=sky
	env.ambient_light_energy=.82
	env.tonemap_mode=Environment.TONE_MAPPER_ACES
	env.tonemap_exposure=.78
	env.ssao_enabled=not Profile.low_fx()
	env.ssao_radius=.51
	env.ssao_intensity=1.83
	env.ssao_power=1.34
	var world=WorldEnvironment.new()
	world.environment=env
	viewport.add_child(world)
	rig=load(Profile.AIRFRAMES[i]).instantiate()
	viewport.add_child(rig)
	refinish()
	for info in [[Vector3(-5,9,-6),Color("fff3e1"),2.1],[Vector3(4,3,5),Color("badfff"),3.5],[Vector3(5,2,-5),Color("d3e7ff"),1.1]]:
		var light=DirectionalLight3D.new()
		viewport.add_child(light)
		light.position=info[0]
		light.look_at(Vector3.ZERO)
		light.light_color=info[1]
		light.light_energy=info[2]*.278
		if info[0].y>8. and not Profile.low_fx():
			light.shadow_enabled=true
			light.directional_shadow_max_distance=66.
			light.shadow_blur=1.55
			light.light_angular_distance=.85
	lens=Camera3D.new()
	viewport.add_child(lens)
	lens.current=true
	lens.fov=26.
	focus_mat=StandardMaterial3D.new()
	focus_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	focus_mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	focus_mat.albedo_color=Color(.48,.75,.83,.125)
	if not paint_mode:highlight(part)
	camera_pose()

func refinish():
	show_paint(Profile.paint[airframe])

func show_paint(id:int):
	if id==shown_paint:return
	shown_paint=id
	preload("res://career/aircraft_finish.gd").apply(rig,airframe,Profile.levels[airframe],id)
	if is_instance_valid(lens):refresh()

func highlight(p:int):
	for mesh in highlighted: mesh.material_overlay=null
	highlighted.clear()
	var names=GROUPS[p]
	if p==5 and airframe==0: names=["Keel"]
	if p==6 and airframe>0: names=["Intake","Cowling"]
	for group in rig.get_children():
		for key in names:
			if String(group.name).begins_with(key):
				for mesh in group.find_children("*","MeshInstance3D",true,false):
					mesh.material_overlay=focus_mat
					highlighted.append(mesh)
				break

func camera_pose():
	var dist=([38.3,40.,47.][airframe])*zoom
	lens.position=Vector3(sin(yaw)*cos(pitch),sin(pitch),-cos(yaw)*cos(pitch))*dist
	lens.look_at(Vector3(.37,.55,-.1))

func _process(dt):
	if not is_instance_valid(lens):return
	if auto_turn and not Profile.still:
		viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		start_angle+=dt
		yaw=-.72-start_angle*.26 if paint_mode else -.72-.28*sin(start_angle*.31)
		camera_pose()
	elif viewport.render_target_update_mode==SubViewport.UPDATE_ALWAYS: viewport.render_target_update_mode=SubViewport.UPDATE_ONCE

func reset_view():
	yaw=-.72
	pitch=.48
	zoom=1.
	start_angle=0.
	auto_turn=true
	refresh()

func refresh():
	camera_pose()
	viewport.render_target_update_mode=SubViewport.UPDATE_ONCE if not auto_turn or Profile.still else SubViewport.UPDATE_ALWAYS

func _gui_input(e):
	if e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_LEFT:
			dragging=e.pressed
			auto_turn=false
		if e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom=clampf(zoom*(.91 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1.1),.56,1.45)
			refresh()
	if dragging and e is InputEventMouseMotion:
		yaw+=e.relative.x*.009
		pitch=clampf(pitch+e.relative.y*.008,-1.32,1.53)
		refresh()
