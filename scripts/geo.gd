extends RefCounted
## Mesh, material and texture helpers for the procedural placeholder geometry.
## Everything built here is meant to be swapped for real art later.


static func mat(color: Color, metal := 0.0, rough := 0.8) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metal
	m.roughness = rough
	return m


static func glass_mat() -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.albedo_color = Color(0.70, 0.84, 0.95, 0.13)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.metallic = 0.2
	m.roughness = 0.03
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func unshaded(color: Color) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


static func add_mesh(parent: Node3D, mesh: Mesh, material: Material, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var n = MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = material
	n.position = pos
	n.rotation = rot
	parent.add_child(n)
	return n


static func box(parent: Node3D, size: Vector3, material: Material, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var b = BoxMesh.new()
	b.size = size
	return add_mesh(parent, b, material, pos, rot)


static func cyl(parent: Node3D, r_top: float, r_bot: float, h: float, material: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, segs := 16) -> MeshInstance3D:
	var c = CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	return add_mesh(parent, c, material, pos, rot)


static func sphere(parent: Node3D, r: float, material: Material, pos := Vector3.ZERO, segs := 24) -> MeshInstance3D:
	var s = SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = segs
	s.rings = segs / 2
	return add_mesh(parent, s, material, pos)


static func torus(parent: Node3D, r: float, tube: float, material: Material, pos := Vector3.ZERO, rot := Vector3(PI / 2, 0, 0)) -> MeshInstance3D:
	var t = TorusMesh.new()
	t.inner_radius = r - tube
	t.outer_radius = r + tube
	t.rings = 32
	t.ring_segments = 6
	return add_mesh(parent, t, material, pos, rot)


# --- custom meshes -------------------------------------------------------------

## Adds a triangle wound so its front face points along the given normals.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3) -> void:
	if (b - a).cross(c - a).dot(na + nb + nc) > 0.0:
		var t = b
		b = c
		c = t
		var tn = nb
		nb = nc
		nc = tn
	st.set_normal(na)
	st.add_vertex(a)
	st.set_normal(nb)
	st.add_vertex(b)
	st.set_normal(nc)
	st.add_vertex(c)


## Point on the fuselage: theta 0 = belly, PI/2 = right side, PI = top.
static func _tp(theta: float, r: float, z: float) -> Vector3:
	return Vector3(r * sin(theta), -r * cos(theta), z)


## Part of a (possibly tapered) tube along Z, from angle t0 to t1.
static func tube_mesh(z0: float, z1: float, r0: float, r1: float, t0: float, t1: float, inward: bool, segs := 36) -> ArrayMesh:
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n = maxi(2, int(ceil(segs * (t1 - t0) / TAU)))
	var s = -1.0 if inward else 1.0
	for i in n:
		var a = t0 + (t1 - t0) * i / n
		var b = t0 + (t1 - t0) * (i + 1) / n
		var p0 = _tp(a, r0, z0)
		var p1 = _tp(b, r0, z0)
		var p2 = _tp(b, r1, z1)
		var p3 = _tp(a, r1, z1)
		var na = Vector3(sin(a), -cos(a), 0) * s
		var nb = Vector3(sin(b), -cos(b), 0) * s
		_tri(st, p0, p1, p2, na, nb, nb)
		_tri(st, p0, p2, p3, na, nb, na)
	return st.commit()


## Hemisphere with its pole on +Z and its rim in the XY plane.
static func dome_mesh(r: float, segs := 28, rings := 10) -> ArrayMesh:
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in rings:
		var a0 = PI / 2 * j / rings
		var a1 = PI / 2 * (j + 1) / rings
		for i in segs:
			var t0 = TAU * i / segs
			var t1 = TAU * (i + 1) / segs
			var q0 = _sp(t0, a0)
			var q1 = _sp(t1, a0)
			var q2 = _sp(t1, a1)
			var q3 = _sp(t0, a1)
			_tri(st, q0 * r, q1 * r, q2 * r, q0, q1, q2)
			_tri(st, q0 * r, q2 * r, q3 * r, q0, q2, q3)
	return st.commit()


static func _sp(t: float, a: float) -> Vector3:
	return Vector3(sin(t) * sin(a), -cos(t) * sin(a), cos(a))


## Flat slab from a 2D outline. Wings: points are (x, z), thickness on Y.
## Fin (fin = true): points are (z, y), thickness on X.
static func slab_mesh(pts: PackedVector2Array, th: float, fin := false) -> ArrayMesh:
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var idx = Geometry2D.triangulate_polygon(pts)
	var h = th / 2.0
	for k in range(0, idx.size(), 3):
		for sgn in [1.0, -1.0]:
			var nrm = _sv(0, sgn, 0, fin)
			var a = _sv(pts[idx[k]].x, h * sgn, pts[idx[k]].y, fin)
			var b = _sv(pts[idx[k + 1]].x, h * sgn, pts[idx[k + 1]].y, fin)
			var c = _sv(pts[idx[k + 2]].x, h * sgn, pts[idx[k + 2]].y, fin)
			_tri(st, a, b, c, nrm, nrm, nrm)
	var ctr = Vector2.ZERO
	for p in pts:
		ctr += p
	ctr /= pts.size()
	for i in pts.size():
		var p0 = pts[i]
		var p1 = pts[(i + 1) % pts.size()]
		var e = p1 - p0
		var nn = Vector2(e.y, -e.x).normalized()
		if nn.dot((p0 + p1) / 2.0 - ctr) < 0:
			nn = -nn
		var n3 = _sv(nn.x, 0, nn.y, fin)
		var q0 = _sv(p0.x, h, p0.y, fin)
		var q1 = _sv(p1.x, h, p1.y, fin)
		var q2 = _sv(p1.x, -h, p1.y, fin)
		var q3 = _sv(p0.x, -h, p0.y, fin)
		_tri(st, q0, q1, q2, n3, n3, n3)
		_tri(st, q0, q2, q3, n3, n3, n3)
	return st.commit()


static func _sv(a: float, off: float, b: float, fin: bool) -> Vector3:
	return Vector3(off, b, a) if fin else Vector3(a, off, b)


static func lines_mesh(pts: PackedVector3Array) -> ArrayMesh:
	var arr = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pts
	var m = ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arr)
	return m


# --- generated textures --------------------------------------------------------

static func soft_texture(size: int, blobs: int, seed_value: int, shaded: bool) -> ImageTexture:
	var img = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var rng = RandomNumberGenerator.new()
	rng.seed = seed_value
	var bl = []
	for i in blobs:
		if blobs == 1:
			bl.append(Vector3(size / 2.0, size / 2.0, size / 2.0))
		else:
			bl.append(Vector3(size * (0.2 + rng.randf() * 0.6), size * (0.36 + rng.randf() * 0.32), size * (0.12 + rng.randf() * 0.2)))
	for y in size:
		for x in size:
			var a = 0.0
			for b in bl:
				var d = Vector2(x, y).distance_to(Vector2(b.x, b.y)) / b.z
				a += maxf(0.0, 1.0 - d * d) * (0.55 if blobs > 1 else 1.0)
			var edge = Vector2(x, y).distance_to(Vector2(size, size) / 2.0) / (size / 2.0)
			a = clampf(a, 0.0, 1.0) * clampf((1.0 - edge) * 4.0, 0.0, 1.0)
			var shade = 1.0
			if shaded:
				shade = lerpf(0.78, 1.0, clampf(1.25 - float(y) / size, 0.0, 1.0))
			img.set_pixel(x, y, Color(shade, shade, shade * 1.02, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func panel_texture() -> ImageTexture:
	var w = 256
	var h = 64
	var img = Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.10, 0.11, 0.11))
	for i in 14:
		var cx = 18 + (i % 7) * 36
		var cy = 16 + (i / 7) * 32
		var dirv = Vector2(cos(i * 1.7), sin(i * 1.7))
		for y in range(cy - 13, cy + 14):
			for x in range(cx - 13, cx + 14):
				if x < 0 or y < 0 or x >= w or y >= h:
					continue
				var d = Vector2(x - cx, y - cy)
				var r = d.length()
				if r > 12.0:
					continue
				var c = Color(0.9, 0.88, 0.82)
				if r <= 10.0:
					c = Color(0.05, 0.05, 0.05)
					var along = d.dot(dirv)
					var perp = absf(d.x * dirv.y - d.y * dirv.x)
					if along > 0.0 and along < 8.5 and perp < 1.0:
						c = Color(0.95, 0.9, 0.75)
					elif r > 8.0 and int(round(atan2(d.y, d.x) / (TAU / 12.0) * 4.0)) % 4 == 0:
						c = Color(0.7, 0.7, 0.65)
				img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
