extends "res://career/instrument_style.gd"
# Cover scene changes with the destination itself. Show one useful instruction
# while meshes and shaders settle. No artificial countdown or progress estimate.
var spec:Dictionary
var free_roam:=false
var moving:=false
var fading:=false
var abandoned:=false
var cover:Texture2D
var shade:GradientTexture2D
var tick:=0.
var progress:=0.
var has_pad:bool:
	get:return Profile.pad_hint
var held:Array[Resource]=[]
const Missions=preload("res://operations/catalog.gd")
const Site=preload("res://airfields/site_plan.gd")
const KITS=[
	["carrier/Tideway","carrier/FlightSystems"],
	["ground/apron","land/Azimuth","land/MesaButtes","land/MesaTower","land/MesaVault","land/Spur04"],
	["ground/apron","land/Azimuth","land/PolarBerms","land/PolarTower","land/PolarVault","land/IceStation"]]

# A relay stop knows the destination before it knows the chosen upgrade.
# Keep a single loader and promote it to the visible curtain on takeoff.
func standby(stage:Dictionary):
	spec=stage
	hide()
	set_process(false)
	RenderQuality.add_child(self)
	warm()

func abandon():
	abandoned=true
	held.clear()
	if not moving:queue_free()

func present(stage:Dictionary,explore:bool=false):
	spec=stage
	free_roam=explore
	var id:int=stage.region*3+stage.weather
	cover=load("res://menu/thumbs/route_%d.jpg"%id)
	shade=GradientTexture2D.new()
	shade.fill_to=Vector2.DOWN
	shade.gradient=Gradient.new()
	shade.gradient.offsets=PackedFloat32Array([0.,.36,.61,1.])
	shade.gradient.colors=PackedColorArray([Color(.01,.02,.036,.28),Color(.01,.02,.036,.1),Color(.01,.02,.036,.48),Color(.01,.02,.036,.96)])
	var layer=CanvasLayer.new()
	layer.name="Departure"
	layer.layer=23
	RenderQuality.add_child(layer)
	if is_inside_tree():
		reparent(layer,false)
		set_process(true)
		show()
	else:layer.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_STOP
	queue_redraw()

func warm():
	# The selected PackedScene now owns these scripts. The menu itself
	# doesn't need to compile the terrain generator to show the cover.
	if DisplayServer.get_name()=="headless":
		moving=false
		return
	moving=true
	if not visible:
		# Give the draft its first frame before doing any work.
		await get_tree().process_frame
		if abandoned:
			moving=false
			queue_free()
			return
	var Landscape=load("res://career/landscape.gd")
	var Outcrops=load("res://career/escarpment/cliffs.gd")
	var photo=Landscape.SKY_INDEX[spec.region][spec.weather]
	var files=[Profile.AIRFRAMES[Profile.active],"res://surface/"+Landscape.SKIES[photo]+"_4k.hdr",
		"res://propulsion/AX72_outlet.glb","res://impact/hulls.res","res://impact/fractures.res"]
	if spec.get("relay",false):
		for i in Profile.AIRFRAMES.size():
			if Profile.owned[i] and i!=Profile.active:files.append(Profile.AIRFRAMES[i])
			if Profile.owned[i]:
				for item in preload("res://fleet/ports.gd").preload_list(i):
					if item not in files:files.append(item)
	for kit in KITS[spec.region]:files.append("res://airfields/"+kit+".glb")
	for i in (2 if Profile.low_fx() else 3):
		files.append("res://airfields/ramp/parked_%d.glb"%((spec.region+i)%3))
	files.append("res://airfields/gear/parked.glb")
	files.append("res://airfields/gear/gear_lite.glb" if Profile.low_fx() else "res://airfields/gear/gear.glb")
	for atlas in Landscape.SURFACES[spec.region]:
		for part in ["_albedo","_normal"]:
			files.append("res://career/stone/"+atlas+part+".jpg")
	for cliff in Outcrops.NAMES:files.append("res://career/escarpment/"+cliff+".res")
	await _load_batches(files)

func _load_batches(files:Array):
	moving=true
	# Issue at most one request per frame behind the active cards. A quick
	# pick promotes the loader to the normal three-resource batches.
	var start:=0
	while start<files.size() and not abandoned:
		var count:=3 if visible else 1
		var group=files.slice(start,start+count)
		start+=count
		var requests=[]
		for path in group:
			if ResourceLoader.load_threaded_request(path,"",false)==OK:requests.append(path)
		for path in requests:
			while ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				await get_tree().process_frame
			var asset=ResourceLoader.load_threaded_get(path)
			# Drain already-issued requests even on an early return to base.
			if asset and not abandoned:held.append(asset)
			progress=float(held.size())/files.size()
		if not visible and not abandoned:await get_tree().process_frame
	moving=false
	if abandoned:queue_free()

func depart():
	if fading:return
	fading=true
	if DisplayServer.get_name()=="headless":
		get_parent().queue_free()
		return
	var container=get_parent()
	var tween=create_tween()
	tween.tween_property(self,"modulate:a",0.,.21).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(container.queue_free)

func _process(dt):
	tick+=dt
	queue_redraw()

func _draw():
	if not cover:return
	var factor:=maxf(size.x/cover.get_width(),size.y/cover.get_height())*(1.01+.012*minf(1.,tick*.45))
	var frame:=cover.get_size()*factor
	draw_texture_rect(cover,Rect2((size-frame)*.5,frame),false)
	draw_texture_rect(shade,Rect2(Vector2.ZERO,size),false)
	var x:=size.x*.058
	var y:=size.y-160.
	var title="自由飞行" if free_roam else spec.name
	var sub=spec.area+"     /     "+("探索地标" if free_roam else "第 %02d 航段"%(spec.leg+1) if spec.relay else "%02d   ·   %.2f km"%[spec.id+1,spec.length/1000.])
	if free_roam:sub=Site.BASES[spec.region]
	if Profile.operation>=0:
		title=Missions.TITLES[Profile.operation]
		sub=spec.area+"    /    "+Missions.GOALS[Profile.operation]
	L10n.draw(self,bold,Vector2(x,y-20),sub,HORIZONTAL_ALIGNMENT_LEFT,size.x-2.*x,19,SKY)
	L10n.draw(self,bold,Vector2(x-2,y+38),title,HORIZONTAL_ALIGNMENT_LEFT,size.x-2.*x,47,INK)
	var hint:String=spec.brief
	if free_roam:hint="LB 切换驾驶    RB 切换地标" if has_pad else "F1 切换驾驶    G 切换地标"
	elif spec.id==0:hint="LB 切换驾驶    RT 加力" if has_pad else preload("res://systems/flight_input.gd").hint(Profile.assist)
	if Profile.operation>=0:hint=Missions.tip(Profile.operation,has_pad,Profile.touch_hint)
	elif free_roam and not has_pad:hint="G 切换地标    J 侦听呼叫    I 返航    U 落地补给"
	if Profile.touch_hint:
		if free_roam and Profile.operation<0:hint="摇杆操纵    触摸呼叫侦听信号    进近引导返航    停稳后补给"
	if not spec.relay and not Profile.quick_start and Profile.operation<0:
		hint="按住 RT 推进    到达 VR 后拉起" if has_pad else preload("res://systems/flight_input.gd").power_hint()+"推进    到达 VR 后拉起    Enter 快速起飞"
		if Profile.touch_hint:hint="按住推力，达到 VR 后下拉摇杆抬轮。" if Profile.invert_y else "按住推力，达到 VR 后上推摇杆抬轮。"
	L10n.draw(self,regular,Vector2(x,y+83),Profile.binding_hint(hint),HORIZONTAL_ALIGNMENT_LEFT,size.x-375.,19,MUTED)
	var tail:=size.x-x
	var phase:="准备起飞" if not moving else "载入空域"
	L10n.draw(self,bold,Vector2(tail-208.,y+83),phase,HORIZONTAL_ALIGNMENT_RIGHT,207.,17,INK)
	draw_rect(Rect2(x,size.y-42.,size.x-2.*x,2.5),Color(INK,.25))
	var distance:=size.x-2.*x
	if moving and progress==0.:
		# Scene compilation has no numeric progress. Hand over to the
		# measured asset count as soon as the first resource arrives.
		var span:=distance*.14
		var offset:=(distance-span)*(.5-.5*cos(tick*4.8))
		draw_rect(Rect2(x+offset,size.y-42.,span,2.5),SKY)
	elif moving:
		draw_rect(Rect2(x,size.y-42.,distance*progress,2.5),SKY)
	else:
		draw_rect(Rect2(x,size.y-42.,distance,2.5),SKY)
