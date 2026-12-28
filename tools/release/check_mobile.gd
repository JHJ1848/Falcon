extends SceneTree
# Godot --headless --path game --script ../tools/release/check_mobile.gd -- --career-sim
var passed:=0
var failed:=0
var profile

func _initialize():
	call_deferred("run")

func expect(value:bool,title:String):
	if value:passed+=1
	else:
		print("FAIL ",title)
		failed+=1

func run():
	profile=root.get_node("Profile")
	if not profile.isolated:
		quit(2)
		return
	check_attitude()
	check_source()
	check_layout()
	print("MOBILE ",passed," passed, ",failed," failed")
	quit(int(failed>0))

func check_attitude():
	var d=load("res://systems/director.gd")
	for roll in [-165.,-65.,-30.,0.,30.,65.,165.]:
		var angle:=deg_to_rad(roll)
		var body:=Basis(Vector3.BACK,-angle)
		for follow in [0.,.15,.82,1.]:
			var camera:=Basis(Vector3.BACK,-angle*follow)
			var pose:Vector3=d.attitude(body,camera)
			expect(absf(angle_difference(d.world_angle(camera),-angle*follow))<.0001,"world once %s / %s"%[roll,follow])
			expect(absf(angle_difference(pose.z,angle*(1.-follow)))<.0001,"relative wings %s / %s"%[roll,follow])
	# Independent projection check. A level line of sight through the camera
	# normal is parallel to the projected cross product with world up.
	for follow in [0.,.15,.82,1.]:
		for bank in [-135.,-36.,36.,135.]:
			var tilt:=deg_to_rad(bank)
			var body:=Basis(Vector3.UP,.7)*Basis(Vector3.RIGHT,.49)*Basis(Vector3.BACK,-tilt)
			var view:=Basis(Vector3.UP,.35)*Basis(Vector3.RIGHT,.31)*Basis(Vector3.BACK,-tilt*follow)
			var horizontal:Vector3=view.transposed()*Vector3.UP.cross(view.z).normalized()
			var projected:=atan2(-horizontal.y,horizontal.x)
			var pose:Vector3=d.attitude(body,view)
			expect(absf(angle_difference(d.world_angle(view),projected))<.0001,"oblique horizon")
			expect(absf(pose.x-.49)<.0001 and absf(angle_difference(pose.y,-tilt))<.0001,"independent body pitch and bank")
	var vertical:=Basis(Vector3.RIGHT,PI*.5)
	expect(is_equal_approx(d.world_angle(vertical,.73),.73),"world-up singularity preserves prior angle")
	for pitch in [-88.,-10.,0.,10.,88.]:
		var body:=Basis(Vector3.RIGHT,deg_to_rad(pitch))
		var pose:Vector3=d.attitude(body,Basis.IDENTITY)
		expect(absf(rad_to_deg(pose.x)-pitch)<.01,"pitch sign "+str(pitch))
		expect(absf(d.tick_y(pose.x,pitch,320.))<.01,"signed label "+str(pitch))
		expect(signf(d.tick_y(pose.x,0.,320.))==signf(pitch),"horizon travels down while pitching up")
	for axis in [Vector3.RIGHT,Vector3.BACK]:
		var prev:=Vector3.ZERO
		var continuous:=true
		for degree in range(361):
			var body:=Basis(axis,deg_to_rad(degree))
			var pose:Vector3=d.attitude(body,body,Vector2(prev.y,prev.z))
			continuous=continuous and pose.is_finite() and absf(pose.x-prev.x)<.02 and absf(pose.z)<.0001
			if axis==Vector3.BACK:continuous=continuous and absf(pose.y-prev.y)<.02
			if axis==Vector3.RIGHT and degree in [90,270]:continuous=continuous and absf(pose.y-prev.y)<.0001
			prev=pose
		expect(continuous,"complete loop / roll; pole singularity suppressed")

func check_source():
	var hints=profile.input_source
	var input=load("res://systems/flight_input.gd")
	expect(hints.cap_for("DualSense Wireless Controller","RT")=="R2","PlayStation trigger cap")
	expect(hints.cap_for("Nintendo Switch Pro","LT")=="ZL","Nintendo trigger cap")
	expect(hints.cap_for("Generic","RT")=="RT","generic trigger cap")
	hints.init(true)
	hints.disconnect_pad(7,true,true)
	var axis:=InputEventJoypadMotion.new()
	axis.device=7
	axis.axis=JOY_AXIS_TRIGGER_RIGHT
	axis.axis_value=-1.
	hints.observe(axis)
	expect(input.launch_hint(true)=="按住推力弹射起飞","idle virtual pad does not steal touch")
	axis.axis_value=.88
	hints.observe(axis)
	expect(input.launch_hint(true).contains("RT"),"trigger")
	var touch:=InputEventScreenTouch.new()
	touch.pressed=true
	hints.observe(touch)
	hints.observe(axis)
	var mouse:=InputEventMouseButton.new()
	mouse.pressed=true
	mouse.device=InputEvent.DEVICE_ID_EMULATION
	hints.observe(mouse)
	expect(profile.touch_hint,"touch outranks emulation and unchanged trigger")
	mouse.device=0
	hints.observe(mouse)
	expect(not profile.touch_hint and not profile.pad_hint,"physical mouse")
	for i in 3:
		profile.steering_mode=i
		expect(input.launch_hint(true).contains(["左键","Shift","右键"][i]),"actual binding")
	axis.axis_value=0.
	hints.observe(axis)
	axis.axis_value=.9
	hints.observe(axis)
	expect(profile.pad_hint,"new deliberate trigger")
	hints.disconnect_pad(7,false,true)
	expect(profile.touch_hint,"disconnect fallback")

func check_layout():
	var layout=load("res://systems/hud_layout.gd")
	var combinations:=0
	for id in layout.DEVICES:
		var shape:Array=layout.DEVICES[id]
		var screen:=Vector2(shape[0],shape[1])
		var canvas:=screen/minf(screen.x/1280.,screen.y/720.)
		for right in [false,true]:
			var safe:Rect2=layout.simulated(canvas,id,right)
			for preset in [2,3,4]:
				for left in [false,true]:
					var cfg:Dictionary=layout.DEFAULTS.duplicate(true)
					cfg.left=left
					cfg.preset=preset
					var boxes:Dictionary=layout.arrange(safe,cfg)
					var taken:Array=layout.reserved(safe)
					taken.append(layout.telemetry(safe,cfg))
					var valid:bool=boxes.size()==layout.MAIN.size()
					for name in boxes:
						var box:Rect2=boxes[name]
						valid=valid and layout.fits(box,taken) and safe.encloses(box) and box.size.x>=88.
						taken.append(box)
					expect(valid,"%s right=%s fingers=%d left=%s"%[id,right,preset,left])
					combinations+=1
					# A user can move everything to the same corner on a tablet,
					# then rotate the device or load that profile on a smaller phone.
					for key in layout.MAIN:cfg.controls[key]=Vector4(.95,.89,1.32,.71)
					boxes=layout.arrange(safe,cfg)
					taken=layout.reserved(safe)
					taken.append(layout.telemetry(safe,cfg))
					valid=boxes.size()==layout.MAIN.size()
					for name in boxes:
						var box:Rect2=boxes[name]
						valid=valid and layout.fits(box,taken) and safe.encloses(box) and box.size.x>=88.
						taken.append(box)
					expect(valid,"cluster %s right=%s fingers=%d left=%s"%[id,right,preset,left])
					combinations+=1
			var blocked:Array=layout.reserved(safe)
			blocked.remove_at(3)
			blocked.append(layout.telemetry(safe,layout.DEFAULTS))
			blocked.append_array(layout.arrange(safe,layout.DEFAULTS).values())
			var moved:Vector2=layout.label_point(canvas,layout.fps(safe).get_center(),false,50.,blocked)
			expect(moved.is_finite() and layout.fits(Rect2(moved-Vector2(50.,15.),Vector2(100.,30.)),blocked),"label avoids FPS and buttons "+id)
			var label:Vector2=layout.label_point(canvas,layout.director_center(canvas,false),false)
			expect(safe.has_point(label) and label.distance_to(layout.director_center(canvas,false))>104.*layout.director_scale(canvas),"range label clears ladder "+id)
	print("LAYOUT tested ",combinations," canvas / orientation / finger / handedness combinations")
	var clean:Dictionary=layout.clean({"gain":INF,"preset":9,"left":"1","controls":{"stick":Vector4(NAN,0,0,0),"cam":Vector4(2,3,10,-1)}})
	expect(clean.gain==1. and clean.preset==2 and not clean.left and not clean.controls.has("stick") and clean.controls.cam.w>.3,"malformed settings")
