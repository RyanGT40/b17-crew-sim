extends RefCounted
## The navigator's radio compass, an SCR-269-G: a receiver whose loop aerial can be turned. A loop takes
## in nothing from a station it faces squarely, so the navigator turns it until the tone fades, and the
## pointer then lies along the line to the station. Which end points at it, the loop can't say. On COMP
## the set adds a plain aerial, which can, and a motor keeps the loop turned.
##
## It is worked out from the field the loop sits in, so it has the faults of the real one: a bank tilts
## the loop and spoils the bearing, a weak signal makes a broad null, and rain and lightning drown the
## plain aerial long before the shielded loop. The set never knows where the aircraft is.
##
## Settings belong to the aircraft, like the chart. The navigator's machine turns his loop at once and
## tells the others when his hand has been still for a moment.
const Beacons = preload("res://scripts/beacons.gd")
const Radio = preload("res://scripts/radio.gd")
const Model = preload("res://scripts/b17_model.gd")
const BANDS := [Vector2i(200, 410), Vector2i(410, 850), Vector2i(850, 1750)]
const SWITCH := ["OFF", "COMP", "ANT", "LOOP"]
enum { OFF, COMP, ANT, LOOP }
const REACH := 160000.0   # metres at which a beacon is no louder than the set's own noise
const SHARP := 4.0        # kilocycles off tune at which a station is gone
const SLOW := 6.0         # degrees a second with the L-R switch held over,
const FAST := 36.0        # and with it pushed in as well
const SEEK := 120.0       # degrees a second of motor for each radian the loop is off, on COMP,
const MOTOR := 40.0       # and the most it can do
const STRIKE := 60.0      # lightning close by, against the same noise
const TONE := 1020.0      # hertz

var g   # main.gd
var way := OFF
var band := 0
var kc := 300
var audio := 6
var loop := 0.0           # the pointer's arrow, degrees clockwise from the nose
var hand := 0.0           # degrees a second, while the L-R switch is held over
var heard := ""           # the last call that came through, for those who don't read Morse
var _from := ""           # and whose it was
var _tracks := {}
var _last := 0
var _told := []
var _was := []
var _still := 0.0
var _phase := 0.0
var _gain := 0.0
var _noise := RandomNumberGenerator.new()


func setup() -> void:
	g.nav.changed.connect(_changed)


## Somebody else's hand on the set, or a new flight.
func _changed(op: String) -> void:
	if op == "reset" or op == "set" and g.mode != "nav":
		way = g.nav.finder[0]
		band = g.nav.finder[1]
		kc = g.nav.finder[2]
		audio = g.nav.finder[3]
		loop = g.nav.finder[4]
		hand = 0.0
		heard = ""
		_told = _setting()
		_was = _told


func _setting() -> Array:
	return [way, band, kc, audio, -1 if way == COMP else roundi(loop)]


## The loop's own angle goes along too, for whoever sits down next.
func tell() -> void:
	if _setting() != _told:
		_told = _setting()
		g.net.request_nav("set", Vector2(loop, audio), Vector2.ZERO, way + 4 * band, kc)


# --- the air -------------------------------------------------------------------------------

func stations() -> Array:
	return Beacons.on_air(g.flight())


## The loudest station at this setting of the dial, and how many times louder than the set's own
## noise it is. Nothing if there is none.
func station() -> Array:
	var best := {}
	var most := 0.0
	for s in stations():
		var away := Vector2(g.here().distance_to(s.at), g.bomber.position.y).length()
		var strong: float = REACH / maxf(away, 100.0) * maxf(0.0, 1.0 - absf(kc - s.kc) / SHARP)
		if strong > most:
			best = s
			most = strong
	return [best, most]


## What is left after the loop has been corrected for the metal round it. The handbook allows three degrees.
static func deviation(right: float) -> float:
	return 1.1 * sin(deg_to_rad(2.0 * right + 20.0)) + 0.4 * sin(deg_to_rad(right - 50.0))


## The loop's share of a signal from over there: nothing when it faces the place, most when it is edge
## on. Negative if it has been turned too far clockwise. The field lies level across the signal's path
## whatever the aircraft does, and the loop tilts with the aircraft.
func pick(from: Vector2) -> float:
	var toward: Vector2 = g.here().direction_to(from)
	var a := deg_to_rad(loop - deviation(loop))
	var facing: Vector3 = g.bomber.basis * Vector3(sin(a), 0, -cos(a))
	return Vector3(toward.y, 0, -toward.x).dot(facing)


## The crackle of rain and the crash of lightning, on top of the set's own noise, which counts as one.
func noise() -> float:
	var shielded := way == LOOP
	var t: float = g.bomber._t
	return 1.0 + (2.0 if shielded else 45.0) * g.weather.charge(g.here(), g.bomber.position.y, t) \
		+ (12.0 if shielded else 30.0) * g.weather.crashes(g.here(), t)


func level() -> float:
	var found := station()
	return 0.0 if found[0].is_empty() else found[1] * (absf(pick(found[0].at)) if way == LOOP else 1.0)


# --- the set -------------------------------------------------------------------------------

## Every tick, on every machine.
func tick(dt: float) -> void:
	if way == LOOP:
		loop = fposmod(loop + hand * dt, 360.0)
	elif way == COMP:
		_seek(dt)
	Model.point(g.bomber.parts, loop)
	_listen()
	if g.mode == "nav":
		var now := _setting()
		_still = _still + dt if now == _was else 0.0
		_was = now
		if _still > 0.5:
			tell()


## On COMP the motor turns the loop the way the signal says until nothing is left to correct. It can't
## tell a beacon from a flash of lightning, and with neither it wanders.
func _seek(dt: float) -> void:
	var t: float = g.bomber._t
	var all := noise()
	var turn := (all - 0.75) * (0.5 * sin(t * 0.7) + 0.3 * sin(t * 2.3 + 1.0) + 0.2 * sin(t * 5.1 + 2.0))
	var found := station()
	if not found[0].is_empty():
		turn += found[1] * pick(found[0].at)
		all += found[1]
	for s in g.weather.strikes(g.here(), t):
		turn += STRIKE * s[1] * pick(s[0])
		all += STRIKE * s[1]
	loop = fposmod(loop + clampf(SEEK * turn / all, -MOTOR, MOTOR) * dt, 360.0)


func reading() -> int:
	return roundi(loop) % 360


## The tuning meter, 0 to 1. On LOOP it dips at the null, and static holds it up.
func meter() -> float:
	return 0.0 if way == OFF else clampf(log(Vector2(level(), noise()).length()) / log(200.0), 0.0, 1.0)


## Write down where the pointer is, and what the dial says. Whose bearing it is, and what it means, are
## for the navigator to settle on the chart.
func take() -> void:
	if way != COMP and way != LOOP:
		g.msg("The pointer only works on COMP and LOOP")
	elif g.nav.rows.size() >= g.nav.MAX_ROWS:
		g.msg("Log full. Use the eraser to free a line.")
	else:
		g.net.request_nav("bearing", Vector2.ZERO, Vector2.ZERO, reading(), kc * 2 + int(way == COMP))
		g.desk.base = g.nav.WATCH
		g.msg("Logged at %s · %d kc, pointer %03d°" % [g.nav.clock(g.nav_time()), kc, reading()], 2.5)


# --- in the headphones ---------------------------------------------------------------------

func _track(call: String) -> Dictionary:
	if not _tracks.has(call):
		_tracks[call] = Radio.keying(call, Beacons.CYCLE)
	return _tracks[call]


## A letter of the call is known once all of it has been heard, as at the radio operator's desk.
func _listen() -> void:
	var now: int = g.air_tick()
	var found := station()
	var call: String = found[0].get("call", "") if way != OFF and audio > 0 else ""
	if call != _from:
		_from = call
		heard = ""
		_last = now
	if call != "":
		var clear := level() > 1.5 * noise()
		var ends: Dictionary = _track(call).ends
		for t in range(maxi(_last, now - 60) + 1, now + 1):
			var age := t % (Beacons.CYCLE * 60)
			if ends.has(age):
				var i: int = ends[age].x
				heard = ("" if i == 0 else heard if heard != "" else "…") + (call[i] if clear else "?")
	_last = now


## The tone and the noise, made as the game runs, like the liaison set's. On COMP the set holds the
## volume level by itself, so nothing fades. On ANT and LOOP the knob does it.
func sound(t: int, frames: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(frames)
	if way == OFF or audio == 0:
		_gain = 0.0
		return out
	var found := station()
	var bits: String = "" if found[0].is_empty() else _track(found[0].call).bits
	var s := level()
	var n := noise()
	var loud := s / (s + n) if way == COMP else s / (s + 12.0)
	var rush := 0.5 * n / (s + n) if way == COMP else n / (n + 12.0)
	var step := TAU * TONE / 22050.0
	var i := 0
	while i < frames:
		var tick := i * 60 / 22050
		var on := bits != "" and bits[(t + tick) / Radio.DOT % bits.length()] == "1"
		var end := mini(frames, ceili((tick + 1) * 22050.0 / 60.0))
		while i < end:
			_gain += ((loud if on else 0.0) - _gain) * 0.04
			_phase = fmod(_phase + step, TAU)
			out[i] = (sin(_phase) * _gain * 0.62 + _noise.randf_range(-rush, rush) * 0.5) * audio * 0.1
			i += 1
	return out
