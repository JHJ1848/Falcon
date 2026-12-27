extends RefCounted
## Instance one draw surface per installed machine. The detailed workstation
## source scene remains out of the flight scene and collision inventory.
const Ports=preload("res://fleet/ports.gd")
var anchors:Dictionary={}
var materials:Dictionary={}
var frame:=0
var serial:=0
var sockets:=[]
var last_time:=-10.
var signature:RefCounted

func clear():
	signature=null
	for key in anchors:
		for a in anchors[key]:
			if is_instance_valid(a):a.free()
	anchors.clear()
	materials.clear()
	sockets.clear()
	last_time=-10.

func _mesh(code:String)->Mesh:
	var resource:PackedScene=load("res://fleet/mounted/%s.glb"%code)
	var temporary:=resource.instantiate()
	var obj:MeshInstance3D=temporary.find_child("Payload",true,false)
	var mesh:=obj.mesh
	temporary.free()
	return mesh

func _add(parent:Node3D,id:String,mesh:Mesh,grade:int)->MeshInstance3D:
	var needle:=MeshInstance3D.new()
	needle.name=id
	needle.mesh=mesh
	if not materials.has(id):
		materials[id]=Ports.material(frame,id,grade)
	needle.material_override=materials[id]
	needle.add_to_group(&"propulsion_effects")
	needle.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	needle.visibility_range_end=90. if Profile.low_fx() else 165.
	needle.visibility_range_end_margin=8.
	needle.lod_bias=.52 if Profile.low_fx() else .94
	parent.add_child(needle)
	return needle

static func installed_key(index:int,levels:Array)->int:
	# Buying/upgrading a spare in the store cannot invalidate the aircraft.
	var racks:Dictionary=Profile.depot.racks[index]
	var stamp:=hash([levels,racks])
	for unit in racks.values():
		stamp=hash(Vector2i(stamp,Profile.depot.stock[index].get(unit,0)))
	return stamp

func fit(model:Node3D,index:int,levels:Array,omit:="",inventory=null):
	clear()
	frame=index
	serial=installed_key(index,levels) if inventory==null else -1
	var parts:=Ports.manifest(frame,levels,inventory)
	if parts.is_empty():return
	var rail:=_mesh("rail")
	for entry in parts:
		var key:String=entry.key
		if omit==key:continue
		var item:=_mesh(entry.unit)
		var list:=[]
		anchors[key]=list
		var pair:=Ports.paired(frame,key)
		for s:float in ([1.,-1.] if pair else [1.]):
			var pose:=Ports.pose(frame,key,s)
			var home:Node3D=model
			if Ports.pivot(frame,key):
				var joint:Node3D=model.find_child("WingR" if s>0 else "WingL",true,false)
				if joint:
					home=joint
					pose.origin-=joint.position
			var a:=Node3D.new()
			a.name="Dock_"+key+("_R" if s>0 else "_L")
			a.transform=pose
			a.add_to_group(&"propulsion_effects")
			home.add_child(a)
			list.append(a)
			_add(a,"rail",rail,1)
			var unit:=_add(a,entry.unit,item,entry.level)
			if entry.unit in ["pulse","puffer","ir","survey","core","cryo","computer"]:
				sockets.append([unit,entry.unit])
	if frame==2 and model.is_inside_tree() and omit.is_empty():
		signature=preload("res://fleet/signature.gd").new()
		signature.setup(model,anchors)

func matches(index:int)->bool:
	return index==frame and serial==installed_key(index,Profile.levels[index])

func update(t:float,load_factor:float,steer:float,skill:int,force:=false,speed:=-1.,heat:=0.):
	if materials.is_empty():return
	if not force and t>=last_time and t-last_time<(.055 if Profile.low_fx() else .027):return
	last_time=t
	var boost:=1. if skill==5 else load_factor
	var tilt:=clampf(steer,-1.,1.)
	if signature:signature.update(t,skill,tilt)
	var stretch:=smoothstep(104.,196.,speed) if speed>=0. else load_factor
	var vent:=maxf(load_factor*.41,smoothstep(.19,.86,heat)) if speed>=0. else load_factor
	for name in materials:
		var mat:ShaderMaterial=materials[name]
		var travel:=boost
		match name:
			"thermal","cryo","radiator","bleed":travel=vent
			"morph","wing","film","skin","fin":travel=clampf(stretch+.32*absf(tilt),0.,1.)
			"tail","keel","puffer":travel=maxf(absf(tilt),boost*.44)
			"fusion","radome","ir","radar","survey":travel=1. if skill==4 else stretch
			"intake","cycle":travel=maxf(load_factor,stretch*.7)
			"rail":continue
		mat.set_shader_parameter(&"motion",Vector4(travel,tilt,t,1.))
	for pair in sockets:
		var item:MeshInstance3D=pair[0]
		if pair[1] in ["core","computer","cryo"]:
			item.position.y=-.098+.039*(vent if pair[1]=="cryo" else boost)
		else:
			item.position.y=-.043+.083*boost
