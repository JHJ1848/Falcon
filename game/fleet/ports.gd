extends RefCounted
## Aircraft-space anchors surveyed on the three glTFs, in metres. +Z aft,
## +Y normal to the equipment rail. A lateral station has mirrored fixtures.
const Design=preload("res://fleet/design.gd")
const Depot=preload("res://fleet/depot.gd")
const ALLOY=preload("res://fleet/alloy.gdshader")
const LEGACY=["engine","tail","wing","keel","canopy","radome","tank","film"]
const TECH={
	# x, y, z, deck angle, roll, width, height, length
	"engine":[1.468,1.02,3.23,.032,0.,.76,.67,.84],
	"keel":[0.,-.66,2.72,.064,PI,.85,.63,.91],
	"canopy":[.63,.785,-1.45,.12,-.5,.44,.48,.80],
	"radome":[0.,-.265,-6.36,.066,PI,.60,.5,.51],
	"tank":[1.47,-.836,1.76,.0,PI,.78,.67,1.34],
	"intake":[1.47,.85,.04,-.126,0.,.91,.91,.94],
	"bleed":[1.47,1.00,1.82,-.04,0.,.91,.77,.85],
	"cycle":[1.47,.94,.82,-.10,0.,.94,.72,1.43],
	"vector":[2.947,-.35,1.64,0.,PI,.6,.65,.91],
	"morph":[7.37,.195,3.03,.014,-.03,1.65,.46,.91],
	"skin":[5.26,.265,1.12,-.01,-.02,1.76,.28,.78],
	"thermal":[2.82,.32,2.8,-.035,-.07,.92,.5,.87],
	"fusion":[1.35,.36,-3.18,-.054,-.12,.5,.4,.87]}
const PAINT=[Color("364857"),Color("455e76"),Color("304057")]

static func technology(frame:int,n:int)->String:
	return LEGACY[n] if n<LEGACY.size() else Design.station(frame,n)

static func descriptor(frame:int,key:String)->Array:
	if TECH.has(key):return TECH[key]
	match key:
		"back":return [0.,.922,1.07,.14,0.,1.08,.91,1.34]
		"root":return [3.34,[.39,.24,.318][frame],1.18,[.074,-.02,.012][frame],-.035,1.,.84,1.14]
		"tip":return [9.50,.118,3.15,.0,-.046,.76,.51,.73] if frame==2 else [6.17,.22,5.05,-.05,-.03,.78,.8,.7]
		"jet":return [1.468,.85,4.595,.187,0.,.92,.64,.70]
		"nose":return [0.,.227,-6.8,-.154,0.,.6,.56,.80]
		"belly":return [0.,-.654,-.87,.046,PI,1.08,.84,1.26]
		"core":return [0.,.493,3.324,.174,0.,.886,.81,1.16]
		"tail":return [8.38,.143,3.64,.04,-.026,.69,.52,.57] if frame==2 else [4.68,.226,5.29,.0,-.04,.71,.63,.63]
		"wing":return [6.1,.247,3.44,.025,0.,1.23,.54,1.] if frame==2 else [4.29,.237,3.42,-.025,0.,.95,.57,.92]
		"film":return [4.47,.283,2.72,-.016,-.02,1.31,.21,1.36] if frame==2 else [5.32,.19,4.22,0.,-.022,.73,.23,.65]
	push_error("Missing hardpoint "+key)
	return []

static func pose(frame:int,key:String,side:=1.)->Transform3D:
	var d:=descriptor(frame,key)
	var axle:=Basis(Vector3.RIGHT,d[3])*Basis(Vector3.BACK,d[4]*side)
	var dim:=Vector3(d[5],d[6],d[7])
	if frame==2 and key in Design.SOCKETS and key!="core":dim.y*=.81
	return Transform3D(axle*Basis.from_scale(dim),Vector3(d[0]*side,d[1],d[2]))

static func paired(frame:int,key:String)->bool:
	return descriptor(frame,key)[0]>.01

static func pivot(frame:int,key:String)->bool:
	return key in ["tip","tail","wing","skin","morph","film"] or (key=="root" and frame==0)

static func material(frame:int,unit:String,grade:int)->ShaderMaterial:
	var m:=ShaderMaterial.new()
	m.shader=ALLOY
	m.set_shader_parameter(&"grade",float(grade))
	m.set_shader_parameter(&"spindle",2 if unit in ["compressor","bleed"] else int(unit in ["cycle","intake"]))
	m.set_shader_parameter(&"finish",PAINT[frame])
	var tint:=Color("7ceffa")
	if Depot.MODULES.has(unit):tint=Depot.TINT[Depot.MODULES[unit][Depot.QUALITY_ID]]
	elif grade>=6:tint=Color("ffb24d") if grade==6 else Color("6affcb")
	m.set_shader_parameter(&"accent",tint)
	m.set_shader_parameter(&"motion",Vector4(0,0,0,1))
	return m

static func manifest(frame:int,levels:Array,inventory=null)->Array[Dictionary]:
	if inventory==null:inventory=Profile.depot
	var entries:Array[Dictionary]=[]
	for key in inventory.racks[frame]:
		var id:String=inventory.racks[frame][key]
		entries.append({"key":key,"unit":id,"level":inventory.stock[frame][id]})
	for n in levels.size():
		var code:=technology(frame,n)
		if code!="vector" and levels[n]<=(5 if n<LEGACY.size() else 1):continue
		entries.append({"key":code,"unit":code,"level":levels[n]})
	return entries

static func preload_list(frame:int)->Array[String]:
	var paths:Array[String]=[]
	for entry in manifest(frame,Profile.levels[frame]):
		if paths.is_empty():paths.append("res://fleet/mounted/rail.glb")
		paths.append("res://fleet/mounted/%s.glb"%entry.unit)
	return paths
