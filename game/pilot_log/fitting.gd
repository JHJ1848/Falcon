extends Control

const Book=preload("res://pilot_log/logbook.gd")
const Finish=preload("res://career/aircraft_finish.gd")
const Display=preload("res://career/cockpit/display.gd")
var view
var frame:int
var kind:int
var panel:Display
var instruments:SubViewport
var menu
var sample:=-1

func setup(hub,airframe:int,category:int):
	menu=hub
	frame=airframe
	kind=category
	if kind==Book.PANEL:
		_cluster()
		return
	hub.models.card(self,frame,Rect2i(Vector2i.ZERO,Vector2i(size)),_ready_model)

func _ready_model(model):
	view=model
	view.mouse_filter=MOUSE_FILTER_STOP
	reset_angle()
	preview(sample)

func reset_angle():
	if not view:return
	view.reset_view()
	view.auto_turn=false
	if kind==Book.FLAME:
		# Latch the virtual test stand in reheat. It drives both actual
		# nozzle assemblies and the same plume colour as a sortie.
		view.yaw=-2.28
		view.pitch=.26
		view.zoom=.67
		view.camera.shift=Vector3(0.,0.,6.35)-view.camera.whole
		view.demo.select(0,false,Profile.levels[frame][0],frame)
		view.demo.mode=3
		view.demo.begin(true)
	else:
		var delta:=frame==2
		view.yaw=2.91 if delta else -1.87
		view.pitch=1.12 if delta else .22
		view.zoom=.25 if delta else .20
		var anchor:Vector3=Vector3(4.725,.2,1.2) if delta else view.camera.tool_point(1)+Vector3(0,.7,-.45)
		view.camera.shift=anchor-view.camera.whole
	view.refresh()

func preview(index:int):
	sample=index
	if kind!=Book.PANEL and not view:return
	match kind:
		Book.FLAME:
			view.units[0].set_plume(index)
		Book.PANEL:
			panel.set_palette(Profile.logbook.instrument_colors(frame,index))
			instruments.render_target_update_mode=SubViewport.UPDATE_ONCE
		Book.SERIAL:
			# Move two number drums without rebuilding all eight fitted
			# mechanical assemblies. These overrides belong to this rig.
			var stencil:=Finish._serial(frame,index)
			for material in view.surface.secondary:
				if material.has_meta("aero_shell"):material.set_shader_parameter("serial",stencil)

func _process(dt:float):
	if not is_instance_valid(view) or not menu.using_pad:return
	var pads:=Input.get_connected_joypads()
	if pads.is_empty():return
	var axis:=Vector2(Input.get_joy_axis(pads[0],JOY_AXIS_RIGHT_X),Input.get_joy_axis(pads[0],JOY_AXIS_RIGHT_Y))
	if axis.length()>.22:view.orbit(axis*dt*Vector2(2.,1.5))

# Use the cockpit's actual instrument atlas. A single static draw at 2x
# reproduces its color, typography and alert priorities without a live pilot.
func _cluster():
	instruments=SubViewport.new()
	instruments.size=Vector2i(1624,264)
	instruments.transparent_bg=true
	instruments.disable_3d=true
	add_child(instruments)
	panel=Display.new()
	panel.size=Vector2(812,132)
	panel.scale=2.*Vector2.ONE
	instruments.add_child(panel)
	panel.free_title="着陆进近"
	panel.agl=43.8
	panel.speed=327.
	panel.energy=.68
	panel.pitch=.045
	panel.roll=.16
	panel.vertical=-1.4
	panel.heading=96.
	panel.n1=.72
	panel.load_g=1.2
	panel.distance=2450.
	_window(Display.CENTRE,Vector2(367,128),1.16)
	_window(Display.LEFT,Vector2(109,128),.97)
	_window(Display.RIGHT,Vector2(625,128),.97)
	_window(Display.FAN,Vector2(274,302),1.49)
	_window(Display.LOAD,Vector2(460,302),1.49)
	for x in [40,537]:
		for i in 10:
			menu.line(self,x,260+i*9,157 if i%3==0 else 137,1,Color(.57,.76,.82,.18))
	set_process(false)

func _window(zone:Rect2,center:Vector2,ratio:float):
	var atlas:=AtlasTexture.new()
	atlas.atlas=instruments.get_texture()
	atlas.region=Rect2(zone.position*2.,zone.size*2.)
	atlas.filter_clip=true
	var piece:=TextureRect.new()
	piece.texture=atlas
	piece.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	var extent:=zone.size*ratio
	var top:=center-extent*.5
	menu.glass(self,top.x-9,top.y-9,extent.x+18,extent.y+18,14,Color(.016,.036,.046,.92))
	menu.box(self,piece,top.x,top.y,extent.x,extent.y)
