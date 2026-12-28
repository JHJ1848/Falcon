extends SubViewportContainer
## A separate, on-demand hangar. No pilot, input map, campaign assets or flight state are loaded.
var view:=SubViewport.new()
var camera:=Camera3D.new()
var pivot:=Node3D.new()
var azimuth:=-.93
var elevation:=.29
var zoom:=1.
var goal:=Vector3(azimuth,elevation,zoom)
var held:=false
var span:=1.
var _last:=0
func build(code:String,second:=false):
	stretch=true
	mouse_default_cursor_shape=Control.CURSOR_DRAG
	mouse_filter=Control.MOUSE_FILTER_STOP
	view.size=Vector2i(640,360)
	view.own_world_3d=true
	view.gui_disable_input=true
	view.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE
	view.msaa_3d=Viewport.MSAA_2X
	add_child(view)
	var world:=WorldEnvironment.new()
	var env:=Environment.new()
	env.background_mode=Environment.BG_SKY
	env.sky=Sky.new()
	var sky:=ProceduralSkyMaterial.new()
	sky.sky_top_color=Color("142a3e")
	sky.sky_horizon_color=Color("587583")
	sky.ground_horizon_color=sky.sky_horizon_color
	sky.ground_bottom_color=Color("091823")
	sky.sun_angle_max=0.
	env.sky.sky_material=sky
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("bdd5e3")
	env.ambient_light_energy=.65
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	env.tonemap_white=3.
	world.environment=env
	view.add_child(world)
	view.add_child(pivot)
	view.add_child(camera)
	camera.current=true
	camera.fov=33.
	for light in [[-41.,-37.,2.2,Color("fff3e1")],[-13.,154.,1.6,Color("a2dfff")],[-80.,36.,.6,Color("e1eeff")]]:
		var sun:=DirectionalLight3D.new()
		sun.rotation_degrees=Vector3(light[0],light[1],0)
		sun.light_energy=light[2]
		sun.light_color=light[3]
		sun.light_specular=.56
		view.add_child(sun)
	var path:="res://platform/media/xf42.glb"
	if code in ["B","C"]:path="res://platform/media/"+code+("Chiyi" if second else "Qingsuo")+".glb"
	elif code=="base":path=Profile.AIRFRAMES[Profile.active]
	var body:Node3D=load(path).instantiate()
	pivot.add_child(body)
	var bounds:=AABB()
	var first:=true
	for mesh in body.find_children("*","MeshInstance3D",true,false):
		var box:AABB=mesh.global_transform*mesh.get_aabb()
		bounds=box if first else bounds.merge(box)
		first=false
	if not first:
		body.position-=bounds.get_center()
		span=maxf(1.,bounds.size.length()*.88)
	_orbit()
func _orbit():
	camera.position=Vector3(sin(azimuth)*cos(elevation),sin(elevation),-cos(azimuth)*cos(elevation))*span*zoom
	camera.look_at(Vector3.ZERO)
func _gui_input(event):
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT:
			held=event.pressed
			mouse_default_cursor_shape=Control.CURSOR_MOVE if held else Control.CURSOR_DRAG
			accept_event()
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP]:
			goal.z=clampf(goal.z+(.085 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -.085),.44,1.65)
			accept_event()
	elif event is InputEventMouseMotion and held:
		if not event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			held=false
			return
		goal.x-=event.relative.x*.009
		goal.y=clampf(goal.y+event.relative.y*.008,-1.45,1.45)
		accept_event()
	_last=Time.get_ticks_msec()
func _process(dt:float):
	if not is_visible_in_tree():return
	if not held and Time.get_ticks_msec()-_last>3300 and not Profile.still:goal.x+=dt*.067
	var w:=1.-exp(-16.*dt)
	azimuth=lerpf(azimuth,goal.x,w)
	elevation=lerpf(elevation,goal.y,w)
	zoom=lerpf(zoom,goal.z,w)
	_orbit()
