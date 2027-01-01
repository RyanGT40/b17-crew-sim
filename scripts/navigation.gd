extends RefCounted
## The notebook carried in this aircraft. Coordinates are metres east and SOUTH of the
## departure fix, just like world X/Z. No operation takes the bomber's position.
signal changed(op: String)

const MILE := 1609.344  # statute miles, to agree with the pilot's mph dial
const MAX_ROWS := 48
const NOW := -1
const WATCH := -2
const AUTO := -3
const VARIATION := -10   # of the compass over the strait, degrees, east positive. Printed on the chart
const MOST_SET := 30     # as far as the knob on the master indicator turns
const MOST_DRIFT := 40   # the end of the drift meter's scale
const MOST_WIND := 60    # the edge of the flight computer's disc, mph

var ground := false     # the flight began on the ground, so nobody was at D.P. at 0800
var epoch := 0          # host tick at 0800
var revision := 0       # also the serial number of the last edit
var rows := []          # ink on the chart and the corresponding lines of the log
var hack := 0           # time last marked, seconds after departure
var readings := Vector2i(0, 235)  # true heading and mph when the watch was marked
var order := 0          # row called to the pilot, 0 for none
var call_id := 0        # a repeated call needs a fresh readback
var roger := false
var wind := Vector2i.ZERO    # as the navigator found it: the bearing it blows FROM, and mph. Legs inked from now on allow for it
var variation := VARIATION   # as set on the master indicator. Set right, the compass reads true


func reset(tick: int, from_ground := false, set_to := VARIATION) -> void:
	epoch = tick
	ground = from_ground
	wind = Vector2i.ZERO
	variation = set_to
	revision = 0
	rows.clear()
	hack = 0
	readings = Vector2i(0, 235)
	order = 0
	call_id = 0
	roger = false
	changed.emit("reset")


static func clock(t: int) -> String:
	return "%02d:%02d:%02d" % [(8 + t / 3600) % 24, t / 60 % 60, t % 60]


static func bearing(d: Vector2) -> int:
	return posmod(roundi(rad_to_deg(atan2(d.x, -d.y))), 360)


static func duration(d: Vector2, mph: int) -> int:
	return roundi(d.length() * 3600.0 / (MILE * mph))


static func instruction(leg: Dictionary, now: int) -> String:
	var when := "At %s" % clock(leg.at) if leg.at > now else "Steer"
	return "%s  %03d° T   ETA %s" % [when, leg.steer, clock(leg.eta)]


static func toward(degrees: float) -> Vector2:
	return Vector2.UP.rotated(deg_to_rad(degrees))


## The wind triangle: what to steer to make good a track, and the speed over the ground.
static func allow(track: int, mph: int, from: Vector2i) -> Vector2i:
	var along := toward(track)
	var push := -toward(from.x) * from.y
	var lean := asin(clampf(-push.dot(along.rotated(PI / 2)) / mph, -1.0, 1.0))
	return Vector2i(posmod(roundi(track + rad_to_deg(lean)), 360), roundi(mph * cos(lean) + push.dot(along)))


## What one drift reading says about the wind: that it lies somewhere on a line. Gives a point on
## the line and the way it runs, in mph, out from the middle towards where the wind comes from.
static func drift_line(reading: Dictionary) -> Array:
	var over := toward(reading.course + reading.drift)
	return [(toward(reading.course) - over * cos(deg_to_rad(reading.drift))) * reading.mph, over]


static func wind_text(from: Vector2i) -> String:
	return "%03d° / %d mph" % [posmod(from.x - 1, 360) + 1, from.y] if from.y else "none noted"


static func drift_text(degrees: int) -> String:
	return "%d° %s" % [absi(degrees), "right" if degrees > 0 else "left"] if degrees else "none"


static func variation_text(degrees: int) -> String:
	return "%d%s" % [absi(degrees), "W" if degrees < 0 else "E" if degrees else ""]


func find_row(id: int) -> Dictionary:
	for row in rows:
		if row.id == id:
			return row
	return {}


## Resolve joins on the host in stroke order. The reader can put down the next
## line before the first one has had time to come back over the network.
func leg_start(base: int, now: int, point: Vector2) -> int:
	if base == AUTO:
		if point == Vector2.ZERO:
			# Start from the time marked overhead, once there is one.
			return 0 if not ground else hack if hack > 0 else now
		for i in range(rows.size() - 1, -1, -1):
			if rows[i].b == point:
				return rows[i].eta
		return now
	if base == 0:
		return 0
	if base == NOW:
		return now
	if base == WATCH:
		return hack
	return find_row(base).get("eta", -1)


## Host only. Reduce a pencil gesture to one reliable, numbered edit. For observations
## the crewman supplies the point; the host copies the watch and repeaters, never a fix.
func edit(op: String, a: Vector2, b: Vector2, value: int, base: int, now: int, heading: int, mph: int) -> Array:
	var n := revision + 1
	match op:
		"ack":
			if order != 0 and value == call_id and not roger:
				return [n, op, value]
		"call":
			# A just-drawn line has two ends but no row number on the client yet.
			if value == 0 and not rows.is_empty() and rows.back().a == a and rows.back().b == b:
				value = rows.back().id
			if find_row(value).get("kind") == "leg":
				return [n, op, value]
		"erase":
			if not find_row(value).is_empty():
				return [n, op, value]
		"hack":
			return [n, op, now, Vector2i(heading, mph)]
		"drift":
			# An angle has no place on the chart, and a point at infinity is near nothing there.
			if rows.size() < MAX_ROWS and absi(value) <= MOST_DRIFT:
				return [n, op, Vector2.INF, Vector2.INF, now, heading, mph, value]
		"wind":
			# a: the pencil on the computer's disc, mph out towards where the wind comes from.
			if a.is_finite() and a.length() <= MOST_WIND + 1.0:
				var strength := roundi(a.length())
				return [n, op, Vector2i(bearing(a), strength) if strength else Vector2i.ZERO]
		"variation":
			if absi(value) == 1 and absi(variation + value) <= MOST_SET:
				return [n, op, variation + value]
		"leg", "fix", "dr":
			if rows.size() >= MAX_ROWS or not a.is_finite() or a.length() > 1000000.0:
				return []
			if op != "leg":
				if base == WATCH:
					return [n, op, a, a, hack, readings.x, readings.y, 0]
				return [n, op, a, a, now, heading, mph, 0]
			var at := leg_start(base, now, a)
			if at < 0 or value < 50 or value > 450 or not b.is_finite() or b.length() > 1000000.0:
				return []
			var track := bearing(b - a)
			if a.distance_to(b) >= 50 and a.distance_to(b) <= 50000 and allow(track, value, wind).y >= 20:
				return [n, op, a, b, at, track, value, wind]
	return []


## A leg keeps the wind it was worked with (e[7]). course is its track, steer what the pilot is told,
## mph the speed through the air and gs over the ground. For an observation, course and mph are what
## the compass and the airspeed dial read, and a drift reading has the angle in e[7].
func _row(e: Array) -> Dictionary:
	var row := {"id": e[0], "kind": e[1], "a": e[2], "b": e[3], "at": e[4], "course": e[5], "mph": e[6], "extra": e[7],
		"steer": e[5], "gs": e[6], "eta": e[4]}
	if row.kind == "drift":
		row.drift = e[7]
	elif row.kind == "leg":
		var plan := allow(row.course, row.mph, e[7])
		row.steer = plan.x
		row.gs = plan.y
		row.eta += duration(row.b - row.a, row.gs)
	return row


func apply(e: Array) -> void:
	if e[0] <= revision:
		return
	revision = e[0]
	match e[1]:
		"hack":
			hack = e[2]
			readings = e[3]
		"call":
			order = e[2]
			call_id = revision
			roger = false
		"ack":
			roger = true
		"wind":
			wind = e[2]
		"variation":
			variation = e[2]
		"erase":
			rows.erase(find_row(e[2]))
			if order == e[2]:
				order = 0
				roger = false
		_:
			rows.append(_row(e))
	changed.emit(e[1])


## Once on boarding. Don't put sheets of paper in the 20 Hz flight snapshots.
func pack() -> Array:
	var ink := []
	for r in rows:
		ink.append([r.id, r.kind, r.a, r.b, r.at, r.course, r.mph, r.extra])
	return [epoch, revision, hack, readings, order, call_id, roger, ink, ground, wind, variation]


func unpack(p: Array) -> void:
	reset(p[0], p[8], p[10])
	wind = p[9]
	revision = p[1]
	hack = p[2]
	readings = p[3]
	order = p[4]
	call_id = p[5]
	roger = p[6]
	for e in p[7]:
		rows.append(_row(e))
	changed.emit("reset")
