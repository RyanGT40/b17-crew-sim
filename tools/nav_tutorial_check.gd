extends SceneTree
## Fly the solo lesson from the title button. Omit --headless for the instructor views.
var g
var failures := 0
const GATE := Vector2(0, -8400)
const HOOK := Vector2(1700, -13300)


func check(ok: bool, what: String) -> void:
	if not ok:
		printerr("FAIL: ", what)
		failures += 1


func key(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.pressed = down
		root.push_input(e, true)


func move(p: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = p
	root.push_input(motion, true)


func mouse(p: Vector2, button: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.position = p
	e.pressed = down
	root.push_input(e, true)


func click(p: Vector2) -> void:
	move(p)
	mouse(p, MOUSE_BUTTON_LEFT, true)
	mouse(p, MOUSE_BUTTON_LEFT, false)


func hold(k: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.pressed = pressed
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func walk_to(station: int, direction: Key) -> void:
	key(KEY_X)
	await physics_frame
	check(g.mode == "walk", "leave the seat on foot")
	hold(direction, true)
	for i in 180:
		await physics_frame
		if g.near == station:
			break
	hold(direction, false)
	check(g.near == station, "walk through the crawlway to " + g.STATIONS[station].name)
	key(KEY_E)
	await physics_frame
	await physics_frame
	check(g.cur == station and g.owners[station] == g.net.me(), "take the station with E")


func plot(a: Vector2, b: Vector2) -> void:
	click(g.desk.chart.to_screen(a))
	click(g.desk.chart.to_screen(b))
	await physics_frame
	await physics_frame


func outward() -> void:
	await walk_to(g.NAV, KEY_S)
	if failures:
		return
	var lesson = g.lesson
	check(g.desk.visible and lesson.step() == lesson.Step.OUTWARD, "arrive at the pencil lesson")
	var tabs = g.desk.get_global_transform_with_canvas() * g.desk._tab(0)
	check(tabs.end.y < lesson.size.y - lesson.HEIGHT, "all tools clear the instruction strip")
	await shot("departure")
	await plot(GATE, Vector2.ZERO)
	key(KEY_C)
	await physics_frame
	check(lesson.step() == lesson.Step.OUTWARD and g.nav.rows.size() == 1, "a reversed leg stays on the page but does not pass")
	key(KEY_E)
	click(g.desk.get_global_transform_with_canvas() * (g.desk.LOG.position + Vector2(30, 10)))
	await physics_frame
	await physics_frame
	key(KEY_P)
	click(g.desk.chart.to_screen(Vector2.ZERO))
	await shot("gate")
	click(g.desk.chart.to_screen(GATE))
	await physics_frame
	await physics_frame
	check(lesson.step() == lesson.Step.CALL_OUT and g.nav.order == 0, "plotting a leg does not call it")
	await shot("call")
	key(KEY_C)
	await physics_frame
	await physics_frame
	check(lesson.step() == lesson.Step.LOOK and g.nav_time() == 0, "accepted call prompts a look out to port")


func landfall() -> void:
	var lesson = g.lesson
	var chart = g.desk.chart
	var gate: Vector2 = chart.to_screen(GATE)
	var before: Vector2 = chart.centre
	mouse(gate, MOUSE_BUTTON_RIGHT, true)
	key(KEY_V)
	mouse(gate, MOUSE_BUTTON_RIGHT, false)
	key(KEY_SPACE)
	for i in 75:
		await physics_frame
	key(KEY_V)
	move(gate + Vector2(60, 10))
	check(chart.centre == before, "a pan released at the window cannot drag the chart")
	var time: int = g.nav_time()
	for i in 15:
		await physics_frame
	check(time > 0 and time < 60 and time == g.nav_time(), "putting the chart back in view suspends the run")
	key(KEY_V)
	for i in 600:
		await physics_frame
	var north: float = -g.oz - g.bomber.position.z
	print("NAV TUTORIAL landfall ", g.nav.clock(g.nav_time()), ", north ", snappedf(north, 0.1), " m")
	check(g.nav_time() == 60 and absf(north - 6300) < 30 and g.oz < -2000, "fly to one minute across origin shifts, then hold")
	if failures:
		return
	check(lesson.step() == lesson.Step.SIGHT, "early watch mark does not count")
	await shot("coast")
	key(KEY_SPACE)
	await physics_frame
	await physics_frame
	key(KEY_V)
	check(g.nav.hack == 60 and lesson.step() == lesson.Step.DR, "record the port sighting")
	key(KEY_R)
	click(chart.to_screen(Vector2(0, -3200)))
	await physics_frame
	await physics_frame
	check(lesson.step() == lesson.Step.DR, "one half-minute tick is too short")
	key(KEY_E)
	click(chart.to_screen(Vector2(0, -3200)))
	key(KEY_R)
	click(chart.to_screen(Vector2(0, -6300)))
	await physics_frame
	await physics_frame
	check(lesson.step() == lesson.Step.FIX, "use the second tick for the estimate")
	await shot("estimate")
	var fix := Vector2(-680, -5960)
	key(KEY_F)
	key(KEY_T)
	click(chart.to_screen(fix))
	await physics_frame
	await physics_frame
	check(lesson.step() == lesson.Step.TURN and g.nav.rows.back().b.distance_to(fix) < 1, "do not correct the navigator’s own visual fix")
	await shot("fix")


func turn() -> void:
	var lesson = g.lesson
	var d = g.desk
	var leg = g.nav.rows.front()
	var gate: Vector2 = leg.b
	# A line starting now would tell the pilot to turn before Gate.
	key(KEY_P)
	key(KEY_T)
	await plot(gate, HOOK)
	check(lesson.step() == lesson.Step.TURN and g.nav.rows.back().at != leg.eta, "require a timed join at Gate")
	key(KEY_E)
	click(d.get_global_transform_with_canvas() * (d.LOG.position + Vector2(24, 3 * 27 + 12)))
	await physics_frame
	await physics_frame
	key(KEY_D)
	await plot(gate, HOOK)
	check(d.locked and g.nav.rows.size() == 3 and lesson.step() == lesson.Step.TURN, "measuring does not write in the log")
	await shot("dividers")
	key(KEY_ENTER)
	await physics_frame
	await physics_frame
	var second = g.nav.rows.back()
	check(second.at == leg.eta and second.course == 19 and second.eta == 129, "join the second leg to the first ETA")
	check(lesson.step() > lesson.Step.TURN and g.nav.order == leg.id, "prompt for the second call after inking the leg")
	await shot("turn")
	var call_step: int = lesson.step()
	click(d.get_global_transform_with_canvas() * (d.LOG.position + Vector2(24, 12)))
	key(KEY_C)
	await physics_frame
	await physics_frame
	check(lesson.step() == call_step and lesson.destination() == g.NAV, "calling the wrong line does not move on")
	click(d.get_global_transform_with_canvas() * (d.LOG.position + Vector2(24, 3 * 27 + 12)))
	click(d.get_global_transform_with_canvas() * d.KEYS[KEY_C].get_center())
	await physics_frame
	await physics_frame
	check(g.nav.order == second.id and lesson.destination() == 0, "hand the accepted turn to the pilot")
	if failures:
		return
	await shot("handoff")
	await walk_to(0, KEY_W)
	if failures:
		return
	var readback: int = lesson.step()
	check(readback > call_step and not g.nav.roger, "let the pilot read the actual call")
	await shot("pilot")
	key(KEY_K)
	await physics_frame
	await physics_frame
	check(lesson.step() > readback and g.nav.roger and g.nav_time() == 60, "finish on a real readback")
	check(g.heading() == 0 and g.bomber.steer == 0.0, "acknowledging must not turn the aircraft")
	print("NAV TUTORIAL readback: ", g.nav.instruction(second, g.nav_time()), " roger=", g.nav.roger)
	await shot("complete")


func shot(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await physics_frame
	await physics_frame
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots"))
	check(root.get_texture().get_image().save_png("res://_shots/lesson_" + label + ".png") == OK, "save " + label)


func _initialize() -> void:
	await process_frame
	# The headless driver starts with a 64 x 64 window, too small for GUI picking.
	if DisplayServer.get_name() == "headless":
		root.content_scale_size = Vector2i(1280, 720)
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	g = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(g)
	for i in 6:
		await process_frame
	var button = g.intro.find_child("NavigatorTutorial", true, false)
	check(button is Button and button.is_visible_in_tree(), "solo navigator tutorial on the title screen")
	if button:
		await shot("title")
		click(button.get_global_rect().get_center())
		await physics_frame
		check(g.started and g.mode == "pilot" and g.lesson.is_visible_in_tree(), "start the lesson in the pilot seat")
		var start: Vector3 = g.bomber.position
		for i in 90:
			await physics_frame
		check(g.nav_time() == 0 and g.bomber.position == start and is_inf(g.combat.spawn_t), "hold at departure without fighters")
		await shot("cockpit")
		if not failures:
			await outward()
		if not failures:
			await landfall()
		if not failures:
			await turn()
		key(KEY_F10)
		check(not g.started and g.intro.visible and not g.lesson.visible, "return to the menu")
		g.choose("cruise")
		g.start_game()
		for i in 65:
			await physics_frame
		check(g.nav_time() > 0 and is_finite(g.combat.spawn_t), "ordinary solo flight is still live")
	print("NAV TUTORIAL failures=", failures)
	quit(1 if failures else 0)
