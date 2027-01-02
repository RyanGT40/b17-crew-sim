extends Node3D
## The bomber: flight model, ground handling, turrets and damage. The look comes from
## b17_model.gd. Thrust and drag are fitted to the wartime B-17G take-off, climb and landing
## chart by tools/ground_check.gd; handling on the ground is tuned by feel.
## Runs on the fixed simulation tick. The host's copy is the real one; a client
## either interpolates host snapshots or, when that client is the pilot, predicts with step().

const Model = preload("res://scripts/b17_model.gd")

var speed := 105.0
var throttle := 0.75
var hp := 100.0
var eng := [100.0, 100.0, 100.0, 100.0]
var ap_alt := 2400.0
var vel := Vector3.ZERO
## Landing gear: 0 down, 1 up. It moves toward gear_up at GEAR_TIME per full travel.
var gear := 1.0
var gear_up := true
const GEAR_TIME := 9.0
const FLAP_TIME := 12.0
var flaps := 0.0
var flap_target := 0.0
var trim := 0.0
var autopilot := false
## What the bombsight asks of the autopilot: -1 left to 1 right. A pilot flying by hand
## sees it on the direction indicator instead.
var steer := 0.0
const STEER_BANK := 0.3
var weave := 0.0           # how far the autopilot's hunting banks it, radians. Only where a flight asks for it
var plumb := Vector3.DOWN  # down, as it feels aboard
var _was := 105.0          # the speed a tick ago
## Fitted together to the chart. Accelerations in m/s² at 55,000 lb: full power standing
## still, its fall for each m/s, form drag at 235 mph and 2,400 m, and drag due to lift there.
const THRUST := 2.85
const THRUST_FADE := 0.01571
const DRAG := 0.56
const INDUCED := 0.34
const BRAKING := 3.6
var _path := 0.0   # sine of flight path angle, distinct from nose pitch
var _slip := 0.0   # how far the nose points left of the path through the air, radians

## On the ground. Wheel contact is worked out here, not by Godot's physics, so that a remote
## pilot's prediction can replay it.
const TYRE_L := 1
const TYRE_R := 2
const COLLAPSED := 4
const PROPS := 8
const RUNWAY := 0
const GRASS := 1
const ROUGH := 2
const WATER := 3
const WALL := 4
const ROLLING := [0.022, 0.05, 0.09, 0.3]
## Bottoms of the tyres with the legs extended, and the belly: nose, ball turret, tail cone.
const WHEELS := [Vector3(-3.22, -3.125, -5.452), Vector3(3.22, -3.125, -5.452), Vector3(0, -1.734, 5.986)]
const BELLY := [Vector3(0, -1.75, -9.5), Vector3(0, -2.1, -0.17), Vector3(0, -0.9, 9.5)]
const TAIL_DOWN := 0.12103   # pitch with all three wheels on the ground
const NOSE_OVER := -0.23     # the propellers touch
var down := false            # rolling on the ground
var parked := false          # parking brake
var tail_lock := true
var harm := 0                # TYRE_L | TYRE_R | COLLAPSED | PROPS
var wreck := ""              # set once the flight is over, and why
var _gs := 0.0               # speed over the ground along the nose
var _drift := 0.0            # sideways, to the right
var _swing := 0.0            # rate of turn on the ground, left positive
var _scrub := 0.0            # how long a locked wheel has been skidding
var touch := {}              # the last touchdown, for the landing report
var touches := 0

## Engines turning under their own power, one bit each, and the speed of each starter flywheel.
var running := 15
var starter := Vector4.ZERO
var meshing := 0
const STARTER_TIME := 10.0

## Set by the flight's scenario or the world, never by step().
var load := 1.0              # gross weight over 55,000 lb
var wind := Vector2.ZERO     # where the air is going, metres a second east and south
var weather                  # weather.gd, when the air changes from place to place. It then sets the
var lift := 0.0              # wind, how fast the air is rising,
var wet := 0.0               # and the rain on the runway
var origin := Vector2.ZERO   # the floating origin, to look up the ground underneath
var surface := func(_at: Vector2) -> int: return RUNWAY

var parts := {}
var _ip := 0.0
var _ir := 0.0
var _iy := 0.0
var _t := 0.0


func _ready() -> void:
	parts = Model.build(self)
	reset()


func reset() -> void:
	position = Vector3(0, 2400, 0)
	basis = Basis()
	speed = 105.0
	throttle = 0.75
	hp = 100.0
	eng = [100.0, 100.0, 100.0, 100.0]
	ap_alt = 2400.0
	gear = 1.0   # airborne, clean and trimmed for cruise
	gear_up = true
	flaps = 0.0
	flap_target = 0.0
	trim = 0.0
	autopilot = false
	steer = 0.0
	_path = 0.0
	_slip = 0.0
	_ip = 0.0
	_ir = 0.0
	_iy = 0.0
	_t = 0.0
	down = false
	parked = false
	tail_lock = true
	harm = 0
	wreck = ""
	_gs = 0.0
	_drift = 0.0
	_swing = 0.0
	_scrub = 0.0
	touch = {}
	touches = 0
	running = 15
	starter = Vector4.ZERO
	meshing = 0
	vel = flight_velocity(basis, speed)
	if is_inside_tree():
		reset_physics_interpolation()


## Stand it on its wheels, tail down, parking brake set, engines idling. yaw: left of north.
func park_on(at: Vector3, yaw: float) -> void:
	basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, TAIL_DOWN)
	position = Vector3(at.x, 0, at.z)
	position.y = -_lowest(WHEELS)
	down = true
	parked = true
	gear = 0.0
	gear_up = false
	throttle = 0.0
	speed = maxf(0.0, _headwind())
	vel = Vector3.ZERO
	if is_inside_tree():
		reset_physics_interpolation()


func turning(i: int) -> bool:
	return eng[i] > 0 and running & (1 << i) != 0


func engines_alive() -> int:
	var n = 0
	for i in 4:
		if turning(i):
			n += 1
	return n


## Discrete switch actions are applied once by the host, never repeated on prediction replay.
func operate(action: String) -> void:
	match action:
		"gear": gear_up = not gear_up
		"flaps_down": flap_target = minf(flap_target + 0.25, 1.0)
		"flaps_up": flap_target = maxf(flap_target - 0.25, 0.0)
		"trim_up": trim = minf(trim + 0.1, 1.0)
		"trim_down": trim = maxf(trim - 0.1, -1.0)
		"autopilot":
			autopilot = not autopilot and not down
			ap_alt = position.y
		"tail_lock": tail_lock = not tail_lock
		"park": parked = not parked and down
		"start1", "start2", "start3", "start4":
			var i := int(action[5]) - 1
			if turning(i) or eng[i] <= 0:
				return
			var bit := 1 << i
			if starter[i] == 0.0:
				starter[i] = 0.001   # wind up the flywheel
			elif not meshing & bit:
				meshing |= bit       # then clutch it to the engine


## One simulation tick. inp: x pitch, y yaw, z roll, w throttle change.
## brakes: left and right toe pressure, 0 to 1.
func step(dt: float, inp: Vector4, manual: bool, orbit := false, props := true, brakes := Vector2.ZERO) -> void:
	throttle = clampf(throttle + inp.w * dt * 0.35, 0.0, 1.0)
	var stick := Vector3(inp.x, inp.y, inp.z)
	if manual and stick.length_squared() > 0.01:
		autopilot = false
	fly(dt, stick, manual and not autopilot, orbit, props, brakes)
	_gust()


## The air where the aircraft is now. The packed state is enough to work it out again, so a
## remote pilot's machine gets the same gusts.
func meet_air() -> void:
	if weather == null:
		return
	var at := origin + Vector2(position.x, position.z)
	var air: Vector3 = weather.air(at, clearance(), _t)
	wind = Vector2(air.x, air.z)
	lift = air.y
	wet = weather.rain(at, _t)


## A gust is felt before the aircraft can follow it. What changes first is its speed and its
## angle through the air, not its way over the ground.
func _gust() -> void:
	if weather == null:
		return
	var before := Vector3(wind.x, lift, wind.y)
	meet_air()
	if down:
		return
	var push := Vector3(wind.x, lift, wind.y) - before
	var ahead := Vector3(-basis.z.x, 0, -basis.z.z).normalized()
	speed = clampf(speed - push.dot(ahead), 25.0, 200.0)
	_slip -= push.dot(ahead.cross(Vector3.UP)) / speed
	_path = clampf(_path - push.y / speed, -0.98, 0.98)
	vel = flight_velocity(basis, speed)


## Full flight state, with X/Z as absolute (64-bit) world coordinates.
func pack_state(ox: float, oz: float) -> Array:
	return [ox + position.x, position.y, oz + position.z, basis.get_rotation_quaternion(), speed,
		throttle, _ip, _ir, _iy, _t, gear, Vector4(flaps, flap_target, trim, _path),
		gear_up, autopilot, ap_alt, steer,
		Vector4(_slip, _swing, _drift, _gs), _scrub, starter,
		int(down) | int(parked) << 1 | int(tail_lock) << 2 | harm << 3 | running << 7 | meshing << 11 | mini(touches, 15) << 15]


func unpack_state(s: Array, ox: float, oz: float) -> void:
	position = Vector3(s[0] - ox, s[1], s[2] - oz)
	basis = Basis(s[3])
	speed = s[4]
	copy_controls(s)
	meet_air()
	vel = flight_velocity(basis, speed)


## Interpolating clients: control positions and gear from a snapshot, for drawing.
func copy_controls(s: Array) -> void:
	throttle = s[5]
	_ip = s[6]
	_ir = s[7]
	_iy = s[8]
	_t = s[9]
	gear = s[10]
	flaps = s[11].x
	flap_target = s[11].y
	trim = s[11].z
	_path = s[11].w
	gear_up = s[12]
	autopilot = s[13]
	ap_alt = s[14]
	steer = s[15]
	wreck = ""   # only the host decides that the flight is over
	_slip = s[16].x
	_swing = s[16].y
	_drift = s[16].z
	_gs = s[16].w
	_scrub = s[17]
	starter = s[18]
	var bits: int = s[19]
	down = bits & 1 != 0
	parked = bits & 2 != 0
	tail_lock = bits & 4 != 0
	harm = bits >> 3 & 15
	running = bits >> 7 & 15
	meshing = bits >> 11 & 15
	touches = bits >> 15 & 15


func _turn_rate(right_y: float) -> float:
	# Bank bends the flight path in world yaw. Limit the load at steep bank.
	var bank := right_y / maxf(0.4, basis.y.y)
	return 9.81 * bank / maxf(speed, 25.0) + _iy * 0.03 + _asymmetry() * throttle * 0.008 * clampf(80.0 / maxf(speed, 1.0), 1.0, 1.6)


## Positive when the left side is short of power, which swings the nose left.
func _asymmetry() -> float:
	return (float(turning(3)) - float(turning(0))) * 2.0 + float(turning(2)) - float(turning(1))


func stall_speed() -> float:
	# Indicated speed threshold expressed as true speed at the current height and load.
	var density := exp(-maxf(position.y, 0.0) / 9500.0)
	return (47.0 - 5.8 * flaps) * sqrt(load / maxf(0.12, density * maxf(0.35, basis.y.y)))


## How far the nose has to point above the path to hold it: more when slow or banked, less with
## flaps, and a little less close to the ground, where the aircraft floats. Zero in cruise.
func incidence() -> float:
	var margin := maxf(speed / stall_speed(), 0.8)
	return 0.15 * (1.0 / (margin * margin) - 0.257) - flaps * 0.044 + (1.0 - clampf(basis.y.y, 0, 1)) * 0.13 \
		- 0.014 * clampf(1.0 - clearance() / 14.0, 0.0, 1.0)


func stalled() -> bool:
	return not down and (speed < stall_speed() or -basis.z.y - _path > 0.26)


func flight_velocity(att: Basis, airspeed: float) -> Vector3:
	var ahead := Vector3(-att.z.x, 0, -att.z.z).normalized()
	if down:
		return ahead * _gs + ahead.cross(Vector3.UP) * _drift
	return (ahead.rotated(Vector3.UP, -_slip) * sqrt(maxf(0, 1.0 - _path * _path)) + Vector3.UP * _path) * airspeed + Vector3(wind.x, lift, wind.y)


## Wind on the nose.
func _headwind() -> float:
	var ahead := Vector3(-basis.z.x, 0, -basis.z.z).normalized()
	return -ahead.dot(Vector3(wind.x, 0, wind.y))


func thrust() -> float:
	return (THRUST - THRUST_FADE * speed) * throttle * engines_alive() / 4.0 / load


func _dynamic() -> float:
	return pow(speed / 105.0, 2) * exp((2400.0 - position.y) / 9500.0)


func _form_drag(q: float) -> float:
	return q * (DRAG + 0.30 * (1.0 - gear) + 0.60 * flaps * flaps) / load


## Height of the lowest tyre, or of the belly with the wheels up.
func clearance() -> float:
	return position.y + _lowest(WHEELS if gear < 0.05 and not harm & COLLAPSED else BELLY)


func _lowest(points: Array) -> float:
	var y := INF
	for p in points:
		y = minf(y, (basis * p).y)
	return y


## input: x = pitch (+ nose up), y = yaw (+ left), z = roll (+ left wing down).
## Without manual input the autopilot holds ap_alt, with the wings level unless the
## bombsight is steering.
func fly(dt: float, input: Vector3, manual: bool, orbit: bool, props := true, brakes := Vector2.ZERO) -> void:
	if wreck != "":
		return
	if not parked or touches > 0:
		_t += dt   # the flight's clock, and the weather's, waits for the brakes to come off
	_turn_engines(dt)
	gear = move_toward(gear, 1.0 if gear_up else 0.0, dt / GEAR_TIME)
	flaps = move_toward(flaps, flap_target, dt / FLAP_TIME)
	if down:
		_roll(dt, input if manual else Vector3.ZERO, brakes if manual else Vector2.ONE * 0.5)
	else:
		_airborne(dt, input, manual, orbit)
		if clearance() <= 0.0:
			if vel.y > 0.0:
				_scrape()
			else:
				_touch_down(brakes)
	if props:
		animate(dt)


## An autopilot hunts about the course it is holding, a little to one side and then the other, so slowly
## that nobody aboard notices. Two swings that take so many seconds each.
func _wander(one: float, other: float) -> float:
	return cos(TAU * _t / one) + 0.6 * cos(TAU * _t / other + 1.0)


## Which way a plumb line hangs aboard, and so where a sextant's bubble says down is: gravity, less what
## it takes to turn the aircraft and change its speed. In a turn that is square to the wings, however far
## they are from level. The bubble takes a moment to follow. Every machine works it out for itself.
func hang(dt: float) -> void:
	var ahead := Vector3(-basis.z.x, 0, -basis.z.z).normalized()
	var faster := clampf((speed - _was) / dt, -2.0, 2.0)
	_was = speed
	var pull := Vector3.DOWN * 9.81 - ahead * faster + ahead.cross(Vector3.UP) * speed * _turn_rate(basis.x.y)
	plumb = plumb.lerp(pull.normalized(), minf(1.0, dt / 0.6)).normalized()


func _airborne(dt: float, input: Vector3, manual: bool, orbit: bool) -> void:
	var fwd = -basis.z
	var right = basis.x
	var margin := speed / stall_speed()
	var authority := clampf(margin * margin * 0.58, 0.16, 1.0)
	var lift_bias := -incidence()
	var pi = input.x + trim * 0.14
	var ya = input.y
	var ro = input.z
	if not manual:
		ya = 0.0
		var bank = -0.12 if orbit else -STEER_BANK * steer + weave * _wander(41.0, 23.0)
		ro = clampf((bank - atan2(right.y, basis.y.y)) * 2.7, -1.0, 1.0)
		var climb = clampf((ap_alt - position.y) / 580.0, -0.08, 0.08) + 0.35 * weave * _wander(67.0, 37.0)
		# Prefer lowering the nose to trying to hold height through a stall.
		climb = minf(climb, (margin - 1.18) * 0.48)
		pi = (climb - lift_bias - fwd.y) * 5.0
	pi = clampf(pi, -1.0, 1.0)
	var k = minf(1.0, dt * 2.5)
	_ip += (pi - _ip) * k
	_ir += (ro - _ir) * k
	_iy += (ya - _iy) * k
	var turb = sin(_t * 1.1) * 0.002 + sin(_t * 3.7) * 0.001
	var bumps: Vector3 = weather.rough(origin + Vector2(position.x, position.z), clearance(), _t) if weather else Vector3.ZERO
	var loss := clampf((1.0 - margin) * 3.0, 0, 1)
	# Near the stall the tail pushes back, so holding the stick right back at low speed
	# mushes along instead of standing the aircraft on its tail.
	var deep := maxf(0.0, fwd.y - _path - 0.16) * 1.3
	var pitch_rate = _ip * 0.18 * authority - fwd.y * 0.12 - loss * 0.13 - deep + turb
	var e = (Vector3(pitch_rate, 0, _ir * 0.48 * authority) + bumps) * dt
	# Rudder skids the nose away from the path. Crossed with bank it holds a sideslip, which is
	# how a crosswind landing is straightened out.
	var skid := (_iy * 0.2 * minf(authority, 1.0) - _slip) * minf(1.0, dt * 1.6)
	_slip += skid
	basis = (Basis(Vector3.UP, _turn_rate(right.y) * dt + skid) * basis * Basis.from_euler(e)).orthonormalized()
	# The nose leads the velocity vector. Limit available lift and unload the wing
	# if the nose gets too far above the path. These are game tuning values.
	var demand := (-basis.z.y + lift_bias - _path) * speed * 0.95
	var available := 9.81 * (margin * margin - 1.0)
	if -basis.z.y - _path > 0.26:
		available = -5.0
	_path = clampf(_path + clampf(demand, -12, clampf(available, -9, 16)) * dt / speed, -0.98, 0.98)
	var q := _dynamic()
	var drag := _form_drag(q) + INDUCED * load / maxf(0.2, q * maxf(0.4, basis.y.y))
	speed = clampf(speed + (thrust() - drag - 9.81 * _path) * dt, 25.0, 200.0)
	vel = flight_velocity(basis, speed)
	position += vel * dt


# --- on the ground ------------------------------------------------------------------

func _turn_engines(dt: float) -> void:
	for i in 4:
		if starter[i] <= 0.0:
			continue
		var bit := 1 << i
		if not meshing & bit:
			starter[i] = minf(1.0, starter[i] + dt / STARTER_TIME)
			continue
		# The flywheel gives up its energy to the engine. Short of speed, it won't fire.
		if starter[i] > 0.7 and eng[i] > 0:
			running |= bit
		starter[i] = 0.0
		meshing &= ~bit


## Raising the nose just after take-off swings the tail wheel down faster than the aircraft
## climbs. The ground holds it up, which stops the nose: that is a scrape, not a landing.
func _scrape() -> void:
	var low := position.y + (basis * WHEELS[2]).y
	if low < 0.0 and gear < 0.05:
		basis = (basis * Basis(Vector3.RIGHT, low / WHEELS[2].z)).orthonormalized()
	position.y -= minf(clearance(), 0.0)


## The tyres or the belly have met the surface this tick.
func _touch_down(brakes: Vector2) -> void:
	var on: int = surface.call(origin + Vector2(position.x, position.z))
	var ahead := Vector3(-basis.z.x, 0, -basis.z.z).normalized()
	var sink := -vel.y
	var bank := absf(atan2(basis.x.y, basis.y.y))
	var wheels := gear < 0.05 and not harm & COLLAPSED
	var drift := vel.dot(ahead.cross(Vector3.UP))
	position.y -= clearance()
	if on == WATER:
		wreck = "Ditched. The crew got out into the dinghies." if sink < 2.6 and speed < 54.0 and bank < 0.12 and gear > 0.95 \
			else "The aircraft broke up in the sea."
		return
	if on == WALL or sink > (7.5 if wheels else 5.0) or bank > 0.30 or -basis.z.y < -0.24 or absf(drift) > 14.0:
		wreck = "The aircraft was destroyed on landing."
		return
	touches += 1
	if touches == 1:
		touch = {"way": 1.0 if ahead.dot(Vector3(-0.766, 0, -0.643)) > 0.0 else -1.0, "sink": sink, "speed": speed, "drift": drift, "bank": bank, "at": Vector2(position.x, position.z) + origin,
			"wheels": wheels, "on": on}
	touch.sink = maxf(touch.sink, sink)   # the hardest of the bounces counts
	if wheels:
		if sink > 4.2 or absf(drift) > 9.0:
			harm |= COLLAPSED
		elif absf(drift) > 5.5:
			harm |= TYRE_R if drift > 0 else TYRE_L
		if brakes.x > 0.3:
			harm |= TYRE_L   # never land with the brakes on
		if brakes.y > 0.3:
			harm |= TYRE_R
		if sink > 1.1 and speed > stall_speed() * 0.9 and harm == 0:
			_path = minf(sink * 0.32, 1.0) / speed   # bounced
			vel.y = _path * speed
			position.y += 0.01
			return
	else:
		harm |= COLLAPSED | PROPS
		running = 0
	_gs = maxf(0.0, vel.dot(ahead))
	_drift = drift
	_swing = 0.0
	_path = 0.0
	_slip = 0.0
	down = true
	autopilot = false
	vel = flight_velocity(basis, speed)


## One tick on the wheels, or on the belly. The tail comes up with speed and goes down with
## it. A tailwheel aircraft wants to swap ends: the locked tail wheel, the rudder and the
## brakes are what stop it.
func _roll(dt: float, input: Vector3, brakes: Vector2) -> void:
	var k := minf(1.0, dt * 2.5)
	_ip += (clampf(input.x + trim * 0.14, -1, 1) - _ip) * k
	_ir += (input.z - _ir) * k
	_iy += (input.y - _iy) * k
	if gear > 0.04:
		harm |= COLLAPSED | PROPS
		running = 0
	var on: int = surface.call(origin + Vector2(position.x, position.z))
	if on >= WATER:
		wreck = "The aircraft ran into the sea." if on == WATER else "The aircraft ran into a building."
		return
	var belly := harm & COLLAPSED != 0
	var angles := basis.get_euler()   # y yaw, x pitch, z roll
	var ahead := Vector3(-sin(angles.y), 0, -cos(angles.y))
	var aside := ahead.cross(Vector3.UP)
	var air := Vector3(wind.x, 0, wind.y)
	var margin := speed / stall_speed()
	var feel := minf(1.0, pow(speed / 45.0, 2))
	var lift := clampf(margin * margin * (0.30 + 5.8 * maxf(0.0, sin(angles.x))), 0.0, 1.0)
	var weight := 1.0 - lift
	if parked:
		brakes = Vector2.ONE

	# Brakes. Locked while the wing still carries the aircraft, a wheel skids and bursts.
	var grip := Vector2(0.25 if harm & TYRE_L else 1.0, 0.25 if harm & TYRE_R else 1.0) * brakes
	var hold: float = (grip.x + grip.y) * 0.5 * BRAKING * weight * [1.0, 0.75, 0.6, 0.0][on] * (1.0 - 0.35 * wet)
	if belly:
		hold = 0.0
	_scrub = _scrub + dt if maxf(brakes.x, brakes.y) > 0.8 and weight < 0.55 and _gs > 27.0 else maxf(0.0, _scrub - dt)
	if _scrub > 0.6 and not belly:
		harm |= (TYRE_L if brakes.x > 0.8 else 0) | (TYRE_R if brakes.y > 0.8 else 0)
		_scrub = 0.0

	# Pitch. Idling, the tail settles; with the propellers' wash over it, it flies level early.
	var fly_tail := smoothstep(18.0, 38.0, speed) * lerpf(0.25, 1.0, throttle)
	var level := lerpf(TAIL_DOWN + 0.05, -0.014, fly_tail) + _ip * 0.17 * feel - maxf(0.0, hold - 2.4) * 0.13
	if belly:
		level = 0.0
	var pitch := angles.x + clampf((level - angles.x) * 1.3, -0.3, 0.2) * dt
	pitch = minf(pitch, TAIL_DOWN)
	if pitch < NOSE_OVER:
		harm |= PROPS
		wreck = "The aircraft nosed over."
		return
	var roll := angles.z * (1.0 - minf(1.0, dt * 4.0))

	# Direction.
	var tail_on := pitch > TAIL_DOWN - 0.025 and not belly
	var turn := _iy * 0.17 * feel + (grip.x - grip.y) * 0.24 * weight + _asymmetry() * throttle * 0.045
	# Taxying, the rudder keys also stand for leading with an outboard engine, as crews did.
	turn += _iy * (0.03 + throttle * 0.25) * (1.0 - feel) * minf(1.0, _gs / 3.0)
	turn += air.dot(aside) * 0.0075 * minf(1.0, speed / 25.0) + throttle * 0.012 * (1.0 - feel)
	turn += (float(harm & TYRE_L != 0) - float(harm & TYRE_R != 0)) * 0.07 * minf(1.0, _gs / 10.0)
	var steady := 1.4
	if tail_on and tail_lock:
		steady = 2.8
		turn *= lerpf(0.3, 1.0, minf(1.0, _gs / 25.0))
	elif tail_on:
		steady = 1.5 - _gs * 0.09   # castering, it runs away above 37 mph
	if belly:
		steady = 0.7
		turn *= 0.2
	_swing += (turn - _swing * steady) * dt
	_swing = clampf(_swing, -1.2, 1.2)
	if absf(_swing) * _gs > 7.0 and not belly:
		harm |= COLLAPSED | PROPS   # ground-looped: the outside leg folds
		running = 0
	var yaw := angles.y + _swing * minf(1.0, _gs / 2.0) * dt

	# Along the ground.
	var pull := thrust() if not harm & PROPS else 0.0
	var resist: float = _form_drag(_dynamic()) + 0.12 * lift * lift + 9.81 * ROLLING[on] * weight + hold
	resist += float(harm & TYRE_L != 0) * 0.5 + float(harm & TYRE_R != 0) * 0.5
	if belly:
		resist += 9.81 * 0.35
	_gs = maxf(0.0, _gs + (pull - resist) * dt)
	_drift *= 1.0 - minf(1.0, dt * 3.0)
	basis = Basis.from_euler(Vector3(pitch, yaw, roll))
	ahead = Vector3(-sin(yaw), 0, -cos(yaw))
	vel = ahead * _gs + ahead.cross(Vector3.UP) * _drift
	position += vel * dt
	position.y = -_lowest(BELLY if belly else WHEELS)
	var through := vel - air
	speed = maxf(0.0, through.dot(ahead))

	# It leaves the ground when the wing will carry it and the nose asks it to.
	var available := 9.81 * (pow(speed / stall_speed(), 2) - 1.0)
	var demand := (sin(pitch) - incidence()) * speed * 0.95
	if minf(demand, available) > 0.12 and not belly:
		down = false
		speed = through.length()
		_slip = ahead.signed_angle_to(through, Vector3.UP) * -1.0
		_path = 0.004
		_gs = 0.0
		_drift = 0.0
		position.y += 0.005
		vel = flight_velocity(basis, speed)


## Read the same interpolated attitude as the camera, including on a remote crewman's machine.
## The HUD is metric, but these dials are marked in miles per hour, feet and feet/minute.
## compass_error: how much higher the compass reads than the true heading, radians.
func instruments(bt: Transform3D, compass_error := 0.0) -> void:
	var panel: ShaderMaterial = parts.instruments
	var fwd := -bt.basis.z
	var right_y := bt.basis.x.y
	var climb := vel.y
	panel.set_shader_parameter("flight", Vector4(speed / 0.44704, bt.origin.y / 0.3048,
		climb * 60.0 / 0.3048, atan2(fwd.x, -fwd.z) + compass_error))
	panel.set_shader_parameter("attitude", Vector4(atan2(right_y, bt.basis.y.y),
		asin(clampf(fwd.y, -1.0, 1.0)), -_turn_rate(right_y), -_iy))
	var power := Vector4.ZERO
	for i in 4:
		power[i] = throttle if turning(i) else -1.0
	panel.set_shader_parameter("power", power)
	panel.set_shader_parameter("gear_down", gear == 0.0)
	panel.set_shader_parameter("flaps", flaps)


## Moves what can be seen moving: propellers, control surfaces, landing gear.
func animate(dt: float) -> void:
	for i in 4:
		var on := turning(i)
		if on:
			parts.props[i].rotation.z += dt * (28.0 + throttle * 14.0)
		Model.blur_prop(parts.props[i], on)
	Model.pose(parts, gear, _ip, _ir, _iy, throttle, flaps)
	Model.switches(parts, gear_up, flap_target - flaps, trim, autopilot)


# --- turrets ---------------------------------------------------------------------

func aim_turret(id: String, aim_local: Vector3, dt: float) -> void:
	var tr = parts.turrets[id]
	var d = aim_local - tr.node.position
	var yaw = atan2(-d.x, -d.z)
	var pitch = clampf(atan2(d.y, Vector2(d.x, d.z).length()), tr.pmin, tr.pmax)
	_slew(tr, yaw, pitch, dt)


func idle_turret(id: String, dt: float) -> void:
	var tr = parts.turrets[id]
	_slew(tr, tr.y0, Model.HATCH_REST if id == "radio" else 0.0, dt * 0.4)


func _slew(tr: Dictionary, yaw: float, pitch: float, dt: float) -> void:
	var k = minf(1.0, dt * 7.0)
	tr.yaw += wrapf(yaw - tr.yaw, -PI, PI) * k
	tr.pitch += (pitch - tr.pitch) * k
	if tr == parts.turrets.radio:
		Model.pose_hatch(tr, tr.yaw, tr.pitch)
		return
	tr.node.rotation.y = tr.yaw
	tr.pivot.rotation.x = tr.pitch


## Next muzzle position for a turret, alternating barrels.
func muzzle(id: String) -> Vector3:
	var tr = parts.turrets[id]
	tr.alt = (tr.alt + 1) % tr.tips.size()
	return tr.tips[tr.alt].global_position


# --- damage ----------------------------------------------------------------------

## Hit volumes come from the model: "f" fuselage/tail, "w" wing, "" miss.
func hit_kind(lp: Vector3) -> String:
	return Model.hit_kind(lp)


## Applies a hit; returns a message for the HUD, or "".
func damage(kind: String, lp: Vector3) -> String:
	if kind == "w":
		for i in 4:
			if absf(Model.ENG_X[i] - lp.x) < 1.8:
				var was = eng[i]
				eng[i] = maxf(0.0, eng[i] - 7.0)
				if was > 0 and eng[i] <= 0:
					return "Engine %d is out" % (i + 1)
				return ""
		hp -= 0.4
	else:
		hp -= 0.7
	hp = maxf(hp, 0.0)
	return ""
