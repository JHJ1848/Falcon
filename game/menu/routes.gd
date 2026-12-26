extends Control

# Keep all nine legs visible, including the next medal targets on locked legs.
const STAGES=preload("res://career/stages.gd")
const COVER=preload("res://menu/region.gdshader")
const AMBER=Color("ffbb66")
const DIM=Color("aebfcc")
const REGION_CODES=["COAST","BASIN","SUMMIT"]
const REGION_IDS=[0,3,6]
var hub
var selected:int=-2
var cards:Dictionary={}
var images:Array=[]
var zooms:Array=[]
var detail:Control
var action:Button
var launch_text:Label
var status:TextureRect
var hint:Label

func key_for(id:int)->String:
	return "classic" if id==-1 else ("relay" if id==9 else "stage%d"%id)

func setup(menu):
	hub=menu
	hub.line(self,0,0,1280,720,Color(.01,.03,.055,.36))
	hub.title_bar("选择航线","F L I G H T    P L A N")
	hub.icon(self,"medal",563,49,23,23,AMBER)
	hub.label(self,595,39,120,43,"%02d  /  27"%Profile.stars(),19,hub.INK,hub.mono)
	special(9,778,"无限接力","orbit")
	special(-1,1014,"经典裂谷","wings")
	for id in REGION_IDS:
		build_region(id)
	action=hub.key_button(self,"fly",963,551,248,64,"","",true,19,"",21)
	status=hub.icon(action,"launch",23,20,24,24,hub.DARK)
	launch_text=hub.label(action,51,0,186,64,"开始飞行",20,hub.DARK,hub.bold,HORIZONTAL_ALIGNMENT_CENTER)
	hint=hub.label(self,942,621,290,32,"",15,hub.MUTED,hub.regular,HORIZONTAL_ALIGNMENT_CENTER)
	wire_navigation()
	preview(Profile.selected)

func special(id:int,x:int,title:String,glyph:String):
	var b=hub.key_button(self,key_for(id),x,35,220,52,"","",false,18,"",22)
	hub.icon(b,glyph,22,14,24,24,hub.SKY)
	hub.label(b,61,0,127,52,title,18,hub.INK,hub.bold)
	if not Profile.unlocked(id):hub.icon(b,"lock",177,17,18,18,hub.MUTED)
	register(id,b,title)

func register(id:int,b:Button,title:String):
	cards[id]=b
	b.accessibility_name=title+("，未解锁" if not Profile.unlocked(id) else "")
	b.focus_entered.connect(preview.bind(id))

func photo(stage:int)->Texture2D:
	var path="res://menu/thumbs/route_%d.jpg"%stage
	if ResourceLoader.exists(path):
		return load(path)
	if FileAccess.file_exists(path):
		var raw=Image.load_from_file(path)
		if raw and not raw.is_empty():return ImageTexture.create_from_image(raw)
	return hub.poster

func build_region(first:int):
	var region:int=STAGES.get_stage(first).region
	var x=46+402*region
	var cover=TextureRect.new()
	cover.texture=photo(first)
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
	area.accessibility_name=STAGES.get_stage(first).area
	for state in ["normal","hover","pressed","focus","hover_pressed"]:
		area.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	area.pressed.connect(hub.act.bind(key_for(target)))

func wire_navigation():
	var back=hub.buttons.back
	for id in 9:
		var b=cards[id]
		var above=back if id<3 else cards[9 if id<6 else -1]
		b.focus_neighbor_top=b.get_path_to(above if id%3==0 else cards[id-1])
		b.focus_neighbor_bottom=b.get_path_to(action if id%3==2 else cards[id+1])
		b.focus_neighbor_left=b.get_path_to(cards[posmod(id-3,9)])
		b.focus_neighbor_right=b.get_path_to(cards[(id+3)%9])
	back.focus_neighbor_bottom=back.get_path_to(cards[0])
	cards[9].focus_neighbor_bottom=cards[9].get_path_to(cards[3])
	cards[-1].focus_neighbor_bottom=cards[-1].get_path_to(cards[6])

func preview(id:int):
	if id==selected:return
	var old=selected
	selected=id
	for value in cards:
		var pane=cards[value].get_child(0).material
		var tint=Color(.055,.245,.347,.9) if value==id else Color(.026,.069,.103,.79)
		pane.set_shader_parameter("tint",tint)
	for i in 3:
		var here=id>=0 and id<9 and id/3==i
		if here:images[i].texture=photo(id)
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
	detail=hub.glass(self,46,517,1188,151,24,Color(.02,.057,.086,.86))
	move_child(detail,action.get_index())
	var open=Profile.unlocked(id)
	action.disabled=not open
	action.mouse_default_cursor_shape=CURSOR_POINTING_HAND if open else CURSOR_ARROW
	action.modulate.a=1. if open else .64
	action.focus_neighbor_top=action.get_path_to(cards[id])
	status.texture=hub.icons["launch"] if open else hub.icons["lock"]
	launch_text.text="开始飞行" if open else "尚未解锁"
	action.accessibility_name=launch_text.text
	hint.text=Profile.catalog[Profile.active].id+"    /    "+Profile.catalog[Profile.active].name
	if not open:
		hint.text="完成任意一条生涯航线" if id==9 else "完成「%s」后解锁"%STAGES.get_stage(id-1).name
	if id<0 or id==9:
		other_details(id)
		return
	var stage=STAGES.get_stage(id)
	var record=Profile.record_for(id)
	hub.label(detail,26,11,350,41,"%02d    %s"%[id+1,stage.name],23,hub.INK,hub.bold)
	hub.label(detail,26,54,498,32,stage.brief,17,hub.MUTED)
	hub.label(detail,26,98,475,32,"%.2f km     /     %d 道航门     /     %d 枚信标"%[stage.length*.001,stage.gate_count,3*stage.gate_count],16,hub.INK)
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
	var brief="每完成一段即转入下一空域，保留积分，挑战最远航程。" if relay else "穿过五道航门。驾驶夜隼时，在第四道窄门前收翼。"
	hub.label(detail,26,59,781,31,brief,17,hub.INK)
	var extra="夜隼收翼    /    空格键 或 手柄 A"
	if relay:
		var r=Profile.record_for(9)
		extra="最远  %.2f km      /      最高分  %d"%[r.distance*.001,r.score] if r.distance>0 else "首次飞行后记录最远航程与最高分"
	hub.label(detail,26,100,802,31,extra,16,hub.MUTED)

