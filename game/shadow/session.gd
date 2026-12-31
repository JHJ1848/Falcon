extends "res://career/session.gd"

const Tape=preload("res://shadow/tape.gd")
const Echo=preload("res://shadow/echo.gd")
const Pace=preload("res://shadow/pace.gd")
const Contest=preload("res://shadow/contest.gd")
const Lines=preload("res://shadow/lines.gd")
var contest:=Contest.new()
var lines:Lines
var review:=preload("res://shadow/debrief.gd").new()
var mix:=preload("res://shadow/spatial_mix.gd").new()

class ShadowRun extends "res://career/run.gd":
	func _read_best(_best:float):
		pass # The challenge has its own three references.

	func _track(_pilot):
		pass # Tape is the sole recorder for this challenge.

var rival_title:="上局影机"
var opponent:Tape
var capture:Tape
var echo:Echo
var pace:Pace
var lead:=0.
var split:=0.
var deadline:=0.
var flow:=0.
var splits:=PackedFloat32Array()
var _ahead:=false
var _approach:=false
var _finish_call:=false
var rival_finished:=false
var _air_start:=false
var race_time:=0.
var prelaunch:=0.
var _started:=false
var _race_offset:=0.
var _starting:=false

func select_flight():
	Profile.manual=true
	Profile.operation=-1
	HUD=preload("res://shadow/hud.gd")
	pilot=FreePilot.new()
	stage=_new_route(Tape.ROUTE,false)

func _new_route(_id:int,_automatic:bool)->Dictionary:
	run=ShadowRun.new()
	var route:=Stages.get_stage(Tape.ROUTE)
	route.name="追影归航"
	route.launch_timed=true
	route.shadow=true
	route.quota=0 # Race mode has no campaign beacon objective.
	return route

func create_panel():
	return preload("res://shadow/panel.gd").new()

func _begin_leg(perk:String,from_checkpoint:=false):
	_starting=true
	review.begin(capture!=null)
	if not mix.rig:mix.bind(soundstage)
	mix.reset()
	pace=Pace.new()
	flow=0.
	_ahead=false
	_approach=false
	_finish_call=false
	rival_finished=false
	splits.clear()
	super._begin_leg(perk,from_checkpoint)
	if _air_start and not airfield.enroute:airfield.fast_start()
	_starting=false
	_arm_shadow(not airfield.enroute)

func route_started():
	super.route_started()
	run.notice="" # The timer already started on the deck.
	# The original Enter / gamepad fast-start command can be used on deck.
	# A flying start has its own opponent, so it cannot beat a launch by skipping it.
	if not _starting and capture and capture.deck_start and airfield._shuttle_time<0.:
		_air_start=true
		_arm_shadow(false)

func _arm_shadow(on_deck:bool):
	if is_instance_valid(echo):
		echo.hide()
		echo.queue_free()
		echo=null
	capture=Tape.new()
	capture.aircraft=airframe
	capture.deck_start=on_deck
	lines=Lines.new()
	lines.setup(pilot,valley)
	opponent=contest.arm(on_deck,airframe,pilot.destination)
	rival_title=Contest.NAMES[contest.mode] if opponent else "首趟记录"
	lead=Tape.LEADS[Tape.tier] if opponent else 0.
	deadline=opponent.time()-lead if opponent else 0.
	split=-lead
	race_time=0.
	_started=not on_deck
	prelaunch=lead if on_deck else 0.
	_race_offset=recording._clock
	if opponent:
		echo=Echo.new()
		add_child(echo)
		echo.mount(opponent)
		if not on_deck:echo.follow(lead,pilot.actual)
	capture.sample(pilot,_frame(),0.)
	run.notice=""
	run.notice_age=99.
	run.race_points=false
	if on_deck:
		var cue:="影机提前 %.2f 秒"%lead if lead>0. else "同步起飞"
		airfield.tip(cue if opponent else "首趟记录    从推进开始计时",3.)
	else:recording.mark("追影归航",0.)

func _frame()->Basis:
	if pilot.systems.trick>=0:return pilot.systems.body
	return flight_axes()*Basis(Vector3.BACK,-pilot.bank)*Basis(Vector3.RIGHT,pilot.alpha)

func can_recover()->bool:
	return false

func reset(_auto:bool):
	review.log_attempt(self,"restart")
	super.reset(false)

func release_scene():
	review.log_attempt(self,"exit")
	super.release_scene()

func _input(e):
	if Profile.interrupted:return
	if is_node_ready() and not (leaving or paused or transition or overlay.visible) and flight_input.enabled and lines and lines.available(pilot):
		var key:bool=e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_G
		var pad:bool=e is InputEventJoypadButton and e.pressed and e.button_index==JOY_BUTTON_RIGHT_STICK and not controller.modifier
		var tap:bool=e is InputEventScreenTouch and e.pressed and Profile.touch_ui and hud.visible and not Profile.hud_off and hud.route_rect().has_point(e.position)
		if key or pad or tap:
			observe_device(e)
			lines.toggle(pilot)
			signals.pulse(-18.,1.42 if lines.selected else .91)
			get_viewport().set_input_as_handled()
			return
	super._input(e)

func action(id:String):
	if id=="demo":return
	if id in ["rival0","rival1","rival2"]:
		var slot:=id.right(1).to_int()
		if result_shown and not leaving and not transition and contest.available(slot):
			Contest.choice=slot
			overlay.show_result(report)
			overlay.buttons[id].grab_focus()
		return
	if id in ["lead0","lead1","lead2","lead3"]:
		if not result_shown or leaving or transition:return
		Tape.tier=id.right(1).to_int()
		reset(false)
		return
	super.action(id)

func _simulate(command:Vector4):
	if not _started:
		if command.w<.60 and pilot.throttle_trim<.60:
			super._simulate(command)
			return
		_started=true
		_race_offset=recording._clock
		recording.mark("追影归航",0.)
	review.start()
	if prelaunch>0.:
		# The carrier holds the player's shuttle while the recorded jet departs.
		# No fuel, heat or race time is charged for the compulsory delay.
		prelaunch=maxf(0.,prelaunch-STEP)
		if prelaunch<.00001:prelaunch=0.
		return
	var band:=pace.band
	var passed:int=pilot.passed
	if airfield.enroute:command=pace.filter_command(pilot,command,STEP)
	super._simulate(command)
	race_time+=STEP
	if pilot.failed:return
	if pilot.victory or race_time*Tape.HZ+.0001>=capture.points.size():
		capture.sample(pilot,_frame(),race_time,pilot.victory)
	if not airfield.enroute:return
	var ground:float=valley.ground_y(pilot.actual)
	pace.advance(pilot,ground,STEP,command.w)
	review.sample(pilot,ground,pace,STEP)
	if lines.advance(pilot,pace):
		signals.pulse(-11.,1.24)
		recording.mark("掠海穿越",1.8)
		run.announce("掠海通过    加力补能")
	mix.feedback(pace,viewmode in [2,4])
	if opponent:
		split=opponent.split(pilot.actual,pilot.destination)-lead-race_time
		rival_finished=race_time>=deadline
		if pilot.victory:split=deadline-race_time
		if (not _ahead and split>.025) or (_ahead and split<-.08):
			var idx:=mini(floori((race_time+lead)*Tape.HZ),opponent.points.size()-1)
			mix.pass_by(race_time,pilot.actual.distance_to(opponent.position(idx)),viewmode in [2,4])
		if not _ahead and split>.025:
			_ahead=true
			review.passes.append(pilot.progress())
			recording.mark("反超影机",2.)
			signals.pulse(-11.,1.55)
			controller.tone=.54
			run.announce("已反超    守住领先")
		elif _ahead and split<-.08:
			_ahead=false
			review.counters+=1
			recording.mark("影机再次领先",1.8)
			run.announce("影机再次领先")
		if not _finish_call and rival_finished and not pilot.victory:
			_finish_call=true
			run.announce("影机已归航    飞完本趟留下新航迹")
	if pilot.passed>passed:
		signals.pulse(-16.,1.06+.07*pilot.passed)
	if pace.band>band and pace.band==3:
		recording.mark("三级增压",1.5)
		signals.pulse(-14.,1.38)
	if not _approach and pilot.progress()>.78:
		_approach=true
		recording.mark("最后冲刺",2.)
	# Compare both paths at the same remaining range, not just along -Z.
	while splits.size()<3 and pilot.progress()>=.25*float(splits.size()+1):
		splits.append(split if opponent else race_time)
		review.mark(splits[-1]+lead if opponent else race_time)

func _process(dt):
	super._process(dt)
	if not is_instance_valid(echo) or leaving:return
	if recording.active:
		var stamp:float=recording.cursor-_race_offset
		if not capture.deck_start:stamp+=lead
		echo.follow(stamp if _started else -1.,cam.global_position)
	elif pilot.victory or pilot.failed or not _started:
		echo.hide()
	else:
		echo.follow(race_time+lead-prelaunch,pilot.actual)
	if not paused and not recording.active and not transition and not Profile.interrupted:mix.follow(self,dt)

func update_camera(axes:Basis):
	super.update_camera(axes)
	if not pace or not airfield or not airfield.enroute:return
	# Let the shared flight lens own FOV, motion streaks and its off switch
	# when present. The v0.1.1 flight host still needs the local effect.
	if not "speed_lens" in self:
		var demand:=smoothstep(173.,288.,pilot.speed) if Profile.sway and not Profile.still else 0.
		flow=lerpf(flow,demand,1.-exp(-get_process_delta_time()*4.5))
		if viewmode==0:cam.fov+=7.*flow
		elif viewmode==4:cam.fov+=3.*flow
	if Profile.shake and not Profile.still and pace.buffeting and viewmode in [0,4]:
		cam.rotate_object_local(Vector3.RIGHT,.0023*pace.strain*sin(pilot.clock*58.))

func _settle(arrived:bool,reason:String):
	if not report.is_empty():return
	_release_standby()
	var first:=opponent==null
	var personal:=contest.personal
	var completed:bool=arrived and race_time<=Tape.MAX_SECONDS
	var margin:=roundi(deadline/STEP)-roundi(race_time/STEP) if not first else 0
	var faster:bool=completed and margin>0
	var result:=reason
	var saved:=false
	if completed:
		review.mark(margin*STEP+lead if not first else race_time)
		saved=contest.save(capture,race_time,pilot.destination)
		result="首趟航迹已记录" if first else ("领先影机归航" if faster else "影机先到")
		if not first and margin==0:result="同时抵达"
		if not saved:result="航迹未能写入磁盘"
	elif arrived:result="超过 180 秒    未更新航迹"
	var target:=contest.target(Tape.tier)
	var summary:Dictionary=Profile.settle_shadow(run.uid,completed,faster,Tape.tier,race_time,pace.distance,target)
	report={"won":faster,"arrived":completed,"first":first,"reason":result,"seconds":race_time,
		"best":completed and personal>0. and roundi(race_time/STEP)<roundi(personal/STEP),"record":contest.personal,"target":target,
		"saved":saved,"reward":summary.reward,"xp":summary.xp,"delta":margin*STEP if completed else 0.}
	rewarded=true
	payment=summary.reward
	if completed:recording.mark(result,3.)
	review.log_attempt(self,"finish" if completed else ("timeout" if arrived else "impact"))
	if Profile.isolated:print("SHADOW_RESULT ",JSON.stringify(report))
