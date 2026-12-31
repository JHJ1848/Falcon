extends RefCounted
## Presentation ledger. Never mutates the actual score, rewards or combo.
## A simulation step can emit several awards before a single rendered frame.
const Layout=preload("res://systems/hud_layout.gd")
enum Cue { NONE, STREAM, NORMAL, LINK, PRECISE, SURGE, CLOSED }
const LIFE:=1.43
var rows:Array[Dictionary]=[]
var total:=0
var shown:=0.
var combo:=0
var age:=LIFE
var attack:=1.
var row_motion:=1.
var cue:=Cue.NONE
var settle:=false
var _quiet:=1.
var _source:=0.
var _ramp:=1.

func reset():
	rows.clear()
	total=0
	shown=0.
	combo=0
	age=LIFE
	attack=1.
	row_motion=1.
	cue=Cue.NONE
	settle=false
	_quiet=1.
	_ramp=1.
	_source=0.

func award(label:String,amount:int,links:int=0,tone:int=Cue.NORMAL):
	if amount<=0:return
	if age>=LIFE:reset()
	# A fresh value starts at the current interpolated value, even when
	# several rewards overlap. Merge frequent points without flicker.
	if _ramp>=1. or tone!=Cue.STREAM:
		_source=shown
		_ramp=0.
	total+=amount
	if links>0:combo=links
	settle=false
	age=0.
	var found:=false
	for row in rows:
		if row.label==label:
			row.amount+=amount
			found=true
			break
	if not found:
		if rows.size()==3:rows.pop_front()
		rows.append({"label":label,"amount":amount})
		row_motion=0.
	if tone!=Cue.STREAM or _quiet>=.25:
		if links>=8 and tone!=Cue.STREAM:tone=Cue.SURGE
		cue=maxi(cue,tone)
		_quiet=0.
		attack=0.

func close_chain(count:int):
	if count<3:
		combo=0
		return
	if age>=LIFE:reset()
	combo=count
	settle=true
	cue=Cue.CLOSED
	age=.36
	attack=0.

func advance(dt:float):
	if age>=LIFE:return
	age+=dt
	_quiet+=dt
	row_motion=minf(1.,row_motion+dt/.12)
	attack=minf(1.,attack+dt/.21)
	_ramp=minf(1.,_ramp+dt/.124)
	shown=lerpf(_source,total,1.-pow(1.-_ramp,3.))
	if age>=LIFE:reset()

func take_cue()->int:
	var out:=cue
	cue=Cue.NONE
	return out

static func anchor(size:Vector2,cockpit:bool,blocked:Array,drawer:bool)->Vector2:
	var bounds:=Layout.safe(size)
	var center:=Vector2(size.x*.5,bounds.position.y+bounds.size.y*(.76 if cockpit else .852))
	var bottom:=bounds.end.y-34.
	if drawer:bottom=minf(bottom,Layout.dock(bounds).position.y-32.)
	center.y=minf(center.y,bottom)
	for dy in [0.,-54.,-108.,-144.,-204.]:
		for dx in [0.,-125.,125.]:
			var pt:=center+Vector2(dx,dy)
			var box:=Rect2(pt-Vector2(101.,98.),Vector2(202.,126.))
			if bounds.encloses(box) and Layout.fits(box,blocked):return pt.round()
	return Vector2.INF

func _text(hud,font:Font,point:Vector2,width:float,value:String,align:int,pt:int,ink:Color):
	var pos:=point.round()
	L10n.draw(hud,font,pos+Vector2(0.,1.5),value,align,width,pt,Color(.01,.02,.03,ink.a*.52))
	L10n.outline(hud,font,pos,value,align,width,pt,2,Color(.01,.015,.02,ink.a*.83))
	L10n.draw(hud,font,pos,value,align,width,pt,ink)

func paint(hud):
	if age>=LIFE:return
	var g=hud.game
	var deck=g.touch_deck if Profile.touch_ui else null
	var block:Array=deck.score_exclusions() if is_instance_valid(deck) else []
	var origin:=anchor(hud.size,g.viewmode==4,block,is_instance_valid(deck) and deck.drawer_visible())
	if not origin.is_finite():return
	if g.viewmode==4 and not Profile.touch_ui and not g.flight_display.drawer_open:
		origin=Vector2(hud.size.x-137.,108.)
	var fade:=smoothstep(1.,LIFE,age)
	var strength:float=1.-fade
	var bump:=sin(attack*PI)*exp(-attack*1.66)
	var zoom:float=[.90,1.,1.09][Profile.hud_size]
	hud.draw_set_transform(origin-Vector2(0.,12.*fade),0.,Vector2.ONE*zoom)
	for i in rows.size():
		var row:=rows[i]
		var y:=-31.-(rows.size()-i-1)*17.+10.*pow(1.-row_motion,2.)
		var a:=strength*(.65+.22*(i+1)/rows.size())*(.48+.52*row_motion if i==rows.size()-1 else 1.)
		var color:=Color(1.,1.,1.,a)
		_text(hud,hud.bold,Vector2(-99.,y),127.,row.label,HORIZONTAL_ALIGNMENT_RIGHT,13,color)
		_text(hud,hud.gauge,Vector2(37.,y),60.,"+"+str(row.amount),HORIZONTAL_ALIGNMENT_LEFT,14,color)
	if total>0:
		_text(hud,hud.gauge,Vector2(-95.,0.),190.,"+"+str(maxi(1,roundi(shown))),HORIZONTAL_ALIGNMENT_CENTER,roundi(26.+5.*bump),Color(1.,1.,1.,strength))
	if combo>=2:
		var ink:=Color(1.,1.,1.,.84*strength) if combo<8 or settle else Color(1.,.81,.48,strength)
		_text(hud,hud.bold,Vector2(-101.,19. if total>0 else 0.),202.,"×%d  "%combo+L10n.ui("连击结束" if settle else "连击"),HORIZONTAL_ALIGNMENT_CENTER,13,ink)
	hud.draw_set_transform(Vector2.ZERO)
