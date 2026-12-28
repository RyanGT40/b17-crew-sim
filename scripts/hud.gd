extends Control
## In-flight HUD, drawn each frame: station and crew map, instruments, hints,
## messages, gunsight and fighter markers.

var g   # main.gd
var map_rect := Rect2()
var _font: SystemFont
var _bold: SystemFont
var _panel: StyleBoxFlat

const MAP_W := 300.0
const WHITE := Color(1, 1, 1)
const DIM := Color(1, 1, 1, 0.78)
const RED := Color("d2453a")


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Arial"])
	_bold = SystemFont.new()
	_bold.font_names = _font.font_names
	_bold.font_weight = 700
	_panel = StyleBoxFlat.new()
	_panel.bg_color = Color(0.055, 0.07, 0.086, 0.66)
	_panel.set_corner_radius_all(8)


func _text(pos: Vector2, s: String, size := 15, col := WHITE, bold := false, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string(_bold if bold else _font, pos, s, align, width, size, col)


func _draw() -> void:
	var vs = get_viewport_rect().size
	if g.shake > 0.05:
		draw_rect(Rect2(Vector2.ZERO, vs), Color(0.8, 0.1, 0.08, g.shake * 0.16))
	_draw_markers(vs)
	_draw_crew_panel()
	_draw_instruments(vs)
	_draw_center(vs)


func _draw_crew_panel() -> void:
	draw_style_box(_panel, Rect2(14, 14, 340, 184))
	_text(Vector2(28, 44), g.where_text(), 26, WHITE, true)
	_text(Vector2(28, 66), g.zone_text(), 14, DIM)
	map_rect = Rect2(24, 74, 320, 320 * 92.0 / MAP_W)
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
		_text(c + Vector2(-3.2, 4), str(i + 1), 11, WHITE, true)
	for p in g.crew_map():
		draw_circle(mp.call(150 + p.x * 8, 70 - p.y * 8), 4.0, Color("5fb4ff"))
	var me = g.map_pos()
	var mc = mp.call(150 + me.x * 8, 70 - me.y * 8)
	draw_circle(mc, 5.5, Color(0.07, 0.07, 0.07))
	draw_circle(mc, 4.2, WHITE)
	_text(Vector2(28, 188), "Red: free station · grey: taken · blue: crewmates", 12, DIM)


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
	draw_style_box(_panel, Rect2(x, 14, w, 300 if gun else 278))
	x += 14
	w -= 28
	var fwd = -B.basis.z
	var hdg = int(round(fposmod(rad_to_deg(atan2(fwd.x, -fwd.z)), 360.0)))
	_row(x, 40, w, "Airspeed", "%d km/h" % int(B.speed * 3.6))
	_row(x, 62, w, "Altitude", "%d m" % int(B.position.y))
	_row(x, 84, w, "Heading", "%03d°" % hdg)
	_bar(x, 106, w, "Throttle", B.throttle)
	_bar(x, 132, w, "Airframe", B.hp / 100.0, RED if B.hp < 35 else WHITE)
	var ew = (w - 12) / 4.0
	for i in 4:
		var e = B.eng[i]
		var col = Color("2f7d4a") if e >= 60 else (Color("b8862a") if e > 0 else RED)
		var r = Rect2(x + i * (ew + 4), 152, ew, 20)
		draw_rect(r, col)
		_text(Vector2(r.position.x, 167), str(i + 1), 13, WHITE, true, HORIZONTAL_ALIGNMENT_CENTER, ew)
	_row(x, 196, w, "Autopilot", "Off" if g.owners[0] != 0 else "On")
	_row(x, 218, w, "Nearest fighter", g.nearest_text())
	_row(x, 240, w, "Fighters down", str(g.combat.kills))
	_row(x, 262, w, "Bombs", str(g.combat.bombs_left))
	if gun:
		_row(x, 284, w, "Rounds", str(g.ammo[g.cur]))


func _draw_center(vs: Vector2) -> void:
	var c = vs / 2
	if g.mode == "gun":
		var col = Color(1.0, 0.7, 0.28)
		draw_arc(c, 44, 0, TAU, 48, col, 2.0)
		draw_circle(c, 2.5, col)
		for d in [Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)]:
			draw_line(c + d * 52, c + d * 70, col, 2.0)
	elif g.mode == "walk":
		draw_circle(c, 2.5, WHITE)
	if (g.mode == "walk" or g.mode == "gun") and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and g.tour == "":
		_pill(Vector2(c.x, vs.y * 0.66), "Click to capture the mouse · Esc releases it", 13)
	if g.mode == "walk" and g.near >= 0:
		_pill(Vector2(c.x, vs.y - 110), "[E]  " + g.STATIONS[g.near].name, 16)
	if g.msg_t > 0.0:
		var a = clampf(g.msg_t * 2.0, 0, 1)
		_text(Vector2(2, 52), g.msg_text, 28, Color(0, 0, 0, 0.5 * a), true, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
		_text(Vector2(0, 50), g.msg_text, 28, Color(1, 1, 1, a), true, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	_pill(Vector2(c.x, vs.y - 30), g.hints_text(), 14)


func _pill(center: Vector2, s: String, size: int) -> void:
	var tw = _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_style_box(_panel, Rect2(center.x - tw / 2 - 14, center.y - size - 6, tw + 28, size + 18))
	_text(Vector2(center.x - tw / 2, center.y + 2), s, size)


func _draw_markers(vs: Vector2) -> void:
	var cam = get_viewport().get_camera_3d()
	for f in g.combat.fighters:
		if f.dead:
			continue
		var p: Vector3 = f.node.get_global_transform_interpolated().origin
		if cam.is_position_behind(p):
			continue
		var sp = cam.unproject_position(p)
		if sp.x < 0 or sp.y < 0 or sp.x > vs.x or sp.y > vs.y:
			continue
		var pts = PackedVector2Array([sp + Vector2(0, -13), sp + Vector2(13, 0), sp + Vector2(0, 13), sp + Vector2(-13, 0), sp + Vector2(0, -13)])
		draw_polyline(pts, Color(1, 0.29, 0.24), 2.0)
