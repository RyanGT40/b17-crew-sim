extends SceneTree
## A navigator and a late-joining pilot fly with the host in the bombardier's seat.
## Each process delays incoming messages by 100 ms. Run alone, without --fixed-fps.
var g
var failures := 0
var guests := {}
var report: FileAccess


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		if report:
			report.store_line("FAIL: " + what)
		else:
			printerr("FAIL: ", what)


func until(done: Callable, limit := 8.0) -> bool:
	var stop := Time.get_ticks_msec() + limit * 1000
	while not done.call() and Time.get_ticks_msec() < stop:
		await physics_frame
	return done.call()


func sit(i: int) -> void:
	g.leave_station()
	g._place_at(Vector2(0, -6.78) if i == 0 else g.STATIONS[i].exit, 0.0)
	await create_timer(0.5).timeout
	g._key(KEY_E)
	check(await until(func(): return g.mode != "walk" and g.cur == i, 3.0), "take station %d" % i)


func _initialize() -> void:
	await process_frame
	g = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(g)
	g.net.lag_ms = 100
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		await host()
		print("NAV CREW failures=", failures)
	else:
		report = FileAccess.open(args[1], FileAccess.WRITE)
		g.my_name = args[0]
		g._on_join()
		if await until(func(): return g.started and g.net.est >= 0, 12.0):
			if args[0] == "navigator":
				await navigator()
			elif args[0] == "pilot":
				await pilot()
			else:
				await relief()
		else:
			check(false, "could not join")
		g.net.leave()
		report.store_line("%s failures=%d" % [args[0], failures])
		report.close()
	quit(1 if failures else 0)


func start_guest(role: String) -> void:
	var path := "user://nav_%s.txt" % role
	var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"-s", "res://tools/nav_crew_check.gd", "--", role, path])
	guests[role] = pid
	check(pid > 0, "launch " + role)


func host() -> void:
	g.choose("nav")
	g._on_host()
	if not g.started:
		check(false, g.status.text)
		return
	await sit(1)
	g._key(KEY_N)
	start_guest("navigator")
	check(await until(func(): return g.nav.order > 0, 15.0), "host receives course")
	start_guest("pilot")
	check(await until(func(): return g.nav.roger, 15.0), "readback reaches host")
	check(g.optics and g.owners[1] == g.net.me() and g.owners[7] > 1 and g.owners[0] > 1, "three independent roles")
	check(await until(func(): return g.heading() > 3 and g.heading() < 30, 20.0), "remote pilot turns by hand")
	check(g.nav_time() >= g.nav.find_row(g.nav.order).get("at", 999), "no early turn")
	check(await until(func(): return g.owners[7] == 0, 30.0), "navigator leaves")
	check(g.finder.way == g.finder.COMP and g.finder.kc == 325 and needle() < 5.0, "the host's set is as he left it, with the pointer on Mercer: %.1f deg off" % needle())
	await sit(7)
	check(g.nav.rows.size() == 5 and g.nav.roger, "relief inherits both legs, the fix, the drift reading and the bearing, no edits from former navigator")
	check(g.nav.rows[4].a == mercer(), "laid from its beacon")
	check(g.nav.wind == Vector2i(292, 27) and g.nav.variation == -12, "and the wind and the compass setting: %s, %d" % [g.nav.wind, g.nav.variation])
	g._key(KEY_SPACE)
	check(await until(func(): return g.nav.hack > 0), "relief marks time")
	start_guest("relief")
	check(await until(func(): return g.avatars.size() >= 2 and g.avatars.values().any(func(a): return a.name == "relief"), 12.0), "fresh connection")
	await create_timer(1.0).timeout
	check(g.nav.rows.size() == 5 and g.owners[7] == g.net.me(), "desk remains exclusive")
	print("NAV CREW host time=%s, %d entries, snapshot=%d bytes" % [g.nav.clock(g.nav_time()), g.nav.rows.size(), var_to_bytes(g.net.snapshot()).size()])
	g.net.restart()
	for role in guests:
		var pid: int = guests[role]
		if not await until(func(): return not OS.is_process_running(pid), 15.0):
			OS.kill(pid)
			check(false, role + " timed out")
			continue
		var notes := FileAccess.get_file_as_string("user://nav_%s.txt" % role)
		print(notes.strip_edges())
		check(OS.get_process_exit_code(pid) == 0 and notes.contains(role + " failures=0"), role + " report")
	check(g.nav.rows.is_empty() and not g.nav.order and not g.nav.hack and not g.nav.wind.y and g.compass() == g.heading() and g.finder.way == g.finder.OFF, "mission restart")


func navigator() -> void:
	g.net.request_station(g.NAV)
	await create_timer(0.6).timeout
	check(g.mode == "walk", "remote desk request refused from flight deck")
	await sit(7)
	var chart = g.desk.chart
	# A one-mile opening leg leaves the pilot time to board and read back the turn.
	var turn := Vector2(0, -1609.344)
	for p in [Vector2.ZERO, turn, turn, Vector2(1700, -6509.344)]:
		var ev := InputEventMouseButton.new()
		ev.position = chart.to_screen(p)
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = true
		root.push_input(ev, true)
		ev.pressed = false
		root.push_input(ev, true)
	# Call immediately: no waiting for the two strokes to make a round trip first.
	g._key(KEY_C)
	if not await until(func(): return g.nav.rows.size() == 2):
		check(false, "two strokes via viewport")
		return
	check(g.nav.rows.back().at == 15, "joining two strokes before the first echo")
	check(await until(func(): return g.nav.order == g.nav.rows.back().id, 1.0), "immediate call matches the second stroke")
	check(await until(func(): return g.nav.roger, 18.0), "navigator hears pilot")
	check(await until(func(): return g.heading() > 3 and g.heading() < 30, 20.0), "navigator sees pilot turning")
	g.net.request_nav("fix", Vector2(-80, -900))
	check(await until(func(): return g.nav.rows.size() == 3), "one observation")
	# Two quick clicks of the knob: the second goes before the first has come back.
	g._key(KEY_BRACKETLEFT)
	g._key(KEY_BRACKETLEFT)
	check(await until(func(): return g.nav.variation == -12), "both clicks count")
	g._key(KEY_G)
	g.look(Vector2(100, 0))
	g._key(KEY_SPACE)
	check(await until(func(): return g.nav.rows.size() == 4 and g.nav.rows[3].get("drift") == 5), "a drift reading")
	g._key(KEY_G)
	g._key(KEY_W)
	var pencil := InputEventMouseButton.new()
	pencil.position = g.desk.computer.to_screen(Vector2(-25, -10))
	pencil.button_index = MOUSE_BUTTON_LEFT
	pencil.pressed = true
	root.push_input(pencil, true)
	check(await until(func(): return g.nav.wind == Vector2i(292, 27)), "the wind, from the pencil: %s" % g.nav.wind)
	# A bearing on Mercer, tuned in by hand, identified and laid from its beacon.
	g._key(KEY_W)
	g._key(KEY_L)
	for k in [KEY_F, KEY_UP, KEY_UP, KEY_PERIOD, KEY_PERIOD, KEY_PERIOD, KEY_PERIOD, KEY_PERIOD]:
		g._key(k)
	check(g.finder.way == g.finder.COMP and g.finder.kc == 325, "the radio compass at a guest's table")
	check(await until(func(): return g.finder.heard == "MR", 14.0), "he hears Mercer's call: '%s'" % g.finder.heard)
	check(needle() < 3.5, "the needle points at it: %.1f deg off" % needle())
	g._key(KEY_SPACE)
	check(await until(func(): return g.nav.rows.size() == 5 and g.nav.rows[4].kind == "bearing" and g.nav.rows[4].kc == 325), "a bearing in the log")
	g._key(KEY_L)
	g._key(KEY_B)
	pencil.position = chart.to_screen(mercer())
	pencil.pressed = true
	root.push_input(pencil, true)
	pencil.pressed = false
	root.push_input(pencil, true)
	check(await until(func(): return g.nav.rows[4].a == mercer()), "laid from the beacon")
	check(absf(wrapf(g.nav.rows[4].toward - rad_to_deg(atan2(mercer().x - g.here().x, g.here().y - mercer().y)), -180, 180)) < 8.0, "about where it should be: %d" % g.nav.rows[4].toward)
	var left: int = g.nav.hack
	g._key(KEY_X)
	g.net.request_nav("fix", Vector2(100, 300))
	check(await until(func(): return g.nav.hack > left), "watch handed over")
	check(g.nav.rows.size() == 5, "released navigator cannot write")


func mercer() -> Vector2:
	return g.finder.Beacons.LIST.MERCER.at


## How far this machine's pointer is from where Mercer really is.
func needle() -> float:
	var away: Vector2 = mercer() - g.here()
	return absf(wrapf(g.finder.loop - rad_to_deg(atan2(away.x, -away.y)) + g.heading(), -180, 180))


func pilot() -> void:
	var leg: Dictionary = g.nav.find_row(g.nav.order)
	check(leg.get("course") == 19 and leg.get("at") == 15 and g.nav.rows.size() == 2, "pilot boards with chart and timed course")
	await sit(0)
	check(g.heading() == 0 and not g.nav.roger, "no automatic steering or readback")
	g._key(KEY_K)
	check(await until(func(): return g.nav.roger), "pilot readback echoed")
	check(g.nav_time() < 15, "pilot receives call before the turn")
	check(await until(func(): return g.nav_time() >= leg.get("at", 15), 16.0), "pilot waits for watch time")
	check(g.heading() == 0, "course call does not control the autopilot")
	report.store_line("pilot turns at %s" % g.nav.clock(g.nav_time()))
	var turn := InputEventKey.new()
	turn.physical_keycode = KEY_E
	turn.pressed = true
	Input.parse_input_event(turn)
	check(await until(func(): return g.heading() > 4 and g.heading() < 15, 4.0), "rudder response")
	turn.pressed = false
	Input.parse_input_event(turn)
	check(await until(func(): return g.nav.variation == -12 and posmod(g.heading() - g.compass(), 360) == 2), "the pilot's compass repeats the navigator's")
	check(await until(func(): return g.nav.order == 0, 45.0), "restart clears pilot call")


func relief() -> void:
	check(g.nav.rows.size() == 5 and g.nav.roger and g.nav.hack > 0, "one copy of each entry on reconnect")
	check(g.nav.rows[4].a == mercer() and g.nav.rows[4].kc == 325 and g.finder.way == g.finder.COMP and g.finder.kc == 325, "the bearing, its line and the radio compass as it was left")
	check(g.nav.wind.y == 27 and g.nav.variation == -12, "the wind and the compass setting too")
	check(abs(g.nav_time() - g.nav.hack) <= 10, "boarding does not restart the watch")
	g._place_at(g.STATIONS[7].exit, 0.0)
	await create_timer(0.3).timeout
	g.net.request_station(7)
	await create_timer(0.4).timeout
	check(g.mode == "walk", "occupied table refused")
	check(await until(func(): return g.nav.rows.is_empty()), "restart reaches late joiner")
	check(g.nav_time() < 2 and g.nav.hack == 0, "shared clock resets")
	# Stay aboard to see the pilot disconnect. Closing both clients in one ENet
	# poll can tear down the relay before the host sends the seat release.
	check(await until(func(): return g.owners[0] == 0), "leaving the game frees the pilot seat")
