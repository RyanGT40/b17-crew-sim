extends RefCounted
## The notebook carried in this aircraft. Coordinates are metres east and SOUTH of the
## departure fix, just like world X/Z. No operation takes the bomber's position.
signal changed(op: String)

const MILE := 1609.344  # statute miles, to agree with the pilot's mph dial
const MAX_ROWS := 48
const NOW := -1
const WATCH := -2
const AUTO := -3

var ground := false     # the flight began on the ground, so nobody was at D.P. at 0800
var epoch := 0          # host tick at 0800
var revision := 0       # also the serial number of the last edit
var rows := []          # ink on the chart and the corresponding lines of the log
var hack := 0           # time last marked, seconds after departure
var readings := Vector2i(0, 235)  # true heading and mph when the watch was marked
var order := 0          # row called to the pilot, 0 for none
var call_id := 0        # a repeated call needs a fresh readback
var roger := false


func reset(tick: int, from_ground := false) -> void:
	epoch = tick
	ground = from_ground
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
	return "%s  %03d° T   ETA %s" % [when, leg.course, clock(leg.eta)]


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
		"leg", "fix", "dr":
			if rows.size() >= MAX_ROWS or not a.is_finite() or a.length() > 1000000.0:
				return []
			if op != "leg":
				if base == WATCH:
					return [n, op, a, a, hack, readings.x, readings.y]
				return [n, op, a, a, now, heading, mph]
			var at := leg_start(base, now, a)
			if at < 0 or value < 50 or value > 450 or not b.is_finite() or b.length() > 1000000.0:
				return []
			if a.distance_to(b) >= 50 and a.distance_to(b) <= 50000:
				return [n, op, a, b, at, bearing(b - a), value]
	return []


func _row(e: Array) -> Dictionary:
	return {"id": e[0], "kind": e[1], "a": e[2], "b": e[3], "at": e[4],
		"course": e[5], "mph": e[6], "eta": e[4] + duration(e[3] - e[2], e[6])}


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
		ink.append([r.id, r.kind, r.a, r.b, r.at, r.course, r.mph])
	return [epoch, revision, hack, readings, order, call_id, roger, ink, ground]


func unpack(p: Array) -> void:
	reset(p[0], p[8])
	revision = p[1]
	hack = p[2]
	readings = p[3]
	order = p[4]
	call_id = p[5]
	roger = p[6]
	for e in p[7]:
		rows.append(_row(e))
	changed.emit("reset")
