extends Node3D

const Course=preload("res://course.gd")
const Airspace=preload("res://systems/airspace.gd")
const SIDE_CORE:=2400.
const BASE_CORE:=1800.
const FAR_CORE:=2100.
const Stations=preload("res://career/scenery/stations.gd")
const AIRCRAFT_LAYER:=17
const STRIP=175
const STEP=6.
const Site=preload("res://airfields/site_plan.gd")
const APPROACH=444.+Site.EXTENSION
const TILE=96
const RELIEF=["shelf","mesa","alpine"]
const SURFACES=[
	["aerial_rocks_02","aerial_grass_rock"],
	["cliff_side","dry_ground_rocks"],
	["dark_rock","snow_field_aerial"]
]
const SKIES=["kloppenheim_05_puresky","evening_road_01_puresky","qwantani_dusk_2_puresky","drackenstein_quarry_puresky"]
const SKY_INDEX=[[0,3,1],[0,0,1],[0,3,2]]
const ENVIRONMENTS=[
	# Sun elevation, azimuth, direct energy, ambient multiplier, haze density.
	[[37.,-129.,2.55,.54,.00049],[20.,124.,2.36,.51,.00065],[10.,-164.,2.06,.40,.00069]],
	[[34.,-58.,2.57,.54,.00051],[53.,114.,2.63,.47,.00054],[16.,-113.,2.18,.47,.00077]],
	[[32.,-118.,2.15,.56,.00048],[20.,71.,2.18,.55,.00064],[13.,-142.,1.98,.51,.00058]]
]
var frame_id=0
var structures=[]
var bridges:Array[float]=[]
var landmarks:Array[Dictionary]=[]
var approach:=APPROACH
var _base_scale:=1.
var _far_scale:=1.
var _far_start:=INF
var ground:=PackedVector3Array()
var region:int
var weather:int
var economy:bool
var rows:int
var rock:ShaderMaterial
var water:ShaderMaterial
var _rotors:Array[Node3D]=[]
var _pending_batches:Dictionary={}
var _pending_single:Material

# Offshore and alpine sites may be several kilometres outside the departure
# frustum. Parts of a GLB can share paint but use different vertex formats.
# Retain one real mesh per material and layout for the first render only.
func stage_remote(material:Material,mesh:Mesh):
	if _pending_batches.is_empty():return
	var layout:int=mesh.surface_get_format(0) if mesh is ArrayMesh and mesh.get_surface_count()>0 else 0
	_pending_batches.get_or_add([material,layout],mesh)
	if material!=rock:_pending_single=material

# The meshes sit fully behind the eye. Only their culling bounds intersect
# the frustum, so neither pixels nor shadows are generated.
func prepare_draw(camera:Camera3D):
	if _pending_batches.is_empty():return
	var primer:=Node3D.new()
	primer.name="DistantMaterials"
	camera.add_child(primer)
	primer.position=Vector3.BACK*2.
	if _pending_single:
		var single:=MeshInstance3D.new()
		single.mesh=BoxMesh.new()
		single.material_override=_pending_single
		primer.add_child(single)
	for key in _pending_batches:
		var batch:=MultiMesh.new()
		batch.transform_format=MultiMesh.TRANSFORM_3D
		batch.mesh=_pending_batches[key]
		batch.instance_count=1
		var bounds:=batch.mesh.get_aabb()
		var scale_factor:=1./maxf(1.,bounds.size.length())
		batch.set_instance_transform(0,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*scale_factor),-bounds.get_center()*scale_factor))
		var group:=MultiMeshInstance3D.new()
		group.multimesh=batch
		group.material_override=key[0]
		primer.add_child(group)
	for node:GeometryInstance3D in primer.get_children():
		node.extra_cull_margin=5.
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	RenderingServer.frame_post_draw.connect(primer.queue_free,CONNECT_ONE_SHOT)
	_pending_batches.clear()
	_pending_single=null

func mark(title:String,at:Vector3,height:float):
	landmarks.append({"title":title,"pos":at+Vector3.UP*height})

func _ready():
	if Course.stage.get("free",false):approach=4200.
	region=Course.stage.region
	weather=Course.stage.weather
	economy=get_node("/root/Profile").low_fx()
	_materials()
	_survey()
	var builder=Stations.new()
	builder.assemble(self)
	if DisplayServer.get_name()!="headless":
		for material in [builder.steel,builder.black,builder.white]:
			_pending_batches[[material,0]]=builder.cube
	preload("res://career/scenery/crossings.gd").new().build(builder)
	set_process(not _rotors.is_empty())

func _process(dt:float):
	for hub in _rotors:
		hub.rotate_object_local(Vector3.BACK,.81*dt)

func illuminate(world:Environment,sun:DirectionalLight3D):
	var preset=ENVIRONMENTS[region][weather]
	var sunset:float=[.02,.38,.94][weather]
	if region==1 and weather==1:sunset=.06
	sun.rotation_degrees=Vector3(-preset[0],preset[1],0)
	sun.light_color=Color("ffeeda").lerp(Color("ffb076"),sunset)
	if region==2:sun.light_color=sun.light_color.lerp(Color("f0f6ff"),.27)
	sun.light_energy=preset[2]
	sun.directional_shadow_max_distance=370. if economy else 620.
	sun.light_angular_distance=.48 if weather==0 else .68
	world.fog_enabled=true
	world.fog_density=preset[4]
	world.fog_light_color=Color(["95b6c7","d7bfa6","b8cad8"][region]).lerp(Color("f4b196"),sunset*.47)
	world.fog_light_energy=.77
	world.fog_aerial_perspective=.29
	world.fog_sky_affect=.09
	world.fog_sun_scatter=.13
	world.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
	world.ambient_light_energy=preset[3]*(1.20 if region==2 else 1.08)
	world.background_mode=Environment.BG_SKY
	world.background_energy_multiplier=.465
	world.sky_rotation=Vector3.ZERO
	if not world.sky:world.sky=Sky.new()
	world.sky.process_mode=Sky.PROCESS_MODE_AUTOMATIC
	world.sky.radiance_size=Sky.RADIANCE_SIZE_128 if economy else Sky.RADIANCE_SIZE_256
	var sky=ShaderMaterial.new()
	sky.shader=preload("res://career/scenery/clouds.gdshader")
	var photo=SKY_INDEX[region][weather]
	sky.set_shader_parameter("panorama",load("res://surface/"+SKIES[photo]+"_4k.hdr"))
	sky.set_shader_parameter("source_azimuth",[.59961,.59668,.60376,.60034][photo])
	sky.set_shader_parameter("gain",[1.65,.97,1.,.91][photo])
	sky.set_shader_parameter("light_dir",sun.basis.z.normalized())
	sky.set_shader_parameter("tint",Vector3(.91,.96,1.).lerp(Vector3(1.031,.845,.848),sunset))
	sky.set_shader_parameter("sunset",sunset)
	sky.set_shader_parameter("haze",Vector3(1.49,1.76,1.84).lerp(Vector3(1.6,.8,.53),sunset))
	world.sky.sky_material=sky
	world.tonemap_mode=Environment.TONE_MAPPER_ACES
	world.tonemap_exposure=.85 if region!=2 else .77
	var profile=get_node("/root/Profile")
	var graded:int=profile.grade
	world.adjustment_enabled=graded!=0
	world.adjustment_contrast=[1.,1.063 if region!=2 else 1.048,1.096][graded]
	world.adjustment_saturation=[1.,.919 if region!=0 else .924,1.026][graded]
	world.adjustment_brightness=[1.,.995,1.049][graded]
	world.fog_density*=[1.,1.,.72][graded]
	var renderer:=RenderingServer.get_current_rendering_method()
	if renderer=="gl_compatibility":
		# The GLES fallback clips the direct light well before the HDR renderers
		# and can leave the opposite side of the valley without any sky fill.
		world.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
		world.ambient_light_sky_contribution=.32
		world.ambient_light_color=Color("c9cfdb").lerp(Color("e1b698"),sunset*.48)
		world.ambient_light_energy=preset[3]
		world.background_energy_multiplier=.80
		sun.light_energy*=.19 if region==2 else .225
		sun.light_specular=.35
	world.ssao_enabled=not economy and renderer=="forward_plus" and not profile.touch_ui
	world.ssao_radius=1.64
	world.ssao_intensity=2.14
	world.ssao_power=1.48
	world.glow_enabled=not economy
	world.glow_intensity=.34
	world.glow_strength=.68
	world.glow_hdr_threshold=1.27
	world.ssr_enabled=not economy and region==0 and profile.graphics==2 and renderer=="forward_plus" and not profile.touch_ui
	world.ssr_max_steps=32
	world.ssr_fade_out=2.4
	world.ssr_depth_tolerance=.74
	# Diffuse sky fill on the moving airframe, opposite the key. This keeps
	# the dark camouflage legible without brightening the distant scenery.
	var bounce=DirectionalLight3D.new()
	bounce.sky_mode=DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	bounce.rotation_degrees=Vector3(-38.,preset[1]+154.,0.)
	bounce.light_cull_mask=1<<(AIRCRAFT_LAYER-1)
	bounce.light_specular=.14
	bounce.light_color=Color(["c0d7f1","efddd0","d9e8fa"][region])
	bounce.light_energy=[.52,.46,.78][region]
	add_child(bounce)

func _materials():
	rock=ShaderMaterial.new()
	rock.shader=preload("res://career/scenery/relief.gdshader")
	# Stream only the four CC0 scans for the active region. The large albedo
	# maps are intentionally not preloaded across all three environments.
	for i in 2:
		var path="res://career/stone/"+SURFACES[region][i]
		rock.set_shader_parameter("rock" if i==0 else "floor_map",load(path+"_albedo.jpg"))
		rock.set_shader_parameter("detail" if i==0 else "floor_bump",load(path+"_normal.jpg"))
	var faults=FileAccess.get_file_as_bytes("res://career/scenery/faults.bin")
	var joints=Image.create_from_data(768,768,false,Image.FORMAT_RGBA8,faults)
	joints.generate_mipmaps()
	rock.set_shader_parameter("joints",ImageTexture.create_from_image(joints))
	rock.set_shader_parameter("region",region)
	rock.set_shader_parameter("station_phase",weather*.6)
	rock.set_shader_parameter("economy",economy)
	if region==0:
		var field=FileAccess.get_file_as_bytes("res://career/scenery/swell.bin")
		var image=Image.create_from_data(512,512,false,Image.FORMAT_RGBA8,field)
		image.generate_mipmaps()
		water=ShaderMaterial.new()
		water.shader=preload("res://career/scenery/tide.gdshader")
		water.set_shader_parameter("waves",ImageTexture.create_from_image(image))
		water.set_shader_parameter("economy",economy)

func _survey():
	var field:=FileAccess.get_file_as_bytes("res://career/scenery/"+RELIEF[region]+".bin").to_float32_array()
	rows=ceili((Course.END+approach+3900.)/STEP)
	# Spread only the remote samples. Keep the surveyed runway, expedition
	# sites and every route vertex in place, without adding rows or draw calls.
	var lateral:=field.slice(0,STRIP)
	# Concentrate the available outer columns inside the area the player
	# can reach. The last two are just the skyline beyond the turn buffer.
	var outer_width:=lateral[-1]-SIDE_CORE
	var relief:=FastNoiseLite.new()
	relief.seed=2417+region*131
	relief.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	relief.frequency=.00074
	relief.fractal_octaves=4
	relief.fractal_gain=.43
	for k in STRIP:
		var x:=lateral[k]
		if absf(x)>SIDE_CORE:
			var u:float=(absf(x)-SIDE_CORE)/outer_width
			lateral[k]=signf(x)*(SIDE_CORE+(Airspace.OUTER-SIDE_CORE)*(.29*u+.71*pow(u,4.)))
	_far_start=ceilf((Course.END+FAR_CORE+approach)/STEP)*STEP-approach
	_base_scale=(Airspace.OUTER-BASE_CORE)/(approach-BASE_CORE)
	_far_scale=(Airspace.OUTER-FAR_CORE)/((rows-1)*STEP-approach-_far_start)
	# Extra rows are prepended; keep all original course samples and seeds.
	var prepend:=0 if Course.stage.get("free",false) else int(Site.EXTENSION/STEP)
	var survey_rows:=floori(float(field.size())/STRIP)-1
	var available:=survey_rows-rows+prepend
	var wrap:=available<=0
	var start:=1+posmod(Course.stage.seed,survey_rows-1 if wrap else available)
	var count:=rows*STRIP
	ground.resize(count)
	var normals:=PackedVector3Array()
	normals.resize(count)
	var uv:=PackedVector2Array()
	uv.resize(count)
	for j:int in rows:
		var d:=j*STEP-approach
		var z:float=-d
		if z>BASE_CORE:z=BASE_CORE+(z-BASE_CORE)*_base_scale
		elif d>_far_start:z=-_far_start-(d-_far_start)*_far_scale
		var x0:=Course.axis(d)*(1.-smoothstep(0.,250.,-d))
		var floor_y:=Course.altitude(d)-26.
		var closing:=smoothstep(Course.END+320.,Course.END+2190.,d)
		var source:=(1+posmod(start-1+j-prepend,survey_rows))*STRIP
		var shoulder_scale:=1.
		if wrap:
			# Reflect the survey instead of joining unrelated heights. Modulate
			# only the outside ridges. The surveyed corridor stays flyable.
			var span:=survey_rows-1
			var row:=span-absi(span-posmod(start-1+j-prepend,2*span))
			source=(1+row)*STRIP
			shoulder_scale=1.+.23*sin(.00151*d+region)+.14*sin(.00071*d+start)
		var offset:=j*STRIP
		for k:int in STRIP:
			var x:=field[k]
			var y:=field[source+k]
			if wrap and absf(x)>88. and region!=0:
				y*=lerpf(1.,shoulder_scale,smoothstep(88.,480.,absf(x)))
			if closing>0. and region!=0 and absf(x)<650.:
				# Continue the valley into a high saddle beyond the finish.
				var shoulder:=field[source+69]
				y+=closing*(1.-smoothstep(110.,650.,absf(x)))*(shoulder+128.*region)
			var elevation:=floor_y+y
			if absf(lateral[k])>SIDE_CORE:
				var across:=absf(lateral[k])-SIDE_CORE
				var ridge:=relief.get_noise_2d(lateral[k]+x0,z)
				var fold:=relief.get_noise_2d(lateral[k]*.41,z*.48)
				var outer:=clampf(.52+ridge*.84+fold*.64,0.,1.)
				var massif:=outer*outer*(565.+region*238.)+absf(fold)*125.
				if region!=0:massif+=floor_y+106.+region*68.
				elevation=lerpf(elevation,massif,smoothstep(0.,1520.,across))
			ground[offset+k]=Vector3(x0+lateral[k],elevation,z)
	Site.grade(self)
	if Course.stage.get("free",false) and Profile.operation<0:
		preload("res://expedition/reserve.gd").grade(self)
	# Use one sliding window per row. Only the right-hand neighbour
	# changes at each step, and row boundaries stay clamped as before.
	var sea:=water!=null
	for j:int in rows:
		var a:=j*STRIP
		var last:=a+STRIP-1
		var near_row:=maxi(0,a-STRIP)
		var far_row:=mini(count-STRIP,a+STRIP)
		var left:=ground[a]
		var point:=left
		for k:int in STRIP:
			var i:=a+k
			var right:=ground[mini(i+1,last)]
			var near_v:=ground[near_row+k]
			var far_v:=ground[far_row+k]
			normals[i]=(right-left).cross(far_v-near_v).normalized()
			var hollow:=(left.y+right.y+near_v.y+far_v.y)*.25-point.y
			uv[i]=Vector2(point.y if sea else field[k],clampf(.93-.094*hollow,.06,1.))
			left=point
			point=right
	var idx:=PackedInt32Array()
	idx.resize(TILE*(STRIP-1)*6)
	var p:=0
	for j:int in TILE:
		for k:int in STRIP-1:
			var i:=j*STRIP+k
			idx[p]=i
			idx[p+1]=i+STRIP
			idx[p+2]=i+1
			idx[p+3]=i+1
			idx[p+4]=i+STRIP
			idx[p+5]=i+STRIP+1
			p+=6
	for j:int in range(0,rows-1,TILE):
		var a:=j*STRIP
		var end:=mini(rows-1,j+TILE)
		var b:=(end+1)*STRIP
		var arrays:=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=ground.slice(a,b)
		arrays[Mesh.ARRAY_NORMAL]=normals.slice(a,b)
		arrays[Mesh.ARRAY_TEX_UV]=uv.slice(a,b)
		arrays[Mesh.ARRAY_INDEX]=idx if end-j==TILE else idx.slice(0,(end-j)*(STRIP-1)*6)
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		_tile(mesh,rock)
		if water:_tile(mesh,water)
	# The sea is the collision surface above submerged shelves.
	if water:
		for i:int in count:
			if ground[i].y<0.:ground[i].y=0.

func _tile(mesh:ArrayMesh,material:Material):
	var tile:=MeshInstance3D.new()
	tile.mesh=mesh
	tile.material_override=material
	# A strip spans the full map. Distance culling from its *centre* made
	# the floor disappear below a pilot flying along either outer ridge.
	# Let the camera frustum and far plane cull the actual strip bounds.
	if material==water:
		tile.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		tile.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	add_child(tile)

func ground_y(at:Vector3)->float:
	# Invert the two stretched ends before interpolating the rendered faces.
	var z:=at.z
	if z>BASE_CORE:z=BASE_CORE+(z-BASE_CORE)/_base_scale
	elif z< -_far_start:z=-_far_start+(z+_far_start)/_far_scale
	var d:=approach-z
	var j:=clampi(floori(d/STEP),0,rows-2)
	var t:=clampf(d/STEP-j,0.,1.)
	var a:=j*STRIP
	var b:=a+STRIP-1
	# Rows share one lateral grid, offset in X by the bend in the course.
	var x:=at.x-(ground[a+STRIP].x-ground[a].x)*t
	while b-a>1:
		var m:=(a+b)>>1
		if ground[m].x<x:a=m
		else:b=m
	var u:=clampf(inverse_lerp(ground[a].x,ground[b].x,x),0.,1.)
	if t+u<=1.:
		return ground[a].y*(1.-u-t)+ground[b].y*u+ground[a+STRIP].y*t
	return ground[b+STRIP].y*(t+u-1.)+ground[b].y*(1.-t)+ground[a+STRIP].y*(1.-u)
