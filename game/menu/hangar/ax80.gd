extends RefCounted

# AX-80S • dimensions in aircraft metres. Shared by the two hangar units,
# the running test stand and the three flight/replay LODs. Cut the wall on
# its own mandrel. No part of the shaft inherits the exit-section transform.
const Tool = preload("res://menu/hangar/engine_turning.gd")

static func fairing(t:Tool, lod:int) -> void:
	var n:int = [64,32,16][lod]
	t.turn([Vector2(3.52,.828),Vector2(3.86,.924),Vector2(4.24,.981),
			Vector2(4.46,.988),Vector2(4.615,.965),Vector2(4.735,.914)],Tool.CASE,.045,n)
	if lod>0: return
	t.land(4.474,.982,.022,.009,Tool.BLUED,.12,Tool.STEEL,n)
	t.land(4.614,.954,.036,.013,Tool.STEEL,.10,Tool.TI,n)
	for j in 20:
		var a:=TAU*(j+.5)/20.
		var p:=Vector3(cos(a),sin(a),0.)
		t.pin(.949*p+Vector3.BACK*4.632,.971*p+Vector3.BACK*4.632,.012,Tool.HONED,6,.08)

static func liner(t:Tool, oval:Vector2, level:int, lod:int) -> void:
	var n:int = [48,24,12][lod]
	var end := 5.49+.019*(level-1)
	# The first stage has 12 mm radial clearance over the rotor tips.
	# The divergent bypass grows into the outer section in three stations.
	var blend := Vector2.ONE.lerp(oval,.52)
	t.band(4.918,.696,5.131,.702,Tool.COLD,.41,n)
	t.band(5.131,.702,end-.127,.692,Tool.BLUED,.56,n,Vector2.ONE,blend)
	t.band(end-.127,.692,end,.674,Tool.STEEL,.61,n,blend,oval)
	t.band(end,.674,end+.013,.647,Tool.NICKEL,.69,n,oval,oval)
	t.band(end+.013,.647,end,.615,Tool.TI,.75,n,oval,oval)
	t.band(end,.615,end-.127,.631,Tool.TILE,.73,n,oval,blend)
	t.band(end-.127,.631,5.157,.658,Tool.BLUED,.67,n,blend,Vector2.ONE)
	t.band(5.157,.658,4.913,.656,Tool.SOOT,.49,n)
	if lod==2:
		t.band(5.14,.65,5.14,.001,Tool.FLAME,.91,n)
		return
	# Individually stepped, rear-facing ceramic laps with an annular
	# cooling slit. Inside the rotor and spray bars remain true circles.
	var laps:=3+level/2 if lod==0 else 2
	for j in laps:
		var v:float=(j+.28)/laps
		var z:=lerpf(5.17,end-.03,v)
		var r:=lerpf(.648,.606,v)
		var e:=Vector2.ONE.lerp(oval,v)
		t.band(z+.013,r+.014,z+.011,r-.015,Tool.NICKEL,.63,n,e,e)
		t.band(z+.011,r-.015,z-.018,r-.019,Tool.CERAMIC,.84,n,e,e)
		t.band(z-.018,r-.019,z-.023,r+.017,Tool.BLUED,.55,n,e,e)
	for radius:float in [.30,.487]:
		var z:=5.167+.22*radius
		t.band(z-.044,radius,z+.006,radius+.027,Tool.BLUED,.67,n)
		t.band(z+.006,radius+.027,z+.009,radius+.016,Tool.TI,.72,n)
		t.band(z+.009,radius+.016,z-.006,radius,Tool.FLAME,.96,n)
		t.band(z-.006,radius,z+.008,radius-.018,Tool.NICKEL,.83,n)
		t.band(z+.008,radius-.018,z-.044,radius,Tool.STEEL,.66,n)
	for j in 8:
		var a:=TAU*(j+.5)/8.
		var p:=Vector3(cos(a),sin(a),0.)
		t.pin(.288*p+Vector3.BACK*5.205,.663*p+Vector3.BACK*5.282,.012,Tool.NICKEL,6,.79)
		if lod>0: continue
		for radius:float in [.30,.487]:
			var q:=p*radius+Vector3.BACK*(5.17+.22*radius)
			t.pin(q-Vector3.BACK*.031,q+Vector3.BACK*.017,.023,Tool.STEEL,8,.62)
			t.pin(q+Vector3.BACK*.016,q+Vector3.BACK*.021,.013,Tool.FLAME,8,.99)
	if lod==0 and level>=5:
		t.land(5.128,.656,.022,-.018,Tool.FLAME,.94,Tool.TI,n)
