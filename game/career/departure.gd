extends "res://career/instrument_style.gd"
# Cover scene changes with the destination itself. Show one useful instruction
# while meshes and shaders settle. No artificial countdown or progress estimate.
var spec:Dictionary
var free_roam:=false
var moving:=false
var fading:=false
var cover:Texture2D
var shade:GradientTexture2D
var tick:=0.
var progress:=0.
var has_pad:=false
var held:Array[Resource]=[]
const Landscape=preload("res://career/landscape.gd")
const Outcrops=preload("res://career/escarpment/cliffs.gd")

func present(stage:Dictionary,explore:bool=false):
	spec=stage
	free_roam=explore
	has_pad=not Input.get_connected_joypads().is_empty()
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
	layer.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_STOP
	queue_redraw()

func warm():
	# Stream data only. The inherited flight scripts compile synchronously
	# on the main thread. Keep the actual assets alive across the scene swap.
	if DisplayServer.get_name()=="headless":return
	var photo=Landscape.SKY_INDEX[spec.region][spec.weather]
	var files=[Profile.AIRFRAMES[Profile.active],"res://surface/"+Landscape.SKIES[photo]+"_4k.hdr",
		"res://propulsion/AX72_outlet.glb","res://impact/hulls.res","res://impact/fractures.res"]
	for atlas in Landscape.SURFACES[spec.region]:
		for part in ["_albedo","_normal"]:
			files.append("res://career/stone/"+atlas+part+".jpg")
	for cliff in Outcrops.NAMES:files.append("res://career/escarpment/"+cliff+".res")
	moving=true
	# Small batches keep startup responsive without pegging every CPU.
	for start in range(0,files.size(),3):
		var group=files.slice(start,start+3)
		var requests=[]
		for path in group:
			if ResourceLoader.load_threaded_request(path,"",false)==OK:requests.append(path)
		for path in requests:
			while ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				await get_tree().process_frame
			var asset=ResourceLoader.load_threaded_get(path)
			if asset:held.append(asset)
			progress=float(held.size())/files.size()
	moving=false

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
	draw_string(bold,Vector2(x,y-20),sub,HORIZONTAL_ALIGNMENT_LEFT,size.x-2.*x,19,SKY)
	draw_string(bold,Vector2(x-2,y+38),title,HORIZONTAL_ALIGNMENT_LEFT,size.x-2.*x,47,INK)
	var hint:String=spec.brief
	if free_roam:hint="左摇杆转弯与俯仰     LB 改平     RB 切换地标" if has_pad else "A / D 倾斜转弯      W / S 俯仰      P 改平      G 切换地标"
	elif spec.id==0:hint="左摇杆调整飞行方向，轻点修正。RT 加力，穿过航门。" if has_pad else "A / D 横移      W / S 调整高度      Shift 加力      依次穿过航门"
	draw_string(regular,Vector2(x,y+83),hint,HORIZONTAL_ALIGNMENT_LEFT,size.x-375.,19,MUTED)
	var tail:=size.x-x
	var phase:="准备起飞" if not moving else "载入空域"
	draw_string(bold,Vector2(tail-208.,y+83),phase,HORIZONTAL_ALIGNMENT_RIGHT,207.,17,INK)
	draw_rect(Rect2(x,size.y-42.,size.x-2.*x,2.5),Color(INK,.25))
	var distance:=size.x-2.*x
	if moving:
		draw_rect(Rect2(x,size.y-42.,distance*progress,2.5),SKY)
	else:
		draw_rect(Rect2(x,size.y-42.,distance,2.5),SKY)
