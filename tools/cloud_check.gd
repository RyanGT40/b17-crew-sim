extends SceneTree
## A known bank north of Sable. No renderer or quality setting needed for these tests.
const Weather = preload("res://scripts/weather.gd")
const Flights = preload("res://scripts/flights.gd")
var failures := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		print("CLOUD PROBLEM: ", what)
		failures += 1


func _initialize() -> void:
	var w = Weather.new()
	w.set_up(Flights.of("cruise"))
	var bank := Vector2(0, -4000)
	var eye := Vector3(0, 1450, -2200)
	var far := Vector3(0, 1450, -5700)
	check(w.inside(bank, 1450, 0) > 0.95, "no cloud in the middle of the bank")
	check(w.sight(bank, 1450, 0) < 100, "clear view from inside a cloud")
	check(w.inside(bank, 300, 0) == 0 and w.inside(bank, 4000, 0) == 0, "no top or bottom")
	check(w.inside(bank + Vector2(5000, -2000), 1450, 1000) > 0.95, "drift")
	check(w.inside(bank + Vector2(25600, -25600), 1450, 0) > 0.95, "wrap")
	check(w.transmission(eye, far, 0) < 0.01 and w.transmission(far, eye, 0) < 0.01, "see through bank")
	check(w.transmission(eye, eye + Vector3.FORWARD * 100, 0) > 0.99, "near object hidden")
	check(w.transmission(Vector3(0, 3200, -4000), Vector3(0, 0, -4000), 0) < 0.01, "see sea through bank")
	check(w.transmission(Vector3.ZERO, Vector3.UP * 3200, 0) > 0.99, "no clear gap at departure")
	check(w.transmission(eye, eye, 0) == 1, "coincident points")
	var initial: Vector3 = w.sunward(0)
	check(absf(initial.y - sin(deg_to_rad(48))) < 0.001, "wrong sun elevation at departure")
	check(initial.distance_to(w.sunward(3600)) > 0.15, "stationary sun")
	var shadow: Vector3 = Vector3(0, 1450, -4000) - initial * (1450.0 / initial.y)
	check(w.sun_beam(shadow, initial, 0) < 0.2, "bank casts no shadow")
	check(w.sun_beam(Vector3(0, 3200, -4000), initial, 0) > 0.99, "shade above a bank")
	check(w.sun_beam(shadow, initial, 0) != w.sun_beam(shadow, initial, 1100), "fixed shadow")
	var peer = Weather.new()
	peer.set_up(Flights.of("runway"))
	check(peer.sunward(3600) == w.sunward(3600), "peers disagree about sun")
	for id in ["nav", "radio", "circuit", "final"]:
		w.set_up(Flights.of(id))
		check(w.inside(bank, 1450, 0) == 0, "cloud left on restart into " + id)
		check(w.transmission(eye, far, 0) == 1, "training blocked in " + id)
	w.set_up(Flights.of("foul"))
	check(w.transmission(Vector3.ZERO, Vector3.UP * 900, 700) < 0.01, "see through storm ceiling")
	await process_frame
	var g = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(g)
	g.choose("cruise")
	g.start_game()
	g.process_mode = Node.PROCESS_MODE_DISABLED
	g.bomber.position = Vector3(0, 1450, -4220)
	g.cam.position = g.bomber.position
	var fighter = g.combat._make_fighter(1, Vector3(0, 1450, -3780))
	g.combat.fighters.append(fighter)
	g.combat.update_fighters(1.0 / 60.0)
	check(g.nearest_text() == "—", "range readout reveals a hidden aircraft")
	check(fighter.shoot <= 0.0, "fighter fires through dense cloud")
	g._shift_origin()
	check(g.nearest_text() == "—", "range readout after changing origin")
	g.bomber.position.y = 400.0
	g.cam.position = g.bomber.position
	fighter.node.position.y = 400.0
	fighter.node.reset_physics_interpolation()
	g.combat.update_fighters(1.0 / 60.0)
	check(g.nearest_text() != "—", "aircraft not spotted in clear air")
	check(fighter.shoot > 0.0, "clear sightline still blocked")
	g._return_to_title()
	g.choose("banks")
	g.start_game()
	check(g.bomber.position.y == 1450 and g.combat.spawn_t == INF, "no cloud exercise")
	var entered := false
	var emerged := false
	var shifts := 0
	for i in 3900:
		var origin: Vector2 = g.bomber.origin
		g._physics_process(1.0 / 60.0)
		if origin != g.bomber.origin:
			shifts += 1
		var cover: float = g.weather.inside(g.here(), g.bomber.position.y, g.bomber._t)
		if cover > 0.9:
			entered = true
		if entered and cover == 0.0:
			emerged = true
	check(entered and emerged and shifts >= 2, "straight flight did not enter and leave cloud")
	print("CLOUD flight ", g.here(), " height=", g.bomber.position.y, " shifts=", shifts)
	print("CLOUD failures=", failures)
	quit(int(failures > 0))
