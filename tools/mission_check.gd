extends SceneTree
## Flies the storm mission from Sable and back through the player's own controls, alone: orders,
## Morse, chart, take-off, search, the key held down over the dinghy, courses copied through the
## static, and the landing. Run it with --fixed-fps 60. Leave out --headless and it saves pictures.
##
## The scripted pilot goes where the navigator's line and the radio send it, but it knows where the
## airfield's lights and the runway are. So this shows that the approach works, not that it can be
## found by eye.
const Flights = preload("res://scripts/flights.gd")
const Radio = preload("res://scripts/radio.gd")
const Weather = preload("res://scripts/weather.gd")
const Field = preload("res://scripts/field.gd")
const MILE := 1609.344
const MPH := 0.44704
const FT := 0.3048
var g
var b
var F
var failures := 0
var _was := 0.0


func check(ok: bool, what: String) -> void:
	if not ok:
		printerr("FAIL: ", what)
		failures += 1


func shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots"))
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://_shots/mission_%s.png" % name))


func press(k: Key, on: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = k
	ev.pressed = on
	Input.parse_input_event(ev)


func key(k: Key) -> void:
	press(k, true)
	press(k, false)


func wait(seconds: float) -> void:
	for i in roundi(seconds * 60):
		await physics_frame


func click(p: Vector2, at: Control) -> void:
	for step in 3:
		var ev: InputEventMouse = InputEventMouseMotion.new() if step == 0 else InputEventMouseButton.new()
		ev.position = at.get_global_transform_with_canvas() * p
		if ev is InputEventMouseButton:
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = step == 1
		root.push_input(ev, true)
		await physics_frame


func axis(i: int, v: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.device = 7
	ev.axis = i
	ev.axis_value = v
	Input.parse_input_event(ev)


## Undo the dead zone and curve, so that the pilot's hand asks for what it wants.
func bend(v: float) -> float:
	return 0.0 if absf(v) < 0.01 else signf(v) * (pow(minf(absf(v), 1.0), 1.0 / 1.5) * 0.88 + 0.12)


func move(stick: Vector3, lever: float, brake := false) -> void:
	axis(0, bend(-stick.z))
	axis(1, bend(stick.x))
	axis(2, bend(-stick.y))
	axis(3, 1.0 - 2.0 * lever)
	press(KEY_SPACE, brake)
	await physics_frame


func let_go() -> void:
	for i in 3:
		axis(i, 0.0)
	press(KEY_SPACE, false)


## Walk to a station and take it. on_foot: how long the walk is.
func sit(i: int, on_foot := 0.0) -> void:
	let_go()
	if g.mode != "walk":
		key(KEY_X)
		await wait(0.1)
	await wait(on_foot)
	g._place_at(Vector2(0, -6.78) if i == 0 else g.STATIONS[i].exit, 0.0)
	await wait(0.1)
	key(KEY_E)
	await wait(0.1)
	check(g.mode != "walk" and g.cur == i, "take the " + g.STATIONS[i].name)


func place() -> Vector2:
	return F.local(g.here())


func aim(glide: float) -> float:
	return clampf(b.incidence() + glide + (glide - b._path) * 1.5, -0.25, 0.15)


## Attitude and heading by stick and rudder. want: heading, left of north.
func fly(attitude: float, want: float) -> Vector3:
	var a: Vector3 = b.basis.get_euler()
	var off := wrapf(want - a.y, -PI, PI)
	var bank: float = atan2(b.basis.x.y, b.basis.y.y)
	var pull := clampf((attitude - asin(-b.basis.z.y)) * 9.0, -1, 1)
	if b.down:
		return Vector3(pull, clampf(off * 9.0 - b._swing * 12.0, -1, 1), clampf(-bank * 4.0, -1, 1))
	return Vector3(pull, 0, clampf((clampf(off * 1.4, -0.45, 0.45) - bank) * 3.0, -1, 1))


## One tick of level flight on a heading in degrees, at a height and a speed.
func cruise(heading: float, height: float, mph := 190.0) -> void:
	var climb := clampf((height - b.position.y) * 0.004 - b.vel.y * 0.01, -0.07, 0.07)
	_lever = clampf(_lever + (mph * MPH - b.speed) * 0.0012 - (b.speed - _was) * 0.10, 0.1, 1.0)
	_was = b.speed
	await move(fly(aim(climb), -deg_to_rad(heading)), _lever)

var _lever := 0.6


func bearing(to: Vector2) -> float:
	var d: Vector2 = to - g.here()
	return rad_to_deg(atan2(d.x, -d.y))


func _initialize() -> void:
	wireless()
	if not failures:
		await process_frame
		if DisplayServer.get_name() == "headless":
			root.content_scale_size = Vector2i(1280, 720)
			root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
		g = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
		root.add_child(g)
		b = g.bomber
		F = g.Field
		g.inputs.real_mouse = false
		g.sticks.names[7] = "Check flight stick"
		for i in 90:
			await process_frame
		for stage in [rules, briefing, copy_position, plot, take_off, search, fix, home, land]:
			await stage.call()
			if failures or g.dead:
				check(not g.dead, "aircraft lost: " + g.over_text.text)
				break
	print("MISSION failures=", failures)
	quit(1 if failures else 0)


## Straight and level somewhere else, t seconds into the flight.
func put(at: Vector2, height: float, t: float) -> void:
	b.reset()
	g.ox = at.x
	g.oz = at.y
	b.position = Vector3(0, height, 0)
	b.ap_alt = height
	b._t = t
	g._move_origin()
	b.meet_air()
	b.vel = b.flight_velocity(b.basis, b.speed)
	b.reset_physics_interpolation()


## What the flight itself doesn't try: a dinghy under cloud, a dash begun on the wrong frequency, and
## everything the tower can say about the visibility.
func rules() -> void:
	g.choose("storm")
	g.start_game()
	g.orders.hide()
	put(g.dinghy.at + Vector2(0, 300), 290.0, 900.0)
	await wait(0.5)
	check(g.weather.inside(g.here(), b.position.y, b._t) > 0.5 and not g.mission.seen, "nobody sees a dinghy through the cloud")
	put(g.dinghy.at + Vector2(0, 300), 120.0, 900.0)
	await wait(0.5)
	check(g.mission.seen, "from under it they do")

	put(Vector2(3000, -3500), 240.0, 200.0)
	await sit(g.RADIO)
	key(KEY_P)
	key(KEY_B)
	await wait(0.1)
	press(KEY_SPACE, true)
	await wait(7.0)
	for i in 3:
		key(KEY_RIGHT)
	await wait(1.0)
	press(KEY_SPACE, false)
	await wait(18.0)
	check(g.radio.kc == 4825 and not g.mission.fix.is_finite(), "Castle can't take a bearing on what was sent somewhere else")
	check(g.radio.copy == "CASTLE SEND LONGER DASH", "and says so: " + g.radio.copy)

	var said := {}
	for t in range(240, 1800, 4):
		b._t = t
		var words: String = g.landing.tower()
		if words.contains("visibility "):
			said[words.get_slice("visibility ", 1).get_slice(". ", 0)] = true
	print("MISSION the tower can give the visibility as: ", ", ".join(said.keys()))
	check(said.has("2 miles") and not said.has("2.0 miles"), "two miles, not two point nought")
	g._return_to_title()
	await wait(0.1)


func briefing() -> void:
	g.choose("storm")
	await shot("title")
	g.start_game()
	await wait(0.1)
	check(g.orders.visible and b.parked and g.combat.bombs_left == 0 and is_inf(g.combat.spawn_t), "read the orders with the brakes on, no bombs and no fighters")
	await shot("orders")
	key(KEY_TAB)
	await wait(0.1)
	check(not g.orders.visible, "Tab puts them away")
	key(KEY_TAB)
	await wait(2.0)
	check(g.orders.visible and b._t == 0.0, "and brings them back, and the storm waits for the brakes")
	await click(Vector2(200, 200), g.orders)
	check(not g.orders.visible and g.mode == "pilot", "so does a click")
	check(g.dinghy.visible and not g.field.lit(), "a dinghy out there, and no lights in fine weather")


## The operator's work on the ground, before anyone lets the brakes off.
func copy_position() -> void:
	await sit(g.RADIO)
	key(KEY_SPACE)
	await wait(0.1)
	check(g.radio.key_at < 0, "a dead set can't transmit")
	key(KEY_P)
	key(KEY_B)
	for i in 24:
		key(KEY_RIGHT)
	await wait(0.1)
	check(g.radio.kc == 5350, "tuned to Red Crown")
	var said: String = Flights.of("storm").nets[0].message
	for i in 60 * 80:
		await physics_frame
		if g.radio.copy == said:
			break
	check(g.radio.copy == said, "copied: " + g.radio.copy)
	await shot("copy")
	key(KEY_L)
	key(KEY_C)
	await wait(0.1)
	check(g.radio.relay.get("text", "") == said and b._t == 0.0, "logged and passed on")
	# Have Castle ready for later.
	for i in 21:
		key(KEY_LEFT)
	await wait(0.1)
	check(g.radio.kc == 4825, "then tuned to Castle")

var goal := Vector2(-268, -8469) + Vector2(2 * MILE, 0)   # two miles east of the middle of Gate Island, off the chart


func plot() -> void:
	await sit(g.NAV)
	await shot("table")
	key(KEY_J)
	key(KEY_P)
	await wait(0.1)
	await click(g.desk.chart.point(F.CENTRE), g.desk.chart)
	await click(g.desk.chart.point(goal), g.desk.chart)
	await wait(0.1)
	check(g.nav.rows.size() == 1, "a line from Sable to the dinghy's position")
	if failures:
		return
	key(KEY_C)
	await wait(0.1)
	var leg: Dictionary = g.nav.rows[0]
	print("MISSION navigator: %03d° true, %.1f miles. The dinghy is %.2f miles from where Red Crown put it" % [leg.course, leg.a.distance_to(leg.b) / MILE, goal.distance_to(g.dinghy.at) / MILE])
	check(absi(leg.course - 349) <= 1 and g.nav.order == leg.id, "and the course called to the pilot")
	await shot("plot")


func take_off() -> void:
	await sit(0)
	key(KEY_J)
	key(KEY_K)
	key(KEY_BRACKETRIGHT)
	key(KEY_H)
	var line := -deg_to_rad(F.HEADING)
	var course: float = g.nav.rows[0].course
	var raised := false
	var clean := false
	for i in 60 * 70:
		if b.clearance() > 15.0 and not raised:
			raised = true
			key(KEY_G)
		if raised and b.speed > 145 * MPH and not clean:
			clean = true
			key(KEY_BRACKETLEFT)
		var steer := line + clampf(place().y * 0.006, -0.06, 0.06)
		await move(fly(aim(0.05) if not b.down else 0.1 if b.speed > 42.0 else 0.02, steer), 1.0)
		if b.position.y > 180.0 and clean:
			break
	check(g.radio.heard == 3 and g.nav.roger and not b.down and b.gear_up and g.dinghy.lit == INF, "airborne on the called course")
	_lever = 0.8
	for i in 60 * 20:
		await cruise(course, 270.0)
	print("MISSION %d s after the brakes: %d ft, heading %03d" % [b._t, b.position.y / FT, g.heading()])
	await shot("outbound")


## Follow the navigator's line for as long as he said, looking out. Then go to what turns up.
func search() -> void:
	var course: float = g.nav.rows[0].course
	var spotted := 0.0
	for i in 60 * 150:
		await cruise(course, 270.0)
		if g.mission.flares:
			spotted = g.here().distance_to(g.dinghy.at)
			break
	check(spotted > 1500.0 and g.dinghy.burning(), "a red flare goes up ahead")
	await wait(0.1)
	print("MISSION flare seen %.1f miles off, bearing %03d on heading %03d" % [spotted / MILE, posmod(roundi(bearing(g.dinghy.at)), 360), g.heading()])
	var pictured := false
	for i in 60 * 60:
		await cruise(bearing(g.dinghy.at), 200.0)
		if not pictured and absf(wrapf(bearing(g.dinghy.at) - g.heading(), -180, 180)) < 4.0 and absf(b.basis.x.y) < 0.08:
			pictured = true
			check(g.dinghy.burning(), "still burning once the nose is on it")
			await shot("flare")
		if g.here().distance_to(g.dinghy.at) < 1300.0:
			break
	check(pictured, "the nose settles on it")
	await shot("dinghy")


## Alone, the pilot trims for level flight, runs back to the radio room and sends from there.
func fix() -> void:
	key(KEY_P)
	await wait(0.1)
	check(b.autopilot, "altitude hold on")
	await sit(g.RADIO, 6.0)
	press(KEY_SPACE, true)
	await wait(4.0)
	check(g.radio.key_at >= 0 and g.radio_desk.sending, "key down")
	await shot("key")
	await wait(4.0)
	press(KEY_SPACE, false)
	await wait(0.1)
	check(g.radio.key_at < 0 and g.mission.fix.is_finite(), "bearings taken")
	check(g.mission.seen, "passed right over them")
	await wait(20.0)
	print("MISSION fix %.2f miles from the dinghy. Castle: %s" % [g.mission.fix.distance_to(g.dinghy.at) / MILE, g.radio.copy])
	check(g.radio.copy == "CASTLE R FIX LAUNCH SAILING", "Castle has it: " + g.radio.copy)
	key(KEY_L)
	# Too short a dash is no use to anyone.
	press(KEY_SPACE, true)
	await wait(2.0)
	press(KEY_SPACE, false)
	await wait(18.0)
	check(g.radio.copy == "CASTLE SEND LONGER DASH", "a short one is refused: " + g.radio.copy)


## Read a course out of what was copied: the two groups are the same, so one fills the other's gaps.
static func course_in(text: String) -> int:
	var words := text.split(" ")
	if words.size() < 3 or text.contains("…"):
		return -1
	var out := ""
	for i in 3:
		for n in range(2, words.size()):
			if i < words[n].length() and words[n][i].is_valid_int():
				out += words[n][i]
				break
	return int(out) if out.length() == 3 else -1


func home() -> void:
	for i in 43:
		key(KEY_LEFT)
	await wait(0.1)
	check(g.radio.kc == 3750, "tuned to Sable's direction finder")
	# A crew takes longer over this than a script, so give the storm time to come in.
	await sit(0)
	var start: float = b._t
	while b._t < 600.0:
		await cruise(rad_to_deg(b._t * 0.028), 240.0)
	var good := 0
	var spoilt := false
	var asked := 0
	var course := 169.0          # back the way they came, until something better comes
	while asked < 12:
		await sit(g.RADIO, 6.0)
		press(KEY_SPACE, true)
		await wait(8.0)
		press(KEY_SPACE, false)
		asked += 1
		await wait(18.5)
		var got: String = g.radio.copy
		var true_one := posmod(roundi(bearing(F.CENTRE)), 360)
		if got.contains("?") and not spoilt:
			spoilt = true
			await shot("static")
		print("MISSION %d s, %.1f miles out: \"%s\". The course was %03d by now, cloud %d ft, sight %.1f miles" % [b._t, g.here().distance_to(F.CENTRE) / MILE, got, true_one,
			g.weather.base(g.here(), b._t) / FT, g.weather.sight(g.here(), b.position.y, b._t) / MILE])
		if got.contains("QFG"):
			break
		var read := course_in(got)
		if read >= 0:
			good += 1
			course = read
			check(absf(wrapf(read - true_one, -180, 180)) < 30.0 or g.here().distance_to(F.CENTRE) < 3500.0, "a course that leads home")
		await sit(0)
		for i in 60 * 14:
			await cruise(course, 150.0)
		if g.here().distance_to(F.CENTRE) < 2600.0:
			break
	print("MISSION %d calls, %d courses read, %.1f miles from the field" % [asked, good, g.here().distance_to(F.CENTRE) / MILE])
	check(good >= 2 and g.here().distance_to(F.CENTRE) < 4500.0, "brought back to the field by radio alone")
	check(g.field.lit() and g.weather.depth(F.CENTRE, b._t) > 0.95, "the storm is over the field, and the lights are on")
	if g.mode != "pilot":
		await sit(0)
	key(KEY_T)
	await wait(0.1)
	print("MISSION ", g.msg_text)
	check(g.msg_text.contains("visibility") and g.msg_text.contains("lights"), "the tower says what it's like")
	await shot("overhead")


## Where the approach lights change colour, out of the shader that draws them.
func limit(name: String) -> float:
	return float(RegEx.create_from_string(name + " = ([0-9.]+)").search(load("res://shaders/lamp.gdshader").code).get_string(1))


## The way docs/storm.md says to do it: out to the ring of lights, round it with the field on the
## left, then a steady left turn from the double light and down between the funnels.
func land() -> void:
	var line := -deg_to_rad(F.HEADING)
	var right := Vector2(-F.ahead().y, F.ahead().x)
	var double: Vector2 = Vector2(-cos(0.49), -sin(0.49)) * F.RING
	var ready := false
	var pictured := false
	for i in 60 * 480:
		var p := place()
		if absf(p.length() - F.RING) < 300.0 and not ready and b.speed < 146 * MPH:
			ready = true
			key(KEY_G)
			key(KEY_BRACKETRIGHT)
			key(KEY_BRACKETRIGHT)
		var around := Vector2(p.y, -p.x).normalized() - p.normalized() * clampf((p.length() - F.RING) * 0.002, -0.5, 0.5)
		var way: Vector2 = F.ahead() * around.x + right * around.y
		await cruise(rad_to_deg(atan2(way.x, -way.y)), 150.0, 130.0)
		if ready and not pictured and p.distance_to(double) < 1500.0 and p.angle_to(double) < 0.0:
			pictured = true
			await shot("ring")
		if ready and p.distance_to(double) < 150.0:
			break
	check(place().distance_to(double) < 200.0, "round the ring to the double light")
	await shot("double")
	key(KEY_BRACKETRIGHT)
	key(KEY_BRACKETRIGHT)
	for i in 60 * 60:
		var left := wrapf(line - b.basis.get_euler().y, -PI, PI)
		if left < 0.25:
			break
		var h: float = b.clearance()
		_lever = clampf(_lever + (125.0 * MPH - b.speed) * 0.0012 - (b.speed - _was) * 0.10, 0.05, 1.0)
		_was = b.speed
		var stick := fly(aim(clampf(-0.052 - (h - (left * 900.0 + 900.0) * 0.052) * 0.0010, -0.09, 0.0)), line)
		stick.z = clampf((minf(left * 1.4, 0.33) - atan2(b.basis.x.y, b.basis.y.y)) * 3.0, -1, 1)
		await move(stick, _lever)
	var after := place()
	print("MISSION 20° of bank from the double light: %d m from the runway, %d m off its line, %d ft up" % [-after.x - F.LENGTH / 2, absf(after.y), b.position.y / FT])
	check(absf(after.y) < 250.0 and -after.x - F.LENGTH / 2 > 700.0, "which brings it out on the approach")
	var stage := 0
	var colours := [0, 0, 0]
	var low := limit("LOW")
	var high := limit("HIGH")
	var lamp: Vector2 = F.world(Vector2(F.AIM - F.LENGTH / 2, F.WIDTH / 2 + 15.0))
	for i in 60 * 120:
		var p := place()
		var h: float = b.clearance()
		var out: float = -p.x - F.LENGTH / 2 + F.AIM
		var glide := clampf(-0.052 - (h - out * 0.052) * 0.0015, -0.10, 0.02) if h > 11.0 else -maxf(0.010, h * 0.0052)
		var target := (122.0 if out > 900 else 114.0) * MPH
		_lever = clampf(_lever + (target - b.speed) * 0.0012 - (b.speed - _was) * 0.10, 0.05, 1.0) if h > 11.0 else 0.0
		_was = b.speed
		var crab := asin(clampf(b.wind.dot(right) / maxf(b.speed, 30.0), -0.3, 0.3))
		var stick: Vector3
		if b.down:
			stick = fly(0.125, line + clampf(p.y * 0.006, -0.06, 0.06))
		else:
			stick = fly(aim(glide), line + crab + clampf(p.y * 0.0022, -0.35, 0.35))
			if h < 7.0:
				var bank: float = atan2(b.basis.x.y, b.basis.y.y)
				var lean := clampf(crab * 0.5 + p.y * 0.004 + b.vel.dot(b.basis.x) * 0.03, -0.16, 0.16)
				stick.y = clampf(wrapf(line - b.basis.get_euler().y, -PI, PI) * 9.0, -1, 1)
				stick.z = clampf((lean - bank) * 3.0, -1, 1)
		if out < 1500.0 and h > 15.0:   # what the approach lights say, from the pilot's eye
			var eye: Vector3 = g.cam.global_position
			var climb := atan2(eye.y - 1.0, Vector2(g.ox + eye.x, g.oz + eye.z).distance_to(lamp))
			colours[0 if climb < low else 1 if climb < high else 2] += 1
		if stage < 3 and out < [1400.0, 900.0, 500.0][stage]:
			stage += 1
			await shot("final_%d" % stage)
		await move(stick, _lever, b.down and b.speed < 75 * MPH and i % 10 < 8)
		if b.down and b._gs < 0.3 or g.dead:
			break
	let_go()
	await wait(0.3)
	print("MISSION approach lights, seconds of red, green and amber: %.1f, %.1f, %.1f" % colours.map(func(n): return n / 60.0))
	check(colours[1] > 2 * (colours[0] + colours[2]), "a steady approach is a green one")
	await shot("report")
	print("MISSION ", " | ".join(g.report).replace("\t", ": "))
	check(not g.dead and b.down and b.harm == 0 and absf(place().y) < F.WIDTH / 2, "down on the runway in one piece")
	check(g.report_t > 0.0 and g.report[0].contains("aboard") and g.report[1].contains("Sable"), "and the crew hears how it ended")
	for i in [g.RADIO, g.NAV]:
		await sit(i)
		check(g.hud.sheet.visible and g.hud.sheet.get_index() > maxi(g.desk.get_index(), g.radio_desk.get_index()), "at the desks as well")
		await shot("report_%d" % i)
	await sit(0)
	key(KEY_ENTER)
	await wait(0.1)
	check(b.parked and b._t == 0.0 and not g.field.lit() and not g.mission.fix.is_finite() and g.radio.kc == 2500, "Enter starts it all again")


## Tune a set to a station and copy everything it sends from tick t for some seconds.
func copy(r, kc: int, t: int, seconds: float, hiss: Callable) -> String:
	r.apply([r.revision + 1, "clear", 0])
	r.power = true
	r.band = 2
	r.kc = kc
	for i in roundi(seconds * 60):
		r.hiss = hiss.call(t + i)
		var e: Array = r.listen(t + i)
		if e:
			r.apply(e)
	return r.copy


func wireless() -> void:
	var f: Dictionary = Flights.of("storm")
	var r = Radio.new()
	check(f.has("nets") and "hiss" in r, "the mission has its own stations, and there is static")
	if failures:
		return
	var clear := func(_t): return 0.0
	r.reset(false, f.nets)
	check(copy(r, 5350, 20 * 60, 40.0, clear) == "RED CROWN DINGHY 2 MILES EAST OF GATE I", "figures as well as letters: " + r.copy)
	check(copy(r, 3750, 0, 70.0, clear) == "", "Sable's direction finder only speaks when called")
	# An answer comes to every machine as one edit of the radio log, with its starting tick.
	r.apply([r.revision + 1, "answer", [r.find_net("course"), 5000, "SABLE QUJ 152 152"]])
	check(copy(r, 3750, 4990, 30.0, clear) == "SABLE QUJ 152 152", "a course to steer: " + r.copy)
	var there = Radio.new()
	there.unpack(r.pack())
	check(copy(there, 3750, 4990, 30.0, clear) == "SABLE QUJ 152 152", "a crewman who joins hears the same answer")
	check(copy(there, 5350, 20 * 60, 40.0, clear).begins_with("RED CROWN"), "and has the same stations")

	# The key. While it is down the receiver is dead.
	check(r.edit("key", 1, 6000) == [r.revision + 1, "key", 6000], "press the key")
	r.apply(r.edit("key", 1, 6000))
	check(r.key_at == 6000 and r.edit("key", 1, 6010).is_empty(), "it is only pressed once")
	r.apply([r.revision + 1, "answer", [r.find_net("course"), 6100, "SABLE QFG"]])
	check(copy(r, 3750, 6090, 20.0, clear) == "", "nothing comes in while sending")
	r.apply(r.edit("key", 0, 6600))
	check(r.key_at == -1, "let it up")
	var other = Radio.new()
	check(other.edit("key", 1, 10).is_empty(), "nobody to call in the practice flights")

	# Static. Out in the clear a message is whole; in the storm it has holes in it, but the figures
	# are sent twice, so that a course can usually be pieced together.
	var w = Weather.new()
	w.set_up(f)
	var whole := 0
	var pieced := 0
	var damaged := 0
	for n in 40:
		var at := Vector2(3000, -3500)
		var start := (700 + n * 23) * 60
		r.apply([r.revision + 1, "answer", [r.find_net("course"), start, "SABLE QUJ 152 152"]])
		var got := copy(r, 3750, start - 5, 25.0, func(t): return w.interference(at, t / 60.0))
		whole += int(got == "SABLE QUJ 152 152")
		damaged += int(got != "SABLE QUJ 152 152")
		check(course_in(got) in [-1, 152], "never a wrong figure, only a missing one: " + got)
		pieced += int(course_in(got) == 152)
	print("MISSION 40 answers in the storm: %d whole, %d more could be pieced together" % [whole, pieced - whole])
	check(damaged > 20 and pieced > 20 and pieced < 40, "the storm breaks messages up without silencing the set")
	var fine := 0
	for n in 10:
		r.apply([r.revision + 1, "answer", [r.find_net("course"), 60 * 60 + n * 1700, "SABLE QUJ 152 152"]])
		fine += int(copy(r, 3750, 60 * 60 + n * 1700 - 5, 25.0, func(t): return w.interference(Vector2(3571, -8849), t / 60.0)) == "SABLE QUJ 152 152")
	print("MISSION 10 answers ahead of the front: %d whole" % fine)
	check(fine >= 7, "ahead of the front most messages come through whole")
