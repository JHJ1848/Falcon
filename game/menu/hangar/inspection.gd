extends Node3D
const SURVEY := preload("res://menu/hangar/inspection.gdshader")
const MIST := preload("res://menu/hangar/mist.gdshader")
const PARTS := [
	["Fan","Nozzle","Intake","Turbine"],["Rudder","Stabilator","Yaw"],
	["Wing","Flap","Foreplane"],["Spine","Spar","Keel"],[],[],[],
	["Wing","Spine","Rudder","Chine","Keel","Cowling","Shield","Stabilator","Flap"]
]
const RANGES := [Vector2(4.79,6.55),Vector2(2.,6.45),Vector2(-8.6,8.6),Vector2(-1.,5.6),
	Vector2(-5.55,-.15),Vector2(-9.8,-5.),Vector2(-1.25,4.),Vector2(-9.,6.3)]
var coat:ShaderMaterial
var tracked:Array[GeometryInstance3D]=[]
var selected: int
var previous_fit:float=-1.
var age:=0.
var spark:GPUParticles3D
var vapour:GPUParticles3D
var lamp:OmniLight3D
var vibration:=0.
var _reduced:bool
var clean:=false

func open() -> void:
	coat=ShaderMaterial.new()
	coat.shader=SURVEY
	coat.render_priority=5
	_reduced=Profile.low_fx()
	lamp=OmniLight3D.new()
	lamp.omni_range=2.75
	lamp.light_energy=0.
	lamp.light_color=Color("ffe2b5")
	lamp.light_cull_mask=1
	add_child(lamp)

func clear() -> void:
	for item in tracked:
		if is_instance_valid(item):item.material_overlay=null
	tracked.clear()

func _track(root:Node) -> void:
	if root.has_meta("no_scan"):return
	if root is GeometryInstance3D and not root is GPUParticles3D:
		root.material_overlay=coat
		tracked.append(root)
	for child in root.get_children():_track(child)

func select(rig:Node3D, units:Array, frame:int, slot:int) -> void:
	clear()
	selected=slot
	age=0.
	if slot<0:return
	for group in rig.get_children():
		for label in PARTS[slot]:
			if String(group.name).begins_with(label) and group.visible:
				_track(group)
				break
	if slot==7:
		for i in [1,2,3,6]:_track(units[i])
	else:_track(units[slot])
	var span:Vector2=RANGES[slot]
	if slot==1:
		span=[Vector2(1.46,6.5),Vector2(2.84,7.48),Vector2(4.36,6.62)][frame]
	elif slot==2:
		span=Vector2(1.34,[8.75,7.6,11.62][frame])
	elif slot==5:
		span.x=[-9.1,-10.93,-8.95][frame]
	coat.set_shader_parameter("bay",slot)
	coat.set_shader_parameter("axis",Vector3.RIGHT if slot==2 else Vector3.BACK)
	coat.set_shader_parameter("bounds",span)
	coat.set_shader_parameter("laminate",slot==7)

func step(dt:float, charge:float, fitting:float, point:Vector3, signal_test, soft:bool) -> void:
	age+=dt
	# Thumbnails never fit equipment. In an active bay prime one emitter
	# at a time, after the first frame, with a synchronous skip safeguard.
	if not _reduced and (age>.14 or fitting>=0.):
		if not spark:spark=_emitter(false)
		if not vapour and (age>.31 or fitting>=.45):vapour=_emitter(true)
	var pulse:float=smoothstep(.74,.795,fitting)*(1.-smoothstep(.8,.93,fitting))
	lamp.position=point+Vector3.UP*.55
	lamp.light_energy=0. if soft else pulse*2.7
	vibration=0.
	if selected<0:return
	if not soft and not _reduced and previous_fit<.784 and fitting>=.784 and fitting<1.:
		vapour.position=point
		vapour.restart()
		if selected in [0,1,2,3]:
			spark.position=point
			spark.restart()
	previous_fit=fitting
	if Profile.shake and not Profile.still and not soft:
		vibration=pulse*.012*sin(fitting*133.)
	var edge:=0. if clean else .21+.79*(1.-smoothstep(.46,2.04,age))
	coat.set_shader_parameter("strength",edge)
	coat.set_shader_parameter("charge",charge)
	coat.set_shader_parameter("lock",fitting)
	if selected==7:
		coat.set_shader_parameter("rf",signal_test.strength)
		coat.set_shader_parameter("response",signal_test.attenuation)
		coat.set_shader_parameter("wave",signal_test.phase)
		coat.set_shader_parameter("bearing",signal_test.angle)
		coat.set_shader_parameter("sample_at",signal_test.sample_at)

func _emitter(fog:bool) -> GPUParticles3D:
	var fountain:=GPUParticles3D.new()
	fountain.emitting=false
	fountain.amount=13 if fog else 9
	fountain.lifetime=.6 if fog else .285
	fountain.explosiveness=.75 if fog else .91
	fountain.one_shot=true
	fountain.fixed_fps=60
	fountain.visibility_aabb=AABB(Vector3(-1.5,-1.5,-1.5),Vector3.ONE*3.)
	fountain.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var process:=ParticleProcessMaterial.new()
	process.direction=Vector3(-.48,1.,.3)
	process.spread=54.
	process.gravity=Vector3(0,.32,0) if fog else Vector3(0,-7.3,0)
	process.initial_velocity_min=.19 if fog else .6
	process.initial_velocity_max=.85 if fog else 2.3
	process.scale_min=.46
	process.scale_max=1.26
	var fade:=Gradient.new()
	fade.colors=PackedColorArray([Color(.64,.85,.96,.185) if fog else Color(1.,.78,.41),
		Color(.51,.79,.87,0.) if fog else Color(.8,.19,.05,0.)])
	var ramp:=GradientTexture1D.new()
	ramp.gradient=fade
	process.color_ramp=ramp
	if fog:
		var puff:=QuadMesh.new()
		puff.size=Vector2(.57,.38)
		var haze:=ShaderMaterial.new()
		haze.shader=MIST
		puff.material=haze
		fountain.draw_pass_1=puff
	else:
		fountain.transform_align=GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
		var grain:=BoxMesh.new()
		grain.size=Vector3(.009,.067,.009)
		var alloy:=StandardMaterial3D.new()
		alloy.vertex_color_use_as_albedo=true
		alloy.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		alloy.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		alloy.blend_mode=BaseMaterial3D.BLEND_MODE_MIX
		alloy.emission_enabled=true
		alloy.emission=Color(1.,.4,.12)
		alloy.emission_energy_multiplier=1.9
		grain.material=alloy
		fountain.draw_pass_1=grain
	fountain.process_material=process
	add_child(fountain)
	return fountain
