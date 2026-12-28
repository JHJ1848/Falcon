extends SceneTree
## From the project root after import, use an absolute script path.
## godot --headless --path game --script <absolute-path-to-check.gd> -- --career-sim
## Exercises the real hangar and profile with no screen capture or player save.
var profile
var menu
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func verify(condition:bool, label:String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)

func run() -> void:
	profile = root.get_node("Profile")
	if DisplayServer.get_name()!="headless" or not OS.get_cmdline_user_args().has("--career-sim") or not profile.isolated:
		push_error("Requires --headless and -- --career-sim")
		quit(2)
		return
	profile.owned = [true,true,true]
	profile.muted = true
	profile.active = 0
	profile.credits = 5000000
	profile.return_page = "bay"
	menu = load("res://menu/Menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	menu.set_process(false)
	menu.view.set_process(false)
	await process_frame
	test_cancellation()
	for frame in 3:
		menu.act("plane"+str(frame))
		menu.view.set_process(false)
		await process_frame
		test_aircraft(frame)
		await process_frame
	await test_reload()
	menu.free()
	await process_frame
	print("Hangar checks ", checks-failures, "/", checks, "  failures ", failures)
	quit(int(failures>0))

func advance(seconds:float) -> void:
	while seconds>.000001:
		var dt := minf(1./30.,seconds)
		menu.bench.advance(dt)
		menu.view._process(dt)
		seconds -= dt

func button(down:bool, target:String="upgrade") -> void:
	var event := InputEventMouseButton.new()
	event.position = menu.buttons[target].get_global_rect().get_center()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	root.push_input(event,true)

func test_cancellation() -> void:
	var balance:int = profile.credits
	verify(not menu.tray.visible and not menu.buttons.upgrade.is_visible_in_tree(),"hangar opens on aircraft")
	button(true)
	advance(1.)
	button(false)
	verify(profile.credits==balance and menu.bench.gesture.is_empty(),"hidden upgrade cannot charge")
	menu.act("slot0")
	verify(menu.tray.visible,"selected component opens details")
	for reason in ["release","leave","resize","switch","focus","preview","clean","fold"]:
		button(true)
		advance(.85)
		verify(menu.view.charge>.9 and menu.view.charge==menu.bench.fill,"synchronised "+reason)
		match reason:
			"release":button(false)
			"leave":
				var motion := InputEventMouseMotion.new()
				motion.position = Vector2.ZERO
				motion.button_mask = MOUSE_BUTTON_MASK_LEFT
				root.push_input(motion,true)
			"resize":menu.layout()
			"switch":menu.act("slot1")
			"focus":menu._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
			"preview":menu.act("test_mode")
			"fold":menu.act("details")
			"clean":
				menu.bench.toggle_instruments()
				button(true)
		advance(1.1)
		button(false)
		verify(profile.credits==balance and menu.bench.fill==0. and menu.bench.gesture.is_empty(),"cancel "+reason)
		if menu.view.clean:menu.bench.toggle_instruments()
		menu.act("slot0")
	button(true)
	advance(.77)
	profile.credits = 0
	advance(.33)
	button(false)
	verify(profile.credits==0 and profile.levels[0][0]==1 and menu.buttons.upgrade.disabled,"changed balance")
	profile.credits = balance
	for slot in 8:
		menu.act("slot"+str(slot))
		var cycle = menu.view.demo
		for mode in cycle.MODES[slot].size():
			if mode>0:menu.act("test_mode")
			advance(1.86)
			verify(cycle.run and cycle.mode==mode and cycle.power[slot]>.0,"preview %d/%d"%[slot,mode])
			if slot==2 and mode==3:verify(menu.view.units[2].readout().begins_with("减速板"),"brake readout")
		button(true,"test")
		advance(7.)
		verify(cycle.run and cycle.latched and profile.credits==balance,"sustain %d"%slot)
		button(false,"test")
		advance(1.)
		verify(not cycle.run and cycle.activity[slot]==0.,"release %d"%slot)

func structure(unit:Node3D) -> Array:
	# Bounds and instance counts catch accidental colour-only hardware upgrades.
	var parts := []
	for node in unit.find_children("*","GeometryInstance3D",true,false):
		if node.has_meta("no_scan"):continue
		if node is MeshInstance3D and node.mesh:
			parts.append([node.mesh.get_aabb(),node.mesh.get_surface_count()])
		elif node is MultiMeshInstance3D and node.multimesh and node.multimesh.mesh:
			parts.append([node.multimesh.mesh.get_aabb(),node.multimesh.instance_count])
	return parts

func test_aircraft(frame:int) -> void:
	var view = menu.view
	var units:Array = view.units.duplicate()
	for livery in profile.PAINT_NAMES.size():
		view.show_paint(livery,18+frame)
		verify(view.units==units and view.shown_paint==livery and view.shown_serial==18+frame,"paint %d/%d"%[frame,livery])
	view.refinish()
	var limit:int=profile.Design.max_level(frame)
	for level in range(1,limit+1):
		for slot in 8:
			var id := "%d / %d / %d"%[frame,level,slot]
			menu.act("slot"+str(slot))
			var before := structure(view.units[slot])
			advance(.85)
			verify(view.installed_levels[slot]==level and not before.is_empty() and not view.highlighted.is_empty(),"model "+id)
			verify(view.testing() and view.demo.activity[slot]>.0,"motion "+id)
			var prev:int = profile.credits
			if level==limit:
				button(true)
				advance(1.)
				button(false)
				verify(menu.buttons.upgrade.disabled and profile.credits==prev,"maximum "+id)
				continue
			var cost:int = profile.row(frame,slot).cr
			var levels:Array = profile.levels[frame].duplicate()
			levels[slot] += 1
			units = view.units.duplicate()
			button(true)
			advance(.89)
			verify(prev==profile.credits and view.charge>.98,"threshold "+id)
			advance(.02)
			verify(prev-cost==profile.credits and profile.levels[frame]==levels and view.installed_levels[slot]==level,"commit "+id)
			advance(.93)
			verify(view.installed_levels==levels and view.units[slot].visible,"install "+id)
			for i in 8:
				if i!=slot:verify(units[i]==view.units[i],"independent "+id)
			advance(2.32)
			button(false)
			verify(profile.credits==prev-cost and view.fitting<0. and not view.station.visible,"charge once "+id)
			if slot==7:
				for layer in view.surface.materials+view.surface.secondary:
					verify(is_equal_approx(layer.get_shader_parameter("finish"),profile.Design.trim(level+1)),"coating "+id)
			elif level>=5 and slot!=0:
				var key=load("res://fleet/ports.gd").technology(frame,slot)
				verify(view.retro.anchors.has(key) and view.retro.materials[key].get_shader_parameter("grade")==float(level+1),"experimental "+id)
			else:
				verify(before!=structure(view.units[slot]),"hardware "+id)

func test_reload() -> void:
	profile.levels[0] = [5,4,1,5,1,4,3,2]
	profile.levels[1] = [1,2,5,2,6,1,3,5,2,3]
	var levels:Array = profile.levels.duplicate(true)
	var balance:int = profile.credits
	var path := OS.get_cache_dir().path_join("falcon-hangar-%d-%d.cfg"%[OS.get_process_id(),Time.get_ticks_usec()])
	var saved:bool = not FileAccess.file_exists(path) and profile.save_to(path)
	verify(saved,"isolated save")
	if not saved:return
	profile.restore("")
	profile.restore(path)
	verify(DirAccess.remove_absolute(path)==OK,"test cleanup")
	verify(profile.levels==levels and profile.credits==balance,"restore")
	for frame in [1,0,2]:
		menu.act("plane"+str(frame))
		menu.view.set_process(false)
		await process_frame
		verify(profile.active==frame and menu.view.installed_levels==levels[frame],"reload %d"%frame)
