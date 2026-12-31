extends SceneTree
## Checks the top turret's dome, and the loose things in the cabin that items.gd lists. Needs no
## display:
##   godot --headless --path . -s res://tools/items_check.gd
##
## The dome: nothing of the hull is left inside it, and below it there is a clear way down to the
## platform the gunner stood on. His end of the turret turns with the guns.
## The items: every kind is described and carried, the extinguishers and oxygen bottles are as many
## as the manuals say, and somebody walking through the aircraft can look at each one and be told
## what it is. Two bombers list them in the same order, so that a number can stand for an item in
## a network message.
## Prints what went wrong, if anything, and exits with 1 if something did.

const Items = preload("res://scripts/items.gd")
const Model = preload("res://scripts/b17_model.gd")
const DOME := Vector3(0, 1.42, -6.02)      # the guns' pivot, in the middle of the dome
const WELL := 0.43                         # just inside the opening's edge
const COUNTS := {"o2": 10, "co2": 3, "ctc": 2}     # docs/interior.md says where these come from

var main: Node
var problems := []


func _initialize() -> void:
	main = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(main)
	await _wait(10)
	main.choose("cruise")
	main.start_game()
	await _wait(10)
	var parts: Dictionary = main.bomber.parts
	_dome(parts)
	_list(parts.items)
	await _reach(parts.items)
	for p in problems:
		print("ITEMS PROBLEM: ", p)
	print("ITEMS failures=%d, %d items of %d kinds" % [problems.size(), parts.items.size(), Items.KINDS.size()])
	quit(0 if problems.is_empty() else 1)


func _wait(ticks: int) -> void:
	for i in ticks:
		await physics_frame


## Looks straight down through the dome from just under its glass, past everything that turns.
func _dome(parts: Dictionary) -> void:
	var top: Dictionary = parts.turrets.top
	var from_world: Transform3D = main.bomber.global_transform.affine_inverse()
	var rays := []
	for ring in [0.0, 0.10, 0.20, 0.30, 0.38, WELL]:
		for i in 24:
			var a := TAU * i / 24.0
			rays.append(Vector2(DOME.x + ring * sin(a), DOME.z + ring * cos(a)))
	var tested := 0
	for mi: MeshInstance3D in main.bomber.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or top.node.is_ancestor_of(mi) or not mi.is_visible_in_tree():
			continue
		var xf: Transform3D = from_world * mi.global_transform
		var box: AABB = xf * mi.mesh.get_aabb()
		if not box.intersects(AABB(DOME - Vector3(WELL, 0.40, WELL), Vector3(2 * WELL, 0.62, 2 * WELL))):
			continue
		var shape := mi.mesh.generate_triangle_mesh()
		if shape == null:
			continue
		tested += 1
		var back := xf.affine_inverse()
		for r in rays:
			var hit := shape.intersect_segment(back * Vector3(r.x, DOME.y + 0.20, r.y), back * Vector3(r.x, DOME.y - 0.38, r.y))
			if hit:
				problems.append("%s is inside the top turret's dome at %s" % [mi.name, xf * hit.position])
				break
	if tested < 2:      # the skin and the lining at least, or this has looked at nothing
		problems.append("only %d meshes near the dome were looked at" % tested)
	for part in [["Turret_top_frame", top.node], ["Turret_top_sight", top.pivot]]:
		var n: Node = main.bomber.find_child(part[0], true, false)
		if n == null or n.get_parent() != part[1]:
			problems.append("%s doesn't turn with the guns" % part[0])
	print("ITEMS dome: %d lines of sight past %d meshes" % [rays.size(), tested])


func _list(items: Array) -> void:
	var count := {}
	for item in items:
		count[item.kind] = count.get(item.kind, 0) + 1
		if not Items.KINDS.has(item.kind):
			problems.append("items.gd doesn't describe %s" % item.id)
	for kind in Items.KINDS:
		if not count.has(kind):
			problems.append("no %s in the aircraft" % kind)
		elif COUNTS.has(kind) and count[kind] != COUNTS[kind]:
			problems.append("%d of %s, not %d" % [count[kind], kind, COUNTS[kind]])
	var ids := items.map(func(i): return i.id)
	for i in range(1, ids.size()):
		if ids[i] == ids[i - 1]:
			problems.append("two items called %s" % ids[i])
	var other := Node3D.new()
	root.add_child(other)
	var again: Array = Model.build(other).items
	if again.map(func(i): return i.id) != ids:
		problems.append("a second bomber lists its items in another order")
	other.free()


## Walks the lane, then sees whether each item can be singled out from somewhere on it.
func _reach(items: Array) -> void:
	var lane: Array = main.LANE
	var eyes := []
	var z: float = lane[0][0]
	while z <= lane[lane.size() - 1][0]:
		main.crew.place(Vector3(main.lane_x(z), main.floor_at(z) + 0.45, z), 0.0)
		await _wait(12)          # to land, and to duck where the roof is low
		eyes.append(Vector3(main.crew.position.x, main.crew.eye, main.crew.position.z))
		z += 0.15
	for i in items.size():
		var middle: Vector3 = items[i].home * items[i].box.get_center()
		var seen := Vector3.INF
		for eye in eyes:
			if Items.looked_at(items, eye, middle - eye) == i and eye.distance_to(middle) < seen.distance_to(middle):
				seen = eye
		if seen == Vector3.INF:
			problems.append("nobody on the way through can point at %s" % items[i].id)
			continue
		# once it has been taken, it's no longer there to look at
		items[i].node.visible = false
		if Items.looked_at(items, seen, middle - seen) == i:
			problems.append("%s can still be picked up after it has gone" % items[i].id)
		items[i].node.visible = true
	if Items.looked_at(items, eyes[0], Vector3.UP) != -1:
		problems.append("an item was found in the roof of the nose")
	print("ITEMS reach: %d items looked at from %d places" % [items.size(), eyes.size()])
