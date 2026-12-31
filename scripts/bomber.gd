extends Node3D
## The bomber: flight model, turrets and damage. The look comes from b17_model.gd.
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
var _path := 0.0   # sine of flight path angle, distinct from nose pitch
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
	_ip = 0.0
	_ir = 0.0
	_iy = 0.0
	_t = 0.0
	vel = Vector3.FORWARD * speed
	if is_inside_tree():
		reset_physics_interpolation()


func engines_alive() -> int:
	var n = 0
	for e in eng:
		if e > 0:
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
			autopilot = not autopilot
			ap_alt = position.y


## One simulation tick. inp: x pitch, y yaw, z roll, w throttle change.
func step(dt: float, inp: Vector4, manual: bool, orbit := false, props := true) -> void:
	throttle = clampf(throttle + inp.w * dt * 0.35, 0.0, 1.0)
	var stick := Vector3(inp.x, inp.y, inp.z)
	if manual and stick.length_squared() > 0.01:
		autopilot = false
	fly(dt, stick, manual and not autopilot, orbit, props)


## Full flight state, with X/Z as absolute (64-bit) world coordinates.
func pack_state(ox: float, oz: float) -> Array:
	return [ox + position.x, position.y, oz + position.z, basis.get_rotation_quaternion(), speed,
		throttle, _ip, _ir, _iy, _t, gear, Vector4(flaps, flap_target, trim, _path),
		gear_up, autopilot, ap_alt, steer]


func unpack_state(s: Array, ox: float, oz: float) -> void:
	position = Vector3(s[0] - ox, s[1], s[2] - oz)
	basis = Basis(s[3])
	speed = s[4]
	_t = s[9]
	copy_controls(s)
	vel = flight_velocity(basis, speed)


## Interpolating clients: control positions and gear from a snapshot, for drawing.
func copy_controls(s: Array) -> void:
	throttle = s[5]
	_ip = s[6]
	_ir = s[7]
	_iy = s[8]
	gear = s[10]
	flaps = s[11].x
	flap_target = s[11].y
	trim = s[11].z
	_path = s[11].w
	gear_up = s[12]
	autopilot = s[13]
	ap_alt = s[14]
	steer = s[15]


func _turn_rate(right_y: float) -> float:
	# Bank bends the flight path in world yaw. Limit the load at steep bank.
	var bank := right_y / maxf(0.4, basis.y.y)
	var asymmetric := (float(eng[3] > 0) - float(eng[0] > 0)) * 2.0 + float(eng[2] > 0) - float(eng[1] > 0)
	return 9.81 * bank / speed + _iy * 0.065 + asymmetric * throttle * 0.008


func stall_speed() -> float:
	# Indicated speed threshold expressed as true speed at the current height and load.
	var density := exp(-maxf(position.y, 0.0) / 9500.0)
	return (47.0 - 9.0 * flaps) / sqrt(maxf(0.12, density * maxf(0.35, basis.y.y)))


func stalled() -> bool:
	return speed < stall_speed() or -basis.z.y - _path > 0.26


func flight_velocity(att: Basis, airspeed: float) -> Vector3:
	var horizontal := Vector3(-att.z.x, 0, -att.z.z).normalized()
	return (horizontal * sqrt(maxf(0, 1.0 - _path * _path)) + Vector3.UP * _path) * airspeed


## input: x = pitch (+ nose up), y = yaw (+ left), z = roll (+ left wing down).
## Without manual input the autopilot holds ap_alt, with the wings level unless the
## bombsight is steering.
func fly(dt: float, input: Vector3, manual: bool, orbit: bool, props := true) -> void:
	var fwd = -basis.z
	var right = basis.x
	gear = move_toward(gear, 1.0 if gear_up else 0.0, dt / GEAR_TIME)
	flaps = move_toward(flaps, flap_target, dt / FLAP_TIME)
	var margin := speed / stall_speed()
	var authority := clampf(margin * margin * 0.58, 0.16, 1.0)
	var lift_bias := flaps * 0.044 - (1.0 - clampf(basis.y.y, 0, 1)) * 0.13
	var pi = input.x + trim * 0.14
	var ya = input.y
	var ro = input.z
	if not manual:
		ya = 0.0
		var bank = -0.12 if orbit else -STEER_BANK * steer
		ro = clampf((bank - atan2(right.y, basis.y.y)) * 2.7, -1.0, 1.0)
		var climb = clampf((ap_alt - position.y) / 580.0, -0.08, 0.08)
		# Prefer lowering the nose to trying to hold height through a stall.
		climb = minf(climb, (margin - 1.18) * 0.48)
		pi = (climb - lift_bias - fwd.y) * 5.0
	pi = clampf(pi, -1.0, 1.0)
	var k = minf(1.0, dt * 2.5)
	_ip += (pi - _ip) * k
	_ir += (ro - _ir) * k
	_iy += (ya - _iy) * k
	_t += dt
	var turb = sin(_t * 1.1) * 0.002 + sin(_t * 3.7) * 0.001
	var loss := clampf((1.0 - margin) * 3.0, 0, 1)
	var pitch_rate = _ip * 0.18 * authority - fwd.y * 0.12 - loss * 0.13 + turb
	var e = Vector3(pitch_rate, 0, _ir * 0.48 * authority) * dt
	basis = (Basis(Vector3.UP, _turn_rate(right.y) * dt) * basis * Basis.from_euler(e)).orthonormalized()
	# The nose leads the velocity vector. Limit available lift and unload the wing
	# if the nose gets too far above the path. These are game tuning values.
	var demand := (-basis.z.y + lift_bias - _path) * speed * 0.95
	var available := 9.81 * (margin * margin - 1.0)
	if -basis.z.y - _path > 0.26:
		available = -5.0
	_path = clampf(_path + clampf(demand, -12, clampf(available, -9, 16)) * dt / speed, -0.98, 0.98)
	var q := pow(speed / 105.0, 2) * exp((2400.0 - position.y) / 9500.0)
	var drag := q * (1.15 + 0.52 * (1.0 - gear) + 1.05 * flaps * flaps)
	drag += 0.35 / maxf(0.25, q * maxf(0.4, basis.y.y))
	var thrust := 2.0 * throttle * engines_alive() / 4.0 * clampf(105.0 / speed, 0.5, 1.55)
	speed = clampf(speed + (thrust - drag - 9.81 * _path) * dt, 25.0, 200.0)
	vel = flight_velocity(basis, speed)
	position += vel * dt
	if props:
		animate(dt)


## Read the same interpolated attitude as the camera, including on a remote crewman's machine.
## The HUD is metric, but these dials are marked in miles per hour, feet and feet/minute.
func instruments(bt: Transform3D) -> void:
	var panel: ShaderMaterial = parts.instruments
	var fwd := -bt.basis.z
	var right_y := bt.basis.x.y
	var climb := vel.y
	panel.set_shader_parameter("flight", Vector4(speed / 0.44704, bt.origin.y / 0.3048,
		climb * 60.0 / 0.3048, atan2(fwd.x, -fwd.z)))
	panel.set_shader_parameter("attitude", Vector4(atan2(right_y, bt.basis.y.y),
		asin(clampf(fwd.y, -1.0, 1.0)), -_turn_rate(right_y), -_iy))
	var power := Vector4.ZERO
	for i in 4:
		power[i] = throttle if eng[i] > 0 else -1.0
	panel.set_shader_parameter("power", power)
	panel.set_shader_parameter("gear_down", gear == 0.0)
	panel.set_shader_parameter("flaps", flaps)


## Moves what can be seen moving: propellers, control surfaces, landing gear.
func animate(dt: float) -> void:
	for i in 4:
		if eng[i] > 0:
			parts.props[i].rotation.z += dt * (28.0 + throttle * 14.0)
		Model.blur_prop(parts.props[i], eng[i] > 0)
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
