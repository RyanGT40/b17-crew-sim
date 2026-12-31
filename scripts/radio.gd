extends RefCounted
## The aircraft's liaison receiver and watch log. The desk can pass a copy over
## the interphone. It cannot transmit, plot a fix, or issue a steering order.
signal changed(op: String)

const BANDS := [Vector2i(200, 500), Vector2i(1500, 3500), Vector2i(3500, 6000),
	Vector2i(6000, 9500), Vector2i(9500, 13500), Vector2i(13500, 18000)]
const LIMIT := 12
const ATTACK := 55  # seconds from departure in radio practice
const PILOT := 1
const NAVIGATOR := 2
const DOT := 4  # simulation ticks, about 18 words/minute
const CODE := [".-", "-...", "-.-.", "-..", ".", "..-.", "--.", "....", "..", ".---", "-.-", ".-..", "--",
	"-.", "---", ".--.", "--.-", ".-.", "...", "-", "..-", "...-", ".--", "-..-", "-.--", "--.."]
## Fictional Mercer Strait traffic. The schedule on the operator's card gives
## frequencies, call signs and listening times, not the contents of the signals.
const NETS := [
	{"name": "CASTLE", "kc": 4825, "start": 5, "period": 60, "message": "CASTLE KEEP RADIO SILENCE"},
	{"name": "RED CROWN", "kc": 5350, "start": 20, "period": 60, "message": "RED CROWN DIVERT TO WEST KEY HOLD ALT"},
	{"name": "BEACON", "kc": 3750, "start": 10, "period": 60, "message": "BEACON WIND CALM"},
	{"name": "MERCER", "kc": 325, "start": 0, "period": 10, "message": "MR"},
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
var _signals := []
var _source := -1
var _start := -1
var _last := -1
var _clear_ticks := 0
var _noise := RandomNumberGenerator.new()
var _phase := 0.0
var _gain := 0.0


func _init() -> void:
	for station in NETS:
		_signals.append(_keying(station.message))


## One timing track drives both the audible CW and the assisted copy. A letter
## can only appear after the operator has listened to its last element.
static func _keying(text: String) -> Dictionary:
	var bits := ""
	var ends := {}
	for i in text.length():
		if text[i] == " ":
			bits += "0000"   # seven dots between words, including the three below
			continue
		var first := bits.length()
		for element in CODE[text.unicode_at(i) - 65]:
			bits += "10" if element == "." else "1110"
		bits += "00"
		ends[bits.length() * DOT - 1] = Vector2i(i, (bits.length() - first) * DOT)
	return {"bits": bits, "ends": ends}


func reset(practice := false) -> void:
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
	for i in NETS.size():
		if absi(kc - NETS[i].kc) < 10:
			return i
	return -1


static func elapsed(i: int, t: int) -> int:
	var since: int = t - 60 * NETS[i].start
	return -1 if since < 0 else since % (60 * NETS[i].period)


func keyed(i: int, t: int) -> bool:
	var age := elapsed(i, t)
	var track: String = _signals[i].bits
	return age >= 0 and age / DOT < track.length() and track[age / DOT] == "1"


## Game model, not a measured BC-348 response curve. At the edge of the passband
## fading costs characters. The aerial trimmer peaks at mid-travel.
func strength(i: int, t: int) -> float:
	if i < 0 or not power or not osc or volume == 0:
		return 0.0
	var offset: int = absi(kc - NETS[i].kc)
	var fade := 0.86 + 0.14 * sin(t * 0.031 + i)
	return maxf(0, 1.0 - 0.115 * offset) * fade * (1.0 - 0.14 * absi(aerial - 5))


## Phones share the engine's 22,050 Hz stream. Shape the edges of the keyed tone
## to avoid clicks. Tuning through the carrier changes the beat note as well.
func audio(t: int, frames: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(frames)
	if not power or not volume:
		_gain = 0.0
		return out
	var i := channel()
	var hz := 690.0 + beat * 95.0
	if i >= 0:
		hz = absf(hz + (kc - NETS[i].kc) * 180.0)
	var step := TAU * hz / 22050.0
	var n := 0
	while n < frames:
		var tick := t + n * 60 / 22050
		var level := strength(i, tick) if i >= 0 and keyed(i, tick) else 0.0
		var end := mini(frames, ceili((tick - t + 1) * 22050.0 / 60.0))
		while n < end:
			_gain += (level - _gain) * 0.04
			_phase = fmod(_phase + step, TAU)
			out[n] = (sin(_phase) * _gain * 0.62 + _noise.randf_range(-0.12, 0.12)) * volume * 0.1
			n += 1
	return out


func notice(role: int) -> String:
	if relay.is_empty() or heard & role:
		return ""
	return "Radio   %s   ·   [J] Roger" % relay.text


## Host only. Do not reveal a whole message to someone tuning in on the last
## character. Losing a stretch of signal leaves a gap, not a guessed word.
func listen(t: int) -> Array:
	var i := channel()
	var level := strength(i, t)
	if level < 0.16:
		_clear_ticks = 0
		return []
	var age := elapsed(i, t)
	if age < 0:
		return []
	_clear_ticks = _clear_ticks + 1 if level >= 0.50 else 0
	if not _signals[i].ends.has(age):
		return []
	var letter: Vector2i = _signals[i].ends[age]
	var message: String = NETS[i].message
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
## arrives still move the dial twice. Permissions are checked in net.gd.
func edit(op: String, value: int) -> Array:
	var n := revision + 1
	match op:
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
		"pilot", "navigator": heard |= v
		_: set(op, v)
	changed.emit(op)


## Only on boarding. Live updates carry one numbered entry, not the notebook.
func pack() -> Array:
	return [revision, power, band, kc, volume, osc, beat, aerial, light, copy, copy_at, copy_kc,
		rows, relay, call_id, heard, exercise, copy_id]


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
	changed.emit("reset")
