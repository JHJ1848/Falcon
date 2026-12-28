extends Node3D
# One instance per ordinary free-flight landscape. This node has no frame
# callbacks of its own: the session supplies its simulation time and pause.
const Sites=preload("res://expedition/reserve.gd")
const Atmosphere=preload("res://expedition/weather.gd")
const Events=preload("res://expedition/encounters.gd")
const Radio=preload("res://expedition/radio.gd")
const INDUSTRIAL=preload("res://expedition/industrial.gdshader")
const DISCOVERY:=210.
const ANTENNAS=[Vector3.ZERO,Vector3(73.,29.,32.),Vector3.ZERO,
	Vector3(-77.,29.,-11.),Vector3.ZERO,Vector3(-59.,32.,28.)]
var game
var region:int
var sites:Array[Vector3]=[]
var known:=[false,false]
var wind:=Vector3.ZERO
var turbulence:=Vector2.ZERO
var cloud:=0.
var weather:=Atmosphere.new()
var encounters:=Events.new()
var on_station:=false
var _finish:=ShaderMaterial.new()
var _hud:Control
var _run
var _rotors:Array[MeshInstance3D]=[]
var _bound:=false

func build(session):
	if _bound or Profile.operation>=0 or not session.stage.get("free",false):return
	game=session
	region=game.stage.region
	sites.assign(game.valley.get_meta(&"expedition_sites",[]))
	if sites.size()!=2:
		push_error("Expedition requires the two surveyed locations before world contact is bound.")
		return
	_bound=true
	_finish.shader=INDUSTRIAL
	_finish.set_shader_parameter("region",region)
	_finish.set_shader_parameter("economy",game.valley.economy)
	_finish.set_shader_parameter("joints",game.valley.rock.get_shader_parameter("joints"))
	_finish.set_shader_parameter("grain",game.valley.rock.get_shader_parameter("floor_bump"))
	for i in 2:
		known[i]=Profile.logbook.discovered(region,i)
		_mount(i)
	if region==0:
		for node in game.valley.get_children():
			if node.has_method("round_body"):
				for x in [-21.,21.]:
					for z in [-21.,21.]:
						node.round_body(sites[0]+Vector3(x,0.,z),2.48,5.2)
	weather.bind(self)
	encounters.bind(self)
	_run=game.run
	if game.hud:_attach_hud()
	else:call_deferred("_attach_hud")

func _attach_hud():
	if not is_inside_tree() or not is_instance_valid(game.hud):return
	_hud=Radio.new()
	_hud.name="ExpeditionRadio"
	_hud.host=self
	_hud.game=game
	_hud.hide()
	game.hud.add_child(_hud)
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func prop(asset:String)->Node3D:
	var scene:PackedScene=load("res://expedition/%s.glb"%asset)
	var model:Node3D=scene.instantiate()
	for node:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		node.material_override=_finish
	add_child(model)
	return model

func _mount(slot:int):
	var id:=region*2+slot
	var model:=prop(Sites.FILES[id])
	model.position=sites[slot]
	for part:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		var group:=String(part.name)
		if group.begins_with("Rotor"):
			part.position=ANTENNAS[id]
			_rotors.append(part)
		if group.begins_with("Rock"):
			part.material_override=game.valley.rock
		if group.begins_with("Core") or group.begins_with("Rock"):
			_index(part,model.transform*part.transform)
			continue
		var fine:=group.begins_with("Trim")
		var minor:=group.begins_with("Plant") or fine
		part.visibility_range_end=(338. if fine else 1450.) if minor else 3480.
		if game.valley.economy:part.visibility_range_end*=.78
		part.visibility_range_end_margin=21.
		if fine or game.valley.economy:part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# WorldIndex consumes the actual displayed meshes through the same terrain
# batch contract as the bridges. In particular there is no proxy box over
# either tunnel opening or between the legs of the platform.
func _index(part:MeshInstance3D,pose:Transform3D):
	var multi:=MultiMesh.new()
	multi.transform_format=MultiMesh.TRANSFORM_3D
	multi.mesh=part.mesh
	multi.instance_count=1
	multi.set_instance_transform(0,pose)
	var piece:=MultiMeshInstance3D.new()
	piece.multimesh=multi
	game.valley.stage_remote(part.material_override,part.mesh)
	piece.name="Remote"+String(part.name)
	piece.material_override=part.material_override
	piece.visibility_range_end=3300. if game.valley.economy else 4640.
	piece.visibility_range_end_margin=32.
	piece.set_meta(&"flight_instances",[pose])
	game.valley.add_child(piece)
	part.free()

func anchor(slot:int)->Vector3:
	return sites[slot]+Vector3.UP*Sites.HEIGHT[region*2+slot]

func chime(pitch:float):
	if game.signals:game.signals.pulse(-12.,pitch)
	if game.controller:game.controller.tone=.29

func highlight(title:String):
	if game.recording:game.recording.mark(title,3.7)

func silent()->bool:
	if game.paused or game.leaving or game.hide_instruments or game.demo or game.pilot.failed:return true
	if game.airfield and (game.airfield.guidance or not game.airfield.enroute or game.airfield.on_ground()):return true
	return not game.hud.is_visible_in_tree()

func _sync():
	if _run==game.run:return
	encounters.abort()
	encounters.reset()
	on_station=false
	_run=game.run

func advance(dt:float):
	if not _bound:return
	_sync()
	if not game.paused and not game.leaving:
		weather.advance(dt)
		for dish in _rotors:dish.rotate_y(.71*dt)

func step(dt:float):
	if not _bound:return
	_sync()
	if game.pilot.failed or (game.airfield and game.airfield.on_ground()):
		abort()
		return
	on_station=true
	var pos:Vector3=game.pilot.actual
	for slot in 2:
		if known[slot] or pos.distance_squared_to(anchor(slot))>DISCOVERY*DISCOVERY:continue
		var payout:int=Profile.discover_site(region,slot)
		known[slot]=true
		if payout>0:
			game.run.paid+=payout
			game.run.announce("发现"+Sites.TITLES[region*2+slot]+"    + %d CR"%payout)
			highlight(Sites.TITLES[region*2+slot])
			chime(1.22)
	encounters.tick(dt,silent())

func command(key:int):
	if _bound and key==KEY_J and on_station and not silent():encounters.key()

func abort():
	if not _bound:return
	encounters.abort()
	on_station=false
	if _hud:_hud.hide()
