extends RefCounted
## What every control does, seat by seat. The gamepad's buttons, the prompts on screen, the
## picture of the controller and the list of actions are all read from here, so a label can't
## disagree with its button.
##
## A row: name, gamepad control, the key it stands for, that key as printed, what it does, and
## "hold" where a slip would be costly or "repeat" where holding it should keep going.
## No control means it is only in the list. KEY_NONE is read as an axis, or handled by name.
const PILOT := [
	["look", "right_stick", KEY_NONE, "Mouse", "Look round"],
	["rudder_left", "lt", KEY_NONE, "Q", "Rudder left"],
	["rudder_right", "rt", KEY_NONE, "E", "Rudder right"],
	["power_up", "up", KEY_NONE, "R", "Open the throttles"],
	["power_down", "down", KEY_NONE, "F", "Close the throttles"],
	["flaps_up", "left", KEY_BRACKETLEFT, "[", "Flaps up a quarter"],
	["flaps_down", "right", KEY_BRACKETRIGHT, "]", "Flaps down a quarter"],
	["trim_down", "lb", KEY_COMMA, ",", "Trim nose down"],
	["trim_up", "rb", KEY_PERIOD, ".", "Trim nose up"],
	["gear", "x", KEY_G, "G", "Landing gear", "hold"],
	["view", "y", KEY_V, "V", "Cockpit or outside view"],
	["leave", "b", KEY_X, "X", "Leave the seat", "hold"],
	["lean", "rs", KEY_NONE, "Right-click", "Lean in to the panel"],
]
const POINTER := [
	["pointer", "left_stick", KEY_NONE, "Mouse", "Move the pointer"],
	["click", "a", KEY_NONE, "Click", "Click"],
]
const GUN := [
	["aim", "right_stick", KEY_NONE, "Mouse", "Aim"],
	["fine", "left_stick", KEY_NONE, "Arrows", "Aim slowly"],
	["fire", "rt", KEY_NONE, "Click", "Fire"],
	["zoom", "lt", KEY_NONE, "Right-click", "Look closer"],
	["leave", "b", KEY_X, "X", "Leave the gun"],
]
const EVERYWHERE := [
	["menu", "menu", KEY_F1, "F1", "List of actions"],
	["orders", "", KEY_TAB, "Tab", "Read the orders"],
	["picture", "", KEY_NONE, "", "Show what each button does"],
	["sound", "", KEY_M, "M", "Sound on or off"],
	["end", "", KEY_F10, "F10", "End the flight"],
]
const NAMES := {"title": "Title screen", "lost": "Aircraft lost", "ground": "Pilot, on the ground", "air": "Pilot, in flight",
	"walk": "On foot", "gun": "Gunner", "nose": "Bombardier's guns", "sight": "Norden sight", "chart": "Navigator's table",
	"window": "Navigator's window", "drift": "Drift meter", "compass": "Radio compass", "dome": "Astrodome", "sextant": "Sextant", "astro": "Astrocompass", "radio": "Radio desk", "cabin": "Radio room"}
const SEATS := {
	"title": POINTER + [
		["flight_up", "up", KEY_NONE, "", "Flight above"],
		["flight_down", "down", KEY_NONE, "", "Flight below"],
		["fly", "menu", KEY_NONE, "", "Fly solo"],
	],
	"lost": POINTER + [["fly_again", "menu", KEY_NONE, "", "Fly again"], ["end", "b", KEY_F10, "F10", "Back to the title", "hold"]],
	"ground": PILOT + [
		["stick", "left_stick", KEY_NONE, "W A S D", "Elevator and ailerons"],
		["brakes", "a", KEY_NONE, "Space", "Wheel brakes"],
		["park", "view", KEY_H, "H", "Parking brake"],
		["tail_lock", "ls", KEY_L, "L", "Tail wheel lock"],
		["again", "", KEY_ENTER, "Enter", "Fly it again, once you've landed"],
		["start1", "", KEY_1, "1", "Starter 1: wind, then mesh"],
		["start2", "", KEY_2, "2", "Starter 2"],
		["start3", "", KEY_3, "3", "Starter 3"],
		["start4", "", KEY_4, "4", "Starter 4"],
		["tower", "", KEY_T, "T", "Call Sable tower"],
		["answer", "", KEY_K, "K", "Answer the navigator"],
		["answer_radio", "", KEY_J, "J", "Answer the radio room"],
	],
	"air": PILOT + [
		["stick", "left_stick", KEY_NONE, "W A S D", "Pitch and bank"],
		["answer", "a", KEY_K, "K", "Answer the navigator"],
		["answer_radio", "a", KEY_J, "J", "Answer the radio room"],
		["tower", "view", KEY_T, "T", "Call Sable tower"],
		["autopilot", "ls", KEY_P, "P", "Altitude hold"],
	],
	"walk": [
		["move", "left_stick", KEY_NONE, "W A S D", "Walk"],
		["look", "right_stick", KEY_NONE, "Mouse", "Look round"],
		["take", "a", KEY_E, "E", "Take the station beside you"],
	],
	"gun": GUN,
	"nose": GUN + [
		["norden", "y", KEY_N, "N", "Norden bomb sight"],
		["bomb", "rb", KEY_B, "B", "Drop a bomb"],
	],
	"sight": [
		["aim", "right_stick", KEY_NONE, "Mouse", "Move the telescope"],
		["zoom", "lt", KEY_NONE, "Right-click", "Magnify"],
		["mark", "a", KEY_SPACE, "Space", "Mark the target"],
		["arm", "x", KEY_A, "A", "Arm the release"],
		["new_mark", "lb", KEY_C, "C", "Choose a new target"],
		["bomb", "rb", KEY_B, "B", "Drop by hand"],
		["norden", "y", KEY_N, "N", "Back to the guns"],
		["leave", "b", KEY_X, "X", "Leave the station"],
	],
	"chart": POINTER + [
		["cancel", "x", KEY_ESCAPE, "Right-click", "Cancel the line"],
		["pan", "right_stick", KEY_NONE, "Right-drag", "Move the chart"],
		["zoom_in", "rt", KEY_NONE, "Wheel", "Zoom in"],
		["zoom_out", "lt", KEY_NONE, "Wheel", "Zoom out"],
		["pencil", "up", KEY_P, "P", "Pencil"],
		["dividers", "right", KEY_D, "D", "Dividers"],
		["fix", "down", KEY_F, "F", "Mark a fix"],
		["dr", "left", KEY_R, "R", "Mark an estimate"],
		["eraser", "", KEY_E, "E", "Eraser"],
		["ink", "ls", KEY_ENTER, "Enter", "Ink the measured line"],
		["mark_time", "rb", KEY_SPACE, "Space", "Mark the time"],
		["call", "lb", KEY_C, "C", "Call the leg to the pilot"],
		["window", "y", KEY_V, "V", "Look out of the window"],
		["leave", "b", KEY_X, "X", "Leave the table"],
		["answer_radio", "view", KEY_J, "J", "Answer the radio room"],
		["base", "", KEY_T, "T", "Change the start time"],
		["slower", "", KEY_MINUS, "-", "Planned speed down"],
		["faster", "", KEY_EQUAL, "=", "Planned speed up"],
		["home", "rs", KEY_HOME, "Home", "Centre the chart"],
		["older", "", KEY_PAGEUP, "Page Up", "Older log lines"],
		["newer", "", KEY_PAGEDOWN, "Page Down", "Newer log lines"],
		["drift", "", KEY_G, "G", "Drift meter"],
		["computer", "", KEY_W, "W", "Flight computer, for the wind"],
		["variation_west", "", KEY_BRACKETLEFT, "[", "Compass variation 1° west"],
		["variation_east", "", KEY_BRACKETRIGHT, "]", "Compass variation 1° east"],
		["radio_compass", "", KEY_L, "L", "Radio compass"],
		["bearing", "", KEY_B, "B", "Lay a bearing or a sight on the chart"],
		["star_card", "", KEY_S, "S", "Star card, by night"],
		["dome", "", KEY_A, "A", "Up to the astrodome, by night"],
	],
	"dome": [
		["look", "right_stick", KEY_NONE, "Mouse", "Look round the sky"],
		["zoom", "lt", KEY_NONE, "Right-click", "Look closer"],
		["sextant", "a", KEY_F, "F", "Take up the sextant"],
		["astrocompass", "x", KEY_C, "C", "Astrocompass"],
		["star_card", "lb", KEY_S, "S", "Down to the star card"],
		["dome", "y", KEY_A, "A", "Down to the table"],
		["leave", "b", KEY_X, "X", "Leave the table"],
		["answer_radio", "view", KEY_J, "J", "Answer the radio room"],
	],
	"sextant": [
		["look", "right_stick", KEY_NONE, "Mouse", "Set the height, and turn"],
		["fine", "left_stick", KEY_NONE, "Arrows", "The same, slowly"],
		["zoom", "lt", KEY_NONE, "Right-click", "Telescope"],
		["pencil_run", "a", KEY_SPACE, "Space", "Start the pencil, or stop it and log the sight"],
		["sextant", "x", KEY_F, "F", "Put the sextant down"],
		["dome", "y", KEY_A, "A", "Down to the table"],
		["leave", "b", KEY_X, "X", "Leave the table"],
		["answer_radio", "view", KEY_J, "J", "Answer the radio room"],
	],
	"astro": [
		["look", "right_stick", KEY_NONE, "Mouse", "Turn it"],
		["fine", "left_stick", KEY_NONE, "Arrows", "Turn it slowly"],
		["zoom", "lt", KEY_NONE, "Right-click", "Look closer"],
		["variation_west", "left", KEY_BRACKETLEFT, "[", "Compass variation 1° west"],
		["variation_east", "right", KEY_BRACKETRIGHT, "]", "Compass variation 1° east"],
		["astrocompass", "x", KEY_C, "C", "Put it away"],
		["dome", "y", KEY_A, "A", "Down to the table"],
		["leave", "b", KEY_X, "X", "Leave the table"],
		["answer_radio", "view", KEY_J, "J", "Answer the radio room"],
	],
	"compass": POINTER + [
		["loop_turn", "right_stick", KEY_NONE, "← →", "Turn the loop"],
		["loop_fast", "", KEY_NONE, "Shift", "Turn it faster"],
		["function", "x", KEY_F, "F", "Function switch"],
		["kc_down", "left", KEY_COMMA, ",", "Tune down 1 kc", "repeat"],
		["kc_up", "right", KEY_PERIOD, ".", "Tune up 1 kc", "repeat"],
		["kc_down_ten", "down", KEY_DOWN, "↓", "Tune down 10 kc", "repeat"],
		["kc_up_ten", "up", KEY_UP, "↑", "Tune up 10 kc", "repeat"],
		["take_bearing", "rb", KEY_SPACE, "Space", "Log the bearing"],
		["radio_compass", "y", KEY_L, "L", "Back to the chart"],
		["window", "", KEY_V, "V", "Look out of the window"],
		["quieter", "lt", KEY_MINUS, "-", "Volume down"],
		["louder", "rt", KEY_EQUAL, "=", "Volume up"],
		["band", "ls", KEY_B, "B", "Next band"],
		["leave", "b", KEY_X, "X", "Leave the table"],
		["answer_radio", "view", KEY_J, "J", "Answer the radio room"],
	],
	"drift": [
		["turn_grid", "right_stick", KEY_NONE, "Mouse", "Turn the grid"],
		["fine_grid", "left_stick", KEY_NONE, "Arrows", "Turn it slowly"],
		["zoom", "lt", KEY_NONE, "Right-click", "Magnify"],
		["take_drift", "a", KEY_SPACE, "Space", "Log the reading"],
		["drift", "y", KEY_G, "G", "Back to the chart"],
		["leave", "b", KEY_X, "X", "Leave the table"],
		["answer_radio", "view", KEY_J, "J", "Answer the radio room"],
	],
	"window": [
		["look", "right_stick", KEY_NONE, "Mouse", "Look round"],
		["zoom", "lt", KEY_NONE, "Right-click", "Look closer"],
		["mark_time", "a", KEY_SPACE, "Space", "Mark the time"],
		["window", "y", KEY_V, "V", "Back to the chart"],
		["leave", "b", KEY_X, "X", "Leave the table"],
		["answer_radio", "view", KEY_J, "J", "Answer the radio room"],
	],
	"radio": POINTER + [
		["knob_back", "x", KEY_NONE, "Right-click", "Turn a knob back"],
		["tune_down", "left", KEY_LEFT, "←", "Tune down 25 kc", "repeat"],
		["tune_up", "right", KEY_RIGHT, "→", "Tune up 25 kc", "repeat"],
		["fine_down", "lb", KEY_COMMA, ",", "Tune down 1 kc", "repeat"],
		["fine_up", "rb", KEY_PERIOD, ".", "Tune up 1 kc", "repeat"],
		["line_up", "up", KEY_UP, "↑", "Log line above"],
		["line_down", "down", KEY_DOWN, "↓", "Log line below"],
		["log", "rt", KEY_L, "L", "Log what you copied"],
		["pass", "lt", KEY_C, "C", "Pass the line to the crew"],
		["band", "view", KEY_B, "B", "Next band"],
		["power", "ls", KEY_P, "P", "Receiver on or off"],
		["key", "rs", KEY_SPACE, "Space", "Transmit while it's held down"],
		["cabin", "y", KEY_V, "V", "Look round the cabin"],
		["leave", "b", KEY_X, "X", "Leave the desk"],
		["osc", "", KEY_O, "O", "CW oscillator"],
		["lamp", "", KEY_D, "D", "Dial lamp"],
		["quieter", "", KEY_MINUS, "-", "Volume down"],
		["louder", "", KEY_EQUAL, "=", "Volume up"],
	],
	"cabin": [
		["cabin", "y", KEY_V, "V", "Back to the receiver"],
		["leave", "b", KEY_X, "X", "Leave the desk"],
	],
}


static func rows(seat: String) -> Array:
	return SEATS.get(seat, []) + (EVERYWHERE if SEATS.has(seat) and not seat in ["title", "lost"] else [])


static func has(seat: String, name: String) -> bool:
	return rows(seat).any(func(r): return r[0] == name)


## The seat a name is read from: this one if it has it, or else the first that does.
static func seat_of(seat: String, name: String) -> String:
	for place in [seat] + SEATS.keys():
		if has(place, name):
			return place
	return ""


static func find(seat: String, name: String) -> Array:
	for r in rows(seat_of(seat, name)):
		if r[0] == name:
			return r
	return []


## "{gear}" for KEY_G in the pilot's seat, to put in a line of text.
static func tag(seat: String, key: Key) -> String:
	for r in rows(seat):
		if r[2] == key:
			return "{%s}" % r[0]
	return ""


static func holds(row: Array) -> bool:
	return row.size() > 5 and row[5] == "hold"


static func repeats(row: Array) -> bool:
	return row.size() > 5 and row[5] == "repeat"
