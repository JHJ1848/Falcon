extends RefCounted
# Local cut-letter alphabet. Rasterise a filtered atlas tile at assembly time,
# without a dependency on installed fonts or a per-frame 2D surface.
const LETTERS := {
	"A":"M0 8L2 0L4 8 M1 5H3", "B":"M0 8V0H3L4 1V3L3 4H0 M3 4L4 5V7L3 8Z",
	"C":"M4 2V1L3 0H1L0 1V7L1 8H3L4 7V6", "D":"M0 0H2L4 2V6L2 8H0Z",
	"E":"M4 0H0V8H4 M0 4H3", "F":"M4 0H0V8 M0 4H3", "G":"M4 2V1L3 0H1L0 1V7L1 8H4V4H2",
	"H":"M0 0V8 M4 0V8 M0 4H4", "I":"M0 0H4 M2 0V8 M0 8H4",
	"J":"M4 0V7L3 8H1L0 7V6", "K":"M0 0V8 M4 0L0 4L4 8", "L":"M0 0V8H4",
	"M":"M0 8V0L2 4L4 0V8", "N":"M0 8V0L4 8V0", "O":"M1 0H3L4 1V7L3 8H1L0 7V1Z",
	"P":"M0 8V0H3L4 1V3L3 4H0", "R":"M0 8V0H3L4 1V3L3 4H0 M2 4L4 8",
	"S":"M4 1L3 0H1L0 1V3L1 4H3L4 5V7L3 8H1L0 7", "T":"M0 0H4 M2 0V8",
	"U":"M0 0V7L1 8H3L4 7V0", "V":"M0 0L2 8L4 0", "W":"M0 0L1 8L2 4L3 8L4 0",
	"X":"M0 0L4 8 M4 0L0 8", "Y":"M0 0L2 4L4 0 M2 4V8", "Z":"M0 0H4L0 8H4",
	"0":"M1 0H3L4 1V7L3 8H1L0 7V1Z M0 6L4 2", "1":"M0 2L2 0V8 M0 8H4",
	"2":"M0 1L1 0H3L4 1V3L0 7V8H4", "3":"M0 0H3L4 1V3L3 4H1 M3 4L4 5V7L3 8H0",
	"4":"M3 8V0L0 5H4", "5":"M4 0H0V4H3L4 5V7L3 8H0", "6":"M4 0H1L0 1V7L1 8H3L4 7V5L3 4H0",
	"7":"M0 0H4L1 8", "8":"M1 0H3L4 1V3L3 4H1L0 3V1Z M1 4L0 5V7L1 8H3L4 7V5L3 4",
	"9":"M4 4H1L0 3V1L1 0H3L4 1V7L3 8H0", "-":"M0 4H4", "/":"M0 8L4 0"
}
static var _cache := {}

static func _text(line: String, x: int, y: int, size: float, ink: String) -> String:
	var shapes := ""
	for i in line.length():
		var path: String = LETTERS.get(line[i], "")
		if path.length() > 0:
			shapes += '<path transform="translate(%d 0)" d="%s"/>' % [6 * i, path]
	return '<g transform="translate(%d %d) scale(%.2f)" fill="none" stroke="%s" stroke-width="1.05" stroke-linejoin="round">%s</g>' % [x, y, size, ink, shapes]

static func plate(frame: int, level: int, caution: bool) -> Material:
	var key := -1 if caution else frame * 10 + level
	if _cache.has(key):
		return _cache[key]
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="324" height="104">'
	if caution:
		svg += '<path fill="#942f24" stroke="#e1cfab" stroke-width="3" d="M8 8H114L61 97Z"/>'
		svg += '<path fill="#e1cfab" d="M54 22H68L65 51H57ZM57 57H65V65H57Z"/>'
		svg += _text("DANGER", 127, 9, 5.28, "#cf644c")
		svg += _text("EJECTION SEAT", 126, 66, 2.47, "#d9d4bb")
	else:
		svg += '<rect x="3" y="3" width="318" height="98" rx="9" fill="#222a2a" stroke="#939b94" stroke-width="5"/>'
		svg += '<path fill="#ba8d44" d="M18 17H56V87H18Z"/>'
		svg += _text("AESA-" + ["01", "27", "09"][frame] + "  R" + str(level), 73, 16, 3.48, "#d9d7c1")
		svg += _text("RF MODULE / DC BUS", 73, 64, 2.04, "#a5b0ad")
		for i in range(5):
			svg += '<path stroke="#222a2a" stroke-width="4" d="M22 %dL52 %d"/>' % [31 + 13 * i, 19 + 13 * i]
	var raster := Image.new()
	if raster.load_svg_from_string(svg + "</svg>", 2.0) != OK:
		return null
	raster.generate_mipmaps()
	var material := StandardMaterial3D.new()
	material.albedo_texture = ImageTexture.create_from_image(raster)
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.alpha_scissor_threshold = 0.42
	material.roughness = 0.57
	material.metallic = 0.12
	_cache[key] = material
	return material
