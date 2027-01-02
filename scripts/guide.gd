extends Control
## Two things to call up at any seat: a picture of the gamepad with every button labelled, and a
## list of the actions there, including those with no button. Both read seats.gd. A keyboard gets
## every control in the list; a gamepad picks from those that are a press, not a movement.
const Seats = preload("res://scripts/seats.gd")
const INK := Color(0.045, 0.058, 0.072, 0.95)
const BRASS := Color("efbf6a")
const DIM := Color(1, 1, 1, 0.72)
const BOARD := Vector2(1240, 600)
const MID := Vector2(620, 345)
const NAMELESS := ["menu", "pointer", "click", "fly"]   # not worth a line of their own in the list

var g   # main.gd
var mode := ""         # "", "picture" or "list"
var shown := false     # the picture has come up by itself once
var pick := 0
var _seat := ""
var _repeat := 0.0
var _font := SystemFont.new()


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_font.font_names = g.glyphs.bold.font_names


func open(what: String) -> void:
	mode = what
	pick = 0
	shown = shown or what == "picture"
	_seat = g.seat()
	g.sticks.holding = []   # nothing half pressed goes on behind it
	queue_redraw()


func close() -> void:
	mode = ""
	queue_redraw()


## A gamepad button while one of them is open.
func press(control: String) -> void:
	if mode == "picture":
		close()
		return
	var list := choices()
	match control:
		"up", "down":
			pick = posmod(pick + (1 if control == "down" else -1), maxi(1, list.size()))
			_repeat = 0.4
		"b", "menu": close()
		"a":
			var name: String = list[pick][0]
			if name in ["leave", "picture", "orders", "again", "view", "cabin", "window", "drift", "computer", "radio_compass", "norden", "lean", "take"]:
				close()   # anything that changes the view; switches leave the list up
			g.perform(name)


func step(dt: float) -> void:
	if mode != "" and (g.seat() != _seat or g.dead):
		if mode == "list" and g.started and not g.dead:
			_seat = g.seat()   # took off or landed with it open
			pick = 0
		else:
			close()
	if mode == "list" and g.sticks.on_pad:
		_repeat -= dt
		var way := int(g.sticks.spent.has("down")) - int(g.sticks.spent.has("up"))
		if way != 0 and _repeat <= 0.0:
			pick = posmod(pick + way, maxi(1, choices().size()))
			_repeat = 0.09
	if mode != "" or not g.started or g.sticks.on_pad:
		queue_redraw()


## The lines a gamepad can pick from.
func choices() -> Array:
	var first := []
	var out := []
	for r in Seats.rows(g.seat()):
		if r[0] == "picture" or r[0] == "again" and g.landed() and g.net.is_host():
			first.append(r)
		elif r[0] in NAMELESS or r[0] == "again":
			continue
		elif r[2] != KEY_NONE or r[0] == "lean":
			out.append(r)
	return first + out


func _draw() -> void:
	if mode == "picture":
		_picture()
	elif mode == "list":
		_list()
	elif not g.started and g.sticks.on_pad and g.intro.visible:
		_line(Vector2(size.x / 2, size.y - 30), "{pointer} move the pointer  ·  {click} click  ·  {flight_up}{flight_down} choose a flight  ·  {fly} fly solo")


func _line(at: Vector2, text: String) -> void:
	var w: float = g.glyphs.width(_font, text, 17)
	draw_style_box(g.hud._panel, Rect2(at.x - w / 2 - 16, at.y - 24, w + 32, 36))
	g.glyphs.draw(self, _font, at, text, 17, Color.WHITE, true)


func _list() -> void:
	var pad: bool = g.sticks.on_pad
	var rows := choices() if pad else Seats.rows(g.seat()).filter(func(r): return r[3] != "")
	var half := rows.size() if pad else ceili(rows.size() / 2.0)
	var w := 430.0 if pad else 800.0
	var row := minf(27.0, (size.y - 120.0) / half)
	var box := Rect2(14, 14, w, 84 + half * row)
	draw_rect(box, INK)
	draw_rect(Rect2(box.position, Vector2(box.size.x, 4)), BRASS)
	draw_string(g.glyphs.bold, box.position + Vector2(20, 38), Seats.NAMES.get(g.seat(), ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 23, Color.WHITE)
	pick = mini(pick, rows.size() - 1)
	for i in rows.size():
		var at := box.position + Vector2(20 + (i / half) * 390, 66 + (i % half) * row)
		if pad and i == pick:
			draw_rect(Rect2(box.position.x + 8, at.y - 19, w - 16, row), Color("8a5a17"))
		if pad:
			draw_string(_font, at, rows[i][4], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
			if g.sticks.controls_of(rows[i], g.seat()):
				var tag := "{%s}" % rows[i][0]
				g.glyphs.draw(self, _font, Vector2(box.end.x - 24 - g.glyphs.width(_font, tag, 14), at.y), tag, 14, DIM)
		else:
			g.glyphs.draw(self, _font, at, "{%s}" % rows[i][0], 15, DIM)
			draw_string(_font, at + Vector2(118, 0), rows[i][4], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
	var foot := Vector2(box.position.x + 20, box.end.y - 11)
	if pad:
		for part in [["up", ""], ["down", " choose    "], ["a", " do it    "], ["b", " close"]]:
			for item in g.glyphs.button(part[0]):
				g.glyphs.symbol(self, item, Rect2(foot + Vector2(0, -15), Vector2(22, 20)), 14)
			draw_string(_font, foot + Vector2(26, 0), part[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, DIM)
			foot.x += 26 + _font.get_string_size(part[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	else:
		g.glyphs.draw(self, _font, foot, "{menu} closes this", 15, DIM)


# --- the controller ------------------------------------------------------------------------

func _picture() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55))
	var fit := minf(1.0, minf(size.x / BOARD.x, size.y / BOARD.y))
	draw_set_transform((size - BOARD * fit) / 2, 0, Vector2(fit, fit))
	draw_rect(Rect2(Vector2.ZERO, BOARD), INK)
	draw_rect(Rect2(0, 0, BOARD.x, 5), BRASS)
	draw_string(g.glyphs.bold, Vector2(36, 50), Seats.NAMES.get(_seat, ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color.WHITE)
	draw_string(_font, Vector2(36, 76), g.sticks.model(g.sticks.pad) if g.sticks.pad >= 0 else "Gamepad", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, DIM)
	var sony: bool = g.sticks.maker() == "sony"
	var high := MID + Vector2(-122, -42)
	var low := MID + Vector2(-64, 32)
	var left_stick := low if sony else high
	var cross := high if sony else low
	var left := [[["lt"], MID + Vector2(-174, -142)], [["lb"], MID + Vector2(-186, -112)]]
	var sticks := [["left_stick", "ls"], left_stick]
	var pad := [["up", "down", "left", "right"], cross]
	left += [pad, sticks] if sony else [sticks, pad]
	_shell()
	_side(left, 330.0, true)
	_side([[["rt"], MID + Vector2(174, -142)], [["rb"], MID + Vector2(186, -112)], [["y", "x", "b", "a"], MID + Vector2(166, -42)],
		[["right_stick", "rs"], MID + Vector2(64, 32)]], 910.0, false)
	for m in [["view", -34.0, 505.0], ["menu", 34.0, 735.0]]:
		var text := _says(m[0])
		if text != "":
			draw_polyline(PackedVector2Array([MID + Vector2(m[1], -58), Vector2(MID.x + m[1], 134), Vector2(m[2], 122)]), BRASS, 1.5, true)
			_label([m[0]], Vector2(m[2], 112), 0)
	_parts(left_stick, cross)
	var moved: Array = g.sticks.elsewhere().map(func(a): return "%s: %s" % [g.sticks.LABELS[a], g.sticks.describe(a)])
	if moved:
		draw_string(_font, Vector2(36, BOARD.y - 52), "Assigned by you    " + "    ".join(moved), HORIZONTAL_ALIGNMENT_LEFT, BOARD.x - 72, 15, BRASS)
	draw_string(_font, Vector2(0, BOARD.y - 24), "Any button closes this.  %s opens a list to pick from, with the actions that have no button." % g.sticks.printed("menu"),
		HORIZONTAL_ALIGNMENT_CENTER, BOARD.x, 17, DIM)
	draw_set_transform(Vector2.ZERO)


func _says(control: String) -> String:
	var row: Array = g.sticks.row_at(_seat, control)
	if row.is_empty():
		return ""
	return "Answer the crew" if row[0] == "answer" else row[4]


func _label(controls: Array, at: Vector2, align: int) -> void:
	for c in controls:
		var text := _says(c)
		if text == "":
			continue
		var row: Array = g.sticks.row_at(_seat, c)
		var marks: Array = ([["text", "hold "]] if Seats.holds(row) else []) + g.glyphs.button(c)
		var w := 0.0
		for i in marks:
			w += g.glyphs._wide(i, _font, 17)
		var words := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		var x := at.x if align > 0 else at.x - w - 6 - words if align < 0 else at.x - (w + 6 + words) / 2
		if align < 0:   # words first, so that the buttons line up beside the picture
			draw_string(_font, Vector2(x, at.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.WHITE)
			x += words + 6
		for i in marks:
			var iw: float = g.glyphs._wide(i, _font, 17)
			if i[0] == "text":
				draw_string(_font, Vector2(x, at.y), i[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, DIM)
			else:
				g.glyphs.symbol(self, i, Rect2(x + 1, at.y - 18, iw - 3, 24), 17)
			x += iw
		if align >= 0:
			draw_string(_font, Vector2(x + 6, at.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.WHITE)
		at.y += 29


## One column of labels, each group with a line to its part of the pad.
func _side(groups: Array, x: float, left: bool) -> void:
	var y := 206.0
	for group in groups:
		var lines: int = group[0].filter(func(c): return _says(c) != "").size()
		if lines == 0:
			continue
		var mid := y - 6 + (lines - 1) * 14.5
		var out := 14.0 if left else -14.0
		draw_line(Vector2(x + out, y - 18), Vector2(x + out, y + (lines - 1) * 29 + 5), BRASS, 1.5)
		draw_polyline(PackedVector2Array([Vector2(x + out, mid), Vector2(x + out * 3.4, mid), group[1]]), BRASS, 1.5, true)
		_label(group[0], Vector2(x, y), -1 if left else 1)
		y += lines * 29 + 26


func _smooth(half: Array) -> PackedVector2Array:
	var p := half.duplicate()
	for i in range(half.size() - 1, -1, -1):
		if half[i].x > 0.5:
			p.append(Vector2(-half[i].x, half[i].y))
	var out := PackedVector2Array()
	for i in p.size():
		for k in 8:
			out.append(MID + p[i].cubic_interpolate(p[(i + 1) % p.size()], p[posmod(i - 1, p.size())], p[(i + 2) % p.size()], k / 8.0))
	return out


func _shell() -> void:
	var shell := Color("4a525b")
	for side in [-1.0, 1.0]:   # triggers and bumpers behind the shell
		for part in [[Rect2(108, -164, 66, 44), "lt" if side < 0 else "rt"], [Rect2(88, -124, 98, 26), "lb" if side < 0 else "rb"]]:
			var r: Rect2 = part[0]
			var at := Rect2(MID + Vector2(r.position.x if side > 0 else -r.end.x, r.position.y), r.size)
			var box := StyleBoxFlat.new()
			box.bg_color = Color("333a41")
			box.border_color = Color("78828c")
			box.set_border_width_all(2)
			box.set_corner_radius_all(9)
			draw_style_box(box, at)
			draw_string(g.glyphs.bold, Vector2(at.position.x, at.position.y + 20), g.sticks.printed(part[1]), HORIZONTAL_ALIGNMENT_CENTER, at.size.x, 15, Color.WHITE)
	var outline := _smooth([Vector2(0, -98), Vector2(62, -100), Vector2(118, -108), Vector2(168, -92), Vector2(200, -42), Vector2(218, 30),
		Vector2(228, 104), Vector2(214, 150), Vector2(182, 152), Vector2(150, 118), Vector2(112, 82), Vector2(58, 70), Vector2(0, 68)])
	draw_colored_polygon(outline, shell)
	outline.append(outline[0])
	draw_polyline(outline, Color("8d979f"), 2.5, true)


func _parts(left_stick: Vector2, cross: Vector2) -> void:
	for s in [[left_stick, "L"], [MID + Vector2(64, 32), "R"]]:
		draw_circle(s[0], 34, Color("2a3036"), true, -1, true)
		draw_circle(s[0], 25, Color("596269"), true, -1, true)
		draw_circle(s[0], 25, Color("8d979f"), false, 2, true)
		draw_string(g.glyphs.bold, s[0] + Vector2(-30, 7), s[1], HORIZONTAL_ALIGNMENT_CENTER, 60, 19, Color.WHITE)
	for d in [Vector2.ZERO, Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_rect(Rect2(cross + d * 18 - Vector2(9.5, 9.5), Vector2(19, 19)), Color("23282d"))
	for f in [["y", Vector2(0, -29)], ["x", Vector2(-29, 0)], ["b", Vector2(29, 0)], ["a", Vector2(0, 29)]]:
		g.glyphs._face(self, f[0], MID + Vector2(122, -42) + f[1], 14.5, 18)
	for m in [["view", -34], ["menu", 34]]:
		var c := MID + Vector2(m[1], -52)
		draw_circle(c, 10, Color("23282d"), true, -1, true)
		if m[0] == "menu":
			for k in [-3.5, 0.0, 3.5]:
				draw_line(c + Vector2(-4.5, k), c + Vector2(4.5, k), Color.WHITE, 1.4)
		else:
			draw_rect(Rect2(c + Vector2(-5, -4), Vector2(7, 6)), Color.WHITE, false, 1.3)
			draw_rect(Rect2(c + Vector2(-1.5, -1), Vector2(7, 6)), Color.WHITE, false, 1.3)
