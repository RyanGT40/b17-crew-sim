extends Control
## One north-up chart. A second printing, at the original scale, lies on the 3D table.
## Panning, magnification and the two points under the dividers are local to the reader.
const Nav = preload("res://scripts/navigation.gd")
const Field = preload("res://scripts/field.gd")
const Beacons = preload("res://scripts/beacons.gd")
const Almanac = preload("res://scripts/almanac.gd")
const PAPER = preload("res://shaders/chart.gdshader")
const INK := Color("283835")
const LEAD := Color("2c3850")
const RED := Color("9a3426")
const GREEN := Color("2a6449")   # lines of position
const GRID := Color(0.12, 0.20, 0.22, 0.29)
const INITIAL := Vector2(0, -6250)
const METRES := 33.0
## The second sheet, for a flight out over the ocean: the sea west of the strait, with latitude and longitude.
const OCEAN := Vector2(-46000, -3000)
const OCEAN_METRES := 250.0
# Fictional names on the first sheet. These are label positions, not target points.
const NAMES := {
	"Gate I.": Vector2(-2350, -8250), "Fish Hook": Vector2(3690, -13200),
	"Curlew": Vector2(-6810, -9020), "West Key": Vector2(-9070, -10520),
	"The Narrows": Vector2(3330, -7390), "East Bank": Vector2(8240, -6240),
	"Slate I.": Vector2(3990, -5320), "Middle Sound": Vector2(-4900, -3510),
	"Sable": Vector2(5300, 850), "Little Gate": Vector2(-2030, -10280), "Anvil": Vector2(-7060, -4980),
}

var nav
var paper := ColorRect.new()
var face := SystemFont.new()
var type := SystemFont.new()
var centre := INITIAL
var metres := METRES
var open := false        # the ocean's sheet is on the table
var selected := 0
var pin := Vector2.INF
var tip := Vector2.INF
var dividers := false
var swing := false       # the line under the pencil is a bearing from a station, not a leg
var ghost := {}          # a bearing held over a station, before it is laid
var picked := 0          # the bearing the navigator has in hand
var mph := 235
var occupied: Array[Rect2] = []


func setup(book, ocean: ShaderMaterial) -> void:
	nav = book
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	face.font_names = PackedStringArray(["Georgia", "Times New Roman", "Liberation Serif"])
	face.font_italic = true
	type.font_names = PackedStringArray(["Courier New", "Liberation Mono", "monospace"])
	type.font_weight = 700
	paper.mouse_filter = MOUSE_FILTER_IGNORE
	paper.show_behind_parent = true
	paper.material = ShaderMaterial.new()
	paper.material.shader = PAPER
	for key in ["islands", "detail"]:
		paper.material.set_shader_parameter(key, ocean.get_shader_parameter(key))
	add_child(paper)
	pan_to(INITIAL)


## Put the right sheet on the table, in the middle and at the scale it was printed.
func lay_out(flight: Dictionary) -> void:
	open = flight.get("open", false)
	metres = OCEAN_METRES if open else METRES
	var s := Field.STRAIT
	paper.material.set_shader_parameter("strait", Vector3(s.x, s.y, s.z if open else 0.0))
	pan_to(OCEAN if open else INITIAL)


func pan_to(p: Vector2) -> void:
	centre = p.limit_length(950000)
	paper.size = size
	paper.material.set_shader_parameter("centre", centre)
	paper.material.set_shader_parameter("extent", size * metres)
	queue_redraw()


func zoom_at(p: Vector2, factor: float) -> void:
	var fixed := ground(p)
	metres = clampf(metres * factor, 5.0, OCEAN_METRES * 1.3 if open else METRES)
	pan_to(centre + fixed - ground(p))


func ground(p: Vector2) -> Vector2:
	return centre + (p - size / 2) * metres


func point(world: Vector2) -> Vector2:
	return size / 2 + (world - centre) / metres


func to_screen(world: Vector2) -> Vector2:
	return get_global_transform_with_canvas() * point(world)


## The rows of the log that are marks on the paper. A drift reading is an angle, and has no place. A
## bearing is a line, and so is a sight.
func placed() -> Array:
	return nav.rows.filter(func(r): return r.kind != "drift" and not r.kind in Nav.LINES)


## The bearings that have been laid from a station, and the sights from where he thought he was.
func lines() -> Array:
	return nav.rows.filter(func(r): return r.kind in Nav.LINES and r.a.is_finite())


## A station to lay a bearing from: a beacon, or Sable, whose direction finder gives the course home.
func station_at(p: Vector2) -> Vector2:
	var best := 16.0
	var out := Vector2.INF
	for at: Vector2 in Beacons.LIST.values().map(func(b): return b.at) + [Field.CENTRE]:
		if p.distance_to(point(at)) < best:
			best = p.distance_to(point(at))
			out = at
	return out


## Snap only to the crew's own pinpricks, never to a coastline or the aeroplane.
func snap(p: Vector2) -> Vector2:
	var out := ground(p)
	var best := 8.0
	for row in placed():
		for mark in [row.a, row.b]:
			var d := p.distance_to(point(mark))
			if d < best:
				best = d
				out = mark
	for at: Vector2 in [Field.CENTRE] + Beacons.LIST.values().map(func(b): return b.at):
		if p.distance_to(point(at)) < best:
			return at
	if p.distance_to(point(Vector2.ZERO)) < best:
		return Vector2.ZERO
	return out


func nearest(p: Vector2) -> int:
	var best := 11.0
	var id := 0
	for r in placed():
		var q := point(r.a)
		if r.kind == "leg":
			q = Geometry2D.get_closest_point_to_segment(p, q, point(r.b))
		if q.distance_to(p) <= best:
			best = q.distance_to(p)
			id = r.id
	return id if id else nearest_line(p)


func nearest_line(p: Vector2) -> int:
	var best := 11.0
	var id := 0
	for r in lines():
		var line: Array = Nav.line(r)
		var off: Vector2 = p - point(line[0])
		var away := absf(off.cross(line[1])) if r.kind == "sight" or r.both or off.dot(line[1]) > 0 else off.length()
		if away <= best:
			best = away
			id = r.id
	return id


func _label(p: Vector2, text: String, px: int, color := INK, font: Font = type) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	draw_string(font, p + Vector2(-w * 0.5, px * 0.32), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


## Try both sides of the line. At crowded fixes leave the point in place and let
## the reader zoom in for the lettering, rather than print one time over another.
func _note(places: Array, text: String, px: int, col: Color) -> void:
	var bounds := Rect2(Vector2.ZERO, size).grow(-3)
	var extent := type.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px) + Vector2(4, 1)
	for p in places:
		var box := Rect2(p - extent / 2, extent)
		if bounds.encloses(box) and not occupied.any(func(r): return r.intersects(box)):
			occupied.append(box)
			_label(p, text, px, col)
			return


func _rose(c: Vector2) -> void:
	var ink := Color(0.40, 0.21, 0.17, 0.85)
	for r in [33, 39]:
		draw_arc(c, r, 0, TAU, 100, ink, 1.0, true)
	for i in 72:
		var d := Vector2.UP.rotated(i * TAU / 72)
		draw_line(c + 39 * d, c + (33 if i % 3 == 0 else 36) * d, ink, 1.0, true)
		if i % 9 == 0:
			var end := c + (31 if i % 18 == 0 else 20) * d
			var side := d.orthogonal() * 4
			draw_colored_polygon(PackedVector2Array([c, end, c + side]), ink)
			draw_polyline(PackedVector2Array([c, c - side, end]), ink, 1.0, true)
		if i % 18 == 0:
			_label(c + 48 * d, "NESW"[i / 18], 15, ink)
	# The half-barbed arrow is magnetic north, and the figure is what the compass has to be set to.
	var north := Nav.toward(Nav.VARIATION)
	var red := Color(RED, 0.95)
	draw_line(c, c + 62 * north, red, 1.6, true)
	draw_line(c + 62 * north, c + 50 * north + 5 * north.orthogonal(), red, 1.6, true)
	_label(c + Vector2(0, 66), "VAR %s" % Nav.variation_text(Nav.VARIATION), 15, red)
	_label(c + Vector2(0, 82), "1944", 12, red)


func _draw() -> void:
	if nav == null:
		return
	var dp := point(Vector2.ZERO)
	var step := Nav.MILE / metres
	if open:
		_graticule()
	for axis in 0 if open else 2:
		var end := size[axis]
		var along := Vector2.RIGHT if axis == 0 else Vector2.DOWN
		var across := Vector2.DOWN if axis == 0 else Vector2.RIGHT
		for i in range(ceili(-dp[axis] / step), ceili((end - dp[axis]) / step)):
			var at := along * (dp[axis] + i * step)
			draw_line(at, at + across * size[1-axis], GRID, 1.0)
			var suffix := ("E" if i > 0 else "W") if axis == 0 else ("S" if i > 0 else "N")
			_label(at + across * (11 if axis == 0 else 16), str(absi(i)) + (suffix if i else ""), 11)
	_rose(point(Vector2(-120000, 38000) if open else Vector2(-9600, -1700)))
	occupied.clear()
	if pin.is_finite():
		occupied.append(Rect2(point(pin) - Vector2(70, 70), Vector2(140, 140)))
	for title in NAMES if metres < 60.0 else []:
		var p: Vector2 = point(NAMES[title])
		var width := face.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		if pin.is_finite() and absf(p.y - point(pin).y) < 78 and absf(p.x - point(pin).x) < 74 + width / 2:
			p.x = point(pin).x + (74 + width / 2) * (1 if p.x > point(pin).x else -1)
		occupied.append(Rect2(p - Vector2(width / 2, 9), Vector2(width, 18)))
		_label(p, title, 17, INK, face)
	if not open:
		draw_circle(dp, 7, RED, false, 2, true)
		for v in [Vector2.RIGHT, Vector2.UP]:
			draw_line(dp - 11 * v, dp + 11 * v, RED, 1.5, true)
		_label(dp + Vector2(-127 if pin == Vector2.ZERO else -70, 0), "D.P." if nav.ground else "D.P.  0800", 15, RED)
	_airfield()
	if metres < 60.0:
		_beacons()
	for r in lines():
		_bearing(r)
	if ghost.has("row"):
		_star_line(ghost.row, RED, 1.6, 7.0)
	elif ghost:
		_ray(point(ghost.at), -Nav.toward(ghost.toward), ghost.both, RED, 1.6, 7.0)
	for r in placed():
		occupied.append(Rect2(point(r.b) - Vector2(9, 9), Vector2(18, 18)))
	for r in placed():
		var a := point(r.a)
		if r.kind == "leg":
			_leg(a, point(r.b), r.gs, RED if r.id == selected else LEAD, r.course)
			continue
		if r.kind == "fix":
			draw_circle(a, 7, LEAD, false, 2, true)
			draw_circle(a, 1.8, LEAD)
		else:
			draw_polyline(PackedVector2Array([a + Vector2(0,-8), a + Vector2(8,6), a + Vector2(-8,6), a + Vector2(0,-8)]), LEAD, 2, true)
		var offset := Vector2(-62 if r.kind == "fix" else 62, 0)
		_note([a + offset, a - offset, a + offset + Vector2(0,20), a + offset - Vector2(0,20)],
			r.kind.to_upper() + " " + Nav.clock(r.at), 13, LEAD)
	if pin.is_finite() and tip.is_finite():
		_plotter(point(pin), point(tip))
	draw_rect(Rect2(Vector2.ZERO, size), INK, false, 3)


## Latitude and longitude every half degree, or closer in every ten minutes.
func _graticule() -> void:
	var every := 30 if metres > 90.0 else 10 if metres > 25.0 else 5
	var corner: Vector2 = Almanac.place(ground(Vector2(0, size.y)))
	var far: Vector2 = Almanac.place(ground(Vector2(size.x, 0)))
	for axis in 2:
		for n in range(ceili(corner[axis] * 60.0 / every), floori(far[axis] * 60.0 / every) + 1):
			var minutes := n * every
			var at: Vector2 = point(Almanac.ground(Vector2(minutes / 60.0, corner.y) if axis == 0 else Vector2(corner.x, minutes / 60.0)))
			var text := "%d°%02d'%s" % [absi(minutes) / 60, absi(minutes) % 60, ("N" if axis == 0 else "W")]
			if axis == 0:
				draw_line(Vector2(0, at.y), Vector2(size.x, at.y), GRID, 1.0)
				_label(Vector2(size.x - 27, at.y - 8), text, 12)
			else:
				draw_line(Vector2(at.x, 0), Vector2(at.x, size.y), GRID, 1.0)
				_label(Vector2(at.x + 29, 11), text, 12)


## The usual symbol for a radio beacon, rings of dots round a point, with a box for its call.
func _beacons() -> void:
	for name in Beacons.LIST:
		var b: Dictionary = Beacons.LIST[name]
		var c := point(b.at)
		draw_circle(c, 2.5, GREEN)
		for ring in [7, 12]:
			for i in ring * 2:
				draw_circle(c + Vector2.from_angle(i * PI / ring) * ring, 0.9, GREEN)
		var text := "%s %d" % [b.call, b.kc]
		var w := type.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 8
		var side := -1 if b.at.x > 0 else 1
		var box := Rect2(c + Vector2(18 if side > 0 else -18 - w, -8), Vector2(w, 16))
		draw_rect(box, Color(0.95, 0.92, 0.80, 0.8))
		draw_rect(box, GREEN, false, 1.0)
		_label(box.get_center(), text, 13, GREEN)
		occupied.append(box)
		occupied.append(Rect2(c - Vector2(12, 12), Vector2(24, 24)))


## A line on the paper from a station outwards, to the edge of the sheet. both: and the other way.
func _ray(from: Vector2, way: Vector2, both: bool, col: Color, wide: float, dash := 0.0) -> void:
	var far := from.distance_to(size / 2) + size.length()
	var start := from - way * far if both else from
	if dash > 0.0:
		draw_dashed_line(start, from + way * far, col, wide, dash)
	else:
		draw_line(start, from + way * far, col, wide, true)


## Once there is a fix as late as this line, it has done its work, and it's drawn faintly.
func spent(r: Dictionary) -> bool:
	return nav.rows.any(func(f): return f.kind == "fix" and f.at >= r.to)


## A star's line, square to the way it bears, with the usual arrowheads towards the star at its ends. The cross
## is where the navigator worked it from.
func _star_line(r: Dictionary, col: Color, wide: float, dash := 0.0) -> void:
	var line: Array = Nav.line(r)
	var c := point(line[0])
	var half: float = 78000.0 / metres
	var to := -Vector2(line[1]).orthogonal() if Vector2(line[1]).orthogonal().dot(Nav.toward(Nav.worked(r).y)) < 0 else Vector2(line[1]).orthogonal()
	if dash > 0.0:
		draw_dashed_line(c - line[1] * half, c + line[1] * half, col, wide, dash)
	else:
		draw_line(c - line[1] * half, c + line[1] * half, col, wide, true)
	for side in [-1, 1]:
		var end: Vector2 = c + line[1] * half * side
		draw_line(end, end + to * 9, col, wide, true)
		draw_line(end + to * 9, end + to * 5 + line[1] * 3.5, col, wide, true)
		draw_line(end + to * 9, end + to * 5 - line[1] * 3.5, col, wide, true)
	var from := point(r.a + r.shift)
	if from.distance_to(c) < 4000.0:
		draw_dashed_line(from, c, Color(col, 0.55), 1.0, 4.0)
	for v in [Vector2(4, 0), Vector2(0, 4)]:
		draw_line(from - v, from + v, col, 1.3, true)


func _bearing(r: Dictionary) -> void:
	var line: Array = Nav.line(r)
	var from := point(line[0])
	var way: Vector2 = line[1]
	var done := spent(r)
	var col := RED if r.id == picked else Color(GREEN, 0.38 if done else 1.0)
	var star: bool = r.kind == "sight"
	if star:
		_star_line(r, col, 1.3 if done else 1.9)
	else:
		if r.to != r.at:
			_ray(point(r.a), way, r.both, Color(GREEN, 0.3), 1.0, 5.0)
		_ray(from, way, r.both, col, 1.3 if done else 1.9)
	if done:
		return
	var side := way.orthogonal() * 10
	var places := []
	for reach in [130, 200, 270, 90, 340, 420, 500]:
		for ends in ([1, -1] if star or r.both else [1]):
			places.append(from + way * reach * ends + side)
			places.append(from + way * reach * ends - side)
	_along(places, way, (Nav.star_name(r.star) + " " if star else "") + Nav.clock(r.at) + ("" if r.to == r.at else " to " + Nav.clock(r.to)), 12, col)


## A note written along a line, the right way up, in the first place where nothing is in its way.
func _along(places: Array, way: Vector2, text: String, px: int, col: Color) -> void:
	var run := way if way.x >= 0 else -way
	var wide := type.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var bounds := Rect2(Vector2.ZERO, size).grow(-3)
	for p: Vector2 in places:
		var boxes := range(-4, 5).map(func(i): return Rect2(p + run * wide * i / 9.0 - Vector2(8, 7), Vector2(16, 14)))
		if boxes.all(func(box): return bounds.encloses(box) and not occupied.any(func(r): return r.intersects(box))):
			occupied.append_array(boxes)
			draw_set_transform(p, run.angle())
			_label(Vector2.ZERO, text, px, col)
			draw_set_transform(Vector2.ZERO)
			return


## The usual symbol for an airfield, a ring with its runway drawn through it.
func _airfield() -> void:
	var c := point(Field.CENTRE)
	var way := Vector2(Field.ahead())
	draw_circle(c, 8, INK, false, 1.6, true)
	draw_line(c - way * 13, c + way * 13, INK, 2.4, true)
	if metres < 60.0:
		_label(c + Vector2(4, 22), "A/F 310°", 11, INK)
	else:
		_label(c + Vector2(44, 0), "Sable", 17, INK, face)


## How long each tick along a leg stands for: half a minute, or longer where those would run together.
func tick_seconds(speed: int) -> int:
	for s in [30, 60, 300]:
		if speed * Nav.MILE / 3600.0 * s / metres >= (12.0 if open else 7.0):
			return s
	return 600


func _leg(a: Vector2, b: Vector2, speed: int, col: Color, course: int) -> void:
	var d := a.direction_to(b)
	var side := d.orthogonal()
	draw_line(a, b, col, 2.0, true)
	draw_circle(b, 4, col, false, 1.7, true)
	var mid := (a + b) / 2
	for signum in [-1, 1]:
		draw_line(mid, mid - d * 11 + side * signum * 5, col, 2, true)
	# Ticks at the ground speed the navigator worked out, not actual travel.
	var step := speed * Nav.MILE / 3600.0 * tick_seconds(speed) / metres
	for i in range(1, ceili(a.distance_to(b) / step)):
		var p := a + d * (step * i)
		draw_line(p - side * 3, p + side * (8 if i % 2 == 0 else 3), col, 1.6, true)
	if a.distance_to(b) > 52:
		var off := side * (28 if absf(d.y) > 0.7 else 20)
		var near_end := a.lerp(b, 0.68)
		var near_start := a.lerp(b, 0.32)
		_note([near_end + off, near_end - off, mid + off, mid - off, near_start + off, near_start - off], "%03d°" % course, 15, col)


## Transparent north-up protractor and a pair of dividers. The player sets BOTH ends.
func _plotter(a: Vector2, b: Vector2) -> void:
	var d := a.direction_to(b)
	var middle := (a + b) * 0.5
	var brass := Color("b79a58")
	var dark := Color("39332b")
	var r := 70.0
	draw_circle(a, r, Color(0.99, 0.93, 0.70, 0.25))
	draw_arc(a, r, 0, TAU, 120, INK, 1.4, true)
	for i in range(0, 360, 5):
		var v := Vector2.UP.rotated(deg_to_rad(i))
		draw_line(a + v * r, a + v * (r - (10 if i % 15 == 0 else 5)), INK, 1.0, true)
		if i % 30 == 0:
			_label(a + v * 48, str(i), 11)
	for v in [Vector2.RIGHT, Vector2.UP]:
		draw_line(a - v * 38, a + v * 38, INK, 1, true)
	if a.distance_to(b) < 2:
		return
	if swing:
		_ray(a, d, false, RED, 1.8, 6.0)
		return
	draw_dashed_line(a, b, RED, 1.8, 6.0)
	draw_line(a, a + d * r, RED, 2, true)
	if dividers:
		var joint := middle - d.orthogonal() * 85
		for foot in [a, b]:
			draw_line(foot, joint, dark, 2, true)
			draw_line(foot.lerp(joint, 0.13), joint, dark, 7, true)
			draw_line(foot.lerp(joint, 0.13), joint, brass, 4, true)
		draw_circle(joint, 9, dark)
		draw_circle(joint, 6, brass)
		draw_line(joint - Vector2(4,1), joint + Vector2(4,1), dark, 2)
	else:
		_leg(a, b, maxi(20, Nav.allow(Nav.bearing(b - a), mph, nav.wind).y), RED, Nav.bearing(b - a))
	draw_circle(b, 4, RED, false, 1.5, true)
