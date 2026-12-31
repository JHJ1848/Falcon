extends RefCounted
## A supply stop projects costs without changing the sortie. Only the final
## launch order debits parts or commits an airframe, fuel or repair.
const Icons=preload("res://airfields/maintenance.gd")
const F=preload("res://career/relay/finish.gd")
const Build=preload("res://career/relay/loadout.gd")
const TILES=[preload("res://menu/thumbs/air_0_0.webp"),preload("res://menu/thumbs/air_1_0.webp"),preload("res://menu/thumbs/air_2_0.webp")]
const CODES=["NF-01","KX-27","VX-09"]
const ROLES=["均衡多用途","高速截击","远程飞翼"]
const BAR=["fuel","repair","build","finish","deploy"]
const PAD_SERVICE="左右 选机    上下 操作    X 补油    Y 维修    RB 图谱    A 确认    B 返航"
const LEFT=80.
const WIDTH=360.
const PITCH=380.
var c
var bay
var build
var hints:=[]
var confirm:=false
var indicators:=PackedVector2Array()

func setup(panel):
	c=panel
	for i in 3:
		var id:="tail%d"%i
		c._button(id,Rect2(LEFT+i*PITCH,156.,WIDTH,329.))
		var btn:Button=c.controls[id]
		for key in ["normal","hover","pressed","disabled","focus"]:
			btn.add_theme_stylebox_override(key,StyleBoxEmpty.new())
		for sig in [btn.mouse_entered,btn.mouse_exited,btn.focus_entered,btn.focus_exited]:
			sig.connect(c.queue_redraw)
	c._button("fuel",Rect2(80,583,194,52))
	c._button("repair",Rect2(286,583,194,52))
	for id in ["fuel","repair"]:
		c.controls[id].draw.connect(_order.bind(id))
	c._button("deploy",Rect2(957,579,243,60))
	c.controls.deploy.add_theme_stylebox_override("normal",c.overlay.surface(Color("10564f"),F.MINT,6))
	c.controls.deploy.add_theme_font_size_override("font_size",21)

func show():
	build=c.build
	bay=build.bay
	confirm=false
	c.phase=c.SERVICE
	c.elapsed=0.
	c._hide_actions()
	for card in c.cards:card.hide()
	hints.clear()
	for i in 3:
		c._caption_button("tail%d"%i,"",Profile.owned[i])
		hints.append(bay.links(i,build))
		c.controls["tail%d"%i].accessibility_name=L10n.ui(CODES[i]+" "+Profile.catalog[i].name)
	indicators.clear()
	for i in 3:indicators.append(Vector2(bay.reserve(i),1.-bay.damage(i)))
	c.controls.build.position.x=493.
	c.controls.finish.position.x=703.
	refresh()
	c.controls.deploy.grab_focus()
	c.queue_redraw()

func reset():
	c.controls.build.position.x=751.
	c.controls.finish.position.x=959.

func refresh():
	var i:int=bay.selection
	var can:bool=build.parts>bay.cost()
	c._caption_button("fuel","取消补油   +1" if bay.service else "补油 52%   −1",bay.service or (can and bay.tanks[i]<.998))
	c._caption_button("repair","取消维修   +1" if bay.repair else "全机维修   −1",bay.repair or (can and bay.wear[i]>.001))
	for key in ["fuel","repair"]:
		var button:Button=c.controls[key]
		button.tooltip_text=button.accessibility_name
		button.text=""
		button.queue_redraw()
	c._caption_button("build","构筑图谱")
	c._caption_button("finish","确认返航" if confirm else "返航结算")
	c._caption_button("deploy","部署    "+CODES[i])
	c.queue_redraw()

func animate(dt:float):
	var changed:=false
	for i in 3:
		var value:=Vector2(bay.reserve(i),1.-bay.damage(i))
		if indicators[i]!=value:
			indicators[i]=value if Profile.still else indicators[i].move_toward(value,dt*2.6)
			changed=true
	if changed:
		c.controls.repair.queue_redraw()
		c.controls.fuel.queue_redraw()
		c.queue_redraw()

func _order(key:String):
	var b:Button=c.controls[key]
	if not b.visible or c.phase!=c.SERVICE or indicators.is_empty():return
	var n:=0 if key=="fuel" else 1
	var ink:Color=F.MUTED if b.disabled else [F.CYAN,F.MINT][n]
	var ordered:bool=bay.service if n==0 else bay.repair
	var ratio:float=indicators[bay.selection][n]
	Icons.symbol(b,n,Vector2(25,26),.87,ink,ratio)
	var gain:float=minf(.52,1.-bay.tanks[bay.selection]) if n==0 else bay.wear[bay.selection]
	var caption:=L10n.ui("取消") if ordered else "+%d%%"%roundi(gain*100.)
	F.text(b,c.bold,50,25,78,caption,16,ink)
	b.draw_rect(Rect2(50,33,80,4),F.STEEL)
	b.draw_rect(Rect2(50,33,80*ratio,4),ink)
	F.text(b,c.bold,135,32,43,"+1" if ordered else "−1",17,F.MINT if ordered else F.MUTED,HORIZONTAL_ALIGNMENT_RIGHT)

func action(key:String):
	if key=="finish" and confirm:
		c.game.action("finish")
		return
	confirm=key=="finish"
	if key.begins_with("tail"):
		bay.choose_frame(int(key.right(1)))
		c.controls.deploy.grab_focus()
	elif key in ["fuel","repair"]:
		if not bay.order(key,build.parts):
			refresh()
			return
	elif key=="build":
		c._graph(false)
		return
	elif key=="deploy":
		c.sound("ignite",1.15)
		c.game.continue_relay()
		return
	elif confirm:c.controls.finish.grab_focus()
	c.sound("lock",.84 if confirm else 1.08)
	refresh()

func command(key:int):
	match key:
		KEY_1,KEY_2,KEY_3:action("tail%d"%(key-KEY_1))
		KEY_UP,KEY_DOWN,KEY_TAB:
			if confirm and Profile.pad_hint:
				confirm=false
				refresh()
			var focus=c.get_viewport().gui_get_focus_owner()
			var current:int=BAR.find(c.controls.find_key(focus))
			for n in BAR.size():
				current=posmod(current+(-1 if key==KEY_UP else 1),BAR.size())
				if not c.controls[BAR[current]].disabled:
					c.controls[BAR[current]].grab_focus()
					break
		KEY_LEFT,KEY_RIGHT:
			var i:int=bay.selection
			for n in 3:
				i=posmod(i+(-1 if key==KEY_LEFT else 1),3)
				if Profile.owned[i]:
					action("tail%d"%i)
					break
		KEY_F,KEY_R:action("fuel")
		KEY_M,KEY_L:action("repair")
		KEY_B,KEY_V:action("build")
		KEY_ESCAPE:action("finish")
		KEY_SPACE:action("deploy")
		KEY_ENTER,KEY_KP_ENTER:c._focus_action()

func paint():
	var spec:Dictionary=build.next_stage
	var previous:Dictionary=bay.previous
	F.shell(c,Rect2(53,30,1174,658),Color("081522f5"),Color("496278"),17.)
	F.text(c,c.bold,LEFT,77,335,"航段整备   /   %02d"%(spec.leg+1),30)
	var recap:="%s     %.1f km     峰值 %.0f m/s     精准 ×%d     连击 ×%d"%[CODES[previous.frame],previous.distance*.001,previous.peak,previous.perfect,previous.chain]
	F.text(c,c.regular,385,74,625,recap,17,F.MUTED,HORIZONTAL_ALIGNMENT_RIGHT)
	F.text(c,c.bold,1015,75,182,"零件   %02d"%(build.parts-bay.cost()),21,F.MINT,HORIZONTAL_ALIGNMENT_RIGHT)
	var wind:float=spec.wind+(3.6 if build.contract else 0.)
	var weather:String=["晴空","云层","暮光"][spec.weather]
	if (spec.front or build.contract) and Profile.dynamic_weather:weather=c.game.relay_fx.Weather.WEATHER[spec.region]
	F.shell(c,Rect2(LEFT,96,1120,46),Color("122c3c"),F.STEEL,8.)
	F.text(c,c.bold,98,127,362,"%s     %.1f km     %s"%[spec.area,spec.length*.001,weather],20,F.CYAN)
	F.text(c,c.regular,456,126,719,"%s     /     %s      侧风 %.1f m/s"%[("高危  " if build.contract else "")+Build.EVENTS[spec.event],Build.objective(spec),wind],17,F.WARM if build.contract else F.INK,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in 3:tile(i)
	var i:int=bay.selection
	var extra:PackedStringArray=hints[i]
	var synergy:="通用强化全部生效" if extra.is_empty() else "   ·   ".join(extra)
	F.text(c,c.bold,82,521,402,"继承   %d 层   /   %d 项进化"%( [build.build_size(),build.evolutions.size()] ),20,F.MINT)
	F.text(c,c.regular,436,521,760,synergy,17,F.INK,HORIZONTAL_ALIGNMENT_RIGHT)
	var insufficient:bool=bay.estimate(i)<spec.length*.001
	var line:="预计航程不足，可换机、补油或途中加油" if insufficient else "航程按经济巡航估算，持续加力会缩短航程"
	F.text(c,c.regular,82,554,581,line,16,F.WARM if insufficient else F.MUTED)
	F.text(c,c.regular,648,554,550,"本次整备    燃油 +%d%%    /    损耗 %d%%"%[roundi(100.*(bay.reserve(i)-bay.tanks[i])),roundi(bay.damage(i)*100.)],16,F.CYAN,HORIZONTAL_ALIGNMENT_RIGHT)
	var legend:="1 – 3   选机      F   补油      M   维修      B   构筑      空格   部署"
	if Profile.touch_hint:legend="轻触机型切换    部署时扣除零件"
	if Profile.pad_hint:legend=Profile.binding_hint(PAD_SERVICE)
	F.text(c,c.regular,82,669,1115,"再次确认将结束本次接力，结算已完成的航段" if confirm else legend,16,F.WARM if confirm else F.MUTED,HORIZONTAL_ALIGNMENT_CENTER)

func tile(i:int):
	var btn:Button=c.controls["tail%d"%i]
	var picked:bool=i==bay.selection
	var x:float=LEFT+i*PITCH
	var hot:bool=(btn.is_hovered() and not Profile.pad_hint) or btn.has_focus()
	var ink:=F.CYAN if picked else (F.INK if hot else F.MUTED)
	var box:=btn.get_rect()
	var owned:bool=Profile.owned[i]
	F.shell(c,box,Color("113044") if picked else Color("0d1e2e"),ink if hot or picked else F.STEEL,13.,2. if picked else 1.)
	if picked or hot:F.glow(c,c.light,Vector2(x+180.,296.),Vector2(345,260),Color(ink,.14))
	c.draw_texture_rect(TILES[i],Rect2(x+34,193,292,157),false,Color.WHITE if owned else Color(.42,.49,.58))
	F.text(c,c.bold,x+17,191,222,CODES[i]+"   "+Profile.catalog[i].name,21,ink)
	F.text(c,c.regular,x+230,190,112,"待解锁" if not owned else ("已选择" if picked else ("上一航段" if i==bay.active else "备勤")),15,ink,HORIZONTAL_ALIGNMENT_RIGHT)
	var speed:float=bay.redline(i,build)
	F.text(c,c.regular,x+18,361,150,ROLES[i],16,F.MUTED)
	F.text(c,c.bold,x+148,361,194,"%.0f m/s    %.1f km"%[speed,bay.estimate(i)],18,F.WARM if bay.estimate(i)<build.next_stage.length*.001 else ink,HORIZONTAL_ALIGNMENT_RIGHT)
	if owned:
		for n in 2:
			var ratio:float=bay.reserve(i) if n==0 else 1.-bay.damage(i)
			var y:=397.+44.*n
			Icons.symbol(c,n,Vector2(x+30,y-7),.71,[F.CYAN,F.MINT][n],indicators[i][n])
			F.text(c,c.bold,x+92,y,249,("%.0f kg    "%(bay.aircraft[i].fuel*ratio) if not n else "")+"%d%%"%roundi(ratio*100.),17,ink,HORIZONTAL_ALIGNMENT_RIGHT)
			c.draw_rect(Rect2(x+18,y+9,324,5),F.STEEL)
			c.draw_rect(Rect2(x+18,y+9,324.*indicators[i][n],5),F.WARM if ratio<.26 else [F.CYAN,F.MINT][n])
	else:F.text(c,c.regular,x+12,422,336,"在机库购入后可部署",17,F.MUTED,HORIZONTAL_ALIGNMENT_CENTER)
