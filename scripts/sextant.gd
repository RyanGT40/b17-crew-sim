extends Control
## Up in the astrodome over the navigator's table: his own eyes, the bubble sextant and the astrocompass.
##
## The sextant is the A-10A (docs/navigator.md). He looks level into it, and a knob turns a prism until the
## star sits in the middle of a lit bubble. The bubble shows which way is up as it feels aboard, and the
## autopilot hunts, so the star floats up and down by half a degree and a single look says little. While
## the trigger is on, a pencil marks a disc once a second, and the middle mark is the answer.
## It reads what its knob was set to, whatever star that was, and never where the star really is.
const Nav = preload("res://scripts/navigation.gd")
const Almanac = preload("res://scripts/almanac.gd")
const Card = preload("res://scripts/star_card.gd")
const AT := Vector3(0, 0.70, -9.33)       # his eye, under the middle of the dome that airframe.py builds
const FIELD := 12.5                       # degrees of sky across the eyepiece, and half that through the telescope
const EYE := 0.37                         # the eyepiece's radius, as a share of the screen's height
const BUBBLE := 0.8                       # degrees across the bubble, half as wide again as the sun
const TURN := {"eye": 0.126, "sextant": 0.012, "astro": 0.03}   # degrees for each pixel of the mouse
const FEWEST := 10                        # marks that make a sight
const AMBER := Color("ffc46b")
const PALE := Color(1, 1, 1, 0.82)
const GLOW := Color("ffd98c")

var g
var tool := "eye"         # eye | sextant | astro
var star := -1            # the one he is after, by its number in the almanac. -1: none picked
var yaw := 0.0            # the way he faces, degrees clockwise from the nose
var height := 35.0        # degrees above the horizon, or as the sextant's counter is set
var marks := []           # the counter at each second of the run, in minutes of arc
var running := false
var _begun := 0
var _seen := -1


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	hide()


func refresh() -> void:
	visible = g.started and not g.dead and g.mode == "nav" and g.nav_dome
	if visible:
		queue_redraw()


## Where the almanac and his reckoning put the star he is after: its height, and its true bearing.
func tabled() -> Vector2:
	return Almanac.sight(Nav.star_name(star), g.nav.reckon(g.nav_time(), g.compass(), roundi(g.bomber.speed / 0.44704)), g.almanac_time())


## At the start of a flight: nothing in his hands, and no star in mind.
func reset() -> void:
	tool = "eye"
	star = -1
	running = false
	marks.clear()


## Turn to the star he picked at the table, or look up ahead.
func open() -> void:
	tool = "eye"
	running = false
	marks.clear()
	yaw = 0.0
	height = 35.0
	if star >= 0:
		var t := tabled()
		yaw = wrapf(t.y - g.compass(), -180, 180)
		height = clampf(t.x, 0.0, 85.0)


func close() -> void:
	if running:
		_stop()
	tool = "eye"


func raise() -> void:
	marks.clear()
	tool = "sextant"


func key(k: Key) -> void:
	match k:
		KEY_F:
			if tool == "sextant":
				close()
			else:
				raise()
		KEY_C when running: pass
		KEY_C when star < 0 and tool != "astro": g.msg("Pick a star on the card first  {star_card}")
		KEY_C: tool = "eye" if tool == "astro" else "astro"
		KEY_SPACE: trigger()
		KEY_BRACKETLEFT, KEY_BRACKETRIGHT:
			if tool == "astro":
				g.net.request_nav("variation", Vector2.ZERO, Vector2.ZERO, 1 if k == KEY_BRACKETRIGHT else -1)


## The trigger starts the pencil, and stops it. Or with nothing in his hands, he takes the sextant up.
func trigger() -> void:
	if tool == "eye":
		raise()
	elif tool == "sextant" and running:
		_stop()
	elif tool == "sextant":
		if g.nav.rows.size() >= Nav.MAX_ROWS:
			g.msg("Log full. Use the eraser to free a line.")
			return
		marks.clear()
		running = true
		_begun = g.nav_time()
		_seen = _begun
		_mark()


func _mark() -> void:
	marks.append(roundi(height * 60.0))


func tick() -> void:
	var now: int = g.nav_time()
	if running and now > _seen:
		_seen = now
		_mark()


func _stop() -> void:
	running = false
	if marks.size() < FEWEST:
		g.msg("Too short. Keep the star in the bubble for half a minute or more.")
		marks.clear()
		return
	var when := (_begun + _seen) / 2
	g.net.request_nav("sight", Vector2(star, Nav.middle(marks)), Vector2.ZERO, when)
	g.desk.base = Nav.WATCH   # a fix made from it is for that time
	g.msg("Logged %s, %s at %s" % [Nav.star_name(star).capitalize() if star >= 0 else "a star", Almanac.angle(Nav.middle(marks)), Nav.clock(when)], 4.0)


func turn(by: Vector2) -> void:
	by *= TURN[tool] * (0.4 if g.zoom else 1.0)
	yaw = wrapf(yaw + by.x, -180.0, 180.0)
	height = clampf(height - by.y, -10.0 if tool == "eye" else 0.0, 89.0)


## The aircraft is up and down to his eyes, and to the astrocompass, which stands on the dome's rim. The
## sextant goes by the bubble.
func camera(bt: Transform3D) -> void:
	var up: Vector3 = -g.bomber.plumb if tool == "sextant" else bt.basis.y
	if tool == "astro":
		height = tabled().x
	var nose := -bt.basis.z
	var ahead := (nose - up * nose.dot(up)).normalized()
	var a := deg_to_rad(yaw)
	var h := deg_to_rad(height)
	var face := ahead * cos(a) + ahead.cross(up) * sin(a)
	var top := up * cos(h) - face * sin(h)
	var back := -(face * cos(h) + up * sin(h))
	g.cam.global_transform = Transform3D(Basis(top.cross(back), top, back), bt * AT)
	g.cam.fov = 74.0 if not g.zoom else 32.0
	if tool == "sextant":
		g.cam.fov = 2.0 * rad_to_deg(atan(tan(deg_to_rad(FIELD / 2.0 / (2.0 if g.zoom else 1.0))) * 0.5 / EYE))
	elif tool == "astro":
		g.cam.fov = 14.0 if g.zoom else 28.0


## What the astrocompass says the heading is, with its sights on the star: the star's true bearing, less
## how far round from the nose it stands.
func true_heading() -> int:
	return posmod(roundi(tabled().y - yaw), 360)


# --- what he sees --------------------------------------------------------------------------

func _say(at: Vector2, text: String, px: int, col := PALE, mid := true) -> void:
	g.glyphs.draw(self, g.hud._font, at, text, px, col, mid)


func _draw() -> void:
	var k := size.y / 720.0
	match tool:
		"sextant": _eyepiece(k)
		"astro": _sights(k)
		_:
			draw_arc(size / 2, 13 * k, 0, TAU, 40, Color(1, 1, 1, 0.30), 1.5 * k, true)
			var off := posmod(roundi(yaw / 5.0) * 5, 360)
			_say(Vector2(size.x / 2, 40 * k), "%03d° from the nose    %d° up" % [off, roundi(height / 5.0) * 5], roundi(17 * k))
	if star >= 0:
		Card.slip(self, g, Rect2(18 * k, size.y - 342 * k, 214 * k, 282 * k), k)
	var note: String = g.radio.notice(g.Radio.NAVIGATOR)
	var text: String = note if note != "" else g.msg_text if g.msg_t > 0 else _advice()
	_say(Vector2(size.x / 2, size.y - 42 * k), text, roundi(17 * k), AMBER if note != "" or g.msg_t > 0 else PALE)
	_say(Vector2(size.x / 2, size.y - 15 * k), g.hints_text(), roundi(15 * k))


func _advice() -> String:
	match tool:
		"sextant":
			if running:
				return "Keep the star in the bubble. It swings, so a minute or two is better."
			return "Bring the star into the bubble, then start the pencil"
		"astro":
			return "Turn it until %s stands between the lines, then read the scale" % Nav.star_name(star).capitalize()
	return "Find %s, and take up the sextant" % Nav.star_name(star).capitalize() if star >= 0 else "Pick a star on the card first  {star_card}"


func _eyepiece(k: float) -> void:
	var c := size / 2
	var r := size.y * EYE
	var wide := FIELD / (2.0 if g.zoom else 1.0)
	var bubble := BUBBLE / wide * r
	draw_arc(c, bubble, 0, TAU, 64, Color(GLOW, 0.16), 6.0 * k, true)
	draw_arc(c, bubble, 0, TAU, 64, Color(GLOW, 0.85), 1.6 * k, true)
	# One very wide ring blacks out everything outside the eyepiece.
	draw_arc(c, r + size.length() / 2, 0, TAU, 128, Color(0.02, 0.02, 0.025), size.length())
	draw_arc(c, r, 0, TAU, 128, Color(0.35, 0.34, 0.31), 3.0 * k, true)
	# The counter on the side of the case, and the disc its pencil marks.
	var right := c.x + r + 160 * k
	_say(Vector2(right, c.y - 214 * k), "HEIGHT", roundi(14 * k))
	var window := Rect2(right - 76 * k, c.y - 202 * k, 152 * k, 42 * k)
	draw_rect(window, Color("0c0d0c"))
	draw_rect(window, Color(0.45, 0.43, 0.37), false, 2.0 * k)
	_say(Vector2(right, c.y - 171 * k), Almanac.angle(roundi(height * 60.0)), roundi(27 * k), GLOW)
	_disc(Vector2(right, c.y - 40 * k), 92 * k, k)
	var run := marks.size()
	_say(Vector2(right, c.y + 86 * k), "%d mark%s" % [run, "" if run == 1 else "s"] if run else "no marks", roundi(16 * k), AMBER if running else PALE)
	_say(Vector2(right, c.y + 112 * k), Nav.clock(g.nav_time()), roundi(16 * k))


## The recording disc turns with the knob, so the pencil's marks spread as the star swings. Drawn here
## so that two degrees of the counter take up most of the way round.
func _disc(c: Vector2, r: float, k: float) -> void:
	draw_circle(c, r, Color("d9d3c0"))
	draw_circle(c, r, Color(0.3, 0.29, 0.25), false, 2.0 * k, true)
	draw_circle(c, 0.16 * r, Color("3a3934"))
	var from := height * 60.0
	var at := func(m: float) -> Vector2: return Vector2.UP.rotated(clampf((m - from) / 60.0, -1.0, 1.0) * 2.6)
	for i in marks.size():
		var way: Vector2 = at.call(float(marks[i]))
		draw_line(c + way * r * 0.56, c + way * r * 0.90, Color(0.13, 0.16, 0.24, 0.42), 1.4 * k, true)
	if marks.size() >= FEWEST:
		var way: Vector2 = at.call(float(Nav.middle(marks)))
		draw_line(c + way * r * 0.30, c + way * r * 0.97, Color("a03524"), 2.2 * k, true)
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r * 0.93), c + Vector2(-6 * k, -r - 9 * k), c + Vector2(6 * k, -r - 9 * k)]), AMBER)


## The astrocompass: luminous lines at the two ends of its sight, and the scale under it.
func _sights(k: float) -> void:
	var c := size / 2
	var a := size.y * 0.5 / tan(deg_to_rad(g.cam.fov / 2)) * tan(deg_to_rad(0.7))      # 1.4 degrees between them
	for side in [-1, 1]:
		draw_line(c + Vector2(side * a, -150 * k), c + Vector2(side * a, 130 * k), Color(0.62, 0.95, 0.66, 0.75), 2.0 * k, true)
	draw_line(c + Vector2(-a - 22 * k, 130 * k), c + Vector2(a + 22 * k, 130 * k), Color(0.62, 0.95, 0.66, 0.45), 2.0 * k, true)
	var plate := Rect2(c.x - 250 * k, c.y + 166 * k, 500 * k, 62 * k)
	draw_rect(plate, Color(0.05, 0.05, 0.05, 0.86))
	draw_rect(plate, Color(0.45, 0.43, 0.37), false, 2.0 * k)
	var here := tabled().y - yaw
	for d in range(floori(here) - 20, ceili(here) + 21):
		var x := c.x + (d - here) * 12.0 * k
		if absf(x - c.x) < 244 * k:
			draw_line(Vector2(x, plate.position.y), Vector2(x, plate.position.y + (18 if d % 10 == 0 else 13 if d % 5 == 0 else 8) * k), PALE, 1.3 * k, true)
			if d % 10 == 0 and absf(x - c.x) < 232 * k:
				_say(Vector2(x, plate.position.y + 35 * k), "%03d" % posmod(d, 360), roundi(15 * k))
	draw_line(Vector2(c.x, plate.position.y - 7 * k), Vector2(c.x, plate.position.y + 22 * k), AMBER, 2.4 * k, true)
	_say(Vector2(c.x, plate.end.y - 7 * k), "TRUE HEADING  %03d°" % true_heading(), roundi(16 * k), AMBER)
	_say(Vector2(c.x, plate.end.y + 24 * k), "Compass %03d°, set for a variation of %s    {variation_west}{variation_east}" % [g.compass(), Nav.variation_text(g.nav.variation)], roundi(16 * k))
