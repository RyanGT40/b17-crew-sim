extends SceneTree
## The front that crosses the strait: what it does to the air, the light, the radio and the
## aircraft, and whether every machine works out the same storm. No display.
const Flights = preload("res://scripts/flights.gd")
const Field = preload("res://scripts/field.gd")
const Bomber = preload("res://scripts/bomber.gd")
const MPH := 0.44704
const FT := 0.3048
const DT := 1.0 / 60.0
var Weather
var failures := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		printerr("FAIL: ", what)
		failures += 1


func storm():
	var w = Weather.new()
	w.set_up(Flights.of("storm"))
	return w


func _initialize() -> void:
	if not ResourceLoader.exists("res://scripts/weather.gd"):
		check(false, "there is no weather yet")
	else:
		Weather = load("res://scripts/weather.gd")
		fine()
		front()
		handling()
		replay()
	print("STORM failures=", failures)
	quit(1 if failures else 0)


## The other flights keep the steady air they were tuned in.
func fine() -> void:
	for id in Flights.LIST:
		var f: Dictionary = Flights.LIST[id]
		if f.has("front"):
			continue
		var w = Weather.new()
		w.set_up(f)
		var steady: Vector2 = f.get("wind", Vector2.ZERO)
		for t in [0.0, 333.0, 2000.0]:
			check(w.air(Field.CENTRE, 300.0, t) == Vector3(steady.x, 0, steady.y) and w.depth(Field.CENTRE, t) == 0.0
				and w.rain(Field.CENTRE, t) == 0.0 and w.interference(Field.CENTRE, t) == 0.0, "%s: steady, dry and quiet" % id)


func front() -> void:
	var w = storm()
	var again = storm()
	var gate := Vector2(-268, -8469)
	print("STORM  min  Sable: depth  cloud ft  sight mi  wind          Gate Island: depth  sight mi")
	var was := 0.0
	for minute in range(0, 16):
		var t := minute * 60.0
		var d: float = w.depth(Field.CENTRE, t)
		var a: Vector3 = w.steady(Field.CENTRE, 10.0, t)
		print("STORM  %3d  %12.2f  %8d  %8.1f  %03d at %2d mph  %18.2f  %8.1f" % [minute, d, w.base(Field.CENTRE, t) / FT, w.sight(Field.CENTRE, 10.0, t) / 1609.0,
			posmod(roundi(rad_to_deg(atan2(-a.x, a.z))), 360), roundi(a.length() / MPH), w.depth(gate, t), w.sight(gate, 300.0, t) / 1609.0])
		check(d >= was, "the front only comes closer")
		was = d
		for p in [Field.CENTRE, gate]:
			for h in [0.0, 300.0]:
				check(w.air(p, h, t + 0.37) == again.air(p, h, t + 0.37), "the same storm on every machine")
	check(w.depth(Field.CENTRE, 60.0) == 0.0 and w.sight(Field.CENTRE, 10.0, 60.0) > 20000.0, "fine at take-off")
	check(w.depth(Field.CENTRE, 420.0) > 0.8, "over Sable before the quickest crew is back")
	check(w.depth(gate, 330.0) < 0.05 and w.depth(gate, 900.0) > 0.95, "the search starts in the clear, and doesn't end there")
	# At its worst it has to be bad, and still possible to land in.
	var low := INF
	var near := INF
	var far := 0.0
	var gust := 0.0
	for i in 60 * 20:
		var t := 600.0 + i * 0.5
		low = minf(low, w.base(Field.CENTRE, t))
		near = minf(near, w.sight(Field.CENTRE, 10.0, t))
		far = maxf(far, w.sight(Field.CENTRE, 10.0, t))
		var a: Vector3 = w.air(Field.CENTRE, 10.0, t)
		gust = maxf(gust, Vector2(a.x, a.z).length())
	print("STORM  at Sable afterwards: cloud down to %d ft, sight %.1f to %.1f miles, gusts to %d mph" % [low / FT, near / 1609, far / 1609, gust / MPH])
	check(low > 500 * FT and low < 800 * FT, "low cloud, with room under it for an approach")
	check(near > 1500 and far < 5000, "poor visibility that comes and goes")
	check(gust > 28 * MPH and gust < 45 * MPH, "gusts")
	check(w.sight(Field.CENTRE, 600.0, 900.0) < 150.0, "blind inside the cloud")
	# Thunder follows its flash by the time sound takes to get here, so a crew can count the seconds.
	var heard := 0
	for n in range(200, 300):
		var f: Array = w.flash(n)
		if f.is_empty():
			continue
		var at: Vector2 = f[1] + Vector2(1700, 0)      # five seconds away
		var alone := true                              # with no other flash to be heard just then
		for k in range(n - 8, n + 3):
			var o: Array = w.flash(k)
			alone = alone and (k == n or o.is_empty() or absf(o[0] + at.distance_to(o[1]) / 340.0 - f[0] - 5.0) > 6.0 or at.distance_to(o[1]) > 9000.0)
		if alone:
			heard += 1
			check(w.thunder(at, f[0] + 4.9) < 0.02 and w.thunder(at, f[0] + 5.3) > 0.1, "thunder five seconds after a flash 1,700 m away")
	check(heard > 0, "found flashes to listen to")
	check(w.thunder(Field.CENTRE, 10.0) == 0.0, "no thunder from a storm still far off")
	# Rough air has to be smooth from one tick to the next, or the aircraft would jerk.
	var jump := 0.0
	for i in 60 * 60:
		var t := 700.0 + i * DT
		jump = maxf(jump, w.air(Field.CENTRE, 300.0, t + DT).distance_to(w.air(Field.CENTRE, 300.0, t)))
	check(jump < 0.12, "gusts build up over seconds, largest step %.3f m/s" % jump)


func plane(t: float):
	var b = Bomber.new()
	b.reset()
	b.origin = Vector2(0, -3000)
	b.weather = storm()
	b._t = t
	b.position.y = 300.0
	b.ap_alt = 300.0
	b.meet_air()
	b.vel = b.flight_velocity(b.basis, b.speed)
	return b


## Hands off in the worst of it. The gusts have to be felt without throwing the aircraft about.
func handling() -> void:
	var b = plane(1000.0)
	var low := INF
	var high := 0.0
	var bank := 0.0
	var turned := 0.0
	var slow := INF
	var hop := 0.0
	var bumps := 0.0
	var was: Vector3 = b.vel
	for i in 60 * 180:
		b.step(DT, Vector4.ZERO, false, false, false)
		low = minf(low, b.position.y)
		high = maxf(high, b.position.y)
		bank = maxf(bank, absf(atan2(b.basis.x.y, b.basis.y.y)))
		turned = maxf(turned, absf(b.basis.get_euler().y))
		slow = minf(slow, b.speed)
		hop = maxf(hop, b.vel.distance_to(was))
		bumps += absf(b.vel.y - was.y)
		was = b.vel
	var drift := rad_to_deg(Vector2(b.vel.x, -b.vel.z).angle_to(Vector2(-b.basis.z.x, b.basis.z.z)))
	print("STORM  three minutes hands off: height %d to %d ft, bank to %.1f°, heading wandered %.1f°, slowest %d mph, drifting %.1f°, %.2f m/s of bumps a second" % [
		low / FT, high / FT, rad_to_deg(bank), rad_to_deg(turned), slow / MPH, drift, bumps / 180.0])
	check(high - low > 15.0 and high - low < 110.0, "rough, but the autopilot holds on")
	check(rad_to_deg(bank) > 1.5 and rad_to_deg(bank) < 14.0, "wings rock")
	check(rad_to_deg(turned) < 12.0, "and it keeps roughly to its heading while the crew work")
	check(slow > 150 * MPH, "never near the stall at cruise power")
	check(hop < 0.35, "no jerks: the largest change in one tick was %.3f m/s" % hop)
	check(absf(drift) > 4.0, "the wind carries it off its heading")
	b.free()


## A remote pilot's machine replays the last few inputs over every snapshot. The storm has to
## come out the same, from another floating origin too.
func replay() -> void:
	for at in [330.0, 1000.0]:
		var a = plane(at)
		for i in 300:
			a.step(DT, Vector4(sin(i * 0.05) * 0.3, 0, cos(i * 0.03) * 0.3, 0), true, false, false)
		var b = plane(0.0)
		b.origin = Vector2(1500, -1000)
		b.unpack_state(a.pack_state(a.origin.x, a.origin.y), b.origin.x, b.origin.y)
		check(b.vel.distance_to(a.vel) < 0.01, "the wind comes with the snapshot")
		for i in 600:
			for p in [a, b]:
				p.step(DT, Vector4(sin(i * 0.05) * 0.3, 0, cos(i * 0.03) * 0.3, 0), true, false, false)
		var gap := Vector2(a.origin.x + a.position.x - b.origin.x - b.position.x, a.origin.y + a.position.z - b.origin.y - b.position.z).length()
		print("STORM  replayed for ten seconds from %d s: %.4f m apart" % [at, gap])
		check(gap < 0.05, "prediction and host agree in the storm")
		a.free()
		b.free()
