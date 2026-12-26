extends Node3D
const State=preload("res://propulsion/engine_state.gd")
const FULL="res://propulsion/AX72.glb"
const EXIT="res://propulsion/AX72_outlet.glb"
var petals=[]
var modules=[]
var service=[]
var shells=[]
var moving=[]
var ring
var home
var visual
var stage:=0.0
var show_core:=false
var stroke:float
func load_unit(outlet_only=false):
	visual=load(EXIT if outlet_only else FULL).instantiate()
	add_child(visual)
	var spec=State.SPEC.data
	stroke=spec.nozzle.stroke_rad
	for i in range(int(spec.nozzle.count)):
		var leaf=visual.find_child("Leaf%02d"%i,true,false)
		assert(leaf!=null)
		petals.append([leaf,leaf.basis])
	ring=visual.find_child("SyncRing",true,false)
	home=ring.position
	if outlet_only:
		_weather_nozzle()
		return
	_weather_nozzle(false)
	for i in range(7):
		var mod=visual.find_child("M%02d_*"%(i+1),true,false)
		assert(mod!=null)
		modules.append([mod,mod.position,(i-3.5)*.4])
	for name_id in ["RotorLP","RotorHP","RotorT0","RotorT1"]:
		var part=visual.find_child(name_id,true,false)
		assert(part!=null)
		moving.append([part,part.basis,name_id in ["RotorLP","RotorT1"]])
	for part in visual.find_children("*","MeshInstance3D",true,false):
		var tag=String(part.name)
		if tag.begins_with("Service"):
			var ctr=part.get_aabb().get_center()
			service.append([part,part.position,Vector3(ctr.x,ctr.y,0.).normalized()])
		if tag.begins_with("Service") or tag.begins_with("Shell") or tag in ["M03_Ribs","M04_Manifold","M05_Flanges","M06_Supports"]:
			shells.append(part)
func set_core(enable:bool):
	show_core=enable
	for part in shells:part.visible=not enable
func _weather_nozzle(in_flight:bool=true):
	# The presentation rig is polished. In flight its outlet has darkened
	# with repeated heat cycles. Share one finish per alloy across the petals.
	var aged:Dictionary={}
	for part in visual.find_children("*","MeshInstance3D",true,false):
		if not part.mesh:continue
		for i in part.mesh.get_surface_count():
			var paint=part.mesh.surface_get_material(i)
			if not paint is StandardMaterial3D:continue
			if not aged.has(paint):
				var worn:StandardMaterial3D=paint.duplicate()
				var edge:bool=paint.roughness<.29
				worn.roughness=clampf(paint.roughness+.14,.485,.67)
				worn.metallic=minf(paint.metallic,.78)
				var shade:=.74 if edge else .89
				var tone:Color=paint.albedo_color*Color(shade,shade*.967,shade*.944,1.)
				worn.albedo_color=tone
				if not in_flight:
					worn.roughness=clampf(paint.roughness+.076,.35,.62)
					worn.albedo_color=paint.albedo_color.lerp(tone,.45)
				aged[paint]=worn
			part.set_surface_override_material(i,aged[paint])

func pose(st,amount:=0.0):
	for leaf in petals:
		leaf[0].basis=leaf[1]*Basis(Vector3.UP,stroke*st.actuator)
	ring.position=home-Vector3.BACK*.082*st.actuator
	for unit in moving:
		var angle:float=st.low_phase if unit[2] else st.high_phase
		unit[0].basis=unit[1]*Basis(Vector3.FORWARD,angle)
	if not modules:return
	stage=clampf(amount,0.,1.)
	for unit in service:
		unit[0].position=unit[1]+unit[2]*.82*smoothstep(0.,.38,stage)
	for unit in modules:
		unit[0].position=unit[1]+Vector3.BACK*unit[2]*smoothstep(.38,1.,stage)

