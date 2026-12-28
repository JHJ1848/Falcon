extends "res://menu/hub.gd"
## The existing hangar stays the entry scene; new actions use the host's own key,
## glyphs, prefetch drain, audio and focus traversal.
var _channel:Button
var _update_label:Label
var _retry:Button

func _ready():
	super._ready()
	if not Wings.wire:return
	Wings.changed.connect(_badges)
	Wings.menu_ready.call_deferred()

func home():
	super.home()
	if not Wings.wire:return
	var library=key_button(screen,"extensions",763,603,156,56,"扩展中心","wings",false,17,"内置玩法与内容管理",8)
	library.focus_neighbor_top=library.get_path_to(buttons.pilot)
	_channel=key_button(screen,"channel",998,94,224,44,"","",false,16,"查看下载、版本和更新日志",8)
	_update_label=label(_channel,4,0,212,44,"",16,AMBER,bold,HORIZONTAL_ALIGNMENT_RIGHT)
	_channel.focus_neighbor_bottom=_channel.get_path_to(library)
	if Wings.db.host_version!="1.0.0":
		_retry=key_button(screen,"resume_module",934,603,168,56,"继续出航","play",false,17,"上次游玩的扩展任务",8)
	_badges()

func _badges():
	if page!="home" or not is_instance_valid(_channel):return
	var w=Wings.wire
	var task=w.find_job("core")
	var headline:=""
	if not w.queue.is_empty():headline="下载管理    ·    %d 项"%w.queue.size()
	elif w.staged():headline="更新就绪    ·    重启应用"
	elif w.newer() and Wings.db.state.deferred!=w.core().version:
		headline="新版本  %s    /    %s"%[w.core().version,Wings.V.bytes(int(w.core().size))]
	if Wings.last_notice.begins_with("更新失败"):headline="未完成更新  ·  查看详情"
	_update_label.text=headline
	_channel.visible=not headline.is_empty() and not more_panel.visible
	if is_instance_valid(_retry):
		var id:String=Wings.db.state.last
		_retry.visible=Wings.db.modules.has(id) and Wings.db.modules[id].kind=="mission" and Wings.can_play(id)

func _set_more(open:bool,focus:="bench"):
	super._set_more(open,focus)
	_badges()
	if is_instance_valid(_channel) and open:_channel.hide()

func act(id:String):
	if id not in ["extensions","channel","resume_module"]:
		super.act(id)
		return
	if changing:return
	changing=true
	menu_audio.command("home","operations")
	film.stop()
	Wings.section="downloads" if id=="channel" and not Wings.wire.queue.is_empty() else ("update" if id=="channel" else "home")
	if id=="resume_module":
		await prefetch.drain()
		if not Wings.launch(Wings.db.state.last):
			changing=false
			playback()
	else:open_scene.call_deferred(Wings.CENTER)
