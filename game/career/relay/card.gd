extends Button
## Button hit areas never move. The instrument, cartridge and engraved face
## are drawn on separate depth planes inside a single canvas item.
const Data=preload("res://career/relay/catalog.gd")
const F=preload("res://career/relay/finish.gd")
const BOX=Vector2(324.,414.)
const CENTER=BOX*.5
const HUB=Vector2(162.,130.)
var host
var slot:=0
var id:=""
var rank:=0
var tint:=Color.WHITE
var record:Array=[]
var level:=0
var maximum:=0
var preview:=""
var label:=""
var action:=""
var link:=""
var hint:=""
var forecast:=""
var breakthrough:=false
var fusion:=false
var focus:=0.
var cursor:=Vector2.ZERO
var tick:=0.
var intro:=0.
var delay:=0.
var keeper:Button
var locked:=false
var _particles:=PackedVector3Array()
var _preview_size:=18
var _action_size:=15
var _link_size:=15

func attach(panel,i:int):
	host=panel
	slot=i
	name="Cartridge%d"%(i+1)
	position=Vector2(127.+351.*slot,144.)
	size=BOX
	focus_mode=FOCUS_ALL
	mouse_default_cursor_shape=CURSOR_POINTING_HAND
	flat=true
	for key in ["normal","hover","pressed","focus","hover_pressed","disabled"]:
		add_theme_stylebox_override(key,StyleBoxEmpty.new())
	keeper=Button.new()
	keeper.flat=true
	keeper.position=Vector2(266,0)
	keeper.size=Vector2(54,51)
	keeper.focus_mode=FOCUS_NONE
	keeper.mouse_default_cursor_shape=CURSOR_POINTING_HAND
	for key in ["normal","hover","pressed","focus","hover_pressed","disabled"]:
		keeper.add_theme_stylebox_override(key,StyleBoxEmpty.new())
	add_child(keeper)
	keeper.pressed.connect(host.pin.bind(i))
	pressed.connect(host.select.bind(i))
	keeper.mouse_entered.connect(host.highlight.bind(i))
	mouse_entered.connect(host.highlight.bind(i))
	focus_entered.connect(host.focus_card.bind(i))
	gui_input.connect(_pointer)
	button_down.connect(queue_redraw)
	button_up.connect(queue_redraw)
	for n in 27:
		_particles.append(Vector3(fmod(1.61*n+.19*slot,1.),fmod(.713*n,1.),.37+.17*(n%4)))

func _pointer(event:InputEvent):
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
		accept_event()
		host.pin(slot)
	elif event is InputEventMouseMotion:
		cursor=(event.position-CENTER)/CENTER
		if not is_hovered():return
		if host.aim!=slot:host.highlight(slot)

func _fit(face:Font,value:String,width:float,pt:int)->int:
	while pt>13 and face.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x>width:
		pt-=1
	return pt

func fill(key:String,stagger:float):
	id=key
	record=Data.CARDS[id]
	var b=host.build
	var target:String=b.copies() if id=="copy" else id
	var stat:Array=Data.CARDS[target]
	level=b.level(target)
	maximum=Data.maximum(target)
	rank=Data.tier(id,b.level(id)+1)
	tint=Data.COLORS[rank]
	breakthrough=level==2
	fusion=b.can_evolve(Data.recipe(id),id) if not Data.recipe(id).is_empty() else false
	label=record[Data.NAME]
	preview=Data.formatted(target,level)
	if level==0 and target in ["forge","phoenix","rewind","scanner","copy"]:preview="—"
	if target=="charge":preview=Data.formatted("cell",b.level("cell"))
	preview+="  →  "+Data.formatted(target,level+1)
	hint=stat[Data.STAT]
	action=record[Data.NOTE]
	forecast=b.link(id)
	if id=="copy":
		action="复刻  /  "+str(stat[Data.NAME])+"   Lv.%d → %d"%[level,level+1]
	if target in Data.ONCE:
		forecast="仅下一航段生效"
	elif forecast.is_empty():
		if level+1<maximum:forecast="下一级    "+Data.formatted(target,level+2)
		else:forecast="强化至上限" if maximum>1 else "本局限装一件"
	link=("突破   " if breakthrough else "")+forecast
	# Shape the fixed labels once per deal, never during hover animation.
	_preview_size=_fit(host.bold,preview,159.,18)
	_action_size=_fit(host.regular,action,279.,15)
	_link_size=_fit(host.bold,link,228.,15)
	accessibility_name="%s %s %s %s %s %s"%[Data.RARITY[rank],label,hint,preview,action,link]
	intro=0.
	delay=stagger
	cursor=Vector2.ZERO
	focus=0.
	queue_redraw()

func set_pin(value:bool):
	locked=value
	keeper.accessibility_name="解锁" if locked else "锁定后刷新保留"
	queue_redraw()

func step(dt:float,fast:bool):
	var active:bool=(host.aim==slot or keeper.is_hovered()) and host.can_choose()
	var before:=focus
	if Profile.still:focus=float(active)
	else:focus=lerpf(focus,float(active),1.-exp(-dt*23.))
	tick+=dt
	intro=1. if fast else minf(1.,intro+dt)
	if not Profile.still or before!=focus:queue_redraw()

func _draw():
	if id.is_empty():return
	var calm:bool=Profile.still
	var u:=clampf((intro-delay)/(.39 if rank>=4 else .29),0.,1.)
	if u<=0.:return
	var reveal:=1.-pow(1.-u,3.)
	var chosen:bool=host.chosen==slot
	var press:float=0. if calm else float(button_pressed)*.035
	var center:=CENTER
	var scale_x:=maxf(.026,absf(cos((1.-reveal)*2.31)))
	var lean:=cursor*focus
	if calm:lean=Vector2.ZERO
	var size_gain:=.935+.065*reveal+(0. if calm else .023*focus)-press
	if not calm:
		center+=Vector2((slot-1)*65.*(1.-reveal),70.*(1.-reveal)-9.*focus+press*135.)
		if chosen:
			var time:float=host.elapsed
			size_gain+=.093*sin(minf(1.,time/.29)*PI)-.075*maxf(0.,1.-time/.068)
			center.y-=20.*smoothstep(.06,.29,time)
	var transform_plate:=Transform2D(Vector2(scale_x*size_gain,.041*lean.x),
		Vector2(.014*lean.y,size_gain*(1.-.009*absf(lean.y))),Vector2.ZERO)
	transform_plate.origin=center-transform_plate.basis_xform(CENTER)
	draw_set_transform_matrix(transform_plate)
	_frame(chosen,lean)
	if reveal<.32:
		F.text(self,host.gauge,0,224,BOX.x,"F    /    %02d"%(slot+1),35,tint,HORIZONTAL_ALIGNMENT_CENTER)
	else:
		_mechanism(lean)
		_type()
		if not calm:_shine(chosen)
	draw_set_transform_matrix(Transform2D.IDENTITY)

func _frame(chosen:bool,lean:Vector2):
	var plate:=Rect2(Vector2.ZERO,BOX)
	var power:=focus+float(chosen)
	if rank>=4 or power>.1:
		F.glow(self,host.light,CENTER,BOX*1.46,Color(tint,.16+.19*power))
	F.shell(self,Rect2(Vector2(3.,8.)-lean*4.,BOX),Color("030814dd"),Color("0a131fc9"),20.,3.)
	F.shell(self,plate,Color("0b1929").lerp(tint,.062+.07*power),Color(tint,.54+.37*power),19.,1.7)
	F.shell(self,plate.grow(-5.),Color("08121ffd"),Color(tint,.24),16.)
	# Cold-rolled edge with a pair of cut-outs and a recessed optical bay.
	var steel:=Color("30465c").lerp(tint,.12+.16*power)
	var a:=Vector2(20,2)
	var b:=Vector2(126,2)
	draw_polyline(PackedVector2Array([Vector2(2,20),a,b]),steel,4.,true)
	draw_polyline(PackedVector2Array([Vector2(197,412),Vector2(304,412),Vector2(322,394)]),steel,4.,true)
	draw_line(a,b,tint,2.,true)
	draw_line(Vector2(2.,112.),Vector2(2.,177.),tint,3.+focus,true)
	draw_line(Vector2(322.,232.),Vector2(322.,275.),Color(tint,.74),3.,true)
	for i in 5:
		var at:=Vector2(151.+i*7.,4.)
		draw_line(at,at+Vector2(3.,-3.),Color(tint,.56),2.,true)
	for at in [Vector2(14,391),Vector2(309,30)]:F.bolt(self,at)
	if rank>=4:
		# Brass on legendary, heated vermilion with a gold return on mythic.
		var edge:=Color("ffe6a0")
		F.shell(self,plate.grow(-8.),Color.TRANSPARENT,Color(edge,.44),14.)
		for k in 3:
			var y:=75.+9.*k
			draw_line(Vector2(0,y),Vector2(7,y+6.),edge,2.,true)
			draw_line(Vector2(317,BOX.y-y-6.),Vector2(324,BOX.y-y),edge,2.,true)

func _mechanism(lean:Vector2):
	var cheap:bool=host.cheap
	var phase:=0. if Profile.still else tick
	var bay:=HUB-lean*4.
	var rim:=Color(tint,.29+.27*focus)
	F.glow(self,host.light,HUB,Vector2(300.,204.),Color(tint,.22+.12*focus))
	for k in range(-3,4):
		var x:=HUB.x+k*37.
		draw_line(Vector2(x,57.),Vector2(x,205.),Color(tint,.046))
		var y:=HUB.y+k*22.
		draw_line(Vector2(30.,y),Vector2(294.,y),Color(tint,.046))
	for k in 4:
		var angle:=k*PI/2.+phase*.19+slot
		draw_arc(bay,83.,angle,angle+.69,15,rim,1.1,true)
		draw_arc(bay,74.,-angle,-angle+.61,11,Color(tint,.23),2.,true)
	for n in (9 if cheap else 21):
		var dir:=Vector2.from_angle(n*TAU/(9 if cheap else 21)+phase*.106)
		draw_line(bay+dir*77.,bay+dir*(80. if n%3 else 85.),rim,1.,true)
	if not cheap:
		for i in 8+rank*3:
			var star:=_particles[i]
			var k:=fmod(star.y+phase*star.z*.36,1.)
			var dot:=Vector2(29.+star.x*263.,207.-k*143.)
			draw_circle(dot,.68+.62*star.z,Color(tint,.68*sin(k*PI)))
	var at:=HUB+lean*9.
	at.y+=sin(phase*2.5+slot*PI*.33)*2.6
	var width:=263.+focus*12.
	F.part(self,id,at+Vector2(0,9),width,Color(.0,.02,.04,.59))
	F.part(self,id,at,width)
	# Height sweep is short and translucent so it never masks the part.
	var line_y:=fmod(phase*.27+.32*slot,1.)
	draw_line(Vector2(41.,62.+line_y*139.),Vector2(283.,62.+line_y*139.),
		Color(tint,(.045+.17*focus)*sin(line_y*PI)),1.,true)
	for side:float in [-1.,1.]:
		for level_index in 3:
			var y:=119.+level_index*10.
			var x:=HUB.x+side*130.
			draw_line(Vector2(x,y),Vector2(x+side*(9. if level_index==1 else 4.),y),rim,1.5,true)

func _type():
	var bold:Font=host.bold
	var body:Font=host.regular
	var accent:Color=Color("ffb465") if rank==5 else tint
	F.shell(self,Rect2(19.,15.,31.,26.),Color(tint,.1),Color(tint,.56),5.)
	F.text(self,host.gauge,20,34,29,str(slot+1),17,tint,HORIZONTAL_ALIGNMENT_CENTER)
	F.text(self,bold,59,33,56,Data.RARITY[rank],16,accent)
	for k in rank+1:
		var at:=Vector2(101.+k*8.,32.)
		draw_line(at,at+Vector2(4.,-9.),accent,3.,true)
	F.text(self,body,161,33,93,Data.SCHOOLS[record[Data.SCHOOL]],15,F.MUTED,HORIZONTAL_ALIGNMENT_RIGHT)
	var color:=F.WARM if locked else (F.INK if keeper.is_hovered() else F.MUTED)
	if locked or keeper.is_hovered():
		F.shell(self,Rect2(266,12,35,32),Color(color,.14),Color(color,.63),5.)
	F.lock(self,Vector2(283.,27.),locked,color)
	draw_line(Vector2(21.,219.),Vector2(303.,219.),Color(tint,.3))
	draw_line(Vector2(21.,219.),Vector2(62.,219.),tint,2.)
	F.text(self,bold,23,254,201,label,25,F.INK)
	if id in Data.ONCE:
		F.text(self,bold,199,252,100,"即时" if id=="copy" else "单段",15,F.WARM,HORIZONTAL_ALIGNMENT_RIGHT)
	else:
		F.text(self,host.gauge,190,244,108,"LV. %02d"%int(level+1),16,accent,HORIZONTAL_ALIGNMENT_RIGHT)
		F.pips(self,Vector2(302.-maximum*18.,252),tint,level,maximum,true)
	F.text(self,body,23,291,126,hint,15,F.MUTED)
	F.text(self,bold,137,292,163,preview,_preview_size,accent,HORIZONTAL_ALIGNMENT_RIGHT)
	F.text(self,body,23,329,281,action,_action_size,F.INK)
	F.shell(self,Rect2(20.,354.,284.,40.),Color(tint,.165 if fusion else .067),Color(tint,.48 if fusion else .18),7.)
	for i in 2:
		draw_arc(Vector2(39.+8.*i,374.),5.,0.,TAU,13,accent,1.55,true)
	F.text(self,bold,62,380,230,link,_link_size,accent if fusion or breakthrough else F.MUTED)

func _shine(chosen:bool):
	var travel:=fmod(tick*(.32+.16*focus)+.31*slot,1.)
	var x:=22.+travel*262.
	var color:=Color("ffe096") if rank==5 else tint
	var strength:=.21+focus*.39+rank*.06
	F.glow(self,host.light,Vector2(x,4.),Vector2(81.,14.),Color(color,strength))
	F.glow(self,host.light,Vector2(324.-x,410.),Vector2(71.,12.),Color(color,strength))
	if rank>=4 and intro-delay<.86:
		var wave:=clampf((intro-delay)*1.3,0.,1.)
		var a:=sin(wave*PI)
		F.glow(self,host.light,HUB,Vector2(89.,580.),Color(color,.51*a))
		draw_arc(HUB,133.*sqrt(wave),0.,TAU,54,Color(color,.5*(1.-wave)),3.)
	if chosen:
		var gain:=sin(minf(host.elapsed/.44,1.)*PI)
		F.glow(self,host.light,HUB,Vector2(410.,340.),Color(color,.77*gain))
		F.shell(self,Rect2(Vector2.ZERO,BOX).grow(2.*gain),Color(color,.09*gain),Color(color,gain),19.,3.)
