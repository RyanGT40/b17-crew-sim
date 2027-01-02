extends Control
## The navigator's star card: a chart of the sky for where he thinks he is and what his watch says, with the
## nose at the top, and what the almanac and tables give for one star. Laid over the chart, as the radio
## compass is. It is worked from his own reckoning, so it is out by as much as that is, which is no more
## than the width of a star's name.
const Nav = preload("res://scripts/navigation.gd")
const Almanac = preload("res://scripts/almanac.gd")
const MIDDLE := Vector2(262, 268)
const ROUND := 236.0
const SKETCH := 88.0                     # the radius of the picture of the eyepiece
const GO := Rect2(524, 474, 234, 40)
const FAINTEST := 4.0                    # on the plan, which has to be read at a glance
const SHEET := Color("e9e2c6")
const INK := Color("22304a")
const RED := Color("913c2a")

var g
var hover := -1
var _worked := -1                         # the second it was last drawn for
static var _near := {}                    # what the eyepiece will show round one star


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	hide()


static func _reckoned(game) -> Vector2:
	return game.nav.reckon(game.nav_time(), game.compass(), roundi(game.bomber.speed / 0.44704))


## The height and true bearing of something in the sky, on the plan: the zenith in the middle, the horizon
## round the edge, and the nose at the top.
func place(sight: Vector2) -> Vector2:
	return MIDDLE + Nav.toward(sight.y - g.compass()) * ROUND * (90.0 - sight.x) / 90.0


## What can be picked, and where it is drawn. The planets aren't on the plan, as they never are on a star
## chart. They have a line of their own in the almanac.
func _choices() -> Dictionary:
	var out := {}
	var at := _reckoned(g)
	var all: Array = Almanac.names()
	for i in all.size():
		var s: Vector2 = Almanac.sight(all[i], at, g.almanac_time())
		if Almanac.PLANETS.has(all[i]):
			if s.x > 0.0:
				out[i] = Rect2(524 + 119 * Almanac.PLANETS.keys().find(all[i]), 438, 115, 27)
		elif s.x >= Almanac.LOWEST:
			out[i] = Rect2(place(s) - Vector2(11, 11), Vector2(22, 22))
	return out


func refresh() -> void:
	if visible and g.nav_time() != _worked:
		queue_redraw()


func mouse(event: InputEventMouse, p: Vector2) -> void:
	var was := hover
	hover = -1
	var nearest := 15.0
	var all := _choices()
	for i in all:
		var box: Rect2 = all[i]
		if box.size.x > 30.0:
			if box.has_point(p):
				hover = i
		elif p.distance_to(box.get_center()) < nearest:
			nearest = p.distance_to(box.get_center())
			hover = i
	if hover != was:
		queue_redraw()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if hover >= 0:
			pick(hover)
		elif GO.has_point(p) and g.sextant.star >= 0:
			g._set_dome(true)


## Choose a star to shoot. With a sight in hand from the log, say which star that was, and put it down.
func pick(star: int) -> void:
	g.sextant.star = star
	var row: Dictionary = g.nav.find_row(g.desk.chart.picked)
	if row.get("kind") == "sight":
		g.desk.chart.picked = 0
		if row.star != star:
			g.net.request_nav("name", Vector2.ZERO, Vector2.ZERO, row.id, star)
		g.msg("Your %s sight is down as %s" % [Nav.clock(row.at), Nav.star_name(star).capitalize()], 3.0)
	queue_redraw()


func hint() -> String:
	var row: Dictionary = g.nav.find_row(g.desk.chart.picked)
	if row.get("kind") == "sight":
		return "Click the star that your %s sight was really of." % Nav.clock(row.at)
	if g.sextant.star < 0:
		return "Choose a star. Three, well apart round the card, cross best."
	return "Learn what lies round it, then go up and look.  {dome}"


# --- drawing -------------------------------------------------------------------------------

func _text(at: Vector2, text: String, px: int, col := INK, font: Font = null, mid := false) -> void:
	g.glyphs.draw(self, font if font else g.desk.chart.type, at, text, px, col, mid)


func _draw() -> void:
	if not visible:
		return
	_worked = g.nav_time()
	var at := _reckoned(g)
	var t: float = g.almanac_time()
	draw_rect(Rect2(Vector2.ZERO, size), SHEET)
	draw_rect(Rect2(Vector2.ZERO, size).grow(-4), Color("827654"), false, 1.0)
	draw_circle(MIDDLE, ROUND, Color("f4efdc"))
	for h in [0, 30, 60]:
		draw_arc(MIDDLE, ROUND * (90 - h) / 90.0, 0, TAU, 96, Color(INK, 0.55 if h == 0 else 0.22), 1.6 if h == 0 else 1.0, true)
	_text(MIDDLE + Vector2(4, -ROUND / 3 * 2 + 13), "30°", 11, Color(INK, 0.6))
	_text(MIDDLE + Vector2(4, -ROUND / 3 + 13), "60°", 11, Color(INK, 0.6))
	for d in range(0, 360, 10):
		var way := Nav.toward(d - g.compass())
		draw_line(MIDDLE + way * ROUND, MIDDLE + way * (ROUND + (7 if d % 30 == 0 else 4)), INK, 1.0, true)
		if d % 30 == 0:
			_text(MIDDLE + way * (ROUND + 17) + Vector2(0, 4), ["N", "030", "060", "E", "120", "150", "S", "210", "240", "W", "300", "330"][d / 30], 12, INK, null, true)
	var sky := Almanac.frame(at, t)
	for s in Almanac.catalogue():
		if s[2] > FAINTEST:
			break      # they are in order of brightness
		var d := sky * Almanac.way(s[0], s[1])
		if d.y > 0.02:
			draw_circle(place(Almanac.seen(d)), clampf(3.4 - 0.72 * s[2], 0.7, 4.0), INK, true, -1, true)
	draw_rect(Rect2(MIDDLE + Vector2(-16, -ROUND + 3), Vector2(32, 27)), Color("f4efdc"))      # over any star there
	draw_colored_polygon(PackedVector2Array([MIDDLE + Vector2(0, -ROUND + 2), MIDDLE + Vector2(-6, -ROUND + 14), MIDDLE + Vector2(6, -ROUND + 14)]), RED)
	_text(MIDDLE + Vector2(0, -ROUND + 27), "NOSE", 11, RED, null, true)
	var all := _choices()
	var taken: Array[Rect2] = []
	for i in all:
		var box: Rect2 = all[i]
		var name: String = Nav.star_name(i)
		var col := RED if i == g.sextant.star else INK
		if box.size.x > 30.0:
			draw_rect(box, Color(col, 0.16 if i == hover else 0.07))
			draw_rect(box, Color(col, 0.6), false, 1.0)
			_text(box.get_center() + Vector2(0, 5), name.capitalize(), 14, col, null, true)
			continue
		var c := box.get_center()
		if i == g.sextant.star or i == hover:
			draw_arc(c, 9, 0, TAU, 32, col, 1.6, true)
		_name(c, name.capitalize(), col, taken)
	_panel()


## A star's name beside it, on whichever side is clear of the others.
func _name(c: Vector2, text: String, col: Color, taken: Array[Rect2]) -> void:
	var wide: float = g.desk.chart.type.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	for off in [Vector2(9, 4), Vector2(-9 - wide, 4), Vector2(-wide / 2, -9), Vector2(-wide / 2, 18)]:
		var box := Rect2(c + off - Vector2(0, 10), Vector2(wide, 12))
		if not taken.any(func(r): return r.intersects(box)) or off.y == 18:
			taken.append(box)
			draw_string(g.desk.chart.type, c + off, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
			return


func _panel() -> void:
	_text(Vector2(524, 30), "STAR CARD", 20, INK, g.desk.serif)
	_text(Vector2(524, 50), "13 April 1944   %s G.C.T." % Nav.clock(g.nav_time()).left(5), 12)
	var star: int = g.sextant.star
	if star >= 0:
		_star(self, g, Rect2(516, 62, 248, 346), 1.0)
	else:
		_text(Vector2(641, 200), "No star chosen", 16, INK, null, true)
	_text(Vector2(524, 431), "Planets. Not on the chart.", 12)
	draw_rect(GO, INK if star >= 0 else Color("817e6e"))
	_text(GO.get_center() + Vector2(0, 5), "{dome} Up to the astrodome", 15, Color("f6ebcb"), null, true)


## The same particulars on a slip of paper that he takes up with him.
static func slip(on: Control, game, r: Rect2, k: float) -> void:
	on.draw_rect(Rect2(r.position + Vector2(3, 4) * k, r.size), Color(0, 0, 0, 0.45))
	on.draw_rect(r, SHEET.darkened(0.42))      # by the light there is up there
	_star(on, game, r, k * 0.88, 0.42)


## One star: its name, its height and bearings, and what stands round it in the eyepiece.
static func _star(on: Control, game, r: Rect2, k: float, dark := 0.0) -> void:
	var mid := r.get_center().x
	var s: Vector2 = game.sextant.tabled()
	var name: String = Nav.star_name(game.sextant.star)
	var type: Font = game.desk.chart.type
	game.glyphs.draw(on, game.desk.serif, Vector2(mid, r.position.y + 28 * k), name, roundi(22 * k), RED, true)
	var lines := ["Height      %s" % Almanac.angle(roundi(maxf(0.0, s.x) * 60.0)), "True        %03d°" % posmod(roundi(s.y), 360), "From nose   %03d°" % posmod(roundi(s.y - game.compass()), 360)]
	for i in 3:
		on.draw_string(type, Vector2(mid - 84 * k, r.position.y + (54 + 20 * i) * k), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(15 * k), INK)
	var c := Vector2(mid, r.position.y + 204 * k)
	var wide := SKETCH * k
	on.draw_circle(c, wide, Color("f4efdc").darkened(dark))
	on.draw_arc(c, wide, 0, TAU, 72, INK, 1.5 * k, true)
	on.draw_arc(c, game.sextant.BUBBLE / game.sextant.FIELD * wide, 0, TAU, 32, Color(RED, 0.75), 1.2 * k, true)
	for other in _round(game, name):
		on.draw_circle(c + other[0] * wide, clampf(3.6 - 0.62 * other[1], 0.6, 4.6) * k, INK, true, -1, true)
	on.draw_string(type, Vector2(mid - 84 * k, c.y + wide + 20 * k), "In the eyepiece, upright", HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(12 * k), INK)


## Everything within the sextant's field of a star, as [where, magnitude], with up at the top. Worked
## again every half minute, as the sky turns.
static func _round(game, name: String) -> Array:
	var now: int = game.nav_time() / 30
	if _near.get("name") == name and _near.get("now") == now:
		return _near.found
	var sky := Almanac.frame(_reckoned(game), game.almanac_time())
	var way := sky * Almanac.toward(name)
	var up := (Vector3.UP - way * way.y).normalized()
	var side := way.cross(up)
	var half := sin(deg_to_rad(game.sextant.FIELD / 2.0))
	var found := []
	for s in Almanac.catalogue() + ([[Almanac.PLANETS[name].x, Almanac.PLANETS[name].y, -1.5, 0.8]] if Almanac.PLANETS.has(name) else []):
		var d := sky * Almanac.way(s[0], s[1])
		var at := Vector2(d.dot(side), -d.dot(up)) / half
		if d.dot(way) > 0.9 and at.length() < 0.97:
			found.append([at, s[2]])
	_near = {"name": name, "now": now, "found": found}
	return found
