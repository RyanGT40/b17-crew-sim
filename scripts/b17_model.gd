extends RefCounted
## The B-17G, from helijah's model (CC BY 4.0, see CREDITS.md), loaded from models/b17.
##
## b17_parts.gltf is built from the original scene.gltf by tools/blender/build_parts.py.
## That step cuts out the landing gear and control surfaces as named nodes with their
## origins on their pivots (Gear_*, Ctl_*), reworks the cabin shell, and removes the
## model's own guns and ball turret, which were too small and too plain.
##
## The guns, their feed chutes and the ball turret come from models/guns; the cabin's
## contents from models/interior. The chin and top turret housings and the propeller blades
## are still cut out here at load time: every surface that could hold one is split into
## connected pieces, and each piece is sorted by where it sits.
##
## Aircraft space (game axes): -Z forward, +X right, +Y up, origin at the model's centre.
## In Blender's axes (nose at -X, up +Z) that is (x, y, z) = (by, bz, bx).

const Finish = preload("res://scripts/finish.gd")
const Items = preload("res://scripts/items.gd")

const SRC := "res://models/b17/b17_parts.gltf"
## Cabin props (made by tools/blender/build_interior.py): Bomb_0.. in drop order, and
## Solid_* boxes that the walking proxy turns into collision.
const INTERIOR := "res://models/interior/interior.gltf"
const ARMS := "res://models/guns/guns.gltf"

## Main gear: how far the leg swings forward to retract. Tuned with
## tools/blender/pose_preview.py so the wheel tucks in with a third of it showing.
const GEAR_SWING := deg_to_rad(58.0)
const TAIL_RISE := 0.44
## Control surfaces: input that drives each, full throw in radians, and the way its
## trailing edge moves for positive input (+pitch nose up, +roll left wing down, +yaw left).
const SURFACES := {
	"Ctl_elevator_L": {"in": 0, "max": 0.35, "dir": Vector3.UP},
	"Ctl_elevator_R": {"in": 0, "max": 0.35, "dir": Vector3.UP},
	"Ctl_aileron_L": {"in": 1, "max": 0.26, "dir": Vector3.UP},
	"Ctl_aileron_R": {"in": 1, "max": 0.26, "dir": Vector3.DOWN},
	"Ctl_flap_L": {"in": 3, "max": PI / 4, "dir": Vector3.DOWN},
	"Ctl_flap_R": {"in": 3, "max": PI / 4, "dir": Vector3.DOWN},
	"Ctl_rudder": {"in": 2, "max": 0.35, "dir": Vector3.LEFT},
}

const ENG_X := [-6.5, -3.02, 3.02, 6.5]
## Engine positions, left to right, for damage smoke.
const ENG_POS := [Vector3(-6.5, -0.2, -6.9), Vector3(-3.02, -0.6, -7.5), Vector3(3.02, -0.6, -7.5), Vector3(6.5, -0.2, -6.9)]
## Approximate propeller hubs; the exact centre is measured from the blades.
const HUBS := [Vector3(-6.505, -0.225, -7.84), Vector3(-3.02, -0.625, -8.42), Vector3(3.015, -0.625, -8.42), Vector3(6.505, -0.225, -7.84)]

## Gun mounts. at: the point the mount turns about. y0: heading when nobody mans it.
## The trunnions ride 168 mm above the inclined hatch track on a sliding
## beam (props.hatch_gun). The track slopes 16.3° down towards the tail, so
## at 34° above level the cradle already touches the bottom of the fork.
const HATCH_UP := Vector3(0, 0.9598053, 0.2806667)
const HATCH_AT := Vector3(0, 1.0025, -1.46) + HATCH_UP * 0.168
const HATCH_REST := deg_to_rad(25.0)
const HATCH_LOW := deg_to_rad(20.0)
const HATCH_HIGH := deg_to_rad(32.0)
const HATCH_SWING := deg_to_rad(42.0)

## parked: the heading the model's housing was built at. guns: where each gun's origin (its
## barrel axis at the receiver's front face) sits when the mount points straight ahead.
## flex: a hand-held gun on a yoke, rather than one in a turret.
const GUNS := {
	"chin": {"at": Vector3(0, -1.35, -10.08), "y0": 0.0, "parked": 0.0, "pmin": -1.2, "pmax": 0.45,
		"guns": [Vector3(-0.16, 0, -0.36), Vector3(0.16, 0, -0.36)]},
	"top": {"at": Vector3(0, 1.42, -6.02), "y0": 0.0, "parked": PI, "pmin": -0.05, "pmax": 1.45,
		"guns": [Vector3(-0.155, 0, -0.28), Vector3(0.155, 0, -0.28)]},
	"ball": {"at": Vector3(0, -1.6, -0.165), "y0": 0.0, "pmin": -1.55, "pmax": 0.05,
		"guns": [Vector3(-0.30, 0, -0.38), Vector3(0.30, 0, -0.38)]},
	"waistL": {"at": Vector3(-0.92, 0.118, 2.68), "y0": PI / 2, "pmin": -1.0, "pmax": 0.9, "flex": true, "guns": [Vector3(0, 0.052, -0.10)]},
	"waistR": {"at": Vector3(0.92, 0.118, 2.68), "y0": -PI / 2, "pmin": -1.0, "pmax": 0.9, "flex": true, "guns": [Vector3(0, 0.052, -0.10)]},
	"radio": {"at": HATCH_AT, "y0": PI, "pmin": HATCH_LOW, "pmax": HATCH_HIGH, "flex": true, "guns": [Vector3(0, 0.052, -0.10)]},
	"tail": {"at": Vector3(0, 0.03, 10.98), "y0": PI, "pmin": -0.5, "pmax": 0.5,
		"guns": [Vector3(-0.145, 0, 0), Vector3(0.145, 0, 0)]},
}
const MUZZLE := -0.79          # from a gun's origin, just past the end of its barrel
## Where a belt enters the receiver, on the gun's right (mirror x for the left).
const FEED := Vector3(0.0515, 0.030, 0.144)
## Ammunition chutes: which gun each feeds and from which side (1 its right, -1 its left).
## len: a loose chute of that length (48 in was standard), which arches up and in along lean,
## clear of the wall, as the gun moves. The others follow points from models/interior.
const CHUTES := {
	"waistL": {"gun": "waistL", "n": 0, "side": 1, "len": 1.22, "lean": Vector3(0.77, 0.64, 0)},
	"waistR": {"gun": "waistR", "n": 0, "side": -1, "len": 1.22, "lean": Vector3(-0.77, 0.64, 0)},
	"tailL": {"gun": "tail", "n": 1, "side": 1},
	"tailR": {"gun": "tail", "n": 0, "side": -1},
	"cheekL": {"fixed": "cheekL", "side": 1},
	"cheekR": {"fixed": "cheekR", "side": -1},
	"radio": {"gun": "radio", "n": 0, "side": 1},
}
const LINK := 0.025            # length of chute one link covers
## Cabin parts and chutes are drawn only this near to their middle. That covers the
## compartment you are in and those you can see through its doors, and nothing from outside.
const NEAR := 13.0
const LINK_NEAR := 2.5         # beyond this from its middle, a chute is drawn with plainer links


## Which moving part a piece belongs to: a turret housing, a propeller, or "" for neither.
static func _part_of(c: Vector3, size: Vector3) -> String:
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
	var arms: Node3D = load(ARMS).instantiate()
	Finish.apply([scene, inner, arms])
	var to_b = b.global_transform.affine_inverse()
	# part name -> list of [mesh arrays in aircraft space, material]
	var pieces = {}
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		if mi.name.begins_with("Panel_"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = NEAR
			continue
		if mi.name.begins_with("Gear_") or mi.name.begins_with("Ctl_"):   # posed by pose()
			for s in mi.mesh.get_surface_count():
				var fabric = mi.name.begins_with("Ctl_") and not mi.name.begins_with("Ctl_flap_")
				mi.set_surface_override_material(s, Finish.loose(mi.mesh.surface_get_material(s), "cloth" if fabric else "smooth"))
			continue
		var mesh: Mesh = mi.mesh
		# the engines are 144,000 triangles inside closed cowlings; the others are screws, seals and frames
		var material_name := mesh.surface_get_material(0).resource_name
		if material_name.contains("engine") or material_name.contains("screw") or mi.name in ["Airframe_fit_steel", "Airframe_fit_rubber", "Airframe_fit_bronze_green"]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var xf: Transform3D = to_b * mi.global_transform
		var keep = ArrayMesh.new()
		var changed = false
		for s in mesh.get_surface_count():
			var mat: Material = mi.get_active_material(s)
			var arr = mesh.surface_get_arrays(s)
			var mname = mat.resource_name if mat else ""
			var maybe = mname.contains("texture") or mname.contains("transparent")
			if not maybe or (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() > 40000:
				keep.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
				keep.surface_set_material(keep.get_surface_count() - 1, mat)
				continue
			var split = _split(arr, xf)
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
	var parts = {"props": _props(b, pieces), "turrets": _turrets(b, pieces, arms, scene, to_b), "lights": _lights(b), "night": _night_lights(b),
		"gear": _gear(scene, to_b), "surfaces": _surfaces(scene, to_b), "controls": _controls(inner, to_b),
		"bombs": _bombs(inner), "solids": _solids(inner, to_b), "items": Items.gather(inner, to_b)}
	# The mesh is shared, but two bombers must not share the same readings.
	var panel: MeshInstance3D = scene.find_child("Panel_instruments", true, false)
	panel.material_override = panel.get_active_material(0).duplicate()
	parts["instruments"] = panel.material_override
	parts["switches"] = {}
	for switch in scene.find_children("Panel_switch_*", "MeshInstance3D", true, false):
		parts.switches[switch.name.trim_prefix("Panel_switch_")] = _rig(scene, to_b, switch.name)
	parts["pointer"] = _rig(inner, to_b, "Nav_compass_needle")
	parts["boot"] = _boot(scene, to_b)
	var hatch: Dictionary = parts.turrets.radio
	pose_hatch(hatch, PI, HATCH_REST)
	var beam: Node3D = inner.find_child("Radio_carriage", true, false)
	beam.reparent(hatch.node)
	# The top turret turned as one piece, down to the platform its gunner stood on. The sight rode
	# on the yoke with the guns.
	for hung in [["Turret_top_frame", parts.turrets.top.node], ["Turret_top_sight", parts.turrets.top.pivot]]:
		var part: MeshInstance3D = inner.find_child(hung[0], true, false)
		part.reparent(hung[1])
		part.visibility_range_end = 3.0 * NEAR
	parts["chutes"] = _chutes(b, inner, to_b, parts.turrets, _fixed_guns(b, inner, to_b, arms), arms)
	arms.free()
	var inside = inner.find_children("*", "MeshInstance3D", true, false)
	for m in ["bronze_green", "canvas_od"]:       # the roof windows' frames and curtains come with the hull
		inside += scene.find_children("Airframe_fit_" + m, "MeshInstance3D", true, false)
	for g in inside:
		g.visibility_range_end = NEAR
		g.visibility_range_end_margin = 0.5
	follow(parts)
	return parts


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
	out["T"] = [_rig(scene, to_b, "Gear_T"), _rig(scene, to_b, "Gear_T_arm")].filter(func(r): return not r.is_empty())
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


## The pilots' columns, wheels and throttle levers.
static func _controls(inner: Node, to_b: Transform3D) -> Dictionary:
	var out = {}
	for name in ["Col_L", "Col_R", "Wheel_L", "Wheel_R", "Throttle"]:
		out[name] = _rig(inner, to_b, name)
	return out


## Places the moving parts. gear: 0 down, 1 up. pitch/roll/yaw: -1..1 control inputs.
static func pose(parts: Dictionary, gear: float, pitch: float, roll: float, yaw: float, throttle := 0.75, flaps := 0.0) -> void:
	var inp = [pitch, roll, yaw, flaps]
	for c in parts.get("surfaces", []):
		c.node.transform = c.local * Transform3D(Basis(Vector3.RIGHT, inp[c.in] * c.k), Vector3.ZERO)
	var g: Dictionary = parts.get("gear", {})
	for s in ["L", "R"]:
		if g.has(s):
			_pose_main(g[s], gear)
	for r in g.get("T", []):
		_place(r, Transform3D(Basis(), Vector3(0, TAIL_RISE * gear, 0)) * r.rest)
	var c: Dictionary = parts.get("controls", {})
	for s in ["L", "R"]:
		# pulling back tips the column aft; banking left turns the wheel to the left
		var tip = _about(c["Col_" + s].rest.origin, pitch * 0.17)
		_place(c["Col_" + s], tip * c["Col_" + s].rest)
		var w: Transform3D = c["Wheel_" + s].rest
		_place(c["Wheel_" + s], tip * _about(w.origin, roll * 1.1, Vector3(0, 0.33, 1).normalized()) * w)
	_place(c.Throttle, _about(c.Throttle.rest.origin, (0.75 - throttle) * 0.8) * c.Throttle.rest)


static func switches(parts: Dictionary, gear_up: bool, flap_motion: float, trim: float, ap: bool) -> void:
	for action in parts.switches:
		var rig = parts.switches[action]
		var tip = 0.0
		match action:
			"gear": tip = -0.55 if gear_up else 0.55
			"autopilot": tip = -0.55 if ap else 0.55
			"flaps_down": tip = 0.5 if flap_motion > 0.001 else 0.0
			"flaps_up": tip = -0.5 if flap_motion < -0.001 else 0.0
			"trim_up": tip = -0.6 * maxf(trim, 0)
			"trim_down": tip = -0.6 * minf(trim, 0)
		_place(rig, _about(rig.rest.origin, tip) * rig.rest)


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


## Rotation by `angle` about an axis through point p; by default the aircraft's X axis.
static func _about(p: Vector3, angle: float, axis := Vector3.RIGHT) -> Transform3D:
	return Transform3D(Basis(), p) * Transform3D(Basis(axis, angle), Vector3.ZERO) * Transform3D(Basis(), -p)


static func _place(r: Dictionary, xf_b: Transform3D) -> void:
	r.node.transform = r.parent.affine_inverse() * xf_b


## Splits one surface into parts. Returns part name -> surface arrays. Positions of the
## returned moving parts are converted to aircraft space; the "" remainder stays in the
## mesh's own space.
static func _split(arr: Array, xf: Transform3D) -> Dictionary:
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
		label[r] = _part_of(bx.get_center(), bx.size)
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
static func _attach(parent: Node3D, at: Transform3D, list: Array, finish := "metal") -> MeshInstance3D:
	var m = ArrayMesh.new()
	for e in list:
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, e[0])
		m.surface_set_material(m.get_surface_count() - 1, Finish.loose(e[1], finish))
	var mi = MeshInstance3D.new()
	mi.mesh = m
	mi.transform = at.affine_inverse()
	parent.add_child(mi)
	return mi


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
			var r = 0.0
			for p in v:
				r = maxf(r, Vector2(p.x - c.x, p.y - c.y).length())
			_attach(hub, Transform3D(Basis(), c), list, "smooth").name = "Blades"
			var disc = MeshInstance3D.new()
			disc.name = "Disc"
			disc.mesh = QuadMesh.new()
			disc.mesh.size = Vector2(2, 2)
			disc.mesh.material = Finish.propeller()
			disc.scale = Vector3(r, r, 1)
			disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			hub.add_child(disc)
			blur_prop(hub, false)
		hub.position = c
		b.add_child(hub)
		props.append(hub)
	return props


## A turning propeller is drawn as the disc its blades smear into, a stopped one as blades.
static func blur_prop(hub: Node3D, turning: bool) -> void:
	if hub.has_node("Disc"):
		hub.get_node("Disc").visible = turning
		hub.get_node("Blades").visible = not turning


## One gun mount per GUNS entry: a yaw node, a pitch pivot, the guns, and muzzle tips.
static func _turrets(b: Node3D, pieces: Dictionary, arms: Node, scene: Node, to_b: Transform3D) -> Dictionary:
	var out = {}
	for id in GUNS:
		var g: Dictionary = GUNS[id]
		var node = Node3D.new()
		node.name = "Gun_" + id
		node.position = g.at
		node.rotation.y = g.get("parked", g.y0)
		b.add_child(node)
		var pivot = Node3D.new()
		node.add_child(pivot)
		if id == "ball":
			_piece(arms, "Ball_yoke", node)
			_piece(arms, "Ball_shell", pivot)   # the ball turns in both axes
		elif pieces.has(id + "_h"):
			_attach(node, node.transform, pieces[id + "_h"])
		elif g.has("parked"):
			push_warning("B-17: no housing found for " + id)
		var trim = scene.find_child("Turret_" + id, true, false) as Node3D   # fittings that turn with it
		if trim:
			var at = to_b * trim.global_transform
			trim.get_parent().remove_child(trim)
			node.add_child(trim)
			trim.transform = node.transform.affine_inverse() * at
		var tips = []
		for at in g.guns:
			_gun(arms, g.get("flex", false), pivot).position = at
			if g.get("flex", false):
				_piece(arms, "Yoke", node).position = at
			var tip = Node3D.new()
			tip.position = at + Vector3(0, 0, MUZZLE)
			pivot.add_child(tip)
			tips.append(tip)
		node.rotation.y = g.y0
		out[id] = {"node": node, "pivot": pivot, "tips": tips, "y0": g.y0, "yaw": g.y0, "pitch": 0.0,
			"pmin": g.pmin, "pmax": g.pmax, "alt": 0}
	return out


static func _piece(arms: Node, name: String, parent: Node3D) -> MeshInstance3D:
	var mi = MeshInstance3D.new()
	mi.name = name
	mi.mesh = (arms.find_child(name, true, false) as MeshInstance3D).mesh
	parent.add_child(mi)
	return mi


## A machine gun, with a plain stand-in for when it is far away.
static func _gun(arms: Node, flex: bool, parent: Node3D) -> MeshInstance3D:
	var mi = _piece(arms, "AN_M2_flex" if flex else "AN_M2", parent)
	mi.visibility_range_end = NEAR
	_piece(arms, "AN_M2_far", mi).visibility_range_begin = NEAR
	return mi


# --- guns nobody mans, and the ammunition chutes ------------------------------------

static func _mark(inner: Node, to_b: Transform3D, name: String) -> Variant:
	var n = inner.find_child(name, true, false) as Node3D
	return null if n == null else to_b * n.global_position


## The beam rides round the ring, not across its diameter. The socket moves
## with it, so the breech and sight clear the track even at full elevation.
static func hatch_mount(dir: Vector3) -> Transform3D:
	var track := Basis.looking_at(dir.slide(HATCH_UP), HATCH_UP)
	return Transform3D(track, HATCH_AT - track.z * 0.24)


static func pose_hatch(tr: Dictionary, yaw: float, pitch: float) -> void:
	var dir := Basis.from_euler(Vector3(pitch, yaw, 0)) * Vector3.FORWARD
	tr.node.transform = hatch_mount(dir)
	tr.pivot.rotation.x = asin(clampf(dir.dot(HATCH_UP), -1, 1))
	tr.yaw = yaw
	tr.pitch = pitch


## Only the cheek guns remain fixed in their window sockets.
static func _fixed_guns(b: Node3D, inner: Node, to_b: Transform3D, arms: Node) -> Dictionary:
	var out = {}
	for id in ["cheekL", "cheekR"]:
		var at: Vector3 = _mark(inner, to_b, "Gun_%s_at" % id)
		var to: Vector3 = _mark(inner, to_b, "Gun_%s_to" % id)
		var gun = _gun(arms, true, b)
		gun.transform = Transform3D(Basis.looking_at(to - at), at)
		out[id] = gun.transform
	return out


static func _chutes(b: Node3D, inner: Node, to_b: Transform3D, turrets: Dictionary, fixed: Dictionary, arms: Node) -> Array:
	var out = []
	for id in CHUTES:
		var c: Dictionary = CHUTES[id].duplicate()
		c["p0"] = _mark(inner, to_b, "Chute_%s_p0" % id)
		c["d0"] = (_mark(inner, to_b, "Chute_%s_d" % id) - c.p0).normalized()
		var bullet = _mark(inner, to_b, "Chute_%s_x" % id)
		c["x0"] = Vector3.RIGHT if bullet == null else (bullet - c.p0).normalized()
		c["flip"] = bullet == null   # points either way: take the one that twists the chute least
		c["via"] = []
		while true:
			var v = _mark(inner, to_b, "Chute_%s_v%d" % [id, c.via.size()])
			if v == null:
				break
			c.via.append(v)
		c["mm"] = []
		for link in ["Chute_link", "Chute_link_far"]:
			var mm = MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = (arms.find_child(link, true, false) as MeshInstance3D).mesh
			var mi = MultiMeshInstance3D.new()
			mi.name = "%s_%s" % [link, id]
			mi.multimesh = mm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_begin = 0.0 if link == "Chute_link" else LINK_NEAR
			mi.visibility_range_end = LINK_NEAR if link == "Chute_link" else NEAR
			b.add_child(mi)
			c.mm.append(mm)
		# end fittings, banded red for a gun fed from its left and green for the right
		var fitting = "Chute_end_green" if c.side > 0 else "Chute_end_red"
		c["ends"] = [_piece(arms, fitting, b), _piece(arms, fitting, b)]
		c["mount"] = turrets.get(c.get("gun", ""))
		c["still"] = fixed.get(c.get("fixed", ""))
		c["at"] = Vector2.INF
		out.append(c)
	return out


## The canvas round the tail guns.
static func _boot(scene: Node, to_b: Transform3D) -> Dictionary:
	var mi = scene.find_child("Boot_tail", true, false) as MeshInstance3D
	if mi == null:
		push_warning("B-17: no node Boot_tail")
		return {}
	var mats = []
	for s in mi.mesh.get_surface_count():
		mats.append(mi.mesh.surface_get_material(s).duplicate())
		mi.set_surface_override_material(s, mats[s])
	mi.extra_cull_margin = 0.3
	return {"mats": mats, "xf": to_b * mi.global_transform, "at": Vector2.INF}


## The pointer of the navigator's radio compass, degrees clockwise from the nose as he sees it. The dial
## faces forward.
static func point(parts: Dictionary, degrees: float) -> void:
	var rig: Dictionary = parts.pointer
	_place(rig, _about(rig.rest.origin, deg_to_rad(degrees), Vector3.BACK) * rig.rest)


## Lays the chutes, and stretches the tail's canvas, to wherever the guns now point. Cheap
## when nothing has moved.
static func follow(parts: Dictionary) -> void:
	var boot: Dictionary = parts.get("boot", {})
	if not boot.is_empty():
		var t: Dictionary = parts.turrets.tail
		var now = Vector2(t.pitch, t.yaw)
		if now != boot.at:
			boot.at = now
			var p: Vector3 = GUNS.tail.at
			var turn = Transform3D(Basis(Vector3.UP, now.y) * Basis(Vector3.RIGHT, now.x) * Basis(Vector3.UP, -t.y0), p) * Transform3D(Basis(), -p)
			for m in boot.mats:
				m.set_shader_parameter("swing", Projection(boot.xf.affine_inverse() * turn * boot.xf))
	for c in parts.get("chutes", []):
		var gun: Transform3D
		var now = Vector2.ZERO
		if c.mount != null:
			now = Vector2(c.mount.pitch, c.mount.yaw)
			if (c.at as Vector2).is_finite() and now.distance_to(c.at) < 0.002:
				continue
			var g: Dictionary = GUNS[c.gun]
			gun = c.mount.node.transform * c.mount.pivot.transform * Transform3D(Basis(), g.guns[c.n])
		elif (c.at as Vector2).is_finite():
			continue
		else:
			gun = c.still
		c.at = now
		_lay(c, gun)


static func _lay(c: Dictionary, gun: Transform3D) -> void:
	var links = chute_links(c, gun)
	for mm in c.mm:
		if mm.instance_count != links.size():
			mm.instance_count = links.size()
		for i in links.size():
			mm.set_instance_transform(i, links[i])
	c.ends[0].transform = links[0].translated(links[0].basis.z * 0.004)
	c.ends[1].transform = links[links.size() - 1].translated(links[links.size() - 1].basis.z * -0.004)


## Where each link of a chute goes, from its box to a gun with transform `gun`.
static func chute_links(c: Dictionary, gun: Transform3D) -> Array:
	var s: float = c.side
	var into = gun.basis * Vector3(-s, 0, 0)            # the way the belt enters the gun
	var bullet = gun.basis * Vector3.FORWARD
	var p1: Vector3 = gun * Vector3(FEED.x * s, FEED.y, FEED.z)
	var pts = _slack(c.p0, c.d0, p1, into, c.len, c.lean) if c.has("len") else _through([c.p0] + c.via + [p1], c.d0, into)
	var dist = PackedFloat32Array([0.0])
	for i in range(1, pts.size()):
		dist.append(dist[i - 1] + pts[i].distance_to(pts[i - 1]))
	var total = dist[dist.size() - 1]
	# Carry the cross direction along without twisting, then share out the twist it needs to
	# arrive with its rounds lined up with the barrel.
	var tan = []
	for i in pts.size():
		tan.append((pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized())
	tan[0] = c.d0
	tan[tan.size() - 1] = into
	var xs = [c.x0]
	for i in range(1, pts.size()):
		var x: Vector3 = xs[i - 1]
		xs.append((x - tan[i] * x.dot(tan[i])).normalized())
	var last: Vector3 = xs[xs.size() - 1]
	var twist = last.signed_angle_to(bullet, into)
	if c.flip and absf(twist) > PI / 2:
		for i in xs.size():
			xs[i] = -xs[i]
		twist = (-last).signed_angle_to(bullet, into)
	var out = []
	var n = maxi(2, roundi(total / LINK))
	var k = 0
	for i in n:
		var d = (i + 0.5) * total / n
		while k < dist.size() - 2 and dist[k + 1] < d:
			k += 1
		var t = clampf((d - dist[k]) / maxf(dist[k + 1] - dist[k], 1e-6), 0.0, 1.0)
		var z: Vector3 = (tan[k] as Vector3).lerp(tan[k + 1], t).normalized()
		out.append(Transform3D(_across(z, (xs[k] as Vector3).lerp(xs[k + 1], t).rotated(z, twist * d / total)), (pts[k] as Vector3).lerp(pts[k + 1], t)))
	return out


## A link's axes: x across the chute (the way the bullets point), z along it.
static func _across(z: Vector3, x: Vector3) -> Basis:
	x = (x - z * x.dot(z)).normalized()
	return Basis(x, z.cross(x), z)


## A smooth line through `knots`, leaving along d0 and arriving along d1.
static func _through(knots: Array, d0: Vector3, d1: Vector3, pull := 1.0) -> Array:
	var out = [knots[0]]
	var last = knots.size() - 2
	for i in knots.size() - 1:
		var a: Vector3 = knots[i]
		var b: Vector3 = knots[i + 1]
		var span = a.distance_to(b)
		var m0 = d0 * pull if i == 0 else (b - knots[i - 1]).normalized()
		var m1 = d1 * pull if i == last else (knots[i + 2] - a).normalized()
		for j in range(1, 13):
			out.append(a.bezier_interpolate(a + m0 * span / 3.0, b - m1 * span / 3.0, b, j / 12.0))
	return out


## A loose chute of a given length: it arches along `lean` just far enough to use it all up.
static func _slack(p0: Vector3, d0: Vector3, p1: Vector3, d1: Vector3, length: float, lean: Vector3) -> Array:
	var lo = 0.0
	var hi = 1.0
	var pts = []
	for pass_n in 11:
		var h = (lo + hi) / 2.0
		pts = _through([p0, p0.lerp(p1, 0.4) + lean * h, p1], d0, d1, 1.8)
		var l = 0.0
		for i in range(1, pts.size()):
			l += pts[i].distance_to(pts[i - 1])
		if l < length:
			lo = h
		else:
			hi = h
	return pts


## The dome lights: weak and warm. Daylight does most of the work; see shaders/cabin.gdshader.
static func _lights(b: Node3D) -> Array:
	var out = []
	for p in [Vector3(0, 0.75, -3.2), Vector3(0, 0.40, 1.1), Vector3(0, 0.36, 4.1), Vector3(0, 0.30, 6.1)]:
		var l = OmniLight3D.new()
		l.position = p
		l.omni_range = 3.0
		l.omni_attenuation = 1.4
		l.light_energy = 0.22
		l.light_specular = 0.2       # a small shaded lamp, but the engine takes it for a bare point
		l.light_color = Color(1.0, 0.86, 0.66)
		l.shadow_enabled = false
		b.add_child(l)
		out.append(l)
	return out


## The lamps that are only worth lighting by night: the one on a bent neck over the navigator's chart
## (props.py), with what the paper throws back, and a glimmer on the flight deck to walk by.
static func _night_lights(b: Node3D) -> Array:
	var desk := SpotLight3D.new()
	desk.position = Vector3(-0.752, -0.172, -8.725)
	desk.basis = Basis.looking_at(Vector3(0.15, -1.0, -0.1), Vector3.FORWARD)
	desk.spot_range = 1.2
	desk.spot_angle = 64.0
	desk.spot_angle_attenuation = 1.4
	desk.light_energy = 0.34
	var out: Array = [desk]
	for l in [[Vector3(-0.60, -0.10, -8.95), 1.9, 0.075], [Vector3(0.0, 0.62, -6.55), 2.1, 0.035]]:
		var glim := OmniLight3D.new()
		glim.position = l[0]
		glim.omni_range = l[1]
		glim.omni_attenuation = 1.2
		glim.light_energy = l[2]
		out.append(glim)
	for l: Light3D in out:
		l.light_color = Color(1.0, 0.80, 0.56)
		l.light_specular = 0.2
		l.shadow_enabled = false
		l.visible = false
		b.add_child(l)
	return out


## Turned up for the night, and the dome lights aft turned down.
static func show_night(parts: Dictionary, on: bool) -> void:
	for l: Light3D in parts.night:
		l.visible = on
	for l: Light3D in parts.lights:
		l.light_energy = 0.10 if on else 0.22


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
