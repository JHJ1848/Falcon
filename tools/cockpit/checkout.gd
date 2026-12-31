extends SceneTree
## Graphical, isolated end-to-end test. Never run against a live save.
const Frame = preload("res://career/cockpit/structure.gd")
var profile
var g
var failures:=0
var folder:String
var fast:=false

func _initialize():
	if DisplayServer.get_name()!="headless":
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	call_deferred("run")

func expect(result:bool,detail:String):
	if result:return
	print("FAIL ",detail)
	failures+=1

func key(code:int):
	var e:=InputEventKey.new()
	e.keycode=code
	e.pressed=true
	root.push_input(e,true)
	e=e.duplicate()
	e.pressed=false
	root.push_input(e,true)

func aim(x:float,y:float):
	g.flight_input.touch_look=Vector2(x,y)
	for j in 40:g.update_pose()

func shot(label:String, lens:=0., tilt:=0.):
	for j in 6:
		g.update_pose()
		if lens>0.:
			# Inspection lens only. Preserve the cockpit's transform against
			# the airframe and leave the flight camera and sensor FOV alone.
			g.cam.fov=lens
			var pivot:=Basis(Vector3.RIGHT,deg_to_rad(-tilt))
			g.cam.basis=g.cam.basis*pivot
			g.deck.basis=pivot.transposed()*g.deck.basis
			g.deck.visor.hide()
		g.hud.queue_redraw()
		g.flight_display.queue_redraw()
		await process_frame
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	var target:=folder.path_join(label+".png")
	expect(img.save_png(target)==OK,label)
	print("CAP ",label," FOV ",g.cam.fov," camera ",g.cam.global_position)

func click_lcd(uv:Vector2):
	var pt:=Frame.DISPLAY.position+Frame.DISPLAY.size*uv
	var p:Vector3=g.deck.to_global(Frame.new()._at(pt,Frame.LCD_Z))
	var win:Vector2=g.cam.unproject_position(p)
	expect(g.deck.panel_uv(win).distance_to(uv)<.0005,"projection")
	var click:=InputEventMouseButton.new()
	click.position=win
	click.button_index=MOUSE_BUTTON_LEFT
	click.pressed=true
	root.push_input(click,true)
	click=click.duplicate()
	click.pressed=false
	root.push_input(click,true)

func run():
	profile=root.get_node("Profile")
	if DisplayServer.get_name()=="headless" or not profile.isolated:
		quit(2)
		return
	fast="--low-fx" in OS.get_cmdline_user_args()
	folder=ProjectSettings.globalize_path("res://../work/suit/"+("lite" if fast else "review"))
	DirAccess.make_dir_recursive_absolute(folder)
	profile.quick_start=true
	profile.manual=true
	profile.owned=[true,true,true]
	profile.graphics=0 if fast else 2
	profile.resolution=0 if fast else 2
	profile.dynamic_weather=false
	profile.assist=false
	profile.active=0
	profile.free_variant=0
	profile.operation=-1
	profile.cockpit_mode=0
	root.get_node("RenderQuality").apply_preset()
	root.get_node("L10n").configure(1,0,0)
	change_scene_to_file("res://FreeFlight.tscn")
	await scene_changed
	g=current_scene
	g.set_process(false)
	await process_frame
	g.viewmode=4
	aim(0.,0.)
	await shot("cockpit")
	expect(g.deck.visor.aviation and g.deck.display.aviation,"aviation units")
	key(KEY_F10)
	aim(0.,0.)
	expect(not g.deck.visor.aviation and not g.deck.display.aviation,"metric units")
	key(KEY_F10)
	expect(g.deck.mode==0 and not g.deck.has_node("Collimator"),"unobstructed helmet")
	aim(0.,-1.)
	await shot("down")
	if not fast:
		g.deck.atlas.get_texture().get_image().save_png(folder.path_join("atlas.png"))
		aim(.92,-.9)
		await shot("stick")
		aim(-.92,-.9)
		await shot("throttle")
		aim(-.97,-1.)
		await shot("glove_left",34.,2.)
		aim(.985,-1.)
		await shot("glove_right",34.,3.)
		await shot("sleeve",37.,22.)
		aim(.09,-1.)
		await shot("suit",54.,41.)
		aim(.8,-1.)
		await shot("zip",45.,52.)
		g.deck.visor.show()
	aim(0.,0.)
	key(KEY_F9)
	aim(0.,0.)
	expect(g.deck.inspecting and g.deck.focus>.95,"focus")
	await shot("inspect")
	var page_order:Array=g.deck.display.layout_state()[1]
	click_lcd(Vector2(.125,.956))
	expect(g.deck.display.layout_state()[1][0]!=page_order[0],"tab content")
	click_lcd(Vector2(.125,.956))
	click_lcd(Vector2(.238,.956))
	expect(g.deck.display.layout_state()[1][0]==page_order[1],"tab swap")
	click_lcd(Vector2(.238,.956))
	click_lcd(Vector2(.625,.45))
	expect(g.deck.display.layout_index==1 and not g.flight_input.boost,"click map")
	await shot("map")
	click_lcd(Vector2(.64,.45))
	expect(g.deck.display.layout_index==0,"retract")
	key(KEY_F8)
	key(KEY_F8)
	expect(g.deck.display.layout_index==2,"layout")
	await shot("split")
	key(KEY_F8)
	key(KEY_ESCAPE)
	expect(not g.paused and not g.deck.inspecting,"release mouse")
	aim(0.,0.)
	key(KEY_F7)
	await shot("nv_day")
	profile.dynamic_weather=true
	var sky=g.expedition.weather
	sky._time=(1.45*PI-sky._phase)*sky.DAY_SECONDS/TAU
	sky.advance(.5)
	await shot("night")
	if not fast:
		key(KEY_F7)
		key(KEY_F7)
		aim(.94,-1.)
		await shot("night_hand",40.,10.)
		g.deck.visor.show()
		key(KEY_F7)
	if not fast:
		aim(0.,-1.)
		await shot("night_deck")
		aim(0.,0.)
	profile.dynamic_weather=false
	sky.advance(.5)
	expect(g.deck.sensor.mode==1 and not g.deck.sensor.exterior,"NV has no second camera")
	key(KEY_F7)
	aim(.38,-.84)
	await shot("das")
	expect(g.deck.sensor.mode==2 and g.deck.sensor.eye.current,"DAS on")
	expect((g.deck.sensor.eye.cull_mask & g.deck.optics.INTERIOR)==0,"exterior only")
	expect(g.deck.sensor.eye.global_transform.is_equal_approx(g.cam.global_transform),"gaze alignment")
	if not fast:
		g.deck.sensor.exterior.get_texture().get_image().save_png(folder.path_join("feed.png"))
		aim(-.81,-.65)
		await shot("das_side")
		aim(.41,-.33)
		await shot("das_coast")
		aim(.19,-.20)
		await shot("vessel")
		aim(-.77,-.24)
		await shot("ridge")
		g.action("pause")
		expect(not g.deck.sensor.visible and g.deck.sensor.exterior.render_target_update_mode==SubViewport.UPDATE_DISABLED,"pause sensor")
		g.action("resume")
		aim(0.,-.27)
		expect(g.deck.sensor.mode==2,"resume sensor")
		aim(0.,-1.)
		await shot("belly")
		aim(.99,-1.)
		await shot("right_seat")
	aim(0.,0.)
	key(KEY_F7)
	aim(0.,0.)
	expect(g.deck.sensor.mode==0 and g.deck.sensor.exterior.render_target_update_mode==SubViewport.UPDATE_DISABLED,"feed stopped")
	key(KEY_F8)
	key(KEY_F6)
	await shot("fixed")
	expect(g.deck.display.layout_index==1,"retain layout across visor change")
	expect(g.deck.mode==1 and g.deck.has_node("Collimator"),"combiner optional")
	key(KEY_F7)
	aim(0.,0.)
	expect(g.deck.mode==0 and g.deck.sensor.mode==1,"return to helmet")
	key(KEY_F7)
	aim(0.,-.3)
	key(KEY_TAB)
	g.update_pose()
	expect(not g.deck.visible and not g.deck.sensor.visible and g.deck.sensor.exterior.render_target_update_mode==SubViewport.UPDATE_DISABLED,"no leak on exit")
	print("OPTICS ",failures," failures")
	g.close_player(1 if failures else 0)
