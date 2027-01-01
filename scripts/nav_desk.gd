extends Control
## Close-up of the port table. Only completed strokes go to the host. The dividers,
## page, magnification and a pencil held above the paper belong to the reader.
const Chart = preload("res://scripts/nav_chart.gd")
const Nav = preload("res://scripts/navigation.gd")
const Computer = preload("res://scripts/flight_computer.gd")
const Wood = preload("res://models/textures/ply.jpg")
const Seats = preload("res://scripts/seats.gd")
const BOARD := Vector2(1280, 720)
const MAP := Rect2(30, 60, 772, 528)
const LOG := Rect2(846, 244, 400, 162)
const TOOLS := {KEY_P: "Pencil", KEY_D: "Dividers", KEY_F: "Fix", KEY_R: "D.R.", KEY_E: "Eraser"}
const ASIDE := {KEY_G: "Drift", KEY_W: "Wind"}   # tabs for the drift meter and the flight computer
const KEYS := {
	KEY_BRACKETLEFT: Rect2(975, 114, 24, 24), KEY_BRACKETRIGHT: Rect2(1093, 114, 24, 24),
	KEY_PAGEUP: Rect2(1160, 185, 40, 30), KEY_PAGEDOWN: Rect2(1205, 185, 40, 30),
	KEY_T: Rect2(846, 435, 192, 37), KEY_MINUS: Rect2(1052, 435, 39, 37), KEY_EQUAL: Rect2(1206, 435, 39, 37),
	KEY_SPACE: Rect2(846, 492, 192, 37), KEY_C: Rect2(846, 608, 399, 40),
}
const PAPER := Color("ece2bf")
const INK := Color("293531")
const RED := Color("913c2a")
const LEAD := Color("263b55")
const IVORY := Color("f6ebcb")
const AUTO := Nav.AUTO

var g
var nav
var chart := Chart.new()
var computer := Computer.new()
var serif := SystemFont.new()
var hand := SystemFont.new()
var tool := KEY_P
var base := AUTO
var page := 0
var cursor := Vector2.ZERO
var down := Vector2.INF
var pan := Vector2.INF
var locked := false
var fresh := {}  # last stroke awaiting its row number
var print_view: SubViewport
var printing
var log_sheet: Control


func _ready() -> void:
	nav = g.nav
	mouse_filter = MOUSE_FILTER_IGNORE
	size = BOARD
	serif.font_names = PackedStringArray(["Georgia", "Times New Roman", "Liberation Serif"])
	serif.font_weight = 700
	hand.font_names = PackedStringArray(["Segoe Print", "Georgia", "Liberation Serif"])
	hand.font_italic = true
	chart.position = MAP.position
	chart.size = MAP.size
	add_child(chart)
	chart.setup(nav, g.ocean_mat)
	computer.g = g
	computer.position = MAP.position
	computer.size = MAP.size
	add_child(computer)
	get_viewport().size_changed.connect(_fit)
	g.lesson.visibility_changed.connect(_fit)
	_fit()
	hide()
	if DisplayServer.get_name() != "headless":
		_make_print()
	nav.changed.connect(_changed)


func _fit() -> void:
	var vs := get_viewport_rect().size
	var board := BOARD
	if g.lesson.is_visible_in_tree():
		vs.y = maxf(1.0, vs.y - g.lesson.HEIGHT)
		board.y = 683   # the instructor replaces the usual hints
	scale = Vector2.ONE * minf(vs.x / board.x, vs.y / board.y)
	position = (vs - board * scale) / 2


## A single idle viewport supplies the actual sheets seen by crew walking past.
## Redraw only on edits and when the asynchronous noise textures finish generating.
func _make_print() -> void:
	print_view = SubViewport.new()
	print_view.size = Vector2i(1024, 576)
	print_view.disable_3d = true
	print_view.gui_disable_input = true
	add_child(print_view)
	printing = Chart.new()
	printing.size = Vector2(768, 576)
	print_view.add_child(printing)
	printing.setup(nav, g.ocean_mat)
	log_sheet = Control.new()
	log_sheet.position = Vector2(768, 0)
	print_view.add_child(log_sheet)
	log_sheet.draw.connect(_print_log)
	var papers = g.bomber.find_child("Nav_papers", true, false)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/cabin.gdshader")
	mat.set_shader_parameter("sheet", print_view.get_texture())
	papers.material_override = mat
	for key in ["islands", "detail"]:
		g.ocean_mat.get_shader_parameter(key).changed.connect(_print_sheet)
	_print_sheet()


func _print_sheet() -> void:
	if print_view:
		printing.queue_redraw()
		log_sheet.queue_redraw()
		print_view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _print_log() -> void:
	log_sheet.draw_rect(Rect2(0, 0, 256, 358), PAPER)
	log_sheet.draw_string(serif, Vector2(18, 30), "NAVIGATOR'S LOG", HORIZONTAL_ALIGNMENT_CENTER, 220, 20, INK)
	for i in 12:
		var y := 60 + 24 * i
		log_sheet.draw_line(Vector2(10, y + 4), Vector2(246, y + 4), Chart.GRID)
		var n: int = maxi(0, nav.rows.size() - 12) + i
		if n < nav.rows.size():
			var r = nav.rows[n]
			var line := "%s  %03d°  %3d  %s" % [Nav.clock(r.at), r.steer, r.gs, r.kind.to_upper()]
			log_sheet.draw_string(chart.type, Vector2(12, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, LEAD)


func _changed(op: String) -> void:
	if op == "leg" and not fresh.is_empty() and nav.rows.back().a == fresh.a and nav.rows.back().b == fresh.b:
		fresh.clear()
	if op == "reset":
		fresh.clear()
		cancel()
		tool = KEY_P
		base = AUTO
		page = 0
		chart.mph = 235
		chart.metres = Chart.METRES
		chart.pan_to(Chart.INITIAL)
		computer.hide()
	computer.queue_redraw()
	if op == "wind":
		chart.queue_redraw()
	if op in ["leg", "fix", "dr", "drift", "reset", "erase"]:
		if op != "erase":
			page = 0
		if op in ["leg", "reset"] or nav.find_row(chart.selected).is_empty():
			chart.selected = 0
			for row in nav.rows:
				if row.kind == "leg":
					chart.selected = row.id
		page = mini(page, _pages() - 1)
		chart.queue_redraw()
		_print_sheet()
	queue_redraw()


func refresh() -> void:
	visible = g.started and not g.dead and g.mode == "nav" and not g.nav_window and not g.nav_drift
	if visible:
		queue_redraw()


func cancel() -> void:
	chart.pin = Vector2.INF
	chart.tip = Vector2.INF
	down = Vector2.INF
	pan = Vector2.INF
	locked = false
	chart.queue_redraw()


func measured() -> bool:
	return chart.pin.is_finite() and chart.tip.is_finite() and chart.pin.distance_to(chart.tip) >= 50


func _pages() -> int:
	return maxi(1, ceili(nav.rows.size() / 6.0))


func _first() -> int:
	return maxi(0, nav.rows.size() - 6 * (page + 1))


func _count() -> int:
	return mini(6, nav.rows.size() - page * 6)


func _ink() -> void:
	if not measured():
		return
	fresh = {"a": chart.pin, "b": chart.tip}
	g.net.request_nav("leg", chart.pin, chart.tip, chart.mph, base)
	base = AUTO
	cancel()


func _select(index: int) -> void:
	if index >= _count():
		return
	var row = nav.rows[_first() + index]
	if tool == KEY_E:
		g.net.request_nav("erase", Vector2.ZERO, Vector2.ZERO, row.id)
	else:
		if row.kind == "leg":
			fresh.clear()
			chart.selected = row.id
		if row.kind != "drift" and not Rect2(Vector2.ZERO, chart.size).has_point(chart.point(row.b)):
			chart.pan_to(row.b)
		chart.queue_redraw()
		computer.queue_redraw()


func key(k: Key) -> void:
	if k in TOOLS:
		cancel()
		tool = k
		if k != KEY_E:   # the eraser works on the log beside it
			computer.hide()
	elif k == KEY_ESCAPE and computer.visible:
		if g.sticks.on_pad:   # X on a gamepad stands for the right button
			g.net.request_nav("wind")
		else:
			computer.hide()
	elif k == KEY_ESCAPE:
		cancel()
	elif k == KEY_ENTER or k == KEY_KP_ENTER:
		_ink()
	elif k == KEY_HOME:
		chart.metres = Chart.METRES
		chart.pan_to(Chart.INITIAL)
	elif k == KEY_PAGEUP or k == KEY_PAGEDOWN:
		page = clampi(page + (1 if k == KEY_PAGEUP else -1), 0, _pages() - 1)
	elif k == KEY_C and not fresh.is_empty():
		g.net.request_nav("call", fresh.a, fresh.b)
	elif k == KEY_C and chart.selected:
		g.net.request_nav("call", Vector2.ZERO, Vector2.ZERO, chart.selected)
	elif k == KEY_SPACE:
		g.net.request_nav("hack")
		base = Nav.WATCH
	elif k == KEY_T:
		if tool in [KEY_F, KEY_R]:
			base = AUTO if base == Nav.WATCH else Nav.WATCH
		else:
			var sources := [AUTO, 0, Nav.WATCH, Nav.NOW]
			base = sources[(sources.find(base) + 1) % sources.size()]
	elif k == KEY_MINUS or k == KEY_EQUAL:
		chart.mph = clampi(chart.mph + (5 if k == KEY_EQUAL else -5), 50, 450)
		chart.queue_redraw()
	elif k in [KEY_W, KEY_BRACKETLEFT, KEY_BRACKETRIGHT] and g.lesson.visible:
		return   # the tutorial is about still air, and doesn't know these
	elif k == KEY_W:
		cancel()
		computer.visible = not computer.visible
	elif k == KEY_BRACKETLEFT or k == KEY_BRACKETRIGHT:
		g.net.request_nav("variation", Vector2.ZERO, Vector2.ZERO, 1 if k == KEY_BRACKETRIGHT else -1)
	queue_redraw()


func _tab(i: int) -> Rect2:
	return Rect2(30 + i * 111, 623, 106, 40)


func mouse(event: InputEventMouse) -> void:
	cursor = get_global_transform_with_canvas().affine_inverse() * event.position
	var p := cursor - MAP.position
	var inside := MAP.has_point(cursor)
	if inside and computer.visible:
		computer.mouse(event, p)
		return
	if event is InputEventMouseMotion:
		if pan.is_finite():
			chart.pan_to(chart.centre + (pan - p) * chart.metres)
			pan = p
		elif chart.pin.is_finite() and not locked and inside:
			chart.tip = chart.snap(p)
			chart.queue_redraw()
		return
	if event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed and inside:
			cancel()
			pan = p
		else:
			pan = Vector2.INF
		return
	if not event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT and down.is_finite():
			if inside and down.distance_to(p) > 6.0:
				_finish(p)
			down = Vector2.INF
		return
	if inside and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		chart.zoom_at(p, 0.8 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.25)
	elif event.button_index == MOUSE_BUTTON_LEFT:
		if inside:
			_press(p)
		elif LOG.has_point(cursor):
			_select(floori((cursor.y - LOG.position.y) / 27))
		elif locked and Rect2(350, 590, 452, 31).has_point(cursor):
			_ink()
		else:
			for i in TOOLS.size():
				if _tab(i).has_point(cursor):
					key(TOOLS.keys()[i])
			for i in ASIDE.size():
				if _tab(TOOLS.size() + i).has_point(cursor):
					g._key(ASIDE.keys()[i])   # the drift meter isn't on the table
					return
			for k in KEYS:
				if KEYS[k].has_point(cursor):
					key(k)


func _press(p: Vector2) -> void:
	if tool == KEY_E:
		var id := chart.nearest(p)
		if id:
			g.net.request_nav("erase", Vector2.ZERO, Vector2.ZERO, id)
	elif nav.rows.size() >= Nav.MAX_ROWS:
		return
	elif tool == KEY_F or tool == KEY_R:
		g.net.request_nav("fix" if tool == KEY_F else "dr", chart.ground(p), Vector2.ZERO, 0, base)
		if base == Nav.WATCH:
			base = AUTO
	elif not chart.pin.is_finite() or locked:
		chart.pin = chart.snap(p)
		if not fresh.is_empty() and chart.point(fresh.b).distance_to(p) < 8.0:
			chart.pin = fresh.b
		chart.tip = chart.pin
		chart.dividers = tool == KEY_D
		locked = false
		down = p
		chart.queue_redraw()
	else:
		_finish(p)


func _finish(p: Vector2) -> void:
	chart.tip = chart.snap(p)
	if not measured():
		cancel()
	elif tool == KEY_D:
		locked = true
		chart.queue_redraw()
	else:
		_ink()


# --- the printed sheet, plywood board and the navigator's instruments -----------------------

func _text(x: float, y: float, s: String, px := 15, col := INK, font: Font = chart.type, width := -1.0) -> void:
	if s.contains("{"):
		g.glyphs.draw(self, font, Vector2(x + maxf(width, 0.0) / 2, y), s, px, col, width > 0)
		return
	draw_string(font, Vector2(x, y), s, HORIZONTAL_ALIGNMENT_CENTER if width > 0 else HORIZONTAL_ALIGNMENT_LEFT, width, px, col)


func _button(r: Rect2, text: String, lit := false, enabled := true, px := 16) -> void:
	var hot := enabled and r.has_point(cursor)
	var color := RED if lit else INK
	draw_rect(r, color.lightened(0.16) if hot else color if enabled else Color("817e6e"))
	draw_rect(r.grow(-3), Color(1, 0.95, 0.78, 0.25), false, 1.0)
	_text(r.position.x, r.get_center().y + 5, text, px, IVORY, chart.type, r.size.x)


func _screw(p: Vector2) -> void:
	draw_circle(p + Vector2(1, 1), 5, Color("171a16"))
	draw_circle(p, 4, Color("b6a782"))
	draw_line(p + Vector2(-3, 2), p + Vector2(3, -2), Color("38352e"), 1.5, true)


func _draw() -> void:
	if not visible:
		return
	var now: int = g.nav_time()
	draw_rect(Rect2(-4000, -4000, 9000, 9000), Color(0.04, 0.035, 0.02, 0.57))
	draw_texture_rect(Wood, Rect2(Vector2.ZERO, BOARD), false, Color("c49568"))
	for rect in [Rect2(16, 14, 800, 658), Rect2(832, 176, 428, 496)]:
		draw_rect(Rect2(rect.position + Vector2(5, 6), rect.size), Color(0.08, 0.06, 0.05, 0.48))
		draw_rect(rect, PAPER)
		draw_rect(rect.grow(-5), Color("827654"), false, 1.0)
	_text(34, 45, "MERCER STRAIT", 23, INK, serif)
	_text(304, 43, "PILOTAGE    /    SHEET 1", 15)
	var head := "TRUE NORTH · " + ("WIND " + Nav.wind_text(nav.wind) if nav.wind.y else "NO WIND NOTED")
	_text(802 - chart.type.get_string_size(head, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x, 43, head, 14, RED)
	_scale_bar()
	if measured():
		var d: Vector2 = chart.tip - chart.pin
		var plan: Vector2i = Nav.allow(Nav.bearing(d), chart.mph, nav.wind)
		var seconds := Nav.duration(d, maxi(20, plan.y))
		var steer := "   steer %03d°" % plan.x if nav.wind.y else ""
		var read := "%03d° T%s   %.2f mi   %d:%02d" % [Nav.bearing(d), steer, d.length() / Nav.MILE, seconds / 60, seconds % 60]
		var at: int = nav.leg_start(base, now, chart.pin)
		_text(310 if nav.wind.y else 358, 610, read + ("  {ink} Ink" if locked else "  ETA " + Nav.clock(at + seconds)), 15 if nav.wind.y else 17, RED)
	else:
		_text(370, 610, "One tick: 30 sec at the ground speed" if nav.wind.y else "One tick: 30 sec at the planned speed", 15)
	for i in TOOLS.size():
		var k: int = TOOLS.keys()[i]
		_button(_tab(i), "%s %s" % [Seats.tag("chart", k), TOOLS[k]], tool == k, true, 13)
	for i in ASIDE.size():
		var k: int = ASIDE.keys()[i]
		_button(_tab(TOOLS.size() + i), "%s %s" % [Seats.tag("chart", k), ASIDE[k]], k == KEY_W and computer.visible, not g.lesson.visible, 13)
	_instruments(now)
	_log(now)
	if g.lesson.visible:
		return
	draw_rect(Rect2(0, 683, 1280, 37), Color("242a26"))
	var note: String = g.radio.notice(g.Radio.NAVIGATOR)
	if not note.is_empty():
		_text(18, 707, note, 17, IVORY)
		return
	_text(18, 707, g.msg_text if g.msg_t > 0 else _hint(), 15, IVORY)
	var keys := "{zoom_in} zoom · {cancel} pan or cancel · {home} · {window} window · {leave} leave"
	if g.sticks.on_pad:
		keys = "{click} draw · {cancel} cancel · {pan} move · {zoom_out}{zoom_in} zoom · {window} window · {leave} leave"
	if computer.visible:
		keys = "{click} note the wind · {cancel} rub it out · {leave} leave"
	_text(1262 - g.glyphs.width(chart.type, keys, 15), 707, keys, 15, IVORY)


func _hint() -> String:
	if computer.visible:
		return computer.hint()
	if tool == KEY_E:
		return "Rub out a mark on the chart or strike its line from the log."
	if nav.rows.size() >= Nav.MAX_ROWS:
		return "Log full. Use the eraser to free a line."
	if tool in [KEY_F, KEY_R] and base == Nav.WATCH:
		return "Mark your position at %s. Time source  {base}" % Nav.clock(nav.hack)
	if tool == KEY_F:
		return "Circle your observed position. Use the coast you can see."
	if tool == KEY_R:
		return "Mark your estimate with a triangle. Count the half-minute ticks."
	if locked:
		return "{ink} draws the measured leg. Or start another measurement."
	if chart.pin.is_finite():
		return "Place the other point. Read track, miles and time below the chart."
	return "Set the first point, then the second. Start at D.P. or a prior mark."


func _scale_bar() -> void:
	var unit := 1.0 if chart.metres >= 20 else 0.5 if chart.metres >= 10 else 0.25
	var w := unit * Nav.MILE / chart.metres
	for i in 2:
		var r := Rect2(35 + i * w, 601, w, 7)
		draw_rect(r, INK, i == 0)
	_text(42 + 2 * w, 610, str(2 * unit) + " statute mi", 13)


func _instruments(t: int) -> void:
	var hdg: int = g.compass()
	var speed := roundi(g.bomber.speed / 0.44704)
	draw_rect(Rect2(835, 17, 429, 151), Color("34291e"))
	draw_rect(Rect2(832, 14, 428, 150), Color("343b35"))
	for p in [Vector2(842,24), Vector2(1250,24), Vector2(842,154), Vector2(1250,154)]:
		_screw(p)
	for i in 3:
		var c := Vector2(905 + 141 * i, 78)
		draw_circle(c + Vector2(1, 3), 58, Color("171911"))
		draw_circle(c, 57, Color("827d6d"), true, -1, true)
		draw_circle(c, 54, Color("292a26"), true, -1, true)
		draw_circle(c, 49, Color("121815"), true, -1, true)
		var divisions := [60, 72, 45][i] as int
		for j in divisions:
			var rot := TAU * j / divisions
			var major := j % 5 == 0
			var number := str((j / 5 + 11) % 12 + 1)
			if i == 1:
				rot -= deg_to_rad(hdg)
				major = j % 6 == 0
				number = ["N", "3", "6", "E", "12", "15", "S", "21", "24", "W", "30", "33"][j / 6]
			elif i == 2:
				number = str(j * 10)
			var dir := Vector2.UP.rotated(rot)
			draw_line(c + dir * 46, c + dir * (39 if major else 43), IVORY, 1.8 if major else 1.0, true)
			if major:
				_text(c.x + dir.x * 30 - 13, c.y + dir.y * 30 + 4, number, 12, IVORY, chart.type, 26)
		if i == 0:
			_needle(c, (t / 3600.0 + 8) / 12, 21, 4)
			_needle(c, t / 3600.0, 31, 2)
			_needle(c, t / 60.0, 43, 1.5, Color("ed8b64"))
		elif i == 1:
			draw_line(c + Vector2(0,-49), c + Vector2(0,-36), Color("ef9161"), 4)
			draw_line(c + Vector2(0,-15), c + Vector2(0,16), IVORY, 2)
			draw_line(c - Vector2(15,5), c + Vector2(15,-5), IVORY, 2)
		else:
			_needle(c, speed / 450.0, 40, 3)
		draw_circle(c, 3.5, Color("bdb393"))
		var label: String = [Nav.clock(t), "%03d°  VAR %s" % [hdg, Nav.variation_text(nav.variation)], "%d MPH" % speed][i]
		_text(c.x - 64, 153, label, 15 if i == 1 else 17, IVORY, chart.type, 128)
	# The compass's variation knob, west to one side and east to the other.
	for k in [KEY_BRACKETLEFT, KEY_BRACKETRIGHT]:
		var at: Vector2 = KEYS[k].get_center()
		draw_circle(at + Vector2(1, 2), 12, Color("171911"))
		draw_circle(at, 11.5, Color("827d6d") if KEYS[k].has_point(cursor) and not g.lesson.visible else Color("5d5a4e"), true, -1, true)
		_text(at.x - 11.5, at.y + 5, "W" if k == KEY_BRACKETLEFT else "E", 14, IVORY, chart.type, 23)


func _needle(c: Vector2, turns: float, length: float, w: float, col := IVORY) -> void:
	var d := Vector2.UP.rotated(TAU * turns)
	draw_line(c - d * 6, c + d * length, col, w, true)


func _log(t: int) -> void:
	_text(848, 209, "NAVIGATOR'S LOG", 20, INK, serif)
	_text(1090, 206, "%d / %d" % [page + 1, _pages()], 14)
	_button(KEYS[KEY_PAGEUP], "<", false, page < _pages() - 1)
	_button(KEYS[KEY_PAGEDOWN], ">", false, page > 0)
	var columns := [846, 893, 974, 1023, 1072, 1116, 1165, 1246]
	var titles := ["OBS", "TIME", "TRACK", "STEER", "MPH", "MI", "E.T.A."]
	for i in 7:
		_text(columns[i], 237, titles[i], 14, INK, chart.type, columns[i + 1] - columns[i])
	for i in 7:
		draw_line(Vector2(846, 244 + 27 * i), Vector2(1246, 244 + 27 * i), Chart.GRID)
	if nav.rows.is_empty() and g.radio.exercise:
		_text(858, 274, "Radio watch     /     Diversion", 18, RED, serif)
		_text(858, 302, "Listen for a call from the radio room.", 16, LEAD, hand)
		_text(858, 329, "Check your position at the time of the call.", 16, LEAD, hand)
		_text(858, 356, "Plot the new leg from there.", 16, LEAD, hand)
		_text(858, 389, "Give the pilot a heading and a turn time.", 16, LEAD, hand)
	elif nav.rows.is_empty() and g.flight().has("log"):
		var notes: Array = g.flight().log
		_text(858, 274, notes[0], 18, RED, serif)
		for i in range(1, notes.size()):
			_text(858, 273 + 29 * i, notes[i], 16, LEAD, hand)
	elif nav.rows.is_empty():
		_text(858, 274, "Exercise 1     /     Outward leg", 18, RED, serif)
		_text(858, 302, "Plot from D.P. to Gate Island.", 17, LEAD, hand)
		_text(858, 329, "Turn for Fish Hook. Call both courses.", 16, LEAD, hand)
		_text(858, 356, "Look for Curlew off the port bow.", 16, LEAD, hand)
		_text(858, 389, "Confirm landfall by eye.", 16, LEAD, hand)
	else:
		for x in columns:
			draw_line(Vector2(x, 220), Vector2(x, 406), Chart.GRID)
		for i in _count():
			var r = nav.rows[_first() + i]
			var y := 244 + 27 * i
			var leg: bool = r.kind == "leg"
			var chosen: bool = r.id == chart.selected
			if chosen:
				draw_rect(Rect2(846, y, 400, 27), Color(0.50, 0.23, 0.10, 0.11))
			# A leg's speed is over the ground. An observation has the compass and airspeed dial as they read.
			var far: String = "%.2f" % (r.a.distance_to(r.b) / Nav.MILE) if leg else "-"
			if r.kind == "drift":
				far = "0°" if r.drift == 0 else "%d°%s" % [absi(r.drift), "R" if r.drift > 0 else "L"]
			var cells := [r.kind.to_upper() if r.kind != "drift" else "DFT", Nav.clock(r.at), "%03d" % r.course if leg else "-", "%03d" % r.steer, str(r.gs),
				far, Nav.clock(r.eta) if leg else "-"]
			for j in 7:
				_text(columns[j], y + 19, cells[j], 14, RED if chosen else LEAD, hand, columns[j + 1] - columns[j])
	_text(846, 427, "OBS TIME   {base}" if tool in [KEY_F, KEY_R] else "LEG START   {base}", 14)
	_text(1052, 427, "PLANNED SPEED  {slower}{faster}", 14)
	var source: String = {AUTO: "Join points", 0: "Departure", Nav.NOW: "Now", Nav.WATCH: "Watch mark"}[base]
	if tool in [KEY_F, KEY_R] and base != Nav.WATCH:
		source = "Now"
	_button(KEYS[KEY_T], source)
	_button(KEYS[KEY_MINUS], "-")
	_button(KEYS[KEY_EQUAL], "+")
	_text(1092, 459, "%d mph" % chart.mph, 18, LEAD, chart.type, 114)
	_button(KEYS[KEY_SPACE], "{mark_time} Mark time")
	var elapsed: int = maxi(0, t - nav.hack)
	_text(1055, 503, "Mark   " + Nav.clock(nav.hack), 16, INK)
	_text(1055, 526, "Run    %02d:%02d" % [elapsed / 60, elapsed % 60], 16, LEAD)
	draw_line(Vector2(846, 544), Vector2(1245, 544), INK)
	_text(846, 565, "INTERPHONE   /   PILOT", 15)
	var sent: Dictionary = nav.find_row(nav.order)
	if not sent.is_empty():
		_text(846, 590, "%03d° T   ETA %s" % [sent.steer, Nav.clock(sent.eta)], 17, LEAD)
		_text(1116, 590, "ROGER" if nav.roger else "NO REPLY", 16, RED)
	else:
		_text(846, 590, "Select a leg in the log to call it.", 15, LEAD)
	var leg: Dictionary = nav.find_row(chart.selected)
	var label := "{call} Call pilot" if leg.is_empty() else "{call} " + Nav.instruction(leg, t)
	if not fresh.is_empty():
		label = "{call} Call %03d° T" % Nav.allow(Nav.bearing(fresh.b - fresh.a), chart.mph, nav.wind).x
	_button(KEYS[KEY_C], label, true, not leg.is_empty() or not fresh.is_empty())
