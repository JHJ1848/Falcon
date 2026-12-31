extends Node3D

const Catalog = preload("res://operations/catalog.gd")
const Display = preload("res://operations/display.gd")
const Pursuit = preload("res://operations/pursuit.gd")
const Shadow = preload("res://operations/shadow.gd")
const Wing = preload("res://operations/wing.gd")
const Recon = preload("res://operations/camera.gd")

const Tally=preload("res://career/tally.gd")
var tally:=Tally.new()
var game
var id := -1
var elapsed := 0.
var limit := 0.
var score := 0
var finished := false
var target := Vector3.INF
var progress := 0.
var headline := ""
var cue := ""
var good := false
var toast := ""
var toast_until := -1.
var warning := false
var display: Control
var wing
var camera
var intel
var passages: Array = []
var checkpoint := 0
var faults := false
var tricks := 0
var variety := 0
var combo := 0
var last_trick := -20.
var joined := 0.
var synced := 0.
var streak := 0.
var grace := 0.
var _points := 0.
var _previous := Vector3.INF
var _next_read := 0.
var _reported_ready := false
var _reported_turn := false
var _reported_lost := false

# The session owns the aircraft, world contacts, rewards and settlement. A
# fresh attempt can reuse the same landscape (and the same collision index).
func begin(session, mission: int) -> void:
	_detach()
	game = session
	id = mission
	limit = Catalog.LIMITS[id]
	elapsed = 0.
	score = 0
	finished = false
	_previous = Vector3.INF
	target = Vector3.INF
	progress = 0.
	_points = 0.
	_next_read = 0.
	toast_until = -1.
	good = false
	wing = null
	camera = null
	intel = null
	checkpoint = 0
	faults = false
	tricks = 0
	variety = 0
	combo = 0
	last_trick = -20.
	joined = 0.
	synced = 0.
	_reported_ready = false
	_reported_turn = false
	_reported_lost = false
	streak = 0.
	grace = 0.
	headline = ""
	cue = ""
	match id:
		Catalog.PASSAGE:
			passages = game.valley.get_meta(&"slalom", [])
		Catalog.GHOST, Catalog.FORMATION:
			wing = Wing.new()
			add_child(wing)
			wing.create(game, id == Catalog.GHOST)
			if id == Catalog.GHOST and game.run.record.size() >= 2:
				limit = game.run.record[-1].w
		Catalog.PURSUIT:
			wing = Pursuit.new()
			add_child(wing)
			wing.setup(game)
		Catalog.RECON, Catalog.SHADOW:
			camera = Recon.new()
			if game.run.marks.size() >= Catalog.SITES:
				camera.select(game.run.marks)
			if id == Catalog.SHADOW:
				intel = Shadow.new()
				intel.setup(game,camera)
	if is_instance_valid(game.hud):
		display = Display.new()
		game.hud.add_child(display)
		display.setup(self)

func _detach() -> void:
	for node in [display, wing]:
		if is_instance_valid(node):
			node.hide()
			node.queue_free()
	display = null

func _exit_tree() -> void:
	_detach()

# Called only after crossing the actual starting line. Ground roll and
# pre-flight time are never charged to the operation.
func step(dt: float) -> void:
	if finished or id < 0 or dt <= 0.:
		return
	var p = game.pilot
	if p.failed:
		abort("战机损毁")
		return
	elapsed += dt
	if not _previous.is_finite():
		_previous = p.actual
	var readout := elapsed >= _next_read
	if readout:
		_next_read = elapsed + .05
	match id:
		Catalog.LOW:
			_low(p, dt, readout)
		Catalog.PASSAGE:
			_passage(p, readout)
		Catalog.AEROBATICS:
			if readout:
				_tricks()
		Catalog.EMERGENCY:
			_emergency(p, readout)
		Catalog.FORMATION:
			_formation(p, dt, readout)
		Catalog.GHOST:
			_race(p, dt, readout)
		Catalog.RECON, Catalog.SHADOW:
			_scout(dt, readout)
		Catalog.PURSUIT:
			wing.step(dt,readout)
			progress = wing.progress
			target = wing.target
			good = wing.good
			headline = wing.headline
			cue = wing.cue
			var gain: int = wing.score-score
			if gain>0:
				score = wing.score
				tally.award("信号跟踪",gain,0,Tally.Cue.STREAM)
			if wing.status > 0:_win(wing.detail)
			elif wing.status < 0:abort(wing.detail)
	if finished:
		return
	_previous = p.actual
	if id != Catalog.GHOST and elapsed >= limit:
		abort("任务超时")
	elif is_instance_valid(display):
		display.queue_redraw()

func _low(p, dt: float, readout: bool) -> void:
	var height: float = p.actual.y - game.valley.ground_y(p.actual)
	good = height > 0. and height <= 30. and p.speed >= 135. and not p.stalling
	if good:
		grace = 0.
		streak += dt
		var ground_factor := 1. + 1.2 * (1.-height/30.)
		var speed_factor := clampf(p.speed / 145., .9, 1.85)
		_points += 61. * ground_factor * speed_factor * (1. + minf(1., streak/9.)) * dt
		tally.award("低空飞行",floori(_points)-score,0,Tally.Cue.STREAM)
		score = floori(_points)
		progress = minf(1., _points / Catalog.LOW_GOAL)
		if score >= Catalog.LOW_GOAL:
			_win("低空连击 %.1f 秒" % streak)
			return
	else:
		grace += dt
		if grace > .55:
			streak = 0.
	if readout:
		headline = "%d / %d 分    ×%.1f" % [score, Catalog.LOW_GOAL, 1. + minf(1.,streak/9.)]
		if height > 30.:
			cue = "降低高度    %.0f / 30 米" % height
		elif p.speed < 135.:
			cue = "加速至 486 km/h"
		else:
			cue = "离地 %.1f 米    连续 %.1f 秒" % [maxf(0.,height), streak]

func _passage(p, readout: bool) -> void:
	if checkpoint >= passages.size():
		abort("未加载穿梭航线")
		return
	var portal: Dictionary = passages[checkpoint]
	target = portal.pos
	var axes: Basis = portal.frame
	var before := axes.transposed() * (_previous - target)
	var now: Vector3 = axes.transposed() * (p.actual - target)
	var radius: Vector2 = portal.radius
	var nose: Vector3 = axes.transposed() * p.heading
	var intercept := now + nose * maxf(0.,now.z) / maxf(.01,-nose.z)
	good = nose.z < 0. and absf(intercept.x) < radius.x and absf(intercept.y) < radius.y
	if before.z > 0. and now.z <= 0.:
		# Solve the plane crossing, not just proximity on the current tick.
		var hit := before.lerp(now, before.z / (before.z - now.z))
		var offset := Vector2(hit.x, hit.y) / radius
		if absf(offset.x) > 1. or absf(offset.y) > 1.:
			abort("错过" + portal.title)
			return
		var precision := 1. - minf(1., offset.length())
		var gain := 650 + roundi(precision*510. + clampf(p.speed-125., 0., 120.)*2.)
		score += gain
		tally.award(portal.title,gain,checkpoint+1,Tally.Cue.PRECISE if precision>.78 else Tally.Cue.LINK)
		checkpoint += 1
		progress = float(checkpoint)/passages.size()
		if checkpoint == passages.size():
			_win("全程穿越    %d / %d" % [checkpoint, checkpoint])
			return
		target = passages[checkpoint].pos
		readout = true
	elif now.z < -110.:
		abort("错过" + portal.title)
		return
	if readout:
		headline = "%d / %d    %s" % [checkpoint+1, passages.size(), passages[checkpoint].title]
		cue = "对准通道    %.0f 米" % p.actual.distance_to(target)

func _tricks() -> void:
	progress = minf(1., minf(variety / 3., score / float(Catalog.TRICK_GOAL)))
	headline = "%d / 3 种    %d 分" % [mini(variety,3),score]
	good = elapsed - last_trick <= 12.
	var names := PackedStringArray()
	for i in 4:
		if (tricks & (1 << i)) == 0:
			names.append(str(i+1) + " " + Catalog.TRICKS[i])
	cue = "   ".join(names) if not names.is_empty() else "连续机动    ×%d" % combo

# The flight controller emits this only after a completed manoeuvre. Holding
# the input or restarting an interrupted manoeuvre never yields a score.
func trick(kind: int, quality: float = 1.) -> void:
	if id != Catalog.AEROBATICS or finished or elapsed <= 0. or kind < 0 or kind > 3 or game.pilot.failed:
		return
	var unique := (tricks & (1 << kind)) == 0
	if unique:
		tricks |= 1 << kind
		variety += 1
	combo = mini(combo+1, 4) if unique and elapsed-last_trick <= 12. else 1
	last_trick = elapsed
	var base := 880. + 490. * clampf(quality,0.,1.)
	var gain := roundi(base * (1.+.12*(combo-1)) * (1. if unique else .18))
	score += gain
	tally.award(Catalog.TRICKS[kind],gain,combo,Tally.Cue.PRECISE)
	_tricks()
	if variety >= 3 and score >= Catalog.TRICK_GOAL:
		_win("%d 种特技    %d 连击" % [variety,combo])

func _emergency(p, readout: bool) -> void:
	if not faults and elapsed >= 5.:
		faults = true
		game.trigger_emergency()
		_note("左侧发动机失效，立即返场", true)
		readout = true
	if not readout:
		return
	if not faults:
		headline = "应急演练    %d 秒" % ceili(5.-elapsed)
		cue = "准备单发返场"
		return
	target = game.airfield.landing_target()
	var range_m: float = target.distance_to(p.actual)
	progress = .9 * (1. - clampf(range_m/3500., 0., 1.))
	headline = "返场    %.2f km    %.0f kg" % [range_m*.001,2.*p.engine.fuel_kg]
	good = game.airfield.gear >= .96
	if not game.airfield.guidance:
		cue = "轻触进近打开引导" if Profile.touch_ui else "I   开启进近引导"
	elif range_m > 1600.:
		cue = "跟随进近引导，保留燃油"
	elif not good:
		cue = "轻触起落架放轮" if Profile.touch_ui else "L   放下起落架"
	else:
		cue = "放下襟翼，按住制动" if Profile.touch_ui else "N   襟翼     Ctrl   减速"

# The airfield calls this after a valid touchdown and full stop, not on
# initial wheel contact. Use the recorded impact values, not parked values.
func landed(vertical_speed: float, bank: float) -> void:
	if id != Catalog.EMERGENCY or not faults or finished or game.pilot.failed:
		return
	var sink := absf(vertical_speed)
	var tilt := absf(rad_to_deg(bank))
	var softness := 1. - clampf(sink/7.,0.,1.)
	var level := 1. - clampf(tilt/16.,0.,1.)
	score = 3100 + roundi(softness*2280. + level*1520. + clampf(game.pilot.engine.fuel_kg*3.,0.,960.))
	tally.award("安全着陆",score,0,Tally.Cue.SURGE)
	_win("接地    %.1f m/s    倾角 %.1f°" % [sink,tilt])

func _formation(p, dt: float, readout: bool) -> void:
	if not wing.active:
		game.radio.say("join")
	wing.lead(p, game.valley, dt)
	var distance: float = wing.position.distance_to(p.actual)
	if distance < 13.:
		abort("与领机间距过小")
		return
	if wing.lost >= 8. or wing.cleared:
		abort("脱离编队")
		return
	target = wing.station
	good = wing.aligned and distance >= 31.
	if wing.lost >= 2.5 and not _reported_lost:
		_reported_lost = true
		_reported_ready = false
		game.radio.say("break")
	if good:
		if joined < Catalog.JOIN_TIME:
			_points += dt * (191. + wing.fidelity * 184.)
		joined = minf(Catalog.JOIN_TIME,joined + dt)
		if wing.banking and synced < Catalog.TURN_TIME:
			_points += dt * (466. + wing.fidelity * 258.)
			synced = minf(Catalog.TURN_TIME,synced + dt)
		if joined >= 1.8 and not _reported_ready:
			_reported_ready = true
			_reported_lost = false
			game.radio.say("ready")
		elif joined >= 5. and synced >= 1. and not _reported_turn:
			_reported_turn = true
			game.radio.say("sync")
		tally.award("同步转弯" if wing.banking else "编队飞行",floori(_points)-score,0,Tally.Cue.STREAM)
		score = floori(_points)
		progress = .72*joined/Catalog.JOIN_TIME + .28*synced/Catalog.TURN_TIME
		if joined >= Catalog.JOIN_TIME and synced >= Catalog.TURN_TIME:
			_win("编队 12 秒    同步转弯 2 秒")
			return
	if readout:
		headline = "队形 %.1f / 12    转弯 %.1f / 2" % [joined,synced]
		if wing.lost > 0.:
			cue = "即将脱队    %.1f 秒" % (8.-wing.lost)
		elif distance < 31.:
			cue = "距离过近，立即减速"
		elif not good:
			var error: Vector3 = wing.error
			if absf(error.y) > 37.:
				cue = "降低高度" if error.y > 0. else "爬升接近领机"
			elif absf(error.x) > 48.:
				cue = "向左靠拢" if error.x > 0. else "向右靠拢"
			elif absf(error.z) > 68.:
				cue = "加速追赶" if error.z > 0. else "减速回到领机后方"
			else:
				cue = "与领机保持同向"
		elif absf(wing.bank) > .2 and synced < Catalog.TURN_TIME:
			cue = ("同步右转" if wing.bank > 0. else "同步左转") + "    %.0f°" % absf(rad_to_deg(wing.bank))
		else:
			cue = "保持队形    距离 %.0f 米" % distance

func _race(p, dt: float, readout: bool) -> void:
	if game.run.record.size() < 2:
		abort("缺少个人最佳航迹")
		return
	wing.chase(p, game.run.record, dt)
	if p.victory:
		var lead: float = limit - p.clock
		if lead <= .0005:
			abort("未超越历史纪录")
		else:
			score = 3200 + roundi(minf(6500., lead / limit * 24000.))
			tally.award("刷新纪录",score,0,Tally.Cue.SURGE)
			_win("刷新纪录    快 %.2f 秒" % lead)
		return
	if p.clock >= limit:
		abort("幽灵率先抵达终点")
		return
	if readout:
		var delta: float = game.run.delta
		progress = p.progress()
		good = is_finite(delta) and delta <= 0.
		headline = "历史最佳    %.2f 秒" % limit
		cue = "正在对齐航迹" if not is_finite(delta) else ("领先" if good else "落后") + "    %.2f 秒" % absf(delta)

func _scout(dt: float, readout: bool) -> void:
	if camera.sites.is_empty():
		abort("缺少侦察目标")
		return
	if intel:
		intel.step(game,elapsed,dt)
		if intel.exposure>=1.:
			abort("暴露过久，侦察中断")
			return
		if intel.exiting:
			target = intel.crossing if intel.crossing.is_finite() else intel.exits[intel.selected]
			good = not intel.observed
			progress = intel.fraction()
			headline = "情报撤离    %.2f km" % (intel.distance*.001)
			cue = intel.cue()
			if intel.completed>=0:
				var gain: int = intel.payout()
				score += gain
				tally.award("情报送达",gain,0,Tally.Cue.SURGE)
				_win(("低空撤离" if intel.completed==0 else "山脊撤离")+"    "+("最高暴露 %d%%" % roundi(intel.peak*100.)))
			return
	target = camera.sites[camera.site].pos
	var was_ready: bool = camera.ready
	camera.evaluate(game,dt)
	good = camera.ready
	if good and not was_ready:
		game.signals.pulse(-20., 1.36)
	progress = (camera.site + camera.lock / Recon.HOLD)/Catalog.SITES * (.72 if intel else 1.)
	if readout:
		headline = "%d / %d    %s" % [camera.site+1,Catalog.SITES,camera.sites[camera.site].title]
		cue = "降低高度，松开加力" if intel and intel.exposure>.65 and intel.observed and not good else camera.hint

func command(key: int) -> void:
	if not camera or finished or elapsed <= 0.:
		return
	if game.paused or game.pilot.failed:return
	if key == KEY_G and intel:
		if intel.cycle(camera):
			_note("已切换撤离点" if intel.exiting else "已切换侦察目标")
			_scout(0.,true)
		return
	if key != KEY_K or camera.site >= camera.sites.size():
		return
	camera.evaluate(game,0.,true)
	if not camera.ready:
		_note(camera.hint, true)
		return
	var gain := 1520 + roundi(1950.*camera.quality)
	if not camera.expose(game):
		_note("照片写入失败，检查磁盘空间", true)
		return
	score += gain
	tally.award("侦察拍摄",gain,0,Tally.Cue.PRECISE)
	if camera.site == Catalog.SITES:
		if intel:
			intel.start_egress(game,camera.sites.back().pos)
			_note("已获取情报，飞往任一出口")
			_scout(0.,true)
		else:_win("两张侦察照已存入相册")
		return
	_note("照片已存入相册")
	_scout(0.,true)

func _note(text: String, caution := false) -> void:
	toast = text
	warning = caution
	toast_until = elapsed + 1.7
	game.signals.pulse(-15., .71 if caution else 1.24, caution)
	game.controller.tone = .30 if caution else .47

func _win(detail: String) -> void:
	if id != Catalog.GHOST:
		var bonus:=roundi(1450. * clampf(1.-elapsed/limit,0.,1.))
		score+=bonus
		tally.award("时间奖励",bonus)
	progress = 1.
	_complete(true, detail)

func abort(reason: String) -> void:
	_complete(false, reason)

func _complete(won: bool, detail: String) -> void:
	if finished:
		return
	finished = true
	if is_instance_valid(display):
		display.hide()
	game.finish_operation(won, score, detail)
