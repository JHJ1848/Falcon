extends Control

# Keep all nine legs visible, including the next medal targets on locked legs.
const SHADOW=10 # A menu key only. Never enter the career ID space.
const Tape=preload("res://shadow/tape.gd")
const Contest=preload("res://shadow/contest.gd")
var rivals:Array[Button]=[]
var _brief:Label
var _timing:Label
var _classic_controls:Label
const STAGES=preload("res://career/stages.gd")
const COVER=preload("res://menu/region.gdshader")
const AMBER=Color("ffbb66")
const DIM=Color("aebfcc")
const REGION_CODES=["COAST","BASIN","SUMMIT"]
const REGION_IDS=[0,3,6]
var hub
var selected:int=-2
var last_stage:=0
var cards:Dictionary={}
var images:Array=[]
var zooms:Array=[]
var detail:Control
var action:Button
var launch_text:Label
var status:TextureRect
var hint:Label

func key_for(id:int)->String:
	if id==SHADOW:return "shadow"
	return "classic" if id==-1 else ("relay" if id==9 else "stage%d"%id)

func setup(menu):
	hub=menu
	hub.line(self,0,0,1280,720,Color(.01,.03,.055,.36))
	hub.title_bar("选择航线","" if L10n.interface_locale=="en" else "F L I G H T    P L A N")
	hub.icon(self,"medal",461,49,23,23,AMBER)
	hub.label(self,493,39,114,43,"%02d  /  27"%Profile.stars(),19,hub.INK,hub.mono)
	special(SHADOW,610,"追影归航","cycle")
	special(9,822,"无限接力","orbit")
	special(-1,1034,"经典裂谷","wings")
	for id in REGION_IDS:
		build_region(id)
	action=hub.key_button(self,"fly",963,551,248,64,"","",true,19,"",21)
	status=hub.icon(action,"launch",23,20,24,24,hub.DARK)
	launch_text=hub.label(action,51,0,186,64,"开始飞行",20,hub.DARK,hub.bold,HORIZONTAL_ALIGNMENT_CENTER)
	hint=hub.label(self,942,621,290,32,"",15,hub.MUTED,hub.regular,HORIZONTAL_ALIGNMENT_CENTER)
	wire_navigation()
	preview(Profile.selected)

func special(id:int,x:int,title:String,glyph:String):
	var b=hub.key_button(self,key_for(id),x,35,200,52,"","",false,18,"",22)
	hub.icon(b,glyph,15,14,24,24,hub.SKY)
	hub.label(b,47,0,120,52,title,16 if L10n.interface_locale=="en" else 18,hub.INK,hub.bold)
	if id!=SHADOW and not Profile.unlocked(id):hub.icon(b,"lock",168,17,18,18,hub.MUTED)
	register(id,b,title)

func register(id:int,b:Button,title:String):
	cards[id]=b
	b.accessibility_name=L10n.ui(title+("，未解锁" if id!=SHADOW and not Profile.unlocked(id) else ""))
	b.focus_entered.connect(preview.bind(id))

func build_region(first:int):
	var region:int=STAGES.get_stage(first).region
	var x=46+402*region
	var cover=TextureRect.new()
	cover.texture=hub.flight_photo(first)
	cover.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	cover.stretch_mode=TextureRect.STRETCH_SCALE
	cover.material=ShaderMaterial.new()
	cover.material.shader=COVER
	hub.box(self,cover,x,111,384,216)
	images.append(cover)
	zooms.append(null)
	hub.label(cover,23,139,268,24,"0%d    /    %s"%[region+1,REGION_CODES[region]],14,hub.SKY,hub.mono)
	hub.label(cover,21,161,253,45,STAGES.get_stage(first).area,29,hub.INK,hub.bold)
	var medals=0
	var target=first
	for leg in 3:
		var id=first+leg
		var stage=STAGES.get_stage(id)
		var record=Profile.record_for(id)
		var open=Profile.unlocked(id)
		if open:target=id
		var b=hub.key_button(self,key_for(id),x,338+leg*56,384,48,"","",false,17,"",16)
		var ink=hub.INK if open else DIM
		hub.label(b,20,0,35,48,"%02d"%(id+1),16,hub.SKY if open else DIM,hub.mono)
		hub.label(b,58,0,168,48,stage.name,18,ink,hub.bold)
		hub.label(b,220,0,83,48,"%.2f km"%(stage.length*.001),15,ink,hub.mono,HORIZONTAL_ALIGNMENT_RIGHT)
		if not open:
			hub.icon(b,"lock",342,15,18,18,DIM)
		else:
			for bit in 3:
				var earned=record.mask & (1<<bit)
				if earned:medals+=1
				hub.icon(b,"medal",313+bit*18,16,16,16,AMBER if earned else Color(.72,.83,.9,.42))
		register(id,b,"%02d    %s"%( [id+1,stage.name] ))
	hub.icon(cover,"medal",288,176,19,19,AMBER if medals else hub.MUTED)
	hub.label(cover,316,167,60,37,"%d / 9"%medals,16,hub.INK,hub.mono)
	var area=Button.new()
	hub.box(cover,area,0,0,384,216)
	area.focus_mode=Control.FOCUS_NONE
	area.mouse_filter=Control.MOUSE_FILTER_STOP
	area.mouse_default_cursor_shape=CURSOR_POINTING_HAND
	area.accessibility_name=L10n.ui(STAGES.get_stage(first).area)
	for state in ["normal","hover","pressed","focus","hover_pressed"]:
		area.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	area.pressed.connect(hub.act.bind(key_for(target)))

func wire_navigation():
	var back=hub.buttons.back
	var header:=[back,cards[SHADOW],cards[9],cards[-1]]
	for i in range(1,header.size()):
		header[i-1].focus_neighbor_right=header[i-1].get_path_to(header[i])
		header[i].focus_neighbor_left=header[i].get_path_to(header[i-1])
	for id in 9:
		var b=cards[id]
		var above=cards[SHADOW] if id<3 else cards[9 if id<6 else -1]
		b.focus_neighbor_top=b.get_path_to(above if id%3==0 else cards[id-1])
		b.focus_neighbor_bottom=b.get_path_to(action if id%3==2 else cards[id+1])
		b.focus_neighbor_left=b.get_path_to(cards[posmod(id-3,9)])
		b.focus_neighbor_right=b.get_path_to(cards[(id+3)%9])
	back.focus_neighbor_bottom=back.get_path_to(cards[0])
	cards[SHADOW].focus_neighbor_bottom=cards[SHADOW].get_path_to(cards[0])
	cards[9].focus_neighbor_bottom=cards[9].get_path_to(cards[3])
	cards[-1].focus_neighbor_bottom=cards[-1].get_path_to(cards[6])

func cycle(direction:int):
	var modes:=[last_stage,9,-1,SHADOW]
	cards[modes[posmod(modes.find(selected)+direction,modes.size())]].grab_focus()

func preview(id:int):
	if id==selected:return
	var old=selected
	for i in rivals.size():hub.buttons.erase("rival"+str(i))
	rivals.clear()
	hub.buttons.erase("headstart")
	action.focus_neighbor_bottom=NodePath()
	hint.visible=id!=SHADOW
	cards[SHADOW].focus_neighbor_bottom=cards[SHADOW].get_path_to(cards[0])
	selected=id
	if id>=0 and id<9:last_stage=id
	for value in cards:
		var pane=cards[value].get_child(0).material
		var tint=Color(.055,.245,.347,.9) if value==id else Color(.026,.069,.103,.79)
		pane.set_shader_parameter("tint",tint)
		pane.set_shader_parameter("borderless",value!=id)
	for i in 3:
		var here=(id>=0 and id<9 and id/3==i) or (id==SHADOW and i==0)
		if here:images[i].texture=hub.flight_photo(Tape.ROUTE if id==SHADOW else id)
		var mat=images[i].material
		if zooms[i] and zooms[i].is_valid():zooms[i].kill()
		if old==-2 or Profile.still:
			mat.set_shader_parameter("selected",1. if here else 0.)
		else:
			zooms[i]=create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			zooms[i].tween_property(mat,"shader_parameter/selected",1. if here else 0.,.32)
	if is_instance_valid(detail):
		detail.hide()
		detail.queue_free()
	detail=hub.glass(self,46,517,1188,151,16,Color(.02,.057,.086,.54))
	move_child(detail,action.get_index())
	var open=id==SHADOW or Profile.unlocked(id)
	action.disabled=not open
	action.mouse_default_cursor_shape=CURSOR_POINTING_HAND if open else CURSOR_ARROW
	action.modulate.a=1. if open else .64
	action.focus_neighbor_top=action.get_path_to(cards[id])
	status.texture=hub.icons["launch"] if open else hub.icons["lock"]
	L10n.assign(launch_text,"开始飞行" if open else "尚未解锁")
	action.accessibility_name=L10n.ui(launch_text.text)
	L10n.assign(hint,Profile.catalog[Profile.active].id+"    /    "+Profile.catalog[Profile.active].name)
	if not open:
		L10n.assign(hint,"完成任意一条生涯航线" if id==9 else "完成「%s」后解锁"%STAGES.get_stage(id-1).name)
	if id==SHADOW:
		hub.label(detail,26,11,333,41,"追影归航    /    风车海峡",18 if L10n.interface_locale=="en" else 23,hub.INK,hub.bold)
		_brief=hub.label(detail,26,59,879,34,"",17,hub.INK)
		hub.label(detail,26,100,879,31,"穿门蓄压，低飞补能。超过标准试飞员并获胜可得额外奖励。",16,hub.MUTED)
		for i in 3:
			var b:Button=hub.key_button(detail,"rival"+str(i),368+176*i,13,164,42,Contest.NAMES[i],"",false,16,"",12)
			rivals.append(b)
			b.focus_neighbor_top=b.get_path_to(cards[SHADOW])
			b.focus_neighbor_bottom=b.get_path_to(action)
		for i in rivals.size():
			rivals[i].focus_neighbor_left=rivals[i].get_path_to(rivals[posmod(i-1,3)])
			rivals[i].focus_neighbor_right=rivals[i].get_path_to(rivals[(i+1)%3])
		var delay:Button=hub.key_button(detail,"headstart",917,105,248,38,"","",false,16,"",10)
		hub.icon(delay,"cycle",18,9,20,20,hub.SKY)
		_timing=hub.label(delay,45,0,190,38,"",15,hub.INK,hub.bold,HORIZONTAL_ALIGNMENT_CENTER)
		delay.focus_neighbor_top=delay.get_path_to(action)
		action.focus_neighbor_bottom=action.get_path_to(delay)
		timing(false)
		choose_rival(Contest.choice)
		L10n.assign(launch_text,"进入追影")
		action.accessibility_name=L10n.ui("进入追影")
		return
	if id<0 or id==9:
		other_details(id)
		return
	var stage=STAGES.get_stage(id)
	var record=Profile.record_for(id)
	hub.label(detail,26,11,350,41,"%02d    %s"%[id+1,stage.name],23,hub.INK,hub.bold)
	hub.label(detail,26,54,498,32,stage.brief,17,hub.MUTED)
	hub.label(detail,26,98,475,32,"%d 道航门      /      %d 枚信标"%[stage.gate_count,3*stage.gate_count],16,hub.INK)
	hub.line(detail,528,21,1,108,Color(1,1,1,.2))
	var best="%.2f 秒"%record.time if record.time>0 else "—"
	var high="%d"%record.score if record.score>0 else "—"
	hub.label(detail,551,14,355,33,"最快  %s      最高分  %s"%[best,high],16,hub.INK,hub.bold)
	var goals=["抵达终点","信标 × %d"%stage.quota,"≤ %.1f 秒"%stage.par]
	for k in 3:
		var earned=record.mask & (1<<k)
		var x=552+118*k
		hub.icon(detail,"medal",x,58,24,24,AMBER if earned else hub.MUTED)
		hub.label(detail,x,95,117,33,goals[k],16,AMBER if earned else hub.INK)
		if earned:hub.icon(detail,"check",x+30,62,17,17,AMBER)

func other_details(id:int):
	var relay=id==9
	hub.label(detail,26,14,450,42,"无限接力" if relay else "经典裂谷",24,hub.INK,hub.bold)
	var brief="每段三选一，集齐部件进化战机。挑战精英航段，或带着积分安全返航。" if relay else "自由选线抵达终点。五道航门均可绕过。"
	hub.label(detail,26,59,781,31,brief,17,hub.INK)
	if relay:
		var r=Profile.record_for(9)
		var extra="最远  %.2f km      /      最高分  %d"%[r.distance*.001,r.score] if r.distance>0 else "首次飞行后记录最远航程与最高分"
		hub.label(detail,26,100,802,31,extra,16,hub.MUTED)
	else:
		_classic_controls=hub.label(detail,26,100,802,31,"",16,hub.MUTED)
		refresh_hints()

func refresh_hints():
	if selected!=-1 or not is_instance_valid(_classic_controls):return
	var text:="夜隼收翼    /    空格键 或 手柄 A"
	if Profile.touch_hint:text="点按收翼，再点展开。" if Profile.sweep_toggle else "按住收翼可折叠机翼。"
	L10n.assign(_classic_controls,Profile.binding_hint(text))

func choose_rival(index:int):
	if selected!=SHADOW or rivals.size()!=3:return
	Contest.choice=index
	for i in rivals.size():
		var mat=rivals[i].get_child(0).material
		mat.set_shader_parameter("tint",Color(.055,.285,.387,.95) if i==index else Color(.026,.069,.103,.79))
		mat.set_shader_parameter("borderless",i!=index)
		mat.set_shader_parameter("shine",.17 if i==index else .0)
	cards[SHADOW].focus_neighbor_bottom=cards[SHADOW].get_path_to(rivals[index])
	action.focus_neighbor_top=action.get_path_to(rivals[index])
	var text:="首趟留下航迹。再飞一趟，抢在上一局的自己之前抵达终点。"
	if index==Contest.Rival.BEST:text="挑战同一起点的个人最快航迹。暂无记录时先独飞一趟。"
	if index==Contest.Rival.TEST:text="与同机型的原厂试飞航迹竞速。对手的飞行路线和速度固定。"
	L10n.assign(_brief,text)

func timing(cycle:bool):
	if selected!=SHADOW:return
	if cycle:Tape.tier=Tape.LEAD_ORDER[(Tape.LEAD_ORDER.find(Tape.tier)+1)%Tape.LEAD_ORDER.size()]
	var head:float=Tape.LEADS[Tape.tier]
	var caption:="影机提前 %.2f 秒"%head if head>0. else "同步起飞"
	L10n.assign(_timing,caption)
	hub.buttons.headstart.accessibility_name=L10n.ui(caption)
