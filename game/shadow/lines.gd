extends RefCounted
# Two optional sea-level sprints between the original gates. Only the
# director samples the fork. Manual pilots still earn it via the same two
# physical crossings, regardless of the route that is drawn on the HUD.
const Course=preload("res://course.gd")
const TITLES:=["桥下掠海","风场切线"]
const HALF:=52.
const HEIGHT:=11.5
const WIDTH:=16.
const OFFER:=1250.
const COMMIT:=565.
var stations:=PackedFloat32Array()
var index:=0
var selected:=false
var wins:=0
var mask:=0
var _entered:=false
var _previous:=Vector3.ZERO
var _fade_end:=0.
var _side:=0.

func setup(p,valley):
	var span:float=valley.bridges[0] if not valley.bridges.is_empty() else (Course.GATES[1]+Course.GATES[2])*.5
	stations.append(clampf(span,Course.GATES[1]+310.,Course.GATES[2]-310.))
	stations.append((Course.GATES[3]+Course.GATES[4])*.5)
	_previous=p.actual
	p.computer.alternate_guide=guide

func distance(p)->float:
	return stations[index]-p.d if index<stations.size() else INF

func available(p)->bool:
	return distance(p)<OFFER and distance(p)>COMMIT and p.computer.enabled

func toggle(p):
	if not available(p):return
	selected=not selected
	_side=1. if index==0 else -1.
	_fade_end=stations[index]

func target(d:float,side:float)->Vector3:
	var base:=Course.guide(d)
	return Vector3(base.x+side*17.,HEIGHT,-d)

func guide(d:float)->Vector3:
	var normal:=Course.guide(d)
	if _fade_end<=0. or not selected:return normal
	var from_mid:=absf(_fade_end-d)
	var weight:=1.-smoothstep(40.,308.,from_mid)
	var aim:=normal.lerp(target(d,_side),weight)
	# Ease down before the preceding gate. A symmetric, late dive caused the
	# ground warning to sound during a nominal assisted approach.
	if d<_fade_end:
		aim.y=lerpf(14.,normal.y,smoothstep(0.,450.,from_mid))
	else:
		aim.y=lerpf(normal.y,14.,weight)
	return aim

func _inside(at:Vector3)->bool:
	var center:=target(-at.z,1. if index==0 else -1.)
	return absf(at.x-center.x)<=WIDTH and at.y>=5. and at.y<=16.

func advance(p,pace)->bool:
	var before:=_previous
	_previous=p.actual
	if index>=stations.size():return false
	if not p.computer.enabled:selected=false
	var station:=stations[index]
	if p.d>station+312.:
		selected=false
		_entered=false
		index+=1
		return false
	if p.d<=-before.z:
		if _entered:_entered=false
		return false
	var first:=station-HALF
	var last:=station+HALF
	if -before.z<first and p.d>=first:
		_entered=_inside(before.lerp(p.actual,(first+before.z)/(p.d+before.z)))
	if not _entered:return false
	if not _inside(p.actual) or p.speed<110.:
		_entered=false
		return false
	if p.d<last:return false
	_entered=false
	if mask&(1<<index):return false
	mask|=1<<index
	wins+=1
	p.add_energy(.24)
	if not pace.venting:
		pace.charge=minf(1.,pace.charge+.35)
		pace.reserve=minf(3.6,pace.reserve+1.8)
	return true
