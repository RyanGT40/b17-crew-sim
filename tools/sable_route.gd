extends SceneTree
## Sable as a crew meets it, with the real game, for pictures and the GPU's time in motion. A cold
## start on the apron and a slow taxi past the hangars, then Landing practice in clear air and the
## landing in the storm, in rain. The scripted pilot moves a joystick and presses keys, as in
## airfield_check.gd. Pictures go to _shots/sable_route/, or to a folder given after --.
## Needs a display; run with --fixed-fps 60 --disable-vsync.
const MPH := 0.44704
var g
var b
var F
var folder := "res://_shots/sable_route"
var failures := 0
var pictures := 0
var samples := PackedFloat64Array()
var _was := 0.0


func _initialize() -> void:
	await process_frame
	if DisplayServer.get_name() == "headless":
		printerr("Sable route needs a display")
		quit(1)
		return
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--"):
			folder = arg
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	g = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(g)
	F = g.Field
	b = g.bomber
	g.sticks.names[7] = "Check flight stick"
	for i in 90:
		await process_frame
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	await taxi()
	var ground := timing("taxi")
	await land("final", "clear", 5)
	var clear := timing("clear")
	await land("foul", "rain", 10)
	var rain := timing("rain")
	print("SABLE ROUTE %s %s: taxi median %.3f p95 %.3f ms, clear median %.3f p95 %.3f ms, rain median %.3f p95 %.3f ms" % [RenderingServer.get_video_adapter_name(), root.size, ground[0], ground[1], clear[0], clear[1], rain[0], rain[1]])
	print("SABLE ROUTE ", "ok" if failures == 0 else "failed", " pictures=", pictures)
	quit(int(failures > 0))


## Start the engines on the apron, where the aircraft stands with the hangars on its left. Then
## turn and taxi slowly along the back of the apron, past their doors, and down to the taxiway.
func taxi() -> void:
	await start("cold")
	check(b.engines_alive() == 0 and b.parked, "cold on the apron")
	await view("01_apron", "chase", 0.9, 0.16)
	for n in 4:
		key(KEY_1 + n)
		for i in 600:
			await move(Vector3.ZERO, 0.0)
		key(KEY_1 + n)
		await move(Vector3.ZERO, 0.0)
		await move(Vector3.ZERO, 0.0)
	check(b.engines_alive() == 4, "four engines started")
	await view("02_apron_left", "cockpit", 0.0, 0.12, 1.3)
	key(KEY_H)
	key(KEY_L)
	var shown := 0
	for goal in [Vector2(-20, 250), Vector2(110, 256), Vector2(190, 214), Vector2(205, 176), Vector2(300, 170)]:
		for i in 60 * 150:
			var p := place()
			if p.distance_to(goal) < 14.0:
				break
			var d: Vector2 = F.world(goal) - F.world(p)
			var off := wrapf(atan2(-d.x, -d.y) - b.basis.get_euler().y, -PI, PI)
			var sharp := absf(off) > 0.12
			# At a walking pace, as a pilot taxis past buildings.
			await move(Vector3(0.5, clampf(off * 4.0 - b._swing * 3.0, -1, 1), 0), 0.22 if b._gs < (2.5 if sharp else 4.5) else 0.0, sharp and b._gs > 1.2 or b._gs > 6.0)
			if shown == 0 and p.x > -45.0 and p.y > 240.0:
				shown = 1
				await view("03_taxi_hangars", "cockpit", 0.0, 0.10, -0.9)
				await view("04_taxi_chase", "chase", -0.7, 0.14)
	check(place().distance_to(Vector2(300, 170)) < 20.0, "taxied past the hangars to the taxiway")
	check(b.harm == 0 and not g.dead, "taxied without a scrape")
	print("SABLE ROUTE taxied to %s" % place().round())


## From six kilometres out to a stop, pictures on the way: the field from a mile and a half,
## then half a mile, over the threshold, and rolling out.
func land(id: String, tag: String, n: int) -> void:
	await start(id)
	samples.append(-1.0)
	check(not b.down and b.gear_up, id + ": on final, wheels up")
	var line := -deg_to_rad(F.HEADING)
	var cross: float = b.wind.dot(Vector2(-F.ahead().y, F.ahead().x))
	var lever := 0.5
	var ready := false
	var shot := 0
	for i in 60 * 200:
		var p := place()
		var h: float = b.clearance()
		var out: float = -p.x - F.LENGTH / 2 + F.AIM
		if b.speed < 170 * MPH and not ready and out < 4500:
			ready = true
			key(KEY_G)
			for k in 4:
				key(KEY_BRACKETRIGHT)
		var glide := clampf(-0.052 - (h - out * 0.052) * 0.0015, -0.10, 0.02) if h > 11.0 else -maxf(0.010, h * 0.0052)
		var target := (120.0 if out > 900 else 112.0) * MPH
		lever = clampf(lever + (target - b.speed) * 0.0012 - (b.speed - _was) * 0.10, 0.05, 1.0) if h > 11.0 else 0.0
		_was = b.speed
		var crab := asin(clampf(cross / b.speed, -0.3, 0.3)) if b.speed > 30 else 0.0
		var stick: Vector3
		if b.down:
			stick = fly(0.125, line + clampf(p.y * 0.006, -0.06, 0.06))
		else:
			stick = fly(aim(glide), line + crab + clampf(p.y * 0.0022, -0.2, 0.2))
			if h < 7.0:
				var bank: float = atan2(b.basis.x.y, b.basis.y.y)
				var lean := clampf(crab * 0.5 + p.y * 0.004 + b.vel.dot(b.basis.x) * 0.03, -0.16, 0.16)
				stick.y = clampf(wrapf(line - b.basis.get_euler().y, -PI, PI) * 9.0, -1, 1)
				stick.z = clampf((lean - bank) * 3.0, -1, 1)
		if shot == 0 and out < 2400.0:
			shot = 1
			await view("%02d_%s_mile" % [n, tag], "cockpit")
		elif shot == 1 and out < 800.0:
			shot = 2
			await view("%02d_%s_half" % [n + 1, tag], "cockpit")
			await view("%02d_%s_chase" % [n + 2, tag], "chase", 2.6, 0.10)
		elif shot == 2 and p.x > -F.LENGTH / 2:
			shot = 3
			await view("%02d_%s_threshold" % [n + 3, tag], "cockpit")
		elif shot == 3 and b.down and b._gs < 30.0:
			shot = 4
			await view("%02d_%s_roll" % [n + 4, tag], "cockpit")
		await move(stick, lever, b.down and b.speed < 75 * MPH and i % 10 < 8)
		if b.down and b._gs < 0.3 or g.dead:
			break
	print("SABLE ROUTE %s: %s" % [id, " | ".join(g.report).replace("\t", " ")])
	check(not g.dead and b.down and b.harm == 0 and absf(place().y) < F.WIDTH / 2 and absf(place().x) < F.LENGTH / 2, id + ": a clean landing, stopped on the runway")
	check(shot == 4, id + ": all five pictures")
	if tag == "rain" and place().x < 0.0:
		# Stopped short of the hangars: they stand ahead and to the right, through the rain.
		await view("%02d_%s_stopped" % [n + 5, tag], "cockpit", 0.0, 0.06, -0.95)


## Median and 95th percentile of the samples since the last call, leaving out the first 40 of
## each stretch while the sky's reflections settle.
func timing(what: String) -> Array:
	var kept := PackedFloat64Array()
	var since := 0
	for v in samples:
		if v < 0.0:
			since = 0
			continue
		since += 1
		if since > 40:
			kept.append(v)
	samples.clear()
	kept.sort()
	check(kept.size() > 100 and kept[0] > 0.0, "no GPU timings for the " + what)
	if kept.is_empty():
		return [0.0, 0.0]
	return [kept[kept.size() / 2], kept[ceili(kept.size() * 0.95) - 1]]


## A picture from the cockpit or the chase camera. look: how far the pilot turns his head left.
func view(label: String, at: String, yaw := 0.0, pitch := 0.12, look := 0.0) -> void:
	samples.append(-1.0)
	g.view = at
	g.orb_yaw = yaw
	g.orb_pitch = pitch
	g.dragging = look != 0.0
	g.cl_yaw = look
	g.cl_pitch = -0.05 if look != 0.0 else 0.0
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(ProjectSettings.globalize_path(folder.path_join(label + ".png"))) != OK:
		failures += 1
	pictures += 1
	g.dragging = false
	g.cl_yaw = 0.0
	g.cl_pitch = 0.0
	g.view = "cockpit"
	samples.append(-1.0)


func check(ok: bool, what: String) -> void:
	if not ok:
		print("SABLE ROUTE PROBLEM: ", what)
		failures += 1


func key(k: Key) -> void:
	press(k, true)
	press(k, false)


func press(k: Key, on: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = k
	ev.pressed = on
	Input.parse_input_event(ev)


func axis(i: int, v: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.device = 7
	ev.axis = i
	ev.axis_value = v
	Input.parse_input_event(ev)


## Undo the dead zone and curve, so that the pilot's hand asks for what it wants.
func bend(v: float) -> float:
	return 0.0 if absf(v) < 0.01 else signf(v) * (pow(minf(absf(v), 1.0), 1.0 / 1.5) * 0.88 + 0.12)


## stick: pull, left rudder, left bank. lever: 0 to 1. One tick, and the GPU's time for the frame.
func move(stick: Vector3, lever: float, brake := false) -> void:
	axis(0, bend(-stick.z))
	axis(1, bend(stick.x))
	axis(2, bend(-stick.y))
	axis(3, 1.0 - 2.0 * lever)
	press(KEY_SPACE, brake)
	await physics_frame
	samples.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))


func place() -> Vector2:
	return F.local(Vector2(g.ox + b.position.x, g.oz + b.position.z))


func aim(glide: float) -> float:
	return clampf(b.incidence() + glide + (glide - b._path) * 1.5, -0.25, 0.15)


## Attitude and heading by stick and rudder. want: heading, left of north.
func fly(attitude: float, want: float) -> Vector3:
	var a: Vector3 = b.basis.get_euler()
	var off := wrapf(want - a.y, -PI, PI)
	var bank: float = atan2(b.basis.x.y, b.basis.y.y)
	var pull := clampf((attitude - asin(-b.basis.z.y)) * 9.0, -1, 1)
	if b.down:
		return Vector3(pull, clampf(off * 9.0 - b._swing * 12.0, -1, 1), clampf(-bank * 4.0, -1, 1))
	return Vector3(pull, 0, clampf((clampf(off * 1.4, -0.35, 0.35) - bank) * 3.0, -1, 1))


func start(id: String) -> void:
	if g.started:
		key(KEY_F10)
		await physics_frame
		await physics_frame
		if g.started:
			key(KEY_F10)
			await physics_frame
			await physics_frame
	g.choose(id)
	for v in 4:
		axis(v, 0.0 if v < 3 else 1.0)
	g.start_game()
	g.sticks.lever = -1.0
	g.hud.hide()
	await physics_frame
