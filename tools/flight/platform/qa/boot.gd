extends Node
## Loaded by override.cfg only in disposable test copies. It never writes a boot acknowledgment.
func _ready():
	while not get_tree().current_scene:await get_tree().process_frame
	if not OS.get_user_data_dir().replace("\\","/").contains("/test-product-"):return
	var menu=get_tree().current_scene
	for i in 12:await get_tree().process_frame
	if OS.get_cmdline_user_args().has("--qa-apply"):
		var flow=load(get_script().resource_path.get_base_dir().path_join("journey.gd")).new()
		add_child(flow)
		flow.test=self
		if not await flow.until(func():return Wings.wire.staged() and menu.buttons.channel.visible,6500):
			expect(false,"update action not available")
			return
		await flow.click("channel")
		if not await flow.until(flow.center,5000):
			expect(false,"missing update center")
			return
		await flow.click("primary")
		await flow.click("apply")
		return
	var v:String=Wings.db.host_version
	var latest:bool=menu.buttons.has("resume_module") and menu.buttons.resume_module.visible
	var suffix:="restored" if OS.get_cmdline_user_args().has("--update-failed") else "candidate"
	var d={"version":v,"menu":menu.page,"resume":latest,"proof":Wings.db.chapter.proof}
	Wings.V.save("user://test-"+suffix+".json",d)
	menu.shutdown()
func expect(value:bool,why:String):
	if not value:
		print("FAIL ",why)
		get_tree().quit(1)
