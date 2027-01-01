extends SceneTree
## The storm mission with a crew: a guest at the radio, and a guest pilot who joins while Castle is
## answering. Both have 100 ms of delay each way. The host moves the bomber from the runway to the
## dinghy and into the storm, to save the flying in between. About two minutes, in real time, with
## nothing else hosting. Don't use --fixed-fps.
const CASTLE := "CASTLE R FIX LAUNCH SAILING"
var g
var b
var r
var failures := 0
var guests := {}
var report: FileAccess


func note(text: String) -> void:
	if report:
		report.store_line(text)
	else:
		print("MISSION CREW host: ", text)


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		note("FAIL: " + what)


func until(done: Callable, seconds := 8.0) -> bool:
	var stop := Time.get_ticks_msec() + seconds * 1000
	while not done.call() and Time.get_ticks_msec() < stop:
		await physics_frame
	return done.call()


func press(k: Key, on: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = k
	ev.pressed = on
	Input.parse_input_event(ev)


func sit(i: int) -> void:
	g.leave_station()
	g._place_at(Vector2(0, -6.78) if i == 0 else g.STATIONS[i].exit, 0.0)
	await create_timer(0.5).timeout
	g._key(KEY_E)
	check(await until(func(): return g.mode != "walk" and g.cur == i, 3.0), "take the " + g.STATIONS[i].name)


func start_guest(role: String) -> void:
	var path := "user://mission_%s_%d.txt" % [role, OS.get_process_id()]
	var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"-s", "res://tools/mission_crew_check.gd", "--", role, path])
	check(pid > 0, "launch the " + role)
	if pid > 0:
		guests[role] = [pid, path]


## Host: straight and level somewhere else, t seconds into the flight.
func put(at: Vector2, height: float, heading: float, t: float) -> void:
	b.reset()
	g.ox = at.x
	g.oz = at.y
	b.position = Vector3(0, height, 0)
	b.basis = Basis(Vector3.UP, -deg_to_rad(heading))
	b.ap_alt = height
	b._t = t
	g._move_origin()
	b.meet_air()
	b.vel = b.flight_velocity(b.basis, b.speed)
	b.reset_physics_interpolation()


func host() -> void:
	g.choose("storm")
	g._on_host()
	if not g.started:
		check(false, g.status.text)
		return
	check(g.orders.visible, "the host reads the orders")
	g.orders.hide()
	g.leave_station()
	start_guest("operator")
	if not await until(func(): return r.power and r.kc == 4825, 20.0):
		check(false, "the operator tuned to Castle")
		return
	check(b.parked and b._t == 0.0, "the storm waits until the crew is ready")
	put(g.dinghy.at + Vector2(0, 1700), 240.0, 0.0, 150.0)
	check(await until(func(): return g.mission.flares == 1, 2.0), "the men in the dinghy fire a flare")
	if not await until(func(): return r.key_at >= 0, 25.0):
		check(false, "the operator's key goes down")
		return
	check(await until(func(): return r.key_at < 0, 12.0), "and up")
	start_guest("pilot")
	await create_timer(0.1).timeout
	check(g.mission.fix.is_finite(), "a guest's dash is long enough to take bearings on")
	if failures:
		return
	note("fix %.2f miles from the dinghy" % (g.mission.fix.distance_to(g.dinghy.at) / 1609.344))
	check(g.mission.fix.distance_to(g.dinghy.at) < 900.0, "and puts the bomber where it was")
	check(await until(func(): return r.copy == CASTLE, 30.0), "Castle's answer: " + r.copy)
	check(await until(func(): return r.rows.size() == 1, 5.0), "the operator logs it")
	put(Vector2(3300, -7000), 260.0, 165.0, 700.0)
	check(await until(func(): return g.owners[0] > 1, 20.0), "a guest takes the controls in the storm")
	check(await until(func(): return r.rows.size() == 2, 60.0), "the operator logs a course")
	if r.rows.size() == 2:
		note("logged \"%s\"" % r.rows[1].text)
	check(await until(func(): return g.dead, 60.0), "the pilot flies into the sea")
	note(g.over_text.text.replace("\n", " "))
	check(g.over_text.text.contains("The launch has all three aboard"), "what became of the dinghy is told all the same")
	await create_timer(1.0).timeout
	g.net.restart()
	check(await until(func(): return b.parked, 3.0) and b._t == 0.0 and not g.mission.fix.is_finite() and g.mission.flares == 0, "back on the runway, before the storm")
	check(await until(func(): return r.key_at >= 0, 10.0), "the operator sends again")
	check(await until(func(): return g.owners[g.RADIO] == 0, 10.0) and r.key_at < 0, "a crewman who drops out lets go of the key")


func operator() -> void:
	check(g.flying == "storm" and g.orders.visible and r.nets.size() == 4 and b.weather != null and g.dinghy.visible, "a guest has the orders, the stations, the weather and the dinghy")
	await sit(g.RADIO)
	g._key(KEY_P)
	g._key(KEY_B)
	for i in 3: g._key(KEY_RIGHT)
	check(await until(func(): return r.power and r.kc == 4825), "tune to Castle")
	check(await until(func(): return g.dinghy.burning(), 20.0), "the guest sees the flare")
	check(await until(func(): return not g.orders.visible, 1.0), "a guest's orders go away too when the brakes come off")
	if not await until(func(): return g.msg_text.contains("dinghy"), 30.0):
		check(false, "the crew sees the dinghy")
		return
	press(KEY_SPACE, true)
	check(await until(func(): return r.key_at >= 0, 1.0), "key down")
	await create_timer(8.0).timeout
	press(KEY_SPACE, false)
	check(await until(func(): return r.key_at < 0, 1.0), "key up")
	check(await until(func(): return r.copy == CASTLE, 30.0), "copy Castle's answer: " + r.copy)
	g._key(KEY_L)
	check(await until(func(): return r.rows.size() == 1, 2.0), "log it")
	for i in 43: g._key(KEY_LEFT)
	check(await until(func(): return r.kc == 3750 and b._t > 690.0, 30.0), "tune to Sable, in the storm")
	check(b.wind.length() > 8.0 and r.hiss > 0.05, "it blows and crackles at the guest's desk too")
	press(KEY_SPACE, true)
	await create_timer(8.0).timeout
	press(KEY_SPACE, false)
	await create_timer(19.0).timeout
	note("copied \"%s\"" % r.copy)
	check(r.copy.length() > 8 and r.copy_kc == 3750, "Sable answers")
	g._key(KEY_L)
	check(await until(func(): return r.rows.size() == 2, 2.0) and r.rows[1].text.begins_with(r.copy), "log that as well")
	check(await until(func(): return g.dead, 60.0) and g.over_text.text.contains("aboard"), "the operator hears how it ended")
	check(await until(func(): return not g.dead and b.parked, 10.0), "and starts again")
	check(not r.power and r.rows.is_empty() and r.nets.size() == 4, "with a clean log and the same stations")
	g._key(KEY_P)
	await until(func(): return r.power, 2.0)
	press(KEY_SPACE, true)
	check(await until(func(): return r.key_at >= 0, 2.0), "key down again")
	await create_timer(0.5).timeout   # and gone, with the key still down


func move(stick: Vector3, lever: float) -> void:
	var v := [-stick.z, stick.x, -stick.y, 1.0 - 2.0 * lever]
	for i in 4:
		var ev := InputEventJoypadMotion.new()
		ev.device = 7
		ev.axis = i
		ev.axis_value = v[i]
		Input.parse_input_event(ev)
	await physics_frame


func pilot() -> void:
	var castle: int = r.find_net("fix")
	check(r.nets.size() == 4 and r._answer.get("text", "") == CASTLE and r._answer.net == castle, "someone who joins during an answer has it too")
	note("the last flare went up %.0f s ago" % g.dinghy.lit)
	check(g.dinghy.lit > 5.0 and g.dinghy.lit < 60.0, "and knows how long the flare has been up")
	check(await until(func(): return r.copy == CASTLE, 30.0), "and reads the same copy: " + r.copy)
	check(g.orders.visible, "with the orders to read")
	g._key(KEY_TAB)
	check(not g.orders.visible, "and put away")
	check(await until(func(): return b._t > 690.0, 15.0), "the storm")
	await sit(0)
	await create_timer(1.5).timeout
	g.net.corr_max = 0.0
	var rough := 0.0
	var was: Vector3 = b.vel
	var stop := Time.get_ticks_msec() + 40000
	var i := 0
	while Time.get_ticks_msec() < stop and not g.dead:
		i += 1
		var bank: float = atan2(b.basis.x.y, b.basis.y.y)
		var up := clampf((260.0 - b.position.y) * 0.02 - b.vel.y * 0.08, -0.5, 0.5)
		await move(Vector3(up, 0, clampf((0.35 * sin(i * 0.006) - bank) * 2.0, -0.6, 0.6)), 0.7)
		rough += absf(b.vel.y - was.y)
		was = b.vel
	check(not g.dead and b.position.y > 120.0, "forty seconds by hand in the storm")
	note("largest prediction correction %.3f m, bumps %.2f m/s a second" % [g.net.corr_max, rough / 40.0])
	check(g.net.corr_max < 0.01, "the guest's own machine flies the same gusts as the host")
	check(rough > 5.0, "which are real ones")
	await until(func(): return r.rows.size() == 2, 30.0)
	while not g.dead and Time.get_ticks_msec() < stop + 60000:
		await move(Vector3(-0.6, 0, 0), 1.0)
	check(g.dead and g.over_text.text.contains("aboard"), "the pilot hears how it ended")
	check(await until(func(): return not g.dead and b.parked and b._t == 0.0, 10.0), "and starts again")


func _initialize() -> void:
	await process_frame
	g = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(g)
	b = g.bomber
	r = g.radio
	g.net.lag_ms = 100
	g.inputs.real_mouse = false
	g.sticks.names[7] = "Check flight stick"
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		await host()
		for role in guests:
			var pid: int = guests[role][0]
			if not await until(func(): return not OS.is_process_running(pid), 15.0):
				OS.kill(pid)
				check(false, role + " timed out")
			var notes := FileAccess.get_file_as_string(guests[role][1])
			print(notes.strip_edges())
			check(OS.get_process_exit_code(pid) == 0 and notes.contains(role + " failures=0"), role + "'s report")
		print("MISSION CREW failures=", failures)
	else:
		report = FileAccess.open(args[1], FileAccess.WRITE)
		g.my_name = args[0]
		g._on_join()
		if not await until(func(): return g.started and g.net.est >= 0, 15.0):
			check(false, "join")
		elif args[0] == "operator":
			await operator()
		else:
			await pilot()
		g.net.leave()
		report.store_line("%s failures=%d" % [args[0], failures])
		report.close()
	quit(1 if failures else 0)
