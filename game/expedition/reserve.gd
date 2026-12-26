extends RefCounted

# Carve only the two remote sites of the selected free-flight sector.
# The original survey heightfield remains authoritative for rendering,
# collision, the altimeter, ground warning and emergency pull-up.
const Course=preload("res://course.gd")
const TITLES=["海燕钻井台","断潮听音站","荒原旧机场","锁岩地库","冰川隧道","恒星雪峰站"]
const EVENTS=["海面搜救","方位校准","跑道巡检","空投补给","穿越雪廊","气象采样"]
const FILES=["kestrel","receiver","strip","vault","pass","summit"]
const OFFSET=[Vector2(820.,2840.),Vector2(-1460.,6740.),
	Vector2(-940.,2750.),Vector2(1220.,6800.),
	Vector2(-1110.,3280.),Vector2(1380.,6840.)]
const HEIGHT=[88.,134.,72.,90.,43.,123.]
const RUN_HALF=264.
const PASS_HALF=105.
const SAMPLE_RADIUS=162.

static func grade(terrain):
	var sites:Array[Vector3]=[]
	for n in 2:
		var id:int=terrain.region*2+n
		var loc:Vector2=OFFSET[id]
		var center:=Vector3(Course.axis(loc.y)+loc.x,0.,-loc.y)
		if id!=0:
			center.y=terrain.ground_y(center)
			var crest:=center.y
			for i in 12:
				var sample:=center+Vector3(cos(TAU*i/12.),0.,sin(TAU*i/12.))*235.
				crest=maxf(crest,terrain.ground_y(sample))
			# Reuse existing summits for the instruments. A cut-and-fill bench
			# on the lee side fits the long runway or the avalanche gallery.
			match id:
				1,5:center.y=crest+36.
				2,4:center.y=lerpf(center.y,crest,.24)
				3:center.y=lerpf(center.y,crest,.45)
		sites.append(center)
		_grade_patch(terrain,center,id)
	terrain.set_meta(&"expedition_sites",sites)

static func _grade_patch(terrain,center:Vector3,id:int):
	var track:=id==2 or id==4
	var reach:=1480. if track else (900. if id==0 else 510.)
	var near:=maxi(0,floori((terrain.approach-center.z-reach)/terrain.STEP))
	var far:=mini(terrain.rows,ceili((terrain.approach-center.z+reach)/terrain.STEP))
	for j in range(near,far):
		var row:int=j*terrain.STRIP
		var z:float=terrain.ground[row].z-center.z
		var dz:=absf(z)
		var shore:=sin(z*.018)*39.+16.*sin(z*.041)
		var ridge:=sin(z*.024)*29.+sin(z*.061)*14.
		var gate:=Course.axis(center.z*-1.-z)
		for k in terrain.STRIP:
			var pt:Vector3=terrain.ground[row+k]
			var x:=pt.x-center.x
			var dx:=absf(x)
			var blend:float
			var altitude:=center.y
			if id==0:
				# An open, connected sound instead of a landlocked pool. Keep
				# the original, narrow coastal racing channel and its markers.
				if pt.x<gate+163. or x>500.:continue
				var edge:=maxf(dz-497.+37.*sin(x*.022),x-264.+shore)
				blend=(1.-smoothstep(0.,221.,edge))*smoothstep(163.,280.,pt.x-gate)
				altitude=-18.7+1.7*sin(.013*z+.044*x)
			elif track:
				if dx>490. or absf(pt.x-gate)<384.:continue
				# Keep enough length at either end for a reversible low pass.
				# Horizontal spacing increases further out on the survey grid.
				var apron:=1.-smoothstep(335.,1250.,dz)
				var width:=207.+(1.-apron)*ridge
				blend=(1.-smoothstep(width,width+200.,dx))*(1.-smoothstep(955.,1460.,dz))
				blend*=smoothstep(384.,476.,absf(pt.x-gate))
				altitude+=.11*maxf(dz-405.,0.)*(1.-apron)
			else:
				if dx>558.:continue
				var side:=maxf(dx-206.+ridge,dz-124.+sin(.019*x)*13.)
				blend=1.-smoothstep(0.,260.,side)
			if blend>.0001:
				pt.y=lerpf(pt.y,altitude,blend)
				terrain.ground[row+k]=pt
