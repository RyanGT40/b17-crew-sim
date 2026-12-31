extends SceneTree
## Take-off, climb and landing against the wartime B-17G charts, then what goes wrong when
## they are flown badly. Works on bomber.gd alone. No display.
const Bomber = preload("res://scripts/bomber.gd")
const DT := 1.0 / 60.0
const MPH := 0.44704
const FT := 0.3048
var failures := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		printerr("FAIL: ", what)
		failures += 1


func near(got: float, want: float, share: float, what: String) -> void:
	print("GROUND %-34s %7.0f   chart %5.0f   %+.0f%%" % [what, got, want, (got / want - 1.0) * 100.0])
	check(absf(got / want - 1.0) <= share, what)


func on_runway(pounds := 55000.0) -> Object:
	var b = Bomber.new()
	b.reset()
	b.load = pounds / 55000.0
	b.park_on(Vector3.ZERO, 0.0)
	b.parked = false
	return b


func tick(b, stick := Vector4.ZERO, brakes := Vector2.ZERO) -> void:
	b.step(DT, stick, true, false, false, brakes)


## Attitude that puts the aircraft on a glide (or climb) angle.
func aim(b, glide: float) -> float:
	return clampf(b.incidence() + glide + (glide - b._path) * 1.5, -0.25, 0.15)


func pitch(b) -> float:
	return asin(-b.basis.z.y)


## Holds a pitch attitude and keeps straight, as a pilot would.
func hold(b, attitude: float, power := 0.0, heading := 0.0) -> Vector4:
	if b.down:   # back towards the centreline
		heading += clampf(b.position.x * 0.006, -0.06, 0.06)
	var off: float = wrapf(b.basis.get_euler().y - heading, -PI, PI)
	var bank: float = atan2(b.basis.x.y, b.basis.y.y)
	return Vector4(clampf((attitude - pitch(b)) * 9.0, -1, 1), clampf(-off * 9.0 - b._swing * 12.0, -1, 1),
		clampf(-bank * 4.0 + off * 2.0 * float(not b.down), -1, 1), power)


## Full power, tail low, eased off at 105 mph. Returns ground run and distance to 50 ft, in feet.
func take_off(b) -> Vector2:
	b.flaps = 0.33
	b.flap_target = 0.33
	var run := 0.0
	for i in 60 * 90:
		var fly_off: bool = b.speed > 94.0 * MPH * sqrt(b.load)
		tick(b, hold(b, 0.095 if b.down and fly_off else 0.02 if b.down else aim(b, 0.06), 1.0))
		if run == 0.0 and not b.down:
			run = -b.position.z
		if run > 0.0 and b.clearance() > 50 * FT:
			return Vector2(run, -b.position.z) / FT
	return Vector2(run, INF) / FT


func climb_rate(b) -> float:
	b.reset()
	b.position.y = 1000.0
	b.speed = 135.0 * MPH / sqrt(exp(-1000.0 / 9500.0))
	b.throttle = 0.83   # 1,000 of the 1,200 hp
	b._path = 0.04
	var want := 0.04
	var y0 := 0.0
	for i in 60 * 90:
		if i == 60 * 60:
			y0 = b.position.y
		want += (b.speed * sqrt(exp(-b.position.y / 9500.0)) - 135.0 * MPH) * 0.00006
		tick(b, hold(b, aim(b, want)))
	return (b.position.y - y0) / 30.0 * 60.0 / FT


## A steady approach, a flare and a stop. Returns [sink, touchdown mph, distance over 50 ft, roll].
func land(b, approach_mph := 110.0, flare := true, brake := 0.75) -> Dictionary:
	b.reset()
	b.position = Vector3(0, 90, 0)
	b.gear = 0.0
	b.gear_up = false
	b.flaps = 1.0
	b.flap_target = 1.0
	b.speed = approach_mph * MPH
	b.throttle = 0.4
	b._path = -0.05
	var over := 0.0
	var out := {}
	for i in 60 * 120:
		var h: float = b.clearance()
		var stick := Vector4.ZERO
		var pads := Vector2.ZERO
		if not b.down and out.is_empty():
			if over == 0.0 and h < 50 * FT:
				over = -b.position.z
			var glide := -0.052
			if flare and h < 9.0:
				glide = -maxf(0.010, h * 0.0052)
			var power := clampf((approach_mph * MPH - b.speed) * 0.4 - (b.throttle - 0.4), -1, 1) if h > 12.0 else -1.0
			stick = hold(b, aim(b, glide), power)
		else:
			if out.is_empty():
				out = {"sink": b.touch.sink / FT * 60.0, "mph": b.touch.speed / MPH, "at": -b.position.z, "over": over}
			stick = hold(b, 0.125, -1.0)
			pads = Vector2.ONE * brake if b.down and b.speed < 80 * MPH else Vector2.ZERO
			if b.down and b.speed < 0.5:
				out["roll"] = (-b.position.z - out.at) / FT
				out["total"] = (-b.position.z - over) / FT
				break
		tick(b, stick, pads)
	return out


func _initialize() -> void:
	if not Bomber.new().has_method("park_on"):
		printerr("FAIL: the bomber has no wheels on the ground")
		quit(1)
		return
	charts()
	mistakes()
	settle()
	weather()
	engines()
	replay()
	print("GROUND failures=", failures)
	quit(1 if failures else 0)


func charts() -> void:
	var b = on_runway()
	for i in 120:
		tick(b)
	check(b.down and b.position.z == 0.0 and absf(rad_to_deg(pitch(b)) - 6.9) < 0.2, "sits tail down with the engines idling")
	var d := take_off(b)
	near(d.x, 2050, 0.08, "take-off run, 55,000 lb (ft)")
	near(d.y, 2800, 0.20, "to clear 50 ft, 55,000 lb (ft)")
	near(take_off(on_runway(45000)).x, 1225, 0.15, "take-off run, 45,000 lb (ft)")
	near(take_off(on_runway(65000)).x, 3250, 0.15, "take-off run, 65,000 lb (ft)")
	b = on_runway()
	b.wind = Vector2(0, 20 * MPH)
	near(take_off(b).x, 1400, 0.15, "take-off run into 20 mph (ft)")
	b = Bomber.new()
	near(climb_rate(b), 630, 0.20, "climb, 135 mph (ft/min)")
	b.reset()
	for k in [[0.0, 105], [1.0, 92]]:
		b.flaps = k[0]
		b.position.y = 0.0
		near(b.stall_speed() / MPH, k[1], 0.03, "stall with flaps %d%% (mph)" % (k[0] * 100))
	b.load = 50000.0 / 55000.0
	var l := land(b)
	print("GROUND landing ", l)
	check(l.has("roll") and l.sink < 300 and b.harm == 0, "a normal landing does no damage")
	near(l.get("roll", 0.0), 1350, 0.20, "landing roll, 50,000 lb (ft)")
	b.reset()
	b.load = 1.0
	for i in 60 * 60:
		tick(b)
	check(absf(b.speed - 105.0) < 2.0, "cruise power still gives 235 mph")


func mistakes() -> void:
	var b = Bomber.new()
	b.reset()
	var l := land(b, 110.0, false)
	print("GROUND no flare ", l, " harm ", b.harm)
	check(l.get("sink", 0.0) > 400, "without a flare it arrives hard")

	b = on_runway()   # brakes locked and the stick forward at speed
	b._gs = 45.0
	b.speed = 45.0
	for i in 240:
		tick(b, Vector4(-1, 0, 0, -1), Vector2.ONE)
	check(b.harm & (b.TYRE_L | b.TYRE_R | b.PROPS) != 0, "stamping on the brakes at speed does damage")

	b = on_runway()   # unlocked tail wheel in a fast roll
	b.tail_lock = false
	b._gs = 32.0
	b.speed = 32.0
	b._swing = 0.02
	for i in 600:
		tick(b, Vector4(1, 0, 0, -1))
	var loose: float = absf(b.basis.get_euler().y)
	var spun: bool = b.harm & b.COLLAPSED != 0
	b = on_runway()
	b._gs = 32.0
	b.speed = 32.0
	b._swing = 0.02
	for i in 600:
		tick(b, Vector4(1, 0, 0, -1))
	print("GROUND swing, locked %.0f deg, unlocked %.0f deg" % [rad_to_deg(absf(b.basis.get_euler().y)), rad_to_deg(loose)])
	check(loose > 0.4 and spun and b.harm == 0 and absf(b.basis.get_euler().y) < 0.1, "an unlocked tail wheel lets it ground-loop")

	b = on_runway()   # taxying: unlocked, one brake
	b.tail_lock = false
	for i in 1200:
		tick(b, Vector4(0, 0, 0, 0.3 if b._gs < 5.0 else -1.0), Vector2(0.5, 0) if b._gs > 3.0 else Vector2.ZERO)
	check(b.basis.get_euler().y > 0.6 or b.basis.get_euler().y < -1.0, "one brake turns it on the ground")

	b = on_runway()
	b.parked = true
	b.throttle = 1.0
	for i in 300:
		tick(b)
	check(b.position.z == 0.0, "the parking brake holds full power")

	b = on_runway()
	b.operate("gear")
	for i in 300:
		tick(b)
	check(b.harm & b.COLLAPSED != 0, "raising the gear on the ground drops it on its belly")

	b = Bomber.new()   # wheels up
	b.reset()
	b.position.y = 6.0
	b.speed = 48.0
	b.throttle = 0.0
	b.flaps = 1.0
	b.flap_target = 1.0
	for i in 1200:
		tick(b, hold(b, aim(b, -0.02), -1.0))
	check(b.down and b._gs < 0.5 and b.wreck == "" and b.harm & b.PROPS, "a gentle wheels-up landing is survivable")

	b.reset()
	b.position.y = 200.0
	b.basis = Basis(Vector3.RIGHT, -0.5)
	b._path = -0.45
	for i in 600:
		tick(b, Vector4(-0.3, 0, 0, 0))
	check(b.wreck != "", "diving into the ground is not")

	b.reset()
	b.surface = func(_p): return b.WATER
	b.position.y = 5.0
	b.speed = 47.0
	b.flaps = 1.0
	b.flap_target = 1.0
	b.throttle = 0.0
	for i in 600:
		tick(b, hold(b, aim(b, -0.015), -1.0))
	print("GROUND ditching: ", b.wreck)
	check(b.wreck.begins_with("Ditched"), "a slow, level ditching saves the crew")


## However hard the stick is pulled, the wheels leave the ground once or skip a little. They
## used to let go and grip again on every tick, which shook the whole picture.
func settle() -> void:
	for pull in [0.2, 0.35, 0.5, 0.75, 1.0]:
		var b = on_runway()
		b.flaps = 0.25
		b.flap_target = 0.25
		var was := true
		var at := []
		var up := 0.0
		for i in 60 * 60:
			tick(b, Vector4(pull if b.speed > 38.0 else 0.0, 0, 0, 1))
			if b.down != was:
				was = b.down
				at.append(i)
			up = maxf(up, b.clearance())
			if b.clearance() > 20.0:
				break
		var busiest := 0
		for i in at.size():
			busiest = maxi(busiest, at.filter(func(t): return t >= at[i] and t < at[i] + 60).size())
		print("GROUND stick %.2f back: wheels leave or touch %d times, at most %d in a second, reaches %.0f m" % [pull, at.size(), busiest, up])
		check(busiest <= 3, "wheels don't chatter with the stick %.2f back" % pull)
		check(up > 20.0 and b.wreck == "", "and it gets away")


func weather() -> void:
	var b = on_runway()   # wind from the left
	b.wind = Vector2(7.5, 0)
	var off := 0.0
	for i in 60 * 60:
		tick(b, hold(b, aim(b, 0.045) if not b.down else 0.02 if b.speed < 44 else 0.1, 1.0))
		if b.down:
			off = maxf(off, absf(b.position.x))
		elif b.clearance() > 30.0:
			break
	print("GROUND crosswind take-off strays %.1f m" % off)
	check(not b.down and off < 19.8 and b.harm == 0, "rudder holds a 15 knot crosswind")
	check(b.vel.x > 2.0, "and once airborne it drifts downwind")
	b = on_runway()
	b.wind = Vector2(7.5, 0)
	for i in 60 * 25:
		tick(b, Vector4(0, 0, 0, 1))
	check(b.basis.get_euler().y > 0.1, "left alone it swings into the wind")

	b.reset()   # crabbed on, never straightened
	b.wind = Vector2(9, 0)
	b.gear = 0.0
	b.gear_up = false
	b.flaps = 1.0
	b.flap_target = 1.0
	b.speed = 46.0
	b.position.y = 5.0
	b.basis = Basis(Vector3.UP, asin(9.0 / 46.0))
	b.throttle = 0.0
	for i in 300:
		tick(b, hold(b, aim(b, -0.02), -1.0, asin(9.0 / 46.0)))
		if b.down:
			break
	check(b.down and absf(b.touch.drift) > 5.0, "landing crabbed puts a side load on the wheels")


func engines() -> void:
	var b = on_runway()
	var up := false
	for i in 60 * 80:
		if b.speed > 95 * MPH:
			b.eng[0] = 0.0
		tick(b, hold(b, 0.02 if b.speed < 44 else 0.1 if b.down else aim(b, 0.012 if b.speed < 58 else 0.03), 1.0))
		if b.clearance() > 15.0:
			b.gear_up = true
			up = true
	print("GROUND engine out at 95 mph: height %.0f m after 80 s" % b.position.y)
	check(up and b.position.y > 60.0 and b.wreck == "", "it can go on three engines")

	b = on_runway()   # stopping instead
	for i in 60 * 80:
		if b.speed > 80 * MPH:
			b.eng[0] = 0.0
		var stop: bool = b.eng[0] == 0.0
		tick(b, hold(b, 0.125 if stop else 0.02, -1.0 if stop else 1.0), Vector2.ONE * 0.6 if stop and b.throttle < 0.05 else Vector2.ZERO)
		if stop and b._gs < 0.2:
			break
	print("GROUND rejected at 80 mph, stopped in %.0f m" % -b.position.z)
	check(b._gs < 0.2 and -b.position.z < 1500 and b.harm == 0, "or stop on the runway")

	b = on_runway()
	b.running = 0
	b.throttle = 1.0
	for i in 120:
		tick(b)
	check(b.position.z == 0.0 and b.engines_alive() == 0, "no engines, no thrust")
	b.throttle = 0.2
	b.operate("start1")
	for i in 120:
		tick(b)
	b.operate("start1")
	for i in 120:
		tick(b)
	check(b.engines_alive() == 0, "meshing the starter too soon fails")
	for n in range(1, 5):
		b.operate("start%d" % n)
		for i in 600:
			tick(b)
		b.operate("start%d" % n)
		for i in 180:
			tick(b)
		check(b.engines_alive() == n, "engine %d starts" % n)


## A remote pilot's copy has to agree through a landing: the state array carries everything.
func replay() -> void:
	var a = Bomber.new()
	a.reset()
	a.position = Vector3(0, 5.5, 0)
	a.gear = 0.0
	a.gear_up = false
	a.flaps = 1.0
	a.flap_target = 1.0
	a.speed = 47.0
	a.throttle = 0.0
	a.wind = Vector2(4, 1)
	var b = Bomber.new()
	b.reset()
	b.wind = a.wind
	var worst := 0.0
	for i in 900:
		if i % 60 == 0:
			b.unpack_state(a.pack_state(0, 0), 0, 0)
			b.eng = a.eng.duplicate()
		var stick := hold(a, 0.12 if a.down else aim(a, -0.02), -1.0)
		var pads := Vector2(0.5, 0.3) if a.down else Vector2.ZERO
		tick(a, stick, pads)
		tick(b, stick, pads)
		worst = maxf(worst, a.position.distance_to(b.position))
	print("GROUND replay differs by %.4f m" % worst)
	check(a.down and worst < 0.02, "a landing replays the same from its packed state")
