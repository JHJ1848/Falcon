extends Node3D
const Assembly=preload("res://menu/hangar/assembly.gd")
## Hangar empennage (1) and lifting surfaces (2). Mirrored station lofts replace
## the stock shell, including the merged KX canard / rudder and VX drag doors.
## No change is made to flight meshes, their shared resources or flight physics.

const Fab = preload("res://menu/hangar/fabrication.gd")
const Loft = preload("res://menu/hangar/aero_loft.gd")
const Glove = preload("res://menu/hangar/aero_glove.gd")
const Plan = preload("res://menu/hangar/aero_plan.gd")
const Finish = preload("res://career/aircraft_finish.gd")
const StudioFinish = preload("res://menu/hangar/finish.gd")
const Rib = Loft.Rib
const SKIN = preload("res://menu/hangar/aero_surface.gdshader")
const FLOW = preload("res://menu/hangar/aero_flow.gdshader")
const CATALOG = preload("res://menu/catalog.json")

enum { YAW, RUDDER_TAB, STABILATOR, SPLIT, FLAP, ROLL, SLAT, BRAKE, TIP, TRIM, LOCK, DRAG_TAB }

class Joint:
	var kind:int
	var node:Node3D
	var a:Vector3
	var b:Vector3
	var gain:float
	var travel:Vector3
	var angle := 0.
	var velocity := 0.
	var offset := Vector3.ZERO

class Jack:
	var source:Vector3
	var end:Vector3
	var joint:Joint
	var cylinder:MeshInstance3D
	var shaft:MeshInstance3D
	var length:float

class Half:
	var side:float
	var mount:Node3D
	var canard:Node3D
	var glove:Glove
	var joints:Array[Joint] = []
	var links:Array[Jack] = []
	var strained:Array[MeshInstance3D] = []
	var flex := Vector3.ZERO
	var emitter:Vector3
	var trailed:Joint
	var pickup:Joint
	var seat:Vector3
	var wake:MeshInstance3D
	var sheet:MeshInstance3D
	var material:ShaderMaterial
	var sheet_material:ShaderMaterial

const READOUT = {
	YAW:"方向舵",RUDDER_TAB:"调整片",STABILATOR:"平尾",SPLIT:"分裂舵",
	FLAP:"襟翼",ROLL:"副翼",SLAT:"前缘缝翼",BRAKE:"减速板",TIP:"翼尖",TRIM:"配平片",
	LOCK:"锁销",DRAG_TAB:"阻力片"
}
var _halves:Array[Half] = []
var _paint:ShaderMaterial
var _frame:int
var _tail:bool
var _tier:int
var _parked := false
var _bending := 0.
var _velocity := 0.
var _sweep := 0.
var _last_clock := -1.
var _detent := 0.
var _authority:float
var _response:float
var _efficiency:float

func setup(ship:Node3D, frame:int, slot:int, level:int, palette:Array, jobs:=Assembly.new()) -> void:
	_frame = frame
	_tail = slot==1
	_tier = level
	# The demonstration reads the installed catalog row. Never feed the
	# virtual rig back into the player's controls, statistics or credits.
	var rows:Array = CATALOG.data[frame].parts[slot].levels
	var stats:Array = rows[level-1].stats
	var initial:Array = rows[0].stats
	_authority = lerpf(1.,float(stats[0].current)/float(initial[0].current),.64)
	_response = float(stats[1].current)*(.39 if _tail else .35)
	_efficiency = float(stats[2].current)/float(initial[2].current)
	_make_finish(palette)
	for s:float in [-1.,1.]:
		var h := Half.new()
		_halves.append(h)
		h.side = s
		var side := "L" if s<0. else "R"
		h.mount = Fab.hinge(self,Vector3.ZERO)
		h.mount.name = ("Empennage" if _tail else "Wing")+side
		var stock := ["Yaw","Rudder","Stabilator"] if _tail else ["Wing","Flap"]
		for part:String in stock:
			var old := ship.find_child(part+side,true,false)
			if old:
				old.visible = false
		if not _tail:
			h.canard = ship.find_child("Foreplane"+side,true,false) as Node3D
			if h.canard:
				h.canard.basis = Basis.IDENTITY
			if frame==0:
				for prefix in ["Clutch","Shield"]:
					var old_glove:=ship.find_child(prefix+side,true,false)
					if old_glove:old_glove.hide()
				h.glove=Glove.new()
				h.glove.build(self,s,_tier,_paint,jobs)
			_wing(h,jobs)
		elif _frame==2:
			_drag_rudder(h,jobs)
		else:
			_fin(h,jobs)
			if _frame==0:jobs.add(_stabilator.bind(h))
		jobs.add(_flow.bind(h))
	jobs.add(drive.bind(0.,0.,0.,0.,-1.))

func repaint(palette:Array) -> void:
	# Changing inventory markings must not recut wings or disturb a hinge.
	for i in 4:
		_paint.set_shader_parameter(["base_paint","panel_paint","edge_paint","trim_paint"][i],palette[i])
	_paint.set_shader_parameter("cured_paint",palette[4] if palette.size()>4 else palette[0])
	_paint.set_shader_parameter("livery",int(palette[5]) if palette.size()>5 else 0)
	var number := int(palette[6]) if palette.size()>6 else -1
	_paint.set_shader_parameter("serial",Finish._serial(_frame,number))

func _make_finish(palette:Array) -> void:
	_paint = ShaderMaterial.new()
	_paint.shader = SKIN
	_paint.set_meta("aero_shell",true)
	repaint(palette)
	_paint.set_shader_parameter("airframe",_frame)
	_paint.set_shader_parameter("tier",_tier)
	_paint.set_shader_parameter("tail",_tail)
	_paint.set_shader_parameter("fin_height",Plan.fin_top(_frame,_tier))
	_paint.set_shader_parameter("span",Plan.wing(_frame,_tier,1.)[-1].nose.x)
	_paint.set_shader_parameter("grain",StudioFinish.pack_surfaces())
	# Cut stencil: tread exclusion / service identifier. No font dependency.
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="180" height="60">'
	svg += '<g fill="none" stroke="white" stroke-width="3"><path d="M4 50L29 8l25 42zM29 23v12m0 4v4M66 30V11l11 19V11M83 11h11v19H83zM118 11h-11v9h11v10h-11M123 11h13m-6 0v19M151 11h-10v19h10m-10-10h9M157 30V11h11v10h-11"/></g>'
	svg += '<path fill="white" d="M65 39h106v2H65zM65 45h52v2H65zM122 45h34v2h-34zM65 51h19v2H65zM89 51h35v2H89z"/></svg>'
	var mask := Image.new()
	if mask.load_svg_from_string(svg,2.)==OK:
		mask.convert(Image.FORMAT_R8)
		mask.generate_mipmaps()
		_paint.set_shader_parameter("placard",ImageTexture.create_from_image(mask))

func _surface(h:Half, shape:Loft, joint:Joint=null) -> MeshInstance3D:
	var bend := h.flex
	var model := Fab.mesh_node(joint.node if joint else h.mount,shape.bake(bend),_paint)
	if bend.z>0.:
		model.extra_cull_margin = bend.z+.04
		h.strained.append(model)
	return model

func _joint(h:Half, type:int, a:Vector3, b:Vector3, travel:Vector3, gain:=1., parent:Joint=null) -> Joint:
	var j := Joint.new()
	j.kind = type
	j.a = a
	j.b = b
	j.gain = gain
	j.travel = travel
	j.node = Fab.hinge(parent.node if parent else h.mount,Vector3.ZERO)
	h.joints.append(j)
	return j

# Each link has fixed-length sleeves with milled end stops. The visible ram
# slides through the gland, continuously tracking both clevis positions.
func _jack(h:Half, j:Joint, still:Loft, moving:Loft, a:Vector3, b:Vector3, n:Vector3, r:float):
	var jack := Jack.new()
	jack.source = a+n*r*1.55
	jack.end = b+n*r*1.55
	jack.joint = j
	var axis := (j.b-j.a).normalized()
	still.pin(a-n*r,jack.source,r*1.32,Loft.STEEL,r*.83)
	moving.pin(b-n*r,jack.end,r*1.32,Loft.STEEL,r*.83)
	still.bearing(jack.source,axis,r*1.25,r*3.9)
	moving.bearing(jack.end,axis,r*1.15,r*3.35)
	var d := jack.source.distance_to(jack.end)
	var shell := Loft.new()
	var z := Vector3.BACK*d
	shell.pin(Vector3.ZERO,z*.49,r,Loft.STEEL,r*.92,16)
	shell.pin(z*.065,z*.103,r*1.085,Loft.TITANIUM)
	shell.pin(z*.397,z*.423,r*1.02,Loft.OXIDE)
	shell.pin(z*.47,z*.537,r*1.087,Loft.ALLOY,r*.87)
	shell.pin(z*.537,z*.553,r*.78,Loft.SEAL)
	jack.cylinder = Fab.mesh_node(h.mount,shell.bake(),_paint)
	var rod := Loft.new()
	rod.pin(Vector3.ZERO,Vector3.BACK,r*.51,Loft.ALLOY,-1.,16)
	jack.shaft = Fab.mesh_node(h.mount,rod.bake(),_paint)
	jack.length = d
	h.links.append(jack)

func _piano(still:Loft, moving:Loft, a:Vector3, b:Vector3, r:float):
	var axis := (b-a).normalized()
	still.pin(a,b,r*.656,Loft.ALLOY,-1.,14)
	for i in 3:
		var c := a.lerp(b,.11+.39*i)
		var h := axis*minf(.067,a.distance_to(b)*.049)
		still.pin(c-h*1.62,c-h*.47,r,Loft.STEEL)
		moving.pin(c-h*.43,c+h*.43,r*1.09,Loft.TITANIUM)
		still.pin(c+h*.47,c+h*1.62,r,Loft.STEEL)

func _wing(h:Half,jobs:Assembly):
	var ribs := Plan.wing(_frame,_tier,h.side)
	var fixed := Loft.new()
	var start:float = [3.57,2.97,6.182][_frame]
	h.flex = Vector3(start,1./(absf(ribs[-1].nose.x)-start),[.322,.197,.431][_frame])
	var last := ribs.size()-2
	var first := 3 if _frame==2 else 1
	for i in ribs.size()-1:
		jobs.add(_wing_bay.bind(h,ribs,fixed,i,last,first))
	jobs.add(_surface.bind(h,fixed))
	jobs.add(_condensation.bind(h,ribs,first))

func _wing_bay(h:Half,ribs:Array[Rib],fixed:Loft,i:int,last:int,first:int):
	var a := ribs[i]
	var b := ribs[i+1]
	var rear := Vector2(Plan.hinge(_frame,i,_tier),Plan.hinge(_frame,i+1,_tier))
	var gap := Vector2(.006/a.chord,.006/b.chord)
	var leading:Vector2 = Vector2.ONE*[.088,.069,.071][_frame]
	if i==last:
		_tip(h,fixed,a,b)
		return
	# Later marks add a travelling droop nose. The leading edge and
	# slot are independent from the flaperons at the trailing edge.
	if i>=first and _tier>=3:
		_slat(h,fixed,a,b,leading,gap,i-first)
	else:
		fixed.loft(a,b,Vector2.ZERO,leading,Loft.EDGE,Vector2(-1,1),4,8)
	fixed.loft(a,b,leading+gap*.21,rear-gap,Loft.SKIN if i%2 else Loft.PANEL)
	if i>=first and (i<first+2 or _tier>=4):
		_trailing(h,fixed,a,b,rear,gap,i-first)
	elif i==0 or _frame!=2:
		fixed.loft(a,b,rear,Vector2.ONE,Loft.FLAP,Vector2(-1,1),4,9)
	# The matching inner VX cut-outs belong to the tail unit.
	if i==first or (i==first+1 and _tier>=4):
		_brake(h,fixed,a,b,i==first)
	if i==1:
		_dorsal(h,fixed,a,b)

func _trailing(h:Half, fixed:Loft, a:Rib, b:Rib, seam:Vector2, gap:Vector2, order:int):
	var part := Loft.new()
	var p := a.point(seam.x)
	var q := b.point(seam.y)
	var j := _joint(h,FLAP if order==0 else ROLL,p,q,Vector3.BACK*(.155-.021*order),1.-.18*order)
	var rail := Vector2.ONE
	var tab := _tier==5 and order==1
	if tab:
		rail = seam.lerp(Vector2.ONE,.705)
		var trim := Loft.new()
		var tab_joint := _joint(h,TRIM,a.point(rail.x),b.point(rail.y),Vector3.BACK*.032,1.,j)
		trim.loft(a,b,rail+gap*.5,Vector2.ONE,Loft.TIP,Vector2(-1,1),5,7)
		_piano(part,trim,tab_joint.a,tab_joint.b,.012)
		_surface(h,trim,tab_joint)
	part.loft(a,b,seam+gap,rail-gap*.14,Loft.FLAP,Vector2(-1,1),6,11)
	_piano(fixed,part,p,q,.026 if order==0 else .019)
	var middle := a.between(b,.42)
	var cut := a.cut(b,seam,.42)
	_jack(h,j,fixed,part,middle.point(cut-.124,-1.),middle.point(cut+.114,-1.),Vector3.DOWN,.023 if order==0 else .017)
	_surface(h,part,j)

func _slat(h:Half, fixed:Loft, a:Rib, b:Rib, lip:Vector2, gap:Vector2, order:int):
	var slat := Loft.new()
	var p := a.point(lip.x)
	var q := b.point(lip.y)
	var j := _joint(h,SLAT,p,q,Vector3.FORWARD*.061,1.-.11*order)
	slat.loft(a,b,Vector2.ZERO,lip-gap*.76,Loft.EDGE,Vector2(-1,1),6,10)
	_piano(fixed,slat,p,q,.013)
	for u:float in [.18,.76]:
		var station := a.between(b,u)
		var start := station.point(lip.x-.032,-.42)
		slat.pin(start,start+Vector3.BACK*.196,.012,Loft.TITANIUM)
	_surface(h,slat,j)

func _brake(h:Half, fixed:Loft, inner:Rib, outer:Rib, inboard:bool):
	var a := inner.between(outer,.114)
	var b := inner.between(outer,.813 if inboard else .744)
	var front := Vector2(.348,.392)
	var aft := Vector2(.61,.596)
	var p := a.point(front.x,1.05)
	var q := b.point(front.y,1.05)
	var panel := Loft.new()
	var j := _joint(h,BRAKE,p,q,Vector3.UP*.062,1. if inboard else .68)
	# The recessed floor stays on the wing. The lid carries its own ribs.
	fixed.loft(a,b,front,aft,Loft.CARBON,Vector2(1.002,1.014),5,7)
	panel.loft(a,b,front,aft,Loft.BRAKE,Vector2(1.027,1.141),5,8)
	_piano(fixed,panel,p,q,.018)
	# The hinge is the zero stroke. Machine the stop rails, closeout ribs
	# and paired hydraulic clevises in that pose, then move the lid only.
	for u:float in [.064,.326,.674,.936]:
		var station:=a.between(b,u)
		var fore:=station.point(a.cut(b,front,u)+.016,1.023)
		var back:=station.point(a.cut(b,aft,u)-.012,1.023)
		var drop:=Vector3.DOWN*.013
		panel.pin(fore+drop,back+drop,.014,Loft.TITANIUM,.01,10)
		panel.pin(fore,back,.015,Loft.STEEL,.013,8)
		fixed.pin(fore+drop,back+drop,.017,Loft.ALLOY,.017,10)
	# Damper crossmember, with separate high-pressure and return lines.
	var first:=a.between(b,.091)
	var last:=a.between(b,.909)
	for step:float in [.444,.527,.571]:
		var start:=first.point(step,1.026)
		var end:=last.point(step,1.026)
		var lower:=Vector3.DOWN*.011
		panel.pin(start+lower,end+lower,.009,Loft.ALLOY)
		fixed.pin(start,end,.006,Loft.OXIDE if step<.5 else Loft.STEEL,-1.,8)
	var anchors:=[.506] if _tier<=2 or not inboard else [.219,.781]
	for span:float in anchors:
		var mid:=a.between(b,span)
		var foot:=mid.point(.416,1.016)
		var crown:=mid.point(.555,1.021)
		var r:=.023 if inboard else .019
		var up:=Vector3.UP*r
		var root:=foot-up*1.72
		var clevis:=crown-up*3.27
		_jack(h,j,fixed,panel,root,clevis,Vector3.UP,r)
		var axis:=(q-p).normalized()
		for side:float in [-1.,1.]:
			var lug:=axis*1.48*r*side
			panel.pin(crown+lug,clevis+lug+up*1.55,.017,Loft.STEEL,.015,10)
			fixed.pin(foot+lug-up*.7,foot+lug,.023,Loft.TITANIUM,-1.,10)
			var midline:=mid.point(.512,1.021)+lug
			panel.pin(midline,clevis+lug+up*1.55,.009,Loft.ALLOY)
	_surface(h,panel,j)

func _tip(h:Half, fixed:Loft, a:Rib, b:Rib):
	var tip := Loft.new()
	var stem := b.point(.42)-a.point(.42)
	var j := _joint(h,TIP,a.point(.14),a.point(.85),stem.normalized()*minf(.214,stem.length()*.43))
	tip.loft(a,b,Vector2.ZERO,Vector2(.172,.19),Loft.EDGE,Vector2(-1.,1.),7,8)
	tip.loft(a,b,Vector2(.172,.19),Vector2.ONE,Loft.TIP,Vector2(-1.,1.),7,12)
	var bead := b.point(.42)
	tip.pin(b.point(.062),bead,.026,Loft.STEEL,.034,16)
	tip.pin(bead,b.point(.68),.034,Loft.RED_LENS if h.side<0. else Loft.GREEN_LENS,.022,16)
	tip.pin(b.point(.68),b.point(.971),.022,Loft.CARBON,.006,12)
	for u:float in [.21,.66]:
		var pin := a.point(u)
		var tongue := b.point(u)-pin
		fixed.pin(pin-tongue*.191,pin+tongue*.567,.013,Loft.TITANIUM)
		tip.pin(pin,pin+tongue*.315,.019,Loft.STEEL,.016)
	if _tier>=2:
		# A small anti-vortex fence evolves into a faired endplate.
		var from := a.point(.21,1.)
		var to := b.point(.32,1.)
		var up := Vector3.UP*(.045+.021*_tier)
		if _frame==1:
			up = -up
			from = a.point(.21,-1.)
			to = b.point(.32,-1.)
		elif _frame==2:
			up *= .45
		var web := Rib.new(from,a.chord*.56,.026)
		var lip := Rib.new(from.lerp(to,.42)+up,a.chord*.287,.021)
		var normal := up.cross(Vector3.BACK).normalized()*h.side
		web.normal = normal
		lip.normal = normal
		tip.loft(web,lip,Vector2.ZERO,Vector2.ONE,Loft.PANEL,Vector2(-1,1),2,6)
	_surface(h,tip,j)
	h.trailed = j
	h.emitter = b.point(.91)
	h.pickup = j
	h.seat = a.between(b,.48).point(.53,-1.)

func _dorsal(h:Half, fixed:Loft, a:Rib, b:Rib):
	var start := a.between(b,.151)
	var stop := a.between(b,.634)
	var plate := Vector2(.166,.177)
	fixed.loft(start,stop,plate,Vector2(.304,.286),Loft.PANEL,Vector2(1.002,1.042),4,7)
	# Flush inlet slots with separate heat-treated lips. The broad VX uses
	# the longer parallel intake bank in place of its old single shell.
	var count := (6 if _frame==2 else 3)+mini(2,_tier-1)
	for n in count:
		var u := float(n)/count
		var low := Vector2(.179,.189)+Vector2(.113,.085)*u
		var high := low+Vector2(.054,.047)/count
		fixed.loft(start,stop,low,high,Loft.GRILLE,Vector2(1.052,1.073),2,2)
		fixed.pin(start.point(low.x,1.068),stop.point(low.y,1.068),.0052,Loft.ALLOY,-1.,8)
	if _tier>=2:
		# Retaining trunnion inside the rib, withdrawn during installation.
		var lock := Loft.new()
		var r := a.between(b,.762)
		var p := r.point(.274,1.)
		var j := _joint(h,LOCK,p,p+Vector3.UP,Vector3.UP*.029)
		fixed.pin(p-Vector3.UP*.017,p+Vector3.UP*.005,.045,Loft.SEAL,-1.,18)
		lock.pin(p-Vector3.UP*.084,p+Vector3.UP*.009,.027,Loft.STEEL,-1.,16)
		lock.pin(p+Vector3.UP*.009,p+Vector3.UP*.016,.023,Loft.TITANIUM,-1.,6)
		_surface(h,lock,j)

func _fin(h:Half,jobs:Assembly):
	var ribs := Plan.fin(_frame,_tier,h.side)
	var fixed := Loft.new()
	var cuts := [.59,.594,.654,.753,.811] if _frame==0 else [.493,.499,.618,.718,.811]
	var chord_gain := float(_tier-1)*.016
	# Register the unit number in the clear area of the fixed fin, between
	# the stiffener and hinge. The marked panel moves up with every variant.
	var center:=ribs[1].between(ribs[2],.617)
	var lane:float=(.371 if _frame==0 else .317)-chord_gain*.51
	var location:=center.point(lane)
	var slope:= (ribs[2].point(lane).z-ribs[1].point(lane).z)/(ribs[2].nose.y-ribs[1].nose.y)
	_paint.set_shader_parameter("registration",Vector3(location.z,location.y,slope))
	for i in ribs.size()-1:
		jobs.add(_fin_bay.bind(h,ribs,fixed,i,cuts,chord_gain))
	jobs.add(_fillet.bind(h,ribs,fixed))

func _fin_bay(h:Half,ribs:Array[Rib],fixed:Loft,i:int,cuts:Array,chord_gain:float):
	var a := ribs[i]
	var b := ribs[i+1]
	var edge := Vector2(.097,.116) if _frame==0 else Vector2(.073,.084)
	var hinge := Vector2(cuts[i]-chord_gain,cuts[i+1]-chord_gain)
	var gap := Vector2(.0065/a.chord,.0065/b.chord)
	if i==3:
		var cap := Loft.new()
		var slide := (b.point(.42)-a.point(.42)).normalized()*.127
		var mount := _joint(h,TIP,a.point(.12),a.point(.89),slide)
		cap.loft(a,b,Vector2.ZERO,edge,Loft.EDGE,Vector2(-1,1),3,8)
		cap.loft(a,b,edge,Vector2.ONE,Loft.TIP,Vector2(-1,1),4,11)
		for u:float in [.18,.685]:
			var p := a.point(u)
			var d := b.point(u)-p
			fixed.pin(p-d*.256,p+d*.71,.018,Loft.TITANIUM)
			cap.pin(p,p+d*.57,.024,Loft.STEEL,.02)
		# Dielectric antenna shoe and the flush tail-position light.
		cap.pin(b.point(.19),b.point(.66),.032,Loft.INSULATOR,.03,16)
		cap.pin(b.point(.66),b.point(.797),.03,Loft.RED_LENS,.019,16)
		h.pickup = mount
		h.seat = b.point(.43)+Vector3.UP*.027
		_surface(h,cap,mount)
		return
	fixed.loft(a,b,Vector2.ZERO,edge,Loft.EDGE,Vector2(-1,1),5,9)
	fixed.loft(a,b,edge,hinge-gap,Loft.SKIN,Vector2(-1,1),7,12)
	if i==0:
		fixed.loft(a,b,hinge,Vector2.ONE,Loft.PANEL,Vector2(-1,1),5,8)
		return
	# Each tier keeps its lower trim, hollow structure and swept upper
	# edge. At high grades an independently biased trim tab is nested.
	var blade := Loft.new()
	var p := a.point(hinge.x)
	var q := b.point(hinge.y)
	var j := _joint(h,YAW,p,q,Vector3.BACK*(.143 if i==1 else .12),1. if i==1 else .765)
	var rail := Vector2.ONE
	if (_tier>=3 and i==1) or _tier==5:
		rail = hinge.lerp(Vector2.ONE,.73)
		var tab := Loft.new()
		var trim := _joint(h,RUDDER_TAB,a.point(rail.x),b.point(rail.y),Vector3.BACK*.042,1. if i==1 else -.46,j)
		tab.loft(a,b,rail+gap*.63,Vector2.ONE,Loft.TIP,Vector2(-1,1),5,8)
		_piano(blade,tab,trim.a,trim.b,.012)
		_surface(h,tab,trim)
	blade.loft(a,b,hinge+gap,rail-gap*.215,Loft.FLAP,Vector2(-1,1),5,10)
	_piano(fixed,blade,p,q,.024)
	var pivot := a.between(b,.276)
	var cut := a.cut(b,hinge,.276)
	_jack(h,j,fixed,blade,pivot.point(cut-.124,1.),pivot.point(cut+.109,1.),pivot.normal,.021 if i==1 else .015)
	if _tier>=4 and i==1:
		pivot = a.between(b,.78)
		cut = a.cut(b,hinge,.78)
		_jack(h,j,fixed,blade,pivot.point(cut-.12,-1.),pivot.point(cut+.10,-1.),-pivot.normal,.016)
	_surface(h,blade,j)
	if i==2:
		h.emitter = a.between(b,.67).point(.999)
		h.trailed = j

func _fillet(h:Half,ribs:Array[Rib],fixed:Loft):
	# Conformal fillet from the engine spine to the actual canted spar.
	var low := ribs[0]
	var high := ribs[1].between(ribs[2],.221)
	var shoe := Rib.new(low.nose+Vector3.FORWARD*.185+Vector3.DOWN*.041,low.chord+.26,.487,low.normal)
	var shoulder := Rib.new(high.nose,high.chord,.254,high.normal)
	fixed.loft(shoe,shoulder,Vector2(.016,.061),Vector2(.797,.464),Loft.PANEL,Vector2(-1,1),6,11)
	if _tier>=2:
		# Stiffener strapped to the outboard face of the root.
		var doubler := ribs[1].between(ribs[2],.146+.028*_tier)
		fixed.loft(low,doubler,Vector2(.118,.141),Vector2(.413,.273),Loft.COLLAR,Vector2(1.014,1.114),6,11)
		fixed.pin(low.point(.213,1.18),doubler.point(.168,1.11),.018,Loft.TITANIUM,.008)
	if _tier==5:
		var ext := ribs[2].between(ribs[3],.44)
		fixed.loft(ribs[2],ext,Vector2(.22,.248),Vector2(.394,.365),Loft.INSULATOR,Vector2(1.023,1.09),3,7)
	_surface(h,fixed)

func _stabilator(h:Half):
	var ribs := Plan.stabilator(_tier,h.side)
	var base := Loft.new()
	var servo := Loft.new()
	var pivot := Vector3(2.338*h.side,-.202,3.988)
	var j := _joint(h,STABILATOR,pivot,pivot+Vector3.RIGHT,Vector3(.194*h.side,-.043,.048))
	base.pin(pivot-Vector3.RIGHT*.402,pivot+Vector3.RIGHT*.402,.089,Loft.STEEL,-1.,19)
	base.bearing(pivot+Vector3.RIGHT*.157*h.side,Vector3.RIGHT,.107,.181)
	for i in ribs.size()-1:
		var a := ribs[i]
		var b := ribs[i+1]
		var edge := Vector2(.135,.164)
		servo.loft(a,b,Vector2.ZERO,edge,Loft.EDGE,Vector2(-1,1),4,8)
		servo.loft(a,b,edge,Vector2.ONE,Loft.PANEL if i!=1 else Loft.SKIN,Vector2(-1,1),6,11)
	if _tier>=3:
		servo.loft(ribs[1],ribs[2],Vector2(.234,.286),Vector2(.477,.561),Loft.TIP,Vector2(1.01,1.103),6,7)
	var anchor := Vector3(2.523*h.side,-.338,3.536)
	_jack(h,j,base,servo,anchor,ribs[1].point(.6,-1.),Vector3.DOWN,.026)
	_surface(h,servo,j)
	_surface(h,base)

func _drag_rudder(h:Half,jobs:Assembly):
	# VX: horizontal split airbrakes; differential opening produces yaw,
	# equal motion gives pitch trim without introducing vertical fins.
	var ribs := Plan.wing(2,1,h.side)
	var fixed := Loft.new()
	var g := _tier-1
	for i in [1,2]:
		var original_a := ribs[i]
		var original_b := ribs[i+1]
		var a := Rib.new(original_a.nose,original_a.chord+g*(.064 if i==1 else .107),original_a.depth)
		var b := Rib.new(original_b.nose,original_b.chord+g*(.107 if i==1 else .042),original_b.depth)
		var hinge := Vector2(Plan.hinge(2,i,1)*original_a.chord/a.chord,Plan.hinge(2,i+1,1)*original_b.chord/b.chord)
		var lip := hinge+Vector2(.012/a.chord,.012/b.chord)
		for top:float in [-1.,1.]:
			jobs.add(_split_flap.bind(h,fixed,a,b,hinge,lip,i,top))
	jobs.add(_surface.bind(h,fixed))

func _split_flap(h:Half,fixed:Loft,a:Rib,b:Rib,hinge:Vector2,lip:Vector2,i:int,top:float):
	var part := Loft.new()
	var layers := Vector2(.054,1.) if top>0. else Vector2(-1.,-.054)
	var p := a.point(hinge.x,.449*top)
	var q := b.point(hinge.y,.449*top)
	var j := _joint(h,SPLIT,p,q,Vector3(0.,.056*top,.112),top*(1. if i==1 else .805))
	var fairing := hinge.lerp(Vector2.ONE,.675 if _tier<3 else .542)
	part.loft(a,b,lip,fairing,Loft.FLAP,layers,7,8)
	var rail := Vector2.ONE
	# The high-grade VX uses a second differential aerodynamic
	# brake at the outer edge, while retaining its low rolled tip.
	if _tier>=4 and (i==2 or _tier==5):
		rail = hinge.lerp(Vector2.ONE,.731)
		var trim := Loft.new()
		var tab := _joint(h,DRAG_TAB,a.point(rail.x,top*.53),b.point(rail.y,top*.53),
			Vector3.BACK*.039,top*(.63 if i==1 else 1.),j)
		trim.loft(a,b,rail+Vector2(.0008,.0009),Vector2.ONE,Loft.TIP,layers,7,8)
		_piano(part,trim,tab.a,tab.b,.010)
		if _tier==5:
			for ix in 4:
				var rib := a.between(b,.375+.068*ix)
				trim.pin(rib.point(.974,1.124*top),rib.point(.991,1.136*top),.004,Loft.INSULATOR,.002,8)
		_surface(h,trim,tab)
	part.loft(a,b,fairing,rail,Loft.TIP if _tier>=2 else Loft.PANEL,layers,7,8)
	_piano(fixed,part,p,q,.019)
	for u:float in [.217,.728]:
		var r := a.between(b,u)
		var cut := a.cut(b,hinge,u)
		var n := Vector3.UP*top
		_jack(h,j,fixed,part,r.point(cut-.036,top),r.point(cut+.041,top),n,.017)
		# Internal ribs become visible only on deployment.
		part.pin(r.point(cut+.018,.088*top),r.point(.977,.088*top),.011,Loft.TITANIUM,.004,9)
	if _tier>=3:
		var root := a.between(b,.259)
		var end := a.between(b,.698)
		part.loft(root,end,Vector2(.924,.924),Vector2(.943,.943),Loft.CARBON,Vector2(1.021,1.11)*top,3,7)
	_surface(h,part,j)
	if i==2 and top>0.:
		h.emitter = a.between(b,.69).point(1.)
		h.pickup = j
		h.seat = a.between(b,.55).point(.897,1.)
		h.trailed = j

func _flow_material(h:Half, sheet:bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = FLOW
	mat.set_shader_parameter("field",preload("res://impact/turbulence.tres"))
	mat.set_shader_parameter("side",h.side)
	mat.set_shader_parameter("vertical",_tail and _frame!=2)
	mat.set_shader_parameter("sheet",sheet)
	mat.set_shader_parameter("airframe",_frame)
	mat.set_shader_parameter("tier",_tier)
	return mat

func _air_mesh(parent:Node3D, shape:ArrayMesh, material:ShaderMaterial) -> MeshInstance3D:
	var fog := Fab.mesh_node(parent,shape,material)
	fog.set_meta("no_scan",true)
	fog.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fog.visible = false
	fog.extra_cull_margin = 5.5
	return fog

func _flow(h:Half):
	# Give the unexpanded shader strips a valid volume for frustum culling.
	h.material = _flow_material(h,false)
	var points := PackedVector3Array()
	var tex := PackedVector2Array()
	var indices := PackedInt32Array()
	for strand in 6:
		for i in 73:
			var u := float(i)/72.
			var k := points.size()
			points.append(Vector3(strand,-.015,u))
			points.append(Vector3(strand,.015,u))
			tex.append(Vector2(u,-1.))
			tex.append(Vector2(u,1.))
			if i>0:
				indices.append_array(PackedInt32Array([k-2,k-1,k,k,k-1,k+1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = tex
	arrays[Mesh.ARRAY_INDEX] = indices
	var wake := ArrayMesh.new()
	wake.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	h.wake = _air_mesh(self,wake,h.material)

func _condensation(h:Half, stations:Array[Rib], start:int):
	var air := Loft.new()
	var inner := stations[start].between(stations[start+1],.092)
	var outer := stations[start+1].between(stations[start+2],.68)
	# Optical thickness accumulates through three curved layers of the
	# pressure drop. Their bases follow each rib including its load pose.
	const STEPS := 24
	for layer in 3:
		for i in STEPS+1:
			var u := float(i)/STEPS
			var rib := inner.between(outer,u)
			for j in STEPS+1:
				var v := float(j)/STEPS
				var k := air.pos.size()
				air._vert(rib.point(.055+v*.738,1.038),Vector3.UP,Loft.SKIN,Vector2(u,v),Vector2(.5*layer,0.))
				if i>0 and j>0:
					air._quad(k-STEPS-2,k-1,k,k-STEPS-1,Vector3.UP)
	h.sheet_material = _flow_material(h,true)
	h.sheet = _air_mesh(h.mount,air.bake(h.flex),h.sheet_material)
	h.strained.append(h.sheet)

func _warp(p:Vector3, flex:Vector3) -> Vector3:
	return p+Vector3.UP*(Loft.deflection(p.x,flex)*_bending)

func _pose_joint(h:Half, j:Joint, radians:float, travel:Vector3):
	var a := _warp(j.a,h.flex)
	var axis := (_warp(j.b,h.flex)-a).normalized()
	if axis.x<0. and j.kind not in [YAW,RUDDER_TAB,TIP,LOCK]:
		axis = -axis
	var rot := Basis(axis,radians)
	j.node.transform = Transform3D(rot,a-rot*a+travel)

func _actuate(j:Joint, dt:float, target:float, travel:Vector3, installing:bool):
	if dt<=0. or installing:
		# Assembly tools carry the unpowered part through a prescribed
		# position. The old and new units meet at the same stroke.
		j.angle = target
		j.velocity = 0.
		j.offset = travel
		return
	var response := _response
	if j.kind==SLAT or j.kind==STABILATOR:
		response *= .836
	elif j.kind==TRIM or j.kind==DRAG_TAB:
		response *= 1.216
	var left := minf(dt,.1)
	while left>0.00001:
		var step := minf(left,.008)
		j.velocity += step*(response*response*(target-j.angle)-1.56*response*j.velocity)
		j.angle += j.velocity*step
		left -= step
	j.offset = j.offset.lerp(travel,1.-exp(-dt*response*.62))

func _pose_link(h:Half, jack:Jack):
	var a := _warp(jack.source,h.flex)
	var b := jack.joint.node.transform*_warp(jack.end,h.flex)
	var d := a.distance_to(b)
	var orient := Basis(Quaternion(Vector3.BACK,(b-a).normalized()))
	# Stroke measured between physical anchors, not a phase-scaled prop.
	jack.cylinder.transform = Transform3D(orient,a)
	var exposed := maxf(.002,d-.511*jack.length)
	jack.shaft.transform = Transform3D(orient.scaled_local(Vector3(1.,1.,exposed)),b-orient.z*exposed)

func _set_wake(h:Half, gain:float, force:float, phase:float, deflection:float):
	h.wake.visible = gain>.012
	if h.wake.visible:
		h.wake.position = h.mount.transform*(h.trailed.node.transform*_warp(h.emitter,h.flex))
		h.material.set_shader_parameter("gain",gain)
		h.material.set_shader_parameter("phase",phase)
		h.material.set_shader_parameter("force",force)
		h.material.set_shader_parameter("deflect",deflection)
	if h.sheet:
		h.sheet.visible = gain>.075
		if h.sheet.visible:
			h.sheet_material.set_shader_parameter("gain",gain)
			h.sheet_material.set_shader_parameter("phase",phase)
			h.sheet_material.set_shader_parameter("force",force)

# Report the actuator which is actually moving, after damping and limits.
func coupling(side:int) -> Transform3D:
	var h:=_halves[side]
	return h.pickup.node.global_transform.translated_local(_warp(h.seat,h.flex))

func readout() -> String:
	var deflection:=0.
	var active:=YAW if _tail else FLAP
	for half in _halves:
		for joint in half.joints:
			if joint.kind==LOCK or absf(joint.angle)<=deflection:continue
			active=joint.kind
			deflection=absf(joint.angle)
	return "%s %.1f°"%[READOUT[active],rad_to_deg(deflection)]

func drive(dt:float, activity:float, power:float, cycle:float, fitting:float) -> void:
	var parked := activity<.0005 and fitting<0.
	if parked and _parked:
		return
	_parked = parked
	if parked:
		activity = 0.
		_last_clock = -1.
	elif cycle!=_last_clock or dt<=0.:
		_detent = clampf(power/maxf(.001,activity),0.,1.)
		_last_clock = cycle
	var g := float(_tier-1)
	var phase:float = cycle*([2.45,3.05,2.14][_frame]+.10*g)
	# Four overlapping test points, continuous at a detent. Divide out
	# the activity envelope so shutting down never replays lower states.
	var load := _detent
	var two := smoothstep(.255,.491,load)
	var three := smoothstep(.512,.748,load)
	var four := smoothstep(.76,1.,load)
	var low := activity*(1.-two)
	var roll := activity*(two-three)
	var brakes := activity*(three-four)
	var speed := activity*four
	var withdraw := 0.
	var release := 0.
	var settle := 0.
	if fitting>=0.:
		release = smoothstep(.0,.166,fitting)*(1.-smoothstep(.666,.812,fitting))
		withdraw = smoothstep(.127,.404,fitting)*(1.-smoothstep(.436,.716,fitting))
		settle = sin(clampf((fitting-.7)*8.,0.,1.)*TAU)*.007*(1.-smoothstep(.712,.825,fitting))
	# Critically damp the sweep drive. The wing responds as a cantilever
	# with slight inertial overshoot rather than rotating as a rigid board.
	var target := clampf(.192*low+.41*roll+.26*brakes+speed*(.874+.084*sin(phase*1.44)/_efficiency),0.,1.)
	var sweep_goal := .036*low+.046*roll+.029*brakes+.135*speed+.042*release
	if parked or dt<=0. or fitting>=0.:
		_bending = 0.
		_velocity = 0.
		_sweep = sweep_goal
	else:
		var remaining := minf(.125,dt)
		while remaining>0.00001:
			var step := minf(.012,remaining)
			var omega := 12.6+g*.852
			_velocity += (omega*omega*(target-_bending)-1.354*omega*_velocity)*step
			_bending = clampf(_bending+_velocity*step,-.044,1.075)
			remaining -= step
		_sweep = lerpf(_sweep,sweep_goal,1.-exp(-(6.8+.8*g)*dt))
		# The parent sends one final zero sample; feather the spring
		# before that sample and park every joint at the exact rest pose.
		if activity<.19:
			var blend := smoothstep(0.,.19,activity)
			_bending = lerpf(target,_bending,blend)
			_sweep = lerpf(sweep_goal,_sweep,blend)
	var yaw := (low+.71*brakes+.34*speed)*sin(phase+.55)
	var trim := (roll+.645*brakes+.216*speed)*(.35+.65*sin(phase*.721+.28))*_efficiency
	var bank := sin(phase+.2)*roll
	var strength := _authority
	for h in _halves:
		var side := h.side
		if not _tail:
			if _frame==0:
				var bearing := Vector3(side*2.67,.01,.68)
				var pivot := Basis(Vector3.UP,-side*_sweep)
				h.mount.transform = Transform3D(pivot,bearing-pivot*bearing)
				h.glove.set_opening(.28*low+.55*roll+.96*brakes+.81*speed,release)
			if h.canard:
				h.canard.rotation.x = (-.082*low+side*.101*bank+.063*brakes-.041*speed)*strength
			for surface in h.strained:
				surface.set_blend_shape_value(0,_bending)
		for j in h.joints:
			var angle := 0.
			var travel := j.travel*withdraw
			match j.kind:
				YAW:
					angle = (.371*yaw+side*.218*trim)*j.gain*strength+side*.177*release
				RUDDER_TAB:
					angle = (-.112*yaw+.164*side*release)*j.gain
				STABILATOR:
					angle = (.194*trim-.087*side*yaw)*strength+.094*release
				SPLIT:
					var differential := maxf(0.,side*yaw)
					var open := .503*differential+.156*brakes+.084*speed+.286*release
					angle = (.168*trim-open*j.gain)*strength
				DRAG_TAB:
					angle = -j.gain*(.185*maxf(0.,side*yaw)+.136*brakes+.075*speed+.16*release)
				FLAP:
					angle = (.317*low+.058*side*bank+.176*brakes+.041*speed)*strength+.215*release
					travel += Vector3.BACK*((.037+.012*g)*low)
				ROLL:
					angle = (.143*low+.297*side*bank-.112*brakes+.039*side*speed*sin(phase))*j.gain*strength+.154*release
				TRIM:
					angle = -.102*side*bank-.086*brakes+.086*release
				SLAT:
					var open := low+.323*roll+.294*brakes+.561*release
					angle = -.201*open*j.gain
					travel += Vector3(0.,-.031,-.058)*open*j.gain
				BRAKE:
					angle = -(.628*brakes+.091*speed+.118*roll*maxf(0.,side*bank))*strength*j.gain-.569*release
				TIP:
					angle = (.053 if _tail else .112)*side*release
					if _tier==5 and not _tail:
						angle += .089*side*speed
				LOCK:
					angle = side*PI*.5*release
					travel = j.travel*release
			_actuate(j,dt,angle+settle,travel,parked or fitting>=0.)
			if fitting<0. and activity<.19:
				var blend := smoothstep(0.,.19,activity)
				j.angle = lerpf(angle,j.angle,blend)
				j.offset = travel.lerp(j.offset,blend)
			_pose_joint(h,j,j.angle,j.offset)
		for link in h.links:
			_pose_link(h,link)
		var gain := (.096*roll+.21*brakes+speed)*(.812+g*.046)
		var deflect := .346*yaw if _tail and _frame!=2 else -.175*side*(bank if not _tail else yaw)
		_set_wake(h,gain,load,cycle*(1.+.056*g),deflect)
