extends Node3D
## Dorsal equipment spine. Local Z follows the fall of the original upper longeron.
const Fab = preload("res://menu/hangar/fabrication.gd")
const Geometry = preload("res://menu/hangar/service_geometry.gd")
const FRONT := -.105
const HINGE := .60
const START := .55
var _m:Dictionary
var _frame:int
var _tier:int
var _half:float
var _width:float
var _height:float
var _crown:float
var _end:float
var _outlet:float
var _tail:float
var _doors := []
var _locks := []
var _jacks := []
var _shutters:Array[Node3D] = []
var _bleeds := []
var _rails := []
var _carriage:Node3D
var _rotor:Node3D
var _worklight:OmniLight3D
var _rpm := 0.0
var _last_gauge := -1.0

func build(frame:int, level:int, materials:Dictionary, jobs):
	_frame = frame
	_tier = level-1
	_m = materials
	position = Vector3(0,1.106,0)
	rotation.x = .125
	_half = [.353,.326,.376][frame]+_tier*.013
	_width = [.621,.59,.658][frame]+_tier*.018
	_crown = [.031,.047,.018][frame]
	_height = [.236,.248,.214][frame]+_tier*.014
	_end = [2.013,2.087,1.937][frame]+_tier*.055
	_outlet = _end+.14+[.49,.61,.545][frame]+_tier*.083
	_tail = _outlet+[.814,1.024,.724][frame]+_tier*.087
	_m.skin.set_shader_parameter("aft",_end)
	var shell := Geometry.new()
	for side:float in [-1.,1.]:jobs.add(_cheek.bind(shell,side))
	jobs.add(_fairing.bind(shell))
	jobs.add(_access.bind(shell))
	jobs.add(_condenser.bind(shell))
	jobs.add(_cartridge.bind(shell))
	jobs.add(shell.finish.bind(self,"PressedFrame"))

# A superelliptic crown flattens into a hinge land. The skirts disappear into
# the underlying spine, rather than balancing a box on top of the aircraft.
func _section(u:float, z:float) -> Vector3:
	var nose := smoothstep(FRONT,START,z)
	var stern := 1.0-smoothstep(_outlet+.035,_tail,z)
	var factor := nose*stern
	var rise := lerpf(-.08,_height,factor)-.211*(1.0-stern)
	var t := absf(u)
	var widening := (.31+.69*nose)*(.35+.65*stern)
	var x := _half*minf(t/HINGE,1.0)
	var y := rise-_crown*minf(1.0,pow(t/HINGE,2.0))
	if t > HINGE:
		var a := (t-HINGE)/(1.0-HINGE)
		var roll := sin(a*PI*.5)
		x += (_width-_half)*roll
		var chine := pow(1.0-cos(a*PI*.5),[1.00,.94,1.29][_frame])
		y -= .047*roll+(rise+.52)*chine
	return Vector3(signf(u)*x*widening,y,z)

func _cheek(shell,s:float):
	shell.patch(_m.skin,_section,minf(s,s*HINGE),maxf(s,s*HINGE),FRONT,_tail,17,75)
	if _tier>=1:
		# Forged side rail, recessed into the upper shoulder.
		var rail := func(u:float,z:float)->Vector3:
			var a := clampf((absf(u)-.643)/.117,0.0,1.0)
			var rib := smoothstep(.29,.51,z)*(1.0-smoothstep(_outlet-.18,_outlet+.09,z))
			var p := _section(u,z)
			p.y += sin(a*PI)*rib*(.031+.005*_tier)-.0068
			return p
		shell.patch(_m.trim if _tier<3 else _m.paint,rail,minf(s*.643,s*.760),maxf(s*.643,s*.760),.29,_outlet+.09,12,42)
		for i in 6:
			var z := lerpf(.60,_outlet-.24,float(i)/5.0)
			var up := Vector3(s*.48,.87,0)
			shell.fastener(_m.steel,_m.seal,rail.call(s*.70,z),up,.009)
	if _tier>=2:
		# Geometric auxiliary exhaust throats, each with a titanium lip.
		for k in 2+int(_tier>=3):
			var a := _end-.72+.235*k
			var b := a+.178
			var lo := minf(.775*s,.854*s)
			var hi := maxf(.775*s,.854*s)
			var normal := Vector3(s*.87,.49,0)
			var scoop := func(u:float,z:float)->Vector3:
				var falloff := sin(PI*(u-lo)/(hi-lo))
				return _section(u,z)+normal*(falloff*smoothstep(a,b,z)*.054-.0042)
			shell.patch(_m.rim,scoop,lo,hi,a,b,8,5)
			for j in 8:
				var u0 := lerpf(lo,hi,float(j)/8)
				var u1 := lerpf(lo,hi,float(j+1)/8)
				shell.wall(_m.seal,_section(u0,b),_section(u1,b),scoop.call(u1,b),scoop.call(u0,b),Vector3.BACK)
	if _tier>=3:
		# Low-drag trailing spines transition from the spillway to the tail.
		var vane := func(u:float,z:float)->Vector3:
			var phase := inverse_lerp(_outlet-.05,_tail-.12,z)
			var x := (absf(u)-.33)/.26
			var p := _section(u,z)
			p.y += sin(PI*x)*sin(PI*phase)*(.068 if _tier==3 else .107)-.005
			return p
		shell.patch(_m.rim if _tier==3 else _m.trim,vane,minf(.33*s,.59*s),maxf(.33*s,.59*s),_outlet-.05,_tail-.12,8,18)
	if _tier==4:
		# Twin variable-cooling manifolds under the intake cheek.
		for k in 4:
			var z := .525+.116*k
			var q := _section(.808*s,z)
			var basis := Basis(Vector3.BACK,-s*1.05)*Basis(Vector3.UP,s*.18)
			shell.panel(_m.anodized,q,Vector3(.153,.016,.078),.018,.003,basis)
			var axis := Fab.hinge(self,q+basis.y*.009-basis.z*.029)
			var door := Geometry.new()
			door.panel(_m.trim,Vector3(0,0,.028),Vector3(.139,.009,.057),.006,.002)
			door.panel(_m.steel,Vector3(0,.002,.05),Vector3(.138,.009,.013),.004,.001)
			door.finish(axis,"RamBleed")
			_bleeds.append([axis,basis,k,s])

func _fairing(shell):
	shell.patch(_m.skin,_section,-HINGE,HINGE,FRONT,START,18,13)
	shell.patch(_m.skin,_section,-HINGE,HINGE,_end,_end+.14,18,4)
	shell.patch(_m.skin,_section,-HINGE,HINGE,_outlet,_tail,18,18)
	for s:float in [-1.0,1.0]:
		shell.patch(_m.skin,_section,minf(.43*s,HINGE*s),maxf(.43*s,HINGE*s),_end+.14,_outlet,5,10)

func _access(shell):
	var span := _end-START
	var z := .5*(_end+START)
	var land := _height-_crown
	shell.panel(_m.liner,Vector3(0,.017,z),Vector3(2.0*_half+.04,.032,span+.056),.026,.004)
	for s:float in [-1.0,1.0]:
		var x := s*_half
		shell.panel(_m.anodized,Vector3(x,.5*land,z),Vector3(.042,land,span),.008,.003)
		shell.panel(_m.seal,Vector3(x-s*.013,land-.003,z),Vector3(.031,.013,span+.014),.005,.002)
		for k in 3:
			var pos := Vector3(x-s*.039,.044,z+.495*(k-1))
			shell.panel(_m.steel,pos,Vector3(.056,.041,.074),.009,.004)
			shell.fastener(_m.nickel,_m.anodized,pos+Vector3.UP*.021,Vector3.UP,.011)
	for boundary:float in [START,_end]:
		shell.panel(_m.anodized,Vector3(0,.5*land,boundary),Vector3(_half*2.0,land,.018),.005,.002)
		shell.panel(_m.seal,Vector3(0,land-.006,boundary),Vector3(_half*2.0,.017,.022),.005,.002)
	match _frame:
		0:
			# NF patrol deck: port and starboard gull-wing covers.
			for s:float in [-1.0,1.0]:
				_leaf(shell,minf(.009*s,.592*s),maxf(.009*s,.592*s),START+.009,_end-.009,
					Vector3(s*_half,land+.008,z),Vector3.BACK,-s*1.192)
		1:
			# KX interceptors use a single high-speed aft-hinged shroud.
			_leaf(shell,-.592,.592,START+.009,_end-.009,Vector3(0,_height+.004,_end),Vector3.RIGHT,1.003)
		2:
			# VX paired low-profile clamshells open in opposition.
			_leaf(shell,-.592,.592,START+.009,z-.007,Vector3(0,_height+.004,START),Vector3.RIGHT,-1.043)
			_leaf(shell,-.592,.592,z+.007,_end-.009,Vector3(0,_height+.004,_end),Vector3.RIGHT,1.043)

func _leaf(shell, u0:float,u1:float,z0:float,z1:float,pivot:Vector3,axis:Vector3,angle:float):
	var leaf := Fab.hinge(self,pivot)
	leaf.name = "AccessLeaf"+str(_doors.size())
	_doors.append([leaf,axis,angle])
	var cover := Geometry.new()
	var x0 := _section(u0,z0).x
	var x1 := _section(u1,z1).x
	var x := (x1+x0)*.5
	var z := (z1+z0)*.5
	var w := x1-x0
	var span := z1-z0
	var underside := _height-_crown-.012
	cover.patch(_m.skin,_section,u0,u1,z0,z1,14,10,pivot)
	var lower := Vector3(x,underside,z)-pivot
	cover.panel(_m.liner,lower,Vector3(w,.015,span),.009,.003)
	for s:float in [-1.0,1.0]:
		var xedge := x+s*.5*w
		var zedge := z+s*.5*span
		var uedge := u0 if s<0.0 else u1
		cover.wall(_m.rim,_section(uedge,z0)-pivot,_section(uedge,z1)-pivot,
			Vector3(xedge,underside,z1)-pivot,Vector3(xedge,underside,z0)-pivot,Vector3.RIGHT*s)
		for j in 12:
			var p := _section(lerpf(u0,u1,float(j)/12.0),zedge)
			var q := _section(lerpf(u0,u1,float(j+1)/12.0),zedge)
			cover.wall(_m.rim,p-pivot,q-pivot,Vector3(q.x,underside,zedge)-pivot,
				Vector3(p.x,underside,zedge)-pivot,Vector3.BACK*s)
		cover.panel(_m.steel,lower+Vector3(s*(w*.5-.047),-.009,0),Vector3(.024,.015,span-.085),.006,.002)
		for k in 4:
			var anchor := _section(lerpf(u0,u1,.13 if s<0 else .87),lerpf(z0+.049,z1-.049,float(k)/3))
			cover.fastener(_m.steel,_m.seal,anchor-pivot,Vector3.UP)
		var bearing := axis*(s*.302*(span if _frame==0 else w))
		cover.rod(_m.steel,bearing-axis*.055,bearing+axis*.055,.018,20)
		for direction:float in [-1.0,1.0]:
			var p := pivot+bearing+direction*axis*.07
			shell.rod(_m.anodized,p-axis*.015,p+axis*.015,.021,16)
			shell.panel(_m.trim,p-Vector3.UP*.031,Vector3(.059,.06,.057),.009,.002)
	for j in 3:
		var pivot_z := span*(j-1)*.303
		cover.panel(_m.anodized,lower+Vector3(0,-.013,pivot_z),Vector3(w-.096,.018,.037),.01,.003)
	if _tier>=2:
		var strips := 1 if _frame==0 else 2
		for j in strips:
			var sec := lerpf(u0,u1,.72 if j==1 else .28)
			var q := _section(sec,z)-pivot
			cover.panel(_m.trim if _tier==2 else _m.rim,q,Vector3(.021 if _tier<4 else .032,.009,span*.71),.006,.002)
	if _tier==4:
		for k in 3:
			var sec := lerpf(u0,u1,.51)
			var q := _section(sec,z+.075*k)-pivot
			cover.panel(_m.anodized,q,Vector3(w*.32,.008,.031),.012,.002)
			cover.panel(_m.rim,q+Vector3(0,.005,.009),Vector3(w*.28,.004,.008),.003,.001)
	var lock_u := lerpf(u0,u1,.81 if _frame==0 and x<0 else .19)
	var lock_z := z+.27*span if _frame==0 else z-signf(angle)*span*.39
	var at := _section(lock_u,lock_z)-pivot
	cover.ring(_m.seal,at,Vector3.UP,.036,.022,.009)
	cover.rod(_m.anodized,at-Vector3.UP*.002,at+Vector3.UP*.009,.011,12)
	var cam := Fab.hinge(leaf,at)
	_locks.append([cam,at.y])
	var part := Geometry.new()
	part.rod(_m.steel,Vector3.ZERO,Vector3.UP*.007,.026,20)
	part.panel(_m.lock,Vector3(0,.010,0),Vector3(.042,.008,.012),.003,.001)
	part.finish(cam,"Cam")
	# Each telescoping strut is solved from the fixed sill and the moving lug.
	var fixed := Vector3(x*.85,.052,z1-.058)
	var lug := Vector3(x,underside-.01,z1-.042)
	if _frame==0:
		fixed.x = signf(x)*(_half-.052)
		lug.x = signf(x)*(_half-.203)
	else:
		fixed = Vector3(-_half+.047,.048,pivot.z-signf(angle)*.107)
		lug = Vector3(fixed.x,underside-.008,pivot.z-signf(angle)*.279)
	var sleeve := Fab.beam(self,fixed,lug,.015,_m.anodized)
	var stage := Fab.beam(self,fixed,lug,.012,_m.steel)
	var plunger := Fab.beam(self,fixed,lug,.009,_m.nickel)
	_jacks.append([leaf,fixed,lug-pivot,sleeve,plunger,fixed.distance_to(lug)*.76,stage])
	shell.panel(_m.steel,fixed,Vector3(.038,.043,.042),.008,.003)
	cover.panel(_m.steel,lug-pivot,Vector3(.044,.03,.04),.007,.003)
	cover.finish(leaf,"HoneycombLid")

func _condenser(shell):
	var z0 := _end+.14
	var span := _outlet-z0
	var w := _half*.718
	var n:int = [4,5,4][_frame]+_tier
	shell.panel(_m.seal,Vector3(0,.018,z0+span*.5),Vector3(2*w+.014,.02,span),.014,.004)
	for i in 12:
		var x := (i-5.5)*w*.153
		shell.panel(_m.anodized,Vector3(x,.070,z0+span*.5),Vector3(.012,.091,span),.002,.001)
	for s:float in [-1.0,1.0]:
		shell.panel(_m.steel,Vector3(s*w,.5*_height,z0+span*.5),Vector3(.014,_height-.03,span),.005,.002)
	for i in n:
		var pitch := span/n
		var p := Vector3(0,_height-.014,z0+pitch*i+.009)
		var vane := Fab.hinge(self,p)
		var blade := Geometry.new()
		blade.panel(_m.trim if _tier<3 else _m.paint,Vector3(0,0,pitch*.39),Vector3(w*2-.009,.023,pitch*.95),.012,.003)
		blade.rod(_m.rim,Vector3(-w,.008,pitch*.79),Vector3(w,.008,pitch*.79),.005,8)
		blade.rod(_m.anodized,Vector3(-w-.01,0,0),Vector3(w+.01,0,0),.012,10)
		blade.finish(vane,"Vane")
		_shutters.append(vane)

func _cartridge(shell):
	_carriage = Fab.hinge(self,Vector3.ZERO)
	var rack := Geometry.new()
	var mid := .5*(_end+START)
	var span := _end-START
	var w := _half-.081
	var h := _height-_crown-.085
	rack.panel(_m.anodized,Vector3(0,.053,mid),Vector3(2*w,.035,span-.177),.034,.006)
	for s:float in [-1.0,1.0]:
		for k in 2:
			var pin := Vector3(s*(w-.017),.031,mid+(k-.5)*(span-.244))
			shell.rod(_m.steel,pin,pin+Vector3.UP*.081,.017)
			var slide := Fab.beam(self,pin,pin+Vector3.UP*.078,.013,_m.nickel)
			_rails.append([slide,pin])
			rack.ring(_m.gold,pin+Vector3.UP*.046,Vector3.UP,.026,.017,.018,14)
		for k in 2:
			var x := s*(w-.018-.023*k)
			rack.pipe(_m.bronze if k==0 else _m.gold,[Vector3(x,.082,START+.21),
				Vector3(x,h,START+.268),Vector3(x,h,_end-.30),
				Vector3(x*.9,h-.008,_end-.245),Vector3(x*.7,.076,_end-.205)],.009)
		for k in 4:
			var z := lerpf(START+.32,_end-.31,float(k)/3.0)
			rack.panel(_m.steel,Vector3(s*(w-.031),h,z),Vector3(.058,.028,.022),.006,.003)
	for j in 2+int(_tier>=3):
		var count := 2+int(_tier>=3)
		var pitch := (span-.77)/count
		var z := START+.15+(j+.5)*pitch
		rack.panel(_m.liner,Vector3(0,h-.023,z),Vector3(w*1.52,.068,pitch-.022),.022,.005)
		for k in 12:
			var q := Vector3((k-5.5)*w*.105,h+.017,z)
			rack.panel(_m.steel,q,Vector3(.012,.021,pitch-.062),.003,.001)
		rack.panel(_m.gold,Vector3(0,h+.018,z+pitch*.345),Vector3(w*.41,.008,.019),.004,.001)
	var r := minf(.184,w*.7)
	var center := Vector3(0,h+.006,_end-.402)
	rack.rod(_m.seal,center-Vector3.UP*.043,center-Vector3.UP*.024,r,32)
	rack.ring(_m.steel,center,Vector3.UP,r+.013,r,.052,38)
	rack.ring(_m.gold,center+Vector3.UP*.014,Vector3.UP,r+.018,r+.008,.009,38)
	rack.finish(_carriage,"ReplaceableCore")
	_worklight = OmniLight3D.new()
	_worklight.position = Vector3(0,_height+.145,mid)
	_worklight.omni_range = .88
	_worklight.light_color = Color("daefff")
	_worklight.light_energy = 0.0
	_worklight.light_cull_mask = 1
	_carriage.add_child(_worklight)
	_rotor = Fab.hinge(_carriage,center)
	var impeller := Geometry.new()
	impeller.rod(_m.anodized,Vector3.DOWN*.021,Vector3.UP*.015,.044,20)
	impeller.rod(_m.nickel,Vector3.UP*.015,Vector3.UP*.022,.018,6)
	var blades:int = [12,15,11][_frame]+_tier
	for k in blades:
		var blade := func(u:float,t:float)->Vector3:
			var a := TAU*k/blades + t*.48 - u*.105
			var radius := lerpf(.04,r-.006,t)
			return Vector3(radius*cos(a),u*.012*cos(t*1.28),radius*sin(a))
		impeller.patch(_m.steel,blade,-1,1,0,1,2,5)
	impeller.finish(_rotor,"CentrifugalFan")

func _jack(rod:MeshInstance3D, a:Vector3, b:Vector3, r:float):
	var axis := b-a
	rod.position = .5*(a+b)
	rod.quaternion = Quaternion(Vector3.UP,axis.normalized())
	rod.scale = Vector3(r,axis.length(),r)

func coupling(_side:int) -> Transform3D:
	var pad:=Vector3(0.,_height-_crown-.06,.5*(_end+START)-.18)
	return _carriage.global_transform.translated_local(pad)

func readout() -> String:
	var angle:float = _doors[0][0].quaternion.get_angle()
	if angle>PI:angle=TAU-angle
	return "舱门 %.1f°    /    散热风扇 %d rpm"%[rad_to_deg(angle),roundi(_rpm*60./TAU)]

func drive(dt:float, _activity:float, power:float, cycle:float, fitting:float):
	var response:float = .026*_tier + [.0,.021,-.015][_frame]
	var unlock := smoothstep(.025,.225-response*.35,power)
	var opening := smoothstep(.23,.497-response*.33,power)
	var breath := smoothstep(.503,.743-response*.36,power)
	var load := smoothstep(.746,.993-response*.28,power)
	var exchange := 0.0
	if fitting>=0.0:
		unlock = smoothstep(0.0,.091,fitting)*(1.0-smoothstep(.793,.903,fitting))
		opening = smoothstep(.084,.236,fitting)*(1.0-smoothstep(.603,.804,fitting))
		exchange = smoothstep(.218,.42,fitting)*(1.0-smoothstep(.42,.629,fitting))
		breath = opening
		load = smoothstep(.715,.836,fitting)*(1.0-smoothstep(.856,.994,fitting))
	for lock in _locks:
		var cam:Node3D = lock[0]
		cam.rotation.y = PI*.5*unlock
		cam.position.y = lock[1]+unlock*.008
	for i in _doors.size():
		var entry:Array = _doors[i]
		var leaf:Node3D = entry[0]
		var ratio := smoothstep(i*.06,1.0,opening)
		# Maintenance detent goes just beyond vertical: the full drawer and
		# both guide blocks clear the hinges during the extraction stroke.
		var arc:float = 1.61*signf(entry[2]) if fitting>=0.0 else entry[2]
		leaf.quaternion = Quaternion(entry[1],arc*ratio)
	for jack in _jacks:
		var anchor:Vector3 = jack[1]
		var tip:Vector3 = jack[0].transform*jack[2]
		var collar:Vector3 = anchor+anchor.direction_to(tip)*jack[5]
		var stage := collar.lerp(tip,.50)
		_jack(jack[3],anchor,collar,.015)
		_jack(jack[6],collar,stage,.012)
		_jack(jack[4],stage,tip,.009)
	_carriage.position.y = exchange*(.273+.018*_tier)
	_worklight.light_energy = opening*.148
	_worklight.visible = opening>.02
	for rail in _rails:
		var slide:MeshInstance3D = rail[0]
		var length := .078+_carriage.position.y
		slide.position = rail[1]+Vector3.UP*(length*.5)
		slide.scale.y = length
	for i in _shutters.size():
		var lead := float(i)/_shutters.size()
		var sweep := .16*lead if _frame!=2 else .16*absf(lead*2.0-1.0)
		var flex := .024*sin(3.4*cycle+lead*1.8) if _tier==4 and fitting<0.0 else 0.0
		_shutters[i].rotation.x = -(1.02+flex-.08*_frame)*smoothstep(sweep,1.0,breath)
	for stage in _bleeds:
		# The fifth series balances the two banks of bleed doors against
		# each other as the proof load moves from web to web.
		var trim:float = .14*load*stage[3]*sin(3.4*cycle+.76*stage[2])
		var drop := smoothstep(.21+.11*stage[2],1.0,breath)*(.87+trim)
		stage[0].basis = stage[1]*Basis(Vector3.RIGHT,-drop)
	var target:float = breath*([21.0,26.0,18.0][_frame]+_tier*2.5)
	_rpm = lerpf(_rpm,target,1.0-exp(-dt*(4.8+_tier*.81))) if dt>0.0 else target
	_rotor.rotation.y = wrapf(_rotor.rotation.y+dt*_rpm,0.0,TAU)
	if load!=_last_gauge:
		_m.skin.set_shader_parameter("gauge",load)
		_last_gauge = load
	if load>0.0:
		_m.skin.set_shader_parameter("phase",cycle)
