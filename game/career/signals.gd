extends Node3D
# Four live targets plus one release animation. Their capsules are sampled in run.gd,
# independently of visibility. Release the ring at its original world point.
const Course = preload("res://course.gd")
const SCAN = preload("res://career/signal.gdshader")
var rings := []
var guide:MeshInstance3D
var trace:MeshInstance3D
var plane:MeshInstance3D
var readout:AudioStreamPlayer
var ticks:AudioStreamPlayer
var ping_at := -1.
var prior_index := -1
var ghost_at := 0
var prior_gate := -1
var opacity := 1.
var muted := false
var guide_spacing := 43.
var prop_arc := 0.
var spark:MeshInstance3D
var warm := Color("ffc568")
var mint := Color("ccfaff")

func _ready():
	for i in 6:
		var m = MeshInstance3D.new()
		m.mesh = QuadMesh.new()
		m.mesh.size = Vector2.ONE * 2.55
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var fx = ShaderMaterial.new()
		fx.shader = SCAN
		m.material_override = fx
		add_child(m)
		rings.append(m)
	guide = _line_mesh()
	trace = _line_mesh()
	plane = _line_mesh()
	spark = _line_mesh()
	readout = AudioStreamPlayer.new()
	readout.bus="Effects"
	readout.stream = preload("res://sounds/Beacon.ogg")
	readout.max_polyphony = 4
	add_child(readout)
	ticks = AudioStreamPlayer.new()
	ticks.bus="Effects"
	ticks.stream = preload("res://sounds/Console.ogg")
	ticks.max_polyphony = 2
	add_child(ticks)

func _line_mesh() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.disable_fog = true
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

func stop_audio():
	for player in [readout,ticks]:
		if is_instance_valid(player):
			player.stream_paused=false
			player.stop()

func reset():
	stop_audio()
	ping_at = -1.
	prior_index = 0
	prior_gate = 0
	ghost_at = 0
	for node in [guide,trace,plane,spark]: node.mesh.clear_surfaces()
	for ring in rings:
		ring.hide()
		ring.material_override.set_shader_parameter("mode",Profile.guides)
	rings[5].material_override.set_shader_parameter("low_mark",true)
	guide.visible=Profile.guides==2
	show()

func pulse(volume:float, pitch:float, mechanical:=false):
	if muted: return
	var audio = ticks if mechanical else readout
	audio.pitch_scale = pitch
	audio.volume_db = volume
	audio.play()

func _quad(m:ImmediateMesh, from:Vector3, to:Vector3, side:Vector3, tint:Color):
	m.surface_set_color(tint)
	for v in [from-side,from+side,to+side,from-side,to+side,to-side]:
		m.surface_add_vertex(v)

func _dashes(m:ImmediateMesh, p):
	m.clear_surfaces()
	if p.d<0. or Course.END-p.d<80.:return
	m.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var v := 0
	for j in range(1,16):
		var d:float = (floor(p.d/guide_spacing)+j)*guide_spacing
		var gap:float = d-p.d
		if gap < 38. or d>Course.END:continue
		var start:Vector3 = Course.guide(d)
		var end:Vector3 = Course.guide(d+8.)
		var width:float = .11+gap*.0011
		var a:float = (.48+.14*cos(d*.043-p.clock*8.))*smoothstep(38.,96.,gap)*(1.-smoothstep(320.,650.,gap))
		var under := Vector3.DOWN*.08
		_quad(m,start+under,end+under,Vector3.RIGHT*width*1.5,Color(.025,.08,.11,.51*a))
		_quad(m,start,end,Vector3.RIGHT*width,Color(.57,.96,1.,a))
		v += 1
	if v == 0: _quad(m,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Color.TRANSPARENT)
	m.surface_end()

func update(game):
	var p = game.pilot
	var run = game.run
	muted = game.soundstage.muted if game.soundstage else false
	if game.stage.get("free",false) or (game.airfield and not game.airfield.enroute):
		hide()
		return
	if prior_index != run.index:
		if p.clock-run.last_beacon < .15:
			ping_at = p.clock
			pulse(-13. if p.clock-run.last_dive<.11 else -17.,1.36 if p.clock-run.last_dive<.11 else .80+minf(10.,run.chain-1)*.043)
			game.controller.tone = maxf(game.controller.tone,.38)
		elif p.clock-run.last_loss < .15:
			pulse(-18.,.70,true)
		prior_index = run.index
	if prior_gate != p.passed:
		if run.last_perfect: pulse(-15.,1.35)
		prior_gate = p.passed
	visible=not game.hide_instruments
	if not visible:return
	var nearby:MeshInstance3D=rings[5]
	nearby.hide()
	var backward:bool=p.heading.z>0.
	var cursor:int=run.index-1 if backward else run.index
	var step:=-1 if backward else 1
	for j in 4:
		while run.taken.has(cursor):cursor+=step
		var i:=cursor
		cursor+=step
		var node:MeshInstance3D = rings[j]
		if i<0 or i>=run.total:
			node.hide()
			continue
		var point:Vector3 = Course.beacons[i]
		var d:float = point.distance_to(p.actual)/p._guidance
		node.visible = d<[445.,680.,900.][Profile.guides]
		if Profile.guides==0 and j>0:node.visible=false
		if not node.visible:continue
		node.position = point
		node.basis = Basis.looking_at(Course.direction(-point.z),Vector3.UP).scaled(Vector3.ONE*run.radius)
		var m = node.material_override
		m.set_shader_parameter("pulse",p.clock*2.45+i*1.33)
		m.set_shader_parameter("focus",1. if j==0 else 0.)
		var visibility:float=1.-smoothstep([270.,420.,470.][Profile.guides],[443.,675.,890.][Profile.guides],d)
		m.set_shader_parameter("strength",visibility*(1. if j==0 else .64))
		if run.low_routes.has(i) and d<510.:
			nearby.show()
			nearby.position=run.low_routes[i]
			nearby.basis=Basis.looking_at(Course.direction(-point.z),Vector3.UP).scaled(Vector3.ONE*4.6)
			nearby.material_override.set_shader_parameter("pulse",p.clock*3.2)
			nearby.material_override.set_shader_parameter("strength",1.-smoothstep(370.,510.,d))
	_draw_flash(p,run)
	guide.visible=game.demo and Profile.guides==2
	if guide.visible:_dashes(guide.mesh,p)
	if not run.record.is_empty() and not game.demo and not game.operation:
		_ghost(p,run.record)

func _draw_flash(p,run):
	var t:float = p.clock-ping_at
	var ring:MeshInstance3D = rings[4]
	spark.mesh.clear_surfaces()
	ring.visible = ping_at>=0. and t<.21 and run.collected>0
	if not ring.visible: return
	var at:Vector3 = run.last_target
	ring.position = at
	ring.basis = Basis.looking_at(Course.direction(-at.z),Vector3.UP).scaled(Vector3.ONE*run.radius*(1.+t*3.))
	var distance := maxf(0.,-at.z - p.d + 30.)
	ring.material_override.set_shader_parameter("strength",.58*(1.-smoothstep(.006,.124,t))*smoothstep(9.,28.,distance))
	ring.material_override.set_shader_parameter("success",1.)
	var m = spark.mesh
	m.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 20:
		var phi := TAU*(i*.05) + sin(i*6.515)*.11
		var ray := Vector3(cos(phi),sin(phi),0.)
		var tip:Vector3 = at+ray*(run.radius*.85+t*(16.+7.*cos(i*4.1)))+Vector3.FORWARD*t*31.
		_quad(m,tip-ray*(.51+.35*sin(i*9.)),tip,ray.cross(Vector3.UP+Vector3.BACK)*.043,Color(warm,.9*(1.-t/.21)*smoothstep(6.,24.,distance)))
	m.surface_end()

func _ghost(p,record:PackedVector4Array):
	# A thin, fly-through trace of the player's own best run. Its timing tick
	# moves in real time, not with the current pilot; it has no collision body.
	trace.mesh.clear_surfaces()
	plane.mesh.clear_surfaces()
	while ghost_at+1<record.size() and record[ghost_at+1].w<=p.clock:ghost_at+=1
	if ghost_at+1>=record.size():return
	var lo:=maxi(0,ghost_at-6)
	var hi:=mini(lo+42,record.size()-1)
	var m = trace.mesh
	m.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(lo,hi):
		var a := record[k]
		var b := record[k+1]
		var x := Vector3(a.x,a.y,a.z)
		var y := Vector3(b.x,b.y,b.z)
		var fade := smoothstep(0.,5.,k-lo)*(1.-smoothstep(19.,42.,k-lo))
		_quad(m,x,y,Vector3.RIGHT*(.08+.012*(k-lo)),Color(.78,.79,1.,.45*fade))
	m.surface_end()
	var a:=record[ghost_at]
	var b:=record[ghost_at+1]
	var q:=a.lerp(b,clampf(inverse_lerp(a.w,b.w,p.clock),0.,1.))
	var v:=Vector3(q.x,q.y,q.z)
	var forward:=Vector3(b.x-a.x,b.y-a.y,b.z-a.z).normalized()
	var right:=forward.cross(Vector3.UP).normalized()
	m=plane.mesh
	m.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.,1.]:
		_quad(m,v,v+right*6.*side-forward*2.,Vector3.UP*.24,Color(.87,.81,1.,.74))
	m.surface_end()
