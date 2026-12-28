extends Node
## Localize only at presentation boundaries. Save keys, simulation events and
## the strings used to identify a part/mission remain independent of language.
signal changed

const BANK := "res://i18n/"
const LANGUAGES := ["", "zh", "en", ""]
const SINGULAR := {
	"gates":"gate", "beacons":"beacon", "crates":"crate", "layers":"layer",
	"medals":"medal", "charges":"charge", "uses":"use", "parts":"part",
	"legs":"leg", "sorties":"sortie", "upgrades":"upgrade", "liveries":"livery",
	"seconds":"second", "stacks":"stack", "finishes":"finish", "moves":"move",
	"evolutions":"evolution", "slots":"slot", "cards":"card",
}
var interface_locale := "zh"
var voice_locale := "zh"
var subtitle_locale := "zh"
var calls: Dictionary = {}
var _captions := {}
var _words := {}
var _phrases := {}
var _formats := {}
var _cache := {}
var _han := RegEx.create_from_string("[\u3400-\u9fff]")
var _spec := RegEx.create_from_string("%(?:[-+0 ]?[0-9]*(?:\\.[0-9]+)?[dsifxX]|%)")
var _one := RegEx.create_from_string("(?<![.,0-9])\\b1 (?:more )?([a-z]+)\\b")

func _bank(file:String) -> Dictionary:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(BANK+file+".json"))
	if parsed is Dictionary:return parsed
	push_error("Missing language resources: "+file)
	return {}

func _ready():
	calls = _bank("radio")
	for row in calls.values():
		for value in row.values():_captions[value]=true

func configure(language:int, voice:int, subtitles:int) -> void:
	var selected:String = (LANGUAGES[language] if language else
			("zh" if OS.get_locale_language()=="zh" else "en"))
	interface_locale = selected
	voice_locale = LANGUAGES[voice] if voice else selected
	subtitle_locale = LANGUAGES[subtitles] if subtitles else selected
	if selected=="en" and _words.is_empty():_index()
	changed.emit()

func caption(id:String) -> String:
	if subtitle_locale.is_empty() or not calls.has(id):return ""
	return calls[id][subtitle_locale]

func _index():
	_words = _bank("en")
	# Some engine drawings store their legend as a pipe-separated list.
	for key:String in _words.keys():
		if not "|" in key:continue
		var labels := key.split("|")
		var translations := String(_words[key]).split("|")
		for i in mini(labels.size(), translations.size()):
			if not _words.has(labels[i]):_words[labels[i]]=translations[i]
	var keys := _words.keys()
	keys.sort_custom(func(a:String,b:String):return a.length()>b.length())
	for src:String in keys:
		var match_han := _han.search(src)
		if not match_han:continue
		if _spec.search(src):
			var anchor := match_han.get_string()
			if not _formats.has(anchor):_formats[anchor]=[]
			_formats[anchor].append(src)
		else:
			if not _phrases.has(src[0]):_phrases[src[0]]=[]
			_phrases[src[0]].append(src)

var _compiled := {}
var _space := RegEx.create_from_string(" {2,}")

func _quote(part:String)->String:
	return "\\Q"+_space.sub(part,"\\E +\\Q",true)+"\\E"

# The HUD receives already-formatted numeric telemetry. Match only the
# templates indexed by a visible Han character. Preserve signs, zero padding,
# precision, embedded names and literal % characters without parsing floats.
func _template(src:String) -> Array:
	if _compiled.has(src):return _compiled[src]
	var pattern := "(?s)" + ("^" if src.begins_with("%s") else "")
	var start := 0
	for spec in _spec.search_all(src):
		pattern+=_quote(src.substr(start,spec.get_start()-start))
		match spec.get_string().right(1):
			"%":pattern+="%"
			"s":pattern+="(.*?)"
			_:pattern+="([+−-]?[0-9]+(?:\\.[0-9]+)?)"
		start=spec.get_end()
	pattern+=_quote(src.substr(start))+("$" if src.ends_with("%s") else "(?![0-9])")
	var en:String=_words[src]
	var parts:PackedStringArray=[]
	start=0
	for spec in _spec.search_all(en):
		if spec.get_string()=="%%":continue
		parts.append(en.substr(start,spec.get_start()-start).replace("%%","%"))
		start=spec.get_end()
	parts.append(en.substr(start).replace("%%","%"))
	_compiled[src]=[RegEx.create_from_string(pattern),parts]
	return _compiled[src]

func _formatted(value:String) -> String:
	var seen:={}
	var best:RegExMatch
	var parts:PackedStringArray
	for hit in _han.search_all(value):
		var key:=hit.get_string()
		if seen.has(key) or not _formats.has(key):continue
		seen[key]=true
		for src in _formats[key]:
			var template:=_template(src)
			var found:RegExMatch=template[0].search(value)
			if not found:continue
			if not best or found.get_string().length()>best.get_string().length():
				best=found
				parts=template[1]
		if best and best.get_string()==value:break
	if not best:return ""
	var result:=ui(value.left(best.get_start()))+parts[0]
	for i in range(1,parts.size()):
		result+=ui(best.get_string(i))+parts[i]
	return _plural(result+ui(value.substr(best.get_end())))

func _plural(value:String) -> String:
	if not "1 " in value:return value
	var result:=value
	var hits:=_one.search_all(value)
	hits.reverse()
	for hit in hits:
		var word:=hit.get_string(1)
		if SINGULAR.has(word):
			result=result.left(hit.get_start(1))+SINGULAR[word]+result.substr(hit.get_end(1))
	return result

func _compose(value:String) -> String:
	# Joined labels, e.g. aircraft + paint, or a binding + action. Match
	# longest catalog entries first. Unknown fragments stay visible for QA.
	var result:=""
	var i:=0
	while i<value.length():
		var ch:=value[i]
		var piece:=""
		if _phrases.has(ch):
			var tail:=value.substr(i)
			for candidate:String in _phrases[ch]:
				if tail.begins_with(candidate):
					piece=candidate
					break
		if piece.is_empty():
			result+=ch
			i+=1
		else:
			var translated:String=_words[piece]
			if not result.is_empty() and not translated.is_empty() and result[-1] not in " \t\n([/−+·“" and translated[0] not in "., /)×":
				result+=" "
			result+=translated
			i+=piece.length()
	return _plural(result.replace("，",", ").replace("。",". ").replace("「","“").replace("」","”"))

func ui(value:String) -> String:
	if interface_locale!="en" or value.is_empty() or _captions.has(value):return value
	if _words.has(value):return _words[value]
	if _cache.has(value):return _cache[value]
	if not _han.search(value):return value
	var key:=value.strip_edges()
	var result:String=_words.get(key,"")
	if result.is_empty():result=_formatted(key)
	if result.is_empty():result=_compose(key)
	if key!=value:
		var at:=value.find(key)
		result=value.left(at)+result+value.substr(at+key.length())
	if _cache.size()>=2048:_cache.clear()
	_cache[value]=result
	return result

func fit(font:Font, value:String, width:float, pt:int) -> int:
	if width<=0. or pt<=11 or interface_locale!="en" and not _captions.has(value):return pt
	if value.length()*pt<=width and not _captions.has(value):return pt
	var measured:=font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x
	if measured<=width:return pt
	return maxi(11,floori(pt*width/measured))

func assign(node:Control, value:String):
	var translated:=ui(value)
	if node.text==translated:return
	node.text=translated
	if interface_locale!="en" or node.size.x<=0. or not node.is_inside_tree():return
	var pt:=node.get_theme_font_size("font_size")
	if not node.has_meta("design_size"):node.set_meta("design_size",pt)
	var preferred:int=node.get_meta("design_size")
	var width:=node.size.x-(12. if node is Button else 0.)
	var scaled:=fit(node.get_theme_font("font"),translated,width,preferred)
	if scaled!=pt:node.add_theme_font_size_override("font_size",scaled)

func draw(canvas:CanvasItem,font:Font,at:Vector2,value:String,align:int,w:float,pt:int,color:=Color.WHITE):
	var translated:=ui(value)
	canvas.draw_string(font,at,translated,align,w,fit(font,translated,w,pt),color)

func outline(canvas:CanvasItem,font:Font,at:Vector2,value:String,align:int,w:float,pt:int,stroke:int,color:Color):
	var translated:=ui(value)
	canvas.draw_string_outline(font,at,translated,align,w,fit(font,translated,w,pt),stroke,color)
