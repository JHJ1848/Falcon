extends Node
## The only autoload added to this build. All catalog actions re-check capability
## here; UI state is never used as proof of ownership or of flight progress.
signal changed
signal notice(text:String)
signal lifecycle(id:String,step:String)
const V = preload("res://platform/vault.gd")
const Library = preload("res://platform/registry.gd")
const Delivery = preload("res://platform/downloads.gd")
const CENTER := "res://platform/Center.tscn"
const MENU := "res://menu/Menu.tscn"
const ACADEMY := "res://platform/Academy.tscn"
const FLIGHT_KEYS := ["isolated","steering_mode","operation","dynamic_weather","quick_start","music",
	"free_variant","active","manual","graphics","stage_id","return_page","result","fx_level","muted","assist",
	"credits","survey","runs","recent_settlements","logbook"]
const BADGE_TOKEN:="module:wing:paired-report:1"
var testing:=false
var db:Library
var wire:Delivery
var active:=""
var active_scene:Node
var session:Dictionary={}
var earnings:Dictionary={}
var last_notice:=""
var section:="home"
var focus_id:="wing"
var _bound:=false
var _switching:=false
var _host_fps:=60
var _receipt:=""
var _equipment:="A"
var _trial_clock:=0.
var _ready_ack:=false

func _ready():
	var args:=OS.get_cmdline_user_args()
	var preview:=OS.has_feature("falcon_open_test")
	var lab_build:=OS.has_feature("falcon_lab") or (OS.has_feature("editor") and args.has("--platform-qa"))
	if OS.get_name()!="Windows" or not (preview or lab_build):
		set_process(false)
		return
	testing=args.has("--platform-qa") and DisplayServer.get_name()=="headless"
	db=Library.new(preview)
	if not db.accept(V.signed(V.read_bytes("res://platform/stock.json"))):
		push_error("Built-in catalog failed validation")
		return
	db.accept(V.signed(V.read_bytes(V.CHANNEL)))
	db.collect()
	_redeem_badge()
	wire=Delivery.new()
	add_child(wire)
	wire.refreshed.connect(_refresh)
	wire.message.connect(tell)
	wire.completed.connect(_received)
	if args.has("--update-failed") or FileAccess.file_exists("user://update-failed.txt"):
		db.state.auto=false
		db.state.erase("patch")
		db.state.deferred=db.manifest.get("core",{}).get("version","")
		V.erase("user://update-failed.txt")
		tell("更新失败，已保留可用版本。请重新检查更新。")
		db.save()
	for arg in args:
		if arg.begins_with("--after-update="):
			var token:String=arg.trim_prefix("--after-update=")
			if token.length()==32 and token.is_valid_hex_number(false):_receipt=token
	wire.start(db)
	if db.save_blocked:tell("本地扩展档案版本较新或无法读取，已保留原件。仍可使用基础游戏。")
func menu_ready():
	if _ready_ack:return
	_ready_ack=true
	if not _receipt.is_empty():
		V.put("user://boot-"+_receipt+".ok",db.host_version.to_utf8_buffer())
	if testing and ResourceLoader.exists("res://qa/flow.gd") and not get_node_or_null("/root/LabCheck"):
		var qa:Node=load("res://qa/flow.gd").new()
		qa.name="LabCheck"
		get_tree().root.add_child.call_deferred(qa)
func _process(dt):
	if not db or db.rights.open_test or db.state.trials.is_empty():return
	_trial_clock+=dt
	if _trial_clock<1.:return
	_trial_clock=0.
	for key in db.state.trials:
		if db.rights.remaining(key)==0 and not db.state.cleared.has(key):
			db.state.cleared[key]=true
			if key=="fleet"+db.state.fleet:db.state.fleet="A"
			db.save()
			tell("限时体验已结束，飞行中的机型将在返航后切换")
			changed.emit()
func _refresh():
	changed.emit()
func tell(text:String):
	last_notice=text
	notice.emit(text)
func _received(id:String):
	if id=="core":
		tell("更新已校验，可在版本更新中重启应用")
	else:
		tell(db.modules[id].title+"  ·  安装完成")
		lifecycle.emit(id,"installed")
func can_play(id:String)->bool:
	return not _switching and active=="" and db.available(id)

# Visit prerequisites before their consumers. Repeated visits, disabled installs,
# in-flight downloads and unreleased previews never create extra queue entries.
func _plan_item(id:String,seen:Dictionary,plan:Array):
	if seen.has(id) or not db.modules.has(id):return
	seen[id]=true
	var m:Dictionary=db.modules[id]
	if not db.rights.free_preview(m) or not db.compatible(id):return
	for parent in m.depends:_plan_item(parent,seen,plan)
	if not wire.find_job(id).is_empty():return
	if db.installed(id).is_empty() or db.broken(id) or db.installed(id).version!=db.latest(id).version:
		plan.append(id)

func preview_plan(id:="")->Array:
	var plan:=[]
	var seen:={}
	if not db or not db.rights.open_test:return plan
	if id!="":_plan_item(id,seen,plan)
	else:
		for key in db.modules:_plan_item(key,seen,plan)
	return plan

func plan_bytes(plan:Array)->int:
	var names:=[]
	for key in plan:
		for file in db.latest(key).files:
			if not names.has(file):names.append(file)
	return db.bytes_needed({"files":names})

func download_preview(id:="")->bool:
	if active!="" or _switching or not db.rights.open_test:return false
	if db.save_blocked:
		tell("扩展档案只读，无法安装")
		return false
	var plan:=preview_plan(id)
	if plan.is_empty():return false
	for key in plan:
		if not wire.enqueue(key):return false
	return true

func install(id:String,repair:=false)->bool:
	if active!="" or _switching:return false
	if db.save_blocked:
		tell("扩展档案只读，无法安装")
		return false
	if db.rights.open_test and not repair:return download_preview(id)
	return wire.enqueue(id,repair)
func toggle(id:String,on:bool):
	if active!="" or _switching or not wire.find_job(id).is_empty():return
	if db.toggle(id,on):
		lifecycle.emit(id,"enabled" if on else "disabled")
		tell("已启用" if on else "已停用，进度与文件保留")
		changed.emit()
func uninstall(id:String):
	if active!="" or _switching or not wire.find_job(id).is_empty():return
	if db.uninstall(id):
		lifecycle.emit(id,"uninstalled")
		tell("已卸载，保留进度及授权" if db.state.retired.is_empty() else "已移除，剩余文件将在重启后清理")
		changed.emit()
func verify(id:String):
	if not wire.find_job(id).is_empty() or active!="":return
	tell("文件完整" if db.verify(id) else "有文件缺失或损坏，可选择修复")
	changed.emit()
func equip(model:String)->bool:
	if active!="" or model not in ["A","B","C"]:return false
	if model!="A" and not db.available("fleet"+model):return false
	db.state.fleet=model
	if not db.save():return false
	tell("已选用 "+model+" 型僚机")
	changed.emit()
	return true
func authorize(offer:String,trial:=false):
	if db.rights.open_test:return
	if db.save_blocked:
		tell("档案只读，无法变更授权")
		return
	if not db.rights.offers.has(offer) and (not db.modules.has(offer) or db.modules[offer].license!="dlc" or not db.modules[offer].released):return
	var ok:=db.rights.trial(offer) if trial else db.rights.order(offer)
	if ok and db.save():
		tell("15 分钟试用已开始" if trial else "本地模拟授权成功，未扣费")
	else:tell("无法授予或已使用试用资格")
	changed.emit()
func restore():
	if db.rights.restore() and db.save():tell("已恢复 %d 项本地授权"%db.state.receipts.size())
	else:tell("恢复失败，原有授权未修改")
	changed.emit()
func lab(command:String):
	if db.rights.open_test:return
	# Explicit sandbox only. There is no network store and no real transaction here.
	match command:
		"release":db.state.release_wave=true
		"forget":
			db.state.receipts={}
			db.state.fleet="A"
		"carrier","combat":
			if not db.state.qualifications.has(command):db.state.qualifications[command]="lab"
		"reset":
			for key in ["carrier","combat"]:
				if db.state.qualifications.get(key)=="lab":db.state.qualifications.erase(key)
		"expire":
			for key in db.state.trials:db.state.trials[key]=0
		_:return
	db.save()
	tell("本地测试状态已更新")
	changed.emit()

func _module_save(id:String)->String:
	return V.MODULES+id+"/progress.json"
func module_data(id:String)->Dictionary:
	var path:=_module_save(id)
	var data:=V.read(path)
	if data.is_empty() and FileAccess.file_exists(path):return {}
	var schema:=int(db.modules[id].save_version)
	if data.is_empty():data={"schema":1,"completed":false,"flights":0}
	if int(data.get("schema",0)) not in [1,schema] or not data.get("flights") is float and not data.get("flights") is int:return {}
	if int(data.schema)==1 and schema==2:
		data.schema=2
		data.awards=data.get("awards",{})
	if schema==2 and not data.get("awards") is Dictionary:return {}
	return data
func _begin(id:String)->bool:
	var data:=module_data(id)
	if data.is_empty() or db.save_blocked:return false
	data.flights=int(data.flights)+1
	if not V.save(_module_save(id),data):return false
	db.state.played[id]=true
	db.state.last=id
	if not db.save():return false
	active=id
	lifecycle.emit(id,"initialize")
	return true
func _complete(id:String):
	var d:=module_data(id)
	if not d.is_empty():
		d.completed=true
		V.save(_module_save(id),d)
func rules(owner:Node)->Dictionary:
	if owner!=active_scene or active.is_empty():return {}
	var path:String=db.installed(active).get("config","")
	if path.is_empty():return {}
	return V.parse(V.read_bytes(path))
func record_result(owner:Node,record:Dictionary,completed:bool)->bool:
	# Only the current scene may write its own record. Core currency, receipts
	# and other modules' results are intentionally outside this API.
	if owner!=active_scene or active.is_empty() or _switching or db.save_blocked:return false
	var d:=module_data(active)
	if d.is_empty():return false
	var data:=JSON.stringify(record).to_utf8_buffer()
	if data.size()>65536:return false
	d.record=record.duplicate(true)
	var first:=completed and not bool(d.get("completed",false))
	d.completed=completed or bool(d.get("completed",false))
	if not V.save(_module_save(active),d):return false
	lifecycle.emit(active,"complete" if first else "report")
	return true
func certify():
	if active!="academy":return
	db.state.qualifications.carrier="academy"
	_complete(active)
	db.save()
	lifecycle.emit(active,"complete")
	tell("已获舰载资格  ·  可以驾驶 XF-42")
func report_sortie(proof:int,person:int,carried:int,payment:int,rescue:bool):
	if active not in ["wing","airspace"]:return
	db.refresh_chapter()
	if proof>0:
		db.state.qualifications.combat="recon"
		_complete("wing")
	if person==2:db.state.qualifications.rescue="home"
	if active=="airspace" and payment>0:_complete(active)
	if not rescue and carried>=2 and payment>0 and int(earnings.get("bonus",0))>0:
		var d:=module_data("wing")
		if not d.is_empty() and not d.awards.has("pair"):
			d.awards.pair="pending"
			d.awards.pair_xp=int(earnings.bonus)
			if not V.save(_module_save("wing"),d):tell("任务已完成，纪念章暂时无法保存")
	db.save()
	lifecycle.emit(active,"report")
func _redeem_badge():
	# A crash between updating the host profile and closing the chapter ledger
	# is harmless. The payment token lives in the same atomic save as the XP.
	if _bound or Profile.isolated or db.save_blocked or not db.modules.has("wing"):return
	var d:=module_data("wing")
	if d.is_empty() or str(d.get("awards",{}).get("pair",""))!="pending":return
	var points:=clampi(int(d.awards.get("pair_xp",0)),0,80)
	if points==0:return
	if not Profile.recent_settlements.has(BADGE_TOKEN):
		var original_xp:=Profile.logbook.xp
		var tokens:=Profile.recent_settlements.duplicate()
		Profile.logbook.award(points)
		Profile._remember(BADGE_TOKEN)
		if not Profile.save_to(Profile.SAVE):
			Profile.logbook.xp=original_xp
			Profile.recent_settlements=tokens
			tell("纪念章待领取，存档可写后会自动重试")
			return
		tell("双证据纪念章  ·  飞行经验 +%d"%points)
	d.awards.pair=true
	V.save(_module_save("wing"),d)
func module_pause(paused:bool):
	if active!="":lifecycle.emit(active,"pause" if paused else "resume")
func in_airspace()->bool:
	return active=="airspace"
func wing_models()->String:
	return "res://packs/models/"+_equipment
func enter_session():
	if _bound:return
	_bound=true
	_host_fps=Engine.max_fps
	for key in FLIGHT_KEYS:
		var value:Variant=Profile.get(key)
		session[key]=value
		if value is Array or value is Dictionary:Profile.set(key,value.duplicate(true))
	var snapshot:=ConfigFile.new()
	Profile.logbook.save_to(snapshot)
	Profile.logbook=Profile.Logbook.new()
	Profile.logbook.restore(snapshot,Profile)
	Profile.isolated=true
	Profile.active=0
	Profile.steering_mode=Profile.Steering.KEYBOARD
	Profile.dynamic_weather=false
	Profile.quick_start=false
	Profile.operation=-1
	Profile.free_variant=0
	Profile.music=false
	Profile.apply_audio()
func _restore():
	if not _bound:return
	_bound=false
	for key in FLIGHT_KEYS:Profile.set(key,session[key])
	_redeem_badge()
	session={}
	Engine.max_fps=_host_fps
	Profile.apply_audio()
	RenderQuality.apply_preset()
func _abort(note:String)->bool:
	_switching=false
	active=""
	_restore()
	tell(note)
	changed.emit()
	return false
func launch(id:String)->bool:
	if not can_play(id):return _abort("暂时无法启动，请检查安装、权益和飞行资格") if active=="" and not _switching else false
	if id in ["free","race"]:
		Profile.return_page="explore" if id=="free" else "routes"
		return get_tree().change_scene_to_file(MENU)==OK
	if db.modules[id].kind=="model":return equip(db.modules[id].model)
	_switching=true
	var scene:=ACADEMY
	earnings={}
	_equipment="A"
	if id!="academy":
		if not db.register(id):return _abort(db.last_error)
		var rev:=db.installed(id)
		scene=rev.entry
		if id in ["wing","airspace"]:earnings=V.read(db.installed("wing").config)
		if db.state.fleet in ["B","C"] and db.register("fleet"+db.state.fleet):_equipment=db.state.fleet
	var packed:=ResourceLoader.load(scene,"PackedScene") as PackedScene
	if not packed:return _abort("入口场景不可用，请检查扩展")
	enter_session()
	var instance:=packed.instantiate()
	if instance==null:return _abort("无法初始化任务")
	var script:=instance.get_script() as Script
	if not script or not script.can_instantiate():
		instance.free()
		return _abort("扩展入口无法运行，请检查版本并修复扩展")
	if not _begin(id):
		instance.free()
		return _abort("无法保存本次出航记录")
	focus_id=id
	active_scene=instance
	active_scene.tree_exited.connect(_after.bind(instance),CONNECT_ONE_SHOT)
	lifecycle.emit(id,"start")
	var code:=get_tree().change_scene_to_node(instance)
	_switching=false
	if code!=OK:
		instance.free()
		return _abort("场景切换失败，主游戏可继续使用")
	return true
func detach(node:Node):
	if node==active_scene:_restore()
func _after(node:Node):
	if node!=active_scene:return
	_restore()
	lifecycle.emit(active,"released")
	active_scene=null
	active=""
	_switching=false
	earnings={}
	if is_inside_tree():
		# The contact's post-landing award can be posted on the following frame.
		db.refresh_chapter()
		Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
		get_window().title=ProjectSettings.get_setting("application/config/name")
func leave_module():
	if _switching or active=="":return
	_switching=true
	lifecycle.emit(active,"exit")
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file.call_deferred(CENTER)
func room_for_restart()->bool:
	if not wire.newer():return true
	var root:=DirAccess.open(OS.get_executable_path().get_base_dir())
	if not root:return false
	var available:=root.get_space_left()
	return available==0 or available>int(wire.core().installed)+8388608
func restart_update():
	if not room_for_restart():
		tell("游戏盘可用空间不足，无法暂存完整新版")
		return
	if wire.newer() and not db.digest_ok(wire.core()):
		db.state.erase("patch")
		db.save()
		tell("补丁校验失败，请重新下载")
		changed.emit()
		return
	if not wire.staged() or active!="" or not wire.queue.is_empty():
		tell("请先完成下载队列和更新校验")
		return
	if OS.has_feature("editor"):
		tell("请在 Windows 发行包中应用主程序更新")
		return
	var tool:=OS.get_executable_path().get_base_dir().path_join("FlightService.exe")
	var token:=Crypto.new().generate_random_bytes(16).hex_encode()
	if OS.create_process(tool,PackedStringArray(["apply",str(OS.get_process_id()),token]))<=0:
		tell("无法启动更新器，旧版仍可用")
		return
	wire.shutdown()
	get_tree().quit()
