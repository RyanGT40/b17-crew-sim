extends SceneTree
## Two repeatable looks at the weather. First fly straight ahead using the actual flight model.
## Then use fixed poses to compare the same lighting on a bank, from two seats and on final.
## The poses aren't a scripted landing. Run with --disable-vsync and a display.
var game
var folder := "res://_shots/clouds"
var failures := 0
var pictures := 0


func _initialize() -> void:
	await process_frame
	if DisplayServer.get_name() == "headless":
		printerr("Cloud route needs a display")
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
	await shot("00_title")
	game.choose("banks")
	game.start_game()
	game.hud.hide()
	game.set_process(false)
	game.set_physics_process(false)
	await cross_bank()
	game._return_to_title()
	game.choose("runway")
	game.start_game()
	game.hud.hide()
	await view("10_sable", "cockpit")
	pose(Vector2(2800, -650), 310, 318, 5, 68)
	await view("11_climb", "chase", 0.86, 0.07)
	pose(Vector2(-268, -8469), 1520, 50, 27, 268)
	await view("12_gate", "cockpit")
	await view("13_turn", "chase", -0.92, 0.15)
	pose(Vector2(1130, -5730), 1400, 168, -12, 319)
	await view("14_gap", "cockpit")
	await view("15_waist", "waist")
	await view("16_return", "chase", 0.27, 0.23)
	for id in ["runway", "foul"]:
		game._return_to_title()
		game.choose(id)
		game.start_game()
		game.hud.hide()
		pose(Vector2(6639, 2743), 86, 307, 0, 700)
		await view("17_" + id, "cockpit")
	print("ROUTE ", "ok" if failures == 0 else "failed", " pictures=", pictures)
	quit(int(failures > 0))


func shot(label: String) -> void:
	for i in 4:
		await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	if label == "11_climb":
		# At this pitch the bottom of the view is open sea on both sides.
		for x in [0.25, 0.75]:
			var sea := picture.get_pixel(int(x * picture.get_width()), int(0.88 * picture.get_height()))
			if sea.get_luminance() < 0.1:
				print("ROUTE PROBLEM: missing sea ", sea)
				failures += 1
	if picture.save_png(folder.path_join(label + ".png")) != OK:
		failures += 1
	pictures += 1


func settle() -> void:
	game.bomber.reset_physics_interpolation()
	for i in 3:
		await physics_frame
	await process_frame


func view(label: String, at: String, yaw := 0.0, pitch := 0.12) -> void:
	await settle()
	game.mode = "walk" if at == "waist" else "pilot"
	if at == "waist":
		game._place_at(Vector2(0, 2.68), PI / 2)
		game.crew.eye = 0.45
	game.view = "chase" if at == "chase" else "cockpit"
	game.orb_yaw = yaw
	game.orb_pitch = pitch
	game._camera(1.0)
	game._world(1.6)   # refresh the sky after a jump in mission time
	await shot(label)


func pose(at: Vector2, altitude: float, heading: float, bank: float, seconds: float) -> void:
	game.ox = at.x
	game.oz = at.y
	var b = game.bomber
	b.reset()
	b.position = Vector3(0, altitude, 0)
	b.basis = Basis(Vector3.UP, -deg_to_rad(heading)) * Basis(Vector3.BACK, -deg_to_rad(bank))
	b._t = seconds
	game._move_origin()
	b.meet_air()
	b.animate(0.0)


func cross_bank() -> void:
	# Six physics ticks per sample, no warping through the edge. Step every pose's camera
	# too, except for the brief stops for pictures. Times here aren't real-time FPS.
	var entered := -1.0
	var emerged := -1.0
	var samples := PackedFloat64Array()
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	await view("01_outbound", "chase", -0.65, 0.10)
	game.orb_yaw = 0.0
	for i in 650:
		for tick in 6:
			game._physics_process(1.0 / 60.0)
		game.bomber.reset_physics_interpolation()
		game._camera(0.1)
		game._world(0.1)
		var b = game.bomber
		var cover: float = game.weather.inside(game.here(), b.position.y, b._t)
		if entered < 0 and cover > 0.95:
			entered = b._t
		if entered >= 0 and emerged < 0 and cover < 0.01:
			emerged = b._t
		match i:
			150: await view("02_ahead", "cockpit")
			242: await view("03_towards", "chase", 0.49, 0.18)
			300: await view("04_at_edge", "cockpit")
			385:
				await view("05_inside", "cockpit")
				await view("06_inside_chase", "chase", 0.8, 0.18)
			470: await view("07_emerging", "cockpit")
			570: await view("08_clear", "chase", 1.83, 0.18)
			640: await view("09_north", "cockpit")
		await process_frame
		if i >= 40:
			samples.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
	samples.sort()
	print("ROUTE %s %s: in %.1f s, out %.1f s. Moving GPU median %.3f p95 %.3f ms" % [RenderingServer.get_video_adapter_name(), root.size, entered, emerged, samples[samples.size() / 2], samples[ceili(samples.size() * 0.95) - 1]])
	if entered < 0 or emerged < entered or game.dead or samples[0] <= 0:
		failures += 1
