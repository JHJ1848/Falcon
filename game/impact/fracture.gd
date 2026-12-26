extends RefCounted
# Geometry and convex shapes come from tools/fracture_bake.gd. No mesh reads or hull
# construction on impact. Each source may split once, with at most one split per frame.
const Piece=preload("res://impact/fragment.gd")
const PARTS=preload("res://impact/fractures.res")
const MAX_EVENTS=9
const MAX_BODIES=46
var primary_count=0
var events=0
var impacts=0
var shards=0
var source_faces=0
var shard_faces=0
var rng=RandomNumberGenerator.new()
var pending={}
var clock=0.
var follow_at=0.
var follow_age=0.
var isolated=false
var next_at=0.

func arm(fx):
	primary_count=fx.debris.size()
	isolated=fx.get_node("/root/Profile").isolated
	if isolated:rng.seed=fx.rng.seed+107
	else:rng.randomize()
	var model=PARTS.get_meta("fleet")[fx.game.airframe]
	var others=[]
	for body in fx.debris:
		var name_tag=String(body.name).trim_prefix("Fragment_")
		var spec=model.get("SM_"+name_tag)
		if spec==null:continue
		var engine=name_tag.begins_with("Turbine")
		var due=INF
		var earliest=.24
		if engine:
			# Either turbine may become the camera target. Keep both intact until selection.
			earliest=1.56
		elif name_tag==String(fx.contact.group.name):due=rng.randf_range(.21,.36)
		elif name_tag.begins_with("Wing"):
			earliest=.58
			due=rng.randf_range(.72,1.05)
		elif name_tag in ["Spine","Keel"]:
			earliest=.96
			due=rng.randf_range(1.12,1.60)
		else:others.append(body)
		pending[body]={"data":spec,"due":due,"earliest":earliest,"hit_at":INF,"engine":engine}
	for i in mini(2,others.size()):
		var body=others.pop_at(rng.randi_range(0,others.size()-1))
		pending[body].due=rng.randf_range(.75,1.76)

func hit(other,body):
	# Signals arrive while the physics server is flushing contacts. Record the impact
	# here and replace shapes only in the next regular simulation update.
	if not pending.has(body) or clock>3.5:return
	var job=pending[body]
	if job.hit_at<INF:return
	var relative=body.linear_velocity/body.previous
	if other is Piece:
		# Interlocking skins can still graze each other during the initial separation.
		if clock<.64:return
		relative-=other.linear_velocity/other.previous
	if relative.length()<rng.randf_range(16.,27.):return
	job.hit_at=maxf(job.earliest,clock+rng.randf_range(.04,.19))

func advance(fx):
	clock=fx.age-fx.BURST
	if pending.is_empty() or clock<next_at:return
	if events>=MAX_EVENTS or clock>3.75:
		pending.clear()
		return
	if fx.lead and pending.has(fx.lead) and follow_at==0.:
		# The tracking cut is 1.58 s after rupture. Give it at least 0.76 s to
		# establish the full assembly. Higher speed shortens the remaining delay.
		var speed=fx.lead.linear_velocity.length()/fx.lead.previous
		follow_at=2.70-.23*smoothstep(30.,135.,speed)+rng.randf_range(-.075,.075)
		var hero=pending[fx.lead]
		hero.due=follow_at
		hero.earliest=2.34
		# Earlier impacts belong to the main burst. Only a fresh impact in the
		# tracking shot can interrupt the planned breakup.
		hero.hit_at=INF
	# Reserve an event for the tracking shot and for each scheduled assembly.
	# A cluster of early contacts must not consume the entire fracture budget.
	var reserved=1 if not fx.lead else 0
	for job in pending.values():
		if job.due<INF:reserved+=1
	var best=null
	var due=INF
	for body in pending:
		var job=pending[body]
		if job.engine and not fx.lead:continue
		if job.due==INF and events+reserved>=MAX_EVENTS:continue
		var when=minf(job.due,job.hit_at)
		if when<due:
			due=when
			best=body
	if best==null or due>clock:return
	var job=pending[best]
	pending.erase(best)
	if split(fx,best,job.data):
		events+=1
		# Count only a new breakup or one that actually beat the scheduled time.
		var by_hit=clock<job.due
		if by_hit:impacts+=1
		if best==fx.lead:follow_age=fx.age
		if isolated:print("TEAR ",best.name," age=",fx.age," impact=",by_hit," tracked=",best==fx.lead)
		next_at=clock+.065

func collect(body,spec):
	var cuts=[]
	var main_name="SM_"+String(body.name).trim_prefix("Fragment_")
	for visual in body.get_children():
		if not visual is MeshInstance3D:continue
		if String(visual.name)==main_name:
			for piece in spec:
				var materials=[]
				for s in piece.surfaces:materials.append(visual.get_active_material(s))
				cuts.append({"mesh":piece.mesh,"shape":piece.hull,"pose":visual.transform,"materials":materials})
		else:
			# Aircraft control surfaces retain their live deflection and original hull.
			var hull=null
			for node in body.get_children():
				if node is CollisionShape3D and node.transform.is_equal_approx(visual.transform):
					hull=node.shape
					break
			if not hull:return []
			var materials=[]
			for s in visual.mesh.get_surface_count():materials.append(visual.get_active_material(s))
			cuts.append({"mesh":visual.mesh,"shape":hull,"pose":visual.transform,"materials":materials})
	return cuts

func split(fx,body,spec):
	var pieces=collect(body,spec)
	# Keep space for the two new rigid bodies from the three-way turbine split.
	var limit=MAX_BODIES-2 if follow_age==0. and body!=fx.lead else MAX_BODIES
	if pieces.size()<spec.size() or fx.debris.size()+pieces.size()-1>limit:return false
	var origin=body.transform
	var velocity=body.linear_velocity/body.previous
	var spin=body.angular_velocity/body.previous
	var mass=body.mass
	var drag=body.resistance
	var total=0.
	var impulse=Vector3.ZERO
	var source=String(body.name)
	for part in pieces:
		var bounds=part.pose*part.mesh.get_aabb()
		var size=bounds.size
		part.size=size
		part.offset=bounds.get_center()
		# Surface-area weights keep thin wing skins from becoming massless.
		part.weight=maxf(.035,size.x*size.y+size.y*size.z+size.z*size.x)
		total+=part.weight
		var radial=origin.basis*part.offset.normalized()
		var skew=Vector3(rng.randf_range(-1.,1.),rng.randf_range(-1.,1.),rng.randf_range(-1.,1.))
		part.kick=(radial+.73*skew).normalized()*rng.randf_range(5.,14.)
		impulse+=part.weight*part.kick
	pieces.sort_custom(func(a,b):return a.weight>b.weight)
	# Reuse the tracked rigid body for the largest chunk. Remove the intact assembly
	# and every old collider together so neither trails nor camera references go stale.
	for node in body.get_children():
		if node is CollisionShape3D or node is MeshInstance3D:node.free()
	for i in pieces.size():
		var part=pieces[i]
		var shard=body if i==0 else Piece.new()
		if i>0:
			shard.name=source+"_Shard"+str(i)
			shard.custom_integrator=true
			shard.continuous_cd=true
			shard.physics_material_override=fx.shared_surface
			shard.collision_layer=4
			shard.contact_monitor=true
			shard.max_contacts_reported=4
			shard.body_entered.connect(fx.struck.bind(shard))
			shard.rate=body.rate
			shard.previous=body.previous
		shard.generation=1
		shard.source_tag=source
		shard.collision_mask=2
		shard.collide_at=fx.drag_clock+.048
		shard.transform=origin.translated_local(part.offset)
		shard.mass=mass*part.weight/total
		shard.resistance=drag*clampf(sqrt(total/part.weight),1.12,2.3)
		shard.center_of_mass_mode=RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
		shard.center_of_mass=Vector3.ZERO
		var sq=part.size*part.size
		shard.inertia=(shard.mass/12.)*Vector3(sq.y+sq.z,sq.x+sq.z,sq.x+sq.y).max(Vector3.ONE*.04)
		var visual=MeshInstance3D.new()
		visual.mesh=part.mesh
		visual.material_overlay=fx.scorch
		for s in part.materials.size():visual.set_surface_override_material(s,part.materials[s])
		visual.transform=part.pose.translated(-part.offset)
		shard.add_child(visual)
		var collider=CollisionShape3D.new()
		collider.shape=part.shape
		collider.transform=visual.transform
		shard.add_child(collider)
		if i>0:
			fx.add_child(shard)
			fx.debris.append(shard)
		shard.inherited=velocity+spin.cross(origin.basis*part.offset)
		# Subtract the mass-weighted mean so the secondary blast carries no net impulse.
		shard.initial=shard.inherited+part.kick-impulse/total
		shard.linear_velocity=shard.initial*shard.previous
		var tumble=Vector3(rng.randf_range(-3.,3.),rng.randf_range(-3.,3.),rng.randf_range(-3.,3.))
		shard.angular_velocity=(spin+tumble)*shard.previous
		shard.sleeping=false
	shards+=pieces.size()
	source_faces+=spec[0].source_faces
	for piece in spec:shard_faces+=piece.faces
	fx.storm(origin.origin,9,false)
	return true
