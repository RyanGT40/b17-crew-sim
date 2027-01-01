extends SceneTree
## A turn the crew can fly, through a bank's shadow and out into the sun, to see the finish in
## motion (docs/finish.md). The bomber is placed in the cloud flight at 600 m, under the banks,
## in the shadow of one, and from there the flight model flies a 30 degree turn to the left,
## with stick and rudder from a simulated flight stick. Pictures from the cockpit in shade and
## in sun, with the gauges and the cabin's light measured, and from the chase camera round the
## aircraft; GPU time for every frame. Run with --fixed-fps 60, --disable-vsync and a display.
##
## godot --path . --resolution 1280x720 --disable-vsync --fixed-fps 60 -s res://tools/finish_route.gd [-- folder]
var g
var b
const HEIGHT := 600.0       # below the banks' base, so that the turn can't run into one
var folder := "res://_shots/finish_route"
var failures := 0
var pictures := 0
var samples := PackedFloat64Array()
var panel: MeshInstance3D
var picture: Image
var cabin := {}


func _initialize() -> void:
	await process_frame
	if DisplayServer.get_name() == "headless":
		printerr("The finish route needs a display")
		quit(1)
		return
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--"):
			folder = arg
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	g = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(g)
	b = g.bomber
	g.sticks.names[7] = "Check flight stick"
	for i in 90:
		await process_frame
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	g.choose("banks")
	for v in 4:
		axis(v, 0.0 if v < 3 else 1.0)
	g.start_game()
	g.sticks.lever = -1.0
	g.hud.hide()
	panel = b.find_child("Panel_instruments", true, false)
	await physics_frame
	var shade := find_shade()
	g.ox = shade.x
	g.oz = shade.y
	var speed: float = b.vel.length()
	b.position = Vector3(0, HEIGHT, 0)
	b.basis = Basis(Vector3.UP, -deg_to_rad(90))
	b.vel = -b.basis.z * speed
	g._move_origin()
	b.meet_air()
	b.reset_physics_interpolation()
	g.mode = "pilot"
	g.view = "cockpit"
	await turn()
	var t := timing()
	print("FINISH ROUTE %s %s: turn median %.3f p95 %.3f ms" % [RenderingServer.get_video_adapter_name(), root.size, t[0], t[1]])
	print("FINISH ROUTE ", "ok" if failures == 0 else "failed", " pictures=", pictures)
	quit(int(failures > 0))


## Round to the left at 30 degrees, holding the height, for two and a half minutes.
func turn() -> void:
	var seen_shade := false
	var seen_sun := false
	var sun_views := 0
	var next_sun := 0
	var clouded := 0
	var worst_bank := 0.0
	var worst_height := 0.0
	var start: float = b._t
	for tick in 9000:
		var bank: float = atan2(b.basis.x.y, b.basis.y.y)
		var pitch: float = asin(-b.basis.z.y)
		var want := clampf(0.035 + (HEIGHT - b.position.y) * 0.004 - float(b.vel.y) * 0.03, -0.12, 0.16)
		var stick := Vector3(clampf((want - pitch) * 9.0, -1, 1), clampf(-float(b.vel.dot(b.basis.x)) * 0.08, -1, 1), clampf((deg_to_rad(30) - bank) * 3.0, -1, 1))
		await move(stick, 0.75)
		if tick > 600:
			worst_bank = maxf(worst_bank, absf(rad_to_deg(bank) - 30.0))
			worst_height = maxf(worst_height, absf(b.position.y - HEIGHT))
		clouded += int(g.weather.inside(g.here(), b.position.y, b._t) > 0.0)
		var beam := beam_here()
		if not seen_shade and tick == 120:
			check(beam < 0.15, "the turn didn't start in shadow: beam %.2f" % beam)
			await cockpit("01_shade_cockpit", "shade", beam)
			await view("02_shade_chase", "chase", 0.9, 0.12)
			seen_shade = true
		if seen_shade and beam > 0.95 and tick > 600 and sun_views < 6 and tick >= next_sun:
			match sun_views:
				0: await cockpit("03_sun_cockpit", "sun", beam)
				1: await view("04_sun_left", "chase", 1.35, 0.10)
				2: await view("05_sun_right", "chase", -1.45, 0.14)
				3: await view("06_sun_below", "chase", 0.6, -0.42)
				4: await view("07_sun_above", "chase", 2.6, 1.05)
				5: await view("08_sun_tail", "chase", 2.75, 0.20)
			sun_views += 1
			next_sun = tick + 300
			seen_sun = true
	print("FINISH ROUTE turn: %.0f s, bank within %.1f degrees of 30, height within %.0f m" % [b._t - start, worst_bank, worst_height])
	check(seen_sun, "never came out into the sun")
	if cabin.size() == 2:
		print("FINISH ROUTE the cabin in shade: %.2f of its light in the sun" % (cabin.shade / cabin.sun))
		check(cabin.shade < 0.9 * cabin.sun, "the cabin is no darker in shade")
	check(sun_views >= 6, "only %d pictures in the sun" % sun_views)
	check(worst_bank < 6.0, "the bank wandered %.1f degrees" % worst_bank)
	check(worst_height < 90.0, "the height wandered %.0f m" % worst_height)
	check(clouded == 0, "%d ticks in cloud" % clouded)
	check(not g.dead, "the aircraft was lost")


func beam_here() -> float:
	var at: Vector2 = g.here()
	return g.weather.sun_beam(Vector3(at.x, b.position.y, at.y), g.weather.sunward(b._t), b._t)


## Somewhere under the banks, in the shadow of one, where the first 300 m of the turn stay dark.
func find_shade() -> Vector2:
	var sun: Vector3 = g.weather.sunward(b._t)
	for i in 8000:
		var at := Vector2(-9000 + (i % 100) * 180.0, -14000 + int(i / 100) * 300.0)
		var dark := true
		for k in 4:
			var p := at + Vector2(100.0 * k, 0.0)
			dark = dark and g.weather.sun_beam(Vector3(p.x, HEIGHT, p.y), sun, b._t + k) <= 0.06
		if dark:
			return at
	check(false, "no shadow under the banks")
	return Vector2.ZERO


func cockpit(label: String, light: String, beam: float) -> void:
	g.dragging = true
	g.cl_yaw = 0.0
	g.cl_pitch = -0.32
	await view(label, "cockpit")
	var image := picture
	var mask: Image = await panel_mask()
	var r := readable(image, mask)
	var ratio := (r.x + 0.05) / (r.y + 0.05)
	cabin[light] = floor_light(image)
	print("FINISH ROUTE turn in %s (beam %.2f): ink %.3f on faces %.3f, contrast %.1f to 1, seats, floor and pedestal %.3f" % [light, beam, r.x, r.y, ratio, cabin[light]])
	check(ratio >= 3.0, "the gauges can't be read in %s" % light)
	g.dragging = false
	g.cl_pitch = 0.0


## The median linear luminance of the bottom fifth of the cockpit view, right of the pilot's side
## window: the seat cushions, the floor and the control pedestal.
func floor_light(image: Image) -> float:
	var values := PackedFloat32Array()
	for y in range(int(image.get_height() * 0.8), image.get_height(), 2):
		for x in range(int(image.get_width() * 0.25), image.get_width(), 2):
			values.append(image.get_pixel(x, y).srgb_to_linear().get_luminance())
	values.sort()
	return values[values.size() / 2]


## The pixels that show the panel: drawn for a frame in flat magenta.
func panel_mask() -> Image:
	var flat := StandardMaterial3D.new()
	flat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flat.albedo_color = Color(1, 0, 1)
	var kept := panel.material_override
	panel.material_override = flat
	await move(Vector3.ZERO, 0.75, true)
	await RenderingServer.frame_post_draw
	var mask := root.get_texture().get_image()
	panel.material_override = kept
	return mask


## Bright ink and dark faces on the gauges: the 97th and 10th centiles of the panel's linear
## luminance, for the contrast ratio of WCAG 2.1, which asks 3 to 1 of graphics (1.4.11).
func readable(image: Image, mask: Image) -> Vector2:
	var values := PackedFloat32Array()
	for y in range(0, image.get_height(), 2):
		for x in range(0, image.get_width(), 2):
			var m := mask.get_pixel(x, y)
			if m.r > 0.6 and m.b > 0.6 and m.g < 0.3:
				values.append(image.get_pixel(x, y).srgb_to_linear().get_luminance())
	values.sort()
	check(values.size() > 2000, "only %d pixels of the panel in view" % values.size())
	if values.is_empty():
		return Vector2.ZERO
	return Vector2(values[int(values.size() * 0.97)], values[int(values.size() * 0.10)])


func timing() -> Array:
	var kept := PackedFloat64Array()
	var since := 0
	for v in samples:
		if v < 0.0:
			since = 0
			continue
		since += 1
		if since > 40:
			kept.append(v)
	kept.sort()
	check(kept.size() > 1000 and kept[0] > 0.0, "no GPU timings for the turn")
	if kept.is_empty():
		return [0.0, 0.0]
	return [kept[kept.size() / 2], kept[ceili(kept.size() * 0.95) - 1]]


## A picture from the cockpit or the chase camera, while the turn goes on.
func view(label: String, at: String, yaw := 0.0, pitch := 0.12) -> void:
	samples.append(-1.0)
	g.view = at
	g.orb_yaw = yaw
	g.orb_pitch = pitch
	for i in 4:
		await move(Vector3.ZERO, 0.75, true)
	await RenderingServer.frame_post_draw
	picture = root.get_texture().get_image()
	if picture.save_png(ProjectSettings.globalize_path(folder.path_join(label + ".png"))) != OK:
		failures += 1
	pictures += 1
	g.view = "cockpit"
	samples.append(-1.0)


func check(ok: bool, what: String) -> void:
	if not ok:
		print("FINISH ROUTE PROBLEM: ", what)
		failures += 1


func axis(i: int, v: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.device = 7
	ev.axis = i
	ev.axis_value = v
	Input.parse_input_event(ev)


## Undo the dead zone and curve, so that the pilot's hand asks for what it wants.
func bend(v: float) -> float:
	return 0.0 if absf(v) < 0.01 else signf(v) * (pow(minf(absf(v), 1.0), 1.0 / 1.5) * 0.88 + 0.12)


## stick: pull, left rudder, left bank. lever: 0 to 1. One tick, and the GPU's time for the
## frame. hold keeps the last stick while a picture is taken.
var _last := Vector3.ZERO


func move(stick: Vector3, lever: float, hold := false) -> void:
	if not hold:
		_last = stick
	axis(0, bend(-_last.z))
	axis(1, bend(_last.x))
	axis(2, bend(-_last.y))
	axis(3, 1.0 - 2.0 * lever)
	await physics_frame
	samples.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))