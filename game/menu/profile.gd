extends Node

# One garage shared by the menu and the actual canyon scene, with independent airframe progress.
const Design=preload("res://fleet/design.gd")
const Depot=preload("res://fleet/depot.gd")
const Avionics = preload("res://systems/avionics.gd")
const Logbook = preload("res://pilot_log/logbook.gd")
const AIRFRAMES = ["res://Nightfalcon.glb", "res://menu/KX27.glb", "res://menu/VX09.glb"]
const SAVE = "user://hangar_v1.cfg"
const CAREER_STAGES := 9
const RELAY_ID := 9
const MEDAL_FINISH := 1
const MEDAL_COLLECT := 2
const MEDAL_TIME := 4
const PAINT_NAMES := ["原厂", "海巡", "赤隼", "极地", "日冕", "青鸢", "锈沙", "夜辉"]
const PAINT_NEED := [0, 3, 9, 18, 27]
const PAINT_RANK := [3, 6, 9]
const SITE_REWARD := 650

var catalog: Array = Design.catalog
var depot=Depot.new()
var credits := 6200
var active := 0
var owned := [true, false, false]
var runs := [0, 0, 0]
var levels: Array = []
var software: Array = []
var assist := true
var logbook := Logbook.new()
var quick_start := false
var advanced := false
var dynamic_weather := true
var operation := -1
signal activity_changed(active:bool)
var interrupted := false
var _suspended := false
var _unfocused := false
var muted := false
var still := false
var manual := true
var isolated := false
var result := 0
var last_part := 0

# stage_id is the route for the current flight; selected survives normal launches.
var stage_id := -1
var selected := 0
var free_variant:=0
var survey:=[0,0,0]
const EXPLORE_PAY:=450
var return_page := ""
var shake := true
var speed_lens := true
var hold_pitch := false
var cockpit_mode := 0
var ghost := true
var music := true
var graphics := 1
var resolution := 2
var fps_cap := 1
var fps_meter := false
# Preserve all three legacy numeric IDs. OFF hides overlay instruments only.
enum HudLayout { COMPACT, IMMERSIVE, FULL, OFF }
const Layout=preload("res://systems/hud_layout.gd")
const InputSource=preload("res://systems/input_source.gd")
var input_source:=InputSource.new()
var hud_size:=1
var hud_opacity:=2
var sweep_toggle:=true
var touch_layout:Dictionary=Layout.DEFAULTS.duplicate(true)
var interface_language:=0
var voice_language:=0
var subtitle_language:=0
var touch_hint:bool:
	get:return input_source.source==InputSource.Kind.TOUCH
var pad_hint:bool:
	get:return input_source.source==InputSource.Kind.PAD
var hud_off:bool:
	get:return hud_layout==HudLayout.OFF
var hud_alpha:float:
	get:return [.6,.8,1.][hud_opacity]
var hud_layout := HudLayout.COMPACT
var vsync := true
var guides := 1
var course_aids := 3
var grade := 1
var sway := true
var fullscreen := false
var invert_y := false
var pad_deadzone := .15
var pad_curve := 1
var pad_look_speed := 1.
var pad_vibration := true
var pad_labels:int:
	get:return input_source.label_style
	set(value):input_source.label_style=value if value>=0 and value<InputSource.LABEL_STYLES.size() else 0
# Stable numeric IDs keep the original mouse feel on existing saves.
enum Steering { DIRECT, KEYBOARD, DRAG }
var steering_mode := Steering.DIRECT
var simulate_focus:=false
var touch_ui := OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--touch-ui")
var music_level := 7
var fx_level := 8
var paint := [0, 0, 0]
var career_records: Array = []
var recent_settlements: Array = []


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	Layout.configure(args)
	if not Layout.preview.is_empty():
		touch_ui=true
		simulate_focus=DisplayServer.get_name()!="headless" and not args.has("--mobile-bench")
		Input.emulate_touch_from_mouse=true
	if touch_ui:get_tree().quit_on_go_back=false
	input_source.init(touch_ui)
	Input.joy_connection_changed.connect(input_source.disconnect_pad.bind(touch_ui))
	isolated = not Layout.preview.is_empty() or args.has("--impact") or args.has("--showcase") or args.has("--hangar-test") or args.has("--verify-flight") or args.has("--test-stand") or args.has("--career-test") or args.has("--career-film") or args.has("--career-sim") or args.has("--career-review") or args.has("take") or args.has("--film") or args.has("--guide") or args.has("--still")
	restore("" if isolated else SAVE)
	apply_audio()


func _notification(what):
	if not is_node_ready() or (isolated and not simulate_focus):return
	_activity(what)


func _activity(what:int):
	# Focus and suspend notifications can be interleaved in either order.
	# Never resume the mixer or controls while the other interruption remains.
	match what:
		NOTIFICATION_APPLICATION_PAUSED:_suspended=true
		NOTIFICATION_APPLICATION_RESUMED:_suspended=false
		NOTIFICATION_APPLICATION_FOCUS_OUT:_unfocused=true
		NOTIFICATION_APPLICATION_FOCUS_IN:_unfocused=false
		_:return
	var stop:=_suspended or _unfocused
	if stop==interrupted:return
	interrupted=stop
	if touch_ui:AudioServer.set_bus_mute(0,muted or stop)
	activity_changed.emit(not stop)


func _input(event:InputEvent):
	if not interrupted:input_source.observe(event)
	elif event is InputEventJoypadButton or event is InputEventJoypadMotion:
		# Stop built-in UI navigation on the unfocused window too.
		get_viewport().set_input_as_handled()

func _empty_record() -> Dictionary:
	return {"mask": 0, "time": 0.0, "score": 0, "runs": 0, "distance": 0.0}


func _normalize_record(value: Variant) -> Dictionary:
	var record := _empty_record()
	if not value is Dictionary:
		return record
	record.mask = _safe_int(value.get("mask", 0)) & 7
	record.time = maxf(_clean_float(value.get("time", 0.0)), 0.0)
	record.score = clampi(_safe_int(value.get("score", 0)), 0, 2147483000)
	record.runs = clampi(_safe_int(value.get("runs", 0)), 0, 2147483000)
	record.distance = maxf(_clean_float(value.get("distance", 0.0)), 0.0)
	return record


func _reset_defaults() -> void:
	credits = 6200
	active = 0
	owned = [true, false, false]
	runs = [0, 0, 0]
	levels.clear()
	depot=Depot.new()
	software.clear()
	assist = true
	logbook = Logbook.new()
	quick_start = false
	advanced = false
	dynamic_weather = true
	operation = -1
	for i in 3:
		levels.append(Design.stock(i))
		software.append(Avionics.DEFAULTS.duplicate())
	muted = false
	still = touch_ui
	manual = true
	result = 0
	last_part = 0
	stage_id = -1
	selected = 0
	free_variant=0
	survey=[0,0,0]
	return_page = ""
	shake = true
	speed_lens = not touch_ui
	hold_pitch = false
	cockpit_mode = 0
	ghost = true
	music = true
	graphics = 0 if touch_ui else 1
	resolution = 0 if touch_ui else 2
	fps_cap = 0 if touch_ui else 1
	fps_meter = false
	hud_layout = HudLayout.COMPACT
	hud_size=1
	hud_opacity=2
	sweep_toggle=true
	touch_layout=Layout.DEFAULTS.duplicate(true)
	interface_language=0
	voice_language=0
	subtitle_language=0
	vsync = true
	guides = 1
	course_aids = 3
	grade = 1
	sway = true
	fullscreen = false
	invert_y = false
	pad_deadzone = .15
	pad_curve = 1
	pad_look_speed = 1.
	pad_vibration = true
	pad_labels = 0
	steering_mode = Steering.DIRECT
	music_level = 7
	fx_level = 8
	paint = [0, 0, 0]
	career_records.clear()
	for i in CAREER_STAGES + 1:
		career_records.append(_empty_record())
	recent_settlements.clear()


# Even a zero-byte file returns OK from ConfigFile.load. Every published
# version stores the balance, so absence of the key signals an incomplete
# write. Never promote such a file over the last valid backup.
func _read_pilot(cfg:ConfigFile,path:String)->bool:
	if not FileAccess.file_exists(path) or cfg.load(path)!=OK:return false
	return cfg.has_section_key("pilot","credits") and _safe_int(cfg.get_value("pilot","credits"),-1)>=0


func restore(path: String) -> void:
	_load_pilot(path)
	apply_language()


# Keep controller decoration out of the translation cache and off plain
# labels such as the X/Y control axes or a grade of A.
func binding_hint(value:String)->String:
	if not pad_hint:return value
	return input_source.legend(L10n.ui(value))

func apply_language() -> void:
	L10n.configure(interface_language, voice_language, subtitle_language)
	if is_inside_tree() and DisplayServer.get_name()!="headless":
		get_window().title=ProjectSettings.get_setting("application/config/name_localized",{}).get(L10n.interface_locale,ProjectSettings.get_setting("application/config/name"))


func _load_pilot(path: String) -> void:
	_reset_defaults()
	if path.is_empty():
		return
	var cfg := ConfigFile.new()
	if not _read_pilot(cfg,path):
		cfg=ConfigFile.new()
		if not _read_pilot(cfg,path+".bak"):
			return
		push_warning("The primary pilot profile could not be read; restored the previous valid copy.")

	credits = clampi(_safe_int(cfg.get_value("pilot", "credits", 6200), 6200), 0, 2147483000)
	muted = _safe_bool(cfg.get_value("pilot", "muted", false), false)
	still = _safe_bool(cfg.get_value("pilot", "still", still), still)
	shake = _safe_bool(cfg.get_value("pilot", "shake", true), true)
	speed_lens = _safe_bool(cfg.get_value("pilot","speed_lens",speed_lens),speed_lens)
	hold_pitch = _safe_bool(cfg.get_value("pilot","hold_pitch",false),false)
	ghost = _safe_bool(cfg.get_value("pilot", "ghost", true), true)
	music = _safe_bool(cfg.get_value("pilot", "music", true), true)
	fullscreen = _safe_bool(cfg.get_value("pilot","fullscreen",false),false)
	sway = _safe_bool(cfg.get_value("pilot","sway",true),true)
	invert_y = _safe_bool(cfg.get_value("pilot","invert_y",false),false)
	# An invalid controller setting should restore a usable baseline, not an extreme.
	var deadzone:=_clean_float(cfg.get_value("pilot","pad_deadzone",pad_deadzone),pad_deadzone)
	var look_speed:=_clean_float(cfg.get_value("pilot","pad_look_speed",pad_look_speed),pad_look_speed)
	var curve:Variant=cfg.get_value("pilot","pad_curve",pad_curve)
	var vibration:Variant=cfg.get_value("pilot","pad_vibration",pad_vibration)
	if deadzone>=.05 and deadzone<=.30:pad_deadzone=deadzone
	if look_speed>=.5 and look_speed<=1.5:pad_look_speed=look_speed
	if curve is int and curve in [0,1,2]:pad_curve=curve
	if vibration is bool:pad_vibration=vibration
	var labels:Variant=cfg.get_value("pilot","pad_labels",0)
	if labels is int:pad_labels=labels
	assist = _safe_bool(cfg.get_value("pilot","assist",true),true)
	cockpit_mode = clampi(_safe_int(cfg.get_value("pilot","cockpit_mode",0),0),0,1)
	quick_start = _safe_bool(cfg.get_value("pilot","quick_start",false),false)
	advanced = _safe_bool(cfg.get_value("pilot","advanced",false),false)
	dynamic_weather = _safe_bool(cfg.get_value("pilot","dynamic_weather",true),true)
	fps_meter = _safe_bool(cfg.get_value("pilot","fps_meter",false),false)
	vsync = _safe_bool(cfg.get_value("pilot","vsync",true),true)
	for name_id in ["steering_mode","graphics","resolution","fps_cap","guides","course_aids","hud_layout","hud_size","hud_opacity","interface_language","voice_language","subtitle_language","grade","music_level","fx_level"]:
		var initial:int=get(name_id)
		var limit:=10 if name_id.ends_with("_level") else (3 if name_id in ["course_aids","hud_layout","subtitle_language"] else 2)
		set(name_id,clampi(_safe_int(cfg.get_value("pilot",name_id,initial),initial),0,limit))
	sweep_toggle=_safe_bool(cfg.get_value("touch","sweep_toggle",true),true)
	touch_layout=Layout.clean(cfg.get_value("touch","layout",{}))
	for i in 3:
		var key: String = catalog[i].id
		owned[i] = i == 0 or _safe_bool(cfg.get_value(key, "owned", false), false)
		runs[i] = clampi(_safe_int(cfg.get_value(key, "runs", 0)), 0, 2147483000)
		var parts: Variant = cfg.get_value(key, "parts", [])
		if parts is Array and parts.size()>=Design.NAMES.size():
			for p in Design.NAMES.size():
				levels[i][p]=clampi(_safe_int(parts[p],1),1,Design.max_level(i))
		var systems=cfg.get_value(key,"systems",{})
		if systems is Dictionary:
			for p in range(Design.NAMES.size(),levels[i].size()):
				levels[i][p]=clampi(_safe_int(systems.get(Design.station(i,p),1),1),1,Design.max_level(i))
		var installed:Variant = cfg.get_value(key,"software",[])
		if installed is Array:
			for n in mini(installed.size(), Avionics.MODULES.size()):
				software[i][n] = clampi(_safe_int(installed[n]), Avionics.DEFAULTS[n], Avionics.MODULES[n].prices.size())
	var saved_active := clampi(_safe_int(cfg.get_value("pilot", "active", 0)), 0, 2)
	if owned[saved_active]:
		active = saved_active

	for i in CAREER_STAGES + 1:
		career_records[i] = _normalize_record(cfg.get_value("career", "record_%d" % i, {}))
	var saved_recent: Variant = cfg.get_value("career", "recent_settlements", [])
	if saved_recent is Array:
		for token in saved_recent:
			if token is String and not token.is_empty():
				recent_settlements.append(token)
		if recent_settlements.size() > 128:
			recent_settlements = recent_settlements.slice(recent_settlements.size() - 128, recent_settlements.size())
	free_variant=clampi(_safe_int(cfg.get_value("pilot","free_variant",0)),0,8)
	var finds=cfg.get_value("pilot","survey",[])
	if finds is Array and finds.size()==3:
		for i in 3:survey[i]=clampi(_safe_int(finds[i]),0,7)
	logbook.restore(cfg,self)
	depot.read(cfg,self)
	var saved_selected := _safe_int(cfg.get_value("pilot", "selected", 0))
	if saved_selected == -1 or unlocked(saved_selected):
		selected = saved_selected
	var saved_paint: Variant = cfg.get_value("pilot", "paint", [0, 0, 0])
	if saved_paint is Array and saved_paint.size() == 3:
		for i in 3:
			var style := clampi(_safe_int(saved_paint[i]), 0, PAINT_NAMES.size() - 1)
			paint[i] = style if livery_open(style) else 0


func visit(region:int,landmark:int)->int:
	if region<0 or region>2 or landmark<0 or landmark>2:return 0
	var bit:=1<<landmark
	if (int(survey[region])&bit)!=0:return 0
	survey[region]=int(survey[region])|bit
	credits=mini(2147483000,credits+EXPLORE_PAY)
	logbook.award(70)
	persist()
	return EXPLORE_PAY


func discover_site(region:int,index:int)->int:
	if region<0 or region>2 or index<0 or index>1 or logbook.discovered(region,index):return 0
	logbook.sites|=1<<(region*2+index)
	credits=mini(2147483000,credits+SITE_REWARD)
	logbook.award(90)
	persist()
	return SITE_REWARD


func _remember(token:String):
	recent_settlements.append(token)
	if recent_settlements.size()>128:recent_settlements.pop_front()


func _no_payment()->Dictionary:
	return {"reward":0,"xp":0,"first":false,"best":false,"won":false,"score":0,"duplicate":true}


func _credit_once(token:String,summary:Dictionary)->Dictionary:
	_remember(token)
	credits=mini(2147483000,credits+summary.reward)
	persist()
	return summary


# Timed encounters can happen mid-flight. Only the final operation or landing
# may close the sortie and add its distance to the aircraft's flight hours.
func event_result(uid:String,region:int,event:int,won:bool,score:int)->Dictionary:
	var token:="event:"+uid.strip_edges()
	if token=="event:" or token in recent_settlements or region<0 or region>2:return _no_payment()
	if event<region*2 or event>=region*2+2:return _no_payment()
	return _credit_once(token,logbook.resolve(event,won,score,true))


func _sortie_open(uid:String)->bool:
	if uid.is_empty() or "sortie:"+uid in recent_settlements:return false
	for id in CAREER_STAGES+1:
		if "id:%d:%s"%[id,uid] in recent_settlements:return false
	return true


func settle_operation(id:int,uid:String,won:bool,score:int,seconds:=0.,distance:=0.,region:=0)->Dictionary:
	uid=uid.strip_edges()
	if id<0 or id>=Logbook.ASSIGNMENTS.size() or region<0 or region>2 or not _sortie_open(uid):
		return _no_payment()
	var summary:=logbook.resolve(id,won,score,false)
	if won:runs[active]=mini(2147483000,runs[active]+1)
	var title:String=["海岸","盆地","雪岭"][region]+"·"+Logbook.ASSIGNMENTS[id]
	logbook.log_flight(active,title,won,_clean_float(seconds),_clean_float(distance),summary.reward,summary.xp)
	return _credit_once("sortie:"+uid,summary)


# Separate challenge economy. No campaign medals, course unlocks or best trails.
func settle_shadow(uid:String,completed:bool,won:bool,tier:int,seconds:float,distance:float,qualifying_time:=0.)->Dictionary:
	uid=uid.strip_edges()
	if not _sortie_open(uid) or tier<0 or tier>3:return _no_payment()
	var valid:=completed and is_finite(seconds) and seconds>=10. and seconds<=180.
	var success:=valid and won
	# Beating an intentionally slow previous lap alone never earns a premium.
	var qualified:=success and is_finite(qualifying_time) and qualifying_time>0. and roundi(seconds*120.)<roundi(qualifying_time*120.)
	var cr:int=([490,690,920,310][tier] if qualified else (110 if valid else 0))
	var points:int=[36,48,60,24][tier] if qualified else (9 if valid else 0)
	logbook.award(points)
	logbook.log_flight(active,"追影归航",success,_clean_float(seconds),_clean_float(distance),cr,points)
	return _credit_once("sortie:"+uid,{"won":success,"reward":cr,"xp":points,"duplicate":false})

func record_landing(uid:String,region:int,distance:float,seconds:float,clean:=false)->Dictionary:
	uid=uid.strip_edges()
	if region<0 or region>2 or _clean_float(distance)<1200. or _clean_float(seconds)<=0. or not _sortie_open(uid):
		return _no_payment()
	var summary:=logbook.return_home(active,region,_clean_float(distance),_clean_float(seconds),clean)
	return _credit_once("sortie:"+uid,summary)


func update_ghost(id:int,seconds:float)->bool:
	if id<0 or id>=CAREER_STAGES or not unlocked(id) or not is_finite(seconds) or seconds<=0.:return false
	var record:Dictionary=career_records[id]
	if record.time<=0. or seconds>=record.time or not (record.mask&MEDAL_FINISH):return false
	record.time=seconds
	persist()
	return true


func low_fx() -> bool:
	return graphics==0 or OS.get_cmdline_user_args().has("--low-fx")


func _volume(group:String,level:int,reference:int):
	var index:=AudioServer.get_bus_index(group)
	if index<0:
		index=AudioServer.bus_count
		AudioServer.add_bus(index)
		AudioServer.set_bus_name(index,group)
		AudioServer.set_bus_send(index,"Master")
	AudioServer.set_bus_mute(index, level==0)
	AudioServer.set_bus_volume_db(index, linear_to_db(pow(maxf(1.,level)/float(reference),1.6)))


func apply_audio() -> void:
	_volume("Effects",fx_level,8)
	_volume("Music",music_level if music else 0,7)
	AudioServer.set_bus_mute(0, muted or (touch_ui and interrupted))


func persist() -> void:
	if not isolated:
		save_to(SAVE)


func save_to(path: String) -> bool:
	if path.is_empty() or (isolated and path == SAVE):
		return false
	var cfg := ConfigFile.new()
	for key in ["credits", "active", "muted", "still", "selected", "shake", "speed_lens", "hold_pitch", "cockpit_mode", "ghost", "music", "paint", "graphics", "resolution", "fps_cap", "fps_meter", "vsync", "guides", "course_aids", "hud_layout", "grade", "sway", "fullscreen", "invert_y", "steering_mode", "music_level", "fx_level", "free_variant", "survey"]:
		cfg.set_value("pilot", key, get(key))
	cfg.set_value("pilot", "assist", assist)
	for key in ["hud_size","hud_opacity","interface_language","voice_language","subtitle_language","pad_deadzone","pad_curve","pad_look_speed","pad_vibration","pad_labels"]:
		cfg.set_value("pilot",key,get(key))
	cfg.set_value("touch","sweep_toggle",sweep_toggle)
	cfg.set_value("touch","layout",Layout.clean(touch_layout))
	for key in ["quick_start","advanced","dynamic_weather"]:
		cfg.set_value("pilot",key,get(key))
	cfg.set_value("pilot", "career_version", 2)
	for i in 3:
		var key: String = catalog[i].id
		cfg.set_value(key, "owned", owned[i])
		cfg.set_value(key, "runs", runs[i])
		cfg.set_value(key, "parts", levels[i].slice(0,Design.NAMES.size()))
		var systems:={}
		for p in range(Design.NAMES.size(),levels[i].size()):
			systems[Design.station(i,p)]=levels[i][p]
		cfg.set_value(key,"systems",systems)
		cfg.set_value(key, "software", software[i])
	depot.write(cfg)
	for i in CAREER_STAGES + 1:
		cfg.set_value("career", "record_%d" % i, career_records[i])
	cfg.set_value("career", "recent_settlements", recent_settlements)
	logbook.save_to(cfg)

	var temp_path := path + ".pending"
	var backup_path := path + ".bak"
	var target_abs := ProjectSettings.globalize_path(path)
	var temp_abs := ProjectSettings.globalize_path(temp_path)
	var backup_abs := ProjectSettings.globalize_path(backup_path)
	DirAccess.make_dir_recursive_absolute(target_abs.get_base_dir())
	if cfg.save(temp_path) != OK:
		push_warning("Unable to stage the pilot profile for writing.")
		return false
	var verify := ConfigFile.new()
	if not _read_pilot(verify,temp_path):
		DirAccess.remove_absolute(temp_abs)
		push_warning("The staged pilot profile did not pass its read-back check.")
		return false

	var rotated_previous := false
	if FileAccess.file_exists(path):
		var previous := ConfigFile.new()
		if _read_pilot(previous,path):
			if FileAccess.file_exists(backup_abs):
				DirAccess.remove_absolute(backup_abs)
			if DirAccess.rename_absolute(target_abs, backup_abs) != OK:
				DirAccess.remove_absolute(temp_abs)
				push_warning("Unable to preserve the previous valid pilot profile.")
				return false
			rotated_previous = true
		else:
			# Preserve the unreadable primary for manual recovery without
			# displacing the last valid backup.
			var broken:=target_abs+".damaged-%d-%d"%[int(Time.get_unix_time_from_system()),Time.get_ticks_usec()]
			if FileAccess.file_exists(broken) or DirAccess.rename_absolute(target_abs,broken)!=OK:
				DirAccess.remove_absolute(temp_abs)
				push_warning("Unable to replace the unreadable pilot profile.")
				return false

	if DirAccess.rename_absolute(temp_abs, target_abs) != OK:
		if rotated_previous and not FileAccess.file_exists(target_abs):
			DirAccess.rename_absolute(backup_abs, target_abs)
		DirAccess.remove_absolute(temp_abs)
		push_warning("Unable to install the new pilot profile; the previous valid copy was retained.")
		return false
	return true


func format_cr(n: int) -> String:
	var digits:=str(n)
	for place in range(digits.length()-3,0,-3):digits=digits.insert(place,",")
	return digits


func row(i: int, p: int) -> Dictionary:
	return catalog[i].parts[p].levels[levels[i][p] - 1]


func value(i: int, p: int) -> int:
	return int(row(i, p).stats[0].current)


func upgrade(i: int, p: int) -> bool:
	if i < 0 or i >= levels.size() or p < 0 or p >= levels[i].size() or levels[i][p]>=Design.max_level(i):
		return false
	var cost := int(row(i, p).cr)
	if not owned[i] or cost <= 0 or credits < cost:
		return false
	credits -= cost
	levels[i][p] += 1
	persist()
	return true


func software_cost(i:int, module:int) -> int:
	if i<0 or i>=software.size() or module<0 or module>=Avionics.MODULES.size():return 0
	var level:int=software[i][module]
	var prices:Array=Avionics.MODULES[module].prices
	return prices[level] if level<prices.size() else 0


func upgrade_software(i:int, module:int) -> bool:
	var price:=software_cost(i,module)
	if price<=0 or credits<price or not owned[i]:return false
	credits-=price
	software[i][module]+=1
	persist()
	return true


func equip_map(station:int,option:int)->bool:
	if not owned[active] or station<0 or station>=Logbook.Tune.STOCK.size() or option<0 or option>2:return false
	if logbook.rank()<Logbook.Tune.required(station,option):return false
	var craft:Dictionary=logbook.fleet[active]
	if craft.maps[station]==option:return true
	var price:=logbook.map_price(active,station,option)
	if credits<price:return false
	credits-=price
	craft.licenses[station]|=1<<option
	craft.maps[station]=option
	persist()
	return true


func equip_style(kind:int,index:int)->bool:
	if not owned[active] or not logbook.can_equip(kind,index):return false
	var craft:Dictionary=logbook.fleet[active]
	var key:String=["flame","panel","serial"][kind]
	if craft[key]!=index:
		craft[key]=index
		persist()
	return true


func available(i: int) -> bool:
	if i < 0 or i >= catalog.size():
		return false
	return owned[i] or (i > 0 and owned[i - 1] and runs[i - 1] >= catalog[i].need and credits >= catalog[i].price)


func select(i: int) -> bool:
	if not available(i):
		return false
	if not owned[i]:
		credits -= int(catalog[i].price)
		owned[i] = true
	active = i
	persist()
	return true


func completed(seconds:=0.,distance:=0.) -> int:
	# Legacy canyon reward path retained for the original Flight scene.
	var score = row(active, [2, 0, 7][active]).stats[0]
	result = 3700 + 1500 * active + roundi(900.0 * score.current / score.max)
	for level in levels[active]:
		result += 55 * (level - 1)
	runs[active] += 1
	credits += result
	logbook.award(100)
	logbook.log_flight(active,"峡谷竞速",true,_clean_float(seconds),_clean_float(distance),result,100)
	persist()
	return result


func unlocked(id: int) -> bool:
	if id == -1 or id == 0:
		return true
	if id >= 1 and id < CAREER_STAGES:
		return (int(career_records[id - 1].mask) & MEDAL_FINISH) != 0
	if id == RELAY_ID:
		for i in CAREER_STAGES:
			if (int(career_records[i].mask) & MEDAL_FINISH) != 0:
				return true
	return false


func choose_stage(id: int) -> bool:
	if id != -1 and not unlocked(id):
		return false
	selected = id
	stage_id = id
	persist()
	return true


func record_for(id: int) -> Dictionary:
	if id < 0 or id > RELAY_ID:
		return _empty_record()
	return career_records[id].duplicate(true)


func stars() -> int:
	var total := 0
	for i in CAREER_STAGES:
		total += _bit_count(int(career_records[i].mask) & 7)
	return total


func livery_open(index: int) -> bool:
	if index < 0 or index >= PAINT_NAMES.size():return false
	if index < PAINT_NEED.size():return stars() >= PAINT_NEED[index]
	return logbook.rank() >= PAINT_RANK[index-PAINT_NEED.size()]


func equip_paint(index: int) -> bool:
	if active < 0 or active >= owned.size() or not owned[active] or not livery_open(index):
		return false
	if paint[active] != index:
		paint[active] = index
		persist()
	return true


func _new_paint_unlock(stars_before: int, stars_after: int) -> int:
	var newest := -1
	for i in PAINT_NEED.size():
		if PAINT_NEED[i] > stars_before and PAINT_NEED[i] <= stars_after:
			newest = i
	return newest


func _bit_count(value: int) -> int:
	var bits := value & 7
	return (bits & 1) + ((bits >> 1) & 1) + ((bits >> 2) & 1)


func _safe_int(value: Variant, fallback: int = 0) -> int:
	match typeof(value):
		TYPE_INT:
			return clampi(value, -2147483000, 2147483000)
		TYPE_BOOL:
			return 1 if value else 0
		TYPE_FLOAT:
			var number: float = value
			if is_nan(number) or is_inf(number):
				return fallback
			return clampi(int(clampf(number, -2147483000.0, 2147483000.0)), -2147483000, 2147483000)
		TYPE_STRING, TYPE_STRING_NAME:
			var text_value := str(value).strip_edges()
			if text_value.is_valid_int():
				return clampi(text_value.to_int(), -2147483000, 2147483000)
			if text_value.is_valid_float():
				return _safe_int(text_value.to_float(), fallback)
	return fallback


func _safe_bool(value: Variant, fallback: bool) -> bool:
	match typeof(value):
		TYPE_BOOL:
			return value
		TYPE_INT:
			return value != 0
		TYPE_FLOAT:
			var number: float = value
			return absf(number) >= 0.5 if not is_nan(number) and not is_inf(number) else fallback
		TYPE_STRING, TYPE_STRING_NAME:
			var text_value := str(value).strip_edges().to_lower()
			if text_value in ["true", "1", "yes", "on"]:
				return true
			if text_value in ["false", "0", "no", "off"]:
				return false
	return fallback


func _clean_float(value: Variant, fallback: float = 0.0) -> float:
	var number: float
	match typeof(value):
		TYPE_INT, TYPE_FLOAT:
			number = float(value)
		TYPE_STRING, TYPE_STRING_NAME:
			var text_value := str(value).strip_edges()
			if not text_value.is_valid_float():
				return fallback
			number = text_value.to_float()
		_:
			return fallback
	if is_nan(number) or is_inf(number):
		return fallback
	return clampf(number, -1000000000.0, 1000000000.0)


func _settlement_token(id: int, stats: Dictionary) -> String:
	var run_id := str(stats.get("run_id", "")).strip_edges()
	if not run_id.is_empty():
		return "id:%d:%s" % [id, run_id]
	# The flight runner should provide run_id. This deterministic fallback also protects
	# against accidental duplicate calls from older callers and review harnesses.
	var signature := [id, active, _safe_bool(stats.get("won", false), false), _safe_int(stats.get("score", 0)), _safe_int(stats.get("chain", 0)), _safe_int(stats.get("collected", 0)), roundi(_clean_float(stats.get("skim", 0.0))), roundi(_clean_float(stats.get("seconds", 0.0)) * 10.0), roundi(_clean_float(stats.get("distance", 0.0))), _safe_int(stats.get("legs", 0)), str(stats.get("reason", ""))]
	return "sig:%d" % hash(signature)


func _settlement_result(stats: Dictionary, mask: int, earned: int, best: bool, reward: int, unlocked_id: int, previous: float, paint_unlock: int = -1) -> Dictionary:
	var output := stats.duplicate(true)
	output["reward"] = reward
	output["mask"] = mask
	output["earned"] = earned
	output["best"] = best
	output["unlocked_id"] = unlocked_id
	output["previous"] = previous
	output["paint_unlock"] = paint_unlock
	output["xp"] = 0
	return output


func partial_credits(id:int, distance:float, length:float, points:int) -> int:
	if distance<maxf(500.,length*.12):return 0
	return roundi(float(850+id*80)*clampf(distance/maxf(length,1.),0.,.8))+mini(300,points/80)

func settle(stage: Dictionary, stats: Dictionary) -> Dictionary:
	var id := _safe_int(stage.get("id", -1), -1)
	if id < 0 or id > RELAY_ID or not unlocked(id):
		return _settlement_result(stats, 0, 0, false, 0, -1, 0.0)

	var relay := id == RELAY_ID or _safe_bool(stage.get("relay", false), false)
	var won := _safe_bool(stats.get("won", false), false)
	var clean := not _safe_bool(stats.get("recovered",false),false)
	var score := clampi(_safe_int(stats.get("score", 0)), 0, 2147483000)
	var chain := clampi(_safe_int(stats.get("chain", 0)), 0, 1000000)
	var collected := clampi(_safe_int(stats.get("collected", 0)), 0, 1000000)
	var skim := maxf(_clean_float(stats.get("skim", 0.0)), 0.0)
	var seconds := maxf(_clean_float(stats.get("seconds", 0.0)), 0.0)
	var distance := maxf(_clean_float(stats.get("distance", 0.0)), 0.0)
	var legs := clampi(_safe_int(stats.get("legs", 0)), 0, 100)
	var stage_length := maxf(_clean_float(stage.get("length", 4000.0)), 1.0)
	var completed_legs := legs if relay else (1 if won else 0)
	if relay and won and completed_legs == 0:
		completed_legs = 1
	var previous_record := record_for(id)
	var previous := float(previous_record.distance) if relay else float(previous_record.time)
	var next_was_unlocked := id + 1 < CAREER_STAGES and unlocked(id + 1)
	var relay_was_unlocked := unlocked(RELAY_ID)
	var run_mask := 0
	if won and not relay:
		run_mask |= MEDAL_FINISH
		var quota := maxi(1, _safe_int(stage.get("quota", 1), 1))
		if collected >= quota:
			run_mask |= MEDAL_COLLECT
		var par := maxf(_clean_float(stage.get("par", 0.0)), 0.0)
		if clean and par > 0.0 and seconds > 0.0 and seconds <= par:
			run_mask |= MEDAL_TIME

	var minimum_progress := maxf(500.0, stage_length * 0.12)
	var meaningful := won or completed_legs > 0 or distance >= minimum_progress
	if not meaningful:
		result = 0
		return _settlement_result(stats, run_mask, 0, false, 0, -1, previous)

	var token := _settlement_token(id, stats)
	if recent_settlements.has(token) or "sortie:"+str(stats.get("run_id","")).strip_edges() in recent_settlements:
		return _settlement_result(stats, run_mask, 0, false, 0, -1, previous)

	var record: Dictionary = career_records[id]
	var old_mask := int(record.mask) & 7
	var earned := run_mask & ~old_mask
	var stars_before := stars()
	var best := false
	if relay:
		best = distance > float(record.distance)
	else:
		if clean and won and seconds > 0.0 and (float(record.time) <= 0.0 or seconds < float(record.time)):
			best = true
			record.time = seconds
			record.mask = old_mask | run_mask
	if won and not relay:
		record.mask = old_mask | run_mask
	if relay:
		record.distance = maxf(float(record.distance), distance)
	else:
		record.distance = maxf(float(record.distance), stage_length if won else distance)
	record.score = maxi(int(record.score), score)
	record.runs = mini(2147483000, int(record.runs) + 1)
	career_records[id] = record
	var paint_unlock := _new_paint_unlock(stars_before, stars())

	var reward := 0
	if relay:
		if completed_legs > 0:
			reward = 1050 + completed_legs * 850 + mini(4200, roundi(distance * 0.08)) + mini(650, score / 40)
		else:
			reward = roundi(1550.0 * clampf(distance / maxf(stage_length, 1.0), 0.0, 0.75))
			reward = mini(reward, 8000)
	else:
		var base := 1850 + id * 140
		if won:
			reward = base + 250 + mini(450, collected * 35) + mini(1000, score / 20) + _bit_count(earned) * 350
		else:
			reward = partial_credits(id, distance, stage_length, score)
	if won:
		var extra:int=clampi(_safe_int(stats.get("dives",0)),0,6 if relay else 3)*180
		stats["dive_reward"]=mini(extra,maxi(0,9000-reward))
		reward+=extra
	if relay and won and completed_legs>0 and stats.get("relay_summary") is Dictionary:
		var bonus:=clampi(_safe_int(stats.relay_summary.get("bonus_pct",0)),0,20)
		stats["relay_credit"]=mini(maxi(0,9000-reward),roundi(reward*bonus*.01))
		reward+=stats.relay_credit
	reward = clampi(reward, 0, 9000)
	credits = mini(2147483000, credits + reward)
	var flown:=active
	if relay and stats.get("relay_summary") is Dictionary:
		var telemetry:Dictionary=stats.relay_summary
		var banked:=mini(legs,completed_legs)
		var earned_m:=minf(distance,maxf(0.,_clean_float(telemetry.get("banked_m",0.))))
		var prizes:Dictionary=depot.earn(banked,earned_m,clampi(_safe_int(telemetry.get("elite",0)),0,banked))
		telemetry.merge(prizes,true)
		var by_frame=telemetry.get("by_frame",[])
		if by_frame is Array and by_frame.size()==runs.size():
			for frame in runs.size():
				if not owned[frame]:continue
				var n:=clampi(_safe_int(by_frame[frame]),0,completed_legs)
				runs[frame]=mini(2147483000,runs[frame]+n)
				completed_legs-=n
			var used:=clampi(_safe_int(telemetry.get("airframe",active)),0,runs.size()-1)
			if owned[used]:flown=used
	if active>=0 and active<runs.size():
		runs[active]=mini(2147483000,runs[active]+completed_legs)

	var unlocked_id := -1
	if won and not relay:
		if id + 1 < CAREER_STAGES and not next_was_unlocked:
			unlocked_id = id + 1
			selected = unlocked_id
		elif id == CAREER_STAGES - 1 and not relay_was_unlocked:
			unlocked_id = RELAY_ID
	_remember(token)
	result = reward if won else 0
	var gain := legs*100 if relay else (115+_bit_count(earned)*35 if won else 0)
	logbook.award(gain)
	logbook.log_flight(flown,"接力" if relay else "航线 %02d"%(id+1),won,seconds,distance,reward,gain)
	persist()
	var summary := _settlement_result(stats, run_mask, earned, best, reward, unlocked_id, previous, paint_unlock)
	summary["xp"] = gain
	return summary


func configure(pilot,frame:=-1) -> void:
	var i := clampi(active if frame<0 else frame,0,catalog.size()-1)
	var engine = pilot.engine
	# Preserve the calibrated dry cruise for auto guidance. Reheat uses the equipped engine.
	# Reset from the untouched factory spec so reconfiguring a pilot cannot
	# compound the wet/dry fuel multipliers or retain an old calibration.
	engine.data = engine.SPEC.data.duplicate(true)
	engine.data.wet_kN = value(i, 0) * 0.5
	engine.spool_gain = 1.0 + 0.03 * (levels[i][0] - 1)
	engine.data.tsfc_wet *= 1.0 - 0.02 * (levels[i][0] - 1)
	engine.data.tsfc_dry *= 1.0 - 0.02 * (levels[i][0] - 1)
	var kit:Dictionary=depot.stats(i,levels[i])
	engine.fuel_kg=kit.fuel*.5
	if "kit" in pilot:pilot.kit=kit
	pilot.frame_id = i
	if "computer" in pilot:pilot.computer.configure(assist,software[i],pilot.skills)
	if "hold_pitch" in pilot:pilot.hold_pitch=hold_pitch
	logbook.configure(pilot,i)
	pilot.roll_gain = (1.0 + 0.025 * (levels[i][2] - 1)) * logbook.roll_factor(i)
	pilot.load_limit = 6.92 + 0.08 * (levels[i][3] - 1)
	pilot.drag_factor = 1.0 - 0.02 * (levels[i][7] - 1)
	pilot.stability = 1.0 + 0.04 * (levels[i][1] - 1)
	pilot.warning_range = 35.0 * (levels[i][4] - 1) + 18.0 * (levels[i][5] - 1)
