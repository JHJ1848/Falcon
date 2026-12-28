extends "res://packs/wing/common/refit/modal.gd"

func _button(id:String,caption:String,symbol:String,big:=false,plain:=false):
	if id=="deck":caption="Tab   返回中心"
	super._button(id,caption,symbol,big,plain)

func _pause():
	_line(34.,56.,412.,"双座协同",29,INK,true)
	_line(414.,51.,270.,"训练暂停    /    独立成绩",17,SKY,false,RIGHT)
	_hair(80.)
	_line(34.,120.,647.,"起飞    按住左键或 Shift，达速后抬头。F 辅助离舰与跟航。",17,INK)
	_line(34.,159.,650.,"搜索    Tab 切到后席，按 2 放出青梭。确认后按空格标记。",17,INK)
	_line(34.,198.,651.,"接应    环内按住空格引导。按 E 核查，再按住空格接人。",17,INK)
	_line(34.,237.,651.,"伴飞    接人后，在后席按 3 设赤翼待命。按 E 伴飞和交接。",17,INK)
	_line(34.,279.,650.,"训练单列成绩，剧情记录不受影响。",16,MUTED)
	_button("resume","继续训练","play",true)
	_button("retry","R   重新起飞","cycle")
	_button("deck","返回中心","hangar",false,true)
	_button("mouse","F1   "+("鼠标驾驶" if game.prefs.direct else "键盘驾驶"),"control",false,true)
	_button("quit","Q   退出训练","off",false,true)

func _report():
	var result:Dictionary=game.submitted
	if result.is_empty():return
	_line(32.,47.,510.,"双座协同    /    海上接应",16,SKY,true)
	_button("deck","返回中心","hangar",false,true)
	_line(32.,102.,450.,str(game.contract.medal) if result.passed else "本次演练结束",29,MINT if result.passed else INK,true)
	_line(468.,99.,266.,"最佳    %04d 分"%result.best,17,MUTED,false,RIGHT)
	_hair(127.)
	var tasks:=[["scout","青梭回传"],["cover","赤翼拦截"],["landed","安全返舰"]]
	for i in tasks.size():
		var x:=32.+236.*i
		var ok:bool=result[tasks[i][0]]
		var ink:=MINT if ok else MUTED
		_icon("check" if ok else "orbit",box.position+Vector2(x+14.,168.),21.,ink)
		_line(x+34.,175.,184.,tasks[i][1],19,ink,true)
		_line(x+34.,209.,184.,"完成" if ok else "未完成",16,ink)
	var tip:="青梭和赤翼完成了分工。协同徽章已获得。"
	if not result.scout:tip="下次离舰后切后席按 2，等青梭找出移动目标再标记。"
	elif not result.cover:tip="接人后切后席按 3，让赤翼在护航阶段处理追击。"
	elif not result.landed:tip="伴飞到交接区后按 E，等救援机和凌鸢全部停稳。"
	if not result.saved:tip="训练结果未能写入，检查磁盘空间后请重试。"
	_line(32.,252.,700.,tip,17,INK)
	_hair(274.)
	_line(32.,323.,690.,"本次    %d 分     /     训练成绩独立，正式剧情保留。"%result.score,18,SKY,true)
	_button("next","Enter   再练一次","launch",true)
	_button("retry","R   重飞","cycle")
	_button("quit","Esc   返回中心","off")
