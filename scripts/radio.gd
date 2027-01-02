extends RefCounted
## The aircraft's liaison set and watch log. The desk can pass a copy over the interphone.
## On a mission it can also hold its key down, for a direction-finding station to take a
## bearing on. The answer comes back in Morse. The set never works out a position or a course.
signal changed(op: String)

const BANDS := [Vector2i(200, 500), Vector2i(1500, 3500), Vector2i(3500, 6000),
	Vector2i(6000, 9500), Vector2i(9500, 13500), Vector2i(13500, 18000)]
const LIMIT := 12
const ATTACK := 55  # seconds from departure in radio practice
const PILOT := 1
const NAVIGATOR := 2
const DOT := 4  # simulation ticks, about 18 words/minute
const PAUSE := 8  # dots of silence before a beacon calls again
const CODE := [".-", "-...", "-.-.", "-..", ".", "..-.", "--.", "....", "..", ".---", "-.-", ".-..", "--",
	"-.", "---", ".--.", "--.-", ".-.", "...", "-", "..-", "...-", ".--", "-..-", "-.--", "--.."]
const FIGURES := ["-----", ".----", "..---", "...--", "....-", ".....", "-....", "--...", "---..", "----."]
## Fictional Mercer Strait traffic. The schedule on the operator's card gives
## frequencies, call signs and listening times, not the contents of the signals.
const NETS := [
	{"name": "CASTLE", "kc": 4825, "start": 5, "period": 60, "message": "CASTLE KEEP RADIO SILENCE"},
	{"name": "RED CROWN", "kc": 5350, "start": 20, "period": 60, "message": "RED CROWN DIVERT TO WEST KEY HOLD ALT"},
	{"name": "BEACON", "kc": 3750, "start": 10, "period": 60, "message": "BEACON WIND CALM"},
	{"name": "MERCER", "kc": 325, "start": 0, "period": 10, "message": "MR", "dash": true},
]

var revision := 0
var power := false
var band := 1
var kc := 2500
var volume := 7
var osc := true
var beat := 0
var aerial := 5
var light := true
var copy := ""
var copy_at := 0
var copy_kc := 0
var copy_id := 0
var _slips := {}
var rows := []
var relay := {}
var call_id := 0
var heard := 0
var exercise := false
var nets := NETS        # the stations of this flight
var key_at := -1        # when the transmitting key went down, or was last tuned with it down. -1 while it is up
var hiss := 0.0         # static, 0 to 1. Set by the weather, on every machine
var _answer := {}       # the last station to answer a call: which, when it began, and what it sent
var _signals := []
var _source := -1
var _start := -1
var _last := -1
var _clear_ticks := 0
var _noise := RandomNumberGenerator.new()
var _phase := 0.0
var _gain := 0.0


func _init() -> void:
	_tune_to(NETS)


func _tune_to(stations: Array) -> void:
	nets = stations
	_signals = nets.map(func(station): return keying(station.get("message", ""), station.period if station.get("dash", false) else 0))
	_answer = {}


## One timing track drives both the audible CW and the assisted copy. A letter
## can only appear after the operator has listened to its last element.
## cycle: for a beacon, the seconds from one call to the next, filled with a long dash to take a bearing on.
static func keying(text: String, cycle := 0) -> Dictionary:
	var bits := ""
	var ends := {}
	for i in text.length():
		if text[i] == " ":
			bits += "0000"   # seven dots between words, including the three below
			continue
		var first := bits.length()
		var c := text.unicode_at(i)
		for element in FIGURES[c - 48] if c < 65 else CODE[c - 65]:
			bits += "10" if element == "." else "1110"
		bits += "00"
		ends[bits.length() * DOT - 1] = Vector2i(i, (bits.length() - first) * DOT)
	if cycle:
		bits += "0000"
		bits += "1".repeat(cycle * 60 / DOT - bits.length() - PAUSE) + "0".repeat(PAUSE)
	return {"bits": bits, "ends": ends}


func reset(practice := false, stations := NETS) -> void:
	_tune_to(stations)
	key_at = -1
	revision = 0
	power = false
	band = 1
	kc = 2500
	volume = 7
	osc = true
	beat = 0
	aerial = 5
	light = true
	rows.clear()
	relay = {}
	call_id = 0
	heard = 0
	exercise = practice
	_gain = 0.0
	_clear_copy()
	changed.emit("reset")


func _clear_copy() -> void:
	copy = ""
	copy_at = 0
	copy_kc = 0
	copy_id = 0
	_slips.clear()
	_source = -1
	_start = -1
	_last = -1
	_clear_ticks = 0


func channel() -> int:
	var best := -1
	for i in nets.size():
		if absi(kc - nets[i].kc) < (10 if best < 0 else absi(kc - nets[best].kc)):
			best = i
	return best


## The station that gives this kind of answer, or -1.
func find_net(answers: String) -> int:
	for i in nets.size():
		if nets[i].get("answers", "") == answers:
			return i
	return -1


## The station that would hear a call on this frequency, or -1. We can hear one from further off than that.
func hearer() -> int:
	for i in nets.size():
		if nets[i].has("answers") and absi(kc - nets[i].kc) <= 2:
			return i
	return -1


func can_call() -> bool:
	return nets.any(func(n): return n.has("answers"))


## What station i has on the air: [its text, the timing track, ticks since it began], or nothing.
func sending(i: int, t: int) -> Array:
	if _answer.get("net", -1) == i and t >= _answer.at and (t - _answer.at) / DOT < _answer.track.bits.length():
		return [_answer.text, _answer.track, t - _answer.at]
	if not nets[i].has("message") or t < 60 * nets[i].start:
		return []
	return [nets[i].message, _signals[i], (t - 60 * nets[i].start) % (60 * nets[i].period)]


func keyed(i: int, t: int) -> bool:
	var now := sending(i, t)
	if now.is_empty():
		return false
	var track: String = now[1].bits
	return now[2] / DOT < track.length() and track[now[2] / DOT] == "1"


## Game model, not a measured BC-348 response curve. At the edge of the passband
## fading costs characters. The aerial trimmer peaks at mid-travel. Static drowns what is left.
func strength(i: int, t: int) -> float:
	if i < 0 or not power or not osc or volume == 0 or key_at >= 0:
		return 0.0
	var offset: int = absi(kc - nets[i].kc)
	var fade := 0.86 + 0.14 * sin(t * 0.031 + i)
	return maxf(0, 1.0 - 0.115 * offset) * fade * (1.0 - 0.14 * absi(aerial - 5)) * (1.0 - 0.9 * hiss)


## Phones share the engine's 22,050 Hz stream. Shape the edges of the keyed tone
## to avoid clicks. Tuning through the carrier changes the beat note as well. With the key
## down you hear your own signal instead.
func audio(t: int, frames: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(frames)
	if not power or not volume:
		_gain = 0.0
		return out
	var i := channel()
	var hz := 690.0 + beat * 95.0
	if key_at >= 0:
		hz = 1000.0
	elif i >= 0:
		hz = absf(hz + (kc - nets[i].kc) * 180.0)
	var step := TAU * hz / 22050.0
	var rush := 0.0 if key_at >= 0 else 0.12 + 0.75 * hiss
	var n := 0
	while n < frames:
		var tick := t + n * 60 / 22050
		var level := 0.7 if key_at >= 0 else strength(i, tick) if i >= 0 and keyed(i, tick) else 0.0
		var end := mini(frames, ceili((tick - t + 1) * 22050.0 / 60.0))
		while n < end:
			_gain += (level - _gain) * 0.04
			_phase = fmod(_phase + step, TAU)
			out[n] = (sin(_phase) * _gain * 0.62 + _noise.randf_range(-rush, rush)) * volume * 0.1
			n += 1
	return out


func notice(role: int) -> String:
	if relay.is_empty() or heard & role:
		return ""
	return "Radio   %s   ·   {answer_radio} Roger" % relay.text


## Host only. Do not reveal a whole message to someone tuning in on the last
## character. Losing a stretch of signal leaves a gap, not a guessed word.
func listen(t: int) -> Array:
	var i := channel()
	var level := strength(i, t)
	if level < 0.16:
		_clear_ticks = 0
		return []
	var now := sending(i, t)
	if now.is_empty():
		return []
	var age: int = now[2]
	_clear_ticks = _clear_ticks + 1 if level >= 0.50 else 0
	if not now[1].ends.has(age):
		return []
	var letter: Vector2i = now[1].ends[age]
	var message: String = now[0]
	var fresh := _source != i or _start != t - age
	var line := "" if fresh else copy
	var gap: int = letter.x if fresh else letter.x - _last - 1
	if gap > 0:
		line += " " if not fresh and gap == 1 and message[letter.x - 1] == " " else "…"
	line += message[letter.x] if _clear_ticks >= letter.y else "?"
	_last = letter.x
	_source = i
	_start = t - age
	return [revision + 1, "copy", [line, t / 60 if fresh else copy_at, kc if fresh else copy_kc]]


func logged() -> bool:
	return not rows.is_empty() and rows.back().id == copy_id


func row(id: int) -> Dictionary:
	for r in rows:
		if r.id == id:
			return r
	return {}


## Host only. Knobs are relative, so two clicks made before the first reply
## arrives still move the dial twice. Permissions are checked in net.gd. t: the tick now.
func edit(op: String, value: int, t := 0) -> Array:
	var n := revision + 1
	match op:
		"key":
			if can_call() and (value != 0) != (key_at >= 0):
				return [n, op, t if value else -1]
		"power", "osc", "light":
			return [n, op, not get(op)]
		"band":
			if value == 1 or value == -1:
				return [n, op, posmod(band + value, BANDS.size())]
		"tune":
			if value >= -500 and value <= 500:
				var frequency := clampi(kc + value, BANDS[band].x, BANDS[band].y)
				if frequency != kc:
					return [n, op, frequency]
		"volume", "beat", "aerial":
			if value >= -10 and value <= 10:
				var v: int = get(op) + value
				return [n, op, clampi(v, -4, 4) if op == "beat" else clampi(v, 0, 10)]
		"log":
			if _slips.has(value) and (rows.is_empty() or rows.back().id < value):
				return [n, op, _slips[value]]
		"relay":
			if not row(value).is_empty():
				return [n, op, value]
		"pilot", "navigator":
			var role := PILOT if op == "pilot" else NAVIGATOR
			if call_id and value == call_id and not (heard & role):
				return [n, op, role]
	return []


func apply(e: Array) -> void:
	if e[0] <= revision:
		return
	revision = e[0]
	var op: String = e[1]
	var v = e[2]
	match op:
		"clear": _clear_copy()
		"copy":
			copy = v[0]
			copy_at = v[1]
			copy_kc = v[2]
			# Keep the line the operator actually saw, even if several letters
			# arrive before the request to log it gets back to the host.
			copy_id = revision
			_slips[copy_id] = {"id": copy_id, "at": copy_at, "kc": copy_kc, "text": copy}
			if _slips.size() > 8:
				_slips.erase(_slips.keys()[0])
		"band":
			band = v
			kc = (BANDS[band].x + BANDS[band].y) / 2
			_clear_ticks = 0
		"tune":
			kc = v
			_clear_ticks = 0
		"log":
			rows.append(v)
			if rows.size() > LIMIT:
				rows.pop_front()
		"relay":
			relay = row(v)
			call_id = revision
			heard = 0
		"key":
			key_at = v
			_clear_ticks = 0
		"answer":
			_answer = {"net": v[0], "at": v[1], "text": v[2], "track": keying(v[2])}
		"pilot", "navigator": heard |= v
		_: set(op, v)
	if not power:
		key_at = -1   # a dead set sends nothing
	changed.emit(op)


## Only on boarding. Live updates carry one numbered entry, not the notebook.
func pack() -> Array:
	return [revision, power, band, kc, volume, osc, beat, aerial, light, copy, copy_at, copy_kc,
		rows, relay, call_id, heard, exercise, copy_id, nets, key_at,
		[] if _answer.is_empty() else [_answer.net, _answer.at, _answer.text]]


func unpack(p: Array) -> void:
	_clear_copy()
	revision = p[0]
	power = p[1]
	band = p[2]
	kc = p[3]
	volume = p[4]
	osc = p[5]
	beat = p[6]
	aerial = p[7]
	light = p[8]
	copy = p[9]
	copy_at = p[10]
	copy_kc = p[11]
	rows = p[12]
	relay = p[13]
	call_id = p[14]
	heard = p[15]
	exercise = p[16]
	copy_id = p[17]
	_tune_to(p[18])
	key_at = p[19]
	if p[20]:
		_answer = {"net": p[20][0], "at": p[20][1], "text": p[20][2], "track": keying(p[20][2])}
	changed.emit("reset")
