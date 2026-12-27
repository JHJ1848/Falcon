extends RefCounted
const Course=preload("res://course.gd")
const HULLS=preload("res://impact/hulls.res")
var assemblies=[]
var group:Node3D
var point:Vector3
var name=""
var axis=Basis.IDENTITY
var normal=Vector3.UP
var side=1.
var gate=-1
var pivot:Vector3
var gap:float
var top:float
var ground_hit=false
var wing_hit=""
var touched_root:Node3D
var best=-INF

func bind(game):
	var hulls=HULLS.get_meta("aircraft")
	for root in game.ship.get_children():
		if root.is_in_group("undercarriage") or root.is_in_group("propulsion_effects"):continue
		if not (root is Node3D) or not root.visible or root is Light3D or root is MeshInstance3D:continue
		var shapes=hulls[3 if root in game.outlets else game.airframe]
		for mesh in root.find_children("*","MeshInstance3D",true,false):
			if not mesh.is_visible_in_tree() or not mesh.mesh:continue
			var shape=shapes.get(String(mesh.name))
			if shape:
				assemblies.append([root,mesh,shape,shape.points])
			else:push_error("Missing collision hull: "+mesh.name)

# Detect leading-edge contact in front of the scoring plane at the current model pose.
func near_portal(p)->bool:
	for d in Course.GATES:
		if absf(d-p.d)<100.:return true
	return false

func touches_portal(p)->bool:
	if p.navigating:
		for i in Course.GATES.size():
			if absf(Course.GATES[i]-p.d)<100. and _touches_gate(p,i):return true
		return false
	return _touches_gate(p,p.passed)

func _touches_gate(p,next:int)->bool:
	if next>=Course.GATES.size():return false
	var d=Course.GATES[next]
	var classic=Course.stage.is_empty()
	if not p.navigating and (d-p.d>28. or (classic and d<p.d)):return false
	var local=Transform3D(Course.gate_axis(next),Course.gate_center(next)).affine_inverse()
	var w=Course.gate_width(next,p.frame_id)
	var height=Course.gate_height(next)
	for info in assemblies:
		var tr=local*info[1].global_transform
		var bounds=tr*info[1].get_aabb()
		if bounds.position.z>(4.35 if classic else 1.) or (p.navigating and bounds.end.z< -4.35):continue
		if bounds.position.x>-w and bounds.end.x<w and bounds.end.y<height and (classic or bounds.position.y> -height):continue
		for v in info[3]:
			var q=tr*v
			if classic:
				# Only the pillars and overhead span are solid. The timing plane
				# itself is open, including when approaching from the far side.
				var pillar:bool=absf(q.x)>=w and absf(q.x)<=w+11.68 and q.y>=-height-21. and q.y<=height+2. and absf(q.z)<=4.31
				var bridge:bool=absf(q.x)<=77. and q.y>=height and q.y<=height+3.9 and absf(q.z)<=3.27
				if pillar or bridge:
					touched_root=info[0]
					p.hit_gate=next
					return true
			elif absf(q.z)<=1.:
				# Career portals have a bottom beam, and open air beyond
				# the posts. Flying around a gate is a miss at the plane.
				var post=absf(q.x)>=w and absf(q.x)<=w+Course.POST_WIDTH and q.y<=height+Course.POST_TOP
				var beam=absf(q.y)>=height and absf(q.y)<=height+Course.BEAM_HEIGHT and absf(q.x)<=w
				if post or beam:
					touched_root=info[0]
					p.hit_gate=next
					return true
	return false

# Cheap terrain probes at flight-step frequency. The gate test remains the pilot's authority.
func touches_terrain(p,terrain)->bool:
	if Course.stage.is_empty() and not p.navigating:
		if p.d<366. or p.actual.y>36.:return false
	elif p.actual.y-terrain.ground_y(p.actual)>14.:
		return false
	var basis=Basis.looking_at(p.heading,Vector3.UP)*Basis(Vector3.BACK,-p.bank)*Basis(Vector3.RIGHT,p.alpha)
	var span=[7.82,6.72,10.71][p.frame_id]
	var sweep=p.fold*.579 if p.frame_id==0 else 0.
	for s in [-1,1]:
		var tip=p.actual+basis*Vector3(s*2.67,0.,.68)+basis*Basis(Vector3.UP,-s*sweep)*Vector3(s*(span-2.67),.06,3.83 if p.frame_id!=2 else 2.59)
		if tip.y<=terrain.ground_y(tip)+.12:
			wing_hit="WingL" if s<0 else "WingR"
			return true
	var nose=p.actual+basis*Vector3(0.,-.05,-7.6)
	return nose.y<=terrain.ground_y(nose)+.14 or p.actual.y<=terrain.ground_y(p.actual)+.85

func resolve(game):
	var p=game.pilot
	gate=p.hit_gate
	ground_hit=gate<0 and (p.navigating or not Course.stage.is_empty() or wing_hit!="" or absf(p.pos.x)<=22.)
	axis=Basis.looking_at(p.heading,Vector3.UP)
	pivot=p.actual
	if gate>=0:
		pivot=Course.gate_center(gate)
		axis=Course.gate_axis(gate)
		gap=Course.gate_width(gate,p.frame_id)
		top=Course.gate_height(gate)
		normal=axis.z
	var local=Transform3D(axis,pivot).affine_inverse()
	var offset=local*game.ship.global_position
	var outside=signf(p.pos.x)
	# Resolve against the actual deformed assemblies once, not a hard-coded wing marker.
	for info in assemblies:
		var root=info[0]
		if touched_root and root!=touched_root:continue
		if wing_hit!="" and root.name!=wing_hit:continue
		var tr=local*info[1].global_transform
		for v in info[3]:
			var q=tr*v
			var score:float
			if gate>=0:
				var edge=maxf(absf(q.x)-gap,absf(q.y)-top)
				var face=_gate_face(q)
				score=face-q.z+minf(edge,0.)*90.
			elif ground_hit:
				var pos=pivot+axis*q
				score=game.valley.ground_y(pos)-pos.y
			else:score=q.x*outside
			if score>best:
				best=score
				group=root
				point=pivot+axis*q
	if not is_instance_valid(group):
		group=game.ship.find_child("WingL" if p.pos.x<0. else "WingR",true,false)
		point=group.global_position
	if gate>=0:
		var q=local*point
		var shift=clampf(_gate_face(q)-q.z,-5.,18.)
		var correction=axis.z*shift
		game.ship.global_position+=correction
		point+=correction
	elif ground_hit:
		var at=point
		var alt=game.valley.ground_y(at)
		normal=Vector3(alt-game.valley.ground_y(at+Vector3.RIGHT),1.,alt-game.valley.ground_y(at+Vector3.BACK)).normalized()
		var correct=normal*clampf((alt-at.y)*normal.y,-.24,1.1)
		point+=correct
		game.ship.global_position+=correct
	else:
		normal=-outside*axis.x
	side=-1. if (local*point).x<offset.x else 1.
	var id=String(group.name)
	var prefix="左" if side<0. else "右"
	name="机身"
	if id.begins_with("Wing"):name=prefix+"主翼"
	elif id.begins_with("Rudder"):name=prefix+("尾翼" if p.frame_id!=2 else "舵面")
	elif id.begins_with("Radome") or id.begins_with("Keel"):name="机头" if game.ship.to_local(point).z< -3. else "机腹"
	elif id.begins_with("Canopy"):name="驾驶舱"
	elif id.begins_with("Cowling") or id.begins_with("Turbine"):name=prefix+"发动机"
	elif id.begins_with("Intake"):name=prefix+"进气道"


func _gate_face(q:Vector3)->float:
	if not Course.stage.is_empty():return 1.
	return 4.33 if absf(q.x)-gap>absf(q.y)-top else 3.29
