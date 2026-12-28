extends SceneTree
## Preserve the exact two seamless material maps, including their mip chains.
func _initialize():
	var errors:=0
	for recipe in [[302,.19,3,"skin"],[612,.21,4,"service"]]:
		var noise:=FastNoiseLite.new()
		noise.seed=recipe[0]
		noise.frequency=recipe[1]
		noise.fractal_octaves=recipe[2]
		var img:=noise.get_seamless_image(256,256)
		img.generate_mipmaps()
		var path:="res://menu/hangar/grain_%s.res"%recipe[3]
		if ResourceSaver.save(img,path,ResourceSaver.FLAG_COMPRESS)!=OK:errors+=1
		elif load(path).get_data()!=img.get_data():errors+=1
		print(path," / ",img.get_data_size())
	for i in 3:
		var img:=labels(i)
		var path:="res://menu/hangar/plates_%d.res"%i
		if img==null or ResourceSaver.save(img,path,ResourceSaver.FLAG_COMPRESS)!=OK:errors+=1
		elif load(path).get_data()!=img.get_data():errors+=1
		print(path," / ",img.get_data_size())
	quit(errors)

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

static func labels(frame:int) -> Image:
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
	return image
