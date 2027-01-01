extends SceneTree
## Work the watch and the radio hatch through the player's own controls.
## Omit --headless to save pictures in _shots/.
var g
var failures := 0


func check(ok: bool, why: String) -> void:
	if not ok:
		printerr("FAIL: ", why)
		failures += 1


func key(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.pressed = down
		root.push_input(e, true)


func pointer(p: Vector2, button := MOUSE_BUTTON_NONE, down := false) -> void:
	var ev: InputEventMouse = InputEventMouseMotion.new() if button == MOUSE_BUTTON_NONE else InputEventMouseButton.new()
	ev.position = g.radio_desk.get_global_transform_with_canvas() * p
	if ev is InputEventMouseButton:
		ev.button_index = button
		ev.pressed = down
	root.push_input(ev, true)


func click(p: Vector2) -> void:
	pointer(p)
	pointer(p, MOUSE_BUTTON_LEFT, true)
	pointer(p, MOUSE_BUTTON_LEFT, false)


func shot(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	g.set_physics_process(false)
	for i in 15:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots"))
	check(root.get_texture().get_image().save_png("res://_shots/radio_" + label + ".png") == OK, "capture " + label)
	g.set_physics_process(true)


func walk_to(station: int) -> void:
	key(KEY_X)
	await physics_frame
	g.tours.walk = true
	for i in 260:
		await physics_frame
		if g.near == station:
			break
	g.tours.walk = false
	check(g.near == station, "walk up to " + g.STATIONS[station].name)
	key(KEY_E)
	await physics_frame
	await physics_frame
	check(g.cur == station and g.owners[station] == g.net.me(), "take the nearby position with E")


func stations() -> void:
	g.net._on_req_station(g.net.me(), g.RADIO)
	check(g.owners[g.RADIO] == 0, "no jumping to the desk from the cockpit")
	await walk_to(g.RADIO)
	check(g.mode == "radio" and g.turrets_of(g.cur).is_empty(), "only the receiver is accessible at the desk")
	await walk_to(g.HATCH)
	check(g.mode == "gun" and g.turrets_of(g.cur) == ["radio"], "hatch is independent of the top turret")
	check(g.owners[g.RADIO] == 0 and g.ammo[g.HATCH] == 300, "one box of ammunition and a free desk")
	await walk_to(g.RADIO)


func watch() -> void:
	check("radio" in g, "a receiver with an aircraft log")
	if failures:
		return
	var r = g.radio
	var desk = g.radio_desk
	check(not r.power and r.rows.is_empty(), "cold start")
	check(desk.is_visible_in_tree() and r.has_method("audio"), "working desk and headphones")
	if failures:
		return
	await shot("cold")
	click(desk.FACE + desk.KNOBS.power)
	click(desk.FACE + desk.KNOBS.band)
	await physics_frame
	await physics_frame
	check(r.power and r.band == 2, "select 3.5 to 6 Mc")
	var crank: Vector2 = desk.FACE + desk.KNOBS.tune
	pointer(crank, MOUSE_BUTTON_LEFT, true)
	pointer(crank + Vector2(20, 0))
	pointer(crank, MOUSE_BUTTON_LEFT, false)
	for i in 20:
		key(KEY_RIGHT)
	pointer(crank, MOUSE_BUTTON_WHEEL_DOWN, true)
	await physics_frame
	await physics_frame
	check(r.kc == 5349, "drag the crank, step in 25 kc, then fine tune by wheel")
	key(KEY_PERIOD)
	await physics_frame
	await physics_frame
	check(r.kc == 5350, "tune Red Crown")
	key(KEY_V)
	await shot("room")
	check(not desk.visible, "look up from the set")
	key(KEY_V)
	pointer(crank, MOUSE_BUTTON_LEFT, true)
	key(KEY_V)
	pointer(crank, MOUSE_BUTTON_LEFT, false)
	key(KEY_V)
	pointer(crank + Vector2(30, 0))
	while g.nav_time() < 26:
		await physics_frame
	check(r.copy.length() > 0 and not r.copy.contains("WEST KEY"), "no early access to the rest of the order")
	await shot("incoming")
	check(r.rows.is_empty(), "no automatic log")
	var partial: String = r.copy
	key(KEY_L)
	while g.nav_time() < 50:
		await physics_frame
	check(r.copy.contains("RED CROWN") and r.copy.contains("WEST KEY") and r.rows.size() == 1 and r.rows[0].text == partial, "later letters do not change an earlier entry")
	if failures: return
	key(KEY_L)
	key(KEY_L)
	click(desk.LOG.position + Vector2(12, 15))
	await physics_frame
	await physics_frame
	check(r.rows.size() == 2 and r.relay.is_empty(), "a single new entry, not yet passed")
	check(desk.selected == r.rows[0].id, "a delayed log confirmation must not undo an explicit selection")
	key(KEY_DOWN)
	click(desk.SEND.get_center())
	await physics_frame
	await physics_frame
	check(r.relay.get("text", "") == r.copy and g.nav.rows.is_empty() and not g.nav.order, "pass the copy without plotting or calling a course")
	print("RADIO received ", r.copy, " on ", r.kc, " kc")
	await shot("desk")
	key(KEY_V)
	await shot("logged")
	key(KEY_V)


func hatch() -> void:
	await walk_to(g.HATCH)
	var r = g.radio
	key(KEY_B)
	key(KEY_P)
	await physics_frame
	await physics_frame
	check(r.power and r.kc == 5350 and r.copy.is_empty() and r.rows.size() == 2, "gunner hears the set but cannot work it; keep the log only")
	var tr = g.bomber.parts.turrets.radio
	var feed = g.bomber.parts.chutes.filter(func(c): return c.get("gun") == "radio")
	check(feed.size() == 1 and tr.tips.size() == 1, "one flexible gun with live feed")
	if failures: return
	var beam = g.bomber.find_child("Radio_carriage", true, false)
	var start: Basis = beam.global_basis
	var end: Vector3 = feed[0].ends[1].position
	g.look(Vector2(0, 1000))
	g.firing = true
	for i in 24: await physics_frame
	check(g.ammo[g.HATCH] == 300 and g.combat.bullets.is_empty(), "do not fire into the fin")
	await shot("mask")
	# The aerial lies about five degrees off the centreline at the low stop.
	for dx in [50, -100]:
		g.look(Vector2(dx, 0))
		for i in 20: await physics_frame
		check(g.hatch_masked() and g.ammo[g.HATCH] == 300, "keep low shots clear of the tail wires")
	g.look(Vector2(-2000, -2000))
	for i in 52: await physics_frame
	g.firing = false
	var actual: Vector3 = -(tr.node.basis * tr.pivot.basis).z
	var sight := Basis.from_euler(Vector3(g.aim_pitch, g.aim_yaw, 0)) * Vector3.FORWARD
	check(actual.angle_to(sight) < 0.005 and not beam.global_basis.is_equal_approx(start), "inclined carriage follows the sight at full travel")
	# The ring and front bead are both 150 mm above the bore. Keep the eye
	# on that line even when the slope of the ring mount rolls the gun.
	var ring: Vector3 = tr.node.transform * tr.pivot.transform * (g.Model.GUNS.radio.guns[0] + Vector3(0, 0.15, 0.35))
	var eye: Vector3 = g.sight(g.HATCH, Vector2(tr.pitch, tr.yaw))
	check((ring - eye).angle_to(actual) < 0.002, "sight post must not obscure the target")
	# The fixed 600 mm track must clear the sight even at full elevation.
	var rim := Vector3(0, 1.0025, -1.46) - actual.slide(g.Model.HATCH_UP).normalized() * 0.30
	var closest := Geometry3D.get_closest_point_to_segment(rim, eye, ring)
	check(closest.distance_to(rim) > 0.03, "hatch track must clear the sight line")
	# The last bend of the chute used to cross the gunner's eye at full swing.
	var gun: Transform3D = tr.node.transform * tr.pivot.transform * Transform3D(Basis(), g.Model.GUNS.radio.guns[0])
	var bounds: AABB = feed[0].mm[0].mesh.get_aabb().grow(0.02)
	for link: Transform3D in g.Model.chute_links(feed[0], gun):
		var local := link.inverse()
		if bounds.intersects_segment(local * eye, local * (eye + actual)) != null:
			check(false, "belt must not cover the sight")
			break
	check(feed[0].ends[1].position.distance_to(end) > 0.01 and g.ammo[g.HATCH] < 300, "feed follows the firing gun")
	await shot("swing")
	check(r.exercise and g.combat.alive_count() == 0, "radio practice waits for an attack")
	if failures: return
	g.aim_pitch = g.Model.HATCH_REST
	g.aim_yaw = PI
	while g.nav_time() < 56: await physics_frame
	check(g.combat.alive_count() == 1, "one fighter high astern")
	if failures: return
	await shot("hatch")
	# Use the existing tour's lead calculation, never its seat picker.
	g.tours.pick = 60.0
	var before: int = g.ammo[g.HATCH]
	for i in 840:
		g.tours.autoaim(1.0 / 60.0)
		await physics_frame
		if g.combat.kills: break
	g.firing = false
	print("RADIO hatch hits=", g.combat.seen_hits, " rounds=", before - g.ammo[g.HATCH], " kills=", g.combat.kills)
	check(g.cur == g.HATCH and g.combat.kills == 1 and before > g.ammo[g.HATCH], "defend the bomber from the radio hatch")
	g.ammo[g.HATCH] = 1
	g.firing = true
	for i in 20: await physics_frame
	check(g.ammo[g.HATCH] == 0, "stop at the last round")
	g.firing = false
	g.msg_t = 0
	check(not g.radio_desk._hint().contains("astern"), "stand down after the practice attack")
	g._tour_station(0)
	for i in 6: await physics_frame
	await shot("pilot")
	key(KEY_J)
	for i in 3: await physics_frame
	check(r.heard == r.PILOT and not r.notice(r.NAVIGATOR).is_empty(), "pilot answers only for the pilot")
	g._tour_station(g.NAV)
	for i in 6: await physics_frame
	await shot("chart")
	key(KEY_J)
	for i in 3: await physics_frame
	check(r.heard == 3 and not g.nav.order and g.heading() == 0, "both hear it; no automatic turn")
	g.net.restart()
	for i in 3: await physics_frame
	check(not r.power and r.rows.is_empty() and r.exercise and g.ammo[g.HATCH] == 300, "reset set, log, ammunition and exercise")


func reception() -> void:
	var r = g.Radio.new()
	for op in [["power", 0], ["band", 1], ["tune", 500], ["tune", 100]]:
		r.apply(r.edit(op[0], op[1]))
	var on := 0.0
	var off := 0.0
	for sample in r.audio(1202, 600):
		on += sample * sample
	for sample in r.audio(1100, 600):
		off += sample * sample
	check(off > 0 and on > off * 3, "audible keyed carrier above the background hiss")
	var first := 0
	var text := ""
	for t in range(1600, 2700):
		var e: Array = r.listen(t)
		if e:
			r.apply(e)
			if first == 0:
				first = r.revision
				text = r.copy
			elif r.rows.is_empty():
				var log_edit: Array = r.edit("log", first)
				if log_edit: r.apply(log_edit)
				check(not r.rows.is_empty() and r.rows[0].text == text, "a letter received during the round trip cannot alter a logged line")
	check(not r.rows.is_empty() and r.edit("log", first).is_empty(), "do not log the same slip twice")
	check(r.copy.begins_with("…") and not r.copy.contains("RED CROWN"), "late tuning misses the call sign")
	r.apply(r.edit("tune", 4))
	for t in range(4800, 6400):
		var e: Array = r.listen(t)
		if e: r.apply(e)
	check(r.copy.contains("?"), "fading loses letters off frequency")
	r.apply(r.edit("osc", 0))
	var old: int = r.revision
	for t in range(8400, 10000):
		if not r.listen(t).is_empty():
			check(false, "no CW copy with oscillator off")
			break
	check(old == r.revision, "quiet watch does not dirty the log")


func _initialize() -> void:
	await process_frame
	if DisplayServer.get_name() == "headless":
		root.content_scale_size = Vector2i(1280, 720)
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	g = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(g)
	for i in 6:
		await process_frame
	g.choose("nav")
	g.choose("radio")
	check(g.chosen == "radio" and g.picker.get_selected_metadata() == "radio", "choose one exercise")
	await shot("menu")
	g.start_game()
	check(g.STATIONS.size() == 10 and g.TURRET_ORDER.has("radio"), "separate radio desk and hatch stations")
	if not failures:
		await stations()
		check(g.bomber.find_child("Radio_faces", true, false) != null, "separate live receiver and log surfaces")
		check(g.bomber.find_child("Radio_carriage", true, false) != null, "rotate the beam and carriage on the ring")
	if not failures:
		await watch()
	if not failures:
		reception()
		await hatch()
	print("RADIO failures=", failures)
	quit(1 if failures else 0)
