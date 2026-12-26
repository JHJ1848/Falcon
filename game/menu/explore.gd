extends Control

# Independent practice selection. No campaign unlocks or saved stage changes.
const BASES=["海隼号航空母舰","岩巢山地基地","霜线前沿机场"]
const TIMES=["晴空","晨雾","夕照","晴空","正午","落日","晴空","薄雾","暮色"]
const COVER=preload("res://menu/region.gdshader")
const STAGES=preload("res://career/stages.gd")
var hub
var selected:int=-1
var photos:Array[Texture2D]=[]
var cards:Array[Button]=[]
var covers:Array[TextureRect]=[]
var captions:Array[Label]=[]
var heading:Label
var base_name:Label
var launch:Button
var previous:TextureRect
var wash:TextureRect
var dissolve:Tween

func key_for(id:int)->String:
	return "variant"+str(id)

func setup(menu):
	hub=menu
	hub.title_bar("自由飞行","F R E E    F L I G H T")
	hub.balance(1080,38)
	previous=TextureRect.new()
	previous.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	previous.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	previous.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hub.field.add_child(previous)
	previous.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	# Darken only the lower part of the image, including the margins on
	# expanded aspect ratios. The centre stays clear for the landscape.
	var fade=GradientTexture2D.new()
	fade.fill_from=Vector2(.5,0.)
	fade.fill_to=Vector2(.5,1.)
	fade.gradient=Gradient.new()
	fade.gradient.offsets=PackedFloat32Array([0.,.4,.61,.76,1.])
	fade.gradient.colors=PackedColorArray([Color(.01,.03,.06,0.),Color(.01,.03,.06,0.),
		Color(.01,.03,.06,.37),Color(.01,.03,.06,.62),Color(.01,.03,.06,.87)])
	wash=TextureRect.new()
	wash.texture=fade
	wash.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	wash.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hub.field.add_child(wash)
	wash.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var site=hub.glass(self,46,344,252,42,14)
	hub.icon(site,"launch",13,9,24,24,hub.SKY)
	base_name=hub.label(site,48,0,196,42,"",18,hub.INK,hub.bold)
	heading=hub.label(self,44,393,893,64,"",44,hub.INK,hub.bold)
	hub.icon(self,"target",48,466,20,20,hub.AMBER)
	hub.label(self,79,457,590,38,"首次打卡  +%d CR     ·     J  侦听呼叫     ·     I  返航着陆"%Profile.EXPLORE_PAY,17,hub.INK)
	launch=hub.key_button(self,"launch",1006,418,228,63,"开始飞行","launch",true,20)
	hub.icon(launch,"arrow",177,20,24,24,hub.DARK)
	var found=0
	for region in 3:
		var x=46+402*region
		var count=survey_count(region)
		found+=count
		hub.label(self,x,516,199,37,STAGES.AREAS[region],19,hub.INK,hub.bold)
		hub.label(self,x+202,517,182,36,"地标   %d / 3"%count,16,hub.AMBER if count==3 else hub.MUTED,hub.regular,HORIZONTAL_ALIGNMENT_RIGHT)
		for moment in 3:
			make_card(region*3+moment,x+131*moment)
	var total=hub.glass(self,896,38,170,46,23)
	hub.icon(total,"target",17,12,22,22,hub.AMBER)
	hub.label(total,50,0,117,46,"已打卡  %d / 9"%found,16,hub.INK,hub.bold)
	for i in cards.size():
		var b=cards[i]
		b.focus_neighbor_left=b.get_path_to(cards[posmod(i-1,9)])
		b.focus_neighbor_right=b.get_path_to(cards[(i+1)%9])
		b.focus_neighbor_top=b.get_path_to(launch)
		b.focus_neighbor_bottom=b.get_path_to(cards[(i+3)%9])
	launch.focus_neighbor_top=launch.get_path_to(hub.buttons.back)
	launch.focus_neighbor_left=launch.get_path_to(hub.buttons.back)
	hub.buttons.back.focus_neighbor_right=hub.buttons.back.get_path_to(launch)
	preview(clampi(Profile.free_variant,0,8))

func survey_count(region:int)->int:
	var mask=int(Profile.survey[region])
	return (mask&1)+((mask>>1)&1)+((mask>>2)&1)

func image_for(id:int)->Texture2D:
	var path="res://menu/thumbs/route_%d.jpg"%id
	if ResourceLoader.exists(path):return load(path)
	if FileAccess.file_exists(path):
		var raw=Image.load_from_file(path)
		if raw and not raw.is_empty():return ImageTexture.create_from_image(raw)
	return hub.poster

func make_card(id:int,x:int):
	var b=hub.key_button(self,key_for(id),x,561,122,105,"","",false,17,"",13)
	b.accessibility_name=STAGES.AREAS[id/3]+"，"+TIMES[id]
	cards.append(b)
	var photo=TextureRect.new()
	photo.texture=image_for(id)
	photos.append(photo.texture)
	photo.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	photo.material=ShaderMaterial.new()
	photo.material.shader=COVER
	photo.material.set_shader_parameter("span",Vector2(244,138))
	hub.box(b,photo,2,2,118,67)
	covers.append(photo)
	captions.append(hub.label(b,0,69,122,34,TIMES[id],16,hub.INK,hub.bold,HORIZONTAL_ALIGNMENT_CENTER))
	b.focus_entered.connect(preview.bind(id))

func preview(id:int):
	if selected==id:return
	if dissolve and dissolve.is_valid():dissolve.kill()
	if selected>=0 and not Profile.still:
		previous.texture=photos[selected]
		previous.modulate.a=1.
		dissolve=create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		dissolve.tween_property(previous,"modulate:a",0.,.24)
	else:
		previous.modulate.a=0.
	selected=id
	base_name.text=BASES[id/3]
	hub.field.texture=photos[id]
	heading.text=STAGES.AREAS[id/3]+"  ·  "+TIMES[id]
	for i in cards.size():
		var chosen=i==selected
		covers[i].material.set_shader_parameter("selected",1. if chosen else 0.)
		cards[i].get_child(0).material.set_shader_parameter("tint",hub.CLEAR if chosen else hub.FROST)
		captions[i].add_theme_color_override("font_color",hub.DARK if chosen else hub.INK)
	launch.focus_neighbor_bottom=launch.get_path_to(cards[id])
	hub.buttons.back.focus_neighbor_bottom=hub.buttons.back.get_path_to(cards[id])

func _exit_tree():
	for layer in [previous,wash]:
		if is_instance_valid(layer):
			layer.hide()
			layer.queue_free()
