## Keys, the mouse and joysticks: what each does at the seat the player is in. main.gd hands
## every input event here, and once a frame lets the gamepad move the pointer. Names of
## actions are in seats.gd, and sticks.gd reads the devices.
const Cockpit = preload("res://scripts/cockpit.gd")
const Radio = preload("res://scripts/radio.gd")
const Sticks = preload("res://scripts/sticks.gd")
const Seats = preload("res://scripts/seats.gd")
const RadioCompass = preload("res://scripts/radio_compass.gd")

var g
const POINTER := 77      # the device number on clicks made with the gamepad
const POINTED := ["title", "lost", "chart", "compass", "radio"]   # seats worked with a pointer
var pointer := Vector2.INF
var _pad_zoom := false
var real_mouse := true     # the checks turn it off, so a hand on the desk can't disturb them
var _warped := 0           # when the gamepad last moved the pointer
var _nudge := 0.0          # how far the mouse itself has just been moved
var _clicked := {}         # the gamepad controls that are holding a mouse button down
var _wheel_t := 0.0
var _pull := 0.0
var _quit_t := 0.0


static func held(key: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(key) else 0.0


func local_pilot_input() -> Vector4:
	if g.tour != "":
		return g.tours.input
	var keys := held(KEY_R) - held(KEY_F)
	if keys != 0.0 or g.cockpit.grabbing:
		g.sticks.lever = -1.0
	var power: float = g.cockpit.input(g.bomber.throttle) if g.cockpit.grabbing else keys if keys != 0.0 else g.sticks.power(g.bomber.throttle)
	# A key is all or nothing, which is too much for a flare. A tap gives a third of the
	# elevator's travel; holding the key brings in the rest.
	var pull := held(KEY_S) - held(KEY_W)
	_pull = 0.0 if pull == 0.0 else pull * minf(1.0, maxf(0.33, absf(_pull) + 0.02) if pull * _pull >= 0.0 else 0.33)
	return Vector4(clampf(_pull + g.sticks.value("pitch"), -1, 1), clampf(held(KEY_Q) - held(KEY_E) - g.sticks.value("yaw"), -1, 1),
		clampf(held(KEY_A) - held(KEY_D) - g.sticks.value("roll"), -1, 1), power)


## Left and right toe brakes. Rudder held at the same time eases off the outside wheel.
func local_brakes() -> Vector2:
	if g.tour != "":
		return Vector2.ZERO
	var press := maxf(held(KEY_SPACE) * 0.7, clampf(g.sticks.value("brake"), 0.0, 1.0))
	var yaw := clampf(held(KEY_Q) - held(KEY_E) - g.sticks.value("yaw"), -1.0, 1.0)
	return press * Vector2(1.0 - maxf(0.0, -yaw), 1.0 - maxf(0.0, yaw))


func cockpit_pick(p: Vector2) -> String:
	if g.mode != "pilot" or g.view != "cockpit" or not g.started or g.dead or g._force_chase:
		return ""
	return g.cockpit.pick(g.cam, g.bomber.parts, p)


func unhandled(event: InputEvent) -> void:
	if g.orders.visible and event is InputEventMouseButton and event.pressed:
		g.orders.hide()
		return
	if g.mode == "radio" and event is InputEventKey and event.physical_keycode == KEY_SPACE and not event.echo:
		g.radio_desk.send(event.pressed, "space")
		return
	if g.mode == "radio" and event is InputEventMouse:
		if g.started and not g.dead and g.radio_desk.visible:
			g.radio_desk.mouse(event)
		return
	if g.mode == "nav" and g.nav_dome and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and g.started and not g.dead:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED      # Esc had let go of it
			elif seat() != "astro":
				g.sextant.trigger()
		return
	if g.mode == "nav" and not g.nav_window and not g.nav_drift and not g.nav_dome and event is InputEventMouse:
		if g.started and not g.dead:
			g.desk.mouse(event)
		return
	if event is InputEventMouseMotion:
		if g.cockpit.grabbing:
			g.cockpit.drag(event.relative.y, g.get_viewport().get_visible_rect().size.y)
		elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or g.dragging:
			look(event.relative)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if not g.started or g.dead:
			return
		if g.optics and mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
					g.norden.acquire(g)
				else:
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			g.chase_d = clampf(g.chase_d - 3, 22, 130)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			g.chase_d = clampf(g.chase_d + 3, 22, 130)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			g.zoom = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				var action = cockpit_pick(mb.position)
				if action == "throttle":
					g.cockpit.target = g.bomber.throttle
					g.cockpit.grabbing = true
					return
				if action != "":
					g.net.request_control(action)
					return
				g.dragging = true
				if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and g.mode == "gun":
					g.firing = true
				if g.mode != "pilot" and not g.dead:
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			else:
				g.cockpit.grabbing = false
				g.dragging = false
				g.firing = false
	elif event is InputEventKey and event.pressed:
		var held_down := {"radio": [KEY_LEFT, KEY_RIGHT, KEY_COMMA, KEY_PERIOD], "compass": [KEY_UP, KEY_DOWN, KEY_COMMA, KEY_PERIOD]}
		var repeat: bool = event.physical_keycode in held_down.get(seat(), [])
		if not event.echo or repeat:
			key(event.physical_keycode)


## Where the player is, as seats.gd names it.
func seat() -> String:
	if not g.started:
		return "title"
	if g.dead:
		return "lost"
	match g.mode:
		"pilot": return "ground" if g.bomber.down else "air"
		"nav":
			if g.nav_dome:
				return {"eye": "dome"}.get(g.sextant.tool, g.sextant.tool)
			return "window" if g.nav_window else "drift" if g.nav_drift else "compass" if g.desk.box.visible else "chart"
		"radio": return "radio" if g.radio_desk.visible else "cabin"
		"gun": return "sight" if g.optics else "nose" if g.STATIONS[g.cur].get("bomb", false) else "gun"
	return "walk"


## Joysticks are read here, before any menu can take them for something else.
func input(event: InputEvent) -> void:
	# The system reports a pointer we moved ourselves a little late, so don't take that for the mouse.
	if event is InputEventMouseMotion and event.device != POINTER and real_mouse and Time.get_ticks_msec() - _warped > 250:
		pointer = Vector2.INF
		_nudge += event.relative.length()
		if _nudge > 40.0:   # in use, and not just knocked
			g.sticks.on_pad = false
	if event is InputEventKey and event.pressed or event is InputEventMouseButton and event.pressed and event.device != POINTER:
		g.sticks.on_pad = false
		if g.guide.mode == "picture":
			g.guide.close()
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		g.get_viewport().set_input_as_handled()
		_joypad(event)


## Whatever is in front has the buttons, and the seat behind it never hears of them. What was already
## being held down when it came up can still be let go.
func _joypad(event: InputEvent) -> void:
	var assigning: bool = g.sticks.learning != ""
	var at := seat()
	var covered: bool = g.guide.mode != "" or g.orders.visible or g.controls.visible and at == "title"
	var act: String = g.sticks.event(event, "" if covered else at)
	_let_go(g.sticks.released)
	var control: String = g.sticks.pressed
	if assigning:
		return
	if g.guide.mode != "":
		if control != "":
			g.guide.press(control)
	elif g.orders.visible:
		if control != "":
			g.orders.hide()
	elif at == "radio" and control == "rs":   # a key to be held, not a switch
		g.radio_desk.send(true, "rs")
	elif at in POINTED and (control == "a" or control == "x" and at == "radio"):
		_clicked[control] = true
		_click(MOUSE_BUTTON_LEFT if control == "a" else MOUSE_BUTTON_RIGHT, true)
	elif act == "answer" and g.radio.notice(Radio.PILOT) != "":   # one button for both: whichever call is waiting
		perform("answer_radio")
	elif act != "":
		perform(act)


func _let_go(control: String) -> void:
	if control == "rs":
		g.radio_desk.send(false, "rs")
	elif _clicked.erase(control):
		_click(MOUSE_BUTTON_LEFT if control == "a" else MOUSE_BUTTON_RIGHT, false)


## The system lets go of everything on a gamepad that is unplugged, but by then it doesn't know it for one.
func on_joystick(device: int, there: bool) -> void:
	if not there:
		for control in g.sticks.unplug(device):
			_let_go(control)
		if device == g.sticks.pad:
			g.radio_desk.send(false, "list")   # only a gamepad can choose it again
	g.devices.text = g.sticks.connected()


## The list of flights is a window of its own, so it gets the gamepad instead of _input() while it's open.
## It moves along with the D-pad by itself, but knows no button to choose with or to leave by.
func in_list(event: InputEvent) -> void:
	if not (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	g.sticks.event(event, "")
	_let_go(g.sticks.released)
	var list: PopupMenu = g.picker.get_popup()
	if g.sticks.pressed == "a" and list.get_focused_item() >= 0:
		g.choose(g.picker.get_item_metadata(list.get_focused_item()))
	if g.sticks.pressed in ["a", "b", "menu"]:
		list.hide()


## What a gamepad button, or a line in the list of actions, asks for. Names are in seats.gd.
func perform(name: String) -> void:
	match name:
		"menu": g.guide.open("list")
		"picture": g.guide.open("picture")
		"lean": g.zoom = not g.zoom
		"key": g.radio_desk.send(not g.radio_desk.holds("list"), "list")   # chosen from the list, it stays down until chosen again
		"flight_up", "flight_down":
			if g.intro.visible:
				g.choose(g.picker.get_item_metadata(posmod(g.picker.selected + (1 if name == "flight_down" else -1), g.picker.item_count)))
		"fly":
			if g.intro.visible and not g.net.online():
				g.start_game()
		"fly_again":
			if g.net.is_host():
				g.net.restart()
		_:
			var row := Seats.find(seat(), name)
			if not row.is_empty() and row[2] != KEY_NONE:
				key(row[2])


func _click(which: MouseButton, on: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.device = POINTER
	ev.button_index = which
	ev.pressed = on
	ev.position = pointer if pointer.is_finite() else g.get_viewport().get_mouse_position()
	ev.global_position = ev.position
	g.get_viewport().push_input.call_deferred(ev, true)


## The gamepad's left stick moves the pointer in the menus and at the desks.
func _point(dt: float) -> void:
	var here := seat()
	var pointing: bool = here in POINTED and g.guide.mode == ""
	if g.sticks.on_pad and not pointing:
		if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	elif Input.mouse_mode == Input.MOUSE_MODE_HIDDEN:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not pointing or not g.sticks.on_pad or g.sticks.learning != "":
		return
	var area: Vector2 = g.get_viewport().get_visible_rect().size
	if not pointer.is_finite():
		pointer = g.get_viewport().get_mouse_position().clamp(Vector2.ZERO, area)
	var move: Vector2 = Vector2(g.sticks.value("move_x"), g.sticks.value("move_y"))
	if move != Vector2.ZERO:
		var ev := InputEventMouseMotion.new()
		ev.device = POINTER
		ev.position = (pointer + move * area.y * dt).clamp(Vector2.ZERO, area - Vector2.ONE)
		ev.global_position = ev.position
		ev.relative = ev.position - pointer
		pointer = ev.position
		g.get_viewport().push_input(ev, true)
		g.get_viewport().warp_mouse(pointer)
		_warped = Time.get_ticks_msec()
	if here == "chart":
		var slide: Vector2 = Vector2(g.sticks.value("look_x"), g.sticks.value("look_y"))
		if slide != Vector2.ZERO:
			g.desk.chart.pan_to(g.desk.chart.centre + slide * g.desk.chart.metres * 420.0 * dt)
		var closer: float = g.sticks.value("zoom")
		_wheel_t -= dt
		if absf(closer) > 0.4 and _wheel_t <= 0.0:
			_wheel_t = 0.16
			_click(MOUSE_BUTTON_WHEEL_UP if closer > 0 else MOUSE_BUTTON_WHEEL_DOWN, true)


## Once a frame: the pointer, buttons being held, zoom, and the picture on first use.
func frame(dt: float) -> void:
	_quit_t -= dt
	var here := seat()
	g.sticks.here = here
	_nudge = maxf(0.0, _nudge - 60.0 * dt)
	_point(dt)
	var act: String = g.sticks.wait(dt)
	if act != "":
		perform(act)
	if here in ["gun", "nose", "sight", "window", "drift", "dome", "sextant", "astro"]:   # whatever was used last, or letting go of it could be missed
		var closer: bool = g.sticks.value("closer") > 0.4
		if closer != _pad_zoom:
			g.zoom = closer
			_pad_zoom = closer
	var turn: Vector2 = Vector2(g.sticks.value("look_x"), g.sticks.value("look_y"))
	if g.mode == "gun" or here in ["drift", "sextant", "astro"]:
		turn += Vector2(g.sticks.value("move_x"), g.sticks.value("move_y")) * 0.22
	if here in ["drift", "sextant", "astro"]:
		turn.x += (held(KEY_RIGHT) - held(KEY_LEFT)) * 0.1
	if here == "sextant":
		turn.y += (held(KEY_DOWN) - held(KEY_UP)) * 0.1
	if turn != Vector2.ZERO and not here in POINTED:
		look(turn * Sticks.TURN * dt)
	if g.mode == "nav":
		g.finder.hand = _loop_switch(turn.x) if here == "compass" else 0.0
	# Show the picture once by itself, but never over someone's flying.
	if g.sticks.on_pad and not g.guide.shown and g.guide.mode == "" and g.started and not g.dead and g.tour == "" and not g.lesson.visible and (g.mode != "pilot" or g.bomber.parked):
		g.guide.open("picture")
	g.guide.step(dt)


## The radio compass's L-R switch: held over it turns the loop slowly, and pushed in as well, fast.
func _loop_switch(stick: float) -> float:
	var way: float = held(KEY_RIGHT) - held(KEY_LEFT)
	var fast := held(KEY_SHIFT) > 0.0
	if way == 0.0 and absf(stick) > 0.1:
		way = signf(stick)
		fast = absf(stick) > 0.7
	elif way == 0.0:
		way = signf(g.desk.box.press)
		fast = absf(g.desk.box.press) > 1.0
	return way * (RadioCompass.FAST if fast else RadioCompass.SLOW)


func key(k: Key) -> void:
	if k == KEY_M:
		AudioServer.set_bus_mute(0, not AudioServer.is_bus_mute(0))
		g.msg("Sound off" if AudioServer.is_bus_mute(0) else "Sound on", 1.5)
	elif k == KEY_ESCAPE:
		g.sticks.learning = ""
		g.guide.close()
		g.orders.hide()
		g.cockpit.grabbing = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if g.started and k == KEY_F10:
		if g.lesson.visible or g.dead or _quit_t > 0.0:
			g._return_to_title()
		else:
			_quit_t = 3.0
			g.msg("Choose it again to end the flight" if g.sticks.on_pad else "Press F10 again to end the flight", 3.0)
		return
	if g.started and k == KEY_F1:
		if g.guide.mode == "":
			g.guide.open("list")
		else:
			g.guide.close()
		return
	if not g.started or g.dead:
		return
	if k == KEY_TAB:
		g.orders.toggle()
	elif k == KEY_E and g.mode == "walk" and g.near >= 0:
		if not g.lesson.visible or g.near == g.lesson.destination():
			g.take_station(g.near)
	elif k == KEY_X and g.mode != "walk":
		g.leave_station()
	elif k == KEY_J and g.mode in ["pilot", "nav"] and g.radio.call_id:
		g.net.request_radio("pilot" if g.mode == "pilot" else "navigator", g.radio.call_id)
	elif g.mode == "radio":
		g.radio_desk.key(k)
	elif k == KEY_V and g.mode == "nav":
		g._set_window(not g.nav_window)
	elif k == KEY_G and g.mode == "nav" and not g.lesson.visible:
		g._set_drift(not g.nav_drift)
	elif k == KEY_L and g.mode == "nav" and not g.lesson.visible:
		g._set_finder(seat() != "compass")
	elif k == KEY_A and g.mode == "nav" and g.weather.night:
		g._set_dome(not g.nav_dome)
	elif k == KEY_S and g.mode == "nav" and g.weather.night:
		g._set_card(g.nav_dome or g.nav_window or g.nav_drift or not g.desk.card.visible)
	elif g.mode == "nav" and g.nav_drift:
		if k == KEY_SPACE:
			g.drift.take()
	elif g.mode == "nav" and g.nav_dome:
		g.sextant.key(k)
	elif g.mode == "nav" and (not g.nav_window or k == KEY_SPACE):
		g.desk.key(k)
	elif k == KEY_K and g.mode == "pilot" and g.nav.order != 0:
		g.net.request_nav("ack", Vector2.ZERO, Vector2.ZERO, g.nav.call_id)
	elif k == KEY_V and g.mode == "pilot":
		g.cockpit.grabbing = false
		g.zoom = false
		g.view = "cockpit" if g.view == "chase" else "chase"
	elif k == KEY_T and g.mode == "pilot":
		g.net.request_tower()
	elif k == KEY_ENTER and g.mode == "pilot" and g.net.is_host() and g.landed():
		g.net.restart()
	elif g.mode == "pilot" and Cockpit.KEYS.has(k):
		g.net.request_control(Cockpit.KEYS[k])
	elif k == KEY_N and g.mode == "gun" and g.cur == 1:
		g._set_optics(not g.optics)
	elif g.optics and k == KEY_SPACE:
		g.norden.acquire(g)
	elif g.optics and k == KEY_C:
		g.net.request_mark(PackedFloat64Array())
	elif g.optics and k == KEY_A:
		g.net.request_arm()
	elif k == KEY_B and g.mode == "gun" and g.STATIONS[g.cur].get("bomb", false):
		if g.combat.bombs_left <= 0:
			g.msg("Bomb bay empty")
		else:
			g.net.request_bomb()


func look(rel: Vector2) -> void:
	var s = 0.0022
	if g.optics:
		g.norden.adjust(rel, g.zoom)
	elif g.mode == "walk":
		g.crew.yaw -= rel.x * s
		g.crew.pitch = clampf(g.crew.pitch - rel.y * s, -1.35, 1.35)
	elif g.nav_drift:
		g.drift.turn(rel.x)
	elif g.nav_dome:
		g.sextant.turn(rel)
	elif g.mode == "nav":
		g.cl_yaw = clampf(g.cl_yaw - rel.x * s, -1.5, 2.35)
		g.cl_pitch = clampf(g.cl_pitch - rel.y * s, -1.35, 1.2)
	elif g.mode == "gun":
		var st = g.STATIONS[g.cur]
		var k = 0.35 if g.zoom else 0.8
		g.aim_yaw = clampf(g.aim_yaw - rel.x * s * k, st.yaw - st.yaw_r, st.yaw + st.yaw_r)
		g.aim_pitch = clampf(g.aim_pitch - rel.y * s * k, st.pmin, st.pmax)
		if st.has("cone"):   # a mount that swings the same way in every direction
			var off = Vector2(g.aim_yaw - st.yaw, g.aim_pitch).limit_length(st.cone)
			g.aim_yaw = st.yaw + off.x
			g.aim_pitch = off.y
	elif g.view == "cockpit":
		if g.zoom:
			s *= 0.35
		g.cl_yaw = clampf(g.cl_yaw - rel.x * s, -2.3, 2.3)
		g.cl_pitch = clampf(g.cl_pitch - rel.y * s, -0.9, 0.9)
	else:
		g.orb_yaw -= rel.x * s * 1.5
		g.orb_pitch = clampf(g.orb_pitch + rel.y * s * 1.5, -0.5, 1.3)
