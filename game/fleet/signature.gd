extends RefCounted
## Two outboard jets and inlay sequencers use the same pilot clock in flight
## and replay. The tiny plumes share a single exit mesh. No particle history
## to reconstruct on a photo-mode seek.
const Abilities=preload("res://systems/abilities.gd")
const Plume=preload("res://propulsion/flight_jet_lite.gdshader")
const Field=preload("res://impact/turbulence.tres")
var inlays:Array[MeshInstance3D]=[]
var ports:Array[MeshInstance3D]=[]
var previous:=-1
var started:=0.
var last:=-100.
var boost:=0.

func setup(ship:Node3D,bays:Dictionary):
	for k in ["SM_WingL","SM_WingR"]:
		var wing:MeshInstance3D=ship.find_child(k,true,false)
		if wing:inlays.append(wing)
	if not bays.has("vector"):return
	var bounds:=BoxMesh.new()
	for bay:Node3D in bays.vector:
		var exhaust:=MeshInstance3D.new()
		exhaust.name="AuxiliaryJet"
		exhaust.add_to_group(&"propulsion_effects")
		exhaust.mesh=bounds
		exhaust.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		exhaust.custom_aabb=AABB(Vector3(-.19,-.19,0.),Vector3(.38,.38,3.1))
		var material:=ShaderMaterial.new()
		material.shader=Plume
		material.set_shader_parameter("field",Field)
		material.set_shader_parameter("design",1)
		material.set_shader_parameter("noise_seed",.89+ports.size()*2.67)
		material.set_shader_parameter("pixel_m",7.)
		material.set_shader_parameter("bound",.18)
		material.set_shader_parameter("aperture",.116)
		material.set_shader_parameter("pitch_m",.417)
		material.set_shader_parameter("wet",.89)
		exhaust.material_override=material
		exhaust.hide()
		ports.append(exhaust)
		bay.add_child(exhaust)

func update(stamp:float,skill:int,steer:float):
	var request:=skill==Abilities.VECTOR or skill==Abilities.ECONOMY
	var change:=previous!=skill or last>stamp
	if change:started=stamp
	if not request and not change:return
	last=stamp
	previous=skill
	var age:=stamp-started
	var input:=Vector3(float(skill==Abilities.ECONOMY),float(skill==Abilities.VECTOR),age)
	for wing in inlays:wing.set_instance_shader_parameter(&"wing_bus",input)
	boost=1. if skill==Abilities.VECTOR else 0.
	var angle:=steer*.39
	for i in ports.size():
		var jet:=ports[i]
		jet.visible=boost>.5
		if jet.visible:
			var nozzle:=Basis(Vector3.RIGHT,angle)
			var pivot:=Vector3(0.,.2,.067)
			jet.transform=Transform3D(nozzle,pivot+nozzle*Vector3(0.,.005,.23))
			var mat:ShaderMaterial=jet.material_override
			mat.set_shader_parameter("phase",stamp)
			mat.set_shader_parameter("power",.73+.21*cos(stamp*17.63+i))
			mat.set_shader_parameter("span_z",1.26+.82*exp(-age*2.4)+.35*absf(steer)+.115*sin(stamp*14.2-i))
