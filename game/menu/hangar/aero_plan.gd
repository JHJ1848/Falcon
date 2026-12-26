extends RefCounted
## Surveyed stations on the three stock GLBs, in metres. Positive Z is aft.
## A station specifies span, ordinate, leading Z, trailing Z and gauge. Keep
## the VX hinge rails fixed for every independent tail / main-wing pairing.

const Loft = preload("res://menu/hangar/aero_loft.gd")
const Rib = Loft.Rib

static func foil(s:float, x:float, y:float, front:float, rear:float, gauge:float) -> Rib:
	return Rib.new(Vector3(x*s,y,front),rear-front,gauge)

static func wing(frame:int, grade:int, s:float) -> Array[Rib]:
	var g := grade-1
	var r:Array[Rib] = []
	match frame:
		0:
			# Swing wing. Progressively faired hinge glove, extended
			# flaperon, then a cranked upturned composite winglet.
			r = [
				foil(s,2.147,.004,-.866,3.47,.347),
				foil(s,3.64,.039,.236,3.925,.267),
				foil(s,5.204,.008,1.762,4.655,.219),
				foil(s,6.61+.061*g,-.023,3.107+.038*g,4.78+.051*g,.158),
				foil(s,7.56+.106*g,-.052+.011*g,4.007+.081*g,4.895+.084*g,.105),
				foil(s,[7.875,8.11,8.35,8.54,8.785][g],[-.058,-.012,.088,.287,.495][g],
					[4.283,4.396,4.63,4.788,4.956][g],[4.77,4.987,5.087,5.199,5.335][g],.065),
			]
		1:
			# Thin interceptor delta. Increasing rake, clipped fences and
			# a ventral tip instead of the NF's upward winglet.
			r = [
				foil(s,1.65,.125,-2.019,4.21,.327),
				foil(s,3.01,.171,-.293,5.123,.293),
				foil(s,4.50,.154,1.951,5.484,.235),
				foil(s,5.706+.048*g,.138,3.739+.041*g,5.773+.085*g,.181),
				foil(s,6.47+.091*g,.125,4.912+.097*g,5.973+.13*g,.116),
				foil(s,[6.738,6.949,7.106,7.307,7.462][g],[.119,.087,.018,-.092,-.214][g],
					[5.346,5.474,5.732,5.898,6.041][g],[5.727,6.042,6.224,6.393,6.648][g],.062),
			]
		2:
			# Low observable, aft-swept leading edge and reflex trailing
			# edge. The central two segments have split drag rudders.
			r = [
				foil(s,1.47,.091,-2.662,2.95,.444),
				foil(s,3.181,.166,-1.875,6.256,.383),
				foil(s,4.817,.136,-.795,5.731,.324),
				foil(s,6.182,.097,.116,5.272,.276),
				foil(s,8.42+.064*g,.031,1.614+.031*g,4.461+.046*g,.187),
				foil(s,10.19+.12*g,-.025+.012*g,2.792+.071*g,3.84+.035*g,.12),
				foil(s,[10.72,11.005,11.315,11.523,11.84][g],[-.045,-.025,.036,.071,.106][g],
					[3.131,3.265,3.376,3.454,3.671][g],[3.498,3.669,3.763,3.904,4.012][g],.061),
			]
	return r

static func hinge(frame:int, i:int, grade:int) -> float:
	if frame==2:
		return [.88,.866,.858,.851,.794,.65,.605][i]
	var original:float = [.786,.762,.707,.644,.592,.55][i] if frame==0 else [.865,.839,.772,.693,.639,.574][i]
	return original - .012*(grade-1)

static func fin_top(frame:int, grade:int) -> float:
	return [[2.431,2.57,2.71,2.893,3.082],[2.792,2.941,3.133,3.289,3.445],[0.,0.,0.,0.,0.]][frame][grade-1]

static func fin(frame:int, grade:int, s:float) -> Array[Rib]:
	var nf := frame==0
	var g := grade-1
	var height := fin_top(frame,grade)
	# The KX mounting foot lands on the upper cowl. Its inner trailing
	# corner clears the movable nozzle collar even at full inward yaw.
	var cant := .633 if nf else .572
	var slope := Vector3(s,-cant,0.).normalized()
	var root := 2.09
	var r:Array[Rib] = []
	# Separately lofted cap, variable chord rudder cut and paired spars.
	var stations := [
		Vector4(.116,1.561,4.312,.32),
		Vector4(.49,1.823,4.536,.237),
		Vector4(1.433+.061*g,2.763+.024*g,4.655+.088*g,.184),
		Vector4(height-.262,3.481+.075*g,4.742+.113*g,.141),
		Vector4(height,3.758+.092*g,4.764+.15*g,.091)
	] if nf else [
		Vector4(.191,2.97,4.38,.297),
		Vector4(.74,3.427,5.69,.222),
		Vector4(1.687+.058*g,4.554+.064*g,6.228+.085*g,.162),
		Vector4(height-.294,5.473+.136*g,6.559+.132*g,.128),
		Vector4(height,5.789+.142*g,6.687+.18*g,.088)
	]
	for p:Vector4 in stations:
		r.append(Rib.new(Vector3((root+p.x*cant)*s,p.x,p.y),p.z-p.y,p.w,slope))
	return r

static func stabilator(grade:int, s:float) -> Array[Rib]:
	var g := grade-1
	var r:Array[Rib] = [
		foil(s,2.32,-.212,3.02,4.57,.215),
		foil(s,2.73,-.198,3.179,5.482,.177),
		foil(s,4.343+.085*g,-.232,5.33+.083*g,6.071+.092*g,.104),
		foil(s,4.602+.122*g,-.255,5.657+.115*g,5.899+.13*g,.071),
	]
	return r
