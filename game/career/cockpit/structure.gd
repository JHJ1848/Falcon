extends RefCounted
# Dimensions along Z are millimetres. Cross sections are laid out on the eye's
# 74-degree projection, then lofted at independent stations in camera space.
# A 4:3 gate cuts off only the outer switch banks, never the flight displays.
const D = preload("res://career/cockpit/display.gd")
const FOCAL = 477.736
const EYE_RISE = 7.
const RUBBER = Color(.098, .110, .116, .12)
const GAP = Color(.048, .058, .066, .09)
const CAST = Color(.208, .227, .237, .29)
const COWL = Color(.14, .16, .17, .18)
const RIM = Color(.302, .325, .339, .55)
const STEEL = Color(.48, .49, .48, .79)
const KNOB = Color(.23, .242, .235, .42)
const BRASS = Color(.82, .53, .20, .58)
const STRIPE = Color(.66, .65, .59, .28)
const HUD_EDGE = Color(.48, .67, .64, .59)
var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _uv := PackedVector2Array()
var _host:Node3D

func build(host:Node3D, lcd:Material, glass:Material):
	_host = host
	var skin := ShaderMaterial.new()
	skin.shader = preload("res://career/cockpit/enamel.gdshader")
	skin.set_shader_parameter("grain", preload("res://impact/turbulence.tres"))
	_coaming()
	_mount(0., 274., 244., 128., 610.)
	for side in [-1., 1.]:
		_rail(side)
		_mount(side * 276., 294., 188., 94., 566.)
		_instruments(side)
		_brace(side)
	var pane := _glass_outline()
	_tube(pane, 1.26, HUD_EDGE, 6)
	_flush("PressureShell", skin)
	_screen(0., 274., 606., D.CENTRE)
	_screen(-276., 294., 562., D.LEFT)
	_screen(276., 294., 562., D.RIGHT)
	_dial(-456., 309., 506., D.FAN)
	_dial(456., 309., 506., D.LOAD)
	_flush("FlightInstruments", lcd)
	_fan(pane, Color.WHITE)
	_flush("Collimator", glass)

func _point(p:Vector3) -> Vector3:
	return Vector3(p.x * p.z / FOCAL, -(p.y + EYE_RISE) * p.z / FOCAL, -p.z) * .001

func _triangle(a:Vector3, b:Vector3, c:Vector3, col:Color, u:Vector2 = Vector2.ZERO, v:Vector2 = Vector2.ZERO, w:Vector2 = Vector2.ZERO):
	var p := _point(a)
	var q := _point(b)
	var r := _point(c)
	var normal := (r - p).cross(q - p).normalized()
	if normal.dot(p) > 0.:
		var swap := q
		q = r
		r = swap
		var tex := v
		v = w
		w = tex
		normal = -normal
	_v.append(p)
	_v.append(q)
	_v.append(r)
	_uv.append(u)
	_uv.append(v)
	_uv.append(w)
	for j in 3:
		_n.append(normal)
		_c.append(col)

func _face(a:Vector3, b:Vector3, c:Vector3, d:Vector3, col:Color):
	_triangle(a, b, c, col)
	_triangle(a, c, d, col)

func _fan(path:PackedVector3Array, col:Color):
	for i in range(1, path.size() - 1):
		_triangle(path[0], path[i], path[i + 1], col)

func _loft(a:PackedVector3Array, b:PackedVector3Array, col:Color):
	for i in range(1, a.size()):
		_face(a[i - 1], a[i], b[i], b[i - 1], col)

func _flush(label:String, mat:Material):
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _v
	arrays[Mesh.ARRAY_NORMAL] = _n
	arrays[Mesh.ARRAY_COLOR] = _c
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.name = label
	part.material_override = mat
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_host.add_child(part)
	_v = PackedVector3Array()
	_n = PackedVector3Array()
	_c = PackedColorArray()
	_uv = PackedVector2Array()

func _plate(x:float, y:float, w:float, h:float, z:float, chamfer:float) -> PackedVector3Array:
	var path := PackedVector3Array()
	for p in [Vector2(-1,-1), Vector2(1,-1), Vector2(1,1), Vector2(-1,1)]:
		var inner := Vector2(x + p.x * (w*.5 - chamfer), y + p.y * (h*.5 - chamfer))
		for i in 3:
			var shift := Vector2(p).normalized().rotated((i - 1) * PI * .25) * chamfer
			path.append(Vector3(inner.x + shift.x, inner.y + shift.y, z))
	path.append(path[0])
	return path

func _block(x:float, y:float, w:float, h:float, depth:float, bevel:float, col:Color):
	var rear := _plate(x, y, w, h, depth + bevel * 2.2, bevel * 1.7)
	var front := _plate(x, y, w - bevel * 2., h - bevel * 2., depth, bevel * .92)
	_loft(rear, front, Color(col.lightened(.078), col.a))
	_fan(front, col)

func _circle(x:float, y:float, r:float, z:float, segments:int) -> PackedVector3Array:
	var path := PackedVector3Array()
	for j in segments + 1:
		var theta := TAU * j / segments
		path.append(Vector3(x + r * cos(theta), y + r * sin(theta), z))
	return path

func _bushing(x:float, y:float, depth:float, radius:float, sides:int, col:Color):
	var outer := _circle(x, y, radius, depth + radius * .39, sides)
	var inner := _circle(x, y, radius * .82, depth, sides)
	_loft(outer, inner, col)
	_fan(inner, Color(col.darkened(.26), col.a))

func _screw(x:float, y:float, depth:float, radius:float = 3.1):
	_bushing(x, y, depth, radius + 1.1, 10, GAP)
	_bushing(x, y, depth - 1.4, radius, 10, STEEL)
	_fan(_circle(x, y, radius * .47, depth - 1.8, 6), GAP)

func _tube(path:PackedVector3Array, radius:float, col:Color, facets:int = 8):
	var previous := PackedVector3Array()
	for i in path.size():
		var direction := path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]
		var ortho := Vector3(direction.y, -direction.x, 0.).normalized()
		var section := PackedVector3Array()
		for k in facets + 1:
			var theta := k * TAU / facets
			section.append(path[i] + radius * (ortho * cos(theta) + Vector3.BACK * sin(theta) * 1.28))
		if i: _loft(previous, section, col)
		previous = section

func _coaming():
	# The rounded upper lip shades the instrument recesses. Side shoulders taper
	# into the lower canopy rails rather than ending in a horizontal screen bar.
	var template := [[0,162,864], [89,163,857], [117,168,846], [136,179,821],
		[156,201,794], [177,207,771], [286,213,732], [365,224,701],
		[408,235,678], [471,233,650], [553,215,593], [680,158,540], [960,101,515]]
	for sign_x in [-1., 1.]:
		var fore := PackedVector3Array()
		var lip := PackedVector3Array()
		var rim := PackedVector3Array()
		var foot := PackedVector3Array()
		for v in template:
			var x:float = sign_x * v[0]
			var depth:float = 658. - absf(x) * .216
			fore.append(Vector3(x, v[1], v[2]))
			lip.append(Vector3(x, v[1] + 14., depth))
			rim.append(Vector3(x, v[1] + 20., depth - 5.))
			foot.append(Vector3(x, 469., depth + 73.))
		_loft(fore, lip, COWL)
		_loft(lip, rim, CAST)
		_loft(rim, foot, GAP)
		_tube(lip, 2.6, KNOB)
		_tube(rim, 2.1, RUBBER)
		# Main seal and the thick covered side panel underneath it.
		_tube(fore, 2.4, RUBBER)
		_block(sign_x * 152., 290., 35., 167., 565., 3., CAST)
		for i in 6:
			_block(sign_x * 152., 231. + i * 21., 22., 14., 553., 2., RUBBER)
			_block(sign_x * 152., 230. + i * 21., 13., 2.2, 550., .45, STRIPE if i in [0, 3] else KNOB)
		for y in [215., 355.]: _screw(sign_x * 152., y, 558.)
	# HUD projector slot and its serrated light trap.
	_block(0., 174., 169., 23., 704., 3.2, RUBBER)
	_block(0., 173., 143., 12., 694., 1.7, GAP)
	for i in 4:
		_block(0., 170. + i * 2.2, 124., 1.48, 691., .27, CAST)
	for sign_x in [-1., 1.]:
		_screw(sign_x * 76., 174., 695., 2.2)

func _rail(s:float):
	# Elliptical canopy bow, double lip, fasteners and a routed defogging duct.
	var outer := PackedVector3Array()
	var recess := PackedVector3Array()
	var inner := PackedVector3Array()
	for i in 33:
		var t := i / 32.
		var theta := lerpf(-.86, .51, t)
		var x := 643. * cos(theta)
		var y := 555. * sin(theta) - 18.
		var z := 463. + t * 113.
		inner.append(Vector3(s * (x - 7.), y, z))
		recess.append(Vector3(s * (x + 2.), y, z - 20.))
		outer.append(Vector3(s * (x + 17.), y, z - 32.))
	_loft(inner, recess, RUBBER)
	_loft(recess, outer, CAST)
	_tube(inner, 2.9, KNOB)
	_tube(recess, 2.7, GAP)
	_tube(outer, 3.1, COWL)
	for i in range(3, 32, 4):
		var p := recess[i]
		_screw(p.x + 6. * s, p.y, p.z - 12., 2.6)
	var conduit := PackedVector3Array()
	for coords in [[659,100,433], [631,166,461], [594,201,475], [546,231,490], [516,254,492], [513,291,496]]:
		conduit.append(Vector3(s * coords[0], coords[1], coords[2]))
	_tube(conduit, 8., RUBBER)
	_tube(conduit, 4., GAP)
	for i in [1, 3, 4]:
		var node := conduit[i]
		_block(node.x, node.y, 18., 21., node.z - 14., 3., RIM)
		_screw(node.x, node.y, node.z - 17., 2.7)

func _mount(x:float, y:float, w:float, h:float, z:float):
	# Three stepped layers: die-cast bezel, recessed rubber and optical aperture.
	_block(x, y, w + 37., h + 40., z + 12., 5., CAST)
	_block(x, y, w + 22., h + 18., z + 5., 3., RUBBER)
	_block(x, y, w + 9., h + 7., z, 1.9, GAP)
	for sx in [-1., 1.]:
		for sy in [-1., 1.]:
			_screw(x + sx * (w*.5 + 10.), y + sy * (h*.5 + 10.), z + 6., 3.2)
	for j in 6:
		var xx := x + (j - 2.5) * (w - 10.) / 6.
		_block(xx, y - h*.5 - 12., 19., 8.8, z - 3., 1.25, KNOB)
		_block(xx, y - h*.5 - 12., 5., 1.35, z - 5., .28, STRIPE)
		if x != 0.:
			_block(xx, y + h*.5 + 12., 19., 8.8, z - 3., 1.25, KNOB)

func _instruments(s:float):
	var x := s * 456.
	_block(x, 312., 114., 126., 530., 7., CAST)
	_bushing(x, 309., 521., 52., 48, GAP)
	_bushing(x, 309., 512., 48., 48, KNOB)
	_bushing(x, 309., 509., 45., 48, GAP)
	for u in [-1., 1.]:
		for v in [-1., 1.]:
			_screw(x + u * 45., 309. + v * 45., 520.)
	# Outboard knurled selector wheels, witness marks and guarded switches.
	_block(s * 553., 307., 76., 156., 469., 6., CAST)
	for y in [266., 331.]:
		var at := s * 553.
		_bushing(at, y, 461., 24., 32, RUBBER)
		for i in 9:
			var angle := i * .56 - 2.24
			_block(at + sin(angle) * 28., y - cos(angle) * 28., 2.3, 3.6, 454., .4, STRIPE)
		_bushing(at, y, 443., 18., 18, KNOB)
		for i in 16:
			var ang := TAU * i / 16.
			_bushing(at + cos(ang) * 15., y + sin(ang) * 15., 441., 1.72, 5, COWL)
		_block(at, y - 8., 3., 10., 439., .6, STRIPE)
	_block(s * 615., 303., 41., 172., 420., 4.4, COWL)
	for i in 5:
		var yy := 235. + i * 31.
		_bushing(s * 615., yy, 410., 9., 8, STEEL)
		_tube(PackedVector3Array([Vector3(s * 615., yy, 406.), Vector3(s * 613., yy - 9., 394.)]), 3., KNOB)
		_block(s * 613., yy - 9., 10., 10., 389., 2., BRASS if i == 0 else CAST)

func _brace(s:float):
	var foot := Vector3(s * 130., 188., 637.)
	var pivot := Vector3(s * 113., 121., 697.)
	var ear := Vector3(s * 119., 97., 720.)
	_face(foot + Vector3(-13, 0, 0), foot + Vector3(13, 0, 0), ear + Vector3(6, 0, 0), ear - Vector3(6, 0, 0), COWL)
	_tube(PackedVector3Array([foot, pivot, ear]), 5.9, RUBBER)
	_tube(PackedVector3Array([foot, pivot]), 3.3, RIM)
	_bushing(pivot.x, pivot.y, 675., 9., 14, KNOB)
	_screw(pivot.x, pivot.y, 671., 3.6)
	_block(foot.x, 187., 29., 15., 625., 2.7, CAST)
	_screw(foot.x, 187., 621.)

func _glass_outline() -> PackedVector3Array:
	var points := PackedVector3Array()
	for p in [Vector2(-104,154),Vector2(-129,59),Vector2(-129,-66),Vector2(-122,-78),
		Vector2(-100,-86),Vector2(-60,-90),Vector2(0,-92),Vector2(60,-90),
		Vector2(100,-86),Vector2(122,-78),Vector2(129,-66),Vector2(129,59),Vector2(104,154)]:
		points.append(Vector3(p.x, p.y, 777. - p.y * .45))
	return points

func _screen(x:float, y:float, z:float, rect:Rect2):
	var extent := rect.size * .5
	var a := Vector3(x - extent.x, y - extent.y, z)
	var b := Vector3(x + extent.x, y - extent.y, z)
	var c := Vector3(x + extent.x, y + extent.y, z)
	var d := Vector3(x - extent.x, y + extent.y, z)
	var u := rect.position / Vector2(816., 136.)
	var v := rect.end / Vector2(816., 136.)
	_triangle(a, b, c, Color.WHITE, u, Vector2(v.x,u.y), v)
	_triangle(c, d, a, Color.WHITE, v, Vector2(u.x,v.y), u)

func _dial(x:float, y:float, z:float, rect:Rect2):
	var outer := _circle(x, y, 42., z, 48)
	var centre := Vector3(x, y, z)
	var texsize := Vector2(816., 136.)
	for i in 48:
		var a := outer[i]
		var b := outer[i + 1]
		var u := rect.get_center()
		_triangle(centre, a, b, Color.WHITE, u / texsize, (u + Vector2(a.x-x, a.y-y)) / texsize, (u + Vector2(b.x-x, b.y-y)) / texsize)


