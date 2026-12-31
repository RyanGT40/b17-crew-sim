extends SceneTree
## Start a real pilot, radio operator and late navigator on one machine.
## All delay incoming traffic by 100 ms. No other host and no --fixed-fps.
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


func until(done: Callable, seconds := 8.0) -> bool:
	var stop := Time.get_ticks_msec() + seconds * 1000
	while not done.call() and Time.get_ticks_msec() < stop:
		await physics_frame
	return done.call()


func sit(i: int) -> void:
	g.leave_station()
	g._place_at(g.STATIONS[i].exit, 0.0)
	await create_timer(0.5).timeout
	g._key(KEY_E)
	check(await until(func(): return g.mode != "walk" and g.cur == i, 3.0), "take " + g.STATIONS[i].name)


func start_guest(role: String) -> void:
	var path := "user://radio_%s_%d.txt" % [role, OS.get_process_id()]
	var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"-s", "res://tools/radio_crew_check.gd", "--", role, path])
	check(pid > 0, "launch " + role)
	if pid > 0:
		guests[role] = [pid, path]


func host() -> void:
	g.radio_practice.button_pressed = true
	g._on_host()
	if not g.started:
		check(false, g.status.text)
		return
	var r = g.radio
	start_guest("operator")
	if not await until(func(): return g.owners[g.RADIO] > 1 and r.kc == 5350, 14.0):
		check(false, "operator tuned in")
		return
	var operator_id: int = g.owners[g.RADIO]
	g.net.request_radio("power")
	g.net._on_radio(operator_id, g.nav.epoch, 1, "band", -1)
	g.net._on_radio(operator_id, g.nav.epoch, 2, "copy", 1)
	check(r.kc == 5350 and r.copy == "", "old tuning request and invented copy refused")
	# Skip the quiet interval, not any part of the signal or the operator's work.
	g.net.tick = g.nav.epoch + 19 * 60
	if not await until(func(): return r.call_id > 0, 29.0):
		check(false, "relay reaches pilot without waiting a round trip between log and call")
		return
	check(r.relay.text == "RED CROWN DIVERT TO WEST KEY HOLD ALT" and r.rows.size() == 1, "exact copy, logged once")
	check(g.heading() == 0 and not g.nav.order and not r.heard, "no automatic action or reply")
	# Compare the same tick. After a shift of origin, packing the bomber's
	# absolute position alone can take four more bytes.
	var packet := var_to_bytes(g.net.snapshot())
	g.radio = g.Radio.new()
	check(var_to_bytes(g.net.snapshot()) == packet and packet.size() < 1200, "copy and log stay out of motion packets")
	g.radio = r
	g._key(KEY_J)
	check(await until(func(): return r.heard == r.PILOT), "pilot readback")
	start_guest("navigator")
	check(await until(func(): return r.heard == 3, 14.0), "navigator hears and answers the same call")
	check(await until(func(): return g.owners[g.HATCH] == operator_id), "operator moves to hatch")
	await sit(g.RADIO)
	check(r.power and r.kc == 5350 and r.copy == "" and r.rows.size() == 1, "relief inherits set and log but not loose paper")
	check(g.owners[g.HATCH] == operator_id and g.owners[g.NAV] > 1, "three simultaneous stations")
	var old: int = r.call_id
	g._key(KEY_C)
	check(await until(func(): return r.call_id > old), "repeat the same line")
	g.net._on_radio(g.owners[g.NAV], g.nav.epoch, 100, "navigator", old)
	check(not r.heard, "no stale reply")
	check(await until(func(): return g.ammo[g.HATCH] < 295), "remote gun uses host's box")
	check(await until(func(): return not g.st_fire[g.HATCH]), "remote trigger released")
	g.net._on_aim(operator_id, g.HATCH, -0.1, PI, true, g.net.tick)
	check(not g.st_fire[g.HATCH], "remote gun cannot depress beyond the stops")
	print("RADIO CREW snapshot=", packet.size(), " bytes, remote rounds=", 300 - g.ammo[g.HATCH])
	var epoch: int = g.nav.epoch
	g.net.restart()
	check(await until(func(): return g.nav.epoch != epoch), "new watch")
	g.net._on_radio(g.net.me(), epoch, 500, "power", 0)
	check(not r.power and r.rows.is_empty() and not r.call_id and g.ammo[g.HATCH] == 300, "restart clears records and rejects previous watch")


func operator() -> void:
	var r = g.radio
	g.net.request_station(g.RADIO)
	await create_timer(0.5).timeout
	check(g.mode == "walk", "no remote seat from the flight deck")
	await sit(g.RADIO)
	g._key(KEY_P)
	g._key(KEY_B)
	for i in 24: g._key(KEY_RIGHT)
	check(await until(func(): return r.power and r.kc == 5350), "relative tuning survives delay")
	if not await until(func(): return r.copy.ends_with("HOLD ALT"), 28.0):
		check(false, "receive the full diversion")
		return
	g._key(KEY_L)
	g._key(KEY_C)
	check(await until(func(): return r.call_id > 0, 2.0), "immediate relay")
	if failures: return
	check(await until(func(): return r.heard == 3, 16.0), "both answers reach operator")
	var first: int = r.call_id
	g._key(KEY_X)
	g.net.request_radio("power")
	await sit(g.HATCH)
	check(await until(func(): return g.owners[g.RADIO] == 1 and r.call_id > first), "relief at set")
	check(r.power and not r.heard, "former operator cannot switch off; new call needs fresh replies")
	g.aim_pitch = g.Model.HATCH_LOW
	g.firing = true
	await create_timer(0.5).timeout
	check(g.ammo[g.HATCH] == 300, "fin masked remotely")
	g.look(Vector2(75, -120))
	check(await until(func(): return g.ammo[g.HATCH] < 295), "remote sees spent rounds")
	g.firing = false
	check(await until(func(): return r.rows.is_empty() and g.ammo[g.HATCH] == 300), "operator sees restart")


func navigator() -> void:
	var r = g.radio
	check(r.exercise and r.rows.size() == 1 and r.heard == r.PILOT and r.relay.get("kc") == 5350, "late join receives the notebook, call and first reply")
	await sit(g.NAV)
	check(g.nav.rows.is_empty() and r.notice(r.NAVIGATOR).contains("WEST KEY"), "read without plotting")
	g._key(KEY_J)
	check(await until(func(): return r.heard == 3), "readback")
	check(await until(func(): return not r.call_id and not r.power, 16.0), "navigator sees restart")
	check(await until(func(): return not g.owners[g.HATCH]), "operator disconnect frees gun")


func _initialize() -> void:
	await process_frame
	g = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(g)
	g.net.lag_ms = 100
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		await host()
		for role in guests:
			var pid: int = guests[role][0]
			if not await until(func(): return not OS.is_process_running(pid), 12.0):
				OS.kill(pid)
				check(false, role + " timed out")
				continue
			var notes := FileAccess.get_file_as_string(guests[role][1])
			print(notes.strip_edges())
			check(OS.get_process_exit_code(pid) == 0 and notes.contains(role + " failures=0"), role + " report")
		print("RADIO CREW failures=", failures)
	else:
		report = FileAccess.open(args[1], FileAccess.WRITE)
		g.my_name = args[0]
		g._on_join()
		if not await until(func(): return g.started and g.net.est >= 0, 12.0):
			check(false, "join")
		elif args[0] == "operator":
			await operator()
		else:
			await navigator()
		g.net.leave()
		report.store_line("%s failures=%d" % [args[0], failures])
		report.close()
	quit(1 if failures else 0)
