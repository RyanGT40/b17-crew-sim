extends SceneTree
## The aircraft's finish, from pictures (docs/finish.md). Needs a display.
##
## Each marking seen square on, drawn unlit by what paints it (airframe.gdshader, show_paint):
## the insignia's parts where its 1943 design puts them, the codes, the fin's triangle, serial and
## letter, and the 1st Combat Bomb Wing's red on the fin, rudder, tailplanes, elevators and
## wing tips. Then, lit: how sharp an edge is up close, the soot behind each turbo and the oil
## behind each engine, and the same turn in sun and in a bank's shadow, with the gauges still
## readable.
##
## godot --path . --resolution 1280x720 --disable-vsync -s res://tools/finish_check.gd [-- --shots [folder]]
const Markings = preload("res://scripts/markings.gd")
var game
var folder := "res://_shots/finish"
var shots := false
var failures := 0
var pictures := 0
var picture: Image


func _initialize() -> void:
	await process_frame
	if DisplayServer.get_name() == "headless":
		printerr("The finish check needs a display")
		quit(1)
		return
	for arg in OS.get_cmdline_user_args():
		if arg == "--shots":
			shots = true
		elif not arg.begins_with("--"):
			folder = arg
	if shots:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	game = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(game)
	for i in 100:
		await process_frame
	game.choose("banks")
	game.start_game()
	game.hud.hide()
	game.set_process(false)
	game.set_physics_process(false)
	var clear := find_air(0.97)
	pose(clear, 1450, 90, 0, 600)
	await markings()
	await sharp()
	await stains()
	await turns(clear)
	print("FINISH failures=%d pictures=%d" % [failures, pictures])
	quit(int(failures > 0))


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FINISH PROBLEM: ", what)


## The bomber's model space (x aft, y up, z left) to the world.
func world(p: Vector3) -> Vector3:
	return game.bomber.global_transform * Vector3(-p.z, p.y, p.x)


func world_dir(v: Vector3) -> Vector3:
	return game.bomber.global_transform.basis * Vector3(-v.z, v.y, v.x)


func look(from_model: Vector3, at_model: Vector3, up_model: Vector3, fov := 40.0) -> void:
	game._camera(1.0)
	game.cam.fov = fov
	game.cam.global_position = world(from_model)
	game.cam.look_at(world(at_model), world_dir(up_model))
	game._world(1.6)


## Takes a picture. With paint, the skin shows what paints it rather than how it is lit.
func shot(label: String, paint := false) -> void:
	airframe("show_paint", paint)
	# _camera() read the bomber's interpolated place, which lags a teleport until the next tick.
	# The game is stopped, so its place as set is the one drawn.
	RenderingServer.global_shader_parameter_set("cabin_from_world", Projection(game.bomber.global_transform.affine_inverse()))
	for i in 24:
		await RenderingServer.frame_post_draw
	picture = root.get_texture().get_image()
	pictures += 1
	if shots:
		picture.save_png(folder.path_join(label + ("_paint" if paint else "") + ".png"))
	airframe("show_paint", false)


func airframe(parameter: String, value) -> void:
	for mi in game.bomber.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var m = mi.get_active_material(s)
			if m is ShaderMaterial and m.shader.resource_path.ends_with("airframe.gdshader"):
				m.set_shader_parameter(parameter, value)


## The colour on screen at a point of the model, averaged over a few pixels.
func seen(p: Vector3, r := 1) -> Color:
	var s: Vector2 = game.cam.unproject_position(world(p))
	var sum := Color(0, 0, 0)
	var n := 0
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var x := int(s.x) + dx
			var y := int(s.y) + dy
			if x >= 0 and y >= 0 and x < picture.get_width() and y < picture.get_height():
				sum += picture.get_pixel(x, y)
				n += 1
	return sum / maxf(n, 1)


## The paint show_paint draws: a marking's first paint blue, its second white, its third
## yellow; the empennage's red; olive green; bare metal grey; anything else dark grey.
func kind(c: Color) -> String:
	var lo := minf(c.r, minf(c.g, c.b))
	var hi := maxf(c.r, maxf(c.g, c.b))
	if lo > 0.75:
		return "second"
	if c.r > 0.6 and c.g > 0.6 and c.b < 0.3:
		return "third"
	if c.r > 0.6 and c.g < 0.3 and c.b < 0.3:
		return "red"
	if c.b > 0.6 and c.r < 0.3 and c.g < 0.3:
		return "first"
	if c.g > 0.4 and c.r < 0.3 and c.b < 0.3:
		return "olive"
	if hi - lo < 0.1 and lo > 0.45:
		return "metal"
	return "other"


func expect(label: String, p: Dictionary, xy: Vector2, want: String, r := 1) -> void:
	var c := seen(Markings.to_skin(p, xy), r)
	check(kind(c) == want, "%s: %s at %s of %s is %s %s, not %s" % [label, p.name, xy, p.design, kind(c), c, want])


func markings() -> void:
	for p in Markings.PLACES:
		var out: Vector3 = p.right.cross(p.up)
		look(p.at + out * (12.0 if p.design != "codes" else 9.0), p.at, p.up)
		var label: String = "mark_" + p.name.replace(" ", "_")
		if shots:
			await shot(label)
		await shot(label, true)
		match p.design:
			"insignia":
				# the disc and border are Insignia Blue, the star and bars Insignia White
				expect("star", p, Vector2(0, 0), "second")
				expect("star's top point", p, Vector2(0, 0.6), "second")
				expect("disc", p, Vector2(0, -0.75), "first")
				expect("disc between the side and lower points", p, Vector2(0.6, -0.45), "first")
				expect("bar", p, Vector2(1.5, 0.06), "second")
				expect("bar", p, Vector2(-1.5, 0.06), "second")
				expect("border under the bar", p, Vector2(1.5, -0.253), "first", 0)
				expect("border over the bar", p, Vector2(1.5, 0.372), "first", 0)
				expect("border at the bar's end", p, Vector2(2.014, 0.06), "first", 0)
				expect("outside", p, Vector2(1.5, -0.55), "metal")
				expect("outside", p, Vector2(2.25, 0.06), "metal")
				expect("outside", p, Vector2(0, -1.35), "metal")
			"codes":
				var boxes: Array = Markings.SHAPES.codes.boxes
				expect("the 3", p, Vector2(boxes[0][1] - 0.06, 0.22), "first")
				expect("the O", p, Vector2(boxes[1][0] + 0.06, 0.0), "first")
				expect("inside the O", p, Vector2((boxes[1][0] + boxes[1][1]) * 0.5, 0.0), "metal")
				expect("the dash", p, Vector2((boxes[2][0] + boxes[2][1]) * 0.5, 0.0), "first")
				expect("the X", p, Vector2((boxes[3][0] + boxes[3][1]) * 0.5, 0.0), "first")
				for i in 3:
					expect("between letters", p, Vector2((boxes[i][1] + boxes[i + 1][0]) * 0.5, 0.3), "metal")
			"fin":
				expect("triangle", p, Vector2(0, 1.2), "first")
				expect("triangle", p, Vector2(-0.55, 0.15), "first")
				expect("under the W", p, Vector2(0, 0.20), "first")
				expect("the W", p, Vector2(-0.2475, 0.45), "second")
				expect("beside the triangle", p, Vector2(0.45, 1.2), "metal" if p.has("part") else "red")
				if not p.has("part"):
					expect("the letter", p, Vector2(0, -0.975), "third")
					expect("the fin", p, Vector2(-0.65, -0.6), "red")
					var yellow := 0
					for i in 40:
						var xy := Vector2(-0.82 + 1.64 * (i % 20) / 19.0, -0.30 + 0.1 * int(i / 20))
						yellow += int(kind(seen(Markings.to_skin(p, xy), 0)) == "third")
					check(yellow >= 8, "%s: only %d of 40 points in the serial are yellow" % [p.name, yellow])
	# The empennage and the wing tips
	for side in [1.0, -1.0]:
		var name := "left" if side > 0 else "right"
		look(Vector3(9.0, 3.0, 14.0 * side), Vector3(8.8, 2.2, 0), Vector3.UP)
		if shots:
			await shot("red_tail_" + name)
		await shot("red_tail_" + name, true)
		for q in [[Vector3(9.5, 2.6, 0.06 * side), "rudder"], [Vector3(7.3, 2.0, 0.1 * side), "fin"], [Vector3(6.0, 1.3, 0.1 * side), "dorsal fin"]]:
			var want := "metal" if q[1] == "dorsal fin" else "red"
			check(kind(seen(q[0])) == want, "the %s isn't %s on the %s side: %s" % [q[1], want, name, seen(q[0])])
	look(Vector3(6.0, 14.0, 0.0), Vector3(7.5, 0.4, 0), Vector3(-1, 0, 0), 60.0)
	if shots:
		await shot("red_tailplanes")
	await shot("red_tailplanes", true)
	for side in [1.0, -1.0]:
		for q in [[Vector3(6.9, 0.5, 3.0 * side), "tailplane"], [Vector3(8.55, 0.45, 3.0 * side), "elevator"]]:
			check(kind(seen(q[0])) == "red", "the %s isn't red on the %s: %s" % [q[1], "left" if side > 0 else "right", seen(q[0])])
	look(Vector3(-3.0, 30.0, 0.0), Vector3(-3.0, 0.3, 0.0), Vector3(-1, 0, 0), 62.0)
	if shots:
		await shot("wing_top")
	await shot("wing_top", true)
	for side in [1.0, -1.0]:
		var tip := seen(Vector3(-3.0, 0.32, 15.2 * side))
		check(kind(tip) == "red", "the %s wing tip isn't red: %s" % ["left" if side > 0 else "right", tip])
		var inboard := seen(Vector3(-3.0, 0.32, 13.9 * side))
		check(kind(inboard) != "red", "red reaches in to %.1f m on the %s wing" % [13.9, "left" if side > 0 else "right"])


## An edge up close: down across the top of the left fuselage star's right bar, from the
## middle of the blue border into the white, in pixels. The model's own sheet has 40 texels a
## metre, about 8 of these pixels each.
func sharp() -> void:
	var p: Dictionary = Markings.PLACES[0]
	var edge := Markings.to_skin(p, Vector2(1.5, 0.309))
	look(edge + Vector3(0, 0, 3.0), edge, Vector3.UP, 40.0)
	await shot("edge_close")
	var top: Vector2 = game.cam.unproject_position(world(Markings.to_skin(p, Vector2(1.5, 0.372))))
	var low: Vector2 = game.cam.unproject_position(world(Markings.to_skin(p, Vector2(1.5, 0.06))))
	var values := PackedFloat32Array()
	for i in int(low.y - top.y):
		values.append(picture.get_pixel(int(top.x), int(top.y) + i).get_luminance())
	var lo := values[0]
	var hi := values[values.size() - 1]
	var first := -1
	var last := -1
	for i in values.size():
		var f := (values[i] - lo) / maxf(hi - lo, 1e-3)
		if first < 0 and f > 0.1:
			first = i
		if last < 0 and f > 0.9:
			last = i
	print("FINISH edge: %d pixels from 10%% to 90%% at 3 m, %.0f pixels a metre" % [last - first, (low.y - top.y) / (0.312 * 0.533)])
	check(hi - lo > 0.2 and first >= 0 and last >= first and last - first <= 3, "the insignia's edge takes %d pixels at 3 m, from %.2f to %.2f" % [last - first, lo, hi])


## Exhaust leaves each turbo under the nacelle, so soot trails aft beneath the wing. Oil from
## each engine runs back over the nacelle and the wing (docs/finish.md).
const ENGINES := [Vector3(-3.6, -0.65, 6.49), Vector3(-3.0, -0.95, 3.02), Vector3(-3.0, -0.95, -3.02), Vector3(-3.6, -0.65, -6.49)]


func stains() -> void:
	# the same views with the grime left off, to compare the same pixels
	var views := [["under", Vector3(-2.0, -22.0, 0.0), Vector3(-2.0, -0.5, 0.0)], ["over", Vector3(-3.0, 22.0, 0.0), Vector3(-3.0, 0.3, 0.0)]]
	for v in views:
		var clean := {}
		for g in [0.0, 1.0]:
			airframe("grime", g)
			look(v[1], v[2], Vector3(-1, 0, 0), 62.0)
			await shot("%s_wing%s" % [v[0], "" if g > 0 else "_clean"])
			for e in ENGINES:
				var spots: Array
				if v[0] == "under":
					spots = [[Vector3(e.x + 1.0, -0.6, e.z)], [Vector3(e.x + 1.0, -0.6, e.z + 1.3 * signf(e.z))]]
				else:
					spots = [[Vector3(-3.5, 0.3, e.z - 0.2), Vector3(-3.5, 0.3, e.z), Vector3(-3.5, 0.3, e.z + 0.2)], [Vector3(-3.5, 0.3, e.z + 1.4 * signf(e.z))]]
				for i in 2:
					for j in spots[i].size():
						var key := "%s %d %d" % [e.z, i, j]
						var l := patch(spots[i][j])
						if g == 0.0:
							clean[key] = l
						else:
							clean[key] = l / maxf(clean[key], 1e-3)
		var what := "soot behind the turbo" if v[0] == "under" else "oil behind the engine"
		for e in ENGINES:
			var darkest := 1e9
			for j in 3:
				darkest = minf(darkest, clean.get("%s 0 %d" % [e.z, j], 1e9))
			var beside: float = clean["%s 1 0" % e.z]
			print("FINISH %s at z %.1f: %.2f of the clean skin, %.2f beside it" % [what, e.z, darkest, beside])
			check(darkest < (0.85 if v[0] == "under" else 0.93), "no %s at z %.1f" % [what, e.z])
			check(beside > 0.97, "the %s reaches the wing beside it at z %.1f" % [what, e.z])
	airframe("grime", 1.0)


## Mean luminance of the skin round a point.
func patch(p: Vector3) -> float:
	var sum := 0.0
	for dz in [-0.15, 0.0, 0.15]:
		for dx in [-0.2, 0.0, 0.2]:
			sum += seen(p + Vector3(dx, 0, dz), 2).get_luminance()
	return sum / 9.0


## The same 30 degree turn in sunlight and in a bank's shadow: the gauges have to stay readable.
func turns(clear: Vector2) -> void:
	var shade := find_air(0.08)
	var panel: MeshInstance3D = game.bomber.find_child("Panel_instruments", true, false)
	for light in [["sun", clear], ["shade", shade]]:
		pose(light[1], 1450, 90, -30, 600)
		var beam: float = game.weather.sun_beam(Vector3(light[1].x, 1450, light[1].y), game.weather.sunward(600), 600)
		game.mode = "pilot"
		game.view = "cockpit"
		game.cl_yaw = 0.0
		game.cl_pitch = -0.32
		game._camera(0.0)      # a time step would ease the look back to straight ahead
		game._world(1.6)
		# the pixels that show the panel, drawn for a moment in flat magenta
		var flat := StandardMaterial3D.new()
		flat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		flat.albedo_color = Color(1, 0, 1)
		var kept := panel.material_override
		panel.material_override = flat
		await shot("turn_%s_panel" % light[0])
		var mask := picture
		panel.material_override = kept
		await shot("turn_" + light[0])
		var r := readable(mask)
		var ratio := (r.x + 0.05) / (r.y + 0.05)
		print("FINISH turn in %s (beam %.2f): ink %.3f on faces %.3f, contrast %.1f to 1" % [light[0], beam, r.x, r.y, ratio])
		check(ratio >= 3.0, "the gauges can't be read in %s" % light[0])
	game.mode = "walk"


## Bright ink and dark faces on the gauges: the 97th and 10th centiles of the panel's linear
## luminance, for the contrast ratio of WCAG 2.1, which asks 3 to 1 of graphics (1.4.11).
func readable(mask: Image) -> Vector2:
	var values := PackedFloat32Array()
	for y in range(0, picture.get_height(), 2):
		for x in range(0, picture.get_width(), 2):
			var m := mask.get_pixel(x, y)
			if m.r > 0.6 and m.b > 0.6 and m.g < 0.3:
				values.append(picture.get_pixel(x, y).srgb_to_linear().get_luminance())
	values.sort()
	check(values.size() > 2000, "only %d pixels of the panel in view" % values.size())
	if values.is_empty():
		return Vector2.ZERO
	return Vector2(values[int(values.size() * 0.97)], values[int(values.size() * 0.10)])


## Somewhere over the strait at 1,450 m, out of cloud, where the sun's beam is above or below `beam`.
func find_air(beam: float) -> Vector2:
	var sun: Vector3 = game.weather.sunward(600)
	for i in 4000:
		var at := Vector2(-6000 + (i % 80) * 150.0, -12000 + int(i / 80) * 240.0)
		if game.weather.inside(at, 1450, 600) > 0.0:
			continue
		var b: float = game.weather.sun_beam(Vector3(at.x, 1450, at.y), sun, 600)
		if (beam > 0.5 and b >= beam) or (beam < 0.5 and b <= beam):
			return at
	check(false, "nowhere with a sun beam past %.2f" % beam)
	return Vector2.ZERO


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
	b.reset_physics_interpolation()