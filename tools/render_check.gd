extends SceneTree
## Times fixed views of the game, without the HUD, flight or combat. Needs a display.
## Run: godot --path . --disable-vsync --resolution 1280x720 -s res://tools/render_check.gd

const WARMUP := 150
const SAMPLES := 501
## On foot: [z, eye height in aircraft space, yaw]. Keep the same sight lines across builds.
const WALK := {
	"radio": [-3.0, 0.85, PI],
	"waist": [1.25, 0.45, PI],
	"waist_window": [2.68, 0.45, PI / 2],
}


func _initialize() -> void:
	await process_frame
	if DisplayServer.get_name() == "headless":
		printerr("Render check needs a display and GPU timestamps. Run without --headless.")
		quit(1)
		return
	if DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:
		printerr("Run the render check with --disable-vsync.")
		quit(1)
		return
	var main = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(main)
	main.choose("cruise")
	main.start_game()
	main.process_mode = Node.PROCESS_MODE_DISABLED
	main.hud.hide()
	main.bomber.gear = 1.0
	main.bomber.animate(0.0)
	main.bomber.reset_physics_interpolation()
	# The ocean's noise textures are generated in the background at startup.
	for key in ["islands", "detail", "waves"]:
		var texture: NoiseTexture2D = main.ocean_mat.get_shader_parameter(key)
		if texture.get_image() == null:
			await texture.changed

	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	print("%s, %s, %dx%d, %d warm-up + %d timed frames per view" % [
		RenderingServer.get_video_adapter_name(), RenderingServer.get_current_rendering_method(),
		root.size.x, root.size.y, WARMUP, SAMPLES])
	for view in ["chase", "cockpit"] + WALK.keys():
		if WALK.has(view):
			var at = WALK[view]
			main.mode = "walk"
			main._place_at(Vector2(0, at[0]), at[2])
			main.crew.eye = at[1]
		else:
			main.view = view
		main._camera(1.0)   # settle the field of view and set cabin_from_world
		main._world()
		if not await _measure(view):
			quit(1)
			return
	quit()


func _measure(view: String) -> bool:
	var viewport := root.get_viewport_rid()
	# Discard shader compilation and delayed timestamps from the previous view.
	for i in WARMUP:
		await process_frame
	var gpu := PackedFloat64Array()
	var first := Engine.get_frames_drawn()
	var start := Time.get_ticks_usec()
	for i in SAMPLES:
		await process_frame
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
	var frame_ms := (Time.get_ticks_usec() - start) / (1000.0 * SAMPLES)
	gpu.sort()
	var visible := root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var shadows := root.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
	if Engine.get_frames_drawn() - first != SAMPLES or gpu[0] <= 0.0 or visible == 0:
		printerr("No valid GPU timing for %s. Keep the window visible and use Forward+." % view)
		return false
	print("RENDER %s gpu_ms=%.3f p95_ms=%.3f frame_ms=%.3f visible=%d shadows=%d" % [
		view, gpu[SAMPLES / 2], gpu[ceili(0.95 * SAMPLES) - 1], frame_ms, visible, shadows])
	return true
