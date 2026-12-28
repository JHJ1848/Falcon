extends Control
const HISTORY=preload("res://updates/history.json")
const Store=preload("res://updates/store.gd")
const STATUS={
	"idle":"检查正式版本","checking":"检查正式版本","offered":"可用更新",
	"current":"已是最新版本","failed":"更新未完成","downloading":"正在下载",
	"verifying":"正在验证安装包","paused":"下载已暂停","ready":"安装包已验证",
	"staging":"正在准备更新","installing":"正在安装","confirmed":"更新成功",
	"permission":"等待系统授权","manual":"已在访达中显示更新包"}
const ISSUES={
	"unpublished":"暂时没有正式版本","network":"无法连接发布源，检查网络后重试",
	"rate":"请求过于频繁，请稍后重试","tls":"安全连接失败，请检查系统时间和网络",
	"redirect":"发布源地址不受信任","signature":"发布清单签名无效，请重新检查",
	"version":"版本不匹配，已保留当前安装","platform":"当前安装不支持原位更新",
	"editor":"请从安装版启动游戏","space":"可用空间不足，请清理磁盘",
	"write":"目录不可写，请检查安装目录权限","save":"存档写入失败，已取消安装",
	"digest":"文件校验失败，请重新下载","range":"续传失败，请重新下载",
	"size":"文件大小异常，请重试","busy":"请关闭其他游戏实例后重试",
	"launch":"无法启动更新器","rollback":"新版启动失败，已恢复原版本",
	"cancelled":"安装已取消","denied":"需要允许安装此来源的应用",
	"conflict":"安装签名或版本冲突，已保留原应用","pending":"上次安装中断，请使用安装程序修复",
	"recover":"自动恢复未完成，请使用安装程序修复"}
var initial:="release_do"
var hub
var status:Label
var headline:Label
var caption:Label
var stamp:Label
var rate:Label
var automatic:Label
var cta:Label
var fill:ColorRect
var rows:Control
var offset:=0
var last:=""

func setup(h):
	hub=h
	h.title_bar("更新中心","FALCON    /    STABLE")
	h.icon(self,"shield",923,53,19,19,h.SKY)
	h.label(self,952,40,280,44,"GitHub Releases    /    TLS",16,h.SKY,h.mono)
	var left=h.glass(self,55,123,575,487,16,h.SOLID)
	h.icon(left,"cycle",31,31,26,26,h.SKY)
	h.label(left,70,23,466,40,"v%s     /     %s"%[Updates.version,Updates.platform],18,h.SKY,h.mono)
	status=h.label(left,32,83,511,51,"",30,h.INK,h.bold)
	headline=h.label(left,32,144,511,35,"",18,h.INK)
	caption=h.label(left,32,184,511,67,"",16,h.MUTED)
	caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	h.line(left,33,266,507,4,Color(h.SKY,.17))
	fill=h.line(left,33,266,1,4,h.SKY)
	rate=h.label(left,32,276,511,37,"",16,h.SKY,h.mono)
	stamp=h.label(left,32,318,512,27,"",14,h.MUTED,h.mono)
	var main=h.key_button(left,initial,30,388,236,60,"","",true,18,"更新操作",10)
	cta=h.label(main,0,0,236,60,"",18,h.DARK,h.bold,HORIZONTAL_ALIGNMENT_CENTER)
	h.key_button(left,"release_full",279,388,134,60,"完整包","",false,16,"下载完整包",10)
	h.key_button(left,"release_check",425,388,120,60,"检查","",false,16,"重新检查",10)
	var side=h.glass(self,652,123,573,487,16,h.SOLID)
	h.label(side,30,22,342,40,"版本记录",21,h.INK,h.bold)
	h.key_button(side,"release_prev",424,17,52,48,"","back",false,18,"上一版",9)
	h.key_button(side,"release_next",489,17,52,48,"","arrow",false,18,"下一版",9)
	rows=h.box(side,Control.new(),29,74,512,393)
	var auto=h.key_button(self,"release_auto",58,625,323,58,"","",false,17,"自动下载",10)
	h.icon(auto,"tune",22,18,21,21,h.SKY)
	automatic=h.label(auto,57,0,256,58,"",17,h.INK,h.bold)
	h.key_button(self,"release_later",1036,625,187,58,"稍后再说","",false,17,"返回",10)
	h.label(self,405,626,605,56,"仅在确认后安装，飞行档案保留在本机",16,h.MUTED)
	Updates.changed.connect(refresh)
	refresh()
	if Updates.state=="idle" and not Profile.isolated:Updates.check()
	if h.buttons[initial].disabled:initial="back"

func _records():
	var list:Array=Updates.release.get("history",HISTORY.data.history)
	offset=clampi(offset,0,maxi(0,list.size()-2))
	hub.buttons.release_prev.disabled=offset<=0
	hub.buttons.release_next.disabled=offset+2>=list.size()
	var token:="%s/%d/%s"%[Updates.release.get("build","local"),offset,L10n.interface_locale]
	if last==token:return
	last=token
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	for i in mini(2,list.size()-offset):
		var row:Dictionary=list[i+offset]
		var y:=i*192
		hub.line(rows,0,y,512,1,Color(hub.SKY,.18))
		hub.label(rows,0,y+10,295,34,"v"+str(row.version),20,hub.SKY,hub.bold)
		hub.label(rows,302,y+10,210,34,str(row.get("date","")),15,hub.MUTED,hub.mono,HORIZONTAL_ALIGNMENT_RIGHT)
		var copy:Label=hub.label(rows,0,y+49,511,131,"",16,hub.INK)
		copy.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		copy.vertical_alignment=VERTICAL_ALIGNMENT_TOP
		copy.text=str(row.get(L10n.interface_locale,row.en))
		copy.tooltip_text=copy.text

func refresh():
	if not is_inside_tree() or hub.page!="updates":return
	var state:=Updates.state
	var busy:=state in Updates.WORKING
	var show_full:=Updates.kind=="delta" and Updates.newer()
	var ready:=state=="ready"
	var action:="检查更新"
	var tip:="每次启动自动检查，离线可继续飞行"
	var label:String=STATUS.get(state,"")
	if state=="paused":action="继续下载"
	elif state=="offered":action="下载更新"
	elif state=="downloading":action="暂停"
	elif ready:
		action="保存并重启" if Updates.desktop else ("系统安装" if Updates.platform=="android-arm64" else "在访达中显示")
		if Updates.platform=="macos-universal":tip="请退出游戏后手动替换应用，保留系统安全检查"
		elif not Updates.desktop:tip="请在系统安装界面确认，完成后重新打开游戏"
		else:tip="确认后保存飞行档案，安装完成后自动重启"
	elif busy:action="处理中"
	elif state=="failed":action="重试"
	elif state=="current" and Updates.desktop and int(Updates.release.get("build",-1))==Updates.build:action="修复安装"
	if Updates.needs_attention() and state=="offered":
		label="兼容性更新" if Updates.release.policy=="required" else "重要更新"
		tip="更新完成前，受影响的飞行模式暂不可用" if Updates.release.policy=="required" else "建议在下一次飞行前安装"
	if Updates.problem!="":tip=ISSUES.get(Updates.problem,"更新未完成，请检查安装或重试")
	L10n.assign(cta,action)
	L10n.assign(automatic,"自动下载    /    开启" if Updates.automatic else "自动下载    /    关闭")
	L10n.assign(caption,tip)
	L10n.assign(status,label)
	status.add_theme_color_override("font_color",hub.AMBER if state=="failed" or Updates.needs_attention() else hub.INK)
	var disabled:bool=busy and state!="downloading"
	hub.buttons.release_do.disabled=disabled
	hub.buttons.release_do.accessibility_name=cta.text
	hub.buttons.release_check.disabled=busy
	hub.buttons.release_full.visible=show_full
	hub.buttons.release_full.disabled=busy
	hub.buttons.release_later.disabled=state in ["staging","installing","permission"]
	hub.buttons.back.disabled=hub.buttons.release_later.disabled
	var fraction:=0.
	if Updates.asset.is_empty():
		headline.text="JHJ1848   /   Falcon"
		rate.text=""
		stamp.text=""
	else:
		var length:=int(Updates.asset.size)
		var spec:=L10n.ui("增量" if show_full else "完整包")
		headline.text="v%s    /    %s    /    %s"%[Updates.release.version,spec,Store.bytes(length)]
		var remaining:=int(ceil((length-Updates.done)/maxf(1.,Updates.speed)))
		fraction=clampf(float(Updates.done)/length,0.,1.)
		rate.text="%s   /   %s"%[Store.bytes(Updates.done),Store.bytes(length)]
		if state=="current":
			rate.text=L10n.ui("最低兼容构建")+"   "+str(int(Updates.release.minimum))
		elif state in ["staging","installing"]:
			fraction=Updates.percent*.01
			rate.text=str(Updates.percent)+"%"
		elif Updates.speed>0.:
			rate.text+="    %s/s    ETA %02d:%02d"%[Store.bytes(int(Updates.speed)),remaining/60,remaining%60]
		stamp.text="SHA-256    "+str(Updates.asset.sha256).left(26)+"…    "+str(Updates.asset.sha256).right(8)
		stamp.tooltip_text=Updates.asset.sha256
	fill.size.x=507.*fraction
	fill.visible=fraction>0.
	_records()

func act(id:String):
	match id:
		"release_auto":Updates.toggle_auto()
		"release_check":Updates.check()
		"release_full":Updates.download(true)
		"release_prev","release_next":
			offset+=1 if id=="release_next" else -1
			_records()
		"release_later":
			Updates.postpone()
			hub.show_page("home","more")
		"release_do":
			match Updates.state:
				"paused","offered":Updates.download()
				"downloading":Updates.pause()
				"ready":Updates.install()
				"failed":
					if Updates.newer() and Updates.problem not in ["signature","version","network","rollback"]:Updates.download()
					elif Updates.kind=="repair":Updates.download(true,true)
					else:Updates.check()
				"current":
					if Updates.desktop and int(Updates.release.get("build",-1))==Updates.build:Updates.download(true,true)
					else:Updates.check()
				_:Updates.check()
