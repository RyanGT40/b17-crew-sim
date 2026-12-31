extends RefCounted
## The close-up and the receiver in the cabin share this dial and knob layout.
const KNOBS := {"power": Vector2(81, 178), "band": Vector2(221, 178),
	"tune": Vector2(549, 253), "volume": Vector2(81, 329), "aerial": Vector2(221, 329),
	"osc": Vector2(358, 178), "beat": Vector2(358, 329), "light": Vector2(653, 356)}
const CREAM := Color("e8e1c9")
const BLACK := Color("111613")
const BRASS := Color("d3ab6c")
var lettering := SystemFont.new()
var type := SystemFont.new()


func _init() -> void:
	lettering.font_names = PackedStringArray(["Bahnschrift", "Arial", "Liberation Sans"])
	lettering.font_weight = 600
	type.font_names = PackedStringArray(["Courier New", "Liberation Mono", "Monospace"])
	type.font_weight = 700


func _label(c: CanvasItem, x: float, y: float, text: String, px := 16, col := CREAM) -> void:
	c.draw_string(lettering, Vector2(x - 125, y), text, HORIZONTAL_ALIGNMENT_CENTER, 250, px, col)


func _screw(c: CanvasItem, p: Vector2) -> void:
	c.draw_circle(p + Vector2.DOWN, 7, BLACK)
	c.draw_circle(p, 5, Color("87887a"))
	c.draw_line(p - Vector2(3, 2), p + Vector2(3, 2), BLACK, 2.0, true)


func _knob(c: CanvasItem, p: Vector2, radius: float, angle: float, hot: bool) -> void:
	c.draw_circle(p + Vector2(3, 6), radius + 3, Color(0, 0, 0, 0.55), true, -1, true)
	c.draw_circle(p, radius + 2, BRASS if hot else Color("696d61"), true, -1, true)
	c.draw_circle(p, radius, BLACK, true, -1, true)
	var teeth := 60 if radius > 50 else 32
	for j in teeth:
		var d := Vector2.UP.rotated(TAU * j / teeth + angle)
		c.draw_line(p + d * (radius - 6), p + d * (radius - 1), Color("51524b"), 2.0, true)
	c.draw_circle(p, radius - 8, Color("262a28"), true, -1, true)
	c.draw_arc(p, radius - 8, PI, TAU, 48, Color("494e49"), 1.5, true)
	var dir := Vector2.UP.rotated(angle)
	c.draw_line(p + dir * (radius - 19), p + dir * (radius - 5), CREAM, 4.0, true)
	if radius > 50:
		_screw(c, p)
		var crank := p - dir * 39
		c.draw_circle(crank, 15, BLACK, true, -1, true)
		c.draw_circle(crank - Vector2(2, 3), 13, Color("565953"), true, -1, true)


func _scale(c: CanvasItem, r) -> void:
	var range_kc: Vector2i = r.BANDS[r.band]
	var lit: bool = r.power and r.light
	var glass := Rect2(313, 30, 364, 68)
	c.draw_rect(glass.grow(7), Color("6c7066"))
	c.draw_rect(glass.grow(5), BLACK)
	c.draw_rect(glass, Color("f1d289") if lit else Color("a6a28a"))
	for i in range(-36, 37):
		var kc: int = r.kc + i
		if kc < range_kc.x or kc > range_kc.y:
			continue
		var x := 495 + i * 5
		var major := kc % 10 == 0
		c.draw_line(Vector2(x, 31), Vector2(x, 54 if major else 48 if kc % 5 == 0 else 40), BLACK, 2 if major else 1)
		if kc % 20 == 0 and absi(i) < 31:
			_label(c, x, 74, str(kc), 17, BLACK)
	c.draw_rect(Rect2(313, 30, 364, 12), Color(0.15, 0.11, 0.05, 0.14))
	c.draw_line(Vector2(495, 30), Vector2(495, 98), Color("9c3520"), 2)
	_label(c, 540, 132, "%d KC" % r.kc, 21, BRASS if lit else CREAM)


func paint(c: CanvasItem, r, hover := "") -> void:
	var panel := Rect2(0, 0, 716, 416)
	c.draw_rect(panel, BLACK)
	c.draw_rect(panel.grow(-4), Color("51574f"))
	c.draw_rect(panel.grow(-7), Color("303633"))
	for x in [18, 698]:
		for y in [18, 208, 398]:
			_screw(c, Vector2(x, y))
	c.draw_rect(Rect2(39, 24, 241, 70), BLACK)
	c.draw_rect(Rect2(43, 28, 233, 62), CREAM, false, 1)
	_label(c, 159, 51, "RADIO  RECEIVER", 16)
	_label(c, 159, 80, "BC-348-Q", 25)
	_scale(c, r)
	var band: Vector2i = r.BANDS[r.band]
	var settings := {
		"power": ["POWER", "ON" if r.power else "OFF", 0.8 if r.power else -0.8],
		"band": ["BAND  %d" % (r.band + 1), "%d – %d" % [band.x, band.y], (r.band - 2.5) * 0.85],
		"osc": ["C.W. OSC.", "ON" if r.osc else "OFF", 0.8 if r.osc else -0.8],
		"volume": ["VOLUME", str(r.volume), (r.volume - 5) * 0.45],
		"aerial": ["ANT. TRIM", str(r.aerial), (r.aerial - 5) * 0.45],
		"beat": ["BEAT FREQ.", "%+d" % r.beat, r.beat * 0.55]}
	for id in settings:
		var p: Vector2 = KNOBS[id]
		_label(c, p.x, p.y - 49, settings[id][0])
		_label(c, p.x, p.y + 61, settings[id][1], 16, BRASS)
		_knob(c, p, 35, settings[id][2], hover == id)
	_knob(c, KNOBS.tune, 78, r.kc * TAU / 100.0, hover == "tune")
	_label(c, 549, 369, "TUNING", 17)
	_knob(c, KNOBS.light, 21, 1.0 if r.light else -1.0, hover == "light")
	_label(c, 653, 399, "LAMP", 14)
