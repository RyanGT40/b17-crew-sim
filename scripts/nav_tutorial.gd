extends Control
## Solo instruction. This layer can read the notebook and point at the paper, but
## it never has a position fix of its own and cannot write on the crew's behalf.
const Nav = preload("res://scripts/navigation.gd")
const BRASS := Color("efbf6a")
const CREAM := Color("fff4d7")
const MUTED := Color("b6cac5")
const HEIGHT := 116.0
const GATE := Vector2(0, -8400)
const HOOK := Vector2(1700, -13300)
const AIM_RADIUS := 450.0   # room to pick a different point on the island
const RATE := 6   # six normal ticks per physics frame, only while looking out
const SIGHTING := 60   # seconds after departure

enum Step { BOARD, OUTWARD, CALL_OUT, LOOK, SIGHT, DR, FIX, TURN, CALL_TURN, HANDOFF, READBACK, DONE }
const TITLES := ["TAKE YOUR STATION", "FIRST LEG", "COURSE CALL", "LANDFALL",
	"MARK THE WATCH", "DEAD RECKONING", "VISUAL FIX", "PLAN THE TURN",
	"TIMED TURN", "BACK TO THE FLIGHT DECK", "PILOT’S REPLY", "LESSON COMPLETE"]

var g
var first := {}
var marked := 0   # revision of the observation at the window
var estimate := {}
var fix := {}
var turn := {}


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	hide()
	g.nav.changed.connect(_changed)


## Follow accepted log entries, not key presses. Rubbing out a line also undoes
## the part of the exercise that depended on it.
func _changed(op: String) -> void:
	if not visible:
		return
	if op == "reset":
		marked = 0
	if op == "hack" and g.nav_window and g.nav.hack == SIGHTING and not marked:
		marked = g.nav.revision
	first = {}
	estimate = {}
	fix = {}
	turn = {}
	for r in g.nav.rows:
		if _leg(r, Vector2.ZERO, GATE, 0):
			first = r
	if first.is_empty() or not marked:
		return
	# Check the arithmetic on the student's line, never against the aircraft.
	var tick: Vector2 = first.a + first.a.direction_to(first.b) * first.mph * Nav.MILE * SIGHTING / 3600.0
	for r in g.nav.rows:
		if _leg(r, first.b, HOOK, first.eta):
			turn = r
		if r.id <= marked or r.at != SIGHTING:
			continue
		if r.kind == "dr" and r.b.distance_to(tick) <= AIM_RADIUS:
			estimate = r
		if r.kind == "fix":
			fix = r


func _leg(row: Dictionary, start: Vector2, target: Vector2, at: int) -> bool:
	return row.kind == "leg" and row.a == start and row.b.distance_to(target) <= AIM_RADIUS \
		and row.at == at and row.mph == 235


func destination() -> int:
	if not turn.is_empty() and not estimate.is_empty() and not fix.is_empty():
		if g.nav.order == turn.id and g.nav.call_id > maxi(estimate.id, fix.id):
			return 0
	return g.NAV


func step() -> Step:
	if destination() == 0:
		if g.mode != "pilot":
			return Step.HANDOFF
		return Step.DONE if g.nav.roger else Step.READBACK
	if g.mode != "nav":
		return Step.BOARD
	if first.is_empty():
		return Step.OUTWARD
	if g.nav_time() < SIGHTING:
		return Step.LOOK if g.nav.order == first.id else Step.CALL_OUT
	if not marked:
		return Step.SIGHT
	if estimate.is_empty():
		return Step.DR
	if fix.is_empty():
		return Step.FIX
	return Step.TURN if turn.is_empty() else Step.CALL_TURN


func flying() -> bool:
	return g.nav_window and step() == Step.LOOK


func _walk_to(station: int) -> Array:
	var desk: bool = station == g.NAV
	var place := "navigator’s table" if desk else "pilot’s seat"
	if g.near == station:
		return ["Stop and press {take} to take the " + place + ".", "The table is on the port side (left), just short of the bombardier." if desk else "Your course call is waiting on the flight deck."]
	var forward: bool = g.crew.position.z > g.STATIONS[station].z
	var toward: float = cos(g.crew.yaw) * (1 if forward else -1)
	var direction := "towards the nose" if forward else "aft towards the tail"
	if absf(toward) < 0.75:
		return ["Turn " + direction + (" with {look}." if g.sticks.on_pad else " with the arrow keys."), "Stay in the aisle. You’ll duck automatically under the pilots."]
	var move := "W to walk" if toward > 0 else "S to back up"
	if g.sticks.on_pad:
		move = "{move} forward to walk" if toward > 0 else "{move} back to walk"
	return ["Hold " + move + " " + direction + ".", "Follow the centre aisle to the " + place + ". You duck automatically. " + ("{look} turns you." if g.sticks.on_pad else "Left and right arrows turn you.")]


func _call(row: Dictionary) -> Array:
	var d = g.desk
	if d.chart.selected != row.id or not d.fresh.is_empty():
		var line: int = g.nav.rows.find(row) - d._first()
		if line >= 0 and line < d._count():
			_outline(Rect2(d.LOG.position + Vector2(0, line * 27), Vector2(d.LOG.size.x, 27)))
		return ["Press {pencil}, then click the %03d° leg in the log." % row.course, "{call} sends the selected leg. The arrows above the log show older and newer lines."]
	_outline(d.KEYS[KEY_C])
	if row == turn:
		return ["Press {call} to call the turn: at %s, steer %03d° true." % [Nav.clock(row.at), row.course],
			"The turn time is Gate’s ETA. Expect Fish Hook at %s. This call replaces the first one." % Nav.clock(row.eta)]
	return ["Press {call} to call %03d° true to the pilot." % row.course,
		"At %d mph, %.2f miles puts you over Gate Island at %s. That’s your estimated time of arrival (ETA)." % [row.mph, row.a.distance_to(row.b) / Nav.MILE, Nav.clock(row.eta)]]


func _plot(outward: bool) -> Array:
	var d = g.desk
	var chart = d.chart
	var start: Vector2 = Vector2.ZERO if outward else first.b
	var target := GATE if outward else HOOK
	if d.tool not in [KEY_P, KEY_D]:
		if outward:
			_outline(d._tab(0))
			return ["Press {pencil} for the pencil.", "The paper is north up. Each square is one statute mile. Start at the departure point, D.P."]
		_outline(d._tab(1))
		var gap: float = estimate.b.distance_to(fix.b) / Nav.MILE
		return ["Press {dividers} for dividers to measure the next leg.",
			"Your triangle and circle are %.2f miles apart. Check the coast again with {window} if you’re unsure of the fix." % gap]
	if chart.mph != 235:
		_outline(d.KEYS[KEY_MINUS] if chart.mph > 235 else d.KEYS[KEY_EQUAL])
		return ["Use − or + to set planned speed to 235 mph.", "In still air the reading on the right-hand dial is a good starting point for the log."]
	if d.base != Nav.AUTO:
		_outline(d.KEYS[KEY_T])
		return ["Click Leg Start {base} until it reads Join points.", "The first leg starts at departure. Each joined leg starts when you expect to reach the last point."]
	if chart.pin.is_finite() and chart.pin != start:
		var point := "the D.P. cross, not the lettering" if outward else "the end of your first leg on Gate Island"
		return ["Use {cancel} to cancel that stroke.", "Start at " + point + "."]
	if d.locked:
		if chart.tip.distance_to(target) > AIM_RADIUS:
			var aim := "the middle of Gate Island" if outward else "the bend in Fish Hook"
			return ["Use {cancel} to try that measurement again.", "Aim for " + aim + ". The dividers haven’t left a mark."]
		return ["Read the course and distance, then press {ink} to ink the leg.",
			"The figures below the chart give degrees true, miles and flying time in minutes and seconds."]
	var pin: bool = chart.pin.is_finite()
	if not _ring(target if pin else start):
		return ["Press {home} to bring the exercise back into view.", "That centres the chart without erasing your work."]
	if not outward:
		if pin:
			return ["Click the bend in Fish Hook, northeast of Gate.", "The bearing is measured clockwise from true north. A course just east of north is a small positive angle."]
		return ["Click the end of your first leg on Gate Island.",
			"Join the two legs so the next one starts at %s. A loose start will give the pilot the wrong turn time." % Nav.clock(first.eta)]
	if pin:
		return ["Click the middle of Gate Island, due north of D.P.", "Read the course, miles and flying time below the chart. {cancel} cancels a stroke."]
	if not g.nav.rows.is_empty():
		return ["Try again from D.P. to Gate Island at 235 mph.", "To remove a mistake, pick up the eraser {eraser} and click its log line. Then press {pencil} to draw again."]
	return ["With the pencil, click the departure point marked D.P.", "North is up. Each square is one mile. The chart shows the coast, not your aircraft."]


func _observe(stage: Step) -> Array:
	var d = g.desk
	if stage == Step.LOOK:
		if g.nav_window:
			return ["Watch the islands slide past the left cheek gun.", "Flying at %d× speed until 08:01:00. Look for the curve of Curlew and its small neighbours. {window} pauses the run." % RATE]
		return ["Press {window} to look out of the port window.", "No reply is normal with an empty pilot’s seat. We’re heading north. Watch for Curlew on the left."]
	if stage == Step.SIGHT:
		if not g.nav_window:
			return ["Press {window} to look at the island chain again.", "Mark the time at the window before you start drawing."]
		return ["Find the curved strip of land, then press {mark_time}.", "Look around with {look} and lean in with {zoom}. {mark_time} saves time, heading and speed, not position."]
	if g.nav_window:
		return ["Press {window} to return to the chart.", "Watch marked %s. Heading %03d° true, %d mph. Match the curve and the small islands to your chart." % [Nav.clock(g.nav.hack), g.nav.readings.x, g.nav.readings.y]]
	if stage == Step.DR:
		_outline(d._tab(d.TOOLS.keys().find(KEY_R)))
		if g.nav.rows.back().kind == "dr":
			return ["Check the triangle. Count two ticks from D.P., not grid squares.", "Each tick is 30 seconds. Pick up the eraser {eraser} and click the wrong log line, then press {dr} to place the triangle again."]
		return ["Press {dr} and click the second tick up your course from D.P.", "At 235 mph you cover 3.92 miles in one minute. Each tick is 30 seconds. The triangle marks your estimate."]
	if d.tool != KEY_F:
		_outline(d._tab(d.TOOLS.keys().find(KEY_F)))
		return ["Press {fix} to make a visual fix.", "The triangle used time and speed. Now compare the outline of Curlew to port with the chart. {window} lets you look again."]
	if d.base != Nav.WATCH:
		_outline(d.KEYS[KEY_T])
		return ["Click Obs Time {base} to use the watch mark for your fix.", "On a live flight you might spend a minute plotting. Use the time you saw land, not the time you finish drawing."]
	return ["Click where you think the bomber was at the sighting.", "Place the circle over your estimate of the aircraft, not on Curlew. {window} lets you check the view again."]


func _prompt(stage: Step) -> Array:
	if g.mode == "walk":
		return _walk_to(destination())
	if stage == Step.BOARD:
		return ["{leave} leaves the pilot’s seat.", "You’ll plot two legs and check your position by the coast. The watch will wait for you."]
	if g.nav_window and stage < Step.LOOK:
		return ["Press {window} to return to the chart.", "Use the table to plan the route before looking for land."]
	if stage == Step.OUTWARD:
		return _plot(true)
	if stage == Step.CALL_OUT:
		return _call(first)
	if stage == Step.HANDOFF:
		return ["{leave} leaves the table. Walk back and take the pilot’s seat.", "In a crew, wait for the pilot’s reply. Here you’ll walk back and answer your own call."]
	if stage == Step.READBACK:
		return ["Read the navigator’s call and press {answer} to acknowledge it.", "Check the turn time, heading and ETA. Saying ‘Roger’ lets the navigator know you heard the call."]
	if stage == Step.DONE:
		return ["Roger. The pilot still has to fly the turn.", "{end} goes back to the menu. Try Navigation practice with a crewmate to fly the route in real time."]
	if stage <= Step.FIX or g.nav_window:
		return _observe(stage)
	if stage == Step.TURN:
		return _plot(false)
	return _call(turn)


## Screen-space cues follow the same transform as mouse picking, even after zooming.
func _ring(point: Vector2) -> bool:
	var chart = g.desk.chart
	if not Rect2(Vector2.ZERO, chart.size).has_point(chart.point(point)):
		return false
	var c: Vector2 = chart.to_screen(point)
	for i in 4:
		var angle := PI / 2 * i
		draw_arc(c, 18, angle - 0.52, angle + 0.52, 10, Color("792c17"), 5, true)
		draw_arc(c, 18, angle - 0.52, angle + 0.52, 10, BRASS, 2.5, true)
	return true


func _outline(local: Rect2) -> void:
	var r: Rect2 = g.desk.get_global_transform_with_canvas() * local
	draw_rect(r.grow(3), Color("792c17"), false, 5)
	draw_rect(r.grow(3), BRASS, false, 2)


func _draw() -> void:
	var stage := step()
	var lines := _prompt(stage)
	var y := size.y - HEIGHT
	draw_rect(Rect2(0, y, size.x, HEIGHT), Color("162b2c"))
	draw_line(Vector2(0, y), Vector2(size.x, y), BRASS, 3)
	var heading := "MERCER STRAIT    /    %02d   %s" % [stage + 1, TITLES[stage]]
	draw_string(g.desk.chart.type, Vector2(24, y + 26), heading, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, BRASS)
	var rate := "%d× flight" % RATE if flying() else "Flight held"
	var status := "%s   ·   %s   ·   {end} Menu" % [Nav.clock(g.nav_time()), rate]
	g.glyphs.draw(self, g.hud._font, Vector2(size.x - 24 - g.glyphs.width(g.hud._font, status, 16), y + 26), status, 16, MUTED)
	_line(lines[0], y + 63, g.hud._bold, 24, CREAM)
	_line(lines[1], y + 94, g.hud._font, 18, MUTED)


func _line(text: String, y: float, font: Font, px: int, color: Color) -> void:
	while px > 12 and g.glyphs.width(font, text, px) > size.x - 48:
		px -= 1
	g.glyphs.draw(self, font, Vector2(24, y), text, px, color)
