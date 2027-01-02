extends RefCounted
## The weather over the strait, worked out from a place and the flight's own clock. Nothing here
## is stored or random, so every machine feels the same gust at the same moment, and feels it
## again each time a remote pilot's prediction is replayed. storm.gd draws it.
##
## A front lies across the strait and moves over it. depth() says how far a place is into it,
## from 0 in the fine air ahead to 1 in the storm, and the rest follows from that. The figures
## are tuned for the game: bad, but with room under the cloud for an approach.
const Cumulus = preload("res://scripts/cumulus.gd")
const Field = preload("res://scripts/field.gd")
const Almanac = preload("res://scripts/almanac.gd")
const Night = preload("res://scripts/night.gd")
const FINE := 45000.0      # how far you can see ahead of it, metres
const MURK := 2700.0       # and in the storm
const CLOUD := 90.0        # and inside a cloud
const CEILING := 1500.0    # height of the first cloud over the leading edge
const SCUD := 230.0        # and of the storm's
const SLOT := 2.6          # seconds. Each may hold one flash of lightning

var front := {}            # from the flight's entry in flights.gd. Empty in steady weather
var calm := Vector2.ZERO
var _way := Vector2.ZERO
var banks := false
var deck := {}             # a solid layer of cloud, from flights.gd. A flight has this or the banks, not both
var drift := Vector2.ZERO
var night := false
var hour := 8              # by the clock when the flight's own starts
var light := Vector3.ONE   # out of doors, against a day's
var _sun := Vector3.UP


func set_up(flight: Dictionary) -> void:
	front = flight.get("front", {})
	calm = flight.get("wind", Vector2.ZERO)
	night = flight.get("night", false)
	hour = flight.get("hour", 8)
	light = Night.MOONLIT if night else Vector3.ONE
	var up: Vector2 = flight.get("sun", Vector2(48, 215))
	_sun = Basis.from_euler(Vector3(-deg_to_rad(up.x), PI - deg_to_rad(up.y), 0)).z
	banks = flight.has("clouds") or not front.is_empty()
	deck = flight.get("deck", {})
	drift = flight.get("clouds", front.get("ahead", Vector2.ZERO))
	if banks:
		Cumulus.prepare()
	if not front.is_empty():
		_way = Vector2(sin(deg_to_rad(front.way)), -cos(deg_to_rad(front.way)))


## Metres behind the leading edge, negative ahead of it.
func behind(at: Vector2, t: float) -> float:
	return -INF if front.is_empty() else front.reach + front.pace * t - at.dot(_way)


func depth(at: Vector2, t: float) -> float:
	return 0.0 if front.is_empty() else smoothstep(0.0, front.width, behind(at, t))


## The heaviest rain and lowest cloud come round every few minutes. It can pay to wait.
func squall(at: Vector2, t: float) -> float:
	return 0.5 + 0.5 * sin(t / 27.0 + at.x / 2500.0)


# --- the air -------------------------------------------------------------------------------

## The wind without its gusts: x east, y up, z south, the way the air is going. It blows harder
## away from the ground.
func steady(at: Vector2, height: float, t: float) -> Vector3:
	if front.is_empty():
		return Vector3(calm.x, 0, calm.y)
	var v: Vector2 = front.ahead.lerp(front.astern, depth(at, t)) * (1.0 + 0.35 * smoothstep(0.0, 300.0, height))
	return Vector3(v.x, 0, v.y)


## Waves in the air from 350 metres to two kilometres long, also drifting by with time. So an
## aircraft meets them faster than the tower does.
func air(at: Vector2, height: float, t: float) -> Vector3:
	var out := steady(at, height, t)
	var d := depth(at, t)
	if d <= 0.0:
		return out
	var x := at.x * TAU
	var y := at.y * TAU
	var gust := 0.5 * sin(x / 2200 + y / 3100 + t * 0.21) + 0.3 * sin(y / 900 - x / 1300 + t * 0.47) + 0.2 * sin(x / 380 + y / 420 + t * 1.15)
	var veer := 0.6 * sin(y / 1900 - x / 2600 + t * 0.17 + 2.0) + 0.4 * sin(x / 760 + y / 830 + t * 0.58 + 1.0)
	var rise := 0.6 * sin(x / 640 + y / 560 + t * 0.7) + 0.4 * sin(y / 330 - x / 390 + t * 1.3 + 4.0)
	var along := Vector3(out.x, 0, out.z)
	return out + d * (along * 0.34 * gust + along.cross(Vector3.UP) * 0.2 * veer + Vector3.UP * 2.6 * rise * smoothstep(0.0, 150.0, height))


## How the rough air tips the aircraft about: pitching, yawing and rolling, radians a second.
func rough(at: Vector2, height: float, t: float) -> Vector3:
	var d := depth(at, t) * lerpf(0.45, 1.0, smoothstep(0.0, 150.0, height))
	if d <= 0.0:
		return Vector3.ZERO
	var x := at.x * TAU
	var y := at.y * TAU
	return d * Vector3(0.010 * sin(x / 300 + y / 270 + t * 1.7), 0.0,
		0.055 * sin(y / 430 - x / 520 + t * 0.9 + 1.5) + 0.035 * sin(x / 230 + y / 250 + t * 1.9))


# --- what you can see ----------------------------------------------------------------------

## The underside of the cloud, in metres.
func base(at: Vector2, t: float) -> float:
	var d := depth(at, t)
	return INF if front.is_empty() else lerpf(CEILING, SCUD, pow(d, 0.7)) - 45.0 * d * squall(at, t)


## A daylight exercise, not a calendar: rotate about the pole at a notional 50° N.
## Hold the last low sun rather than put an unlit aircraft into night on a long sortie. On a night
## flight the light is the moon's, from where the almanac has it over this place.
func sunward(t: float, at := Vector2.ZERO) -> Vector3:
	if night:
		return Almanac.frame(at, clock(t)) * Almanac.toward("MOON", clock(t))
	var pole := Vector3(0, sin(deg_to_rad(50)), -cos(deg_to_rad(50)))
	var direction := _sun.rotated(pole, -TAU * t / 86400.0)
	direction.y = maxf(direction.y, 0.08)
	return direction.normalized()


## Soft shadow on the airframe. Sample up the same column as bank_shade() over the sea,
## starting above the aircraft. A little diffuse light still gets through the banks.
func sun_beam(p: Vector3, toward: Vector3, t: float) -> float:
	if not cloudy() or p.y >= Cumulus.HEIGHT:
		return 1.0
	var thickness := 0.0
	for i in 20:
		var h := 730.0 + i * 120.0
		if h > p.y:
			var q := p + toward * ((h - p.y) / toward.y)
			thickness += inside(Vector2(q.x, q.z), h, t) * smoothstep(0.0, 150.0, h - p.y)
	return 0.04 + 0.96 * exp(-0.56 * thickness)


## Seconds after midnight by the flight's own clock, near enough for the moon to shine by.
func clock(t: float) -> float:
	return hour * 3600.0 + t


func cloudy() -> bool:
	return banks or not deck.is_empty()


func cloud_at(at: Vector2, t: float) -> Vector2:
	return (at - drift * t).posmod(Cumulus.TILE)


## Metres inside the solid layer, negative outside it. Its top is uneven, and over Sable there is a gap
## in it, wider at the top. deck_clearance() in banks.gdshaderinc draws it from the same sum.
func layer(at: Vector2, height: float, t: float) -> float:
	var p := cloud_at(at, t) * TAU / Cumulus.TILE
	var h := 0.01 * height
	var lumps := 45.0 * sin(11.0 * p.x + 1.7 * sin(7.0 * p.y)) + 40.0 * sin(13.0 * p.y + 1.9 * sin(5.0 * p.x)) \
		+ 25.0 * sin(31.0 * p.x + 17.0 * p.y + 2.0 * sin(19.0 * p.y) + h) + 20.0 * sin(37.0 * p.y - 23.0 * p.x + 2.0 * sin(29.0 * p.x) - h)
	var rim: float = 0.5 * (at.distance_to(Field.CENTRE) - deck.gap) - 0.25 * (height - deck.base)
	return minf(minf(height - deck.base, deck.top + lumps - height), rim + lumps)


func inside(at: Vector2, height: float, t: float) -> float:
	if not deck.is_empty():
		return smoothstep(-32.0, 136.0, layer(at, height, t))
	var front_cover := overcast(at, height, t)
	if not banks or height < 500.0 or height > Cumulus.HEIGHT or front_cover >= 1.0:
		return front_cover
	var p := cloud_at(at, t)
	var broken := Cumulus.density(Vector3(p.x, height, p.y))
	return maxf(front_cover, broken * (1.0 - smoothstep(-1500.0, 200.0, behind(at, t))))


## Fraction of contrast left after crossing cloud. Both ends can be in clear air.
## A common midpoint rule keeps the two directions symmetric, even on a client without a GPU.
func transmission(a: Vector3, b: Vector3, t: float) -> float:
	if not cloudy() or maxf(a.y, b.y) < 150.0:
		return 1.0
	if front.is_empty() and (maxf(a.y, b.y) < 500.0 or minf(a.y, b.y) > Cumulus.HEIGHT):
		return 1.0
	var distance := a.distance_to(b)
	var count := maxi(1, ceili(distance / 40.0))
	var stride := distance / count
	var depth_sum := 0.0
	for i in count:
		var p := a.lerp(b, (i + 0.5) / count)
		depth_sum += inside(Vector2(p.x, p.z), p.y, t) * stride * (3.0 / CLOUD)
		if depth_sum > 6.0:
			return 0.0
	return exp(-depth_sum)


func overcast(at: Vector2, height: float, t: float) -> float:
	if front.is_empty():
		return 0.0
	var under := base(at, t)
	return smoothstep(0.15, 0.4, depth(at, t)) * smoothstep(under - 35.0, under + 45.0, height)


func sight(at: Vector2, height: float, t: float) -> float:
	var d := depth(at, t)
	var murk := FINE * pow(MURK * (1.0 - 0.32 * squall(at, t)) / FINE, d)
	return murk * pow(CLOUD / murk, inside(at, height, t))


func rain(at: Vector2, t: float) -> float:
	return smoothstep(0.45, 0.9, depth(at, t)) * (0.6 + 0.4 * squall(at, t))


# --- lightning -----------------------------------------------------------------------------

static func _dice(n: int, k: int) -> float:
	return fposmod(sin(n * 12.9898 + k * 78.233) * 43758.5453, 1.0)


## The flash in slot n, as [when, where, how bright], or nothing.
func flash(n: int) -> Array:
	if front.is_empty() or n < 0 or _dice(n, 0) > 0.75:
		return []
	var when := (n + 0.8 * _dice(n, 1)) * SLOT
	# Behind the leading edge at first, then anywhere over the strait.
	var middle := Vector2(0, -5000)
	var edge := behind(middle, when)
	var along := lerpf(minf(edge - 8900.0, -8000.0), minf(edge - 900.0, 8000.0), _dice(n, 2))
	var side := lerpf(-9000.0, 9000.0, _dice(n, 3))
	return [when, middle + _way * along + _way.orthogonal() * side, 0.5 + 0.5 * _dice(n, 4)]


## How brightly the flashes of the last moment still light the cloud, as seen from here.
func glow(at: Vector2, t: float) -> float:
	var out := 0.0
	var n := floori(t / SLOT)
	for f in [flash(n), flash(n - 1)]:
		if not f.is_empty() and t >= f[0]:
			var since: float = t - f[0]
			var flicker := exp(-since * 14.0) + (0.7 * exp(-(since - 0.13) * 9.0) if since > 0.13 else 0.0)
			out += f[2] * flicker * clampf(1.3 - at.distance_to(f[1]) / 14000.0, 0.15, 1.0)
	return minf(out, 1.5)


## Sound takes three seconds to cover a kilometre, so counting from the flash to the thunder says
## how far off it was.
func thunder(at: Vector2, t: float) -> float:
	var out := 0.0
	var n := floori(t / SLOT)
	for i in 11:
		var f := flash(n - i)
		if f.is_empty():
			continue
		var away := at.distance_to(f[1])
		var since: float = t - f[0] - away / 340.0
		if since > 0.0:
			out += f[2] * clampf(1.0 - away / 9000.0, 0.0, 1.0) * exp(-since * 0.9)
	return minf(out, 1.0)


## How much of a weak signal the static hides, 0 to 1. Each flash is a crash in the headphones,
## and rain driving past the aerials adds a steady hiss.
func interference(at: Vector2, t: float) -> float:
	return clampf(0.16 * depth(at, t) + crashes(at, t), 0.0, 1.0)


func crashes(at: Vector2, t: float) -> float:
	return strikes(at, t).reduce(func(sum, s): return sum + s[1], 0.0)


## The flashes still sounding in a receiver here, as [where, how loud].
func strikes(at: Vector2, t: float) -> Array:
	var out := []
	var n := floori(t / SLOT)
	for f in [flash(n), flash(n - 1)]:
		if not f.is_empty() and t >= f[0]:
			out.append([f[1], f[2] * exp(-(t - f[0]) * 3.5) * clampf(1.25 - at.distance_to(f[1]) / 11000.0, 0.1, 1.0)])
	return out


## How much charge the aircraft picks up from the front's rain and cloud, 0 to 1. It crackles away off
## the wing tips and the aerials, and a plain aerial hears little else.
func charge(at: Vector2, height: float, t: float) -> float:
	return clampf(rain(at, t) + 0.6 * overcast(at, height, t), 0.0, 1.0)
