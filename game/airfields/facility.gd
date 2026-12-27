extends Node3D
# World art and collision broad phase share the exact same launch datum.
const Site=preload("res://airfields/site_plan.gd")
const Finish=preload("res://career/aircraft_finish.gd")
const REGIONS=["carrier","land","ground"]
const GEAR:="res://airfields/gear/gear.gd"
var sections:Array[Node3D]=[]
var stands:Array[Transform3D]=[]
var _cold:=0.

func assemble(terrain,region:int,launch_frame:=-1):
	var budget:bool=Profile.low_fx()
	name=Site.BASES[region].replace("/","·")
	for i in ([0] if region==0 else [1,2]):
		var id:String=REGIONS[i]
		var section=load("res://airfields/%s/%s.gd"%[id,id]).new()
		add_child(section)
		if region==0:section.build(budget,launch_frame)
		else:section.build(region,budget)
		sections.append(section)
		if section.has_method("mobile_bodies"):
			terrain.set_meta(&"apron_traffic",section.mobile_bodies())
		for shape in section.solids:
			terrain.structures.append([global_transform*shape[0],shape[1]])
		for spot in section.stands:stands.append(spot)
	# Parked meshes are material-batched bakes, kept separate from the
	# controllable aircraft rig, its collision probes and its camera mask.
	for i in mini(stands.size(),2 if budget else 6):
		var slot:Transform3D=stands[i]
		var frame:int=(region+i)%3
		var parked:Node3D=load("res://airfields/ramp/parked_%d.glb"%frame).instantiate()
		parked.name="Stand_%02d"%(i+1)
		parked.transform=slot.translated_local(Vector3.UP*Site.HEIGHT[frame])
		add_child(parked)
		Finish.apply(parked,frame,[],[4,1,5][region],21+i)
		var legs=load(GEAR).new()
		parked.add_child(legs)
		legs.build_parked(frame)
		for part:GeometryInstance3D in parked.find_children("*","GeometryInstance3D",true,false):
			part.visibility_range_end=415. if budget else 790.
			part.visibility_range_end_margin=38.
			if part.is_in_group("undercarriage") or legs.is_ancestor_of(part):
				part.visibility_range_end=180. if budget else 300.
		var p:=parked.global_transform
		terrain.structures.append([p.translated_local(Vector3(0.,-.25,-1.)),Vector3(3.6,2.1,15.)])
		terrain.structures.append([p.translated_local(Vector3(0.,.05,1.5)),Vector3([15.,13.3,21.][frame],.53,4.9)])
		terrain.structures.append([p.translated_local(Vector3(0.,1.,4.7)),Vector3(4.,1.8,1.9)])

func animate(dt:float,wind:Vector3,thrust:float,at:Vector3):
	_cold+=dt
	# Preserve the radar phase / patrol clock without running distant parts
	# at render frequency once the aircraft is well downrange.
	if at.length_squared()>2000.*2000. and _cold<.35:return
	if at.length_squared()>4200.*4200. and _cold<1.:return
	for section in sections:section.advance(_cold,wind,thrust,at)
	_cold=0.
