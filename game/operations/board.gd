extends Control

const Catalog = preload("res://operations/catalog.gd")
const Stages = preload("res://career/stages.gd")
const Run = preload("res://career/run.gd")
const Explore = preload("res://menu/explore.gd")
const Film = preload("res://menu/region.gdshader")

var hub
var initial: String
var selected := 0
var variant := 0
var modes: Array[Button] = []
var places: Array[Button] = []
var times: Array[Button] = []
var markers: Array[TextureRect] = []
var records: Array[float] = []
var launch: Button
var art: TextureRect
var goal: Label
var hint: Label
var limit: Label
var bounty: Label
var record: Label
var launch_text: Label
var sector: Label

func setup(menu) -> void:
	hub = menu
	hub.title_bar("飞行任务", "O P E R A T I O N S")
	hub.balance(1080, 38)
	hub.icon(self, "jet", 804, 49, 24, 24, hub.SKY)
	hub.label(self, 840, 38, 224, 46, Profile.catalog[Profile.active].name, 18, hub.INK, hub.bold)
	selected = clampi(Profile.operation, 0, Catalog.TITLES.size()-1)
	variant = clampi(Profile.free_variant, 0, 8)
	initial = "mission" + str(selected)
	for i in Catalog.TITLES.size():
		var b: Button = hub.key_button(self, "mission" + str(i), 46, 116 + i*80, 251, 69,
			Catalog.TITLES[i], Catalog.GLYPHS[i], false, 20)
		modes.append(b)
		if Profile.logbook.operation(i).wins > 0:
			hub.icon(b, "check", 203, 24, 22, 22, hub.SKY)
		b.focus_entered.connect(_select.bind(i))
	# Each variant uses the matching existing flight photograph, with text
	# over the lower gradient. Load one texture at a time on variant change.
	art = TextureRect.new()
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.material = ShaderMaterial.new()
	art.material.shader = Film
	art.material.set_shader_parameter("span", Vector2(914, 284))
	hub.box(self, art, 320, 116, 914, 284)
	var badge = hub.glass(self, 344, 137, 194, 40, 18)
	hub.icon(badge, "cycle", 15, 10, 20, 20, hub.SKY)
	limit = hub.label(badge, 46, 0, 142, 40, "", 17, hub.INK, hub.bold)
	sector = hub.label(self, 350, 285, 852, 34, "", 17, hub.SKY, hub.bold)
	goal = hub.label(self, 349, 316, 862, 58, "", 29, hub.INK, hub.bold)
	for caption in [sector, goal]:
		caption.add_theme_color_override("font_shadow_color", Color(.01, .04, .08, .92))
		caption.add_theme_constant_override("shadow_outline_size", 3)
	for i in 3:
		var area: Button = hub.key_button(self, "sector" + str(i), 320 + 200*i, 416, 188, 52,
			Stages.AREAS[i], "", false, 18)
		var period: Button = hub.key_button(self, "period" + str(i), 320 + 200*i, 479, 188, 52,
			Explore.TIMES[i], "", false, 17)
		places.append(area)
		times.append(period)
		markers.append(hub.icon(period, "check", 154, 16, 19, 19, hub.SKY))
		area.focus_entered.connect(_area.bind(i))
		period.focus_entered.connect(_period.bind(i))
	var rewards = hub.instrument(self, 924, 416, 310, 115)
	hub.icon(rewards, "cr", 23, 21, 24, 24, hub.AMBER)
	hub.icon(rewards, "medal", 23, 69, 24, 24, hub.SKY)
	bounty = hub.label(rewards, 58, 11, 234, 44, "", 18, hub.AMBER, hub.bold)
	record = hub.label(rewards, 58, 58, 234, 44, "", 17, hub.INK, hub.regular)
	hub.line(self, 320, 551, 914, 1, Color(1., 1., 1., .28))
	var controls = hub.glass(self, 320, 571, 588, 94, 18)
	hub.icon(controls, "control", 23, 35, 24, 24, hub.SKY)
	hint = hub.label(controls, 64, 0, 508, 94, "", 17, hub.INK)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	launch = hub.key_button(self, "deploy", 924, 571, 310, 94, "", "", true)
	hub.icon(launch, "launch", 37, 32, 30, 30, hub.DARK)
	launch_text = hub.label(launch, 79, 0, 176, 94, "", 22, hub.DARK, hub.bold)
	hub.icon(launch, "arrow", 252, 34, 26, 26, hub.DARK)
	_set_focus_paths()
	_select(selected)

func _set_focus_paths() -> void:
	var back: Button = hub.buttons.back
	back.focus_neighbor_bottom = back.get_path_to(modes[0])
	for i in modes.size():
		var row := modes[i]
		row.focus_neighbor_top = row.get_path_to(modes[i-1] if i > 0 else back)
		row.focus_neighbor_bottom = row.get_path_to(modes[i+1] if i+1 < modes.size() else launch)
	for i in 3:
		places[i].focus_neighbor_top = places[i].get_path_to(back)
		places[i].focus_neighbor_bottom = places[i].get_path_to(times[i])
		times[i].focus_neighbor_top = times[i].get_path_to(places[i])
		times[i].focus_neighbor_bottom = times[i].get_path_to(launch)
		for row in [places, times]:
			if i > 0:
				row[i].focus_neighbor_left = row[i].get_path_to(row[i-1])
			row[i].focus_neighbor_right = row[i].get_path_to(row[i+1] if i < 2 else launch)
	launch.focus_neighbor_bottom = launch.get_path_to(back)

# Do not offer invented opponents on empty profiles. Read once on demand,
# through the same migration and consistency checks as the in-flight runner.
func _load_records() -> void:
	if not records.is_empty():
		return
	for i in 9:
		var best: float = Profile.record_for(i).time
		var probe := Run.new()
		if Profile.unlocked(i) and best > 0.:
			probe.stage = Stages.get_stage(i)
			probe.isolated = Profile.isolated
			probe.saved_id = "trail_%d_%d_v2" % [i, probe.stage.seed]
			probe._read_best(best)
		records.append(best if probe.record.size() >= 2 else 0.)

func _select(index: int) -> void:
	selected = index
	if index == Catalog.GHOST:
		_load_records()
		if records[variant] <= 0.:
			for i in 9:
				if records[i] > 0.:
					variant = i
					break
	for i in modes.size():
		_mark(modes[i], i == selected)
	var stats: Dictionary = Profile.logbook.operation(selected)
	var reward: int = Profile.logbook.bounty(selected)
	bounty.text = ("首次完成    " if stats.wins == 0 else "完成任务    ") + "+%d CR" % reward
	record.text = "最高分    %d" % stats.best if stats.wins > 0 else "尚未完成"
	goal.text = Catalog.GOALS[selected]
	_update()

func _area(i: int) -> void:
	variant = i * 3 + variant % 3
	if selected == Catalog.GHOST and records[variant] <= 0.:
		for j in 3:
			if records[i * 3 + j] > 0.:
				variant = i * 3 + j
				break
	_update()

func _period(i: int) -> void:
	variant = variant - variant % 3 + i
	_update()

func _mark(button: Button, on: bool) -> void:
	button.get_child(0).material.set_shader_parameter("tint", hub.CLEAR if on else hub.FROST)
	for node in button.get_children():
		if node is Label:
			node.add_theme_color_override("font_color", hub.DARK if on else hub.INK)
		elif node is TextureRect:
			node.modulate = hub.DARK if on else hub.SKY

func _update() -> void:
	var region := floori(variant / 3.)
	var ghost := selected == Catalog.GHOST
	var missing := ghost and records[variant] <= 0.
	for i in 3:
		var index := region * 3 + i
		var text: String = Stages.SORTIES[index][0] if ghost else Explore.TIMES[index]
		times[i].accessibility_name = text
		markers[i].visible = ghost and records[index] > 0.
		times[i].get_child(1).text = text
		_mark(places[i], region == i)
		_mark(times[i], variant % 3 == i)
	for row in modes:
		row.focus_neighbor_right = row.get_path_to(places[region])
	for first in [places[0], times[0]]:
		first.focus_neighbor_left = first.get_path_to(modes[selected])
	launch.focus_neighbor_top = launch.get_path_to(times[variant % 3])
	launch.focus_neighbor_left = launch.get_path_to(modes[selected])
	art.texture = load("res://menu/thumbs/route_%d.jpg" % variant)
	sector.text = Stages.AREAS[region] + "   /   " + (Stages.SORTIES[variant][0] if ghost else Explore.TIMES[variant])
	limit.text = "限时    %d 秒" % Catalog.LIMITS[selected]
	if ghost:
		limit.text = "暂无航迹" if missing else "纪录  " + Stages.duration(records[variant])
	hint.text = "先在生涯完成这条航线，留下个人最佳航迹。" if missing else Catalog.TIPS[selected]
	launch_text.text = "前往生涯航线" if missing else "开始任务"
	launch.accessibility_name = launch_text.text

func act(id: String) -> bool:
	if id.begins_with("mission"):
		_select(int(id.trim_prefix("mission")))
	elif id.begins_with("sector"):
		_area(int(id.trim_prefix("sector")))
	elif id.begins_with("period"):
		_period(int(id.trim_prefix("period")))
	elif id == "deploy":
		if selected == Catalog.GHOST and records[variant] <= 0.:
			hub.show_page("routes", "stage" + str(variant if Profile.unlocked(variant) else 0))
		else:
			hub.launch_operation(selected, variant)
		return true
	else:
		return false
	hub.buttons[id].grab_focus()
	return true

func cycle(direction: int) -> void:
	modes[posmod(selected + direction, modes.size())].grab_focus()
