extends SceneTree
## Pictures of the cabin and the top turret from fixed places, for comparing one build with another.
## Needs a display. Saves to _shots/cabin/, or to another folder if the first argument is a path:
##   godot --path . --resolution 1280x720 --disable-vsync -s res://tools/cabin_views.gd
##   godot --path . --resolution 1280x720 --disable-vsync -s res://tools/cabin_views.gd -- C:/before ball deck_aft
## docs/interior.md uses waist_fwd, dome_out and oxygen.

## [where the eye is, what it looks at, both in aircraft space, and the field of view]
const VIEWS := {
	"dome_out": [Vector3(2.3, 2.75, -7.6), Vector3(0, 1.45, -6.02), 26.0],
	"dome_out_top": [Vector3(0.9, 3.2, -4.9), Vector3(0, 1.4, -6.02), 34.0],
	"dome_eye": [Vector3(0, 1.35, -6.0), Vector3(0.6, 1.15, -7.0), 75.0],
	"dome_eye_down": [Vector3(0, 1.52, -6.02), Vector3(0.05, 0.4, -6.2), 80.0],
	"dome_up": [Vector3(0.0, 0.75, -6.62), Vector3(0, 1.5, -5.95), 76.0],
	"nose_fwd": [Vector3(0.0, 0.18, -8.75), Vector3(0, -0.25, -10.6), 76.0],
	"nose_aft": [Vector3(0.0, 0.10, -10.55), Vector3(0, -0.2, -8.5), 76.0],
	"nose_left": [Vector3(0.35, 0.15, -9.3), Vector3(-0.9, -0.3, -9.2), 76.0],
	"nose_right": [Vector3(-0.35, 0.15, -9.3), Vector3(0.9, -0.3, -9.4), 76.0],
	"crawl": [Vector3(0.0, -0.60, -8.35), Vector3(0, -0.75, -7.0), 80.0],
	"deck_fwd": [Vector3(0.0, 0.95, -6.35), Vector3(0, 0.35, -8.0), 76.0],
	"deck_left": [Vector3(0.1, 0.95, -6.6), Vector3(-0.9, 0.2, -6.9), 76.0],
	"deck_right": [Vector3(-0.1, 0.95, -6.6), Vector3(0.9, 0.2, -6.9), 76.0],
	"deck_aft": [Vector3(0.0, 0.85, -7.2), Vector3(0, 0.45, -5.8), 76.0],
	"bay_aft": [Vector3(0.0, 0.55, -5.65), Vector3(0, 0.0, -4.2), 80.0],
	"radio_fwd": [Vector3(0.1, 0.80, -1.75), Vector3(0, 0.15, -4.2), 76.0],
	"radio_left": [Vector3(0.45, 0.80, -2.7), Vector3(-0.9, 0.0, -3.1), 76.0],
	"radio_right": [Vector3(-0.45, 0.80, -2.9), Vector3(0.9, 0.0, -2.6), 76.0],
	"radio_aft": [Vector3(0.0, 0.75, -3.9), Vector3(0, 0.15, -0.8), 76.0],
	"waist_aft": [Vector3(0.0, 0.42, 0.55), Vector3(0, -0.1, 5.0), 76.0],
	"waist_fwd": [Vector3(0.0, 0.42, 3.9), Vector3(0, -0.15, -0.8), 76.0],
	"waist_left": [Vector3(0.45, 0.42, 2.2), Vector3(-0.9, -0.2, 2.7), 76.0],
	"waist_right": [Vector3(-0.45, 0.42, 2.2), Vector3(0.9, -0.2, 2.7), 76.0],
	"ball": [Vector3(0.55, 0.42, 0.9), Vector3(0, -0.7, -0.2), 76.0],
	"rear_aft": [Vector3(0.0, 0.40, 4.3), Vector3(0, -0.15, 7.6), 76.0],
	"rear_fwd": [Vector3(0.0, 0.40, 6.9), Vector3(0, -0.2, 4.0), 76.0],
	"tail_aft": [Vector3(0.0, 0.32, 8.1), Vector3(0, 0.15, 11.0), 76.0],
	"ball_aft": [Vector3(0.12, 0.42, 1.45), Vector3(-0.05, -0.62, -0.1), 66.0],
	"saddle": [Vector3(0.24, 0.36, 9.42), Vector3(-0.02, -0.08, 10.05), 62.0],
	"frames": [Vector3(0.1, 0.35, 1.3), Vector3(-0.95, 0.30, 1.05), 50.0],
	"oxygen": [Vector3(-0.1, 0.35, -9.0), Vector3(-0.45, -0.05, -8.5), 45.0],
	"tail_seat": [Vector3(0.0, 0.40, 9.3), Vector3(0, 0.25, 11.0), 76.0],
}


func _initialize() -> void:
	await process_frame
	var wanted := Array(OS.get_cmdline_user_args())
	var out := ProjectSettings.globalize_path("res://_shots/cabin")
	if not wanted.is_empty() and "/" in wanted[0]:
		out = wanted.pop_front()
	for v in wanted:
		if not VIEWS.has(v):
			printerr("There is no view called ", v)
			quit(1)
			return
	DirAccess.make_dir_recursive_absolute(out)
	var main = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(main)
	main.choose("cruise")
	main.start_game()
	main.process_mode = Node.PROCESS_MODE_DISABLED
	main.hud.hide()
	main.bomber.gear = 1.0
	main.bomber.animate(0.0)
	main.bomber.reset_physics_interpolation()
	for key in ["islands", "detail", "waves"]:
		var texture: NoiseTexture2D = main.ocean_mat.get_shader_parameter(key)
		if texture.get_image() == null:
			await texture.changed
	var cam: Camera3D = main.cam
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var bt: Transform3D = main.bomber.global_transform
	RenderingServer.global_shader_parameter_set("cabin_from_world", Projection(bt.affine_inverse()))
	main.view = "cockpit"
	for v in VIEWS:
		if not wanted.is_empty() and not v in wanted:
			continue
		var w: Array = VIEWS[v]
		cam.fov = w[2]
		cam.global_transform = Transform3D(Basis(), bt * w[0]).looking_at(bt * w[1], bt.basis.y)
		for i in 14:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(v + ".png"))
		print("VIEW ", v, " draw calls ", root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
			" triangles ", root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
	quit()
