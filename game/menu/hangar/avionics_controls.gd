extends RefCounted
## Physical controls and engraved legends. Dimensions are in metres relative
## to either the instrument carriage or the fixed pressure hull.
const Loft = preload("res://menu/hangar/avionics_loft.gd")
const Stencils = preload("res://menu/hangar/avionics_stencils.gd")
const Fab = preload("res://menu/hangar/fabrication.gd")
const BLACK = Color("101518")
const RUBBER = Color("222a2b")
const HOUSING = Color("364149")
const METAL = Color("758282")
const LEGEND = Color("d2d8cb")
const AMBER = Color("e5a347")
const KEYLABELS = [
	["NAV","HDG","ATT","HGT","BRT"],
	["ENG","ELEC","HYD","FUEL","SYS"],
	["RNG","ELV","TRK","ANT","TGT"],
	["WARN","MASTER","ARM","CAUT","TEST"]
]
static var _plates := {}

static func _legend(parent:Node3D, at:Vector3, size:Vector2, row:int, basis:Basis) -> void:
	if not _plates.has(row):
		var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="1000" height="80">'
		for i in 5:
			var word:String = KEYLABELS[row][i]
			var scale := minf(6.,153./(6.*word.length()-2.))
			var dx := roundi(100.-(6.*word.length()-2.)*scale*.5)
			svg += Stencils._text(word,200*i+dx,roundi(40.-4.*scale),scale,"#b1c3b6")
		var image := Image.new()
		if image.load_svg_from_string(svg+"</svg>")!=OK:return
		image.generate_mipmaps()
		var mat := StandardMaterial3D.new()
		mat.albedo_texture=ImageTexture.create_from_image(image)
		mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		_plates[row]=mat
	var plane:=QuadMesh.new()
	plane.size=size
	var ink:=Fab.mesh_node(parent,plane,_plates[row],at)
	ink.basis=basis
	ink.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ink.set_meta("no_scan",true)

static func _bolt(b:Loft,p:Vector3,base:Basis) -> void:
	b.paint(BLACK,.42,.49)
	b.taper(p-base.z*.001,p+base.z*.0007,.005,.0048,10)
	b.paint(METAL,.75,.31)
	b.taper(p+base.z*.0006,p+base.z*.0016,.0039,.0033,10)
	b.paint(BLACK,.51,.48)
	b.bezel(p+base.z*.0016,Vector3(.005,.001,.0006),.0001,base*Basis(Vector3.BACK,.74))

static func _rotary(b:Loft,p:Vector3,base:Basis,r:float,value:float) -> void:
	var dial:=base*Basis(Vector3.BACK,value)
	var top:=p+base.z*r*1.18
	b.paint(METAL,.72,.29)
	b.taper(p-base.z*.0008,p+base.z*.0032,r*1.15,r*1.124,18)
	b.paint(RUBBER,.19,.56)
	b.taper(p+base.z*.003,top,r,r*.91,20)
	b.paint(HOUSING,.32,.41)
	b.taper(top,top+base.z*.002,r*.91,r*.82,20)
	for i in 12:
		var tooth:=dial*Basis(Vector3.BACK,i*PI/6.)
		b.bezel(p+tooth*Vector3(0,r*.954,r*.623),Vector3(r*.194,r*.123,r*.8),r*.051,tooth)
	b.paint(LEGEND,.18,.47)
	b.bezel(top+dial*Vector3(0,r*.517,.0021),Vector3(r*.185,r*.69,.0012),.0005,dial)
	for j in range(-3,4):
		var mark:=base*Basis(Vector3.BACK,j*.63)
		b.bezel(p+mark*Vector3(0,r*1.345,0),Vector3(.0016,r*.23,.0012),.0004,mark)

static func bezel(b:Loft,parent:Node3D,p:Vector3,face:Basis,w:float,h:float,kind:int) -> void:
	for sign_x:float in [-1.,1.]:
		for sign_y:float in [-1.,1.]:
			_bolt(b,p+face*Vector3(sign_x*(.5*w+.004),sign_y*(.5*h+.005),.0245),face)
		b.paint(HOUSING,.34,.54)
		b.bezel(p+face*Vector3(0,sign_x*(.5*h+.003),.025),Vector3(w-.008,.003,.0026),.0005,face)
	var y:=-h*.5-.023
	b.paint(BLACK,.24,.62)
	b.bezel(p+face*Vector3(0,y,.011),Vector3(w,.026,.023),.006,face)
	for col in 5:
		b.paint(HOUSING,.27,.46)
		b.bezel(p+face*Vector3((col-2)*w*.19,y,.024),Vector3(w*.166,.018,.012),.003,face)
	_legend(parent,p+face*Vector3(0,y,.0306),Vector2(.95*w,.014),kind,face)

static func brow(parent:Node3D,frame:int,level:int) -> void:
	var b:=Loft.new()
	# Detachable glare shield with two rows of demister slots. Encoders,
	# annunciators and borosilicate combiner share one removable mounting.
	for side:float in [-1.,1.]:
		var at:=Vector3(.273*side,.188,0)
		b.paint(HOUSING,.32,.53)
		b.bezel(at,Vector3(.15,.006,.153),.004)
		b.paint(BLACK,.11,.7)
		for i in 7:
			b.bezel(at+Vector3(0,.0035,(i-3)*.019),Vector3(.122,.003,.011),.0012)
		var point:=Vector3(side*.179,.18,.116)
		b.paint(HOUSING,.46,.51)
		b.bezel(point,Vector3(.044,.059,.057),.009)
		b.paint(RUBBER,.39,.42)
		b.taper(point-Vector3.RIGHT*.018,point+Vector3.RIGHT*.018,.025,.025,18)
		_bolt(b,point+Vector3.BACK*.028,Basis.IDENTITY)
		_rotary(b,Vector3(.329*side,.169,.124),Basis.IDENTITY,.01635,side*(.94-.152*frame))
		var plate:=Vector3(.257*side,.17,.125)
		b.paint(BLACK,.23,.52)
		b.bezel(plate,Vector3(.093,.034,.006),.005)
		for i in 4:
			b.paint((Color("753a23") if i==0 else Color("293531")) if i<=level else RUBBER,.23,.35)
			b.bezel(plate+Vector3(.0214*(i-1.5),0,.004),Vector3(.018,.019,.005),.001)
			b.paint(AMBER if i==0 else METAL,.36,.38)
			b.bezel(plate+Vector3(.0214*(i-1.5),0,.0068),Vector3(.012,.003,.001),.0004)
	var axis:=Vector3(0,.18,.116)
	for i in range(-3,4):
		var point:=axis+Vector3.RIGHT*i*.046
		b.paint(RUBBER if i%2==0 else HOUSING,.38,.42)
		b.taper(point-Vector3.RIGHT*.0224,point+Vector3.RIGHT*.0224,.0204,.0204,18)
		if i%2==0:
			b.paint(METAL,.71,.36)
			b.taper(point-Vector3.RIGHT*.013,point-Vector3.RIGHT*.01,.021,.021,18)
	var rail:=Vector3(0,-.179,.091)
	var base:=Basis(Vector3.RIGHT,-.24)
	b.paint(RUBBER,.28,.46)
	b.bezel(rail,Vector3(.407,.087,.081),.017,base)
	for i in 5:
		var p:=rail+base*Vector3((i-2)*.054,0,.041)
		b.paint(Color("64281d") if i==2 else HOUSING,.24,.39)
		b.bezel(p,Vector3(.048,.029,.014),.005,base)
		if i==2:
			b.paint(AMBER,.2,.42)
			for s:float in [-1.,1.]:
				b.bezel(p+base.x*.025*s,Vector3(.004,.04,.024),.001,base)
	_legend(parent,rail+base.z*.049,Vector2(.27,.022),3,base)
	for s:float in [-1.,1.]:
		_rotary(b,rail+base*Vector3(s*.168,0,.04),base,.0202,s*.91)
	b.attach(parent,"InstrumentDimmingAndWarnings")

static func pedestal(parent:Node3D,side:float,point:Vector3) -> void:
	var b:=Loft.new()
	var base:=Basis(Vector3.RIGHT,-PI*.5)
	for i in 13:
		if i>=5 and i<=8:continue
		var p:=point+Vector3(0,.132,-.45+i*.073)
		var lever:=p+Vector3(side*.032,0,0)
		_rotary(b,p-Vector3(side*.018,0,0),base,.0158,cos(i*1.33)*1.32)
		b.paint(METAL,.7,.33)
		b.taper(lever,lever+Vector3.UP*.005,.012,.011,10)
		var top:=lever+Vector3(0,.033,-.008 if i%2==1 else .008)
		b.taper(lever,top,.004,.003,8)
		b.paint(AMBER if i==2 else LEGEND,.19,.47)
		b.taper(top,top+Vector3.UP*.011,.005,.004,8)
		if i==2:
			for s:float in [-1.,1.]:
				var root:=lever+Vector3(.014*s,0,0)
				b.paint(Color("973a2c"),.19,.5)
				b.bezel(root+Vector3.UP*.017,Vector3(.004,.036,.039),.002)
		b.paint(LEGEND,.27,.49)
		b.bezel(p+Vector3(0,.0,.033),Vector3(.092,.0014,.0016),.0002)
	var pedal:=Vector3(side*.132,.393,-3.637)
	var tilt:=Basis(Vector3.RIGHT,-.34)
	b.paint(HOUSING,.62,.4)
	b.taper(pedal-tilt.z*.036,pedal+Vector3(0,-.21,-.108),.018,.021)
	b.bezel(pedal,Vector3(.134,.183,.039),.017,tilt)
	b.paint(RUBBER,.21,.56)
	for j in 8:
		b.bezel(pedal+tilt*Vector3(0,.019*(j-3.5),.021),Vector3(.115,.008,.007),.002,tilt)
	for sx:float in [-1.,1.]:
		_bolt(b,pedal+tilt*Vector3(.052*sx,.079,.02),tilt)
	b.attach(parent,"PedalsAndSwitches")
