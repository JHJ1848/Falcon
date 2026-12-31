extends Control

# Independent practice selection. No campaign unlocks or saved stage changes.
const BASES=["海隼号航空母舰","岩巢山地基地","霜线前沿机场"]
const TIMES=["晴空","晨雾","夕照","晴空","正午","落日","晴空","薄雾","暮色"]
const STAGES=preload("res://career/stages.gd")
var hub
var selected:int=-1
var cards:Array[Button]=[]
var captions:Array[Label]=[]
var heading:Label
var base_name:Label
var launch:Button
var radio_hint:Label
var reward:=""

func key_for(id:int)->String:
	return "variant"+str(id)

func setup(menu):
	hub=menu
	hub.title_bar("自由飞行","F R E E    F L I G H T")
	hub.icon(self,"launch",47,435,21,21,hub.SKY)
	base_name=hub.label(self,80,429,530,33,"",17,hub.SKY,hub.bold)
	heading=hub.label(self,44,461,780,56,"",38,hub.INK,hub.bold)
	launch=hub.key_button(self,"launch",1024,462,210,56,"开始飞行","launch",true,19)
	hub.icon(launch,"arrow",164,17,22,22,hub.DARK)
	var found=0
	for region in 3:
		var x=46+402*region
		var count=survey_count(region)
		found+=count
		hub.line(self,x,562,384,1,Color(hub.SKY,.32))
		hub.label(self,x+6,569,199,37,STAGES.AREAS[region],18,hub.INK,hub.bold)
		hub.label(self,x+202,570,176,36,"地标   %d / 3"%count,16,hub.AMBER if count==3 else hub.MUTED,hub.regular,HORIZONTAL_ALIGNMENT_RIGHT)
		for moment in 3:
			make_card(region*3+moment,x+131*moment)
	hub.icon(self,"target",1068,50,22,22,hub.AMBER)
	hub.label(self,1103,38,131,46,"已打卡   %d / 9"%found,17,hub.INK,hub.bold,HORIZONTAL_ALIGNMENT_RIGHT)
	reward="首次打卡  +%d CR     ·     "%Profile.EXPLORE_PAY if found<9 else ""
	radio_hint=hub.label(self,47,516,772,32,"",16,hub.MUTED)
	refresh_hints()
	for i in cards.size():
		var b=cards[i]
		b.focus_neighbor_left=b.get_path_to(cards[posmod(i-1,9)])
		b.focus_neighbor_right=b.get_path_to(cards[(i+1)%9])
		b.focus_neighbor_top=b.get_path_to(launch)
		b.focus_neighbor_bottom=b.get_path_to(cards[(i+3)%9])
	launch.focus_neighbor_top=launch.get_path_to(hub.buttons.back)
	launch.focus_neighbor_left=launch.get_path_to(hub.buttons.back)
	hub.buttons.back.focus_neighbor_right=hub.buttons.back.get_path_to(launch)
	preview(clampi(Profile.free_variant,0,8))

func refresh_hints():
	var radio="更多 · 呼叫" if Profile.touch_hint else ("按下右摇杆   侦听呼叫" if hub.using_pad else "J  侦听呼叫     /     I  返航着陆")
	L10n.assign(radio_hint,reward+radio)

func cycle(direction:int):
	cards[posmod(selected+3*direction,cards.size())].grab_focus()

func survey_count(region:int)->int:
	var mask=int(Profile.survey[region])
	return (mask&1)+((mask>>1)&1)+((mask>>2)&1)

func make_card(id:int,x:int):
	var b=hub.key_button(self,key_for(id),x,615,122,50,"","",false,17,"",12)
	b.accessibility_name=L10n.ui(STAGES.AREAS[id/3]+"，"+TIMES[id])
	cards.append(b)
	captions.append(hub.label(b,0,0,122,50,TIMES[id],17,hub.INK,hub.bold,HORIZONTAL_ALIGNMENT_CENTER))
	b.focus_entered.connect(preview.bind(id))

func preview(id:int):
	if selected==id:return
	if selected>=0:
		if selected/3!=id/3:hub.menu_audio.region()
		else:hub.menu_audio.period()
	selected=id
	hub.landscape(id)
	L10n.assign(base_name,BASES[id/3])
	L10n.assign(heading,STAGES.AREAS[id/3]+"  ·  "+TIMES[id])
	for i in cards.size():
		var chosen=i==selected
		var mat=cards[i].get_child(0).material
		mat.set_shader_parameter("borderless",not chosen)
		mat.set_shader_parameter("tint",hub.CLEAR if chosen else hub.FROST)
		captions[i].add_theme_color_override("font_color",hub.DARK if chosen else hub.INK)
	launch.focus_neighbor_bottom=launch.get_path_to(cards[id])
	hub.buttons.back.focus_neighbor_bottom=hub.buttons.back.get_path_to(cards[id])
