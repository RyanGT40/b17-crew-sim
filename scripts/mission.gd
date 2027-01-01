extends RefCounted
## What happens on a mission besides the flying: the crew in the dinghy, the ground stations that
## answer the radio operator's key, and what everyone is told at the end. It runs on the host.
## A station knows only how long the key was down and where the bearings crossed. Whether the
## dinghy was really there is for the crew to get right.
const Field = preload("res://scripts/field.gd")
const MILE := 1609.344
const DASH := 6 * 60        # ticks the key has to be down before anyone can take a bearing
const REPLY := 4 * 60       # and how long it takes them to lay it on the map
const FLARES := 4
const OVERHEAD := 1200.0

var g   # main.gd
var fix := Vector2.INF      # where the stations put the aircraft, for the launch
var steers := 0
var seen := false           # the bomber has passed close by the dinghy
var flares := 0
var _again := 0.0
var _down := -1             # when the key went down
var _net := -1              # and who can hear it
var _sum := Vector2.ZERO
var _ticks := 0


func reset() -> void:
	fix = Vector2.INF
	steers = 0
	seen = false
	flares = 0
	_again = 0.0
	_down = -1


## Host, each tick after the bomber has moved.
func tick() -> void:
	if g.radio.can_call():
		_hear()
	var at: Vector2 = g.flight().get("dinghy", Vector2.INF)
	if at.is_finite() and not g.bomber.down:
		_dinghy(at)


## They keep their flares until somebody could see one, and don't fire them all at once.
func _dinghy(at: Vector2) -> void:
	var t: float = g.bomber._t
	var away: float = g.here().distance_to(at)
	if away < 4500.0 and not g.in_sight(g.bomber.position, Vector3(at.x - g.ox, 2, at.y - g.oz)):
		return
	if flares < FLARES and t > _again and away < 4500.0 and g.weather.sight(at, 20.0, t) > away and not g.weather.inside(g.here(), g.bomber.position.y, t) > 0.5:
		flares += 1
		_again = t + 45.0
		g.net.flare()
	if not seen and away < 500.0 and g.bomber.position.y < 340.0 and g.weather.sight(g.here(), g.bomber.position.y, t) > away + g.bomber.position.y:
		seen = true
		g.net.msg_all("There's the dinghy, right below. Three men, waving.")


## The bearings are taken all the time the key is down, and plotted together. So the fix is the middle of
## the stretch flown in that time: over the dinghy for a dash begun just before it, or out on the rim of
## the circle for someone going round it.
func _hear() -> void:
	var r = g.radio
	if r.key_at >= 0:
		if _down != r.key_at:   # pressed again, or begun again on another frequency
			_down = r.key_at
			_net = r.hearer()
			_sum = Vector2.ZERO
			_ticks = 0
		_sum += g.here()
		_ticks += 1
		return
	if _down < 0:
		return
	_down = -1
	if _net >= 0:
		var now: int = g.air_tick()
		var name: String = r.nets[_net].name.get_slice(" ", 0)
		g.net.publish_radio([r.revision + 1, "answer", [_net, now + REPLY,
			name + " " + (_reply(r.nets[_net].answers, _sum / _ticks, now) if _ticks >= DASH else "SEND LONGER DASH")]])


func _reply(kind: String, at: Vector2, now: int) -> String:
	if kind == "fix":
		# The launch goes to every fix it is given, so a bad one later doesn't undo a good one.
		var there: Vector2 = g.flight().dinghy
		if not fix.is_finite() or at.distance_to(there) < fix.distance_to(there):
			fix = at
		return "R FIX LAUNCH SAILING"
	var home := Field.CENTRE - at
	if home.length() < OVERHEAD:
		return "QFG"
	steers += 1
	# A bearing through a storm is a rough one.
	var spread: float = 1.5 + 3.5 * g.weather.depth(at, g.bomber._t)
	var course := rad_to_deg(atan2(home.x, -home.y)) + spread * (2.0 * fposmod(sin(now * 12.9898) * 43758.5453, 1.0) - 1.0)
	return "QUJ %03d %03d" % [posmod(roundi(course), 360), posmod(roundi(course), 360)]


# --- afterwards ----------------------------------------------------------------------------

func _dinghy_line() -> String:
	var at: Vector2 = g.flight().get("dinghy", Vector2.INF)
	if not at.is_finite():
		return ""
	if not fix.is_finite():
		return "You saw them, but sent no fix. They're still out there." if seen else "Not found. They're still out there."
	var miss := fix.distance_to(at) / MILE
	if miss < 0.75:
		return "Fixed to %.1f mi. The launch has all three aboard." % maxf(0.1, miss)
	if miss < 2.5:
		return "The fix was %.1f mi out. The launch found them in the end." % miss
	return "The fix was %.1f mi out. The launch has found nothing." % miss


## Lines to go above the landing report.
func report() -> PackedStringArray:
	var out := PackedStringArray()
	if g.flight().has("orders"):
		var t := roundi(g.bomber._t)
		out.append("Dinghy\t" + _dinghy_line())
		out.append("Flight\t%d min %02d s, %s from Sable" % [t / 60, t % 60, "no courses" if steers == 0 else "1 course" if steers == 1 else "%d courses" % steers])
	return out


## If the aircraft is lost, what became of the men in the dinghy still matters.
func epilogue() -> String:
	return "\nThe dinghy: " + _dinghy_line() if g.flight().has("orders") else ""
