extends "res://career/run.gd"

const RANGE:=185.
var marks:Array[Dictionary]=[]
var target:=-1
var surveyed:=0
var paid:=0
var traveled:=0.
var highest:=0.
var top_speed:=0.
var warning_ground:=false
var first_visit:=false
var last_ping:=-99.
var _next_read:=0.

func begin(spec:Dictionary, game, _perk:String):
	stage=spec
	var p=game.pilot
	previous=p.actual
	previous_t=0.
	highest=p.actual.y
	top_speed=p.speed
	paid=0
	traveled=0.
	notice_age=99.
	last_ping=-99.
	_next_read=0.
	marks.clear()
	var near:Dictionary={}
	var bridge:Dictionary={}
	var nearest:=INF
	for item in game.valley.landmarks:
		if item.title.ends_with("桥"):
			bridge=item.duplicate()
			continue
		var separation:float=absf(-item.pos.z-1460.)
		if separation<nearest and -item.pos.z>730. and -item.pos.z<3290.:
			nearest=separation
			near=item.duplicate()
	if near.is_empty():
		near={"title":["航道入口","石床台地","雪川源流"][spec.region],"pos":Course.center(1410.)}
	near.pos+=Vector3.UP*31.
	marks.append(near)
	if bridge.is_empty():bridge={"title":"峡口","pos":Course.center(4110.)}
	marks.append(bridge)
	# The last viewpoint lies off the racing line. Pick a genuine local
	# summit from the resident height mesh instead of an arbitrary sky dot.
	var landmark:=Vector3(0.,-INF,0.)
	var side:float=1. if spec.weather==1 else -1.
	for i in range(6010,7970,44):
		for x in range(740,1590,36):
			var at:=Vector3(Course.axis(i)+x*side,0.,-float(i))
			at.y=game.valley.ground_y(at)
			if at.y>landmark.y and at.y<1310.:landmark=at
	if not is_finite(landmark.y):
		landmark=Course.center(7040.)+Vector3(side*620.,0.,0.)
		landmark.y=game.valley.ground_y(landmark)
	marks.append({"title":["迎风山脊","赤岩台顶","白夜雪峰"][spec.region],"pos":landmark+Vector3.UP*80.})
	surveyed=int(Profile.survey[spec.region])
	target=-1
	next_mark()
	if surveyed==7:target=-1

func next_mark(force:=false):
	if force:
		target=posmod(target+1,marks.size())
		return
	for k in range(1,marks.size()+1):
		var i:=posmod(target+k,marks.size())
		if not (surveyed & (1<<i)):
			target=i
			return
	target=-1

func count_marks()->int:
	return (surveyed&1)+((surveyed>>1)&1)+((surveyed>>2)&1)

func advance(p,terrain):
	var dt:float=p.clock-previous_t
	notice_age+=dt
	traveled+=previous.distance_to(p.actual)
	top_speed=maxf(top_speed,p.speed)
	highest=maxf(highest,p.actual.y)
	low=p.actual.y-terrain.ground_y(p.actual)<10.
	if low:skim+=previous.distance_to(p.actual)
	previous=p.actual
	previous_t=p.clock
	if p.clock>=_next_read:
		_next_read=p.clock+.075
		warning_ground=false
		for ahead in [.35,.95,1.55]:
			var at:Vector3=p.actual+p.heading*p.speed*ahead
			if at.y<terrain.ground_y(at)+13.:warning_ground=true
	if p.failed or Profile.operation>=0:return
	for i in marks.size():
		if (surveyed & (1<<i))!=0:continue
		var location:Vector3=marks[i].pos
		if location.distance_squared_to(p.actual)<RANGE*RANGE:
			var reward:int=Profile.visit(stage.region,i)
			if reward<=0:continue
			paid+=reward
			surveyed|=1<<i
			last_ping=p.clock
			announce("发现"+marks[i].title+"    + %d CR"%reward)
			if i==target:next_mark()
			break
