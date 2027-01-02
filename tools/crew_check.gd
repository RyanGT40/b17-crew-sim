extends SceneTree
## The crew's figures (docs/crew.md): is every man whole, in his place and holding what he should?
## Needs no display:
##   godot --headless --path . -s res://tools/crew_check.gd
## With one, `-- --shots [folder]` also saves pictures of each station and of men on foot, in either jacket, and
## checks that he can be seen in them:
##   godot --path . --resolution 1280x720 --disable-vsync -s res://tools/crew_check.gd -- --shots
##
## At every station, over the whole range of its gun or wheel: hands on the grips, eye behind the sight,
## no joint through the skin or the floor. Then the walk from nose to tail: feet that stay where they're
## put, on the floor that's there.
const Model = preload("res://scripts/b17_model.gd")
const Figure = preload("res://scripts/figure.gd")
const MIDS := {"hand": 0.04, "forearm": 0.075, "arm": 0.095, "shin": 0.07, "foot": 0.05, "head": 0.11, "chest": 0.13, "hips": 0.13}
const TURRETS := {1: "chin", 2: "top", 3: "ball", 4: "waistL", 5: "waistR", 6: "tail", 9: "radio"}
## How far a hand or an eye may come out from where it belongs, in metres.
const HAND := 0.012
const EYE := 0.045

var game
var skin := TriangleMesh.new()
var failures := 0
var worst := {}
var folder := "res://_shots/crew"


func _initialize() -> void:
	await process_frame
	physics_interpolation = false
	game = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(game)
	for i in 10:
		await process_frame
	game.choose("cruise")
	game.start_game()
	for i in 10:
		await process_frame
	var args := OS.get_cmdline_user_args()
	if "--shots" in args:
		for arg in args:
			if not arg.begins_with("--"):
				folder = arg
		await shots()
	else:
		game.set_process(false)
		game.set_physics_process(false)
		for jacket in Figure.WEARS:
			model(jacket)
		bones()
		hull()
		stations()
		together()
		pilot()
		await pencil()
		dome()
		key()
		walk()
		dinghy()
		await seen()
		await jackets()
	print("CREW failures=%d" % failures)
	quit(int(failures > 0))


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("CREW PROBLEM: ", what)


# --- the model ------------------------------------------------------------------------------------------------

func model(jacket: String) -> void:
	var man := Figure.new(jacket)
	root.add_child(man)
	var faces := 0
	for m in [man.body, man.harness] + man._masks:
		check(m != null and m.mesh.get_surface_count() == 1, "a mesh is missing from the man in the " + jacket)
		faces += m.mesh.surface_get_array_index_len(0) / 3
		var mat = m.mesh.surface_get_material(0)
		check(mat is ShaderMaterial and mat.shader == preload("res://shaders/cabin.gdshader") and mat.get_shader_parameter("sheet") != null and mat.get_shader_parameter("relief") != null,
			"the %s's %s isn't lit by the cabin's shader, or has lost its sheet" % [jacket, m.name])
	check(faces < 66000, "%s: %d triangles, which is more than the 66,000 allowed" % [jacket, faces])
	for m in [man.body, man.harness] + man._masks:
		var wrong := against(m.mesh)
		check(wrong == 0, "%s: %d edges of his %s have a face wound against its neighbour: part of it is inside out" % [jacket, wrong, m.name])
	# Stood up straight he's an average airman: 5 ft 8 in, and 2 cm of sole.
	man.pose(game.mates.stance(1.64))
	var eye: float = man.joints[man.bone.eye].y
	check(absf(eye - 1.64) < 0.02, "his eye is %.2f m up, not 1.64" % eye)
	man.wear(true, false)
	check(not man.harness.visible and man._masks[1].visible and not man._masks[0].visible, "the mask or harness doesn't change")
	man.queue_free()
	print("CREW the man in the %s: %d triangles in all, %d bones" % [jacket, faces, man.skel.get_bone_count()])


## figure.gd measures one man's bones and poses them all by those, so each has to have the same ones.
func bones() -> void:
	var men := Figure.WEARS.keys().map(func(jacket): return Figure.new(jacket))
	var first: Skeleton3D = men[0].skel
	for man in men:
		var s: Skeleton3D = man.skel
		var same := s.get_bone_count() == first.get_bone_count()
		for i in s.get_bone_count() if same else 0:
			same = same and s.get_bone_name(i) == first.get_bone_name(i) and s.get_bone_parent(i) == first.get_bone_parent(i) \
				and s.get_bone_global_rest(i).is_equal_approx(first.get_bone_global_rest(i))
		check(same, "the man in the %s has other bones than the rest" % man.jacket)
	for man in men:
		man.free()


## Edges whose two faces run the same way along them. One of the two is inside out, and takes its light from the
## wrong side: the soles of his boots were black.
func against(mesh: Mesh) -> int:
	var faces := mesh.get_faces()
	var id := {}
	var edges := {}
	for i in range(0, faces.size(), 3):
		var k := []
		for j in 3:
			var at := Vector3i((faces[i + j] * 1e5).round())
			if not id.has(at):
				id[at] = id.size()
			k.append(id[at])
		for j in 3:
			var a: int = k[j]
			var b: int = k[(j + 1) % 3]
			if a != b:
				var e := Vector2i(mini(a, b), maxi(a, b))
				edges[e] = edges.get(e, []) + [a < b]
	return edges.values().filter(func(e): return e.size() == 2 and e[0] == e[1]).size()


# --- where they can't go ------------------------------------------------------------------------------------------

## The outer skin and its windows, in aircraft space.
func hull() -> void:
	var faces := PackedVector3Array()
	var home: Transform3D = game.bomber.global_transform.affine_inverse()
	for m in game.bomber.find_children("*", "MeshInstance3D", true, false):
		if m.mesh == null:
			continue
		for s in m.mesh.get_surface_count():
			var mat = m.mesh.surface_get_material(s)
			if not (mat is ShaderMaterial) or not mat.shader.resource_path.get_file() in ["airframe.gdshader", "glass.gdshader"] or mat.get_shader_parameter("loose"):
				continue
			var to: Transform3D = home * m.global_transform
			var a: Array = m.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			for i in range(0, idx.size(), 3):
				var t := [to * v[idx[i]], to * v[idx[i + 1]], to * v[idx[i + 2]]]
				if absf(t[0].x) < 1.5 and t[0].y > -1.8 and t[0].y < 1.8:
					faces.append_array(PackedVector3Array(t))
	skin.create_from_faces(faces)
	check(faces.size() > 9000, "found only %d faces of the skin" % (faces.size() / 3))


## Every joint that could reach the skin, seen from the middle of the hull.
func inside(man, where: String) -> void:
	for n in MIDS:
		for side in (["_L", "_R"] if n in ["hand", "forearm", "arm", "shin", "foot"] else [""]):
			var at: Vector3 = man.joints[man.bone[n + side]]
			var from := Vector3(0, 0.0, at.z)
			var way := at - from
			var hit := skin.intersect_segment(from, at + way.normalized() * MIDS[n])
			if not hit.is_empty():
				check(false, "%s: his %s is through the skin at %s, %.0f cm past it" % [where, n + side, _v(at), 100 * (at.distance_to(from) + MIDS[n] - from.distance_to(hit.position))])


## Whether the gun leaves him room: at the ends of their travel, the grips themselves go into the skin or floor.
func room(p) -> bool:
	for i in 3:
		var at: Vector3 = [p.hand[0], p.hand[1], p.eye][i]
		if at.y < game.floor_at(at.z) + 0.10:
			return false
		for near in [Vector3.ZERO, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]:     # not just through a window
			var to: Vector3 = at + near * 0.09
			var from := Vector3(0, 0, to.z)
			if not skin.intersect_segment(from, to + (to - from).normalized() * (0.13 if i == 2 else 0.17)).is_empty():
				return false
	return true


func _v(p: Vector3) -> String:
	return "(%.2f, %.2f, %.2f)" % [p.x, p.y, p.z]


func floors(man, where: String) -> void:
	for side in ["_L", "_R"]:
		for n in ["foot", "shin", "hand"]:
			var at: Vector3 = man.joints[man.bone[n + side]]
			var deep: float = game.floor_at(at.z) - at.y + {"foot": 0.06, "shin": 0.045, "hand": 0.0}[n]
			check(deep < 0.02, "%s: his %s is %.0f cm into the floor at %s" % [where, n + side, 100 * deep, _v(at)])


## Which way he feels round him: along the axes and between them.
const ROUND := [Vector3.LEFT, Vector3.RIGHT, Vector3.UP, Vector3.DOWN, Vector3.FORWARD, Vector3.BACK, Vector3(0.58, 0.58, 0.58), Vector3(-0.58, 0.58, 0.58), Vector3(0.58, 0.58, -0.58),
	Vector3(-0.58, 0.58, -0.58), Vector3(0.58, -0.58, 0.58), Vector3(-0.58, -0.58, 0.58), Vector3(0.58, -0.58, -0.58), Vector3(-0.58, -0.58, -0.58)]
var _solid := {}


## How far it is from a place in the aircraft to the nearest surface each of these ways, as far as `reach`.
## The ray goes on for metres beyond that: Godot takes a short one against a small face for parallel, and misses.
func feel(at: Vector3, ways: Array, reach: float) -> Array:
	var found := []
	for w in ways:
		found.append(INF)
	for m in game.bomber.find_children("*", "MeshInstance3D", true, false):
		if m.mesh == null or not m.is_visible_in_tree() or m.skin != null:          # men don't count
			continue
		var to: Transform3D = m.global_transform.affine_inverse() * game.bomber.global_transform
		var here := to * at
		if not m.mesh.get_aabb().grow(reach / to.basis.x.length()).has_point(here):
			continue
		if not _solid.has(m.mesh):
			_solid[m.mesh] = m.mesh.generate_triangle_mesh()
		for i in ways.size():
			var hit: Dictionary = _solid[m.mesh].intersect_segment(here, to * (at + ways[i] * 5.0))
			if not hit.is_empty():
				var far := at.distance_to(to.affine_inverse() * hit.position)
				if far < reach:
					found[i] = minf(found[i], far)
	return found


## Something for a hand to close round: a bar has its surface a finger's breadth away on most sides.
func held(at: Vector3) -> int:
	return feel(at, ROUND, 0.034).filter(func(d): return d != INF).size()


# --- at the stations --------------------------------------------------------------------------------------------------

func someone(st: int) -> Dictionary:
	var a: Dictionary = game.mates.make(42)
	a.station = st
	a.phase = 0.0
	return a


func aim(st: int, pitch: float, yaw: float) -> void:
	var tr: Dictionary = game.bomber.parts.turrets[TURRETS[st]]
	if st == game.HATCH:
		Model.pose_hatch(tr, yaw, pitch)
		return
	tr.node.rotation.y = yaw
	tr.pivot.rotation.x = pitch
	tr.yaw = yaw
	tr.pitch = pitch


func stations() -> void:
	for st in game.STATIONS.size():
		var S: Dictionary = game.STATIONS[st]
		var a := someone(st)
		var hand := 0.0
		var eye := 0.0
		var poses := 0
		var fair := 0
		var aims := [[0.0, 0.0]]
		if st in TURRETS:
			aims = []
			var wide: float = minf(S.yaw_r, PI)
			for i in 5:
				for j in 9:
					aims.append([lerpf(S.pmin, S.pmax, i / 4.0), S.yaw + lerpf(-wide, wide, j / 8.0)])
		for w in aims:
			if st in TURRETS:
				aim(st, w[0], w[1])
			var p = game.mates.station_pose(a, st)
			var man = a.root
			man.pose(p)
			poses += 1
			var miss: Dictionary = man.missed(p)
			var where := "%s aiming %.0f up, %.0f round" % [S.name, rad_to_deg(w[0]), rad_to_deg(w[1])] if st in TURRETS else String(S.name)
			hand = maxf(hand, maxf(miss.left, miss.right))
			eye = maxf(eye, miss.eye)
			check(maxf(miss.left, miss.right) < HAND, "%s: hands %.0f and %.0f mm off" % [where, miss.left * 1000, miss.right * 1000])
			check(miss.eye < EYE, "%s: eye %.0f mm off" % [where, miss.eye * 1000])
			check(maxf(miss.left_foot, miss.right_foot) < 0.05, "%s: feet %.0f and %.0f mm off" % [where, miss.left_foot * 1000, miss.right_foot * 1000])
			for j in man.joints:
				if not j.is_finite():
					check(false, where + ": a joint is nowhere")
					break
			if st == 3:
				var c: Vector3 = game.bomber.parts.turrets.ball.node.position
				for n in MIDS:
					for side in (["_L", "_R"] if n in ["hand", "forearm", "arm", "shin", "foot"] else [""]):
						var out: float = man.joints[man.bone[n + side]].distance_to(c) + MIDS[n] - 0.585
						check(out < 0.0, "%s: his %s is %.0f cm through the ball" % [where, n + side, out * 100])
			elif st == 2:
				for n in ["head", "chest", "hips", "forearm_L", "forearm_R", "hand_L", "hand_R", "shin_L", "shin_R"]:
					var at: Vector3 = man.joints[man.bone[n]]
					check(Vector2(at.x, at.z + 6.02).length() < 0.43, "%s: his %s is outside the turret's ring" % [where, n])
			elif not st in TURRETS or st == 6 or room(p):
				inside(man, where)
				floors(man, where)
				fair += 1
		aim(st, 0.5 * (S.pmin + S.pmax), S.yaw) if st in TURRETS else null
		var p = game.mates.station_pose(a, st)
		a.root.pose(p)
		grip(S.name, st, p)
		seat(S.name, st, a.root)
		print("CREW %-26s %2d poses  hands within %.1f mm  eye within %.0f mm%s" % [S.name, poses, hand * 1000, eye * 1000, "" if st in [2, 3] else "  %d of them with room for him" % fair])
		check(st in [2, 3] or fair > poses / 3, "%s: only %d of %d poses leave him room" % [S.name, fair, poses])
		a.root.queue_free()


const HOLDS := {0: [0, 1], 1: [1], 2: [0, 1], 4: [0, 1], 5: [0, 1], 6: [0, 1], 9: [0, 1]}            # which hands hold something
const SITS := [0, 1, 6, 8]


func grip(who: String, st: int, p) -> void:
	for s in HOLDS.get(st, []):
		var n := held(p.hand[s])
		check(n >= 6, "%s: nothing in his %s hand at %s: a surface on %d sides of 14" % [who, ["left", "right"][s], _v(p.hand[s]), n])


## His hip joints are about 11 cm above what he sits on.
func seat(who: String, st: int, man) -> void:
	if not st in SITS:
		return
	var at: Vector3 = (man.joints[man.bone.thigh_L] + man.joints[man.bone.thigh_R]) * 0.5
	var down: float = feel(at, [Vector3.DOWN], 0.4)[0]
	check(down > 0.07 and down < 0.14, "%s: the seat is %.0f cm below his hip joints" % [who, down * 100])


## The two waist gunners work back to back.
func together() -> void:
	var l := someone(4)
	var r := someone(5)
	var least := 9.0
	var nearest := ""
	for i in 5:
		for j in 5:
			aim(4, lerpf(-0.6, 0.6, i / 4.0), PI / 2 + lerpf(-0.9, 0.9, j / 4.0))
			aim(5, lerpf(-0.6, 0.6, j / 4.0), -PI / 2 + lerpf(-0.9, 0.9, i / 4.0))
			l.root.pose(game.mates.station_pose(l, 4))
			r.root.pose(game.mates.station_pose(r, 5))
			for a in ["hips", "waist", "chest", "head"]:
				for b in ["hips", "waist", "chest", "head"]:
					var apart: float = l.root.joints[l.root.bone[a]].distance_to(r.root.joints[r.root.bone[b]])
					if apart < least:
						least = apart
						nearest = "the left one's %s and the right one's %s" % [a, b]
	check(least > 0.29, "the waist gunners are in each other: %.2f m between %s" % [least, nearest])
	print("CREW the waist gunners keep %.2f m apart" % least)
	l.root.queue_free()
	r.root.queue_free()


## His hands go round with the wheel and back with the column.
func pilot() -> void:
	var a := someone(0)
	var off := 0.0
	for pitch in [-1.0, 0.0, 1.0]:
		for roll in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			Model.pose(game.bomber.parts, 0.0, pitch, roll, 0.0)
			var p = game.mates.station_pose(a, 0)
			a.root.pose(p)
			var miss: Dictionary = a.root.missed(p)
			off = maxf(off, maxf(miss.left, miss.right))
			inside(a.root, "Pilot, column %.0f, wheel %.1f" % [pitch, roll])
	check(off < HAND, "the pilot's hands come %.0f mm off the wheel" % (off * 1000))
	print("CREW the pilot's hands stay within %.1f mm of the wheel" % (off * 1000))
	a.root.queue_free()
	Model.pose(game.bomber.parts, 0.0, 0.0, 0.0, 0.0)


## The navigator's pencil is between his finger and thumb, and its point is on the chart.
func pencil() -> void:
	await process_frame                               # the men before him are gone, and what they held
	var a := someone(game.NAV)
	var man = a.root
	for i in 20:
		game.mates._t = i * 0.4
		man.pose(game.mates.station_pose(a, game.NAV))
		var pen: Node3D = man.pencil
		if pen == null or not pen.visible:
			check(false, "the navigator has no pencil")
			break
		pen.hide()                                    # so as not to feel the pencil itself
		var down: float = feel(pen.position + Vector3.UP * 0.05, [Vector3.DOWN], 0.2)[0] - 0.05
		check(absf(down) < 0.002, "his pencil's point is %.0f mm off the chart at %s" % [down * 1000, _v(pen.position)])
		for n in ["thumb", "index"]:
			var tip: Vector3 = man.fingertip(n + "%d_R")
			var to := Geometry3D.get_closest_point_to_segment(tip, pen.position, pen.transform * (Vector3.UP * 0.1)).distance_to(tip)
			check(to > 0.008 and to < 0.020, "his pencil is %.0f mm from the middle of his %s's tip" % [to * 1000, n])
	man.pose(game.mates.station_pose(a, game.RADIO))
	check(man.pencil == null or not man.pencil.visible, "he takes the pencil with him")
	a.root.queue_free()


## The radio operator's first two fingers are on the knob of his key.
## The navigator with his head in the astrodome, all the way round, looking about and with the sextant to his eye.
func dome() -> void:
	var a := someone(game.NAV)
	var man = a.root
	var hand := 0.0
	var eye := 0.0
	for aloft in [1, 2]:
		for i in 16:
			game.mates.hear(a, [game.NAV, 0.0, 0.0, 0.0, 0.0, i * TAU / 16, "Navigator", aloft])
			a.yaw = a.tyaw
			var p = game.mates.station_pose(a, game.NAV)
			man.pose(p)
			var where := "the astrodome, facing %.0f" % (i * 22.5)
			var miss: Dictionary = man.missed(p)
			eye = maxf(eye, man.joints[man.bone.eye].distance_to(game.Sextant.AT))
			check(maxf(miss.left_foot, miss.right_foot) < 0.05, "%s: feet %.0f and %.0f mm off" % [where, miss.left_foot * 1000, miss.right_foot * 1000])
			if aloft == 2:
				hand = maxf(hand, maxf(miss.left, miss.right))
				check(man.sextant.visible and man.sextant.position.distance_to(man.joints[man.bone.eye]) < 0.001, where + ": the sextant isn't at his eye")
			else:
				check(man.sextant == null or not man.sextant.visible, where + ": he has the sextant up without using it")
			inside(man, where)
			floors(man, where)
			for side in ["_L", "_R"]:       # through the hole, and not through the roof round it
				var wrist: Vector3 = man.joints[man.bone["hand" + side]]
				var elbow: Vector3 = man.joints[man.bone["forearm" + side]]
				if (wrist.y - 0.66) * (elbow.y - 0.66) < 0.0:
					var through := wrist.lerp(elbow, (wrist.y - 0.66) / (wrist.y - elbow.y))
					check(Vector2(through.x, through.z + 9.33).length() < 0.185, "%s: his arm goes up %.0f cm from the middle of the dome" % [where, 100 * Vector2(through.x, through.z + 9.33).length()])
	print("CREW in the astrodome: eye within %.0f mm, hands within %.1f mm of the sextant" % [eye * 1000, hand * 1000])
	check(eye < EYE and hand < HAND, "the navigator can't reach the dome, or the sextant")
	game.mates.hear(a, [game.NAV, 0.0, 0.0, 0.0, 0.0, 0.0, "Navigator", 0])
	man.pose(game.mates.station_pose(a, game.NAV))
	check(not man.sextant.visible and man.pencil.visible, "he takes the sextant back to the table with him")
	a.root.queue_free()


func key() -> void:
	var a := someone(game.RADIO)
	a.root.pose(game.mates.station_pose(a, game.RADIO))
	var at: Vector3 = (a.root.fingertip("index%d_R") + a.root.fingertip("middle%d_R")) * 0.5
	var down: float = feel(at, [Vector3.DOWN], 0.2)[0]
	check(down > 0.001 and down < 0.010, "the radio operator's fingers are %.0f mm above whatever is under them" % (down * 1000))
	a.root.queue_free()


# --- on foot ------------------------------------------------------------------------------------------------------------

## Nose to tail, with word of him 20 times a second, as it comes over the network.
func walk() -> void:
	var a := someone(-1)
	var z := -9.6
	var eye := 1.1
	var t := 0.0
	var next := 0.0
	var down := [Vector3.INF, Vector3.INF]
	var slid := 0.0
	var steps := 0
	var lowest := 9.0
	var off := 0.0
	var off_at := 0.0
	while z < 9.3:
		var fl: float = game.floor_at(z)
		var low: bool = game.ceiling_at(z) - fl < 1.4
		eye = lerpf(eye, minf(1.55, maxf(game.ceiling_at(z) - 0.2 - fl, 0.35)), 0.2)
		z += (1.4 if low else 2.4) / 60.0
		t += 1.0 / 60.0
		if t >= next:
			next += 0.05
			game.mates.hear(a, [-1, game.lane_x(z), fl, fl + eye, z, PI, "Walker"])
		var p = game.mates._afoot(a, 1.0 / 60.0)
		var man = a.root
		man.pose(p)
		var miss: Dictionary = man.missed(p)
		if maxf(miss.left_foot, miss.right_foot) > off:
			off = maxf(miss.left_foot, miss.right_foot)
			off_at = z
		lowest = minf(lowest, a.high)
		if t < 0.5:
			continue
		if a.high > 0.95:                                       # upright enough to be on his feet
			for s in 2:
				var at: Vector3 = p.foot[s]
				var flat: bool = absf(at.y - game.floor_at(at.z)) < 0.002 and (p.sole[s] * Vector3.UP).y > 0.9999
				if flat and down[s] != Vector3.INF:
					slid = maxf(slid, Vector2(at.x - down[s].x, at.z - down[s].z).length())
				elif flat:
					down[s] = at
					steps += 1
				if not flat:
					down[s] = Vector3.INF
		else:
			down = [Vector3.INF, Vector3.INF]
	check(steps > 12, "only %d steps nose to tail" % steps)
	check(slid < 0.10, "a planted foot slid %.0f cm" % (slid * 100))
	check(off < 0.10, "his feet come %.0f cm short of the floor" % (off * 100))
	check(lowest < 0.60, "he never got down to crawl: %.2f m" % lowest)
	print("CREW on foot: %d steps, planted feet move up to %.1f cm, feet within %.1f cm of their place (at z %.1f), down to %.2f m" % [steps, slid * 100, off * 100, off_at, lowest])
	a.root.queue_free()


## The three men in the dinghy sit inside it and wave.
func dinghy() -> void:
	var men: Array = game.dinghy._men
	check(men.size() == 3, "%d men in the dinghy, not 3" % men.size())
	var high := [9.0, 0.0]
	for i in men.size():
		for k in 40:
			var p = game.dinghy.waving(i, k * 0.11)
			men[i].pose(p)
			var miss: Dictionary = men[i].missed(p)
			check(maxf(miss.left, miss.right) < HAND and miss.eye < EYE, "dinghy: man %d reaches %.0f and %.0f mm short" % [i + 1, miss.left * 1000, miss.right * 1000])
			for n in ["hips", "foot_L", "foot_R", "head"]:
				var at: Vector3 = men[i].transform * men[i].joints[men[i].bone[n]]
				check(Vector2(at.x / 0.81, at.z / 1.66).length() < 1.0 and at.y > 0.10, "dinghy: man %d's %s is over the side at %s" % [i + 1, n, _v(at)])
			var up: float = men[i].joints[men[i].bone["grip_R" if i % 2 else "grip_L"]].y
			high = [minf(high[0], up), maxf(high[1], up)]
	check(high[0] > 1.0, "dinghy: a waving hand drops to %.2f m" % high[0])
	print("CREW the dinghy: three men, a hand each %.2f to %.2f m above the floor" % high)


## How many figures are in the aircraft.
func men() -> int:
	return game.bomber.get_children().filter(func(n): return n.get_script() == Figure and not n.is_queued_for_deletion()).size()


# --- who is drawn ----------------------------------------------------------------------------------------------------------

func seen() -> void:
	# You see yourself only from outside.
	game.owners[0] = game.net.me()
	game.mode = "pilot"
	game.cur = 0
	game.view = "chase"
	for i in 3:
		game.mates.draw(0.016)
	check(men() == 1, "%d men in the pilot's seat seen from outside, not 1" % men())
	game.view = "cockpit"
	game.mates.draw(0.016)
	await process_frame
	check(men() == 0, "the pilot can see his own figure from his seat")
	# Masks go on at 10,000 feet.
	game.update_avatar(42, [4, 0, 0, 0, 0, 0, "Gunner"])
	for high in [1500.0, 3500.0]:
		game.bomber.position.y = high
		game.mates.draw(0.016)
		check(game.avatars[42].root._masks[1].visible == (high > 3048.0), "his mask is wrong at %.0f m" % high)
	# Changing places takes a moment, and ends where it should.
	var p = game.mates.station_pose(game.avatars[42], 4)
	for i in 60:
		game.mates.draw(0.016)
	p = game.mates.station_pose(game.avatars[42], 4)
	check(game.avatars[42].root.missed(p).left < HAND, "a gunner who has just sat down isn't holding his gun")
	check(game.crew_map().size() == 1, "the map of the crew is wrong")
	game.remove_avatar(42)
	await process_frame
	check(game.avatars.is_empty() and men() == 0, "a crewmate who left is still there")


## A player keeps his jacket wherever he goes, and sees himself in the one the others see him in.
func jackets() -> void:
	var worn := {}
	for id in [1, 42, 43, 1804289383, 846930886]:
		game.update_avatar(id, [4, 0, 0, 0, 0, 0, "Gunner"])
		var man = game.avatars[id].root
		var first: String = man.jacket
		worn[first] = worn.get(first, 0) + 1
		game.update_avatar(id, [-1, 0.0, 0.0, 1.5, 4.0, 0.0, "Gunner"])
		game.mates.draw(0.016)
		check(game.avatars[id].root == man and man.jacket == first, "player %d changes his jacket with his place" % id)
		game.remove_avatar(id)
		game.update_avatar(id, [6, 0, 0, 0, 0, 0, "Gunner"])
		check(game.avatars[id].root.jacket == first, "player %d comes back in another jacket, as another machine would see him" % id)
		if id == game.net.me():
			game.view = "chase"
			game.mode = "pilot"
			game.mates.draw(0.016)
			check(game.mates.own.root.jacket == first, "you see yourself in another jacket than the others do")
			game.mates.own.id = 42                            # as after joining a game, which gives you a new number
			game.mates.draw(0.016)
			check(game.mates.own.id == id, "you keep the jacket you had before you joined")
			game.view = "cockpit"
			game.mates.draw(0.016)
		game.remove_avatar(id)
	check(worn.size() == Figure.WEARS.size(), "five players, and all of them in the same jacket")
	await process_frame
	print("CREW five players' jackets: ", worn)


# --- pictures ----------------------------------------------------------------------------------------------------------------

## name: [station, or where he stands with his eye height and heading, aim, [camera, what it looks at, field of view]]
const VIEWS := {
	"pilot": [0, null, [Vector3(0.12, 1.0, -6.42), Vector3(-0.42, 0.62, -7.25), 62.0]],
	"pilot_outside": [0, null, [Vector3(-1.9, 1.75, -9.6), Vector3(-0.42, 0.85, -7.2), 26.0]],
	"bombardier": [1, Vector2(-0.1, 0.0), [Vector3(0.30, 0.22, -9.15), Vector3(0, -0.25, -10.4), 66.0]],
	"bombardier_outside": [1, Vector2(-0.1, 0.0), [Vector3(1.9, 0.15, -12.6), Vector3(0, -0.2, -10.35), 26.0]],
	"top": [2, Vector2(0.2, 0.5), [Vector3(0.05, 0.62, -6.95), Vector3(0, 0.85, -6.0), 78.0]],
	"top_outside": [2, Vector2(0.2, 0.5), [Vector3(-1.3, 2.35, -8.0), Vector3(0, 1.45, -6.02), 26.0]],
	"ball_outside": [3, Vector2(-0.35, 0.3), [Vector3(-1.5, -2.6, -2.6), Vector3(0, -1.6, -0.165), 30.0]],
	"left_waist": [4, Vector2(-0.15, PI / 2 + 0.25), [Vector3(0.42, 0.42, 1.35), Vector3(-0.4, -0.15, 2.7), 70.0]],
	"right_waist": [5, Vector2(-0.3, -PI / 2), [Vector3(-0.35, 0.40, 4.05), Vector3(0.35, -0.2, 2.7), 70.0]],
	"left_waist_outside": [4, Vector2(-0.15, PI / 2 + 0.25), [Vector3(-3.3, 0.45, 1.7), Vector3(-0.6, -0.02, 2.68), 30.0]],
	"tail": [6, Vector2(0.0, PI), [Vector3(0.10, 0.42, 9.0), Vector3(0, 0.02, 10.2), 70.0]],
	"navigator": [7, null, [Vector3(0.45, 0.28, -8.72), Vector3(-0.35, -0.28, -9.35), 70.0]],
	"dome": [7, null, [Vector3(0.50, 0.02, -8.70), Vector3(-0.02, 0.36, -9.33), 72.0], 2],
	"dome_outside": [7, null, [Vector3(-1.05, 1.16, -10.55), Vector3(0, 0.70, -9.33), 26.0], 2],
	"radio": [8, null, [Vector3(0.40, 0.72, -2.05), Vector3(-0.5, 0.0, -3.0), 66.0]],
	"hatch": [9, Vector2(0.44, PI), [Vector3(0.55, 0.70, -3.5), Vector3(0, 0.25, -1.9), 66.0]],
	"stooping": [Vector3(0.0, 1.55, 4.3), 0.4, [Vector3(0.15, 0.45, 2.75), Vector3(0.0, -0.1, 4.3), 66.0]],
	"crawling": [Vector3(0.0, 0.48, -7.9), 0.0, [Vector3(0.1, -0.50, -9.3), Vector3(0.0, -0.72, -7.8), 60.0]],
	"catwalk": [Vector3(0.0, 1.50, -4.5), 0.0, [Vector3(0.0, 0.62, -5.95), Vector3(0.0, 0.0, -4.5), 62.0]],
}


func shots() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "pictures need a display")
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	game.hud.hide()
	game.mode = "walk"                          # or your own figure, in its seat, gets in the way
	game.mates.draw(0.0)
	game.set_physics_process(false)
	game.set_process(false)
	for n in VIEWS:
		var s: Array = VIEWS[n]
		var st: int = s[0] if s[0] is int else -1
		var word: Array
		if st >= 0:
			if s[1] != null:
				aim(st, s[1].x, s[1].y)
			word = [st, 0.0, 0.0, 0.0, 0.0, 0.0, "Crewmate", s[3] if s.size() > 3 else 0]
		else:
			var at: Vector3 = s[0]
			var fl: float = game.floor_at(at.z)
			word = [-1, at.x, fl, minf(fl + at.y, game.ceiling_at(at.z) - 0.2), at.z, s[1], "Crewmate"]
		game._camera(1.0)
		var bt: Transform3D = game.bomber.global_transform
		game.cam.fov = s[2][2]
		game.cam.global_transform = Transform3D(Basis(), bt * s[2][0]).looking_at(bt * s[2][1], bt.basis.y)
		var without := await picture()
		for id in [42, 43]:
			var jacket: String = game.mates.jacket(id)
			var title: String = n if jacket == "b10" else n + "_" + jacket
			game.update_avatar(id, word)
			game.avatars[id].label.hide()
			for i in 40:
				game.mates.draw(0.05)
			var with := await picture()
			with.save_png(ProjectSettings.globalize_path(folder).path_join(title + ".png"))
			var changed := 0
			var burnt := 0
			for y in range(0, with.get_height(), 4):
				for x in range(0, with.get_width(), 4):
					var c := with.get_pixel(x, y)
					var d := without.get_pixel(x, y)
					if absf(c.r - d.r) + absf(c.g - d.g) + absf(c.b - d.b) > 0.06:
						changed += 1
						if minf(c.r, minf(c.g, c.b)) > 0.985:
							burnt += 1
			var part := 100.0 * changed * 16 / (with.get_width() * with.get_height())
			check(part > 0.8, "%s: he can hardly be seen, in %.1f%% of the picture" % [title, part])
			check(burnt < 0.02 * changed, "%s: %d points of him are burnt out" % [title, burnt])
			print("CREW %-22s he fills %.1f%% of the picture, and %.2f%% of him is burnt out" % [title, part, 100.0 * burnt / maxi(changed, 1)])
			game.remove_avatar(id)


func picture() -> Image:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()
