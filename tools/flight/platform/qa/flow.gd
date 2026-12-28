extends Node
var failures:=0
var checks:=0

func expect(ok:bool,why:String):
	checks+=1
	if not ok:
		failures+=1
		print("FAIL ",why)
	else:print("OK ",why)

func _ready():
	run.call_deferred()

func run():
	var start:=Time.get_ticks_msec()
	while Wings.wire.checking and Time.get_ticks_msec()-start<6000:await get_tree().process_frame
	expect(Wings.wire.online,"signed local channel")
	expect(Wings.db.modules.size()>=9,"complete catalog")
	print("PROFILE ",OS.get_user_data_dir())
	if OS.get_cmdline_user_args().has("--fast-mount"):
		for key in ["deck","wing1","airspace"]:
			var path:=ProjectSettings.globalize_path("res://../../Windows/Depot/"+key+".pck").simplify_path()
			expect(ProjectSettings.load_resource_pack(path,false),"pack "+key)
		var scene:=load("res://packs/airspace/r1/refit/P2.tscn") as PackedScene
		if scene and scene.can_instantiate():
			Wings.active="airspace"
			var inst=scene.instantiate()
			Wings.active_scene=inst
			get_tree().change_scene_to_node(inst)
			await get_tree().scene_changed
			await get_tree().process_frame
			expect(inst.get("premium_ready")==true,"P2 initialized")
			if inst.has_method("close_player"):
				inst.release_scene()
		else:expect(false,"P2 available")
	else:
		var suite=load(get_script().resource_path.get_base_dir().path_join("journey.gd")).new()
		add_child(suite)
		await suite.exercise(self)
	print("LAB RESULT ",checks," checks / ",failures," failures")
	if failures==0 and get_tree().current_scene and get_tree().current_scene.has_method("shutdown"):
		get_tree().current_scene.shutdown()
	else:get_tree().quit(1 if failures else 0)
