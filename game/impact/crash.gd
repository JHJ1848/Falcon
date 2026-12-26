extends Node3D
# Scale the impact simulation only. Camera, input, HUD and audio run in real time.
const Piece=preload("res://impact/fragment.gd")
const Site=preload("res://impact/site.gd")
const ImpactFront=preload("res://impact/impact_front.gd")
const BRAKE=.29
const BURST=.68
const SLOW=.12
const LAUNCH_RATE=.28
const INHERIT_SPEED=.91
const ENGINE_DRAG=.004
var incoming:=Vector3.ZERO
var spin_in:=Vector3.ZERO
var groups:={}
var hulls:={}
var queue:Array=[]
var prepared:=[]
var budget:=false
const HEAT=preload("res://impact/hotspot.gdshader")
const FIRE=preload("res://impact/fire.gdshader")
const WAKE=preload("res://impact/wake.gdshader")
const FLOW=preload("res://impact/fuel.tres")
const FIELD=preload("res://impact/turbulence.tres")
const HIT=preload("res://impact/strike.wav")
const BLAST=preload("res://impact/rupture.wav")
const PLATE=preload("res://impact/readout.gd")
var game
var contact
var front
var age:=0.
var rate:=1.
var time:=0.
var fire_time:=0.
var exploded=false
var contacts=0
var cross_contacts=0
var site
var next_report=.0
var secondary=false
var sublight=OmniLight3D.new()
var drag_clock=0.
var shared_surface=PhysicsMaterial.new()
var original:Transform3D
var entry:Transform3D
var old_fov:float
var hit_local:Vector3
var tint=ShaderMaterial.new()
var flare=OmniLight3D.new()
var hud
var hud_was_visible=false
var streaks=MeshInstance3D.new()
var spark_mat=StandardMaterial3D.new()
var streak_mesh=ImmediateMesh.new()
var particles=[]
var debris=[]
var blast=MeshInstance3D.new()
var vent=MeshInstance3D.new()
var fracture=preload("res://impact/fracture.gd").new()
var next_ember=0.
var sound=[]
var rng=RandomNumberGenerator.new()
var contact_surfaces=[]
var embers=[]
var track=Vector3.ZERO
var lead:RigidBody3D
var chase_side=-1.
var scorch=ShaderMaterial.new()
var chase=Vector3.ZERO
var centre:Vector3
var frame:Basis
var old_glow:float
var focus_dir=1.

func begin(flight,hit):
	game=flight
	budget=Profile.low_fx()
	contact=hit
	contact.resolve(game)
	site=Site.new()
	add_child(site)
	incoming=game.pilot.heading*game.pilot.speed
	spin_in=game.pilot.heading*game.pilot.roll_rate
	# The heavy engines travel furthest. Integrate their quadratic drag over
	# the chase shot so the terrain doesn't end under the faster fragments.
	var range_m:=log(1.+ENGINE_DRAG*incoming.length()*INHERIT_SPEED*5.)/ENGINE_DRAG
	site.setup(game.valley,contact.point,contact.point+game.pilot.heading*range_m)
	# Reuse the collision inventory. Only the parent pose changes before rupture.
	for info in contact.assemblies:
		if not groups.has(info[0]):
			groups[info[0]]=[]
			queue.append(info[0])
		groups[info[0]].append(info[1])
		hulls[info[1]]=info[2]
	shared_surface.friction=.64
	shared_surface.bounce=.31
	if ImpactFront.eligible(game,contact):
		front=ImpactFront.new()
		add_child(front)
		front.setup(game,contact)
		shared_surface.friction=[.42,.84,.36][front.region]
		shared_surface.bounce=[.075,.29,.14][front.region]
	rng.seed=431+31*game.airframe+contact.gate
	original=game.ship.global_transform
	hit_local=original.affine_inverse()*contact.point
	frame=contact.axis
	focus_dir=contact.side
	entry=game.cam.global_transform
	old_fov=game.cam.fov
	if game.viewmode!=0:
		# Cut to the safe approach side instead of interpolating through a gate or the cockpit.
		entry.origin=original.origin+frame*Vector3(0.,6.3,31.)
		entry.basis=Basis.looking_at((original.origin-entry.origin).normalized(),Vector3.UP)
		old_fov=58.
	old_glow=game.world.glow_intensity
	hud_was_visible=game.hud.visible
	game.hud.hide()
	for trail in game.trails:trail.visible=false
	var layer=CanvasLayer.new()
	add_child(layer)
	hud=PLATE.new()
	hud.crash=self
	layer.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for item in contact.group.find_children("*","MeshInstance3D",true,false):
		contact_surfaces.append([item,item.material_overlay])
		item.material_overlay=tint
	tint.shader=HEAT
	scorch.shader=preload("res://impact/scorch.gdshader")
	scorch.set_shader_parameter("field",FIELD)
	flare.light_color=Color(1.,.53,.18)
	flare.omni_range=9.
	flare.shadow_enabled=false
	add_child(flare)
	sublight.light_energy=0.
	sublight.light_color=Color(1.,.29,.072)
	sublight.omni_range=31.
	add_child(sublight)
	spark_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.vertex_color_use_as_albedo=true
	spark_mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	spark_mat.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	spark_mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	spark_mat.emission_enabled=true
	spark_mat.emission=Color(.87,.29,.046)
	spark_mat.emission_energy_multiplier=2.45
	streaks.mesh=streak_mesh
	streaks.material_override=spark_mat
	streaks.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(streaks)
	prepare_volume(blast)
	prepare_volume(vent)
	storm(contact.point,53,true)
	cue(HIT,-2.8)
	pulse(.23,.56,.11)
	advance(0.)

func cue(stream,db):
	var pl=AudioStreamPlayer.new()
	pl.bus="Effects"
	add_child(pl)
	pl.stream=stream
	pl.volume_db=-80. if game.soundstage.muted else db
	pl.set_meta("gain",db)
	pl.play()
	sound.append(pl)

func pulse(small,large,duration):
	var pad=game.controller
	if pad.enabled and pad.device>=0 and Input.get_connected_joypads().has(pad.device):
		Input.start_joy_vibration(pad.device,small,large,duration)

func mark():
	return game.ship.global_transform*hit_local

func advance(dt):
	var old=age
	age+=dt
	for pl in sound:pl.volume_db=-80. if game.soundstage.muted else pl.get_meta("gain")
	# Integral of the local speed curve gives identical deformation at 30 and 60 Hz.
	var u=clampf(age/BRAKE,0.,1.)
	rate=SLOW+(1.-SLOW)*pow(1.-u,3.)
	time=SLOW*minf(age,BURST)+(1.-SLOW)*BRAKE*(1.-pow(1.-u,4.))/4.
	if not exploded:
		approach()
		if dt>0.:
			site.prepare(age>=BURST)
			prepare_parts(queue.size() if age>=BURST else 3)
		if age>=BURST:rupture()
	if exploded:
		var elapsed=age-BURST
		rate=lerpf(LAUNCH_RATE,1.,smoothstep(.08,1.18,elapsed))
		var step=(age-maxf(old,BURST))*rate
		fire_time+=step
		integrate_parts(step)
	if front:front.advance(time+fire_time,fire_time)
	cinematography()
	if exploded:
		burn(age-BURST)
		burning_parts()
	sparks(fire_time if exploded else time)
	hud.queue_redraw()

func approach():
	var travel=game.pilot.speed*time
	# Impulse at the contact joint absorbs forward travel while the fuselage twists about it.
	var crank=travel/(1.+travel/1.18)
	var spin=Basis(frame.y,focus_dir*.103*crank)*Basis(frame.z,focus_dir*.046*crank)
	var after=spin*original.basis
	var centre_at=contact.point-after*hit_local-frame.z*crank*.19+contact.normal*.045*crank
	if front:centre_at+=front.displacement(time)
	game.ship.global_transform=Transform3D(after,centre_at)
	tint.set_shader_parameter("point",mark())
	tint.set_shader_parameter("clock",age)
	tint.set_shader_parameter("gain",smoothstep(.08,.45,age)*(.73+.17*cos(age*9.))*(1.-smoothstep(BURST-.17,BURST,age)))
	flare.position=mark()+frame.z*.68+Vector3.UP*.4
	flare.light_energy=6.+18.*exp(-age*13.)+sin(age*17.)*1.6
	for m in game.motors:m.set_shader_parameter("stamp",game.pilot.clock+time)
	for m in game.fuel:m.set_shader_parameter("stamp",game.pilot.clock+time)

func clear_tint():
	for pair in contact_surfaces:
		if is_instance_valid(pair[0]):pair[0].material_overlay=pair[1]
	contact_surfaces.clear()

func prepare_parts(limit:int):
	for index in mini(limit,queue.size()):
		var group=queue.pop_front()
		var pieces=groups[group]
		var world_box=pieces[0].global_transform*pieces[0].get_aabb()
		for m in pieces:world_box=world_box.merge(m.global_transform*m.get_aabb())
		var body=Piece.new()
		var tag=String(group.name)
		body.name="Fragment_"+tag
		body.position=world_box.get_center()
		body.basis=group.global_basis.orthonormalized()
		var engine=tag.begins_with("Turbine")
		var wing=tag.begins_with("Wing")
		var fuselage=tag=="Keel" or tag=="Spine"
		body.mass=1100. if engine else (715. if wing else (1280. if fuselage else clampf(world_box.size.length()*20.,18.,178.)))
		# Resolve inertia in the component's own axes. Extremely thin, rotated compound
		# hulls otherwise give the physics backend an ill-conditioned inertia tensor.
		var local_box=AABB()
		for mesh in pieces:
			if mesh.is_visible_in_tree() and mesh.mesh:
				local_box=local_box.merge((body.transform.affine_inverse()*mesh.global_transform)*mesh.get_aabb())
		var sq=local_box.size*local_box.size
		body.center_of_mass_mode=RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
		body.center_of_mass=Vector3.ZERO
		body.inertia=(body.mass/12.)*Vector3(sq.y+sq.z,sq.x+sq.z,sq.x+sq.y).max(Vector3.ONE*.04)
		body.resistance=ENGINE_DRAG if engine else (.007 if fuselage else (.011 if wing else .017))
		body.custom_integrator=true
		body.continuous_cd=engine or wing or fuselage
		body.physics_material_override=shared_surface
		body.freeze=true
		body.hide()
		body.collision_layer=0
		body.collision_mask=0
		body.contact_monitor=true
		body.max_contacts_reported=6
		body.body_entered.connect(struck.bind(body))
		add_child(body)
		for m in pieces:
			if not m.is_visible_in_tree() or not m.mesh:continue
			var copy=MeshInstance3D.new()
			copy.name=m.name
			copy.mesh=m.mesh
			if front:front.fragment_shadow(copy)
			copy.material_overlay=scorch
			copy.material_override=m.material_override
			for i in m.get_surface_override_material_count():
				copy.set_surface_override_material(i,m.get_surface_override_material(i))
			body.add_child(copy)
			copy.global_transform=m.global_transform
			var hull=CollisionShape3D.new()
			hull.shape=hulls[m]
			hull.transform=copy.transform
			body.add_child(hull)
		prepared.append([body,game.ship.global_transform.affine_inverse()*body.transform,world_box.size.length(),group])

func rupture():
	exploded=true
	clear_tint()
	centre=game.ship.global_position
	track=centre
	for item in prepared:
		var body=item[0]
		body.transform=game.ship.global_transform*item[1]
		body.collision_layer=4
		body.collision_mask=2
		body.freeze=false
		body.show()
		var extent:float=item[2]
		var group=item[3]
		var side=signf((body.position-centre).dot(frame.x))
		var dir=(body.position-centre).normalized()+frame*Vector3(rng.randf_range(-.68,.68),rng.randf_range(-.32,.85),rng.randf_range(-.25,.91))
		var speed=rng.randf_range(10.,25.)*clampf(7./maxf(extent,.25),.57,1.24)
		# The explosion mostly separates parts across the flight path. Only the
		# struck assembly receives the surface impulse, preserving tangential speed.
		body.inherited=incoming+spin_in.cross(body.position-centre)
		var kick=dir.normalized()*speed
		var v=body.inherited*INHERIT_SPEED+kick.slide(game.pilot.heading)+kick*.18
		if group==contact.group:
			var normal:Vector3=contact.normal
			v-=normal*minf(0.,v.dot(normal))*(1.+shared_surface.bounce)
			v+=normal*6.
		var angular=frame*Vector3(rng.randf_range(-2.,2.),rng.randf_range(-3.,3.),side*rng.randf_range(.9,3.7))
		if extent>10.:angular*=.48
		body.rate=LAUNCH_RATE
		body.previous=LAUNCH_RATE
		body.initial=v
		body.linear_velocity=v*body.rate
		body.angular_velocity=(angular+spin_in)*body.rate
		debris.append(body)
		if group.name in [&"TurbineL",&"TurbineR"] or (not budget and group.name in [&"WingL",&"Spine",&"Keel"]):
			trail_body(body)
	fracture.arm(self)
	game.ship.hide()
	game.world.glow_intensity=.81
	particles.clear()
	storm(centre,88 if budget else 164,false)
	storm(mark(),53,false)
	cue(BLAST,-1.)
	pulse(.89,.85,.34)

func struck(other,body):
	if not is_instance_valid(other):return
	fracture.hit(other,body)
	if other is RigidBody3D:cross_contacts+=1
	else:contacts+=1
	if age<next_report or body.linear_velocity.length()<1.:return
	var impact_velocity=body.linear_velocity.length()/maxf(body.rate,.05)
	if impact_velocity<7.:return
	if front and other==site:front.strike(body,fire_time,impact_velocity)
	next_report=age+.135
	if sound.size()<15:
		cue(HIT,clampf(-27.+impact_velocity*.12,-24.,-11.))
		sound.back().pitch_scale=rng.randf_range(.64,1.35)
	storm(body.position,12,true)

func integrate_parts(step):
	var centre_sum=Vector3.ZERO
	var weight=0.
	var speed_scale=rate
	drag_clock+=step
	fracture.advance(self)
	for body in debris:
		body.rate=speed_scale
		# Suppress initial self-contacts between interlocking aircraft skins.
		if drag_clock>body.collide_at and body.collision_mask==2:body.collision_mask=6
		var w=clampf(body.mass/400.,.22,1.)
		centre_sum+=body.position*w
		weight+=w
	track=track.lerp(centre_sum/maxf(weight,.01),1.-exp(-14.*step))
	if not lead and age-BURST>1.45:
		var best=-INF
		for body in debris:
			var depth=frame.z.dot(centre-body.position)
			var rank=depth*.76+clampf(body.mass*.018,0.,15.)-absf(frame.x.dot(body.position-centre))*.39
			if String(body.name).begins_with("Fragment_Turbine") and body.generation==0:rank+=1000.
			if rank>best:
				best=rank
				lead=body
		trail_body(lead)
		chase=lead.position
		if contact.gate>=0 and (lead.position-contact.pivot).dot(frame.z)> -5.3:chase_side=1.
		if Profile.isolated:print("TRACK ",lead.name," side=",chase_side," p=",frame.inverse()*(chase-contact.pivot))
	if lead:
		chase=chase.lerp(lead.position,1.-exp(-22.*step))

func burn(t):
	scorch.set_shader_parameter("temperature",.19+.84*exp(-t*.44))
	flare.omni_range=47.
	flare.light_color=Color(1.,.41+.32*exp(-t*9.),.092)
	flare.position=centre+frame.z*6.2+Vector3.UP*1.2
	flare.light_energy=(126.*exp(-t*6.8)+42.*exp(-t*1.24))*(1.+.14*sin(t*48.))
	game.world.glow_intensity=lerpf(.81,old_glow,smoothstep(.16,1.53,t))
	if t>.87 and not secondary:
		secondary=true
		cue(BLAST,-6.)
		sound.back().pitch_scale=.72
		pulse(.46,.61,.18)
		storm(centre+frame.z*5.,125,false)
	sublight.position=centre+frame*Vector3(-focus_dir*5.4,2.4,7.8)
	sublight.light_energy=86.*exp(-absf(t-.93)*8.)
	# A short contact flash overlaps the expanding tank fire. The second burn lifts
	# the plume as the flame front cools, leaving an opaque rolling smoke column.
	var a=fire_time
	var growth=1.-exp(-a*13.)
	var reignite=exp(-absf(t-.94)*6.)
	var radius=2.8+growth*12.8+1.95*sqrt(a)+reignite*1.9
	var origin=centre+frame*Vector3(-focus_dir*reignite*2.1,.4+a*6.8,3.7-minf(11.,a*5.))
	var fire_axes=Vector3(1.24,.85,1.)
	var vent_scale=1.
	if front:
		# A terrain impact sheds momentum along the flight path. The tank
		# fire lifts clear of the impact scar; only its foot stays in the spray.
		var strength:float=[.68,.94,.81][front.region]
		vent_scale=strength
		radius*=lerpf(strength,1.,smoothstep(.34,1.27,a))
		origin=centre+front.forward*(minf(10.,a*7.)*front.power-1.25)
		origin+=Vector3.UP*(.68+a*7.4)+frame.x*(-focus_dir*reignite*1.45)
		fire_axes=Vector3(1.03,1.19 if front.water else .95,1.27)
		flare.light_energy*=strength
		sublight.light_energy*=strength
	draw_volume(blast,origin,fire_axes*radius,a,reignite,1.-smoothstep(2.2,5.4,a))
	if not budget:
		draw_volume(vent,mark()+Vector3.UP*a*5.,Vector3(1.,1.23,1.)*(1.4+growth*5.4)*vent_scale,a*1.6,exp(-t*4.),1.-smoothstep(.08,.36,a))

func prepare_volume(node):
	node.mesh=BoxMesh.new()
	node.mesh.size=Vector3.ONE*2.
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material=ShaderMaterial.new()
	material.shader=FIRE
	material.set_shader_parameter("samples",6 if budget else (14 if Profile.graphics==2 else 10))
	material.set_shader_parameter("flow",FLOW)
	node.material_override=material
	add_child(node)
	node.hide()

func draw_volume(node,origin,axes,clock,ignition,opacity):
	node.visible=opacity>.001
	if not node.visible:return
	node.transform=Transform3D(frame*Basis.from_scale(axes),origin)
	var mat=node.material_override
	mat.set_shader_parameter("life",clock)
	mat.set_shader_parameter("ignition",ignition)
	mat.set_shader_parameter("opacity",opacity)

func storm(at,count,hit):
	for i in count:
		var ray=frame*Vector3(rng.randf_range(-1.,1.),rng.randf_range(-.71,1.),rng.randf_range(-.46,1.))
		if hit:ray+=contact.normal*.55
		if ray.length()<.01:continue
		var v=ray.normalized()*rng.randf_range(8.,38. if hit else 65.)
		if not exploded or not hit:v+=incoming*(.39 if hit else .52)*exp(-fire_time*2.)
		particles.append([at,v,rng.randf_range(.09,.28) if hit else rng.randf_range(.22,1.24),rng.randf_range(.009,.033),fire_time if exploded else 0.])

func sparks(clock):
	streak_mesh.clear_surfaces()
	if particles.is_empty():return
	var first=true
	for shard in particles:
		var t=clock-shard[4]
		var u=t/shard[2]
		if u>=1.:continue
		var tip=shard[0]+shard[1]*((1.-exp(-t*1.33))*.752)+Vector3.DOWN*4.905*t*t
		var tail=tip-(shard[1]*exp(-t*1.33)+Vector3.DOWN*9.81*t)*minf(t,.021)
		var perp=(tip-tail).cross(game.cam.position-tip).normalized()*shard[3]
		if first:
			streak_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			first=false
		for v in [tail,tip+perp,tip-perp]:
			streak_mesh.surface_set_color(Color(1.,.52,.17,(1.-u)*(.15 if v==tail else 1.)))
			streak_mesh.surface_add_vertex(v)
	if not first:streak_mesh.surface_end()
	else:particles.clear()

func cinematography():
	var pan=smoothstep(.01,BURST*.7,age)
	var retreat=smoothstep(BURST*.62,BURST+.28,age)
	var home=game.ship.global_position if front else original.origin
	var linger=maxf(0.,age-BURST)
	var focus=mark()+frame*Vector3(-focus_dir*1.54,0.,.25)
	var zoom=mark()+frame*Vector3(-focus_dir*(6.6-2.33*pan),4.04,9.72)
	var to=focus.lerp(home+Vector3.UP*minf(3.,fire_time*1.53),retreat)
	var eye=zoom.lerp(home+frame*Vector3(focus_dir*(3.+4.6*sin(linger*.63)),6.1+minf(4.,fire_time*1.14),23.8+6.*(1.-exp(-linger*.93))),retreat)
	if exploded:
		var fall=smoothstep(.04,.38,fire_time)
		var follow=track+Vector3.UP*1.1
		to=to.lerp(follow,fall)
		eye+=frame.x*(track-centre).dot(frame.x)*fall*.6
		eye+=Vector3.UP*clampf(track.y-centre.y,-18.,4.)*.21*fall
		eye+=frame.z*(track-centre).dot(frame.z)*.72*fall
		if contact.ground_hit:eye.y=maxf(eye.y,game.valley.ground_y(eye)+2.)
	# Cut through the smoke to a downstream tracking shot of an actual moving assembly.
	var tracking=lead!=null and linger>=1.58
	if tracking:
		var v=clampf((linger-1.58)/2.45,0.,1.)
		var dolly=smoothstep(0.,1.,v)
		to=chase.lerp(track,.08)
		eye=chase+frame*Vector3(focus_dir*(4.2+5.2*dolly),5.75-1.25*dolly,chase_side*(19.-7.*dolly))
		var floor_at_eye=game.valley.ground_y(eye)
		if floor_at_eye>eye.y-1.9:
			eye=chase+frame*Vector3(-focus_dir*5.,6.,chase_side*12.1)
			eye.y=maxf(eye.y,game.valley.ground_y(eye)+2.)
		if contact.gate>=0:
			var clip_distance=(eye-contact.pivot).dot(frame.z)*chase_side
			if clip_distance<9.:eye+=frame.z*chase_side*(9.-clip_distance)
		to.y=maxf(to.y,game.valley.ground_y(to)+.75)
	var tremor=.123*exp(-age*10.)
	if exploded:tremor+=.45*exp(-linger*5.)
	if not Profile.shake:tremor=0.
	eye+=tremor*Vector3(sin(age*87.),cos(age*97.),sin(age*46.))
	var aim=Basis.looking_at((to-eye).normalized(),Vector3.UP)
	game.cam.global_transform=Transform3D(entry.basis.slerp(aim,pan),entry.origin.lerp(eye,pan))
	game.cam.fov=lerpf(61.,46.,smoothstep(1.58,3.64,linger)) if tracking else lerpf(old_fov,lerpf(44.,62.,retreat),pan)

func restore():
	clear_tint()
	game.world.glow_intensity=old_glow
	game.ship.show()
	game.hud.visible=hud_was_visible
	game.ship.global_transform=original
	for trail in game.trails:trail.visible=true
	stop_audio()
	hide()
	hud.hide()
	queue_free()

func stop_audio():
	for p in sound:
		p.stop()
		p.stream=null
	sound.clear()

# A swept strip bounds each wake. UVs encode physical age and radius for the
# volume shader. Keep the latest sample live even during the slow-motion ramp.
const HISTORY_LIMIT=1.86
const SAMPLE_DT=.023
func trail_body(body):
	for carrier in embers:
		if carrier.piece==body:return
	var node=MeshInstance3D.new()
	node.mesh=ArrayMesh.new()
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat=ShaderMaterial.new()
	mat.shader=WAKE
	mat.set_shader_parameter("flow",FLOW)
	var phase=embers.size()*.271
	mat.set_shader_parameter("phase",phase)
	node.material_override=mat
	add_child(node)
	node.hide()
	var motor=String(body.name).begins_with("Fragment_Turbine")
	embers.append({"piece":body,"mesh":node,"history":[],"port":fuel_port(body,motor),
		"motor":motor,"phase":phase,"generation":body.generation,"side":Vector3.ZERO,
		"slip":Vector3.ZERO,"release":0.,"rising":0.})

func fuel_port(body,motor):
	var bounds=AABB()
	for part in body.get_children():
		if part is MeshInstance3D and part.mesh:
			bounds=bounds.merge(part.transform*part.get_aabb())
	# The damaged engine casing rotates with the body, while old smoke stays behind.
	return Vector3(0.,bounds.end.y*.76,bounds.end.z*.64) if motor else bounds.get_center()

func burning_parts():
	for carrier in embers:
		var node=carrier.mesh
		var piece=carrier.piece
		if not is_instance_valid(piece):
			node.hide()
			continue
		var path=carrier.history
		var split=piece.generation!=carrier.generation
		if split:
			carrier.port=fuel_port(piece,carrier.motor)
			carrier.generation=piece.generation
		# When translation no longer dominates the velocity of the damaged port,
		# the fuel pools at the casing and lifts away instead of following its orbit.
		var velocity=piece.linear_velocity/maxf(piece.previous,.05)
		var horizontal=Vector2(velocity.x,velocity.z).length()
		var port=piece.global_basis*carrier.port
		var orbit=piece.angular_velocity.cross(port).length()/maxf(piece.previous,.05)
		var low_speed=1.-smoothstep(6.,19.,horizontal)
		var rolling=smoothstep(.32,.85,orbit/maxf(velocity.length(),1.))
		var target=maxf(low_speed,rolling)
		var dt=fire_time-path[0][0] if not path.is_empty() else .1
		carrier.rising=lerpf(carrier.rising,target,1.-exp(-dt*18.))
		var source=piece.global_position+port.lerp(Vector3.UP*.42,carrier.rising)
		if split and path.size()>1:
			# Preserve the fuel stream's inertia as the fracture changes the local origin.
			var interval=maxf(path[0][0]-path[1][0],.001)
			var expected=path[0][1]+(path[0][1]-path[1][1])*minf(1.,dt/interval)
			carrier.slip=expected-source
			carrier.release=fire_time
		source+=carrier.slip*(1.-smoothstep(0.,.105,fire_time-carrier.release))
		# Accumulate arc length before trimming history. A little buoyancy keeps
		# turbulence rolling through the wake even after the carrier stops.
		var distance=0.
		if not path.is_empty():
			distance=path[0][2]+source.distance_to(path[0][1])+3.8*(fire_time-path[0][0])
		var knot=[fire_time,source,distance,carrier.rising]
		if path.size()>1 and path[0][0]-path[1][0]<(SAMPLE_DT if piece==lead else SAMPLE_DT*2.):
			path[0]=knot
		else:
			path.push_front(knot)
		while path.size()>2 and fire_time-path[-2][0]>HISTORY_LIMIT:path.pop_back()
		if path.size()<3 or fire_time<.035:continue
		var hero=piece==lead
		var phase=carrier.phase*TAU
		var fuel=1.-.69*smoothstep(3.1,7.3,fire_time)
		var power=(1. if hero or carrier.motor else .68)*fuel
		var mat=node.material_override
		mat.set_shader_parameter("life",fire_time)
		mat.set_shader_parameter("oxygen",power*(1.+.13*cos(fire_time*16.+phase)))
		mat.set_shader_parameter("strength",(.99 if hero or carrier.motor else .83)*smoothstep(.035,.15,fire_time))
		var size=1. if hero or carrier.motor else .63
		if hero or fire_time>=carrier.get("refresh",0.):
			sweep(carrier,path,size,phase)
			carrier.refresh=fire_time+.027
		if hero and fire_time>=next_ember and fire_time<5.7:
			next_ember=fire_time+.083
			var speed=piece.linear_velocity/maxf(piece.rate,.05)
			for i in 5:
				var scatter=frame*Vector3(rng.randf_range(-4.,4.),rng.randf_range(-2.,5.),rng.randf_range(-3.,3.))
				particles.append([source,speed*.48+scatter,rng.randf_range(.15,.47),rng.randf_range(.009,.022),fire_time])

# Four cells across each section keep every triangle close to its local tangent.
# The topology is shared across all wakes of the same length.
const COLUMNS=5
var wake_indices={}
func grid_indices(rows):
	if wake_indices.has(rows):return wake_indices[rows]
	var indices=PackedInt32Array()
	indices.resize((rows-1)*(COLUMNS-1)*6)
	var k=0
	for r in rows-1:
		for c in COLUMNS-1:
			var i=r*COLUMNS+c
			indices[k]=i
			indices[k+1]=i+1
			indices[k+2]=i+COLUMNS
			indices[k+3]=i+COLUMNS
			indices[k+4]=i+1
			indices[k+5]=i+COLUMNS+1
			k+=6
	wake_indices[rows]=indices
	return indices

func sweep(carrier,path,size,phase):
	var node=carrier.mesh
	var mesh=node.mesh
	mesh.clear_surfaces()
	var knots=PackedVector3Array()
	var eye=game.cam.global_position
	for sample in path:
		var a=fire_time-sample[0]
		var turn=sample[0]*6.3+phase+a*1.8
		var lift=Vector3.UP*(3.8+1.31*a+.71*cos(turn*.71))
		var drift=frame.x*(.79*sin(turn)+.47)+frame.z*(.92+.53*cos(turn))
		var buoyant=Vector3.UP*(8.1+1.48*a)+drift*.44
		knots.append(sample[1]+(lift+drift).lerp(buoyant,sample[3])*a)
	# Smooth the centreline before deriving tangents, especially after a ricochet.
	var centers=PackedVector3Array()
	var last=knots.size()-1
	for i in last:
		centers.append(knots[i])
		var before=knots[i-1] if i>0 else 2.*knots[i]-knots[i+1]
		var after=knots[i+2] if i+1<last else 2.*knots[i+1]-knots[i]
		centers.append(knots[i].cubic_interpolate(knots[i+1],before,after,.5))
	centers.append(knots[last])
	node.position=centers[0]
	var previous=carrier.side
	var vertices=PackedVector3Array()
	var uv=PackedVector2Array()
	var uv2=PackedVector2Array()
	var colors=PackedColorArray()
	var count=centers.size()*COLUMNS
	vertices.resize(count)
	uv.resize(count)
	uv2.resize(count)
	colors.resize(count)
	for i in centers.size():
		var at=centers[i]
		var k=i>>1
		var rising=path[k][3]
		var a=fire_time-path[k][0]
		var distance=path[k][2]
		if i%2:
			a=lerpf(a,fire_time-path[k+1][0],.5)
			distance=lerpf(distance,path[k+1][2],.5)
			rising=lerpf(rising,path[k+1][3],.5)
		var radius=(.8+1.94*(1.-exp(-a*8.))+1.76*a)*size
		var swell=.15*sin(distance*.53+phase)+.083*cos(distance*.89+phase)
		radius*=1.+swell*smoothstep(.08,.5,a)
		radius*=1.-.32*rising
		var tangent=centers[mini(i+2,centers.size()-1)]-centers[maxi(i-2,0)]
		var view=(eye-at).normalized()
		var side=tangent.cross(view).normalized()
		var lateral=Vector3.UP.cross(view).normalized()
		if lateral.dot(side)<0.:lateral=-lateral
		side=side.lerp(lateral,rising).normalized()
		if side.is_zero_approx():side=game.cam.global_basis.x
		if previous.dot(side)<0.:side=-side
		# Limit the distance swept by the outer edge to the local screen-plane
		# travel. A broad strip turning about a nearly fixed centre folds into a fan.
		if i>0:
			var travel=(at-centers[i-1]).cross(view).length()
			side=(previous+((side-previous)*.56).limit_length(.79*travel/radius)).normalized()
		else:
			side=(previous*.44+side*.56).normalized()
			carrier.side=side
		previous=side
		for c in COLUMNS:
			var j=i*COLUMNS+c
			var across=2.*float(c)/(COLUMNS-1)-1.
			# Interpolate metres directly. Multiplying a signed UV by a changing
			# width in the fragment stage produces diagonal creases across each quad.
			vertices[j]=at-node.position+side*across*radius
			uv[j]=Vector2(across*radius,a)
			uv2[j]=Vector2(radius,distance)
			colors[j]=Color(.5+side.y*across*.5,0.,0.)
	var arrays=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_TEX_UV2]=uv2
	arrays[Mesh.ARRAY_COLOR]=colors
	arrays[Mesh.ARRAY_INDEX]=grid_indices(centers.size())
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	node.show()
