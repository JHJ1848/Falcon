extends Node3D
# Only the runway's surface response belongs here. The moving jet now
# supplies heat distortion and fault smoke at the actual exhaust stations.
var game
var effect:=ShaderMaterial.new()
var wake:=MultiMeshInstance3D.new()
var _station:=-1
# Submit the transparent wash once on deck. Avoid first-use compilation on throttle.
var _first_pass:=true

func build(flight):
	game=flight
	hide()
	effect.shader=preload("res://airfields/wash.gdshader")
	effect.set_shader_parameter("noise_tex",preload("res://impact/turbulence.tres"))
	wake.multimesh=MultiMesh.new()
	var mm:=wake.multimesh
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	mm.mesh=QuadMesh.new()
	mm.instance_count=18 if Profile.low_fx() else 48
	if Profile.touch_ui:mm.instance_count=[14,24,32][Profile.graphics]
	mm.custom_aabb=AABB(Vector3(-13.,-4.,-2.),Vector3(26.,13.,36.))
	var rng:=RandomNumberGenerator.new()
	rng.seed=891
	for i in mm.instance_count:
		mm.set_instance_transform(i,Transform3D.IDENTITY)
		mm.set_instance_custom_data(i,Color(float(i)/mm.instance_count,rng.randf(),rng.randf(),rng.randf()))
	wake.material_override=effect
	wake.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wake)
func advance(agl:float):
	var p=game.pilot
	var field=game.airfield
	var strength:=smoothstep(.13,1.,field.thrust)*(1.-smoothstep(3.,10.,agl))
	visible=not p.failed and not p.victory and p.engine.enabled and (strength>.006 or _first_pass)
	if not visible:return
	_first_pass=false
	var pose:Transform3D=game.ship.global_transform
	var single:bool=p.systems.left_out
	global_transform=pose.translated_local(Vector3(1.468 if single else 0.,0.,6.39))
	wake.position=Vector3(0.,-minf(agl-.32,3.),.81)
	if _station!=field.region:
		_station=field.region
		var tint:Color=[Color("abc3ce"),Color("bd8663"),Color("e7f4ff")][_station]
		effect.set_shader_parameter("dust",tint)
	effect.set_shader_parameter("clock",field.time*2.1)
	effect.set_shader_parameter("power",strength*(.62 if single else 1.))
	effect.set_shader_parameter("wind",field._wind)
