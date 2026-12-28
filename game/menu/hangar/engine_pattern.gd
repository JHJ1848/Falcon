extends RefCounted
const Assembly=preload("res://menu/hangar/assembly.gd")
## The same mounting flange serves a short annular AX-72A, long convergent /
## divergent AX-91R and low-signature, shielded AX-80S. All dimensions are metres.
const Tool = preload("res://menu/hangar/engine_turning.gd")
const Chamber = preload("res://menu/hangar/ax80.gd")
const VX_LAG := .10
const AXIS := 1.468
const PETALS := [[18,18,20,20,22], [14,16,16,18,20,22], [12,12,14,14,16,18,20]]
const LENGTHS := [[.90,.99,1.06,1.12,1.18], [1.12,1.19,1.26,1.33,1.39,1.44], [.83,.91,.97,1.04,1.10,1.146,1.208]]
const FRONT_HUB := Vector3(.382,-.538,-1.756)
const FRONT_TILT := Vector3(.235,-.067,1.)

var frame:int
var level:int
var count:int
var reach:float
var hinge_z:float
var hinge_r:float
var lip:float
var aspect:Vector2
var chevron:float
var front_count:int
var rear_count:int
var machines := {}
# Only retain one fully cut grade per airframe. Materials and poses stay local.
static var _cuts:Dictionary={}

func _init(airframe:int, grade:int, jobs:=Assembly.new()) -> void:
	frame = airframe
	level = grade
	count = PETALS[frame][level-1]
	reach = LENGTHS[frame][level-1]
	hinge_z = 5.225+.022*(level-1)
	hinge_r = .835+.008*(level-1)
	lip = [.608,.586,.672][frame]+.022*(level-1)
	aspect = Vector2(1.073+.0015*(level-1),.943+.001*(level-1)) if frame==2 else Vector2.ONE
	chevron = [.012,.022,.101][frame]+[0.,.005,.021,.050,.091,.103,.116][level-1]
	front_count = [20,24,18][frame]+(level-1)*2
	rear_count = [30,34,28][frame]+(level-1)*2
	# One immutable mesh per distinct moving subassembly, instanced on both engines.
	if _cuts.has(frame) and _cuts[frame].grade==level:
		machines=_cuts[frame].meshes
		return
	var operations := {
		"mount":_mount, "shroud":_shroud, "heat_sink":_heat_sink, "inner":_mixing_duct, "rack":_rack, "flange":_flange,
		"slide":_slide, "trunnion":_trunnion, "jack":_jack, "rod":_rod,
		"shingle":_bucket.bind(false), "seal":_bucket.bind(true), "root":_root,
		"stem":_rear_hub, "impeller":_foil.bind(false), "stator":_guide,
		"eyebrow":_inlet, "bell":_inlet_bell, "intake":_front_hub, "fan":_foil.bind(true)
	}
	for label in operations:
		jobs.add(_mill.bind(label,operations[label]))
	jobs.add(_retain)

func _retain():
	_cuts[frame]={"grade":level,"meshes":machines}

# Local clear semi-axes and the axial station of the leaf crown.
# The recessed floating seal and cooling gap do not carry hot gas.
func discharge(angle:float) -> Vector3:
	var vertical := angle*(1.-VX_LAG) if frame==2 else angle
	var pivot := hinge_r+.045
	var tip := lip+.009*level-pivot
	return Vector3(aspect.x*(pivot+tip*cos(angle)+reach*sin(angle)-.071),
			aspect.y*(pivot+tip*cos(vertical)+reach*sin(vertical)-.071),
			hinge_z+reach*cos(angle)-tip*sin(angle))

func _mill(label:String,operation:Callable) -> void:
	machines[label]=operation.call()

# Aft face of the factory cowling is at z=4.835. The flange starts under the
# curved edge of the skin, before that plane. The duct wall returns inwards.
func _mount() -> ArrayMesh:
	var t := Tool.new()
	if frame==2:
		Chamber.fairing(t,0)
	else:
		t.band(4.62,.852,4.735,.914,Tool.CASE)
	t.band(4.735,.914,4.771,.921,Tool.STEEL)
	t.band(4.771,.921,4.935,.901,Tool.BLUED,.16,96,Vector2.ONE,aspect)
	t.band(4.935,.901,4.962,.867,Tool.TI,.15,96,aspect,aspect)
	t.band(4.962,.867,4.962,.696,Tool.CARBON,.24,96,aspect,aspect)
	t.band(4.962,.696,4.871,.670,Tool.NICKEL,.48,96,aspect,Vector2.ONE)
	t.band(4.871,.67,4.87,.001,Tool.SOOT,.5)
	t.land(4.736,.910,.022,.014,Tool.STEEL,.02)
	return t.finish()

func _mixing_duct() -> ArrayMesh:
	var t := Tool.new()
	if frame==2:
		Chamber.liner(t,aspect,level,0)
		return t.finish()
	# One lip stays on the engine and a second one travels over it on the
	# cartridge. The overlap reveals a real insulated channel during exchange.
	t.turn([Vector2(4.927,.717),Vector2(5.363,.717),Vector2(5.372,.684),
			Vector2(5.363,.653),Vector2(4.925,.653)],Tool.BLUED,.48)
	t.land(4.981,.716,.023,.014,Tool.NICKEL,.46)
	t.land(5.177,.716,.044,.016,Tool.TI,.36)
	for k in range(2+level):
		t.land(5.021+.305*k/(level+2),.656,.022,-.014,Tool.CERAMIC,.76,Tool.BLUED)
	t.turn([Vector2(5.042,.622),Vector2(5.104,.594),Vector2(5.106,.582),
			Vector2(5.066,.579),Vector2(5.042,.622)],Tool.FLAME,.96)
	t.turn([Vector2(5.063,.445),Vector2(5.111,.465),Vector2(5.127,.453),
			Vector2(5.083,.433),Vector2(5.063,.445)],Tool.NICKEL,.92)
	return t.finish()

# Fixed splines and bolt circles are exposed when the rear cartridge withdraws.
func _rack() -> ArrayMesh:
	var t := Tool.new()
	t.shoe(Vector3(.772,0.,5.204),Vector3(.060,.076,.528),.016,Tool.STEEL)
	t.pin(Vector3(.812,0.,4.943),Vector3(.812,0.,5.455),.019,Tool.HONED)
	t.pin(Vector3(.78,0.,4.956),Vector3(.78,0.,4.997),.043,Tool.COLD,8)
	t.pin(Vector3(.78,0.,4.992),Vector3(.78,0.,5.003),.021,Tool.SOOT,6)
	return t.finish()

func _flange() -> ArrayMesh:
	var t := Tool.new()
	t.section = aspect
	var z := hinge_z
	var r := hinge_r
	t.turn([Vector2(4.942,.749),Vector2(4.942,.891),Vector2(4.966,.902),
			Vector2(z-.116,r+.040),Vector2(z-.082,r+.021),Vector2(z+.046,r+.022),
			Vector2(z+.082,r-.021),Vector2(z+.082,.736),Vector2(4.982,.736),
			Vector2(4.942,.749)],Tool.BLUED,.30)
	t.land(4.964,.898,.024,.011,Tool.NICKEL,.25)
	t.land(z-.091,r+.024,.034,.016,Tool.COLD,.19,Tool.NICKEL)
	t.land(z+.022,r+.020,.018,.014,Tool.STEEL,.22)
	# An additional ceramic lip and a second bypass gallery replace the bare
	# liner as the hotter cartridges become available.
	if level>=2:
		t.land(z+.052,r-.059,.043,.027,Tool.CERAMIC,.64,Tool.TI)
	if level>=4:
		t.land(z+.011,.739,.044,-.018,Tool.TILE,.73,Tool.CERAMIC)
	return t.finish()

func _slide() -> ArrayMesh:
	var t := Tool.new()
	t.section = aspect
	var z := hinge_z-.175
	var r := hinge_r+.079
	t.turn([Vector2(z-.055,r-.034),Vector2(z-.050,r-.005),Vector2(z-.037,r+.006),
			Vector2(z+.009,r+.003),Vector2(z+.018,r-.030),
			Vector2(z-.055,r-.034)],Tool.STEEL,.12)
	t.land(z-.035,r+.003,.012,.007,Tool.HONED,.08)
	if level>=3: t.land(z-.017,r+.001,.013,.007,Tool.BRASS,.11,Tool.STEEL)
	return t.finish()

# The cylinders pivot on the moving sleeve, not directly on the fixed flange.
# The dark bush and small torque stripe remain attached to that sleeve.
func _trunnion() -> ArrayMesh:
	var t := Tool.new()
	var heel := Vector3(hinge_r+.082,0.,hinge_z-.198)
	for side:float in [-1.,1.]:
		t.shoe(heel+Vector3(-.006,.034*side,0.),Vector3(.048,.022,.067),
				.008,Tool.STEEL,0.,Tool.COLD,.12)
		t.pin(heel+Vector3(0.,.043*side,0.),heel+Vector3(0.,.048*side,0.),.014,Tool.BLUED,10,.11)
	t.pin(heel-Vector3(0.,.044,0.),heel+Vector3(0.,.044,0.),.011,Tool.HONED)
	t.shoe(heel+Vector3(.018,.034,-.007),Vector3(.003,.011,.019),.002,Tool.RED,0.,Tool.RED)
	return t.finish()

func _root() -> ArrayMesh:
	var t := Tool.new()
	var w := hinge_r*tan(PI/count)
	# Two clevis ears capture a tangential hinge pin. The guide sits on a
	# raised, countersunk clamp shoe, machined to match the sync ring.
	for side in [-1.,1.]:
		t.shoe(Vector3(.054,side*w*.52,-.011),Vector3(.096,w*.25,.132),.012,Tool.BLUED)
		t.pin(Vector3(.089,side*w*.52,-.028),Vector3(.109,side*w*.52,-.028),.016,Tool.TI,8)
		t.pin(Vector3(.108,side*w*.52,-.028),Vector3(.112,side*w*.52,-.028),.008,Tool.SOOT,6)
	t.pin(Vector3(.045,-w*.735,0.),Vector3(.045,w*.735,0.),.026,Tool.HONED,16)
	for s in [-1.,1.]:
		t.pin(Vector3(.045,w*.654*s,0.),Vector3(.045,w*.733*s,0.),.034,Tool.STEEL,8)
	# Purge nozzles and their coolant manifolds enter at different stations.
	if level>=2:
		t.pin(Vector3(.044,w*.82,-.166),Vector3(.051,w*.82,-.025),.013,Tool.TI)
		t.pin(Vector3(.044,w*.82,-.181),Vector3(.044,w*.82,-.132),.020,Tool.BRASS,8)
	if level>=4:
		t.pin(Vector3(.051,w*.82,-.025),Vector3(.021,w*.82,.081),.012,Tool.STEEL)
		t.pin(Vector3(.023,w*.82,.074),Vector3(.01,w*.82,.109),.016,Tool.CERAMIC)
	return t.finish()

# A normalized shaft along +Z, posed between the moving ring and the shoe.
func _jack() -> ArrayMesh:
	var t := Tool.new()
	t.turn([Vector2(0.,.013),Vector2(.035,.023),Vector2(.12,.028),
			Vector2(.86,.028),Vector2(.92,.031),Vector2(1.,.027),
			Vector2(1.,.016),Vector2(.16,.016)],Tool.COLD,.1,14)
	t.land(.778,.026,.105,.005,Tool.TI,.08,Tool.HONED,14)
	return t.finish()

func _rod() -> ArrayMesh:
	var t := Tool.new()
	t.pin(Vector3.ZERO,Vector3.BACK,.014,Tool.HONED)
	return t.finish()

func _radius(u:float) -> float:
	var bell := smoothstep(.49,1.,u)
	var squeeze:float = [.022,.058,.009][frame]
	return lerpf(hinge_r,lip,u)-squeeze*sin(PI*u)+bell*(.009*level)

func _point(u:float, v:float, depth:float, seal:bool) -> Vector3:
	# Coordinates are local to one hinge. The overlapping seal is set back
	# radially, leaving the primary hard faces free to rotate without clipping.
	var r := _radius(u)
	var width := tan(PI/count)*r*(.60 if seal else (.954-.14*u))
	var w := v*width
	var camber := (sqrt(maxf(0.,r*r-w*w))-r)*(.55 if frame==2 else .88)
	var notch := absf(v)*chevron*pow(u,5.)
	var tip := u*reach-notch
	if seal: tip -= (.041+chevron*.62)*u
	return Vector3(r-hinge_r+camber+depth,w,tip)

# Loft the hinged shell and its separate thermal shingles, with physical edge
# returns. The two surfaces have independent coatings and thermal properties.
func _sheet(t, lo:float, hi:float, left:float, right:float, height:float,
		thickness:float, finish_id:int, invert_id:int, hot:float, seal:bool=false) -> void:
	var upper := []
	var lower := []
	var rows := 7 if hi-lo>.45 else 3
	for i in rows:
		var u := lerpf(lo,hi,float(i)/(rows-1))
		var out := PackedVector3Array()
		var under := PackedVector3Array()
		for k in 7:
			var v := lerpf(left,right,k/6.)
			var edge := .004 if k==0 or k==6 or i==rows-1 else 0.
			out.append(_point(u,v,height-edge,seal))
			under.append(_point(u,v,height-thickness,seal))
		upper.append(out)
		lower.append(under)
	t.skin(upper,finish_id,hot)
	t.skin(lower,invert_id,minf(1.,hot+.32),true)
	for i in rows-1:
		t.face(upper[i][0],upper[i+1][0],lower[i+1][0],lower[i][0],Tool.STEEL,hot)
		t.face(lower[i][6],lower[i+1][6],upper[i+1][6],upper[i][6],Tool.HONED,hot)
	for k in 6:
		t.face(upper[0][k],lower[0][k],lower[0][k+1],upper[0][k+1],Tool.BLUED,hot)
		t.face(lower[-1][k],upper[-1][k],upper[-1][k+1],lower[-1][k+1],Tool.TI,hot)

func _bucket(seal:bool) -> ArrayMesh:
	var t := Tool.new()
	if seal:
		_sheet(t,0.,1.,-1.,1.,-.061,.014,Tool.BLUED,Tool.CERAMIC,.59,true)
		return t.finish()
	var casing:int = [Tool.NICKEL,Tool.TI,Tool.CARBON][frame]
	var inner := Tool.CERAMIC if level>=2 else Tool.BLUED
	_sheet(t,0.,1.,-1.,1.,.018,.038,casing,inner,.4)
	# Rolled edge, a pressed central load rib and four captive fasteners.
	_sheet(t,.059,.795,-.224,.224,.041,.024,Tool.STEEL,Tool.BLUED,.32)
	for u in [.137,.637]:
		for v in [-.63,.63]:
			var p := _point(u,v,.018,false)
			t.pin(p-Vector3(.005,0.,0.),p+Vector3(.006,0.,0.),.011,Tool.HONED,8,.38)
			t.pin(p+Vector3(.005,0.,0.),p+Vector3(.007,0.,0.),.005,Tool.SOOT,6,.35)
	var link := anchor()
	t.shoe(link-Vector3(.022,0.,0.),Vector3(.090,.070,.131),.012,Tool.BLUED,
			(lip-hinge_r)/reach,Tool.HONED,.21)
	t.pin(link-Vector3(0.,.044,0.),link+Vector3(0.,.044,0.),.020,Tool.TI,12,.18)
	if frame==1:
		_sheet(t,.45,.934,-.14,.14,.054,.017,Tool.TI,Tool.STEEL,.44)
	elif frame==2:
		_sheet(t,.796,.992,-.948,.948,.029,.014,Tool.TILE,Tool.BLUED,.55)
	if level>=2:
		var cladding := Tool.TILE if frame==2 else Tool.CERAMIC
		for side in [-1.,1.]:
			var off:float = .572*side
			_sheet(t,.218,.585,off-.276,off+.276,.029,.013,cladding,Tool.NICKEL,.31)
	if level>=3:
		for side in [-1.,1.]:
			var off:float = .815*side
			_sheet(t,.62,.91,off-.115,off+.115,.038,.023,Tool.STEEL,Tool.BLUED,.41)
	if level>=4:
		# Split-film cooling: lift the liner from the rear to form a slot.
		_sheet(t,.46,.954,-.91,.91,-.031,.015,Tool.BLUED,Tool.CERAMIC,.59)
		_sheet(t,.431,.47,-.91,.91,-.015,.031,Tool.NICKEL,Tool.BLUED,.57)
	if level>=5:
		for side in [-1.,1.]:
			var off:float = .465*side
			_sheet(t,.706,.966,off-.177,off+.177,.038,.022,Tool.TILE,Tool.NICKEL,.38)
			for k in 4:
				var point := _point(.728+k*.043,off,.039,false)
				t.pin(point-Vector3(.003,0.,0.),point+Vector3(.001,0.,0.),.006,Tool.SOOT,8,.24)
	if frame==2 and level>=6:
		_sheet(t,.16,.52,-.152,.152,.071,.029,Tool.TI,Tool.COLD,.33)
		if level>=7:
			_sheet(t,.58,.874,-.091,.091,.063,.024,Tool.BRASS,Tool.STEEL,.51)
	return t.finish()

func anchor() -> Vector3:
	return _point(.276,0.,.09,false)

func _rear_hub() -> ArrayMesh:
	var t := Tool.new()
	t.turn([Vector2(4.881,.055),Vector2(4.901,.238),Vector2(5.011,.230),
			Vector2(5.052,.185),Vector2(5.055,.001)],Tool.BLUED,.64)
	t.land(4.981,.230,.023,.013,Tool.TI,.78)
	t.turn([Vector2(5.049,.186),Vector2(5.081,.185),Vector2(5.143,.151),
			Vector2(5.243,.082),Vector2(5.279,.042),Vector2(5.282,.001)],Tool.NICKEL,.63)
	t.land(5.077,.172,.021,.012,Tool.HONED,.5)
	return t.finish()

func _front_hub() -> ArrayMesh:
	var t := Tool.new()
	t.turn([Vector2(-.170,.001),Vector2(-.162,.026),Vector2(-.131,.056),
			Vector2(-.082,.083),Vector2(-.018,.098),Vector2(.041,.109),
			Vector2(.041,.001)],Tool.COLD)
	t.land(-.048,.088,.018,.008,Tool.TI)
	# Bright witness mark on the low-pressure spinner makes idle rotation legible.
	t.pin(Vector3(.017,0.,-.164),Vector3(.045,.003,-.140),.004,Tool.CERAMIC,8)
	return t.finish()

# A swept and twisted two-sided airfoil. The changing stagger angle avoids a
# flat fan pattern. Both rows are generated once and rotated as rigid wheels.
func _foil(front:bool) -> ArrayMesh:
	var t := Tool.new()
	var shell := []
	var back := []
	var blades := front_count if front else rear_count
	for i in 8:
		var u := i/7.
		var radius := lerpf(.089,.366,u) if front else lerpf(.212,.644,u)
		var q := (.59 if front else .27)*u*u+.038*u*level
		var sweep := (q-.1)*TAU/blades
		var chord := TAU*radius/blades*(1.39-.22*u)
		var angle := lerpf(1.03,.43,u) if front else lerpf(.72,.39,u)
		var high := PackedVector3Array()
		var low := PackedVector3Array()
		for j in 13:
			var v := .5-.5*cos(PI*j/12.)
			var depth := .004*.5+.081*chord*sqrt(v)*pow(1.-v,.81)
			var bow := .135*chord*sin(PI*v)
			var a := sweep+(v-.5)*chord*cos(angle)/radius
			var z := (.0 if front else 4.957)+(v-.5)*chord*sin(angle)+bow
			high.append(Vector3(radius*cos(a),radius*sin(a),z-depth))
			low.append(Vector3(radius*cos(a),radius*sin(a),z+depth))
		shell.append(high)
		back.append(low)
	var thermal := 0.0 if front else .75
	t.skin(shell,Tool.FAN if front else Tool.TI,thermal)
	t.skin(back,Tool.FAN if front else Tool.STEEL,thermal,true)
	for i in 7:
		t.face(shell[i][0],shell[i+1][0],back[i+1][0],back[i][0],Tool.HONED,thermal)
		t.face(back[i][-1],back[i+1][-1],shell[i+1][-1],shell[i][-1],Tool.NICKEL,thermal)
	for i in 12:
		t.face(back[-1][i],shell[-1][i],shell[-1][i+1],back[-1][i+1],Tool.STEEL,thermal)
	return t.finish()

func _guide() -> ArrayMesh:
	var t := Tool.new()
	# V flame holder with an opposed, clocked row of injector ports.
	t.pin(Vector3(.219,0.,5.055),Vector3(.658,.064,5.103),.014,Tool.BLUED,10,.77)
	t.pin(Vector3(.379,.025,5.077),Vector3(.386,.025,5.119),.032,Tool.NICKEL,10,.73)
	t.pin(Vector3(.386,.025,5.117),Vector3(.388,.025,5.122),.017,Tool.FLAME,10,.97)
	t.pin(Vector3(.535,.045,5.088),Vector3(.54,.046,5.127),.015,Tool.FLAME,10,.94)
	return t.finish()

# The stock leading-edge extension runs across the middle of the original
# opening. Loft a new scoop BELOW that extension, then recover area as the
# fairing blends into the engine case. The three intakes have different rake,
# radii and compression ramps. Axes and spinner clear the keel at every grade.
func _inlet() -> ArrayMesh:
	var t:=Tool.new()
	_shoulder(t)
	var mouth:Array=[
		[Vector2(2.54,-.205),Vector2(2.46,-.152),Vector2(1.486,-.155),Vector2(1.331,-.398),
		 Vector2(1.39,-.853),Vector2(1.51,-.953),Vector2(2.21,-.963),Vector2(2.41,-.776)],
		[Vector2(2.615,-.177),Vector2(2.508,-.132),Vector2(1.426,-.18),Vector2(1.3,-.388),
		 Vector2(1.34,-.863),Vector2(1.502,-.986),Vector2(2.206,-1.),Vector2(2.36,-.805)],
		[Vector2(2.626,-.367),Vector2(2.365,-.175),Vector2(1.549,-.171),Vector2(1.313,-.509),
		 Vector2(1.492,-.885),Vector2(1.668,-.968),Vector2(2.084,-.932),Vector2(2.493,-.65)]][frame]
	var axis:=Basis(Quaternion(Vector3.BACK,FRONT_TILT.normalized()))
	var opening:=Vector2(FRONT_HUB.x+AXIS,FRONT_HUB.y)
	var radius:float=[.24,.134,.146][frame]-.01*(level-1)
	var rake:float=[.34,.54,.47][frame]+.012*level
	var skin:=[]
	for i in 15:skin.append(PackedVector3Array())
	for i in range(8*14+1):
		var corner:=int(i/14.)%8
		var a:Vector2=mouth[corner]
		var b:Vector2=mouth[(corner+1)%8]
		var c:Vector2=mouth[(corner+7)%8]
		var u:=float(i%14)/7.
		var left:=a.lerp(c,radius)
		var right:=a.lerp(b,radius)
		var pos:=left.lerp(a,u).lerp(a.lerp(right,u),u) if u<1. else right.lerp(b.lerp(a,radius),u-1.)
		var delta:=pos-opening
		delta.x*=1.+.014*(level-1)
		var unit:=delta.normalized()
		var z:float=[-2.38,-2.59,-2.45][frame]-rake*delta.x-.147*delta.y-.022*level
		var nose:=Vector3(delta.x+FRONT_HUB.x,pos.y,z)
		var r:=Vector3(unit.x,unit.y,0.)
		var bore:=FRONT_HUB+axis*Vector3(unit.x*.381,unit.y*.381,-.051)
		var cut:=nose.lerp(bore,.46)
		# Inboard compression bump and dark return are visible through the mouth.
		cut.x+=.062*smoothstep(.1,.8,-unit.x)
		var exit:=Vector3(.699*unit.x,-.181+.476*unit.y,.368)
		var outside:=nose+r*.078
		var shoulder:=outside.lerp(exit,.38)+r*.097
		var blend:=outside.lerp(exit,.72)+r*.087
		var ring:=[bore,cut,nose+Vector3.BACK*.141,nose+Vector3.BACK*.056,
			nose+Vector3.BACK*.017+r*.005,nose+r*.022,nose+r*.031+Vector3.BACK*.001,
			nose+r*.047+Vector3.BACK*.02,nose+r*.063+Vector3.BACK*.081,
			nose+r*.071+Vector3.BACK*.12,nose+r*.073+Vector3.BACK*.129,
			outside+Vector3.BACK*.226,shoulder,blend,exit]
		for j in ring.size():skin[j].append(ring[j])
	t.skin(skin.slice(0,3),Tool.SOOT)
	t.skin(skin.slice(2,5),Tool.BLUED)
	t.skin(skin.slice(4,8),Tool.TI if frame!=2 else Tool.CARBON)
	t.skin(skin.slice(7,10),Tool.CASE)
	t.skin(skin.slice(9,11),Tool.SOOT)
	t.skin(skin.slice(10),Tool.CASE)
	# A staggered row of captive lip screws and low-profile boundary bleed blades.
	for i in range(3,112,4):
		var top:Vector3=skin[9][i]
		var normal:Vector3=(skin[9][i+1]-skin[9][i-1]).cross(skin[11][i]-skin[8][i]).normalized()
		t.pin(top-normal*.002,top+normal*.004,.009,Tool.STEEL,8)
	for i in range(1,level+2):
		var k:=roundi(20.+8.*i/(level+2.))
		var a:Vector3=skin[2][k]
		var b:Vector3=skin[1][k]
		var tangent:Vector3=(skin[2][k+1]-skin[2][k-1]).normalized()
		var inward:Vector3=(b-a).cross(tangent).normalized()
		var left:=a.lerp(b,.06)-inward*.006
		var right:=a.lerp(b,.91)-inward*.006
		var edge:=left.lerp(right,.18)+inward*.020
		var end:=left.lerp(right,.95)+inward*.031
		var w:=tangent*.004
		t.face(left-w,right-w,end-w,edge-w,Tool.BLUED)
		t.face(edge+w,end+w,right+w,left+w,Tool.BLUED)
		t.face(left+w,left-w,edge-w,edge+w,Tool.NICKEL)
		t.face(edge+w,edge-w,end-w,end+w,Tool.STEEL)
		t.face(end+w,end-w,right-w,right+w,Tool.BLUED)
	return t.finish()

# A sealed fairing above the splitter feeds the existing dorsal nacelle.
# The forward end disappears into the chine before the canard pivot.
func _shoulder(t:RefCounted) -> void:
	var ribs:=[]
	var rake:float=[.12,.175,.085][frame]
	for k in 19:
		var row:=PackedVector3Array()
		var s:=k/18.
		var z:float=lerpf([-2.92,-3.13,-2.86][frame],-1.255,s)
		var a:=.175+.606*pow(s,.9)
		var b:=.037+.62*s*s*(1.94-.94*s)
		for j in 33:
			var angle:=lerpf(-.18,PI+.18,j/32.)
			var x:float=a*cos(angle)-rake*(1.-s)
			var y:float=.1-.044*s+b*signf(sin(angle))*pow(absf(sin(angle)),.87)
			row.append(Vector3(x,y,z))
		ribs.append(row)
	t.skin(ribs,Tool.CASE)
	for region in [10,16]:
		for k in range(4,23):
			var at:Vector3=ribs[region][k]
			var next:Vector3=ribs[region][k+1]
			t.pin(at,next,.005,Tool.BLUED,6)
			if k%2==1:
				var radial:=Vector3(at.x,at.y,0.).normalized()
				t.pin(at-radial*.003,at+radial*.009,.0085,Tool.NICKEL,8)
	for k in [7,21]:
		for j in range(6,18):
			t.pin(ribs[j][k],ribs[j+1][k],.004,Tool.BLUED,6)

# Fair the lower half of the intake into the burner ring. A rounded section
# on the NF, narrow V on the KX, chine on the VX. Coordinates are relative to
# the engine axis so that a single press tool makes the left and right shell.
func _cowl_point(z:float, angle:float, lift:=0.) -> Vector3:
	var run:=smoothstep(-1.13,.91,z)
	var aft:=smoothstep(3.19,4.58,z)
	var depth:=lerpf(lerpf(.63,.855,run),.951,aft)
	if frame==2:
		depth += .096*smoothstep(.85,3.78,z)*(1.-smoothstep(4.24,4.79,z))
	var beam:=lerpf(lerpf(.736,1.017,run),.945,aft)
	var shape:float=lerpf([.955,1.126,.79][frame],1.,aft)
	var blade:=sin(angle)
	var x:=signf(blade)*pow(absf(blade),shape)
	var y:=pow(cos(angle),shape)
	# Hide the lateral lap beneath the parent metal. Only the service
	# opening, thermal collar and lower fairing have a proud edge.
	var tuck:=.082*smoothstep(.77,1.33,absf(angle))*(1.-aft)
	return Vector3((beam+lift-tuck)*x,-(depth+lift-tuck)*y,z)

func _shroud() -> ArrayMesh:
	var t:=Tool.new()
	var grid:=[]
	for i in 37:
		var row:=PackedVector3Array()
		var z:=lerpf(-1.13,4.61,i/36.)
		for j in 49:
			row.append(_cowl_point(z,(j-24)*.058))
		grid.append(row)
	t.skin(grid,Tool.CASE)
	# A removable diffusion-bonded aft heat shield with stepped edge returns.
	for z:float in [2.624,4.388]:
		var rings:=[]
		for q:Vector2 in [Vector2(-.023,-.005),Vector2(-.017,.005),Vector2(.009,.006),Vector2(.018,-.005)]:
			var row:=PackedVector3Array()
			for j in 49:row.append(_cowl_point(z+q.x,(j-24)*.058,q.y))
			rings.append(row)
		t.skin(rings,Tool.BLUED,.14)
		for j in range(-9,10):
			t.pin(_cowl_point(z,j*.11),_cowl_point(z,j*.11,.009),.009,Tool.TI,8,.1)
	# Overlapping louvres bridge an inset throat. Each blade has a turned
	# leading edge and a thin trailing lip. Ejector cooling grows per grade.
	var blades:int=[5,7,4][frame]+level
	var pitch:float=[.091,.084,.104][frame]-.003*level
	for s:float in [-1.,1.]:
		var middle:=s*(.395+.017*frame)
		var half:=.128+.008*level
		var z0:=3.772-pitch*blades
		var liner:=[]
		for i in 9:
			var row:=PackedVector3Array()
			for j in 11:
				row.append(_cowl_point(lerpf(z0-.031,3.807,i/8.),middle+half*(j-5)*.209,.008))
			liner.append(row)
		t.skin(liner,Tool.SOOT,.17)
		for i in blades:
			var z:=z0+i*pitch
			var ribs:=[]
			for q:Vector2 in [Vector2(-.02,.004),Vector2(-.011,.017),Vector2(.62*pitch,.042),Vector2(.69*pitch,.039),Vector2(.42*pitch,.011)]:
				var row:=PackedVector3Array()
				for j in 11:
					var u:=(j-5)*.2
					var h:=q.y*(1.-.79*pow(absf(u),6.))
					row.append(_cowl_point(z+q.x+.012*s*u,middle+u*half,h))
				ribs.append(row)
			t.skin(ribs.slice(0,3),Tool.COLD,.20)
			t.skin(ribs.slice(2,4),Tool.TI if frame!=2 else Tool.TILE,.18)
			t.skin(ribs.slice(3),Tool.BLUED,.28)
	return t.finish()

# Upper bleed-air outlet aft of the longest fuel saddle. The well conforms
# to the changing camber of the stock housing and ends before its aft band.
func _upper(x:float,z:float,lift:float) -> Vector3:
	return Vector3(x,1.003-.083*(z-3.931)-.48*x*x+lift,z)

func _heat_sink() -> ArrayMesh:
	var t:=Tool.new()
	var grid:=[]
	var half:float=[.322,.284,.347][frame]
	var length:=.586
	var count_vanes:int=[5,6,5][frame]+level
	var z0:=3.728
	var gap:=length/count_vanes
	for q:Vector2 in [Vector2(-.04,-.041),Vector2(-.031,.025),Vector2(-.02,.036),Vector2(length+.02,.036),Vector2(length+.031,.025),Vector2(length+.04,-.046)]:
		var row:=PackedVector3Array()
		for j in 25:
			var u:=(j-12)*.08333333
			var edge:=smoothstep(.773,1.,absf(u))
			var bevel:=smoothstep(.84,1.,absf(u))
			var x:=u*half
			var rake:=.04*absf(u) if frame==2 else .03*u
			var z:=z0+q.x+rake+.067*edge*signf(.3-q.x)
			row.append(_upper(x,z,q.y-.082*bevel))
		grid.append(row)
	t.skin(grid.slice(0,3),Tool.STEEL,.05,true)
	t.skin(grid.slice(2,4),Tool.COLD,.105,true)
	t.skin(grid.slice(3),Tool.STEEL,.05,true)
	var duct:=[]
	for q in [0.,length]:
		var row:=PackedVector3Array()
		for j in 17:
			var u:=(j-8)*.125
			var x:=u*(half-.066)
			row.append(_upper(x,z0+q+(.031*absf(u) if frame==2 else .021*u),.046))
		duct.append(row)
	t.skin(duct,Tool.SOOT,.16,true)
	for i in count_vanes:
		var rows:=[]
		for q:Vector2 in [Vector2(.0,.042),Vector2(.083,.059),Vector2(.61,.082),Vector2(.681,.081),Vector2(.32,.042)]:
			var row:=PackedVector3Array()
			for j in 17:
				var u:=(j-8)*.125
				var x:=u*(half-.068)
				var z:=z0+(i+q.x)*gap+(.031*absf(u) if frame==2 else .021*u)
				row.append(_upper(x,z,q.y-.009*pow(u,4.)))
			rows.append(row)
		t.skin(rows.slice(0,3),Tool.CASE,.16,true)
		t.skin(rows.slice(2,4),Tool.TILE if frame==2 else Tool.TI,.18,true)
		t.skin(rows.slice(3),Tool.BLUED,.25,true)
	for s:float in [-1.,1.]:
		for j in 5:
			var x:float=s*(half-.048)
			var p:=_upper(x,z0+.083+j*.107,.034)
			t.pin(p,p+Vector3.UP*.009,.01,Tool.TI,8)
			t.pin(p+Vector3.UP*.008,p+Vector3.UP*.01,.005,Tool.SOOT,6)
	return t.finish()

func _inlet_bell() -> ArrayMesh:
	var t := Tool.new()
	t.turn([Vector2(.067,.001),Vector2(.053,.369),Vector2(-.040,.369),
			Vector2(-.052,.373),Vector2(-.043,.385)],Tool.SOOT)
	t.land(-.041,.37,.015,.007,Tool.TI)
	return t.finish()
