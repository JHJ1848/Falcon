extends Control

# Enamel, brushed-metal rim and graduated wing bars, all drawn at the final
# screen size. The glyph inside the medal comes from the hangar icon set.
var wings:=false
var earned:=false
var rank_id:=1
const COLD=Color("93dcf9")
const WARM=Color("ffc576")

func _polygon(vertices:Array,color:Color):
	var points:=PackedVector2Array(vertices)
	draw_colored_polygon(points,color)
	points.append(points[0])
	draw_polyline(points,color.lightened(.16),.8,true)

func _draw():
	var trim:=WARM if earned or (wings and rank_id>=9) else COLD
	var ink:=Color("152d40")
	var inset:=Color("2c5268")
	var at:=size*.5
	if wings:
		for side in [-1.,1.]:
			draw_set_transform(at,0.,Vector2(side,1.))
			for i in 3:
				var w:=137.-i*21.
				var y:=i*13.-19.
				_polygon([Vector2(31,y),Vector2(w,y-10.),Vector2(w-17.,y+2.),Vector2(31,y+10.)],
					trim.darkened(.06+i*.16))
			draw_line(Vector2(39.,-24.),Vector2(143.,-34.),Color(trim,.45),1.5,true)
			draw_line(Vector2(49.,27.),Vector2(100.,18.),Color(trim,.42),1.,true)
	else:
		draw_set_transform(at)
		for side in [-1.,1.]:
			draw_set_transform(at,0.,Vector2(side,1.))
			_polygon([Vector2(4,6),Vector2(16,12),Vector2(21,34),Vector2(13,30),
				Vector2(7,36),Vector2(2,16)],trim.darkened(.42))
	draw_set_transform(at)
	var radius:=40. if wings else 26.
	var center:=Vector2.ZERO if wings else Vector2(0,-5)
	draw_circle(center,radius+2.,ink)
	draw_circle(center,radius,trim.darkened(.35))
	draw_circle(center,radius-3.,inset)
	draw_circle(center,radius-5.,ink)
	draw_arc(center,radius-1.,PI*.87,PI*1.89,36,trim.lightened(.25),2.3,true)
	draw_arc(center,radius-5.,.15,2.9,24,trim.darkened(.13),1.4,true)
	if wings:
		_polygon([Vector2(0,-25),Vector2(8,-4),Vector2(22,5),Vector2(22,11),Vector2(5,6),
			Vector2(3,15),Vector2(8,20),Vector2(0,19),Vector2(-8,20),Vector2(-3,15),
			Vector2(-5,6),Vector2(-22,11),Vector2(-22,5),Vector2(-8,-4)],trim)
		for i in 4:
			var x:float=(i-1.5)*16.
			var col:=trim if i<(rank_id-1)%4+1 else inset
			_polygon([Vector2(x,45),Vector2(x+5,50),Vector2(x,55),Vector2(x-5,50)],col)
	draw_set_transform(Vector2.ZERO)
