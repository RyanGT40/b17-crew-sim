extends SceneTree
## Every button on a gamepad, in every seat, against the label the game shows for it, and what
## happens when they are held, let go or unplugged at awkward moments. Also other devices: a flight
## stick, and car pedals, which must not fly the aircraft. Run it with --fixed-fps 60. Leave out
## --headless and it saves pictures of the labels to _shots/ too.
const PAD := 3
const PEDALS := "FANATEC CSL Elite Pedals LC V2"
const CODE := {"a": JOY_BUTTON_A, "b": JOY_BUTTON_B, "x": JOY_BUTTON_X, "y": JOY_BUTTON_Y, "lb": JOY_BUTTON_LEFT_SHOULDER,
	"rb": JOY_BUTTON_RIGHT_SHOULDER, "view": JOY_BUTTON_BACK, "menu": JOY_BUTTON_START, "ls": JOY_BUTTON_LEFT_STICK,
	"rs": JOY_BUTTON_RIGHT_STICK, "up": JOY_BUTTON_DPAD_UP, "down": JOY_BUTTON_DPAD_DOWN, "left": JOY_BUTTON_DPAD_LEFT, "right": JOY_BUTTON_DPAD_RIGHT}
var g
var b
var Seats
var failures := 0
var tried := {}


## Notes every line the game draws that could have a control in it.
class Listener extends "res://scripts/glyphs.gd":
	var said := {}

	func draw(ci: CanvasItem, font: Font, at: Vector2, text: String, px: int, col: Color, centred := false) -> void:
		said[text] = true
		super(ci, font, at, text, px, col, centred)


func check(ok: bool, what: String) -> void:
	if not ok:
		printerr("FAIL: ", what)
		failures += 1


func frames(n := 3) -> void:
	for i in n:
		await physics_frame
		await process_frame


func shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await frames(6)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots"))
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://_shots/pad_%s.png" % name))


func axis(i: int, v: float, device := PAD) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.device = device
	ev.axis = i
	ev.axis_value = v
	Input.parse_input_event(ev)


## Notes which control was pressed in which seat. The last check goes through them all.
func hold(control: String, on: bool) -> void:
	if on:
		tried[g.seat() + " " + control] = true
	if control in ["lt", "rt"]:
		axis(JOY_AXIS_TRIGGER_LEFT if control == "lt" else JOY_AXIS_TRIGGER_RIGHT, 1.0 if on else 0.0)
		return
	var ev := InputEventJoypadButton.new()
	ev.device = PAD
	ev.button_index = CODE[control]
	ev.pressed = on
	Input.parse_input_event(ev)


## Press and let go. long: hold it for as long as the label says.
func press(control: String, long := false) -> void:
	hold(control, true)
	await frames(40 if long else 4)
	hold(control, false)
	await frames(4)


func strike(k: Key, on: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = k
	ev.pressed = on
	Input.parse_input_event(ev)


func key(k: Key) -> void:
	strike(k, true)
	strike(k, false)
	await frames(2)


## The real mouse, moved sideways. In the window's own pixels, or a headless one would magnify it.
func slide(by: float) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = Vector2(500, 300)
	ev.relative = Vector2(by, 0)
	root.push_input(ev, true)


## Move the pointer with the left stick until it is over a point on the screen.
func point_at(p: Vector2) -> void:
	for i in 900:
		var d: Vector2 = p - (g.inputs.pointer if g.inputs.pointer.is_finite() else Vector2.ZERO)
		if g.inputs.pointer.is_finite() and d.length() < 2.0:
			break
		var v := d.limit_length(120.0) / 120.0
		if v.length() < 0.2:
			v = v.normalized() * 0.2
		axis(JOY_AXIS_LEFT_X, v.x)
		axis(JOY_AXIS_LEFT_Y, v.y)
		await process_frame
	axis(JOY_AXIS_LEFT_X, 0.0)
	axis(JOY_AXIS_LEFT_Y, 0.0)
	await frames(2)
	check(g.inputs.pointer.distance_to(p) < 6.0, "the left stick reaches %s, got %s" % [p, g.inputs.pointer])


func start(id: String) -> void:
	if g.started:
		g._return_to_title()
	g.choose(id)
	g.start_game()
	await frames()


func sit(i: int) -> void:
	if g.mode != "walk":
		g.leave_station()
	g._place_at(Vector2(0, -6.78) if i == 0 else g.STATIONS[i].exit, 0.0)
	await frames()
	await press("a")
	check(g.mode != "walk" and g.cur == i, "A takes the %s" % g.STATIONS[i].name)


## Choose a line in the list of actions.
func pick(name: String) -> void:
	await press("menu")
	var rows: Array = g.guide.choices()
	for i in rows.size():
		if rows[g.guide.pick][0] == name:
			break
		await press("down")
	check(rows[g.guide.pick][0] == name, "%s is in the list" % name)
	await press("a")


func says(text: String, want: String, what: String) -> void:
	check(text.contains(want), "%s: no %s in '%s'" % [what, want, text])


func plain(text: String) -> String:
	return g.glyphs.plain(text)


func _initialize() -> void:
	await process_frame
	if DisplayServer.get_name() == "headless":
		root.content_scale_size = Vector2i(1280, 720)
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	g = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	g.glyphs = Listener.new()
	root.add_child(g)
	if g.sticks.keep:
		printerr("FAIL: this run would save over the player's own controls")
		quit(1)
		return
	g.inputs.real_mouse = false
	b = g.bomber
	Seats = g.Seats
	g.sticks.pads[PAD] = true
	g.sticks.names[PAD] = "Xbox One Controller"
	await frames(60)
	table()
	devices()
	for act in [title, ground, air, walk, guns, chart, wind, compass, stars, radio, mission, transmitting, sheets, moved, unplugged, cold, wrecked, lost]:
		await act.call()
	for seat in Seats.SEATS:
		for r in Seats.rows(seat):
			if CODE.has(r[1]) or r[1] in ["lt", "rt"]:
				check(tried.has("%s %s" % [seat, r[1]]), "%s: %s was never tried" % [seat, r[1]])
	print("PAD failures=", failures)
	quit(1 if failures else 0)


## The table itself, and every {name} used anywhere in the game's text.
func table() -> void:
	for seat in Seats.SEATS:
		var used := {}
		for r in Seats.rows(seat):
			check(r[4] != "" and Seats.find(seat, r[0]) == r, "%s: %s has a label" % [seat, r[0]])
			if r[1] != "" and not r[0].begins_with("answer"):
				check(not used.has(r[1]), "%s: %s does both %s and %s" % [seat, r[1], used.get(r[1]), r[0]])
				used[r[1]] = r[0]
	var pattern := RegEx.create_from_string("\\{([a-z_]+)(%d)?\\}")
	# What is only there to be clicked has no name on a pad, so "press {eraser}" would say nothing.
	var clicked := RegEx.create_from_string("(?i)\\b(press|use|hold) \\{(%s)\\}" % "|".join(g.Glyphs.CLICKED))
	var typed := RegEx.create_from_string("\"[^\"]*(\\b[Pp]ress [A-Z]\\b|\\bEnter to )[^\"]*\"")
	var names := 0
	for f in DirAccess.get_files_at("res://scripts"):
		if f.ends_with(".gd"):
			var text := FileAccess.get_file_as_string("res://scripts/" + f)
			for m in pattern.search_all(text):
				var name := m.get_string(1) + ("1" if m.get_string(2) != "" else "")
				names += 1
				check(name in ["names", "gear"] or not Seats.find("", name).is_empty(), "%s asks for {%s}, which no seat has" % [f, name])
			for m in clicked.search_all(text) + typed.search_all(text):
				check(false, "%s: '%s' is no help with a gamepad" % [f, m.get_string()])
	print("PAD names used in text: ", names)
	check(names > 60, "found the names in the text")


func devices() -> void:
	var s = g.Sticks.new()
	s.names[5] = PEDALS
	for a in 4:
		for v in [-1.0, 0.4, 1.0, -1.0]:
			s.event(motion(5, a, v), "air")
	check(s.value("roll") == 0.0 and s.value("pitch") == 0.0 and s.value("yaw") == 0.0 and s.lever < 0.0, "car pedals don't fly the aircraft")
	check(not s.on_pad, "nor change the prompts")
	s.names[6] = "Logitech Extreme 3D"
	s.event(motion(6, 0, 1.0), "air")
	check(is_equal_approx(s.value("roll"), 1.0), "a flight stick works without setting up")
	# A pedal rests at one end and says nothing until it is first pressed.
	s = g.Sticks.new()
	s.names[5] = PEDALS
	s.learn("brake")
	for v in [-0.97, -0.5, 0.1]:
		s.event(motion(5, 1, v), "air")
	check(s.bound.has("brake") and s.bound.brake[3] == 1.0, "learn the way a pedal moves, not where it rests")
	for v in [[-1.0, 0.0], [0.0, 0.35], [1.0, 1.0]]:
		s.event(motion(5, 1, v[0]), "air")
		check(absf(s.value("brake") - v[1]) < 0.16, "pedal at %.0f brakes %.2f, got %.2f" % [v[0], v[1], s.value("brake")])
	s = g.Sticks.new()   # a lever that rests at one end
	s.names[4] = "Check lever"
	s.event(motion(4, 5, 0.95), "air")
	s.learn("throttle")
	s.event(motion(4, 5, -0.9), "air")
	check(s.bound.throttle[2] == 5 and s.bound.throttle[3] == -1.0 and s.learning == "", "learn a throttle by moving it")
	s.event(motion(4, 5, -1.0), "air")
	check(s.lever == 1.0 and s.power(0.2) == 1.0, "and the engines follow it")
	s = g.Sticks.new()
	s.pads[2] = true
	s.names[2] = "Moved pad"
	s.event(motion(2, JOY_AXIS_LEFT_Y, 1.0), "air")
	check(is_equal_approx(s.value("pitch"), 1.0) and s.power(0.5) == 0.0, "stick back is nose up, and the throttle stays put")
	s.event(motion(2, JOY_AXIS_LEFT_Y, 0.1), "air")
	check(s.value("pitch") == 0.0, "dead zone")
	s.bound["gear"] = ["Moved pad", "button", JOY_BUTTON_LEFT_SHOULDER, 1.0, 0.0]
	check(s.row_at("air", "lb")[0] == "gear" and s.row_at("air", "x").is_empty(), "labels follow a button the player has moved")
	s.names[2] = "PS5 Controller"
	check(s.printed("a") == "Cross" and s.printed("menu") == "Options", "PlayStation names on a PlayStation pad")
	# A button let go while the assign screen was listening: nobody heard, so it still looks taken.
	s.spent["a"] = true
	var a := InputEventJoypadButton.new()
	a.device = 2
	a.button_index = JOY_BUTTON_A
	a.pressed = true
	s.event(a, "ground")
	check(s.value("brake") == 1.0, "a button pressed in the seat works there, whatever had it the last time")
	# Settings saved by an earlier version, which let the gear be put on a stick by accident.
	var file := "user://check_sticks.cfg"
	var f := ConfigFile.new()
	f.set_value("controls", "gear", ["Moved pad", "axis", JOY_AXIS_LEFT_Y, 1.0, 0.0])
	f.set_value("controls", "roll", ["Moved pad", "button", JOY_BUTTON_Y, 1.0, 0.0])
	f.set_value("controls", "flaps_up", ["Moved pad", "button", JOY_BUTTON_B, 1.0, 0.0])
	f.set_value("controls", "brake", ["Moved pad", "axis", JOY_AXIS_TRIGGER_LEFT, 1.0, 0.0])
	f.save(file)
	s = g.Sticks.new()
	s.restore(file)
	DirAccess.remove_absolute(file)
	s.pads[2] = true
	s.names[2] = "Moved pad"
	s.event(motion(2, JOY_AXIS_LEFT_Y, 1.0), "air")
	check(is_equal_approx(s.value("pitch"), 1.0), "an old file with the gear on the left stick doesn't take the elevators away")
	check(s.bound.has("flaps_up") and s.bound.has("brake") and s.bound.size() == 2, "and what still makes sense is kept: " + str(s.bound.keys()))


func motion(device: int, i: int, v: float) -> InputEventJoypadMotion:
	var ev := InputEventJoypadMotion.new()
	ev.device = device
	ev.axis = i
	ev.axis_value = v
	return ev


func title() -> void:
	var first: String = g.chosen
	await press("down")
	check(g.chosen != first, "D-pad down picks the next flight")
	await press("up")
	check(g.chosen == first, "and up goes back")
	await shot("title")
	var button: Button
	for n in g.intro.find_children("*", "Button", true, false):
		if n.text.begins_with("Joystick"):
			button = n
	await point_at(button.get_global_rect().get_center())
	await press("a")
	check(g.controls.visible, "point and click opens the assignment screen")
	await press("menu")
	check(g.guide.mode == "" and not g.started, "Menu has nothing to list there")
	await shot("assign")
	for n in g.controls.find_children("*", "Button", true, false):
		if n.text == "Done":
			button = n
	await point_at(button.get_global_rect().get_center())
	await press("a")
	check(g.intro.visible, "and Done closes it")

	# The flights drop down like any other menu, and a pad can get out again.
	var list: PopupMenu = g.picker.get_popup()
	var was: int = g.picker.selected
	await point_at(g.picker.get_global_rect().get_center())
	await press("a")
	check(list.visible, "A opens the list of flights")
	await press("down")
	await press("a")
	check(not list.visible and g.picker.selected == was + 1 and g.chosen == g.picker.get_item_metadata(was + 1), "D-pad and A choose from it")
	list.hide()
	await frames()
	await press("a")
	check(list.visible, "and open it again")
	await press("down")
	await press("b")
	check(not list.visible and g.picker.selected == was + 1, "B leaves it as it was")
	list.hide()
	await frames()
	check(g.sticks.value("brake") == 0.0, "with no button left down")

	g.choose("runway")
	g._start_lesson()
	await frames()
	g._return_to_title()
	check(g.chosen == g.picker.get_item_metadata(g.picker.selected), "after the tutorial, Fly solo still flies what the list says")
	g.choose("runway")
	await press("menu")
	check(g.started and g.seat() == "ground", "Menu flies solo")


func ground() -> void:
	await frames()
	check(g.guide.mode == "picture", "the labelled picture comes up by itself while parked")
	await shot("ground")
	hold("a", true)
	await frames()
	check(g.local_brakes() == Vector2.ZERO, "the button that closes it does nothing else")
	hold("a", false)
	await frames()
	check(g.guide.mode == "" and b.parked, "any button closes it")
	says(plain(g.hints_text()), "[View] parking brake", "the hint line names the pad's buttons")
	await shot("hints")
	await key(KEY_V)
	says(plain(g.hints_text()), "[H] parking brake", "and the keys once a key is pressed")
	await key(KEY_V)
	await press("view")
	check(not b.parked, "View lets off the parking brake")
	await press("view")
	check(b.parked, "and sets it")
	await press("ls")
	check(not b.tail_lock, "left stick press unlocks the tail wheel")
	await press("ls")
	await press("right")
	check(is_equal_approx(b.flap_target, 0.25), "D-pad right lowers the flaps")
	await press("left")
	check(b.flap_target == 0.0, "and left raises them")
	await press("rb")
	check(b.trim > 0.05, "RB trims up")
	await press("lb")
	check(absf(b.trim) < 0.01, "LB trims down")
	await press("x")
	check(not b.gear_up, "a tap on X leaves the gear alone")
	var view: String = g.view
	await press("y")
	check(g.view != view, "Y changes the view")
	await press("y")
	await press("rs")
	check(g.zoom, "right stick press leans in")
	await press("rs")
	hold("a", true)
	await frames()
	check(g.local_brakes() == Vector2.ONE, "A brakes")
	hold("a", false)
	hold("lt", true)
	await frames()
	check(g.local_pilot_input().y > 0.9, "LT is left rudder")
	hold("lt", false)
	hold("rt", true)
	await frames()
	check(g.local_pilot_input().y < -0.9, "RT is right rudder")
	hold("rt", false)
	hold("up", true)
	await frames(10)
	check(b.throttle > 0.02, "D-pad up opens the throttles")
	hold("up", false)
	hold("down", true)
	await frames(20)
	hold("down", false)
	check(b.throttle == 0.0, "and down closes them")
	await press("menu")
	check(g.guide.mode == "list", "Menu lists the actions")
	await shot("list")
	var rows: Array = g.guide.choices()
	var tower := 0
	for i in rows.size():
		if rows[i][0] == "tower":
			tower = i
	for i in tower:
		await press("down")
	check(b.throttle == 0.0, "the D-pad belongs to the list while it's open")
	g.msg_text = ""
	hold("a", true)
	await frames()
	check(g.local_brakes() == Vector2.ZERO, "and so does A")
	hold("a", false)
	await frames()
	says(g.msg_text, "Sable tower", "the list reaches what has no button")
	await press("b")
	check(g.guide.mode == "" and g.mode == "pilot", "B closes the list and not the seat")
	await press("x", true)
	check(b.gear_up, "holding X works the gear")
	b.gear_up = false
	b.gear = 0.0
	b.harm = 0
	b.running = 15
	await press("b")
	check(g.mode == "pilot", "a tap on B stays in the seat")
	await press("b", true)
	check(g.mode == "walk", "holding B leaves it")


func air() -> void:
	await start("cruise")
	axis(JOY_AXIS_LEFT_X, 1.0)
	axis(JOY_AXIS_LEFT_Y, 1.0)
	await frames()
	var stick: Vector4 = g.local_pilot_input()
	check(stick.x > 0.9 and stick.z < -0.9, "left stick back and right: nose up, right wing down")
	axis(JOY_AXIS_LEFT_X, 0.0)
	axis(JOY_AXIS_LEFT_Y, 0.0)
	axis(JOY_AXIS_RIGHT_X, 1.0)
	await frames(5)
	check(g.orb_yaw != 0.0, "right stick looks round")
	axis(JOY_AXIS_RIGHT_X, 0.0)
	await press("view")
	says(g.msg_text, "Sable tower", "View calls the tower")
	await press("ls")
	check(b.autopilot, "left stick press holds height")
	await press("right")
	check(is_equal_approx(b.flap_target, 0.25), "D-pad right lowers the flaps in the air")
	await press("left")
	check(b.flap_target == 0.0, "and left raises them")
	var trim: float = b.trim
	await press("rb")
	check(b.trim > trim, "RB trims up in the air")
	await press("lb")
	check(is_equal_approx(b.trim, trim), "and LB down")
	var view: String = g.view
	await press("y")
	check(g.view != view, "Y changes the view in the air")
	await press("rs")
	check(g.zoom, "right stick press leans in")
	await press("rs")
	for c in [["lt", 1.0], ["rt", -1.0]]:
		hold(c[0], true)
		await frames()
		check(is_equal_approx(g.local_pilot_input().y, c[1]), "%s is rudder in the air" % c[0])
		hold(c[0], false)
		await frames()
	var power: float = b.throttle
	hold("down", true)
	await frames(10)
	hold("down", false)
	await frames()
	check(b.throttle < power - 0.02, "D-pad down closes the throttles")
	power = b.throttle
	hold("up", true)
	await frames(10)
	hold("up", false)
	await frames()
	check(b.throttle > power + 0.02, "and up opens them")
	await press("x")
	check(b.gear_up, "a tap on X leaves the gear up")
	await press("x", true)
	check(not b.gear_up, "holding X lowers it")
	# Feet and thumbs move while a button is held. Letting go of one says nothing about another.
	hold("rt", true)
	hold("x", true)
	await frames(8)
	hold("rt", false)
	await frames(36)
	hold("x", false)
	await frames()
	check(b.gear_up, "easing off the rudder doesn't stop X raising the gear")
	# Both kinds of call from the crew answer to one button.
	g.net.publish_radio([g.radio.revision + 1, "log", {"id": 90, "at": 0, "kc": 0, "text": "CHECK"}])
	g.net.publish_radio([g.radio.revision + 1, "relay", 90])
	await frames()
	await press("a")
	check(g.radio.heard & g.Radio.PILOT, "A answers the radio room")
	g.nav.apply([g.nav.revision + 1, "leg", Vector2.ZERO, Vector2(0, -8400), 0, 0, 235, Vector2i.ZERO])
	g.nav.apply([g.nav.revision + 1, "call", g.nav.revision])
	await frames()
	await press("a")
	check(g.nav.roger, "and the navigator")
	# In the list they are two lines, and each does what it says.
	g.net.publish_radio([g.radio.revision + 1, "relay", 90])
	g.nav.apply([g.nav.revision + 1, "call", g.nav.order])
	await frames()
	await pick("answer")
	await press("b")
	check(g.nav.roger and not g.radio.heard & g.Radio.PILOT, "'Answer the navigator' answers the navigator")
	g.nav.apply([g.nav.revision + 1, "call", g.nav.order])
	g.net.publish_radio([g.radio.revision + 1, "relay", 90])
	await pick("answer_radio")
	await press("b")
	check(not g.nav.roger and g.radio.heard & g.Radio.PILOT, "and 'Answer the radio room' the radio room")
	await press("menu")
	g.guide.open("picture")
	await shot("air")
	g.guide.close()
	await press("b", true)
	check(g.mode == "walk", "hold B to leave the seat in flight")


func walk() -> void:
	g._place_at(Vector2(0, -3.0), 0.0)
	await frames()
	var from: Vector3 = g.crew.position
	axis(JOY_AXIS_LEFT_Y, -1.0)
	await frames(20)
	axis(JOY_AXIS_LEFT_Y, 0.0)
	check(g.crew.position.z < from.z - 0.2, "left stick forward walks forward")
	await press("menu")
	check(g.guide.mode == "list", "the list works on foot")
	await press("menu")
	# A mouse that is moved on purpose takes over from the pad. A knock doesn't.
	OS.delay_msec(300)
	g.inputs.real_mouse = true
	slide(4.0)
	await frames()
	check(g.sticks.on_pad, "a knock on the mouse changes nothing")
	for i in 6:
		slide(12.0)
	await frames()
	check(not g.sticks.on_pad and Input.mouse_mode != Input.MOUSE_MODE_HIDDEN, "moving it brings back the keys and the pointer")
	g.inputs.real_mouse = false


func guns() -> void:
	await sit(4)
	var yaw: float = g.aim_yaw
	axis(JOY_AXIS_RIGHT_X, -1.0)
	await frames(8)
	axis(JOY_AXIS_RIGHT_X, 0.0)
	var far: float = g.aim_yaw - yaw
	yaw = g.aim_yaw
	axis(JOY_AXIS_LEFT_X, -1.0)
	await frames(8)
	axis(JOY_AXIS_LEFT_X, 0.0)
	check(far > 0.02 and g.aim_yaw - yaw > 0.003 and g.aim_yaw - yaw < far * 0.5, "right stick aims, left stick aims slowly")
	var rounds: int = g.ammo[4]
	hold("rt", true)
	await frames(20)
	hold("rt", false)
	check(g.ammo[4] < rounds, "RT fires")
	hold("lt", true)
	await frames()
	check(g.zoom, "LT looks closer")
	hold("rt", true)
	await frames()
	check(g.zoom and g.st_fire[4], "and still does while RT fires")
	hold("rt", false)
	hold("lt", false)
	await frames()
	check(not g.zoom, "until it's let go")
	hold("lt", true)
	await frames()
	await key(KEY_F5)
	hold("lt", false)
	await frames()
	check(not g.zoom, "even if a key was pressed meanwhile")
	# With the list up a trigger is the list's from the moment it moves, not only from half way down.
	await press("menu")
	for v in [0.05, 0.3, 0.45, 0.7, 1.0, 0.45, 0.3, 0.15, 0.0]:
		axis(JOY_AXIS_TRIGGER_RIGHT, v)
		axis(JOY_AXIS_TRIGGER_LEFT, v)
		await frames()
		check(not g.st_fire[4] and not g.zoom, "nothing fires or zooms behind the list with the triggers at %.2f" % v)
	await press("b")
	await shot("gun")
	await press("menu")
	await press("b")
	await press("b")
	check(g.mode == "walk", "B leaves the gun")

	await sit(1)
	var bombs: int = g.combat.bombs_left
	await press("rb")
	check(g.combat.bombs_left == bombs - 1, "RB drops a bomb")
	hold("lt", true)
	await frames()
	check(g.zoom, "LT looks closer from the nose")
	hold("lt", false)
	rounds = g.ammo[1]
	hold("rt", true)
	await frames(20)
	hold("rt", false)
	await frames()
	check(g.ammo[1] < rounds, "and RT fires the chin turret")
	await press("menu")
	await press("menu")
	await press("y")
	check(g.optics, "Y opens the Norden sight")
	await press("a")
	check(g.norden.tracking(), "A marks the target")
	await press("x")
	check(g.norden.armed, "X arms the release")
	await press("lb")
	check(not g.norden.tracking(), "LB lets the target go")
	await press("rb")
	await press("lt")
	await press("menu")
	await press("menu")
	await press("y")
	check(not g.optics, "Y goes back to the guns")
	await press("y")
	await press("b")
	check(g.mode == "walk", "B leaves the sight")
	await sit(1)
	await press("b")
	check(g.mode == "walk", "and the bombardier's guns")


func chart() -> void:
	await start("nav")
	await press("b", true)
	await sit(g.NAV)
	var d = g.desk
	for t in [["right", KEY_D], ["down", KEY_F], ["left", KEY_R], ["up", KEY_P]]:
		await press(t[0])
		check(d.tool == t[1], "%s picks up the %s" % [t[0], d.TOOLS[t[1]]])
	await point_at(d.chart.to_screen(Vector2.ZERO))
	await press("a")
	await point_at(d.chart.to_screen(Vector2(0, -8400)))
	await shot("chart")
	await press("x")
	check(not d.chart.pin.is_finite(), "X cancels the line")
	await point_at(d.chart.to_screen(Vector2.ZERO))
	await press("a")
	await point_at(d.chart.to_screen(Vector2(0, -8400)))
	await press("a")
	check(g.nav.rows.size() == 1 and g.nav.rows[0].b.distance_to(Vector2(0, -8400)) < 120.0, "stick and A draw a leg to Gate Island")
	await press("lb")
	check(g.nav.order == g.nav.rows[0].id, "LB calls it to the pilot")
	await press("rb")
	check(g.nav.hack > 0, "RB marks the time")
	var scale: float = d.chart.metres
	await press("rt")
	check(d.chart.metres < scale, "RT zooms in")
	scale = d.chart.metres
	await press("lt")
	check(d.chart.metres > scale, "LT zooms out")
	var centre: Vector2 = d.chart.centre
	axis(JOY_AXIS_RIGHT_X, 1.0)
	await frames(6)
	axis(JOY_AXIS_RIGHT_X, 0.0)
	check(d.chart.centre.x > centre.x + 50, "right stick moves the chart")
	await press("rs")
	check(d.chart.centre == d.Chart.INITIAL, "right stick press centres it again")
	await press("ls")
	await press("view")
	await press("menu")
	check(g.guide.mode == "list", "the list works at the table")
	await press("menu")
	await press("y")
	check(g.nav_window, "Y looks out of the window")
	var hack: int = g.nav.hack
	await frames(70)
	await press("a")
	check(g.nav.hack > hack, "A marks the time there")
	hold("lt", true)
	await frames()
	check(g.zoom, "LT looks closer from the window")
	hold("lt", false)
	await frames()
	await press("view")
	await press("menu")
	await press("menu")
	await press("y")
	check(not g.nav_window, "Y comes back")
	await press("y")
	await press("b")
	check(g.mode == "walk", "B leaves the window")
	await sit(g.NAV)
	await press("b")
	check(g.mode == "walk", "and the table")


## The drift meter and the flight computer have no button of their own at the table. They are in the
## list, and on the desk to be clicked.
func wind() -> void:
	await start("wind")
	await press("b", true)
	await sit(g.NAV)
	var d = g.desk
	var tab := func(i: int) -> Vector2: return d.get_global_transform_with_canvas() * d._tab(d.TOOLS.size() + i).get_center()
	await pick("variation_west")
	check(g.nav.variation == -1 and g.guide.mode == "list", "the variation knob is in the list, which stays up for the next click")
	await press("menu")
	await pick("drift")
	check(g.seat() == "drift" and g.guide.mode == "", "the drift meter is too, and nothing is left in front of it")
	says(plain(g.hints_text()), "[A] log the reading", "the hint line names the pad's buttons")
	axis(JOY_AXIS_RIGHT_X, 1.0)
	await frames(6)
	axis(JOY_AXIS_RIGHT_X, 0.0)
	await frames(2)
	var grid: float = g.drift.grid
	check(grid > 1.5, "the right stick turns the grid: %.1f" % grid)
	axis(JOY_AXIS_LEFT_X, -1.0)
	await frames(6)
	axis(JOY_AXIS_LEFT_X, 0.0)
	await frames(2)
	check(g.drift.grid < grid and g.drift.grid > grid * 0.5, "the left stick turns it slowly: %.1f" % g.drift.grid)
	hold("lt", true)
	await frames()
	check(g.zoom, "LT magnifies")
	hold("lt", false)
	await frames()
	await shot("drift")
	await press("a")
	check(g.nav.rows.size() == 1 and g.nav.rows[0].get("drift") == roundi(g.drift.grid), "A logs the reading")
	await press("view")
	await press("menu")
	check(g.guide.mode == "list", "the list works at the drift meter")
	await press("menu")
	await press("y")
	check(g.seat() == "chart", "Y turns back to the table")
	await point_at(tab.call(1))
	await press("a")
	check(d.computer.visible, "the computer, clicked on the desk")
	await point_at(d.computer.to_screen(Vector2(-25, 10)))
	await press("a")
	check(g.nav.wind.y == 27, "A notes the wind: %s" % g.nav.wind)
	await press("x")
	check(g.nav.wind.y == 0, "X rubs it out")
	await point_at(tab.call(0))
	await press("a")
	check(g.seat() == "drift", "the drift meter, clicked on the desk")
	await press("b")
	check(g.mode == "walk", "B leaves it")


func compass() -> void:
	await start("bearings")
	await press("b", true)
	await sit(g.NAV)
	var d = g.desk
	var f = g.finder
	var tab := func(i: int) -> Vector2: return d.get_global_transform_with_canvas() * d._tab(i).get_center()
	await point_at(tab.call(d.TOOLS.size() + 2))
	await press("a")
	check(g.seat() == "compass", "the radio compass, clicked on the desk")
	await press("x")
	check(f.way == f.COMP, "X turns the function switch")
	says(plain(d._keys()), "[X] switch", "the line under the table names the pad's buttons")
	await press("ls")
	check(f.band == 1, "left stick press changes the band")
	await press("ls")
	await press("ls")
	var kc: int = f.kc
	await press("up")
	check(f.kc == kc + 10, "D-pad up tunes up 10 kc")
	await press("down")
	await press("right")
	check(f.kc == kc + 1, "right tunes up 1 kc")
	await press("left")
	check(f.kc == kc, "left tunes back")
	hold("up", true)
	await frames(60)
	hold("up", false)
	await frames()
	check(f.kc > kc + 40, "held down, it keeps tuning")
	f.kc = 325
	await press("rt")
	check(f.audio == 7, "RT turns the volume up")
	await press("lt")
	check(f.audio == 6, "and LT down")
	await point_at(d.get_global_transform_with_canvas() * (d.box.position + d.Box.place(d.Box.KNOBS.audio)))
	await press("a")
	check(f.audio == 7, "point at a knob and A turns it")
	await press("x")
	await press("x")
	check(f.way == f.LOOP, "round to LOOP")
	var turned := []
	for push in [0.5, 1.0]:
		var was: float = f.loop
		axis(JOY_AXIS_RIGHT_X, push)
		await frames(20)
		axis(JOY_AXIS_RIGHT_X, 0.0)
		await frames(2)
		turned.append(wrapf(f.loop - was, -180, 180))
	check(turned[0] > 1.0 and turned[1] > 3.0 * turned[0], "the right stick turns the loop, and pushed right over, fast: %s" % [turned])
	await shot("compass")
	await press("rb")
	check(g.nav.rows.size() == 2 and g.nav.rows[1].kind == "bearing" and g.nav.rows[1].both, "RB logs the bearing")
	await press("view")
	await press("menu")
	check(g.guide.mode == "list", "the list works at the radio compass")
	await press("menu")
	await press("y")
	check(g.seat() == "chart", "Y goes back to the chart")
	await point_at(tab.call(d.TOOLS.keys().find(KEY_B)))
	await press("a")
	check(d.tool == KEY_B, "the bearing tool, clicked on the desk")
	await point_at(d.chart.to_screen(f.Beacons.LIST.MERCER.at))
	await press("a")
	check(g.nav.rows[1].a == f.Beacons.LIST.MERCER.at, "stick and A lay it from the beacon")
	await pick("radio_compass")
	check(g.seat() == "compass" and g.guide.mode == "", "it is in the list too, and nothing is left in front of it")
	await press("b")
	check(g.mode == "walk", "B leaves it")


## By night: the star card, the astrodome, the sextant and the astrocompass.
func stars() -> void:
	await start("stars")
	await press("b", true)
	await sit(g.NAV)
	var d = g.desk
	var s = g.sextant
	var tab := func(i: int) -> Vector2: return d.get_global_transform_with_canvas() * d._tab(d.TOOLS.size() + i).get_center()
	await point_at(tab.call(3))
	await press("a")
	check(d.card.visible, "the star card, clicked on the desk")
	var vega: int = s.Almanac.names().find("VEGA")
	await point_at(d.get_global_transform_with_canvas() * (d.MAP.position + d.card._choices()[vega].get_center()))
	await press("a")
	check(s.star == vega, "point at a star and A picks it")
	await point_at(d.get_global_transform_with_canvas() * (d.MAP.position + d.card.GO.get_center()))
	await press("a")
	check(g.seat() == "dome", "and the button on the card goes up to the dome")
	says(plain(g.hints_text()), "[A] sextant", "the hint line names the pad's buttons")
	var was: float = s.yaw
	axis(JOY_AXIS_RIGHT_X, 1.0)
	await frames(10)
	axis(JOY_AXIS_RIGHT_X, 0.0)
	await frames(2)
	check(absf(wrapf(s.yaw - was, -180, 180)) > 4.0, "the right stick looks round")
	hold("lt", true)
	await frames()
	check(g.zoom, "LT looks closer from the dome")
	hold("lt", false)
	await press("view")
	await press("menu")
	await press("menu")
	await press("lb")
	check(d.card.visible and not g.nav_dome, "LB comes down to the card")
	await point_at(tab.call(4))
	await press("a")
	check(g.seat() == "dome", "up again, from the desk")
	await press("a")
	check(g.seat() == "sextant" and not s.running, "A takes up the sextant")
	says(plain(g.hints_text()), "[A] start the pencil", "and its line of keys")
	was = s.height
	axis(JOY_AXIS_RIGHT_Y, -1.0)
	await frames(10)
	axis(JOY_AXIS_RIGHT_Y, 0.0)
	await frames(2)
	var fast: float = s.height - was
	check(fast > 0.5, "the right stick, pushed up, sets the height: %.2f degrees" % fast)
	was = s.height
	axis(JOY_AXIS_LEFT_Y, -1.0)
	await frames(10)
	axis(JOY_AXIS_LEFT_Y, 0.0)
	await frames(2)
	check(s.height > was and s.height - was < fast * 0.5, "the left stick does it slowly: %.3f degrees" % (s.height - was))
	hold("lt", true)
	await frames()
	check(g.zoom, "LT is the telescope")
	hold("lt", false)
	await press("a")
	check(s.running, "A starts the pencil")
	await press("view")
	await press("menu")
	await press("menu")
	await frames(60 * 12)
	await shot("sextant")
	await press("a")
	check(not s.running and g.nav.rows.size() == 2 and g.nav.rows[1].kind == "sight" and g.nav.rows[1].star == vega, "A stops it and logs the sight")
	await press("x")
	check(g.seat() == "dome", "X puts the sextant down")
	await press("x")
	check(g.seat() == "astro", "and X again takes the astrocompass")
	was = s.yaw
	axis(JOY_AXIS_RIGHT_X, -1.0)
	await frames(10)
	axis(JOY_AXIS_RIGHT_X, 0.0)
	await frames(2)
	check(absf(wrapf(s.yaw - was, -180, 180)) > 0.5, "the right stick turns it")
	var set: int = g.nav.variation
	await press("left")
	await press("left")
	await press("right")
	check(g.nav.variation == set - 1, "the D-pad sets the compass")
	await press("lt")
	await press("view")
	await press("menu")
	await press("menu")
	await press("x")
	check(g.seat() == "dome", "X puts it away")
	await press("x")
	await press("y")
	check(g.seat() == "chart", "Y goes down to the table from the astrocompass")
	for way in [[], ["a"], ["x"]]:       # the dome, the sextant, the astrocompass
		await point_at(tab.call(4))
		await press("a")
		for k in way:
			await press(k)
		await press("y")
		check(g.seat() == "chart", "Y goes down to the table")
		await point_at(tab.call(4))
		await press("a")
		for k in way:
			await press(k)
		await press("b")
		check(g.mode == "walk", "B leaves %s" % [way])
		await sit(g.NAV)


func radio() -> void:
	await sit(g.RADIO)
	var r = g.radio
	var d = g.radio_desk
	await press("ls")
	check(r.power, "left stick press switches the set on")
	await press("view")
	check(r.band == 2, "View changes band")
	var kc: int = r.kc
	await press("right")
	check(r.kc == kc + 25, "D-pad right tunes up 25 kc")
	await press("left")
	await press("rb")
	check(r.kc == kc + 1, "RB tunes up 1 kc")
	await press("lb")
	check(r.kc == kc, "LB tunes back")
	hold("right", true)
	await frames(60)
	hold("right", false)
	await frames()
	check(r.kc > kc + 100, "held down, it keeps tuning")
	var at: Vector2 = d.get_global_transform_with_canvas() * (d.FACE + d.KNOBS.volume)
	await point_at(at)
	await press("a")
	check(r.volume == 8, "point at a knob and A turns it")
	await press("x")
	check(r.volume == 7, "X turns it back")
	g.net.publish_radio([r.revision + 1, "copy", ["RED CROWN", 20, 5350]])
	await frames()
	await press("rt")
	check(r.rows.size() == 1, "RT logs the copy")
	await press("lt")
	check(r.call_id > 0, "LT passes it to the crew")
	await press("up")
	await press("down")
	await shot("radio")
	await press("menu")
	await press("menu")
	await press("y")
	check(not d.visible, "Y looks round the radio room")
	await press("menu")
	await press("menu")
	await press("y")
	check(d.visible, "and back")
	await press("y")
	await press("b")
	check(g.mode == "walk", "B leaves the desk")
	await sit(g.RADIO)
	await press("b")
	check(g.mode == "walk", "from the receiver as well")


## The orders sheet, and the transmitting key, which has to be held rather than pressed.
func mission() -> void:
	await sit(g.RADIO)
	await press("rs")
	check(g.radio.key_at < 0 and g.msg_text.contains("No station"), "nobody to call on a practice flight")
	await start("storm")
	check(g.orders.visible, "a mission opens with its orders")
	await shot("orders")
	await press("b")
	check(not g.orders.visible and g.mode == "pilot", "any button puts them away and does nothing else")
	await sit(g.RADIO)
	await press("ls")
	says(plain("{key}"), "R", "the prompt for the key")
	print("PAD the key's prompt: ", plain("{key}"))
	hold("rs", true)
	await frames(30)
	check(g.radio.key_at >= 0, "press the right stick and the key is down")
	await shot("key")
	hold("rs", false)
	await frames()
	check(g.radio.key_at < 0, "let go and it is up")
	g.perform("key")
	await frames()
	check(g.radio.key_at >= 0, "from the list it stays down")
	g.perform("key")
	await frames()
	check(g.radio.key_at < 0, "until it is chosen again")
	hold("rs", true)
	await frames()
	await press("y")
	check(g.radio.key_at < 0, "looking up from the desk lets go of it")
	hold("rs", false)
	await press("y")
	hold("rs", true)
	await frames()
	g.net.lost("Checking.")
	await frames()
	hold("rs", false)
	await press("menu")
	await press("ls")
	check(g.radio.power and not g.dead, "back at the desk with the set on")
	hold("rs", true)
	await frames()
	check(g.radio.key_at >= 0, "the key works after a crash with it held down")
	hold("rs", false)
	await frames()
	g.perform("orders")
	await frames()
	check(g.orders.visible, "the orders are in the list of actions")
	await press("a")


## There are four ways to hold the key down. It comes up when the last of them lets go of it,
## whatever is on screen at the time.
func transmitting() -> void:
	var r = g.radio
	var d = g.radio_desk
	hold("rs", true)
	await frames()
	await press("menu")
	hold("rs", false)
	await frames()
	check(g.guide.mode == "list" and r.key_at < 0, "let go with the list open and the key still comes up")
	await press("b")

	var paper: Vector2 = d.get_global_transform_with_canvas() * d.LOG.get_center()
	await point_at(paper)
	strike(KEY_SPACE, true)
	await frames()
	check(r.key_at >= 0, "Space holds it down")
	await press("a")
	check(r.key_at >= 0, "a click on the desk doesn't lift it")
	await press("rs")
	check(r.key_at >= 0, "nor does letting go of the right stick")
	strike(KEY_SPACE, false)
	await frames()
	check(r.key_at < 0, "letting go of Space does")
	g.perform("key")
	await frames()
	await press("a")
	check(r.key_at >= 0, "a click doesn't lift a key put down from the list")
	g.perform("key")
	await frames()
	check(r.key_at < 0, "choosing it again does")

	strike(KEY_SPACE, true)
	await frames(90)
	await key(KEY_RIGHT)
	check(r.key_at >= 0 and g.air_tick() - r.key_at < 30, "on another frequency the clock on the key starts again, as the station's does")
	g.net.publish_radio([r.revision + 1, "tune", r.BANDS[r.band].y])
	var began: int = r.key_at
	await frames(20)
	await key(KEY_RIGHT)
	check(r.key_at == began, "but not for a turn against the end of the dial")
	await key(KEY_LEFT)
	await key(KEY_P)
	check(r.key_at < 0 and not r.power, "switching the set off ends the call")
	await key(KEY_P)
	check(r.key_at < 0 and r.power, "and switching it on doesn't start another")
	strike(KEY_SPACE, false)
	await frames()

	# Holding the dial when the list opens: A comes up over the list, and the dial has to know.
	await point_at(d.get_global_transform_with_canvas() * (d.FACE + d.KNOBS.tune))
	hold("a", true)
	await frames()
	await press("menu")
	hold("a", false)
	await frames()
	await press("b")
	var kc: int = r.kc
	await point_at(paper)
	check(r.kc == kc, "the dial stays put once A is up")

	# Castle hears the key within 2 kc, and says nothing until it's called. So the desk has to say.
	g.net.publish_radio([r.revision + 1, "tune", 4825])
	g.msg_t = 0.0
	says(d._hint(), "Hold the key down for ten seconds. CASTLE", "on Castle's frequency")
	g.net.publish_radio([r.revision + 1, "tune", 4820])
	check(not d._hint().contains("Hold the key down"), "five kc away nobody would hear: " + d._hint())
	says(d._hint(), "4825", "it says where Castle listens")
	g.net.publish_radio([r.revision + 1, "tune", 3750])
	says(d._hint(), "SABLE D/F", "names are as printed on the card")
	g.net.publish_radio([r.revision + 1, "copy", ["SABLE QUJ 208 208", 60, 3750]])
	g.net.publish_radio([r.revision + 1, "tune", 3745])
	says(d._hint(), "SABLE D/F listens on 3750", "it says so once Sable has answered, too")


## The button that puts a sheet away does nothing else, however long it's held.
func sheets() -> void:
	for c in ["x", "a", "up", "b"]:
		await start("storm")
		check(g.orders.visible, "the orders are up")
		hold(c, true)
		await frames(60)
		check(not g.orders.visible and g.mode == "pilot" and not b.gear_up and b.harm == 0 and b.throttle == 0.0 and g.local_brakes() == Vector2.ZERO,
			"%s puts the orders away, and only that" % c)
		hold(c, false)
		await frames()
	await pick("orders")
	check(g.orders.visible and g.guide.mode == "", "the orders come out in place of the list")
	await press("b")
	# The list can be opened from the keyboard and worked from the pad.
	await key(KEY_F1)
	check(g.guide.mode == "list" and not g.sticks.on_pad, "F1 lists the actions")
	hold("up", true)
	await frames(20)
	hold("up", false)
	check(b.throttle == 0.0, "the D-pad moves along it and not the throttles")
	axis(JOY_AXIS_TRIGGER_RIGHT, 0.45)
	await frames()
	check(g.sticks.value("yaw") == 0.0, "nor does a trigger move the rudder")
	axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await press("b")
	check(g.guide.mode == "", "B closes it")
	axis(JOY_AXIS_TRIGGER_RIGHT, 0.3)
	await frames()
	await press("menu")
	axis(JOY_AXIS_TRIGGER_RIGHT, 0.7)
	await frames()
	check(is_equal_approx(g.sticks.value("yaw"), 0.7), "but rudder that was already on stays under the pilot's finger")
	axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await press("b")
	# Nor does looking at the list count as having seen the picture.
	await key(KEY_V)
	await key(KEY_V)
	g.guide.shown = false
	await press("menu")
	check(g.guide.mode == "list", "Menu lists the actions, even as the first button pressed")
	await press("menu")
	await frames()
	check(g.guide.mode == "picture", "and then the picture comes up")
	await press("b")
	# At the table the triggers turn a wheel, and a click of it puts the orders away.
	await sit(g.NAV)
	g.perform("orders")
	await frames()
	var metres: float = g.desk.chart.metres
	axis(JOY_AXIS_TRIGGER_RIGHT, 0.45)
	await frames(20)
	check(g.orders.visible, "a trigger half way down leaves the orders where they are")
	axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await frames(40)
	check(not g.orders.visible and g.desk.chart.metres == metres, "all the way down it puts them away, and doesn't zoom the chart behind")
	axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await frames()


## Controls the player has moved. Each prompt names the new place, and the old one stops working.
func moved() -> void:
	var s = g.sticks
	await start("runway")
	await press("y")
	await press("y")
	s.names[5] = PEDALS
	s.bound = {"brake": [PEDALS, "axis", 1, 1.0, -1.0], "yaw": [PEDALS, "axis", 2, 1.0, 0.0]}
	check(plain("{brakes} brakes") == "[Axis 2] brakes", "the prompt names the pedal: " + plain("{brakes} brakes"))
	check(plain("{rudder_left}{rudder_right} rudder") == "[Axis 3] rudder", "once, if it does both: " + plain("{rudder_left}{rudder_right} rudder"))
	says(plain("{power_up} throttles"), "up", "the D-pad still works the throttles, and says so")
	s.bound = {"flaps_up": [s.model(PAD), "button", JOY_BUTTON_DPAD_UP, 1.0, 0.0]}
	hold("up", true)
	await frames(10)
	hold("up", false)
	await frames()
	check(b.throttle == 0.0, "a button given another job stops doing its old one")
	s.bound = {"gear": [s.model(PAD), "button", JOY_BUTTON_LEFT_SHOULDER, 1.0, 0.0]}
	check(s.row_at("ground", "lb")[0] == "gear" and s.row_at("chart", "lb")[0] == "call" and s.row_at("radio", "lb")[0] == "fine_down", "but only in the pilot's seat")
	s.bound = {"fire": [s.model(PAD), "button", JOY_BUTTON_RIGHT_SHOULDER, 1.0, 0.0]}
	check(s.row_at("nose", "rb")[0] == "fire" and s.row_at("ground", "rb")[0] == "trim_up", "RB fires and no longer drops a bomb, but still trims")
	s.bound = {}
	s.learn("gear")
	axis(JOY_AXIS_LEFT_Y, 1.0)
	await frames()
	axis(JOY_AXIS_LEFT_Y, 0.0)
	await frames()
	check(s.learning == "gear" and s.bound.is_empty(), "the gear can't be put on a stick")
	await press("lb")
	check(s.learning == "" and s.bound.gear[1] == "button", "only on a button")
	s.learn("roll")
	await press("x")
	check(s.learning == "roll" and not s.bound.has("roll"), "and banking can't be put on a button")
	says(s.describe("roll"), "Menu: leave it as it was", "the assign screen says how to back out")
	await press("menu")
	check(s.learning == "" and g.guide.mode == "", "and Menu does that")
	await key(KEY_V)
	await key(KEY_V)
	s.learn("roll")
	says(s.describe("roll"), "Esc: leave it as it was", "on a keyboard too")
	await key(KEY_ESCAPE)
	check(s.learning == "", "Esc does it there")
	s.learning = ""
	s.bound = {}
	# Without the pedals, the pad's own controls do the job again. (Not by the name of a real set,
	# which may well be plugged in.)
	await press("rs")
	await press("rs")
	s.names[5] = "Check pedals"
	s.bound = {"brake": ["Check pedals", "axis", 1, 1.0, -1.0]}
	hold("a", true)
	await frames()
	check(g.local_brakes() == Vector2.ZERO, "with pedals for the brakes, A leaves them alone")
	hold("a", false)
	await frames()
	s.names.erase(5)
	check(plain("{brakes} brakes") == "[A] brakes", "with the pedals unplugged the prompt says A: " + plain("{brakes} brakes"))
	hold("a", true)
	await frames()
	check(g.local_brakes() == Vector2.ONE, "and A brakes")
	hold("a", false)
	s.bound = {}


## The pad is unplugged, or its battery dies, with buttons down. The system says they are up, but only
## once it has forgotten what the device was.
func gone(down: Array) -> void:
	g.sticks.pads[PAD] = false
	for c in down:
		hold(c, false)
	Input.joy_connection_changed.emit(PAD, false)
	await frames()


func unplugged() -> void:
	var r = g.radio
	await start("storm")
	await press("b")
	await sit(g.RADIO)
	await press("ls")
	hold("rs", true)
	await frames()
	check(r.key_at >= 0, "key down")
	await gone(["rs"])
	check(r.key_at < 0, "losing the pad lets go of the key")
	check(not g.sticks.on_pad, "and the prompts go back to keys")
	g.radio_desk.send(false)
	g.sticks.pads[PAD] = true
	hold("right", true)
	await frames(40)
	await gone(["right"])
	var kc: int = r.kc
	await frames(60)
	check(r.kc == kc, "nor does the set go on tuning itself")
	g.sticks.holding = []
	g.sticks.pads[PAD] = true
	g.perform("key")
	await frames()
	Input.joy_connection_changed.emit(5, false)
	await frames()
	check(r.key_at >= 0, "losing something else leaves a key put down from the list alone")
	await press("up")
	await gone([])
	check(r.key_at < 0, "but nobody can choose it again without the pad, so that lifts it")
	g.radio_desk.send(false)
	g.sticks.pads[PAD] = true
	await sit(4)
	hold("lt", true)
	await frames()
	check(g.zoom, "looking closer")
	await gone([])   # a trigger says nothing at all as it goes
	check(not g.zoom, "losing the pad looks away again")
	g.zoom = false
	g.sticks.pads[PAD] = true
	hold("lt", false)
	await press("menu")
	check(g.guide.mode == "list", "and it works again once it's back")
	await press("menu")


## Wherever the player was when the aircraft was lost, the screen offers only what works there.
func wrecked() -> void:
	for place in [-1, 0, 1, 4, g.NAV, g.RADIO]:
		await start("cruise")
		if place < 0:
			g.leave_station()
			g._place_at(g.STATIONS[4].exit, 0.0)
			await frames()
			check(g.near >= 0, "standing beside a gun")
		elif place > 0:
			await sit(place)
		await key(KEY_F5)
		g.net.lost("Checking.")
		await frames()
		g.glyphs.said.clear()
		await frames()
		check(not g.glyphs.said.is_empty(), "the lost screen says something")
		for text in g.glyphs.said:
			check(not text.contains("capture the mouse"), "from '%s' the lost screen asks for the mouse" % g.mode)
			for part in text.split("{").slice(1):
				var name: String = part.get_slice("}", 0)
				check(Seats.has("lost", name), "from '%s' the lost screen offers {%s}, which does nothing" % [g.mode, name])
	await start("cruise")
	await press("y")
	await press("y")


func lost() -> void:
	g.net.lost("Checking.")
	await frames()
	check(g.seat() == "lost", "the lost screen")
	says(plain(g.hints_text()), "[Menu] fly again", "it says how to go on")
	check(not g.hints_text().contains("fire"), "and not how to fire a gun: " + g.hints_text())
	await point_at(g.over_btn.get_global_rect().get_center())
	await press("a")
	check(not g.dead and g.started, "point at Fly again")
	g.net.lost("Checking.")
	await frames()
	await press("menu")
	check(not g.dead and g.started, "or press Menu")
	await press("menu")
	await press("up")   # the last line ends the flight, and asks twice
	check(g.guide.choices()[g.guide.pick][0] == "end", "the list wraps round to its last line")
	await press("a")
	check(g.started, "once only warns")
	await press("a")
	check(not g.started, "twice ends the flight")
	await start("cruise")
	g.net.lost("Checking.")
	await frames()
	await press("b")
	check(g.started, "a tap on B stays")
	await press("b", true)
	check(not g.started, "holding it goes back to the title")


## Four engines with nothing but the pad.
func cold() -> void:
	await start("cold")
	g._key(KEY_V)
	says(plain(g.landing.coach()), "Menu", "the coach says where the starters are")
	await press("menu")
	for n in 4:
		var rows: Array = g.guide.choices()
		while rows[g.guide.pick][0] != "start%d" % (n + 1):
			await press("down")
		await press("a")
		await frames(560)
		await press("a")
		await frames(20)
		check(b.engines_alive() == n + 1, "engine %d starts from the list" % (n + 1))
	await press("b")
