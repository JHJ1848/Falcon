extends Control

const TABS=["tab_display","tab_flight","tab_audio","tab_performance","tab_sortie"]
const PRESETS=["steering_mode","graphics","guides","hud_layout","grade","fps_cap","resolution"]
const ROW_TOP=114
const ROW_HEIGHT=89
var hub
var panel:Control
var tab:int
var initial:String
var rows:Array=[]
var sliders:Dictionary={}
var readouts:Dictionary={}
var low_fx=false
var stepping:=false

func setup(menu,category:int):
	hub=menu
	tab=category
	low_fx=OS.get_cmdline_user_args().has("--low-fx")
	panel=hub.glass(self,175,55,930,610,32,Color(.014,.04,.066,.86))
	hub.label(panel,35,21,215,54,"系统设置",30,hub.INK,hub.bold)
	hub.label(panel,273,28,275,41,["画面与显示","飞行与操控","声音与音量","性能与帧率","起降与模拟"][tab],21,hub.INK,hub.bold)
	hub.label(panel,571,27,242,43,"轻触左侧分类切换" if Profile.touch_ui else ("LB / RB    切换分类" if hub.using_pad else "Q / E    切换分类"),15,hub.MUTED,hub.regular,HORIZONTAL_ALIGNMENT_RIGHT)
	hub.key_button(panel,"back",848,25,48,48,"","cross",false,18,"关闭",24)
	hub.line(panel,34,91,862,1,Color(1,1,1,.2))
	hub.line(panel,240,115,1,457,Color(1,1,1,.15))
	for i in TABS.size():
		var section=hub.key_button(panel,TABS[i],31,121+i*73,177,55,["画面","飞行","声音","性能","起降"][i],["full","control","volume","tune","launch"][i],i==tab,18,"",12)
		section.get_child(0).material.set_shader_parameter("borderless",i!=tab)
	hub.key_button(panel,"quit",31,516,177,55,"退出游戏","off",false,17,"",18)
	match tab:
		0:
			var quality_hint="启动时已锁定节能模式" if low_fx else "调整画质与渲染负载"
			choice("graphics","画质",quality_hint,["节能","均衡","精细"],0 if low_fx else Profile.graphics,low_fx)
			var panel_hint:String=["保留关键读数","巡航隐藏读数","仪表常驻"][Profile.hud_layout]
			panel_hint+="    ·    "+("轻触更多" if Profile.touch_ui else ("L3 侧栏" if hub.using_pad else "F4 / 中键 侧栏"))
			choice("hud_layout","飞行仪表",panel_hint,["精简","沉浸","完整"],Profile.hud_layout)
			choice("guides","标记显示","调节信标与地标的显示强度",["极简","写实","醒目"],Profile.guides)
			choice("grade","画面色调","调整飞行场景的色彩风格",["原色","电影","通透"],Profile.grade)
			if not OS.has_feature("android"):toggle("full","全屏显示","F11    切换全屏与窗口",get_window().mode==Window.MODE_FULLSCREEN)
			toggle("motion","背景演示","主菜单视频与机库自动旋转",not Profile.still)
			initial="hud_layout"+str(Profile.hud_layout) if low_fx else "graphics"+str(Profile.graphics)
		1:
			var tips:=["左键加力，右键回中，WASD 环顾","WASD 飞行，Shift 或右键加力","左键拖动，松开回中，右键加力"]
			choice("steering_mode","外接操控" if Profile.touch_ui else "操控方式",tips[Profile.steering_mode],["鼠标直控","键盘驾驶","鼠标拖杆"],Profile.steering_mode)
			toggle("ghost","最佳航迹","显示个人最佳飞行轨迹",Profile.ghost)
			toggle("sway","转弯镜头倾斜","镜头随战机侧倾",Profile.sway)
			toggle("shake","镜头震动","飞行震动与边缘光效动画",Profile.shake)
			toggle("invert_y","反转垂直输入","对调抬升与下降操作",Profile.invert_y)
			toggle("assist","起飞时辅助驾驶","轻触右侧档位开关" if Profile.touch_ui else "F1 切换自动 / 手动档",Profile.assist)
			initial="steering_mode"+str(Profile.steering_mode)
		2:
			toggle("sound","游戏声音","控制全部游戏声音",not Profile.muted)
			toggle("music","飞行音乐","控制飞行时的配乐",Profile.music)
			volume("music","音乐音量",Profile.music_level)
			volume("fx","音效音量",Profile.fx_level)
			initial="sound"
		3:
			choice("fps_cap","飞行帧率上限","降低上限可减少耗电和发热",["30 FPS","60 FPS","120 FPS"],Profile.fps_cap)
			choice("resolution","3D 渲染比例","仪表与菜单保持原始清晰度",["70%","85%","100%"],Profile.resolution)
			toggle("vsync","垂直同步","减少画面撕裂，受屏幕刷新率限制",Profile.vsync)
			toggle("fps_meter","显示实时帧率","在生涯与自由飞行中显示",Profile.fps_meter)
			hub.label(panel,273,489,620,40,"主菜单跟随帧率上限，切至后台会自动降低负载。",15,hub.MUTED)
			initial="fps_cap"+str(Profile.fps_cap)
		4:
			toggle("quick_start","快速起飞","直接进入航线，接力与复飞始终跳过滑跑",Profile.quick_start)
			toggle("advanced","进阶操控","手动管理着陆构型、刹车与燃油",Profile.advanced)
			toggle("dynamic_weather","动态天气","自由探索中的昼夜、云雾与侧风",Profile.dynamic_weather)
			hub.label(panel,273,411,604,32,"左杆操纵，按住推力滑跑，达到 VR 后上推拉起。" if Profile.touch_ui else "I   进近引导      L   起落架      N   襟翼      Ctrl   制动",16,hub.SKY,hub.bold)
			hub.label(panel,273,460,604,32,"轻触进近引导返航，放下起落架与襟翼，停稳后补给。" if Profile.touch_ui else "F2   自由摄影      F3   回放      U   停稳后补给",16,hub.MUTED)
			hub.label(panel,273,509,604,32,"进阶模式与辅助驾驶可分别开关。",15,hub.MUTED)
			initial="quick_start"
	wire_focus()

func row(title:String,description:String,warning=false)->int:
	var dense := tab == 1 or (tab == 0 and not OS.has_feature("android"))
	var y=ROW_TOP+rows.size()*(78 if dense else ROW_HEIGHT)
	if not rows.is_empty():hub.line(panel,273,y-(8 if dense else 10),621,1,Color(1,1,1,.12))
	hub.label(panel,273,y+2,249,33,title,19,hub.INK,hub.bold)
	hub.label(panel,273,y+37,272,26,description,15,hub.AMBER if warning else hub.MUTED)
	return y+7

func choice(id:String,title:String,description:String,values:Array,selected:int,locked=false):
	var y=row(title,description,locked)
	var opts=[]
	for i in values.size():
		var b=hub.key_button(panel,id+str(i),557+115*i,y,107,50,values[i],"",i==selected,17,"",11)
		b.get_child(0).material.set_shader_parameter("borderless",i!=selected)
		b.accessibility_name=title+"，"+values[i]+("，已选" if i==selected else "")
		if locked:hub.disable(b)
		opts.append(b)
	rows.append(opts)

func toggle(id:String,title:String,description:String,enabled:bool):
	var y=row(title,description)
	var state="已开启" if enabled else "已关闭"
	# Keep the full action target. The handle position and text both convey state.
	var b=hub.key_button(panel,id,733,y,161,50,"","",false,17,"",11)
	b.get_child(0).material.set_shader_parameter("borderless",true)
	b.accessibility_name=title+"，"+state
	hub.label(b,4,0,72,50,"开启" if enabled else "关闭",16,hub.INK if enabled else hub.MUTED,hub.bold,HORIZONTAL_ALIGNMENT_RIGHT)
	var track=hub.box(b,Panel.new(),91,12,54,26)
	var tint:Color=hub.SKY if enabled else Color(hub.MUTED,.28)
	track.add_theme_stylebox_override("panel",hub.Instruments.surface(tint,Color(hub.INK,.45),13))
	var thumb=hub.box(track,Panel.new(),31 if enabled else 3,3,20,20)
	thumb.add_theme_stylebox_override("panel",hub.Instruments.surface(hub.DARK if enabled else hub.INK,Color.TRANSPARENT,10,0))
	rows.append([b])

func volume(id:String,title:String,level:int):
	var y=row(title,"")
	var minus=hub.key_button(panel,id+"_less",557,y,49,49,"−","",false,23,"降低"+title,24)
	var plus=hub.key_button(panel,id+"_more",845,y,49,49,"+","",false,23,"提高"+title,24)
	minus.accessibility_name=minus.tooltip_text
	plus.accessibility_name=plus.tooltip_text
	var slider=HSlider.new()
	hub.box(panel,slider,622,y,206,49)
	slider.mouse_filter=Control.MOUSE_FILTER_STOP
	slider.focus_mode=Control.FOCUS_ALL
	slider.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	slider.accessibility_name=title
	slider.min_value=0
	slider.max_value=10
	slider.step=1
	slider.value=level
	slider.tick_count=11
	for state in ["slider","grabber_area","grabber_area_highlight"]:
		var style=StyleBoxFlat.new()
		style.bg_color=Color(1,1,1,.23) if state=="slider" else hub.SKY
		style.set_corner_radius_all(3)
		style.set_content_margin_all(3)
		slider.add_theme_stylebox_override(state,style)
	var number=hub.label(panel,273,y+30,126,26,"%d%%"%(level*10),16,hub.SKY,hub.mono)
	readouts[id]=number
	sliders[id]=slider
	slider.focus_entered.connect(hub.menu_audio.focus)
	slider.drag_started.connect(hub.menu_audio.grab_slider)
	slider.drag_ended.connect(hub.menu_audio.release_slider)
	slider.value_changed.connect(change_level.bind(id))
	rows.append([minus,slider,plus])

func change_level(amount:float,id:String):
	var value=clampi(roundi(amount),0,10)
	var previous:int=Profile.get(id+"_level")
	if previous==value:return
	Profile.set(id+"_level",value)
	readouts[id].text="%d%%"%(value*10)
	Profile.apply_audio()
	hub.menu_audio.level(previous,value,stepping)
	Profile.persist()

func wire_focus():
	var tabs=[hub.buttons.tab_display,hub.buttons.tab_flight,hub.buttons.tab_audio,hub.buttons.tab_performance,hub.buttons.tab_sortie,hub.buttons.quit]
	var start=1 if tab==0 and low_fx else 0
	var close=hub.buttons.back
	for i in tabs.size():
		var b=tabs[i]
		b.focus_neighbor_top=b.get_path_to(tabs[posmod(i-1,tabs.size())])
		b.focus_neighbor_bottom=b.get_path_to(tabs[(i+1)%tabs.size()])
		b.focus_neighbor_right=b.get_path_to(hub.buttons[initial])
	close.focus_neighbor_bottom=close.get_path_to(hub.buttons[initial])
	close.focus_neighbor_left=close.get_path_to(tabs[tab])
	for r in range(start,rows.size()):
		for column in rows[r].size():
			var b=rows[r][column]
			var up=close if r==start else rows[r-1][mini(column,rows[r-1].size()-1)]
			var down=tabs.back() if r==rows.size()-1 else rows[r+1][mini(column,rows[r+1].size()-1)]
			b.focus_neighbor_top=b.get_path_to(up)
			b.focus_neighbor_bottom=b.get_path_to(down)
			b.focus_neighbor_left=b.get_path_to(tabs[tab] if column==0 else rows[r][column-1])
			if column+1<rows[r].size():b.focus_neighbor_right=b.get_path_to(rows[r][column+1])

func cycle(delta:int):
	hub.act(TABS[posmod(tab+delta,TABS.size())])

func select_option(id:String):
	if id in TABS:
		hub.option_group=TABS.find(id)
		if hub.option_group!=tab:hub.menu_audio.tab(hub.option_group)
		hub.show_page("settings",id)
		return
	if id.ends_with("_more") or id.ends_with("_less"):
		var key=id.get_slice("_",0)
		stepping=true
		sliders[key].value+=1 if id.ends_with("_more") else -1
		stepping=false
		hub.buttons[id].grab_focus()
		return
	var focus=id
	match id:
		"advanced","dynamic_weather","quick_start","assist","shake","ghost","sway","invert_y","music","vsync","fps_meter":
			Profile.set(id,not Profile.get(id))
			if id=="music":Profile.apply_audio()
			if id=="vsync":RenderQuality.apply_preset()
			hub.menu_audio.switched(id,Profile.get(id))
		"motion","sound":hub.toggle_playback(id)
		"full":
			hub.toggle_fullscreen()
			if tab!=0:focus=initial
		_:
			var key=id.left(-1)
			if key not in PRESETS:return
			if low_fx and key=="graphics":
				hub.hangar_audio.denied()
				return
			if Profile.get(key)!=id.right(1).to_int():hub.menu_audio.preset(key)
			Profile.set(key,id.right(1).to_int())
			if key in ["graphics","resolution"]:RenderQuality.apply_preset()
	Profile.persist()
	hub.show_page("settings",focus)
