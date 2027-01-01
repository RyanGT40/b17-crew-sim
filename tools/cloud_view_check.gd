extends SceneTree
## Place the same opaque target on either side of a cloud. Measure contrast, not the colour
## of the sky behind it. A cloud drawn in the background alone will fail this check.
var game
var target := MeshInstance3D.new()
var paint := StandardMaterial3D.new()
var failures := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		print("CLOUD VIEW PROBLEM: ", what)
		failures += 1


func _initialize() -> void:
	await process_frame
	if DisplayServer.get_name() == "headless":
		printerr("Cloud view check needs a display.")
		quit(1)
		return
	game = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.disable_fog = true
	target.mesh = QuadMesh.new()
	target.material_override = paint
	target.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	target.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	game.add_child(target)
	for i in 45:
		await process_frame
	var quality: Button = game.intro.find_child("Graphics", true, false)
	if not quality:
		printerr("No quality control on title screen")
		quit(1)
		return
	var tested := {}
	for i in 4:
		if i > 0:
			game._return_to_title()
			await process_frame
			click(quality)
			await process_frame
		var name := quality.text
		tested[name] = true
		game.choose("cruise")
		game.start_game()
		game.hud.hide()
		game.bomber.hide()
		game.bomber._t = 0.0
		var level: int = game.title.QUALITY.find(name.trim_prefix("Graphics: "))
		check(level >= 0 and game.storm._cloud.get_shader_parameter("quality") == level, name + " cloud detail")
		check(root.msaa_3d == mini(level, Viewport.MSAA_4X), name + " anti-aliasing")
		check(game.storm.env.ssao_enabled == (level > 0), name + " ambient occlusion")
		var near_target := await contrast(1450, 100)
		var far_target := await contrast(1450, 3500)
		var below := await contrast(350, 3500)
		print("%s near %.3f through bank %.3f below %.3f" % [name, near_target, far_target, below])
		check(near_target > 0.5 and below > 0.5, "cloud in front of clear target")
		check(far_target < 0.05, "distant target seen through cloud")
	check(tested.size() == 4, "quality button skipped a preset")
	check(await smoke(100) > 0.4, "near smoke hidden")
	check(await smoke(3500) < 0.05, "smoke gives away a hidden aircraft")
	game.ox = 4200.0
	game.oz = -5000.0
	game._move_origin()
	check(await contrast(1450, 3500) < 0.05, "cloud moved with the floating origin")
	game._return_to_title()
	game.choose("nav")
	game.start_game()
	game.hud.hide()
	game.bomber.hide()
	check(await contrast(1450, 3500) > 0.5, "cloud in training flight")
	game._return_to_title()
	game.choose("foul")
	game.start_game()
	game.hud.hide()
	game.bomber.hide()
	check(await contrast(1000, 1500) < 0.05, "solid target visible in storm cloud")
	game._return_to_title()
	game.choose("storm")
	game.start_game()
	game.hud.hide()
	game.bomber.hide()
	var ahead := await banks_beyond_front(-3000.0)
	var under := await banks_beyond_front(8000.0)
	print("Banks beyond the front: %.3f seen from clear air, %.3f from under the storm" % [ahead, under])
	check(ahead > 0.2, "no banks in view ahead of the front")
	check(under < 0.02, "banks beyond the front seen through the storm")
	print("CLOUD VIEW failures=", failures)
	quit(int(failures > 0))


func click(button: Button) -> void:
	var move := InputEventMouseMotion.new()
	move.position = button.get_global_transform_with_canvas() * (button.size * 0.5)
	root.push_input(move, true)
	for down in [true, false]:
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
		press.position = move.position
		press.pressed = down
		root.push_input(press, true)


func contrast(height: float, distance: float) -> float:
	var cam: Camera3D = game.cam
	cam.global_transform = Transform3D(Basis.IDENTITY, Vector3(-game.ox, height, -2200 - game.oz))
	target.position = cam.position + Vector3.FORWARD * distance
	target.mesh.size = Vector2.ONE * distance * 0.15
	game._world()
	var reading := 0.0
	for colour in [Color.BLACK, Color.WHITE]:
		paint.albedo_color = colour
		reading = await centre() - reading
	return absf(reading)


func smoke(distance: float) -> float:
	var cam: Camera3D = game.cam
	cam.position.y = 1450.0
	target.hide()
	game._world()
	game.fx.update(1.0, cam)
	var before := await centre()
	game.fx.puff(cam.position + Vector3.FORWARD * distance, Vector3.ZERO, Color.BLACK, 0.05 * distance, 0.0, 0.5, false)
	game.fx.update(0.0, cam)
	var loss := before - await centre()
	game.fx.update(1.0, cam)
	target.show()
	print("Smoke contrast at %d m: %.3f" % [distance, loss])
	return loss


## How much the cloud layer changes the picture looking out of the storm towards the clear air,
## from `behind` metres behind the front's leading edge (negative: ahead of it). Looking up a
## little, along the way the front moves.
func banks_beyond_front(behind: float) -> float:
	var w = game.weather
	var t := 700.0
	game.bomber._t = t
	var way: Vector2 = w._way
	var at: Vector2 = way * (w.front.reach + w.front.pace * t - behind)
	game.ox = at.x
	game.oz = at.y
	game._move_origin()
	var cam: Camera3D = game.cam
	cam.global_transform = Transform3D(Basis.looking_at(Vector3(way.x, 0.09, way.y)), Vector3(0, 150, 0))
	game._world()
	# The sky's reflections are rebuilt over several frames after a move, and the sea shows them.
	for i in 20:
		await RenderingServer.frame_post_draw
	var with := await picture()
	game.storm._layer.hide()
	var without := await picture()
	game.storm._layer.show()
	var most := 0.0
	for y in with.get_height():
		for x in with.get_width():
			most = maxf(most, absf(with.get_pixel(x, y).get_luminance() - without.get_pixel(x, y).get_luminance()))
	return most


## Averaged down to about 80 pixels across, so rain streaks don't count.
func picture() -> Image:
	for i in 4:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	while image.get_width() > 100:
		image.resize(image.get_width() / 2, image.get_height() / 2, Image.INTERPOLATE_BILINEAR)
	return image


func centre() -> float:
	for i in 4:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	return image.get_pixelv(image.get_size() / 2).get_luminance()
