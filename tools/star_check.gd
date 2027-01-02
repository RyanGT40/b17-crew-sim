extends SceneTree
## Star sights, from the sky to the chart. The stars are checked against the US Naval Observatory's figures
## for the same night. Then a scripted navigator holds a star in the sextant's bubble with the mouse, going
## only by where it is drawn, works his sights, and flies home by them across open sea in the dark.
##
##     godot --headless --path . --fixed-fps 60 -s res://tools/star_check.gd
##
## Omit --headless for pictures, and to have the stars looked for on the screen itself.
const Nav = preload("res://scripts/navigation.gd")
const Almanac = preload("res://scripts/almanac.gd")
const Field = preload("res://scripts/field.gd")
## Height and bearing, in degrees, from aa.usno.navy.mil/data/celnav for 13 April 1944: seconds after
## midnight, latitude and longitude, and what is up there. Without refraction.
const OBSERVATORY := [
	[7200, Vector2(50, -20), {"VEGA": Vector2(42.077, 76.39), "SPICA": Vector2(28.428, 191.82), "DUBHE": Vector2(62.344, 313.37), "ARCTURUS": Vector2(59.424, 176.02), "REGULUS": Vector2(28.589, 254.11), "DENEB": Vector2(28.255, 52.41), "CAPELLA": Vector2(14.221, 328.36), "POLLUX": Vector2(17.796, 292.87), "POLARIS": Vector2(49.002, 0.14), "JUPITER": Vector2(24.692, 266.85)}],
	[8700, Vector2(49.6, -21.4), {"VEGA": Vector2(45.062, 79.10), "SPICA": Vector2(28.027, 197.23), "DUBHE": Vector2(59.790, 313.69), "ARCTURUS": Vector2(59.793, 185.11), "REGULUS": Vector2(25.633, 258.41), "DENEB": Vector2(30.548, 54.90), "CAPELLA": Vector2(12.301, 331.48), "POLLUX": Vector2(14.773, 296.31), "POLARIS": Vector2(48.613, 0.26), "JUPITER": Vector2(21.560, 270.77)}],
	[9600, Vector2(50.4, -18.7), {"VEGA": Vector2(49.285, 84.26), "SPICA": Vector2(25.817, 204.01), "DUBHE": Vector2(57.317, 313.03), "ARCTURUS": Vector2(58.224, 196.60), "REGULUS": Vector2(21.407, 263.30), "DENEB": Vector2(34.461, 58.83), "CAPELLA": Vector2(11.165, 335.59), "POLLUX": Vector2(11.504, 300.64), "POLARIS": Vector2(49.438, 0.44), "JUPITER": Vector2(17.457, 275.36)}],
	[11400, Vector2(49.9, -20.3), {"VEGA": Vector2(53.035, 87.86), "SPICA": Vector2(24.531, 210.25), "DUBHE": Vector2(54.226, 314.26), "ARCTURUS": Vector2(57.276, 207.03), "REGULUS": Vector2(17.663, 268.13), "DENEB": Vector2(37.508, 61.69), "CAPELLA": Vector2(9.256, 339.54), "POLLUX": Vector2(8.045, 304.90), "POLARIS": Vector2(48.972, 0.58), "JUPITER": Vector2(13.632, 279.90)}],
]

const SABLE := Vector2(4800, 1200)
const ROUND := ["DUBHE", "SPICA", "VEGA"]      # a third of the way round the sky from each other
const LAG := 15                                # ticks between seeing the star move and moving the mouse
const SHAKE := 0.06                            # degrees he misses the middle of the bubble by, as often as not

var g
var b
var failures := 0
var where := {}          # the aircraft's real place at each second, for marking his work afterwards
var hand := RandomNumberGenerator.new()
var seen_at := Vector2.ZERO


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", what)


static func apart(a: float, c: float) -> float:
	return absf(wrapf(a - c, -180, 180))


func miles(a: Vector2, c: Vector2) -> float:
	return a.distance_to(c) / Nav.MILE


func _initialize() -> void:
	await process_frame
	# Only the scripted crew drives this window. Capturing the OS pointer can deliver a late
	# motion between centring the star and reading its pixels. root.push_input() still works.
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_input_event_callback(func(_event: InputEvent): pass, root.get_window_id())
	else:
		root.content_scale_size = Vector2i(1280, 720)
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	sky()
	g = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(g)
	g.inputs.real_mouse = false
	b = g.bomber
	hand.seed = 1944
	while g.field.height(Vector2.ZERO) == 0.0:   # the coast is still being made
		await process_frame
	if DisplayServer.get_name() != "headless":
		await nightfall()
		await portrait()
	sums()
	hung()
	await route()
	await drawn()
	refused()
	print("STAR failures=%d" % failures)
	quit(1 if failures else 0)


# --- hands and eyes ------------------------------------------------------------------------

func key(k: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.pressed = true
	root.push_input(e, true)
	g.net.drain()


func click(p: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = p
		e.pressed = down
		root.push_input(e, true)
		g.net.drain()


func on_chart(world: Vector2) -> Vector2:
	return g.desk.chart.to_screen(world)


func shot(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	b.reset_physics_interpolation()
	await physics_frame
	await physics_frame
	await process_frame
	g._camera(1.0)
	g._world()
	g.desk.refresh()
	g.sextant.refresh()
	g.hud.queue_redraw()
	for i in 12:
		await process_frame
	await keep(label)


func keep(label: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots"))
	check(root.get_texture().get_image().save_png("res://_shots/star_" + label + ".png") == OK, "save " + label)


func begin() -> void:
	g.choose("stars")
	g.start_game()
	g.orders.hide()
	g.set_physics_process(false)
	g.set_process(false)
	where.clear()


func sit_at_table() -> void:
	key(KEY_X)
	g._place_at(g.STATIONS[g.NAV].exit, 0)
	g._walk(g.net.TICK)
	key(KEY_E)
	check(g.seat() == "chart", "sit down at the table")


## The autopilot flies, as it does with nobody in the pilot's seat, or he does.
func fly_tick(stick := Vector4.ZERO, manual := false) -> void:
	b.step(g.net.TICK, stick, manual)
	g.net.tick += 1
	g._shift_origin()
	b.hang(g.net.TICK)
	g.sextant.tick()
	where[g.nav_time()] = g.here()


func work(seconds: float) -> void:
	for i in maxi(1, roundi(seconds * 60)):
		fly_tick()


## Walk to the cockpit, bring it round until the compass reads what the log says, and walk back.
func turn_to(reading: int) -> void:
	work(20.0)
	for i in 60 * 60:
		var off := wrapf(reading - rad_to_deg(atan2(-b.basis.z.x, b.basis.z.z)) - g.compass_error(), -180, 180)
		if absf(off) < 0.4 and absf(b.basis.x.y) < 0.01:
			break
		var bank := clampf(off / 12.0, -1.0, 1.0) * deg_to_rad(22)
		var leaning := -atan2(b.basis.x.y, b.basis.y.y)
		var climb := clampf((3400.0 - b.position.y) / 580.0, -0.08, 0.08)
		fly_tick(Vector4(clampf((climb + b.incidence() + b.basis.z.y) * 5.0, -1, 1), 0, clampf((leaning - bank) * 2.7, -1, 1), 0), true)
	b.autopilot = false
	check(apart(g.compass(), reading) <= 1, "steady on %03d by the compass" % reading)
	work(20.0)


# --- the parts by themselves ---------------------------------------------------------------

## The almanac and the drawn stars against the Observatory.
func sky() -> void:
	var worst := 0.0
	var turned := 0.0
	for row in OBSERVATORY:
		var at: Vector2 = Almanac.ground(row[1])
		check(Almanac.place(at).distance_to(row[1]) < 1e-4, "a place on the chart and back: %s" % Almanac.place(at))
		for body in row[2]:
			var seen: Vector2 = Almanac.sight(body, at, row[0])
			var said: Vector2 = row[2][body]
			worst = maxf(worst, 60.0 * absf(seen.x - said.x))
			turned = maxf(turned, apart(seen.y, said.y) * cos(deg_to_rad(said.x)))
			# The same again the way the stars are drawn, by turning the whole sky.
			var drawn: Vector3 = Almanac.frame(at, row[0]) * Almanac.toward(body)
			check(absf(Almanac.seen(drawn).x - seen.x) < 0.005 and apart(Almanac.seen(drawn).y, seen.y) * cos(deg_to_rad(seen.x)) < 0.005, "%s is drawn where the almanac has it" % body)
	print("STAR heights within %.1f minutes of arc of the Naval Observatory's, bearings within %.2f degrees" % [worst, turned])
	check(worst < 1.0 and turned < 0.02, "the sky of 13 April 1944")


## A sight worked with no error in it has to put its line through the aircraft, wherever the navigator
## thought he was when he worked it.
func sums() -> void:
	check(Nav.middle([40, 10, 30, 2000, 20]) == 30 and Nav.middle([10, 20]) == 15 and Nav.middle([]) == 0, "the middle mark, whatever the worst of them are")
	Nav.hour = 2
	var at := Vector2(-61000, -24000)
	var when := 700
	var worst := 0.0
	var wrong := INF
	for name in ROUND + ["ARCTURUS", "REGULUS", "POLARIS"]:
		var height := roundi(60.0 * Almanac.sight(name, at, Nav.hour * 3600.0 + when).x)
		for off in [Vector2.ZERO, Vector2(33000, 34000), Vector2(-50000, 20000), Vector2(0, -60000)]:
			var row := {"kind": "sight", "star": Almanac.names().find(name), "height": height, "a": at + off, "at": when, "shift": Vector2.ZERO}
			var line: Array = Nav.line(row)
			worst = maxf(worst, absf((at - line[0]).cross(line[1])) / Nav.MILE)
			if name == "REGULUS":     # when it was Jupiter all along
				row.height = roundi(60.0 * Almanac.sight("JUPITER", at, Nav.hour * 3600.0 + when).x)
				wrong = minf(wrong, absf(Nav.worked(row).x) / Nav.MILE)
	print("STAR a sight without error passes within %.1f miles, worked from up to 37 miles out. Jupiter taken for Regulus: %d miles out" % [worst, wrong])
	check(worst < 1.2, "a line goes through the aircraft whatever he assumed")
	check(wrong > 150.0, "the wrong star is far enough out to notice")


## How the bubble swings with the autopilot flying, and what a run of marks makes of it.
func hung() -> void:
	begin()
	work(60.0)
	var off := []
	for i in 600:
		work(1.0)
		var up: Vector3 = -b.plumb
		off.append(60.0 * rad_to_deg(up.dot(b.basis.x)) + 60.0 * rad_to_deg(Vector3.UP.dot(-b.basis.x)))
	var spread := func(run: int) -> Array:
		var mids := []
		for i in range(0, off.size() - run, 7):
			var part: Array = off.slice(i, i + run)
			part.sort()
			mids.append(absf(part[run / 2]))
		mids.sort()
		return [mids[mids.size() / 2], mids[mids.size() * 95 / 100]]
	var one: Array = spread.call(1)
	var half: Array = spread.call(30)
	var full: Array = spread.call(60)
	var two: Array = spread.call(120)
	print("STAR the bubble is out by %.0f' as often as not, and by %.0f' one time in twenty. Over 30 s the middle mark is %.0f' (%.0f'), over 1 min %.0f' (%.0f'), over 2 min %.0f' (%.0f')" % [one[0], one[1], half[0], half[1], full[0], full[1], two[0], two[1]])
	check(one[1] > 20.0 and one[1] < 100.0, "a single look is out by what the books say, 30 to 100 minutes at the most")
	check(two[1] < 0.4 * one[1] and full[1] < one[1], "and a run of marks is better")
	# In a steady turn a plumb line hangs square to the wings, so a sight is worthless.
	for i in 60 * 20:
		var lean := -atan2(b.basis.x.y, b.basis.y.y)
		fly_tick(Vector4((b.incidence() + b.basis.z.y) * 5.0, 0, clampf((lean - 0.35) * 2.7, -1, 1), 0), true)
	var wings := rad_to_deg(acos(b.basis.y.y))
	var off_square := rad_to_deg(b.plumb.angle_to(-b.basis.y))
	check(wings > 15.0 and off_square < 4.0, "in a turn down is square to the wings: banked %.0f°, and the bubble is %.0f° from square" % [wings, off_square])


# --- a flight by the stars -----------------------------------------------------------------

## Where the star is drawn against the middle of the bubble, in degrees right and up.
func look_at_star(name: String) -> Vector2:
	g.sextant.camera(Transform3D(b.basis, b.position))    # a loop of ticks in one frame has nothing to interpolate
	g._world()
	var way: Vector3 = g.cam.global_basis.inverse() * (g.night._stars.global_basis * Almanac.toward(name))
	return Vector2(rad_to_deg(atan2(way.x, -way.z)), rad_to_deg(atan2(way.y, -way.z)))


## Keep it in the middle with the mouse, for so many seconds. He moves four times a second, at where it was
## a quarter of a second before, and never quite to the middle.
func follow(name: String, seconds: float) -> void:
	var step: float = g.sextant.TURN[g.sextant.tool]
	for i in roundi(seconds * 60):
		if i % LAG == 0:
			var by := (seen_at * 0.7 + Vector2(hand.randfn(0, SHAKE), hand.randfn(0, SHAKE))) / step
			g.inputs.look(Vector2(roundf(by.x), -roundf(by.y)))
			seen_at = look_at_star(name)
		fly_tick()


func choose_star(name: String) -> void:
	if not g.desk.card.visible:
		key(KEY_S)
	check(g.desk.card.visible and g.seat() == "chart", "the star card")
	var i: int = Almanac.names().find(name)
	var all: Dictionary = g.desk.card._choices()
	check(all.has(i), "%s is on the card" % name)
	for other in all:      # a planet is listed for as long as it's up
		var least := 8.0 if other < Almanac.STARS.size() else -1.0
		check(Almanac.sight(Almanac.names()[other], g.here(), g.almanac_time()).x > least, "%s is too low to be on the card" % Almanac.names()[other])
	click(g.desk.get_global_transform_with_canvas() * (all[i].get_center() + g.desk.MAP.position))
	check(g.sextant.star == i, "%s picked by clicking on it" % name)
	work(4.0)


## Up to the dome, the sextant to his eye, and a run of marks. Gives the log's new row.
func shoot(name: String, seconds: float) -> Dictionary:
	choose_star(name)
	if name == "VEGA":
		await shot("card")
	key(KEY_A)
	check(g.seat() == "dome", "up in the astrodome")
	hints("dome")
	key(KEY_F)
	check(g.seat() == "sextant", "the sextant to his eye")
	hints("sextant")
	seen_at = look_at_star(name)
	check(seen_at.length() < 6.0, "%s is in the eyepiece when he looks where the card says: %.1f° off" % [name, seen_at.length()])
	follow(name, 8.0)
	key(KEY_SPACE)
	check(g.sextant.running, "the pencil runs")
	var began: int = g.nav_time()
	follow(name, seconds)
	if name == ROUND[0]:
		await shot("sextant")
	var marks: Array = g.sextant.marks.duplicate()
	key(KEY_SPACE)
	var row: Dictionary = g.nav.rows.back()
	check(row.kind == "sight" and row.star == Almanac.names().find(name) and row.height == Nav.middle(marks), "%s goes in the log with its middle mark" % name)
	check(absi(row.at - (began + roundi(seconds / 2.0))) <= 1, "timed in the middle of the run, which began at %s: %s" % [Nav.clock(began), Nav.clock(row.at)])
	if not where.has(row.at):
		check(false, "a sight timed when he wasn't flying: %d" % row.at)
		return row
	var truth := 60.0 * Almanac.sight(name, where[row.at], Nav.hour * 3600.0 + row.at).x
	print("STAR %s %s %s, %+.0f' from the truth. %d marks ran from %+.0f' to %+.0f'" % [Nav.clock(row.at), name, Almanac.angle(row.height), row.height - truth, marks.size(), marks.min() - truth, marks.max() - truth])
	check(absf(row.height - truth) < 12.0, "%s's height is good enough to use" % name)
	return row


## Every control that the line of keys mentions has to be one that this seat has, on the keyboard and on a pad.
## The card is worked from the last fix or estimate, carried on by the compass and the airspeed.
func reckoned(from: Vector2, at: int) -> void:
	var now: int = g.nav_time()
	var by: Vector2 = from + Nav.toward(g.compass()) * roundi(b.speed / 0.44704) * Nav.MILE / 3600.0 * (now - at)
	var off := miles(g.nav.reckon(now, g.compass(), roundi(b.speed / 0.44704)), by)
	check(off < 0.5, "the card is worked for where he thinks he is: %.1f miles off" % off)


func hints(here: String) -> void:
	for pad in [false, true]:
		g.sticks.on_pad = pad
		for name in RegEx.create_from_string("{(\\w+)}").search_all(g.hints_text() + g.sextant._advice()):
			check(g.Seats.seat_of(here, name.get_string(1)) != "", "%s: no control called %s" % [here, name.get_string(1)])
		# The lettering grows with the height of the window, so a window of 4 by 3 has the least room for it.
		for line in [[g.hints_text(), 15], [g.sextant._advice(), 17]]:
			var wide: float = g.glyphs.width(g.hud._font, line[0], line[1])
			check(wide < 940.0, "%s: '%s' is %.0f wide, of 960" % [here, g.glyphs.plain(line[0]), wide])
	g.sticks.on_pad = false


## Turn the astrocompass until the star stands between its lines, and set the compass by what it says.
func check_compass(name: String) -> void:
	choose_star(name)
	key(KEY_A)
	key(KEY_C)
	check(g.seat() == "astro", "the astrocompass")
	hints("astro")
	for i in 12:
		var off := look_at_star(name)
		g.inputs.look(Vector2(roundf((off.x / cos(deg_to_rad(g.sextant.height)) + hand.randfn(0, 0.2)) / g.sextant.TURN.astro), 0))
		work(0.5)
	await shot("astrocompass")
	var said: int = g.sextant.true_heading()
	var really: float = fposmod(rad_to_deg(atan2(-b.basis.z.x, b.basis.z.z)), 360.0)
	print("STAR by %s the true heading is %03d°, and it is %05.1f°. The compass reads %03d°" % [name, said, really, g.compass()])
	check(apart(said, really) < 2.0 and apart(g.compass(), really) > 4.0, "the astrocompass finds the compass out")
	for i in 20:
		var by := wrapi(said - g.compass(), -180, 180)
		if by == 0:
			break
		key(KEY_BRACKETRIGHT if by > 0 else KEY_BRACKETLEFT)
	check(absi(g.compass_error()) <= 2, "and puts it right, to %d°" % g.compass_error())
	key(KEY_C)
	check(g.seat() == "dome", "the astrocompass put away")


## Somewhere on a line that is clear of everything else, to take hold of it.
func hold_of(id: int) -> Vector2:
	var line: Array = Nav.line(g.nav.find_row(id))
	for reach in range(0, 76000, 1000):
		for way in [1, -1]:
			var p: Vector2 = line[0] + line[1] * reach * way
			var spot: Vector2 = g.desk.chart.point(p)
			if Rect2(20, 20, 730, 480).has_point(spot) and g.desk.chart.nearest_line(spot) == id:
				return on_chart(p)
	check(false, "nowhere to take hold of line %d" % id)
	return Vector2.INF


## Lay three sights from where he thinks he is, bring the first two up to the last, and circle where they cross.
func cross(taken: Array) -> Dictionary:
	key(KEY_A)
	key(KEY_B)
	check(g.seat() == "chart" and g.desk.tool == KEY_B, "down at the table with the line tool")
	var nav = g.nav
	for id in taken:
		click(on_chart(nav.reckon(g.nav_time(), g.compass(), 195)))
		check(nav.find_row(id).a.is_finite(), "line %d laid" % id)
		work(3.0)
	for id in taken.slice(0, -1):
		click(hold_of(id))
		check(nav.find_row(id).to == nav.find_row(taken.back()).at, "line %d brought up" % id)
		work(3.0)
	# The point nearest to all of them, which is what the eye picks out of the small triangle.
	var xx := 0.0
	var xy := 0.0
	var yy := 0.0
	var right := Vector2.ZERO
	for id in taken:
		var line: Array = Nav.line(nav.find_row(id))
		var n: Vector2 = line[1].orthogonal()
		xx += n.x * n.x
		xy += n.x * n.y
		yy += n.y * n.y
		right += n * n.dot(line[0])
	var det := xx * yy - xy * xy
	var middle := Vector2(yy * right.x - xy * right.y, xx * right.y - xy * right.x) / det
	key(KEY_F)
	check("cross" in g.desk._hint(), "the fix tool says what to circle: %s" % g.desk._hint())
	await shot("cross_%d" % nav.rows.size())
	click(on_chart(middle))
	work(3.0)
	var mark: Dictionary = nav.rows.back()
	check(mark.kind == "fix" and mark.at == nav.find_row(taken.back()).at, "a fix, timed by the last sight")
	return mark


func leg(from: Vector2, to: Vector2) -> Dictionary:
	key(KEY_P)
	click(on_chart(from))
	click(on_chart(to))
	return g.nav.rows.back()


## The red light itself, through whatever cloud is in the way, and near enough to carry.
func sees_light() -> bool:
	return g.here().distance_to(Field.CENTRE) < 35000.0 and g.in_sight(b.position, Vector3(Field.CENTRE.x - g.ox, 11, Field.CENTRE.y - g.oz))


## Fly on until the light has been in sight for long enough to read its letters. Gives how far off it was.
func look_out(until: int) -> float:
	var held := 0
	while g.nav_time() < until:
		fly_tick()
		if g.net.tick % 30 == 0:
			held = held + 1 if sees_light() else 0
			if held >= 16:
				return miles(g.here(), SABLE)
	return INF


func route() -> void:
	begin()
	var nav = g.nav
	check(g.weather.night and g.seat() != "chart" and nav.rows.size() == 1, "a night flight, with an estimate in the log")
	var land := 0
	for x in range(-120, -20):
		for z in range(-60, 40):
			land += 1 if g.field.height(Vector2(x, z) * 1000.0) > 0.70 else 0
	check(land == 0 and g.field.height(SABLE) > 0.71, "nothing but sea for 40 miles round, and Sable where it was: %d" % land)
	work(25.0)     # the walk forward
	sit_at_table()
	await shot("table")
	var estimate: Dictionary = nav.rows[0]
	check(Nav.clock(0) == "02:00:00", "it begins at two in the morning: %s" % Nav.clock(0))
	reckoned(estimate.a, 0)
	var taken := []
	for name in ROUND:
		taken.append((await shoot(name, 70.0)).id)
		key(KEY_A)
	await check_compass("VEGA")
	var first: Dictionary = await cross(taken)
	var truth: Vector2 = where[first.at]
	var miss := miles(first.a, truth)
	var guess := miles(estimate.a + Nav.toward(79) * 195 * Nav.MILE / 3600 * first.at, truth)
	print("STAR %s the fix is %.1f miles out. The estimate was %.1f" % [Nav.clock(first.at), miss, guess])
	check(miss < 10.0 and guess > 20.0, "three stars find the bomber")
	reckoned(first.a, first.at)

	# Home from there, allowing for the time it takes to walk aft and turn.
	var ahead: Vector2 = nav.carry({"course": 79, "mph": 195, "at": first.at}, g.nav_time() + 50)
	var start: Vector2 = first.a + ahead
	var home := leg(start, SABLE)
	check(home.kind == "leg", "a leg to Sable")
	key(KEY_C)
	check(nav.order == home.id, "called to the pilot")
	await shot("home")
	turn_to(home.steer)
	var found := look_out(home.eta + 240)
	print("STAR steering %03d°, at %s, %s by the log's time for Sable: its light, %s" % [roundi(home.steer), Nav.clock(g.nav_time()), Nav.clock(home.eta), "%.1f miles off" % found if found < INF else "never seen"])
	check(found < 25.0, "home by the stars")
	if DisplayServer.get_name() != "headless":
		g.mode = "pilot"        # as the pilot sees it
		g.view = "cockpit"
		var off: Vector3 = Vector3(Field.CENTRE.x - g.ox, 0, Field.CENTRE.y - g.oz) - b.position
		g.cl_yaw = wrapf(atan2(-off.x, -off.z) - atan2(b.basis.z.x, b.basis.z.z), -PI, PI)
		g.cl_pitch = -0.10
		g.dragging = true
		while not g.field.flashing(b._t):
			fly_tick()
		await shot("light")
		g.dragging = false
		g.mode = "nav"

	# And with nothing but the estimate, which the compass fits only because it is wrong.
	begin()
	var closest := INF
	var lost := false
	while g.nav_time() < 2400:
		fly_tick()
		if g.net.tick % 30 == 0:
			closest = minf(closest, miles(g.here(), SABLE))
			lost = lost or sees_light()
	print("STAR flying on by the estimate they pass %.0f miles from Sable, and %s its light" % [closest, "see" if lost else "never see"])
	check(closest > 24.0 and not lost, "without the stars they'd never find it")


# --- the screen itself ----------------------------------------------------------------------

## With a display, the brightest thing in the middle of the eyepiece has to be the star, there and not
## somewhere near it. Then from below the cloud, there has to be nothing.
func drawn() -> void:
	begin()
	sit_at_table()
	var hidden := 0
	for name in ROUND:
		choose_star(name)
		key(KEY_A)
		key(KEY_F)
		for i in 8:
			var off := look_at_star(name)
			g.sextant.yaw += off.x / cos(deg_to_rad(g.sextant.height))
			g.sextant.height += off.y
		# Four seconds between the sky's clock and the watch would put his line a mile out.
		var shown: Vector2 = Almanac.seen(g.night._stars.global_basis * Almanac.toward(name))
		var tabled: Vector2 = Almanac.sight(name, g.here(), g.almanac_time())
		var out := 60.0 * Vector2(shown.x - tabled.x, apart(shown.y, tabled.y) * cos(deg_to_rad(tabled.x))).length()
		check(out < 0.5, "the sky is %.1f' from where the watch and the tables have %s" % [out, name])
		if DisplayServer.get_name() != "headless":
			await shot("drawn_%s" % name.to_lower())
			var at := await brightest()
			var wide: float = root.size.y * g.sextant.EYE / (g.sextant.FIELD / 2.0)     # pixels to a degree
			print("STAR %s is drawn %.1f' from the middle of the bubble" % [name, 60.0 * at.x / wide])
			check(at.x / wide < 0.025 and at.y > 0.25, "%s is where the sums put it: %s" % [name, at])
		key(KEY_A)
	# From low down, where cloud has to shut out some of the sky and not the rest: by its own sums, and on the screen.
	var places := {}
	for i in 40:
		var eye := Vector3(900.0 * i, 700, 500.0 * i)
		var way: Vector3 = Almanac.frame(Vector2(eye.x, eye.z), g.almanac_time()) * Almanac.toward("VEGA")
		var through: float = g.weather.transmission(eye, eye + way * 12000.0, b._t)
		if through < 0.1:
			hidden += 1
		if through < 0.001:
			places["behind a cloud"] = eye
		elif through > 0.999:
			places["in the clear"] = eye
	print("STAR from under the cloud Vega is hidden %d%% of the time" % roundi(100.0 * hidden / 40))
	check(hidden > 4 and hidden < 38 and places.size() == 2, "cloud shuts out the stars, but not all of them")
	if DisplayServer.get_name() != "headless":
		for place in places:
			var shows := await glimpse(places[place], "VEGA")
			print("STAR %s, Vega stands out from what's round it by %.2f" % [place, shows])
			check(shows < 0.04 if place == "behind a cloud" else shows > 0.25, "Vega %s, as drawn: %.2f" % [place, shows])
		var under: Vector3 = b.position + Vector3(g.ox, 0, g.oz) - Almanac.frame(g.here(), g.almanac_time()) * Almanac.toward("VEGA") * 7.0
		var through_him := await glimpse(under, "VEGA", true)
		check(through_him < 0.25, "Vega shines through the aircraft: %.2f" % through_him)


## How much brighter than what's round it the middle of the view is, from a place over the chart, looking at a star.
func glimpse(eye: Vector3, name: String, aircraft := false) -> float:
	g.hud.hide()
	b.visible = aircraft
	for i in 6:
		var way: Vector3 = Almanac.frame(Vector2(eye.x, eye.z), g.almanac_time()) * Almanac.toward(name)
		g.cam.global_position = eye - Vector3(g.ox, 0, g.oz)
		g.cam.fov = 17.0
		g.cam.look_at(g.cam.global_position + way * 100.0)
		g._world()
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var c := image.get_size() / 2
	var all := []
	for y in range(-9, 9):
		for x in range(-9, 9):
			all.append(image.get_pixel(c.x + x, c.y + y).get_luminance())
	all.sort()
	g.hud.show()
	b.show()
	return all.back() - all[all.size() / 2]


## The bomber from outside by moonlight, the picture at the head of the guide.
func portrait() -> void:
	begin()
	g.hud.hide()
	g._camera(1.0)
	for i in 30:
		g.cam.fov = 50.0
		g.cam.look_at_from_position(b.global_transform * Vector3(-26, 9, 34), b.global_transform * Vector3(0, 1, -3))
		g._world()
		await process_frame
	await keep("night")
	g.hud.show()


## The sea takes its light from the sky's reflections, which are slow to work out. Nothing of the title screen's day
## may be left in it when the flight begins.
func nightfall() -> void:
	for i in 30:
		await process_frame
	g.choose("stars")
	g.start_game()
	g.hud.hide()
	g.orb_pitch = 0.5
	var sea := []
	for i in 40:
		await process_frame
		await RenderingServer.frame_post_draw
		if i in [0, 3, 39]:
			var image := root.get_texture().get_image()
			var sum := 0.0
			for x in 20:
				for y in 5:
					sum += image.get_pixel((2 * x + 1) * image.get_width() / 40, image.get_height() * (31 + 2 * y) / 40).get_luminance()
			sea.append(sum / 100.0)
	print("STAR the sea in the first frame of the night %.3f, in the fourth %.3f, and when it has settled %.3f" % sea)
	check(maxf(sea[0], sea[1]) < 1.15 * sea[2] and sea[2] < 0.2, "the night begins dark")
	g._return_to_title()


## How many pixels the brightest spot near the middle is from it, and how bright it is.
func brightest() -> Vector2:
	var image := root.get_texture().get_image()
	var c := Vector2(image.get_size()) / 2.0
	var most := 0.0
	var at := Vector2.ZERO
	var total := 0.0
	for y in range(-9, 9):
		for x in range(-9, 9):
			if Vector2(x + 0.5, y + 0.5).length() > 9.0:     # inside the bubble's own ring
				continue
			var p := image.get_pixel(int(c.x) + x, int(c.y) + y).get_luminance()
			most = maxf(most, p)
			if p > 0.2:
				at += Vector2(x + 0.5, y + 0.5) * p
				total += p
	return Vector2((at / total).length() if total > 0.0 else INF, most)


# --- what the log won't take ----------------------------------------------------------------

func refused() -> void:
	begin()
	sit_at_table()
	var nav = g.nav
	var had: int = nav.rows.size()
	work(30.0)
	for bad in [[999, 1800, 10], [-2, 1800, 10], [3, 5500, 10], [3, -5, 10], [3, 1800, 9999], [3, 1800, -4]]:
		g.net.request_nav("sight", Vector2(bad[0], bad[1]), Vector2.ZERO, bad[2])
		g.net.drain()
	g.net.request_nav("sight", Vector2(NAN, NAN), Vector2.ZERO, 10)
	g.net.drain()
	check(nav.rows.size() == had, "no such star, a height past the zenith, a time that hasn't come")
	g.net.request_nav("sight", Vector2(-1, 1800), Vector2.ZERO, 10)
	g.net.drain()
	check(nav.rows.size() == had + 1 and nav.rows.back().star == -1, "a star he couldn't name does go in")
	var id: int = nav.rows.back().id
	g.net.request_nav("lay", Vector2(-50000, 0), Vector2.ZERO, id)
	g.net.drain()
	check(not nav.find_row(id).a.is_finite(), "and can't be laid until he says what it was")
	key(KEY_B)
	click(on_chart(Vector2(-50000, 0)))
	check(g.desk.card.visible, "the line tool opens the card for it")
	var spica: int = Almanac.names().find("SPICA")
	click(g.desk.get_global_transform_with_canvas() * (g.desk.card._choices()[spica].get_center() + g.desk.MAP.position))
	check(nav.find_row(id).star == spica, "clicking a star names it")
	# A change of mind: its row in the log, with the card open, and then another star.
	var vega: int = Almanac.names().find("VEGA")
	for star in [vega, spica]:
		click(g.desk.get_global_transform_with_canvas() * Vector2(900, 244 + 27 * nav.rows.find(nav.find_row(id)) + 13))
		check(g.desk.card.visible and g.desk.chart.picked == id, "its row in the log picks it")
		click(g.desk.get_global_transform_with_canvas() * (g.desk.card._choices()[star].get_center() + g.desk.MAP.position))
		check(nav.find_row(id).star == star, "and the card changes its name")
	# The next star he picks is the next one to shoot.
	click(g.desk.get_global_transform_with_canvas() * (g.desk.card._choices()[vega].get_center() + g.desk.MAP.position))
	check(nav.find_row(id).star == spica and g.sextant.star == vega, "once only: the next star he picks is one to shoot")
	key(KEY_B)
	click(on_chart(Vector2(-50000, 0)))
	check(nav.find_row(id).a.is_finite(), "and now it goes on the chart")
	check("Spica bears" in g.msg_text, "he is told what it says of his reckoning: %s" % g.msg_text)
	# What his line says is the navigator's business, and nobody else's.
	key(KEY_X)
	g.msg("-")
	nav.apply([nav.revision + 1, "lay", id, Vector2(-50000, 0)])      # as it reaches every other machine
	check(g.msg_text == "-", "nobody who isn't at the table is told: %s" % g.msg_text)
	sit_at_table()
	# Too short a run, and a full log.
	key(KEY_A)
	key(KEY_F)
	key(KEY_SPACE)
	work(4.0)
	had = nav.rows.size()
	key(KEY_SPACE)
	check(nav.rows.size() == had, "four marks aren't a sight")
	key(KEY_SPACE)
	work(20.0)
	key(KEY_A)
	check(nav.rows.size() == had + 1 and g.seat() == "chart", "going down in the middle of a run keeps it")
	while nav.rows.size() < Nav.MAX_ROWS:
		nav.apply([nav.revision + 1, "fix", Vector2.ZERO, Vector2.ZERO, 0, 0, 200, 0])
	key(KEY_A)
	key(KEY_F)
	key(KEY_SPACE)
	check(not g.sextant.running and "Log full" in g.msg_text, "a full log won't start the pencil")
	key(KEY_X)
	check(g.mode == "walk" and not g.nav_dome, "and he can walk away from the dome")
	g.restart()
	check(nav.rows.size() == 1 and nav.variation == Nav.VARIATION, "the exercise starts over as it began")
	# A run that the end of the flight cuts short belongs to that flight.
	for way in ["restart", "title"]:
		sit_at_table()
		choose_star("VEGA")
		key(KEY_A)
		key(KEY_F)
		key(KEY_SPACE)
		work(20.0)
		if way == "restart":
			g.restart()
			g.net.drain()
			check(g.seat() == "chart", "a fresh start puts him back at the table")
		else:
			g._return_to_title()
			check(not g.nav_dome, "the dome is left behind")
			begin()
			sit_at_table()
		check(nav.rows.size() == 1 and not g.sextant.running and g.sextant.marks.is_empty() and g.sextant.star < 0,
			"%s: nothing is left of the last flight's run. The log has %d lines" % [way, nav.rows.size()])
		check(not "Logged" in g.msg_text, "%s: and nothing says it was logged" % way)
	if DisplayServer.get_name() != "headless":
		choose_star("VEGA")
		key(KEY_A)
		key(KEY_ESCAPE)
		check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Esc lets go of the mouse")
		click(root.get_visible_rect().get_center())
		check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and g.seat() == "dome", "a click takes it back, and does no more")
		click(root.get_visible_rect().get_center())
		check(g.seat() == "sextant", "the next one takes up the sextant")
		key(KEY_X)
	# By day there is nothing to see, and the keys do nothing.
	g.choose("cruise")
	g.start_game()
	g.orders.hide()
	sit_at_table()
	key(KEY_A)
	check(g.seat() == "chart", "no astrodome by day")
	key(KEY_S)
	check(not g.desk.card.visible, "nor a star card")
