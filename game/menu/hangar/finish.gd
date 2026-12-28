extends RefCounted
## Slot paints are overrides on this instance only. No resource used by flight,
## damage or the profile is modified. Units own their moving-surface finishes.
const Factory = preload("res://career/aircraft_finish.gd")
const SKIN := preload("res://menu/hangar/skin.gdshader")
const STOCK := {
	"Skin":0,"Titanium":0,"Gunmetal":1,"Laminated":1,"Satin":2,"Leading":2,
	"Graphene":3,"Ceramic":4,"Gasket":5,"BluedSteel":6,"Vermilion":1
}
const LAYERS := ["shell","panel","rim","stripe","cured"]
var palette:Array
var materials:Array[ShaderMaterial]=[]
var secondary:Array[ShaderMaterial]=[]
static var _surface_map:ImageTexture
static var _plates:Dictionary={}

func _colours(frame:int, paint:int, serial:int) -> void:
	var colours:=Factory._palette(frame,paint)
	palette=[]
	for colour in colours:palette.append(Color(colour))
	palette.append(paint)
	palette.append(serial)

func _swatch(layer:ShaderMaterial,paint:int) -> void:
	for k in LAYERS.size():layer.set_shader_parameter(LAYERS[k],palette[k])
	layer.set_shader_parameter("livery",paint)

func repaint(frame:int, paint:int, serial:int) -> void:
	_colours(frame,paint,serial)
	for layer in materials:_swatch(layer,paint)

# Imported cowls include shallow fixed deck hatches and pipes. Their seats
# conflict with the moving access doors. Keep the continuous lofts on this
# instance only, leaving the flight meshes and their material arrays intact.
static func _bare_deck(node:MeshInstance3D, zone:int) -> void:
	var keep:=["Gunmetal","Vermilion"] if zone==1 else ["Titanium","Warning"]
	var original:=node.mesh
	var outer:=ArrayMesh.new()
	for i in original.get_surface_count():
		var skin:=original.surface_get_material(i)
		if not skin or skin.resource_name.trim_prefix("MAT_").get_slice(".",0) not in keep:continue
		outer.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,original.surface_get_arrays(i))
		outer.surface_set_material(outer.get_surface_count()-1,skin)
	if outer.get_surface_count()>0:node.mesh=outer

func apply(rig:Node3D, frame:int, paint:int, grade:int, serial:int) -> void:
	_colours(frame,paint,serial)
	materials.clear()
	preload("res://menu/hangar/avionics_shell.gd").fit(rig,frame)
	var texture:=pack_surfaces()
	var plate:=labels(frame)
	for node:MeshInstance3D in rig.find_children("SM_*","MeshInstance3D",true,false):
		var part:=String(node.name).trim_prefix("SM_")
		if part.begins_with("Nozzle") or part.begins_with("Fan") or part.begins_with("Turbine") or part=="Canopy":
			continue
		var zone:=0
		if part.begins_with("Cowling"):zone=1
		elif part.begins_with("Chine"):zone=2
		elif part=="Spine":zone=3
		elif part=="Radome" and frame==2:zone=5
		elif part!="Keel":zone=4
		var offset:=Vector3.ZERO
		var ancestor:Node3D=node
		while ancestor!=rig:
			offset+=ancestor.position
			ancestor=ancestor.get_parent_node_3d()
		for i in node.mesh.get_surface_count():
			var base:=node.mesh.surface_get_material(i)
			if not base:continue
			var code:=base.resource_name.trim_prefix("MAT_").get_slice(".",0)
			if not STOCK.has(code):continue
			var layer:=ShaderMaterial.new()
			layer.shader=SKIN
			_swatch(layer,paint)
			layer.set_shader_parameter("stock",STOCK[code])
			layer.set_shader_parameter("frame_id",frame)
			layer.set_shader_parameter("zone",zone)
			layer.set_shader_parameter("offset",offset)
			layer.set_shader_parameter("plates",plate)
			layer.set_shader_parameter("surface_map",texture)
			layer.set_shader_parameter("finish",Profile.Design.trim(grade))
			node.set_surface_override_material(i,layer)
			materials.append(layer)

func bind_moving(units:Array, grade:int) -> void:
	secondary.clear()
	for unit in units:
		if not is_instance_valid(unit):continue
		if unit.has_method("surface_finish"):
			var surface:ShaderMaterial=unit.surface_finish()
			secondary.append(surface)
			surface.set_shader_parameter("finish",Profile.Design.trim(grade))
		for geo in unit.find_children("*","GeometryInstance3D",true,false):
			var mat:Material=geo.material_override
			if mat is ShaderMaterial and mat.has_meta("aero_shell") and not secondary.has(mat):
				secondary.append(mat)
				mat.set_shader_parameter("finish",Profile.Design.trim(grade))

func set_grade(t:float) -> void:
	for mat in materials:mat.set_shader_parameter("finish",t)
	for mat in secondary:mat.set_shader_parameter("finish",t)

func set_echo(power:float) -> void:
	for mat in secondary:mat.set_shader_parameter("echosound",power)

# Linear RGBA micro-surface stock. See tools/hangar/bake_alloy.gd.
static func pack_surfaces() -> ImageTexture:
	if not _surface_map:
		_surface_map=ImageTexture.create_from_image(preload("res://menu/hangar/alloy.res"))
	return _surface_map

# Pre-rasterised stencils, kept pixel-for-pixel with their mip chains.
# Sources and regeneration live in tools/hangar/bake_grain.gd.
const PLATES=[
	preload("res://menu/hangar/plates_0.res"),
	preload("res://menu/hangar/plates_1.res"),
	preload("res://menu/hangar/plates_2.res")]
static func labels(frame:int) -> ImageTexture:
	if not _plates.has(frame):_plates[frame]=ImageTexture.create_from_image(PLATES[frame])
	return _plates[frame]
