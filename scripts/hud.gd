extends Control
## In-flight HUD, drawn each frame: station and crew map, instruments, hints,
## messages, gunsight and fighter markers.

var g   # main.gd
var _font: SystemFont
var _bold: SystemFont
var _panel: StyleBoxFlat
var _lift := 0.0
var sheet := Control.new()   # the report. main.gd puts it in front of the desks, so that everyone aboard can read it

const MAP_W := 300.0
const WHITE := Color(1, 1, 1)
const DIM := Color(1, 1, 1, 0.78)
const RED := Color("d2453a")
const AMBER := Color(1.0, 0.7, 0.28)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Arial"])
	_bold = SystemFont.new()
	_bold.font_names = _font.font_names
	_bold.font_weight = 700
	_panel = StyleBoxFlat.new()
	_panel.bg_color = Color(0.055, 0.07, 0.086, 0.66)
	_panel.set_corner_radius_all(8)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.draw.connect(_draw_report)


func _process(_dt: float) -> void:
	sheet.visible = g.report_t > 0.0 and not g.dead
	if sheet.visible:
		sheet.queue_redraw()


func _text(pos: Vector2, s: String, size := 15, col := WHITE, bold := false, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string(_bold if bold else _font, pos, s, align, width, size, col)


func _draw() -> void:
	var vs = get_viewport_rect().size
	_lift = (_lines(g.hints_text(), 15).size() - 1) * 25.0   # a long hint takes two lines
	if g.lesson.visible:
		if g.mode == "walk":
			_draw_crew_panel()
		elif g.mode == "pilot" and g.nav.order:
			_draw_call(Vector2(vs.x / 2, vs.y - g.lesson.HEIGHT - 36))
		return
	if g.hurt > 0.05:
		draw_rect(Rect2(Vector2.ZERO, vs), Color(0.8, 0.1, 0.08, g.hurt * 0.16))
	if g.mode == "radio" and not g.dead:
		if not g.radio_desk.visible:
			_pill(Vector2(vs.x / 2, vs.y - 30), "{cabin} receiver  ·  {leave} leave desk", 15)
		return
	if not g.dead and (g.mode == "pilot" or g.mode == "nav" and g.nav_window):
		var note: String = g.radio.notice(g.Radio.PILOT if g.mode == "pilot" else g.Radio.NAVIGATOR)
		if note != "" and g.report_t <= 0.0:
			_pill(Vector2(vs.x / 2, vs.y * 0.43 if g.mode == "pilot" else vs.y - 78), note, 16)
	if g.mode == "nav" and not g.dead:
		if g.nav_window:
			var watch := "%s  ·  {mark_time} Mark %s" % [g.nav.clock(g.nav_time()), g.nav.clock(g.nav.hack)]
			_pill(Vector2(vs.x / 2, vs.y - 30), watch + "  ·  " + g.hints_text(), 15)
			if g.msg_t > 0.0:
				_pill(Vector2(vs.x / 2, 50), g.msg_text, 16)
		return
	if g.mode == "pilot" and not g.dead:
		# With a gamepad in use the pointer is hidden, and isn't on anything.
		var action = "throttle" if g.cockpit.grabbing else "" if g.sticks.on_pad else g.cockpit_pick(get_local_mouse_position())
		if action != "":
			_pill(Vector2(vs.x / 2, vs.y - 113), g.Cockpit.LABELS[action], 16)
		if g.flight().get("coach", false) and g.report_t <= 0.0:
			_pill(Vector2(vs.x / 2, vs.y - 74 - _lift), g.landing.coach(), 17)
		if g.bomber.stalled():
			_pill(Vector2(vs.x / 2, vs.y * 0.27), "STALL  ·  LOWER NOSE", 22)
		# Leaning in to the panel, the direction indicator says the same without covering the gauges.
		if g.norden.tracking() and not g.norden.released and g.panel_focus <= 0.1:
			_pill(Vector2(vs.x / 2, 96), "Bomb run  ·  " + _run_text(), 16)
		# Once it's been answered and flown, it is only in the way.
		if g.nav.order and g.panel_focus <= 0.1 and not (g.nav.roger and g.nav_time() > g.nav.find_row(g.nav.order).eta + 60):
			_draw_call(Vector2(vs.x / 2, vs.y - 113 - _lift))
	if g.panel_focus > 0.1 and not g.dead:
		_pill(Vector2(vs.x / 2, vs.y - 26), g.Cockpit.settings(g.bomber), 15)
		return
	if g.optics:
		_draw_sight(vs)
	else:
		_draw_markers(vs)
		_draw_crew_panel()
	_draw_instruments(vs)
	_draw_center(vs)


func _draw_report() -> void:
	var mission: bool = g.flight().has("orders")
	var wide := 640.0 if mission else 540.0
	var at := Vector2((get_viewport_rect().size.x - wide) / 2, 84)
	var solid: StyleBoxFlat = _panel.duplicate()
	solid.bg_color.a = 0.94 if g.mode in ["nav", "radio"] else 0.66   # the paper on a desk would show through
	sheet.draw_style_box(solid, Rect2(at, Vector2(wide, 62 + 27 * g.report.size())))
	sheet.draw_string(_bold, at + Vector2(20, 36), "Mission report" if mission else "Landing report", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, WHITE)
	for i in g.report.size():
		var part: PackedStringArray = g.report[i].split("\t")
		sheet.draw_string(_font, at + Vector2(20, 66 + i * 27), part[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, DIM)
		sheet.draw_string(_font, at + Vector2(130, 66 + i * 27), part[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, WHITE)


func _draw_call(pos: Vector2) -> void:
	var row: Dictionary = g.nav.find_row(g.nav.order)
	var status := "Roger" if g.nav.roger else "{answer} Roger"
	_pill(pos, "Navigator   %s    %s" % [g.nav.instruction(row, g.nav_time()), status], 16)


func _draw_crew_panel() -> void:
	draw_style_box(_panel, Rect2(14, 14, 340, 184))
	_text(Vector2(28, 44), g.where_text(), 26, WHITE, true)
	_text(Vector2(28, 66), g.zone_text(), 14, DIM)
	var map_rect = Rect2(24, 74, 320, 320 * 92.0 / MAP_W)
	var s = map_rect.size.x / MAP_W
	var o = map_rect.position
	var mp = func(x: float, y: float) -> Vector2: return o + Vector2(x, y) * s
	# Side view of the B-17, in aircraft metres (z along, y up).
	var at = func(z: float, y: float) -> Vector2: return mp.call(150 + z * 8, 70 - y * 8)
	var poly = func(pts: Array) -> PackedVector2Array:
		var out = PackedVector2Array()
		for p in pts:
			out.append(at.call(p.x, p.y))
		return out
	draw_colored_polygon(poly.call([Vector2(1.5, 1.1), Vector2(8.6, 4.5), Vector2(10.9, 4.8), Vector2(11.4, 0.6)]), Color("9aa3ab"))
	draw_colored_polygon(poly.call([Vector2(-11.3, -0.2), Vector2(-10.9, 0.45), Vector2(-8.6, 0.8), Vector2(-7.8, 1.55),
		Vector2(-6.6, 1.65), Vector2(-5.4, 1.3), Vector2(0.0, 1.2), Vector2(6.0, 0.9), Vector2(10.5, 0.6), Vector2(11.8, 0.25),
		Vector2(11.8, -0.25), Vector2(10.0, -0.45), Vector2(6.0, -0.95), Vector2(0.0, -1.5), Vector2(-5.0, -1.65),
		Vector2(-9.0, -1.45), Vector2(-10.9, -0.95)]), Color("c9ced3"))
	draw_rect(Rect2(at.call(-5.9, -0.2), Vector2(1.8 * 8, 1.3 * 8) * s), Color(0.35, 0.38, 0.42, 0.6))
	_text(at.call(-7.4, -2.75), "bomb bay", 10, Color(1, 1, 1, 0.9))
	draw_rect(Rect2(at.call(-11.3, 0.4), Vector2(1.0 * 8, 1.4 * 8) * s), Color(0.5, 0.72, 0.86, 0.7))
	for i in g.STATIONS.size():
		var st = g.STATIONS[i]
		var c = mp.call(150 + st.z * 8, 70 - st.cam.y * 8)
		var taken = g.owners[i] != 0 and g.owners[i] != g.net.me()
		draw_circle(c, 7, WHITE)
		draw_circle(c, 5.8, Color("6b737b") if taken else RED)
	for p in g.crew_map():
		draw_circle(mp.call(150 + p.x * 8, 70 - p.y * 8), 4.0, Color("5fb4ff"))
	var me = g.map_pos()
	var mc = mp.call(150 + me.x * 8, 70 - me.y * 8)
	draw_circle(mc, 5.5, Color(0.07, 0.07, 0.07))
	draw_circle(mc, 4.2, WHITE)
	_text(Vector2(28, 188), "Red: free station · grey: taken · blue: crewmates", 12, DIM)


func _run_text() -> String:
	var sight = g.norden
	return sight.cue() + ("  ·  %d s" % ceili(sight.seconds) if sight.seconds > 0.0 and not sight.released else "")


## The bombardier's telescope, and the state of the run beside it.
func _draw_sight(vs: Vector2) -> void:
	var sight = g.norden
	var c = vs / 2
	var r = vs.y * 0.44
	# One very wide ring blacks out everything outside the eyepiece.
	draw_arc(c, r + vs.length() / 2, 0, TAU, 128, Color(0.02, 0.02, 0.025), vs.length())
	draw_arc(c, r, 0, TAU, 128, Color(0.35, 0.34, 0.31), 3.0, true)
	draw_line(c - Vector2(0, r), c + Vector2(0, r), AMBER, 1.0, true)
	draw_line(c - Vector2(r, 0), c + Vector2(r, 0), AMBER, 1.0, true)

	var tracking = sight.tracking()
	draw_style_box(_panel, Rect2(14, 14, 270, 246))
	_text(Vector2(28, 44), "Norden sight", 26, WHITE, true)
	_text(Vector2(28, 66), "Bomb away" if sight.released else "Holding the target" if tracking else "Put the cross on a target", 14, DIM)
	_row(28, 96, 242, "Course", sight.cue().capitalize() if tracking else "—")
	_row(28, 118, 242, "To release", "%d s" % ceili(sight.seconds) if tracking and sight.seconds > 0.0 and not sight.released else "—")
	_row(28, 140, 242, "Automatic release", "ARMED" if sight.armed else "Safe")
	_row(28, 162, 242, "Steering", "Pilot" if g.owners[0] != 0 and not g.bomber.autopilot else "Sight" if tracking else "Autopilot")
	# Sighting angle above the line, dropping angle below it.
	var at = func(angle: float) -> float: return 28 + 242 * (1.0 - clampf(rad_to_deg(angle) / 70.0, 0.0, 1.0))
	draw_line(Vector2(28, 212), Vector2(270, 212), DIM, 1.0)
	for d in range(0, 71, 10):
		var x = at.call(deg_to_rad(d))
		draw_line(Vector2(x, 208), Vector2(x, 216), DIM, 1.0)
	var s = at.call(sight.sighting if tracking else sight.sweep)
	draw_colored_polygon(PackedVector2Array([Vector2(s, 211), Vector2(s - 6, 199), Vector2(s + 6, 199)]), WHITE)
	_text(Vector2(28, 192), "Sight %d°" % roundi(rad_to_deg(sight.sighting if tracking else sight.sweep)), 13, WHITE)
	if tracking:
		var d = at.call(sight.dropping)
		draw_colored_polygon(PackedVector2Array([Vector2(d, 213), Vector2(d - 6, 225), Vector2(d + 6, 225)]), AMBER)
		_text(Vector2(28, 244), "Drop %d°" % roundi(rad_to_deg(sight.dropping)), 13, AMBER)
		_pill(Vector2(c.x, vs.y - 74), _run_text(), 18)


func _row(x: float, y: float, w: float, label: String, value: String) -> void:
	_text(Vector2(x, y), label, 13, DIM)
	_text(Vector2(x, y), value, 16, WHITE, true, HORIZONTAL_ALIGNMENT_RIGHT, w)


func _bar(x: float, y: float, w: float, label: String, frac: float, col := WHITE) -> void:
	_text(Vector2(x, y), label, 13, DIM)
	draw_rect(Rect2(x, y + 6, w, 7), Color(1, 1, 1, 0.18))
	draw_rect(Rect2(x, y + 6, w * clampf(frac, 0, 1), 7), col)


func _draw_instruments(vs: Vector2) -> void:
	var B = g.bomber
	var w = 210.0
	var x = vs.x - w - 14
	var gun = g.mode == "gun"
	draw_style_box(_panel, Rect2(x, 14, w, 300 if gun else 326))
	x += 14
	w -= 28
	var hdg = g.heading()
	_row(x, 40, w, "Airspeed", "%d mph" % roundi(B.speed / 0.44704))
	_row(x, 62, w, "Altitude", "%s ft" % g.Landing._thousands(maxf(0.0, B.clearance()) / 0.3048))
	_row(x, 84, w, "Heading", "%03d°" % hdg)
	_bar(x, 106, w, "Throttle", B.throttle)
	_bar(x, 132, w, "Airframe", B.hp / 100.0, RED if B.hp < 35 else WHITE)
	var ew = (w - 12) / 4.0
	for i in 4:
		var e = B.eng[i]
		var col = Color("4b5560") if e > 0 and not B.turning(i) else Color("2f7d4a") if e >= 60 else (Color("b8862a") if e > 0 else RED)
		var r = Rect2(x + i * (ew + 4), 152, ew, 20)
		draw_rect(r, col)
		_text(Vector2(r.position.x, 167), str(i + 1), 13, WHITE, true, HORIZONTAL_ALIGNMENT_CENTER, ew)
	_row(x, 196, w, "Autopilot", "Hold" if g.owners[0] == 0 or B.autopilot else "Off")
	_row(x, 218, w, "Nearest fighter", g.nearest_text())
	_row(x, 240, w, "Fighters down", str(g.combat.kills))
	_row(x, 262, w, "Bombs", str(g.combat.bombs_left))
	if gun:
		_row(x, 284, w, "Rounds", str(g.ammo[g.cur]))
	else:
		var gear = "Up" if B.gear == 1 else "Down" if B.gear == 0 else "Raising" if B.gear_up else "Lowering"
		_row(x, 284, w, "Gear / flaps", "%s  /  %d%%" % [gear, roundi(B.flaps * 100)])
		if B.down:
			_row(x, 306, w, "Brake / tail", ("Parked" if B.parked else "Free") + (" · locked" if B.tail_lock else " · unlocked"))
		else:
			_row(x, 306, w, "Elevator trim", "%+.0f%%" % (B.trim * 100))
		if g.mode == "pilot" and g.nav.order:
			_row(x, 330, w, "Watch", g.nav.clock(g.nav_time()))


func _draw_center(vs: Vector2) -> void:
	var c = vs / 2
	if g.mode == "gun" and g.cur == g.HATCH:
		# Use the actual ring and bead. Do not draw a second, floating sight.
		if g.ammo[g.cur] <= 0 or g.hatch_masked():
			_pill(c + Vector2(0, 103), "Box empty" if g.ammo[g.cur] <= 0 else "Tail or aerial in line of fire · raise the gun", 16)
	elif g.mode == "gun" and not g.optics:
		var col = AMBER
		draw_arc(c, 44, 0, TAU, 48, col, 2.0)
		draw_circle(c, 2.5, col)
		for d in [Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)]:
			draw_line(c + d * 52, c + d * 70, col, 2.0)
	elif g.mode == "walk":
		draw_circle(c, 2.5, WHITE)
	if (g.mode == "walk" or g.mode == "gun") and not g.dead and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and g.tour == "" and not g.sticks.on_pad:
		_pill(Vector2(c.x, vs.y * 0.66), "Click to capture the mouse · Esc releases it", 13)
	if g.mode == "walk" and g.near >= 0:
		_pill(Vector2(c.x, vs.y - 110 - _lift), "{take}  " + g.STATIONS[g.near].name, 17)
	if g.msg_t > 0.0:
		var a = clampf(g.msg_t * 2.0, 0, 1)
		var room := vs.x - 740.0   # between the panels
		var px := 28 if g.glyphs.width(_bold, g.msg_text, 28) <= room else 21
		var lines := _wrap(g.msg_text, px, room)
		for i in lines.size():
			var y := 50.0 + i * (px + 8)
			g.glyphs.draw(self, _bold, Vector2(c.x + 2, y + 2), lines[i], px, Color(0, 0, 0, 0.5 * a), true)
			g.glyphs.draw(self, _bold, Vector2(c.x, y), lines[i], px, Color(1, 1, 1, a), true)
	_pill(Vector2(c.x, vs.y - 30), g.hints_text(), 15)


func _wrap(s: String, px: int, room: float) -> Array:
	var out := [""]
	for word in s.split(" "):
		var longer: String = word if out.back() == "" else out.back() + " " + word
		if out.back() != "" and g.glyphs.width(_bold, longer, px) > room:
			out.append(word)
		else:
			out[-1] = longer
	return out


## Broken at a dot, about half way, if it won't fit across the window.
func _lines(s: String, size: int) -> Array:
	var room := get_viewport_rect().size.x - 60.0
	var whole: float = g.glyphs.width(_font, s, size)
	if whole <= room:
		return [s]
	var parts := s.split("  ·  ")
	var first := parts[0]
	var n := 1
	while n < parts.size() - 1 and g.glyphs.width(_font, first, size) < whole * 0.46:
		first += "  ·  " + parts[n]
		n += 1
	return [first, "  ·  ".join(parts.slice(n))] if n < parts.size() else [s]


## A line of text on a dark strip. A second line, if it needs one, goes above.
func _pill(center: Vector2, s: String, size: int) -> void:
	var lines := _lines(s, size)
	var tw := 0.0
	for l in lines:
		tw = maxf(tw, g.glyphs.width(_font, l, size))
	var tall := (lines.size() - 1) * (size + 10.0)
	draw_style_box(_panel, Rect2(center.x - tw / 2 - 14, center.y - size - 6 - tall, tw + 28, size + 18 + tall))
	for i in lines.size():
		g.glyphs.draw(self, _font, Vector2(center.x, center.y + 2 - tall + i * (size + 10.0)), lines[i], size, WHITE, true)


func _draw_markers(vs: Vector2) -> void:
	var cam = get_viewport().get_camera_3d()
	for f in g.combat.fighters:
		if f.dead:
			continue
		var p: Vector3 = f.node.get_global_transform_interpolated().origin
		if cam.is_position_behind(p) or not g.in_sight(cam.global_position, p):
			continue
		var sp = cam.unproject_position(p)
		if sp.x < 0 or sp.y < 0 or sp.x > vs.x or sp.y > vs.y:
			continue
		var pts = PackedVector2Array([sp + Vector2(0, -13), sp + Vector2(13, 0), sp + Vector2(0, 13), sp + Vector2(-13, 0), sp + Vector2(0, -13)])
		draw_polyline(pts, Color(1, 0.29, 0.24), 2.0)
