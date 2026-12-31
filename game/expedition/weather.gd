extends RefCounted

const Course=preload("res://course.gd")
const SKY=preload("res://expedition/atmosphere.gdshader")
const CLOUD=preload("res://expedition/cloud.gdshader")
const PRECIP=preload("res://expedition/weather_particles.gdshader")
const DAY_SECONDS:=360.
const WEATHER=["海雾","沙尘","吹雪"]
const HAZE=[Color("b9d6db"),Color("d6af84"),Color("bed6e5")]
var host
var enabled:=false
var label:="稳定"
var hour:=0.
var activation:=0.
var _base:Dictionary
var _low:=false
var _region:=0
var _preset:Array
var _sun:DirectionalLight3D
var _env:Environment
var _sky:=ShaderMaterial.new()
var _air:=ShaderMaterial.new()
var _spray:=ShaderMaterial.new()
var _particles:MultiMeshInstance3D
var _cells:Array[MeshInstance3D]=[]
var _centres:Array[Vector3]=[]
var _radii:Array[Vector3]=[]
var _phase:=0.
var _time:=0.
var _sky_age:=1.
var _seed:=0.
var _flow:=Vector3.ZERO
var _flakes:=Vector3.ZERO

func bind(owner):
	host=owner
	var game=host.game
	_region=host.region
	_low=game.valley.economy
	_preset=game.valley.ENVIRONMENTS[_region][game.stage.weather]
	_env=game.world
	_sun=game.sun
	_base={"sky":_env.sky.sky_material,"radiance":_env.sky.radiance_size,"mode":_env.sky.process_mode,
		"ambient":_env.ambient_light_energy,"fog":_env.fog_density,"light":_env.fog_light_color,
		"energy":_env.fog_light_energy,"cover":_env.fog_sky_affect,"sun":_sun.rotation,
		"strength":_sun.light_energy,"tint":_sun.light_color,"fill":_env.ambient_light_color,
		"compat":RenderingServer.get_current_rendering_method()=="gl_compatibility"}
	_seed=fposmod(float(game.stage.seed)*1.7,TAU)
	var angle:=asin(clampf(_preset[0]/55.,0.,1.))
	_phase=angle if game.stage.weather==0 else PI-angle
	if Profile.dynamic_weather:_switch(true)

func _switch(active:bool):
	enabled=active
	if active:
		if not _particles:_create()
		_env.sky.process_mode=Sky.PROCESS_MODE_INCREMENTAL
		_env.sky.radiance_size=Sky.RADIANCE_SIZE_128
		_env.sky.sky_material=_sky
		_sky_age=1.
	else:
		_env.sky.sky_material=_base.sky
		_env.sky.radiance_size=_base.radiance
		_env.sky.process_mode=_base.mode
		_env.ambient_light_energy=_base.ambient
		_env.ambient_light_color=_base.fill
		_env.fog_density=_base.fog
		_env.fog_light_color=_base.light
		_env.fog_light_energy=_base.energy
		_env.fog_sky_affect=_base.cover
		_sun.rotation=_base.sun
		_sun.light_energy=_base.strength
		_sun.light_color=_base.tint
		host.wind=Vector3.ZERO
		host.turbulence=Vector2.ZERO
		host.cloud=0.
		label="稳定"
		_particles.hide()
	for cell in _cells:cell.visible=active

func _create():
	_sky.shader=SKY
	for key in ["panorama","source_azimuth","gain"]:
		_sky.set_shader_parameter(key,_base.sky.get_shader_parameter(key))
	var mist:Color=HAZE[_region]
	_sky.set_shader_parameter("mist",Vector3(mist.r,mist.g,mist.b))
	_air.shader=CLOUD
	_air.set_shader_parameter("flow",preload("res://impact/fuel.tres"))
	var march_steps:=4 if _low else (10 if Profile.graphics==2 else 7)
	if Profile.touch_ui:march_steps=[4,5,6][Profile.graphics]
	_air.set_shader_parameter("count",march_steps)
	var hull:=BoxMesh.new()
	hull.size=Vector3.ONE*2.
	hull.material=_air
	# Keep one layer clear of the two short low-pass approaches and the
	# departure corridor. No cloud affects the historic race variants.
	var cells:=[Vector3(1320.,327.,1770.),Vector3(-303.,525.,4260.),
		Vector3(489.,436.,5700.),Vector3(-206.,386.,8020.),Vector3(-1260.,662.,5660.)]
	for i in (4 if _low else cells.size()):
		var offset:Vector3=cells[i]
		var pos:=Course.center(offset.z)+Vector3(offset.x,offset.y+_region*72.,0.)
		pos.y=maxf(host.game.valley.ground_y(pos)+220.,pos.y)
		var cloud:=MeshInstance3D.new()
		cloud.name="Bank%d"%i
		cloud.mesh=hull
		cloud.position=pos
		cloud.scale=Vector3(890.+90.*i,162.+20.*i,728.+40.*i)
		cloud.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cloud.visibility_range_end=4630.
		cloud.visibility_range_end_margin=80.
		cloud.ignore_occlusion_culling=true
		host.add_child(cloud)
		_cells.append(cloud)
		_centres.append(pos)
		_radii.append(cloud.scale)
	_particles=make_particles(_spray,_region,host.game.stage.seed,_low)
	host.add_child(_particles)

# A single instanced, camera-relative volume. Relays can cross local
# weather fronts without loading the exploration sky and cloud banks.
static func make_particles(spray:ShaderMaterial,region:int,weather_seed:int,low:bool)->MultiMeshInstance3D:
	spray.shader=PRECIP
	spray.set_shader_parameter("width",[.048,.089,.122][region])
	var mesh:=QuadMesh.new()
	mesh.material=spray
	var swarm:=MultiMesh.new()
	swarm.transform_format=MultiMesh.TRANSFORM_3D
	swarm.mesh=mesh
	swarm.use_custom_data=true
	swarm.instance_count=410 if low else 1040
	if Profile.touch_ui:swarm.instance_count=[320,540,760][Profile.graphics]
	var rng:=RandomNumberGenerator.new()
	rng.seed=weather_seed
	for i in swarm.instance_count:
		var v:=Vector3(rng.randf(),rng.randf(),rng.randf())*68.-Vector3.ONE*34.
		swarm.set_instance_transform(i,Transform3D(Basis.IDENTITY,v))
		swarm.set_instance_custom_data(i,Color(rng.randf(),0.,0.,1.))
	var particles:=MultiMeshInstance3D.new()
	particles.name="MistAndSnow"
	particles.multimesh=swarm
	particles.custom_aabb=AABB(Vector3.ONE*-76.,Vector3.ONE*152.)
	particles.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.ignore_occlusion_culling=true
	particles.hide()
	return particles

func advance(dt:float):
	if enabled!=Profile.dynamic_weather:_switch(Profile.dynamic_weather)
	if not enabled:return
	_time+=dt
	var p=host.game.pilot
	var pos:Vector3=p.actual
	var above:=maxf(0.,pos.y-host.game.valley.ground_y(pos))
	var wave:=.46*sin(_time*.061+_seed)+.25*sin(_time*.11+pos.x*.0012+pos.z*.00056)
	activation=smoothstep(-.46,.55,wave)
	var wind_force:=3.7+activation*8.8+1.4*sin(.3*_time)
	var yaw:=_seed+.74*sin(.038*_time)+.27*sin(.117*_time)
	var turbulence_gain:=.006+activation*.027
	host.wind=Vector3(cos(yaw),.071*sin(_time*.86+pos.z*.003),sin(yaw))*wind_force
	_flow+=host.wind*dt
	host.cloud=0.
	for i in _cells.size():
		var cell:=_cells[i]
		var center:=_centres[i]+Vector3(140.*sin(.012*_time+i),37.*cos(.048*_time+i),106.*sin(.028*_time-i))
		cell.position=center
		var distance:=((pos-center)/_radii[i]).length()
		var wet:=1.-smoothstep(.26,.9,distance)
		host.cloud=maxf(host.cloud,wet)
	turbulence_gain+=host.cloud*.011
	host.turbulence=Vector2(.49*sin(5.3*_time)+.39*sin(2.1*_time+pos.z*.004),
		.56*sin(3.24*_time+pos.x*.007)+.37*cos(6.3*_time))*turbulence_gain
	var phase:=_phase+_time*TAU/DAY_SECONDS
	hour=fposmod(6.+phase*12./PI,24.)
	var elevation:=55.*sin(phase)
	var daylight:=smoothstep(-.23,.18,sin(deg_to_rad(elevation)))
	var azimuth:float=_preset[1]+72.*(cos(phase)-cos(_phase))
	var solar:=Basis.from_euler(Vector3(deg_to_rad(-elevation),deg_to_rad(azimuth),0.)).z
	var dusk:=1.-smoothstep(0.,25.,absf(elevation))
	var moonlight:=smoothstep(0.,12.,-elevation)
	var fog:Color=HAZE[_region]
	var bias:=1.-smoothstep(110.,920. if _region==2 else 580.,above)
	var front:=activation*(.17+.83*bias)
	var mist:=maxf(front,host.cloud)
	var clear:Color=Color("e5efff").lerp(Color("ff9e63"),dusk)
	var moon:Color=Color("9bcfff")
	_sun.rotation_degrees=Vector3(-absf(elevation),azimuth+(180. if elevation<0. else 0.),0.)
	_sun.light_energy=lerpf(.21,.49,moonlight) if elevation<0. else lerpf(.21,_preset[2],smoothstep(0.,15.,elevation))
	_sun.light_energy*=1.-.62*mist
	if _base.compat:
		_sun.light_energy*=_base.strength/_preset[2]
		_env.ambient_light_color=Color("263a58").lerp(_base.fill,daylight)
	_sun.light_color=moon.lerp(clear,daylight)
	_env.ambient_light_energy=lerpf(.95,_base.ambient,daylight)
	_env.fog_light_color=Color("4c6a8d").lerp(_base.light.lerp(fog,mist),daylight)
	_env.fog_light_energy=lerpf(.29,_base.energy,daylight)
	_env.fog_sky_affect=.09+mist*.28
	_env.fog_density=_base.fog+.00065*smoothstep(170.,1260.,above)+front*[.00154,.00138,.00115][_region]+.0032*host.cloud
	_sky_age+=dt
	if _sky_age>=(.64 if _low else .39):
		_sky_age=0.
		_sky.set_shader_parameter("solar",solar)
		_sky.set_shader_parameter("front",activation)
		_air.set_shader_parameter("lighting",solar if elevation>=0. else -solar)
		var haze:=Vector3(fog.r,fog.g,fog.b)
		var cloud_base:=Vector3(.12,.17,.24).lerp(haze,daylight)
		cloud_base=cloud_base.lerp(cloud_base*Vector3(1.13,.88,.76),dusk*daylight*.55)
		_air.set_shader_parameter("high_tint",cloud_base*1.17)
		_air.set_shader_parameter("low_tint",cloud_base*.72)
		_air.set_shader_parameter("daylight",daylight)
		_air.set_shader_parameter("humidity",activation)
	_air.set_shader_parameter("advection",-_flow*.00044)
	var precipitation:=maxf(smoothstep(.31,.92,front),host.cloud*.75)
	_particles.visible=precipitation>.01
	_flakes+=(host.wind-Vector3.UP*[19.,.94,3.9][_region])*dt
	if _particles.visible:
		_particles.position=host.game.cam.position.snapped(Vector3.ONE*68.)
		_spray.set_shader_parameter("drift",_flakes)
		_spray.set_shader_parameter("streak",(host.wind-p.heading*p.speed-Vector3.UP*[19.,.94,3.9][_region])*.0034)
		_spray.set_shader_parameter("density",precipitation*[.44,.42,.86][_region])
		_spray.set_shader_parameter("tint",Vector3(fog.r,fog.g,fog.b)*lerpf(.25,1.26,daylight))
	label="云内" if host.cloud>.24 else (WEATHER[_region] if front>.48 else ("夜航" if daylight<.36 else ("阵风" if activation>.44 else "晴空")))
