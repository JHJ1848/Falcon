extends SceneTree
# godot --headless --path game --script ../tools/release/check_language.gd -- --career-sim
var passed:=0
var failed:=0
var lang
var profile
var han:=RegEx.create_from_string("[一-鿿]")
var overflow:={}
var readouts:=0

func _initialize():call_deferred("_run")

func expect(ok:bool,label:String):
	if ok:passed+=1
	else:
		if failed<30:print("FAIL ",label)
		failed+=1

func _terms():
	var catalog=JSON.parse_string(FileAccess.get_file_as_string("res://i18n/en.json"))
	var spec:=RegEx.create_from_string("%(?:[-+0 ]?[0-9]*(?:\\.[0-9]+)?[dsifxX]|%)")
	for key:String in catalog:
		expect(lang.ui(key)==catalog[key],"literal "+key)
		var args:=[]
		for hit in spec.search_all(key):
			if hit.get_string()=="%%":continue
			args.append("夜隼" if hit.get_string().ends_with("s") else 7)
		if args.is_empty():continue
		var value:=key%args
		var label:String=lang.ui(value)
		var en_args:=[]
		for item in args:en_args.append("Nightfalcon" if item is String else item)
		expect(label==catalog[key]%en_args,"format "+value+" -> "+label)
	for value in ["%d 道航门    /    %d 枚信标"%[1,1],"机背    /    "+"能量回收","已应用于"+"夜隼"]:
		var label:String=lang.ui(value)
		expect(not han.search(label) and not label.contains("1 gates") and not label.contains("1 beacons"),"composite "+label)
	expect(lang._plural("1 second, 1.1 seconds, 11 seconds, 1 more seconds")=="1 second, 1.1 seconds, 11 seconds, 1 more second","fractional seconds")
	expect(lang.ui("紧急拉起")=="Pull Up" and lang.ui("拉起")=="Rotate","rotate vs terrain pull up")

	# Gate numbers are 3D scene geometry and must survive language changes.
	var station=load("res://career/scenery/stations.gd").new()
	station.terrain=load("res://career/landscape.gd").new()
	station._serial(-1.,0)
	station._serial(1.,10)
	expect(station.terrain.get_child_count()==2 and station.terrain.get_child(0).text=="01" and station.terrain.get_child(1).text=="11","3D gate numbers")
	station.terrain.free()

func _bindings():
	var flight_input=load("res://systems/flight_input.gd")
	var source=profile.input_source
	source.init(true)
	expect(lang.ui(flight_input.launch_hint(true))=="Hold thrust to launch","carrier touch")
	expect(lang.ui(flight_input.launch_hint(false))=="Hold thrust to roll","runway touch")
	var e:=InputEventJoypadMotion.new()
	e.device=4
	e.axis=JOY_AXIS_TRIGGER_RIGHT
	e.axis_value=.92
	source.observe(e)
	expect(lang.ui(flight_input.launch_hint(true))=="Hold RT for catapult launch","carrier gamepad")
	source._pad_name="DualSense Wireless Controller"
	expect(profile.binding_hint(flight_input.launch_hint(true))=="Hold R2 for catapult launch","localized PS5 launch hint")
	expect(source.legend("A B X Y LB RB LT RT")=="× ○ □ △ L1 R1 L2 R2","PS buttons")
	source._pad_name="Nintendo Switch Pro"
	expect(profile.binding_hint(flight_input.launch_hint(true))=="Hold ZR for catapult launch","localized Switch launch hint")
	expect(source.legend("A B X Y LB RB LT RT")=="B A Y X L R ZL ZR","Switch button pairs")
	source.disconnect_pad(4,false,true)
	for hand in [false,true]:
		profile.touch_layout.left=hand
		expect(flight_input.rotate_hint()=="摇杆上推" and profile.binding_hint(flight_input.launch_hint(true))=="按住推力弹射起飞","side-neutral touch guidance")
	profile.touch_layout.left=false
	source.init(false)
	for mode in 3:
		profile.steering_mode=mode
		for deck in [true,false]:
			var line:String=lang.ui(flight_input.launch_hint(deck))
			expect(not han.search(line) and not "RT" in line,"external controls "+line)
	profile.steering_mode=0
	for mixed in ["地形接近    摇杆上推  紧急拉起","3 连击    +150","潮汐海岸  /  海隼号    ·    起落架已收起","燃油不足   /   轻触进近","夜隼    ·    收翼"]:
		var result:String=lang.ui(mixed)
		expect(not han.search(result),"dynamic "+result)

func _audio():
	var radio=load("res://airfields/radio.gd").new()
	root.add_child(radio)
	for vo in [0,1,2]:
		for sub in [0,1,2,3]:
			lang.configure(2,vo,sub)
			var folder:="res://airfields/radio/"+("zh/" if vo==1 else "")
			for id:String in lang.calls:
				radio.say(id,true,0.)
				expect(radio.callout.stream.resource_path==folder+id+".wav" and radio.remaining>0., "voice "+id)
				var wanted:String="" if sub==3 else lang.calls[id]["zh" if sub==1 else "en"]
				expect(radio.caption==wanted and lang.ui(radio.caption)==wanted,"subtitles "+id)
	lang.configure(1,0,2)
	expect(radio.caption==lang.calls[radio.last_played].en and radio.callout.stream.resource_path.contains("/zh/"),"active call updates")
	radio.reset()
	radio.queue_free()

func _inspect(panel:Node):
	for child in panel.get_children():
		if not child is Control or not child.is_visible_in_tree():continue
		for hint in [child.tooltip_text,child.accessibility_name]:
			if not hint.is_empty():expect(not han.search(hint),"hint "+hint)
		if child is Label or child is Button:
			var line:String=child.text
			expect(not han.search(line),"menu "+line)
			if not line.is_empty() and child is Label and child.autowrap_mode==TextServer.AUTOWRAP_OFF:
				readouts+=1
				var face:Font=child.get_theme_font("font")
				var pt:int=child.get_theme_font_size("font_size")
				for span in line.split("\n"):
					var width:=face.get_string_size(span,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x
					if width>child.size.x+1.:overflow[span]=[pt,width,child.size.x]
		_inspect(child)

func _run():
	profile=root.get_node("Profile")
	lang=root.get_node("L10n")
	if not profile.isolated:
		quit(2)
		return
	lang.configure(0,0,0)
	expect(lang.interface_locale==("zh" if OS.get_locale_language()=="zh" else "en"),"system locale")
	lang.configure(2,0,0)
	_terms()
	expect(lang.ui("空域边界    8.5 秒    左转")=="Boundary    8.5 s    Turn left","boundary time and direction")
	expect(lang.ui("越界保护    右转")=="Boundary assist    Turn right","boundary correction")
	_bindings()
	_audio()
	profile.interface_language=1
	profile.apply_language()
	profile.still=true
	change_scene_to_file("res://menu/Menu.tscn")
	await scene_changed
	var menu=current_scene
	menu.act("settings")
	menu.act("tab_language")
	menu.act("interface_language2")
	menu.act("voice_language1")
	menu.act("subtitle_language3")
	expect(lang.interface_locale=="en" and lang.voice_locale=="zh" and lang.subtitle_locale=="","language menu")
	_inspect(menu.screen)
	menu.act("interface_language1")
	expect(lang.ui("夜隼")=="夜隼" and menu.buttons.tab_language.accessibility_name=="语言","restore Chinese page")
	menu.act("interface_language2")
	for tab in menu.board.TABS:
		menu.act(tab)
		_inspect(menu.screen)
	for page in ["home","about","pilot","fleet","operations","routes","explore","touch_layout","bay","liveries","workshop","home"]:
		menu.show_page(page)
		await process_frame
		_inspect(menu.screen)
		if page=="operations":
			for i in preload("res://operations/catalog.gd").TITLES.size():
				menu.act("mission"+str(i))
				_inspect(menu.screen)
	profile.touch_layout.controls["boost"]=Vector4(.8,.7,1.1,.65)
	profile.hud_layout=3
	profile.sweep_toggle=false
	var file:="user://layout-test-%d.cfg"%Time.get_ticks_usec()
	expect(profile.save_to(file),"write isolated save")
	profile.restore(file)
	expect(profile.interface_language==2 and lang.voice_locale=="zh" and lang.subtitle_locale=="","language persistence")
	expect(profile.hud_layout==3 and not profile.sweep_toggle and profile.touch_layout.controls.boost.is_equal_approx(Vector4(.8,.7,1.1,.65)),"layout persistence")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	for key in overflow.keys().slice(0,30):print("OVERFLOW ",key," ",overflow[key])
	expect(overflow.is_empty(),"fixed label widths")
	print("LANGUAGE ",passed," passed, ",failed," failed / ",readouts," labels / ",overflow.size()," overflowing")
	# Use the normal menu teardown so the audio thread can retire Ogg playback.
	await menu.shutdown()
	if failed:quit(1)
