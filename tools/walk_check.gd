extends SceneTree
## Walks a crew member the length of the aircraft and back, with the game's own physics, and
## checks that they can get in and out of every station. Needs no display:
##   godot --headless --path . -s res://tools/walk_check.gd
## Prints what went wrong, if anything, and exits with 1 if something did.

const STUCK := 1.5      # seconds without progress

var main: Node
var problems := []


func _initialize() -> void:
	main = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(main)
	await _wait(10)
	main.choose("cruise")
	main.start_game()
	await _wait(10)
	main._key(KEY_5)
	main.take_station(1)
	await _wait(3)
	if main.mode != "pilot" or main.owners[0] != main.net.me():
		problems.append("seated player could change stations")
	main.leave_station()
	await _wait(5)
	main._key(KEY_7)
	main.take_station(6)
	main.net._on_req_station(main.net.me(), 6)
	await _wait(5)
	if main.mode != "walk" or main.owners[6] != 0:
		problems.append("tail accessible from the flight deck")
		main.leave_station()
	var lane: Array = main.LANE
	# The man at the port table must leave a clear path to the bombardier.
	main.owners[main.NAV] = 42
	main.update_avatar(42, [main.NAV, 0, 0, 0, 0, 0, "Navigator"])
	await _walk(lane[0][0], lane[lane.size() - 1][0], "aft")
	await _walk(lane[lane.size() - 1][0], lane[0][0], "forward")
	var nav = main.avatars[42].root
	for i in nav.solved:
		if nav.joints[i].x > -0.25:
			problems.append("the navigator's %s is in the aisle" % nav.skel.get_bone_name(i))
	for n in ["hips", "waist", "chest"]:
		if nav.joints[nav.bone[n]].z > -9.25:
			problems.append("the navigator is in his own table")
	main.remove_avatar(42)
	main.owners[main.NAV] = 0
	# Crewmates see a whole person at every station. crew_check.gd looks at how he sits there.
	for i in main.STATIONS.size():
		main.update_avatar(43, [i, 0, 0, 0, 0, 0, "Crewmate"])
		await _wait(2)
		if not main.avatars[43].body.is_visible_in_tree() or main.avatars[43].station != i:
			problems.append("a crewmate at %s is drawn wrongly" % main.STATIONS[i].name)
	main.remove_avatar(43)
	for i in main.STATIONS.size():
		await _station(i)
	for p in problems:
		print("WALK PROBLEM: ", p)
	print("WALK ", "ok" if problems.is_empty() else "failed")
	quit(0 if problems.is_empty() else 1)


func _wait(ticks: int) -> void:
	for i in ticks:
		await physics_frame


func _walk(from: float, to: float, way: String) -> void:
	var crew = main.crew
	crew.place(Vector3(main.lane_x(from), main.floor_at(from) + 0.45, from), PI if to > from else 0.0)
	await _wait(20)
	main.tours.walk = true
	var s = signf(to - from)
	var best = from
	var idle = 0
	var off = 0.0
	var ticks = 0
	while (to - crew.position.z) * s > 0.08:
		await physics_frame
		ticks += 1
		# feet should stay on the floor the tables describe, give or take a step's height
		off = maxf(off, absf(crew.position.y - 0.4 - main.floor_at(crew.position.z)))
		if (crew.position.z - best) * s > 0.01:
			best = crew.position.z
			idle = 0
		else:
			idle += 1
		if idle > STUCK * 60:
			problems.append("stuck walking %s at x=%.2f y=%.2f z=%.2f" % [way, crew.position.x, crew.position.y - 0.4, crew.position.z])
			break
	main.tours.walk = false
	if off > 0.25:
		problems.append("feet %.2f m off the floor walking %s" % [off, way])
	print("WALK %s: z %.2f to %.2f in %.1f s, feet within %.2f m of the floor" % [way, from, crew.position.z, ticks / 60.0, off])


func _station(i: int) -> void:
	var st: Dictionary = main.STATIONS[i]
	# Use the same approach and action as a player, not the station grant callback.
	main._place_at(Vector2(0, -6.78) if i == 0 else st.exit, 0.0)
	await _wait(10)
	if main.near != i:
		problems.append("wrong prompt for %s: %d" % [st.name, main.near])
		return
	main._key(KEY_E)
	await _wait(5)
	if main.mode == "walk" or main.cur != i or main.owners[i] != main.net.me():
		problems.append("could not take station %d (%s)" % [i, st.name])
		return
	main.leave_station()
	await _wait(30)
	var crew = main.crew
	var at = Vector2(crew.position.x, crew.position.z)
	if at.distance_to(st.exit) > 0.15:
		problems.append("left station %d (%s) at (%.2f, %.2f), not at its exit" % [i, st.name, at.x, at.y])
	# from the exit it must be possible to walk on in at least one direction
	main.tours.walk = true
	var gone = 0.0
	for yaw in [0.0, PI]:
		main.crew.yaw = yaw
		var z = crew.position.z
		await _wait(45)
		gone = maxf(gone, absf(crew.position.z - z))
	main.tours.walk = false
	if gone < 0.5:
		problems.append("boxed in after leaving station %d (%s)" % [i, st.name])
