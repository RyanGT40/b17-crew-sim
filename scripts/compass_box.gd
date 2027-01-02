extends Control
## The radio compass close up: its control box, the navigator's indicator and the card of beacons. Laid
## over the chart, like the flight computer, so that the watch, the compass and the log stay in view.
## radio_compass.gd does the work. The panel is laid out from the dimensioned drawing of the box in the
## 1945 handbook (AN 08-30ARN7-2, figure 2-6), in inches from its top left corner.
const Nav = preload("res://scripts/navigation.gd")
const Beacons = preload("res://scripts/beacons.gd")
const Radio = preload("res://scripts/radio.gd")
const Face = preload("res://scripts/radio_face.gd")
const BOX := Rect2(366, 10, 396, 370)
const INCH := 52.8
const DIAL := Vector2(178, 170)      # the indicator's middle
const ROUND := 128.0                 # and the radius of its scale
const CARD := Rect2(14, 358, 340, 158)
const SAVE := Rect2(366, 472, 396, 44)
const SPREAD := 2.4                  # degrees of the tuning dial to a kilocycle
const WORDS := 0.87                  # inches from the function switch to OFF, COMP, ANT and LOOP
const KNOBS := {"band": Vector2(2.09, 2.57), "audio": Vector2(4.36, 3.57), "loop": Vector2(6.48, 3.57),
	"tune": Vector2(2.07, 5.27), "way": Vector2(5.23, 5.48)}
const SIZES := {"band": 0.45, "audio": 0.72, "loop": 0.62, "tune": 1.30, "way": 0.50}   # how near counts as on it
const POSITIONS := [-72.0, -28.0, 20.0, 66.0]      # OFF COMP ANT LOOP, degrees from straight up
const PAPER := Color("ece2bf")
const INK := Color("293531")
const RED := Color("913c2a")
const LEAD := Color("263b55")
const GLOW := Color("f3e6b4")

var g
var f            # the radio compass
var face := Face.new()
var hover := ""
var press := 0.0       # the L-R switch under the mouse: which way, and 2 if it is pushed in as well
var _crank := INF


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	f = g.finder
	hide()


func let_go() -> void:
	press = 0.0
	_crank = INF
	hover = ""


static func place(inches: Vector2) -> Vector2:
	return BOX.position + inches * INCH


## Which position of the function switch this is, if it is on one of its words.
func _word(p: Vector2) -> int:
	for i in POSITIONS.size():
		if p.distance_to(place(KNOBS.way) + Nav.toward(POSITIONS[i]) * WORDS * INCH) < 19.0:
			return i
	return -1


func mouse(event: InputEventMouse, p: Vector2) -> void:
	hover = "save" if SAVE.has_point(p) else "way" if _word(p) >= 0 else ""
	for id in KNOBS:
		if p.distance_to(place(KNOBS[id])) < SIZES[id] * INCH:
			hover = id
	queue_redraw()
	if event is InputEventMouseMotion:
		if is_finite(_crank):
			var by := int((p.x - _crank) * 0.4)
			if by:
				turn("tune", by)
				_crank += by / 0.4
		return
	if not event.pressed:
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			press = 0.0
			_crank = INF
		return
	var wheel: bool = event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]
	var step := -1 if event.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_RIGHT] else 1
	if hover == "loop":
		if not wheel:
			press = signf(p.x - place(KNOBS.loop).x) * (2.0 if event.button_index == MOUSE_BUTTON_RIGHT else 1.0)
	elif hover == "tune" and not wheel:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_crank = p.x
	elif hover == "way" and _word(p) >= 0 and not wheel:
		f.way = _word(p)
	elif hover == "save":
		if event.button_index == MOUSE_BUTTON_LEFT:
			f.take()
	elif hover != "":
		turn(hover, step)


func turn(what: String, by: int) -> void:
	match what:
		"way": f.way = posmod(f.way + by, f.SWITCH.size())
		"audio": f.audio = clampi(f.audio + by, 0, 10)
		"tune": f.kc = clampi(f.kc + by, f.BANDS[f.band].x, f.BANDS[f.band].y)
		"band":
			f.band = posmod(f.band + by, f.BANDS.size())
			f.kc = f.BANDS[f.band].x if f.band else 300
	queue_redraw()


func key(k: Key) -> void:
	match k:
		KEY_F: turn("way", 1)
		KEY_B: turn("band", 1)
		KEY_COMMA, KEY_PERIOD: turn("tune", 1 if k == KEY_PERIOD else -1)
		KEY_UP, KEY_DOWN: turn("tune", 10 if k == KEY_UP else -10)
		KEY_MINUS, KEY_EQUAL: turn("audio", 1 if k == KEY_EQUAL else -1)
		KEY_SPACE: f.take()


func hint() -> String:
	if f.way == f.OFF:
		return "{function} switches it on. COMP turns the loop for you. LOOP doesn't."
	var found: Dictionary = f.station()[0]
	if found.is_empty():
		return "Nothing on %d kc. Tune for the most swing on the meter." % f.kc
	if f.audio == 0:
		return "Turn the volume up to hear it.  {quieter}{louder}"
	if f.way == f.ANT:
		return "ANT is for listening. Check the call against the card."
	if f.way == f.LOOP:
		return "Turn the loop until the tone fades. {loop_fast} is faster."
	return "Check the call. With the wings level, let the needle settle."


# --- drawing -------------------------------------------------------------------------------

func _label(p: Vector2, text: String, px := 13, col := Face.CREAM) -> void:
	face._label(self, p.x, p.y, text, px, col)


func _text(x: float, y: float, text: String, px := 15, col := INK) -> void:
	g.glyphs.draw(self, g.desk.chart.type, Vector2(x, y), text, px, col)


## A knob with a bar across it for a pointer, as on the box.
func _bar(at: Vector2, degrees: float, long: float, hot: bool) -> void:
	var way := Nav.toward(degrees)
	var side := way.orthogonal()
	draw_circle(at + Vector2(2, 4), 20, Color(0, 0, 0, 0.5), true, -1, true)
	draw_circle(at, 20, Face.BRASS if hot else Color("5d6158"), true, -1, true)
	draw_circle(at, 18, Color("191d1a"), true, -1, true)
	draw_colored_polygon(PackedVector2Array([at - way * 15 + side * 7, at + way * long + side * 4, at + way * long - side * 4, at - way * 15 - side * 7]), Color("2c312d"))
	draw_line(at + way * 6, at + way * (long - 1), Face.CREAM, 2.5, true)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("4a4c3c"))
	draw_rect(Rect2(Vector2.ZERO, size).grow(-4), Color("5c5f4b"), false, 2.0)
	_indicator()
	_box()
	_card()
	_sum()


## Indicator I-82-A. The index at the top is the nose.
func _indicator() -> void:
	draw_rect(Rect2(DIAL - Vector2(156, 156), Vector2(312, 312)), Color("232623"))
	draw_rect(Rect2(DIAL - Vector2(156, 156), Vector2(312, 312)).grow(-3), Color("3d413b"), false, 1.5)
	for x in [-142, 142]:
		face._screw(self, DIAL + Vector2(x, 142))
	face._screw(self, DIAL + Vector2(-142, -142))
	# The VAR. knob turns the scale on the real one. Here the log adds the heading, and it stays put.
	draw_circle(DIAL + Vector2(133, -133), 17, Color("0e110f"), true, -1, true)
	draw_circle(DIAL + Vector2(133, -133), 13, Color("343833"), true, -1, true)
	_label(DIAL + Vector2(133, -129), "VAR.", 10)
	draw_circle(DIAL, ROUND + 15, Color("0a0c0b"), true, -1, true)
	draw_circle(DIAL, ROUND + 12, Color("6b6f65"), false, 2.0, true)
	draw_circle(DIAL, ROUND + 6, Color("111512"), true, -1, true)
	for d in range(0, 360, 2):
		var way := Nav.toward(d)
		var long := 15.0 if d % 30 == 0 else 11.0 if d % 10 == 0 else 5.0
		draw_line(DIAL + way * ROUND, DIAL + way * (ROUND - long), GLOW, 1.8 if d % 10 == 0 else 1.0, true)
		if d % 30 == 0:
			_label(DIAL + way * (ROUND - 29) + Vector2(0, 6), str(d), 16, GLOW)
	draw_colored_polygon(PackedVector2Array([DIAL + Vector2(0, 2 - ROUND), DIAL + Vector2(-8, -ROUND - 13), DIAL + Vector2(8, -ROUND - 13)]), Color("ef9161"))
	_label(DIAL + Vector2(0, 46), "RADIO COMPASS", 14, GLOW)
	var way := Nav.toward(f.loop)
	var side := way.orthogonal()
	var lit: Color = GLOW if f.way != f.OFF else Color(GLOW, 0.55)
	draw_line(DIAL - way * (ROUND - 20), DIAL + way * (ROUND - 34), lit, 3.5, true)
	draw_colored_polygon(PackedVector2Array([DIAL + way * (ROUND - 12), DIAL + way * (ROUND - 38) + side * 9, DIAL + way * (ROUND - 38) - side * 9]), lit)
	draw_circle(DIAL, 9, Color("2b2f2b"), true, -1, true)
	draw_circle(DIAL, 4, Color("8d8f84"), true, -1, true)


func _box() -> void:
	draw_rect(Rect2(BOX.position + Vector2(4, 6), BOX.size), Color(0, 0, 0, 0.45))
	draw_rect(BOX, Color("0f1210"))
	draw_rect(BOX.grow(-3), Color("3a3f39"))
	draw_rect(BOX.grow(-5), Color("242825"))
	for p in [Vector2(0.27, 0.27), Vector2(7.23, 6.73), Vector2(0.27, 6.73)]:
		face._screw(self, place(p))
	var on: bool = f.way != f.OFF
	_window(on)
	_meter()
	# The band switch under the window.
	var band := place(KNOBS.band)
	for i in 3:
		var span: Vector2i = f.BANDS[i]
		var p: Vector2 = band + [Vector2(-66, 22), Vector2(62, 2), Vector2(66, 32)][i]
		_label(p, "%d-%d" % [span.x, span.y], 13, Face.BRASS if f.band == i else Face.CREAM)
	_bar(band, [-118.0, 72.0, 112.0][f.band], 28, hover == "band")
	# Lamps, volume, the loop's switch.
	face._knob(self, place(Vector2(4.07, 1.02)), 19, 0.5, false)
	_label(place(Vector2(4.07, 1.68)), "LIGHTS", 12)
	face._knob(self, place(KNOBS.audio), 34, (f.audio - 5) * 0.5, hover == "audio")
	_label(place(Vector2(4.14, 4.5)), "AUDIO  %d" % f.audio, 13)
	var loop := place(KNOBS.loop)
	_label(loop + Vector2(0, -42), "LOOP", 13)
	_label(loop + Vector2(-31, -19), "L", 15, Face.BRASS if f.hand < 0 else Face.CREAM)
	_label(loop + Vector2(31, -19), "R", 15, Face.BRASS if f.hand > 0 else Face.CREAM)
	_bar(loop, 32.0 * signf(f.hand), 27 if absf(f.hand) < f.FAST else 23, hover == "loop")
	# The crank.
	var tune := place(KNOBS.tune)
	face._knob(self, tune, 47, f.kc * TAU / 40.0, hover == "tune")
	var arm := Vector2.from_angle(f.kc * TAU / 40.0) * 54
	draw_line(tune, tune + arm, Color("51564f"), 13, true)
	draw_line(tune, tune + arm, Color("7c8177"), 9, true)
	draw_circle(tune + arm + Vector2(1, 3), 14, Color(0, 0, 0, 0.5), true, -1, true)
	draw_circle(tune + arm, 13, Color("151815"), true, -1, true)
	draw_circle(tune + arm - Vector2(2, 3), 8, Color("3b403b"), true, -1, true)
	_label(place(Vector2(2.07, 6.72)), "TUNING", 13)
	# The green light says this box has control of the set, and not the one between the pilots.
	draw_circle(place(Vector2(3.62, 5.05)), 9, Color("0d100e"), true, -1, true)
	draw_circle(place(Vector2(3.62, 5.05)), 7, Color("62dd7a") if on else Color("22402a"), true, -1, true)
	var way := place(KNOBS.way)
	for i in 4:
		_label(way + Nav.toward(POSITIONS[i]) * WORDS * INCH + Vector2(0, 5), f.SWITCH[i], 14, Face.BRASS if f.way == i else Face.CREAM)
	_bar(way, POSITIONS[f.way], 31, hover == "way")
	draw_circle(place(Vector2(6.89, 5.5)), 13, Color("0d100e"), true, -1, true)
	draw_circle(place(Vector2(6.89, 5.5)), 9, Color("5a2018"), true, -1, true)
	_label(place(Vector2(6.89, 6.02)), "CONTROL", 11)
	_label(place(Vector2(5.3, 6.72)), "BC-434-A", 12, Color(Face.CREAM, 0.6))


## The scale slides behind a fan-shaped window, past a hairline.
func _window(on: bool) -> void:
	var pivot := place(KNOBS.band)
	var near := 1.06 * INCH
	var far := 2.16 * INCH
	var glass := PackedVector2Array()
	var rim := PackedVector2Array()
	for i in 25:
		glass.append(pivot + Nav.toward(-50 + i * 100 / 24.0) * far)
		rim.append(pivot + Nav.toward(-53 + i * 106 / 24.0) * (far + 6))
	for i in 25:
		glass.append(pivot + Nav.toward(50 - i * 100 / 24.0) * near)
		rim.append(pivot + Nav.toward(53 - i * 106 / 24.0) * (near - 6))
	draw_colored_polygon(rim, Color("0b0d0c"))
	draw_colored_polygon(glass, Color("f1d289") if on else Color("a6a28a"))
	var span: Vector2i = f.BANDS[f.band]
	for i in range(-20, 21):
		var kc: int = f.kc + i
		if kc < span.x or kc > span.y:
			continue
		var way := Nav.toward(i * SPREAD)
		var long := 20.0 if kc % 10 == 0 else 14.0 if kc % 5 == 0 else 8.0
		draw_line(pivot + way * (far - 3), pivot + way * (far - long), Face.BLACK, 2.0 if kc % 10 == 0 else 1.0, true)
		if kc % (10 if kc < 1000 else 20) == 0 and absi(i) < 18:
			_label(pivot + way * (far - 34) + Vector2(0, 5), str(kc), 15, Face.BLACK)
	draw_line(pivot + Vector2(0, -near), pivot + Vector2(0, -far), Color("9c3520"), 2.0, true)


func _meter() -> void:
	var c := place(Vector2(6.05, 1.39))
	draw_circle(c + Vector2(2, 4), 64, Color(0, 0, 0, 0.5), true, -1, true)
	draw_circle(c, 62, Color("0c0f0d"), true, -1, true)
	draw_circle(c, 58, Color("6b6f65"), false, 1.5, true)
	draw_circle(c, 54, Color("e9dfc0"), true, -1, true)
	var hub := c + Vector2(0, 34)
	for i in 11:
		var way := Nav.toward(-50 + i * 10)
		draw_line(hub + way * 62, hub + way * (72 if i % 5 == 0 else 68), Face.BLACK, 1.5, true)
	draw_arc(hub, 62, deg_to_rad(-140), deg_to_rad(-40), 32, Face.BLACK, 1.2, true)
	_label(c + Vector2(0, 7), "TUNE FOR", 10, Face.BLACK)
	_label(c + Vector2(0, 18), "MAXIMUM", 10, Face.BLACK)
	var needle := Nav.toward(-50 + 100 * f.meter())
	draw_line(hub, hub + needle * 66, Face.BLACK, 2.0, true)
	draw_circle(hub, 10, Color("1a1e1b"), true, -1, true)


static func morse(call: String) -> String:
	var out := ""
	for c in call:
		var n := c.unicode_at(0) - 65
		out += ("  " if out else "") + (Radio.CODE[n] if n >= 0 and n < 26 else c)
	return out


## What the navigator was given at briefing. Where each one stands is printed on the chart.
func _card() -> void:
	draw_rect(Rect2(CARD.position + Vector2(3, 4), CARD.size), Color(0, 0, 0, 0.4))
	draw_rect(CARD, PAPER)
	var x := CARD.position.x + 12
	var y := CARD.position.y + 22
	_text(x, y, "BEACON        KC   CALL", 14, RED)
	var i := 0
	var working: Array = f.stations()
	for name in Beacons.LIST:
		var b: Dictionary = Beacons.LIST[name]
		i += 1
		draw_line(Vector2(x, y + 24 * i - 17), Vector2(CARD.end.x - 12, y + 24 * i - 17), Color("aba687"))
		_text(x, y + 24 * i, "%-12s %d   %s" % [name, b.kc, b.call + "  " + morse(b.call) if b in working else "off the air"], 15)
	_text(x, y + 106, "Heard", 14, RED)
	if f.heard != "":
		_text(x + 62, y + 106, f.heard + "   " + morse(f.heard), 17, LEAD)
	_text(x, y + 127, "A call, then a long dash, every 10 sec", 13, Color(INK, 0.75))


## The pointer is read from the nose, so the compass has to be added to it.
func _sum() -> void:
	var x := BOX.position.x + 4
	var live: bool = f.way in [f.COMP, f.LOOP]
	var right: int = f.reading()
	var hdg: int = g.compass()
	var col := Face.CREAM if live else Color(Face.CREAM, 0.45)
	_text(x, 406, "%d KC" % f.kc, 20, Face.BRASS)
	_text(x, 432, "Pointer %03d° + compass %03d°" % [right, hdg], 16, col)
	var way := posmod(hdg + right, 360)
	_text(x, 456, ("Station bears %03d° true" % way if f.way != f.LOOP else "Station bears %03d° or %03d° true" % [way, (way + 180) % 360]) if live else "No bearing on " + f.SWITCH[f.way], 16, col)
	draw_rect(SAVE, RED if live else Color("6f6d5c"))
	draw_rect(SAVE.grow(-3), Color(1, 0.95, 0.78, 0.9 if hover == "save" else 0.3), false, 1.0)
	g.glyphs.draw(self, g.desk.chart.type, SAVE.get_center() + Vector2(0, 6), "{take_bearing} Log the bearing", 17, PAPER, true)
