extends SceneTree
## Flies the real game from Sable: take-off, landings in calm air and a crosswind, an engine
## failure, and a cold start with a taxi to the runway. The scripted pilot moves a joystick and
## presses keys. Run it with --fixed-fps 60. Leave out --headless and it saves pictures too.
const MPH := 0.44704
const FT := 0.3048
var g
var b
var F
var failures := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		printerr("FAIL: ", what)
		failures += 1


func shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for i in 3:
		await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots"))
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://_shots/field_%s.png" % name))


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


## stick: pull, left rudder, left bank. lever: 0 to 1.
func move(stick: Vector3, lever: float, brake := false) -> void:
	axis(0, bend(-stick.z))
	axis(1, bend(stick.x))
	axis(2, bend(-stick.y))
	axis(3, 1.0 - 2.0 * lever)
	press(KEY_SPACE, brake)
	await physics_frame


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
	check(not g.started and g.intro.visible, "F10 twice goes back to the title")
	g.choose(id)
	for v in 4:
		axis(v, 0.0 if v < 3 else 1.0)
	g.start_game()
	g.sticks.lever = -1.0
	await physics_frame


func _initialize() -> void:
	await process_frame
	g = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(g)
	F = g.Field
	b = g.bomber
	for i in 90:
		await process_frame
	check(g.chosen == "runway", "the title offers the runway first")
	ground()
	pads()
	await shot("title")
	await take_off()
	await land("final")
	await land("crosswind")
	await engine_out()
	await cold()
	print("AIRFIELD failures=", failures)
	quit(1 if failures else 0)


func ground() -> void:
	var wet := 0
	for x in range(-1120, 1121, 20):
		for y in range(-400, 401, 20):
			if g.field.height(F.world(Vector2(x, y))) < 0.71:
				wet += 1
	print("AIRFIELD points of the field below the shoreline: ", wet)
	check(wet == 0, "the whole field stands on Sable")
	for p in [Vector2.ZERO, Vector2(900, 0), Vector2(-903, 90), Vector2(0, 170), Vector2(100, 250)]:
		check(g.field.surface(F.world(p)) == b.RUNWAY, "paved at %s" % p)
	check(g.field.surface(F.world(Vector2(0, 60))) == b.GRASS and g.field.surface(Vector2.ZERO) == b.WATER, "grass beside it, sea at D.P.")
	check(g.field.surface(F.world(Vector2(40, 372))) == g.field.WALL, "hangars are solid")
	for h in g.field.BUILDINGS:
		check(not F.APRON.grow(-2).intersects(Rect2(h[0] - h[2], h[1] - h[3], h[2] * 2, h[3] * 2)), "no building on the apron")


func pads() -> void:
	var s = g.Sticks.new()
	s.pads[3] = true
	var ev := InputEventJoypadButton.new()
	ev.device = 3
	ev.button_index = JOY_BUTTON_X
	ev.pressed = true
	check(s.event(ev, "pilot") == KEY_G and s.event(ev, "walk") == KEY_NONE, "a gamepad button works the gear, from the pilot's seat only")
	var m := InputEventJoypadMotion.new()
	m.device = 3
	m.axis = JOY_AXIS_LEFT_Y
	m.axis_value = 1.0
	s.event(m, "pilot")
	check(is_equal_approx(s.value("pitch"), 1.0) and s.power(0.5) == 0.0, "stick back is nose up, and the throttle stays put")
	m.axis_value = 0.1
	s.event(m, "pilot")
	check(s.value("pitch") == 0.0, "dead zone")
	s = g.Sticks.new()   # assigning a lever that rests at one end
	m.device = 4
	m.axis = 5
	m.axis_value = 0.95
	s.event(m, "pilot")
	s.learn("throttle")
	m.axis_value = -0.9
	s.event(m, "pilot")
	check(s.bound.throttle[2] == 5 and s.bound.throttle[3] == -1.0 and s.learning == "", "learn a throttle by moving it")
	m.axis_value = -1.0
	s.event(m, "pilot")
	check(s.lever == 1.0 and s.power(0.2) == 1.0, "and the engines follow it")


func take_off() -> void:
	await start("runway")
	check(b.down and b.parked and g.view == "cockpit" and absf(place().x + 854) < 1, "lined up with the parking brake on")
	check(g.nav.ground and is_equal_approx(g.combat.spawn_t, 60.0), "no 0800 fix, and fighters wait")
	await shot("lined_up")
	g.view = "chase"
	await shot("chase_ground")
	g.view = "cockpit"
	key(KEY_H)
	key(KEY_BRACKETRIGHT)
	for i in 60 * 5:
		await move(fly(0.1, b.basis.get_euler().y), 0.0)
	check(not b.parked and b.flaps > 0.2 and b._gs < 0.5, "brake off, quarter flap")
	var from := place()
	var up := 0.0
	var raised := false
	var line := -deg_to_rad(F.HEADING)
	for i in 60 * 90:
		var p := place()
		if up == 0.0 and not b.down:
			up = p.x - from.x
			await shot("airborne")
		if b.clearance() > 15.0 and not raised:
			raised = true
			key(KEY_G)
		var steer := line + clampf(p.y * 0.006, -0.06, 0.06)
		await move(fly(aim(0.05) if not b.down else 0.1 if b.speed > 42.0 else 0.02, steer), 1.0)
		if b.clearance() > 100.0:
			break
	print("AIRFIELD take-off run %d ft, %s" % [roundi(up / FT), g.msg_text])
	check(up > 0.0 and up / FT < 2500 and b.gear_up and g.msg_text.begins_with("Airborne"), "off the runway and climbing away")
	check(absf(place().y) < 60.0, "along the centreline")
	g._quit_t = 0.0


func land(id: String) -> void:
	await start(id)
	check(not b.down and b.gear_up and absf(place().y) < 5, id + ": starts on the extended centreline")
	var line := -deg_to_rad(F.HEADING)
	var cross: float = b.wind.dot(Vector2(-F.ahead().y, F.ahead().x))
	var lever := 0.5
	var pictured := false
	var ready := false
	var warned := false
	for i in 60 * 200:
		var p := place()
		var h: float = b.clearance()
		var out: float = -p.x - F.LENGTH / 2 + 250.0
		warned = warned or g.msg_text.contains("wheels are up")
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
			if h < 7.0:   # straighten with rudder and hold it there with bank
				var bank: float = atan2(b.basis.x.y, b.basis.y.y)
				var lean := clampf(crab * 0.5 + p.y * 0.004 + b.vel.dot(b.basis.x) * 0.03, -0.16, 0.16)
				stick.y = clampf(wrapf(line - b.basis.get_euler().y, -PI, PI) * 9.0, -1, 1)
				stick.z = clampf((lean - bank) * 3.0, -1, 1)
		if h < 60.0 and not pictured:
			pictured = true
			await shot(id + "_final")
		if b.down and b._gs > 30 and b._gs < 30.2:
			await shot(id + "_roll")
		await move(stick, lever, b.down and b.speed < 75 * MPH and i % 10 < 8)
		if b.down and b._gs < 0.3 or g.dead:
			break
	for i in 10:
		await move(Vector3.ZERO, 0.0)
	await shot(id + "_report")
	print("AIRFIELD %s: %s" % [id, " | ".join(g.report).replace("\t", " ")])
	check(not g.dead and b.down and b.harm == 0, id + ": a clean landing")
	check(g.report.size() >= 3 and g.report_t > 0.0 and absf(place().y) < F.WIDTH / 2 and absf(place().x) < F.LENGTH / 2, id + ": stopped on the runway, with a report")
	check(not warned, id + ": tower saw the wheels down")
	key(KEY_ENTER)
	await physics_frame
	await physics_frame
	check(not b.down and b.position.y > 300 and g.report_t <= 0.0, id + ": Enter flies it again")

var _was := 0.0


func engine_out() -> void:
	await start("engine")
	check(g.landing._fail_at > 60 * MPH and g.landing._fail_at < 120 * MPH, "an engine is due to fail")
	g.landing._fail_at = 85 * MPH   # later than about 100 mph it flies instead
	key(KEY_H)
	var line := -deg_to_rad(F.HEADING)
	var out := false
	for i in 60 * 100:
		var p := place()
		out = b.engines_alive() < 4
		await move(fly(0.125 if out else 0.02, line + clampf(p.y * 0.006, -0.06, 0.06)), 0.0 if out else 1.0, out and i % 10 < 8)
		if out and b._gs < 0.3 or not b.down:
			break
	print("AIRFIELD engine failure: stopped %d ft from the end, %s" % [roundi((F.LENGTH / 2 - place().x) / FT), g.msg_text])
	check(out and b.down and place().x < F.LENGTH / 2 and absf(place().y) < 23 and b.harm == 0, "an engine stops, and there is room to stop too")


func cold() -> void:
	await start("cold")
	check(b.engines_alive() == 0 and b.parked and g.field.surface(b.origin) == b.RUNWAY, "cold on the apron")
	for n in 4:
		key(KEY_1 + n)
		for i in 600:
			await physics_frame
		key(KEY_1 + n)
		await physics_frame
		await physics_frame
	check(b.engines_alive() == 4, "four engines started with 1 to 4")
	await shot("apron")
	key(KEY_H)
	key(KEY_L)
	# Along the taxiway, across the end, and round on to the runway.
	var strayed := 0
	for goal in [Vector2(-170, 176), Vector2(-300, 170), Vector2(-865, 168), Vector2(-896, 140), Vector2(-896, 45), Vector2(-870, 10), Vector2(-790, 0)]:
		for i in 60 * 120:
			var p := place()
			if p.distance_to(goal) < 14.0:
				break
			var d: Vector2 = F.world(goal) - F.world(p)
			var off := wrapf(atan2(-d.x, -d.y) - b.basis.get_euler().y, -PI, PI)
			var sharp := absf(off) > 0.12
			if g.field.surface(F.world(p)) != b.RUNWAY:
				strayed += 1
			await move(Vector3(0.5, clampf(off * 4.0 - b._swing * 3.0, -1, 1), 0), 0.24 if b._gs < (3.5 if sharp else 7.0) else 0.0, sharp and b._gs > 1.2 or b._gs > 9.0)
	print("AIRFIELD taxied to %s, heading %03d, %.1f s off the paving" % [place(), g.heading(), strayed / 60.0])
	check(place().distance_to(Vector2(-790, 0)) < 20 and strayed < 60, "taxied from the apron to the runway")
	await shot("taxied")
