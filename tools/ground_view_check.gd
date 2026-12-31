extends SceneTree
## Is the painted ground still, and does it hold up without shimmering? Needs a display.
## Run: godot --path . --resolution 1280x720 --audio-driver Dummy -s res://tools/ground_view_check.gd
## With "-- --shots" at the end it also saves four pictures of the runway to _shots/.
##
## The sea and the airfield are drawn on a sheet that follows the bomber. Sliding the sheet
## under a still camera must change nothing. Then the camera rolls along the runway, and each
## picture is compared with a reference made by averaging 16 pictures a fraction of a pixel apart.
## Last, the boards painted along the runway have to lie where the solid ones stand, and the approach
## lights have to show the right colours.
const EYE := 4.1
var g
var failures := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		printerr("FAIL: ", what)
		failures += 1


func grab() -> PackedByteArray:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var im: Image = root.get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	return im.get_data()


## Mean difference in levels out of 255, and the share of pixels more than 8 levels apart.
func diff(a, b, top := 0.51, bottom := 1.0) -> Vector2:
	var w: int = root.size.x
	var total := 0.0
	var bad := 0
	var n := 0
	for y in range(int(root.size.y * top), int(root.size.y * bottom)):
		for x in range(y % 2, w, 2):
			var i := (y * w + x) * 3 + 1
			var d := absf(a[i] - b[i])
			total += d
			n += 1
			if d > 8.0:
				bad += 1
	return Vector2(total / n, 100.0 * bad / n)


func stand(along: float, across: float, height: float) -> void:
	var cam: Camera3D = g.cam
	cam.global_position = g.field.to_global(Vector3(across, height, -along))
	cam.look_at(g.field.to_global(Vector3(across * 0.3, 0, -along - 900.0)))


## The middle of each approach light, seen from 1,000 m away and this many radians above them.
func lamps(climb: float) -> Array:
	var aim: float = g.Field.AIM - g.Field.LENGTH / 2
	stand(aim - 1000.0, 0.0, 1.0 + 1000.0 * tan(climb))
	g.ocean.position = Vector3(g.cam.global_position.x, 0, g.cam.global_position.z)
	await grab()
	var im: Image = root.get_texture().get_image()
	var out := []
	for side in [-1.0, 1.0]:
		var at: Vector2 = g.cam.unproject_position(g.field.to_global(g.field._at(aim, side * (g.Field.WIDTH / 2 + 16 * 0.9144), 1.0)))
		out.append(im.get_pixelv(at * Vector2(im.get_size()) / root.get_visible_rect().size))
	return out


func _initialize() -> void:
	await process_frame
	if DisplayServer.get_name() == "headless":
		printerr("FAIL: this check looks at the picture. Run it without --headless.")
		quit(1)
		return
	g = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(g)
	for i in 120:
		await process_frame
	g.choose("runway")
	g.start_game()
	for i in 10:
		await physics_frame
	g.set_process(false)
	g.set_physics_process(false)
	g.bomber.hide()
	g.hud.hide()
	var cam: Camera3D = g.cam
	cam.near = 0.05
	cam.set_frustum(2.0 * 0.05 * tan(deg_to_rad(37.0)), Vector2.ZERO, 0.05, 42000.0)
	stand(-860, 0.4, EYE)
	var home := cam.global_position
	g.ocean.position = Vector3(home.x, 0, home.z)
	var first := await grab()
	var worst := Vector2.ZERO
	for slide in [0.013, 0.4, 1.5, 12.0]:
		g.ocean.position = Vector3(home.x + slide, 0, home.z + slide * 0.7)
		var d := diff(first, await grab())
		worst = Vector2(maxf(worst.x, d.x), maxf(worst.y, d.y))
		print("GROUND VIEW sheet slid %.3f m: mean %.3f levels, %.2f%% of pixels changed" % [slide, d.x, d.y])
	check(worst.y < 0.1, "the paint stays put when the sheet moves")

	for view in [["rolling at eye height", -700.0, 0.4, EYE], ["beside the runway", -700.0, -40.0, EYE], ["on the approach", -2300.0, 0.0, 70.0]]:
		var error := Vector2.ZERO
		for k in 3:
			stand(view[1] + k * 0.77, view[2], view[3])
			g.ocean.position = Vector3(cam.global_position.x, 0, cam.global_position.z)
			var plain := await grab()
			var sum := PackedFloat32Array()
			sum.resize(plain.size())
			var px := cam.size / root.size.y
			for s in 16:
				cam.frustum_offset = Vector2((s % 4 - 1.5) / 4.0, (s / 4 - 1.5) / 4.0) * px
				var part := await grab()
				for i in range(1, part.size(), 3):
					sum[i] += part[i] / 16.0
			cam.frustum_offset = Vector2.ZERO
			error += diff(plain, sum, 0.505, 0.62) / 3.0
		print("GROUND VIEW %s: %.2f levels from the smooth reference, %.1f%% of pixels visibly rough" % [view[0], error.x, error.y])
		check(error.x < 1.6 and error.y < 4.0, "%s: the ground is smooth" % view[0])
	if "--shots" in OS.get_cmdline_user_args():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots"))
		for shot in [["eye", -860.0, 0.4, EYE], ["side", -700.0, -40.0, EYE], ["approach", -2300.0, 0.0, 70.0], ["above", -700.0, -90.0, 60.0]]:
			stand(shot[1], shot[2], shot[3])
			g.ocean.position = Vector3(cam.global_position.x, 0, cam.global_position.z)
			await grab()
			root.get_texture().get_image().save_png("res://_shots/ground_%s.png" % shot[0])
	# Straight down on the seventh board with the solid ones taken away, then half way to the next.
	# In blue, which white paint has and grass hasn't.
	g.field.hide()
	var seen := []
	for i in [6.0, 6.5]:
		cam.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2), g.field.to_global(Vector3(g.Field.WIDTH / 2 + 3, 12.0, g.Field.LENGTH * (0.5 - i / 36))))
		g.ocean.position = Vector3(cam.global_position.x, 0, cam.global_position.z)
		seen.append((await grab())[(root.size.y / 2 * root.size.x + root.size.x / 2) * 3 + 2])
	print("GROUND VIEW where a solid board stands the paint is at level %d, and half way to the next one %d" % seen)
	check(seen[0] > seen[1] + 60, "the painted boards lie where the solid ones stand")
	# The approach lights are red from too low, green from about right and amber from too high.
	g.field.show()
	g.field.show_lights(true)
	var shown := ""
	for climb in [0.030, 0.055, 0.085]:
		for c in await lamps(climb):
			shown += "G" if c.g > 1.2 * c.r else "A" if c.g > 0.75 * c.r else "R"
	print("GROUND VIEW approach lights from too low, about right and too high: ", shown)
	check(shown == "RRGGAA", "the approach lights say how high you are")
	print("GROUND VIEW failures=", failures)
	quit(1 if failures else 0)
