extends RefCounted

const Course=preload("res://course.gd")
const Valley=preload("res://valley.gd")
var terrain
var rng=RandomNumberGenerator.new()
var batches={}
var guides:int
var marking:Material
var curb:Material
var tower_shell:ShaderMaterial
var cap=CylinderMesh.new()
var steel:Material
var enamel:ShaderMaterial
var porcelain:Material
var dark:Material
var oxide:Material
var safety:Material
var cyan:Material
var ruby:Material
var white:Material
var black:Material
var cube=BoxMesh.new()
var drum=CylinderMesh.new()
var spindle=CylinderMesh.new()
var blade_mesh:ArrayMesh
var hull_mesh:ArrayMesh
var cabin:Material
var waterline
var needles:ShaderMaterial
var stones=[]
var firs=[]
var shift=Transform3D.IDENTITY

func paint(rgb:String,metal:float,rough:float,glow:=0.)->StandardMaterial3D:
	var m=StandardMaterial3D.new()
	m.albedo_color=Color(rgb)
	m.metallic=metal
	m.roughness=rough
	if glow>0.:
		m.emission_enabled=true
		m.emission=m.albedo_color
		m.emission_energy_multiplier=glow
	elif metal>.1:
		m.albedo_texture=preload("res://surface/hangar_concrete_floor_diff_2k.jpg")
		m.uv1_triplanar=true
		m.uv1_world_triplanar=true
		m.uv1_scale=Vector3.ONE*.197
	return m

func _coating(rgb:String,metal:float,age:float=1.,seams:float=0.)->ShaderMaterial:
	var m=ShaderMaterial.new()
	m.shader=preload("res://career/scenery/enamel.gdshader")
	m.set_shader_parameter("finish_map",preload("res://surface/hangar_concrete_floor_diff_2k.jpg"))
	m.set_shader_parameter("coating",Color(rgb))
	m.set_shader_parameter("metal",metal)
	m.set_shader_parameter("weathering",age)
	m.set_shader_parameter("seam_spacing",seams)
	m.set_shader_parameter("salt_water",terrain.region==0)
	m.set_shader_parameter("economy",terrain.economy)
	return m

func assemble(level):
	terrain=level
	rng.seed=Course.stage.seed
	var density=FileAccess.get_file_as_bytes("res://career/scenery/spray.bin")
	var foliage=Image.create_from_data(256,256,false,Image.FORMAT_RG8,density)
	foliage.generate_mipmaps()
	needles=ShaderMaterial.new()
	needles.shader=preload("res://career/scenery/foliage.gdshader")
	needles.set_shader_parameter("spray",ImageTexture.create_from_image(foliage))
	needles.set_shader_parameter("hoarfrost",1. if terrain.region==2 else 0.)
	guides=clampi(terrain.get_node("/root/Profile").guides,0,2)
	steel=_coating("a2a8a8",.41,.98)
	enamel=_coating("c2bfaf",.23,1.22,2.24)
	porcelain=_coating("d8d7cc",.09,1.05,4.64)
	dark=_coating("475661",.28,1.24)
	oxide=_coating("aa4d35",.12,1.12,3.22)
	safety=_coating("d69035",.12,.97)
	curb=_coating("797871",.04,1.49,1.6)
	tower_shell=_coating("cec9b8",.07,1.27,2.54)
	tower_shell.set_shader_parameter("lighthouse",true)
	black=paint("20282c",.06,.82)
	marking=paint("ede7d5",.035,.74,.145)
	white=paint("ffead0",.06,.58,1.52)
	ruby=paint("ff4828",.08,.56,2.36)
	cyan=paint("9de4f2",.055,.54,[.43,1.17,3.68][guides])
	cap.radial_segments=20
	cap.rings=1
	cap.height=1.
	cap.top_radius=.078
	drum.radial_segments=18 if not terrain.economy else 14
	drum.rings=1
	drum.height=1.
	spindle.radial_segments=20
	spindle.rings=1
	spindle.height=1.
	spindle.top_radius=.28
	if terrain.region==0:
		waterline=preload("res://career/scenery/waterline.gd").new()
		waterline.attach(terrain)
	for i in Course.GATES.size():
		_portal(i)
		_flush(2170.)
	match terrain.region:
		0:_coast()
		1:_refinery()
		2:_forest()
	_flush(2240.)
	_scatter()
	if terrain.region!=2:_heath()
	if terrain.region==1:_arid_scrub()
	if terrain.region!=1:_woodland()

# Batch into short sections. The pilot never needs geometry from the whole run.
func _place(mesh:Mesh,m:Material,tr:Transform3D):
	if not batches.has(mesh):batches[mesh]={}
	if not batches[mesh].has(m):batches[mesh][m]=[]
	batches[mesh][m].append(tr)

func _solid(at:Vector3,size:Vector3,m:Material,axis=Basis.IDENTITY,hit=false,mesh:Mesh=null):
	var tr=shift*Transform3D(axis,at)
	if hit:terrain.structures.append([tr,size])
	_place(mesh if mesh else cube,m,tr.scaled_local(size))

func _bar(a:Vector3,b:Vector3,r:float,m:Material):
	var v=b-a
	_solid((a+b)*.5,Vector3(r,r,v.length()),m,Basis.looking_at(v,Vector3.UP if absf(v.normalized().y)<.999 else Vector3.FORWARD))

func _flush(far_limit:float):
	for mesh in batches:
		for m in batches[mesh]:
			var group=batches[mesh][m]
			var mm=MultiMesh.new()
			mm.mesh=mesh
			mm.transform_format=MultiMesh.TRANSFORM_3D
			mm.instance_count=group.size()
			for i in group.size():mm.set_instance_transform(i,group[i])
			var inst=MultiMeshInstance3D.new()
			inst.multimesh=mm
			inst.material_override=m
			inst.visibility_range_end=far_limit
			if m==white or m==ruby or m==cyan:
				inst.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			inst.set_meta(&"flight_instances",group)
			terrain.add_child(inst)
	batches.clear()

func _portal(i:int):
	shift=Transform3D(Course.gate_axis(i),Course.gate_center(i))
	var w=Course.gate_width(i,terrain.frame_id)
	var h=Course.gate_height(i)
	var finish=i==Course.GATES.size()-1
	var trim=white if finish else cyan
	for side in [-1.,1.]:
		var s=float(side)
		var foot=shift*Vector3(s*(w+1.73),0,0)
		var bottom=terrain.ground_y(foot)-shift.origin.y-1.4
		var height=h+Course.POST_TOP-bottom
		var mid=bottom+.5*height
		var x=s*(w+Course.POST_WIDTH*.5)
		# The collision envelope stays exactly on the calibrated optical plane.
		# Wind can pass through the triangulated gap between the two uprights.
		terrain.structures.append([shift*Transform3D(Basis.IDENTITY,Vector3(x,mid,0)),Vector3(Course.POST_WIDTH,height,2.)])
		for rail in [.28,Course.POST_WIDTH-.28]:
			var edge=s*(w+rail)
			_solid(Vector3(edge,mid,0),Vector3(.56,height,2.),dark)
			_solid(Vector3(edge,mid,.984),Vector3(.476,height,.074),steel)
			_solid(Vector3(edge,mid,1.026),Vector3(.218,height,.042),dark)
		var bays=ceili(height/4.25)
		for j in bays:
			var y0=bottom+height*j/bays
			var y1=bottom+height*(j+1)/bays
			var left=w+.48 if j%2==0 else w+Course.POST_WIDTH-.48
			var right=2.*w+Course.POST_WIDTH-left
			_bar(Vector3(s*left,y0,.64),Vector3(s*right,y1,.64),.29,steel)
			if not terrain.economy:
				_bar(Vector3(s*left,y0,-.64),Vector3(s*right,y1,-.64),.29,dark)
			_solid(Vector3(x,y1-.14,0),Vector3(Course.POST_WIDTH,.28,1.72),dark)
			if j%2==0:
				_solid(Vector3(x,y1-.14,.91),Vector3(2.26,.36,.11),steel)
		# Anti-scour plinth, lower collar and exposed anchor rods.
		_solid(Vector3(x,bottom+1.5,0),Vector3(4.45,3.,4.8),curb,Basis.IDENTITY,true)
		if waterline:waterline.pier(shift*Vector3(x,bottom+1.5,0),shift.basis,Vector2(4.45,4.8))
		_solid(Vector3(x,bottom+2.94,0),Vector3(3.95,.27,3.81),dark)
		for dx in [-1.38,1.38]:
			_solid(Vector3(x+dx,bottom+3.19,1.46),Vector3(.28,.39,.28),steel)
		# Pale serial inset on a dark reader plate. Both faces read left-to-right.
		_solid(Vector3(x,0,.83),Vector3(2.73,3.28,.35),dark)
		_solid(Vector3(x,0,1.04),Vector3(2.38,2.28,.12),black)
		_serial(x,i)
		for sign_y in [-1.,1.]:
			_solid(Vector3(x,sign_y*1.39,1.076),Vector3(2.31,.208,.12),safety)
			var y=sign_y*(h-2.37)
			_solid(Vector3(x,y,.88),Vector3(2.24,3.86,.29),oxide if not finish else dark)
			for j in [-1.,1.]:
				_solid(Vector3(x,y+j*.86,1.085),Vector3(2.12,.67,.12),marking,Basis(Vector3.BACK,s*sign_y*.345))
		# Timing heads look across the opening. Recess the lamps in the inner
		# column so nothing narrows the useful width or height of the gate.
		var slots=[2,6,9][guides]
		var length=[.99,1.52,2.13][guides]
		var width=[.205,.357,.53][guides]
		for j in slots:
			var y=lerpf(-h+1.32,h-1.32,float(j)/(slots-1))
			_solid(Vector3(s*(w+.287),y,1.097),Vector3(.54,length+.29,.147),black)
			_solid(Vector3(s*(w+.287),y,1.195),Vector3(width,length,.12),trim)
		_solid(Vector3(x,h+1.22,0),Vector3(3.07,2.31,1.98),steel)
		for j in 3:_solid(Vector3(x,h+.58+j*.49,1.043),Vector3(2.29,.175,.19),dark)
		_solid(Vector3(x,h+3.27,0),Vector3(.103,2.07,.103),dark)
		_solid(Vector3(x,h+4.41,0),Vector3(.34,.35,.34),ruby)
		# Flanged horizontal box girders, with field splices and cable conduits.
		var ybeam=s*(h+Course.BEAM_HEIGHT*.5)
		terrain.structures.append([shift*Transform3D(Basis.IDENTITY,Vector3(0,ybeam,0)),Vector3(w*2.,Course.BEAM_HEIGHT,2.)])
		_solid(Vector3(0,ybeam,0),Vector3(w*2.,Course.BEAM_HEIGHT-.18,1.52),dark)
		for dy in [-.424,.424]:
			_solid(Vector3(0,ybeam+dy,0),Vector3(w*2.,.152,2.),steel)
		for k in range(-4,5):
			var joint=k*w/4.56
			_solid(Vector3(joint,ybeam,.871),Vector3(.24,.731,.225),steel)
		var strips=[2,6,10][guides]
		for j in strips:
			var u=float(j)/(strips-1)
			var span=w*[.064,.097,.136][guides]
			var reach=w-span*.5-.71
			var c=lerpf(-reach,reach,u)
			_solid(Vector3(c,ybeam,.978),Vector3(span+.24,.55,.164),black)
			_solid(Vector3(c,ybeam,1.079),Vector3(span,width*.87,.114),trim)
		if finish:
			for k in range(-5,6):
				_solid(Vector3(k*.64,ybeam,1.04),Vector3(.63,.66,.064),marking if k%2 else black)
	shift=Transform3D.IDENTITY

func _serial(x:float,i:int):
	var label=Label3D.new()
	label.text="%02d"%(i+1)
	label.font_size=84
	label.outline_size=0
	label.pixel_size=.019
	label.modulate=Color("ede9d9")
	label.visibility_range_end=315. if terrain.economy else 495.
	label.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.transform=shift*Transform3D(Basis.IDENTITY,Vector3(x,0,1.127))
	terrain.add_child(label)

func _sample(d:float,x:float)->Vector3:
	var pt=Vector3(Course.axis(d)*(1.-smoothstep(0.,250.,-d))+x,0,-d)
	pt.y=terrain.ground_y(pt)
	return pt

func _scatter():
	# Reuse the original quarry's irregular talus shapes and project local strata.
	var source=Valley.new()
	for j in 3:
		stones.append(source.talus_mesh(j,true,terrain.rock))
	source.free()
	var region:int=terrain.region
	var density=37 if terrain.economy else 66
	for start in range(-300,int(Course.END)+900,450):
		var reserved=[]
		for item in terrain.structures:
			var depth=-item[0].origin.z
			if depth>start-48. and depth<start+498.:reserved.append(item)
		for j in density:
			var d=start+rng.randf()*450.
			var side=1. if rng.randi()%2==0 else -1.
			var wide=rng.randf()**2.
			var r=(.93+wide*5.7)*rng.randf_range(.32,1.29)
			var x=side*(74.+wide*107.+rng.randf()*23.)
			var v=_sample(d,x)
			if region!=0:
				# Scatter debris on the talus, never halfway up a sheer cliff.
				var dx=terrain.ground_y(v+Vector3.RIGHT*r)-terrain.ground_y(v-Vector3.RIGHT*r)
				var dz=terrain.ground_y(v+Vector3.BACK*r)-terrain.ground_y(v-Vector3.BACK*r)
				if dx*dx+dz*dz>r*r*1.6:continue
				if v.y>Course.altitude(d)+11.:continue
			if region==0:
				if v.y>.1 or terrain.ground_y(v+Vector3.RIGHT*side*57.)<.64:continue
				r*=1.54
			var clear=true
			for item in reserved:
				var local=item[0].inverse()*v
				if absf(local.x)<item[1].x*.5+r*1.2 and absf(local.z)<item[1].z*.5+r*1.2:
					clear=false
					break
			if not clear:continue
			var basis=Basis.from_euler(Vector3(rng.randf_range(-.52,.52),rng.randf()*TAU,rng.randf_range(-.37,.43)))
			var scale=Vector3(r,r*rng.randf_range(.74,1.69),r)
			var stone_pose=Transform3D(basis*Basis.from_scale(scale),v-Vector3.UP*.24*r)
			_place(stones[j%3],terrain.rock,stone_pose)
			if waterline and r>2.25 and not terrain.economy:waterline.reef(stones[j%3],stone_pose)
		_flush(1140.)

func _rotor_mesh()->ArrayMesh:
	var tool=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Span, chord, sweep and twist of an offshore turbine blade.
	var ribs=[[.5,1.21,0.,.67],[6.,2.21,0.,.59],[11.,4.28,.22,.39],
		[16.,3.98,.56,.27],[26.,2.93,.99,.18],[39.,1.85,1.84,.11],[48.,1.02,2.9,.05],[51.,.14,3.54,0.]]
	for j in 3:
		var blade=Basis(Vector3.BACK,j*TAU/3.)
		var old=[]
		for rib in ribs:
			var ring=[]
			var rot=Basis(Vector3.UP,rib[3])
			for p in [Vector2(-.6,-.064),Vector2(-.6,.046),Vector2(-.37,.16),Vector2(.09,.09),Vector2(.4,.00),Vector2(-.31,-.061)]:
				var local=rot*Vector3(p.x*rib[1],0,p.y*rib[1])
				ring.append(blade*(Vector3(rib[2],rib[0],0)+local))
			if not old.is_empty():
				for i in ring.size():
					var k=(i+1)%ring.size()
					for v in [old[i],ring[i],old[k],ring[i],ring[k],old[k]]:
						tool.set_color(Color("a94d38" if rib[0]>48. else "d3d4c8").srgb_to_linear())
						tool.add_vertex(v)
			old=ring
	tool.generate_normals()
	var mat=paint("ffffff",.055,.69)
	mat.vertex_color_use_as_albedo=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	tool.set_material(mat)
	return tool.commit()

func _gallery(radius:float,y:float,sections:int,mat:Material):
	# Pipe guardrail around an open service catwalk, never a solid cap.
	for j in sections:
		var a=j*TAU/sections
		var b=(j+1)*TAU/sections
		var p=Vector3(cos(a)*radius,y,sin(a)*radius)
		var q=Vector3(cos(b)*radius,y,sin(b)*radius)
		_bar(p,p+Vector3.UP*1.11,.088,mat)
		_bar(p+Vector3.UP*1.09,q+Vector3.UP*1.09,.093,mat)
		if not terrain.economy:_bar(p+Vector3.UP*.48,q+Vector3.UP*.48,.061,mat)

func _turbine(at:Vector3):
	waterline.round_body(at,3.71,3.46)
	shift=Transform3D(Basis(Vector3.UP,-.32),at)
	_solid(Vector3(0,38,0),Vector3(6.5,88.,6.5),porcelain,Basis.IDENTITY,true,spindle)
	_solid(Vector3(0,2,0),Vector3(7.16,13.,7.16),safety,Basis.IDENTITY,false,drum)
	_solid(Vector3(0,.36,0),Vector3(7.43,2.15,7.43),curb,Basis.IDENTITY,false,drum)
	_solid(Vector3(0,7.68,0),Vector3(7.45,.67,7.45),black,Basis.IDENTITY,false,drum)
	_solid(Vector3(0,8.5,0),Vector3(9.67,.5,9.67),dark,Basis.IDENTITY,false,drum)
	_gallery(4.54,8.71,12,safety)
	_solid(Vector3(0,10.3,3.01),Vector3(1.33,3.1,.3),dark)
	_solid(Vector3(0,11.86,3.19),Vector3(1.83,.15,.58),steel)
	for s in [-1.,1.]:
		_solid(Vector3(.96*s,4.27,3.61),Vector3(.29,7.73,.47),dark)
		_solid(Vector3(.46*s,4.3,3.76),Vector3(.114,8.31,.118),steel)
	if not terrain.economy:
		for j in 19:
			_solid(Vector3(0,.81+j*.4,3.72),Vector3(.97,.086,.117),steel)
	for y in [12.4,38.5,66.1,80.6]:
		var width=6.5*(1.-.44*(y+6.)/88.)+.092
		_solid(Vector3(0,y,0),Vector3(width,.17,width),steel,Basis.IDENTITY,false,drum)
	_solid(Vector3(0,82,-2),Vector3(5.24,4.48,10.7),porcelain)
	_solid(Vector3(0,83.1,-5.9),Vector3(5.35,1.13,2.46),dark)
	for j in 6:
		_solid(Vector3(0,83.15,-6.98+j*.37),Vector3(5.42,1.14,.084),steel)
	_solid(Vector3(0,84.41,-3.31),Vector3(4.42,.36,4.19),steel)
	_solid(Vector3(0,85.51,-4.67),Vector3(.13,2.56,.13),dark)
	_solid(Vector3(0,86.81,-4.67),Vector3(2.07,.14,.2),steel)
	_solid(Vector3(0,82,4.75),Vector3(4.42,4.2,4.42),porcelain,Basis(Vector3.RIGHT,PI*.5),false,spindle)
	_solid(Vector3(0,84.6,-6.7),Vector3(.6,.65,.6),ruby)
	var hub=MeshInstance3D.new()
	hub.mesh=blade_mesh
	hub.transform=shift*Transform3D(Basis(Vector3.BACK,rng.randf()*TAU),Vector3(0,82,4.82))
	hub.visibility_range_end=2670.
	terrain.add_child(hub)
	terrain._rotors.append(hub)

func _lighthouse(at:Vector3):
	waterline.round_body(at,10.28,4.97)
	terrain.mark("海岬灯塔",at,30.)
	shift=Transform3D(Basis.IDENTITY,at)
	_solid(Vector3(0,-1,0),Vector3(17,9,17),curb,Basis.IDENTITY,true,drum)
	_solid(Vector3(0,15,0),Vector3(9.6,27,9.6),tower_shell,Basis.IDENTITY,true,spindle)
	_solid(Vector3(0,3.85,0),Vector3(10.2,1.18,10.2),dark,Basis.IDENTITY,false,drum)
	_solid(Vector3(0,27.98,0),Vector3(7.43,.75,7.43),enamel,Basis.IDENTITY,false,drum)
	for y in [28.5,33.]:
		_solid(Vector3(0,y,0),Vector3(8.8,.47,8.8),dark,Basis.IDENTITY,false,drum)
	_gallery(4.27,28.67,18,black)
	_solid(Vector3(0,30.7,0),Vector3(4.92,3.94,4.92),black,Basis.IDENTITY,false,drum)
	_solid(Vector3(0,31.09,0),Vector3(5.03,1.37,5.03),white,Basis.IDENTITY,false,drum)
	for j in 12:
		var a=j*TAU/12.
		_solid(Vector3(cos(a)*2.64,30.7,sin(a)*2.64),Vector3(.173,4.24,.173),steel)
		if j%2==0:_bar(Vector3(cos(a)*2.74,26.13,sin(a)*2.74),Vector3(cos(a)*4.07,28.39,sin(a)*4.07),.211,dark)
	_solid(Vector3(0,34.2,0),Vector3(8.,2.6,8.),oxide,Basis.IDENTITY,false,cap)
	_solid(Vector3(0,36,0),Vector3(.108,4.,.108),steel)
	_solid(Vector3(0,4.91,4.6),Vector3(1.49,2.92,.24),dark)
	_solid(Vector3(0,6.47,4.66),Vector3(1.77,.18,.7),steel)
	for j in 8:
		var y=7.71+2.44*j
		var axis=Basis(Vector3.UP,j*PI*.5)
		var pos=axis*Vector3(0,y,4.8*(1.-.44*(y-1.5)/27.))
		_solid(pos,Vector3(1.02,1.6,.21),steel,axis)
		_solid(pos+axis.z*.134,Vector3(.79,1.34,.12),black,axis)
		_solid(pos+axis.z*.237,Vector3(.91,.08,.08),steel,axis)
	# Rubble apron and a landing stage keep the light visually rooted.
	for j in 19:
		var a=j*TAU/19.
		var pos=Vector3(cos(a)*8.79,.63+sin(5.*a)*.49,sin(a)*8.79)
		_solid(pos,Vector3(3.87,3.6,3.41),dark,Basis.from_euler(Vector3(.22*sin(a*4.),a,.33*cos(3.*a))))
	_solid(Vector3(0,2.31,10.34),Vector3(4.9,.61,10.62),enamel)
	for s in [-1.,1.]:
		for i in 3:
			_solid(Vector3(2.05*s,.02,9.+i*3.),Vector3(.41,5.84,.41),steel)
		_bar(Vector3(2.05*s,3.48,6.24),Vector3(2.05*s,3.48,15.),.094,safety)
		for j in 4:
			_solid(Vector3(2.05*s,2.94,6.24+j*2.91),Vector3(.08,1.16,.08),steel)

const HULL_SECTIONS=[[23.,4.42,3.6],[19.,5.7,3.63],[5.,5.9,3.67],[-8.,5.8,4.1],[-16.,4.4,5.1],[-22.,2.27,6.35],[-24.8,.18,6.55]]
func _hull()->ArrayMesh:
	# Station sections from the raked transom to a narrow, flared bow.

	var tool=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var previous=[]
	var plates=[Color("242c31"),Color("882b23"),Color("334957"),Color("68726d"),Color("334957"),Color("882b23"),Color("242c31")]
	for q in HULL_SECTIONS:
		var r=q[1]
		var z=q[0]
		var h=q[2]
		var profile=[Vector3(-r*.6,-1.5,z),Vector3(-r*.85,-.2,z),Vector3(-r*.94,.77,z),Vector3(-r,h,z),Vector3(r,h,z),Vector3(r*.94,.77,z),Vector3(r*.85,-.2,z),Vector3(r*.6,-1.5,z)]
		if not previous.is_empty():
			for j in profile.size()-1:
				for v in [previous[j],profile[j],previous[j+1],profile[j],profile[j+1],previous[j+1]]:
					tool.set_color(plates[j].srgb_to_linear())
					tool.add_vertex(v)
		else:
			for j in range(1,profile.size()-1):
				for v in [profile[0],profile[j+1],profile[j]]:
					tool.set_color(plates[2].srgb_to_linear())
					tool.add_vertex(v)
		previous=profile
	# Close the narrow stem and retain flat normals on the deck and chines.
	for j in range(1,previous.size()-1):
		for v in [previous[0],previous[j],previous[j+1]]:
			tool.set_color(plates[2].srgb_to_linear())
			tool.add_vertex(v)
	tool.generate_normals()
	var material=paint("ffffff",.065,.84)
	material.metallic_specular=.24
	material.vertex_color_use_as_albedo=true
	material.cull_mode=BaseMaterial3D.CULL_DISABLED
	tool.set_material(material)
	return tool.commit()

func _foredeck():
	# Follow the actual sheer rail over the flared forecastle rather than
	# continuing the straight rail on the cargo deck.
	for side in [-1.,1.]:
		var first=Vector3(5.54*side,3.7,0.)
		for index in range(3,HULL_SECTIONS.size()):
			var sec=HULL_SECTIONS[index]
			var last=Vector3(side*maxf(.07,sec[1]-.13),sec[2]+.022,sec[0])
			_bar(first,last,.16,dark)
			_bar(first+Vector3.UP*1.04,last+Vector3.UP*1.04,.079,steel)
			if not terrain.economy:_bar(first+Vector3.UP*.53,last+Vector3.UP*.53,.058,steel)
			var bays=ceili(first.distance_to(last)/2.56)
			for j in bays:
				var p=first.lerp(last,float(j)/bays)
				_bar(p,p+Vector3.UP*1.04,.083,steel)
			first=last
		# Anchor pocket and stock on the port and starboard bow.
		var axis=Basis(Vector3.UP,.34*side)
		var pocket=Vector3(3.21*side,3.53,-18.67)
		_solid(pocket,Vector3(1.06,.28,1.06),black,axis*Basis(Vector3.BACK,PI*.5),false,drum)
		_bar(pocket+Vector3(.13*side,-.11,0),pocket+Vector3(.13*side,-1.48,0),.224,steel)
		for end in [-1.,1.]:
			var elbow=pocket+Vector3(.21*side,-1.4,0)
			_bar(elbow,elbow+axis.z*.85*end+Vector3.UP*.46,.242,dark)
		# Twin chain leads, mooring bitts and windlass heads.
		_solid(Vector3(side*1.54,5.84,-17.14),Vector3(1.47,.81,1.47),dark,Basis.IDENTITY,false,drum)
		_solid(Vector3(side*1.54,6.28,-17.14),Vector3(1.59,.17,1.59),steel,Basis.IDENTITY,false,drum)
		_bar(Vector3(side*1.47,6.04,-17.41),Vector3(side*1.16,6.35,-21.8),.137,black)
		for j in 2:
			var p=Vector3(side*(3.73-.21*j),4.93,-13.43-j*.74)
			_solid(p,Vector3(.32,.87,.32),black,Basis.IDENTITY,false,drum)
			_solid(p+Vector3.UP*.45,Vector3(.48,.11,.48),steel,Basis.IDENTITY,false,drum)
	_solid(Vector3(0,5.16,-14.12),Vector3(2.64,.94,1.84),dark)
	_solid(Vector3(0,5.69,-14.12),Vector3(2.78,.15,1.99),steel)
	_solid(Vector3(0,7.18,-23.32),Vector3(.12,1.64,.12),steel)
	_solid(Vector3(0,8.06,-23.32),Vector3(.24,.26,.24),white)

func _bridge_fittings():
	# Navigation radar, two air handlers and screened bridge-wing lights.
	_solid(Vector3(0,11.29,-9.41),Vector3(.82,1.41,.82),dark,Basis.IDENTITY,false,drum)
	_solid(Vector3(0,12.03,-9.41),Vector3(3.7,.33,.37),cabin,Basis(Vector3.UP,.31))
	for s in [-1.,1.]:
		var block=Vector3(s*3.44,11.06,-5.24)
		_solid(block,Vector3(2.13,.95,2.84),cabin)
		_solid(block+Vector3.UP*.51,Vector3(1.53,.11,1.53),dark,Basis.IDENTITY,false,drum)
		_solid(Vector3(s*5.71,10.62,-8.2),Vector3(.34,.52,1.22),dark)
		_solid(Vector3(s*5.84,10.77,-8.65),Vector3(.23,.21,.36),ruby if s<0 else cyan)
		_bar(Vector3(s*4.37,10.55,-6.47),Vector3(s*1.15,14.9,-6.42),.063,steel)
		for j in 5:
			var z=-10.94+j*1.96
			_solid(Vector3(4.76*s,6.13,z),Vector3(.081,.89,1.29),dark)
			_solid(Vector3(4.82*s,6.13,z),Vector3(.057,.71,1.1),black)
			_solid(Vector3(4.89*s,6.66,z),Vector3(.35,.081,1.41),steel)
		for j in 3:
			_solid(Vector3(s*(1.19+j*1.29),6.16,-12.47),Vector3(.89,.84,.16),dark)
		_solid(Vector3(s*4.27,5.61,-1.34),Vector3(.24,3.92,.36),steel)

func _tender(at:Vector3,angle:float):
	terrain.mark("海上保障船",at,10.)
	if not hull_mesh:hull_mesh=_hull()
	shift=Transform3D(Basis(Vector3.UP,angle),at)
	_place(hull_mesh,null,shift)
	waterline.vessel(shift,HULL_SECTIONS)
	# The hull already supplies the flight mesh. Keep the wreckage proxy
	# entirely within the hull, including the narrower bow and waterline.
	terrain.structures.append([shift*Transform3D(Basis.IDENTITY,Vector3(0,1.79,3.)),
		Vector3(8.68,3.37,28.4)])
	_foredeck()
	_bridge_fittings()
	_solid(Vector3(0,5.56,-6.91),Vector3(9.5,4.16,11.),cabin)
	_solid(Vector3(0,7.72,-7.),Vector3(11.33,.41,10.64),dark)
	_solid(Vector3(0,8.3,-7.1),Vector3(10.62,1.13,8.7),cabin)
	_solid(Vector3(0,9.54,-7.1),Vector3(10.71,1.38,8.8),black)
	_solid(Vector3(0,10.42,-7.1),Vector3(11.53,.38,9.53),steel)
	for i in range(-3,4):
		_solid(Vector3(i*1.47,9.42,-7.1),Vector3(.12,1.75,8.93),cabin)
	for j in 5:
		_solid(Vector3(0,9.5,-10.88+j*1.89),Vector3(10.91,1.64,.13),cabin)
	for side in [-1.,1.]:
		for j in 8:
			_solid(Vector3(5.54*side,4.2,j*2.97),Vector3(.06,1.32,.06),cabin)
		_solid(Vector3(5.54*side,4.85,10.4),Vector3(.08,.1,20.78),cabin)
		for j in 6:
			_solid(Vector3(5.8*side,2.07,j*5.8-10.),Vector3(.85,2.3,1.1),black,Basis.IDENTITY,false,drum)
		_solid(Vector3(3.78*side,8.31,-1.13),Vector3(1.26,6.1,1.84),oxide)
		_solid(Vector3(3.78*side,11.7,-1.13),Vector3(1.28,1.21,1.87),black)
		_solid(Vector3(1.13*side,13.32,-6.4),Vector3(.18,6.06,.18),steel)
		_bar(Vector3(side*1.13,10.43,-6.4),Vector3(-side*1.13,15.8,-6.4),.14,steel)
	for j in 3:
		var x=j*2.75-2.75
		_solid(Vector3(x,4.92,18.19),Vector3(2.26,2.25,.061),oxide if j==1 else dark)
		for s in [-1.,1.]:
			_solid(Vector3(x+.34*s,4.91,18.26),Vector3(.069,2.12,.072),steel)
			_solid(Vector3(x+.57*s,4.37,18.34),Vector3(.49,.097,.059),black)
		_solid(Vector3(j*2.75-2.75,4.94,12.48),Vector3(2.54,2.44,11.4),oxide if j==1 else dark)
		for k in 10:
			_solid(Vector3(j*2.75-2.75,6.19,7.56+k*1.1),Vector3(2.52,.065,.16),steel)
	_solid(Vector3(0,15.81,-6.4),Vector3(5.7,.21,.29),cabin)
	_solid(Vector3(0,17.74,-6.4),Vector3(.12,3.88,.12),black)
	_solid(Vector3(0,19.77,-6.4),Vector3(.26,.43,.26),ruby)
	shift=Transform3D.IDENTITY

func _coast():
	cabin=_coating("a2aca9",.13,1.41)
	blade_mesh=_rotor_mesh()
	for start in range(0,int(Course.END),1870):
		var d=start+753.+terrain.weather*386.
		var side=1. if start%4==0 else -1.
		var point=_sample(d,side*109.)
		if point.y>0.:continue
		var clear=true
		for i in [-1.,0.,1.]:
			for j in [-1.,0.,1.]:
				if terrain.ground_y(point+Vector3(i*17.,0.,j*28.))>0.:clear=false
		if clear:
			_tender(point,side*.29)
			_flush(1660.)
	var spacing=240 if terrain.weather==1 else 337
	for start in range(0,int(Course.END)+830,spacing*3):
		for j in 3:
			var d=start+179.+spacing*j
			var s=1. if (start/spacing+j)%4<2 else -1.
			var point=_sample(d,s*153.)
			if point.y>0.:point=_sample(d,-s*157.)
			if point.y<.01:_turbine(point)
			if terrain.weather==1 or start==0:
				var second=_sample(d+93.,s*375.)
				if second.y<.01:_turbine(second)
		var head=_sample(start+305.,-112.)
		if head.y<22.:_lighthouse(head)
		_flush(2670.)
	for d in range(78,int(Course.END),151):
		var s=1. if (d/151)%2==0 else -1.
		var pt=_sample(d,s*74.)
		if pt.y>.03:continue
		shift=Transform3D(Basis.IDENTITY,pt)
		_solid(Vector3.ZERO,Vector3(3.8,2.,3.8),oxide,Basis.IDENTITY,true,drum)
		waterline.round_body(pt,1.91,1.56)
		_solid(Vector3(0,.22,0),Vector3(3.9,.41,3.9),black,Basis.IDENTITY,false,drum)
		_solid(Vector3(0,1.11,0),Vector3(3.77,.32,3.77),safety,Basis.IDENTITY,false,spindle)
		for a in [0.,TAU/3.,TAU*2./3.]:
			_bar(Vector3(cos(a),1.18,sin(a)),Vector3(cos(a)*.36,3.71,sin(a)*.36),.164,oxide)
		_solid(Vector3(0,3.72,0),Vector3(1.18,.29,1.18),dark,Basis.IDENTITY,false,drum)
		_solid(Vector3(0,4.14,0),Vector3(.56,.61,.56),ruby,Basis.IDENTITY,false,drum)
		if d%7==0:_flush(1290.)
	shift=Transform3D.IDENTITY

func _tank(at:Vector3,r:float):
	shift=Transform3D(Basis.IDENTITY,at)
	_solid(Vector3(0,4,0),Vector3(2*r,17,2*r),enamel,Basis.IDENTITY,true,drum)
	for y in [1.,9.8,12.54]:
		_solid(Vector3(0,y,0),Vector3(2*r+.38,.45,2*r+.38),dark,Basis.IDENTITY,false,drum)
	_solid(Vector3(0,11.,0),Vector3(2*r+.15,1.36,2*r+.15),oxide,Basis.IDENTITY,false,drum)
	_solid(Vector3(0,12.89,0),Vector3(2*r,.71,2*r),enamel,Basis.IDENTITY,false,spindle)
	for j in 18:
		var a=j*TAU/18.
		var b=(j+1)*TAU/18.
		var base=Vector3(cos(a)*(r-.35),12.64,sin(a)*(r-.35))
		_bar(base,base+Vector3.UP*1.24,.083,steel)
		_bar(base+Vector3.UP*1.24,Vector3(cos(b)*(r-.35),13.88,sin(b)*(r-.35)),.107,steel)
	_solid(Vector3(2.4,13.48,3.2),Vector3(1.67,.72,1.67),steel,Basis.IDENTITY,false,drum)
	for j in 2:
		_solid(Vector3(j-.5,6,r+.36),Vector3(.1,15,.14),safety)
	for j in 18:
		_solid(Vector3(0,.75*j,r+.39),Vector3(1.09,.087,.08),steel)

func _stack(at:Vector3,h:float):
	shift=Transform3D(Basis.IDENTITY,at)
	_solid(Vector3(0,h*.5-5.,0),Vector3(6.9,h+10.,6.9),enamel,Basis.IDENTITY,true,spindle)
	for j in 6:
		var r=6.9*(.56+.44*((30.-5.*j)/(h+10.)))+.11
		_solid(Vector3(0,h-27.5+j*5.,0),Vector3(r,5.,r),porcelain if j%2 else oxide,Basis.IDENTITY,false,drum)
	for j in 4:
		_solid(Vector3(0,h-30.+j*10.,0),Vector3(6.6,.38,6.6),steel,Basis.IDENTITY,false,drum)
	_solid(Vector3(0,h+.61,0),Vector3(.61,1.2,.61),ruby)
	for s in [-1.,1.]:
		_bar(Vector3(0,h-18.,0),Vector3(10.*s,-1.,15.),.17,black)
		_solid(Vector3(s*.49,h*.5,3.47),Vector3(.13,h,.13),safety)

func _station(p:Vector3):
	terrain.mark("谷底转运站",p,10.)
	# A low valve house behind the line, with louvres and a grated access deck.
	shift=Transform3D(Basis.IDENTITY,p)
	_solid(Vector3(0,-1.6,0),Vector3(12.,6.,22.),dark,Basis.IDENTITY,true)
	_solid(Vector3(0,3.94,0),Vector3(8.8,5.3,19.),enamel,Basis.IDENTITY,true)
	_solid(Vector3(0,6.75,0),Vector3(10.2,.47,20.3),black)
	_solid(Vector3(0,5.88,0),Vector3(9.03,.51,19.3),oxide)
	for s in [-1.,1.]:
		for j in 3:
			var o=Vector3(4.46*s,3.81,5.7*(j-1))
			_solid(o,Vector3(.15,2.62,4.1),black)
			for k in 5:
				_solid(o+Vector3(.12*s,.39*(k-2),0),Vector3(.23,.15,4.01),dark)
		for j in 8:
			_solid(Vector3(5.79*s,1.92,j*3.-10.5),Vector3(.095,1.19,.095),safety)
		_solid(Vector3(5.79*s,2.51,0),Vector3(.095,.095,21.),safety)
	for j in 3:
		_solid(Vector3(-1.92+2.72*j,7.51,-3.17),Vector3(2.12,.87,4.42),enamel)
		_solid(Vector3(-1.92+2.72*j,7.99,-3.17),Vector3(1.64,.125,1.64),black,Basis.IDENTITY,false,drum)
	for j in range(-3,4):
		_solid(Vector3(j*1.06,4.,9.59),Vector3(.81,1.78,.17),black)
		_solid(Vector3(j*1.06,4.94,9.73),Vector3(.87,.15,.49),steel)
	_solid(Vector3(0,9.6,0),Vector3(.11,5.68,.11),black)
	_solid(Vector3(0,12.53,0),Vector3(.29,.3,.29),ruby)

func _service_truck(d:float,x:float):
	# A mobile workshop on six tyres. Align the frame to the parking shoulder.
	var p=_sample(d,x)
	var along=(_sample(d+3.,x)-_sample(d-3.,x)).normalized()
	var across=(_sample(d,x+1.)-_sample(d,x-1.)).normalized()
	var up=across.cross(along).normalized()
	shift=Transform3D(Basis.looking_at(along,up),p)
	_solid(Vector3(0,.83,0),Vector3(2.5,.67,8.14),black,Basis.IDENTITY,true)
	_solid(Vector3(0,1.51,-2.93),Vector3(2.44,1.,2.05),safety)
	_solid(Vector3(0,2.4,-2.84),Vector3(2.34,.99,1.83),black)
	_solid(Vector3(0,2.94,-2.86),Vector3(2.51,.18,2.08),safety)
	_solid(Vector3(0,1.54,-3.98),Vector3(1.28,.67,.13),black)
	_solid(Vector3(0,2.16,1.25),Vector3(2.46,2.15,5.27),enamel)
	_solid(Vector3(0,1.96,1.25),Vector3(2.51,.24,5.34),safety)
	_solid(Vector3(0,1.17,3.99),Vector3(2.66,.27,.31),steel)
	for side in [-1.,1.]:
		_solid(Vector3(.91*side,1.44,-4.01),Vector3(.46,.26,.12),white)
		_solid(Vector3(.93*side,1.51,3.94),Vector3(.38,.18,.13),ruby)
		_solid(Vector3(1.23*side,2.41,-3.48),Vector3(.11,1.16,.16),safety)
		_solid(Vector3(1.21*side,2.41,-2.09),Vector3(.14,1.16,.26),safety)
		_solid(Vector3(.83*side,3.19,-2.79),Vector3(.32,.32,.32),safety,Basis.IDENTITY,false,drum)
		_solid(Vector3(.91*side,3.36,1.23),Vector3(.08,.24,5.12),dark)
		for z in [-2.85,1.67,3.06]:
			_solid(Vector3(1.16*side,.555,z),Vector3(1.19,.44,1.19),black,Basis(Vector3.BACK,PI*.5),false,drum)
			_solid(Vector3(1.39*side,.555,z),Vector3(.64,.09,.64),steel,Basis(Vector3.BACK,PI*.5),false,drum)
		for j in 4:
			_solid(Vector3(1.26*side,2.16,1.44*j-1.03),Vector3(.06,2.14,.043),dark)
	for j in 8:
		_solid(Vector3(0,3.49,j*.653-1.05),Vector3(1.94,.05,.12),steel)
	shift=Transform3D.IDENTITY

func _refinery():
	for start in range(0,int(Course.END)+600,1110):
		var sign_x=1. if start%4==0 else -1.
		var phase=start*.37+terrain.weather*.6
		var plant_d=start+535.+sin(phase)*157.
		var plant=_sample(plant_d,sign_x*88.)
		if plant.y<Course.altitude(plant_d)-6.:
			_stack(plant,64.)
			_stack(_sample(plant_d+23.,sign_x*92.),47.)
			for i in 3:
				var d=plant_d-92.+i*25.
				_tank(_sample(d,sign_x*82.),9.6)
			_station(_sample(plant_d+51.,sign_x*80.))
			_service_truck(plant_d+74.,sign_x*80.)
		# A short exposed pipe run emerges from cuttings and descends again.
		# Expansion joints and changes of heading break up the long spans.
		var last=Vector3.ZERO
		var count=23+start%7
		for j in count:
			var d=start+127.+j*27.
			var side_offset=83.+7.3*sin(d*.025+phase)+3.1*sin(.049*d)
			var pos=_sample(d,-sign_x*side_offset)
			var exposure=smoothstep(0.,3.,minf(j,count-1.-j))
			var clearance=5.34+.78*cos(d*.036)+.49*sin(d*.0112)
			var cap=pos+Vector3.UP*lerpf(-2.5,clearance,exposure)
			shift=Transform3D.IDENTITY
			if j==1 or j==count-2:
				_solid(pos,Vector3(7.23,2.56,5.68),dark,Basis.IDENTITY,true)
				_solid(pos+Vector3.UP*1.38,Vector3(7.65,.48,6.2),enamel)
				_solid(pos+Vector3.UP*2.21,Vector3(1.76,1.54,1.76),oxide,Basis.IDENTITY,false,drum)
			if exposure>.62:
				for s in [-1.,1.]:
					var bottom=pos+Vector3(2.14*s,0,0)
					bottom.y=minf(cap.y-1.45,terrain.ground_y(bottom))
					var top=cap+Vector3(2.14*s,-.81,0)
					_solid(bottom,Vector3(1.54,1.45,1.69),steel,Basis.IDENTITY,true)
					_solid((top+bottom)*.5,Vector3(.45,top.y-bottom.y,.58),dark,Basis.IDENTITY,true)
					_bar(top,bottom+Vector3(-4.28*s,.31,0),.18,steel)
				_solid(cap-Vector3.UP*.94,Vector3(6.83,.51,1.01),dark)
			if j>0:
				var dir=(cap-last).normalized()
				var basis=Basis(Quaternion(Vector3.UP,dir))
				var length=cap.distance_to(last)
				_solid((cap+last)*.5,Vector3(1.72,length+.45,1.72),enamel,basis,false,drum)
				_solid((cap+last)*.5+Vector3(1.95,-.27,0),Vector3(1.09,length+.46,1.09),oxide,basis,false,drum)
				_solid(cap,Vector3(1.97,.65,1.97),dark,basis,false,drum)
				if j%5==0:
					for sign_z in [-1.,1.]:
						_solid(cap+dir*1.46*sign_z,Vector3(1.98,.68,1.98),safety,basis,false,drum)
					_solid(cap+Vector3.UP*1.31,Vector3(.91,1.93,.91),dark,Basis.IDENTITY,false,drum)
					_solid(cap+Vector3.UP*2.32,Vector3(1.56,.24,1.56),oxide,Basis.IDENTITY,false,drum)
			last=cap
		_flush(2120.)

func _fir(kind:int,shore:bool,sparse:bool)->ArrayMesh:
	var tool=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var local=RandomNumberGenerator.new()
	local.seed=831+kind
	# Douglas fir, spruce and scrub pine have different crown widths,
	# branch length profiles, trunk exposure and snow retention.
	var heart=Color("17211b").srgb_to_linear()
	heart.a=0.
	var leaf=Color(["394c33","384c3c","586041"][kind] if shore else ["30413e","3b5049","3a493b"][kind]).srgb_to_linear()
	var n=(20 if sparse else 52) if terrain.economy else (30 if sparse else 79)
	var girth=[.146,.211,.174][kind]*(1.23 if shore else 1.)
	var crown_base=[.19,.095,.31][kind]
	var lean=local.randf_range(.008,.049)
	for i in n:
		var u=(i+local.randf_range(-.39,.39))/float(n)
		u=clampf(u,.0,1.)
		var y=lerpf(crown_base,1.035,u)
		var a=i*2.39996+local.randf_range(-.62,.62)
		var along=Vector3(cos(a),0,sin(a))
		var across=Vector3(-sin(a),0,cos(a))
		var conic=(1.-.94*pow(u,[1.12,1.65,2.08][kind]))*smoothstep(-.137,.08,u)
		var size=girth*conic*local.randf_range(.66,1.31)
		var width=size*local.randf_range(.23,.39)*(1.42 if sparse else 1.)
		var sag=local.randf_range(.19,.69)-.46*u+.11*kind
		var root=Vector3(lean*u*u,y,-.008*u)
		var middle=root+(along*.54-Vector3.UP*sag*.44)*size
		var tip=root+((along+across*local.randf_range(-.23,.23))-Vector3.UP*sag)*size
		var snow=clampf(local.randf_range(.01,.65)*(.51+.58*u)+.07*kind,0.,.87)
		var crown=leaf*local.randf_range(.75,1.53)
		crown.a=snow
		var shadow=leaf*.63
		shadow.a=snow*.12
		for side in [-1.,1.]:
			var off=middle+side*across*width-Vector3.UP*size*local.randf_range(.16,.44)
			var spray=tip+side*across*width*.81-Vector3.UP*size*local.randf_range(.18,.48)-along*size*.17
			var vertices=[root,middle,off,middle,tip,spray,middle,spray,off]
			var out_x=.5+.5*side
			var coords=[Vector2(.5,0.),Vector2(.5,.48),Vector2(out_x,.37),Vector2(.5,.48),Vector2(.5,1.),Vector2(out_x,.82),Vector2(.5,.48),Vector2(out_x,.82),Vector2(out_x,.37)]
			for j in vertices.size():
				var v=vertices[j]
				var exposed=v==middle or v==tip
				tool.set_uv(coords[j])
				tool.set_normal((along*.59+across*side*.42+Vector3.UP*(.85 if exposed else .12)).normalized())
				tool.set_color(heart if v==root else (crown if exposed else shadow))
				tool.add_vertex(v)
			# Hanging twigs protrude from the flat fan and vary by species.
			if not sparse and i%3==kind:
				var twig=off+along*size*.14-Vector3.UP*size*.39
				for j in 3:
					tool.set_uv([Vector2(.5,0.),Vector2(.12,.49),Vector2(.64,.96)][j])
					tool.set_color(shadow if j else crown)
					tool.set_normal((along+side*across*.44).normalized())
					tool.add_vertex([middle,spray,twig][j])
	for i in 6:
		var a=i*TAU/6.
		var b=(i+1)*TAU/6.
		for v in [Vector3(cos(a)*.014,-.16,sin(a)*.014),Vector3(cos(b)*.014,-.16,sin(b)*.014),Vector3(lean,1.052,-.008)]:
			tool.set_color(heart)
			tool.set_uv(Vector2(-1.,0.))
			tool.set_normal(Vector3(cos(a),0,sin(a)))
			tool.add_vertex(v)
	return tool.commit()

func _observatory(at:Vector3,dome:SphereMesh):
	terrain.mark("高地观测站",at,18.)
	shift=Transform3D(Basis.IDENTITY,at)
	# An exposed radar head on a reinforced cylindrical service foundation.
	_solid(Vector3(0,-3.,0),Vector3(16.,22.,16.),dark,Basis.IDENTITY,true,drum)
	_solid(Vector3(0,6.,0),Vector3(16.36,1.08,16.36),oxide,Basis.IDENTITY,false,drum)
	_solid(Vector3(0,8.09,0),Vector3(19.,.72,19.),steel,Basis.IDENTITY,false,drum)
	_solid(Vector3(0,11.9,0),Vector3(16.9,16.9,16.9),porcelain,Basis.IDENTITY,false,dome)
	for j in 18:
		var a=j*TAU/18.
		var b=(j+1)*TAU/18.
		var foot=Vector3(cos(a)*9.17,8.31,sin(a)*9.17)
		_bar(foot,foot+Vector3.UP*1.16,.088,steel)
		_bar(foot+Vector3.UP*1.16,Vector3(cos(b)*9.17,9.47,sin(b)*9.17),.089,steel)
	# Triangulated beacon tower offset from the dome.
	var base=Vector3(0,-9.,17.5)
	for j in 9:
		for s in [-1.,1.]:
			var a=base+Vector3(1.24*s,j*4.,0)
			_bar(a,a+Vector3.UP*4.,.18,porcelain if j%2 else oxide)
			_bar(a,a+Vector3(-2.48*s,4.,0),.12,steel)
	_solid(base+Vector3(0,36.21,0),Vector3(3.4,.36,2.12),dark)
	_solid(base+Vector3(0,38.3,0),Vector3(.13,4.02,.13),steel)
	_solid(base+Vector3(0,40.55,0),Vector3(.43,.51,.43),ruby)
	shift=Transform3D.IDENTITY

func _forest():
	var dome=SphereMesh.new()
	dome.rings=11
	dome.radial_segments=20
	dome.height=1.
	for start in range(0,int(Course.END),2270):
		var side=1. if start%4==0 else -1.
		for j in 31:
			var d=start+723.+j*11.
			var p=_sample(d,side*(141.+(j%4)*19.))
			var height=p.y-Course.altitude(d)
			if height<4. or height>104.:continue
			var stable=true
			for offset in [Vector3.LEFT*8.,Vector3.RIGHT*8.,Vector3.BACK*17.5,Vector3.FORWARD*8.]:
				if absf(terrain.ground_y(p+offset)-p.y)>7.:stable=false
			if stable:
				_observatory(p,dome)
				_flush(2300.)
				break

func _woodland():
	var shore=terrain.region==0
	var canopy=FastNoiseLite.new()
	canopy.seed=Course.stage.seed
	canopy.frequency=.0071 if shore else .0103
	canopy.fractal_octaves=3
	for i in 6:firs.append(_fir(i%3,shore,i>=3))
	# Locate copses on real shoulders. Each copse contains several dense
	# seedling stands, gaps between age groups and a handful of mature trees.
	for start in range(-380,int(Course.END)+880,440):
		for side in [-1.,1.]:
			var wanted=(10 if shore else 7) if terrain.economy else (16 if shore else 10)
			var planted=0
			for attempt in wanted*5:
				var center_d=start+rng.randf()*440.
				var center_x=95.+rng.randf()**1.45*(914. if shore else 408.)
				var center=_sample(center_d,side*center_x)
				if center.y<(6.5 if shore else 2.) or center.y>(315. if shore else 244.):continue
				var patch=canopy.get_noise_2d(center.x,center.z)
				if patch<-.21:continue
				if absf(terrain.ground_y(center+Vector3.RIGHT*4.)-center.y)>5.3:continue
				planted+=1
				var distant=center_x>290. or (shore and center_x>176.)
				var height=rng.randf_range(12.,25.) if shore else rng.randf_range(8.,21.)
				var primary=rng.randi_range(0,2)
				var count=roundi(lerpf(18.,57.,smoothstep(-.16,.48,patch))*(.71 if terrain.economy else 1.))
				for branch in (3 if shore else 2):
					var dx0=center_x+rng.randfn(0.,22.)
					var d0=center_d+rng.randfn(0.,33.)
					var spread=rng.randf_range(9.,24.)+maxf(center_x-190.,0.)*.011
					for j in count:
						var d=d0+rng.randfn(0.,spread*1.31)
						var x=dx0+rng.randfn(0.,spread)
						if x<75.:continue
						var p=_sample(d,side*x)
						if p.y<(4.5 if shore else 2.) or p.y>(320. if shore else 247.):continue
						var dx=terrain.ground_y(p+Vector3.RIGHT*2.)-p.y
						var dz=terrain.ground_y(p+Vector3.BACK*2.)-p.y
						if dx*dx+dz*dz>(5.2 if shore else 3.9):continue
						var edge=smoothstep(-.32,.16,canopy.get_noise_2d(p.x,p.z))
						if rng.randf()>edge:continue
						var h=height*rng.randf_range(.44,1.25)*(.64+.36*edge)
						var width=h*rng.randf_range(.79,1.31)
						var basis=Basis.from_euler(Vector3(rng.randf_range(-.058,.058),rng.randf()*TAU,rng.randf_range(-.064,.064)))
						basis=basis*Basis.from_scale(Vector3(width,h,width))
						var kind=primary if j%3 else (primary+j/3)%3
						if p.z>0. and absf(p.x)<(50. if p.z<310. else 205.):continue
						_place(firs[kind+(3 if distant else 0)],needles,Transform3D(basis,p-Vector3.UP*h*.061))
				if planted>=wanted:break
			_flush((1280. if terrain.economy else 1780.) if shore else (1020. if terrain.economy else 1490.))

func _shrub(arid:bool)->ArrayMesh:
	var tool=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dark_leaf=Color("5c5035" if arid else "15291c").srgb_to_linear()
	var young=Color("ab965e" if arid else "5d7642").srgb_to_linear()
	for i in 24:
		var angle=i*2.39996
		var axis=Vector3(cos(angle),0,sin(angle))
		var mid=Vector3(-sin(angle),0,cos(angle))
		var u=(i+.5)/24.
		var w=rng.randf_range(.19,.38)
		var stem=axis*(.77-u*.68)+Vector3.UP*(.21+u*.67)
		var normal=(axis+Vector3.UP*.68).normalized()
		var tip=stem*rng.randf_range(.8,1.28)
		var left=tip*.6-mid*w
		var right=tip*.6+mid*w
		var points=[Vector3.ZERO,left,tip,Vector3.ZERO,tip,right]
		var uv=[Vector2(.5,0),Vector2(.0,.46),Vector2(.5,1.),Vector2(.5,0),Vector2(.5,1.),Vector2(1.,.46)]
		for j in 6:
			tool.set_uv(uv[j])
			tool.set_color(dark_leaf.lerp(young,points[j].y*.78))
			tool.set_normal(normal)
			tool.add_vertex(points[j])
	return tool.commit()

func _heath():
	var arid=terrain.region==1
	var brush=_shrub(arid)
	for start in range(-240,int(Course.END)+900,360):
		for j in (16 if terrain.economy else 29):
			var s=1. if j%2 else -1.
			var d0=start+rng.randf()*360.
			var x0=rng.randf_range(76.,153.) if arid else rng.randf_range(104.,436.)
			var h0=rng.randf_range(.76,1.62) if arid else rng.randf_range(1.8,6.1)
			for k in (9 if arid else 24):
				var d=d0+rng.randfn(0.,11.)
				var x=x0+rng.randfn(0.,9.1)
				if x<71.:continue
				var p=_sample(d,s*x)
				if not arid and (p.y<3. or p.y>158.):continue
				var dx=terrain.ground_y(p+Vector3.RIGHT*2.)-p.y
				var dz=terrain.ground_y(p+Vector3.BACK*2.)-p.y
				if dx*dx+dz*dz>3.33:continue
				var h=h0*rng.randf_range(.57,1.33)
				var basis=Basis(Vector3.UP,rng.randf()*TAU)*Basis.from_scale(Vector3(h,h*rng.randf_range(.7,1.18),h))
				_place(brush,needles,Transform3D(basis,p-Vector3.UP*h*.16))
		_flush(970. if terrain.economy else 1330.)

func _arid_scrub():
	# Mesquite-like clumps follow the low alluvial fans, away from the service
	# road and its valve compounds. Dead upper branches endure above the canopy.
	var bark=paint("45372a",0.,.98)
	var canopy=_shrub(true)
	shift=Transform3D.IDENTITY
	for start in range(-120,int(Course.END)+730,445):
		for j in (2 if terrain.economy else 4):
			var s=1. if rng.randf()>.5 else -1.
			var d0=start+rng.randf()*445.
			var x0=rng.randf_range(111.,202.)
			for k in rng.randi_range(1,5):
				var d=d0+rng.randfn(0.,12.)
				var x=x0+rng.randfn(0.,11.)
				if x<104.:continue
				var p=_sample(d,s*x)
				if p.y>Course.altitude(d)+3.:continue
				var height=rng.randf_range(3.6,7.6)
				var split=p+Vector3(rng.randf_range(-.48,.48),height*.34,0.)
				_bar(p-Vector3.UP*.84,split,height*.069,bark)
				var dead=rng.randf()<.19
				for b in 6:
					var angle=TAU*b/6.+rng.randf_range(-.5,.5)
					var dir=Vector3(sin(angle),0,cos(angle))
					var bend=split+(dir*.19+Vector3.UP*rng.randf_range(.09,.26))*height
					var tip=bend+(dir*rng.randf_range(.05,.32)+Vector3.UP*rng.randf_range(.14,.4))*height
					_bar(split,bend,height*.039,bark)
					_bar(bend,tip,height*.021,bark)
					_bar(bend,bend+Vector3.UP*height*.42,height*.013,bark)
					if dead or rng.randf()<.16:continue
					var size=height*rng.randf_range(.27,.62)
					var basis=Basis(Vector3.UP,angle)*Basis.from_scale(Vector3(size,size*.54,size*.79))
					_place(canopy,needles,Transform3D(basis,tip-Vector3.UP*size*.16))
		_flush(895. if terrain.economy else 1320.)
		# Graded scree: a few exfoliated slabs with smaller fragments downslope.
		for j in (8 if terrain.economy else 14):
			var d0=start+rng.randf()*445.
			var x0=rng.randf_range(113.,216.)
			var side=1. if j%2==0 else -1.
			var size0=rng.randf_range(1.7,5.84)
			for k in (6 if terrain.economy else 12):
				var d=d0+rng.randfn(0.,6.)
				var x=maxf(104.,x0-rng.randf()*(k+2.))
				var p=_sample(d,side*x)
				if p.y>Course.altitude(d)+10.:continue
				var radius=size0*rng.randf_range(.59,1.49)/(1.+k*.44)
				if absf(terrain.ground_y(p+Vector3.RIGHT*radius)-p.y)>radius*.6:continue
				var basis=Basis.from_euler(Vector3(rng.randf_range(-.33,.33),rng.randf()*TAU,rng.randf_range(-.39,.39)))
				var scale=Vector3(radius,radius*rng.randf_range(.78,1.65),radius*rng.randf_range(.51,1.21))
				_place(stones[k%3],terrain.rock,Transform3D(basis*Basis.from_scale(scale),p-Vector3.UP*.11*radius))
		_flush(834. if terrain.economy else 1050.)

