extends RefCounted
## Draws the names of controls inside a line of text. "{gear} raises the gear" comes out with a
## key cap, or with the button on the gamepad if that was used last. Names are in seats.gd.
const Seats = preload("res://scripts/seats.gd")
const FACE := {
	"xbox": {"a": Color("37953c"), "b": Color("cc3a31"), "x": Color("2d6bd0"), "y": Color("d39c12")},
	"sony": {"a": Color("8fb4ff"), "b": Color("ff7d75"), "x": Color("f09ad8"), "y": Color("6fdcb9")},
	"nintendo": {},
}
const CLICKED := ["eraser", "base", "slower", "faster", "older", "newer", "drift", "computer", "variation_west", "variation_east", "bearing", "radio_compass", "star_card", "dome", "osc", "lamp", "quieter", "louder"]
const PLASTIC := Color("2a3036")
const PALE := Color("eef0f2")
const DARK := Color("171b1f")

var g   # main.gd
var bold := SystemFont.new()
var _cap := StyleBoxFlat.new()
var _bar := StyleBoxFlat.new()


func _init() -> void:
	bold.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Arial"])
	bold.font_weight = 700
	_cap.bg_color = PALE
	_cap.border_color = Color("9aa3ab")
	_cap.border_width_bottom = 2
	_cap.set_corner_radius_all(4)
	_bar.bg_color = PLASTIC
	_bar.border_color = Color(1, 1, 1, 0.55)
	_bar.set_border_width_all(1)
	_bar.set_corner_radius_all(5)


## [kind, text] in the order they are drawn.
func items(text: String) -> Array:
	var out := []
	var rest := text
	while rest != "":
		var a := rest.find("{")
		var b := rest.find("}", a)
		if a < 0 or b < 0:
			out.append(["text", rest])
			break
		if a > 0:
			out.append(["text", rest.left(a)])
		var marks := control(rest.substr(a + 1, b - a - 1))
		var gap: bool = marks.is_empty() and (a == 0 or rest[a - 1] == " ")   # nothing to show here, so close it up
		for m in marks:
			if m[0] == "text" or out.is_empty() or out.back() != m:   # one pedal can be both of a pair
				out.append(m)
		rest = rest.substr(b + 1)
		if gap:
			rest = rest.trim_prefix(" ")
	return out


func control(name: String) -> Array:
	var seat := Seats.seat_of(g.seat(), name)
	if seat == "":
		return [["text", name]]
	var row := Seats.find(seat, name)
	if not g.sticks.on_pad:
		var keys: PackedStringArray = row[3].split(" ")
		for k in keys:
			if k.length() != 1:
				keys = [row[3]]
				break
		var caps := []
		for k in keys:
			if k != "":
				caps.append(["key", k])
		return caps
	var out := []
	for where in g.sticks.controls_of(row, seat):
		if out.is_empty() and Seats.holds(row) and not where.contains(" "):   # an "Axis 2" or a "Button 5" was put there for this alone
			out.append(["text", "hold "])
		out.append_array(button(where))
	# Otherwise it's in the list only, unless it is there on the desk to be clicked.
	if out.is_empty() and not name in CLICKED and (row[2] != KEY_NONE or name == "lean"):
		return [["bar", g.sticks.printed("menu")], ["text", " ▸"]]
	return out


## A gamepad control by itself, as it is on the pad in the player's hands.
func button(where: String) -> Array:
	match where:
		"a", "b", "x", "y": return [["face", where]]
		"up", "down", "left", "right": return [["dpad", where]]
		"left_stick": return [["stick", "L"]]
		"right_stick": return [["stick", "R"]]
		"ls": return [["text", "press "], ["stick", "L"]]
		"rs": return [["text", "press "], ["stick", "R"]]
	return [["bar", g.sticks.printed(where)]]


## In words, for a check or a log.
func plain(text: String) -> String:
	var out := ""
	for i in items(text):
		out += i[1] if i[0] == "text" else "[%s]" % (g.sticks.printed(i[1]) if i[0] == "face" else i[1])
	return out


func _wide(item: Array, font: Font, px: int) -> float:
	match item[0]:
		"text": return font.get_string_size(item[1], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		"key", "bar": return maxf(px * 1.4, bold.get_string_size(item[1], HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(px * 0.84)).x + px * 0.75) + px * 0.22
	return px * 1.66


func width(font: Font, text: String, px: int) -> float:
	var w := 0.0
	for i in items(text):
		w += _wide(i, font, px)
	return w


## at: the left end of the line the letters stand on, or its middle if centred.
func draw(ci: CanvasItem, font: Font, at: Vector2, text: String, px: int, col: Color, centred := false) -> void:
	if centred:
		at.x -= width(font, text, px) / 2.0
	for i in items(text):
		var w := _wide(i, font, px)
		if i[0] == "text":
			ci.draw_string(font, at, i[1], HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)
		else:
			symbol(ci, i, Rect2(at.x + px * 0.05, at.y - px * 1.05, w - px * 0.17, px * 1.4), px)
		at.x += w


func symbol(ci: CanvasItem, item: Array, r: Rect2, px: int) -> void:
	var c := r.get_center()
	match item[0]:
		"key", "bar":
			var small := roundi(px * 0.84)
			ci.draw_style_box(_cap if item[0] == "key" else _bar, r)
			ci.draw_string(bold, Vector2(r.position.x, c.y + small * 0.36), item[1], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, small, DARK if item[0] == "key" else PALE)
		"face":
			_face(ci, item[1], c, px * 0.72, px)
		"stick":
			ci.draw_circle(c, px * 0.72, PLASTIC, true, -1, true)
			ci.draw_circle(c, px * 0.72, Color(1, 1, 1, 0.65), false, 1.5, true)
			ci.draw_string(bold, c + Vector2(-px, px * 0.31), item[1], HORIZONTAL_ALIGNMENT_CENTER, px * 2, roundi(px * 0.84), PALE)
		"dpad":
			var arm := px * 0.46
			for d in {"up": Vector2.UP, "down": Vector2.DOWN, "left": Vector2.LEFT, "right": Vector2.RIGHT, "": Vector2.ZERO}.values():
				ci.draw_rect(Rect2(c + d * arm - Vector2(arm, arm) / 2, Vector2(arm, arm)), Color("6a737c"))
			var way: Vector2 = {"up": Vector2.UP, "down": Vector2.DOWN, "left": Vector2.LEFT, "right": Vector2.RIGHT}[item[1]]
			ci.draw_rect(Rect2(c + way * arm * 1.08 - Vector2(arm, arm) * 0.6, Vector2(arm, arm) * 1.2), Color.WHITE)


func _face(ci: CanvasItem, which: String, c: Vector2, r: float, px: int) -> void:
	var make: String = g.sticks.maker()
	var col: Color = FACE[make].get(which, Color("555d66"))
	if make != "sony":
		ci.draw_circle(c, r, col, true, -1, true)
		ci.draw_string(bold, c + Vector2(-px, px * 0.34), g.sticks.printed(which), HORIZONTAL_ALIGNMENT_CENTER, px * 2, roundi(px * 0.95), DARK if which == "y" and make == "xbox" else Color.WHITE)
		return
	ci.draw_circle(c, r, PLASTIC, true, -1, true)
	var s := r * 0.46
	var thick := maxf(1.5, px * 0.11)
	match which:
		"a":
			ci.draw_line(c - Vector2(s, s), c + Vector2(s, s), col, thick, true)
			ci.draw_line(c + Vector2(-s, s), c + Vector2(s, -s), col, thick, true)
		"b": ci.draw_circle(c, s * 1.15, col, false, thick, true)
		"x": ci.draw_rect(Rect2(c - Vector2(s, s), Vector2(s, s) * 2), col, false, thick)
		"y": ci.draw_polyline(PackedVector2Array([c + Vector2(0, -s * 1.2), c + Vector2(s * 1.15, s * 0.8), c + Vector2(-s * 1.15, s * 0.8), c + Vector2(0, -s * 1.2)]), col, thick, true)
