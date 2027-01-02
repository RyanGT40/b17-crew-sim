extends Control
## Local controls and paper selection. The receiver and log belong to the plane.
const Nav = preload("res://scripts/navigation.gd")
const Radio = preload("res://scripts/radio.gd")
const Receiver = preload("res://scripts/radio_face.gd")
const Wood = preload("res://models/textures/ply.jpg")
const BOARD := Vector2(1280, 720)
const FACE := Vector2(22, 22)
const KNOBS := Receiver.KNOBS
const LOG := Rect2(781, 332, 459, 204)
const SAVE := Rect2(44, 584, 172, 44)
const SEND := Rect2(782, 557, 456, 42)
const KEY := Rect2(592, 568, 132, 78)
const PAPER := Color("eee2bf")
const INK := Color("24352e")
const RED := Color("913f2e")
const BRASS := Color("c9a659")
const RULE := Color("aba687")
var g
var r
var selected := 0
var page := 0
var crank := INF
var sending := false   # this player has the key down
var _hands := {}       # and with what
var hover := ""
var face := Receiver.new()
var print_view: SubViewport
var sheet: Control


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	r = g.radio
	r.changed.connect(_changed)
	get_viewport().size_changed.connect(_fit)
	_fit()
	if DisplayServer.get_name() != "headless":
		_make_print()
	hide()


func _changed(op: String) -> void:
	if op == "reset" or (op == "log" and g.mode != "radio"):
		selected = 0 if r.rows.is_empty() else r.rows.back().id
		page = maxi(0, r.rows.size() - 4)
	elif op == "log" and selected <= r.rows.back().id:
		# L selected a slip before the host replied. Honour a later click,
		# but never substitute another message for one that fell off the log.
		if r.row(selected).is_empty():
			selected = 0
		else:
			_select(0)
	if op == "reset":
		crank = INF
		visible = g.started and g.mode == "radio"
	if op == "reset" or op == "power" and not r.power:   # the key is up already, whoever is still leaning on it
		_hands.clear()
		sending = false
	if print_view and op not in ["copy", "clear", "relay", "pilot", "navigator"]:
		sheet.queue_redraw()
		print_view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _fit() -> void:
	var vs := get_viewport_rect().size
	scale = Vector2.ONE * minf(vs.x / BOARD.x, vs.y / BOARD.y)
	position = (vs - BOARD * scale) / 2
	crank = INF


func open() -> void:
	crank = INF
	hover = ""
	show()


## The two UV islands are the dial and the paper pad on the radio table.
func _make_print() -> void:
	print_view = SubViewport.new()
	print_view.size = Vector2i(1024, 416)
	print_view.disable_3d = true
	print_view.gui_disable_input = true
	add_child(print_view)
	sheet = Control.new()
	print_view.add_child(sheet)
	sheet.draw.connect(_print_sheet)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/cabin.gdshader")
	mat.set_shader_parameter("sheet", print_view.get_texture())
	g.bomber.find_child("Radio_faces", true, false).material_override = mat
	print_view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _print_sheet() -> void:
	face.paint(sheet, r)
	sheet.draw_rect(Rect2(716, 0, 308, 416), PAPER)
	sheet.draw_string(face.lettering, Vector2(745, 38), "RADIO LOG", HORIZONTAL_ALIGNMENT_CENTER, 250, 24, INK)
	for i in 7:
		var y := 70 + 50 * i
		sheet.draw_line(Vector2(735, y - 18), Vector2(1005, y - 18), RULE)
		var index := maxi(0, r.rows.size() - 7) + i
		if index < r.rows.size():
			var row: Dictionary = r.rows[index]
			sheet.draw_string(face.type, Vector2(735, y), "%s   %d KC" % [Nav.clock(row.at), row.kc], HORIZONTAL_ALIGNMENT_LEFT, 270, 16, RED)
			sheet.draw_string(face.type, Vector2(735, y + 21), row.text, HORIZONTAL_ALIGNMENT_LEFT, 270, 11, INK)


## The transmitting key. by: which hand is on it, as Space, the mouse, the gamepad and the list of actions
## can each hold it. It comes up when the last of them lets go, or all at once if nobody is named.
func send(on: bool, by := "") -> void:
	if on:
		if not visible or holds(by):
			return
		if not r.can_call():
			g.msg("No station is listening on this flight")
			return
		if not r.power:
			g.msg("Switch the set on first  {power}")
			return
		_hands[by] = true
	elif by == "":
		_hands.clear()
	else:
		_hands.erase(by)
	if sending == _hands.is_empty():
		sending = not sending
		g.net.request_radio("key", int(sending))


func holds(by: String) -> bool:
	return _hands.has(by)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and sending:
		send(false)


func _select(step: int) -> void:
	if r.rows.is_empty():
		return
	var i := clampi(r.rows.find(r.row(selected)) + step, 0, r.rows.size() - 1)
	selected = r.rows[i].id
	page = clampi(page, i - 3, i)


func mouse(ev: InputEventMouse) -> void:
	var p := get_global_transform_with_canvas().affine_inverse() * ev.position
	hover = ""
	for id in KNOBS:
		if p.distance_to(FACE + KNOBS[id]) <= (79 if id == "tune" else 38):
			hover = id
			break
	if ev is InputEventMouseMotion:
		if is_finite(crank):
			var delta := roundi((p.x - crank) * 5)
			if delta:
				g.net.request_radio("tune", clampi(delta, -500, 500))
				crank = p.x
		return
	if not ev.pressed:
		if ev.button_index == MOUSE_BUTTON_LEFT:
			crank = INF
			send(false, "mouse")
		return
	var wheel: bool = ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]
	var step := -1 if ev.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_RIGHT] else 1
	if LOG.has_point(p):
		var index := page + int((p.y - LOG.position.y) / 51)
		if wheel:
			_select(-step)
		elif index < r.rows.size():
			selected = r.rows[index].id
	elif hover == "tune" and ev.button_index == MOUSE_BUTTON_LEFT:
		crank = p.x
	elif hover in ["power", "osc", "light"]:
		if not wheel:
			g.net.request_radio(hover)
	elif hover != "":
		g.net.request_radio(hover, step)
	elif ev.button_index == MOUSE_BUTTON_LEFT:
		if SAVE.has_point(p): key(KEY_L)
		if SEND.has_point(p): key(KEY_C)
		if KEY.has_point(p): send(true, "mouse")


func key(k: Key) -> void:
	match k:
		KEY_ESCAPE: crank = INF
		KEY_V:
			crank = INF
			send(false)
			visible = not visible
		KEY_UP, KEY_DOWN: _select(-1 if k == KEY_UP else 1)
		KEY_P: g.net.request_radio("power")
		KEY_B: g.net.request_radio("band", 1)
		KEY_O: g.net.request_radio("osc")
		KEY_D: g.net.request_radio("light")
		KEY_LEFT, KEY_RIGHT: g.net.request_radio("tune", -25 if k == KEY_LEFT else 25)
		KEY_COMMA, KEY_PERIOD: g.net.request_radio("tune", -1 if k == KEY_COMMA else 1)
		KEY_MINUS, KEY_EQUAL: g.net.request_radio("volume", -1 if k == KEY_MINUS else 1)
		KEY_L:
			if r.copy_id and not r.logged():
				# C can follow L before the log entry comes back from the host.
				selected = r.copy_id
				g.net.request_radio("log", selected)
		KEY_C: g.net.request_radio("relay", selected)


func _text(x: int, y: int, text: String, px := 17, col := INK, typed := false) -> void:
	g.glyphs.draw(self, face.type if typed else face.lettering, Vector2(x, y), text, px, col)


func _button(rect: Rect2, label: String, enabled: bool) -> void:
	draw_rect(rect, INK if enabled else Color("817f69"))
	draw_rect(rect.grow(-4), PAPER, false, 1)
	g.glyphs.draw(self, face.lettering, rect.position + Vector2(rect.size.x / 2, 28), label, 18, PAPER, true)


func _draw() -> void:
	var vs := get_viewport_rect().size / scale
	draw_rect(Rect2(-vs, vs * 2), Color("151b18"))
	draw_texture_rect(Wood, Rect2(Vector2.ZERO, BOARD), false, Color("ae926b"))
	for rect in [Rect2(FACE, Vector2(716, 416)), Rect2(22, 455, 716, 200), Rect2(760, 22, 498, 242), Rect2(760, 278, 498, 377)]:
		draw_rect(Rect2(rect.position + Vector2(4, 6), rect.size), Color(0, 0, 0, 0.4))
		draw_rect(rect, PAPER)
	draw_set_transform(FACE)
	face.paint(self, r, hover)
	draw_set_transform(Vector2.ZERO)
	_text(782, 59, "MERCER STRAIT   /   CW WATCH", 20)
	_text(1125, 60, Nav.clock(g.nav_time()), 22, RED, true)
	_text(782, 92, "CALL SIGN                     KC               LISTEN EACH MINUTE", 15, RED)
	var card: Array = r.nets.filter(func(n): return n.get("card", true))
	for i: int in card.size():
		var net: Dictionary = card[i]
		var y := 127 + 34 * i
		draw_line(Vector2(782, y - 23), Vector2(1236, y - 23), RULE)
		_text(782, y, net.name, 20, INK, true)
		_text(942, y, str(net.kc), 20, INK, true)
		_text(1042, y, "hold the key" if net.has("answers") else ":%02d" % net.start if net.period == 60 else "every 10 sec", 20, INK, true)
	_text(44, 492, "INCOMING   /   ASSISTED COPY", 19, RED)
	if r.copy:
		_text(472, 492, "%s   %d KC" % [Nav.clock(r.copy_at), r.copy_kc], 19, RED, true)
	_text(44, 550, r.copy if r.copy else ("Listening…" if r.power else "Receiver off"), 26, INK, true)
	draw_line(Vector2(44, 558), Vector2(716, 558), RULE)
	_button(SAVE, "{log}  LOG COPY", r.copy != "" and not r.logged())
	_text(238, 599, "…  missed traffic      ?  doubtful letter", 17)
	_text(238, 625, "Log before leaving or lose the loose copy.", 17)
	_draw_key()
	_log()
	draw_rect(Rect2(0, 672, 1280, 48), INK)
	_text(22, 703, _hint(), 17, PAPER)
	_text(1040, 703, "{cabin} Cabin  ·  {leave} Leave", 17, PAPER)


## A brass lever on a black base. It dips when it is pressed, whoever is pressing it.
func _draw_key() -> void:
	var on: bool = r.key_at >= 0
	var at := KEY.position
	draw_rect(Rect2(at + Vector2(3, 4), KEY.size), Color(0, 0, 0, 0.35))
	draw_rect(KEY, Color("1c211f") if r.can_call() else Color("6f6d5c"))
	draw_rect(KEY.grow(-3), BRASS, false, 1.0)
	var dip := 6.0 if on else 0.0
	for x in [26.0, 48.0]:
		draw_rect(Rect2(at + Vector2(x, 20), Vector2(5, 22)), Color("8f7a45"))
	draw_line(at + Vector2(16, 28), at + Vector2(108, 25 + dip), BRASS, 6.0, true)
	draw_circle(at + Vector2(106, 19 + dip), 14, Color("0c0e0d"), true, -1, true)
	draw_circle(at + Vector2(103, 16 + dip), 5, Color("3c423f"), true, -1, true)
	var seconds: int = (g.air_tick() - r.key_at) / 60
	g.glyphs.draw(self, face.lettering, at + Vector2(66, 67), "SENDING  0:%02d" % mini(seconds, 59) if on else "{key} KEY", 16, Color("ffb069") if on else PAPER, true)


func _log() -> void:
	_text(782, 313, "RADIO LOG", 21)
	_text(945, 313, "Click a line, or use {line_up}{line_down}", 16)
	for i in 4:
		var y := 332 + i * 51
		draw_line(Vector2(782, y), Vector2(1237, y), RULE)
		if page + i >= r.rows.size():
			continue
		var row: Dictionary = r.rows[page + i]
		if selected == row.id:
			draw_rect(Rect2(781, y + 1, 459, 50), Color("dfc78e"))
		_text(790, y + 20, "%s   %d KC" % [Nav.clock(row.at), row.kc], 16, RED, true)
		if row.id == r.relay.get("id", 0):
			_text(1162, y + 20, "PASSED", 15, RED)
		_text(790, y + 43, row.text, 18, INK, true)
	_button(SEND, "{pass}  PASS SELECTED LINE TO CREW", selected != 0)
	if r.call_id:
		_text(782, 633, "Pilot: %s         Navigator: %s" % ["Roger" if r.heard & Radio.PILOT else "waiting", "Roger" if r.heard & Radio.NAVIGATOR else "waiting"], 18)
	else:
		_text(782, 633, "This goes over the interphone. The key reaches the ground." if r.can_call() else "Interphone only. Nothing sent over the air.", 17)


func _hint() -> String:
	if g.msg_t > 0:
		return g.msg_text
	if not r.power:
		if g.sticks.on_pad:
			return "{power} Power on    ·    Point at a knob with {pointer}: {click} turns it on, {knob_back} turns it back"
		return "{power} Power on    ·    {band} Change band    ·    {osc} CW oscillator    ·    {lamp} Dial lamp    ·    {quieter}{louder} Volume"
	if not r.osc:
		return "Switch on the CW oscillator to hear Morse.  {osc}"
	if not r.volume:
		return "Raise the volume to hear the set.  {louder}"
	if r.key_at >= 0:
		return "Hold it down for ten seconds, let go, and listen for the answer."
	var tuned: int = r.channel()
	if tuned >= 0 and r.nets[tuned].has("answers"):
		if r.hearer() < 0:
			return "%s listens on %d kc, and you're on %d. It won't hear you from there.  {fine_down}{fine_up} 1 kc" % [r.nets[tuned].name, r.nets[tuned].kc, r.kc]
		if not r.copy.begins_with(r.nets[tuned].name.get_slice(" ", 0)):
			return "{key} Hold the key down for ten seconds. %s takes a bearing on you and answers." % r.nets[tuned].name
	if r.exercise and r.call_id and (g.nav_time() < Radio.ATTACK or g.combat.alive_count() > 0):
		return "Watch high astern. {leave} to stand, take a step aft, then {take} at the radio hatch."
	if r.exercise and r.band != 2:
		return "{band} Select band 3 (3500–6000 kc). Listen for Red Crown at :20 past each minute."
	if g.sticks.on_pad:
		return "{tune_down}{tune_up} 25 kc   ·   {fine_down}{fine_up} 1 kc   ·   {band} Band   ·   {pointer} points at a knob, {click} and {knob_back} turn it"
	return "{band} Band   ·   Drag tuning or use {tune_down}{tune_up} for 25 kc   ·   Wheel or {fine_down}{fine_up} for 1 kc   ·   Left / right click to turn a knob"
