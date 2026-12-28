extends RefCounted
## Shared logical canvas. Insets are native screen pixels, never 3D render pixels.
## Simulated cutouts are conservative test fixtures, not measurements of iOS.
const DEVICES={
	"android":[2600,1200,68,0,22,48],
	"iphone-se":[1334,750,0,0,0,0],
	"iphone-mini":[2340,1080,150,0,60,63],
	"iphone-island":[2556,1179,177,0,75,63],
	"iphone-max":[2868,1320,186,0,84,63],
	"ipad":[2732,2048,24,24,24,40],
	"tablet":[2560,1600,36,18,36,52]
}
const MAIN=["stick","boost","brake","sweep","ability0","ability1","pause","cam","tools"]
const NORMAL=Vector4(-1.,-1.,1.,.86)
const MIN_SIZE=.8
const MAX_SIZE=1.32
const GAP=8.
const DEFAULTS={"preset":2,"left":false,"floating":false,"gain":1.,"controls":{}}
static var preview:=""
static var reverse:=false

static func configure(args:PackedStringArray):
	for arg in args:
		if arg.begins_with("--preview-device="):
			var id:=arg.get_slice("=",1)
			if DEVICES.has(id):preview=id
		if arg=="--landscape-right":reverse=true

static func simulated(canvas:Vector2,id:String,right:=false)->Rect2:
	var spec:Array=DEVICES[id]
	var ratio:=canvas/Vector2(spec[0],spec[1])
	var pos:=Vector2(spec[4] if right else spec[2],spec[3])*ratio
	var lost:=Vector2(spec[2]+spec[4],spec[3]+spec[5])*ratio
	return Rect2(pos,canvas-lost)

# A single native query serves all HUDs in a frame, even with multiple viewports.
static var _safe_frame:=-1
static var _safe_fraction:=Rect2(Vector2.ZERO,Vector2.ONE)

static func safe(canvas:Vector2)->Rect2:
	if not preview.is_empty():return simulated(canvas,preview,reverse)
	var full:=Rect2(Vector2.ZERO,canvas)
	if not OS.has_feature("mobile") or DisplayServer.get_name()=="headless":return full
	var frame:=Engine.get_process_frames()
	if frame!=_safe_frame:
		_safe_fraction=_native_safe_fraction()
		_safe_frame=frame
	return Rect2(_safe_fraction.position*canvas,_safe_fraction.size*canvas)

static func _native_safe_fraction()->Rect2:
	var full:=Rect2(Vector2.ZERO,Vector2.ONE)
	var pixels:=Vector2(DisplayServer.window_get_size())
	var area:=Rect2(DisplayServer.get_display_safe_area())
	if pixels.x<=0. or pixels.y<=0. or not area.has_area():return full
	# The OS can already exclude system bars from the game window.
	area.position-=Vector2(DisplayServer.window_get_position())
	area=area.intersection(Rect2(Vector2.ZERO,pixels))
	if not area.has_area():return full
	return Rect2(area.position/pixels,area.size/pixels)

static func director_center(canvas:Vector2,cockpit:bool)->Vector2:
	return canvas*Vector2(.5,.41 if cockpit else .425)

static func director_scale(canvas:Vector2)->float:
	return clampf(canvas.y/822.,.77,1.4)*[.80,1.,1.18][Profile.hud_size]

static func label_point(canvas:Vector2,pos:Vector2,cockpit:bool,half_width:=53.,blocked:Array=[])->Vector2:
	# Keep the world marker precisely on target. Move only its range label.
	var center:=director_center(canvas,cockpit)
	var r:=104.*director_scale(canvas)
	if absf(pos.x-center.x)<r+half_width and absf(pos.y-center.y)<r+15.:
		pos.y=center.y-r-16. if pos.y<center.y else center.y+r+16.
	var bounds:=safe(canvas)
	var low:=bounds.position+Vector2(half_width+6.,21.)
	var high:=bounds.end-Vector2(half_width+6.,35.)
	pos=pos.clamp(low,high)
	if blocked.is_empty():return pos
	var extents:=Vector2(half_width,15.)
	var label:=Rect2(pos-extents,2.*extents)
	if fits(label,blocked):return pos
	# At a screen edge the nearest safe lane can be beside a thumb or below
	# the route panel. Never displace the associated world-space target.
	var best:=Vector2.INF
	var cost:=INF
	for zone:Rect2 in blocked:
		for candidate:Vector2 in [Vector2(pos.x,zone.position.y-extents.y-GAP),
			Vector2(pos.x,zone.end.y+extents.y+GAP),
			Vector2(zone.position.x-extents.x-GAP,pos.y),Vector2(zone.end.x+extents.x+GAP,pos.y)]:
			candidate=candidate.clamp(low,high)
			var distance:=pos.distance_squared_to(candidate)
			if distance>=cost:continue
			if absf(candidate.x-center.x)<r+half_width and absf(candidate.y-center.y)<r+15.:continue
			label.position=candidate-extents
			if fits(label,blocked):
				cost=distance
				best=candidate
	return best

static func fps(bounds:Rect2)->Rect2:
	return Rect2(bounds.position+Vector2(310.,18.),Vector2(83.,30.))

static func dock(bounds:Rect2)->Rect2:
	return Rect2(bounds.get_center().x-242.,bounds.end.y-112.,484.,104.)

static func telemetry(bounds:Rect2,config:Dictionary)->Rect2:
	return Rect2(bounds.end.x-284. if config.left else bounds.position.x,bounds.end.y-352.,284.,76.)

static func reserved(bounds:Rect2)->Array:
	var mid:=bounds.get_center().x
	# Mission / relay + fuel, FPS, heading / messages, flight director,
	# contextual controls, the pop-out utility tray and the approach cue.
	return [Rect2(bounds.position,Vector2(298.,224.)),fps(bounds),
		Rect2(mid-165.,bounds.position.y,330.,145.),
		Rect2(mid-184.,bounds.position.y+145.,368.,bounds.size.y*.5-100.),
		Rect2(mid-236.,bounds.end.y-260.,472.,148.),dock(bounds)]

static func clean(value:Variant)->Dictionary:
	var result:Dictionary=DEFAULTS.duplicate(true)
	if not value is Dictionary:return result
	if value.get("preset") in [2,3,4]:result.preset=int(value.preset)
	for id in ["left","floating"]:
		if value.get(id) is bool:result[id]=value[id]
	if typeof(value.get("gain")) in [TYPE_FLOAT,TYPE_INT] and is_finite(value.gain):
		result.gain=clampf(value.gain,.5,1.8)
	if not value.get("controls") is Dictionary:return result
	for id in MAIN:
		var v:Variant=value.controls.get(id)
		if not v is Vector4 or not v.is_finite():continue
		var custom:bool=v.x>=0. and v.y>=0.
		result.controls[id]=Vector4(clampf(v.x,0.,1.) if custom else -1.,clampf(v.y,0.,1.) if custom else -1.,clampf(v.z,MIN_SIZE,MAX_SIZE),clampf(v.w,.32,1.))
	return result

static func diameter(bounds:Rect2,id:String,config:Dictionary)->float:
	var factor:float=config.controls.get(id,NORMAL).z
	var d:=96.
	match id:
		"stick":d=212.
		"boost":d=156.
		"sweep","brake":d=100.
		"ability0","ability1":d=104.
	# Minimum hit box is independent of how small the visible ring is.
	return maxf(88.,d*factor*clampf(bounds.size.y/720.,.97,1.04))

static func nominal(bounds:Rect2,config:Dictionary)->Dictionary:
	var x:=bounds.end.x
	var y:=bounds.end.y
	var l:=bounds.position.x
	var t:=bounds.position.y
	var spots={
		"stick":Vector2(l+144.,y-143.),
		"boost":Vector2(x-110.,y-114.),
		"brake":Vector2(x-256.,y-66.),
		"sweep":Vector2(x-256.,y-181.),
		"ability0":Vector2(x-239.,y-299.),
		"ability1":Vector2(x-108.,y-270.),
		"pause":Vector2(x-59.,t+57.),
		"cam":Vector2(x-165.,t+57.),
		"tools":Vector2(x-271.,t+57.)
	}
	if config.preset>=3:spots.ability0=Vector2(x-99.,t+186.)
	if config.preset>=4:spots.ability1=Vector2(l+88.,t+292.)
	for id in MAIN:
		var cfg:Vector4=config.controls.get(id,NORMAL)
		if cfg.x>=0. and cfg.y>=0.:spots[id]=bounds.position+Vector2(cfg.x,cfg.y)*bounds.size
		if config.left:spots[id].x=x+l-spots[id].x
	return spots

static func fits(rect:Rect2,taken:Array)->bool:
	for area:Rect2 in taken:
		if rect.grow(GAP-.1).intersects(area):return false
	return true

static func place(bounds:Rect2,center:Vector2,d:float,taken:Array)->Rect2:
	var sz:=Vector2.ONE*d
	var inner:=bounds.grow(-6.)
	var rect:=Rect2((center-sz*.5).clamp(inner.position,inner.end-sz),sz)
	if fits(rect,taken):return rect
	# Project onto the closest free edges. Runs on layout changes, not every draw.
	var xs:Array=[rect.position.x,inner.position.x,inner.end.x-d]
	var ys:Array=[rect.position.y,inner.position.y,inner.end.y-d]
	for area:Rect2 in taken:
		xs.append(area.position.x-GAP-d)
		xs.append(area.end.x+GAP)
		ys.append(area.position.y-GAP-d)
		ys.append(area.end.y+GAP)
	var best:=Rect2()
	var distance:=INF
	for x:float in xs:
		if x<inner.position.x or x>inner.end.x-d:continue
		for y:float in ys:
			if y<inner.position.y or y>inner.end.y-d:continue
			var candidate:=Rect2(Vector2(x,y),sz)
			var cost:=candidate.get_center().distance_squared_to(center)
			if cost<distance and fits(candidate,taken):
				best=candidate
				distance=cost
	return best

static func arrange(bounds:Rect2,config:Dictionary,edited:="")->Dictionary:
	var anchors:=nominal(bounds,config)
	var taken:=reserved(bounds)
	taken.append(telemetry(bounds,config))
	var rects:={}
	# Editing a single control must not displace the rest of the layout.
	var order:=MAIN.duplicate()
	if edited in order:
		order.erase(edited)
		order.append(edited)
	for id in order:
		var d:=diameter(bounds,id,config)
		var r:=place(bounds,anchors[id],d,taken)
		if not r.has_area() and d>88.:r=place(bounds,anchors[id],88.,taken)
		if not r.has_area():return {}
		rects[id]=r
		taken.append(r)
	return rects
