extends RefCounted
## Watches the wheels: measures each take-off and landing for the crew's report, answers for
## Sable tower, and advises the pilot in the practice flights. Runs on the host, except coach(),
## which only reads the bomber. Speeds in the advice are from the wartime training manual.
const Field = preload("res://scripts/field.gd")
const MPH := 0.44704
const FT := 0.3048

var g   # main.gd
var _start := Vector2.INF     # where the take-off run began
var _left := Vector2.INF      # and where the wheels last touched
var _flying := false
var _touched := {}
var _done := false
var _warned := false
var _fail_at := 0.0           # speed at which an engine stops, 0 for never
var _fail := 0


func reset(failure := false) -> void:
	_start = Vector2.INF
	_flying = not g.bomber.down
	_touched = {}
	_done = false
	_warned = false
	_fail = randi_range(0, 3)
	_fail_at = randf_range(65.0, 118.0) * MPH if failure else 0.0


func _here() -> Vector2:
	return g.here()


## Host, each tick after the bomber has moved.
func tick() -> void:
	var b = g.bomber
	if _fail_at > 0.0 and b.speed > _fail_at and _touched.is_empty():
		_fail_at = 0.0
		b.eng[_fail] = 0.0
		g.net.msg_all("Engine %d has failed" % (_fail + 1))
	if b.down:
		_left = _here()
		if b._gs < 1.0:
			_start = _here()
			if not _touched.is_empty() and not _done:
				_done = true
				g.net.report(g.mission.report() + _report())
		if _flying and b.touches > 0:
			_flying = false
			_done = false
			_touched = b.touch.duplicate()
		return
	if not _flying and b.clearance() > 3.0:
		_flying = true
		if _touched.is_empty() and _start.is_finite():
			g.net.msg_all("Airborne at %d mph after %s ft" % [roundi(b.speed / MPH), _thousands(_start.distance_to(_left) / FT)])
	if b.clearance() > 15.0 and b.touches > 0:
		b.touches = 0   # away again: the next touch is a new landing
		b.touch = {}
		_touched = {}
	var p := Field.local(_here())
	if b.clearance() > 120.0:
		_warned = false
	elif not _warned and b.gear > 0.0 and b.vel.y < -0.5 and absf(p.x) < 3500.0 and absf(p.y) < 300.0 and _lined_up():
		_warned = true
		g.net.msg_all("Sable tower: your wheels are up. Go around.")


## Pointing along the runway, one way or the other. Anyone else that low is only passing.
func _lined_up() -> bool:
	return absf(Field.ahead().dot(Vector2(g.bomber.vel.x, g.bomber.vel.z).normalized())) > 0.9


static func _thousands(n: float) -> String:
	var v := roundi(n)
	return str(v) if v < 1000 else "%d,%03d" % [v / 1000, v % 1000]


## One line each. The crew can judge the landing; the report only measures it.
func _report() -> PackedStringArray:
	var b = g.bomber
	var t := _touched
	var p := Field.local(t.at)
	var out := PackedStringArray()
	var fpm := roundi(t.sink / FT * 60.0)
	out.append("Touchdown\t%d mph, sinking %s ft/min · %s" % [roundi(t.speed / MPH), _thousands(fpm),
		"light" if fpm < 180 else "normal" if fpm < 360 else "heavy" if fpm < 600 else "very heavy"])
	# Whichever way it was landed, measure from the end it crossed first.
	var along: float = t.get("way", 1.0) * p.x + Field.LENGTH / 2
	if absf(p.y) < Field.WIDTH / 2 and along > 0.0 and along < Field.LENGTH:
		out.append("Runway\t%s ft from the threshold, %d ft %s of the centreline" % [_thousands(along / FT), roundi(absf(p.y) / FT),
			"right" if p.y * t.get("way", 1.0) > 0 else "left"])
	else:
		out.append("Runway\tMissed it")
	if absf(t.drift) > 1.5:
		out.append("Drift\t%d mph sideways to the %s" % [roundi(absf(t.drift) / MPH), "right" if t.drift > 0 else "left"])
	if b.touches > 1:
		out.append("Bounces\t%d" % (b.touches - 1))
	out.append("Roll\t%s ft to stop" % _thousands(t.at.distance_to(_here()) / FT))
	var hurt := []
	if b.harm & b.COLLAPSED:
		hurt.append("on its belly" if not t.wheels else "landing gear collapsed")
	elif b.harm & (b.TYRE_L | b.TYRE_R):
		hurt.append("burst tyre")
	if b.harm & b.PROPS:
		hurt.append("propellers bent")
	out.append("Damage\t" + (", ".join(hurt).capitalize() if hurt else "None"))
	return out


## Sable tower answers the pilot. It knows the wind and what it can see from the balcony.
func tower() -> String:
	var b = g.bomber
	var p := Field.local(_here())
	var away := p.length()
	if away > 40000.0:
		return "No answer from Sable tower. Too far out."
	# The wind at the field, not at the aircraft.
	var there: Vector3 = g.weather.steady(Field.CENTRE, 10.0, b._t)
	var wind := Vector2(there.x, there.z)
	var from := posmod(roundi(rad_to_deg(atan2(-wind.x, wind.y)) / 10.0) * 10, 360)
	var air := "wind calm" if wind.length() < 1.0 else "wind %03d° at %d" % [from if from else 360, roundi(wind.length() / MPH)]
	var t: float = b._t
	var d: float = g.weather.depth(Field.CENTRE, t)
	if d > 0.05:
		var miles: float = g.weather.sight(Field.CENTRE, 10.0, t) / 1609.0
		air += ", cloud %s ft, visibility %s" % [_thousands(roundi(g.weather.base(Field.CENTRE, t) / FT / 100.0) * 100.0),
			"good" if miles > 6.0 else "%d miles" % roundi(miles) if miles > 2.75 else "%s miles" % ("%.1f" % snappedf(miles, 0.5)).trim_suffix(".0") if miles > 1.25 else "1 mile"]
		if g.field.lit():
			air += ". The lights are on"
	if b.down:
		if absf(p.y) < 40.0:
			return "Sable tower: clear to take off, %s." % air
		return "Sable tower: taxi to the south-east end, %s." % air
	if away < 2500.0 and b.gear > 0.0 and b.position.y < 200.0 and absf(p.y) < 300.0 and _lined_up():
		return "Sable tower: your wheels are up. Go around."
	return "Sable tower: land heading 310°, %s. Field at sea level." % air


# --- advice ------------------------------------------------------------------------------

func coach() -> String:
	var b = g.bomber
	var mph: float = b.speed / MPH
	if b.down:
		if b.harm & (b.COLLAPSED | b.PROPS):
			return "Down. Close the throttles and wait for the crash wagon."
		if b.engines_alive() < 4 and b._gs < 1.0 and b.touches == 0 and g.flight().get("cold", false):
			for i in 4:
				if not b.turning(i):
					if b.starter[i] <= 0.0:
						return "{start%d} winds up number %d's starter" % [i + 1, i + 1]
					return "Winding…" if b.starter[i] < 0.8 else "{start%d} again to mesh it" % (i + 1)
		var p := Field.local(_here())
		if absf(p.y) > 40.0 and b.touches == 0:
			return "{park} parking brake  ·  {tail_lock} unlocks the tail wheel  ·  taxi ahead to the end, then right and right again  ·  {brakes} with {rudder_left} or {rudder_right} brakes one wheel"
		if b.touches > 0:
			return "Stick back · keep straight with rudder · brake gently" if b._gs > 8.0 else "Down. Wait for the report, or go again"
		if not b.tail_lock:
			return "Line up with the runway, then lock the tail wheel  {tail_lock}"
		if b.flap_target == 0.0 and b._gs < 5.0:
			return "Lower a quarter flap  {flaps_down}"
		if b.parked:
			return "Release the parking brake {park}, then open the throttles steadily {power_up}"
		if b.engines_alive() < 4:
			return "Engine out: close the throttles and brake, or keep straight and go" if mph < 100 else "Keep straight. Lift off at 110 mph and stay low until 125"
		return "Keep straight with {rudder_left} {rudder_right}  ·  tail slightly low" if mph < 105 else "Ease the stick back"
	var h: float = b.clearance()
	if b.touches > 0 or h < 12.0 and b.gear == 0.0 and b.vel.y < 0.3 and b.flaps > 0.5:
		return "Throttles closed · hold it off, nose a little up, and let it settle"
	if b.vel.y > 1.0 and not b.gear_up and b.flaps < 0.6:
		return "Gear up  {gear}" if h > 10.0 else "Hold it steady and let the speed build"
	if b.vel.y > 1.0 and b.flap_target > 0.0 and b.gear_up:
		return "Flaps up above 140 mph" if mph < 140 else "Flaps up  {flaps_up}"
	var q := Field.local(_here())
	var inbound: bool = Field.ahead().dot(Vector2(b.vel.x, b.vel.z).normalized()) > 0.85 and q.x < 0.0
	if inbound and q.x > -9000.0 and absf(q.y) < 1500.0:
		if b.gear_up:
			return "Gear down {gear}, below 180 mph" if mph < 180 else "Slow to 180 mph for the gear"
		if b.flap_target < 1.0:
			return "Flaps down in stages {flaps_down}, below 147 mph" if mph < 147 else "Slow to 147 mph for the flaps"
		var slope := h / maxf(1.0, -q.x - Field.LENGTH / 2 + Field.AIM)
		var where := "on the glide" if absf(slope - 0.056) < 0.014 else "high: less power" if slope > 0.056 else "low: more power"
		return "%d mph, aim for 120 · %s" % [roundi(mph), where]
	return "Climb to 1,000 ft, turn left and fly back past the field, then turn left twice to land on 310°"
