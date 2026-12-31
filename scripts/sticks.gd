extends RefCounted
## Joysticks and gamepads. Values are kept from the events rather than polled, so a control
## does nothing until it is first moved: a throttle left forward on the desk can't open the
## engines by itself. Assignments are saved in user://sticks.cfg, by device model.
const FILE := "user://sticks.cfg"
const DEAD := 0.12
const TURN := 900.0    # pointer pixels a second at full deflection, for looking and aiming

## What can be assigned, with the movement to make while assigning it.
const AXES := {"roll": "Push the stick to the RIGHT", "pitch": "Pull the stick BACK", "yaw": "Press the RIGHT rudder pedal, or twist right",
	"throttle": "Push the throttle fully FORWARD", "brake": "Press the brakes"}
const LABELS := {"roll": "Bank", "pitch": "Pitch", "yaw": "Rudder", "throttle": "Throttle", "brake": "Wheel brakes",
	"fire": "Fire", "view": "Change view", "gear": "Landing gear", "flaps_down": "Flaps down", "flaps_up": "Flaps up"}
const KEYS := {"view": KEY_V, "gear": KEY_G, "flaps_down": KEY_BRACKETRIGHT, "flaps_up": KEY_BRACKETLEFT}

## A gamepad's buttons stand in for keys. Sticks and triggers are read below.
const PAD := {
	"pilot": {JOY_BUTTON_Y: KEY_V, JOY_BUTTON_X: KEY_G, JOY_BUTTON_B: KEY_X, JOY_BUTTON_DPAD_RIGHT: KEY_BRACKETRIGHT,
		JOY_BUTTON_DPAD_LEFT: KEY_BRACKETLEFT, JOY_BUTTON_LEFT_SHOULDER: KEY_COMMA, JOY_BUTTON_RIGHT_SHOULDER: KEY_PERIOD,
		JOY_BUTTON_BACK: KEY_T, JOY_BUTTON_START: KEY_H, JOY_BUTTON_LEFT_STICK: KEY_L, JOY_BUTTON_RIGHT_STICK: KEY_K},
	"walk": {JOY_BUTTON_A: KEY_E},
	"gun": {JOY_BUTTON_B: KEY_X, JOY_BUTTON_Y: KEY_N, JOY_BUTTON_RIGHT_SHOULDER: KEY_B, JOY_BUTTON_X: KEY_A, JOY_BUTTON_A: KEY_SPACE},
	"nav": {JOY_BUTTON_B: KEY_X, JOY_BUTTON_Y: KEY_V},
	"radio": {JOY_BUTTON_B: KEY_X, JOY_BUTTON_Y: KEY_V},
}

var bound := {}        # action -> [device model, "axis" or "button", index, sign]
var axes := {}         # [device, axis] -> value
var buttons := {}      # [device, button] -> held
var lever := -1.0      # where the throttle was last put, -1 while something else has it
var learning := ""     # the action waiting for a movement
var _rest := {}
var keep := not "-s" in OS.get_cmdline_args()   # a scripted check must not touch the player's settings
var pads := {}         # for the checks: device -> true to treat it as a gamepad


func _init() -> void:
	var f := ConfigFile.new()
	if keep and f.load(FILE) == OK:
		for action in f.get_section_keys("controls") if f.has_section("controls") else []:
			var b = f.get_value("controls", action)
			if LABELS.has(action) and b is Array and b.size() == 4:
				bound[action] = b


static func model(device: int) -> String:
	return Input.get_joy_name(device) if Input.get_joy_name(device) != "" else "device %d" % device


func is_pad(device: int) -> bool:
	return pads.get(device, Input.is_joy_known(device))


func save() -> void:
	var f := ConfigFile.new()
	for action in bound:
		f.set_value("controls", action, bound[action])
	if keep:
		f.save(FILE)


func learn(action: String) -> void:
	learning = action
	_rest = axes.duplicate()


func forget() -> void:
	bound.clear()
	learning = ""
	lever = -1.0
	save()


## Feeds in one event. Returns the key it stands for in this mode, or KEY_NONE.
func event(ev: InputEvent, mode: String) -> Key:
	if ev is InputEventJoypadMotion:
		var id := [ev.device, ev.axis]
		var was: float = axes.get(id, 0.0)
		axes[id] = ev.axis_value
		if learning != "":
			# A lever may start anywhere, a stick or a pedal in the middle.
			if absf(ev.axis_value - _rest.get(id, 0.0)) > 0.6:
				_assign([model(ev.device), "axis", ev.axis, signf(ev.axis_value - _rest.get(id, 0.0))])
			elif not _rest.has(id):
				_rest[id] = ev.axis_value
			return KEY_NONE
		var b := _binding("throttle", ev.device)
		if not b.is_empty() and b[1] == "axis" and b[2] == ev.axis and absf(ev.axis_value - was) > 0.002:
			lever = clampf((ev.axis_value * b[3] + 1.0) / 2.0, 0.0, 1.0)
	elif ev is InputEventJoypadButton:
		buttons[[ev.device, ev.button_index]] = ev.pressed
		if learning != "":
			if ev.pressed:
				_assign([model(ev.device), "button", ev.button_index, 1.0])
			return KEY_NONE
		if not ev.pressed:
			return KEY_NONE
		for action in KEYS:
			var b := _binding(action, ev.device)
			if not b.is_empty() and b[1] == "button" and b[2] == ev.button_index:
				return KEYS[action]
		if is_pad(ev.device):
			return PAD.get(mode, {}).get(ev.button_index, KEY_NONE)
	return KEY_NONE


func _assign(b: Array) -> void:
	bound[learning] = b
	learning = ""
	save()


## The player's own choice, or for a plain joystick the usual layout.
func _binding(action: String, device: int) -> Array:
	if bound.has(action):
		return bound[action] if bound[action][0] == model(device) else []
	if is_pad(device):
		return []
	return {"roll": ["", "axis", 0, 1.0], "pitch": ["", "axis", 1, 1.0], "yaw": ["", "axis", 2, 1.0],
		"throttle": ["", "axis", 3, -1.0], "fire": ["", "button", 0, 1.0], "brake": ["", "button", 1, 1.0]}.get(action, [])


func _shape(v: float) -> float:
	var past := maxf(0.0, absf(v) - DEAD) / (1.0 - DEAD)
	return signf(v) * pow(past, 1.5)


func _devices() -> Array:
	var out := []
	for id in axes.keys() + buttons.keys():
		if not out.has(id[0]):
			out.append(id[0])
	return out


## -1 to 1. The strongest of whatever is assigned to it.
func value(action: String) -> float:
	var best := 0.0
	for d in _devices():
		var b := _binding(action, d)
		var v := 0.0
		if not b.is_empty():
			v = _shape(axes.get([d, b[2]], 0.0) * b[3]) if b[1] == "axis" else float(buttons.get([d, b[2]], false))
		elif is_pad(d) and not bound.has(action):
			match action:
				"roll": v = _shape(axes.get([d, JOY_AXIS_LEFT_X], 0.0))
				"pitch": v = _shape(axes.get([d, JOY_AXIS_LEFT_Y], 0.0))
				"yaw": v = axes.get([d, JOY_AXIS_TRIGGER_RIGHT], 0.0) - axes.get([d, JOY_AXIS_TRIGGER_LEFT], 0.0)
				"brake": v = float(buttons.get([d, JOY_BUTTON_A], false))
				"fire": v = axes.get([d, JOY_AXIS_TRIGGER_RIGHT], 0.0)
				"zoom": v = axes.get([d, JOY_AXIS_TRIGGER_LEFT], 0.0)
				"power": v = float(buttons.get([d, JOY_BUTTON_DPAD_UP], false)) - float(buttons.get([d, JOY_BUTTON_DPAD_DOWN], false))
				"move_x": v = _shape(axes.get([d, JOY_AXIS_LEFT_X], 0.0))
				"move_y": v = _shape(axes.get([d, JOY_AXIS_LEFT_Y], 0.0))
				"look_x": v = _shape(axes.get([d, JOY_AXIS_RIGHT_X], 0.0))
				"look_y": v = _shape(axes.get([d, JOY_AXIS_RIGHT_Y], 0.0))
		if absf(v) > absf(best):
			best = v
	return best


## Throttle movement for this tick, following a lever if one has been moved.
func power(throttle: float) -> float:
	var nudge := value("power")
	if nudge != 0.0:
		lever = -1.0
		return nudge
	return 0.0 if lever < 0.0 else clampf((lever - throttle) * 60.0 / 0.35, -1.0, 1.0)


func describe(action: String) -> String:
	if learning == action:
		return AXES.get(action, "Press a button")
	if not bound.has(action):
		return "Default"
	var b: Array = bound[action]
	return "%s %d%s" % ["Axis" if b[1] == "axis" else "Button", b[2] + 1, "" if b[1] == "button" else " +" if b[3] > 0 else " −"]
