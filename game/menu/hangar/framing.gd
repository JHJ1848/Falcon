extends RefCounted
## Framing numbers are the useful width in metres between the two existing
## equipment columns. The lens sees the entire canvas, including behind the UI.
const Plan=preload("res://menu/hangar/aero_plan.gd")
const Gear=preload("res://menu/hangar/gear.gd")
var _limits:=PackedVector3Array()
var frame:int
var target:=Vector3.ZERO
var width:=18.
var _pivot:=Vector3.ZERO
var _extent:=18.
var _yaw:=-.68
var _pitch:=.38
var _bias:=1.
var _from_bias:=1.
const SPANS:=[18.25,20.35,22.45]
var _rest_time:=0.
var _focus_time:=0.
var _hold:=0.
var _elapsed:=0.
var _origin:Vector3
var _angles:Vector2
var _departure_width:float
var _returning:=false
var closeup:=false
var inlet_view:=false
var pilot_view:=false
var shift:=Vector3.ZERO
var whole:=Vector3.ZERO
var _work_center:=Vector3.ZERO
var _work_pitch:=.4
var _work_yaw:=0.
var _work_span:=12.

func setup(frame_id:int) -> void:
	frame=frame_id
	whole=Vector3(0.,.06,[.06,-.65,.12][frame])
	target=whole
	width=SPANS[frame]
	_pivot=target
	_extent=width

# Project actual stations of this build. An axis-aligned box treats empty
# space beside the nose as a wing tip, making oblique views much too small.
func survey(view) -> void:
	var levels:Array=view.installed_levels
	var kit=view.units[0]._tool
	var nose=view.units[5]._assembly
	_limits=PackedVector3Array([
		Vector3(0.,-.13,nose.FLANGE-nose._length-(.64 if frame==1 else .03)),
		Vector3(0.,Gear.DECK,Gear.NOSE[frame].y),Vector3(0.,1.65,-2.57)])
	for s:float in [-1.,1.]:
		_limits.append(Vector3(Gear.MAIN[frame].x*s,Gear.DECK,Gear.MAIN[frame].z))
		for y:float in [-.69,.69]:
			_limits.append(Vector3(1.95*s,y,kit.hinge_z+kit.reach+.09))
		var ribs:=Plan.wing(frame,mini(5,levels[2]),s)
		if frame!=2:ribs.append_array(Plan.fin(frame,mini(5,levels[1]),s))
		if frame==0:ribs.append_array(Plan.stabilator(levels[1],s))
		for rib in ribs:
			_limits.append(rib.nose)
			_limits.append(rib.point(1.))

# Compute the tightest offset and distance satisfying every landmark at
# this heading, including the perspective enlargement of the closer wing.
# Use the nominal lens for zoom so the user can still crop or pan freely.
func _contain(vector:Vector3,reveal:float,usable:float,focal:float,offset:Vector2,side_space:float) -> Vector3:
	var right:=Vector3.UP.cross(vector).normalized()
	var up:=vector.cross(right)
	var lo:=Vector2(-376.,-238.).lerp(Vector2(-601.,-321.),reveal)/usable
	var hi:=Vector2(lerpf(251.,562.,side_space),234.).lerp(Vector2(601.,321.),reveal)/usable
	var min_pos:=Vector2(INF,INF)
	var max_pos:=-min_pos
	for p:Vector3 in _limits:
		var delta:=p-whole
		var screen:=Vector2(delta.dot(right),delta.dot(up))
		var parallax:=delta.dot(vector)*usable/focal
		min_pos=min_pos.min(screen+lo*parallax)
		max_pos=max_pos.max(screen+hi*parallax)
	var required:=(max_pos-min_pos)/(hi-lo)
	var size_m:=maxf(width,maxf(required.x,required.y)+.015)
	var margin:=(offset*size_m).clamp(max_pos-hi*size_m,min_pos-lo*size_m)
	return Vector3(margin.x,margin.y,size_m)

func anchor(slot:int) -> Vector3:
	match slot:
		0:return Vector3(0.,0.,5.61)
		1:return [Vector3(0.,1.16,3.87),Vector3(0.,1.31,5.04),Vector3(0.,.22,4.89)][frame]
		2:return Vector3(-[5.,4.62,6.65][frame],.16,[2.45,2.48,2.22][frame])
		3:return Vector3(0.,1.28,1.53)
		4:return Vector3(0.,1.15,-2.9)
		5:return Vector3(.14,.31,[-6.61,-7.43,-6.55][frame])
		6:return Vector3(-.62,1.03,1.33)
		_:return whole

func tool_point(slot:int) -> Vector3:
	match slot:
		0:return Vector3(-1.47,.67,5.96)
		1:return [Vector3(-2.61,.61,3.59),Vector3(-2.43,.62,4.96),Vector3(-4.91,.33,5.41)][frame]
		2:return Vector3(-[6.62,5.73,8.52][frame],.27,[4.3,4.75,4.1][frame])
		3:return Vector3(-.43,1.39,1.81)
		4:return Vector3(-.56,.85,-2.52)
		5:return Vector3(-.52,.4,-5.73)
		6:return Vector3(-1.45,1.48,.48)
		_:return Vector3(-1.,1.,2.4)

func _move(view,point:Vector3,yaw:float,pitch:float,size:float,seconds:float) -> void:
	# Switch from the dedicated eye box at the last exterior station. Avoid
	# travelling through the seat, canopy arch or moving head tracker.
	if pilot_view:
		pilot_view=false
		view.lens.fov=25.
		target=Vector3(0.,.914,-3.42)
		width=2.9
		shift=Vector3.ZERO
		view.yaw=-2.243
		view.pitch=.59
		view.zoom=1.
	_from_bias=_bias
	_origin=target+shift
	target=_origin
	shift=Vector3.ZERO
	_departure_width=width*view.zoom
	_angles=Vector2(view.yaw,view.pitch)
	_pivot=point
	_yaw=yaw
	_pitch=pitch
	_extent=size
	_elapsed=0.
	_focus_time=seconds
	width=_departure_width
	view.zoom=1.
	view.auto_turn=true

func focus(view,slot:int,installing:bool=false) -> void:
	if slot<0:return
	if view.demo.cockpit() and not installing:
		_pilot(view)
		return
	var a:=anchor(slot)
	var side:=1. if sin(view.yaw)>.15 else -1.
	var heading:float=[-2.48,-2.7,-.65,2.51,-2.22,-.7,-.79,-.54][slot]
	var angle:float=[.31,.37,.75,.82,.57,.34,.68,.66][slot]
	var span:float=[8.65,11.55,8.8,6.45,6.55,7.32,7.69,19.9][slot]
	inlet_view=view.demo.intake() and not installing
	if inlet_view:
		a=Vector3(side*1.85,-.524,-2.04)
		heading=side*.224
		angle=-.052
		span=3.04
	elif slot==0:
		a.z=5.64 if installing else 6.31
		span=7.45 if installing else 8.28
		heading=side*(2.63 if installing else 2.32)
	elif slot==1:
		angle=[.35,.34,.61][frame]
		span=[10.55,10.8,9.44][frame]
		if frame==2:
			a=Vector3(-4.96,.2,5.08)
			heading=-2.448
	elif slot==2:
		heading=-1.862
		angle=.388
		span=[8.24,8.935,11.98][frame]
	elif slot==3:
		heading=[2.91,-.42,-1.31][frame]
		angle=[.92,.89,.93][frame]
	elif slot==4:
		a.y=1.08
		span=6.55
	elif slot==5:
		span=[7.35,9.7,7.24][frame]
	elif slot==6:
		a.x=-.86
	elif slot==7:
		span=[20.45,22.56,25.65][frame]
		angle=[.605,.543,.697][frame]
		a.y=-.15
	if installing:_frame_work(view,slot,a,heading,angle,span)
	_move(view,a,heading,angle,span,.8 if installing else 1.02)
	closeup=true
	_returning=false
	_hold=0.

# Measure the part once on approach, while it is still seated. Neither
# extension of the tooling nor the grade swap can jerk the lens off axis.
func _frame_work(view,slot:int,a:Vector3,heading:float,angle:float,span:float) -> void:
	_work_center=a
	_work_yaw=heading
	_work_pitch=angle
	_work_span=span
	var unit:Node3D=view.units[slot]
	match slot:
		0:
			_work_center=Vector3(signf(heading)*1.13,.017,5.60)
			_work_span=5.27
			_work_yaw=signf(heading)*2.203
			_work_pitch=.166
		1,2:
			var pad:Transform3D=unit.coupling(0)
			var port:=pad.origin
			port.x=-absf(port.x)
			if slot==2:
				_work_center=port+Vector3(1.14,.11,-.485)
				_work_span=[5.48,5.52,6.01][frame]
				_work_pitch=.525
				_work_yaw=-1.178
			else:
				_work_center=port+(Vector3(.44,-.82,-.27) if frame!=2 else Vector3(.48,.03,-.64))
				_work_span=5.58 if frame!=2 else 6.08
				_work_yaw=-2.124
				_work_pitch=.276 if frame!=2 else .578
		3:
			_work_span=4.14
			_work_center=Vector3(0.,1.29,1.24)
			_work_pitch=.756
		4:
			_work_center=Vector3(0.,1.16,-3.252)
			_work_yaw=-2.478
			_work_span=3.975
		5:
			_work_center=Vector3(.04,.065,-6.299)
			_work_yaw=-.54
			_work_pitch=.188
			_work_span=3.81
		6:
			_work_center=Vector3(-1.16,1.19,1.21)
			_work_pitch=.437
			_work_yaw=-1.14
			_work_span=5.78

# The inspection camera is fixed to the pilot's eye box. A short tilt brings
# the combiner and all three instruments into view as the bus powers up.
func _pilot(view) -> void:
	pilot_view=true
	inlet_view=false
	closeup=true
	_bias=0.
	_hold=0.
	_elapsed=0.
	_focus_time=.5
	target=Vector3(0.,.831,-3.64)
	width=.836
	shift=Vector3.ZERO
	view.auto_turn=true
	view.zoom=1.
	view.yaw=-PI
	view.pitch=.355

func wide(view,seconds:float=.85) -> void:
	_move(view,whole,-.68,.38,SPANS[frame],seconds)
	closeup=false
	inlet_view=false
	_rest_time=0.
	_returning=true

func tick(view,dt:float,live:bool,_cycle:float,thrust:float) -> void:
	if not view.auto_turn:return
	if view.paint_mode:
		if not Profile.still:view.yaw-=dt*.16
		return
	if closeup:
		_hold=0. if live else _hold+dt
		if _hold>1.25:wide(view,1.26)
	if pilot_view:
		_elapsed+=dt
		view.pitch=lerpf(.355,.448,smoothstep(0.,_focus_time,_elapsed))
		return
	if _elapsed<_focus_time:
		_elapsed+=dt
		var k:=smoothstep(0.,_focus_time,_elapsed)
		# Pull out slightly for a long orbit to avoid flying through the hull.
		var sweep:=absf(angle_difference(_angles.x,_yaw))
		var clearance:=sin(k*PI)*minf(1.,sweep*.66)
		target=_origin.lerp(_pivot,k)
		_bias=lerpf(_from_bias,1. if not closeup or view.current==7 else 0.,k)
		view.yaw=lerp_angle(_angles.x,_yaw,k)
		view.pitch=lerpf(_angles.y,_pitch,k)+.14*clearance
		width=lerpf(_departure_width,_extent,k)+4.15*clearance
	elif closeup and view.fitting>=0. and not view._software and view.current!=7:
		var travel:float=view.fitting
		var step:=smoothstep(.007,.358,travel)*(1.-smoothstep(.528,.866,travel))
		target=_pivot.lerp(_work_center,step)
		view.yaw=lerp_angle(_yaw,_work_yaw,step)
		view.pitch=lerpf(_pitch,_work_pitch,step)
		width=lerpf(_extent,_work_span,step)
	elif closeup and view.current==0 and not inlet_view:
		width=lerpf(width,_extent+2.25*thrust,1.-exp(-dt*4.))
		target.z=lerpf(target.z,_pivot.z+thrust*1.5,1.-exp(-dt*3.8))
	elif closeup and view.current in [1,2]:
		# First frame the linkages. At speed, lead the wake without losing
		# its attachment point. A user orbit disables this dolly immediately.
		var wing:bool=view.current==2
		if wing and view.demo.mode==3 and view.demo.run:
			# Observe the brake linkage from aft of the hinge, rather than
			# looking straight at the flush face of the rising lid.
			var site:Vector3=[Vector3(-4.42,.398,2.699),Vector3(-3.77,.446,3.058),Vector3(-7.187,.359,2.611)][frame]
			var r:=1.-exp(-dt*4.27)
			target=target.lerp(site,r)
			width=lerpf(width,3.719 if frame!=2 else 4.425,r)
			view.yaw=lerp_angle(view.yaw,[-2.92,-2.968,-2.908][frame],r)
			view.pitch=lerpf(view.pitch,.172,r)
			return
		var speed:=smoothstep(.718,.984,view.demo.power[view.current])
		var tip:Vector3
		var azimuth:float
		var field_width:float
		if wing:
			tip=[Vector3(-7.12,.42,5.33),Vector3(-6.02,.21,6.18),Vector3(-10.08,.32,4.57)][frame]
			azimuth=[-1.14,-1.192,-.96][frame]
			field_width=[8.71,8.66,9.21][frame]
		else:
			tip=[Vector3(-2.89,1.85,5.47),Vector3(-2.64,2.12,6.63),Vector3(-5.36,.15,6.377)][frame]
			azimuth=[-2.164,-2.173,-2.3][frame]
			field_width=[8.86,9.47,8.944][frame]
		var accel:=1.-exp(-dt*3.23)
		var control_angle:float=-1.862 if wing else _yaw
		var control_pitch:float=.388 if wing else _pitch
		target=target.lerp(_pivot.lerp(tip,speed),accel)
		width=lerpf(width,lerpf(_extent,field_width,speed),accel)
		view.yaw=lerp_angle(view.yaw,lerp_angle(control_angle,azimuth,speed),accel)
		view.pitch=lerpf(view.pitch,lerpf(control_pitch,.431 if wing else (.521 if frame==2 else .218),speed),accel)
	elif closeup and view.current in [3,4,5,6,7] and view.charge<=0. and view.fitting<0.:
		_follow_test(view,dt)
	elif not closeup and not Profile.still:
		_rest_time+=dt
		view.yaw=_yaw-.23*sin(_rest_time*.27)
	if closeup and view.current==7 and view.fitting>=0. and not Profile.still:
		view.yaw+=dt*.047

# The first shot shows the complete moving envelope. Once the hatch is open,
# lead into the working mechanism, then return through the same approach.
func _follow_test(view,dt:float) -> void:
	var slot:int=view.current
	var power:float=view.demo.power[slot]
	var blend:=smoothstep(.155,.482,power)
	var center:=_pivot
	var span:=_extent
	var azimuth:=_yaw
	var elevation:=_pitch
	match slot:
		3:
			center=Vector3(0.,1.196,1.165)
			span=3.54
			elevation=1.04
			blend=smoothstep(.316,.548,power)*(1.-smoothstep(.775,.981,power)*.61)
		4:
			center=Vector3(0.,.847,-3.424)
			span=2.592
			azimuth=-2.243
			elevation=.59
		5:
			center=Vector3(0.,-.061,-6.92)
			span=5.495 if frame==1 else 4.879
			azimuth=-.795
			elevation=.304
			blend=smoothstep(.146,.395,power)
		6:
			center=Vector3(-1.449,1.17,1.059)
			span=3.96
			azimuth=-1.291
			elevation=.863
			blend=smoothstep(.125,.464,power)
		7:
			# Follow the actual measurement spot once the incident wave arrives.
			# Back out to see the entire deposition tool at charge time.
			var site:Vector3=view.units[7].sample_at
			center=site+Vector3(.55,.88,.0)
			span=[10.39,10.15,11.04][frame]
			azimuth=[-.712,-.575,-.65][frame]
			elevation=[.585,.675,.651][frame]
			blend=smoothstep(.038,.246,power)
			_bias=lerpf(_bias,1.-blend,1.-exp(-dt*3.11))
	var rate:=1.-exp(-dt*3.615)
	target=target.lerp(_pivot.lerp(center,blend),rate)
	width=lerpf(width,lerpf(_extent,span,blend),rate)
	view.yaw=lerp_angle(view.yaw,lerp_angle(_yaw,azimuth,blend),rate)
	view.pitch=lerpf(view.pitch,lerpf(_pitch,elevation,blend),rate)

func field(view) -> float:
	return lerpf(620.+204.*smoothstep(0.,1.,view.side_space),lerpf(813.,974.,_bias),smoothstep(0.,1.,view.openness))

func aim(view, shake:float) -> void:
	var lens:Camera3D=view.lens
	var vector:=Vector3(sin(view.yaw)*cos(view.pitch),sin(view.pitch),-cos(view.yaw)*cos(view.pitch))
	if pilot_view:
		lens.fov=clampf(57.*view.zoom,28.,78.)
		lens.position=Vector3(.062*(1.-view.openness),1.21,-2.931)+shift.limit_length(.118)
		lens.look_at(lens.position-vector)
		return
	var center:=target+shift
	if view.paint_mode:
		lens.position=center+vector*[39.5,41.,48.][frame]*view.zoom
		lens.look_at(center)
		return
	var usable:=field(view)
	var focal:float=view.size.y*.5/tan(deg_to_rad(lens.fov*.5))
	var skew:float=-sin(view.yaw)*cos(view.yaw)*_bias*[.152,.106,.201][frame]
	var reveal:=smoothstep(0.,1.,view.openness)
	var room:=smoothstep(0.,1.,view.side_space)
	var offset:=Vector2(skew+lerpf(.105,-.095,room)*(1.-reveal),lerpf(.044,.012,reveal))
	var pose:=Vector3(width*offset.x,width*offset.y,width)
	if _bias>0. and not _limits.is_empty():
		pose=pose.lerp(_contain(vector,reveal,usable,focal,offset,room),smoothstep(.18,1.,_bias))
	var distance:float=pose.z*view.zoom*focal/usable
	lens.position=center+vector*distance
	lens.look_at(center)
	lens.translate_object_local(Vector3(pose.x*view.zoom+shake,pose.y*view.zoom+shake*.5,0.))
