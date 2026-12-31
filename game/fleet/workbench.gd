extends Control
## Mechanical workshop. Input and quote controls are live before the
## high-resolution asset arrives. No pointer event loads a model.
const Design=preload("res://fleet/design.gd")
const Tuning=preload("res://menu/tuning.gd")
const Cards=preload("res://career/relay/catalog.gd")
const Depot=preload("res://fleet/depot.gd")
const Ports=preload("res://fleet/ports.gd")
const Order=preload("res://fleet/order.gd")
const Jig=preload("res://fleet/jig.gd")
const DARK=Color("071824e3")
const FAINT=Color("82a6ba")
const WHITE=Color("edf8fc")
const ICE=Color("8ddffc")
const MINT=Color("72edc3")
const WARM=Color("ffbe78")
const BAD=Color("ff9579")
const PORT_ICON={"back":"cell","root":"wings","tip":"sweep","jet":"jet","nose":"target","belly":"director","core":"chip"}
const TOOLS=[
	["survey","整机","Z"],["solo","单件","I"],["spread","分解","X"],["cutaway","剖面","C"],
	["compare","对比","B"],["testing","通电","T"],["reset","复位","R"]]
const HEADINGS=["插件","专属","突破"]
const GAUGES=[["承重","mass","weight_limit","kg"],["供电","power","watts","kW"],["散热","heat","cooler","kW"]]
var hub
var frame:=0
var mockup
var inventory
var levels:Array
var category:=0
var row:=0
var chosen:=""
var initial:="node0"
var owned:Dictionary
var keys:Array=[]
var jig:=Jig.new()
var order:=Order.new()
var panel:Control
var navigation:Control
var hitbox:Control
var status:Label
var buffer:ColorRect
var bank:Label
var message:Label
var caption:Label
var skip:Button
var timeline:Control
var progress:=-1.
var duration:=2.38
var notice:=""
var cooled:=0.
var _tools:Dictionary={}
var _ids:Array[String]=[]
var _locks:Array[Button]=[]
var _frozen:=false
var _turn:=false
var _pan:=false
var _refresh_parked:=false
var load_bar:ColorRect
var _phase:=-1
var _last:=""
var _target_level:=0

func setup(menu,preview:=-1):
	hub=menu
	frame=preview if preview>=0 else Profile.active
	if preview>=0:mockup=preload("res://fleet/mockup.gd").new(frame)
	jig.setup(hub,self,frame,mockup)
	hitbox=hub.box(self,Control.new(),257,95,689,537)
	hitbox.mouse_filter=Control.MOUSE_FILTER_STOP
	hitbox.mouse_default_cursor_shape=Control.CURSOR_DRAG
	hitbox.gui_input.connect(_manipulate)
	hub.title_bar("模拟装配" if mockup else "装配台",Profile.catalog[frame].id+"   /   "+Profile.catalog[frame].name)
	hub.glass(self,813,35,421,50,14,DARK)
	if mockup:
		bank=_label(self,826,44,254,30,"",15,MINT)
		hub.key_button(self,"restore",1084,35,150,50,"还原样机","",false,16,"清空本次模拟装配",12)
	else:bank=_label(self,825,44,387,30,"",16,WHITE,HORIZONTAL_ALIGNMENT_RIGHT,true)
	_tools_row()
	timeline=hub.box(self,Control.new(),318,553,579,65)
	hub.glass(timeline,0,0,579,65,13,DARK)
	status=_label(timeline,16,4,395,28,"",17,MINT)
	message=_label(timeline,16,32,400,22,"",13,hub.MUTED)
	skip=hub.key_button(timeline,"skip",450,8,119,47,"跳过  ↵","",false,16,"跳过演出",9)
	# Keep the assembly status separate from menu focus / action buttons.
	buffer=hub.line(timeline,13,58,0.,2.,MINT)
	caption=_label(self,265,566,675,38,"",16,WHITE,HORIZONTAL_ALIGNMENT_CENTER)
	caption.add_theme_color_override("font_shadow_color",Color("001223"))
	caption.add_theme_constant_override("shadow_outline_size",3)
	caption.add_theme_constant_override("shadow_offset_x",0)
	load_bar=hub.line(self,318,602,1,2,ICE)
	_select(0,0)

func _label(parent,x,y,w,h,txt,pt:=15,col:=WHITE,align:=HORIZONTAL_ALIGNMENT_LEFT,numeric:=false)->Label:
	return hub.label(parent,x,y,w,h,txt,pt,col,hub.mono if numeric else hub.bold,align)

func _tools_row():
	navigation=hub.box(self,Control.new(),270,640,680,54)
	hub.glass(navigation,0,-6,680,62,12,DARK)
	for idx in TOOLS.size():
		var spec:Array=TOOLS[idx]
		var id:String=spec[0]
		var b:Button=hub.key_button(navigation,id,7+95.2*idx,1,90,46,spec[1],"",false,16,spec[1]+"   "+spec[2],9)
		b.get_child(0).material.set_shader_parameter(&"borderless",true)
		_tools[id]=hub.line(b,20,43,50,2,ICE)
	_tools_state()

func _tools_state():
	for id in _tools:
		_tools[id].visible=(id!="reset" and bool(jig.get(id)))
		hub.buttons[id].get_child(1).add_theme_color_override("font_color",ICE if _tools[id].visible else WHITE)
	var compare_name:Label=hub.buttons.compare.get_child(1)
	L10n.assign(compare_name,"改后" if jig.compare else "对比")

func _key(id:String,x,y,w,h,title:String,selected:=false,pt:=16,tip:="")->Button:
	var b:Button=hub.key_button(panel,id,x,y,w,h,title,"",selected,pt,tip,9)
	_ids.append(id)
	return b

func _select(tab:int,index:int,item:="",grade:=0):
	category=tab
	row=index
	inventory=mockup.inventory if mockup else Profile.depot
	levels=mockup.levels if mockup else Profile.levels[frame]
	owned=inventory.racks[frame]
	var chassis:Dictionary=Design.FRAMES[frame]
	keys=chassis.ports if category==0 else (chassis.systems if category==1 else Ports.LEGACY)
	row=clampi(row,0,keys.size()-1)
	var key:String=keys[row]
	order=Order.new()
	if tab==0:
		chosen=item if item!="" else owned.get(key,Depot.options(key)[0])
		order.quote(frame,-1,chosen,mockup,grade)
	else:
		chosen=key
		order.quote(frame,row+(Design.NAMES.size() if category==1 else 0),"",mockup,grade)
	var quoted:=order
	jig.choose(quoted.key,quoted.unit,quoted.goal,quoted.former,quoted.prior)
	_draw_order()
	notice=""
	_tools_state()

func _draw_order():
	if is_instance_valid(panel):
		for id in _ids:hub.buttons.erase(id)
		_ids.clear()
		_locks.clear()
		panel.hide()
		panel.queue_free()
	panel=hub.box(self,Control.new(),0,0,1280,720)
	if mockup:L10n.assign(bank,"自由试装    /    不计费 · 不保存")
	else:L10n.assign(bank,"%.1f km    /    合金 %d    /    %s CR"%[Profile.depot.distance*.001,Profile.depot.alloy,Profile.format_cr(Profile.credits)])
	_left()
	_right()
	_refresh_lock(true)
	timeline.hide()
	caption.show()

func _left():
	var x:=39
	var height:int=maxi(248,127+keys.size()*54)
	hub.glass(panel,x,108,216,height,14,DARK)
	if frame>0:
		for tab in 3:_key("tab"+str(tab),x+7+68*tab,116,65,42,HEADINGS[tab],category==tab,15)
	else:
		_label(panel,x+18,118,179,39,"实体插件  /  02",17,ICE)
	for n in keys.size():
		var port:String=keys[n]
		var station:=n+Design.NAMES.size() if category==1 else n
		var socket:=port if category==0 else Design.dock(frame,station)
		var selected:=row==n
		var ink:Color=hub.DARK if selected else WHITE
		var title:String
		var desc:String
		var glyph:String
		if category==0:
			title=Design.SOCKETS[port]
			glyph=PORT_ICON[socket]
			desc="空闲" if not owned.has(port) else Depot.MODULES[owned[port]][Depot.TITLE]
		else:
			title=Design.NAMES[n] if category==2 else Design.SYSTEMS[port][0]
			glyph=str(n) if category==2 else PORT_ICON[socket]
			desc="LV.%d"%levels[station]
		var y:=166+n*54
		var b:=_key("node"+str(n),x+7,y,202,48,"",selected,14,title+"   /   "+desc)
		b.accessibility_name=L10n.ui(title+"  "+desc)
		hub.icon(b,glyph,10,14,20,20,ink)
		_label(b,39,0,107,48,title,15,ink)
		_label(b,94,0,97,48,desc,13,ink if selected else (FAINT if desc=="空闲" else ICE),HORIZONTAL_ALIGNMENT_RIGHT)
		if not selected:b.get_child(0).material.set_shader_parameter(&"borderless",true)
	var edge:=108+height-48
	hub.line(panel,x+15,edge,186,1,Color(ICE,.18))
	_label(panel,x+15,edge+3,185,40,"安装  %d / %d     上限  LV.%d"%[owned.size(),Design.FRAMES[frame].ports.size(),Design.max_level(frame)],14,FAINT)
	if category==0 and frame<2:
		var dy:=108+height+14
		hub.glass(panel,x,dy,216,135,13,DARK)
		_label(panel,x+16,dy+9,184,31,"接力蓝图",16,ICE)
		var following:=""
		var need:=INF
		for id:String in Depot.MODULES:
			if not Depot.fits(frame,id):continue
			var at:float=Depot.MODULES[id][Depot.KM]
			if at>Profile.depot.distance*.001 and at<need:
				following=Depot.MODULES[id][Depot.TITLE]
				need=at
		var info:="本机图纸已齐备" if following=="" else "%s   ·   %d km"%[following,need]
		_label(panel,x+16,dy+44,184,32,info,15,WHITE)
		_label(panel,x+16,dy+79,187,32,"完成航段可获得合金",14,FAINT)
	_label(panel,38,657,221,28,"拖动旋转    /    滚轮缩放",14,FAINT,HORIZONTAL_ALIGNMENT_CENTER)

func _copy(y:int,text:String,tint:=WHITE,pt:=14,height:=30)->Label:
	var l:=_label(panel,971,y,250,height,text,pt,tint)
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_constant_override("line_spacing",0)
	return l

func _hint(l:Label,text:String):
	l.mouse_filter=Control.MOUSE_FILTER_PASS
	l.mouse_default_cursor_shape=Control.CURSOR_HELP
	l.tooltip_text=L10n.ui(text)

func _right():
	hub.glass(panel,949,108,292,515,14,DARK)
	var shade:=order.tone
	var module:=order.slot<0
	var name_tag:="LV.%d → %d"%[order.level,order.goal] if order.level!=order.goal else "LV.%d"%order.level
	var signal_title:=""
	if module:
		var row_data:Array=Depot.MODULES[chosen]
		name_tag=Depot.QUALITY[row_data[Depot.QUALITY_ID]]+"   LV.%d"%order.goal
		signal_title="在役" if order.equipped else ("库存" if order.level>0 else "方案")
		var options:=Depot.options(order.key)
		var w:=260./options.size()
		for n in options.size():
			var code:String=options[n]
			var sel:=code==chosen
			var item:Array=Depot.MODULES[code]
			var level:int=order.goal if sel else inventory.stock[frame].get(code,1)
			var detail:="%s   ·   %s\n%s\n%d kg     %d kW     热负荷 %d kW"%[item[Depot.TITLE],item[Depot.SET_ID],Depot.trait_text(Depot.attributes(code,level)),item[Depot.MASS],item[Depot.POWER]+level-1,item[Depot.HEAT]+level-1]
			var b:=_key("item_"+code,967+n*w,168,w-4,41,item[Depot.TITLE],sel,13 if w<100 else 15,detail)
			if owned.get(order.key,"")==code:hub.line(b,14,37,w-32,2,hub.DARK if sel else MINT)
	else:
		signal_title="专属" if category==1 else "突破"
		_copy(167,order.family,shade,18,37)
		var limit:=Design.max_level(frame)
		for i in limit:
			var w:=250./limit
			var tint:=ICE if i<order.level else (shade if i==order.goal-1 else Color(ICE,.18))
			hub.line(panel,971+i*w,209,w-4,3,tint)
	hub.line(panel,950,121,3,28,shade)
	_label(panel,968,120,155,39,order.title,21,WHITE)
	_label(panel,1099,121,122,37,name_tag,14,shade,HORIZONTAL_ALIGNMENT_RIGHT)
	_copy(218,order.effect,ICE,14,43)
	if module:
		var set_live:bool=order.fit.active.has(order.family)
		_copy(257,order.fitting,MINT if set_live else FAINT,13,22)
		var card:Array=Cards.CARDS[Cards.for_part(chosen)]
		_hint(_copy(279,"接力解锁   /   "+str(card[Cards.NAME]),ICE,13,21),card[Cards.NOTE])
	else:
		_copy(258,order.benefit,hub.MUTED,14,42)
	hub.line(panel,971,303,250,1,Color(ICE,.19))
	var head:="卸下   →   在役" if order.equipped else "原装   →   方案"
	_label(panel,971,306,86,27,signal_title,14,shade)
	_label(panel,1050,306,170,27,head,13,FAINT,HORIZONTAL_ALIGNMENT_RIGHT)
	for n in 3:
		var g:Array=GAUGES[n]
		var y:=334+n*37
		var prev:float=order.old[g[1]]
		var value:float=order.fit[g[1]]
		var limit:float=order.fit[g[2]]
		var col:Color=BAD if value>limit else (WARM if value>=limit*.92 else ICE)
		var readings:="%s → %s / %s %s"%[str(snappedf(prev,.1)),str(snappedf(value,.1)),str(snappedf(limit,.1)),g[3]]
		_label(panel,971,y,68,25,g[0],14,WHITE)
		_label(panel,1024,y,197,25,readings,14,col,HORIZONTAL_ALIGNMENT_RIGHT,true)
		hub.line(panel,971,y+28,250,3,Color(ICE,.13))
		hub.line(panel,971,y+28,250.*minf(value/limit,1.),3,col)
		var marker:=clampf(prev/order.old[g[2]],0.,1.)
		hub.line(panel,970+250.*marker,y+26,2,7,WHITE)
	var trim:float=Tuning.fitted_speed(frame,order.fit)-Tuning.fitted_speed(frame,order.old)
	var distance:float=Tuning.Endurance.range_km(frame,order.fit)-Tuning.Endurance.range_km(frame,order.old)
	var tag:=_copy(446,"航程 %+.1f km     加力 %+.1f m/s"%[distance,trim],hub.MUTED,13,29)
	_hint(tag,"阻力   %.1f → %.1f    /    经济航程   %.1f km"%[order.old.drag,order.fit.drag,Tuning.Endurance.range_km(frame,order.fit)])
	if mockup:
		var low:=1 if module else (6 if category==2 else 2)
		var high:=Depot.MAX if module else Design.max_level(frame)
		var step:=260./(high-low+1)
		_copy(478,("试装等级   /   "+order.family) if module else ("试装等级   /   "+Design.GRADES[order.goal-1]),ICE,15,42)
		for n in range(low,high+1):
			_key("grade"+str(n),967+(n-low)*step,528,step-4,40,("LV." if step>60 else "")+str(n),n==order.goal,15)
	elif module:
		_copy(479,("下级   " if order.goal<Depot.MAX else "")+order.benefit,FAINT,13,41)
		if not order.extra.is_empty():
			var extra:Dictionary=order.extra
			var hint:String=extra.error if extra.error!="" else _price(extra.cost,extra.metal)
			var upgrade:=_key("raise",966,528,258,46,"强化 LV.%d     %s"%[order.level+1,hint],false,14)
			if extra.error!="":hub.disable(upgrade)
			else:_locks.append(upgrade)
		else:
			var req:Array=Depot.MODULES[order.unit]
			var km:float=req[Depot.KM]
			var info:="库存  ·  最高等级" if order.level==Depot.MAX else ("基础蓝图" if km==0 else "接力蓝图   %.1f / %d km"%[minf(km,Profile.depot.distance*.001),km])
			_copy(526,info,WARM if Profile.depot.distance<km*1000. else MINT,15,41)
	else:
		var spec:Array=Design.SYSTEMS.get(order.key,[])
		var next_grade:String="机库与飞行同步" if order.goal>=Design.max_level(frame) else "下级   "+Design.GRADES[order.goal]
		if spec.size()>0 and order.goal<Design.max_level(frame):
			next_grade+="    "+str(spec[4][order.goal])+" "+spec[3]
		_copy(479,next_grade,FAINT,14,42)
		_copy(528,"安装位置    /    "+Design.SOCKETS[Design.dock(frame,order.slot)],ICE,15,36)
	var state:=order.error if order.error!="" else order.warning
	if mockup and state=="":state="仅本次预览有效"
	if state=="" and module:
		state="拆卸与替换保留等级" if order.level>0 else "制造后存入本机库存"
	if state=="" and not module:state="已安装   "+Design.GRADES[order.level-1]
	_copy(573,state,WARM if order.error!="" or order.warning!="" else FAINT,14,34)
	var price:="    "+_price(order.cost,order.alloy) if order.cost>0 else ""
	var command:=order.caption+price
	if order.error=="已到最高等级":command=order.error
	var main:=_key("assemble",950,636,290,60,command,order.error=="",18)
	if order.error!="":hub.disable(main)
	else:_locks.append(main)

func _price(credits:int,metal:int)->String:
	var part:="  +  %d 合金"%metal if metal>0 else ""
	return Profile.format_cr(credits)+" CR"+part

func _refresh_lock(force:=false):
	var busy:=progress>=0. or not jig.ready
	if _frozen==busy and not force:return
	_frozen=busy
	for b:Button in _locks:
		b.disabled=busy
		b.mouse_default_cursor_shape=CURSOR_ARROW if busy else CURSOR_POINTING_HAND
		b.modulate.a=.54 if busy else 1.

func _commit(verb:String):
	if progress>=0. or not jig.ready:return
	if verb=="base":
		hub.part=order.slot
		hub.software=false
		hub.show_page("bay","slot"+str(order.slot))
		hub.set_details(true,false)
		return
	if not order.execute(verb):
		hub.hangar_audio.denied()
		_select(category,row,chosen)
		return
	_target_level=order.level+1 if verb=="level" else order.goal
	if not mockup:
		hub.prefetch.warm_airframe(frame)
		_refresh_parked=true
	jig.begin(verb,_target_level)
	duration=2.48 if verb!="remove" else 1.86
	if _target_level>=6:duration=2.92
	progress=0.
	_phase=-1
	caption.hide()
	timeline.show()
	_refresh_lock()
	skip.grab_focus()
	_tools_state()
	_advance(0.)

func _advance(dt:float):
	progress=minf(1.,progress+dt/duration)
	var step:=jig.which_step(progress)
	if _phase!=step:
		_phase=step
		L10n.assign(status,"%02d   /   %s"%[step+1,jig.phase(progress)])
		var type:="插件" if category==0 else "系统"
		L10n.assign(message,"%s   ·   %s    /    %s   LV.%d"%[type,Profile.catalog[frame].id,order.title,_target_level])
		hub.hangar_audio.jig_tick(step,order.slot,_target_level,jig.action,order.unit)
	buffer.size.x=553.*progress
	if progress>=1.:_complete(false)

func _complete(fast:bool):
	if progress<0.:return
	hub.hangar_audio.end_fit(fast)
	if fast:hub.hangar_audio.jig_tick(8,order.slot,_target_level,jig.action,order.unit)
	var removed:=jig.action=="remove"
	var receipt:=order.title+"   ·   "+("已回收" if removed else ("已入库" if jig.action=="make" else "自检通过"))
	if mockup:receipt=order.title+"   ·   "+("试件已卸下" if removed else "模拟装配完成")
	jig.commit()
	progress=-1.
	_select(category,row,chosen,_target_level if mockup else 0)
	if removed:
		jig.compare=true
		_tools_state()
	notice=receipt
	cooled=1.65
	hub.buttons["node"+str(row)].grab_focus()

func act(id:String):
	if progress>=0.:
		if id in ["back","skip"]:_complete(true)
		return
	if id=="back":
		hub.hangar_audio.command("workshop","back")
		hub.show_page("look" if mockup else "bay","workshop")
		return
	if id=="restore" and mockup:
		mockup.reset()
		jig.commit()
		_select(category,row,chosen)
		notice="试装机已还原"
		cooled=1.5
	elif id.begins_with("grade") and mockup:
		_select(category,row,chosen,int(id.right(1)))
	elif id.begins_with("tab"):
		_select(int(id.right(1)),0)
	elif id.begins_with("node"):
		_select(category,int(id.right(1)))
	elif id.begins_with("item_"):
		_select(0,row,id.trim_prefix("item_"))
	elif id in _tools:
		if id=="reset":jig.reset_view()
		else:
			var enabled:=not bool(jig.get(id))
			jig.set(id,enabled)
			if enabled:
				if id=="survey":
					jig.reset_view()
					jig.survey=true
				else:
					jig.survey=false
					if id=="compare":jig.solo=false
					if id in ["solo","testing","spread","cutaway"]:jig.compare=false
		_tools_state()
		hub.hangar_audio.command("workshop","align")
		hub.buttons[id].grab_focus()
		return
	elif id=="assemble":
		_commit(order.action)
		return
	elif id=="raise":
		_commit("level")
		return
	else:return
	hub.hangar_audio.command("workshop","center")
	hub.buttons[id].grab_focus()

func handle(e:InputEvent)->bool:
	if progress>=0.:
		if e.is_action_pressed("ui_accept") or e.is_action_pressed("ui_cancel") or (e is InputEventKey and e.pressed and e.keycode==KEY_SPACE):
			_complete(true)
			return true
		if e is InputEventJoypadButton and e.pressed and e.button_index in [JOY_BUTTON_A,JOY_BUTTON_B]:
			_complete(true)
			return true
	if e is InputEventJoypadButton and e.pressed and e.button_index in [JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER]:
		act("node"+str(posmod(row+(1 if e.button_index==JOY_BUTTON_RIGHT_SHOULDER else -1),keys.size())))
		return true
	if not (e is InputEventKey and e.pressed and not e.echo):return false
	var keys_by_code:={KEY_Z:"survey",KEY_I:"solo",KEY_X:"spread",KEY_C:"cutaway",KEY_B:"compare",KEY_T:"testing",KEY_R:"reset"}
	if e.keycode in keys_by_code:
		act(keys_by_code[e.keycode])
		return true
	if e.keycode in [KEY_Q,KEY_E] and frame>0:
		act("tab"+str(posmod(category+(1 if e.keycode==KEY_E else -1),3)))
		return true
	if e.keycode>=KEY_1 and e.keycode<KEY_1+keys.size():
		act("node"+str(e.keycode-KEY_1))
		return true
	return false

func _manipulate(e:InputEvent):
	if progress>=0.:return
	if e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_LEFT:_turn=e.pressed
		if e.button_index==MOUSE_BUTTON_RIGHT:_pan=e.pressed
		if e.pressed and e.double_click:act("reset")
		if e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			jig.zoom=clampf(jig.zoom*(.87 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1.15),.26,2.45)
	if e is InputEventScreenDrag and not Input.is_emulating_mouse_from_touch():
		jig.orbit(e.relative*.009)
	if e is InputEventMagnifyGesture:
		jig.zoom=clampf(jig.zoom/maxf(.1,e.factor),.26,2.45)
	if e is InputEventMouseMotion:
		if _turn:jig.orbit(e.relative*.008)
		if _pan:jig.pan=(jig.pan+e.relative*Vector2(-.009,.009)).limit_length(2.2)

func _process(dt:float):
	if not hub:return
	if hub.using_pad and hub.foreground and progress<0.:
		var axis:=preload("res://controller.gd").shape(Profile.input_source.right_stick(),Profile.pad_deadzone,1)
		if axis!=Vector2.ZERO:jig.orbit(axis*dt*2.7)
	if _refresh_parked and hub.prefetch.ready_to_fit(frame):
		hub.models.service(frame,1450)
		_refresh_parked=not hub.models.ready_for(frame) and hub.models.parked!=null and hub.models.parked.airframe==frame
	if progress>=0.:_advance(dt)
	jig.tick(dt,progress)
	load_bar.visible=not jig.ready and not jig.failed
	if load_bar.visible:
		load_bar.size.x=579.*jig.readout()
		load_bar.position.x=(1280.-load_bar.size.x)*.5
	_refresh_lock()
	if progress>=0.:return
	cooled=maxf(0.,cooled-dt)
	var info:=""
	if jig.failed:info="模型读取失败，请重新选择"
	elif not jig.ready:info=L10n.ui("正在装载精密组件")+"   %d%%"%floori(100.*jig.readout())
	elif cooled>0. and not notice.is_empty():info=notice
	elif jig.compare:
		if order.equipped or order.former=="":info="原装机体"
		elif order.slot<0:info="在役    /    "+Depot.MODULES[order.former][Depot.TITLE]
		else:info="对比    /    LV.%d"%order.prior
	elif jig.survey:info="整机    /    "+Profile.catalog[frame].name
	else:
		var descriptor:="在役" if order.equipped else "装配预览"
		if jig.testing:descriptor="通电自检"
		elif jig.solo:descriptor="独立观察"
		info="%s    /    %s   LV.%d"%[descriptor,order.title,order.goal]
	if _last!=info:
		_last=info
		L10n.assign(caption,info)
