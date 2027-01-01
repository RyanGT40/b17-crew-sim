## The title screen, the card shown when the aircraft is lost, and the joystick and gamepad
## card, with the graphics setting on the title screen. The controls they make belong to the
## game node, which other scripts and the checks read them from.
const Flights = preload("res://scripts/flights.gd")
const Sticks = preload("res://scripts/sticks.gd")

var g
## Local only. A check or tour must never change the player's settings. Command-line overrides
## are for comparing the same flight on different hardware.
const QUALITY := ["Low", "Medium", "High", "Ultra"]
const GRAPHICS_FILE := "user://graphics.cfg"
var _graphics: Button
var _quality := 2
var _save_quality := false


func build(layer: CanvasLayer) -> void:
	var title_font = SystemFont.new()
	title_font.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Arial"])
	title_font.font_weight = 700
	var ink = Color("15181b")
	var card = StyleBoxFlat.new()
	card.bg_color = Color("e4e7ea")
	card.border_color = Color("1f3b66")
	card.border_width_top = 6
	card.set_content_margin_all(30)
	card.set_corner_radius_all(4)

	var button = func(text: String, primary: bool, on_press: Callable) -> Button:
		var sb = StyleBoxFlat.new()
		sb.bg_color = Color("b8322a") if primary else Color("1f3b66")
		sb.set_content_margin_all(12)
		sb.set_corner_radius_all(3)
		var sh = sb.duplicate()
		sh.bg_color = sb.bg_color.lightened(0.12)
		var b = Button.new()
		b.text = text
		b.add_theme_font_override("font", title_font)
		b.add_theme_font_size_override("font_size", 20)
		for k in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(k, sb if k == "normal" else sh)
		b.add_theme_color_override("font_color", Color.WHITE)
		b.add_theme_color_override("font_hover_color", Color.WHITE)
		b.add_theme_color_override("font_pressed_color", Color.WHITE)
		b.add_theme_color_override("font_focus_color", Color.WHITE)
		b.pressed.connect(on_press)
		return b

	var label = func(text: String, size: int) -> Label:
		var l = Label.new()
		l.text = text
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(430, 0)
		l.add_theme_font_size_override("font_size", size)
		l.add_theme_color_override("font_color", ink)
		return l

	var make_card = func(title: String) -> Array:
		var root = Control.new()
		root.set_anchors_preset(Control.PRESET_FULL_RECT)
		root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(root)
		var pc = PanelContainer.new()
		pc.add_theme_stylebox_override("panel", card)
		pc.position = Vector2(64, 150)
		root.add_child(pc)
		var vb = VBoxContainer.new()
		vb.add_theme_constant_override("separation", 14)
		pc.add_child(vb)
		var t = Label.new()
		t.text = title
		t.add_theme_font_override("font", title_font)
		t.add_theme_font_size_override("font_size", 54)
		t.add_theme_color_override("font_color", Color("1f3b66"))
		vb.add_child(t)
		return [root, vb]

	var r = make_card.call("B-17 Crew Sim")
	g.intro = r[0]
	g.intro.get_child(0).position.y = 48
	var vb: VBoxContainer = r[1]
	vb.add_child(label.call("Fly the B-17, plot a course, keep radio watch or man a gun. Up to six players share one bomber. Leave your seat and walk to the next station.", 17))
	g.picker = OptionButton.new()
	g.picker.name = "Flights"
	g.picker.add_theme_font_size_override("font_size", 18)
	g.picker.custom_minimum_size = Vector2(430, 44)
	for id in Flights.LIST:
		g.picker.add_item(Flights.LIST[id].name)
		g.picker.set_item_metadata(g.picker.item_count - 1, id)
	g.picker.item_selected.connect(func(i): g.choose(g.picker.get_item_metadata(i)))
	g.picker.get_popup().window_input.connect(g.inputs.in_list)
	g.picker.get_popup().about_to_popup.connect(func():
		if g.sticks.on_pad:   # begin at the flight already chosen
			g.picker.get_popup().set_focused_item.call_deferred(g.picker.selected))
	Input.joy_connection_changed.connect(g.inputs.on_joystick)
	vb.add_child(g.picker)
	g.about = label.call("", 15)
	g.about.custom_minimum_size.y = 40
	vb.add_child(g.about)
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.add_child(button.call("Fly solo", true, func(): g.start_game()))
	row.add_child(button.call("Host a crew", false, g._on_host))
	var graphics: Button = button.call("", false, _cycle_quality)
	graphics.name = "Graphics"
	graphics.add_theme_font_size_override("font_size", 17)
	graphics.tooltip_text = "Change cloud detail and anti-aliasing on this computer. The weather stays the same."
	row.add_child(graphics)
	_setup_quality(graphics)
	vb.add_child(row)
	var jrow = HBoxContainer.new()
	jrow.add_theme_constant_override("separation", 10)
	g.ip_edit = LineEdit.new()
	g.ip_edit.text = "127.0.0.1"
	g.ip_edit.placeholder_text = "Host's IP address"
	g.ip_edit.custom_minimum_size = Vector2(220, 44)
	g.ip_edit.add_theme_font_size_override("font_size", 17)
	jrow.add_child(g.ip_edit)
	jrow.add_child(button.call("Join a crew", false, g._on_join))
	vb.add_child(jrow)
	var lrow = HBoxContainer.new()
	lrow.add_theme_constant_override("separation", 10)
	var tutorial: Button = button.call("Navigator tutorial", false, g._start_lesson)
	tutorial.name = "NavigatorTutorial"
	lrow.add_child(tutorial)
	lrow.add_child(button.call("Joystick / gamepad", false, func(): show_controls(true)))
	vb.add_child(lrow)
	g.status = label.call("Hosting uses UDP port %d. On a home network, players join with the host's local IP address; over the internet the host must forward that port." % g.net.PORT, 14)
	vb.add_child(g.status)

	r = make_card.call("Aircraft lost")
	g.over = r[0]
	g.over_text = label.call("", 17)
	r[1].add_child(g.over_text)
	g.over_btn = button.call("Fly again", true, func(): g.net.restart())
	g.over_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	r[1].add_child(g.over_btn)
	g.over.visible = false

	r = make_card.call("Joystick / gamepad")
	g.controls = r[0]
	g.controls.get_child(0).position.y = 48
	r[1].add_theme_constant_override("separation", 5)
	g.devices = label.call("", 15)
	r[1].add_child(g.devices)
	r[1].add_child(label.call("A gamepad works as it is: its buttons are named on screen as you play. To change a control, press Set and make the movement shown.", 15))
	for action in Sticks.LABELS:
		var line = HBoxContainer.new()
		var title = label.call(Sticks.LABELS[action], 16)
		title.custom_minimum_size = Vector2(120, 0)
		var state = label.call("", 14)
		state.custom_minimum_size = Vector2(250, 0)
		var pick: Button = button.call("Set", false, func(): g.sticks.learn(action))
		for k in ["normal", "hover", "pressed", "focus"]:
			var tight = pick.get_theme_stylebox(k).duplicate()
			tight.set_content_margin_all(4)
			pick.add_theme_stylebox_override(k, tight)
		pick.add_theme_font_size_override("font_size", 15)
		pick.custom_minimum_size = Vector2(60, 0)
		for node in [title, state, pick]:
			line.add_child(node)
		r[1].add_child(line)
		g._control_rows[action] = state
	var crow = HBoxContainer.new()
	crow.add_theme_constant_override("separation", 10)
	crow.add_child(button.call("Done", true, func(): show_controls(false)))
	crow.add_child(button.call("Back to defaults", false, func(): g.sticks.forget()))
	r[1].add_child(crow)
	g.controls.visible = false
	g.choose("cruise" if g.tour != "" else "runway")


func show_controls(open: bool) -> void:
	g.sticks.learning = ""
	g.devices.text = g.sticks.connected()
	g.controls.visible = open
	g.intro.visible = not open


func _setup_quality(button: Button) -> void:
	_graphics = button
	_save_quality = g.tour.is_empty() and not "-s" in OS.get_cmdline_args() and not "--script" in OS.get_cmdline_args()
	var config := ConfigFile.new()
	if _save_quality and config.load(GRAPHICS_FILE) == OK:
		var saved = config.get_value("display", "quality", "High")
		if saved in QUALITY:
			_quality = QUALITY.find(saved)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--quality="):
			var name := arg.trim_prefix("--quality=").capitalize()
			if name in QUALITY:
				_quality = QUALITY.find(name)
	_apply_quality()


func _cycle_quality() -> void:
	_quality = (_quality + 1) % QUALITY.size()
	_apply_quality()
	if _save_quality:
		var config := ConfigFile.new()
		config.set_value("display", "quality", QUALITY[_quality])
		if config.save(GRAPHICS_FILE) != OK:
			g.status.text = "Couldn't save graphics settings. This choice lasts until you quit."


func _apply_quality() -> void:
	_graphics.text = "Graphics: " + QUALITY[_quality]
	g.get_viewport().msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_4X][_quality]
	g.storm.set_quality(_quality)
