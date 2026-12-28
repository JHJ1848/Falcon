extends RefCounted
## Single-surface, indexed flight version of the hangar's machined outlet.
## UV = alloy / heat load. UV2 = unit radial hinge axis * linkage number.
const Tool = preload("res://menu/hangar/engine_turning.gd")
const Pattern = preload("res://menu/hangar/engine_pattern.gd")
const HEEL := .129
enum { BASE = 1, SLEEVE, CRADLE, LEAF, SEAL, ROTOR, PISTON, THROAT }

var _form: Pattern
var _lod: int
var _sides: int
var _xyz := PackedVector3Array()
var _normal := PackedVector3Array()
var _finish := PackedVector2Array()
var _joint := PackedVector2Array()
var _faces := PackedInt32Array()

static func ram_length(form: Pattern) -> float:
	# The VX gimbal has a much longer stroke. Nested, fixed-length tubes
	# still overlap at maximum deflection and fit between pins when stowed.
	return .135+.015*(form.level-1) if form.frame == 2 else .276*form.reach+.033

func build(form: Pattern, lod: int) -> ArrayMesh:
	_form = form
	_lod = lod
	_sides = [form.count*3, mini(32, form.count*2), mini(16, form.count)][lod]
	_socket()
	_flameholder()
	if lod == 2:
		_silhouette()
	else:
		_drives()
		_leaves()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _xyz
	arrays[Mesh.ARRAY_NORMAL] = _normal
	arrays[Mesh.ARRAY_TEX_UV] = _finish
	arrays[Mesh.ARRAY_TEX_UV2] = _joint
	arrays[Mesh.ARRAY_INDEX] = _faces
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out

func _array(t: Tool, role: int, count := 1, origin := Vector3.ZERO, offset := 0.,
		roots := false) -> void:
	var joints := PackedVector2Array()
	joints.resize(t._pos.size())
	var indices := t._idx.duplicate()
	for i in count:
		var theta := offset + TAU*i/count
		# KX has two upper mounting saddles at 33 and 147 degrees. Its fin
		# passes through one of them. Drive those leaves from the sync ring
		# rather than running exposed pushrods through the tail structure.
		if roots and _form.frame == 1 and sin(theta) > 0. and absf(asin(sin(theta))-.585) < .21:
			continue
		var turn := Basis(Vector3.BACK, theta)
		var start := _xyz.size()
		_xyz.append_array(Transform3D(turn, turn*origin)*t._pos)
		_normal.append_array(Transform3D(turn, Vector3.ZERO)*t._norm)
		_finish.append_array(t._spec)
		if role == THROAT or (role == LEAF and count == 1):
			# Each vertex of the continuous throat has its own local axis.
			for j in joints.size():
				var p := t._pos[j]
				joints[j] = Vector2(p.x, p.y).normalized()*role
		else:
			joints.fill(Vector2(cos(theta), sin(theta))*role)
		_joint.append_array(joints)
		for j in indices.size():
			indices[j] = t._idx[j]+start
		_faces.append_array(indices)

func _socket() -> void:
	# Begin inside the stock Cowling, which terminates at z=4.835. Only the
	# fixed adapter transitions from round to the VX elliptical cross-section.
	var t := Tool.new()
	var e := _form.aspect
	var n := _sides
	var z := _form.hinge_z
	var r := _form.hinge_r
	if _form.frame == 2:
		Pattern.Chamber.fairing(t,_lod)
		t.band(4.735,.914,4.768,.921,Tool.STEEL,.07,n)
	else:
		t.band(4.62, .852, 4.768, .921, Tool.CASE, .07, n)
	if _lod == 2:
		t.band(4.768, .921, 5.025, .892, Tool.BLUED, .2, n, Vector2.ONE, e)
		t.band(5.025, .892, 5.054, .787, Tool.STEEL, .22, n, e, e)
		_array(t, BASE)
		t = Tool.new()
		t.band(4.844, .789, z+.027, r+.033, Tool.COLD, .22, n)
		_array(t, CRADLE)
		return
	t.band(4.768, .921, 4.935, .901, Tool.BLUED, .16, n, Vector2.ONE, e)
	t.band(4.935, .901, 5.025, .892, Tool.STEEL, .16, n, e, e)
	t.band(5.025, .892, 5.054, .807, Tool.NICKEL, .23, n, e, e)
	if _lod == 0:
		t.land(4.735, .909, .029, .018, Tool.COLD, .08, Tool.HONED, n)
		t.band(4.934, .902, 4.955, .913, Tool.COLD, .11, n, e, e)
		t.band(4.955, .913, 4.963, .897, Tool.TI, .18, n, e, e)
	_array(t, BASE)
	# Rounded bearing rides under the fixed socket even at full VX vector.
	t = Tool.new()
	t.band(4.857, .749, 5.041, .841, Tool.BLUED, .26, n)
	t.band(5.041, .841, z-.022, r+.023, Tool.COLD, .21, n)
	t.band(z-.022, r+.023, z+.031, r+.018, Tool.TI, .26, n)
	t.band(z+.031, r+.018, z+.009, r-.112, Tool.SOOT, .41, n)
	t.land(z-.047, r+.016, .026, .017, Tool.STEEL, .24, Tool.HONED, n)
	_array(t, CRADLE)

func _drives() -> void:
	var z := _form.hinge_z
	var r := _form.hinge_r
	var n := _sides
	var count := _form.count
	var heel := Vector3(r+.082, 0., z-HEEL)
	var t := Tool.new()
	t.turn([Vector2(heel.z-.049, r-.022), Vector2(heel.z-.035, r+.078),
			Vector2(heel.z+.021, r+.078), Vector2(heel.z+.037, r-.027)], Tool.STEEL, .19, n)
	if _lod == 0:
		t.land(heel.z-.031, r+.077, .016, .009, Tool.COLD, .09, Tool.TI, n)
		if _form.level >= 3:
			t.land(heel.z+.009, r+.077, .011, .007, Tool.BRASS, .13, Tool.STEEL, n)
	_array(t, SLEEVE)
	if _lod == 0:
		t = Tool.new()
		t.pin(heel-Vector3(0., .056, 0.), heel+Vector3(0., .056, 0.), .029, Tool.BLUED, 7, .25)
		_array(t, SLEEVE, count, Vector3.ZERO, 0., true)
		var pin := Vector3(r+.045, 0., z)
		var span := Vector3(0., .686*r*tan(PI/count), 0.)
		t = Tool.new()
		t.pin(pin-span, pin+span, .029, Tool.HONED, 8, .22)
		for side: float in [-1., 1.]:
			var q := pin + side*span*.82
			t.pin(q-Vector3(.062, 0., 0.), q+Vector3(.038, 0., 0.), .034, Tool.BLUED, 6, .23)
		_array(t, CRADLE, count)
	# Store the tube index in the integer part of Z and the distance along
	# that tube in the fraction. Only the overlap changes when the jack moves.
	t = Tool.new()
	var segments := 5 if _form.frame == 2 else 2
	var length_m := ram_length(_form)
	var cuts := 6 if _lod == 0 else 4
	for i in segments:
		var radius := lerpf(.028, .014, float(i)/(segments-1))
		var tag := Tool.COLD if i == 0 else (Tool.HONED if i == segments-1 else Tool.TI)
		var end := i+length_m
		t.band(i, radius, end, radius, tag, .16, cuts)
		if i == 0 and _lod == 0:
			t.band(end-.022, .032, end, .032, Tool.TI, .15, cuts)
			t.band(end, .032, end, radius, Tool.STEEL, .14, cuts)
		if i+1 < segments:
			t.band(end, radius, end, radius-.014/(segments-1), Tool.BLUED, .17, cuts)
	_array(t, PISTON, count, Vector3.ZERO, 0., true)

func _sheet(t: Tool, seal: bool, metal: int) -> void:
	# Outer face, thermal barrier and a physical rolled edge at the exit.
	var upper := []
	var lower := []
	var stages := 4 if _lod == 0 else 2
	var columns := 1 if seal and _lod > 0 else 2
	for j in stages+1:
		var u := float(j)/stages
		var outside := PackedVector3Array()
		var inside := PackedVector3Array()
		for k in columns+1:
			var v := -1.+2.*k/columns
			var p := _form._point(u, v, 0., seal)
			if seal:
				p.y *= 1.16
				# Broader overlap under the swept corners of the trailing edge.
				p.z += .42*absf(v)*_form.chevron*pow(u,5.)
			outside.append(p+Vector3(-.061 if seal else .018, 0., 0.))
			inside.append(p+Vector3(-.075 if seal else -.020, 0., 0.))
		upper.append(outside)
		lower.append(inside)
	t.skin(upper, metal, .54 if seal else .4)
	t.skin(lower, Tool.CERAMIC if _form.level >= 2 or seal else Tool.BLUED, .91 if seal else .78, true)
	for k in columns:
		t.face(lower[-1][k], upper[-1][k], upper[-1][k+1], lower[-1][k+1], Tool.TI, .61)
	if not seal or _lod == 0:
		for j in stages:
			t.face(upper[j][0], upper[j+1][0], lower[j+1][0], lower[j][0], Tool.STEEL, .64 if seal else .46)
			t.face(lower[j][-1], lower[j+1][-1], upper[j+1][-1], upper[j][-1], Tool.HONED, .64 if seal else .38)

func _rib(t: Tool, lo: float, hi: float, center: float, width: float, height: float, tag: int) -> void:
	# A pressed, tapered reinforcement following the actual converging leaf.
	var rows := []
	for k in 3:
		var u := lerpf(lo, hi, k*.5)
		var row := PackedVector3Array()
		for j in 4:
			var edge := j == 0 or j == 3
			var w := width*(1. if edge else .74)*(1.-.064*k)
			var v := center+(-w if j < 2 else w)
			row.append(_form._point(u, v, .006 if edge else height, false))
		rows.append(row)
	t.skin(rows, tag, .385)
	t.face(rows[0][3], rows[0][2], rows[0][1], rows[0][0], Tool.BLUED, .36)
	t.face(rows[-1][0], rows[-1][1], rows[-1][2], rows[-1][3], Tool.TI, .41)

func _leaves() -> void:
	var t := Tool.new()
	var base := Vector3(_form.hinge_r, 0., _form.hinge_z)
	var metal: int = [Tool.NICKEL, Tool.TI, Tool.CARBON][_form.frame]
	_sheet(t, false, metal)
	_rib(t, .055, .932 if _form.frame == 1 else .795, 0., .212, .045, Tool.STEEL)
	if _lod == 0:
		if _form.frame == 1:
			_rib(t, .435, .934, 0., .134, .061, Tool.TI)
		if _form.frame == 2:
			_rib(t, .808, .992, 0., .938, .032, Tool.TILE)
		if _form.level >= 2:
			for side in [-1., 1.]:
				_rib(t, .212, .57, side*.549, .26, .032, Tool.TILE if _form.frame == 2 else Tool.CERAMIC)
		if _form.level >= 3:
			for side in [-1., 1.]:
				_rib(t, .617, .911, side*.817, .116, .036, Tool.STEEL)
		if _form.level >= 5:
			for side in [-1., 1.]:
				_rib(t, .706, .961, side*.455, .18, .039, Tool.TILE)
		if _form.frame == 2 and _form.level >= 6:
			_rib(t,.16,.52,0.,.152,.071,Tool.TI)
			if _form.level >= 7:
				_rib(t,.58,.874,0.,.091,.063,Tool.BRASS)
	if _form.level >= 4:
		# Recessed, split-film ceramic liner behind the aft cooling slot.
		var rows := []
		for u: float in [.428, .467, .714, .947]:
			var row := PackedVector3Array()
			for v: float in [-.91, 0., .91]:
				row.append(_form._point(u, v, -.014 if u < .46 else -.046, false))
			rows.append(row)
		t.skin(rows, Tool.CERAMIC, .734, true)
		for k in 2:
			t.face(rows[-1][k], _form._point(.947, k*.91-.91, -.019, false),
					_form._point(.947, k*.91, -.019, false), rows[-1][k+1], Tool.NICKEL, .68)
	_array(t, LEAF, _form.count, base)
	var eye := _form.anchor()
	t = Tool.new()
	t.pin(eye-Vector3(.085, 0., 0.), eye+Vector3(.017, 0., 0.), .044, Tool.BLUED, 7 if _lod == 0 else 4, .23)
	if _lod == 0:
		t.pin(eye-Vector3(0., .051, 0.), eye+Vector3(0., .051, 0.), .022, Tool.TI, 7, .18)
	_array(t, LEAF, _form.count, base, 0., true)
	t = Tool.new()
	_sheet(t, true, Tool.BLUED)
	_array(t, SEAL, _form.count, base, PI/_form.count)

func _silhouette() -> void:
	var t := Tool.new()
	var z := _form.hinge_z
	var r := _form.hinge_r
	var lip := _form._radius(1.)
	var tip := z+_form.reach-_form.chevron*.22
	var middle := z+_form.reach*.5
	var throat := _form._radius(.5)
	var n := _sides
	var metal: int = [Tool.NICKEL, Tool.TI, Tool.CARBON][_form.frame]
	t.band(z, r+.025, middle, throat+.018, metal, .35, n)
	t.band(middle, throat+.018, tip, lip+.014, metal, .44, n)
	t.band(tip, lip+.014, tip, lip-.043, Tool.TI, .62, n)
	t.band(tip, lip-.043, z, r-.04, Tool.CERAMIC, .78, n)
	_array(t, LEAF)

func _flameholder() -> void:
	if _form.frame == 2:
		var liner := Tool.new()
		liner.band(4.871,.912,4.87,.001,Tool.SOOT,.46,_sides)
		Pattern.Chamber.liner(liner,_form.aspect,_form.level,_lod)
		_array(liner,BASE)
		if _lod<2: _turbine(4.94,.674)
		return
	var z := 5.368+.009*(_form.level-1)
	var r := .467+.007*(_form.level-1)
	var n := _sides
	var t := Tool.new()
	# A floating convergent shield hides the airframe hardpoints. The KX
	# root extends into the casing as far as z=5.724, radius=.54 m. The
	# visible turbine stays deep inside the fixed tube, behind that shield.
	var throat: float = [5.638,5.814,5.632][_form.frame]+.006*(_form.level-1)
	var cover := _form._radius((throat-_form.hinge_z)/_form.reach)-.018
	if _lod == 2:
		t.band(throat, cover, throat+.011, r-.034, Tool.BLUED, .74, n)
		_array(t, THROAT)
		t = Tool.new()
		t.band(throat-.034, r+.056, throat-.034, .001, Tool.FLAME, .98, n)
		_array(t, CRADLE)
		return
	if _lod == 0:
		var land := lerpf(.485, cover, .46)
		t.band(throat-.056, cover-.002, throat-.014, land+.014, Tool.BLUED, .73, n)
		t.band(throat-.014, land+.014, throat-.023, land+.006, Tool.TI, .64, n)
		t.band(throat-.023, land+.006, throat-.021, land-.007, Tool.SOOT, .51, n)
		t.band(throat-.021, land-.007, throat-.006, land-.013, Tool.NICKEL, .69, n)
		t.band(throat-.006, land-.013, throat+.011, .485, Tool.TILE, .76, n)
	else:
		t.band(throat-.056, cover-.002, throat+.011, .485, Tool.BLUED, .73, n)
	t.band(throat+.011, .485, throat+.008, .447, Tool.NICKEL, .73, n)
	t.band(throat+.008, .447, throat-.012, .425, Tool.TI, .78, n)
	t.band(throat-.012, .425, throat-.098, .439, Tool.TILE, .79, n)
	_array(t, THROAT)
	t = Tool.new()
	# Staggered rings and a return flange produce an unbroken dark backing
	# behind the floating throat at both extremes of the valve travel.
	t.band(throat-.101, .603, throat-.052, .514, Tool.BLUED, .64, n)
	t.band(throat-.052, .514, z+.073, r-.017, Tool.TILE, .76, n)
	t.band(z+.073, r-.017, z, r, Tool.NICKEL, .83, n)
	t.band(z, r, z, .001, Tool.SOOT, .98, n)
	if _lod == 0:
		var ridge := lerpf(z+.073, throat-.052, .57)
		var rail := lerpf(r-.017, .514, .57)
		t.band(ridge+.022, rail+.012, ridge+.016, rail-.014, Tool.TI, .69, n)
		t.band(ridge+.016, rail-.014, ridge-.009, rail-.017, Tool.BLUED, .78, n)
		t.band(ridge-.009, rail-.017, ridge-.013, rail+.008, Tool.CERAMIC, .81, n)
		if _form.level >= 3:
			t.band(ridge-.041, rail-.011, ridge-.047, rail-.029, Tool.FLAME, .91, n)
	t.band(z, r-.026, z+.067, r-.051, Tool.FLAME, .95, n)
	t.band(z+.067, r-.051, z+.061, r-.076, Tool.NICKEL, .87, n)
	t.band(z+.061, r-.076, z+.031, r-.082, Tool.BLUED, .8, n)
	if _lod == 0:
		var ring := r*(.593 if _form.frame == 1 else .636)
		t.band(z+.048, ring+.026, z+.089, ring+.011, Tool.STEEL, .83, n)
		t.band(z+.089, ring+.011, z+.091, ring-.008, Tool.FLAME, .93, n)
		t.band(z+.091, ring-.008, z+.051, ring-.023, Tool.NICKEL, .86, n)
		if _form.level >= 4:
			t.band(z+.043, .204, z+.074, .188, Tool.FLAME, .97, n)
			t.band(z+.074, .188, z+.051, .173, Tool.CERAMIC, .86, n)
	_array(t, CRADLE)
	_turbine(z,r)

func _turbine(z:float, r:float) -> void:
	var t: Tool
	if _lod == 0:
		t = Tool.new()
		t.face(Vector3(.146, -.009, z+.087), Vector3(r-.062, -.024, z+.069),
				Vector3(r-.062, .001, z+.069), Vector3(.146, .013, z+.087), Tool.NICKEL, .81)
		t.face(Vector3(.146, .013, z+.087), Vector3(r-.062, .001, z+.069),
				Vector3(r-.062, .019, z+.051), Vector3(.146, .017, z+.068), Tool.BLUED, .66)
		_array(t, BASE if _form.frame==2 else CRADLE, [6, 8, 8][_form.frame])
	t = Tool.new()
	var blades := _form.rear_count if _lod == 0 else _form.count
	var rows := []
	for i in 3:
		var u := i*.5
		var radius := lerpf(.119, r-.046, u)
		var skew := (.06+1.71*u*u+.032*_form.level*u)*TAU/blades
		var row := PackedVector3Array()
		for j in 3:
			var theta := skew + (j-1.)*PI/blades*(1.09-.23*u)
			row.append(Vector3(radius*cos(theta), radius*sin(theta), z+.011+.016*j+.008*float(j==1)))
		rows.append(row)
	t.skin(rows, Tool.FAN, .87, true)
	_array(t, ROTOR, blades)
	t = Tool.new()
	t.turn([Vector2(z+.011, .153), Vector2(z+.066, .151), Vector2(z+.127, .072),
			Vector2(z+.137, .001)], Tool.BLUED, .68, _form.count)
	if _lod == 0:
		t.land(z+.049, .149, .021, .013, Tool.STEEL, .61, Tool.HONED, _form.count)
	_array(t, ROTOR)
