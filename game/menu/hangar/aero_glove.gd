extends RefCounted
## NF-01 fixed fairing over the wing sweep bearing. The high-pressure bleed
## shutters hinge on the stationary glove, independently of the moving foil.
const Loft = preload("res://menu/hangar/aero_loft.gd")
const Fab = preload("res://menu/hangar/fabrication.gd")
const FORE := -1.047
const AFT := 2.935
const WIDTH := .348
const BAY := Vector2(.437,1.214)
const AXIS := 2.67
var _hand:float
var _tier:int
var _vanes:Array[Node3D]=[]
var _centers:=PackedVector3Array()

# Signed blade azimuth around elliptical sections. The crown shrinks more
# rapidly than the shoulders to keep the whole slider behind the inlet lip.
func _station(z:float) -> Vector4:
	var t:=clampf(inverse_lerp(FORE,AFT,z),0.,1.)
	var profile:=pow(maxf(.000012,4.*t*(1.-t)),.689)*(1.328-.728*t)
	var center:=AXIS-.233*pow(2.*t-.86,2.)
	return Vector4(center,.848*profile,.092-.039*t,.562*profile)

func _at(angle:float,z:float,depth:float=0.) -> Vector3:
	var st:=_station(z)
	return Vector3(_hand*(st.x+st.y*sin(angle)),st.z+(st.w+depth)*cos(angle),z)

func _patch(mesh:Loft, sector:Vector2, span:Vector2, u_count:int, v_count:int, stock:int, drop:=0.) -> void:
	var stride:=u_count+1
	var dims:=Vector2((sector.y-sector.x)*.708,span.y-span.x)
	for j in v_count+1:
		var v:=float(j)/v_count
		var z:=lerpf(span.x,span.y,v)
		var m:=_station(z)
		var slope:=(_station(z+.001)-_station(z-.001))*500.
		for i in u_count+1:
			var u:=float(i)/u_count
			var a:=lerpf(sector.x,sector.y,u)
			var c:=cos(a)
			var s:=sin(a)
			var p:=Vector3(_hand*(m.x+m.y*s),m.z+(m.w+drop)*c,z)
			var arc:=Vector3(_hand*m.y*c,-(m.w+drop)*s,0.)
			var rail:=Vector3(_hand*(slope.x+slope.y*s),slope.z+slope.w*c,1.)
			var normal:=rail.cross(arc).normalized()*_hand
			var k:=mesh.pos.size()
			mesh._vert(p,normal,stock,Vector2(u,v),dims)
			if i>0 and j>0:mesh._quad(k-stride-1,k-1,k,k-stride,normal)

func _cover(mesh:Loft) -> void:
	var section:=Vector2(-PI*.5,PI*.5)
	_patch(mesh,section,Vector2(FORE,-.193),38,12,Loft.GLOVE)
	_patch(mesh,section,Vector2(-.193,BAY.x),38,6,Loft.COLLAR)
	_patch(mesh,Vector2(-PI*.5,-WIDTH),BAY,15,7,Loft.GLOVE)
	_patch(mesh,Vector2(WIDTH,PI*.5),BAY,15,7,Loft.GLOVE)
	_patch(mesh,section,Vector2(BAY.y,2.128),38,9,Loft.COLLAR)
	_patch(mesh,section,Vector2(2.128,AFT),38,12,Loft.GLOVE)
	# The flexible loaded fillet wraps both shoulders. It descends into
	# the stationary spar, so no sharp tangencies remain at full sweep.
	for s:float in [-1.,1.]:
		for i in 48:
			var a:=s*PI*.5
			var za:=lerpf(FORE,AFT,float(i)/48.)
			var zb:=lerpf(FORE,AFT,float(i+1)/48.)
			var start:=_at(a,za)
			var end:=_at(a,zb)
			var inboard:=Vector3(-s*_hand*.097,-.141,0.)
			mesh._wall(start,end,end+inboard,start+inboard,Vector3.RIGHT*_hand*s,Loft.CARBON)

func _seat(mesh:Loft) -> void:
	_patch(mesh,Vector2(-WIDTH,WIDTH),BAY,12,9,Loft.GRILLE,-.132)
	for sign_side:float in [-1.,1.]:
		var angle:=WIDTH*sign_side
		# Machine the complete cutout wall and riveted retainer.
		for i in 10:
			var a:=_at(angle,lerpf(BAY.x,BAY.y,i*.1))
			var b:=_at(angle,lerpf(BAY.x,BAY.y,(i+1)*.1))
			var d:=Vector3.DOWN*.129
			mesh._wall(a,b,b+d,a+d,Vector3.LEFT*_hand*sign_side,Loft.STEEL)
			mesh.pin(a,b,.009,Loft.TITANIUM,-1.,8)
			if i in [1,5,9]:
				var bolt:=_at(angle*1.172,a.z)
				var up:=Vector3(.234*_hand*sign_side,1.,0.).normalized()
				mesh.pin(bolt-up*.004,bolt+up*.002,.016,Loft.SEAL)
				mesh.pin(bolt+up*.002,bolt+up*.006,.012,Loft.ALLOY,.011,6)
		for k in 14:
			var z:=BAY.x if sign_side<0. else BAY.y
			var a:=_at(lerpf(-WIDTH,WIDTH,k/14.),z)
			var b:=_at(lerpf(-WIDTH,WIDTH,(k+1)/14.),z)
			var d:=Vector3.DOWN*.14
			mesh._wall(a,b,b+d,a+d,-Vector3.BACK*sign_side,Loft.STEEL)
			mesh.pin(a,b,.008,Loft.TITANIUM,-1.,8)
	# Three high-temperature exchanger tubes under the shutters.
	for a:float in [-.162,.0,.162]:
		mesh.pin(_at(a,BAY.x,-.106),_at(a,BAY.y,-.106),.009,Loft.OXIDE)

func _shutter(parent:Node3D, surface:ShaderMaterial, i:int, count:int) -> void:
	var spacing:float=(BAY.y-BAY.x)/count
	var z:=BAY.x+i*spacing+.006
	var rear:=z+spacing-.012
	var hinge:=_at(.0,z,-.016)
	var blade:=Loft.new()
	_patch(blade,Vector2(-WIDTH+.012,WIDTH-.012),Vector2(z,rear),10,2,Loft.TITANIUM,-.004)
	for k in 10:
		var a:=_at(lerpf(-WIDTH+.012,WIDTH-.012,k*.1),rear,-.004)
		var b:=_at(lerpf(-WIDTH+.012,WIDTH-.012,(k+1)*.1),rear,-.004)
		blade._wall(a,b,b+Vector3.DOWN*.016,a+Vector3.DOWN*.016,Vector3.BACK,Loft.STEEL)
		blade.pin(a,b,.004,Loft.ALLOY,-1.,6)
	blade.pin(_at(-WIDTH,z,-.015),_at(WIDTH,z,-.015),.012,Loft.STEEL)
	var pivot:=Fab.hinge(parent,Vector3.ZERO)
	Fab.mesh_node(pivot,blade.bake(),surface)
	_vanes.append(pivot)
	_centers.append(hinge)

func _attach(parent:Node3D, surface:ShaderMaterial, frame:Loft) -> void:
	Fab.mesh_node(parent,frame.bake(),surface)

func build(parent:Node3D, hand:float, tier:int, surface:ShaderMaterial, jobs) -> void:
	_hand=hand
	_tier=tier
	var frame:=Loft.new()
	jobs.add(_cover.bind(frame))
	jobs.add(_seat.bind(frame))
	jobs.add(_attach.bind(parent,surface,frame))
	for i in 4+tier:jobs.add(_shutter.bind(parent,surface,i,4+tier))

func set_opening(pressure:float, unlock:float) -> void:
	var gain:=clampf(pressure+.95*unlock,0.,1.)
	for i in _vanes.size():
		var n:=float(i)/_vanes.size()
		var opening:=smoothstep(.14*n,.98-.13*(1.-n),gain)
		var pose:=Basis(Vector3.RIGHT,-opening*(.616+.026*_tier))
		_vanes[i].transform=Transform3D(pose,_centers[i]-pose*_centers[i])
