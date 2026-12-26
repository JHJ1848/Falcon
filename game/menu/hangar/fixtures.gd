extends Node3D
## Shop equipment is independent of ownership. Every head uses an attachment
## on a moving subassembly. Re-acquire the socket at each frame, including the
## exact frame that replaces a node, rather than tracking a dead instance.
const Gear = preload("res://menu/hangar/gear.gd")
const Fab = preload("res://menu/hangar/fabrication.gd")
const Shop = preload("res://menu/hangar/service_geometry.gd")
const TIMING = {
	# entry, loaded, unload, clear
	0:Vector4(.00,.16,.696,.835),
	1:Vector4(.00,.14,.68,.89),
	2:Vector4(.00,.14,.69,.882),
	3:Vector4(.09,.24,.60,.747),
	5:Vector4(.19,.307,.56,.70),
	6:Vector4(.00,.163,.69,.87)
}
const PIVOT = Vector3(.182,-.071,0)
const STEPS = [
	["释放喷口卡环","抽换喷口总成","压合导向环","喷口锁定　·　试点火"],
	["释放舵面锁销","吊装控制舵面","复位液压连杆","舵面锁定"],
	["展开翼面机构","更换翼尖与舵面","收拢翼面机构","翼面锁定"],
	["开启检修口","更换设备架","检修盖板闭合","锁扣就位"],
	["开启舱盖","更换仪表总成","校准瞄准系统","航电自检"],
	["开启雷达罩","抽换雷达阵列","锁紧阵列滑架","雷达罩闭合"],
	["释放油箱卡箍","吊装保形油箱","压紧密封接口","油路锁定"],
	["定位涂覆头","沉积吸波材料","封边固化","涂层复检"]
]
# Each mesh is shared by both sides, with vertex colours and PBR channels in
# a single draw. There is no tooling in paint previews, tests or flights.
static var _stock := {}
var contact_patch:=Vector3.ZERO
var _slot := -1
var _stations := []
var _meshes:Array[GeometryInstance3D] = []
var _graphite := Fab.metal(Color("222a2e"),.35,.55)
var _enamel := Fab.metal(Color("485359"),.58,.37)
var _caution := Fab.metal(Color("dd8c32"),.23,.35)
var _nickel := Fab.metal(Color("b5babb"),.84,.25)
var _chrome := Fab.metal(Color("8f969c"),.88,.18)

static func phase(part:int, t:float) -> String:
	var step := 0 if t<.227 else (1 if t<.552 else (2 if t<.79 else 3))
	return STEPS[part][step]

func prepare(slot:int) -> void:
	contact_patch=Vector3.ZERO
	hide()
	if _slot==slot:return
	for child in get_children():child.free()
	_meshes.clear()
	_stations.clear()
	_slot=slot
	if not TIMING.has(slot):return
	var count:=1 if slot in [3,5] else 2
	for i in count:
		var joint:=Fab.hinge(self,Vector3.ZERO)
		var rack:={"joint":joint,"clamps":[]}
		if slot in [1,3,6]:
			_part(joint,slot)
			for s:float in [-1.,1.]:
				# Two wire falls run to the gantry above the field of view.
				var at:=Vector3(s*.021,.22,0)
				Fab.beam(joint,at,at+Vector3.UP*32.,.009,_enamel)
		else:
			var foot:=Fab.hinge(self,Vector3.ZERO)
			rack.foot=foot
			_part(foot,8)
			foot.rotation.y=PI*.5 if slot==2 else 0.
			rack.piston=Fab.beam(self,Vector3.ZERO,Vector3.UP,.039,_chrome,24)
			rack.barrel=Fab.beam(self,Vector3.ZERO,Vector3.UP,.064,_enamel,24)
			rack.collar=_part(self,9)
			rack.head=Fab.hinge(joint,Vector3.ZERO)
			_part(rack.head,slot)
			if slot==0:
				for s:float in [-1.,1.]:
					var pivot:=Fab.hinge(rack.head,PIVOT*Vector3(s,1.,1.))
					_part(pivot,10)
					rack.clamps.append(pivot)
		_stations.append(rack)
	for piece in find_children("*","GeometryInstance3D",true,false):
		_meshes.append(piece)

func drive(slot:int, unit:Node3D, t:float) -> void:
	if _slot!=slot:prepare(slot)
	if _stations.is_empty():return
	contact_patch=Vector3.ZERO
	var path:Vector4=TIMING[slot]
	var lift:=smoothstep(path.x,path.y,t)*(1.-smoothstep(path.z,path.w,t))
	var alpha:=smoothstep(path.x,path.x+.041,t)*(1.-smoothstep(path.w-.051,path.w,t))
	visible=alpha>.001
	if not visible:return
	for piece in _meshes:piece.transparency=1.-alpha
	for i in _stations.size():
		var rack:Dictionary=_stations[i]
		var pose:Transform3D=unit.coupling(i)
		var joint:Node3D=rack.joint
		var contact:=pose.origin
		if not rack.has("foot"):
			# Descend rapidly to a slow final approach. A swivel shoe keeps
			# the hoist vertical on sloped tanks and on the sloping dorsal bay.
			joint.position=contact+Vector3.UP*(1.-lift)*(3.1 if slot==3 else 4.2)
			joint.get_child(0).basis=pose.basis
			continue
		var foot:Node3D=rack.foot
		foot.position=Vector3(contact.x,Gear.DECK,contact.z)
		contact_patch=Vector3(absf(contact.x),contact.z,alpha)
		joint.position=contact
		joint.position.y=lerpf(Gear.DECK+.638,contact.y,lift)
		rack.head.basis=pose.basis
		var length:=joint.position.y-Gear.DECK-.15
		# A walking hydraulic trunnion. Each larger cylinder overlaps its
		# neighbour, and the piston never emerges below the pressure gland.
		var lower:=.156+.389*length
		rack.barrel.scale.y=lower
		rack.barrel.position=foot.position+Vector3.UP*(.08+lower*.5)
		rack.piston.scale.y=length-lower+.06
		rack.piston.position=foot.position+Vector3.UP*(.05+.5*(length+lower))
		rack.collar.position=foot.position+Vector3.UP*(.08+lower)
		for arm:Node3D in rack.clamps:
			# The two eccentric jaws close on the flange before extraction.
			var side:=signf(arm.position.x)
			var closed:=smoothstep(.43,.997,lift)
			arm.basis=Basis(Vector3.BACK,-side*.53*(1.-closed)).scaled_local(Vector3(side,1.,1.))

func _part(parent:Node3D, kind:int) -> MeshInstance3D:
	if _stock.has(kind):return Fab.mesh_node(parent,_stock[kind],null)
	var b:=Shop.new()
	match kind:
		0,2,5:_shoe(b,kind)
		1,3,6:_sling(b,kind)
		8:_base(b)
		9:
			b.ring(_nickel,Vector3.ZERO,Vector3.UP,.077,.039,.071)
			b.ring(_graphite,Vector3.UP*.033,Vector3.UP,.067,.038,.017)
			b.ring(_caution,Vector3.DOWN*.028,Vector3.UP,.081,.061,.029)
		10:_jaw(b)
	var piece:=b.finish(parent,["FlangeBeam","FinGrab","WingStand","BusHarness","","ArrayFork","TankSling","","Carriage","PistonGland","Clamshell"][kind])
	_stock[kind]=piece.mesh
	return piece

func _shoe(b:Shop, kind:int) -> void:
	var width:=.495 if kind==0 else (.165 if kind==2 else .353)
	b.rod(_graphite,Vector3.DOWN*.164,Vector3.DOWN*.066,.062,20)
	b.ring(_nickel,Vector3.DOWN*.125,Vector3.UP,.069,.045,.029)
	b.panel(_enamel,Vector3.DOWN*.078,Vector3(width,.072,.135),.024,.009)
	for s:float in [-1.,1.]:
		if kind==0:
			var center:=PIVOT*Vector3(s,1,1)
			b.rod(_nickel,center-Vector3.BACK*.082,center+Vector3.BACK*.082,.037,16)
			b.fastener(_nickel,_graphite,center+Vector3.BACK*.081,Vector3.BACK,.024)
		else:
			var center:=Vector3(width*.31*s,-.038,0)
			b.panel(_caution,center,Vector3(.072,.035,.081),.014,.004)
			b.panel(_graphite,center+Vector3.UP*.028,Vector3(.067,.027,.070),.01,.004)
			b.fastener(_nickel,_graphite,center+Vector3.BACK*.041,Vector3.BACK)
		b.panel(_caution,Vector3(0,-.076,s*.069),Vector3(width*.43,.045,.005),.001,.001)
	if kind==0:
		b.panel(_graphite,Vector3.DOWN*.023,Vector3(.215,.048,.092))

func _jaw(b:Shop) -> void:
	# A roll-formed semicircular saddle with separate elastomer pads and
	# pressure steps. Build the starboard casting about its hinge pin.
	var start:=-PIVOT+Vector3.UP*.901
	for j in 22:
		var phi:=lerpf(.174,1.19,(j+.5)/22.)
		var axes:=Basis(Vector3.BACK,phi)
		b.panel(_enamel,start-axes.y*.974,Vector3(.048,.081,.108),.002,.003,axes)
		b.panel(_caution,start-axes.y*.977+Vector3.BACK*.055,Vector3(.048,.038,.009),.002,.002,axes)
		if j%4==2:
			b.fastener(_nickel,_graphite,start-axes.y*.977+Vector3.BACK*.06,Vector3.BACK,.016)
	for a:float in [.284,.665,1.106]:
		var axes:=Basis(Vector3.BACK,a)
		b.panel(_nickel,start-axes.y*.936,Vector3(.151,.031,.144),.009,.005,axes)
		b.panel(_graphite,start-axes.y*.913,Vector3(.127,.03,.115),.007,.004,axes)

func _base(b:Shop) -> void:
	b.panel(_graphite,Vector3.UP*.037,Vector3(.55,.071,.462),.068,.008)
	b.panel(_enamel,Vector3.UP*.078,Vector3(.494,.047,.428),.055,.007)
	b.ring(_graphite,Vector3.UP*.12,Vector3.UP,.133,.058,.062)
	b.ring(_nickel,Vector3.UP*.149,Vector3.UP,.094,.062,.031)
	b.ring(_enamel,Vector3.UP*.267,Vector3.UP,.093,.061,.177)
	b.ring(_caution,Vector3.UP*.344,Vector3.UP,.098,.073,.047)
	b.ring(_nickel,Vector3.UP*.382,Vector3.UP,.082,.061,.037)
	for s:float in [-1.,1.]:
		b.rod(_enamel,Vector3(.198*s,.132,0),Vector3(.043*s,.331,0),.029,12)
		b.rod(_graphite,Vector3(.203*s,.142,-.049),Vector3(.203*s,.142,.049),.047,14)
		b.fastener(_nickel,_graphite,Vector3(.203*s,.142,.049),Vector3.BACK,.024)
		b.pipe(_nickel,[Vector3(.156*s,.098,.111),Vector3(.137*s,.211,.111),
			Vector3(.055*s,.286,.11),Vector3(.04*s,.29,.078)],.009)
		for k:float in [-1.,1.]:
			var p:=Vector3(.177*s,.104,.15*k)
			b.fastener(_nickel,_graphite,p,Vector3.UP,.022)
			b.rod(_graphite,p+Vector3(.045*s,-.052,-.046),p+Vector3(.045*s,-.052,.046),.051,20)
		for j in 5:
			b.panel(_caution,Vector3((j-2)*.06,.069,.219*s),Vector3(.032,.041,.026),.004,.002,Basis(Vector3.BACK,.38))

func _sling(b:Shop, kind:int) -> void:
	var spread:=.39 if kind==6 else (.211 if kind==3 else .115)
	var width:=.115 if kind==1 else .176
	var top:=Vector3.UP*.214
	b.rod(_enamel,top-Vector3.RIGHT*.063,top+Vector3.RIGHT*.063,.046,20)
	b.ring(_caution,top,Vector3.RIGHT,.061,.034,.08,18)
	b.panel(_enamel,Vector3.UP*.095,Vector3(.083,.063,spread*2.+.07),.015,.005)
	for s:float in [-1.,1.]:
		var pad:=Vector3(0,.038,s*spread)
		b.rod(_nickel,top,pad+Vector3.UP*.065,.014)
		b.panel(_caution,pad,Vector3(width,.049,.095),.014,.005)
		b.panel(_graphite,pad-Vector3.UP*.027,Vector3(width*.89,.03,.082),.012)
		for d:float in [-1.,1.]:
			b.fastener(_nickel,_graphite,pad+Vector3(.058*d,.025,0),Vector3.UP)
			if kind==1:
				b.panel(_graphite,pad+Vector3(.041*d,-.021,0),Vector3(.026,.127,.07),.006,.002)
			if s<0.:continue
			var center:=Vector3(.044*d,.108,0)
			b.panel(_caution,center,Vector3(.014,.031,spread*1.71),.003)
			b.rod(_enamel,top+Vector3(.049*d,0,0),center,.021)
			b.fastener(_nickel,_graphite,top+Vector3(.063*d,0,0),Vector3.RIGHT*d,.025)
