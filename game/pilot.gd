extends "res://dynamics.gd"
const Course=preload("res://course.gd")
var navigating:=false
var kit:Dictionary={}
var endurance=preload("res://fleet/endurance.gd").new()
var passed:=0
var failed:=false
var victory:=false
var events=[]
var narrow_clearance:=0.
var hit_gate:=-1
func demo_input()->Vector4:return profile()
func assisted(lateral:float,vertical:float,sweep:float,boost:float)->Vector4:
	# Blend cross-track and vertical feedback in the lift plane. The pilot
	# changes commanded bank and normal load, never the aircraft position.
	var u=Course.path_time(d)
	var yaw_ref=Course.at(d,3)
	var slope=Course.at(d,4)
	var bank_ref=Course.at(d,5)
	var ratio=speed/Course.at(d,6)
	var load_ref=Course.at(d,8)
	var offset_x=(actual.x-Course.axis(d))*cos(yaw_ref)
	var cross_speed=speed*cos(gamma)*sin(yaw-yaw_ref)
	var offset_y=actual.y-Course.altitude(d)
	var vertical_speed=speed*sin(gamma-slope)
	var ax=clampf(1.86*(lateral*9.-offset_x)-2.42*stability*cross_speed,-9.,9.)/G
	var ay=clampf(1.78*(vertical*5.-offset_y)-2.33*vertical_speed,-6.,6.)/G
	var side=load_ref*sin(bank_ref)*ratio*ratio+ax
	var up=cos(gamma)+(load_ref*cos(bank_ref)-cos(slope))*ratio*ratio+ay
	var demand=deg_to_rad(sample(BANK_KEYS,u))
	var change=clampf(atan2(side,maxf(.06,up))-bank_ref,-.67,.67)
	var adjust=smoothstep(.035,.59,load_ref)
	var command=clampf(demand+change*adjust,-1.344,1.344)
	var target_load=up*cos(bank)+side*sin(bank)
	var path=gamma+(target_load*cos(bank)-cos(gamma))*G/(speed*4.1)
	return Vector4(command,path,sweep,1. if u>=20.1 else .92+boost*.08)
func advance(dt:float,cmd:Vector4):
	if failed or victory:return
	var last=d
	integrate(dt,cmd)
	pos=Vector2(actual.x-Course.axis(d),actual.y-Course.altitude(d))
	for i in range(Course.GATES.size()):
		var gate:float=Course.GATES[i]
		if last<gate and gate<=d:
			var width=Course.half_gate(frame_id,i==Course.NARROW)
			var reach=5.23*cos(fold*.579)*cos(fold*.073)-3.55*sin(fold*.579)+2.67
			if frame_id!=0:reach=6.78 if frame_id==1 else 10.75
			var projected=absf(reach*cos(bank))+absf(sin(bank))*(.24+.39*fold)
			var margin=width-absf(pos.x)-projected
			if i==Course.NARROW:narrow_clearance=margin
			var ok=margin>.0 and absf(pos.y)+absf(sin(bank))*reach+1.3<(10.4 if i==Course.NARROW else 12.78)
			events.append({"gate":i+1,"time":clock,"clearance":margin,"fold":fold,"ok":ok})
			if not ok:
				hit_gate=i
				failed=true
			else:passed+=1
	if actual.y<2.1 or absf(pos.x)>22.:failed=true
	if d>=Course.END and not failed:victory=true
