extends Node3D
# A single instanced pass emits dust, blown ice or salt spray. Two small
# heat refraction surfaces live just aft of the nozzles on full quality.
var game
var effect:=ShaderMaterial.new()
var haze:=ShaderMaterial.new()
var wake:=MultiMeshInstance3D.new()
var sheets:Array[MeshInstance3D]=[]
var _station:=-1
var _failed:=false

func build(flight):
	game=flight
	effect.shader=preload("res://airfields/wash.gdshader")
	effect.set_shader_parameter("noise_tex",preload("res://impact/turbulence.tres"))
	haze.shader=preload("res://airfields/shimmer.gdshader")
	haze.set_shader_parameter("gust",preload("res://impact/turbulence.tres"))
	wake.multimesh=MultiMesh.new()
	var mm:=wake.multimesh
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	mm.mesh=QuadMesh.new()
	mm.instance_count=18 if Profile.low_fx() else 48
	mm.custom_aabb=AABB(Vector3(-13.,-4.,-2.),Vector3(26.,13.,36.))
	var rng:=RandomNumberGenerator.new()
	rng.seed=891
	for i in mm.instance_count:
		mm.set_instance_transform(i,Transform3D.IDENTITY)
		mm.set_instance_custom_data(i,Color(float(i)/mm.instance_count,rng.randf(),rng.randf(),rng.randf()))
	wake.material_override=effect
	wake.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wake)
	if Profile.low_fx():return
	for side in [-1.,1.]:
		var sheet:=MeshInstance3D.new()
		var plane:=QuadMesh.new()
		plane.size=Vector2(3.75,5.15)
		sheet.mesh=plane
		sheet.position=Vector3(side*1.33,-.23,2.85)
		sheet.rotation.x=-.62
		sheet.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sheet.material_override=haze
		add_child(sheet)
		sheets.append(sheet)

func advance(_dt:float):
	var p=game.pilot
	var field=game.airfield
	visible=not game.demo and not p.failed and not p.victory
	if not visible:return
	var smoking:bool=p.systems.left_out
	var agl:float=p.actual.y-field.deck_height(p.actual)
	var strength:=smoothstep(.13,1.,field.thrust)*(1.-smoothstep(3.,10.,agl))
	visible=smoking or strength>.006 or agl<8.
	if not visible:return
	var pose:Transform3D=game.ship.global_transform
	global_transform=pose.translated_local(Vector3(0.,0.,6.39))
	wake.visible=smoking or strength>.006
	if wake.visible:
		wake.position=Vector3(-1.,0.,0.) if smoking else Vector3(0.,-minf(agl-.32,3.),.81)
		if _station!=field.region or _failed!=smoking:
			_station=field.region
			_failed=smoking
			var tint:Color=Color("3d3b3b") if smoking else [Color("abc3ce"),Color("bd8663"),Color("e7f4ff")][_station]
			effect.set_shader_parameter("dust",tint)
			effect.set_shader_parameter("fumes",smoking)
		effect.set_shader_parameter("clock",field.time*2.1)
		effect.set_shader_parameter("power",.87 if smoking else strength)
		effect.set_shader_parameter("wind",field._wind)
	haze.set_shader_parameter("clock",field.time)
	haze.set_shader_parameter("throttle",.33+.67*field.thrust)
	for i in sheets.size():sheets[i].visible=agl<9. and not (smoking and i==0)
