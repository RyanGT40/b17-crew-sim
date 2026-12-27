extends RefCounted
## The B-17G, from helijah's model (CC BY 4.0, see CREDITS.md), loaded from models/b17.
##
## b17_parts.gltf is built from the original scene.gltf by tools/blender/build_parts.py.
## That step cuts out the landing gear and control surfaces as named nodes with their
## origins on their pivots (Gear_*, Ctl_*), and thins out the very dense engines.
##
## Turrets and propellers are still cut out here at load time: every surface that could
## hold one is split into connected pieces, and each piece is sorted by where it sits.
## Propeller blades go to spinning hubs; turret housings and guns go to yaw/pitch pivots
## placed so the guns point exactly where the gunner aims.
##
## Aircraft space (game axes): -Z forward, +X right, +Y up, origin at the model's centre.
## In Blender's axes (nose at -X, up +Z) that is (x, y, z) = (by, bz, bx).

const SRC := "res://models/b17/b17_parts.gltf"
## Cabin props (made by tools/blender/build_interior.py): Bomb_0.. in drop order, and
## Solid_* boxes that the walking proxy turns into collision.
const INTERIOR := "res://models/interior/interior.gltf"

## Main gear: how far the leg swings forward to retract. Tuned with
## tools/blender/pose_preview.py so the wheel tucks in with a third of it showing.
const GEAR_SWING := deg_to_rad(58.0)
const TAIL_RISE := 0.30
## Control surfaces: input that drives each, full throw in radians, and the way its
## trailing edge moves for positive input (+pitch nose up, +roll left wing down, +yaw left).
const SURFACES := {
	"Ctl_elevator_L": {"in": 0, "max": 0.35, "dir": Vector3.UP},
	"Ctl_elevator_R": {"in": 0, "max": 0.35, "dir": Vector3.UP},
	"Ctl_aileron_L": {"in": 1, "max": 0.26, "dir": Vector3.UP},
	"Ctl_aileron_R": {"in": 1, "max": 0.26, "dir": Vector3.DOWN},
	"Ctl_rudder": {"in": 2, "max": 0.35, "dir": Vector3.LEFT},
}

const ENG_X := [-6.5, -3.02, 3.02, 6.5]
## Engine positions, left to right, for damage smoke.
const ENG_POS := [Vector3(-6.5, -0.2, -6.9), Vector3(-3.02, -0.6, -7.5), Vector3(3.02, -0.6, -7.5), Vector3(6.5, -0.2, -6.9)]
## Approximate propeller hubs; the exact centre is measured from the blades.
const HUBS := [Vector3(-6.505, -0.225, -7.84), Vector3(-3.02, -0.625, -8.42), Vector3(3.015, -0.625, -8.42), Vector3(6.505, -0.225, -7.84)]

## Gun mounts: rest yaw for idling, and pitch limits.
const GUNS := {
	"chin": {"y0": 0.0, "pmin": -1.2, "pmax": 0.45},
	"top": {"y0": 0.0, "pmin": -0.05, "pmax": 1.45},
	"ball": {"y0": 0.0, "pmin": -1.55, "pmax": 0.05},
	"waistL": {"y0": PI / 2, "pmin": -1.0, "pmax": 0.9},
	"waistR": {"y0": -PI / 2, "pmin": -1.0, "pmax": 0.9},
	"tail": {"y0": PI, "pmin": -0.6, "pmax": 0.6},
}


## Which moving part a piece of a gun surface belongs to, or "" to leave it in place.
static func _gun_part(c: Vector3) -> String:
	if c.z < -9.5 and c.y < -0.95 and absf(c.x) < 0.7:
		return "chin"
	if c.z > -6.6 and c.z < -5.0 and c.y > 1.1 and absf(c.x) < 0.6:
		return "top"
	if c.z > -0.8 and c.z < 1.05 and c.y < -1.05 and absf(c.x) < 0.7:
		return "ball"
	if c.z > 2.2 and c.z < 3.2 and absf(c.x) > 0.7 and absf(c.x) < 1.45:
		return "waistL" if c.x < 0.0 else "waistR"
	if c.z > 10.7 and absf(c.x) < 0.5:
		return "tail"
	return ""


## Which part a piece of any other surface belongs to: turret housings and prop blades.
static func _other_part(c: Vector3, size: Vector3) -> String:
	var big = maxf(size.x, maxf(size.y, size.z))
	for i in 4:
		var h: Vector3 = HUBS[i]
		if absf(c.z - h.z) < 0.25 and size.z < 0.3 and big > 0.8 and big < 2.0 and Vector2(c.x - h.x, c.y - h.y).length() < 1.0:
			return "prop%d" % i
	if big > 1.25:
		return ""
	if c.z > -10.65 and c.z < -9.5 and c.y < -0.98 and absf(c.x) < 0.55:
		return "chin_h"
	if c.z > -6.55 and c.z < -5.5 and c.y > 1.1 and absf(c.x) < 0.55:
		return "top_h"
	if c.z > -0.8 and c.z < 0.45 and c.y < -1.05 and absf(c.x) < 0.65:
		return "ball_h"
	return ""


static func build(b: Node3D) -> Dictionary:
	var holder = Node3D.new()
	holder.name = "B17"
	holder.rotation.y = -PI / 2   # the file's nose points -X
	b.add_child(holder)
	var scene: Node3D = load(SRC).instantiate()
	holder.add_child(scene)
	var inner: Node3D = load(INTERIOR).instantiate()
	holder.add_child(inner)
	var to_b = b.global_transform.affine_inverse()
	# part name -> list of [mesh arrays in aircraft space, material]
	var pieces = {}
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		if mi.name.begins_with("Gear_") or mi.name.begins_with("Ctl_"):
			continue   # already separate, posed by pose()
		var mesh: Mesh = mi.mesh
		var xf: Transform3D = to_b * mi.global_transform
		var keep = ArrayMesh.new()
		var changed = false
		for s in mesh.get_surface_count():
			var mat: Material = mi.get_active_material(s)
			var arr = mesh.surface_get_arrays(s)
			var mname = mat.resource_name if mat else ""
			if mname.contains("texture"):
				_metal(mat)
			var is_gun = mname.contains("guns")
			var maybe = is_gun or mname.contains("texture") or mname.contains("transparent")
			if not maybe or (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() > 40000:
				keep.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
				keep.surface_set_material(keep.get_surface_count() - 1, mat)
				continue
			var split = _split(arr, xf, is_gun)
			for part in split:
				if part == "":
					keep.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, split[part])
					keep.surface_set_material(keep.get_surface_count() - 1, mat)
				else:
					changed = true
					if not pieces.has(part):
						pieces[part] = []
					pieces[part].append([split[part], mat])
		if changed:
			mi.mesh = keep
	return {"props": _props(b, pieces), "turrets": _turrets(b, pieces), "lights": _lights(b),
		"gear": _gear(scene, to_b), "surfaces": _surfaces(scene, to_b),
		"bombs": _bombs(inner), "solids": _solids(inner, to_b)}


# --- interior -------------------------------------------------------------------------

static func _bombs(inner: Node) -> Array:
	var out = []
	while true:
		var n = inner.find_child("Bomb_%d" % out.size(), true, false)
		if n == null:
			break
		out.append(n)
	return out


## Collision boxes for props that reach into a walking corridor, in aircraft space.
static func _solids(inner: Node, to_b: Transform3D) -> Array:
	var out = []
	for n in inner.find_children("Solid_*", "Node3D", true, false):
		var xf: Transform3D = to_b * n.global_transform
		var box = AABB(xf * Vector3(-0.5, -0.5, -0.5), Vector3.ZERO)
		for c in 8:
			box = box.expand(xf * Vector3(0.5 if c & 1 else -0.5, 0.5 if c & 2 else -0.5, 0.5 if c & 4 else -0.5))
		out.append(box)
	return out


## Shows as much of the bomb load as is left; the lowest bombs go first.
static func show_bombs(parts: Dictionary, left: int, full: int) -> void:
	var bombs: Array = parts.get("bombs", [])
	var shown = ceili(float(left) * bombs.size() / full) if full > 0 else 0
	for i in bombs.size():
		bombs[i].visible = i >= bombs.size() - shown


# --- landing gear and control surfaces --------------------------------------------

## A node that pose() moves, with its rest transform in aircraft space.
static func _rig(scene: Node, to_b: Transform3D, name: String) -> Dictionary:
	var n = scene.find_child(name, true, false) as Node3D
	if n == null:
		push_warning("B-17: no node " + name)
		return {}
	return {"node": n, "rest": to_b * n.global_transform, "parent": to_b * n.get_parent().global_transform}


static func _gear(scene: Node, to_b: Transform3D) -> Dictionary:
	var out = {}
	for s in ["L", "R"]:
		var leg = _rig(scene, to_b, "Gear_%s_leg" % s)
		var drag = _rig(scene, to_b, "Gear_%s_drag" % s)
		var link = _rig(scene, to_b, "Gear_%s_link" % s)
		var knee = _rig(scene, to_b, "Gear_%s_knee" % s)
		if leg.is_empty() or drag.is_empty() or link.is_empty() or knee.is_empty():
			continue
		out[s] = {"leg": leg, "drag": drag, "link": link, "knee": knee.rest.origin}
	var tail = _rig(scene, to_b, "Gear_T")
	if not tail.is_empty():
		out["T"] = tail
	return out


static func _surfaces(scene: Node, to_b: Transform3D) -> Array:
	var out = []
	for name in SURFACES:
		var r = _rig(scene, to_b, name)
		if r.is_empty():
			continue
		# The hinge is the node's local X. Turning by +angle about it moves the
		# trailing edge along axis x (centre - hinge); pick the sign that matches "dir".
		var axis: Vector3 = r.rest.basis.x.normalized()
		var mi = r.node as MeshInstance3D
		var centre: Vector3 = r.rest * mi.get_aabb().get_center()
		var sgn = signf(axis.cross(centre - r.rest.origin).dot(SURFACES[name].dir))
		out.append({"node": mi, "local": mi.transform, "in": SURFACES[name].in, "k": SURFACES[name].max * sgn})
	return out


## Places the moving parts. gear: 0 down, 1 up. pitch/roll/yaw: -1..1 control inputs.
static func pose(parts: Dictionary, gear: float, pitch: float, roll: float, yaw: float) -> void:
	var inp = [pitch, roll, yaw]
	for c in parts.get("surfaces", []):
		c.node.transform = c.local * Transform3D(Basis(Vector3.RIGHT, inp[c.in] * c.k), Vector3.ZERO)
	var g: Dictionary = parts.get("gear", {})
	for s in ["L", "R"]:
		if g.has(s):
			_pose_main(g[s], gear)
	if g.has("T"):
		_place(g.T, Transform3D(Basis(), Vector3(0, TAIL_RISE * gear, 0)) * g.T.rest)


## Main gear: the leg swings forward about its top pivot; the drag brace and link fold at
## the knee, solved as a two-link chain in the side plane (z, y).
static func _pose_main(r: Dictionary, gear: float) -> void:
	var P: Vector3 = r.leg.rest.origin
	var A: Vector3 = r.drag.rest.origin
	var B: Vector3 = r.link.rest.origin
	var K: Vector3 = r.knee
	var p2 = Vector2(P.z, P.y)
	var a2 = Vector2(A.z, A.y)
	var b2 = Vector2(B.z, B.y)
	var k2 = Vector2(K.z, K.y)
	# Forward is -z, so swinging the wheel forward and up is a clockwise turn here.
	var nb = p2 + (b2 - p2).rotated(-GEAR_SWING * gear)
	var nk = _knee(a2, (k2 - a2).length(), nb, (k2 - b2).length())
	# A counter-clockwise turn in (z, y) is a negative turn about +X.
	_place(r.leg, _about(P, -((nb - p2).angle() - (b2 - p2).angle())) * r.leg.rest)
	_place(r.drag, _about(A, -((nk - a2).angle() - (k2 - a2).angle())) * r.drag.rest)
	var moved = Transform3D(Basis(), Vector3(0, nb.y - B.y, nb.x - B.z))
	_place(r.link, moved * _about(B, -((nk - nb).angle() - (k2 - b2).angle())) * r.link.rest)


## The higher of the two circle intersections, so the knee folds up into the nacelle.
## At rest the linkage is locked nearly straight, so this joins the rest pose smoothly.
static func _knee(a: Vector2, ra: float, b: Vector2, rb: float) -> Vector2:
	var d = a.distance_to(b)
	var t = (ra * ra - rb * rb + d * d) / (2.0 * d)
	var h = sqrt(maxf(ra * ra - t * t, 0.0))
	var m = a + (b - a) * (t / d)
	var perp = Vector2(-(b - a).y, (b - a).x) / d
	var c1 = m + perp * h
	var c2 = m - perp * h
	return c1 if c1.y > c2.y else c2


## Rotation by `angle` about the aircraft's X axis through point p.
static func _about(p: Vector3, angle: float) -> Transform3D:
	return Transform3D(Basis(), p) * Transform3D(Basis(Vector3.RIGHT, angle), Vector3.ZERO) * Transform3D(Basis(), -p)


static func _place(r: Dictionary, xf_b: Transform3D) -> void:
	r.node.transform = r.parent.affine_inverse() * xf_b


## Bare aluminium rather than the file's flat white.
static func _metal(mat: Material) -> void:
	if mat is StandardMaterial3D:
		mat.metallic = 0.55
		mat.roughness = 0.42


## Splits one surface into parts. Returns part name -> surface arrays. Positions of the
## returned moving parts are converted to aircraft space; the "" remainder stays in the
## mesh's own space.
static func _split(arr: Array, xf: Transform3D, is_gun: bool) -> Dictionary:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	if idx.is_empty():
		idx = PackedInt32Array(range(v.size()))
	# Union-find over welded positions, so UV seams don't break a piece in two.
	var weld = {}
	var rep = PackedInt32Array()
	rep.resize(v.size())
	for i in v.size():
		var k = v[i].snapped(Vector3(1e-4, 1e-4, 1e-4))
		if not weld.has(k):
			weld[k] = weld.size()
		rep[i] = weld[k]
	var par = range(weld.size())   # an Array, so the lambda below shares it
	var find = func(x: int) -> int:
		while par[x] != x:
			par[x] = par[par[x]]
			x = par[x]
		return x
	for t in range(0, idx.size(), 3):
		var a = find.call(rep[idx[t]])
		par[find.call(rep[idx[t + 1]])] = a
		par[find.call(rep[idx[t + 2]])] = a
	var boxes = {}
	for i in v.size():
		var r = find.call(rep[i])
		var p = xf * v[i]
		if boxes.has(r):
			boxes[r] = (boxes[r] as AABB).expand(p)
		else:
			boxes[r] = AABB(p, Vector3.ZERO)
	var label = {}
	for r in boxes:
		var bx: AABB = boxes[r]
		label[r] = _gun_part(bx.get_center()) if is_gun else _other_part(bx.get_center(), bx.size)
	# Gather triangles per part, re-indexing vertices.
	var out = {}
	var maps = {}
	for t in range(0, idx.size(), 3):
		var part: String = label[find.call(rep[idx[t]])]
		if not out.has(part):
			out[part] = {"i": PackedInt32Array(), "v": PackedInt32Array()}
			maps[part] = {}
		var m: Dictionary = maps[part]
		for k in 3:
			var vi = idx[t + k]
			if not m.has(vi):
				m[vi] = m.size()
				out[part].v.append(vi)
			out[part].i.append(m[vi])
	var result = {}
	for part in out:
		result[part] = _subset(arr, out[part].v, out[part].i, xf if part != "" else Transform3D())
	return result


static func _subset(arr: Array, verts: PackedInt32Array, idx: PackedInt32Array, xf: Transform3D) -> Array:
	var res = []
	res.resize(Mesh.ARRAY_MAX)
	var src_v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nv = PackedVector3Array()
	for i in verts:
		nv.append(xf * src_v[i])
	res[Mesh.ARRAY_VERTEX] = nv
	if arr[Mesh.ARRAY_NORMAL] != null:
		var src_n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var nn = PackedVector3Array()
		for i in verts:
			nn.append((xf.basis * src_n[i]).normalized())
		res[Mesh.ARRAY_NORMAL] = nn
	if arr[Mesh.ARRAY_TANGENT] != null:
		var src_t: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT]
		var nt = PackedFloat32Array()
		for i in verts:
			var tv = (xf.basis * Vector3(src_t[i * 4], src_t[i * 4 + 1], src_t[i * 4 + 2])).normalized()
			nt.append_array([tv.x, tv.y, tv.z, src_t[i * 4 + 3]])
		res[Mesh.ARRAY_TANGENT] = nt
	if arr[Mesh.ARRAY_TEX_UV] != null:
		var src_uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		var nuv = PackedVector2Array()
		for i in verts:
			nuv.append(src_uv[i])
		res[Mesh.ARRAY_TEX_UV] = nuv
	res[Mesh.ARRAY_INDEX] = idx
	return res


## Adds a part's pieces as meshes under `parent`, whose aircraft-space transform is `at`.
static func _attach(parent: Node3D, at: Transform3D, list: Array) -> void:
	var m = ArrayMesh.new()
	for e in list:
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, e[0])
		m.surface_set_material(m.get_surface_count() - 1, e[1])
	var mi = MeshInstance3D.new()
	mi.mesh = m
	mi.transform = at.affine_inverse()
	parent.add_child(mi)


static func _verts(list: Array) -> PackedVector3Array:
	var out = PackedVector3Array()
	for e in list:
		out.append_array(e[0][Mesh.ARRAY_VERTEX])
	return out


static func _box(list: Array) -> AABB:
	var v = _verts(list)
	var bx = AABB(v[0], Vector3.ZERO)
	for p in v:
		bx = bx.expand(p)
	return bx


static func _props(b: Node3D, pieces: Dictionary) -> Array:
	var props = []
	for i in 4:
		var hub = Node3D.new()
		hub.name = "Prop%d" % i
		var list = pieces.get("prop%d" % i, [])
		var c: Vector3 = HUBS[i]
		if not list.is_empty():
			var v = _verts(list)
			c = Vector3.ZERO
			for p in v:
				c += p
			c /= v.size()   # three blades at 120 degrees: the average is the hub
			_attach(hub, Transform3D(Basis(), c), list)
		hub.position = c
		b.add_child(hub)
		props.append(hub)
	return props


## One gun mount per GUNS entry: a yaw node, a pitch pivot, the guns, and muzzle tips.
static func _turrets(b: Node3D, pieces: Dictionary) -> Dictionary:
	var out = {}
	for id in GUNS:
		var guns: Array = pieces.get(id, [])
		if guns.is_empty():
			push_warning("B-17: no guns found for " + id)
			continue
		# Each gun is a few pieces; the receiver is the biggest, the muzzle the one
		# farthest from it. That gives the direction the guns point in the model.
		var parts = _pieces(guns)
		parts.sort_custom(func(a, c): return a.n > c.n)
		var receivers = parts.filter(func(p): return p.n >= parts[0].n)
		# The muzzle is the piece farthest from the receiver. With twin guns it may be
		# the other gun's muzzle, but the sideways error cancels out over both guns.
		var dir = Vector3.ZERO
		for r in receivers:
			var far = r
			for p in parts:
				if p.c.distance_to(r.c) < 1.3 and p.c.distance_to(r.c) > far.c.distance_to(r.c):
					far = p
			dir += far.c - r.c
		dir = dir.normalized()
		var tips = []
		for r in receivers:
			var best = r
			var score = -INF
			for p in parts:
				var d: Vector3 = p.c - r.c
				var along = d.dot(dir)
				var sc = along - 3.0 * (d - dir * along).length()
				if d.length() < 1.3 and sc > score:
					score = sc
					best = p
			tips.append(best.c)
		var housing: Array = pieces.get(id + "_h", [])
		var at: Vector3 = _box(housing).get_center() if not housing.is_empty() else _box(guns).get_center()
		var rest_yaw = atan2(-dir.x, -dir.z)
		var rest_pitch = asin(clampf(dir.y, -1.0, 1.0))
		var node = Node3D.new()
		node.name = "Gun_" + id
		node.position = at
		node.rotation.y = rest_yaw
		b.add_child(node)
		var pivot = Node3D.new()
		pivot.rotation.x = rest_pitch
		node.add_child(pivot)
		var node_xf = node.transform
		var pivot_xf = node_xf * pivot.transform
		if not housing.is_empty():
			if id == "ball":
				_attach(pivot, pivot_xf, housing)   # the ball turns in both axes
			else:
				_attach(node, node_xf, housing)
		_attach(pivot, pivot_xf, guns)
		var tip_nodes = []
		for t in tips:
			var tn = Node3D.new()
			tn.position = pivot_xf.affine_inverse() * (t + dir * 0.05)
			pivot.add_child(tn)
			tip_nodes.append(tn)
		var g = GUNS[id]
		out[id] = {"node": node, "pivot": pivot, "tips": tip_nodes, "y0": g.y0, "yaw": rest_yaw, "pitch": rest_pitch,
			"pmin": g.pmin, "pmax": g.pmax, "alt": 0}
	return out


## Connected pieces of a part: centre and triangle count of each.
static func _pieces(list: Array) -> Array:
	var res = []
	for e in list:
		var arr = e[0]
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var weld = {}
		var rep = PackedInt32Array()
		rep.resize(v.size())
		for i in v.size():
			var k = v[i].snapped(Vector3(1e-4, 1e-4, 1e-4))
			if not weld.has(k):
				weld[k] = weld.size()
			rep[i] = weld[k]
		var par = range(weld.size())
		var find = func(x: int) -> int:
			while par[x] != x:
				par[x] = par[par[x]]
				x = par[x]
			return x
		for t in range(0, idx.size(), 3):
			var a = find.call(rep[idx[t]])
			par[find.call(rep[idx[t + 1]])] = a
			par[find.call(rep[idx[t + 2]])] = a
		var acc = {}
		for t in range(0, idx.size(), 3):
			var r = find.call(rep[idx[t]])
			if not acc.has(r):
				acc[r] = {"n": 0, "box": AABB(v[idx[t]], Vector3.ZERO)}
			acc[r].n += 1
			for k in 3:
				acc[r].box = (acc[r].box as AABB).expand(v[idx[t + k]])
		for r in acc:
			res.append({"n": acc[r].n, "c": (acc[r].box as AABB).get_center(), "size": (acc[r].box as AABB).size})
	return res


## Dim cabin lights so the interior isn't black.
static func _lights(b: Node3D) -> Array:
	var out = []
	for p in [Vector3(0, 0.0, -9.8), Vector3(0, 0.9, -7.2), Vector3(0, 0.8, -3.0), Vector3(0, 0.5, 1.5), Vector3(0, 0.3, 5.5), Vector3(0, 0.6, 9.5)]:
		var l = OmniLight3D.new()
		l.position = p
		l.omni_range = 3.5
		l.light_energy = 0.55
		l.light_color = Color(1.0, 0.86, 0.66)
		l.shadow_enabled = false
		b.add_child(l)
		out.append(l)
	return out


## Rough hit volumes in aircraft space: "f" fuselage/tail, "w" wing, "" miss.
static func hit_kind(lp: Vector3) -> String:
	var ax = absf(lp.x)
	if ax < 1.3 and lp.y > -1.9 and lp.y < 1.7 and lp.z > -11.4 and lp.z < 11.8:
		return "f"
	if ax < 15.8 and lp.y > -1.3 and lp.y < -0.2 and lp.z > -8.4 and lp.z < -0.5:
		return "w"
	if ax < 5.6 and lp.y > -0.3 and lp.y < 0.8 and lp.z > 8.4 and lp.z < 11.4:
		return "f"
	if ax < 0.35 and lp.y > 0.0 and lp.y < 4.8 and lp.z > 4.0 and lp.z < 11.5:
		return "f"
	return ""
