extends Control

const TABS=["tab_display","tab_flight","tab_audio","tab_performance","tab_sortie","tab_instruments","tab_language","tab_pad"]
const PRESETS=["cockpit_mode","steering_mode","graphics","guides","course_aids","hud_layout","grade","fps_cap","resolution","hud_size","hud_opacity","interface_language","voice_language","subtitle_language","pad_curve","pad_labels"]
const ROW_TOP=114
const ROW_HEIGHT=89
var hub
var panel:Control
var tab:int
var initial:String
var rows:Array=[]
var sliders:Dictionary={}
var readouts:Dictionary={}
var hints:={}
var low_fx=false
var stepping:=false

func setup(menu,category:int):
	hub=menu
	tab=category
	low_fx=OS.get_cmdline_user_args().has("--low-fx")
	panel=hub.glass(self,175,55,930,610,32,Color(.014,.04,.066,.86))
	hub.label(panel,35,21,215,54,"系统设置",30,hub.INK,hub.bold)
	hub.label(panel,273,28,275,41,["画面与显示","飞行与操控","声音与音量","性能与帧率","起降与模拟","HUD 与触控","语言与无线电","手柄设置"][tab],21,hub.INK,hub.bold)
	hints.category=hub.label(panel,571,27,242,43,"",15,hub.MUTED,hub.regular,HORIZONTAL_ALIGNMENT_RIGHT)
	hub.key_button(panel,"back",848,25,48,48,"","cross",false,18,"关闭",24)
	hub.line(panel,34,91,862,1,Color(1,1,1,.2))
	hub.line(panel,240,115,1,457,Color(1,1,1,.15))
	for i in TABS.size():
		var section=hub.key_button(panel,TABS[i],31,104+i*53,177,48,["画面","飞行","声音","性能","起降","HUD / 触控","语言","手柄"][i],["full","control","volume","tune","launch","director","cell","manual"][i],i==tab,18,"",12)
		section.get_child(0).material.set_shader_parameter("borderless",i!=tab)
	hub.key_button(panel,"quit",31,531,177,51,"退出游戏","off",false,17,"",18)
	match tab:
		0:
			var quality_hint="启动时已锁定节能模式" if low_fx else "调整画质与渲染负载"
			choice("graphics","画质",quality_hint,["节能","均衡","精细"],0 if low_fx else Profile.graphics,low_fx)
			choice("hud_layout","飞行仪表","",["标准","极简","专业","关闭"],Profile.hud_layout)
			choice("guides","标记显示","调节信标与地标的显示强度",["极简","写实","醒目"],Profile.guides)
			choice("grade","画面色调","调整飞行场景的色彩风格",["原色","电影","通透"],Profile.grade)
			if not Profile.touch_ui:toggle("full","全屏显示","F11    切换全屏与窗口",get_window().mode==Window.MODE_FULLSCREEN)
			toggle("motion","背景演示","主菜单视频与机库自动旋转",not Profile.still)
			initial="hud_layout"+str(Profile.hud_layout) if low_fx else "graphics"+str(Profile.graphics)
		1:
			var tips:=["左键加力，右键回中，WASD 环顾","WASD 飞行，Shift 或右键加力","左键拖动，松开回中，右键加力"]
			choice("steering_mode","外接操控" if Profile.touch_ui else "操控方式",tips[Profile.steering_mode],["鼠标直控","键盘驾驶","鼠标拖杆"],Profile.steering_mode)
			toggle("ghost","最佳航迹","显示个人最佳飞行轨迹",Profile.ghost)
			toggle("sway","转弯镜头倾斜","镜头随战机侧倾",Profile.sway)
			toggle("shake","镜头震动","飞行震动与边缘光效动画",Profile.shake)
			toggle("invert_y","反转垂直输入","对调抬升与下降操作",Profile.invert_y)
			toggle("assist","起飞时辅助驾驶","更多 · 飞控切换驾驶模式" if Profile.touch_ui else "F1 切换自动 / 手动档",Profile.assist)
			initial="steering_mode"+str(Profile.steering_mode)
		2:
			toggle("sound","游戏声音","控制全部游戏声音",not Profile.muted)
			toggle("music","飞行音乐","控制飞行时的配乐",Profile.music)
			level_control("music","音乐音量",Profile.music_level)
			level_control("fx","音效音量",Profile.fx_level)
			initial="sound"
		3:
			choice("fps_cap","飞行帧率上限","降低上限可减少耗电和发热",["30 FPS","60 FPS","120 FPS"],Profile.fps_cap)
			choice("resolution","3D 渲染比例","仪表与菜单保持原始清晰度",["70%","85%","100%"],Profile.resolution)
			toggle("vsync","垂直同步","减少画面撕裂，受屏幕刷新率限制",Profile.vsync)
			toggle("fps_meter","显示实时帧率","在生涯与自由飞行中显示",Profile.fps_meter)
			toggle("speed_lens","速度镜头","加速时拓宽视野，轻微模糊边缘",Profile.speed_lens)
			hub.label(panel,273,547,620,40,"主菜单跟随帧率上限，切至后台会自动降低负载。",15,hub.MUTED)
			initial="fps_cap"+str(Profile.fps_cap)
		4:
			toggle("quick_start","快速起飞","直接进入航线，接力与复飞始终跳过滑跑",Profile.quick_start)
			toggle("advanced","进阶操控","手动管理着陆构型、刹车与燃油",Profile.advanced)
			toggle("dynamic_weather","动态天气","自由探索中的昼夜、云雾与侧风",Profile.dynamic_weather)
			toggle("hold_pitch","手动俯仰保持","手动档松杆后保持当前爬升或下降角",Profile.hold_pitch)
			hints.liftoff=hub.label(panel,273,473,604,32,"",16,hub.SKY,hub.bold)
			hints.recovery=hub.label(panel,273,509,604,32,"",16,hub.MUTED)
			hub.label(panel,273,545,604,32,"进阶模式与辅助驾驶可分别开关。",15,hub.MUTED)
			initial="quick_start"
		5:
			choice("hud_size","仪表尺寸","中央姿态仪与读数",["80%","100%","118%"],Profile.hud_size)
			choice("hud_opacity","仪表透明度","数值越高，仪表越清晰",["60%","80%","100%"],Profile.hud_opacity)
			toggle("sweep_toggle","轻触收翼","关闭后需长按，空格操作不变",Profile.sweep_toggle)
			var y:=row("触控布局","移动按钮、调节大小与灵敏度")
			rows.append([hub.key_button(panel,"custom_layout",557,y,337,55,"编辑触控布局","tune",false,18,"",12)])
			choice("course_aids","航线引导","视觉参考，不影响过门判定",["关闭","中心线","参考环","两者"],Profile.course_aids)
			choice("cockpit_mode","座舱显示","Tab 进入座舱，F6 切换显示",["全景头显","组合平显"],Profile.cockpit_mode)
			initial="hud_size"+str(Profile.hud_size)
		6:
			choice("interface_language","界面语言","更改后立即生效",["跟随系统","简体中文","English"],Profile.interface_language)
			choice("voice_language","语音语言","塔台、僚机与机载告警",["跟随界面","中文","English"],Profile.voice_language)
			choice("subtitle_language","无线电字幕","字幕可与语音分别设置",["跟随界面","中文","English","关闭"],Profile.subtitle_language)
			initial="interface_language"+str(Profile.interface_language)
		7:
			choice("pad_curve","响应曲线","精细操控便于小幅修正",["线性","标准","精细操控"],Profile.pad_curve)
			level_control("pad_deadzone","摇杆死区",roundi(Profile.pad_deadzone*100.),5,30)
			level_control("pad_look_speed","右摇杆环顾速度",roundi(Profile.pad_look_speed*100.),50,150,5)
			toggle("invert_y","反转垂直输入","对调抬升与下降操作",Profile.invert_y)
			toggle("pad_vibration","手柄振动","飞行时提供振动反馈",Profile.pad_vibration)
			choice("pad_labels","按键标识","只改变提示，按键位置保持不变",["自动","Xbox","PS","Switch"],Profile.pad_labels)
			var test=hub.key_button(panel,"pad_monitor",686,543,208,48,"测试手柄","manual",false,17,"",12)
			rows.append([test])
			hub.label(panel,273,547,397,40,"松开摇杆后仍有偏移时，可适当增大死区。",15,hub.MUTED)
			initial="pad_curve"+str(Profile.pad_curve)
	refresh_hints()
	wire_focus()

func refresh_hints():
	if hints.has("hud_layout"):
		var panel_hint:String=["保留关键读数","巡航自动淡出","扩展飞行读数","保留操作与字幕"][Profile.hud_layout]
		panel_hint+="    ·    "+("轻触更多" if Profile.touch_hint else ("L3 侧栏" if hub.using_pad else "F4 / 中键 侧栏"))
		L10n.assign(hints.hud_layout,Profile.binding_hint(panel_hint))
	if hints.has("category"):
		var category_hint:="轻触左侧分类切换" if Profile.touch_hint else ("LB / RB    切换分类" if hub.using_pad else "Q / E    切换分类")
		L10n.assign(hints.category,Profile.binding_hint(category_hint))
	if hints.has("liftoff"):
		var launch:="I   进近引导      L   起落架      N   襟翼      Ctrl   制动"
		if Profile.touch_hint:launch="按住推力，达到 VR 后下拉摇杆抬轮。" if Profile.invert_y else "按住推力，达到 VR 后上推摇杆抬轮。"
		elif Profile.pad_hint:launch="十字键    ↑ 进近    ↓ 起落架    ← 襟翼     LT 制动"
		L10n.assign(hints.liftoff,Profile.binding_hint(launch))
	if hints.has("recovery"):
		var parked:="F2   自由摄影      F3   回放      U   停稳后补给"
		if Profile.touch_hint:parked="轻触进近引导返航，放下起落架与襟翼，停稳后补给。"
		elif Profile.pad_hint:parked="长按 Y  重新起飞    ·    A  补给    ·    Back + R3  自由摄影"
		L10n.assign(hints.recovery,Profile.binding_hint(parked))

func row(title:String,description:String,warning=false,key:="")->int:
	var dense := tab in [1,5] or (tab == 0 and not Profile.touch_ui)
	var y=ROW_TOP+rows.size()*(71 if tab==7 else 78 if dense else ROW_HEIGHT)
	if not rows.is_empty():hub.line(panel,273,y-(8 if dense else 10),621,1,Color(1,1,1,.12))
	hub.label(panel,273,y+2,249,33,title,19,hub.INK,hub.bold)
	var hint=hub.label(panel,273,y+37,272,26,description,15,hub.AMBER if warning else hub.MUTED)
	if key!="":hints[key]=hint
	return y+7

func choice(id:String,title:String,description:String,values:Array,selected:int,locked=false):
	var y=row(title,description,locked,id)
	var opts=[]
	var step:=345./values.size()
	for i in values.size():
		var b=hub.key_button(panel,id+str(i),557+step*i,y,step-7.,50,values[i],"",i==selected,16 if values.size()>3 else 17,"",11)
		b.get_child(0).material.set_shader_parameter("borderless",i!=selected)
		b.accessibility_name=L10n.ui(title+"，"+values[i]+("，已选" if i==selected else ""))
		if locked:hub.disable(b)
		opts.append(b)
	rows.append(opts)

func toggle(id:String,title:String,description:String,enabled:bool):
	var y=row(title,description)
	var state="已开启" if enabled else "已关闭"
	# Keep the full action target. The handle position and text both convey state.
	var b=hub.key_button(panel,id,733,y,161,50,"","",false,17,"",11)
	b.get_child(0).material.set_shader_parameter("borderless",true)
	b.accessibility_name=L10n.ui(title+"，"+state)
	hub.label(b,4,0,72,50,"开启" if enabled else "关闭",16,hub.INK if enabled else hub.MUTED,hub.bold,HORIZONTAL_ALIGNMENT_RIGHT)
	var track=hub.box(b,Panel.new(),91,12,54,26)
	var tint:Color=hub.SKY if enabled else Color(hub.MUTED,.28)
	track.add_theme_stylebox_override("panel",hub.Instruments.surface(tint,Color(hub.INK,.45),13))
	var thumb=hub.box(track,Panel.new(),31 if enabled else 3,3,20,20)
	thumb.add_theme_stylebox_override("panel",hub.Instruments.surface(hub.DARK if enabled else hub.INK,Color.TRANSPARENT,10,0))
	rows.append([b])

func level_control(id:String,title:String,level:int,minimum:=0,maximum:=10,step_size:=1):
	var y=row(title,"")
	var minus=hub.key_button(panel,id+"_less",557,y,49,49,"−","",false,23,"降低"+title,24)
	var plus=hub.key_button(panel,id+"_more",845,y,49,49,"+","",false,23,"提高"+title,24)
	minus.accessibility_name=L10n.ui(minus.tooltip_text)
	plus.accessibility_name=L10n.ui(plus.tooltip_text)
	var slider=HSlider.new()
	hub.box(panel,slider,622,y,206,49)
	slider.mouse_filter=Control.MOUSE_FILTER_STOP
	slider.focus_mode=Control.FOCUS_ALL
	slider.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	slider.accessibility_name=L10n.ui(title)
	slider.min_value=minimum
	slider.max_value=maximum
	slider.step=step_size
	slider.value=level
	slider.tick_count=1+(maximum-minimum)/step_size
	for state in ["slider","grabber_area","grabber_area_highlight"]:
		var style=StyleBoxFlat.new()
		style.bg_color=Color(1,1,1,.23) if state=="slider" else hub.SKY
		style.set_corner_radius_all(3)
		style.set_content_margin_all(3)
		slider.add_theme_stylebox_override(state,style)
	var number=hub.label(panel,273,y+30,126,26,"%d%%"%(level if id.begins_with("pad_") else level*10),16,hub.SKY,hub.mono)
	readouts[id]=number
	sliders[id]=slider
	slider.focus_entered.connect(hub.menu_audio.focus)
	slider.drag_started.connect(hub.menu_audio.grab_slider)
	slider.drag_ended.connect(hub.menu_audio.release_slider)
	slider.value_changed.connect(change_level.bind(id))
	rows.append([minus,slider,plus])

func change_level(amount:float,id:String):
	var pad:=id.begins_with("pad_")
	var key:=id if pad else id+"_level"
	var value:=roundi(amount)
	var previous:int=roundi(Profile.get(key)*100.) if pad else Profile.get(key)
	if previous==value:return
	if pad:Profile.set(key,value*.01)
	else:
		Profile.set(key,value)
		Profile.apply_audio()
	readouts[id].text="%d%%"%(value if pad else value*10)
	hub.menu_audio.level(previous,value,stepping,sliders[id].min_value,sliders[id].max_value)
	Profile.persist()

func wire_focus():
	var tabs:Array=[]
	for id in TABS:tabs.append(hub.buttons[id])
	tabs.append(hub.buttons.quit)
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
			b.focus_neighbor_right=b.get_path_to(rows[r][mini(column+1,rows[r].size()-1)])

func cycle(delta:int):
	hub.act(TABS[posmod(tab+delta,TABS.size())])

func select_option(id:String):
	if id=="pad_monitor":
		hub.show_page("pad_monitor")
		return
	if id=="custom_layout":
		hub.show_page("touch_layout")
		return
	if id in TABS:
		hub.option_group=TABS.find(id)
		if hub.option_group!=tab:hub.menu_audio.tab(hub.option_group)
		hub.show_page("settings",id)
		return
	if id.ends_with("_more") or id.ends_with("_less"):
		var key=id.rsplit("_",true,1)[0]
		stepping=true
		sliders[key].value+=sliders[key].step*(1 if id.ends_with("_more") else -1)
		stepping=false
		hub.buttons[id].grab_focus()
		return
	var focus=id
	match id:
		"advanced","dynamic_weather","quick_start","assist","shake","speed_lens","hold_pitch","ghost","sway","invert_y","music","vsync","fps_meter","sweep_toggle","pad_vibration":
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
			if key.ends_with("_language"):Profile.apply_language()
			if key in ["graphics","resolution"]:RenderQuality.apply_preset()
	Profile.persist()
	hub.show_page("settings",focus)
