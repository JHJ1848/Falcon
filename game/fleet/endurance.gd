extends RefCounted
## A single engine model drives both outlets. The model's flow and fuel are
## per side. All dispatch, range planning and cockpit numbers use the pair.
const Design=preload("res://fleet/design.gd")
var kg:=0.
var capacity:=0.
var flow:=0.
var seconds:=0.
var metres:=0.
var eco_speed:=0.
var alert:=0
var glide:=0.
var _heated:=0.
var _next:=0.
var _last:=0
var _base:=1.
var wear:=0.
var applied:=false

static func cruise_flow(frame:int,kit:Dictionary)->float:
	var efficiency:float=1.-.02*(kit.stages[0]-1)
	var factor:=maxf(.49,1.-kit.economy*.01)*maxf(.64,1.-kit.sys_cycle*.01)
	var tuning:float=Profile.logbook.Tune.dry_ratio(frame,Profile.logbook.fleet[frame].maps)
	return 2.39*Design.FRAMES[frame].burn*efficiency*factor*tuning*(1.+kit.mass*.00047+kit.drag*.013)

static func range_km(frame:int,kit:Dictionary)->float:
	return .001*Design.FRAMES[frame].eco*kit.fuel/cruise_flow(frame,kit)

func install(p):
	if p.kit.is_empty():return
	applied=true
	var k:Dictionary=p.kit
	capacity=k.fuel
	eco_speed=Design.FRAMES[p.frame_id].eco
	_base=Design.FRAMES[p.frame_id].burn*(1.+k.mass*.00047+k.drag*.013)*maxf(.49,1.-k.economy*.01)
	depart(p,0.)

func depart(p,damage:float):
	wear=damage
	flow=cruise_flow(p.frame_id,p.kit)*(1.+.24*wear)
	kg=p.engine.fuel_kg*2.
	seconds=kg/flow
	metres=seconds*eco_speed

func ratio(p,dt:float)->float:
	if not applied:return 1.
	var k:Dictionary=p.kit
	var hot:float=p.engine.burner
	_heated=clampf(_heated+dt*(hot*1.5-.5),0.,16.)
	var demand:float=1.+.16*smoothstep(1.8,12.,_heated)+hot*k.cost*.01
	demand+=minf(.65,absf(p.gforce-1.)*.033+maxf(0.,p.heading.y)*.51)
	demand+=minf(.21,absf(p.speed-eco_speed)*.00125)
	demand*=clampf(1.-p.actual.y*.000082,.78,1.03)
	demand*=1.+.053*(2.*p.engine.fuel_kg/maxf(1.,capacity)-.5)
	demand*=1.-k.sys_cycle*.01*(1.-smoothstep(.72,.94,p.engine.demand))
	if k.lv_intake>=6:demand*=1.-hot*.13
	if k.stages[6]>5 and kg<capacity*.25:demand*=1.-.12*(k.stages[6]-5)
	if p.systems.left_out:demand*=1.26
	return demand*_base*(1.+.24*wear+.1*p.systems.heat*hot)

func update(p,dt:float):
	if not applied:return
	kg=2.*p.engine.fuel_kg
	if kg<=0.:glide=minf(1.,glide+dt*.72)
	else:glide=maxf(0.,glide-dt*1.65)
	flow=lerpf(flow,2.*p.engine.flow,1.-exp(-dt*.81))
	if p.clock<_next and not (kg<=0. and alert!=4):return
	_next=p.clock+.20
	seconds=kg/maxf(.05,flow)
	metres=seconds*maxf(0.,p.speed*cos(p.gamma))
	var need:float=p.actual.distance_to(p.destination) if p.navigating else 0.
	alert=0
	if kg<=0.:alert=4
	elif kg<capacity*.07:alert=3
	elif need>metres*1.02 and p.clock>2.:alert=2
	elif kg<capacity*.18:alert=1
	if alert!=_last and alert>0 and p.systems.field:
		var site=p.systems.field
		if alert>_last and not site.game.classic and site.game.relay_fx:site.game.relay_fx.cue("time",.78,-4.)
		site.tip(warning(),2.1)
	_last=alert

func warning()->String:
	return ["","低油量","预计航程不足","燃油临界","燃油耗尽   /   无动力滑翔"][alert]

func refuel(p,fraction:float)->float:
	var before:float=2.*p.engine.fuel_kg
	kg=minf(capacity,before+capacity*fraction)
	p.engine.fuel_kg=kg*.5
	_next=0.
	return kg-before
