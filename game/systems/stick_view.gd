extends SubViewport

# The instrument has its own light rig and world so it never inherits fog,
# aircraft layer masks, camera shake or the level's exposure.
var column:Node3D
var trigger:Node3D
var light:=OmniLight3D.new()
var last:=Vector2.INF
var pressed:=false

func _ready():
	own_world_3d=true
	transparent_bg=true
	gui_disable_input=true
	size=Vector2i(176,176) if Profile.low_fx() else Vector2i(352,352)
	msaa_3d=Viewport.MSAA_DISABLED if Profile.low_fx() else Viewport.MSAA_2X
	render_target_update_mode=SubViewport.UPDATE_DISABLED
	var model:Node3D=preload("res://systems/sidestick.glb").instantiate()
	add_child(model)
	column=model.find_child("Column",true,false)
	trigger=column.get_node("Trigger")
	var eye:=Camera3D.new()
	add_child(eye)
	eye.projection=Camera3D.PROJECTION_ORTHOGONAL
	eye.size=.279
	eye.near=.01
	eye.far=2.
	eye.position=Vector3(.173,.418,.59)
	eye.look_at(Vector3(0.,.066,0.),Vector3.UP)
	eye.environment=Environment.new()
	eye.environment.background_mode=Environment.BG_COLOR
	eye.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	eye.environment.ambient_light_color=Color(.83,.91,1.)
	eye.environment.ambient_light_energy=.63
	_key(Vector3(-.58,.85,.9),Color("ffefd7"),2.25)
	_key(Vector3(.84,.55,-.65),Color("69dfff"),3.6)
	_key(Vector3(.35,-.1,.8),Color("b4d6ff"),.72)
	column.add_child(light)
	light.position=Vector3(.014,.164,.048)
	light.light_color=Color("ff6824")
	light.omni_range=.095
	light.light_energy=0.

func _key(from:Vector3,tint:Color,power:float):
	var lamp:=DirectionalLight3D.new()
	add_child(lamp)
	lamp.look_at(-from,Vector3.UP)
	lamp.light_color=tint
	lamp.light_energy=power

func drive(axes:Vector2,down:bool):
	# No second scene render when the commanded position is unchanged.
	if axes.is_equal_approx(last) and down==pressed:return
	last=axes
	pressed=down
	column.basis=Basis(Vector3.BACK,-axes.x*.385)*Basis(Vector3.RIGHT,axes.y*.42)
	trigger.position.z=-.0038 if pressed else 0.
	light.light_energy=.38 if pressed else 0.
	render_target_update_mode=SubViewport.UPDATE_ONCE
