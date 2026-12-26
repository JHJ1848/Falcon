extends Control

const Systems=preload("res://systems/avionics.gd")
const Skills=preload("res://systems/abilities.gd")
const Tuning=preload("res://menu/tuning.gd")
const CYAN=Color("80eaff")
const WARM=Color("ffbd72")
const DIM=Color(.55,.78,.88,.4)
var module:int
var level:int

static func comparison(frame:int,index:int,upgrade:bool)->Array:
	var lv:int=Profile.software[frame][index]
	var next:=lv+int(upgrade)
	match index:
		Systems.DIRECTOR:
			return [Tuning.metric("微调响应","%.0f","ms",1000./Systems.GAIN[lv],1000./Systems.GAIN[next] if upgrade else null),
				Tuning.metric("转向上限","%.1f","°/s",rad_to_deg(Systems.turn_limit(lv)),rad_to_deg(Systems.turn_limit(next)) if upgrade else null)]
		Systems.TERRAIN:
			return [Tuning.metric("保护次数","%d","次",lv,next if upgrade else null),["复飞不重置保护次数",""]]
		Systems.SCHEDULER:
			var rows:=[]
			for slot in 2:
				var spec:Dictionary=Skills.KIT[frame*2+slot]
				rows.append(Tuning.metric("QE"[slot]+" "+spec.title,"%.1f","s",Profile.logbook.skill_cooldown(frame,slot,lv),
					Profile.logbook.skill_cooldown(frame,slot,next) if upgrade else null))
			return rows
		_:
			var base:float=100.*Profile.logbook.recharge_factor(frame)
			return [Tuning.metric("恢复速率","%.0f","%",base*(1.+lv*Systems.RECHARGE),base*(1.+next*Systems.RECHARGE) if upgrade else null),
				["平飞、非加力时生效",""]]

# Compact diagrams share the same grid and signal colours as the HUD.
func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),Color(.01,.045,.08,.52))
	for i in 13:
		draw_line(Vector2(5+i*22,1),Vector2(5+i*22,131),Color(DIM,.10))
	for j in 6:
		draw_line(Vector2(0,11+j*22),Vector2(274,11+j*22),Color(DIM,.10))
	for corner in [Vector2(5,11),Vector2(269,11),Vector2(5,121),Vector2(269,121)]:
		draw_line(corner-Vector2(3,0),corner+Vector2(3,0),DIM)
		draw_line(corner-Vector2(0,3),corner+Vector2(0,3),DIM)
	match module:
		Systems.DIRECTOR:
			var lane:=PackedVector2Array()
			var trail:=PackedVector2Array()
			for i in 117:
				var u:=i/116.
				var y:=66.+sin(u*TAU)*24.
				lane.append(Vector2(21.+2*i,y))
				trail.append(Vector2(21.+2*i,y+28.*cos(u*8.)*exp(-level*2.*u)))
			draw_polyline(lane,Color(CYAN,.12),14.,true)
			draw_polyline(lane,CYAN,2.,true)
			draw_polyline(trail,WARM,1.5,true)
			draw_circle(trail[0],4,WARM,true,-1.,true)
			draw_circle(lane[-1],7,CYAN,false,2.,true)
			draw_circle(lane[-1],2,CYAN,true,-1.,true)
		Systems.TERRAIN:
			var ridge:=PackedVector2Array([Vector2(13,110),Vector2(50,93),Vector2(78,101),Vector2(123,66),Vector2(156,84),Vector2(203,61),Vector2(261,110)])
			draw_colored_polygon(ridge,Color(DIM,.25))
			draw_polyline(ridge,DIM,1.5,true)
			draw_dashed_line(Vector2(24,26),Vector2(129,84),WARM,2.,5.,true,true)
			var escape:=Curve2D.new()
			escape.add_point(Vector2(24,26),Vector2.ZERO,Vector2(99,54))
			escape.add_point(Vector2(240,22),Vector2(-122,15))
			draw_polyline(escape.get_baked_points(),CYAN,2.5,true)
			draw_circle(Vector2(24,26),4,CYAN,true,-1.,true)
			draw_polyline(PackedVector2Array([Vector2(230,17),Vector2(241,22),Vector2(232,30)]),CYAN,2.,true)
		Systems.SCHEDULER:
			for i in 2:
				var at:=Vector2(87+100*i,66)
				var tone:=CYAN if i==0 else WARM
				draw_arc(at,36,0,TAU,60,DIM,2.,true)
				draw_arc(at,36,-PI*.5,PI*(.37+.32*i+.14*level),56,tone,4.,true)
				draw_string(ThemeDB.fallback_font,at+Vector2(-17,8), "QE"[i],HORIZONTAL_ALIGNMENT_CENTER,34,23,tone)
		Systems.RECOVERY:
			for i in 12:
				var x:float=33.+17.*i
				var tint:=CYAN if i<5 else (WARM if i<7+2*level else DIM)
				draw_colored_polygon(PackedVector2Array([Vector2(x,91),Vector2(x+12,91),Vector2(x+25,41),Vector2(x+13,41)]),tint)
