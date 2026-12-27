extends RefCounted
## Hangar-only static gear under load. Axle centres drive both tyre profiles
## and the three contact shadows. All machined stock is one immutable batch.
const Shop=preload("res://menu/hangar/service_geometry.gd")
const Fab=preload("res://menu/hangar/fabrication.gd")
const DECK:=-2.43
const MAIN:=[Vector3(2.08,.429,1.72),Vector3(2.26,.455,1.88),Vector3(2.45,.408,2.1)]
const NOSE:=[Vector2(.313,-4.14),Vector2(.346,-4.59),Vector2(.325,-3.96)]
static var _stock:={}
var tool:=Shop.new()
var tyre:=Fab.metal(Color("25282a"),.045,.8)
var bead:=Fab.metal(Color("141820"),.08,.73)
var brake:=Fab.metal(Color("514e47"),.56,.55)
var spar:=Fab.metal(Color("c5ceca"),.42,.4)
var cover:=Fab.metal(Color("778591"),.51,.36)
var gasket:=Fab.metal(Color("20272d"),.47,.48)
var chrome:=Fab.metal(Color("ccdae2"),.89,.19)
var clamp:=Fab.metal(Color("726e60"),.74,.32)
var marker:=Fab.metal(Color("e5aa49"),.21,.44)
var lamp:=Fab.metal(Color("d9e6e7"),.21,.125)
var lens:=Fab.metal(Color("214656"),.53,.098)
var wheel:Vector3
var frame:int

static func build(parent:Node3D, model:int):
	if _stock.has(model):
		var node:=MeshInstance3D.new()
		node.name="Oleo"
		node.mesh=_stock[model]
		parent.add_child(node)
		return
	var press=new()
	_stock[model]=press.make(parent,model)

# The same press is used for a cold entry and for bounded idle work.
# Only the completed mesh is published to the shared stock.
static func prepare(model:int, jobs):
	if _stock.has(model):return
	var press=new()
	press._parts(model,jobs)
	jobs.add(press._store)

func _store():
	var mount:=Node3D.new()
	_stock[frame]=tool.finish(mount,"Oleo").mesh
	mount.free()

func make(parent:Node3D,model:int) -> ArrayMesh:
	_parts(model,preload("res://menu/hangar/assembly.gd").new())
	return tool.finish(parent,"Oleo").mesh

func _parts(model:int,jobs):
	frame=model
	jobs.add(_sensor)
	for s:float in [-1.,1.]:jobs.add(_rear.bind(s))
	jobs.add(_nose)

func _rear(s:float):
	var rear:Vector3=MAIN[frame]
	wheel=Vector3(s*rear.x,DECK+rear.y,rear.z)
	var pin:=Vector3(1.66*s,-.66,rear.z-.3)
	var fork:=wheel-Vector3.RIGHT*s*(.228 if frame!=2 else 0.)
	_leg(pin,fork,s)
	if frame==2:
		tool.rod(clamp,wheel-Vector3.RIGHT*.302,wheel+Vector3.RIGHT*.302,.071,16)
		for lane:float in [-1.,1.]:_hub(rear.y,.104,lane,9)
	else:_hub(rear.y,.147,s,10)
	_door(pin+Vector3(s*.49,.13,.02),s,.69,1.34)

func _nose():
	var forward:Vector2=NOSE[frame]
	wheel=Vector3(0.,DECK+forward.x,forward.y)
	var pivot:=Vector3(0.,-.295,forward.y+.31)
	var lower:=wheel+Vector3(0.,forward.x+.115,-.134)
	_leg(pivot,lower,0.)
	for s:float in [-1.,1.]:
		if frame==1:
			_hub(forward.x,.083,s,7,true)
		else:
			# A fork on either face of the single steerable tyre.
			var top:=lower+Vector3.RIGHT*.153*s
			var base:=wheel+Vector3.RIGHT*.153*s
			tool.rod(spar,lower,top,.062,16)
			tool.rod(spar,base,top,.042,14)
			tool.rod(chrome,base,base+Vector3.RIGHT*.056*s,.03,8)
		_door(pivot+Vector3(.235*s,-.02,.31),s,.302,.94)
	if frame==1:
		tool.rod(spar,lower,wheel,.062,16)
	else:_hub(forward.x,.106,0.,7,true)
	tool.rod(clamp,wheel-Vector3.RIGHT*.213,wheel+Vector3.RIGHT*.213,.051,16)
	var fixture:=pivot.lerp(lower,.31)
	tool.panel(cover,fixture+Vector3.FORWARD*.084,Vector3(.281,.155,.136),.027,.009)
	for s:float in [-1.,1.]:
		var at:=fixture+Vector3(.067*s,0.,-.154)
		tool.ring(clamp,at,Vector3.FORWARD,.063,.048,.049,24)
		tool.rod(lamp,at,at+Vector3.FORWARD*.021,.049,24)

# Shouldered trunnions penetrate the curved well by different amounts at
# each station. The flexible gaiter sits under the compression seal.
func _boot(inside:Vector3,outside:Vector3,depth:float,r:float):
	var axis:=(outside-inside).normalized()
	var x:=inside.lerp(outside,(-depth-inside.y)/(outside.y-inside.y))
	var inset:=x-axis*.046
	tool.rod(gasket,inside,inset,r*1.576,24)
	tool.ring(cover,inset,axis,r*1.629,r*1.186,.032,28)
	tool.ring(gasket,x,axis,r*1.349,r*.84,.093,22)
	for k in 3:
		tool.ring(clamp,x+axis*(.01+.028*k),axis,r*(1.432-.099*k),r*.84,.011,20)
	var u:=axis.cross(Vector3.BACK).normalized()
	var v:=axis.cross(u)
	for i in 8:
		var offset:=(u*cos(TAU*i/8.)+v*sin(TAU*i/8.))*r*1.457
		tool.rod(chrome,inset+offset,inset+offset+axis*.022,.007,6)

func _sensor():
	# Flush, two-window downward optical station followed by the aerial base.
	var axis:=Vector3(0.,-1.,-.072).normalized()
	var bracket:=Basis(Vector3.RIGHT,.072)
	var head:=Vector3(0.,-.354,-5.207)
	tool.panel(gasket,head,Vector3(.363,.085,.418),.09,.008,bracket)
	tool.panel(cover,head+axis*.043,Vector3(.338,.026,.399),.083,.008,bracket)
	var count:=3 if frame==2 else 2
	for i in count:
		var port:=head+axis*.056+bracket.z*(i-(count-1)*.5)*(.099 if frame==2 else .148)
		var radius:=.042 if frame==2 else (.082 if i==frame else .045)
		tool.ring(clamp,port,axis,radius*1.21,radius,.018,36)
		tool.ring(bead,port+axis*.006,axis,radius,radius*.89,.014,36)
		tool.rod(lens,port,port+axis*.009,radius*.902,36)
	for s:float in [-1.,1.]:
		for j in 3:tool.fastener(clamp,gasket,head+axis*.055+bracket*Vector3(s*.132,0.,(j-1)*.103),axis)
	var shoe:=Vector3(0.,-.716,2.614)
	tool.panel(gasket,shoe,Vector3(.134,.056,.39),.052,.004,bracket)
	tool.panel(clamp,shoe+Vector3.DOWN*.027,Vector3(.112,.023,.368),.049,.004,bracket)
	var profile:=[Vector2(-.151,.0),Vector2(.01,-.21),Vector2(.097,-.209),Vector2(.142,0.)]
	var halves:=[]
	for s:float in [-1.,1.]:
		var row:=[]
		for vertex:Vector2 in profile:
			var point:=shoe+Vector3(s*(.021+vertex.y*.064),vertex.y,vertex.x)
			row.append(point)
		tool.wall(cover,row[0],row[1],row[2],row[3],Vector3.RIGHT*s)
		halves.append(row)
	for i in 3:
		tool.wall(gasket if i==1 else cover,halves[0][i],halves[0][i+1],halves[1][i+1],halves[1][i],Vector3(0.,-1.,i-1.))

func _leg(upper:Vector3,axle:Vector3,s:float):
	var axis:=(axle-upper).normalized()
	var r:=.099 if s!=0. else .081
	var knuckle:=upper.lerp(axle,.55)
	var eye:=upper.lerp(axle,.84)
	_boot(upper,axle, .889 if s!=0. else .486, r)
	tool.rod(spar,upper,knuckle,r,20)
	tool.rod(chrome,knuckle,axle,r*.69,20)
	tool.rod(spar,eye,axle,r*.91,20)
	tool.rod(spar,axle,wheel if axle!=wheel and s!=0. else axle+axis*.039,r*.72,20)
	tool.rod(spar,upper+Vector3.LEFT*.21,upper+Vector3.RIGHT*.21,r*1.27,16)
	for t:float in [.128,.20,.345,.488,.543,.864,.95]:
		var center:=upper.lerp(axle,t)
		tool.ring(gasket if t==.543 else spar,center,axis,r*1.18,r*.85,.038,16)
	tool.ring(marker,upper.lerp(axle,.245),axis,r*1.022,r*.93,.054,16)
	# Aft torque links with a floating knuckle, collared pivot pins and flexible brake hose.
	var middle:=knuckle.lerp(eye,.51)+Vector3.BACK*.245
	for centre:Vector3 in [knuckle,middle,eye]:
		tool.rod(clamp,centre-Vector3.RIGHT*.13,centre+Vector3.RIGHT*.13,.035,12)
		for side:float in [-1.,1.]:
			tool.rod(chrome,centre+Vector3.RIGHT*(side*.126),centre+Vector3.RIGHT*(side*.146),.026,6)
	for side:float in [-1.,1.]:
		var offset:=Vector3.RIGHT*(.084*side)
		tool.rod(cover,knuckle+offset,middle+offset,.028,10)
		tool.rod(spar,eye+offset,middle+offset,.025,10)
	var brace:=upper+Vector3(-s*.76,.025,.81 if s==0. else -.51)
	var bearing:=upper.lerp(axle,.41)
	var joint:=brace.lerp(bearing,.56)
	_boot(brace,bearing,.833 if s!=0. else .551,.051)
	tool.rod(spar,brace,joint,.052,14)
	tool.rod(chrome,joint,bearing,.032,14)
	tool.ring(clamp,joint,bearing-brace,.063,.03,.059,16)
	tool.rod(cover,brace+Vector3(.0,.03,.25),bearing,.032,10)
	var bias:=Vector3(-s*r,0.,-.064)
	tool.pipe(bead,[upper+bias,knuckle+bias,knuckle+bias+Vector3.FORWARD*.072,
		eye+bias+Vector3.FORWARD*.05,eye+bias,axle+bias*.55],.017,9)

func _door(at:Vector3,s:float,h:float,length:float):
	var axes:=Basis(Vector3.BACK,s*(PI*.5+.34))*Basis(Vector3.UP,.055*s)
	var center:=at-axes.x*(h*.5*s)
	var shape:=Vector3(h,.031,length)
	tool.panel(cover,center,shape,.083,.005,axes)
	tool.panel(gasket,center+axes.y*.016,shape-Vector3(.066,.022,.08),.066,.002,axes)
	tool.panel(spar,center+axes.y*.022,shape-Vector3(.09,.02,.105),.06,.003,axes)
	for i in 4:
		var rib:=center+axes.z*((i-1.5)*length*.197)
		tool.panel(cover,rib+axes.y*.035,Vector3(h-.038,.028,.034),.005,.003,axes)
		tool.rod(clamp,rib+axes.x*h*.44*s+axes.y*.042,rib+axes.x*h*.44*s+axes.y*.141,.023,10)
	# Outer door leaf, with a return lip, perimeter screws and two hinge pins.
	var outside:=center-axes.y*.016
	tool.panel(gasket,outside,shape-Vector3(.038,.026,.041),.073,.001,axes)
	tool.panel(cover,outside-axes.y*.004,shape-Vector3(.055,.025,.057),.069,.002,axes)
	for edge:float in [-1.,1.]:
		var hinge:=at+axes.z*(edge*length*.31)
		tool.rod(clamp,hinge-axes.z*.103,hinge+axes.z*.103,.027,14)
		var stay:=hinge-axes.x*(h*.57*s)+axes.y*.051
		var lug:=hinge+Vector3(-.206*s if h>.4 else -.137*s,-.034,.122*edge)
		tool.rod(clamp,lug,stay,.016,10)
		tool.rod(chrome,stay,stay.lerp(lug,.487),.021,12)
		tool.rod(gasket,stay-axes.z*.056,stay+axes.z*.056,.029,12)
		for t in 7:
			var fix:=outside+axes.x*(h*.5-.048)*edge+axes.z*length*((t-3)*.13)
			tool.rod(clamp,fix-axes.y*.006,fix-axes.y*.009,.009,8)
	var witness:=outside-axes.y*.008+axes.z*(length*.31)
	tool.panel(marker,witness,Vector3(h*.43,.004,.049),.008,.001,axes)
	for i in 3:
		tool.panel(gasket,witness-axes.y*.003+axes.x*((i-1)*h*.123),Vector3(.016,.001,.051),.002,.0003,axes)

func _hub(radius:float,half:float,s:float,count:int,front:=false):
	# Multi-groove radial tyre. Load flattens the bead at the same height as the receiver.
	var center:=wheel
	if frame==2 and not front or frame==1 and front:center.x+=s*(half+.078)
	var r:=radius*1.043
	var profile:=[Vector2(-.87,.55),Vector2(-.99,.67),Vector2(-1.,.78),Vector2(-.93,.88),
		Vector2(-.75,.963),Vector2(-.61,.988)]
	for groove:float in [-.42,0.,.42]:
		var q:float=1.-absf(groove)*.013
		profile.append_array([Vector2(groove-.048,q),Vector2(groove-.035,q-.031),
			Vector2(groove+.035,q-.031),Vector2(groove+.048,q)])
	profile.append_array([Vector2(.61,.988),Vector2(.75,.963),Vector2(.93,.88),Vector2(1.,.78),
		Vector2(.99,.67),Vector2(.87,.55),Vector2(-.87,.55)])
	for i in profile.size():profile[i]=profile[i]*Vector2(half,r)
	var b=tool._metal(tyre)
	var first:int=b.vertices.size()
	tool.turn(tyre,center,Vector3.RIGHT,profile,52)
	for i in range(first,b.vertices.size()):
		var p:Vector3=b.vertices[i]
		var squash:=1.-smoothstep(DECK,DECK+.072,p.y)
		p.y=maxf(p.y,DECK)
		p.x+=(p.x-center.x)*squash*.055
		b.vertices[i]=p
		b.normals[i]=b.normals[i].lerp(Vector3.DOWN,.48*squash).normalized()
	tool.rod(brake,center-Vector3.RIGHT*half*.71,center+Vector3.RIGHT*half*.71,r*.54,32)
	tool.ring(spar,center,Vector3.RIGHT,r*.575,r*.451,half*1.85,38)
	for side:float in [-1.,1.]:
		var axis:=Vector3.RIGHT*float(side)
		var cap:=center+axis*half*.69
		tool.ring(tyre,center+axis*half*.984,axis,r*.747,r*.734,.009,44)
		tool.ring(clamp if side!=s else chrome,cap,axis,r*.411,r*.32,.031,26)
		tool.rod(spar,cap,cap+axis*.046,r*.243,26)
		tool.rod(clamp,cap+axis*.04,cap+axis*.082,r*.146,10)
		for i in count:
			var arm:=Vector3(0.,cos(TAU*i/count),sin(TAU*i/count))
			var stud:=cap+arm*r*.207
			tool.rod(spar,stud,cap+arm*r*.473,.019,9)
			tool.rod(gasket,stud+axis*.041,stud+axis*.054,.014,6)
			if i==0:
				var arrow:=center+arm*r*.697+axis*half
				tool.rod(marker,arrow,arrow+axis*.008,.019,10)
