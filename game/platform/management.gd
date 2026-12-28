extends RefCounted
## Overlay controller. No widget grants access or modifies package files itself.
const S = preload("res://platform/skin.gd")
const V = preload("res://platform/vault.gd")
const STATES:={"waiting":"等待下载","downloading":"下载中","paused":"已暂停","failed":"下载失败","retrying":"正在重试","verifying":"正在校验"}
var c
var ui
var db
var wire

func mount(host):
	c=host
	ui=c.ui
	db=c.db
	wire=c.wire
func empty(title:String,subtitle:String):
	var p=ui.pane(c.content,258,126,980,543)
	ui.icon(p,"wings",457,120,66,S.SKY)
	ui.text(p,40,218,900,43,title,27,S.INK,true,HORIZONTAL_ALIGNMENT_CENTER)
	ui.text(p,40,275,900,38,subtitle,17,S.MUTED,false,HORIZONTAL_ALIGNMENT_CENTER)
	ui.button(p,"primary",389,352,202,50,"浏览推荐内容",c.select.bind("home"),"primary")
func job_action(j:Dictionary)->String:
	match j.status:
		"paused":return "继续下载"
		"failed":return "重试"
		"verifying":return "正在校验"
		_:return "暂停下载"
func job_toggle(j:Dictionary):
	if j.status in ["failed","paused"]:wire.resume(j.id)
	else:wire.pause(j.id)
func _page(offset:int):
	c.page+=offset
	c.schedule()
func queue_page():
	var root=c.content
	var total:int=wire.queue.size()
	if not total and db.state.history.is_empty():
		empty("下载队列为空","选择感兴趣的扩展，下载进度将显示在这里。")
		return
	ui.text(root,259,118,450,52,"下载管理    /    %02d"%total,27,S.INK,true)
	if not total and db.rights.open_test:
		ui.button(root,"primary",258,615,197,49,"查看我的内容",c.select.bind("library"),"primary")
	ui.text(root,740,122,497,44,"断点续传    ·    自动校验" if wire.online else "等待连接，可在版本更新中重试",16,S.SKY if wire.online else S.GOLD,false,HORIZONTAL_ALIGNMENT_RIGHT)
	ui.rule(root,258,182,981)
	c.page=clampi(c.page,0,maxi(0,(total-1)/4))
	var top:int=c.page*4
	for i in range(top,mini(top+4,total)):
		var j:Dictionary=wire.queue[i]
		var id:String=j.id
		var title:String="主游戏" if id=="core" else db.modules.get(id,{}).get("title",id)
		var p=ui.pane(root,258,202+(i-top)*101,981,90)
		ui.text(p,22,8,282,39,title+"    "+j.tag,19,S.INK,true)
		var reason:String=STATES.get(j.status,"")
		if j.status=="failed":reason=j.error
		if j.status=="retrying":reason+="   %d / 3"%int(j.retries)
		ui.text(p,22,46,282,32,reason,15,S.GOLD if j.status=="failed" else S.MUTED)
		c.meter(p,id,325,21,331)
		ui.button(p,"toggle_"+id,700,20,142,50,job_action(j),job_toggle.bind(j),"normal","",16,j.status=="verifying")
		ui.button(p,"cancel_"+id,853,20,108,50,"取消",wire.cancel.bind(id),"nav","",16,j.status=="verifying")
	if total>4:
		ui.button(root,"earlier",987,621,115,47,"上一页",_page.bind(-1),"normal","",16,top==0)
		ui.button(root,"later",1116,621,123,47,"下一页",_page.bind(1),"normal","",16,top+4>=total)
	if total<4 and not db.state.history.is_empty():
		var y:=211+total*101
		ui.text(root,259,y,640,38,"安装与校验记录",18,S.MUTED,true)
		var bottom:=603 if not total and db.rights.open_test else 668
		for i in mini((bottom-y-39)/52,db.state.history.size()):
			var h:Dictionary=db.state.history[i]
			var name:String="主游戏补丁" if h.id=="core" else db.modules.get(h.id,{}).get("title",h.id)
			var pos:=y+45+i*52
			ui.icon(root,"check",261,pos+11,22,S.MINT)
			ui.text(root,304,pos,367,44,name,17)
			ui.text(root,698,pos,150,44,h.version,16,S.SKY)
			ui.text(root,898,pos,337,44,h.date,16,S.MUTED,false,HORIZONTAL_ALIGNMENT_RIGHT)
			ui.rule(root,258,pos+47,981)

func _auto():
	db.state.auto=not db.state.auto
	if db.state.auto:
		db.state.deferred=""
		if wire.newer() and not wire.staged() and wire.find_job("core").is_empty():Wings.install("core")
	db.save()
	Wings.changed.emit()
func _defer():
	db.state.deferred="" if db.state.deferred==wire.core().version else wire.core().version
	db.save()
	Wings.changed.emit()
func version():
	var core:Dictionary=wire.core()
	var root=c.content
	var j:Dictionary=wire.find_job("core")
	var has_new:bool=wire.newer()
	var deferred:bool=has_new and db.state.deferred==core.version
	ui.text(root,258,116,500,58,"版本更新",28,S.INK,true)
	ui.button(root,"check",1050,123,188,46,"正在检查" if wire.checking else "检查更新",wire.check,"normal","cycle",16,wire.checking)
	var p=ui.pane(root,258,192,981,277)
	ui.icon(p,"wings",30,29,54,S.MINT)
	var version_label:String=core.version if has_new else db.host_version
	ui.text(p,112,20,468,44,"夜隼    "+version_label,25,S.INK,true)
	var detail:String="当前版本   "+db.host_version
	if has_new:detail+="      /      增量下载   "+V.bytes(int(core.size))+"      /      暂存   "+V.bytes(int(core.installed))
	ui.text(p,112,64,630,35,detail,16,S.SKY)
	var msg:String=wire.last_check
	if has_new:msg="更新已就绪" if wire.staged() else ("已设为稍后" if deferred else "可更新")
	elif wire.online:msg="本地目录已同步" if db.rights.open_test else "已是最新版本"
	ui.text(p,650,21,303,39,msg,15,S.MINT if wire.online else S.GOLD,false,HORIZONTAL_ALIGNMENT_RIGHT)
	var notes:String=core.get("notes","整合主机库、舰载资格考核、扩展中心和本地内容管理。")
	if db.rights.open_test:notes="本次测试开放已发布的全部任务和僚机。无需购买或考核，剧情按任务进度推进。"
	ui.text(p,32,117,913,65,notes,17,S.MUTED,false,HORIZONTAL_ALIGNMENT_LEFT,true)
	ui.rule(p,32,179,917)
	if not j.is_empty():
		c.meter(p,"core",34,202,516)
		ui.button(p,"primary",747,201,202,51,job_action(j),job_toggle.bind(j),"primary","",16,j.status=="verifying")
	elif has_new:
		if wire.staged():
			ui.text(p,33,200,453,53,"校验完成，重启后生效",16,S.MINT)
			ui.button(p,"primary",747,201,202,51,"重启并更新",c.dialog.bind("restart"),"primary")
		else:
			ui.text(p,33,200,453,53,"更新会保留存档、设置和扩展",16,S.MUTED)
			ui.button(p,"primary",747,201,202,51,"下载更新",Wings.install.bind("core"),"primary")
		ui.button(p,"defer",564,201,169,51,"恢复提醒" if deferred else "稍后更新",_defer,"nav")
	elif db.rights.open_test:
		ui.text(p,33,200,830,53,"仅检查随包提供的扩展目录。此版本不接收旧体验版的本体补丁。",16,S.MUTED)
		ui.button(root,"primary",258,508,218,50,"我的内容",c.select.bind("library"),"primary")
		return
	else:
		ui.text(p,33,200,830,53,"更新包会在应用前核验签名和文件完整性。",16,S.MUTED)
	ui.text(root,258,487,590,42,"自动下载更新",19,S.INK,true)
	ui.text(root,258,525,700,37,"仅自动下载主游戏补丁。重启安装由你确认。",16,S.MUTED)
	ui.button(root,"auto",1079,496,159,49,"已开启" if db.state.auto else "已关闭",_auto,"active" if db.state.auto else "normal")
	ui.rule(root,258,578,981)
	ui.text(root,258,592,886,39,"版本记录    /    1.0.0",17,S.SKY,true)
	ui.text(root,258,631,965,36,"加入扩展中心、离舰考核和可独立安装的联队任务。",16,S.MUTED)

func _do(action:Callable):
	c.dialog("")
	action.call()
func _button(p,id,x,y,w,label,action,theme="normal",disabled=false):
	return ui.button(p,id,x,y,w,50,label,_do.bind(action),theme,"",16,disabled)
func _line(p,y,title,body,color=S.INK):
	ui.text(p,38,y,138,40,title,16,S.MUTED)
	ui.text(p,179,y,484,40,body,16,color)
func _title(p,title,desc):
	ui.text(p,38,30,605,46,title,27,S.INK,true)
	ui.text(p,38,81,620,41,desc,16,S.SKY)
	ui.rule(p,38,135,624)
func show_modal(kind:String):
	var shade=ui.pane(c.content,0,0,1280,720,Color("020c16ce"),0,Color.TRANSPARENT)
	shade.mouse_filter=Control.MOUSE_FILTER_STOP
	var p=ui.pane(shade,290,89,700,542,Color("0d2536"),15,Color("7197ac68"),24)
	ui.button(p,"dismiss",627,24,48,48,"",c.dialog.bind(""),"nav","cross").accessibility_name="关闭"
	if kind=="lab":
		_title(p,"本地测试","更改仅对本机体验档案生效，无真实付款或线上账户。")
		_line(p,152,"舰载资格","已满足" if db.qualification("carrier") else "未获得")
		_line(p,194,"战斗资格","已满足" if db.qualification("combat") else "未获得")
		_line(p,236,"外观授权","已缓存 %d 项    /    当前使用 %s 型僚机"%[db.state.receipts.size(),db.state.fleet])
		_button(p,"grant_carrier",38,299,198,"授予舰载资格",Wings.lab.bind("carrier"))
		_button(p,"grant_combat",251,299,198,"授予战斗资格",Wings.lab.bind("combat"))
		_button(p,"reset_grants",464,299,198,"撤回测试资格",Wings.lab.bind("reset"))
		_button(p,"release",38,365,198,"开放章节更新",Wings.lab.bind("release"))
		_button(p,"expire",251,365,198,"结束试用",Wings.lab.bind("expire"))
		_button(p,"default_fleet",464,365,198,"切回 A 型",Wings.equip.bind("A"))
		_button(p,"forget",38,450,295,"清空本地授权缓存",Wings.lab.bind("forget"),"danger")
		_button(p,"restore",348,450,314,"恢复模拟购买",Wings.restore,"primary")
		return
	if kind=="restart":
		_title(p,"准备重启","请先结束其他正在运行的夜隼客户端。")
		ui.icon(p,"cycle",320,177,60,S.MINT)
		ui.text(p,49,267,602,111,"更新器会核对版本和签名，再替换游戏内容。如果新版无法进入主菜单，会恢复到当前版本。",18,S.INK,false,HORIZONTAL_ALIGNMENT_LEFT,true)
		_button(p,"later_update",38,451,240,"稍后",c.dialog.bind(""))
		var room:=Wings.room_for_restart()
		_button(p,"apply",294,451,368,"确认重启并更新",Wings.restart_update,"primary",not wire.queue.is_empty() or not room)
		if not room:ui.text(p,38,394,618,40,"游戏盘空间不足，至少需 "+V.bytes(int(wire.core().installed)+8388608)+"。",16,S.GOLD)
		elif not wire.queue.is_empty():ui.text(p,38,394,618,40,"请先完成或取消下载队列中的其他项目。",16,S.GOLD)
		return
	var id:String=c.item
	if not db.modules.has(id):return
	var m:Dictionary=db.modules[id]
	match kind:
		"gate":
			_title(p,m.title+"    /    解锁路径",db.gate_text(id))
			var combat:bool=m.gate=="combat"
			ui.icon(p,"medal",318,179,64,S.GOLD)
			var note:String="驾驶凌鸢抵近海燕平台，识别目标并完成拍照。带着照片在航母上停稳，下一趟就可以进入高风险空域。" if combat else "驾驶学院用机起飞，离地 25 米以上，保持稳定飞行 5 秒。即使暂时没有通过，也可以返回继续练习。"
			ui.text(p,55,274,590,124,note,18,S.INK,false,HORIZONTAL_ALIGNMENT_LEFT,true)
			if not combat:_button(p,"route",38,449,225,"选择航线",c.launch.bind("race"))
			_button(p,"qualify",280,449,382,"前往第二个回波" if combat else "参加离舰考核",c.jump.bind("wing") if combat else c.launch.bind("academy"),"primary")
		"order":
			_title(p,m.title+"    /    体验授权","仅供本机测试，不会发生真实交易。")
			_line(p,160,"单独授权",m.includes)
			_line(p,211,"中队合集","B 型试验中队和 C 型重装中队")
			_line(p,262,"限时体验","每款可试用一次，授权时起计时 15 分钟")
			ui.text(p,38,320,625,73,"授权可在卸载后恢复。使用外观需先获得舰载资格并安装「第二个回波」。",16,S.MUTED,false,HORIZONTAL_ALIGNMENT_LEFT,true)
			_button(p,"trial",38,389,238,"已试用" if db.state.trials.has(id) else "试用 15 分钟",Wings.authorize.bind(id,true),"normal",db.state.trials.has(id))
			_button(p,"restore",289,389,373,"恢复模拟购买",Wings.restore)
			_button(p,"single",38,452,238,"模拟单独授权",Wings.authorize.bind(id),"primary")
			_button(p,"bundle",289,452,373,"模拟授权中队合集",Wings.authorize.bind("squadron"))
		"uninstall":
			_title(p,"卸载「"+m.title+"」","只删除本扩展不再使用的内容文件。")
			ui.icon(p,"hangar",319,176,62,S.SKY)
			var note:String="保留任务进度、资格和授权。重新安装后可以继续上次的进度。"
			if id=="wing":note+="空域回波和已安装的僚机外观需要该章节，重新安装前将暂停使用。"
			ui.text(p,52,275,593,128,note,18,S.INK,false,HORIZONTAL_ALIGNMENT_LEFT,true)
			_button(p,"keep",38,447,260,"取消",c.dialog.bind(""))
			_button(p,"remove",312,447,350,"确认卸载",Wings.uninstall.bind(id),"danger")
		"manage":_manage(p,id,m)
func _manage(p,id:String,m:Dictionary):
	var rev:Dictionary=db.latest(id)
	var cur:Dictionary=db.installed(id)
	var live:bool=not cur.is_empty()
	var busy:bool=not wire.find_job(id).is_empty()
	_title(p,m.title,m.includes)
	_line(p,146,"适用版本",("模块接口 "+m.min_host if db.rights.open_test else "主游戏 "+m.min_host+" 或更新版本")+"    /    "+db.rights.price(m))
	_line(p,185,"解锁条件",db.gate_text(id))
	if rev.is_empty():
		_line(p,225,"内容状态","随主游戏提供" if m.released else "规划中，暂未开放")
		ui.text(p,38,295,624,111,m.summary,17,S.INK,false,HORIZONTAL_ALIGNMENT_LEFT,true)
		_button(p,"close_info",390,451,272,"知道了",c.dialog.bind(""),"primary")
		return
	var plan:=Wings.preview_plan(id)
	var size:int=db.unpack_size(rev)
	for other in plan:
		if other!=id:size+=db.unpack_size(db.latest(other))
	_line(p,224,"含前置扩展" if plan.size()>1 else "下载与安装",V.bytes(Wings.plan_bytes(plan) if plan.size()>1 else db.bytes_needed(rev))+"  下载     /     "+V.bytes(size)+"  安装")
	_line(p,263,"扩展版本",("已装  "+cur.version+"     /     " if live else "")+"可用  "+rev.version)
	var data:Dictionary=Wings.module_data(id)
	var info:String=m.reward
	if not m.get("changes","").is_empty() and rev.version==m.versions.back().version:info=m.changes
	if data.get("record") is Dictionary and data.record.has("best"):
		info+="\n最佳   %d 分     ·     %s"%[int(data.record.best),"已获得徽章" if data.get("completed",false) else "继续训练"]
	if id in ["wing","airspace"]:info+="\n累计   %d XP     /     %d CR     ·     本模块出击 %d 次"%[db.chapter.xp,db.chapter.credits,int(data.get("flights",0))]
	ui.text(p,38,311,626,79,info,16,S.SKY,false,HORIZONTAL_ALIGNMENT_LEFT,true)
	if busy:
		_button(p,"queue_link",362,451,300,"打开下载管理",c.select.bind("downloads"),"primary")
		return
	if live:
		_button(p,"enable",38,399,194,"停用扩展" if db.enabled(id) else "启用扩展",Wings.toggle.bind(id,not db.enabled(id)))
		_button(p,"verify",245,399,204,"检查文件",Wings.verify.bind(id))
		ui.button(p,"uninstall",462,399,200,50,"卸载",c.dialog.bind("uninstall"),"danger")
		if not db.rights.can_use(m):ui.button(p,"order",38,464,341,50,"本地授权",c.dialog.bind("order"))
		elif m.kind=="model":_button(p,"default_fleet",38,464,341,"切回 A 型僚机",Wings.equip.bind("A"))
		if db.broken(id):
			_button(p,"repair",391,464,271,"修复扩展",Wings.install.bind(id,true),"primary",not db.rights.can_use(m))
		elif cur.version!=rev.version:
			_button(p,"upgrade",391,464,271,"更新至 "+rev.version,Wings.install.bind(id),"primary",not db.rights.can_use(m))
	else:
		if not db.qualification(m.gate):_button(p,"gate",38,452,296,"查看解锁路径",c.dialog.bind("gate"))
		if not db.rights.can_use(m):ui.button(p,"order",363,452,299,50,"本地授权",c.dialog.bind("order"),"primary")
		else:_button(p,"download",363,452,299,"下载扩展",Wings.install.bind(id),"primary",not db.compatible(id))
