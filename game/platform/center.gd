extends Control
const S = preload("res://platform/skin.gd")
const Viewer = preload("res://platform/viewer.gd")
const Management = preload("res://platform/management.gd")
const V = preload("res://platform/vault.gd")
const NAV := [
	["home","推荐内容","wings"],["modes","玩法扩展","target"],["fleet","战机机库","jet"],
	["campaigns","战役中心","route"],["maps","地图扩展","orbit"],["library","我的内容","hangar"],
	["downloads","下载管理","cell"],["update","版本更新","cycle"]]
const LABEL := {"ready":"可以使用","update":"可更新","future":"制作计划","purchase":"未拥有","corrupt":"待修复",
	"download":"未安装","locked":"等待资格","disabled":"已停用","dependency":"需要前置","incompatible":"需要新版"}
const PRIMARY := {"ready":"开始体验","update":"开始体验","future":"尚未开放","purchase":"查看授权","corrupt":"检查并修复",
	"download":"立即下载","locked":"查看解锁路径","disabled":"启用扩展","dependency":"查看前置内容","incompatible":"更新主游戏"}
const TEST_SUMMARIES := {
	"wing":"夜隼 07 号独自返舰，座舱空无一人。\n飞往海燕平台拍照。带着照片返航，还是继续追查第二个信号？",
	"airspace":"重返海燕平台，追查第二个信号。留意侧后方的伴飞者，你可以回应、脱离，或接受挑战。",
	"crew":"在前后席之间切换，指挥青梭寻找救生艇，再让赤翼护送救援机。全队安全返舰可获协同徽章。",
	"academy":"从潮汐海岸起飞，爬升至 25 米并保持平稳飞行 5 秒。测试期间也可直接体验舰载任务。"
}
const CUES := {"hover":preload("res://sounds/Hover.wav"),"press":preload("res://sounds/hangar/Contact.wav"),
	"confirm":preload("res://sounds/hangar/Stage.wav"),"done":preload("res://sounds/hangar/Delivery.wav")}
var ui:=S.new()
var admin:=Management.new()
var db
var wire
var frame:Control
var content:Control
var popup:Control
var focus_before:=""
var toast:Panel
var toast_text:Label
var toast_until:=0
var sidebar:Panel
var section:String
var item:String
var modal:=""
var media:="cover"
var second:=false
var films:VideoStreamPlayer
var preview:Control
var items:Array=[]
var busy:=false
var page:=0
var _repaint:=false
var _tone_clock:=0
var _progress:Dictionary={}
var _last_width:=0.
var _trial:String=""
var _seconds:=0.

func _ready():
	db=Wings.db
	wire=Wings.wire
	admin.mount(self)
	ui.sound=sound
	section=Wings.section
	item=Wings.focus_id
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	get_window().title="夜隼   /   扩展中心"
	get_tree().auto_accept_quit=true
	Engine.max_fps=mini(60,RenderQuality.frame_limit())
	ui.rule(self,0,0,8192,4320,S.BASE)
	frame=Control.new()
	add_child(frame)
	frame.size=Vector2(1280,720)
	frame.mouse_filter=MOUSE_FILTER_IGNORE
	resized.connect(_fit)
	_fit()
	ui.photo(frame,"ocean",0,0,1280,720,Color(.13,.19,.23,.74))
	ui.gradient(frame,0,0,1280,720,Color("03132494"),Color("031321f8"))
	content=ui.place(frame,Control.new(),0,0,1280,720)
	toast=ui.pane(frame,316,652,654,48,Color("102f3dfc"),10,Color("93eed580"),9)
	toast_text=ui.text(toast,10,0,634,48,"",16,S.MINT,true,HORIZONTAL_ALIGNMENT_CENTER)
	toast.hide()
	Wings.changed.connect(schedule)
	Wings.notice.connect(_notice)
	wire.progress.connect(_on_progress)
	wire.completed.connect(_chime)
	paint()
	if Wings.last_notice!="":_notice(Wings.last_notice)
	if not Profile.still:
		frame.modulate.a=.0
		create_tween().tween_property(frame,"modulate:a",1.,.17)
func _fit():
	var scale_to:=minf(size.x/1280.,size.y/720.)
	frame.scale=Vector2.ONE*scale_to
	frame.position=(size-frame.size*scale_to)*.5
func sound(key:String):
	if Profile.muted or Profile.fx_level==0:return
	if key=="hover" and Time.get_ticks_msec()<_tone_clock:return
	_tone_clock=Time.get_ticks_msec()+85
	var p:=AudioStreamPlayer.new()
	p.bus=&"Effects"
	p.stream=CUES[key]
	p.volume_db=-22. if key=="hover" else (-19. if key=="press" else -13.)
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
func _chime(_id):sound("done")
func _notice(s:String):
	if s=="":return
	toast_text.text=s
	toast_until=Time.get_ticks_msec()+2900
	toast.show()
	toast.modulate.a=1.
	Wings.last_notice=""
func _process(dt):
	if toast.visible:
		toast.modulate.a=clampf((toast_until-Time.get_ticks_msec())/250.,0.,1.)
		if toast.modulate.a<=0.:toast.hide()
	if _trial!="" and ui.controls.has("trial_clock"):
		_seconds+=dt
		if _seconds>1.:
			_seconds=0.
			var left:int=db.rights.remaining(_trial)
			ui.controls.trial_clock.text="试用  %02d:%02d"%[left/60,left%60]
func _on_progress(id:String,done:int,total:int):
	if _progress.has(id):
		var p:Array=_progress[id]
		p[0].value=float(done)/maxi(1,total)
		p[1].text="%s   /   %s    ·    %d%%"%[V.bytes(done),V.bytes(total),roundi(100.*p[0].value)]
func meter(p:Node,id:String,x,y,w):
	var j:Dictionary=wire.find_job(id)
	var q:Vector2i=wire.counts(j)
	var total:=int(j.get("total",q.y))
	var done:=int(j.get("done",q.x))
	var l:=ui.text(p,x,y,w,26,"",15,S.SKY)
	var bar:=ui.bar(p,x,y+30,w,5,0.)
	_progress[id]=[bar,l]
	_on_progress(id,done,total)
func _input(e):
	if busy:
		get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_ESCAPE:
				get_viewport().set_input_as_handled()
				back()
			KEY_PAGEUP,KEY_PAGEDOWN:
				if modal=="" and items.size()>1:
					swap(items[posmod(items.find(item)+(1 if e.keycode==KEY_PAGEDOWN else -1),items.size())])
					get_viewport().set_input_as_handled()
	if e is InputEventJoypadButton and e.pressed and e.button_index==JOY_BUTTON_B:
		get_viewport().set_input_as_handled()
		back()
func back():
	if not modal.is_empty():dialog("")
	elif media!="cover":set_media("cover")
	else:
		busy=true
		Wings.section="home"
		Wings.focus_id="wing"
		Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
		get_tree().change_scene_to_file.call_deferred(Wings.MENU)
func schedule():
	if _repaint or busy:return
	_repaint=true
	paint.call_deferred()
func _focus_key()->String:
	var b:=get_viewport().gui_get_focus_owner()
	if not b:return ""
	return str(b.name).trim_prefix("Action_")
func paint():
	if busy or not is_inside_tree():return
	_repaint=false
	var was:=_focus_key()
	if is_instance_valid(films):films.stop()
	films=null
	preview=null
	ui.controls.clear()
	_progress.clear()
	_trial=""
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()
	items.clear()
	ui.button(content,"back",36,30,46,46,"",back,"normal","back").accessibility_name="返回主菜单"
	ui.text(content,103,24,201,56,"扩展中心",29,S.INK,true)
	ui.rule(content,259,42,1,23,Color("a5ccda45"))
	if db.rights.open_test:
		ui.text(content,280,31,274,44,"开放测试    /    全部扩展免费",16,S.MINT,true)
		var plan:=Wings.preview_plan()
		if not plan.is_empty():
			var title:="全部下载    "+V.bytes(Wings.plan_bytes(plan))
			ui.button(content,"get_all",565,30,225,46,title,_download_all,"primary","",16,wire.checking or db.save_blocked)
		elif wire.queue.is_empty():
			ui.text(content,565,31,225,44,"扩展已全部安装",16,S.SKY,false,HORIZONTAL_ALIGNMENT_CENTER)
	else:ui.text(content,280,31,402,44,"夜隼    /    F A L C O N    ·    "+db.host_version,15,S.MUTED)
	var label:String="检查更新中" if wire.checking else ("本地资源已连接" if wire.online else "离线模式")
	ui.text(content,798,31,232,44,label,16,S.SKY if wire.online else S.GOLD,false,HORIZONTAL_ALIGNMENT_RIGHT)
	ui.rule(content,1048,50,6,6,S.MINT if wire.online else S.GOLD)
	ui.button(content,"pilot",1072,30,167,46,"飞行员   Lv.%02d"%Profile.logbook.rank(),open_pilot,"normal","medal")
	ui.rule(content,36,96,1204)
	for i in NAV.size():
		var id:String=NAV[i][0]
		var y:=122+58*i+(17 if i>=5 else 0)
		var b:=ui.button(content,id,33,y,178,50,NAV[i][1],select.bind(id),"active" if section==id else "nav",NAV[i][2],17)
		if id==section:ui.rule(b,0,14,3,22,S.MINT)
		if id=="downloads" and wire.queue.size()>0:ui.text(b,137,0,32,50,str(wire.queue.size()),15,S.GOLD,true,HORIZONTAL_ALIGNMENT_CENTER)
		if id=="update" and wire.newer():ui.rule(b,149,22,6,6,S.GOLD)
	ui.rule(content,44,418,146)
	if db.rights.open_test:
		ui.text(content,38,625,172,46,"仅限本测试版本",15,S.MUTED)
	else:ui.button(content,"lab",33,625,175,46,"本地测试",dialog.bind("lab"),"nav","tune",15)
	ui.rule(content,226,122,1,555)
	match section:
		"update":admin.version()
		"downloads":admin.queue_page()
		_:
			items=_catalog()
			if item not in items and not items.is_empty():item=items.front()
			if not items.is_empty():
				_detail()
				_strip()
			else:admin.empty("还没有内容","前往推荐内容查看可体验的扩展。")
	if modal!="":
		for key in ui.controls:
			if ui.controls[key] is Button:ui.controls[key].focus_mode=Control.FOCUS_NONE
		admin.show_modal(modal)
	var fallback:="primary" if modal=="" else "dismiss"
	if modal=="" and focus_before!="":
		was=focus_before
		focus_before=""
	var focus:String=was if ui.controls.has(was) and ui.controls[was] is Button and ui.controls[was].focus_mode!=FOCUS_NONE and not ui.controls[was].disabled else fallback
	if ui.controls.has(focus) and not ui.controls[focus].disabled:ui.controls[focus].grab_focus()
	elif ui.controls.has(section) and modal.is_empty():ui.controls[section].grab_focus()
func _download_all():
	if Wings.download_preview():select("downloads")
func _catalog()->Array:
	var a:Array=[]
	if section=="home":
		if db.rights.open_test:
			for key in ["wing","airspace","crew","fleetB","fleetC"]:
				if db.modules.has(key):a.append(key)
			return a
		for key in ["wing","academy","airspace","fleetB"]:
			if db.modules.has(key):a.append(key)
		return a
	for id in db.modules:
		var m:Dictionary=db.modules[id]
		if section=="library":
			if m.kind!="base" and m.released and (db.state.installed.has(id) or db.rights.can_use(m)):a.append(id)
		elif m.group==section or (id=="wing" and section=="modes"):a.append(id)
	return a
func select(id:String):
	page=0
	section=id
	Wings.section=section
	var options:=_catalog()
	if not options.is_empty():item=options.front()
	modal=""
	media="cover"
	second=false
	schedule()
func swap(id:String):
	item=id
	Wings.focus_id=id
	second=false
	media="cover"
	schedule()
func dialog(which:String):
	if modal=="":focus_before=_focus_key()
	modal=which
	schedule()
func open_pilot():
	Profile.return_page="pilot"
	back_to_hub()
func back_to_hub():
	busy=true
	get_tree().change_scene_to_file.call_deferred(Wings.MENU)
func set_media(which:String):
	media="cover" if media==which else which
	_refresh_media()
func _end_reel(source):
	if is_instance_valid(source) and films==source and media=="film":set_media("cover")
func _swap_pair():
	second=not second
	_refresh_media()

func _refresh_media():
	var m:Dictionary=db.modules[item]
	var x:=258
	var y:=124
	var w:=583
	var h:=328
	if is_instance_valid(films):films.stop()
	films=null
	if is_instance_valid(preview):
		for child in preview.get_children():
			preview.remove_child(child)
			child.queue_free()
	else:preview=ui.place(content,Control.new(),x,y,w,h+65)
	var matte:=ui.pane(preview,0,0,w,h,S.DEEP,14,Color.TRANSPARENT,12)
	matte.clip_children=CanvasItem.CLIP_CHILDREN_ONLY
	ui.photo(matte,m.cover,0,0,w,h)
	if media=="model":
		var turntable:=Viewer.new()
		ui.place(matte,turntable,0,0,w,h)
		turntable.build(m.model,second)
		ui.gradient(matte,0,h-60,w,60,Color.TRANSPARENT,Color("051420c7"))
		ui.text(matte,19,h-44,415,37,"拖动旋转    /    滚轮缩放",15,S.INK)
		if m.model in ["B","C"]:
			ui.button(matte,"pair",w-145,h-58,128,44,"查看青梭" if second else "查看赤翼",_swap_pair,"over")
	elif media=="film":
		var reel:="wings" if m.kind=="model" else ("contact" if item=="airspace" else "sortie")
		films=VideoStreamPlayer.new()
		films.expand=true
		films.stream=load("res://platform/media/"+reel+".ogv")
		ui.place(matte,films,0,0,w,h)
		films.finished.connect(_end_reel.bind(films),CONNECT_DEFERRED)
		films.play()
		ui.text(matte,16,9,w-32,27,"游戏画面选辑",14,S.INK)
	else:
		ui.gradient(matte,0,h-97,w,97,Color.TRANSPARENT,Color("051523bf"))
		var slug:String="XF-42    /    凌鸢" if m.model=="xf42" else ("飞行学院" if m.model=="base" else "联队装备    /    "+m.model)
		if not m.released:slug="现有环境示意"
		ui.text(matte,22,h-51,w-44,38,slug,16,S.INK,true)
	ui.button(preview,"model",0,h+16,165,46,"返回封面" if media=="model" else "三维预览",set_media.bind("model"),"active" if media=="model" else "normal","orbit")
	if m.kind!="base" and m.released:
		ui.button(preview,"film",177,h+16,168,46,"停止播放" if media=="film" else "画面选辑",set_media.bind("film"),"active" if media=="film" else "normal","pause" if media=="film" else "play")
	if item in ["wing","airspace"]:
		var history:Dictionary=db.chapter
		var txt:String="" if history.proof==0 else ["","已带回照片","已带回双证据"][history.proof]
		if history.pilot>0:txt="护航中" if history.pilot==1 else "林澈已归队"
		ui.text(preview,349,h+16,231,46,txt,15,S.MINT if history.proof>0 else S.MUTED,false,HORIZONTAL_ALIGNMENT_RIGHT)
func _detail():
	var m:Dictionary=db.modules[item]
	_refresh_media()
	var state:String=db.status(item)
	var job:Dictionary=wire.find_job(item)
	var installed:Dictionary=db.installed(item)
	var rev:Dictionary=db.latest(item)
	var x:=873
	var w:=366
	ui.text(content,x,118,w,29,m.tagline,16,S.SKY,true)
	ui.text(content,x-2,148,w,55,m.title,34,S.INK,true)
	var summary:String=TEST_SUMMARIES.get(item,m.summary) if db.rights.open_test else m.summary
	ui.text(content,x,210,w,105,summary,17,S.MUTED,false,HORIZONTAL_ALIGNMENT_LEFT,true)
	ui.rule(content,x,318,w)
	if m.released and m.kind!="base":
		var st:="未安装" if installed.is_empty() else ("已安装" if db.enabled(item) else "已停用")
		if state=="corrupt":st="待修复"
		var rights:String="免费" if m.license=="free" else ("已拥有" if db.rights.owns(m) else "未拥有")
		if db.rights.free_preview(m):rights="测试期免费"
		var ok:bool=db.qualification(m.gate)
		ui.text(content,x,328,120,26,st,16,S.MINT if st=="已安装" else S.MUTED)
		var r:=ui.text(content,x+123,328,114,26,rights,16,S.SKY)
		if not db.rights.open_test and not db.rights.owns(m) and db.rights.remaining(item)>0:
			_trial=item
			ui.controls.trial_clock=r
			r.text="限时体验"
		var access:String="免考核" if db.rights.free_preview(m) else ("资格已满足" if ok else "进度未解锁")
		ui.text(content,x+235,328,130,26,access,16,S.MINT if ok else S.GOLD,false,HORIZONTAL_ALIGNMENT_RIGHT)
		if job.is_empty():
			var line:String=db.gate_text(item) if not ok else m.reward
			if state=="ready" and m.kind=="mission":
				var run:Dictionary=Wings.module_data(item)
				if run.get("record") is Dictionary and run.record.has("best"):
					line="个人最佳    %d 分    /    %s"%[int(run.record.best),"已获徽章" if run.completed else "继续训练"]
			if state=="dependency":line="需要先启用「"+db.modules[db.dependency(item)].title+"」"
			if state=="download" and Wings.preview_plan(item).size()>1:line="将同时下载前置扩展「"+db.modules[m.depends[0]].title+"」"
			if state=="purchase":line="本地体验授权   ·   不涉及真实支付"
			if state=="update":line="有新版本 "+rev.version+"    ·    可在管理中更新"
			ui.text(content,x,360,w,57,line,15,S.MUTED,false,HORIZONTAL_ALIGNMENT_LEFT,true)
		else:meter(content,item,x,365,w)
	else:
		ui.text(content,x,327,w,35,m.price,16,S.SKY)
		ui.text(content,x,365,w,58,m.reward if m.released else "未发布，仅供预览",16,S.MUTED)
	var action:String=PRIMARY.get(state,"查看详情")
	if not job.is_empty():action=admin.job_action(job)
	elif state=="download" or state=="corrupt":
		var cost:int=db.bytes_needed(rev if state=="download" else installed)
		if state=="download" and db.rights.open_test:cost=Wings.plan_bytes(Wings.preview_plan(item))
		action+="    "+V.bytes(cost)
	elif m.kind=="model" and state=="ready":action="已选用" if db.state.fleet==m.model else "选用 "+m.model+" 型"
	elif item=="academy":action="复训" if db.state.qualifications.has("carrier") else "开始考核"
	elif item=="wing" and db.available(item) and db.chapter.proof>0:action="继续出航"
	var disabled:bool=(not m.released or job.get("status","")=="verifying" or action=="已选用")
	ui.button(content,"primary",x,429,251,53,action,primary,"primary","",17,disabled)
	ui.button(content,"manage",x+263,429,103,53,"详情" if m.kind=="base" or installed.is_empty() else "管理",dialog.bind("manage"))
	var footnote:String="扩展版本" if db.rights.free_preview(m) else db.rights.price(m)
	if not rev.is_empty():footnote+="     /     "+(rev.version if installed.is_empty() else installed.version)+"     /     "+V.bytes(db.unpack_size(rev))
	ui.text(content,x,487,w,29,footnote,14,S.MUTED)
func _strip():
	var index:=maxi(0,items.find(item))
	var compact:=items.size()==5
	var offset:int=0 if compact else (index/4)*4
	ui.rule(content,258,539,981)
	var title:String="精选内容"
	for tab in NAV:
		if tab[0]==section:title=tab[1]
	ui.text(content,258,551,458,37,title+"    /    %02d"%items.size(),17,S.INK,true)
	if items.size()>1:
		ui.button(content,"prev",1130,546,47,44,"",swap.bind(items[posmod(index-1,items.size())]),"nav","back").accessibility_name="上一项"
		ui.button(content,"next",1189,546,47,44,"",swap.bind(items[(index+1)%items.size()]),"nav","arrow").accessibility_name="下一项"
	for i in range(offset,mini(items.size(),offset+(5 if compact else 4))):
		var id:String=items[i]
		var m:Dictionary=db.modules[id]
		var chosen:=id==item
		var span:=198 if compact else 248
		var b:=ui.button(content,"tile_"+id,258+(i-offset)*span,600,span-11,76,"",swap.bind(id),"active" if chosen else "normal")
		b.accessibility_name=m.title
		var tw:=57 if compact else 72
		var thumb:=ui.pane(b,9,10,tw,56,S.DEEP,6)
		thumb.clip_children=CanvasItem.CLIP_CHILDREN_ONLY
		ui.photo(thumb,m.cover,0,0,tw,56)
		ui.text(b,tw+20,9,span-tw-35,32,m.title,17,S.INK,true)
		var s:String=db.status(id)
		var status:String=LABEL.get(s,"")
		if not wire.find_job(id).is_empty():status="下载队列中"
		elif id=="academy" and db.state.qualifications.has("carrier"):status="已通过"
		elif m.kind=="model" and db.state.fleet==m.model and s=="ready":status="已选用"
		ui.text(b,tw+20,39,span-tw-35,26,status,14,S.MINT if chosen else S.MUTED)
func primary():
	var job:Dictionary=wire.find_job(item)
	if not job.is_empty():
		admin.job_toggle(job)
		return
	match db.status(item):
		"download":Wings.install(item)
		"purchase":dialog("order")
		"disabled":Wings.toggle(item,true)
		"locked":dialog("gate")
		"dependency":jump(db.dependency(item))
		"incompatible":select("update")
		"corrupt":Wings.install(item,true)
		"ready","update":
			if db.modules[item].kind=="model":Wings.equip(db.modules[item].model)
			else:launch(item)
func jump(id:String):
	if not db.modules.has(id):return
	select(db.modules[id].group)
	swap(id)
func launch(id:String):
	if busy:return
	if not Wings.can_play(id):return
	busy=true
	Wings.section=section
	if id=="academy":
		Wings.section="home"
		Wings.focus_id="wing"
	var curtain:=ui.pane(frame,0,0,1280,720,Color("041421d9"),0,Color.TRANSPARENT)
	curtain.mouse_filter=MOUSE_FILTER_STOP
	ui.icon(curtain,"wings",606,286,68,S.MINT)
	ui.text(curtain,240,366,800,56,"正在准备    /    "+db.modules[id].title,25,S.INK,true,HORIZONTAL_ALIGNMENT_CENTER)
	if films:films.stop()
	await get_tree().process_frame
	await get_tree().process_frame
	if not Wings.launch(id):
		curtain.queue_free()
		busy=false
		schedule()
