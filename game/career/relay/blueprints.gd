extends RefCounted
## The same IDs drive both diagrams. Pointer, D-pad and touch select a
## real catalogue entry and display its current and next installed values.
const Data=preload("res://career/relay/catalog.gd")
const Depot=preload("res://fleet/depot.gd")
const F=preload("res://career/relay/finish.gd")
var deck
var inventory:=false
var cursor:=0
var hidden:=false
var rows:Array[String]=[]
var rects:Array[Rect2]=[]

func open(panel,kit:=false):
	deck=panel
	inventory=kit
	hidden=deck.build.elites<1
	cursor=0
	rows.clear()
	rects.clear()
	if inventory:
		for id:String in Data.CARDS:
			if id in Data.RECIPES:continue
			var n:=rows.size()
			rects.append(Rect2(83.+187.*(n%6),133.+72.*(n/6),180.,63.))
			rows.append(id)
	else:
		for id:String in Data.RECIPES:
			var y:=133.+72.*(rows.size()/4)
			for key:String in Data.RECIPES[id]:
				rects.append(Rect2(83.+233.*(rows.size()%4),y,210.,63.))
				rows.append(key)
			rows.append(id)
			rects.append(Rect2(812.,y,386.,63.))
	for i in rows.size():
		if deck.build.has(rows[i]) or deck.build.charges(rows[i]):
			cursor=i
			break

func point(at:Vector2):
	for i in rects.size():
		if rects[i].has_point(at):
			_focus(i)
			return

func move(x:int,y:int):
	_focus(posmod(cursor+x+y*(6 if inventory else 4),rows.size()))

func _focus(index:int):
	if cursor==index:return
	cursor=index
	deck.sound("hover",.88)
	deck.queue_redraw()

func _redacted(i:int)->bool:
	return hidden and not inventory and i>=rows.size()-4

func paint():
	var b=deck.build
	var title:="部件清单" if inventory else "进化图谱"
	var note:="换机保留全部等级   /   休眠卡需换回兼容机型" if inventory else "三件齐备自动进化，原有强化保留"
	F.text(deck,deck.bold,84,71,245,title,31)
	F.text(deck,deck.regular,84,106,675,note,16,F.MUTED)
	F.text(deck,deck.bold,695,66,503,"%s   /   %d 层强化    %d 项进化"%( [b.dominant(),b.build_size(),b.evolutions.size()] ),19,F.CYAN,HORIZONTAL_ALIGNMENT_RIGHT)
	F.text(deck,deck.regular,696,104,502,"完成目标 %d     精英 %d     合约 %d     零件 %d"%[b.wins,b.elites,b.successes,b.parts],16,F.MUTED,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in rows.size():
		var id:=rows[i]
		var r:=rects[i]
		var info:Array=Data.CARDS[id]
		var offline:bool=not b.online(id)
		var active:bool=not offline and (b.has(id) or b.charges(id))
		var lv:int=b.level(id)
		var rare:=Data.tier(id,lv)
		var final:bool=id in Data.RECIPES
		var tint:Color=Data.COLORS[rare]
		var mask:=_redacted(i)
		if mask:
			active=false
			tint=F.MUTED
		var edge:=Color(tint,.79 if active else .2)
		var face:=Color("0a1829").lerp(tint,.111 if active else .015)
		if i==cursor:
			edge=F.CYAN
			face=face.lightened(.117)
		F.shell(deck,r,face,edge,9.,1.9 if i==cursor else 1.)
		var at:=r.position
		if mask:
			F.lock(deck,r.position+Vector2(33,31),true,F.MUTED)
			F.text(deck,deck.bold,at.x+61,at.y+37,r.size.x-73.,"精英目标达成后揭示" if final else "未解密",16,F.MUTED)
			continue
		F.part(deck,id,at+Vector2(30. if inventory else 34.,31.),68. if inventory else 82.,Color.WHITE if active else Color(.7,.83,1.,.47))
		var caption:String=info[Data.NAME]
		var inset:=61. if inventory else 71.
		F.text(deck,deck.bold,at.x+inset,at.y+27,r.size.x-inset-2.,caption,16 if not final else 18,F.INK if active else F.MUTED)
		var state:="待装配"
		if active:
			state="Lv.%d  ·  %s"%[maxi(1,lv),Data.formatted(id,maxi(1,lv))]
			if b.charges(id):state="已装载  ·  单段"
			if id=="phoenix" and b.rescued:state="已消耗"
		elif offline:state="休眠  ·  Lv.%d"%lv if lv>0 else "需要插件"
		elif id in Data.INTERFACES:state="挂载已接通"
		elif id in Data.ONCE:state="即时强化" if id=="copy" else "单段补给"
		elif not final:state=Data.RARITY[rare]+"  ·  "+Data.SCHOOLS[info[Data.SCHOOL]]
		if final:
			var count:=0
			for part in Data.RECIPES[id]:
				if b.has(part):count+=1
			state=("已激活" if active else "%d / 3"%count)+"    ·    "+str(info[Data.STAT])+"   "+Data.formatted(id,1)
			F.text(deck,deck.bold,r.end.x-78.,at.y+27,62.,Data.RARITY[rare],15,tint,HORIZONTAL_ALIGNMENT_RIGHT)
		F.text(deck,deck.regular,at.x+inset,at.y+50,r.size.x-inset-2.,state,13 if inventory else 14,F.WARM if offline and lv>0 else (tint if active or final else F.MUTED))
		if not inventory and not final:
			var from:=Vector2(r.end.x+3.,r.get_center().y)
			var to:=from+Vector2(17. if i%4<2 else 46.,0.)
			deck.draw_line(from,to,edge,1.5,true)
			if i%4<2:deck.draw_line((from+to)*.5-Vector2(0,6),(from+to)*.5+Vector2(0,6),edge,1.5,true)
			else:deck.draw_polyline(PackedVector2Array([to-Vector2(7.,4.),to,to-Vector2(7.,-4.)]),edge,2.,true)
	_detail()

func _detail():
	var id:=rows[cursor]
	var b=deck.build
	var note:="穿过精英航段的金色光环，完成目标后解密最后一条进化路线。"
	var extra:=""
	if not _redacted(cursor):
		var info:Array=Data.CARDS[id]
		note=info[Data.NAME]+"    /    "+info[Data.NOTE]
		var lv:int=b.level(id)
		extra=info[Data.STAT]+"   "+Data.formatted(id,maxi(1,lv))
		if lv<Data.maximum(id):
			extra=info[Data.STAT]+"   "+Data.formatted(id,lv)+"  →  "+Data.formatted(id,lv+1)
		if id in Data.INTERFACES:
			var options:=PackedStringArray()
			for key:String in Data.INTERFACES[id]:options.append(Depot.MODULES[key][Depot.TITLE])
			note=info[Data.NOTE]+"   /   "+" · ".join(options)
		if id=="copy":
			var target:String=b.copies()
			extra="暂无目标" if target=="" else "复刻目标   "+str(Data.CARDS[target][Data.NAME])
	F.text(deck,deck.bold,84,604,763,note,17,F.INK)
	F.text(deck,deck.bold,816,604,382,extra,17,F.CYAN,HORIZONTAL_ALIGNMENT_RIGHT)
