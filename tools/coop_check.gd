extends SceneTree
## Co-op on one PC. This process hosts and starts a second one, which joins it with 100 ms of
## delay each way. The guest flies a bomb run with the Norden sight, walks aft through the crawlway, then
## takes the pilot's seat and works the switches. The host watches his figure all the while. It runs in
## real time, so allow it a minute.
const LAG_MS := 100.0
const REPORT := "user://coop_guest.txt"
const Weather = preload("res://scripts/weather.gd")
const Flights = preload("res://scripts/flights.gd")
var g
var failures := 0
var notes := PackedStringArray()
## The guest's figure as the host has drawn it: frames at each station (-1 on foot), his jacket, the furthest a hand
## has been from what it holds, the fastest he has moved and the lowest his eye has been.
var drawn := {}
var dressed := ""
var hands := 0.0
var fastest := 0.0
var lowest := 9.0
var _was := Vector3.INF
var _when := 0
var _word := Vector3.INF
var _after := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		notes.append("FAIL: " + what)


func _initialize() -> void:
	await process_frame
	g = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(g)
	g.net.lag_ms = LAG_MS
	if "--guest" in OS.get_cmdline_user_args():
		await guest()
		g.net.leave()
		FileAccess.open(REPORT, FileAccess.WRITE).store_string("\n".join(notes))
	else:
		await host()
		print("\n".join(notes))
		print("COOP failures=", failures)
	quit(1 if failures else 0)


func host() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(REPORT))
	g.choose("cruise")
	g._on_host()
	if not g.started:
		check(false, "could not host: " + g.status.text)
		return
	var b = g.bomber
	b.position.y = 900.0   # a shorter fall for the bomb
	g.combat.spawn_t = INF
	g.leave_station()
	var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--path",
		ProjectSettings.globalize_path("res://"), "-s", "res://tools/coop_check.gd", "--", "--guest"])
	var limit := Time.get_ticks_msec() + 90000
	while OS.is_process_running(pid) and Time.get_ticks_msec() < limit:
		await process_frame
		watch()
	if OS.is_process_running(pid):
		OS.kill(pid)
		check(false, "guest did not finish")
	elif OS.get_process_exit_code(pid) != 0:
		failures += 1
	if FileAccess.file_exists(REPORT):
		notes.append(FileAccess.get_file_as_string(REPORT))
	check(dressed != "" and "guest wears the %s and" % dressed in "\n".join(notes), "the guest sees himself in the jacket the host sees him in, %s" % dressed)
	notes.append("the host drew the guest in %d frames in the nose, %d on foot and %d in the pilot's seat: hands within %.1f mm, up to %.1f m/s, eye down to %.2f m"
		% [drawn.get(1, 0), drawn.get(-1, 0), drawn.get(0, 0), hands * 1000, fastest, lowest])
	check(drawn.get(1, 0) > 60 and drawn.get(-1, 0) > 60 and drawn.get(0, 0) > 60, "the host sees the guest at his work and on foot")
	check(hands < 0.012, "the guest's hands stay on what he holds")
	check(fastest < 4.0, "the guest's figure doesn't jump as he walks")
	check(lowest < 0.75, "the guest gets down for the crawlway")
	check(g.combat.bombs_left == g.combat.BOMBS - 1, "host dropped one bomb for the guest")
	check(not b.gear_up and b.flap_target == 0.25, "host moved the switches for the guest")
	await seconds(1.0)
	check(g.owners[0] == 0 and not b.autopilot and not g.norden.tracking(), "a guest who leaves gives up the seat")
	for i in 5:
		g.combat.spawn()
	g.norden.mark = PackedFloat64Array([g.ox, g.oz])
	var size := var_to_bytes(g.net.snapshot()).size()
	notes.append("snapshot with 5 fighters: %d bytes" % size)
	check(size < 1200, "a snapshot has to fit in one packet")


func guest() -> void:
	g.ip_edit.text = "127.0.0.1"
	g._on_join()
	await until(func(): return g.started and g.net.est >= 0.0, 15.0)
	if not g.started:
		check(false, "guest could not join")
		return
	var b = g.bomber
	# Joining late, the guest must hide the same things in cloud as the host: the same tile,
	# drift and flight clock, whatever its graphics. The host's clock has run for about a second
	# by the time a guest joins; one restarted at the join would read nearly zero.
	var host_air = Weather.new()
	host_air.set_up(Flights.of("cruise"))
	var near := Vector3(0, 1450, -2200)
	var beyond := Vector3(0, 1450, -5700)
	var seen: float = g.weather.transmission(near, beyond, b._t)
	notes.append("guest joined %.2f s into the flight; through the bank it sees %.4f of the contrast" % [b._t, seen])
	check(b._t > 0.5 and g.weather.banks and seen < 0.01 and seen == host_air.transmission(near, beyond, b._t), "late guest has the host's clouds")
	g.net.request_station(6)
	await seconds(0.6)
	check(g.owners[6] == 0 and g.mode == "walk", "host refuses a station out of reach")

	await sit(1)
	check(g.mode == "gun" and g.cur == 1, "guest takes the nose")
	g._key(KEY_N)
	var along: Vector3 = b.vel.slide(Vector3.UP).normalized()
	var aim: Vector3 = b.position + along * 2450.0 + along.cross(Vector3.UP) * 200.0
	g.net.request_mark(PackedFloat64Array([g.ox + aim.x, g.oz + aim.z]))
	await until(func(): return g.norden.tracking(), 3.0)
	g._key(KEY_A)
	await until(func(): return g.norden.armed, 3.0)
	check(g.norden.armed, "guest marks and arms")
	await until(func(): return not g.combat.bombs.is_empty(), 30.0)
	check(not g.combat.bombs.is_empty(), "guest sees the automatic release")
	if g.combat.bombs.is_empty():
		return
	var fell := Vector2.ZERO
	while not g.combat.bombs.is_empty():
		var p: Vector3 = g.combat.bombs[0].node.position
		fell = Vector2(g.ox + p.x - g.norden.mark[0], g.oz + p.z - g.norden.mark[1])
		await physics_frame
	notes.append("guest's bomb landed %.1f m from the mark" % fell.length())
	check(fell.length() < 45.0, "guest's bomb lands near the mark")

	g.leave_station()
	var from: float = g.crew.position.z
	g.crew.yaw = PI
	g.tours.walk = true
	await seconds(4.0)
	g.tours.walk = false
	notes.append("guest walked from %.1f to %.1f" % [from, g.crew.position.z])
	check(g.crew.position.z - from > 3.0, "guest walks aft")

	await sit(0)
	check(g.mode == "pilot", "guest takes the pilot's seat")
	g.view = "chase"
	await until(func(): return not g.mates.own.is_empty(), 1.0)
	notes.append("guest wears the %s and sees the host in the %s" % [g.mates.own.root.jacket, g.avatars[1].root.jacket])
	g.view = "cockpit"
	await seconds(1.5)   # the view jumps about 35 m on taking the seat, which is known
	g.net.corr_max = 0.0
	g._key(KEY_G)
	g._key(KEY_BRACKETRIGHT)
	g._key(KEY_P)
	await seconds(4.0)
	check(not b.gear_up and b.gear < 0.8 and b.flaps > 0.15 and b.autopilot, "guest sees the switches answer")
	notes.append("largest prediction correction with gear and flaps moving: %.3f m" % g.net.corr_max)
	check(g.net.corr_max < 0.5, "prediction keeps up with the switches")


## The guest's figure this frame.
func watch() -> void:
	var now := Time.get_ticks_usec()
	for id in g.avatars:
		var a: Dictionary = g.avatars[id]
		if a.tpos.distance_to(_word) > 1.0:                          # this check stood him before his seat
			_after = now + 1000000
		_word = a.tpos
		if a.settle < 1.0 or a.station < -1 or now < _after:
			_was = Vector3.INF
			continue
		drawn[a.station] = drawn.get(a.station, 0) + 1
		dressed = a.root.jacket
		if a.station >= 0:
			var miss: Dictionary = a.root.missed(g.mates.station_pose(a, a.station))
			hands = maxf(hands, maxf(miss.left, miss.right))
		else:
			lowest = minf(lowest, a.high)
			if _was != Vector3.INF:
				if now - _when < 100000:                          # over a tenth of a second: single frames vary too much
					continue
				fastest = maxf(fastest, a.at.distance_to(_was) / ((now - _when) * 1e-6))
		_was = a.at if a.station == -1 else Vector3.INF
		_when = now


## Stand where a player would before taking the station, long enough for the host to see it.
func sit(i: int) -> void:
	g.leave_station()
	g._place_at(Vector2(0, -6.78) if i == 0 else g.STATIONS[i].exit, 0.0)
	await seconds(0.5)
	g.take_station(i)
	await until(func(): return g.mode != "walk", 3.0)


func seconds(t: float) -> void:
	await until(func(): return false, t)


func until(done: Callable, limit: float) -> void:
	var stop := Time.get_ticks_msec() + limit * 1000.0
	while not done.call() and Time.get_ticks_msec() < stop:
		await physics_frame
