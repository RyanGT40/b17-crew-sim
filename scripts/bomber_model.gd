extends RefCounted
## Builds the placeholder B-29: exterior, engines, remote turrets and the crew interior.
## Aircraft-local axes: -Z forward (nose), +Y up, +X right wing. 1 unit = 1 metre.
## When real art arrives, replace build() with an imported scene and keep the
## returned dictionary shape (props, turrets) so the rest of the game still works.

const Geo = preload("res://scripts/geo.gd")
const R := 1.45
const ENG_X := [-13.2, -6.8, 6.8, 13.2]


## Fuselage radius at a point along its length (tapers toward the tail).
static func rad(z: float) -> float:
	if z <= 7.0:
		return R
	if z >= 14.6:
		return 0.72
	var t = (z - 7.0) / 7.6
	return R + (0.72 - R) * (t * t * 0.4 + t * 0.6)


static func build(b: Node3D) -> Dictionary:
	var M = {
		"metal": Geo.mat(Color("c3c6c9"), 0.75, 0.38),
		"dark": Geo.mat(Color(0.14, 0.15, 0.16), 0.4, 0.55),
		"zinc": Geo.mat(Color("7b8852"), 0.0, 0.85),
		"zinc_d": Geo.mat(Color("67734a"), 0.0, 0.85),
		"wood": Geo.mat(Color("6e5a3e"), 0.0, 0.9),
		"leather": Geo.mat(Color("5a3b26"), 0.0, 0.8),
		"yellow": Geo.mat(Color("c9a227"), 0.0, 0.6),
		"glass": Geo.glass_mat(),
		"frame": Geo.unshaded(Color(0.16, 0.18, 0.2)),
	}
	_exterior(b, M)
	var props = _engines(b, M)
	var turrets = _turrets(b, M)
	_interior(b, M)
	return {"props": props, "turrets": turrets}


# --- exterior --------------------------------------------------------------------

static func _shell(b: Node3D, M: Dictionary, z0: float, z1: float, gaps: Array, inner: bool) -> void:
	var spans = []
	var s = 0.0
	gaps.sort_custom(func(p, q): return p[0] < q[0])
	for g in gaps:
		spans.append([s, g[0] - g[1] / 2.0])
		s = g[0] + g[1] / 2.0
	spans.append([s, TAU])
	for sp in spans:
		if sp[1] - sp[0] < 0.001:
			continue
		Geo.add_mesh(b, Geo.tube_mesh(z0, z1, rad(z0), rad(z1), sp[0], sp[1], false), M.metal)
		if inner:
			Geo.add_mesh(b, Geo.tube_mesh(z0, z1, rad(z0) - 0.06, rad(z1) - 0.06, sp[0], sp[1], true), M.zinc)


static func _exterior(b: Node3D, M: Dictionary) -> void:
	# Fuselage, with openings for the sighting blisters.
	_shell(b, M, -11.6, -9.5, [], true)
	_shell(b, M, -9.5, 1.0, [], false)
	_shell(b, M, 1.0, 1.8, [], true)
	_shell(b, M, 1.8, 2.6, [[PI, 0.8]], true)
	_shell(b, M, 2.6, 3.75, [], true)
	_shell(b, M, 3.75, 4.65, [[PI / 2, 0.75], [PI * 1.5, 0.75]], true)
	_shell(b, M, 4.65, 7.0, [], true)
	for i in 8:
		_shell(b, M, 7.0 + i * 0.8, 7.0 + (i + 1) * 0.8, [], true)

	# Glazed nose and its frames.
	Geo.add_mesh(b, Geo.dome_mesh(R), M.glass, Vector3(0, 0, -13.5), Vector3(0, PI, 0))
	Geo.add_mesh(b, Geo.tube_mesh(-13.5, -11.6, R, R, 0, TAU, false), M.glass)
	var fp = PackedVector3Array()
	var rr = R + 0.01
	for k in 12:
		var th = k / 12.0 * TAU
		for j in 8:
			fp.append(_np(th, j / 8.0 * PI / 2, rr))
			fp.append(_np(th, (j + 1) / 8.0 * PI / 2, rr))
		fp.append(_np(th, PI / 2, rr))
		fp.append(Vector3(sin(th) * rr, -cos(th) * rr, -11.6))
	for an in [0.4, 0.85, 1.25]:
		for k in 32:
			fp.append(_np(k / 32.0 * TAU, an, rr))
			fp.append(_np((k + 1) / 32.0 * TAU, an, rr))
	for z in [-13.5, -12.5, -11.6]:
		for k in 32:
			var a = k / 32.0 * TAU
			var c = (k + 1) / 32.0 * TAU
			fp.append(Vector3(sin(a) * rr, -cos(a) * rr, z))
			fp.append(Vector3(sin(c) * rr, -cos(c) * rr, z))
	Geo.add_mesh(b, Geo.lines_mesh(fp), M.frame)

	# Sighting blisters and tail-gunner glazing.
	Geo.sphere(b, 0.5, M.glass, Vector3(0, 1.38, 2.2))
	Geo.sphere(b, 0.5, M.glass, Vector3(1.38, 0, 4.2))
	Geo.sphere(b, 0.5, M.glass, Vector3(-1.38, 0, 4.2))
	Geo.add_mesh(b, Geo.tube_mesh(13.4, 14.2, rad(13.4), rad(14.2), 0, TAU, false), M.glass)
	Geo.add_mesh(b, Geo.dome_mesh(rad(14.2)), M.glass, Vector3(0, 0, 14.2))

	# Wings, tailplane, fin.
	for sg in [1.0, -1.0]:
		var w = PackedVector2Array([Vector2(1.2 * sg, -6.2), Vector2(22.5 * sg, -2.9), Vector2(22.5 * sg, -0.9), Vector2(1.2 * sg, 0.3)])
		Geo.add_mesh(b, Geo.slab_mesh(w, 0.5), M.metal, Vector3(0, -0.4, 0))
		var hs = PackedVector2Array([Vector2((rad(10.6) - 0.05) * sg, 10.6), Vector2(10 * sg, 12.6), Vector2(10 * sg, 13.9), Vector2((rad(14.4) - 0.05) * sg, 14.4)])
		Geo.add_mesh(b, Geo.slab_mesh(hs, 0.25), M.metal, Vector3(0, 0.2, 0))
	var fin = PackedVector2Array([Vector2(8.2, 1.4), Vector2(12.6, 8.4), Vector2(14.2, 8.4), Vector2(14.6, 0.72), Vector2(11.4, 1.12)])
	Geo.add_mesh(b, Geo.slab_mesh(fin, 0.35, true), M.metal)


static func _np(th: float, an: float, rr: float) -> Vector3:
	return Vector3(sin(th) * sin(an) * rr, -cos(th) * sin(an) * rr, -13.5 - cos(an) * rr)


static func _engines(b: Node3D, M: Dictionary) -> Array:
	var props = []
	for x in ENG_X:
		Geo.cyl(b, 0.5, 0.86, 7.5, M.metal, Vector3(x, -0.35, -5.6), Vector3(PI / 2, 0, 0))
		Geo.cyl(b, 0.9, 0.9, 0.7, M.dark, Vector3(x, -0.35, -9.05), Vector3(PI / 2, 0, 0))
		var p = Node3D.new()
		p.position = Vector3(x, -0.35, -9.55)
		b.add_child(p)
		Geo.cyl(p, 0.0, 0.36, 0.8, M.metal, Vector3(0, 0, -0.3), Vector3(-PI / 2, 0, 0))
		for k in 4:
			var pv = Node3D.new()
			pv.rotation.z = k * PI / 2
			p.add_child(pv)
			Geo.box(pv, Vector3(0.32, 2.5, 0.06), M.dark, Vector3(0, 1.25, 0))
		props.append(p)
	return props


static func _turret(b: Node3D, M: Dictionary, pos: Vector3, bottom: bool, y0: float, dome: bool, pmin: float, pmax: float) -> Dictionary:
	var n = Node3D.new()
	n.position = pos
	n.rotation.y = y0
	b.add_child(n)
	if dome:
		Geo.add_mesh(n, Geo.dome_mesh(0.58, 18, 6), M.metal, Vector3.ZERO, Vector3(PI / 2 if bottom else -PI / 2, 0, 0))
	var p = Node3D.new()
	p.position.y = (-0.26 if bottom else 0.26) if dome else 0.0
	n.add_child(p)
	var tips = []
	for s in [-0.15, 0.15]:
		Geo.cyl(p, 0.055, 0.04, 1.7, M.dark, Vector3(s, 0, -0.95), Vector3(PI / 2, 0, 0), 8)
		var t = Node3D.new()
		t.position = Vector3(s, 0, -1.85)
		p.add_child(t)
		tips.append(t)
	Geo.box(p, Vector3(0.5, 0.22, 0.5), M.metal, Vector3(0, 0, -0.05))
	return {"node": n, "pivot": p, "tips": tips, "y0": y0, "yaw": y0, "pitch": 0.0, "pmin": pmin, "pmax": pmax, "alt": 0}


static func _turrets(b: Node3D, M: Dictionary) -> Dictionary:
	return {
		"tf": _turret(b, M, Vector3(0, 1.42, -8.5), false, 0.0, true, -0.15, 1.5),
		"ta": _turret(b, M, Vector3(0, 1.42, 5.8), false, PI, true, -0.15, 1.5),
		"bf": _turret(b, M, Vector3(0, -1.42, -8.0), true, 0.0, true, -1.5, 0.12),
		"ba": _turret(b, M, Vector3(0, -1.42, 5.8), true, PI, true, -1.5, 0.12),
		"tl": _turret(b, M, Vector3(0, -0.42, 14.75), false, PI, false, -0.7, 0.7),
	}


# --- interior --------------------------------------------------------------------

static func _ramp(b: Node3D, M: Dictionary, z0: float, z1: float, y0: float, y1: float) -> void:
	var dz = z1 - z0
	var dy = y1 - y0
	Geo.box(b, Vector3(0.85, 0.06, sqrt(dz * dz + dy * dy)), M.wood, Vector3(0, (y0 + y1) / 2 - 0.03, (z0 + z1) / 2), Vector3(-atan2(dy, dz), 0, 0))


static func _bulkhead(b: Node3D, M: Dictionary, z: float, door: bool) -> void:
	var c = CSGCylinder3D.new()
	c.radius = R - 0.06
	c.height = 0.05
	c.sides = 32
	c.material = M.zinc_d
	c.position = Vector3(0, 0, z)
	c.rotation = Vector3(PI / 2, 0, 0)
	b.add_child(c)
	# Inside the rotated cylinder: local Z = -world Y, local Y = world Z.
	var h: CSGShape3D
	if door:
		var bx = CSGBox3D.new()
		bx.size = Vector3(0.84, 0.3, 1.65)
		bx.position = Vector3(0, 0, 0.025)
		h = bx
	else:
		var hc = CSGCylinder3D.new()
		hc.radius = 0.45
		hc.height = 0.3
		hc.sides = 24
		hc.position = Vector3(0, 0, -0.75)
		h = hc
	h.operation = CSGShape3D.OPERATION_SUBTRACTION
	c.add_child(h)


static func _interior(b: Node3D, M: Dictionary) -> void:
	var panel = StandardMaterial3D.new()
	panel.albedo_texture = Geo.panel_texture()
	panel.roughness = 0.7
	var q = QuadMesh.new()

	# Floors and the ramps up into / down out of the crawl tunnel.
	Geo.box(b, Vector3(1.5, 0.06, 2.7), M.wood, Vector3(0, -0.91, -12.9))
	Geo.box(b, Vector3(2.3, 0.06, 2.1), M.wood, Vector3(0, -0.91, -10.55))
	Geo.box(b, Vector3(2.3, 0.06, 5.0), M.wood, Vector3(0, -0.9, 4.5))
	_ramp(b, M, -11.0, -9.55, -0.88, 0.30)
	_ramp(b, M, 1.0, 2.3, 0.30, -0.87)
	var z = 7.0
	while z < 13.9:
		var r = rad(z + 0.25)
		Geo.box(b, Vector3(r * 1.3, 0.05, 0.5), M.wood, Vector3(0, -0.6 * r - 0.03, z + 0.25))
		z += 0.5

	# Cockpit: instrument panel, seats, control columns, throttles.
	Geo.box(b, Vector3(1.9, 0.5, 0.5), M.dark, Vector3(0, -0.55, -13.05))
	q.size = Vector2(1.9, 0.45)
	Geo.add_mesh(b, q, panel, Vector3(0, -0.1, -12.93), Vector3(-0.35, 0, 0))
	Geo.box(b, Vector3(1.9, 0.47, 0.05), M.dark, Vector3(0, -0.1, -12.97), Vector3(-0.35, 0, 0))
	for x in [-0.55, 0.55]:
		Geo.box(b, Vector3(0.55, 0.1, 0.55), M.leather, Vector3(x, -0.45, -12.0))
		Geo.box(b, Vector3(0.55, 0.75, 0.1), M.leather, Vector3(x, -0.1, -11.72))
		Geo.cyl(b, 0.04, 0.04, 0.6, M.dark, Vector3(x, -0.55, -12.55))
		Geo.torus(b, 0.16, 0.022, M.dark, Vector3(x, -0.12, -12.62))
	Geo.box(b, Vector3(0.2, 0.35, 0.3), M.dark, Vector3(0, -0.5, -12.5))

	# Bombardier.
	Geo.box(b, Vector3(0.5, 0.1, 0.5), M.leather, Vector3(0, -0.5, -13.55))
	Geo.box(b, Vector3(0.25, 0.35, 0.35), M.dark, Vector3(0, -0.55, -14.05))
	Geo.cyl(b, 0.07, 0.07, 0.3, M.dark, Vector3(0, -0.3, -14.05))

	# Flight engineer (right) and radio operator (left).
	var eq = QuadMesh.new()
	eq.size = Vector2(1.5, 0.8)
	Geo.add_mesh(b, eq, panel, Vector3(1.16, 0.05, -10.5), Vector3(0, -PI / 2, 0))
	Geo.box(b, Vector3(0.08, 0.82, 1.52), M.dark, Vector3(1.21, 0.05, -10.5))
	Geo.box(b, Vector3(0.5, 0.08, 0.5), M.leather, Vector3(0.68, -0.45, -10.5))
	Geo.box(b, Vector3(0.6, 0.08, 1.0), M.wood, Vector3(-0.95, -0.2, -10.5))
	Geo.box(b, Vector3(0.45, 0.35, 0.5), M.dark, Vector3(-1.0, 0.08, -10.6))
	Geo.box(b, Vector3(0.5, 0.08, 0.5), M.leather, Vector3(-0.68, -0.45, -10.2))

	# Pressure bulkheads and the crawl tunnel over the bomb bays.
	_bulkhead(b, M, -9.55, false)
	_bulkhead(b, M, 1.0, false)
	_bulkhead(b, M, 7.0, true)
	Geo.add_mesh(b, Geo.tube_mesh(-9.55, 1.0, 0.45, 0.45, 0, TAU, true, 20), M.zinc, Vector3(0, 0.75, 0))
	z = -9.0
	while z < 1.0:
		Geo.torus(b, 0.43, 0.018, M.zinc_d, Vector3(0, 0.75, z))
		z += 0.9

	# Fuselage ribs.
	z = 1.3
	while z < 13.6:
		if absf(z - 2.2) > 0.5 and absf(z - 4.2) > 0.5:
			Geo.torus(b, rad(z) - 0.09, 0.03, M.zinc_d, Vector3(0, 0, z))
		z += 0.6
	z = -11.3
	while z < -9.6:
		Geo.torus(b, R - 0.09, 0.03, M.zinc_d, Vector3(0, 0, z))
		z += 0.6

	# Gunners' compartment: top gunner's raised seat, blister sights, ammo, oxygen.
	Geo.cyl(b, 0.1, 0.14, 1.5, M.dark, Vector3(0, -0.15, 2.65))
	Geo.box(b, Vector3(0.5, 0.1, 0.5), M.leather, Vector3(0, 0.35, 2.85))
	Geo.box(b, Vector3(0.35, 0.25, 0.3), M.dark, Vector3(0, 0.85, 2.3))
	for s in [-1.0, 1.0]:
		Geo.cyl(b, 0.07, 0.1, 0.9, M.dark, Vector3(s * 1.0, -0.45, 4.2))
		Geo.box(b, Vector3(0.2, 0.2, 0.3), M.dark, Vector3(s * 1.07, 0.05, 4.2))
		Geo.box(b, Vector3(0.45, 0.08, 0.45), M.leather, Vector3(s * 0.55, -0.45, 4.25))
		Geo.box(b, Vector3(0.4, 0.4, 0.7), M.zinc_d, Vector3(s * 0.95, -0.68, 6.2))
		for zz in [5.3, 5.6]:
			Geo.cyl(b, 0.11, 0.11, 0.6, M.yellow, Vector3(s * 1.1, 0.55, zz), Vector3(PI / 2, 0, 0))

	# Rear fuselage and tail gunner.
	for zz in [8.0, 9.5, 11.0]:
		Geo.cyl(b, 0.1, 0.1, 0.5, M.yellow, Vector3(0.6 * rad(zz), -0.05, zz), Vector3(PI / 2, 0, 0))
	Geo.box(b, Vector3(0.45, 0.08, 0.45), M.leather, Vector3(0, -0.35, 13.3))
	Geo.box(b, Vector3(0.3, 0.3, 0.25), M.dark, Vector3(0, -0.1, 13.85))

	# Dim cabin lights so the interior reads when the sun is shadowed out.
	for l in [[Vector3(0, 0.9, -11.2), 4.0], [Vector3(0, 0.95, -4.0), 6.0], [Vector3(0, 1.0, 4.2), 5.0], [Vector3(0, 0.55, 10.5), 4.0]]:
		var o = OmniLight3D.new()
		o.position = l[0]
		o.omni_range = l[1]
		o.light_energy = 0.55
		o.light_color = Color(1.0, 0.86, 0.66)
		b.add_child(o)
