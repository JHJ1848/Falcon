extends RefCounted
# Previous and record slots stay separate from the campaign and from each other.
const ROUTE := 1
const SEED := preload("res://career/stages.gd").SORTIES[ROUTE][6]
const LEADS := [.50,1.20,2.00,0.]
const LEAD_ORDER := [3,0,1,2]
var record_slot:=false
var deck_start:=false
var path:String:
	get:return "user://shadow_%d_%s%s_v1.bin"%[SEED,"deck" if deck_start else "air","_best" if record_slot else ""]
const MAX_SECONDS := 180.
const HZ := 20
const MAX_POINTS := 3602
static var tier := 0
static var isolated_traces := {}
var aircraft := 0
var points := PackedVector4Array()
var rotations := PackedVector4Array()
var folds := PackedFloat32Array()
var reheat := PackedByteArray()
var best := 0.
var ranges := PackedFloat32Array()

func sample(p,frame:Basis,stamp:float,final:=false):
	if stamp > MAX_SECONDS or points.size()>=MAX_POINTS:return
	if not final and stamp*HZ+.0001<points.size():return
	if not points.is_empty() and stamp-points[-1].w<.0001:return
	var q:=frame.orthonormalized().get_rotation_quaternion()
	points.append(Vector4(p.actual.x,p.actual.y,p.actual.z,stamp))
	rotations.append(Vector4(q.x,q.y,q.z,q.w))
	folds.append(p.fold)
	reheat.append(roundi(clampf(p.engine.burner,0.,1.)*255.))

func time()->float:
	return 0. if points.is_empty() else points[-1].w

func position(i:int)->Vector3:
	var v:=points[i]
	return Vector3(v.x,v.y,v.z)

func attitude(i:int)->Quaternion:
	var q:=rotations[i]
	return Quaternion(q.x,q.y,q.z,q.w).normalized()

func payload()->Dictionary:
	return {"deck":deck_start,"seed":SEED,"aircraft":aircraft,"points":points,"pose":rotations,"fold":folds,"reheat":reheat,"best":best}

func parse(data,destination:Vector3)->bool:
	if not data is Dictionary or data.get("seed")!=SEED or data.get("deck")!=deck_start:return false
	if not data.get("aircraft") is int or data.aircraft not in [0,1,2]:return false
	if not data.get("points") is PackedVector4Array or not data.get("pose") is PackedVector4Array or not data.get("fold") is PackedFloat32Array:return false
	var count:int=data.points.size()
	var flame=data.get("reheat",PackedByteArray())
	if not flame is PackedByteArray or (flame.size()!=count and not flame.is_empty()):return false
	if count<2 or count>MAX_POINTS or data.pose.size()!=count or data.fold.size()!=count:return false
	if not data.get("best") is float or not is_finite(data.best) or data.best<10. or data.best>MAX_SECONDS:return false
	if data.points[0].w!=0. or data.points[-1].w<data.best-.001 or data.points[-1].w>MAX_SECONDS:return false
	if record_slot and absf(data.points[-1].w-data.best)>.001:return false
	if deck_start:
		if data.points[0].z<=10. or data.points[0].z>4000.:return false
	elif absf(data.points[0].z)>10.:return false
	var before:=Vector3.ZERO
	var bins:=PackedFloat32Array()
	var nearest:=-INF
	for i in count:
		var v:Vector4=data.points[i]
		var q:Vector4=data.pose[i]
		if i<count-1 and absf(v.w-float(i)/HZ)>.001:return false
		if not v.is_finite() or not q.is_finite() or absf(q.length_squared()-1.)>.002:return false
		if not is_finite(data.fold[i]) or data.fold[i]<0. or data.fold[i]>1.:return false
		var at:=Vector3(v.x,v.y,v.z)
		if i>0:
			var dt:float=v.w-data.points[i-1].w
			if dt<=0. or dt>.051 or at.distance_to(before)>dt*460.+.1:return false
		before=at
		nearest=maxf(nearest,-at.distance_to(destination))
		bins.append(nearest)
	if before.distance_to(destination)>preload("res://course.gd").FINISH_RADIUS+.1:return false
	points=data.points
	rotations=data.pose
	folds=data.fold
	reheat=flame
	aircraft=data.aircraft
	best=data.best
	ranges=bins
	return true

# First passage through the same remaining distance; backing up cannot earn time.
func split(at:Vector3,destination:Vector3)->float:
	var key:=-at.distance_to(destination)
	var i:=ranges.bsearch(key)
	if i<=0:return 0.
	if i>=points.size():return time()
	return lerpf(points[i-1].w,points[i].w,inverse_lerp(ranges[i-1],ranges[i],key))

static func _read(filename:String):
	var f:=FileAccess.open(filename,FileAccess.READ)
	if not f or f.get_length()<8 or f.get_length()>160000:return null
	return f.get_var(false)

func restore(destination:Vector3)->bool:
	if Profile.isolated:return parse(isolated_traces.get(path),destination)
	for item in [path,path+".bak"]:
		if FileAccess.file_exists(item) and parse(_read(item),destination):return true
	return false

func store(destination:Vector3)->bool:
	if not parse(payload(),destination):return false
	if Profile.isolated:
		isolated_traces[path]=payload()
		return true
	var tmp:=path+".tmp"
	var f:=FileAccess.open(tmp,FileAccess.WRITE)
	if not f:return false
	f.store_var(payload(),false)
	f.close()
	if not parse(_read(tmp),destination):return false
	var folder:=DirAccess.open("user://")
	if not folder:return false
	var name:=path.get_file()
	var backup:=name+".bak"
	if folder.file_exists(name):
		# Rotate only a readable primary. Keep an existing good fallback on I/O failure.
		var previous=get_script().new()
		previous.deck_start=deck_start
		previous.record_slot=record_slot
		if previous.parse(_read(path),destination):
			if folder.file_exists(backup) and folder.remove(backup)!=OK:return false
			if folder.rename(name,backup)!=OK:return false
		elif folder.rename(name,name+".damaged-"+str(Time.get_ticks_usec()))!=OK:return false
	if folder.rename(tmp.get_file(),name)==OK:return true
	if folder.file_exists(backup):folder.rename(backup,name)
	return false
