extends Control
## What the crew was told before they left, typed on a sheet of paper. It opens by itself at the
## start of a mission, goes away when the aircraft moves, and can be read again at any seat.
const PAPER := Color("ece2bf")
const INK := Color("22302c")
const RED := Color("913c2a")
const BOARD := 900.0
const COLUMN := 200.0
const PX := 17

var g   # main.gd
var _type := SystemFont.new()
var _title := SystemFont.new()
var _parked := false


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_type.font_names = PackedStringArray(["Courier New", "Liberation Mono", "monospace"])
	_type.font_weight = 700
	_title.font_names = PackedStringArray(["Georgia", "Times New Roman", "Liberation Serif"])
	_title.font_weight = 700
	hide()


func open() -> void:
	if not g.flight().has("orders"):
		g.msg("There are no written orders for this flight")
		return
	_parked = false
	show()
	queue_redraw()


func toggle() -> void:
	if visible:
		hide()
	else:
		open()


## A guest who joins on the runway only hears that the brakes are on a moment after the sheet opens.
func _process(_dt: float) -> void:
	if visible:
		_parked = _parked or g.bomber.parked
		if not g.started or g.dead or _parked and not g.bomber.parked:
			hide()


func _draw() -> void:
	var vs := get_viewport_rect().size
	var rows: Array = g.flight().get("orders", [])
	var room := BOARD - COLUMN - 60.0
	var tall := 112.0
	var heights := []
	for r in rows:
		heights.append(_type.get_multiline_string_size(r[1], HORIZONTAL_ALIGNMENT_LEFT, room, PX).y + 9.0)
		tall += heights.back()
	var fit := minf(1.0, minf((vs.x - 24.0) / BOARD, (vs.y - 24.0) / tall))
	draw_set_transform((vs - Vector2(BOARD, tall) * fit) / 2.0, 0.0, Vector2(fit, fit))
	draw_rect(Rect2(7, 9, BOARD, tall), Color(0, 0, 0, 0.45))
	draw_rect(Rect2(0, 0, BOARD, tall), PAPER)
	draw_rect(Rect2(8, 8, BOARD - 16, tall - 16), Color("8b8060"), false, 1.0)
	draw_string(_title, Vector2(30, 46), "ORDERS", HORIZONTAL_ALIGNMENT_LEFT, -1, 27, INK)
	draw_string(_type, Vector2(30, 43), g.flight().name.get_slice(" · ", 1).to_upper(), HORIZONTAL_ALIGNMENT_RIGHT, BOARD - 60, PX, RED)
	draw_line(Vector2(30, 58), Vector2(BOARD - 30, 58), INK, 1.5)
	var y := 82.0
	for i in rows.size():
		draw_string(_type, Vector2(30, y), rows[i][0], HORIZONTAL_ALIGNMENT_LEFT, COLUMN, PX, RED)
		draw_multiline_string(_type, Vector2(30 + COLUMN, y), rows[i][1], HORIZONTAL_ALIGNMENT_LEFT, room, PX, -1, INK)
		y += heights[i]
	var foot := "Any button puts this away. It stays in the list of actions." if g.sticks.on_pad else "{orders} puts this away, and brings it back at any seat."
	g.glyphs.draw(self, _type, Vector2(BOARD / 2, tall - 22), foot, 15, INK, true)
