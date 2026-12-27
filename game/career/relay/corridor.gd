extends RefCounted
## Parallel refuelling lanes. The entrance is offset from the racing line.
## A single per-leg cursor makes backtracking and rewind fuel-neutral.
const C=preload("res://course.gd")
const TINT=Color("62ffbc")
const SPAN:=146.
var starts:=PackedFloat32Array()
var sides:=PackedFloat32Array()
var index:=0
var radius:=4.6
var fuelled:=0
var recovery:=0.
var centered:=0.
var status:=0
var offset:=0.
var assisted:=false
var sight:=1650.

func link(margin:float):
	assisted=margin>0.
	radius+=margin
	if assisted:sight=2600.

func plan(p,stage:Dictionary):
	radius*=1.+p.kit.get("rescue",0.)*.01
	var slots:=maxi(1,floori(stage.length/7300.))
	var interval:float=C.GATES[0]
	var rng:=RandomNumberGenerator.new()
	rng.seed=stage.seed+7919
	for i in slots:
		var part:float=(i+rng.randf_range(.45,.75))/slots
		var gap:int=clampi(roundi(part*stage.length/interval-.5),1,C.GATES.size()-2)
		starts.append((gap+.29)*interval)
		sides.append(1. if rng.randi_range(0,1) else -1.)

func center(m:float)->Vector3:
	return C.guide(m)+Vector3(sides[index]*6.55,1.9,0.)

func remaining(m:float)->float:
	return starts[index]-m if index<starts.size() else INF

func advance(p,drive):
	var away:=remaining(p.d)
	if away>0.:return
	var advance_m:float=minf(SPAN,-away)
	var stop:float=starts[index]+SPAN
	if advance_m>offset:
		var delta:=advance_m-offset
		offset=advance_m
		var error:=center(minf(stop,p.d)).distance_to(p.actual)
		status=1 if error>radius else (2 if p.burn_command and not assisted else 3)
		if status==3:
			recovery+=delta
			if error<radius*.51:centered+=delta
	if p.d<stop:return
	if recovery>=SPAN*.66:
		var accurate:=centered>=SPAN*.72
		var amount:float=p.endurance.refuel(p,.29 if accurate else .21)
		fuelled+=1
		drive.announce(("精准对接" if accurate else "空中补给")+"    +%.0f kg"%amount,TINT,1.5,"link")
	elif recovery>0. or status==2:
		drive.announce("对接脱离    /    保持在绿环内" if assisted else "对接脱离    /    收油并保持在绿环内",Color("ffb571"),1.65)
	index+=1
	status=0
	offset=0.
	recovery=0.
	centered=0.

func draw(h,p,cam:Camera3D):
	var away:=remaining(p.d)
	if away>sight:return
	var start:float=starts[index]
	var marker:=center(maxf(start,minf(start+SPAN,p.d+64.)))
	if cam.is_position_behind(marker):return
	var pixel:=cam.unproject_position(marker)
	if not Rect2(Vector2(32.,38.),h.size-Vector2(64.,82.)).has_point(pixel):return
	var width:=clampf(4900./maxf(45.,p.actual.distance_to(marker)),15.,58.)
	var tint:Color=h.AMBER if status in [1,2] else TINT
	for i in 4:
		var a:=PI*.5*i
		h.draw_arc(pixel,width,a-.34,a+.34,9,Color("061823bb"),4.5,true)
		h.draw_arc(pixel,width,a-.34,a+.34,9,tint,2.25,true)
	var label:=("右" if sides[index]>0. else "左")+"   加油航道   %d m"%roundi(away)
	if away<410.:label="可加力   ·   保持绿环" if assisted else "收加力   ·   保持绿环"
	if away<=0.:label=["进入对接","偏离","关闭加力","输油   %d%%"%roundi(minf(1.,recovery/(SPAN*.66))*100.)][status]
	h.readout_text(pixel+Vector2(-111.,width+23.),222.,label,15,tint,h.bold,HORIZONTAL_ALIGNMENT_CENTER)
