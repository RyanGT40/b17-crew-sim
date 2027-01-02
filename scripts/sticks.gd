extends RefCounted
## Joysticks and gamepads. Values are kept from the events rather than polled, so a control
## does nothing until it is first moved: a throttle left forward on the desk can't open the
## engines by itself. Assignments are saved in user://sticks.cfg, by device model.
##
## A gamepad's buttons are laid out in seats.gd. A flight stick gets the usual layout. Anything
## else, such as a wheel or pedals, does nothing until the player assigns it.
##
## A press belongs to whatever was on screen when it was made. If that was a menu or a sheet of
## paper, the control does nothing else until it has been let go.
const Seats = preload("res://scripts/seats.gd")
const FILE := "user://sticks.cfg"
const DEAD := 0.12
const TURN := 900.0    # pointer pixels a second at full deflection, for looking and aiming
const HOLD := 0.45     # seconds, for the buttons that have to be held

## What can be assigned to something that moves, and the movement to make while assigning it.
const AXES := {"roll": "Push the stick to the RIGHT", "pitch": "Pull the stick BACK", "yaw": "Press the RIGHT rudder pedal, or twist right",
	"throttle": "Push the throttle fully FORWARD", "brake": "Press the brake pedal, or a button", "fire": "Press a button, or pull a trigger"}
const LABELS := {"roll": "Bank", "pitch": "Pitch", "yaw": "Rudder", "throttle": "Throttle", "brake": "Wheel brakes",
	"fire": "Fire", "view": "Change view", "gear": "Landing gear", "flaps_down": "Flaps down", "flaps_up": "Flaps up"}
const SWITCHES := ["view", "gear", "flaps_down", "flaps_up"]
const STICKS := ["roll", "pitch", "yaw", "throttle"]   # no use on a button
## The rows of seats.gd that each works, where they aren't called the same.
const TAKES := {"roll": ["stick"], "pitch": ["stick"], "yaw": ["rudder_left", "rudder_right"], "throttle": ["power_up", "power_down"],
	"brake": ["brakes"]}

const BUTTONS := {JOY_BUTTON_A: "a", JOY_BUTTON_B: "b", JOY_BUTTON_X: "x", JOY_BUTTON_Y: "y",
	JOY_BUTTON_LEFT_SHOULDER: "lb", JOY_BUTTON_RIGHT_SHOULDER: "rb", JOY_BUTTON_BACK: "view", JOY_BUTTON_START: "menu",
	JOY_BUTTON_LEFT_STICK: "ls", JOY_BUTTON_RIGHT_STICK: "rs", JOY_BUTTON_DPAD_UP: "up", JOY_BUTTON_DPAD_DOWN: "down",
	JOY_BUTTON_DPAD_LEFT: "left", JOY_BUTTON_DPAD_RIGHT: "right"}
const TRIGGERS := {JOY_AXIS_TRIGGER_LEFT: "lt", JOY_AXIS_TRIGGER_RIGHT: "rt"}
## The buttons as each maker prints them.
const PRINTED := {
	"xbox": {"a": "A", "b": "B", "x": "X", "y": "Y", "lb": "LB", "rb": "RB", "lt": "LT", "rt": "RT", "view": "View", "menu": "Menu"},
	"sony": {"a": "Cross", "b": "Circle", "x": "Square", "y": "Triangle", "lb": "L1", "rb": "R1", "lt": "L2", "rt": "R2", "view": "Create", "menu": "Options"},
	"nintendo": {"a": "B", "b": "A", "x": "Y", "y": "X", "lb": "L", "rb": "R", "lt": "ZL", "rt": "ZR", "view": "−", "menu": "+"},
}
const FLIGHT := ["stick", "flight", "hotas", "t.16000", "t16000", "x52", "x55", "x56", "warthog", "extreme 3d", "attack 3", "attack3",
	"force 3d", "freedom 2", "sidewinder precision", "sidewinder force", "airbus", "cougar", "gladiator", "vkb", "virpil", "vpc", "yoke"]
const NOT_FLIGHT := ["pedal", "rudder", "throttle", "quadrant", "wheel", "shifter", "handbrake", "panel", "fanatec"]

var bound := {}        # action -> [device model, "axis" or "button", index, sign, where it rests]
var axes := {}         # [device, axis] -> value
var buttons := {}      # [device, button] -> held. A gamepad's triggers are here too, by name
var lever := -1.0      # where the throttle was last put, -1 while something else has it
var learning := ""     # the action waiting for a movement
var on_pad := false    # prompts show the gamepad's buttons: it was used last
var pad := -1          # which one
var here := ""         # the seat the player is in
var pressed := ""      # the gamepad control this event pressed, whatever it means here
var released := ""
var spent := {}        # the controls that began to move for a menu or a sheet of paper, until they're let go
var holding := []      # the row whose button is being held down
var held := 0.0
var _by := ""          # and which control that is
var _rest := {}
var _makers := {}
var keep := not "-s" in OS.get_cmdline_args() and not "--script" in OS.get_cmdline_args()   # a scripted check must not touch the player's settings
var pads := {}         # for the checks: device -> true to treat it as a gamepad
var names := {}        # and device -> the name to give it


func _init() -> void:
	if keep:
		restore(FILE)


func restore(file: String) -> void:
	var f := ConfigFile.new()
	if f.load(file) != OK or not f.has_section("controls"):
		return
	for action in f.get_section_keys("controls"):
		var b = f.get_value("controls", action)
		if not LABELS.has(action) or not b is Array or not b.size() in [4, 5]:
			continue
		# Earlier versions let a switch be put on a stick, or the elevators on a button.
		if not action in (SWITCHES if b[1] == "axis" else STICKS):
			bound[action] = b


func model(device: int) -> String:
	if names.has(device):
		return names[device]
	return Input.get_joy_name(device) if Input.get_joy_name(device) != "" else "device %d" % device


func is_pad(device: int) -> bool:
	return pads.get(device, Input.is_joy_known(device))


func is_flight_stick(device: int) -> bool:
	var n := model(device).to_lower()
	return not is_pad(device) and FLIGHT.any(func(w): return n.contains(w)) and not NOT_FLIGHT.any(func(w): return n.contains(w))


## Whose names are printed on its buttons. Worked out once: the prompts ask on every frame.
func maker(device := pad) -> String:
	var n := model(device).to_lower()
	if not _makers.has(n):
		var vendor := str(Input.get_joy_info(device).get("vendor_id", "")) if device in Input.get_connected_joypads() else ""
		_makers[n] = "xbox"
		if vendor == "1356" or ["sony", "dualsense", "dualshock", "playstation", "ps4", "ps5"].any(func(w): return n.contains(w)):
			_makers[n] = "sony"
		elif vendor == "1406" or ["nintendo", "switch pro", "joy-con"].any(func(w): return n.contains(w)):
			_makers[n] = "nintendo"
	return _makers[n]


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


## Feeds in one event. Returns the name of the action it asks for in this seat, or "".
## seat: "" while a menu or a sheet of paper is in front, and has the buttons.
func event(ev: InputEvent, seat: String) -> String:
	pressed = ""
	released = ""
	if seat != "":
		here = seat
	if ev is InputEventJoypadMotion:
		return _moved(ev, seat)
	var id := [ev.device, ev.button_index]
	# By the time the buttons of an unplugged gamepad come up, the system has forgotten what it was.
	var known: bool = is_pad(ev.device) or ev.device == pad and not ev.pressed and buttons.get(id, false)
	buttons[id] = ev.pressed
	if learning != "":
		if ev.pressed and known and ev.button_index == JOY_BUTTON_START:
			learning = ""   # never mind
		elif ev.pressed and not learning in STICKS:
			_assign([model(ev.device), "button", ev.button_index, 1.0, 0.0])
		return ""
	if known and BUTTONS.has(ev.button_index):
		if ev.pressed:
			_used(ev.device)
		_claim(BUTTONS[ev.button_index], ev.pressed, seat)
		return _press(BUTTONS[ev.button_index], ev.pressed, seat)
	if ev.pressed and seat in ["air", "ground"]:
		for action in SWITCHES:
			var b := _binding(action, ev.device)
			if not b.is_empty() and b[1] == "button" and b[2] == ev.button_index:
				return action
	return ""


func _moved(ev: InputEventJoypadMotion, seat: String) -> String:
	var id := [ev.device, ev.axis]
	var v: float = ev.axis_value
	var was: float = axes.get(id, 0.0)
	axes[id] = v
	if learning != "":
		# A stick starts in the middle. A pedal or a lever may start at one end, and says
		# nothing until it first moves, so its first word tells where it was resting.
		if not _rest.has(id):
			_rest[id] = signf(v) if absf(v) > 0.8 else 0.0
		if absf(v - _rest[id]) > 0.6 and AXES.has(learning):
			_assign([model(ev.device), "axis", ev.axis, signf(v - _rest[id]), _rest[id] if absf(_rest[id]) > 0.8 else 0.0])
		return ""
	var b := _binding("throttle", ev.device)
	if not b.is_empty() and b[1] == "axis" and b[2] == ev.axis and absf(v - was) > 0.002:
		lever = clampf((v * b[3] + 1.0) / 2.0, 0.0, 1.0)
	if not is_pad(ev.device):
		return ""
	if absf(v) > 0.4:
		_used(ev.device)
	if TRIGGERS.has(ev.axis):
		if (v > DEAD) != (was > DEAD):
			_claim(TRIGGERS[ev.axis], v > DEAD, seat)
		# Pressed from half way down, until it's nearly back.
		var trigger := [ev.device, TRIGGERS[ev.axis]]
		var down: bool = buttons.get(trigger, false)
		var on: bool = v > (0.2 if down else 0.5)
		if on != down:
			buttons[trigger] = on
			return _press(trigger[1], on, seat)
	return ""


func _used(device: int) -> void:
	on_pad = true
	pad = device


## A control belongs to whatever is in front as it starts to move, until it's let go. A trigger starts
## long before it counts as pressed: the first half of a pull would turn the rudder, or fire a round.
func _claim(control: String, on: bool, seat: String) -> void:
	if on and seat == "":
		spent[control] = true
	else:
		spent.erase(control)


func _press(control: String, on: bool, seat: String) -> String:
	if not on:
		released = control
		if control == _by:
			holding = []
		return ""
	pressed = control
	if seat == "":
		return ""
	var row := row_at(seat, control)
	if row.is_empty():
		return ""
	if Seats.holds(row) or Seats.repeats(row):
		holding = row
		held = 0.0
		_by = control
		if Seats.holds(row):
			return ""
	return row[0]


## Every frame. Returns the action whose button has now been held long enough, or repeats.
func wait(dt: float) -> String:
	if holding.is_empty():
		return ""
	var before := held
	held += dt
	if Seats.holds(holding):
		if held < HOLD:
			return ""
		var name: String = holding[0]
		holding = []
		return name
	return holding[0] if held > HOLD and int(held * 12.0) != int(before * 12.0) else ""


## The device has gone, or its battery has. Lets go of all of it, and returns the controls that were down.
func unplug(device: int) -> Array:
	var down := []
	for id in buttons.keys():
		if id[0] == device:
			var control = BUTTONS.get(id[1], id[1])
			if buttons[id] and control is String:
				down.append(control)
			buttons.erase(id)
	for id in axes.keys():
		if id[0] == device:
			axes.erase(id)
	if device == pad:
		on_pad = false
		holding = []
		spent.clear()
	return down


# --- what works what ------------------------------------------------------------------------

## An assignment counts while its device is there. Without it, the usual control does the job.
func _put(action: String) -> Array:
	if bound.has(action):
		for d in names.keys() + Array(Input.get_connected_joypads()):
			if model(d) == bound[action][0]:
				return bound[action]
	return []


## What to call something the player has assigned: by the gamepad's own name if it's on the pad in use.
func _name(b: Array) -> String:
	if pad >= 0 and b[0] == model(pad):
		var control: String = BUTTONS.get(b[2], "") if b[1] == "button" else TRIGGERS.get(b[2], "")
		if control != "":
			return control
	return "%s %d" % ["Axis" if b[1] == "axis" else "Button", b[2] + 1]


func _works_in(action: String, seat: String) -> bool:
	return TAKES.get(action, [action]).any(func(n): return Seats.has(seat, n))


## A control the player has given another job loses its usual one, in the seats where it has the other.
func _given_away(control: String, seat: String) -> bool:
	for action in bound:
		var b := _put(action)
		if not b.is_empty() and _name(b) == control and _works_in(action, seat):
			return true
	return false


## The controls that work a row of seats.gd in this seat, for someone with a gamepad in their hands.
## Empty if there's none.
func controls_of(row: Array, seat: String) -> Array:
	var out := []
	var actions: Array = LABELS.keys().filter(func(a): return row[0] in TAKES.get(a, [a]))
	for action in actions if actions else [""]:
		var b := _put(action)
		var control: String = _name(b) if b else "" if _given_away(row[1], seat) else row[1]
		if control != "" and not control in out:
			out.append(control)
	return out


## The row a gamepad control works in this seat, allowing for what the player has moved.
func row_at(seat: String, control: String) -> Array:
	for r in Seats.rows(seat):
		if control in controls_of(r, seat):
			return r
	return []


## What the player has put on something other than the buttons of the pad in use.
func elsewhere() -> Array:
	return LABELS.keys().filter(func(a): return not _put(a).is_empty() and not _name(_put(a)) in BUTTONS.values() + TRIGGERS.values())


func printed(control: String) -> String:
	return PRINTED[maker()].get(control, control)


func _assign(b: Array) -> void:
	bound[learning] = b
	learning = ""
	save()


## The player's own choice, or for a flight stick the usual layout.
func _binding(action: String, device: int) -> Array:
	var b := _put(action)
	if not b.is_empty():
		return b if b[0] == model(device) else []
	if not is_flight_stick(device):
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


func _travel(b: Array, v: float) -> float:
	# A pedal goes from its rest at one end to the other, not from the middle.
	if b.size() > 4 and absf(b[4]) > 0.8:
		return absf(v - b[4]) / 2.0
	return v * b[3]


## How far down a gamepad's button or trigger is, 0 to 1, while it has its usual job.
func _push(device: int, control: String) -> float:
	if spent.has(control) or _given_away(control, here):
		return 0.0
	if control in TRIGGERS.values():
		var v: float = axes.get([device, TRIGGERS.find_key(control)], 0.0)
		return v if v > DEAD else 0.0
	return float(buttons.get([device, BUTTONS.find_key(control)], false))


func _tilt(device: int, axis: int) -> float:
	for action in bound:
		var b := _put(action)
		if not b.is_empty() and b[0] == model(device) and b[1] == "axis" and b[2] == axis and _works_in(action, here):
			return 0.0
	return _shape(axes.get([device, axis], 0.0))


## -1 to 1. The strongest of whatever works it.
func value(action: String) -> float:
	var best := 0.0
	var moved := not _put("throttle" if action == "power" else action).is_empty()
	for d in _devices():
		var b := _binding(action, d)
		var v := 0.0
		if not b.is_empty():
			if spent.has(_name(b)):
				continue
			if b[1] == "button":
				v = float(buttons.get([d, b[2]], false))
			elif axes.has([d, b[2]]):
				v = _shape(_travel(b, axes[[d, b[2]]]))
		elif is_pad(d) and not moved:
			match action:
				"roll", "move_x": v = _tilt(d, JOY_AXIS_LEFT_X)
				"pitch", "move_y": v = _tilt(d, JOY_AXIS_LEFT_Y)
				"look_x": v = _tilt(d, JOY_AXIS_RIGHT_X)
				"look_y": v = _tilt(d, JOY_AXIS_RIGHT_Y)
				"yaw", "zoom": v = _push(d, "rt") - _push(d, "lt")
				"closer": v = _push(d, "lt")
				"fire": v = _push(d, "rt")
				"brake": v = _push(d, "a")
				"power": v = _push(d, "up") - _push(d, "down")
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


func buzz(strength: float, secs: float) -> void:
	if on_pad and pad >= 0:
		Input.start_joy_vibration(pad, clampf(strength, 0.0, 1.0), clampf(strength * 0.7, 0.0, 1.0), secs)


# --- the assignment screen -----------------------------------------------------------------

func describe(action: String) -> String:
	if learning == action:
		return "%s.  %s: leave it as it was" % [AXES.get(action, "Press a button"), printed("menu") if on_pad else "Esc"]
	if bound.has(action):
		var b: Array = bound[action]
		return "%s %d%s · %s" % ["Axis" if b[1] == "axis" else "Button", b[2] + 1, "" if b[1] == "button" else " +" if b[3] > 0 else " −", b[0].left(22)]
	for d in Input.get_connected_joypads():
		if is_flight_stick(d):
			var b := _binding(action, d)
			return "Not assigned" if b.is_empty() else "%s %d" % ["Axis" if b[1] == "axis" else "Button", b[2] + 1]
	for d in Input.get_connected_joypads():
		if is_pad(d):
			var p: Dictionary = PRINTED[maker(d)]
			return {"roll": "Left stick", "pitch": "Left stick", "yaw": "%s and %s" % [p.lt, p.rt], "throttle": "D-pad up and down",
				"brake": p.a, "fire": p.rt, "view": p.y, "gear": "Hold %s" % p.x, "flaps_down": "D-pad right", "flaps_up": "D-pad left"}[action]
	return "Not assigned"


## What is plugged in, and what the game will do with it.
func connected() -> String:
	var out := []
	for d in Input.get_connected_joypads():
		var state := "ready"
		if not is_pad(d) and not is_flight_stick(d):
			state = "in use" if bound.values().any(func(b): return b[0] == model(d)) else "not used until you assign it below"
		out.append("%s: %s" % [model(d), state])
	return "\n".join(out) if out else "Nothing is plugged in."
