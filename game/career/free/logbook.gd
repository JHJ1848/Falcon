extends "res://career/run.gd"

const RANGE:=185.
const SOFT_HEIGHT:=preload("res://career/free/pilot.gd").CEILING
const HALF_WIDTH:=2910.
const NORTH:=9790.
const SOUTH:=-910.
var marks:Array[Dictionary]=[]
var target:=-1
var surveyed:=0
var paid:=0
var traveled:=0.
var highest:=0.
var top_speed:=0.
var margin:=INF
var returning:=false
var warning_ground:=false
var first_visit:=false
var last_ping:=-99.
var _return_side:=1.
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
	returning=false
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

func steer(p,cmd:Vector4)->Vector4:
	var pos:Vector3=p.actual
	margin=minf(HALF_WIDTH-absf(pos.x),minf(NORTH-p.d,p.d-SOUTH))
	# The fastest jet needs room to shed speed before the roll takes effect.
	# Leave the ordinary cruise envelope unchanged.
	var reserve:=maxf(0.,p.speed-160.)*3.2
	var out_x:bool=absf(pos.x)>HALF_WIDTH-735.-reserve and p.heading.x*pos.x>0.
	var out_z:bool=(p.d>NORTH-785.-reserve and p.heading.z<0.) or (p.d<SOUTH+785.+reserve and p.heading.z>0.)
	if not returning and (out_x or out_z):
		var to_center:=Vector2(-pos.x,4450.-p.d)
		var diff:float=wrapf(atan2(to_center.x,to_center.y)-p.yaw,-PI,PI)
		_return_side=signf(diff) if absf(diff)>.05 else 1.
		if absf(diff)>2.96 and absf(p.bank)>.35:_return_side=signf(p.bank)
		returning=true
	if returning:
		# Manual trim and the level-flight switch must not take back the
		# flight controls mid-turn, even while the player holds an input.
		p.boundary_turn=true
		p.autolevel=false
		p.throttle_trim=-1.
		var towards:=Vector2(-pos.x,4450.-p.d)
		var angle:float=wrapf(atan2(towards.x,towards.y)-p.yaw,-PI,PI)
		if absf(angle)<.29 and not out_x and not out_z:
			returning=false
			p.boundary_turn=false
			return Vector4.ZERO
		if absf(angle)<1.92:_return_side=signf(angle)
		var gain:=clampf(1.21*absf(angle),.36,1.)
		# Do not direct a high aircraft down into a mountain to regain the valley.
		var climb:float=.65 if warning_ground else clampf((330.-pos.y)/460.,0.,.25)
		return Vector4(_return_side*gain,climb,0.,0.)
	if pos.y>SOFT_HEIGHT-250.:
		var reduction:=smoothstep(SOFT_HEIGHT-250.,SOFT_HEIGHT,pos.y)
		cmd.y=minf(cmd.y,1.-1.3*reduction)
	return cmd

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
	if p.failed:return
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
