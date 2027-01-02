extends SceneTree
## Finds a wind nobody has told the crew, the way a navigator does: turn the drift meter's grid until
## the sea runs along it, on two headings, cross the two lines on the flight computer, and fly the way
## home by the result. Then the same way home without it. Omit --headless for pictures.
##
## `-- sea` needs a GPU. It photographs the sea through the drift meter and measures which way the
## foam passes, because a grid lined up on foam that slides over the water reads the wrong drift.
const Nav = preload("res://scripts/navigation.gd")
const ANVIL := Vector2(-8877, -5379)
const HOOK := Vector2(1700, -13300)
const FROM := 250.0    # the exercise's wind. Only the checks at the end of each step use these
const MPH := 30.0

var g
var b
var failures := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		printerr("FAIL: ", what)
		failures += 1


func _initialize() -> void:
	await process_frame
	if DisplayServer.get_name() == "headless":
		root.content_scale_size = Vector2i(1280, 720)
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	g = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(g)
	g.inputs.real_mouse = false
	b = g.bomber
	var sea_only := "sea" in OS.get_cmdline_user_args()
	if not g.Flights.LIST.has("wind") or not "drift" in g:
		check(false, "no wind exercise, or no drift meter")
	elif sea_only:
		await sea()
	else:
		sums()
		await compass()
		await route()
		await refused()
		lesson()
	print("WIND SEA failures=" if sea_only else "WIND failures=", failures)
	quit(1 if failures else 0)


# --- hands and eyes ------------------------------------------------------------------------

func key(k: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.pressed = true
	root.push_input(e, true)
	g.net.drain()


func mouse(p: Vector2, button := MOUSE_BUTTON_LEFT, down := true) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.position = p
	e.pressed = down
	root.push_input(e, true)
	g.net.drain()


func click(p: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	mouse(p, button)
	mouse(p, button, false)


func slide(by: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = root.get_visible_rect().get_center()
	e.relative = by
	root.push_input(e, true)


func on_desk(r: Rect2) -> Vector2:
	return g.desk.get_global_transform_with_canvas() * r.get_center()


func look() -> void:
	b.reset_physics_interpolation()
	await physics_frame
	await physics_frame
	await process_frame
	g._camera(1.0)
	g._world()
	g.desk.refresh()
	g.drift.refresh()


func shot(label: String) -> void:
	await look()
	if DisplayServer.get_name() == "headless":
		return
	g.msg_t = 0.0
	g.hud.queue_redraw()
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots"))
	check(root.get_texture().get_image().save_png("res://_shots/wind_" + label + ".png") == OK, "save " + label)


func begin(id: String) -> void:
	g.choose(id)
	g.start_game()
	g.orders.hide()
	g.set_physics_process(false)
	g.set_process(false)


func sit_at_table() -> void:
	key(KEY_X)
	g._place_at(g.STATIONS[g.NAV].exit, 0)
	g._walk(g.net.TICK)
	key(KEY_E)
	check(g.seat() == "chart", "sit down at the table")


## What the compass card shows, finer than the figure under it.
func reads() -> float:
	return fposmod(rad_to_deg(atan2(-b.basis.z.x, b.basis.z.z)) + g.nav.variation - Nav.VARIATION, 360.0)


## A pilot who sees only the gauges: 30 degrees of bank towards a heading, and the height held.
func stick(heading: float) -> Vector4:
	var bank := clampf(wrapf(heading - reads(), -180, 180) / 10.0, -1.0, 1.0) * deg_to_rad(30)
	var leaning := -atan2(b.basis.x.y, b.basis.y.y)
	var climb := clampf((2400.0 - b.position.y) / 580.0, -0.08, 0.08)
	return Vector4(clampf((climb + b.incidence() + b.basis.z.y) * 5.0, -1, 1), 0, clampf((leaning - bank) * 2.7, -1, 1), 0)


func fly(until: int, heading: float) -> void:
	while g.nav_time() < until:
		b.step(g.net.TICK, stick(heading), true, false, false)
		g.net.tick += 1
		g._shift_origin()


## The angle from the nose to the way over the ground, right positive.
func true_drift() -> float:
	var nose := Vector2(-b.basis.z.x, -b.basis.z.z)
	return rad_to_deg(nose.angle_to(Vector2(b.vel.x, b.vel.z)))


# --- the sums ------------------------------------------------------------------------------

## The wind triangle against adding the vectors up, for winds and tracks all round the compass.
func sums() -> void:
	var worst := 0.0
	var gap := 0.0
	for from in range(0, 360, 25):
		for speed in [10, 30, 55]:
			var push: Vector2 = -Nav.toward(from) * speed
			for track in range(0, 360, 35):
				var plan: Vector2i = Nav.allow(track, 235, Vector2i(from, speed))
				var over: Vector2 = Nav.toward(plan.x) * 235.0 + push
				worst = maxf(worst, absf(over.angle_to(Nav.toward(track))) * 180 / PI)
				check(absf(over.length() - plan.y) < 1.2, "ground speed on %03d with %03d/%d" % [track, from, speed])
				# The reading this heading gives has to put the real wind on its line.
				var flown: Vector2 = Nav.toward(track) * 235.0
				var reading := {"course": track, "mph": 235, "drift": rad_to_deg(flown.angle_to(flown + push))}
				var line: Array = Nav.drift_line(reading)
				gap = maxf(gap, absf((Nav.toward(from) * speed - line[0]).cross(line[1])))
	print("WIND sums: track within %.2f deg, wind within %.3f mph of its line" % [worst, gap])
	check(worst < 0.7 and gap < 0.01, "the wind triangle and the drift lines")
	check(Nav.allow(168, 235, Vector2i.ZERO) == Vector2i(168, 235), "no wind, nothing to allow for")


# --- the compass ---------------------------------------------------------------------------

func compass() -> void:
	for id in g.Flights.LIST:
		if id != "wind":
			begin(id)
			var off: int = g.flight().get("deviation", 0)      # the star flight's is for the navigator to find
			check(wrapi(g.compass() - g.heading(), -180, 180) == off, "%s starts with the variation set" % id)
	begin("wind")
	check(g.heading() == 301 and g.nav_time() == 0 and g.here() == Vector2.ZERO, "over D.P. at 0800 on 301 true")
	check(is_inf(g.combat.spawn_t), "left alone to work")
	g.view = "cockpit"
	await look()
	var card := rad_to_deg(b.parts.instruments.get_shader_parameter("flight").w)
	check(g.compass() == 311 and absf(wrapf(card - 311, -180, 180)) < 0.6, "no variation set: table and panel both read magnetic, %d and %.1f" % [g.compass(), fposmod(card, 360)])
	sit_at_table()
	key(KEY_SPACE)
	check(g.nav.readings.x == 311, "the log takes down what the compass says, right or wrong")
	click(on_desk(g.desk.KEYS[KEY_BRACKETLEFT]))
	check(g.nav.variation == -1 and g.compass() == 310, "the knob, by mouse")
	for i in 9:
		key(KEY_BRACKETLEFT)
	check(g.nav.variation == Nav.VARIATION and g.compass() == 301, "ten west, as the chart says, reads true")
	check(g.heading() == 301, "setting the compass doesn't turn the aircraft")


# --- the exercise --------------------------------------------------------------------------

## Watch points of the sea cross the eyepiece, and turn the grid until they run along the lines.
## Nothing here asks the game for the drift.
func take_drift(heading: float) -> Dictionary:
	key(KEY_G)
	check(g.seat() == "drift" and not g.desk.visible, "turn round to the drift meter")
	mouse(root.get_visible_rect().get_center())
	var off := INF
	for pass_ in 4:
		await look()
		check(g.cam.global_basis.z.y > 0.999, "the gyro keeps it looking straight down")
		var area := root.get_visible_rect().size
		var marks := []
		var before := []
		for x in [-0.12, 0.0, 0.12]:
			var px: Vector2 = area / 2 + Vector2(x, -0.2) * area.y
			var ray: Vector3 = g.cam.project_ray_normal(px)
			var at: Vector3 = g.cam.global_position - ray * (g.cam.global_position.y / ray.y)
			marks.append(Vector2(at.x + g.ox, at.z + g.oz))
			before.append(px)
		for i in 60:
			fly_tick(heading)
		await look()
		var run := Vector2.ZERO
		for i in marks.size():
			run += g.cam.unproject_position(Vector3(marks[i].x - g.ox, 0, marks[i].y - g.oz)) - before[i]
		check(run.y > 0, "the sea comes down the eyepiece")
		off = wrapf(rad_to_deg(g.drift.line().angle_to(-run)), -180, 180)
		if absf(off) < 0.3:
			break
		slide(Vector2(off / g.drift.TURN, 0))
	check(absf(off) < 0.3, "the grid follows the mouse: %.2f deg out" % off)
	mouse(root.get_visible_rect().get_center(), MOUSE_BUTTON_LEFT, false)
	await shot("eyepiece_%03d" % g.compass())
	var had: int = g.nav.rows.size()
	key(KEY_SPACE)
	key(KEY_G)
	check(g.seat() == "chart" and g.nav.rows.size() == had + 1, "one reading in the log")
	var row: Dictionary = g.nav.rows.back()
	print("WIND %s  heading %03d, drift read %d, really %.1f" % [Nav.clock(row.at), row.course, row.drift, true_drift()])
	check(row.kind == "drift" and row.course == g.compass() and row.mph == roundi(b.speed / 0.44704), "with the time, heading and airspeed")
	check(absf(row.drift - true_drift()) < 1.0, "within a degree")
	return row


func fly_tick(heading: float) -> void:
	b.step(g.net.TICK, stick(heading), true, false, false)
	g.net.tick += 1
	g._shift_origin()


## Draw a leg with the pencil. from: a mark already on the paper.
func leg(from: Vector2, to: Vector2) -> Dictionary:
	key(KEY_P)
	click(g.desk.chart.to_screen(from))
	click(g.desk.chart.to_screen(to))
	return g.nav.rows.back()


## Where the navigator puts himself by the coast: right, to about the width of a pencil mark.
func fix() -> Vector2:
	key(KEY_SPACE)
	key(KEY_F)
	click(g.desk.chart.to_screen(g.here()))
	return g.nav.rows.back().a


func route() -> void:
	var nav = g.nav
	var field: Vector2 = g.Field.CENTRE
	await shot("start")
	key(KEY_T)   # the watch was marked. Go back to joining points
	while g.desk.base != Nav.AUTO:
		key(KEY_T)
	var out := leg(Vector2.ZERO, ANVIL)
	check(out.course == 301 and out.steer == 301 and out.gs == 235 and absi(out.eta - 99) <= 1, "the first leg, in no wind: %03d, %d s" % [out.steer, out.eta])
	await shot("leg")
	fly(30, out.steer)
	await take_drift(out.steer)
	fly(out.eta, out.steer)
	var carried: float = g.here().distance_to(out.b)
	print("WIND first leg, nothing allowed for: %.2f miles from Anvil at %s" % [carried / Nav.MILE, Nav.clock(out.eta)])
	check(carried > 1000.0, "a crosswind carries the uncorrected leg off course")

	# On to Fish Hook by the same still-air sums, and a second reading on the way.
	var second := leg(fix(), HOOK)
	check(second.at == out.eta and second.steer == second.course, "still no wind to allow for")
	key(KEY_W)
	check(g.desk.computer.visible and g.desk.computer.lines().size() == 1, "one line on the computer")
	click(g.desk.computer.to_screen(Vector2(0, 0)))
	check(nav.wind == Vector2i.ZERO, "a calm is not a wind")
	key(KEY_W)
	fly(out.eta + 55, second.steer)
	await take_drift(second.steer)
	key(KEY_W)
	var lines: Array = g.desk.computer.lines()
	check(lines.size() == 2, "two lines on the computer")
	if lines.size() != 2:
		return
	var cross = Geometry2D.line_intersects_line(lines[0][0], lines[0][1], lines[1][0], lines[1][1])
	click(g.desk.computer.to_screen(cross))
	print("WIND found %03d/%d, really %03d/%d" % [nav.wind.x, nav.wind.y, FROM, MPH])
	check(absf(wrapf(nav.wind.x - FROM, -180, 180)) <= 6 and absf(nav.wind.y - MPH) <= 4, "the wind, from two readings")
	await shot("computer")
	check(nav.find_row(out.id).steer == 301 and nav.find_row(second.id).gs == 235, "legs already in the log stay as they were worked")

	# The rest of this leg again, and then the way home, each flown by the wind and without it.
	key(KEY_P)
	check(not g.desk.computer.visible, "picking up the pencil puts the computer away")
	var again := leg(fix(), HOOK)
	check(again.gs > 245, "the wind goes into the next leg: track %03d, steer %03d, %d mph" % [again.course, again.steer, again.gs])
	check(again.eta == again.at + Nav.duration(again.b - again.a, again.gs), "and into its time")
	key(KEY_C)
	check(nav.order == again.id and Nav.instruction(again, again.at).contains("%03d°" % again.steer), "the pilot is told what to steer, not the track")
	var short := twice(again, "the rest of the second leg")
	check(short.x < 0.25 and short.x < short.y / 2.5, "two readings improve the second leg")
	# A turn this wide carries the aircraft a mile or more, so plot the long leg after rolling out.
	var rough := leg(fix(), field)
	fly(rough.at + 50, rough.steer)
	var home := leg(fix(), field)
	check(home.steer > home.course + 4, "into wind: track %03d, steer %03d" % [home.course, home.steer])
	key(KEY_C)
	await shot("home")
	var far := twice(home, "the way home")
	check(far.x < 0.4 and far.x < far.y / 2.5, "and the way home")


## Fly a leg for the time and heading the navigator worked out, and from the same place by the sums
## for still air. Gives the miles each came out from its end, and leaves the aircraft after the first.
func twice(row: Dictionary, what: String) -> Vector2:
	var state: Array = b.pack_state(g.ox, g.oz)
	var began: int = g.net.tick
	var out := Vector2.ZERO
	for i in [1, 0]:
		b.unpack_state(state, g.ox, g.oz)
		g.net.tick = began
		if i == 1:
			fly(row.at + Nav.duration(row.b - row.a, row.mph), row.course)
		else:
			fly(row.eta, row.steer)
		out[i] = g.here().distance_to(row.b) / Nav.MILE
	print("WIND %s, track %03d: steering %03d at %d mph ends %.2f miles out. In still-air terms, %.2f" % [what, row.course, row.steer, row.gs, out.x, out.y])
	return out


# --- what has to be refused ----------------------------------------------------------------

func refused() -> void:
	var nav = g.nav
	var net = g.net
	var had: int = nav.rows.size()
	var wind: Vector2i = nav.wind
	for bad in [["drift", Vector2.ZERO, 41], ["drift", Vector2.ZERO, -41], ["wind", Vector2(NAN, 3), 0], ["wind", Vector2(900, 0), 0], ["variation", Vector2.ZERO, 7]]:
		net.request_nav(bad[0], bad[1], Vector2.ZERO, bad[2])
		net.drain()
	check(nav.rows.size() == had and nav.wind == wind and nav.variation == Nav.VARIATION, "off the scale, off the disc, more than a click of the knob")
	net._on_nav(77, nav.epoch, 9999, "wind", Vector2(5, 5), Vector2.ZERO, 0, 0)
	check(nav.wind == wind, "only the navigator notes the wind")
	# Everything a late joiner needs is in the notebook.
	var copy = Nav.new()
	copy.unpack(bytes_to_var(var_to_bytes(nav.pack())))
	check(copy.wind == nav.wind and copy.variation == nav.variation and copy.rows == nav.rows, "the notebook travels whole")
	# A reading has no place on the chart, so nothing there can catch on it.
	var spot: Vector2 = g.desk.chart.point(Vector2.ZERO)
	check(nav.rows.all(func(r): return r.kind != "drift" or g.desk.chart.nearest(spot) != r.id), "no reading lies at D.P.")
	key(KEY_E)
	var reading: int = 0
	for i in nav.rows.size():
		if nav.rows[i].kind == "drift":
			reading = i
	while reading < g.desk._first():
		key(KEY_PAGEUP)
	click(g.desk.get_global_transform_with_canvas() * (g.desk.LOG.position + Vector2(20, 27 * (reading - g.desk._first()) + 13)))
	check(nav.rows.size() == had - 1 and g.desk.computer.lines().size() == 1, "strike a bad reading and its line goes too")
	key(KEY_W)
	key(KEY_ESCAPE)
	check(not g.desk.computer.visible and nav.wind == wind, "Esc puts the computer away and keeps the wind")
	key(KEY_W)
	click(g.desk.computer.to_screen(Vector2(3, 3)), MOUSE_BUTTON_RIGHT)
	check(nav.wind == Vector2i.ZERO, "rub the wind out")
	await shot("computer_one")
	g.restart()
	check(nav.rows.is_empty() and nav.wind == Vector2i.ZERO and nav.variation == 0 and g.heading() == 301, "the exercise starts over as it began")
	check(not g.desk.computer.visible, "with the computer put away")


## The first tutorial is about still air, and its instructions don't know these tools.
func lesson() -> void:
	g._return_to_title()
	g._start_lesson()
	g._place_at(g.STATIONS[g.NAV].exit, 0)
	g.mode = "walk"
	g.owners[0] = 0
	g._walk(g.net.TICK)
	key(KEY_E)
	for k in [KEY_G, KEY_W, KEY_BRACKETLEFT]:
		key(k)
	check(g.seat() == "chart" and not g.desk.computer.visible and g.nav.variation == Nav.VARIATION, "the tutorial keeps to its own tools")


# --- the sea as drawn ----------------------------------------------------------------------

func sea() -> void:
	g.choose("wind")
	g.start_game()
	key(KEY_X)
	g._place_at(g.STATIONS[g.NAV].exit, 0)
	for i in 20:
		await physics_frame
	key(KEY_E)
	for i in 20:
		await physics_frame
	key(KEY_G)
	check(g.seat() == "drift", "at the drift meter")
	for i in 90:
		await process_frame
	g.hud.visible = false    # only the sea
	await process_frame
	var first := await picture()
	var frames := 120
	var drift := 0.0
	for i in frames - 1:
		await process_frame
		drift += true_drift() / (frames - 1)
	var then := await picture()
	var size := first.get_size()
	var metres: float = 2.0 * g.cam.global_position.y * tan(deg_to_rad(g.cam.fov / 2)) / size.y
	var run := travel(foam(first), foam(then), size)
	var seen := rad_to_deg(atan2(-run.x, run.y))
	var pace := run.length() * metres * 60.0 / frames
	var over := Vector2(b.vel.x, b.vel.z).length()
	print("WIND SEA foam passes at %.1f deg of drift and %.1f m/s. The aircraft makes %.1f deg and %.1f m/s over the ground" % [seen, pace, drift, over])
	check(absf(seen - drift) < 0.6, "the foam lies still on the water, across the track")
	check(absf(pace - over) < 1.5, "and along it")


func picture() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


## Pixels much brighter than the sea round them and nearly grey.
func foam(image: Image) -> PackedVector2Array:
	var sum := 0.0
	var n := 0
	for y in range(0, image.get_height(), 8):
		for x in range(0, image.get_width(), 8):
			sum += image.get_pixel(x, y).get_luminance()
			n += 1
	var out := PackedVector2Array()
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			if c.get_luminance() > sum / n + 0.16:
				out.append(Vector2(x, y))
	return out


## The shift that lays most of one picture's foam on the next one's: coarsely first, then to a pixel.
func travel(a: PackedVector2Array, c: PackedVector2Array, size: Vector2i) -> Vector2:
	print("WIND SEA foam covers %.1f%% and %.1f%% of the two pictures" % [100.0 * a.size() / (size.x * size.y), 100.0 * c.size() / (size.x * size.y)])
	check(a.size() > 2000 and c.size() > 2000, "enough foam to go by")
	var best := Vector2.ZERO
	for step: int in [4, 1]:
		var wide := Vector2i(size.x / step + 1, size.y / step + 1)
		var there := PackedByteArray()
		there.resize(wide.x * wide.y)
		for p in c:
			there[int(p.y) / step * wide.x + int(p.x) / step] = 1
		var reach := Rect2i(-20, 15, 41, 36) if step == 4 else Rect2i(Vector2i(best) - Vector2i(6, 6), Vector2i(13, 13))
		var most := -1
		var pick := Vector2i.ZERO
		for dy in range(reach.position.y, reach.end.y):
			for dx in range(reach.position.x, reach.end.x):
				var hits := 0
				for i in range(0, a.size(), 3):
					var x := int(a[i].x) / step + dx
					var y := int(a[i].y) / step + dy
					if x >= 0 and y >= 0 and x < wide.x and y < wide.y:
						hits += there[y * wide.x + x]
				if hits > most:
					most = hits
					pick = Vector2i(dx, dy)
		best = Vector2(pick * step)
	return best
