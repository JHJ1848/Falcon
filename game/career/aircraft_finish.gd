extends RefCounted
# Colours are sRGB. Each row describes the body, inset panels, leading edges,
# squadron flash and the fully upgraded coating of the same airframe.
const PALETTES := [
	["717e88", "454f5b", "98a5ad", "669eb4", "394f63"],
	["a7b6c1", "626f7d", "c0c7cb", "9f694f", "778fa4"],
	["3a4653", "262f39", "53616d", "a68b60", "242d3c"],
]
# Medal and pilot-rank liveries share the same palette layout. Finish upgrades
# preserve the identity of the award, including the polar white shell.
const AWARDS := [
	["506b7e", "2d414f", "bfced4", "83bace", "344e60"],
	["494949", "303134", "c8bba4", "ac6945", "363435"],
	["d3dce2", "a2b1bf", "e4eaed", "203751", "b7c8d7"],
	["393f47", "292e34", "57606a", "c99f5c", "2c3037"],
	["376370", "1b3e49", "c4dcd0", "52debe", "224656"],
	["ad825e", "685043", "d6b986", "8b3529", "956e52"],
	["242942", "10192b", "93b8e2", "aca0ff", "191f32"],
]
const PAINT := preload("res://career/aircraft_paint.gdshader")
const GLASS := preload("res://career/aircraft_canopy.gdshader")
const BODY := 0
const WING := 1
const FIN := 2
const SPINE := 3
const COWL := 4
static var _grain: Texture2D
static var _serials := {}

static func _palette(airframe: int, livery: int) -> Array:
	return AWARDS[livery - 1] if livery > 0 and livery <= AWARDS.size() else PALETTES[airframe]

static func swatches(airframe: int, livery: int) -> Array[Color]:
	var row := _palette(airframe, livery)
	return [Color(row[0]), Color(row[2] if livery in [1, 2] else row[1]), Color(row[3])]

# Paint only the imported shell. The factory material remains on the shared mesh,
# so changing levels in the bay is idempotent. Impact copies surface overrides
# onto each cut in its original local coordinates. Material overlays stay free.
static func apply(ship: Node3D, airframe: int, levels: Array, livery: int = 0, number: int = -2) -> void:
	if livery < 0 or livery > AWARDS.size():
		livery = 0
	if number == -2:
		number = Profile.logbook.serial(airframe)
	var camouflaged := livery in [2, 3, 6]
	var finish := clampi(int(levels[7]), 1, Profile.Design.max_level(airframe)) if levels.size() > 7 else 1
	var cache := {}
	for mesh: MeshInstance3D in ship.find_children("SM_*", "MeshInstance3D", true, false):
		var part := String(mesh.name).trim_prefix("SM_")
		if part.begins_with("Turbine") or part.begins_with("Fan") or part.begins_with("Nozzle"):
			continue
		var zone := BODY
		if part.begins_with("Wing"):
			zone = WING
		elif part.begins_with("Rudder") and airframe != 2:
			zone = FIN
		elif part == "Spine":
			zone = SPINE
		elif part.begins_with("Cowling"):
			zone = COWL
		# The GLB uses translation-only pivots. Keep camouflage continuous
		# across the deployed wing and its flap, then let each follow its hinge.
		var offset := Vector3.ZERO
		if camouflaged:
			var pivot: Node3D = mesh
			while pivot != ship:
				offset += pivot.position
				pivot = pivot.get_parent_node_3d()
		for surface in mesh.mesh.get_surface_count():
			var original := mesh.mesh.surface_get_material(surface)
			if not original is StandardMaterial3D:
				continue
			var tag := original.resource_name.trim_prefix("MAT_")
			if tag == "SolarGold":
				var glass := ShaderMaterial.new()
				glass.shader = GLASS
				mesh.set_surface_override_material(surface, glass)
				continue
			var key := (part if camouflaged else str(zone)) + tag
			if not cache.has(key):
				cache[key] = _material(tag, airframe, zone, Profile.Design.trim(finish), livery, offset, number)
			if cache[key] != null:
				mesh.set_surface_override_material(surface, cache[key])

static func _material(tag: String, frame: int, zone: int, polish: float, livery: int, offset: Vector3, number: int = -1) -> Material:
	var palette := _palette(frame, livery)
	var body := Color(palette[0]).lerp(Color(palette[4]), polish)
	var panels := Color(palette[1]).lerp(body.darkened(0.18 if livery == 3 else 0.43), 0.55 * polish)
	var edge := Color(palette[2]).lerp(body, 0.32 * polish)
	if livery in [1, 2]:
		edge = body.lightened(0.16 - 0.05 * polish)
	var stripe := Color(palette[3]).lightened(0.085 * polish)
	var base: Color
	match tag:
		"Skin", "Titanium":
			base = body
		"Gunmetal", "Laminated":
			base = panels
		"Satin", "Leading":
			base = edge
		"Ceramic":
			base = edge.lightened(0.11)
		"Vermilion":
			base = panels.lerp(Color("252f36"), 0.5)
		"Flash":
			base = edge if livery == 4 else stripe
		"Graphene":
			if zone != WING:
				return null
			base = panels.darkened(0.30)
		_:
			return null
	var mat := ShaderMaterial.new()
	mat.shader = PAINT
	mat.set_shader_parameter("base_paint", base)
	mat.set_shader_parameter("trim_paint", stripe)
	mat.set_shader_parameter("inlay_paint", Color(palette[2]))
	mat.set_shader_parameter("panel_paint", panels)
	mat.set_shader_parameter("finish", polish)
	mat.set_shader_parameter("airframe", frame)
	mat.set_shader_parameter("zone", zone)
	mat.set_shader_parameter("livery", livery)
	mat.set_shader_parameter("rest_offset", offset)
	mat.set_shader_parameter("edge_metal", tag == "Satin" or tag == "Leading")
	mat.set_shader_parameter("grain", _grain_map())
	if zone == FIN or (zone == WING and frame == 2):
		mat.set_shader_parameter("serial", _serial(frame, number))
	return mat

static func _grain_map() -> Texture2D:
	if not _grain:
		var noise := FastNoiseLite.new()
		noise.seed = 302
		noise.frequency = 0.19
		noise.fractal_octaves = 3
		var image := noise.get_seamless_image(256, 256)
		image.generate_mipmaps()
		_grain = ImageTexture.create_from_image(image)
	return _grain

# Original cut stencils. Rasterise once per type and retain filtered mip levels
# for the steep viewing angles of the chase camera.
const ZERO := "M12 5H35L42 12V52L35 59H12L5 52V12ZM16 15V49H31V15Z"
const CODES := [
	ZERO + " M54 15L66 5H76V59H64V19L54 26Z",
	"M5 12L12 5H35L42 12V29L17 46V49H42V59H5V41L31 23V15H16V22H5Z M48 5H87V15L66 59H53L75 15H48Z",
	ZERO + " M56 5H79L86 12V52L79 59H56L49 52V45H60V49H75V37H56L49 30V12ZM60 15V27H75V15Z"
]
# Each numeral is cut from the same 37 × 54 stencil. Use a separate SVG path
# per digit so holes in 0, 4, 6, 8 and 9 stay transparent at steep angles.
const DIGITS := [
	ZERO, "M9 15L21 5H31V59H19V19L9 26Z",
	"M5 12L12 5H35L42 12V29L17 46V49H42V59H5V41L31 23V15H16V22H5Z",
	"M5 5H35L42 12V26L36 32L42 38V52L35 59H5V49H31V37H15V27H31V15H5Z",
	"M5 36L25 5H37V35H42V45H37V59H26V45H5ZM16 35H26V19Z",
	"M5 5H42V15H16V26H35L42 33V52L35 59H5V49H31V36H5Z",
	"M12 5H42V15H16V26H35L42 33V52L35 59H12L5 52V12ZM16 36V49H31V36Z",
	"M4 5H43V15L22 59H9L31 15H4Z",
	"M12 5H35L42 12V26L36 32L42 38V52L35 59H12L5 52V38L11 32L5 26V12ZM16 15V27H31V15ZM16 37V49H31V37Z",
	"M12 5H35L42 12V52L35 59H12L5 52V45H16V49H31V37H12L5 30V12ZM16 15V27H31V15Z"
]
static func _serial(frame: int, number: int = -1) -> Texture2D:
	var key := number if number >= 0 and number <= 99 else -frame - 1
	if not _serials.has(key):
		var image := Image.new()
		var path := '<svg xmlns="http://www.w3.org/2000/svg" width="92" height="64"><g fill="white" fill-rule="evenodd">%s</g><path stroke="black" stroke-width="1.5" d="M0 32H92"/></svg>'
		var stencil := '<path d="%s"/>' % CODES[frame]
		if key >= 0:
			stencil = '<path d="%s"/><path transform="translate(44 0)" d="%s"/>' % [DIGITS[key / 10], DIGITS[key % 10]]
		if image.load_svg_from_string(path % stencil, 4.0) != OK:
			return null
		image.convert(Image.FORMAT_R8)
		image.generate_mipmaps()
		_serials[key] = ImageTexture.create_from_image(image)
	return _serials[key]
