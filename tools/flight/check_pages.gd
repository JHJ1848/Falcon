extends SceneTree
## Time actual menu dispatch, loader frames and return visits on a private profile.
var menu
var profile
var dest:=""
var errors:=0

func _initialize():call_deferred("_start")
func check(ok:bool,what:String):
	if ok:return
	push_error(what)
	errors+=1
func _start():
	profile=root.get_node("Profile")
	if not profile.isolated or not OS.get_cmdline_user_args().has("--career-sim"):
		quit(2)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--evidence="):
			dest=arg.trim_prefix("--evidence=")
			DirAccess.make_dir_recursive_absolute(dest)
	profile.muted=true
	profile.owned=[true,true,true]
	profile.active=2
	profile.levels[2].fill(7)
	profile.graphics=1
	profile.last_part=0
	change_scene_to_file("res://menu/Menu.tscn")
	await scene_changed
	menu=current_scene
	if not menu.has_method("act"):
		quit(1)
		return
	await process_frame
	await visit("bay","bay","bay")
	await visit("workshop","workshop","workshop")
	await visit("back","bay","return")
	await visit("fleet","fleet","fleet")
	await visit("back","home")
	await visit("operations","operations","ops")
	await visit("back","home")
	await visit("pilot","pilot","log")
	await visit("back","home")
	await visit("bay","bay","repeat")
	await check_station_input()
	menu.act("back")
	await menu.prefetch.drain()
	menu.queue_free()
	for i in 8:await process_frame
	print("PAGES / ",errors," failures")
	quit(1 if errors else 0)

# A reused 3D view can cover the panel even when dispatch through menu.act works.
func check_station_input():
	if DisplayServer.get_name()=="headless":return
	for id in ["slot2","slot0"]:
		var button:Button=menu.buttons[id]
		var pointer:=InputEventMouseMotion.new()
		pointer.position=button.get_global_rect().get_center()
		root.push_input(pointer,true)
		check(root.gui_get_hovered_control()==button,id+" must be above the aircraft preview")
		for down in [true,false]:
			var click:=InputEventMouseButton.new()
			click.position=pointer.position
			click.button_index=MOUSE_BUTTON_LEFT
			click.pressed=down
			root.push_input(click,true)
		for n in 4:await process_frame
		check(menu.part==int(id.right(1)),id+" selected by click")

func snap(key:String):
	if not dest or key.is_empty() or DisplayServer.get_name()=="headless":return
	root.get_texture().get_image().save_png(dest.path_join(key+".png"))

func visit(id:String,goal:String,key:=""):
	var t:=Time.get_ticks_usec()
	menu.act(id)
	var dispatch:=Time.get_ticks_usec()-t
	var last:=t
	var worst:=0
	var index:=0
	var busy:=true
	for n in 480:
		await process_frame
		var at:=Time.get_ticks_usec()
		if at-last>41000:print("MARK ",id," ",index," -> ",int((at-last)/1000)," ms / ",menu.page," / ",menu.models.parked.assembled if menu.models.parked else -1)
		worst=maxi(worst,at-last)
		last=at
		index=n+1
		busy=menu.page!=goal or not menu.pending_bay.is_empty() or menu.get("transferring")==true
		if not busy and goal=="workshop":busy=not menu.board.jig.ready
		if not busy:break
		if n==3 and goal=="bay" and key=="bay" and "--inspect" in OS.get_cmdline_user_args():snap("handoff")
	check(not busy,goal+" completes")
	for i in 3:
		await process_frame
		var now:=Time.get_ticks_usec()
		worst=maxi(worst,now-last)
		last=now
	print("OPEN ",id," -> ",goal," callback %.2f ms / %d frames / settle %.2f ms / max %.2f ms"%[dispatch*.001,index,(last-t)*.001,worst*.001])
	for i in 12:await process_frame
	snap(key)
