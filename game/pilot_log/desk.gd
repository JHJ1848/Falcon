extends Control

const Book=preload("res://pilot_log/logbook.gd")
const Tune=preload("res://pilot_log/calibration.gd")
const Badge=preload("res://pilot_log/insignia.gd")
const Fitting=preload("res://pilot_log/fitting.gd")
const Garage=preload("res://menu/tuning.gd")
const Reserve=preload("res://expedition/reserve.gd")
const TABS=["飞行档案","勋章","调校","个性化"]
const GLYPHS=["route","medal","tune","wings"]
const ROWS=7
const RULE=Color(.56,.83,.93,.22)
const GREEN=Color("81f1bd")
const DIM=Color(.57,.71,.80,.73)
const CENTER=HORIZONTAL_ALIGNMENT_CENTER
const RIGHT=HORIZONTAL_ALIGNMENT_RIGHT
var initial:="log0"
var hub
var frame:int
var book:Book
var tab:=0
var page:=0
var ledger:=0
var body:Control
var archive_body:Control
var archive_buttons:Dictionary={}
var archive:Control
var archive_title:Label
var sheets:Dictionary={}
var sheet:Control
var balance:Label
var station:=0
var choice:=0
var kind:=Book.FLAME
var outfit:=0
var fitting:Fitting
var command:Button
var caption:Label
var hint:Label
var digits:Array=[]
var options:Array=[]

func setup(menu):
	hub=menu
	book=Profile.logbook
	frame=Profile.active
	hub.title_bar("飞行员","P I L O T")
	var bar=hub.instrument(self,1028,35,206,52)
	hub.icon(bar,"cr",14,15,22,22,hub.SKY)
	balance=hub.label(bar,39,0,152,52,"",17,hub.INK,hub.mono,RIGHT)
	_build()

func cycle(direction:int):
	_select(posmod(tab+direction,TABS.size()))

func _select(index:int):
	if index<0 or index>=TABS.size():return
	if index==tab:
		hub.buttons["log"+str(tab)].grab_focus()
		return
	hub.hangar_audio.pilot_tab(index)
	tab=index
	choice=book.fleet[frame].maps[station]
	_reset_outfit()
	_build("log"+str(tab))

func _reset_outfit():
	outfit=book.fleet[frame][["flame","panel","serial"][kind]]

func act(id:String)->bool:
	if id=="back":
		hub.show_page("home","pilot")
		return true
	if not hub.buttons.has(id) or hub.buttons[id].disabled:return false
	var index:=id.right(1).to_int()
	if id.begins_with("log"):
		_select(index)
	elif id.begins_with("ledger"):
		if index!=ledger:
			hub.menu_audio.archive(index)
			ledger=index
			_show_sheet()
		hub.buttons[id].grab_focus()
	elif id in ["older","newer"]:
		hub.menu_audio.turn_page(id=="older")
		page+=1 if id=="older" else -1
		_show_sheet()
		var opposite:="newer" if id=="older" else "older"
		hub.buttons[opposite if hub.buttons[id].disabled else id].grab_focus()
	elif id.begins_with("rack"):
		if index!=station:hub.hangar_audio.rack(index)
		station=index
		choice=book.fleet[frame].maps[station]
		_build(id)
	elif id.begins_with("map"):
		if index!=choice:hub.hangar_audio.map_preview(station,index)
		choice=index
		_refresh_maps()
	elif id=="fit":
		var previous_credits:=Profile.credits
		if Profile.equip_map(station,choice):
			_refresh_maps()
			hub.buttons["map"+str(choice)].grab_focus()
			hub.hangar_audio.configured(Profile.credits<previous_credits,station)
		else:hub.hangar_audio.denied()
	elif id.begins_with("style"):
		if index!=kind:hub.hangar_audio.style_selector(index)
		kind=index
		_reset_outfit()
		_build(id)
	elif id.begins_with("sample"):
		_preview(index)
	elif id in ["tens+","tens-","unit+","unit-","factory"]:
		var previous_outfit:=outfit
		var number:=_display_number()
		var step:=1 if id.ends_with("+") else -1
		if id=="factory":outfit=-1
		elif id.begins_with("tens"):outfit=posmod(number/10+step,10)*10+number%10
		else:outfit=(number/10)*10+posmod(number%10+step,10)
		if previous_outfit!=outfit:hub.hangar_audio.number_wheel(id)
		_refresh_style()
	elif id=="install":
		if Profile.equip_style(kind,outfit):
			_refresh_style()
			var key:="factory" if kind==Book.SERIAL else "sample"+str(outfit)
			hub.buttons[key].grab_focus()
			hub.hangar_audio.styled(kind)
		else:hub.hangar_audio.denied()
	elif id=="align":
		fitting.reset_angle()
	else:return false
	return true

func _build(focus:=""):
	if fitting:hub.models.release_cards(frame)
	if is_instance_valid(body):
		for key in hub.buttons.keys():
			if not body.is_ancestor_of(hub.buttons[key]):continue
			if body==archive_body:archive_buttons[key]=hub.buttons[key]
			hub.buttons.erase(key)
		if body==archive_body:body.hide()
		else:
			remove_child(body)
			body.queue_free()
	options.clear()
	digits.clear()
	fitting=null
	L10n.assign(balance,Garage.credits(Profile.credits))
	if tab==0 and archive_body:
		body=archive_body
		hub.buttons.merge(archive_buttons)
		archive_buttons.clear()
		body.show()
		hub.buttons.back.focus_neighbor_right=hub.buttons.back.get_path_to(hub.buttons.log0)
		hub.buttons.log0.grab_focus()
		return
	body=hub.box(self,Control.new(),0,0,1280,720)
	if tab==0:archive_body=body
	for i in TABS.size():
		var button=hub.key_button(body,"log"+str(i),420+i*148,36,138,50,TABS[i],GLYPHS[i],tab==i,17,"Q / E  切换页面")
		if i==0:button.focus_neighbor_left=button.get_path_to(hub.buttons.back)
	hub.buttons.back.focus_neighbor_right=hub.buttons.back.get_path_to(hub.buttons.log0)
	match tab:
		0:_operator(); _archive()
		1:_operator(); _awards()
		2:_tuning()
		3:_style()
	if not focus.is_empty():
		if not hub.buttons.has(focus) or hub.buttons[focus].disabled:
			focus="log"+str(tab)
		hub.buttons[focus].grab_focus()

func _next_unlock(rank_id:int)->String:
	var next:=rank_id+1
	if next>Book.RANK_XP.size():return "最高等级"
	var items:=PackedStringArray()
	if next==Book.GATES[Book.SERIAL][0]:items.append("自选编号")
	for i in Profile.PAINT_RANK.size():
		if Profile.PAINT_RANK[i]==next:items.append(Profile.PAINT_NAMES[i+Profile.PAINT_NEED.size()]+"涂装")
	for i in Book.PLUMES.size():
		if Book.GATES[Book.FLAME][i]==next:items.append(Book.PLUMES[i]+"尾焰")
	for i in Book.PANELS.size():
		if Book.GATES[Book.PANEL][i]==next:items.append(Book.PANELS[i]+"座舱")
	if items.is_empty():items.append("E 技能快速周转")
	return "Lv.%02d    "%next+"  /  ".join(items.slice(0,2))

func _operator():
	var panel=hub.instrument(body,45,112,360,564)
	var lv:=book.rank()
	var badge=Badge.new()
	badge.wings=true
	badge.rank_id=lv
	hub.box(panel,badge,16,18,328,118)
	hub.label(panel,18,137,324,43,Book.RANK_TITLES[lv-1],27,hub.INK,hub.bold,CENTER)
	var final_level:=lv==Book.RANK_XP.size()
	var limit:int=Book.RANK_XP[lv-1 if final_level else lv]
	var fill:float=1. if final_level else float(book.xp-Book.RANK_XP[lv-1])/(limit-Book.RANK_XP[lv-1])
	hub.label(panel,25,193,90,28,"Lv.%02d"%lv,19,hub.SKY,hub.mono)
	var amount:="%s XP"%Profile.format_cr(book.xp) if final_level else "%d / %d XP"%[book.xp,limit]
	hub.label(panel,114,193,220,28,amount,17,hub.INK,hub.mono,RIGHT)
	hub.line(panel,25,231,309,5,RULE)
	hub.line(panel,25,231,309.*fill,5,hub.SKY)
	hub.label(panel,25,245,310,34,_next_unlock(lv),16,hub.AMBER,hub.bold)
	hub.line(panel,25,291,309,1,RULE)
	var distance:=0.
	var seconds:=0.
	for craft in book.fleet:
		distance+=craft.distance
		seconds+=craft.seconds
	var rows=[
		["launch","任务胜场",str(book.wins())],
		["cycle","限时事件胜场",str(book.wins(true))],
		["shield","安全返航",str(book.landings)],
		["jet","结算航程","%.1f km"%(distance*.001)],
		["route","结算时长",_duration(seconds) if seconds>0. else "—"]]
	for i in rows.size():
		var y:=307+47*i
		hub.icon(panel,rows[i][0],25,y+10,22,22,hub.SKY)
		hub.label(panel,60,y,128,42,rows[i][1],17,hub.MUTED)
		hub.label(panel,183,y,151,42,rows[i][2],19,hub.INK,hub.mono,RIGHT)

func _duration(seconds:float)->String:
	var s:=roundi(seconds)
	if s<=0:return "—"
	return "%02d:%02d:%02d"%[s/3600,s/60%60,s%60] if s>=3600 else "%02d:%02d"%[s/60,s%60]

func _archive():
	archive=hub.instrument(body,423,112,811,564)
	archive_title=hub.label(archive,26,15,326,48,"",24,hub.INK,hub.bold)
	for i in 3:
		hub.key_button(archive,"ledger"+str(i),432+i*119,15,110,46,["航次","任务","限时"][i],"",i==ledger,17)
	_show_sheet()

func _show_sheet():
	# The book cannot change during a visit. Keep at most three history
	# pages and two reports, and release them with the current desk.
	if sheet:sheet.hide()
	L10n.assign(archive_title,["最近 %d 架次"%Book.HISTORY_LIMIT,"任务战绩","限时事件"][ledger])
	for i in 3:
		var button:Button=hub.buttons["ledger"+str(i)]
		var mat:ShaderMaterial=button.get_child(0).material
		mat.set_shader_parameter("tint",hub.CLEAR if ledger==i else hub.FROST)
		mat.set_shader_parameter("shine",.14 if ledger==i else .21)
		button.get_child(1).add_theme_color_override("font_color",hub.DARK if ledger==i else hub.INK)
	var key:=page if ledger==0 else -ledger
	hub.buttons.erase("newer")
	hub.buttons.erase("older")
	if not sheets.has(key):
		sheet=hub.box(archive,Control.new(),0,0,811,564)
		sheets[key]=sheet
		if ledger==0:_history(sheet)
		else:_report(sheet,ledger==2)
	else:
		sheet=sheets[key]
		sheet.show()
		if ledger==0:
			for id in ["newer","older"]:hub.buttons[id]=sheet.get_node("Key_"+id)

func _history(panel:Control):
	var rows:=book.history
	var titles=["行动","战机","用时","航程","经验","报酬"]
	var x:=[26,199,317,426,555,655]
	var w:=[166,103,94,106,77,125]
	for i in titles.size():
		hub.label(panel,x[i],75,w[i],32,titles[i],16,hub.SKY,hub.bold,HORIZONTAL_ALIGNMENT_LEFT if i<2 else RIGHT)
	hub.line(panel,26,116,754,1,RULE)
	if rows.is_empty():
		hub.icon(panel,"route",369,192,74,74,DIM)
		hub.label(panel,25,276,761,40,"等待首次飞行记录",23,hub.INK,hub.bold,CENTER)
		hub.label(panel,25,319,761,32,"完成航线、挑战任务或在自由飞行中返航",17,hub.MUTED,hub.regular,CENTER)
	else:
		for i in mini(ROWS,rows.size()-page*ROWS):
			var row:Dictionary=rows[page*ROWS+i]
			var y:=119+i*50
			var ok:bool=row.won
			hub.icon(panel,"check" if ok else "cross",26,y+14,21,21,GREEN if ok else hub.AMBER)
			hub.label(panel,56,y,135,48,row.mode,17,hub.INK,hub.bold)
			var values=[Profile.catalog[row.frame].id,_duration(row.seconds),
				"%.1f km"%(row.distance*.001) if row.distance>0. else "—","+%d"%row.xp,"+%s CR"%Profile.format_cr(row.cr)]
			for n in range(1,6):
				var color:Color=hub.SKY if n==4 else (hub.INK if n==5 else hub.MUTED)
				hub.label(panel,x[n],y,w[n],48,values[n-1],16,color,hub.mono,HORIZONTAL_ALIGNMENT_LEFT if n==1 else RIGHT)
			hub.line(panel,26,y+49,754,1,RULE)
	hub.label(panel,25,494,490,44,"途中发现与限时事件单独结算",15,hub.MUTED)
	var newer=hub.key_button(panel,"newer",560,494,50,44,"","back",false,18,"更新的记录")
	var older=hub.key_button(panel,"older",729,494,50,44,"","arrow",false,18,"更早的记录")
	var pages:=maxi(1,ceili(float(rows.size())/ROWS))
	hub.label(panel,612,494,115,44,"%02d  /  %02d"%[page+1,pages],16,hub.INK,hub.mono,CENTER)
	if page==0:hub.disable(newer)
	if page+1>=pages:hub.disable(older)

func _report(panel:Control,local_event:bool):
	var names:Array=Reserve.EVENTS if local_event else Book.ASSIGNMENTS
	var fields=["事件  /  地标" if local_event else "任务","胜场 / 尝试","最佳分数","累计经验","累计报酬"]
	var x=[26,269,393,520,650]
	var width=[238,104,113,107,130]
	for n in fields.size():
		hub.label(panel,x[n],75,width[n],32,fields[n],16,hub.SKY,hub.bold,HORIZONTAL_ALIGNMENT_LEFT if n==0 else RIGHT)
	hub.line(panel,26,116,754,1,RULE)
	for i in names.size():
		var row:=book.event(i) if local_event else book.operation(i)
		var step:=mini(58,360/names.size())
		var y:=119+i*step
		var won:bool=row.wins>0
		hub.icon(panel,"check" if won else "target",26,y+(step-24)/2,21,21,GREEN if won else DIM)
		hub.label(panel,55,y,110 if local_event else 190,step-2,names[i],17,hub.INK,hub.bold)
		if local_event:
			var visible_site:=book.discovered(i/2,i%2)
			var site:String=Reserve.TITLES[i] if visible_site else ["海岸","盆地","雪岭"][i/2]+"  ·  未发现"
			hub.label(panel,147,y,117,step-2,site,15,hub.MUTED)
		var values=["%d / %d"%[row.wins,row.attempts],Profile.format_cr(row.best) if won else "—",
			Profile.format_cr(row.xp),Garage.credits(row.credits)]
		for n in range(1,fields.size()):
			hub.label(panel,x[n],y,width[n],step-2,values[n-1],16,hub.SKY if n==3 else hub.INK,hub.mono,RIGHT)
		hub.line(panel,26,y+step-1,754,1,RULE)
	var note:="途中事件单独计分，地标发现奖励不计入此表" if local_event else "完成任务可推进下一机型解锁"
	hub.label(panel,26,495,750,40,note+"    /    仅胜场更新最佳分数",15,hub.MUTED)

func _awards():
	var badges:=book.badges(Profile)
	for i in badges.size():
		var data:Array=badges[i]
		var current:int=data[3]
		var target:int=data[4]
		var won:=current>=target
		var hue:Color=hub.AMBER if won else hub.SKY
		var panel=hub.instrument(body,423+274*(i%3),112+192*(i/3),263,180)
		var pin=Badge.new()
		pin.earned=won
		pin.modulate.a=1. if won else .64
		hub.box(panel,pin,13,12,69,72)
		hub.icon(panel,data[2],35,31,25,25,hue)
		hub.label(panel,88,16,164,34,data[0],20,hub.INK,hub.bold)
		hub.label(panel,88,51,145,27,"已获得" if won else "%d / %d"%[current,target],16,hue,hub.bold)
		if won:hub.icon(panel,"check",218,54,19,19,hue)
		hub.label(panel,16,93,231,38,data[1],16,hub.MUTED,hub.regular,CENTER)
		hub.line(panel,19,147,225,4,RULE)
		hub.line(panel,19,147,225.*current/target,4,hue)

func _selection(button:Button,on:bool):
	var pane=button.get_child(0).material
	pane.set_shader_parameter("tint",Color(.046,.215,.314,.94) if on else Color(.021,.066,.101,.79))
	button.get_node("Mark").visible=on

func _mark(button:Button):
	var indicator=hub.line(button,5,12,3,button.size.y-24,hub.SKY)
	indicator.name="Mark"

func _command(panel:Control,x:int,y:int,width:int):
	command=hub.key_button(panel,"fit" if tab==2 else "install",x,y,width,56,"","",true)
	caption=hub.label(command,0,0,width,56,"",18,hub.DARK,hub.bold,CENTER)

func _action(title:String,available:bool):
	command.disabled=not available
	command.modulate.a=1. if available else .60
	command.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND if available else Control.CURSOR_ARROW
	command.accessibility_name=L10n.ui(title)
	L10n.assign(caption,title)

func _tuning():
	var panel=hub.instrument(body,45,112,300,564)
	var craft:Dictionary=book.fleet[frame]
	var plane:Dictionary=Profile.catalog[frame]
	hub.label(panel,23,16,253,41,plane.id+"   "+plane.name,23,hub.INK,hub.bold)
	hub.label(panel,23,54,252,27,"专属调校    /    Lv.%02d"%book.rank(),16,hub.SKY,hub.bold)
	for i in Tune.STOCK.size():
		var button=hub.key_button(panel,"rack"+str(i),17,99+i*84,266,74,"","",false,18,Tune.title(frame,i))
		if i>=Tune.SKILL_Q:
			preload("res://systems/skill_badge.gd").mount(button,frame,i-Tune.SKILL_Q,Rect2(10,15,45,45))
		else:hub.icon(button,Tune.ICONS[i],19,23,27,27,hub.SKY if station==i else hub.MUTED)
		hub.label(button,60,6,182,31,Tune.title(frame,i),18,hub.INK,hub.bold)
		var installed=hub.label(button,60,36,191,28,Tune.MAPS[i][craft.maps[i]],15,hub.SKY if station==i else hub.MUTED)
		installed.name="Installed"
		_mark(button)
		_selection(button,i==station)
	var bank=hub.instrument(body,363,112,871,564)
	hub.label(bank,28,16,366,45,Tune.title(frame,station),25,hub.INK,hub.bold)
	hub.label(bank,378,16,464,45,"每项可装一套    /    已购买的方案可免费切换",16,hub.MUTED,hub.regular,RIGHT)
	for i in 3:
		var title:String=Tune.MAPS[station][i]
		var selected=hub.key_button(bank,"map"+str(i),24,78+i*111,823,99,"","",false,18,title)
		_mark(selected)
		options.append(selected)
		hub.label(selected,21,15,163,36,title,20,hub.INK,hub.bold)
		var gate:=Tune.required(station,i)
		hub.label(selected,21,50,158,29,"原厂" if i==0 else "Lv.%02d"%gate,15,hub.MUTED,hub.mono if i!=0 else hub.bold)
		hub.line(selected,189,19,1,60,RULE)
		var trade:=Tune.trade(frame,station,i)
		hub.label(selected,214,14,368,34,trade[0],18,GREEN if i else hub.INK,hub.bold)
		hub.label(selected,214,50,368,30,trade[1],17,hub.AMBER if i else hub.MUTED)
		var state=hub.label(selected,576,12,220,74,"",18,hub.INK,hub.bold,RIGHT)
		state.name="State"
		selected.accessibility_name=L10n.ui("%s，%s，%s"%[title,trade[0],trade[1]])
	hub.line(bank,27,423,818,1,RULE)
	hint=hub.label(bank,27,442,512,94,"",17,hub.INK,hub.bold)
	_command(bank,551,455,296)
	_refresh_maps()

func _map_summary()->String:
	var craft:Dictionary=book.fleet[frame]
	if station>=Tune.SKILL_Q:
		var slot:=station-Tune.SKILL_Q
		var tier:int=Profile.software[frame][Tune.Avionics.SCHEDULER]
		return "生效 %.2f s     /     冷却 %.2f s"%[Tune.skill_time(frame,slot,choice),Tune.skill_cd(frame,slot,choice,tier)*maxf(.50,1.-Profile.depot.stats(frame,Profile.levels[frame]).reset*.01)]
	# Derive a preview on a detached pilot. Its stock integrator has already
	# applied the current maps. Re-establish just the trial baselines.
	var demo=Garage.pilot(frame,Profile.levels[frame])
	var baseline:Array=craft.maps
	var selected:=baseline.duplicate()
	selected[station]=choice
	if station==Tune.AERO:
		var threshold:float=demo._clean_stall-Tune.stall_delta(frame,baseline[station])+Tune.stall_delta(frame,choice)
		var roll:float=demo.roll_limit()/book.roll_factor(frame)*Tune.roll_factor(frame,choice)
		return "滚转 %.1f°/s     /     失速 %.1f km/h"%[rad_to_deg(roll),threshold*3.6]
	var top:float=demo._sprint-Tune.sprint_delta(frame,baseline)+Tune.sprint_delta(frame,selected)
	top=Profile.Design.redline(top,demo.kit)
	var seconds:float=demo._duration+(Tune.duration_delta(frame,selected)-Tune.duration_delta(frame,baseline))*(1.+demo.kit.capacity*.01)
	return "平飞加力 %.1f km/h     /     持续 %.2f s"%[top*3.6,seconds]

func _refresh_maps():
	L10n.assign(balance,Garage.credits(Profile.credits))
	var fitted:int=book.fleet[frame].maps[station]
	L10n.assign(hub.buttons["rack"+str(station)].get_node("Installed"),Tune.MAPS[station][fitted])
	for i in options.size():
		_selection(options[i],i==choice)
		var cost:=book.map_price(frame,station,i)
		var state:Label=options[i].get_node("State")
		if i==fitted:L10n.assign(state,"已装配")
		elif book.rank()<Tune.required(station,i):L10n.assign(state,"Lv.%d 解锁"%Tune.required(station,i))
		else:L10n.assign(state,Garage.credits(cost) if cost>0 else "可装配")
		state.add_theme_color_override("font_color",hub.SKY if i==fitted else hub.MUTED)
	var gate:=Tune.required(station,choice)
	var price:=book.map_price(frame,station,choice)
	L10n.assign(hint,_map_summary())
	if choice==fitted:_action("已装配",false)
	elif gate>book.rank():_action("飞行员 Lv.%d 解锁"%gate,false)
	elif Profile.credits<price:_action("还差 "+Garage.credits(price-Profile.credits),false)
	elif price==0:_action("装配"+Tune.MAPS[station][choice],true)
	else:_action("购买并装配    "+Garage.credits(price),true)

func _style():
	var panel=hub.instrument(body,45,112,758,564)
	var plane:Dictionary=Profile.catalog[frame]
	hub.label(panel,25,13,376,51,plane.id+"    /    "+plane.name,22,hub.INK,hub.bold)
	hub.label(panel,422,13,306,51,"涂装    "+Profile.PAINT_NAMES[Profile.paint[frame]],17,hub.SKY,hub.bold,RIGHT)
	fitting=Fitting.new()
	hub.box(panel,fitting,12,69,734,409)
	fitting.setup(hub,frame,kind)
	if kind!=Book.PANEL:
		hub.label(panel,24,489,473,48,"拖动旋转    /    滚轮缩放",16,hub.MUTED)
		hub.key_button(panel,"align",596,489,136,46,"复位","orbit",false,17)
	else:
		hub.label(panel,26,486,705,42,"座舱仪表试色    /    警告色始终保留",16,hub.MUTED)
	var bank=hub.instrument(body,821,112,413,564)
	for i in 3:
		hub.key_button(bank,"style"+str(i),21+126*i,23,118,47,["尾焰","座舱","编号"][i],["engine","director","manual"][i],kind==i,17)
	if kind==Book.SERIAL:_drums(bank)
	else:_swatches(bank)
	hint=hub.label(bank,19,434,375,37,"",16,hub.MUTED,hub.regular,CENTER)
	_command(bank,21,484,370)
	_refresh_style()

func _swatches(panel:Control):
	var names:Array=Book.PLUMES if kind==Book.FLAME else Book.PANELS
	var step:=56 if kind==Book.FLAME else 67
	for i in names.size():
		var label:String=names[i]
		var button=hub.key_button(panel,"sample"+str(i),21,94+i*step,370,step-7,"","",false,18,label)
		_mark(button)
		options.append(button)
		var h:int=step-7
		var tints:Array=[]
		if kind==Book.PANEL:
			var theme_colors:=book.instrument_colors(frame,i)
			tints=[theme_colors.crt,theme_colors.line,theme_colors.ink]
		else:
			var color:Color=Book.COLORS[i] if i>0 else Color("60a4ff")
			tints=[color.darkened(.5),color,Color("ffd0a2") if i==0 else color.lightened(.66)]
		for bar in 3:
			hub.line(button,20+bar*15,(h-21)/2,15,21,tints[bar])
		hub.label(button,81,0,140,h,label,18,hub.INK,hub.bold)
		var state=hub.label(button,222,0,124,h,"",16,hub.SKY,hub.bold,RIGHT)
		state.name="State"
		button.focus_entered.connect(_preview.bind(i))

func _drums(panel:Control):
	var place:="主翼上表面" if frame==2 else "双侧垂尾"
	hub.label(panel,22,90,369,38,place+"    /    00 – 99",17,hub.SKY,hub.bold,CENTER)
	for i in 2:
		var prefix:="tens" if i==0 else "unit"
		var x:=85+i*128
		var help:="十位" if i==0 else "个位"
		hub.key_button(panel,prefix+"+",x,140,114,47,"＋","",false,24,help+"加一")
		hub.glass(panel,x,195,114,91,14,Color(.014,.044,.088,.9))
		var digit=hub.label(panel,x,195,114,91,"",65,hub.INK,hub.mono,CENTER)
		digits.append(digit)
		hub.line(panel,x+5,240,104,2,Color(.02,.045,.089,.75))
		hub.key_button(panel,prefix+"-",x,295,114,47,"−","",false,24,help+"减一")
	hub.key_button(panel,"factory",85,365,242,48,"恢复原厂    %02d"%Book.FACTORY_NUMBERS[frame],"cycle",false,17)

func _display_number()->int:
	return outfit if outfit>=0 else Book.FACTORY_NUMBERS[frame]

func _preview(index:int):
	if index==outfit:return
	outfit=index
	hub.hangar_audio.swatch(index)
	_refresh_style()

func _refresh_style():
	var current:int=book.fleet[frame][["flame","panel","serial"][kind]]
	var name_text:String
	if kind==Book.SERIAL:
		name_text="编号 %02d"%_display_number()
		digits[0].text=str(_display_number()/10)
		digits[1].text=str(_display_number()%10)
	else:
		var names:Array=Book.PLUMES if kind==Book.FLAME else Book.PANELS
		name_text=names[outfit]
		for i in options.size():
			_selection(options[i],i==outfit)
			var state=options[i].get_node("State")
			if not book.can_equip(kind,i):L10n.assign(state,"Lv.%02d 解锁"%Book.GATES[kind][i])
			else:L10n.assign(state,"已应用" if i==current else "已解锁")
			state.add_theme_color_override("font_color",hub.SKY if i==current else hub.MUTED)
	fitting.preview(outfit)
	var available:=book.can_equip(kind,outfit)
	var installed:=current==outfit
	if not available:
		var gate:int=Book.GATES[kind][0 if kind==Book.SERIAL else outfit]
		L10n.assign(hint,"距 Lv.%d 还差 %d XP"%[gate,Book.RANK_XP[gate-1]-book.xp])
		_action("预览中    /    尚未解锁",false)
	elif installed:
		L10n.assign(hint,"已应用于"+Profile.catalog[frame].name)
		_action(name_text+"    /    已应用",false)
	else:
		L10n.assign(hint,"仅更改当前战机")
		_action("应用    "+name_text,true)
