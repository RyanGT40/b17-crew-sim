extends SceneTree
## Exercise the desk through the game's input path. Omit --headless for pictures.
var g
var failures := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		printerr("FAIL: ", what)
		failures += 1


func key(k: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.pressed = true
	g._unhandled_input(e)
	g.net.drain()


func _initialize() -> void:
	await process_frame
	g = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(g)
	# Even a long wait on the title screen mustn't move the departure fix.
	g.bomber.position.z = -3200
	g._shift_origin()
	g.net.tick = 7800
	g.practice.button_pressed = true
	g.start_game()
	# Keep the walking body in its physics space while stepping the game by hand.
	g.set_physics_process(false)
	g.set_process(false)
	check(g.NAV == 7 and g.STATIONS[g.NAV].name == "Navigator's table", "navigator missing from the nose")
	check(g.bomber.find_child("Nav_papers", true, false) != null, "chart and log need their own surface, not the painted atlas")
	if failures == 0:
		await station()
	print("NAV failures=", failures)
	quit(1 if failures else 0)


func station() -> void:
	key(KEY_X)
	g.net._on_req_station(g.net.me(), 7)
	check(g.mode == "walk", "desk out of reach from flight deck")
	g.owners[1] = 42
	g._place_at(g.STATIONS[7].exit, 0)
	g._walk(g.net.TICK)
	key(KEY_E)
	check(g.mode == "nav" and g.cur == 7 and g.owners[1] == 42, "independent of bombardier")
	g.net._on_aim(g.net.me(), 7, 0.0, 0.0, true, 0)
	key(KEY_B)
	key(KEY_N)
	g._guns(g.net.TICK)
	check(g.turrets_of(7).is_empty() and not g.st_fire[7] and not g.optics and g.combat.bombs_left == g.combat.BOMBS, "desk has no weapons")
	key(KEY_V)
	await shot("window")
	check(g.bomber.basis.x.dot(-g.cam.global_basis.z) < -0.45, "look out to port")
	key(KEY_V)
	await shot("table")
	orders()
	await plot()
	await fly_exercise()
	key(KEY_X)
	check(g.mode == "walk" and g.owners[7] == 0 and g.owners[1] == 42, "leave just the table")


func orders() -> void:
	var nav = g.nav
	var net = g.net
	check(g.nav_time() == 0 and g.oz == 0.0 and g.ox == 0.0, "departure fix and clock reset at start")
	check(is_inf(g.combat.spawn_t), "practice leaves the crew time to navigate")
	net.tick += 32 * 60
	net.request_nav("hack")
	net.request_nav("leg", Vector2.ZERO, Vector2(0,-8400), 235)
	net.drain()
	check(nav.rows.size() == 1 and nav.hack == 32, "pencil leg and watch mark")
	if nav.rows.is_empty():
		return
	var leg = nav.rows[0]
	check(leg.at == 0 and leg.course == 0 and leg.eta == 80, "north from departure at 235 mph")
	net.request_nav("leg", leg.b, Vector2(1700,-13300), 235, leg.id)
	net.drain()
	var second = nav.rows.back()
	print("NAV from Gate: %03d true, ETA %s" % [second.course, nav.clock(second.eta)])
	check(second.at == 80 and second.course == 19 and second.eta == 129, "two legs on a common clock")
	net.request_nav("call", Vector2.ZERO, Vector2.ZERO, second.id)
	net.drain()
	check(nav.order == second.id and not nav.roger and g.bomber.steer == 0, "an order, not a steering input")
	net.request_nav("ack", Vector2.ZERO, Vector2.ZERO, nav.call_id)
	net.drain()
	check(not nav.roger, "cannot acknowledge own order from the table")
	g.owners[0] = 43
	net._on_nav(43, nav.epoch, 1, "ack", Vector2.ZERO, Vector2.ZERO, nav.call_id, 0)
	check(nav.roger, "pilot readback")
	g.owners[0] = 0
	for shift in [Vector3(2800,0,-4500), Vector3(-2800,0,-3900)]:
		g.bomber.position += shift
		g._shift_origin()
	check(nav.rows[0].b == Vector2(g.ox,g.oz) and nav.hack == 32, "two origin shifts preserve plot")
	net.tick += 48 * 60
	check(g.nav_time() - nav.hack == 48 and nav.clock(g.nav_time()) == "08:01:20", "watch uses flight ticks")
	g.restart()
	check(nav.rows.is_empty() and nav.order == 0 and g.nav_time() == 0 and g.oz == 0, "clean sheet on restart")


func mouse(p: Vector2, button := MOUSE_BUTTON_LEFT, down := true) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.position = p
	ev.pressed = down
	g._unhandled_input(ev)
	g.net.drain()


func click(p: Vector2) -> void:
	mouse(p)
	mouse(p, MOUSE_BUTTON_LEFT, false)


func cursor(p: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = p
	g._unhandled_input(ev)


func plot() -> void:
	var chart = g.desk.chart
	var nav = g.nav
	var origin: Vector2 = chart.to_screen(Vector2.ZERO)
	var gate: Vector2 = chart.to_screen(Vector2(0, -8400))
	var hook: Vector2 = chart.to_screen(Vector2(1700, -13300))
	g.msg_t = 0.0
	check(root.get_visible_rect().has_point(origin) and hook.y < gate.y and gate.y < origin.y, "north-up training area")
	check(chart.paper.material.get_shader_parameter("islands") == g.ocean_mat.get_shader_parameter("islands"), "same island texture")
	check(chart.paper.material.get_shader_parameter("detail") == g.ocean_mat.get_shader_parameter("detail"), "same shore detail")
	key(KEY_D)
	click(origin)
	cursor(gate)
	click(gate)
	await shot("dividers")
	check(nav.rows.is_empty() and g.desk.measured(), "dividers don't ink the paper")
	key(KEY_ENTER)
	check(nav.rows.size() == 1, "pencil from measurement")
	if nav.rows.is_empty():
		return
	key(KEY_P)
	mouse(gate)
	cursor(hook)
	await shot("plotter")
	mouse(hook, MOUSE_BUTTON_LEFT, false)
	check(nav.rows.size() == 2 and nav.rows.back().eta == 129, "chained pencil leg")
	key(KEY_C)
	check(nav.find_row(nav.order).get("course") == 19, "call from selected log line")
	g.net.tick += 41 * 60
	key(KEY_R)
	click(chart.to_screen(Vector2(0, -4300)))
	key(KEY_V)
	key(KEY_SPACE)
	g.net.tick += 9 * 60
	g.bomber.speed = 90.0
	key(KEY_V)
	key(KEY_F)
	click(chart.to_screen(Vector2(-520, -4120)))
	check(nav.rows.size() == 4 and nav.rows.back().at == 41 and nav.hack == 41 and nav.rows.back().mph == 235, "fix uses the time and speed at the sighting, not nine seconds later")
	g.bomber.speed = 105.0
	check(nav.rows.back().a.distance_to(Vector2(-520,-4120)) < 1, "even an incorrect fix stays where the navigator puts it")
	key(KEY_P)
	await shot("log")
	mouse(gate, MOUSE_BUTTON_WHEEL_UP)
	check(chart.to_screen(Vector2(0,-8400)).distance_to(gate) < 1 and chart.to_screen(Vector2.ZERO).y > origin.y, "zoom under cursor")
	key(KEY_HOME)
	key(KEY_E)
	click(chart.to_screen(Vector2(-520, -4120)))
	check(nav.rows.size() == 3 and nav.rows.back().kind == "dr", "erase just the mistaken fix")
	key(KEY_V)
	click(origin)
	check(nav.rows.size() == 3 and not g.firing, "no ink or gun at window")
	g.look(Vector2(-565, 300))
	await shot("printed")
	key(KEY_V)
	key(KEY_X)
	g._place_at(Vector2(0, -6.78), 0)
	g.take_station(0)
	g.net.drain()
	check(g.mode == "pilot" and nav.order > 0, "solo pilot can bring the course back")
	g.msg_t = 0
	await shot("pilot")
	key(KEY_K)
	check(nav.roger, "readback via pilot controls")
	key(KEY_X)
	g._place_at(g.STATIONS[7].exit, 0)
	g.take_station(7)
	g.net.drain()
	check(nav.rows.size() == 3 and nav.roger, "readback and marks outlive the seat")
	key(KEY_P)
	click(g.desk.get_global_transform_with_canvas() * (g.desk.LOG.position + Vector2(20, 13)))
	key(KEY_C)
	check(nav.order == nav.rows[0].id and not nav.roger, "calling an earlier leg needs its own reply")
	key(KEY_MINUS)
	key(KEY_T)
	key(KEY_T)
	click(gate)
	click(hook)
	check(nav.rows.back().mph == 230 and nav.rows.back().at == 41, "start a new leg at the watch mark with a revised speed")
	key(KEY_E)
	click(g.desk.get_global_transform_with_canvas() * (g.desk.LOG.position + Vector2(20, 94)))
	check(nav.rows.size() == 3, "strike a line from the log")
	var old: int = nav.epoch
	g.net.request_nav("fix")
	g.net.drain()
	var serial: int = g.net._nav_seq
	g.net._on_nav(g.net.me(), old, serial, "fix", Vector2.ZERO, Vector2.ZERO, 0, 0)
	check(nav.rows.size() == 4, "identical requests apply once")
	g.net.request_nav("leg", Vector2.INF, Vector2.ZERO, -1)
	g.net.drain()
	check(nav.rows.size() == 4, "invalid points cannot enter the log")
	g.restart()
	g.net._on_nav(g.net.me(), old, serial + 2, "fix", Vector2.ZERO, Vector2.ZERO, 0, 0)
	check(nav.rows.is_empty(), "a late request cannot cross a mission boundary")


## Fly the two plotted legs in still air, including the time it takes to bank and roll out.
## This is test stick input, not an autopilot. Only the test can see the actual position.
func fly_exercise() -> void:
	var chart = g.desk.chart
	var gate := Vector2(0, -8400)
	var hook := Vector2(1700, -13300)
	for p in [Vector2.ZERO, gate, gate, hook]:
		click(chart.to_screen(p))
	if g.nav.rows.size() != 2:
		check(false, "two training legs on a new sheet")
		return
	var turn: int = g.nav.rows[1].at * 60
	var finish: int = g.nav.rows[1].eta * 60
	var shifts := 0
	g.msg_t = 0.0
	var b = g.bomber
	for i in finish:
		var stick := Vector4.ZERO
		if i >= turn and i < turn + 45:
			stick.z = -1.0
		if i >= turn + 570 and i < turn + 615:
			stick.z = 1.0
		b.step(g.net.TICK, stick, true, false, false)
		g.net.tick += 1
		var last: float = g.oz
		g._shift_origin()
		if g.oz != last:
			shifts += 1
		if i + 1 == turn or i + 1 == finish:
			var actual := Vector2(b.position.x + g.ox, b.position.z + g.oz)
			var miss := actual.distance_to(gate if i + 1 == turn else hook)
			print("NAV %s  heading %03d  miss %.1f m  shifts %d" % [g.nav.clock(g.nav_time()), g.heading(), miss, shifts])
			check(miss < (50.0 if i + 1 == turn else 300.0), "reach the island at the planned time")
		if i + 1 == 60 * 60:
			key(KEY_V)
			await shot("landfall")
			key(KEY_V)
	check(shifts >= 2 and g.nav.rows[1].b.distance_to(hook) < 1, "floating origin never moves the chart")
	check(g.nav_time() == 129 and abs(g.heading() - g.nav.rows[1].course) <= 1, "rolled out on the second course")
	# Two quick pencil strokes and a course call can fit inside a single tick.
	g.restart()
	for p in [Vector2.ZERO, gate, gate, hook]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.position = chart.to_screen(p)
		ev.pressed = true
		root.push_input(ev, true)
		ev.pressed = false
		root.push_input(ev, true)
	g._key(KEY_C)
	g.net.drain()
	check(g.nav.rows.size() == 2 and g.nav.rows[1].at == 80, "fast pencil joins the right leg")
	check(g.nav.find_row(g.nav.order).get("course") == 19, "fast readback calls the newest line")


func shot(label: String) -> void:
	g.bomber.reset_physics_interpolation()
	await physics_frame
	await physics_frame
	await process_frame
	g._camera(1.0)
	g._world()
	g.desk.refresh()
	if DisplayServer.get_name() == "headless":
		return
	g.hud.queue_redraw()
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots"))
	check(root.get_texture().get_image().save_png("res://_shots/nav_" + label + ".png") == OK, "save " + label)
