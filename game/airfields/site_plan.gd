extends RefCounted
# Runway coordinates in metres. +Z is the launch end, heading 36 takes
# off towards -Z, and inbound traffic lands on the reciprocal heading 18.
const Course = preload("res://course.gd")
const EXTENSION := 2100.
# The rig also supplies dimensions to the offline fabrication scripts.
const Gear = preload("res://airfields/gear/gear.gd")
const HEIGHT = Gear.HEIGHT
const TRAVEL = Gear.TRAVEL
const RADIUS = Gear.RADIUS
const MAIN_Z = Gear.MAIN_Z
const PARK_LOAD = Gear.PARK_LOAD
const BASES := ["潮汐海岸  /  海隼号", "赤岩盆地  /  岩巢", "白夜雪岭  /  霜线"]

static func half_length(region:int) -> float:
	return [150.,500.,600.][region]

static func origin(region:int) -> Vector3:
	if Course.stage.is_empty():return Vector3(0.,.485,960.)
	if region==0:return Vector3(0.,18.,620.)
	return Vector3(0.,Course.altitude(0.)-24.,half_length(region)+430.)

static func grade(terrain):
	# Blend the outer earthworks into the surveyed valley before evaluating
	# normals and collisions. The bridge to the route is graded separately.
	var r:int=terrain.region
	var site:=origin(r)
	var end:=half_length(r)
	var field:PackedVector3Array=terrain.ground
	for j in terrain.rows:
		var z:float=terrain.approach-j*terrain.STEP
		if z<=0.:break
		var along:=smoothstep(0.,260.,z)*(1.-smoothstep(end+115.,end+430.,z-site.z))
		if along<=0.:continue
		var spread:=smoothstep(80.,300.,z)
		var width:=lerpf(65.,420. if r==0 else 215.,spread)
		for k in terrain.STRIP:
			var i:int=j*terrain.STRIP+k
			var a:=field[i]
			var x:=absf(a.x)
			if x>width+246.:continue
			var weight:=along*(1.-smoothstep(width,width+246.,x))
			if r==0:
				a.y=lerpf(a.y,minf(a.y,-23.+sin(.012*x+.009*z)*3.),weight)
			else:
				var slope:=minf(1.,maxf(0.,(x-208.)/115.))
				var berm:=slope*(8.+sin(z*.033)*2.4+cos(z*.011+x*.039)*3.1)
				a.y=lerpf(a.y,site.y-.12+berm,weight)
			field[i]=a
	terrain.ground=field
