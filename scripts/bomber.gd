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
var gear := 0.0
var gear_up := true
const GEAR_TIME := 9.0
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
	gear = 0.0   # just took off: the gear comes up as the climb starts
	gear_up = true
	if is_inside_tree():
		reset_physics_interpolation()


func engines_alive() -> int:
	var n = 0
	for e in eng:
		if e > 0:
			n += 1
	return n


## One simulation tick. inp: x pitch, y yaw, z roll, w throttle change.
func step(dt: float, inp: Vector4, manual: bool, orbit := false, props := true) -> void:
	throttle = clampf(throttle + inp.w * dt * 0.35, 0.0, 1.0)
	fly(dt, Vector3(inp.x, inp.y, inp.z), manual, orbit, props)


## Full flight state, with X/Z as absolute (64-bit) world coordinates.
func pack_state(ox: float, oz: float) -> Array:
	return [ox + position.x, position.y, oz + position.z, basis.get_rotation_quaternion(), speed, throttle, _ip, _ir, _iy, _t, gear]


func unpack_state(s: Array, ox: float, oz: float) -> void:
	position = Vector3(s[0] - ox, s[1], s[2] - oz)
	basis = Basis(s[3])
	speed = s[4]
	throttle = s[5]
	_ip = s[6]
	_ir = s[7]
	_iy = s[8]
	_t = s[9]
	gear = s[10]
	vel = -basis.z * speed


## Interpolating clients: control positions and gear from a snapshot, for drawing.
func copy_controls(s: Array) -> void:
	_ip = s[6]
	_ir = s[7]
	_iy = s[8]
	gear = s[10]


## input: x = pitch (+ nose up), y = yaw (+ left), z = roll (+ left wing down).
## Without manual input the autopilot levels the wings and holds ap_alt.
func fly(dt: float, input: Vector3, manual: bool, orbit: bool, props := true) -> void:
	var fwd = -basis.z
	var right = basis.x
	var pi = input.x
	var ya = input.y
	var ro = input.z
	if not manual:
		ya = 0.0
		ro = clampf(((-0.12 if orbit else 0.0) - right.y) * 3.0, -1.0, 1.0)
		var climb = clampf((ap_alt - position.y) / 250.0, -0.12, 0.12)
		pi = clampf((climb - fwd.y) * 6.0, -1.0, 1.0)
	var k = minf(1.0, dt * 2.5)
	_ip += (pi - _ip) * k
	_ir += (ro - _ir) * k
	_iy += (ya - _iy) * k
	_t += dt
	gear = move_toward(gear, 1.0 if gear_up else 0.0, dt / GEAR_TIME)
	var turb = sin(_t * 1.1) * 0.004 + sin(_t * 3.7) * 0.003
	# Heavy aircraft: slow rates; bank feeds a coordinated turn.
	var e = Vector3((_ip * 0.42 + turb) * dt, (_iy * 0.22 + right.y * 0.5) * dt, _ir * 0.8 * dt)
	basis = (basis * Basis.from_euler(e)).orthonormalized()
	var target = 55.0 + 80.0 * throttle * engines_alive() / 4.0
	speed += ((target - speed) * 0.15 - fwd.y * 9.8 * 0.6) * dt
	speed = clampf(speed, 45.0, 200.0)
	vel = -basis.z * speed
	position += vel * dt
	if speed < 70.0:
		position.y -= (70.0 - speed) * 0.25 * dt
	if props:
		animate(dt)


## Moves what can be seen moving: propellers, control surfaces, landing gear.
func animate(dt: float) -> void:
	for i in 4:
		if eng[i] > 0:
			parts.props[i].rotation.z += dt * (28.0 + throttle * 14.0)
		Model.blur_prop(parts.props[i], eng[i] > 0)
	Model.pose(parts, gear, _ip, _ir, _iy, throttle)


# --- turrets ---------------------------------------------------------------------

func aim_turret(id: String, aim_local: Vector3, dt: float) -> void:
	var tr = parts.turrets[id]
	var d = aim_local - tr.node.position
	var yaw = atan2(-d.x, -d.z)
	var pitch = clampf(atan2(d.y, Vector2(d.x, d.z).length()), tr.pmin, tr.pmax)
	_slew(tr, yaw, pitch, dt)


func idle_turret(id: String, dt: float) -> void:
	var tr = parts.turrets[id]
	_slew(tr, tr.y0, 0.0, dt * 0.4)


func _slew(tr: Dictionary, yaw: float, pitch: float, dt: float) -> void:
	var k = minf(1.0, dt * 7.0)
	tr.yaw += wrapf(yaw - tr.yaw, -PI, PI) * k
	tr.pitch += (pitch - tr.pitch) * k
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
