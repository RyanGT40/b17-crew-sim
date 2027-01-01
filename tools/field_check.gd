extends SceneTree
## Sable as a crew meets it at landing speed, checked without a display: the hangars are T2s that
## open at the ends, the apron has its equipment, nothing stands where the approach and the landing
## strip must be clear, and the runway's drains and the tracks worn across the grass are where the
## shader draws them. Run: godot --headless --path . -s res://tools/field_check.gd
##
## The figures are the Air Ministry's Class A standard and the T2's published size. docs/sable.md
## says where each one comes from.
const FT := 0.3048
var g
var F
var field
var failures := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		printerr("FAIL: ", what)
		failures += 1


func _initialize() -> void:
	await process_frame
	g = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(g)
	F = g.Field
	field = g.field
	for i in 90:
		await process_frame
	hangars()
	equipment()
	clear()
	drains()
	tracks()
	print("FIELD failures=", failures)
	quit(1 if failures else 0)


## A part of the field as field.gd built it: its name and its box in metres along and across the
## runway (x, z) and up (y).
func parts(prefix: String) -> Array:
	var out := []
	for p in field.get("parts") if field.get("parts") != null else []:
		if p.name.begins_with(prefix):
			out.append(p)
	return out


func hangars() -> void:
	check(F.get("T2_SPAN") != null, "field.gd describes the T2")
	if F.get("T2_SPAN") == null:
		return
	check(is_equal_approx(F.T2_SPAN, 113.5 * FT) and is_equal_approx(F.T2_LENGTH, (239.0 + 7.0 / 12.0) * FT), "a T2 spans 113 ft 6 in and is 239 ft 7 in long")
	check(is_equal_approx(F.T2_DOOR, 25.0 * FT) and is_equal_approx(F.T2_EAVES, 29.0 * FT), "25 ft clear under the doors, 29 ft to the eaves")
	for i in F.HANGARS.size():
		var name := "T2_%d" % i
		var walls: Array = parts(name + "/wall")
		var roof: Array = parts(name + "/roof")
		var leaves: Array = parts(name + "/leaf")
		var heads: Array = parts(name + "/head")
		var arms: Array = parts(name + "/outrigger")
		check(walls.size() == 2 and roof.size() == 2 and leaves.size() == 12 and heads.size() == 2 and arms.size() == 4, "%s: two walls, two roof slopes, six leaves under a head at each end, and outriggers" % name)
		if walls.is_empty() or roof.is_empty() or leaves.size() != 12 or heads.size() != 2:
			continue
		var shell: AABB = walls[0].box.merge(walls[1].box)
		var along: float = F.HANGARS[i]
		check(absf(shell.size.z - F.T2_SPAN) < 0.3 and absf(shell.size.x - F.T2_LENGTH) < 0.3, "%s: %.1f m across its ends and %.1f m long" % [name, shell.size.z, shell.size.x])
		check(absf(shell.position.x - F.DOORS) < 0.01 and absf(-shell.get_center().z - along) < 0.01, "%s: its end faces the apron" % name)
		check(absf(shell.end.y - F.T2_EAVES) < 0.05, "%s: eaves at %.2f m" % [name, shell.end.y])
		var top: AABB = roof[0].box.merge(roof[1].box)
		var pitch: float = rad_to_deg(atan((top.end.y - F.T2_EAVES) / (F.T2_SPAN / 2)))
		check(absf(pitch - F.T2_PITCH) < 1.0 and top.size.x > F.T2_LENGTH, "%s: roof pitched %.1f degrees, over the ends" % [name, pitch])
		# Six leaves across each end, each under the head and behind its face.
		for end in 2:
			var face: float = heads[end].box.position.x if end == 0 else heads[end].box.end.x
			var ours := leaves.filter(func(l): return (l.box.get_center().x < shell.get_center().x) == (end == 0))
			var width := 0.0
			var deepest := 0.0
			var shallowest := INF
			for l in ours:
				width += l.box.size.z
				var back: float = l.box.position.x - face if end == 0 else face - l.box.end.x
				shallowest = minf(shallowest, back)
				deepest = maxf(deepest, back)
				check(l.box.size.y > F.T2_DOOR - 0.1 and l.box.end.y <= heads[end].box.position.y + 0.01, "%s: a leaf reaches the head" % name)
			check(ours.size() == 6 and width >= F.T2_SPAN, "%s: six leaves close the whole end (%.1f m)" % [name, width])
			check(shallowest >= 0.25 and deepest - shallowest > 0.4, "%s: the leaves stand %.2f to %.2f m behind the head, on separate tracks" % [name, shallowest, deepest])
		var reach := 0.0
		for a in arms:
			reach = maxf(reach, maxf(shell.position.z - a.box.position.z, a.box.end.z - shell.end.z))
		check(reach > F.T2_SPAN / 6 - 0.5, "%s: outriggers carry the leaves %.1f m past the walls" % [name, reach])
		# Solid to the wheels where it stands, and no further; its doors open onto paving.
		var inside: Vector2 = Vector2(along, F.DOORS + 2.0)
		check(field.surface(F.world(inside)) == F.WALL and field.surface(F.world(Vector2(along, F.DOORS + F.T2_LENGTH / 2))) == F.WALL, "%s: solid inside" % name)
		check(field.surface(F.world(Vector2(along + F.T2_SPAN / 2 + F.T2_SPAN / 6 + 3.0, F.DOORS + 30.0))) != F.WALL, "%s: not solid beside it" % name)
		check(field.surface(F.world(Vector2(along, F.DOORS - 8.0))) == g.bomber.RUNWAY, "%s: paving in front of the doors" % name)
		for c in [Vector2(-1, 0), Vector2(1, 0), Vector2(-1, 1), Vector2(1, 1)]:
			var p: Vector2 = Vector2(along + c.x * F.T2_SPAN / 2, F.DOORS + c.y * F.T2_LENGTH)
			check(field.height(F.world(p)) >= 0.735, "%s: on dry land at %s" % [name, p.round()])


func equipment() -> void:
	var trailers := parts("M5_")
	var tractors := parts("M2_")
	var drums := parts("drum_")
	print("FIELD on the apron: %d bomb trailers, %d tractors, %d drums" % [trailers.size(), tractors.size(), drums.size()])
	check(trailers.size() >= 3 and tractors.size() >= 2 and drums.size() >= 6, "bomb trailers, tractors and drums by the hangars")
	for t in trailers:
		check(absf(t.box.size.x - 17.5 * FT) < 0.15 and absf(t.box.size.z - (7.0 + 4.0 / 12.0) * FT) < 0.1 and absf(t.box.size.y - (3.0 + 11.5 / 12.0) * FT) < 0.1, "%s: an M5 is 17 ft 6 in by 7 ft 4 in, 3 ft 11.5 in high" % t.name)
	for t in tractors:
		check(absf(t.box.size.x - 166 * 0.0254) < 0.15 and absf(t.box.size.z - 70 * 0.0254) < 0.1 and absf(t.box.size.y - 68 * 0.0254) < 0.1, "%s: an M2 is 166 by 70 in, 68 in high" % t.name)
	# Hitched in a train: one behind the other, a drawbar apart.
	var line := trailers.duplicate()
	line.sort_custom(func(a, b): return a.box.get_center().x < b.box.get_center().x)
	for k in range(1, line.size()):
		var gap: float = line[k].box.position.x - line[k - 1].box.end.x
		check(absf(line[k].box.get_center().z - line[k - 1].box.get_center().z) < 0.1 and gap > 0.5 and gap < 2.0, "the trailers are hitched in a train (%.1f m apart)" % gap)
	for p in trailers + tractors + drums:
		var c: Vector3 = p.box.get_center()
		var here := Vector2(-c.z, c.x)
		check(field.surface(F.world(here)) == F.WALL, "%s: solid to the wheels" % p.name)
		check(not F.paved(here) and not F.APRON.grow(3.0).has_point(here), "%s: off the paving the aircraft use" % p.name)
		check(field.height(F.world(here)) >= 0.735, "%s: on dry land" % p.name)


## Class A: 600 ft of landing strip cleared and levelled for another 300 ft each side, and from
## each end a funnel spreading 15 degrees out each way on a plane rising 1 in 50. Lamps and the
## boards along the edges are aids to landing, and stand low.
func clear() -> void:
	check(F.get("CLEARED") != null and is_equal_approx(F.CLEARED, 600 * FT), "field.gd keeps 600 ft clear each side of the centreline")
	if F.get("CLEARED") == null:
		return
	var solid := []
	for p in field.parts:
		solid.append([p.name, p.box])
	for i in field.tree_tops.size():
		var t: Vector3 = field.tree_tops[i]
		solid.append(["tree %d" % i, AABB(Vector3(t.x - 1.0, 0.0, t.z - 1.0), Vector3(2.0, t.y, 2.0))])
	var worst := []
	for s in solid:
		var box: AABB = s[1]
		var bad := ""
		for u in 5:
			for v in 5:
				var p := Vector2(-(box.position.z + box.size.z * v / 4.0), box.position.x + box.size.x * u / 4.0)
				var strip: bool = absf(p.x) <= F.LENGTH / 2 and absf(p.y) <= F.CLEARED
				if bad == "" and (box.end.y > F.funnel_limit(p) or strip):
					bad = "%s at %s, %.1f m high" % [s[0], p.round(), box.end.y]
		if bad != "":
			worst.append(bad)
	var broken := worst.size()
	print("FIELD in the landing strip or above the approach funnel: %d %s" % [broken, worst.slice(0, 4)])
	check(broken == 0, "nothing stands in the landing strip or breaks the 1 in 50 funnel")
	check(is_equal_approx(F.funnel_limit(Vector2(F.LENGTH / 2 + 500.0, 0.0)), 10.0) and F.funnel_limit(Vector2(F.LENGTH / 2 + 100.0, F.STRIP + 100.0 * tan(deg_to_rad(15.0)) + 1.0)) == INF, "the funnel rises 1 in 50 and spreads 15 degrees each way")


## Porous tarmac along both edges of the runway over a French drain, with catch pits in it at
## intervals: the Air Ministry's drainage from 1941 to early 1944.
func drains() -> void:
	check(F.get("DRAIN") != null and F.get("PIT_EVERY") != null, "field.gd describes the runway's drains")
	if F.get("DRAIN") == null:
		return
	var pits: Array = F.pits()
	check(pits.size() == 2 * floori(F.LENGTH / F.PIT_EVERY), "a catch pit every %.0f ft down both edges (%d)" % [F.PIT_EVERY / FT, pits.size()])
	for p in pits:
		if absf(absf(p.y) - (F.WIDTH / 2 + F.DRAIN / 2)) > 0.01 or absf(p.x) > F.LENGTH / 2:
			check(false, "catch pit at %s lies in the drain beside the runway" % p)
			break
	check(F.WIDTH / 2 + F.DRAIN < F.WIDTH / 2 + 3.0 - 0.25, "the drain stops short of the boards")
	check(field.surface(F.world(Vector2(0, F.WIDTH / 2 + F.DRAIN / 2))) == g.bomber.GRASS, "the drain is soft ground to the wheels, not runway")


## Tracks worn across the grass by vehicles going to and fro. Each runs from paving or a building
## to another, over the mown ground, and none crosses the runway.
func tracks() -> void:
	check(F.get("TRACKS") != null and F.TRACKS.size() >= 4, "field.gd lists the tracks worn across the grass")
	if F.get("TRACKS") == null:
		return
	for t in F.TRACKS:
		var a: Vector2 = t[0]
		var b: Vector2 = t[1]
		var crosses := false
		for k in 21:
			var p := a.lerp(b, k / 20.0)
			crosses = crosses or absf(p.y) < F.WIDTH / 2 + F.DRAIN + 5.0 and absf(p.x) < F.LENGTH / 2 + 5.0
			check(absf(p.x) < F.MOWN.x and absf(p.y) < F.MOWN.y, "track %s to %s stays on the mown ground" % [a, b])
		check(not crosses, "track %s to %s keeps off the runway" % [a, b])
		check(field.height(F.world(a)) >= 0.735 and field.height(F.world(b)) >= 0.735, "track %s to %s is on land" % [a, b])
