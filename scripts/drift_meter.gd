extends Control
## The drift meter: a periscope down through the floor, across the nose from the chart table. Its
## gyro keeps it looking straight down. The navigator turns a grid of lines until the foam on the
## sea runs along them, and the scale gives the angle between the nose and the way over the ground.
## It shows what is under the aircraft and works nothing out: lined up wrong, it reads wrong.
const Nav = preload("res://scripts/navigation.gd")
const AT := Vector3(0.68, -2.05, -8.80)   # under the tube that props.py stands on the floor, clear of the skin
const FIELD := 24.0       # degrees of sea across the eyepiece, and a third of that magnified
const GIMBAL := 20.0      # the gyro can't hold it upright past this much bank or pitch
const EYE := 0.39         # the eyepiece's radius, as a share of the screen's height
const TURN := 0.05        # degrees of grid for each pixel of the mouse
const AMBER := Color("ffc46b")
const PALE := Color(1, 1, 1, 0.82)

var g
var grid := 0.0           # degrees from the nose, right positive


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	hide()


func refresh() -> void:
	visible = g.started and not g.dead and g.mode == "nav" and g.nav_drift
	if visible:
		queue_redraw()


func turn(by: float) -> void:
	grid = clampf(grid + by * TURN * (0.35 if g.zoom else 1.0), -Nav.MOST_DRIFT, Nav.MOST_DRIFT)


## Which way the lines run on the screen, where the nose is up.
func line() -> Vector2:
	return Vector2.UP.rotated(deg_to_rad(grid))


func take() -> void:
	if g.nav.rows.size() >= Nav.MAX_ROWS:
		g.msg("Log full. Use the eraser to free a line.")
		return
	g.net.request_nav("drift", Vector2.ZERO, Vector2.ZERO, roundi(grid))
	g.msg("Logged at %s · drift %s" % [Nav.clock(g.nav_time()), Nav.drift_text(roundi(grid))], 2.5)


func camera(bt: Transform3D) -> void:
	var nose := Vector3(-bt.basis.z.x, 0, -bt.basis.z.z).normalized()
	var axis := Vector3.DOWN
	var tilt := rad_to_deg(Vector3.UP.angle_to(bt.basis.y))
	if tilt > GIMBAL:
		axis = axis.slerp(-bt.basis.y, 1.0 - GIMBAL / tilt)
	g.cam.global_transform = Transform3D(Basis.looking_at(axis, nose), bt * AT)
	g.cam.fov = 2.0 * rad_to_deg(atan(tan(deg_to_rad(FIELD / 2) / (3.0 if g.zoom else 1.0)) * 0.5 / EYE))


func _say(at: Vector2, text: String, px: int, col := PALE) -> void:
	g.glyphs.draw(self, g.hud._font, at, text, px, col, true)


func _draw() -> void:
	var c := size / 2
	var r := size.y * EYE
	var k := size.y / 720.0
	for i in range(-4, 5):
		var off := line().orthogonal() * (i * r * 0.22)
		var half := line() * sqrt(maxf(0.0, r * r - off.length_squared()))
		draw_line(c + off - half, c + off + half, AMBER if i else Color("ffe3b0"), 1.3 * k, true)
	# One very wide ring blacks out everything outside the eyepiece.
	draw_arc(c, r + size.length() / 2, 0, TAU, 128, Color(0.02, 0.02, 0.025), size.length())
	draw_arc(c, r, 0, TAU, 128, Color(0.35, 0.34, 0.31), 3.0 * k, true)
	for d in range(-Nav.MOST_DRIFT, Nav.MOST_DRIFT + 1):
		var way := Vector2.UP.rotated(deg_to_rad(d))
		var long := 15.0 if d % 10 == 0 else 10.0 if d % 5 == 0 else 6.0
		draw_line(c + way * (r + 5 * k), c + way * (r + (5 + long) * k), PALE, 1.4 * k, true)
		if d % 10 == 0:
			_say(c + way * (r + 33 * k) + Vector2(0, 5 * k), str(absi(d)), roundi(15 * k))
	for side in [-1, 1]:
		_say(c + Vector2.UP.rotated(side * deg_to_rad(51)) * (r + 46 * k), "RIGHT" if side > 0 else "LEFT", roundi(14 * k))
	var tip := c + line() * (r + 3 * k)
	draw_colored_polygon(PackedVector2Array([tip, tip + (-line() * 17 + line().orthogonal() * 7) * k, tip + (-line() * 17 - line().orthogonal() * 7) * k]), AMBER)

	var left := c.x - r - 150 * k
	_say(Vector2(left, c.y - 62 * k), "DRIFT METER", roundi(15 * k))
	_say(Vector2(left, c.y - 22 * k), Nav.drift_text(roundi(grid)), roundi(27 * k), AMBER)
	_say(Vector2(left, c.y + 12 * k), "%03d°   %d mph" % [g.compass(), roundi(g.bomber.speed / 0.44704)], roundi(16 * k))
	_say(Vector2(left, c.y + 38 * k), Nav.clock(g.nav_time()), roundi(16 * k))
	var note: String = g.radio.notice(g.Radio.NAVIGATOR)
	var text: String = note if note != "" else g.msg_text if g.msg_t > 0 else "Turn the grid until the foam runs along the lines"
	_say(Vector2(c.x, size.y - 42 * k), text, roundi(17 * k), AMBER if note != "" or g.msg_t > 0 else PALE)
	_say(Vector2(c.x, size.y - 15 * k), g.hints_text(), roundi(15 * k))
