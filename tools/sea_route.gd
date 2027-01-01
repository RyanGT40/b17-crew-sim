extends SceneTree
## The sea and the coast as a crew meets them, flown with the real flight model, for pictures and
## the GPU's time in motion. First the navigation exercise in still air: north to the turn beside
## Gate Island, where the navigator looks out of the port window, then 019° to Fish Hook. Then the
## storm mission at 500 ft, running up wind along the dinghy's dye to the dinghy. Pictures go to
## _shots/sea_route/, or to a folder given after --. Needs a display; run with --disable-vsync.
var game
var folder := "res://_shots/sea_route"
var failures := 0
var pictures := 0
var samples := PackedFloat64Array()


func _initialize() -> void:
	await process_frame
	if DisplayServer.get_name() == "headless":
		printerr("Sea route needs a display")
		quit(1)
		return
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--"):
			folder = arg
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	game = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(game)
	for i in 100:
		await process_frame
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	game.choose("nav")
	game.start_game()
	game.hud.hide()
	game.set_process(false)
	game.set_physics_process(false)
	await islands()
	var fine := timing("fine")
	game._return_to_title()
	game.choose("storm")
	game.start_game()
	game.hud.hide()
	await dinghy()
	var storm := timing("storm")
	print("SEA ROUTE %s %s: still air median %.3f p95 %.3f ms, storm median %.3f p95 %.3f ms" % [RenderingServer.get_video_adapter_name(), root.size, fine[0], fine[1], storm[0], storm[1]])
	print("SEA ROUTE ", "ok" if failures == 0 else "failed", " pictures=", pictures)
	quit(int(failures > 0))


## Ten samples a second of flight, six ticks each. The views stop the clock for their pictures.
func islands() -> void:
	await view("01_departure", "chase", -2.6, 0.22)
	for i in 800:
		await fly()
		match i:
			560:
				await view("02_gate_ahead", "cockpit")
				await view("03_gate_chase", "chase", -2.2, 0.3)
			760: await view("04_gate_window", "window")
	var here: Vector2 = game.here()
	print("SEA ROUTE turn at %s, %.0f m from the planned one" % [here.round(), here.distance_to(Vector2(0, -8400))])
	check(here.distance_to(Vector2(0, -8400)) < 400.0, "the first leg didn't reach Gate Island")
	var b = game.bomber
	pose(here, b.position.y, 19.0, 0.0, b._t)
	samples.append(-1.0)    # a jump in the flight: not a frame
	for i in 490:
		await fly()
		match i:
			300: await view("05_hook_ahead", "cockpit")
			460: await view("06_hook_chase", "chase", 2.3, 0.28)
	here = game.here()
	print("SEA ROUTE end of the second leg at %s, %.0f m from the planned one" % [here.round(), here.distance_to(Vector2(1700, -13300))])


## The dye lies down wind of the dinghy, so come up wind along it.
func dinghy() -> void:
	var t := 700.0
	var at: Vector2 = game.flight()["dinghy"]
	var air: Vector3 = game.weather.steady(at, 0.0, t)
	var down := Vector2(air.x, air.z).normalized()
	var heading := rad_to_deg(atan2(-down.x, down.y))    # the bearing the wind comes from
	pose(at + down * 3200.0, 152.0, fposmod(heading, 360.0), 0.0, t)
	game.bomber.autopilot = true
	game.bomber.ap_alt = 152.0
	game.set_process(false)
	game.set_physics_process(false)
	samples.append(-1.0)
	var nearest := INF
	# 3,200 m at 235 mph takes 30 s.
	for i in 340:
		await fly()
		nearest = minf(nearest, game.here().distance_to(at))
		match i:
			0: await view("07_storm_3200", "cockpit")
			150: await view("08_storm_1600", "cockpit")
			225: await view("09_storm_800", "cockpit")
			290: await view("10_storm_chase", "chase", 2.6, 0.45)
	print("SEA ROUTE closest to the dinghy: %.0f m" % nearest)
	check(nearest < 400.0, "the run-in didn't pass the dinghy")
	check(not game.dead, "lost the aircraft in the storm")


func fly() -> void:
	for tick in 6:
		game._physics_process(1.0 / 60.0)
	game.bomber.reset_physics_interpolation()
	game._camera(0.1)
	game._world(0.1)
	await process_frame
	samples.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))


## Median and 95th percentile of the samples since the last call, leaving out the first 40 of
## each stretch of flight while the sky's reflections settle.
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
	check(kept.size() > 100 and kept[0] > 0.0, "no GPU timings for the " + what + " flight")
	if kept.is_empty():
		return [0.0, 0.0]
	return [kept[kept.size() / 2], kept[ceili(kept.size() * 0.95) - 1]]


func view(label: String, at: String, yaw := 0.0, pitch := 0.12) -> void:
	game.bomber.reset_physics_interpolation()
	for i in 3:
		await physics_frame
	await process_frame
	if at == "window":
		game.mode = "nav"
		game.nav_window = true
		game.cl_pitch = -0.36
		game.cl_yaw = 1.15
	else:
		game.mode = "pilot"
		game.nav_window = false
		game.view = at
		game.orb_yaw = yaw
		game.orb_pitch = pitch
	game._camera(1.0)
	game._world(1.6)
	for i in 4:
		await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	if picture.save_png(ProjectSettings.globalize_path(folder.path_join(label + ".png"))) != OK:
		failures += 1
	pictures += 1
	game.mode = "pilot"
	game.nav_window = false
	game.view = "cockpit"


func pose(at: Vector2, altitude: float, heading: float, bank: float, seconds: float) -> void:
	game.ox = at.x
	game.oz = at.y
	var b = game.bomber
	b.reset()    # in cruise: 235 mph, clean and trimmed
	b.position = Vector3(0, altitude, 0)
	b.basis = Basis(Vector3.UP, -deg_to_rad(heading)) * Basis(Vector3.BACK, -deg_to_rad(bank))
	b.vel = b.flight_velocity(b.basis, b.speed)
	b._t = seconds
	game._move_origin()
	b.meet_air()
	b.animate(0.0)


func check(ok: bool, what: String) -> void:
	if not ok:
		print("SEA ROUTE PROBLEM: ", what)
		failures += 1
