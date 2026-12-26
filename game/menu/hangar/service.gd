extends Node3D
const Assembly=preload("res://menu/hangar/assembly.gd")
## Hangar-only LRUs. Spine, Keel and the nacelles remain the structural datum.
## No edits to the imported meshes and no second copy of the progression data.
const Fab = preload("res://menu/hangar/fabrication.gd")
const Backbone = preload("res://menu/hangar/service_backbone.gd")
const Cells = preload("res://menu/hangar/service_cells.gd")
const Shell = preload("res://menu/hangar/service_skin.gdshader")
const Catalog = preload("res://menu/catalog.json")
var _unit
static var _marks := {}
static var _grain:ImageTexture
var _finish:ShaderMaterial
var _metal:=ShaderMaterial.new()

func setup(_ship:Node3D, frame:int, slot:int, level:int, palette:Array, jobs:=Assembly.new()) -> void:
	if is_instance_valid(_unit):
		_unit.free()
	var paint:Color = palette[0]
	var trim:Color = palette[1]
	var edge:Color = palette[2]
	var rows:Array = Catalog.data[frame].parts[slot].levels
	var stats:Array = rows[level-1].stats
	var rating := Vector3(stats[0].current,stats[1].current,stats[2].current)
	var shell := ShaderMaterial.new()
	_finish = shell
	shell.shader = Shell
	_metal.shader=preload("res://menu/hangar/service_alloy.gdshader")
	repaint(palette)
	shell.set_shader_parameter("grain", _finish_noise())
	shell.set_shader_parameter("stencil", _placard(frame,slot==6))
	shell.set_shader_parameter("cell", slot==6)
	shell.set_shader_parameter("variant", frame)
	shell.set_shader_parameter("grade", (level-1)*.25)
	if slot==3:
		shell.set_shader_parameter("proof_rating",(rating.x+rating.y)*.005)
	var m := {
		"rating":rating,
		"extra":rating.x-rows[0].stats[0].current,
		"skin":shell,
		"rim":Fab.metal(edge.lerp(paint,.4),.46,.38),
		"paint":Fab.metal(paint.lerp(trim,.12),.31,.47),
		"trim":Fab.metal(trim.lerp(paint,.15),.43,.49),
		"seal":Fab.metal(Color("171e24"),.06,.75),
		"anodized":Fab.metal(Color("3a444c"),.72,.41),
		"steel":Fab.metal(Color("85919b"),.81,.32),
		"nickel":Fab.metal(Color("b7b7ac"),.89,.245),
		"gold":Fab.metal(Color("a58250"),.71,.38),
		"bronze":Fab.metal(Color("825237"),.72,.395),
		"lock":Fab.metal(Color("b77432"),.24,.47),
		"liner":Fab.metal(Color("263037"),.35,.49)
	}
	for id in ["rim","paint","trim"]:
		m[id].set_meta("swatch",_metal)
		m[id].set_meta("mix_index",(["rim","paint","trim"].find(id)+1)*.25)
	_unit = Cells.new() if slot==6 else Backbone.new()
	_unit.name = "ConformalCells" if slot==6 else "DorsalService"
	add_child(_unit)
	_unit.build(frame,level,m,jobs)
	jobs.add(_unit.drive.bind(0.,0.,0.,0.,-1.))

func repaint(palette:Array) -> void:
	var paint:Color=palette[0]
	var trim:Color=palette[1]
	var edge:Color=palette[2]
	_finish.set_shader_parameter("paint",paint)
	_finish.set_shader_parameter("trim",trim)
	_finish.set_shader_parameter("detail",edge)
	_finish.set_shader_parameter("stripe",palette[3])
	_finish.set_shader_parameter("livery",int(palette[5]) if palette.size()>5 else 0)
	_finish.set_shader_parameter("cured",palette[4] if palette.size()>4 else paint.darkened(.16))
	_metal.set_shader_parameter("by_rim",edge.lerp(paint,.4))
	_metal.set_shader_parameter("by_body",paint.lerp(trim,.12))
	_metal.set_shader_parameter("by_trim",trim.lerp(paint,.15))

func coupling(side:int) -> Transform3D:
	return _unit.coupling(side)

func readout() -> String:
	return _unit.readout()

func surface_finish() -> ShaderMaterial:
	return _finish

static func _finish_noise() -> Texture2D:
	if not _grain:
		var noise := FastNoiseLite.new()
		noise.seed = 612
		noise.frequency = .21
		noise.fractal_octaves = 4
		var map := noise.get_seamless_image(256,256)
		map.generate_mipmaps()
		_grain = ImageTexture.create_from_image(map)
	return _grain

func drive(dt:float, activity:float, power:float, cycle:float, fitting:float) -> void:
	if is_instance_valid(_unit):
		_unit.drive(dt,activity,power,cycle,fitting)

# The maintenance cut stencils are paths so a close-up does not depend on
# system fonts or a second atlas import. White is the coverage channel.
static func _placard(frame:int, fuel:bool) -> Texture2D:
	var key := frame+int(fuel)*3
	if _marks.has(key):
		return _marks[key]
	var wording := "M3 25V3H17M3 14H14 M23 3V21L27 25H34L38 21V3 M59 3H45V25H59M45 14H56 M66 3V25H81" if fuel \
		else "M3 25V3L17 25V3 M25 6L28 3H37L40 6V22L37 25H28L25 22Z M72 6L69 3H58L55 6V12L72 16V22L69 25H58L55 22 M79 3H95M87 3V25 M117 3H103V25H117M103 14H114 M125 25V3H137L141 7V12L137 16H125"
	var number:String = [
		"M3 6L6 3H14L17 6V22L14 25H6L3 22Z M24 9L30 3V25",
		"M3 6L6 3H14L17 6V12L3 20V25H17 M24 3H39L29 25",
		"M3 6L6 3H14L17 6V22L14 25H6L3 22Z M39 15H27L24 12V6L27 3H36L39 6V22L36 25H27"
	][frame]
	var path := '<svg xmlns="http://www.w3.org/2000/svg" width="192" height="56"><g fill="none" stroke="white" stroke-width="3.8"><path transform="translate(%d 4)" d="%s"/><path transform="translate(%d 4)" d="%s"/><path stroke-width="1.65" d="M5 38H186 M5 43H66 M122 43H186"/><path stroke-width="2.5" d="M73 43H83 M88 43H97 M102 43H114"/></g></svg>'
	var image := Image.new()
	if image.load_svg_from_string(path % [34 if fuel else 2, wording, 124 if fuel else 148, number], 3.0) != OK:
		return null
	image.convert(Image.FORMAT_R8)
	image.generate_mipmaps()
	_marks[key] = ImageTexture.create_from_image(image)
	return _marks[key]
