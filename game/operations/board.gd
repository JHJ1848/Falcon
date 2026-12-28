extends Control

const Catalog = preload("res://operations/catalog.gd")
const Stages = preload("res://career/stages.gd")
const Run = preload("res://career/run.gd")
const Explore = preload("res://menu/explore.gd")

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
var goal: Label
var hint: Label
var limit: Label
var bounty: Label
var record: Label
var launch_text: Label

func setup(menu) -> void:
	hub = menu
	hub.title_bar("飞行任务", "O P E R A T I O N S")
	hub.icon(self, "jet", 1000, 49, 24, 24, hub.SKY)
	hub.label(self, 1036, 38, 198, 46, Profile.catalog[Profile.active].name, 18, hub.INK, hub.bold, HORIZONTAL_ALIGNMENT_RIGHT)
	selected = clampi(Profile.operation, 0, Catalog.TITLES.size()-1)
	variant = clampi(Profile.free_variant, 0, 8)
	initial = "mission" + str(selected)
	for i in Catalog.TITLES.size():
		var b: Button = hub.key_button(self, "mission" + str(i), 46, 134 + i*78, 216, 56,
			Catalog.TITLES[i], Catalog.GLYPHS[i], false, 18)
		modes.append(b)
		if Profile.logbook.operation(i).wins > 0:
			hub.icon(b, "check", 172, 18, 20, 20, hub.SKY)
		b.focus_entered.connect(_select.bind(i))
	# Keep the horizon clear. Only the chosen objective and its controls
	# occupy the lower part of the photograph.
	hub.icon(self, "cycle", 322, 404, 21, 21, hub.SKY)
	limit = hub.label(self, 355, 396, 183, 36, "", 16, hub.SKY, hub.bold)
	hub.icon(self, "cr", 553, 403, 21, 21, hub.AMBER)
	bounty = hub.label(self, 586, 396, 237, 36, "", 16, hub.AMBER, hub.bold)
	hub.icon(self, "medal", 838, 403, 21, 21, hub.SKY)
	record = hub.label(self, 871, 396, 257, 36, "", 16, hub.INK)
	goal = hub.label(self, 320, 433, 914, 50, "", 28, hub.INK, hub.bold)
	hint = hub.label(self, 322, 486, 910, 36, "", 17, hub.MUTED)
	hub.line(self, 320, 538, 914, 1, Color(hub.SKY, .32))
	for i in 3:
		var area: Button = hub.key_button(self, "sector" + str(i), 320 + 200*i, 554, 184, 50,
			Stages.AREAS[i], "", false, 18)
		var period: Button = hub.key_button(self, "period" + str(i), 320 + 200*i, 615, 184, 50,
			Explore.TIMES[i], "", false, 17)
		places.append(area)
		times.append(period)
		markers.append(hub.icon(period, "check", 151, 15, 19, 19, hub.SKY))
		area.focus_entered.connect(_area.bind(i))
		period.focus_entered.connect(_period.bind(i))
	launch = hub.key_button(self, "deploy", 1000, 607, 234, 58, "", "", true)
	hub.icon(launch, "launch", 20, 17, 24, 24, hub.DARK)
	launch_text = hub.label(launch, 55, 0, 132, 58, "", 19, hub.DARK, hub.bold, HORIZONTAL_ALIGNMENT_CENTER)
	hub.icon(launch, "arrow", 193, 18, 22, 22, hub.DARK)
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
	if selected != index:hub.menu_audio.mission(index)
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
	L10n.assign(bounty,("首次完成    " if stats.wins == 0 else "完成任务    ") + "+%d CR" % reward)
	L10n.assign(record,"最高分    %d" % stats.best if stats.wins > 0 else "尚未完成")
	L10n.assign(goal,Catalog.GOALS[selected])
	_update()

func _area(i: int) -> void:
	var previous := variant
	variant = i * 3 + variant % 3
	if selected == Catalog.GHOST and records[variant] <= 0.:
		for j in 3:
			if records[i * 3 + j] > 0.:
				variant = i * 3 + j
				break
	if previous != variant:hub.menu_audio.region()
	_update()

func _period(i: int) -> void:
	if variant % 3 != i:hub.menu_audio.period()
	variant = variant - variant % 3 + i
	_update()

func _mark(button: Button, on: bool) -> void:
	button.get_child(0).material.set_shader_parameter("borderless", not on)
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
		times[i].accessibility_name = L10n.ui(text)
		markers[i].visible = ghost and records[index] > 0.
		L10n.assign(times[i].get_child(1),text)
		_mark(places[i], region == i)
		_mark(times[i], variant % 3 == i)
	for row in modes:
		row.focus_neighbor_right = row.get_path_to(places[region])
	for first in [places[0], times[0]]:
		first.focus_neighbor_left = first.get_path_to(modes[selected])
	launch.focus_neighbor_top = launch.get_path_to(times[variant % 3])
	launch.focus_neighbor_left = launch.get_path_to(modes[selected])
	hub.landscape(variant)
	L10n.assign(limit,"限时    %d 秒" % Catalog.LIMITS[selected])
	if ghost:
		L10n.assign(limit,"暂无航迹" if missing else "纪录  " + Stages.duration(records[variant]))
	refresh_hints()
	L10n.assign(launch_text,"前往生涯航线" if missing else "开始任务")
	launch.accessibility_name = L10n.ui(launch_text.text)

func refresh_hints():
	var missing:bool=selected==Catalog.GHOST and records[variant]<=0.
	L10n.assign(hint,"先在生涯完成这条航线，留下个人最佳航迹。" if missing else Profile.binding_hint(Catalog.tip(selected,hub.using_pad,Profile.touch_hint)))

func act(id: String) -> bool:
	if id.begins_with("mission"):
		_select(int(id.trim_prefix("mission")))
	elif id.begins_with("sector"):
		_area(int(id.trim_prefix("sector")))
	elif id.begins_with("period"):
		_period(int(id.trim_prefix("period")))
	elif id == "deploy":
		if selected == Catalog.GHOST and records[variant] <= 0.:
			hub.menu_audio.replan()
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
