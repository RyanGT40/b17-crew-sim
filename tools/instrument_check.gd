extends SceneTree
## Run with -s res://tools/instrument_check.gd. With a display, also photograph the panel.

var failed := false


func check(ok: bool, what: String) -> void:
	if not ok:
		printerr("FAIL: " + what)
		failed = true


func _initialize() -> void:
	await process_frame
	var main = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(main)
	main.choose("cruise")
	main.start_game()
	main.process_mode = Node.PROCESS_MODE_DISABLED
	main.hud.hide()
	main.view = "cockpit"
	var b = main.bomber
	if not b.parts.has("instruments"):
		printerr("FAIL: no live instruments fitted to the bomber")
		quit(1)
		return
	var panel: ShaderMaterial = b.parts.instruments
	var face = b.find_child("Panel_instruments", true, false)
	check(face != null and face.get_active_material(0) == panel, "readings reach the dial mesh")
	b.reset()
	b.position.y = 3048.0
	b.speed = 89.408
	b.gear = 0.0
	await pose(main, "level")
	var flight: Vector4 = panel.get_shader_parameter("flight")
	check(flight.is_equal_approx(Vector4(200, 10000, 0, 0)), "mph, feet, level, north")
	check(panel.get_shader_parameter("gear_down"), "green when locked down")
	b.gear = 0.5
	b.eng[1] = 0.0
	b.throttle = 0.6
	b.basis = Basis.from_euler(Vector3(deg_to_rad(4), -PI / 2, PI / 6))
	b.position.y = 2400.0
	b.speed = 110.0
	b.vel.y = 7.674
	await pose(main, "climb")
	flight = panel.get_shader_parameter("flight")
	var attitude: Vector4 = panel.get_shader_parameter("attitude")
	check(is_equal_approx(flight.w, PI / 2) and absf(flight.z - 1510.5) < 1.0, "east and climbing")
	check(is_equal_approx(attitude.x, PI / 6) and is_equal_approx(attitude.y, deg_to_rad(4)), "left bank, nose up")
	check(attitude.z < 0.0, "left turn")
	check(panel.get_shader_parameter("power").is_equal_approx(Vector4(0.6, -1, 0.6, 0.6)), "No. 2 stopped")
	check(not panel.get_shader_parameter("gear_down"), "no green in transit")
	b.reset()
	b.speed = 60.0
	b.vel.y = -2.5
	b.gear = 1.0
	await pose(main, "sink", false)
	flight = panel.get_shader_parameter("flight")
	check(absf(flight.z + 492.13) < 0.1, "VSI reads flight path, not nose pitch")
	check(not panel.get_shader_parameter("gear_down"), "no green when retracted")
	check(panel.get_shader_parameter("power").y > 0.0, "engine restored on restart")
	var button := InputEventMouseButton.new()
	button.button_index = MOUSE_BUTTON_RIGHT
	for held in [true, false]:
		button.pressed = held
		main._unhandled_input(button)
		main._camera(1.0)
		var look: Vector3 = b.basis.inverse() * -main.cam.global_basis.z
		if held:
			check(look.y < -0.16 and look.x > 0.2 and main.cam.fov < 35, "hold to read the instruments")
		else:
			check(look.is_equal_approx(Vector3.FORWARD) and main.cam.fov == 74.0, "return to windscreen")
	print("INSTRUMENT CHECK ", "FAILED" if failed else "PASSED")
	quit(1 if failed else 0)


func pose(main, label: String, photograph := true) -> void:
	var b = main.bomber
	b.animate(0.0)
	b.reset_physics_interpolation()
	# The camera samples between two physics ticks. Settle both ends after a teleport.
	await physics_frame
	await physics_frame
	await process_frame
	main._camera(1.0)
	main._world()
	print(label, " flight=", b.parts.instruments.get_shader_parameter("flight"),
		" attitude=", b.parts.instruments.get_shader_parameter("attitude"))
	if not photograph or DisplayServer.get_name() == "headless":
		return
	if label == "climb":
		main.zoom = true
		main._camera(1.0)
		main.zoom = false
	else:
		main.cam.global_transform = b.global_transform * Transform3D(Basis(Vector3.RIGHT, -0.225), Vector3(0, 0.855, -7.20))
		main.cam.fov = 47.0
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots"))
	var image := root.get_texture().get_image()
	check(image.save_png("res://_shots/panel_" + label + ".png") == OK, "save " + label)
