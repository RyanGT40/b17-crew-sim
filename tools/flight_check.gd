extends SceneTree
## Fixed-tick flight and replay checks, no graphics device required.
const Bomber = preload("res://scripts/bomber.gd")
const Net = preload("res://scripts/net.gd")
const DT := 1.0 / 60.0
var failures := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		printerr("FAIL: ", what)
		failures += 1


func run_for(b, ticks: int, input := Vector4.ZERO, manual := true) -> void:
	for i in ticks:
		b.step(DT, input, manual, false, false)


func _initialize() -> void:
	var b = Bomber.new()
	b.reset()
	if not b.has_method("operate"):
		printerr("FAIL: no flight controls")
		b.free()
		quit(1)
		return
	check(b.gear == 1.0 and b.flaps == 0.0, "airborne start clean")
	run_for(b, 600)
	var cruise = b.speed
	check(absf(cruise - 105.0) < 2.0 and absf(b.position.y - 2400.0) < 10, "trimmed cruise")
	b.reset()
	b.operate("gear")
	b.operate("flaps_down")
	run_for(b, 60)
	check(b.gear > 0 and b.gear < 1 and b.flaps > 0 and b.flaps < 0.25, "powered travel")
	run_for(b, 540)
	check(b.gear == 0.0 and b.flaps == 0.25 and b.speed < cruise - 2, "extension adds drag")
	print("CLEAN ", cruise, " CONFIGURED ", b.speed)
	b.operate("gear")
	b.operate("flaps_up")
	b.operate("trim_up")
	run_for(b, 150)
	var state = b.pack_state(4200, -2200)
	var copy = Bomber.new()
	copy.reset()
	copy.unpack_state(state, 4200, -2200)
	for plane in [b, copy]:
		run_for(plane, 450)
		check(plane.gear == 1 and plane.flaps == 0 and plane.trim > 0, "reverse travel and trim")
	check(copy.position.distance_to(b.position) < 0.02 and copy.vel.distance_to(b.vel) < 0.02, "predict and replay")
	b.reset()
	b.basis = Basis(Vector3.BACK, PI / 6)
	run_for(b, 60)
	check(b.basis.z.x > 0.03 and b.basis.z.x < 0.08, "coordinated left turn")
	b.operate("autopilot")
	run_for(b, 1200)
	check(absf(b.basis.x.y) < 0.01 and absf(b.position.y - b.ap_alt) < 8, "wings level and height hold")
	b.reset()
	b.speed = 43.0
	b.throttle = 0.0
	run_for(b, 120)
	check(b.stalled() and b.vel.y < -4.0, "low speed loss of lift")
	b.reset()
	b.eng[0] = 0.0
	run_for(b, 300)
	check(b.speed < cruise and b.vel.x < -0.1, "lost power and yaw toward dead engine")
	b.reset()
	run_for(b, 180, Vector4(0.4, 0, 0, 0))
	check(b.vel.y > 0.0 and b.speed < cruise and b.vel.y < -b.basis.z.y * b.speed, "flight path lags nose and climb costs speed")
	b.reset()
	b.steer = 1.0
	run_for(b, 120)
	check(absf(b.basis.x.y) < 0.02, "sight leaves a hand-flown aircraft alone")
	b.operate("autopilot")
	run_for(b, 300)
	check(b.basis.x.y < -0.2 and absf(b.position.y - b.ap_alt) < 25, "coupled sight banks right and holds height")
	b.free()
	copy.free()
	late_inputs()
	print("FLIGHT failures=", failures)
	quit(1 if failures else 0)


## A remote pilot's inputs reach the host unevenly. The host may only fly steps the pilot has
## flown too: each extra one moves the pilot's view by a tick's travel, about 1.75 m.
func late_inputs() -> void:
	const LATE := [0, 0, 1, 0, 2, 0, 0, 1, 0, 0, 0, 2, 1, 0]
	var net = Net.new()
	var extra := 0
	for tick in range(1, 601):
		for n in range(maxi(1, tick - 10), tick + 1):   # input n is sent on tick n, and takes 6 or more
			if n + 6 + LATE[n % LATE.size()] == tick:
				for k in range(maxi(1, n - 3), n + 1):   # every message repeats the last few
					if k > net.pilot_ack:
						net.pilot_inputs[k] = [Vector4(0, 0, k, 0), Vector2.ZERO]
		var before: int = net.pilot_ack
		var steps: Array = net.host_pilot_inputs()
		if before >= 0:
			extra += steps.size() - (net.pilot_ack - before)
	check(extra == 0, "host flew %d steps the pilot didn't" % extra)
	check(net.pilot_ack > 585, "host keeps up with the pilot, reached input %d of 594" % net.pilot_ack)
	net.free()
