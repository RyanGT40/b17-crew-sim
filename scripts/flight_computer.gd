extends Control
## The wind side of the flight computer, laid over the chart. Every drift reading in the log draws a
## line on the disc, and the wind is somewhere along it. Readings on two headings cross at the wind,
## and the navigator puts his pencil there. The disc is marked the way a wind is given, by where it
## blows from. It can't tell a good reading from a bad or a stale one: striking those is up to him.
const Nav = preload("res://scripts/navigation.gd")
const MIDDLE := Vector2(252, 268)
const RIM := 198.0       # of the disc, at MOST_WIND mph
const BODY := Color("cfcab8")
const DISC := Color("f4f0df")
const INK := Color("293531")
const RED := Color("913c2a")
const FAINT := Color(0.16, 0.21, 0.19, 0.30)
const LINES := [Color("263b55"), Color("2f6b4f"), Color("7a4a1c"), Color("5b3a78")]
const SIDE := 512.0      # where the column beside the disc begins

var g
var hover := Vector2.INF  # mph


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	hide()


func spot(mph: Vector2) -> Vector2:
	return MIDDLE + mph * RIM / Nav.MOST_WIND


func to_screen(mph: Vector2) -> Vector2:
	return get_global_transform_with_canvas() * spot(mph)


func readings() -> Array:
	return g.nav.rows.filter(func(r): return r.kind == "drift")


func lines() -> Array:
	return readings().map(Nav.drift_line)


func mouse(event: InputEventMouse, p: Vector2) -> void:
	var mph := (p - MIDDLE) * Nav.MOST_WIND / RIM
	hover = mph if mph.length() <= Nav.MOST_WIND else Vector2.INF
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT or event.button_index == MOUSE_BUTTON_LEFT and g.desk.tool == KEY_E:
			g.net.request_nav("wind")
		elif event.button_index == MOUSE_BUTTON_LEFT and hover.is_finite():
			g.net.request_nav("wind", hover)
	queue_redraw()


func hint() -> String:
	var n := readings().size()
	if g.nav.wind.y:
		return "Legs inked from now on allow for this wind. Older ones don't change."
	if n == 0:
		return "No drift readings yet. The drift meter is across the nose  {drift}"
	if n == 1:
		return "The wind is somewhere on this line. Read the drift on another heading."
	return "Click where the lines cross. Strike a reading you don't trust."


func _text(x: float, y: float, s: String, px := 15, col := INK) -> void:
	draw_string(g.desk.chart.type, Vector2(x, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)


func _centred(p: Vector2, s: String, px := 13, col := INK) -> void:
	var w: float = g.desk.chart.type.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	draw_string(g.desk.chart.type, p + Vector2(-w / 2, px * 0.33), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BODY)
	draw_rect(Rect2(Vector2.ZERO, size).grow(-5), Color(1, 1, 1, 0.5), false, 1.5)
	draw_circle(MIDDLE, RIM + 38, Color("b9b39f"))
	draw_circle(MIDDLE, RIM + 36, Color("e6e1cf"))
	draw_circle(MIDDLE, RIM, DISC)
	for i in 72:
		var d := Nav.toward(i * 5)
		draw_line(MIDDLE + d * RIM, MIDDLE + d * (RIM + (11 if i % 2 == 0 else 6)), INK, 1.2, true)
		if i % 6 == 0:
			_centred(MIDDLE + d * (RIM + 23), "%03d" % (i * 5 if i else 360), 14)
	for mph in range(10, Nav.MOST_WIND + 1, 10):
		draw_arc(MIDDLE, mph * RIM / Nav.MOST_WIND, 0, TAU, 96, FAINT, 1.0, true)
	for d in [Vector2.UP, Vector2.RIGHT]:
		draw_line(MIDDLE - d * RIM, MIDDLE + d * RIM, FAINT, 1.0)
	var all := readings()
	for i in all.size():
		_reading(all[i], LINES[i % LINES.size()], i - maxi(0, all.size() - 5))
	for mph in range(10, Nav.MOST_WIND, 10):
		_centred(spot(Vector2(0, mph)), str(mph), 12, Color(INK, 0.75))
	var wind: Vector2i = g.nav.wind
	if wind.y:
		var at := spot(Nav.toward(wind.x) * wind.y)
		draw_dashed_line(MIDDLE, at, RED, 1.6, 5.0)
		draw_circle(at, 7, RED, false, 2, true)
		for d in [Vector2.RIGHT, Vector2.UP]:
			draw_line(at - d * 12, at + d * 12, RED, 1.6, true)
	draw_circle(MIDDLE, 3, INK)
	_column(wind)


## Its line on the disc, and its place in the list beside it, which has room for the last five.
func _reading(row: Dictionary, col: Color, place: int) -> void:
	var line: Array = Nav.drift_line(row)
	var near: float = line[0].length()
	if near < Nav.MOST_WIND:
		var half: Vector2 = line[1] * sqrt(Nav.MOST_WIND * Nav.MOST_WIND - near * near)
		draw_line(spot(line[0] - half), spot(line[0] + half), col, 2.0, true)
	if place < 0:
		return
	var y := 158.0 + 23 * place
	draw_line(Vector2(SIDE, y - 5), Vector2(SIDE + 18, y - 5), col, 3.0, true)
	_text(SIDE + 26, y, "%s %03d° %s" % [Nav.clock(row.at), row.course, ("%d%s" % [absi(row.drift), "R" if row.drift > 0 else "L"]) if row.drift else "0"], 16, col)


func _column(wind: Vector2i) -> void:
	_text(SIDE, 34, "WIND FROM", 14)
	_text(SIDE, 64, Nav.wind_text(wind), 22, RED if wind.y else INK)
	if hover.is_finite() and hover.length() >= 1.0:
		_text(SIDE, 90, "Pencil  " + Nav.wind_text(Vector2i(Nav.bearing(hover), roundi(hover.length()))), 14, Color(INK, 0.8))
	_text(SIDE, 130, "DRIFT READINGS", 14)
	draw_line(Vector2(SIDE, 136), Vector2(size.x - 18, 136), FAINT, 1.0)
	if readings().is_empty():
		_text(SIDE, 158, "None yet", 15)
	_text(SIDE, 300, "LEG", 14)
	draw_line(Vector2(SIDE, 306), Vector2(size.x - 18, 306), FAINT, 1.0)
	var leg: Dictionary = g.nav.find_row(g.desk.chart.selected)
	if leg.is_empty():
		_text(SIDE, 330, "None selected", 15)
		return
	var plan: Vector2i = Nav.allow(leg.course, leg.mph, wind)
	_text(SIDE, 330, "Track  %03d°" % leg.course, 16)
	_text(SIDE, 352, "Steer  %03d°" % plan.x, 16, LINES[0])
	_text(SIDE, 374, "Ground %d mph" % plan.y, 16)
	# The triangle itself, to scale: through the air, then the wind, and the way over the ground.
	var air: Vector2 = Nav.toward(plan.x) * leg.mph
	var push: Vector2 = -Nav.toward(wind.x) * wind.y
	var box := Rect2(Vector2.ZERO, Vector2.ZERO).expand(air).expand(air + push)
	var k := minf(218.0 / maxf(box.size.x, 1.0), 104.0 / maxf(box.size.y, 1.0))
	var from := Vector2(SIDE + 109, 444) - box.get_center() * k
	draw_line(from, from + air * k, LINES[0], 2.0, true)
	draw_line(from, from + (air + push) * k, INK, 2.0, true)
	draw_line(from + air * k, from + (air + push) * k, RED, 2.5, true)
	draw_circle(from, 3, INK)
	if leg.extra != wind:
		_text(SIDE, 518, "Inked without this wind.", 13, RED)
