extends RefCounted

# The runway and finish are inside the same rectangle as the flight itself.
# Beyond it a rendered apron leaves room for a banked turn, even at full power.
const REACH := 6500.
const OUTER := 19500.
const WARNING_TIME := 10.
const TURN_IN := 1600.
var warning := false
var distance_m := INF
var seconds_left := INF
var turn := 0
var recovering := false
var _end := 0.
var _side := 0

func configure(length_m:float):
	_end=length_m
	warning=false
	distance_m=INF
	seconds_left=INF
	turn=0
	recovering=false
	_side=0

func update(p):
	if _end<=0.:return # The classic canyon uses a separate environment.
	var at:=Vector2(p.actual.x,p.actual.z)
	var half_size:=Vector2(REACH,REACH+_end*.5)
	at.y+=_end*.5
	var margin:=half_size-at.abs()
	distance_m=minf(margin.x,margin.y)
	var velocity:Vector3=p.track_velocity()
	var v:=Vector2(velocity.x,velocity.z)
	seconds_left=INF
	for axis in 2:
		if absf(v[axis])<.1:continue
		var ahead:=half_size[axis]-signf(v[axis])*at[axis]
		seconds_left=minf(seconds_left,maxf(0.,ahead)/absf(v[axis]))
	warning=distance_m<=450. or seconds_left<=WARNING_TIME
	turn=0
	if not warning:
		recovering=false
		_side=0
		return
	# In a corner steer towards the nearest safe point on BOTH axes.
	var inset:=half_size-Vector2.ONE*maxf(TURN_IN,v.length()*WARNING_TIME+1.)
	var inward:=at.clamp(-inset,inset)-at
	var delta:=wrapf(atan2(inward.x,-inward.y)-p.yaw,-PI,PI)
	var outward:bool=(margin.x<=0. and at.x*v.x>0.) or (margin.y<=0. and at.y*v.y>0.)
	# At a corner a shallow exit relative to the diagonal can still run
	# parallel to one edge. Roll out on a clear intercept with both edges.
	if outward or absf(delta)>(PI*.17 if recovering else PI*.33):
		turn=1 if delta>0. else -1
		# On a perpendicular approach both turns are valid. Keep the
		# pilot's chosen side across the +/- PI heading discontinuity.
		if absf(delta)>PI*.82:
			if _side!=0:turn=_side
			elif absf(p.request.x)>.12:turn=int(signf(p.request.x))
			elif absf(p.bank)>.15:turn=int(signf(p.bank))
	recovering=turn!=0 and (outward or (recovering and distance_m<0.))
	_side=turn if recovering else 0
