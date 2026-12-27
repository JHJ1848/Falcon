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
		if zone in [1,3]:_bare_deck(node,zone)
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

# Original single-stroke stencil artwork, four independent maintenance placards.
const GLYPHS={
	"A":"M0 10L3 0L6 10M1 7H5","B":"M0 0V10H5L6 9V6L5 5H0M0 0H5L6 1V4L5 5",
	"C":"M6 2L5 0H1L0 1V9L1 10H5L6 8","D":"M0 0H4L6 2V8L4 10H0Z",
	"E":"M6 0H0V10H6M0 5H5","F":"M0 10V0H6M0 5H5","G":"M6 2L5 0H1L0 1V9L1 10H5L6 9V5H3",
	"H":"M0 0V10M6 0V10M0 5H6","I":"M0 0H6M3 0V10M0 10H6",
	"K":"M0 0V10M6 0L0 5L6 10","L":"M0 0V10H6","M":"M0 10V0L3 6L6 0V10",
	"N":"M0 10V0L6 10V0","O":"M1 0H5L6 1V9L5 10H1L0 9V1Z",
	"P":"M0 10V0H5L6 1V5L5 6H0","R":"M0 10V0H5L6 1V4L5 5H0M2 5L6 10",
	"S":"M6 1L5 0H1L0 1V4L6 6V9L5 10H1L0 9","T":"M0 0H6M3 0V10",
	"U":"M0 0V9L1 10H5L6 9V0","V":"M0 0L3 10L6 0","X":"M0 0L6 10M6 0L0 10",
	"0":"M1 0H5L6 1V9L5 10H1L0 9V1ZM0 8L6 2","1":"M0 2L3 0V10M0 10H6",
	"2":"M0 1L1 0H5L6 1V4L0 9V10H6","7":"M0 0H6L2 10","9":"M6 5H1L0 4V1L1 0H5L6 1V9L5 10H1",
	"-":"M1 5H5","/":"M0 10L6 0"
}

static func _word(text:String,x:int,y:int,k:float) -> String:
	var svg:='<g transform="translate(%s %s) scale(%s)">'%[x,y,k]
	for i in text.length():
		if GLYPHS.has(text[i]):svg+='<path transform="translate(%d 0)" d="%s"/>'%[i*9,GLYPHS[text[i]]]
	return svg+"</g>"

static func labels(frame:int) -> ImageTexture:
	if _plates.has(frame):return _plates[frame]
	var svg:='<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256"><g stroke="white" fill="none" stroke-width="1.55">'
	svg+='<path d="M9 29L45 7V16H240V47H45V56Z"/>'
	svg+=_word("RESCUE",69,21,2.25)
	svg+='<path d="M8 115L32 71L56 115ZM32 86V101M32 104V109M67 74H239M67 114H239"/>'
	svg+=_word("DANGER",74,81,2.7)
	svg+=_word(["NF-01","KX-27","VX-09"][frame],9,144,2.9)
	svg+=_word("PANEL  R-17",148,143,1.)
	svg+=_word("LIFT  HERE",148,162,1.)
	svg+=_word("GROUND",19,208,2.9)
	svg+='<path d="M198 196V221M178 221H218M184 230H212M189 239H207"/></g></svg>'
	var image:=Image.new()
	if image.load_svg_from_string(svg,5.)!=OK:return null
	image.convert(Image.FORMAT_R8)
	image.generate_mipmaps()
	_plates[frame]=ImageTexture.create_from_image(image)
	return _plates[frame]
