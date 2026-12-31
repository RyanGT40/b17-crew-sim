extends SceneTree
## A guest with 100 ms of delay each way joins a landing, takes the pilot's seat on the
## approach, lands, brakes, calls the tower and sees the report. Runs in real time: two and a
## half to three minutes, with nothing else hosting. Don't use --fixed-fps. It lands in a steady
## crosswind, or in the storm with "-- foul" at the end of the command.
const REPORT := "user://landing_guest.txt"
const MPH := 0.44704
var g
var b
var F
var failures := 0
var notes := PackedStringArray()
var foul := false


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		notes.append("FAIL: " + what)


func until(done: Callable, limit := 8.0) -> bool:
	var stop := Time.get_ticks_msec() + limit * 1000
	while not done.call() and Time.get_ticks_msec() < stop:
		await physics_frame
	return done.call()


func _initialize() -> void:
	await process_frame
	g = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(g)
	g.net.lag_ms = 100
	b = g.bomber
	F = g.Field
	g.sticks.names[7] = "Check flight stick"
	foul = "foul" in OS.get_cmdline_user_args()
	if "--guest" in OS.get_cmdline_user_args():
		await guest()
		g.net.leave()
		FileAccess.open(REPORT, FileAccess.WRITE).store_string("\n".join(notes))
	else:
		await host()
		print("\n".join(notes))
		print("LANDING CREW failures=", failures)
	quit(1 if failures else 0)


func host() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(REPORT))
	g.choose("foul" if foul else "crosswind")
	g._on_host()
	if not g.started:
		check(false, g.status.text)
		return
	g.leave_station()
	var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--path",
		ProjectSettings.globalize_path("res://"), "-s", "res://tools/landing_crew_check.gd", "--", "--guest"] + (["foul"] if foul else []))
	if not await until(func(): return not OS.is_process_running(pid), 230.0 if foul else 170.0):
		OS.kill(pid)
		check(false, "guest did not finish")
	elif OS.get_process_exit_code(pid) != 0:
		failures += 1
	if FileAccess.file_exists(REPORT):
		notes.append(FileAccess.get_file_as_string(REPORT))
	# With the lag, the host's aircraft comes to rest a little after the guest has seen it stop, and left.
	await until(func(): return b._gs == 0.0, 2.0)
	check(b.down and b._gs == 0.0 and b.wreck == "" and b.harm == 0, "the host's aircraft is parked undamaged: %.2f m/s, harm %d %s" % [b._gs, b.harm, b.wreck])
	check(g.report.size() >= 3, "the host has the same report")
	notes.append("host: " + " | ".join(g.report).replace("\t", " "))
	await until(func(): return g.owners[0] == 0, 3.0)
	g.net.restart()
	await until(func(): return not b.down, 2.0)
	check(not b.down and b.position.y > 300, "flying it again")


func press(k: Key, on: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = k
	ev.pressed = on
	Input.parse_input_event(ev)


func bend(v: float) -> float:
	return 0.0 if absf(v) < 0.01 else signf(v) * (pow(minf(absf(v), 1.0), 1.0 / 1.5) * 0.88 + 0.12)


func move(stick: Vector3, lever: float, brake := false) -> void:
	var v := [bend(-stick.z), bend(stick.x), bend(-stick.y), 1.0 - 2.0 * lever]
	for i in 4:
		var ev := InputEventJoypadMotion.new()
		ev.device = 7
		ev.axis = i
		ev.axis_value = v[i]
		Input.parse_input_event(ev)
	press(KEY_SPACE, brake)
	await physics_frame


func guest() -> void:
	g._on_join()
	if not await until(func(): return g.started and g.net.est >= 0, 15.0):
		check(false, "guest could not join")
		return
	check(g.flying == ("foul" if foul else "crosswind") and b.wind.length() > 7.0 and is_equal_approx(b.load, 0.909), "the guest gets the flight's wind and load")
	g._place_at(Vector2(0, -6.78), 0.0)
	await create_timer(0.5).timeout
	g.take_station(0)
	check(await until(func(): return g.mode == "pilot", 3.0), "guest takes the pilot's seat")
	await create_timer(1.5).timeout
	g.net.corr_max = 0.0
	g._key(KEY_T)
	check(await until(func(): return g.msg_text.begins_with("Sable tower"), 2.0), "the tower answers a guest")
	notes.append(g.msg_text)
	var line := -deg_to_rad(F.HEADING)
	var lever := 0.5
	var ready := false
	var was: float = b.speed
	var stop := Time.get_ticks_msec() + (210000 if foul else 150000)   # a gale on the nose makes a slow approach
	var i := 0
	while Time.get_ticks_msec() < stop and not g.dead:
		i += 1
		var p: Vector2 = F.local(Vector2(g.ox + b.position.x, g.oz + b.position.z))
		var h: float = b.clearance()
		var out: float = -p.x - F.LENGTH / 2 + F.AIM
		if not ready and out < 5000 and b.speed < 170 * MPH:
			ready = true
			g._key(KEY_G)
			for k in 4:
				g._key(KEY_BRACKETRIGHT)
		var glide := clampf(-0.052 - (h - out * 0.052) * 0.0015, -0.10, 0.02) if h > 11.0 else -maxf(0.010, h * 0.0052)
		lever = clampf(lever + ((120.0 if out > 900 else 112.0) * MPH - b.speed) * 0.0012 - (b.speed - was) * 0.10, 0.05, 1.0) if h > 11.0 else 0.0
		was = b.speed
		var a: Vector3 = b.basis.get_euler()
		var bank: float = atan2(b.basis.x.y, b.basis.y.y)
		var cross: float = b.wind.dot(Vector2(-F.ahead().y, F.ahead().x))
		var crab := asin(clampf(cross / maxf(b.speed, 30.0), -0.3, 0.3))
		var stick := Vector3.ZERO
		if b.down:
			var off := wrapf(line + clampf(p.y * 0.006, -0.06, 0.06) - a.y, -PI, PI)
			stick = Vector3(clampf((0.125 - asin(-b.basis.z.y)) * 9.0, -1, 1), clampf(off * 9.0 - b._swing * 12.0, -1, 1), 0)
		else:
			var want := clampf(b.incidence() + glide + (glide - b._path) * 1.5, -0.25, 0.15)
			stick.x = clampf((want - asin(-b.basis.z.y)) * 9.0, -1, 1)
			if h < 7.0:
				stick.y = clampf(wrapf(line - a.y, -PI, PI) * 9.0, -1, 1)
				stick.z = clampf((clampf(crab * 0.5 + p.y * 0.004 + b.vel.dot(b.basis.x) * 0.03, -0.16, 0.16) - bank) * 3.0, -1, 1)
			else:
				var off := wrapf(line + crab + clampf(p.y * 0.0022, -0.2, 0.2) - a.y, -PI, PI)
				stick.z = clampf((clampf(off * 1.4, -0.35, 0.35) - bank) * 3.0, -1, 1)
		await move(stick, lever, b.down and b.speed < 75 * MPH and i % 10 < 9)
		if b.down and b._gs < 0.3:
			break
	press(KEY_SPACE, false)
	check(b.down and not g.dead and b.harm == 0, "guest lands without damage")
	check(b._gs < 0.5, "and stops in the time")
	check(await until(func(): return g.report_t > 0.0, 3.0), "guest sees the landing report")
	notes.append("largest prediction correction from the seat to the stop: %.3f m" % g.net.corr_max)
	check(g.net.corr_max < 0.5, "prediction holds through the touchdown and the brakes")
