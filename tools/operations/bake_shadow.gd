extends SceneTree
# Only an explicit local bake writes under res://. Re-record after tuning the
# airframes or course. Never load a player profile or alter an existing flight.
const DT:=1./120.

func _initialize():
	call_deferred("_bake")

func _bake():
	var profile=root.get_node("Profile")
	var args:=OS.get_cmdline_user_args()
	if not profile.isolated or not args.has("--bake-shadow") or not OS.has_feature("editor") or DisplayServer.get_name()!="headless":
		quit(2)
		return
	profile.assist=true
	var frames:={}
	for aircraft in 3:
		profile.active=aircraft
		for start in ["deck","air"]:
			profile.quick_start=start=="air"
			change_scene_to_file("res://Shadow.tscn")
			await scene_changed
			var g=current_scene
			g.set_process(false)
			var result:=_flight(g)
			if result.is_empty():
				push_error("Reference did not finish for %d %s"%[aircraft,start])
				g.close_player(1)
				return
			frames["res://shadow/pilot_%s_%d.bin"%[start,aircraft]]=result
			print("STANDARD ",aircraft," ",start," ",snappedf(result.best,.001)," gates ",g.pilot.passed)
	for path in frames:
		var file:=FileAccess.open(path,FileAccess.WRITE)
		if not file:
			quit(1)
			return
		file.store_var(frames[path],false)
		file.close()
	print("SHADOW_BAKED ",frames.size())
	current_scene.close_player(0)

func _flight(g)->Dictionary:
	var a=g.airfield
	var p=g.pilot
	var vr:=-1
	if not a.enroute:
		for i in 3000:
			if a.vr and vr<0:vr=i
			var pitch:=.74 if vr>=0 and i-vr>31 and a.on_ground() else 0.
			g._simulate(Vector4(0.,pitch,0.,1.))
			if a.enroute or p.failed:break
		if not a.enroute:return {}
		g.use_system(KEY_T)
	# A stock jet flown with the normal assist. The pilot attacks early,
	# cools through the bridge and conserves energy for a late reheat.
	for i in 120*60:
		var near:bool=p.passed<g.Course.GATES.size() and g.Course.GATES[p.passed]-p.d<285.
		var burn:bool=(p.d>260. and p.d<1020.) or (p.d>1930. and p.d<2520.) or p.d>4380.
		g._simulate(Vector4(0.,0.,float(near),float(burn)))
		if p.victory or p.failed:break
	if not p.victory or p.failed:return {}
	g.capture.best=g.race_time
	var data:Dictionary=g.capture.payload()
	if not g.capture.parse(data,p.destination):return {}
	return data
