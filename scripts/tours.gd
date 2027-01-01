## Scripted runs for checking the build: the solo tour that saves pictures to _shots/, and the
## host, client and lag tests. main.gd starts one with --tour or --tour=NAME.

var g
var TOURS = {
	"solo": [
		[0.8, "shot", "00_title"], [1.0, "solo"], [1.1, "spawn"], [2.2, "shot", "01_chase"], [2.4, "view", "cockpit"], [4.0, "shot", "02_cockpit"],
		[4.3, "leave"], [4.4, "walk", true], [6.2, "shot", "03_radio_room"], [8.6, "shot", "04_waist"], [9.25, "walk", false],
		[9.3, "yaw", PI / 2], [10.2, "shot", "05_waist_window"], [10.3, "yaw", PI], [10.4, "walk", true], [14.3, "shot", "06_tail"],
		[14.4, "walk", false], [14.6, "station", 2], [14.7, "aim", Vector2(0.04, 3.35)], [14.7, "fire", true], [16.2, "shot", "07_top"],
		[16.4, "station", 4], [16.5, "aim", Vector2(-0.25, 0.0)], [17.9, "shot", "08_left_waist_gun"],
		[18.1, "station", 6], [18.2, "aim", Vector2(-0.15, 0.0)], [19.6, "shot", "09_tail_guns"], [19.8, "fire", false],
		[19.9, "station", 1], [20.0, "aim", Vector2(-0.25, 0.0)], [20.0, "bomb"], [21.4, "shot", "10_nose"],
		[21.6, "station", 0], [21.7, "view", "chase"], [21.8, "orbit"], [23.2, "shot", "11_side"], [23.6, "quit"],
	],
	"host": [
		[0.5, "host"], [1.5, "view", "cockpit"], [2.0, "roll", 1.0], [4.0, "roll", 0.0], [5.0, "shot", "h1_cockpit"],
		[6.0, "spawn"], [8.0, "view", "chase"], [8.1, "orbit"], [9.5, "shot", "h2_chase"],
		[15.5, "leave"], [15.6, "place", Vector3(0.3, 2.31, 3.0)], [17.5, "shot", "h3_sees_gunner"],
		[23.0, "outside"], [23.2, "shot", "h4_client_flying"], [24.5, "inside"], [25.5, "quit"],
	],
	"laghost": [
		[0.5, "host"], [2.0, "leave"], [3.0, "spawnloop", true], [70.0, "quit"],
	],
	"lagclient": [
		[0.3, "join"], [3.0, "autoaim", true], [20.0, "shot", "l1_gunner"], [38.0, "autoaim", false], [38.2, "fire", false],
		[38.5, "station", 0], [39.0, "roll", 1.0], [41.5, "roll", 0.0], [43.0, "roll", -1.0], [45.0, "roll", 0.0],
		[45.5, "shot", "l2_pilot"], [47.0, "quit"],
	],
	"client": [
		[0.3, "join"], [2.5, "shot", "c1_sees_pilot"], [3.0, "yaw", PI], [3.1, "walk", true],
		[13.0, "walk", false], [13.2, "station", 3], [13.4, "fire", true], [15.0, "shot", "c2_left_gun"],
		[17.5, "fire", false], [18.2, "station", 0], [18.5, "roll", -1.0], [20.0, "roll", 0.0],
		[20.5, "shot", "c3_client_pilot"], [22.0, "quit"],
	],
}
var clock := 0.0
var next := 0
var walk := false
var log_t := 0.0
var input := Vector4.ZERO
var spawn := false
var aim := false
var pick := 0.0
var saves: Array[int] = []


## Only the scripted camera tests stage a walker at each stop. Remote tests must
## let a crew update reach the host before asking it to check the new position.
func station(i: int) -> void:
	g.leave_station()
	g._place_at(Vector2(0, -6.78) if i == 0 else g.STATIONS[i].exit, 0.0)
	if not g.net.is_host():
		for frame in 6:
			await g.get_tree().physics_frame
	g.take_station(i)


func step(dt: float) -> void:
	clock += dt
	log_t -= dt
	if log_t <= 0.0 and g.started:
		log_t = 1.0
		var roll = rad_to_deg(asin(clampf(g.bomber.basis.x.y, -1, 1)))
		print("%s t=%.1f abs=(%.0f, %.0f, %.0f) roll=%.0f owners=%s mode=%s cur=%d crew_z=%.2f avatars=%d fighters=%d kills=%d hp=%.1f seen_hits=%d remote_hits=%d/%d lag=%s corr=%.3f fps=%d" % [
			g.tour, clock, g.ox + g.bomber.position.x, g.bomber.position.y, g.oz + g.bomber.position.z, roll, str(g.owners), g.mode, g.cur,
			g.crew.position.z, g.avatars.size(), g.combat.alive_count(), g.combat.kills, g.bomber.hp, g.combat.seen_hits, g.net.remote_hits, g.net.remote_shots,
			str(g.net.st_lag), g.net.corr_max, Engine.get_frames_per_second()])
		g.net.corr_max = 0.0
	if spawn and g.combat.alive_count() < 3:
		g.combat.spawn(500, 900)
	if aim and g.started and not g.dead:
		autoaim(dt)
	var steps: Array = TOURS[g.tour]
	while next < steps.size() and clock >= steps[next][0]:
		var s = steps[next]
		next += 1
		match s[1]:
			"solo":
				g.start_game()
			"host":
				g.my_name = "Host"
				g._on_host()
			"join":
				g.my_name = "Client"
				var addr = "127.0.0.1"
				for a in OS.get_cmdline_user_args():
					if a.begins_with("--join="):
						addr = a.substr(7)
				g.ip_edit.text = addr
				g._on_join()
			"spawn":
				for i in 3:
					g.combat.spawn(500, 900)
			"shot":
				if DisplayServer.get_name() == "headless":
					continue
				var dir = ProjectSettings.globalize_path("res://_shots")
				DirAccess.make_dir_recursive_absolute(dir)
				# PNG compression on this tick stalls a remote pilot long enough to miss inputs.
				var frame: Image = g.get_viewport().get_texture().get_image()
				var path: String = dir + "/" + s[2] + ".png"
				saves.append(WorkerThreadPool.add_task(func():
					if frame.save_png(path) != OK:
						push_error("Could not save " + path)))
				print("%s shot %s" % [g.tour, s[2]])
			"station":
				station(s[2])
			"leave":
				g.leave_station()
			"walk":
				walk = s[2]
			"yaw":
				g.crew.yaw = s[2]
			"place":
				g.leave_station()
				g.crew.place(Vector3(s[2].x, g.floor_at(s[2].z) + 0.45, s[2].z), s[2].y)
			"aim":   # pitch, and yaw from the station's own direction. Being given a station resets
				# the aim, a tick after "station" asks for it, so this has to come later than that
				g.aim_pitch = s[2].x
				g.aim_yaw = g.STATIONS[g.cur].yaw + s[2].y
			"fire":
				g.firing = s[2]
			"bomb":
				g.net.request_bomb()
			"roll":
				input.z = s[2]
			"view":
				g.view = s[2]
			"spawnloop":
				spawn = s[2]
			"autoaim":
				aim = s[2]
			"orbit":
				g.orb_yaw = 1.1
				g.orb_pitch = 0.25
				g.chase_d = 34.0
			"outside":
				g._force_chase = true
				g.orb_yaw = 0.6
				g.orb_pitch = 0.15
			"inside":
				g._force_chase = false
			"quit":
				for task in saves:
					WorkerThreadPool.wait_for_task_completion(task)
				g.get_tree().quit()


## Lag test: pick a gun station that can bear on the nearest fighter, lead it, and fire.
func autoaim(dt: float) -> void:
	var best = null
	var bd = 900.0
	for f in g.combat.fighters:
		if not f.dead:
			var d = f.node.position.distance_to(g.bomber.position)
			if d < bd:
				bd = d
				best = f
	if best == null:
		g.firing = false
		return
	pick -= dt
	var ld = g.bomber.basis.inverse() * (best.node.position - g.bomber.position)
	if pick <= 0.0:
		pick = 1.0
		for i in [2, 3, 4, 5, 6, 1]:
			if _arc_angles(i, ld) == Vector2.INF:
				continue
			if not (i == g.cur and g.mode == "gun") and g.owners[i] == 0:
				station(i)
			break
	if g.mode != "gun":
		return
	var sc: Vector3 = g.bomber.to_global(g.sight(g.cur, Vector2(g.aim_pitch, g.aim_yaw)))
	var p: Vector3 = best.node.position
	for k in 2:   # lead the target: where it will be when the bullet gets there
		var t = p.distance_to(sc) / 880.0
		p = best.node.position + (best.vel - g.bomber.vel) * t
	var a = _arc_angles(g.cur, g.bomber.basis.inverse() * (p - sc))
	g.firing = a != Vector2.INF
	if g.firing:
		g.aim_pitch = a.x
		g.aim_yaw = a.y


## Pitch and yaw for a direction in aircraft space, or Vector2.INF if outside station i's arc.
func _arc_angles(i: int, d: Vector3) -> Vector2:
	var st = g.STATIONS[i]
	if not st.has("yaw"):
		return Vector2.INF
	var yaw = atan2(-d.x, -d.z)
	var pitch = atan2(d.y, Vector2(d.x, d.z).length())
	var dy = wrapf(yaw - st.yaw, -PI, PI)
	if absf(dy) > st.yaw_r or pitch < st.pmin or pitch > st.pmax or Vector2(dy, pitch).length() > st.get("cone", INF):
		return Vector2.INF
	return Vector2(pitch, st.yaw + dy)
