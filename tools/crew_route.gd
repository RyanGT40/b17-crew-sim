extends SceneTree
## A walk the crew can make, through the aircraft in flight past five men at work, to see the figures in motion
## (docs/crew.md). You get up from the pilot's seat and the autopilot holds the course. From the nose you walk
## aft past the navigator, the radio operator and the two waist gunners to the tail, stopping to look at each.
## Then the tail gunner leaves his guns and comes forward past you. Their guns swing all the while.
##
## The men are hidden for every other third of a second, so that each third with them can be compared with its
## neighbours without them, in nearly the same view. The times are the GPU's. Run with --fixed-fps 60,
## --disable-vsync and a display.
##
## godot --path . --resolution 1280x720 --disable-vsync --fixed-fps 60 -s res://tools/crew_route.gd [-- folder]
const SPELL := 20           # ticks with the men, then as many without
const LATE := 6             # a frame's GPU time arrives a few frames after it
const ABOARD := {11: 7, 12: 8, 13: 4, 14: 5, 15: 6}        # who has which station
## Where to stop on the way aft, and what to look at from there.
const STOPS := {
	"navigator": [-8.35, Vector3(-0.50, -0.30, -9.40)],
	"radio": [-1.90, Vector3(-0.55, 0.05, -2.95)],
	"waist": [1.35, Vector3(0.0, 0.0, 2.75)],
	"tail": [8.35, Vector3(0.0, 0.0, 10.0)],
}

var g
var b
var folder := "res://_shots/crew_route"
var failures := 0
var pictures := 0
var ticks := 0
var part := ""              # which part of the walk this is
var times := {}             # part: [with the men, without them]
var walker := {}            # the one on foot: where he is
var hands := 0.0            # the furthest a gunner's hand came from his grip
var never_hide := false


func _initialize() -> void:
	await process_frame
	if DisplayServer.get_name() == "headless":
		printerr("The crew route needs a display")
		quit(1)
		return
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--"):
			folder = arg
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	g = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(g)
	b = g.bomber
	for i in 90:
		await process_frame
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	g.choose("cruise")
	g.start_game()
	g.hud.hide()
	for id in ABOARD:
		g.owners[ABOARD[id]] = id
	for i in 30:
		await tick()
	RenderingServer.frame_post_draw.connect(grips)
	var high: float = b.position.y
	g.leave_station()
	check(g.mode == "walk", "couldn't leave the pilot's seat")
	await aft()
	await forward()
	check(absf(b.position.y - high) < 60.0, "the autopilot lost %.0f m" % (high - b.position.y))
	check(not g.dead, "the aircraft was lost")
	check(hands < 0.02, "a gunner's hands came %.0f mm off his grips" % (hands * 1000))
	print("CREW ROUTE the gunners' hands stayed within %.0f mm of their grips" % (hands * 1000))
	timing()
	print("CREW ROUTE ", "ok" if failures == 0 else "failed", " pictures=", pictures)
	quit(int(failures > 0))


## From the nose to the tail, with a stop by each man.
func aft() -> void:
	g._place_at(Vector2(g.lane_x(-9.55), -9.55), PI)
	part = "walking aft"
	for who in STOPS:
		var z: float = STOPS[who][0]
		g.crew.yaw = PI                                     # the walk goes the way you face
		g.crew.pitch = 0.0
		g.tours.walk = true
		var left := 1200
		while g.crew.position.z < z and left > 0:
			await tick()
			left -= 1
		g.tours.walk = false
		check(left > 0, "stuck on the way to the %s, at %.2f" % [who, g.crew.position.z])
		part = who
		for i in 170:
			look_at(STOPS[who][1], 0.10)
			await tick()
		await picture(who)
		part = "walking aft"


## The tail gunner comes forward. You step back to the waist and watch him come past.
func forward() -> void:
	g.tours.walk = false
	g._place_at(Vector2(g.lane_x(5.0), 5.0), PI)
	g.owners[6] = 0
	walker = {"z": 9.3, "eye": 0.5}
	part = "a man walking past"
	var shot := 0
	for i in 420:
		if walker.z < 2.2:
			break
		var low: float = g.floor_at(walker.z)
		var room: float = g.ceiling_at(walker.z) - low
		walker.eye = lerpf(walker.eye, clampf(room - 0.2, 0.35, 1.55), 0.15)
		walker.z -= (1.4 if room < 1.4 else 2.1) / 60.0
		look_at(Vector3(0.0, low + walker.eye * 0.75, walker.z), 0.12)
		await tick()
		if shot < 3 and walker.z < [7.6, 6.3, 3.3][shot]:
			shot += 1
			await picture("walker_%d" % shot, 0.8)
	walker = {}


## Turns your head towards a place in the aircraft.
func look_at(at: Vector3, k: float) -> void:
	var eye: Vector3 = Vector3(g.crew.position.x, g.crew.eye, g.crew.position.z)
	var way := at - eye
	g.crew.yaw = lerp_angle(g.crew.yaw, atan2(-way.x, -way.z), k)
	g.crew.pitch = lerp_angle(g.crew.pitch, atan2(way.y, Vector2(way.x, way.z).length()), k)


func men_shown(on: bool) -> void:
	for id in g.avatars:
		g.avatars[id].root.get_child(0).visible = on


## One tick: word of each man as it comes over the network, 20 times a second, and the GPU's time for the frame.
func tick() -> void:
	ticks += 1
	var t := ticks / 60.0
	g.st_aim[4] = Vector2(-0.10 + 0.25 * sin(t * 0.9), PI / 2 + 0.55 * sin(t * 0.55))
	g.st_aim[5] = Vector2(-0.15 + 0.20 * sin(t * 0.7 + 1.0), -PI / 2 + 0.50 * sin(t * 0.62 + 2.0))
	g.st_aim[6] = Vector2(0.15 * sin(t * 0.8), PI + 0.35 * sin(t * 0.5))
	if ticks % 3 == 0:
		for id in ABOARD:
			var word := [ABOARD[id], 0.0, 0.0, 0.0, 0.0, 0.0, "Crewmate"]
			if id == 15 and not walker.is_empty():
				var z: float = walker.z
				word = [-1, g.lane_x(z), g.floor_at(z), g.floor_at(z) + walker.eye, z, 0.0, "Crewmate"]
			g.update_avatar(id, word)
			g.avatars[id].label.hide()
	var on := never_hide or ticks / SPELL % 2 == 0
	men_shown(on)
	await physics_frame
	if part != "" and not never_hide and ticks % SPELL >= LATE:
		if not times.has(part):
			times[part] = [PackedFloat64Array(), PackedFloat64Array()]
		times[part][0 if on else 1].append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))


## Are the waist gunners' hands where their grips have just been drawn?
func grips() -> void:
	for id in g.avatars:
		if g.avatars[id].station in [4, 5]:
			grip(g.avatars[id])


func grip(a: Dictionary) -> void:
	var man = a.root
	var at: Transform3D = g.mates._drawn(b.parts.turrets["waistL" if a.station == 4 else "waistR"].pivot)
	for s in 2:
		var grip: Vector3 = at * (g.mates.SPADES * Vector3(1 if s else -1, 1, 1))
		hands = maxf(hands, man.joints[man.bone["grip_R" if s else "grip_L"]].distance_to(grip))


## With the men and then without, a few frames apart, to see how much of the picture they are.
func picture(label: String, least := 1.5) -> void:
	never_hide = true
	for i in 4:
		await tick()
	await RenderingServer.frame_post_draw
	var with := root.get_texture().get_image()
	if with.save_png(ProjectSettings.globalize_path(folder.path_join("%02d_%s.png" % [pictures + 1, label]))) != OK:
		check(false, "couldn't save " + label)
	pictures += 1
	never_hide = false
	men_shown(false)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var without := root.get_texture().get_image()
	var changed := 0
	for y in range(0, with.get_height(), 4):
		for x in range(0, with.get_width(), 4):
			var c := with.get_pixel(x, y)
			var d := without.get_pixel(x, y)
			changed += int(absf(c.r - d.r) + absf(c.g - d.g) + absf(c.b - d.b) > 0.06)
	var share := 1600.0 * changed / (with.get_width() * with.get_height())
	check(share > least, "%s: only %.1f%% of the picture changes with the men in it" % [label, share])
	ticks = 0            # start a spell afresh: this took a while


func timing() -> void:
	var all := [PackedFloat64Array(), PackedFloat64Array()]
	for p in times:
		for i in 2:
			all[i].append_array(times[p][i])
		print("CREW ROUTE %-20s %.2f ms with the men, %.2f without" % [p, middle(times[p][0]), middle(times[p][1])])
	check(all[0].size() > 300 and all[1].size() > 300 and middle(all[0]) > 0.0, "no GPU timings for the walk")
	print("CREW ROUTE %s %s: with the men median %.3f p95 %.3f ms, without them median %.3f p95 %.3f ms" % [RenderingServer.get_video_adapter_name(), root.size,
		middle(all[0]), middle(all[0], 0.95), middle(all[1]), middle(all[1], 0.95)])


func middle(a: PackedFloat64Array, at := 0.5) -> float:
	if a.is_empty():
		return 0.0
	var s := a.duplicate()
	s.sort()
	return s[mini(int(s.size() * at), s.size() - 1)]


func check(ok: bool, what: String) -> void:
	if not ok:
		print("CREW ROUTE PROBLEM: ", what)
		failures += 1
