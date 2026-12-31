extends SceneTree
## Exercise the cockpit, station controls and optical sight with actual input events.
## Omit --headless for pictures from the pilot's and bombardier's cameras.
var g
var failures := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		printerr("FAIL: ", what)
		failures += 1


func _initialize() -> void:
	await process_frame
	g = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(g)
	g.choose("cruise")
	g.start_game()
	g.process_mode = Node.PROCESS_MODE_DISABLED
	var b = g.bomber
	b.reset()
	g._key(KEY_V)
	g.zoom = true
	await settle()
	if not b.parts.has("switches"):
		printerr("FAIL: pedestal switches missing")
		quit(1)
		return
	g.net._on_control(42, "gear")
	check(b.gear_up, "passenger cannot change gear")
	for action in ["gear", "flaps_down", "trim_up", "autopilot"]:
		click(action)
	check(not b.gear_up and b.flap_target == 0.25 and b.trim > 0 and b.autopilot, "switch events reach host")
	for i in 620:
		b.step(1.0 / 60, Vector4.ZERO, true, false, false)
	await settle()
	check(b.gear == 0 and b.flaps == 0.25, "visible gear and flap travel")
	var moved := 0
	for c in b.parts.surfaces:
		if c.node.name.begins_with("Ctl_flap_"):
			var centre: Vector3 = c.node.get_aabb().get_center()
			var drop: Vector3 = c.local * centre - c.node.transform * centre
			check(drop.y > 0.035, "flap must move down: " + str(drop))
			moved += 1
	check(moved == 2, "two moving flaps")
	check(is_equal_approx(b.parts.instruments.get_shader_parameter("flaps"), 0.25), "flap needle")
	await shot("switches")
	for action in ["flaps_up", "gear", "trim_down", "autopilot"]:
		click(action)
	check(b.gear_up and b.flap_target == 0 and is_zero_approx(b.trim) and not b.autopilot, "reverse switch actions")
	var lever = b.parts.controls.Throttle
	var bar = lever.rest.origin + Vector3(0.06, 0.154, 0.153)
	var at = lever.node.get_global_transform_interpolated() * lever.rest.affine_inverse() * bar
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.position = g.cam.unproject_position(at)
	mouse.pressed = true
	g._unhandled_input(mouse)
	var drag := InputEventMouseMotion.new()
	drag.relative = Vector2(0, -60)
	g._unhandled_input(drag)
	check(root.get_visible_rect().has_point(mouse.position) and g.local_pilot_input().w > 0, "drag throttle at " + str(mouse.position))
	mouse.pressed = false
	g._unhandled_input(mouse)
	check(g.local_pilot_input().w == 0.0, "release throttle")
	g._key(KEY_X)
	g.net.drain()
	g._key(KEY_G)
	g.net.drain()
	check(b.gear_up, "controls disabled out of seat")
	g._place_at(g.STATIONS[1].exit, 0)
	g.take_station(1)
	g.net.drain()
	g._key(KEY_N)
	check(g.mode == "gun" and g.cur == 1 and g.get("optics") == true, "Norden view from nose")
	if g.get("optics") == true:
		await run_sight()
		run_steered()
	print("SIM failures=", failures)
	quit(1 if failures else 0)


func run_sight() -> void:
	var b = g.bomber
	b.reset()
	var net = g.net
	var sight = g.norden
	var before = g.combat.bombs_left
	g.firing = true
	g._guns(net.TICK)
	check(not g.st_fire[1], "no chin gun in optics")
	var old = g.aim_yaw
	g.look(Vector2(30, 0))
	check(g.aim_yaw == old and sight.drift > 0.0, "independent drift adjustment")
	g.look(Vector2(-30, 0))
	await settle()
	g._key(KEY_SPACE)
	net.drain()
	check(sight.tracking() and not sight.armed, "acquire without releasing")
	net._on_arm(42)
	check(not sight.armed, "cannot arm from another seat")
	g._key(KEY_A)
	net.drain()
	check(sight.armed, "explicit arming")
	g._key(KEY_N)
	net.drain()
	check(not sight.tracking() and not sight.armed, "returning to gun cancels")
	g._key(KEY_N)
	await settle()
	g._key(KEY_SPACE)
	net.drain()
	g._key(KEY_A)
	net.drain()
	var p = sight.point(g)
	b.position.z -= 2100.0
	g._shift_origin()
	check(absf(p.z - sight.point(g).z - g.oz) < 0.01, "mark survives origin shift")
	b.position.z += 2100.0
	for i in 1200:
		b.step(net.TICK, Vector4.ZERO, false, false, false)
		sight.tick(g)
		net.drain()
		if i == 60:
			await settle()
			await shot("norden")
		if not g.combat.bombs.is_empty():
			break
	check(g.combat.bombs_left == before - 1 and not sight.armed, "one automatic release")
	g._key(KEY_B)
	net.drain()
	check(g.combat.bombs_left == before - 1, "bomb rack cooldown")
	var miss = splash().distance_to(sight.point(g))
	print("SIM splash distance=", miss)
	check(miss < 6.0, "sight and simulated splash agree")
	g._key(KEY_X)
	net.drain()
	check(not g.optics and not sight.tracking(), "walking releases the sight")


## Alone in the aircraft, with the pilot's seat empty, the sight has to do the steering.
func run_steered() -> void:
	var b = g.bomber
	var net = g.net
	var sight = g.norden
	b.reset()
	g._place_at(g.STATIONS[1].exit, 0)
	g.take_station(1)
	net.drain()
	g._key(KEY_N)
	net.drain()
	var before = g.combat.bombs_left
	net.request_mark(PackedFloat64Array([g.ox + b.position.x + 350.0, g.oz + b.position.z - 4800.0]))
	net.drain()
	check(sight.cross_track > 300.0, "target starts well right of track")
	g._key(KEY_A)
	net.drain()
	check(sight.armed, "armed for the offset run")
	for i in 3600:
		b.step(net.TICK, Vector4.ZERO, false, false, false)
		sight.tick(g)
		net.drain()
		if not sight.armed:
			break
	print("SIM steered run ends ", snappedf(sight.cross_track, 0.1), " m off track, released=", sight.released)
	check(g.combat.bombs_left == before - 1, "sight steers onto an offset target")
	if g.combat.bombs.is_empty():
		return
	var miss = splash().distance_to(sight.point(g))
	print("SIM steered splash distance=", miss)
	check(miss < 45.0, "steered bomb lands near the mark")


func splash() -> Vector3:
	var hit := Vector3.INF
	for frame in 3000:
		if g.combat.bombs.is_empty():
			break
		hit = g.combat.bombs[0].node.position
		g.combat.update_bombs(g.net.TICK)
	return Vector3(hit.x, 0.0, hit.z)


func click(action: String) -> void:
	var handle = g.bomber.parts.switches[action].node
	var p: Vector2 = g.cam.unproject_position(handle.get_global_transform_interpolated() * handle.get_aabb().get_center())
	check(root.get_visible_rect().has_point(p), action + " in view at " + str(p))
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = p
	event.pressed = true
	g._unhandled_input(event)
	check(not g.dragging, "picked " + action + " not free look")
	event.pressed = false
	g._unhandled_input(event)
	g.net.drain()


func settle() -> void:
	g.bomber.animate(0.0)
	g.bomber.reset_physics_interpolation()
	await physics_frame
	await physics_frame
	await process_frame
	g._camera(1.0)
	g._world()


func shot(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	g.hud.queue_redraw()
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots"))
	check(root.get_texture().get_image().save_png("res://_shots/sim_" + label + ".png") == OK, "screenshot")
