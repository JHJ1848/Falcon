extends Control
## Flight is held by Session.supply or Session.paused. Animation runs on
## local UI time only. The presentation never writes to the player's save.
const Data=preload("res://career/relay/catalog.gd")
const Build=preload("res://career/relay/loadout.gd")
const Card=preload("res://career/relay/card.gd")
const F=preload("res://career/relay/finish.gd")
const Graph=preload("res://career/relay/blueprints.gd")
const FOCUS_FX=preload("res://career/relay/focus.gdshader")
enum { IDLE, OFFERS, PRESS, FUSION, CHART, SERVICE }
var service=preload("res://career/relay/service.gd").new()
const TOOLBAR=["roll","salvage","bet","build","finish"]
const PAD_KEYS={
	JOY_BUTTON_A:KEY_ENTER,JOY_BUTTON_B:KEY_ESCAPE,JOY_BUTTON_START:KEY_ESCAPE,
	JOY_BUTTON_X:KEY_R,JOY_BUTTON_Y:KEY_L,JOY_BUTTON_LEFT_SHOULDER:KEY_V,JOY_BUTTON_RIGHT_SHOULDER:KEY_TAB,
	JOY_BUTTON_DPAD_UP:KEY_UP,JOY_BUTTON_DPAD_DOWN:KEY_DOWN,JOY_BUTTON_DPAD_LEFT:KEY_LEFT,JOY_BUTTON_DPAD_RIGHT:KEY_RIGHT}
const PAD_OFFERS="左摇杆 / 方向键选择    ↓ 到操作栏拆解    A 确认    Y 锁定    X 刷新    LB 合约    RB 图谱    B 返航"
const PAD_CHART="左摇杆 / 方向键查看    RB 切换    B 返回"
const SIZE=Vector2(1280,720)
var overlay
var game
var build:Build
var cards:Array[Card]=[]
var controls:Dictionary={}
var bold:Font
var regular:Font
var gauge:Font
var cheap:=false
var light:=F.halo()
var filter:=ColorRect.new()
var lens:=ShaderMaterial.new()
var chart:=Graph.new()
var phase:=IDLE
var source:=""
var elapsed:=0.
var total:=0.
var chosen:=-1
var aim:=-1
var _old_aim:=-1
var _award:Dictionary={}
var _fusion_index:=-1
var _ready_click:=false
var _skip_intro:=false
var _entry_cue:=-1.
var _entry_grade:=0
var _title:=""
var _caption:=""
var _rate:=""
var _nav:=""
var _notice:=""
var _until:=0.
var _suppress_cue:=false
var _stick=preload("res://systems/pad_navigation.gd").new()
var _held:={}
var _return_armed:=false
var keyboard_focus:=false

func setup(panel):
	hide()
	set_process(false)
	overlay=panel
	game=panel.game
	bold=panel.bold
	regular=panel.regular
	gauge=panel.gauge
	cheap=Profile.low_fx()
	texture_filter=TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	size=SIZE
	mouse_filter=MOUSE_FILTER_STOP
	process_mode=PROCESS_MODE_ALWAYS
	filter.show_behind_parent=true
	filter.mouse_filter=MOUSE_FILTER_IGNORE
	if cheap:
		filter.color=Color("041120d9")
	else:
		lens.shader=FOCUS_FX
		filter.material=lens
	add_child(filter)
	for i in 3:
		var card:=Card.new()
		add_child(card)
		card.attach(self,i)
		cards.append(card)
	for i in TOOLBAR.size():
		_button(TOOLBAR[i],Rect2(127.+208.*i,583,195.,51.))
	_button("back",Rect2(919.,635.,279.,49.))
	_button("page",Rect2(641.,635.,262.,49.))
	_button("skip",Rect2(1026.,638.,172.,47.))
	service.setup(self)
	Profile.input_source.changed.connect(_source_changed)
	Profile.activity_changed.connect(_activity)
	Input.joy_connection_changed.connect(_connection_changed)
	for card in cards:card.hide()
	for btn in controls.values():btn.hide()

func fit(view:Vector2):
	var area:=preload("res://systems/hud_layout.gd").safe(view)
	var factor:=maxf(.01,minf(area.size.x/SIZE.x,area.size.y/SIZE.y))
	scale=Vector2.ONE*factor
	position=(area.get_center()-SIZE*factor*.5).round()
	filter.position=-position/factor-Vector2.ONE
	filter.size=view/factor+Vector2.ONE*2.

func _button(key:String,box:Rect2):
	var b:=Button.new()
	b.name=key
	b.position=box.position
	b.size=box.size
	b.focus_mode=FOCUS_ALL
	b.mouse_default_cursor_shape=CURSOR_POINTING_HAND
	b.add_theme_font_override("font",bold)
	b.add_theme_font_size_override("font_size",17)
	b.add_theme_stylebox_override("normal",overlay.surface(Color("102337f7"),Color("557184"),5))
	b.add_theme_stylebox_override("hover",overlay.surface(Color("1c4059"),F.CYAN,5))
	b.add_theme_stylebox_override("pressed",overlay.surface(Color("071728"),F.CYAN,5,2))
	b.add_theme_stylebox_override("disabled",overlay.surface(Color("0a1728b9"),Color("263b50"),5))
	b.add_theme_stylebox_override("focus",overlay.surface(Color.TRANSPARENT,F.CYAN,5,2))
	for k in ["font_color","font_pressed_color","font_focus_color","font_hover_color"]:
		b.add_theme_color_override(k,F.INK)
	b.add_theme_color_override("font_disabled_color",Color("7d92a4"))
	b.mouse_entered.connect(_toolbar_hover.bind(key))
	b.pressed.connect(_action.bind(key))
	controls[key]=b
	add_child(b)

func _toolbar_hover(key:String):
	if controls[key].disabled or Profile.pad_hint:return
	aim=-1
	sound("hover",.92)

func _caption_button(key:String,value:String,enabled:=true):
	var b:Button=controls[key]
	b.show()
	b.disabled=not enabled
	L10n.assign(b,value)
	b.accessibility_name=L10n.ui(value)

func _hide_actions():
	for button in controls.values():button.hide()

func sound(key:String,pitch:=1.,gain:=0.):
	if not _suppress_cue:game.relay_fx.cue(key,pitch,gain)

func present(origin:String):
	_stick.lock_current()
	build=game.run.build
	source=origin
	total=0.
	_notice=""
	_until=0.
	_old_aim=-1
	show()
	set_process(true)
	if source=="supply":_offers(false)
	else:_graph(false)
	queue_redraw()

func dismiss():
	_stick.reset()
	_held.clear()
	phase=IDLE
	hide()
	set_process(false)
	_hide_actions()
	for card in cards:card.hide()
	_award={}
	build=null

func _graph(inventory:bool):
	phase=CHART
	_hide_actions()
	for card in cards:card.hide()
	chart.open(self,inventory)
	var button:="返回补给" if source=="supply" else ("返回结算" if source=="result" else "返回暂停")
	if source=="flight":button="继续飞行"
	if source=="supply" and not build.opened:button="返回整备"
	_caption_button("back",button)
	_caption_button("page","切换至进化图谱" if inventory else "切换至部件清单")
	controls.back.grab_focus()
	queue_redraw()

func _back():
	sound("lock",.93)
	if source=="supply" and not build.opened:service.show()
	elif source=="supply":_offers(true)
	elif source=="flight":game.action("resume")
	elif source=="pause":overlay.show_pause()
	else:overlay.show_result(game.report)

func _offers(restored:bool,rolling:=false):
	service.reset()
	_return_armed=false
	phase=OFFERS
	_ready_click=true
	_skip_intro=Profile.still or restored
	elapsed=0.
	_award={}
	chosen=-1
	aim=-1
	_entry_cue=-1.
	_entry_grade=0
	_hide_actions()
	_suppress_cue=true
	for i in cards.size():
		var c:=cards[i]
		c.show()
		c.disabled=false
		c.keeper.disabled=false
		c.modulate=Color.WHITE
		if not rolling or i!=build.locked:
			c.fill(build.offers[i],.069*i)
			c.step(.001,_skip_intro)
			if c.rank>=4 and c.rank>_entry_grade and not restored:
				_entry_cue=.094+.069*i
				_entry_grade=c.rank
	_buttons()
	var selected:=_old_aim if (restored or rolling) and _old_aim>=0 else 0
	var focus_mouse:=false
	if not Profile.touch_ui and not Profile.pad_hint:
		for i in cards.size():
			if cards[i].get_rect().has_point(get_local_mouse_position()):
				selected=i
				focus_mouse=true
	if not rolling or Profile.pad_hint:
		cards[selected].grab_focus()
		if focus_mouse or not Profile.touch_ui or Profile.pad_hint:focus_card(selected)
	if _skip_intro:
		for c in cards:c.step(.001,true)
	_suppress_cue=false
	if not restored:sound("roll" if rolling else "appear")
	queue_redraw()

func _activity(active:bool):
	if phase==IDLE:return
	if active:
		_stick.lock_current()
	else:
		_held.clear()
		_return_armed=false
		if phase==SERVICE and service.confirm:
			service.confirm=false
			service.refresh()

func _connection_changed(device:int,connected:bool):
	if connected:return
	if not Profile.pad_hint or Profile.input_source.pad_id==device:_activity(false)
	for key:Vector2i in _held.keys():
		if key.x==device:_held.erase(key)

func _source_changed():
	if phase==IDLE:return
	if phase==OFFERS:
		_buttons()
		for card in cards:
			card.sync_badges()
			card.queue_redraw()
		if Profile.pad_hint:
			var focused:=get_viewport().gui_get_focus_owner()
			if focused is Card and focused.host==self:focus_card(focused.slot)
			elif not (focused is Button and is_ancestor_of(focused) and not focused.disabled):
				cards[maxi(0,_old_aim)].grab_focus()
	elif phase in [PRESS,FUSION]:_skip_button()
	queue_redraw()

func _buttons():
	var next:=build.next_stage
	var available:=build.parts-(Build.STAKE if build.wager else 0)
	_title="航段 %02d   /   强化选择"%build.banked
	if build.remaining>1:_title="额外补给   /   还可选 %d 次"%build.remaining
	var passed:="达成" if build.won_task else "未达成"
	# Translate the objective before joining it to a second format string.
	# Otherwise the gate count can be parsed again as a separate counter.
	_caption=L10n.ui("%s  %s    ·    +%d 零件")%[L10n.ui(build.last_goal),L10n.ui(passed),build.spoils]
	if build.cache_drop!="":_caption=L10n.ui(build.cache_drop)+"     "+L10n.ui("·     共 +%d 零件")%build.spoils
	_rate="零件    %02d"%available
	var wind:float=next.wind+(3.6 if build.wager else 0.)
	_nav="下段  /  %s    %.2f km      %s    ·    %s"%[next.area,next.length*.001,Build.EVENTS[next.event],Build.objective(next)]
	if wind>0.:_nav+="     侧风 %.1f m/s"%wind
	if (next.front or build.wager) and Profile.dynamic_weather:_nav+="   "+str(game.relay_fx.Weather.WEATHER[next.region])
	var key:="" if Profile.touch_hint else (Profile.input_source.cap("X")+"   " if Profile.pad_hint else "R   ")
	var price:="免费 ×%d"%build.free_rolls if build.free_rolls>0 else "−%d"%build.roll_cost()
	_caption_button("roll",key+"刷新   "+price,build.can_roll())
	_caption_button("salvage",("X   " if not Profile.touch_hint and not Profile.pad_hint else "")+"拆解   +%d"%Build.SALVAGE)
	_caption_button("bet","撤销合约   +2" if build.wager else "高危合约   2 → 6",build.wager or available>=Build.STAKE)
	controls.bet.add_theme_color_override("font_color",F.WARM if build.wager else F.INK)
	_caption_button("build",("" if Profile.touch_hint else (Profile.input_source.cap("RB")+"   " if Profile.pad_hint else "B   "))+"构筑图谱")
	_caption_button("finish","返航结算")
	for i in 3:cards[i].set_pin(build.locked==i)
	queue_redraw()

func can_choose()->bool:
	return phase==OFFERS and _ready_click

func focus_card(i:int):
	if not can_choose() or aim==i:return
	aim=i
	_old_aim=i
	sound("hover",.96+cards[i].rank*.051)
	cards[i].queue_redraw()
	queue_redraw()

func highlight(i:int):
	if not can_choose() or Profile.pad_hint:return
	focus_card(i)
	if not Profile.touch_ui:cards[i].grab_focus()

func _tip(value:String):
	_notice=value
	_until=total+1.8
	queue_redraw()

func pin(index:int):
	if not can_choose() or not build.pin(index):return
	sound("lock",1.16 if build.locked<0 else .96)
	_buttons()
	_tip("已解除锁定" if build.locked<0 else "刷新保留   /   "+cards[index].label)

func _action(key:String):
	if phase==SERVICE:
		service.action(key)
		return
	if phase==CHART:
		if key=="page":
			sound("roll")
			_graph(not chart.inventory)
		elif key=="back":_back()
		return
	if key=="skip":
		skip()
		return
	if not can_choose():return
	match key:
		"roll":
			if build.reroll():
				_until=0.
				_offers(false,true)
			else:_tip("零件不足，或已无其他可选部件")
		"salvage":select(-1)
		"bet":
			if build.bet():
				sound("lock",.78)
				_buttons()
				_tip("合约生效    下段侧风 +3.6 m/s    得分 +25%    目标达成返 6 零件" if build.wager else "已退回 2 件暂扣零件")
		"build":
			sound("lock")
			_graph(false)
		"finish":
			sound("lock",.83)
			game.action("finish")

func select(index:int):
	if not can_choose():return
	_award=build.choose(index)
	if _award.is_empty():return
	_ready_click=false
	chosen=index
	elapsed=0.
	phase=PRESS
	_skip_intro=true
	_entry_cue=-1.
	_fusion_index=-1
	for card in cards:
		card.disabled=true
		card.keeper.disabled=true
		card.step(0.,true)
	_hide_actions()
	_skip_button()
	sound("pick%d"%_award.tier if index>=0 else "lock")
	queue_redraw()

func _skip_button():
	_caption_button("skip",(Profile.input_source.cap("A")+"   " if Profile.pad_hint else "")+"跳过演出")

func _next_fusion():
	_fusion_index+=1
	if _fusion_index>=_award.evolved.size():
		skip()
		return
	phase=FUSION
	elapsed=0.
	for card in cards:card.hide()
	sound("evolve",.92 if Data.CARDS[_award.evolved[_fusion_index]][Data.GRADE]==5 else 1.)
	queue_redraw()

func skip():
	if phase==OFFERS:
		_skip_intro=true
		for card in cards:card.step(.0,true)
		return
	if phase not in [PRESS,FUSION]:return
	if _award.second:
		_offers(false)
		return
	service.show()

func _process(dt:float):
	if phase==IDLE:return
	elapsed+=dt
	total+=dt
	if not cheap and total-dt<.26:
		lens.set_shader_parameter(&"amount",1. if Profile.still else smoothstep(-.06,.22,total))
	if phase==SERVICE:
		service.animate(dt)
		return
	if phase==CHART:return
	if phase==OFFERS:
		if _entry_cue>=0. and elapsed>=_entry_cue:
			_entry_cue=-1.
			sound("beam",.88 if _entry_grade==5 else 1.04,-4.)
		for card in cards:card.step(dt,_skip_intro)
		if _until>0. and total>_until:
			_until=0.
			queue_redraw()
		return
	if phase==PRESS:
		if elapsed>=(.17 if Profile.still else .47):
			_next_fusion()
			return
		for card in cards:
			card.step(dt,true)
			if not Profile.still and card.slot!=chosen:
				card.modulate.a=1.-.91*smoothstep(0.,.21,elapsed)
	elif phase==FUSION:
		var beat:=.16 if Profile.still else .48
		if elapsed-dt<beat and elapsed>=beat:
			sound("pick%d"%int(Data.CARDS[_award.evolved[_fusion_index]][Data.GRADE]),.94,-2.)
		if elapsed>=(.68 if Profile.still else 1.48):
			_next_fusion()
			return
	queue_redraw()

func _focus_action():
	var focused:=get_viewport().gui_get_focus_owner()
	if focused is Button and is_ancestor_of(focused) and not focused.disabled and focused.is_visible_in_tree():
		focused.pressed.emit()
	elif phase==CHART:_back()
	elif aim>=0:select(aim)

func _navigate(x:int,y:int):
	keyboard_focus=true
	if phase==CHART:
		chart.move(x,y)
		return
	var focused:=get_viewport().gui_get_focus_owner()
	if focused is Card and focused.host==self:
		var index:int=focused.slot
		if x:
			cards[posmod(index+x,3)].grab_focus()
			return
		else:
			var destination:Button=controls[TOOLBAR[2*index]]
			if destination.disabled:destination=controls.salvage
			destination.grab_focus()
	else:
		var i:=0
		for n in TOOLBAR.size():
			if controls[TOOLBAR[n]]==focused:i=n
		if y:
			cards[roundi(i*.5)].grab_focus()
			return
		for step in TOOLBAR.size():
			i=posmod(i+x,TOOLBAR.size())
			if not controls[TOOLBAR[i]].disabled:
				controls[TOOLBAR[i]].grab_focus()
				return
	aim=-1

func handle(e:InputEvent)->bool:
	# Let GUI deliver normal mouse/touch presses to Buttons, but never
	# pass a draft command to the aircraft or the general restart path.
	var pending:=phase in [PRESS,FUSION]
	if e is InputEventMouseButton or e is InputEventScreenTouch:
		if pending and e.pressed:
			skip()
			return true
		if phase==CHART and e.pressed:chart.point(get_local_mouse_position())
		return false
	if e is InputEventMouseMotion:
		keyboard_focus=false
		if phase==CHART and not Profile.pad_hint:chart.point(get_local_mouse_position())
		return false
	var code:int
	if e is InputEventJoypadMotion:
		if e.device!=Profile.input_source.pad_id:return true
		code=_stick.step(e)
		if not code:return true
	elif e is InputEventJoypadButton:
		# A press may move the same panel through offer, reveal, service and
		# deployment. Require a release between each deliberate action.
		var key:=Vector2i(e.device,e.button_index)
		if not e.pressed:
			_held.erase(key)
			return true
		if e.device<0 or _held.has(key) or not PAD_KEYS.has(e.button_index):return true
		_held[key]=true
		code=PAD_KEYS[e.button_index]
	elif e is InputEventKey:
		if not e.pressed or e.echo:return true
		code=e.keycode
	else:return false
	if phase==SERVICE:
		if e is InputEventJoypadButton and e.button_index==JOY_BUTTON_RIGHT_SHOULDER:code=KEY_B
		service.command(code)
		return true
	if pending:
		if code in [KEY_ESCAPE,KEY_SPACE,KEY_ENTER,KEY_KP_ENTER,KEY_1,KEY_2,KEY_3]:skip()
		return true
	if _return_armed and code!=KEY_ESCAPE:
		_return_armed=false
		_until=0.
		queue_redraw()
	if code in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN]:
		_navigate(int(code==KEY_RIGHT)-int(code==KEY_LEFT),int(code==KEY_DOWN)-int(code==KEY_UP))
		return true
	if phase==CHART:
		if code in [KEY_ESCAPE,KEY_B]:_back()
		elif code in [KEY_TAB,KEY_SPACE]:_action("page")
		elif code in [KEY_ENTER,KEY_KP_ENTER]:_focus_action()
		return true
	if not can_choose():return true
	match code:
		KEY_1,KEY_2,KEY_3:select(code-KEY_1)
		KEY_SPACE:skip()
		KEY_ENTER,KEY_KP_ENTER:_focus_action()
		KEY_TAB,KEY_B:_action("build")
		KEY_L:
			if e is InputEventJoypadButton and aim<0:cards[maxi(0,_old_aim)].grab_focus()
			pin(maxi(0,aim))
		KEY_R:_action("roll")
		KEY_V:_action("bet")
		KEY_X:_action("salvage")
		KEY_ESCAPE:
			# Moving down from card three also focuses Finish. That alone
			# is not the first Back press of the two-press shortcut.
			if controls.finish.has_focus() and (_return_armed or not Profile.pad_hint):_action("finish")
			else:
				_return_armed=Profile.pad_hint
				controls.finish.grab_focus()
				_tip("再次按返回键结算，或继续选择强化")
	return true

func _draw():
	if phase==IDLE or not build:return
	if phase==SERVICE:
		service.paint()
		return
	var base:=Rect2(55.,31.,1170.,658.)
	if phase==CHART:
		F.shell(self,base,Color("071421ec"),Color("456073"),15.)
		chart.paint()
		var help:="轻触部件查看效果" if Profile.touch_hint else "方向键查看    Tab 切换    Esc 返回"
		if Profile.pad_hint:help=PAD_CHART
		F.text(self,regular,84,668,480,Profile.binding_hint(help),16,F.MUTED)
		return
	if phase==FUSION:
		_assembly()
		return
	_header()
	if phase==PRESS:
		_obtain()
		return
	var legend:="1  2  3    选择      右键 / L    锁定一张      空格    跳过      Esc    返航"
	if Profile.touch_hint:legend="轻触选择    长按查看详情    点击锁形图标保留"
	if Profile.pad_hint:legend=Profile.binding_hint(PAD_OFFERS)
	if _until>0.:legend=_notice
	F.text(self,regular,91,675,1098,legend,16,F.CYAN if _until>0. else F.MUTED,HORIZONTAL_ALIGNMENT_CENTER)

func _header():
	var tint:=F.WARM if build.wager else F.CYAN
	F.glow(self,light,Vector2(266,80),Vector2(560,198),Color(tint,.078))
	draw_rect(Rect2(127.,44.,4.,29.),tint)
	F.text(self,bold,147,72,413,_title,30)
	F.text(self,regular,524,70,427,_caption,16,F.MINT if build.won_task else F.MUTED,HORIZONTAL_ALIGNMENT_RIGHT)
	F.shell(self,Rect2(974.,37.,179.,46.),Color("0e2030f0"),Color(tint,.44),10.)
	F.text(self,bold,983,68,161,_rate,20,tint,HORIZONTAL_ALIGNMENT_CENTER)
	draw_line(Vector2(127.,91.),Vector2(1153.,91.),Color(F.CYAN,.25),1.)
	F.text(self,bold,127,119,849,_nav,17,tint)
	F.text(self,gauge,979,119,174,"%.2f km"%(game.relay_distance*.001),18,F.INK,HORIZONTAL_ALIGNMENT_RIGHT)

func _obtain():
	var desc:="零件回收   +%d"%Build.SALVAGE
	var color:=F.MINT
	if chosen>=0:
		color=cards[chosen].tint
		var target:String=_award.copy if _award.copy!="" else _award.id
		desc="装配完成    /    "+str(Data.CARDS[target][Data.NAME])
		if build.has(target):desc+="    LV. %02d"%build.level(target)
	if not _award.evolved.is_empty():desc="进化条件达成"
	F.text(self,bold,143,617,994,desc,24,color,HORIZONTAL_ALIGNMENT_CENTER)
	if not Profile.still:
		var progress:=smoothstep(.08,.48,elapsed)
		var center:Vector2=cards[chosen].position+Card.HUB if chosen>=0 else Vector2(640.,352.)
		for i in (15 if cheap else 40):
			var rad:=Vector2.from_angle(TAU*i*.382)
			var end:=Vector2(160.,63.)
			var pos:=center+rad*(97.+i%5*31.)
			var to:=pos.lerp(end,progress)
			to.y-=sin(progress*PI)*90.
			draw_line(to,to+rad*(10.+i%6),Color(color,.93*(1.-progress)),2.,true)

func _assembly():
	var id:String=_award.evolved[_fusion_index]
	var row:Array=Data.CARDS[id]
	var grade:int=row[Data.GRADE]
	var color:Color=Data.COLORS[grade]
	var accent:=Color("ffe696") if grade==5 else color
	var u:=.96 if Profile.still else smoothstep(.0,.63,elapsed)
	var explode:=1. if Profile.still else smoothstep(.37,.74,elapsed)
	var at:=Vector2(640.,294.)
	var fade:=1. if Profile.still else 1.-smoothstep(1.21,1.48,elapsed)
	var spin:=0. if Profile.still else elapsed
	F.glow(self,light,at,Vector2(678.,636.),Color(color,.31*fade))
	F.glow(self,light,at,Vector2(307.,716.),Color(accent,.19*fade))
	var energy:=sin(PI*explode)
	F.glow(self,light,at,Vector2(953.,282.),Color(accent,energy*.92))
	for n in (16 if cheap else 40):
		var dir:=Vector2.from_angle(n*2.4+spin*.1)
		var r:=144.+fmod(n*.728,1.)*115.
		draw_line(at+dir*r,at+dir*(r+33.*energy+14.),Color(accent,.3*fade),1.5,true)
	for n in 3:
		var a:=n*TAU/3.+spin*.72
		var part:String=Data.RECIPES[id][n]
		var pos:=at+Vector2.from_angle(a-PI/6.)*(201.*(1.-u))
		var ring_color:=Color(accent,.7*fade)
		draw_arc(at,170.+energy*46.,a,a+1.48,35,ring_color,2.,true)
		draw_arc(at,180.+energy*91.,-a,-a+1.76,35,Color(color,.41*fade),1.,true)
		if explode<1.:
			F.part(self,part,pos,183.-u*46.,Color(Color.WHITE,1.-explode))
	if explode>0.:
		F.part(self,id,at,454.+energy*75.,Color(Color.WHITE,explode*fade))
	F.text(self,bold,0,70,SIZE.x,Data.RARITY[grade]+"    /    组合进化",21,accent,HORIZONTAL_ALIGNMENT_CENTER)
	F.text(self,bold,0,526,SIZE.x,row[Data.NAME],39,F.INK,HORIZONTAL_ALIGNMENT_CENTER)
	F.text(self,bold,0,572,SIZE.x,row[Data.NOTE],20,accent,HORIZONTAL_ALIGNMENT_CENTER)
	var parts:=PackedStringArray()
	for component:String in Data.RECIPES[id]:parts.append(Data.CARDS[component][Data.NAME])
	F.text(self,regular,0,622,SIZE.x,"     +     ".join(parts),17,F.MUTED,HORIZONTAL_ALIGNMENT_CENTER)
