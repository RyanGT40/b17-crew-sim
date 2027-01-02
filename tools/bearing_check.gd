extends SceneTree
## Finds the bomber over solid cloud the way a navigator does: tunes in the beacons on the radio
## compass, takes their bearings, lays them on the chart, and flies home by where they cross. The
## first fix is on COMP and the second by ear on the loop. Then the same flight on dead reckoning alone.
## Before that, the set by itself, what rain and lightning do to it, and the sums on the paper.
## Omit --headless for pictures.
const Nav = preload("res://scripts/navigation.gd")
const SABLE := Vector2(4800, 1200)
const START := Vector2(-11000, -13000)   # the exercise's secret. Only the checks use it, never the navigator
const TONE := 1020.0
const RATE := 22050

var g
var b
var f          # the radio compass
var beacons := {}
var failures := 0
var course := 95.0
var hover := false   # hold the aircraft still while the navigator works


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
	while g.field.height(Vector2.ZERO) == 0.0:   # the coast is still being made
		await process_frame
	if not g.Flights.LIST.has("bearings") or not "finder" in g:
		check(false, "no bearings exercise, or no radio compass")
	else:
		f = g.finder
		f._noise.seed = 1   # the same static every run
		beacons = f.Beacons.LIST
		receiver()
		weather()
		await paper()
		refused()
		crossed()
		await route()
		lesson()
	print("BEARING failures=", failures)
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


func move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	root.push_input(e, true)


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
	g.drift.refresh()
	g.msg_t = 0.0
	g.hud.queue_redraw()
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots"))
	check(root.get_texture().get_image().save_png("res://_shots/bearing_" + label + ".png") == OK, "save " + label)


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


func put(at: Vector2, heading: float, height := 2400.0) -> void:
	b.position = Vector3(0, height, 0)
	b.basis = Basis(Vector3.UP, -deg_to_rad(heading))
	g.ox = at.x
	g.oz = at.y


func settle(seconds: float) -> void:
	for i in roundi(seconds * 60):
		g.net.tick += 1
		b._t += g.net.TICK
		f.tick(g.net.TICK)


## The dial, without the crank. The keys are tried in paper().
func tune(kc: int) -> void:
	f.band = 0
	f.kc = kc


## A pilot who sees only the gauges: 30 degrees of bank towards a heading, and the height held.
func stick(heading: float) -> Vector4:
	var reads: float = rad_to_deg(atan2(-b.basis.z.x, b.basis.z.z)) + g.compass_error()
	var bank := clampf(wrapf(heading - reads, -180, 180) / 10.0, -1.0, 1.0) * deg_to_rad(30)
	var leaning := -atan2(b.basis.x.y, b.basis.y.y)
	var climb := clampf((2400.0 - b.position.y) / 580.0, -0.08, 0.08)
	return Vector4(clampf((climb + b.incidence() + b.basis.z.y) * 5.0, -1, 1), 0, clampf((leaning - bank) * 2.7, -1, 1), 0)


func fly_tick() -> void:
	b.step(g.net.TICK, stick(course), true, false, false)
	g.net.tick += 1
	g._shift_origin()
	f.tick(g.net.TICK)


## The bomber flies on while the navigator does something that takes this long.
func work(seconds: float) -> void:
	for i in maxi(1, roundi(seconds * 60)):
		fly_tick()


func fly(until: int) -> void:
	while g.nav_time() < until:
		fly_tick()


func miles(a: Vector2, c: Vector2) -> float:
	return a.distance_to(c) / Nav.MILE


func apart(a: float, c: float) -> float:
	return absf(wrapf(a - c, -180, 180))


# --- the set by itself ---------------------------------------------------------------------

## Put the aircraft all round each beacon and compare the needle with where the beacon really is.
func receiver() -> void:
	begin("bearings")
	check(f.way == f.OFF and f.meter() == 0.0, "the set starts switched off")
	var worst := 0.0
	var nulls := 0.0
	var opposite := 0.0
	for name in beacons:
		tune(beacons[name].kc)
		for round_it in range(0, 360, 30):
			for heading in [0, 95, 230]:
				put(beacons[name].at + Nav.toward(round_it) * 11000.0, heading)
				var right := fposmod(round_it + 180.0 - heading, 360.0)
				f.way = f.COMP
				settle(12.0)   # it may have to come right round
				worst = maxf(worst, apart(f.loop, right))
				# By the loop alone it goes quiet twice in a full turn.
				f.way = f.LOOP
				var quiet := []
				var levels := PackedFloat32Array()
				for i in 720:
					f.loop = i * 0.5
					levels.append(f.level())
				for i in 720:
					if levels[i] < levels[posmod(i - 1, 720)] and levels[i] <= levels[(i + 1) % 720]:
						quiet.append(i * 0.5)
				check(quiet.size() == 2, "%s: two nulls in a full turn, not %d" % [name, quiet.size()])
				if quiet.size() == 2:
					opposite = maxf(opposite, absf(apart(quiet[0], quiet[1]) - 180.0))
					nulls = maxf(nulls, minf(apart(quiet[0], right), apart(quiet[1], right)))
	print("BEARING needle on COMP within %.1f deg, nulls on LOOP within %.1f deg, and %.1f deg off opposite" % [worst, nulls, opposite])
	check(worst < 2.5 and nulls < 2.5, "no worse than the real set, which was good to 2.5 degrees")
	check(worst > 0.5, "and not perfect either")
	check(opposite < 4.0, "the two nulls are opposite each other")

	# The bearing is only good with the wings level.
	tune(beacons.MERCER.kc)
	put(beacons.MERCER.at + Nav.toward(0) * 11000.0, 135.0)   # the beacon 45 degrees right of the nose
	f.way = f.COMP
	settle(7.0)
	var level: float = f.loop
	b.basis = b.basis * Basis(Vector3.BACK, deg_to_rad(-30))
	settle(7.0)
	print("BEARING 30 degrees of bank moves a needle at 45 degrees by %.1f" % apart(f.loop, level))
	check(apart(f.loop, level) > 2.5, "a bank spoils it")

	# Nearer is sharper. How much of a turn is lost in the set's own noise?
	f.way = f.LOOP
	var wide := PackedFloat32Array()
	for away in [3000.0, 12000.0, 40000.0]:
		put(beacons.MERCER.at + Nav.toward(0) * away, 180.0)
		var lost := 0.0
		for i in 1800:
			f.loop = -90.0 + i * 0.1
			lost += 0.1 if f.level() < 1.0 else 0.0
		wide.append(lost)
	print("BEARING the null is %.1f deg wide at 2 miles, %.1f at 7 and %.1f at 25" % [wide[0], wide[1], wide[2]])
	check(wide[0] < wide[1] and wide[1] < wide[2] and wide[2] > 15.0 and wide[2] < 60.0, "a strong signal gives a sharp null")

	# Tuning, and the station nobody told the crew about.
	f.way = f.ANT
	put(Vector2(0, -9000), 95.0)
	tune(325)
	var best: float = f.level()
	check(f.station()[0].get("call") == "MR" and best > 5.0, "Mercer comes in on 325")
	tune(327)
	check(f.level() > 1.0 and f.level() < best * 0.7, "fainter two kilocycles off")
	tune(330)
	check(f.level() == 0.0, "gone at five")
	tune(f.Beacons.STRANGER.kc)
	var stray: Dictionary = f.station()[0]
	check(stray.get("call", "") == "MK" and f.level() > 1.0 and f.level() < best, "a fainter station nearby")
	check(not beacons.values().any(func(r): return r.call == stray.get("call")), "that isn't on the card")
	for name in beacons:
		check(g.field.height(beacons[name].at) > 0.75, name + " stands on dry land")

	# ANT leaves the needle alone.
	f.loop = 77.0
	settle(3.0)
	check(f.loop == 77.0, "nothing turns the loop on ANT")
	# The pointer on the bulkhead, as he sees it: aft is into the dial, so right is towards the port side.
	var pointer: Node3D = b.parts.pointer.node
	var tip: Vector3 = b.global_transform.affine_inverse() * (pointer.global_transform * (b.parts.pointer.rest.affine_inverse() * (b.parts.pointer.rest.origin + Vector3.UP)))
	tip -= b.parts.pointer.rest.origin
	check(tip.distance_to(Vector3(-sin(deg_to_rad(77)), cos(deg_to_rad(77)), 0)) < 0.01, "the pointer in the nose shows it: %s" % tip)
	f.way = f.LOOP
	f.hand = f.SLOW
	settle(2.0)
	check(absf(f.loop - 77.0 - 2.0 * f.SLOW) < 0.2, "the switch turns it on LOOP")
	f.hand = 0.0
	f.way = f.OFF


# --- the weather ---------------------------------------------------------------------------

## The largest and the mean error of the needle over half a minute.
func swing(at: Vector2, heading: float, height: float, clock: float) -> Vector2:
	tune(beacons.MERCER.kc)
	put(at, heading, height)
	b._t = clock
	f.way = f.COMP
	settle(7.0)
	var right := fposmod(Nav.bearing(beacons.MERCER.at - at) - heading, 360.0)
	var out := Vector2.ZERO
	for i in 60 * 30:
		settle(g.net.TICK)
		out.x = maxf(out.x, apart(f.loop, right))
		out.y += apart(f.loop, right) / (60 * 30)
	return out


## Seeing land and hearing a beacon fail separately, each while the other works.
func weather() -> void:
	# Over the cloud: no land, good bearings.
	begin("bearings")
	var fair := swing(START, 95.0, 2400.0, 0.0)
	var land: Vector2 = beacons.MERCER.at
	var hidden := 0
	for way in range(0, 360, 20):
		var under: Vector2 = START + Nav.toward(way) * 1500.0
		hidden += int(not g.in_sight(b.position, Vector3(under.x - g.ox, 0, under.y - g.oz)))
	check(not g.in_sight(b.position, Vector3(land.x - g.ox, 5, land.y - g.oz)) and hidden == 18, "cloud hides the strait")
	check(fair.x < 3.0, "and the needle doesn't mind: %.1f deg at worst" % fair.x)
	# But there is a gap over Sable.
	put(SABLE + Vector2(0, 900), 0.0)
	check(g.in_sight(b.position, Vector3(SABLE.x - g.ox, 2, SABLE.y - g.oz)), "the cloud is open over Sable")

	# Under the storm, a mile off Gate Island: land in sight, and the needle no use.
	begin("storm")
	var at := Vector2(0, -9600)
	var clock := 960.0
	check(g.weather.depth(at, clock) > 0.95 and g.weather.sight(at, 120.0, clock) > 1200.0, "deep in the storm, with Gate Island in sight")
	var foul := swing(at, 95.0, 120.0, clock)
	print("BEARING needle on COMP over cloud: %.1f deg off at worst. In the storm: %.1f at worst, %.1f on average" % [fair.x, foul.x, foul.y])
	check(foul.x > 40.0 and foul.y > 15.0, "rain and lightning throw the needle about")
	# The loop is shielded, so the call comes through on it, and not on COMP.
	var calls := []
	for way in [f.COMP, f.LOOP]:
		b._t = clock
		f.way = way
		f.loop = fposmod(Nav.bearing(beacons.MERCER.at - at) - 95.0 + 90.0, 360.0)   # edge on, for the most signal
		f.heard = ""
		settle(25.0)
		calls.append(f.heard)
	print("BEARING Mercer's call in the storm: '%s' on COMP, '%s' on LOOP" % calls)
	check("?" in calls[0] and calls[1] == "MR", "static breaks up the call on COMP and not on LOOP")
	kicks()
	b._t = clock
	put(at, 95.0, 120.0)
	# By ear, it still works.
	var heard := PackedFloat32Array()
	var right := fposmod(Nav.bearing(beacons.MERCER.at - at) - 95.0, 360.0)
	for i in 8:
		b._t = clock + 25.0 * i
		heard.append(minf(apart(listen_round(), right), apart(f.loop + 180.0, right)))
	heard.sort()
	print("BEARING eight nulls by ear in the storm: half within %.1f deg, the worst %.1f" % [heard[4], heard[7]])
	check(heard[4] < 6.0 and heard[7] < 25.0, "the loop still gives a bearing, if a rough one")
	check(not f.stations().any(func(s): return s.call != "MR"), "only Mercer is on the air in the storm")


## Ahead of the rain there is no static but the lightning. The needle swings towards each flash, as the
## set can't tell one from a beacon.
func kicks() -> void:
	var w = g.weather
	var at := Vector2(0, -9600)   # the front gets here at about 560 seconds
	var to := 0
	var away := 0
	var most := 0.0
	for n in range(int(360.0 / w.SLOT), int(540.0 / w.SLOT)):
		var bolt: Array = w.flash(n)
		if bolt.is_empty() or w.charge(at, 2400.0, bolt[0]) > 0.0:
			continue
		put(at, 95.0)
		var side := wrapf(Nav.bearing(bolt[1] - at) - Nav.bearing(beacons.MERCER.at - at), -180, 180)
		if absf(side) < 30.0 or absf(side) > 150.0 or w.strikes(at, bolt[0])[0][1] < 0.25:
			continue
		f.way = f.COMP
		b._t = bolt[0] - 8.0
		settle(7.95)
		var was: float = f.loop
		var swing := 0.0
		for i in 40:
			settle(g.net.TICK)
			var now := wrapf(f.loop - was, -180, 180)
			swing = now if absf(now) > absf(swing) else swing
		to += int(swing * side > 0.0)
		away += int(swing * side <= 0.0)
		most = maxf(most, absf(swing))
	print("BEARING ahead of the rain the needle kicked towards %d of %d flashes, by up to %.0f deg" % [to, to + away, most])
	check(to + away >= 8 and to >= 0.8 * (to + away) and most > 4.0, "lightning pulls the needle towards it")


# --- a pair of ears ------------------------------------------------------------------------

## How loud the beacon's tone is in the headphones, over a tenth of a second.
func loudness() -> float:
	var sound: PackedFloat32Array = f.sound(g.air_tick(), RATE / 10)
	var x := 0.0
	var y := 0.0
	for i in sound.size():
		var a := TAU * TONE * i / RATE
		x += sound[i] * cos(a)
		y += sound[i] * sin(a)
	return 2.0 * Vector2(x, y).length() / sound.size()


## Wait for the long dash, as the call breaks up the tone.
func dash() -> void:
	while g.air_tick() % 600 < 130 or g.air_tick() % 600 > 540:
		pass_time(0.1)


func pass_time(seconds: float) -> void:
	if g.seat() == "compass" and not hover:
		work(seconds)
	else:
		settle(seconds)


## Turn the loop right round, listening, and then come back across the quietest place and stop midway
## between where the tone goes and where it returns. Gives the pointer's reading. Uses only the sound.
func listen_round() -> float:
	f.way = f.LOOP
	f.audio = 10
	var loud := []
	f.hand = f.FAST
	for i in 50:
		dash()
		loud.append([loudness(), f.loop])
		pass_time(0.1)
	f.hand = 0.0
	var most: float = loud.map(func(s): return s[0]).max()
	# The middle of the longest stretch that is quiet.
	var near := INF
	var spot := 0.0
	for i in range(3, loud.size() - 3):
		var sum := 0.0
		for j in range(-3, 4):
			sum += loud[i + j][0]
		if sum < near:
			near = sum
			spot = loud[i][1]
	# Back to one side of it, then slowly across.
	var width := 40.0
	f.hand = -f.FAST
	while wrapf(f.loop - spot, -180, 180) > -width / 2:
		pass_time(1.0 / 60)
	f.hand = f.SLOW
	var fades := NAN
	var returns := NAN
	var heavy := 0.0
	var total := 0.0
	for i in roundi(width / f.SLOW / 0.1):
		dash()
		# Weigh each angle by how quiet it is there: the same as splitting the null.
		var quiet := maxf(0.0, most * 0.55 - loudness())
		heavy += quiet * wrapf(f.loop - spot, -180, 180)
		total += quiet
		pass_time(0.1)
	f.hand = 0.0
	var middle := fposmod(spot + (heavy / total if total > 0.0 else 0.0), 360.0)
	f.hand = -f.SLOW if wrapf(middle - f.loop, -180, 180) < 0 else f.SLOW
	while apart(f.loop, middle) > 0.15:
		pass_time(1.0 / 60)
	f.hand = 0.0
	return f.loop


# --- the paper -----------------------------------------------------------------------------

## The line of advice under the table names controls this seat has, and stays clear of the keys beside it.
func advice(what: String) -> void:
	for pad in [false, true]:
		g.sticks.on_pad = pad
		var hint: String = g.desk._hint()
		var keys: String = g.desk._keys()
		for name in RegEx.create_from_string("{(\\w+)}").search_all(hint + keys):
			check(g.Seats.seat_of(g.seat(), name.get_string(1)) != "", "%s: no control called %s" % [what, name.get_string(1)])
		check(g.desk.fit(hint, keys) >= (12 if pad else 14), "%s: '%s' needs lettering of %d" % [what, g.glyphs.plain(hint), g.desk.fit(hint, keys)])
	g.sticks.on_pad = false


func open_set() -> void:
	key(KEY_L)
	check(g.seat() == "compass" and g.desk.visible and g.desk.box.visible, "L opens the radio compass")


func switch_to(way: int) -> void:
	for i in 4:
		if f.way != way:
			key(KEY_F)
	check(f.way == way, "the function switch")


func dial(kc: int) -> void:
	while absi(f.kc - kc) >= 10:
		key(KEY_UP if kc > f.kc else KEY_DOWN)
	while f.kc != kc:
		key(KEY_PERIOD if kc > f.kc else KEY_COMMA)


func paper() -> void:
	begin("bearings")
	var nav = g.nav
	check(g.here().distance_to(START) < 1.0 and g.heading() == 95 and g.nav_time() == 0, "the exercise starts where it should")
	check(is_inf(g.combat.spawn_t), "left alone to work")
	sit_at_table()
	check(nav.rows.size() == 1 and nav.rows[0].kind == "dr" and nav.rows[0].at == 0, "with an estimate already on the chart")
	print("BEARING the estimate at 0800 is %.1f miles out" % miles(nav.rows[0].b, START))
	check(miles(nav.rows[0].b, START) > 3.0, "and a bad one")
	await shot("start")
	open_set()
	check(f.way == f.OFF, "still off")
	advice("off")
	check(g.desk._in_front("{mark} Mark time") == "Mark time" and g.desk._in_front("{take_bearing} Log") == "{take_bearing} Log", "only the keys that work here are shown")
	key(KEY_SPACE)
	check(nav.rows.size() == 1, "nothing to log with the set off")
	switch_to(f.ANT)
	advice("nothing there")
	dial(325)
	advice("ANT")
	f.audio = 0
	advice("no volume")
	f.audio = 6
	check(f.kc == 325, "tuned with the keys")
	for i in 30:
		work(0.5)
		if f.heard == "MR":
			break
	check(f.heard == "MR", "its call comes through: '%s'" % f.heard)
	key(KEY_SPACE)
	check(nav.rows.size() == 1, "nor on ANT, where the needle means nothing")
	switch_to(f.LOOP)
	advice("LOOP")
	switch_to(f.COMP)
	advice("COMP")
	work(5.0)
	await shot("set")
	var was: Vector2 = g.here()
	key(KEY_SPACE)
	check(nav.rows.size() == 2, "one bearing in the log")
	var row: Dictionary = nav.rows.back()
	check(row.kind == "bearing" and row.at == g.nav_time() and row.course == g.compass() and row.mph == roundi(b.speed / 0.44704), "with the time, heading and airspeed")
	check(row.toward == posmod(g.compass() + roundi(f.loop), 360) and row.kc == 325 and not row.both, "the pointer and the compass added up")
	check(not row.a.is_finite() and not row.b.is_finite(), "and no place: the log doesn't know where the beacon is")
	check(nav.hack == row.at and nav.readings == Vector2i(row.course, row.mph), "it marks the watch")
	check(apart(row.toward, Nav.bearing(beacons.MERCER.at - was)) < 3.5, "within three degrees")

	# Lay it, from a beacon the navigator picks.
	key(KEY_L)
	check(g.seat() == "chart" and not g.desk.box.visible, "L puts the set away")
	key(KEY_B)
	advice("a bearing to lay")
	click(on_chart(Vector2(-3000, -3000)))
	check(not nav.rows.back().a.is_finite(), "not from just anywhere")
	click(on_chart(beacons.MERCER.at + Vector2(150, -120)))
	row = nav.find_row(row.id)
	check(row.a == beacons.MERCER.at, "from the beacon that was clicked")
	var line: Array = Nav.line(row)
	check(line[0] == row.a and absf((was - line[0]).cross(line[1])) < 700.0 and (was - line[0]).dot(line[1]) > 0, "the line runs out to the aircraft")
	check(g.desk.chart.station_at(g.desk.chart.point(SABLE)) == SABLE, "Sable will do as well, for a bearing from the ground")

	# A loop bearing runs both ways, and time moves the old line on.
	nav.apply([nav.revision + 1, "wind", Vector2i(150, 25)])
	key(KEY_L)
	switch_to(f.LOOP)
	dial(290)
	work(20.0)
	key(KEY_SPACE)
	var second: Dictionary = nav.rows.back()
	check(second.both and second.kc == 290, "a loop bearing can be either way")
	key(KEY_L)
	key(KEY_B)
	click(on_chart(beacons.ANVIL.at))
	check(nav.rows.back().a == beacons.ANVIL.at, "laid too")
	advice("an older line")
	click(hold_of(row.id))
	row = nav.find_row(row.id)
	var dt: float = second.at - row.at
	var push: Vector2 = (Nav.toward(row.course) * row.mph - Nav.toward(150) * 25.0) * Nav.MILE / 3600.0 * dt
	check(row.to == second.at and row.shift.distance_to(push) < 30.0, "click a line to bring it up to the last bearing: %s, not %s" % [row.shift, push])
	check(Nav.line(row)[0].distance_to(row.a + push) < 30.0, "and it is drawn there")
	advice("lines")
	await shot("lines")
	click(hold_of(row.id))
	row = nav.find_row(row.id)
	check(row.to == row.at and row.shift == Vector2.ZERO, "again to put it back")
	click(hold_of(second.id))
	check(nav.find_row(second.id).to == second.at, "the last one is as new as they come")

	# A bearing somebody else gives: the course to steer for Sable, from its direction finder.
	var had: int = nav.rows.size()
	mouse(on_chart(SABLE))
	move(on_chart(SABLE + Nav.toward(320) * 5000.0))
	mouse(on_chart(SABLE + Nav.toward(320) * 5000.0), MOUSE_BUTTON_LEFT, false)
	check(nav.rows.size() == had + 1, "drag out of a station for a line by hand")
	var given: Dictionary = nav.rows.back()
	check(given.kind == "bearing" and given.a == SABLE and apart(given.toward, 140) <= 1 and given.kc == 0 and not given.both, "140 to Sable lies on 320 from it: %s" % given)
	# A leg from a beacon starts now, not when its bearing was taken.
	key(KEY_P)
	click(on_chart(beacons.ANVIL.at))
	click(on_chart(Vector2(-3000, -3000)))
	check(nav.rows.back().kind == "leg" and nav.rows.back().a == beacons.ANVIL.at and nav.rows.back().at == g.nav_time(), "a leg can start from a beacon")
	# Everything a late joiner needs is in the notebook.
	var copy = Nav.new()
	copy.unpack(bytes_to_var(var_to_bytes(nav.pack())))
	check(copy.rows == nav.rows and copy.finder == nav.finder, "the notebook travels whole")
	# The eraser takes marks first, and lines where there is nothing else.
	key(KEY_E)
	click(on_chart(nav.rows.back().b))
	check(nav.rows.back().kind == "bearing", "rub the leg out")
	click(on_chart(SABLE + Nav.toward(320) * 7000.0))
	check(nav.rows.size() == had, "and a line, anywhere along it")
	key(KEY_P)


# --- what has to be refused ----------------------------------------------------------------

func refused() -> void:
	var nav = g.nav
	var net = g.net
	var had: int = nav.rows.size()
	var at: Vector2 = beacons.MERCER.at
	for bad in [["bearing", 360, 651], ["bearing", -1, 651], ["bearing", 90, 100], ["bearing", 90, 9000], ["lay", 4444, 0], ["bring", 4444, 0], ["bring", 1, 0], ["given", 400, 0], ["set", 99, 325], ["set", 1, 9000]]:
		net.request_nav(bad[0], at, Vector2.ZERO, bad[1], bad[2])
		net.drain()
	net.request_nav("lay", Vector2(NAN, 0), Vector2.ZERO, nav.rows.back().id)
	net.drain()
	check(nav.rows.size() == had and nav.rows.back().a.is_finite(), "bearings off the dial, rows that aren't there, no place at all")
	net._on_nav(77, nav.epoch, 9999, "bearing", Vector2.ZERO, Vector2.ZERO, 90, 651)
	check(nav.rows.size() == had, "only the navigator logs a bearing")
	while nav.rows.size() < Nav.MAX_ROWS:
		nav.apply([nav.revision + 1, "fix", Vector2.ZERO, Vector2.ZERO, 0, 0, 200, 0])
	key(KEY_L)
	switch_to(f.COMP)
	key(KEY_SPACE)
	check(nav.rows.size() == Nav.MAX_ROWS, "a full log takes no more")
	key(KEY_L)
	key(KEY_B)
	check("Log full" in g.desk._hint(), "and the bearing tool says so: %s" % g.desk._hint())
	var left := [f.way, f.kc]
	key(KEY_X)
	check(g.mode == "walk" and nav.finder[0] == left[0] and nav.finder[2] == left[1], "the set is left as it was")
	g.restart()
	check(f.way == f.OFF and nav.rows.size() == 1 and nav.rows[0].kind == "dr", "the exercise starts over as it began")


# --- two men's work ------------------------------------------------------------------------

## In the storm only Mercer is left, and one line isn't a place. The course for Sable that the radio
## operator gets from Sable's direction finder makes another.
func crossed() -> void:
	begin("storm")
	hover = true
	sit_at_table()
	key(KEY_L)
	dial(325)
	key(KEY_L)
	var nav = g.nav
	var errors := []
	for at: Vector2 in [Vector2(3571, -8849), Vector2(4300, -5200), Vector2(900, -7000), Vector2(7600, -3000)]:
		b._t = 960.0 + 30.0 * errors.size()
		put(at, 172.0, 450.0)
		key(KEY_L)
		listen_round()
		key(KEY_SPACE)
		key(KEY_L)
		key(KEY_B)
		click(on_chart(beacons.MERCER.at))
		var ours: Dictionary = nav.rows.back()
		var said: String = g.mission._reply("course", at, g.net.tick)
		var steer := int(said.get_slice(" ", 1))
		var out := SABLE - Nav.toward(steer) * 6000.0
		mouse(on_chart(SABLE))
		move(on_chart(out))
		mouse(on_chart(out), MOUSE_BUTTON_LEFT, false)
		var theirs: Dictionary = nav.rows.back()
		check(said.begins_with("QUJ ") and theirs.a == SABLE and apart(theirs.toward, steer) <= 1, "%s goes on the chart as %03d" % [said, theirs.toward])
		var p: Array = Nav.line(ours)
		var q: Array = Nav.line(theirs)
		var meet: Vector2 = Geometry2D.line_intersects_line(p[0], p[1], q[0], q[1])
		errors.append(miles(meet, at))
	hover = false
	print("BEARING Mercer's line and Sable's course cross %.1f, %.1f, %.1f and %.1f miles from the aircraft, in the storm" % errors)
	check(errors.max() < 1.5, "the two together give a fix")


# --- the exercise --------------------------------------------------------------------------

## Tune to a beacon, and wait for its call before believing it.
func identify(name: String) -> void:
	dial(beacons[name].kc)
	work(2.0)
	for i in 60:
		if f.heard == beacons[name].call:
			return
		work(0.25)
	check(false, "never heard " + name)


## Lay the last few bearings from their beacons, bring them all up to the last one, and mark the middle.
func cross(names: Array) -> Dictionary:
	key(KEY_L)
	key(KEY_B)
	var nav = g.nav
	var taken: Array = nav.rows.slice(-names.size()).map(func(r): return r.id)
	for name in names:
		click(on_chart(beacons[name].at))
		work(2.0)
	for id in taken.slice(0, -1):
		click(hold_of(id))
		check(nav.find_row(id).to == nav.find_row(taken.back()).at, "line %d brought up" % id)
		work(2.0)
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
	var size := 0.0
	for id in taken:
		var line: Array = Nav.line(nav.find_row(id))
		size = maxf(size, absf((middle - line[0]).cross(line[1])))
	print("BEARING %d lines meet within %.2f miles" % [taken.size(), size / Nav.MILE])
	key(KEY_F)
	check("cross" in g.desk._hint(), "the fix tool says what to circle")
	await shot("cross_%d" % nav.rows.size())
	advice("the fix")
	click(on_chart(middle))
	work(2.0)
	var mark: Dictionary = nav.rows.back()
	check(mark.kind == "fix" and mark.at == nav.find_row(taken.back()).at, "a fix, timed by the last bearing")
	return mark


## Somewhere on a line where the pencil can take hold of it and nothing else.
func hold_of(id: int) -> Vector2:
	var line: Array = Nav.line(g.nav.find_row(id))
	for reach in range(1000, 24000, 200):
		var p: Vector2 = line[0] + line[1] * reach
		var spot: Vector2 = g.desk.chart.point(p)
		if Rect2(20, 20, 730, 480).has_point(spot) and g.desk.chart.nearest_line(spot) == id and g.desk.chart.nearest(spot) == id and not g.desk.chart.station_at(spot).is_finite():
			return on_chart(p)
	check(false, "nowhere to take hold of line %d" % id)
	return Vector2.INF


func leg(from: Vector2, to: Vector2) -> Dictionary:
	key(KEY_P)
	click(on_chart(from))
	click(on_chart(to))
	return g.nav.rows.back()


func route() -> void:
	begin("bearings")
	var nav = g.nav
	var state: Array = b.pack_state(g.ox, g.oz)
	var began: int = g.net.tick
	var track := []     # where it really was, for marking the fixes afterwards
	course = 95.0
	work(25.0)     # the walk forward
	sit_at_table()
	var estimate: Dictionary = nav.rows[0]
	open_set()
	switch_to(f.COMP)
	for name in ["MERCER", "ANVIL", "EAST BANK"]:
		identify(name)
		key(KEY_SPACE)
		track.append([g.nav_time(), g.here()])
	var first: Dictionary = await cross(["MERCER", "ANVIL", "EAST BANK"])
	var miss := miles(first.b, track[2][1])
	var guess := miles(estimate.b + Nav.toward(95) * 195 * Nav.MILE / 3600 * first.at, track[2][1])
	print("BEARING %s first fix, on COMP: %.2f miles out. The estimate was %.1f" % [Nav.clock(first.at), miss, guess])
	check(miss < 0.5 and guess > 3.0, "three bearings find the bomber")
	await shot("fix")

	# Carry on for a while from the fix, then turn for home.
	var ahead := leg(first.b, first.b + Nav.toward(95) * 195 * Nav.MILE / 3600 * (g.nav_time() + 40 - first.at))
	var home := leg(ahead.b, SABLE)
	key(KEY_C)
	check(nav.order == home.id, "called to the pilot")
	work(10.0)
	fly(home.at)
	course = home.steer
	work(20.0)

	# Again on the way, this time by ear.
	open_set()
	switch_to(f.LOOP)
	for name in ["EAST BANK", "ANVIL", "MERCER"]:
		dial(beacons[name].kc)
		listen_round()
		key(KEY_SPACE)
		track.append([g.nav_time(), g.here()])
	await shot("loop")
	var second: Dictionary = await cross(["EAST BANK", "ANVIL", "MERCER"])
	miss = miles(second.b, track[5][1])
	print("BEARING %s second fix, by ear on the loop: %.2f miles out" % [Nav.clock(second.at), miss])
	check(miss < 0.8, "and three nulls find it again")
	# The fix is already behind. Carry it on to now, and plot from there.
	var now := leg(second.b, second.b + Nav.toward(course) * 195 * Nav.MILE / 3600 * (g.nav_time() + 10 - second.at))
	var last := leg(now.b, SABLE)
	key(KEY_C)
	await shot("home")
	fly(last.at)
	course = last.steer
	var closest := INF
	while g.nav_time() < last.eta + 45:
		fly_tick()
		if g.net.tick % 30 == 0:
			if closest > 2.9 and miles(g.here(), SABLE) < 2.9 and DisplayServer.get_name() != "headless":
				g.mode = "pilot"   # from outside, and back to the table
				g.view = "chase"
				g.orb_yaw = 0.3
				g.hud.hide()
				await shot("sable")
				g.hud.show()
				g.mode = "nav"
			closest = minf(closest, miles(g.here(), SABLE))
		if g.nav_time() == last.eta and g.net.tick % 60 == 0:
			print("BEARING %s by the log, over Sable: %.2f miles away, and %s" % [Nav.clock(last.eta), miles(g.here(), SABLE), "in sight" if sees_sable() else "nothing but cloud"])
			check(sees_sable(), "the field is there when the log says")
	print("BEARING passed %.2f miles from Sable" % closest)
	check(closest < 1.0, "home by radio")

	# The same turn and the way home by dead reckoning alone.
	b.unpack_state(state, state[0] if state[0] is float else g.ox, g.oz)
	g.ox = START.x
	g.oz = START.y
	b.position = Vector3(0, 2400, 0)
	g.net.tick = began
	course = 95.0
	fly(home.at)
	var reckoned: Vector2 = estimate.b + Nav.toward(95) * 195 * Nav.MILE / 3600 * home.at
	course = Nav.bearing(SABLE - reckoned)
	fly(home.at + Nav.duration(SABLE - reckoned, 195))
	var lost := miles(g.here(), SABLE)
	print("BEARING by dead reckoning alone: %.1f miles from Sable, %s" % [lost, "in sight" if sees_sable() else "nothing but cloud"])
	check(lost > 3.0 and not sees_sable(), "without the radio they'd never see it")


func sees_sable() -> bool:
	return g.in_sight(b.position, Vector3(SABLE.x - g.ox, 2, SABLE.y - g.oz)) and g.weather.sight(g.here(), b.position.y, b._t) > g.here().distance_to(SABLE)


## The tutorial is about still air and a clear sky, and its instructions don't know these tools.
func lesson() -> void:
	g._return_to_title()
	g._start_lesson()
	g._place_at(g.STATIONS[g.NAV].exit, 0)
	g.mode = "walk"
	g.owners[0] = 0
	g._walk(g.net.TICK)
	key(KEY_E)
	key(KEY_L)
	check(g.seat() == "chart" and not g.desk.box.visible, "the tutorial keeps to its own tools")
	key(KEY_B)
	check(g.desk.tool == KEY_P, "and its own pencil")
