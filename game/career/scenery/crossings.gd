extends RefCounted
# A bridge is a world landmark, separate from the blue timing gates.
# The full keyboard envelope is clear under the span even at maximum climb.
const C=preload("res://course.gd")
var b
var valley
var structure:Material
var rebar:Material
var pier:Material
var deck:Material
var cables:Material
var size:float
var elevation:float
var center:Vector3

func build(batch):
	b=batch
	valley=b.terrain
	b.shift=Transform3D.IDENTITY
	if valley.region==1:_markers()
	var slot:int=[-1,2,4,2,-1,4,-1,3,5][C.stage.rank]
	if C.stage.relay:
		var section:=1+posmod(C.stage.seed,mini(6,C.GATES.size()-2))
		while section<C.GATES.size()-1:
			_crossing(section,false)
			section+=7+posmod(section+C.stage.seed,4)
		return
	var free:bool=C.stage.get("free",false)
	if free:slot=4
	if slot<0:return
	_crossing(slot,free)

func _crossing(slot:int,free:bool):
	var interval:float=891. if free else C.GATES[1]-C.GATES[0]
	var station:float=interval*(slot+.52)
	# Allow enough room for rotors and chimneys on either side.
	var quality:=-INF
	for i in range(-9,10):
		var probe:float=interval*(slot+.52)+float(i)*21.
		var score:float=195.-absf(i)*2.
		for obstacle in valley.structures:
			var p:Vector3=obstacle[0].origin
			if obstacle[1].y<28. or absf(p.x-C.axis(probe))<63.:continue
			score=minf(score,absf(probe+p.z)-absf(i)*1.5)
		if score>quality:
			quality=score
			station=probe
	var region:int=valley.region
	elevation=C.altitude(station)+[55.,66.,62.][region]
	center=Vector3(C.axis(station),elevation,-station)
	size=[128.,113.,108.][region]
	valley.bridges.append(station)
	valley.mark(["海峡斜拉桥","红岩拱桥","冰川高架桥"][region],center,5.)
	# Reuse the weathered steel pipeline already drawn on the route. A unique
	# triplanar StandardMaterial was compiling only on entering bridge range.
	structure=b._coating(["a84d39","7c4431","858b91"][region],.12,1.12,4.2)
	pier=b.paint(["b2b4ae","b39880","969a9a"][region],.04,.83)
	cables=b._coating("d0cec5",.22,.64)
	rebar=b._coating("4d4a44",.23,1.17)
	deck=b.paint("4b4f52",.09,.71)
	b.shift=Transform3D(Basis.IDENTITY,center)
	var lx=_terminus(-1.)
	var rx=_terminus(1.)
	_roadway(-lx,rx)
	for s in [-1.,1.]:
		var edge:float=rx if s>0. else lx
		var x:float=size
		while x<edge-6.:
			_pier(s*x,x==size)
			x+=82.
		if region==0:_tower(s)
	if region==1:_arch()
	if region==2:_box_truss()
	b._flush(3950. if not valley.economy else 2510.)
	b.shift=Transform3D.IDENTITY

func _terminus(s:float)->float:
	# Take both carriageway shoulders into the bank. A deck may disappear
	# behind an outcrop but must never terminate as a cantilever in mid-air.
	for j in range(0,160):
		var x:float=size+16.+j*9.
		var top:float=minf(valley.ground_y(center+Vector3(s*x,0.,8.)),valley.ground_y(center+Vector3(s*x,0.,-8.)))
		if top>elevation+5.:return x+14.
	return size+1456.

func _roadway(a:float,z:float):
	var mid:float=(a+z)*.5
	var length:float=z-a
	b._solid(Vector3(mid,.75,0.),Vector3(length,1.65,15.8),deck)
	for side in [-1.,1.]:
		for y in [-2.84,.02]:
			b._solid(Vector3(mid,y,side*5.68),Vector3(length,.34,1.27),structure)
		b._solid(Vector3(mid,-1.44,side*5.68),Vector3(length,2.88,.41),structure)
		b._solid(Vector3(mid,1.63,side*7.55),Vector3(length,.83,.61),pier)
		b._solid(Vector3(mid,2.45,side*7.65),Vector3(length,.23,.21),rebar)
	for i in range(floori(a/8.),ceili(z/8.)):
		var x:float=i*8.
		b._solid(Vector3(x,-1.26,0.),Vector3(.48,2.49,15.99),structure)
		for s in [-1.,1.]:
			b._solid(Vector3(x,2.,s*7.61),Vector3(.22,1.18,.22),rebar)
		if i%4==0:
			var lamp:=Vector3(x,8.,7.74)
			b._bar(Vector3(x,2.,7.74),lamp,.17,rebar)
			b._bar(lamp,lamp+Vector3(0.,1.,-2.3),.135,rebar)
			b._solid(lamp+Vector3(0.,.9,-2.56),Vector3(.48,.21,1.6),b.white)
	for x in [-22.,0.,22.]:
		b._solid(Vector3(x,-1.26,8.14),Vector3(3.94,1.01,.16),rebar)
		b._solid(Vector3(x,-1.26,8.26),Vector3(2.81,.34,.18),b.white)

func _pier(x:float,wide:bool):
	var foot:float=valley.ground_y(center+Vector3(x,0.,0.))-elevation-5.
	if foot>=-5.:return
	var k:=1.32 if wide else 1.
	b._solid(Vector3(x,(foot-4.)*.5,0.),Vector3(5.72*k,-foot-4.,11.49),pier,Basis.IDENTITY,true)
	b._solid(Vector3(x,-4.25,0.),Vector3(8.72*k,2.56,16.15),pier)
	b._solid(Vector3(x,foot+4.,0.),Vector3(12.1*k,6.95,19.5),pier)
	if valley.region==0:
		if absf(center.y+foot+5.)<.1:
			b.waterline.pier(center+Vector3(x,foot+5.,0.),Basis.IDENTITY,Vector2(12.1*k,19.5))
		b._solid(Vector3(x,foot+6.71,0.),Vector3(12.5*k,1.2,19.86),b.safety)
	for side in [-1.,1.]:
		b._solid(Vector3(x,(foot-6.)*.5,side*5.88),Vector3(2.5,-foot-6.,.42),rebar)

func _tower(sign_x:float):
	var x:float=sign_x*size
	# Raked legs meeting at the head of the cable harp.
	for s in [-1.,1.]:
		var base=Vector3(x,0.,s*10.05)
		var crown=Vector3(x,98.,s*1.6)
		b._bar(base,crown,5.9,structure)
		b._bar(base+Vector3(0.,0.,s*3.),crown+Vector3(0.,0.,s*3.),.96,pier)
		for n in 10:
			var start=Vector3(x,95.-n*4.62,s*(3.36+n*.39))
			for q in [-1.,1.]:
				var end_x:float=x+sign_x*q*(117.-n*10.)
				b._bar(start,Vector3(end_x,1.8,s*7.57),.43,cables)
	b._solid(Vector3(x,98.,0.),Vector3(6.48,1.8,10.48),rebar)
	b._solid(Vector3(x,99.5,0.),Vector3(.91,1.1,.92),b.ruby)
	b._solid(Vector3(x,47.,0.),Vector3(5.81,4.7,12.88),structure)

func _arch():
	for side in [-1.,1.]:
		var previous:=Vector3.ZERO
		for i in 29:
			var u:=i/14.-1.
			var node:=Vector3(u*size,-6.5-66.*u*u,side*6.18)
			if i>0:b._bar(previous,node,3.25,structure)
			b._bar(node,Vector3(node.x,-2.,node.z),1.03,structure)
			if i%2==0:b._bar(node,Vector3(node.x,node.y,-node.z),.86,rebar)
			if i>0 and absf(u)>.31:
				b._bar(node,Vector3(previous.x,-2.,node.z),.76,structure)
			previous=node

func _box_truss():
	for j in 18:
		var x:=size*(j/9.-1.)
		for s in [-1.,1.]:
			var start:=Vector3(x,-1.7,s*5.78)
			var toe:=start+Vector3(size/18.,-9.,0.)
			b._bar(start,toe,1.11,structure)
			b._bar(toe,start+Vector3(size/9.,0.,0.),1.11,structure)
	for s in [-1.,1.]:b._solid(Vector3(0.,-10.82,s*5.78),Vector3(size*2.,1.3,1.15),structure)

func _markers():
	for start in range(-230,int(C.END)+852,720):
		for j in 20:
			var d:float=start+36.*j
			var axis:Basis=Basis.looking_at(C.direction(d))
			for s in [-1.,1.]:
				var p:Vector3=b._sample(d,s*69.97)
				b._solid(p+Vector3.UP*.54,Vector3(.24,1.69,.25),b.porcelain,axis)
				b._solid(p+Vector3.UP*1.02,Vector3(.25,.29,.27),b.black,axis)
				b._solid(p+Vector3.UP*1.08,Vector3(.26,.12,.28),b.safety,axis)
		b._flush(780.)
