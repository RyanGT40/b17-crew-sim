extends Node3D
## Enemy fighters, bullets (friendly and hostile) and bombs.
## Simulation runs on the fixed tick; tracers are drawn every frame between ticks.
## The host runs fighter AI and decides every hit. Clients place fighters from
## interpolated snapshots and draw cosmetic tracers and sparks that never do damage.

const Geo = preload("res://scripts/geo.gd")
const MAXB := 800

var g   # main.gd
var fighters = []
var bullets = []
var bombs = []
var kills := 0
var spawn_t := 30.0
const BOMBS := 40
var bombs_left := BOMBS
var _bomb_t := 0.0
var _warned := false
var _next_id := 1
var seen_hits := 0   # hits this player saw its own bullets make (for the lag test)
var _tracers: MultiMesh
var _fmat: StandardMaterial3D
var _dark: StandardMaterial3D


func _ready() -> void:
	_fmat = Geo.mat(Color("56603f"), 0.25, 0.6)
	_dark = Geo.mat(Color(0.14, 0.15, 0.16), 0.4, 0.55)
	_tracers = MultiMesh.new()
	_tracers.transform_format = MultiMesh.TRANSFORM_3D
	_tracers.use_colors = true
	_tracers.instance_count = MAXB
	_tracers.visible_instance_count = 0
	var bm = BoxMesh.new()
	var sm = ShaderMaterial.new()
	sm.shader = load("res://shaders/tracer.gdshader")
	bm.material = sm
	_tracers.mesh = bm
	var mi = MultiMeshInstance3D.new()
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # instances placed every frame
	mi.multimesh = _tracers
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))
	add_child(mi)


func reset() -> void:
	for f in fighters:
		f.node.queue_free()
	for b in bombs:
		b.node.queue_free()
	fighters.clear()
	bullets.clear()
	bombs.clear()
	kills = 0
	spawn_t = 30.0
	bombs_left = BOMBS
	_bomb_t = 0.0
	_warned = false


func alive_count() -> int:
	var n = 0
	for f in fighters:
		if not f.dead:
			n += 1
	return n


# --- fighters --------------------------------------------------------------------

func _make_fighter(id: int, pos: Vector3) -> Dictionary:
	var n = Node3D.new()
	var b = Node3D.new()
	n.add_child(b)
	Geo.cyl(b, 0.32, 0.6, 8.5, _fmat, Vector3.ZERO, Vector3(PI / 2, 0, 0), 10)
	Geo.cyl(b, 0.66, 0.66, 1.0, _dark, Vector3(0, 0, -4.2), Vector3(PI / 2, 0, 0), 12)
	Geo.box(b, Vector3(11.5, 0.18, 2.0), _fmat, Vector3(0, -0.35, -1.0))
	Geo.box(b, Vector3(3.8, 0.12, 1.1), _fmat, Vector3(0, 0.1, 3.7))
	Geo.box(b, Vector3(0.12, 1.4, 1.2), _fmat, Vector3(0, 0.75, 3.6))
	var c = Geo.sphere(b, 0.45, _dark, Vector3(0, 0.5, -0.6), 12)
	c.scale = Vector3(1, 1, 2.2)
	var p = Node3D.new()
	p.position = Vector3(0, 0, -4.8)
	b.add_child(p)
	for k in 3:
		var pv = Node3D.new()
		pv.rotation.z = k * TAU / 3
		p.add_child(pv)
		Geo.box(pv, Vector3(0.16, 1.7, 0.05), _dark, Vector3(0, 0.85, 0))
	add_child(n)
	n.position = pos
	n.reset_physics_interpolation()
	return {
		"id": id, "node": n, "body": b, "prop": p, "hp": 5, "st": "atk", "fire": 0.0, "shoot": 0.0,
		"dead": false, "dead_t": 0.0, "synced": false, "spd": randf_range(140, 165), "vel": Vector3.ZERO,
		"off": Vector3(randf_range(-30, 30), randf_range(-14, 14), randf_range(-30, 30)), "brk": Vector3.ZERO,
	}


func spawn(dist_min := 2300.0, dist_max := 2900.0) -> void:
	var a = randf() * TAU
	var d = randf_range(dist_min, dist_max)
	var bp = g.bomber.position
	var f = _make_fighter(_next_id, bp + Vector3(cos(a) * d, randf_range(-250, 500), sin(a) * d))
	_next_id += 1
	f.node.look_at(bp, Vector3.UP)
	f.node.reset_physics_interpolation()
	fighters.append(f)


## Host only: fighter AI and enemy fire.
func update_fighters(dt: float) -> void:
	var B = g.bomber
	if g.radio.exercise:
		if not _warned and g.nav_time() >= g.Radio.ATTACK:
			_warned = true
			var high := _make_fighter(_next_id, B.to_global(Vector3(100, 520, 1030)))
			_next_id += 1
			high.st = "high"
			high.spd = 155.0
			high.node.basis = B.basis
			high.node.reset_physics_interpolation()
			fighters.append(high)
			g.net.msg_all("Fighter high astern")
	elif alive_count() < mini(2 + kills / 3, 5):
		if B.clearance() > 300.0:   # nobody bothers an aircraft on the ground or in the circuit
			spawn_t -= dt
		if spawn_t <= 0.0:
			spawn()
			spawn_t = randf_range(5, 10)
	for i in range(fighters.size() - 1, -1, -1):
		var f = fighters[i]
		var n: Node3D = f.node
		f.prop.rotation.z += dt * 40.0
		f.shoot -= dt
		if f.dead:
			f.dead_t += dt
			if _fall(f, dt):
				fighters.remove_at(i)
			continue
		if not _warned and g.in_sight(B.position, n.position):
			_warned = true
			g.net.msg_all("Fighters inbound · man a gun station")
		var to_b = B.position - n.position
		var dist = to_b.length()
		var tgt: Vector3
		if f.st == "high":
			# Close from above and behind before diving into a normal firing pass.
			tgt = n.position + B.vel + to_b.normalized() * 55.0
			if dist < 550.0:
				f.st = "atk"
		elif f.st == "atk":
			tgt = B.position + B.vel * (dist / 900.0) + f.off
			if dist < 170.0:
				f.st = "brk"
				f.brk = Vector3(randf_range(-1, 1), randf_range(-0.5, 0.1), randf_range(-1, 1)).normalized()
		else:
			tgt = n.position + f.brk * 1000.0
			if dist > 1500.0:
				if g.radio.exercise:
					n.queue_free()
					fighters.remove_at(i)
					continue
				f.st = "atk"
		tgt.y = maxf(tgt.y, 60.0 if n.position.y > 60.0 else 200.0)
		var des = (tgt - n.position).normalized()
		if absf(des.y) < 0.97:
			var ld = n.basis.inverse() * des
			n.basis = n.basis.slerp(Basis.looking_at(des, Vector3.UP), minf(1.0, dt * (1.2 if f.st == "atk" else 1.7)))
			f.body.rotation.z += (clampf(-ld.x * 2.5, -1.3, 1.3) - f.body.rotation.z) * minf(1.0, dt * 3.0)
		var fwd = -n.basis.z
		f.vel = fwd * f.spd
		n.position += f.vel * dt
		f.fire -= dt
		if f.st == "atk" and dist < 900.0 and dist > 140.0 and f.fire <= 0.0 and fwd.dot(to_b / dist) > 0.975 and g.in_sight(n.position, B.position):
			f.fire = 0.09
			f.shoot = 0.2
			_enemy_burst(f)


func _enemy_burst(f: Dictionary) -> void:
	var n: Node3D = f.node
	var fwd = -n.basis.z
	for s in [-2.3, 2.3]:
		var p = n.position + n.basis * Vector3(s, -0.3, -2.5)
		var d = (fwd + Vector3(randf_range(-0.014, 0.014), randf_range(-0.014, 0.014), randf_range(-0.014, 0.014))).normalized()
		bullets.append({"p": p, "v": d * 820.0 + f.vel, "life": 1.3, "fr": false, "age": 0.0})


## A shot-down fighter falls to the sea. Snapshots only carry it for the first half
## second after it dies; after that every player animates the fall locally.
## Returns true once it has hit the water and been freed.
func _fall(f: Dictionary, dt: float) -> bool:
	var n: Node3D = f.node
	f.vel = f.vel + Vector3(0, -9.8 * dt, 0)
	n.position += f.vel * dt
	_falling_fx(f, dt)
	if n.position.y < 2.0:
		g.fx.boom(n.position, true)
		n.queue_free()
		return true
	return false


func _falling_fx(f: Dictionary, dt: float) -> void:
	f.body.rotation.z += dt * 2.5
	f.node.rotate_object_local(Vector3.RIGHT, dt * 0.25)
	if randf() < 0.8:
		g.fx.puff(f.node.position, Vector3(0, 3, 0), Color(1, 0.55, 0.2) if randf() < 0.3 else Color(0.17, 0.17, 0.17), 5.0, 9.0, 2.5, false, 0.85)


const PACK := 13   # floats per fighter in a snapshot

## Host: snapshot of every fighter, compactly: 13 floats each, position relative to the bomber.
func pack() -> PackedFloat32Array:
	var out = PackedFloat32Array()
	for f in fighters:
		if f.dead and f.dead_t > 0.5:
			continue
		var r: Vector3 = f.node.position - g.bomber.position
		var q: Quaternion = f.node.basis.get_rotation_quaternion()
		var v: Vector3 = f.vel
		out.append_array([f.id, r.x, r.y, r.z, q.x, q.y, q.z, q.w, v.x, v.y, v.z,
			(1 if f.dead else 0) + (2 if f.shoot > 0.0 else 0), f.body.rotation.z])
	return out


## Client: unpack a snapshot's fighters into id -> [id, abs x, y, abs z, quat, vel, dead, shooting, bank].
static func unpack(data: PackedFloat32Array, bomber_abs: Array) -> Dictionary:
	var out = {}
	for i in range(0, data.size(), PACK):
		var id = int(data[i])
		var fl = int(data[i + 11])
		out[id] = [id, bomber_abs[0] + data[i + 1], bomber_abs[1] + data[i + 2], bomber_abs[2] + data[i + 3],
			Quaternion(data[i + 4], data[i + 5], data[i + 6], data[i + 7]).normalized(),
			Vector3(data[i + 8], data[i + 9], data[i + 10]), fl & 1 != 0, fl & 2 != 0, data[i + 12]]
	return out


func _find(id: int):
	for f in fighters:
		if f.id == id:
			return f
	return null


## Client, each tick: place fighters between snapshots a and b (k = 0..1), or
## extrapolate from a by `extra` ticks when b hasn't arrived.
func interp(a: Dictionary, b, k: float, extra: float, ox: float, oz: float) -> void:
	var seen = {}
	for f in fighters:
		f.synced = false
	for id in a.f:
		seen[id] = true
		var ea: Array = a.f[id]
		var eb = b.f.get(id) if b != null else null
		var pos: Vector3
		var q: Quaternion = ea[4]
		var bank: float = ea[8]
		if eb != null:
			pos = Vector3(lerpf(ea[1], eb[1], k) - ox, lerpf(ea[2], eb[2], k), lerpf(ea[3], eb[3], k) - oz)
			q = q.slerp(eb[4], k)
			bank = lerpf(bank, eb[8], k)
		else:
			var ticks = extra if b == null else k * (b.tick - a.tick)
			pos = Vector3(ea[1] - ox, ea[2], ea[3] - oz) + ea[5] * ticks / 60.0
		var f = _find(id)
		if f == null:
			f = _make_fighter(id, pos)
			fighters.append(f)
		var dead: bool = ea[6] or (eb != null and eb[6] and k > 0.5)
		if dead and not f.dead:
			g.fx.boom(pos, false)
		f.dead = dead
		f.synced = true
		f.vel = ea[5]
		f.shoot = 1.0 if ea[7] else 0.0
		f.node.position = pos
		f.node.basis = Basis(q)
		f.body.rotation.z = bank
	for i in range(fighters.size() - 1, -1, -1):
		var f = fighters[i]
		if not seen.has(f.id) and not f.dead:
			f.node.queue_free()
			fighters.remove_at(i)


## Client, each tick: propellers, smoke from falling fighters, enemy tracers.
func client_tick(dt: float) -> void:
	for i in range(fighters.size() - 1, -1, -1):
		var f = fighters[i]
		f.prop.rotation.z += dt * 40.0
		if f.dead:
			if not f.synced:
				if _fall(f, dt):
					fighters.remove_at(i)
			elif randf() < 0.8:
				g.fx.puff(f.node.position, Vector3(0, 3, 0), Color(1, 0.55, 0.2) if randf() < 0.3 else Color(0.17, 0.17, 0.17), 5.0, 9.0, 2.5, false, 0.85)
			continue
		f.fire -= dt
		if f.shoot > 0.0 and f.fire <= 0.0:
			f.fire = 0.09
			_enemy_burst(f)


# --- bullets ---------------------------------------------------------------------

static func seg_dist(a: Vector3, b: Vector3, p: Vector3) -> float:
	var ab = b - a
	var t = clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	return (a + ab * t).distance_to(p)


## lag: host only, ticks to rewind the fighters when checking this bullet (remote gunners).
## mine: fired from this player's own station.
func fire(from: Vector3, toward: Vector3, base_vel: Vector3, lag := 0, mine := false, remote := false) -> void:
	var d = (toward - from).normalized()
	d += Vector3(randf_range(-0.004, 0.004), randf_range(-0.004, 0.004), randf_range(-0.004, 0.004))
	bullets.append({"p": from, "v": d.normalized() * 880.0 + base_vel, "life": 1.7, "fr": true, "age": 0.0, "lag": lag, "mine": mine, "remote": remote})


## Each tick: move bullets and check hits.
func update_bullets(dt: float) -> void:
	var B = g.bomber
	var host = g.net.is_host()
	for i in range(bullets.size() - 1, -1, -1):
		var b = bullets[i]
		var prev: Vector3 = b.p
		b.p = prev + b.v * dt
		b.life -= dt
		b.age += dt
		var hit = b.p.y < 0.0
		if not hit and b.fr:
			var lag: int = b.get("lag", 0)
			for f in fighters:
				if f.dead:
					continue
				var target: Vector3 = f.node.position
				if host and lag > 0:
					var r = g.net.rewound(f.id, lag)
					if r != null:
						target = r
				if seg_dist(prev, b.p, target) < 6.5:
					hit = true
					g.fx.puff(b.p, f.vel, Color(1, 0.88, 0.6), 3.0, 6.0, 0.15, true)
					if b.get("mine", false):
						seen_hits += 1
					if host:
						if b.get("remote", false):
							g.net.remote_hits += 1
						f.hp -= 1
						if f.hp <= 0:
							f.dead = true
							kills += 1
							g.fx.boom(f.node.position, false)
							g.net.msg_all("Fighter down")
					break
		elif not hit and not b.fr and not g.dead and b.p.distance_squared_to(B.position) < 3600.0:
			for s in range(1, 5):
				var q = prev.lerp(b.p, s / 4.0)
				var lp = B.to_local(q)
				var k = B.hit_kind(lp)
				if k != "":
					hit = true
					if host:
						g.on_bomber_hit(k, lp, q)
					else:
						g.hit_fx(q)
					break
		if hit or b.life <= 0.0:
			bullets.remove_at(i)


## Every frame: draw tracers where the bullets are between the last two ticks.
func draw_tracers(cam: Camera3D) -> void:
	var B = g.bomber
	var back = (1.0 - Engine.get_physics_interpolation_fraction()) / Engine.physics_ticks_per_second
	var n = 0
	for b in bullets:
		if n >= MAXB:
			break
		if b.age < 0.05:
			continue   # skip the first ~40 m so a tracer never fills the gunner's view
		var rel: Vector3 = b.v - (B.vel if b.fr else Vector3.ZERO)
		var ln = rel.length() * 0.03
		var dir = rel.normalized()
		var w = maxf(0.12, cam.global_position.distance_to(b.p) * 0.0022)
		var up = Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
		var bs = Basis.looking_at(dir, up)
		var p: Vector3 = b.p - b.v * back
		_tracers.set_instance_transform(n, Transform3D(Basis(bs.x * w, bs.y * w, bs.z * ln), p - dir * ln * 0.5))
		_tracers.set_instance_color(n, Color(1.0, 0.5, 0.12) if b.fr else Color(0.3, 1.0, 0.4))
		n += 1
	_tracers.visible_instance_count = n


# --- bombs -----------------------------------------------------------------------

func can_bomb() -> bool:
	return bombs_left > 0 and _bomb_t <= 0.0 and not g.bomber.down


const RACK := Vector3(0, -1.75, -5.0)


static func fall_velocity(v: Vector3, dt: float) -> Vector3:
	return (v + Vector3(0, -9.8 * dt, 0)) * (1.0 - dt * 0.03)


## Preview the same fixed ticks as a live game object; don't create a second
## set of flight rules for the sight. Only used while tracking a mark.
func forecast() -> Vector3:
	var p: Vector3 = g.bomber.to_global(RACK)
	var v: Vector3 = g.bomber.vel
	var dt: float = g.net.TICK
	for i in 7200:
		v = fall_velocity(v, dt)
		p += v * dt
		if p.y <= 0.0:
			break
	return p


func spawn_bomb(position_at_release: Vector3, velocity: Vector3) -> void:
	_bomb_t = 0.35
	var n = Node3D.new()
	Geo.cyl(n, 0.28, 0.28, 1.6, _fmat, Vector3.ZERO, Vector3(PI / 2, 0, 0), 10)
	Geo.sphere(n, 0.28, _fmat, Vector3(0, 0, -0.8), 10)
	Geo.box(n, Vector3(0.7, 0.04, 0.4), _fmat, Vector3(0, 0, 0.85))
	Geo.box(n, Vector3(0.04, 0.7, 0.4), _fmat, Vector3(0, 0, 0.85))
	add_child(n)
	n.global_position = position_at_release
	n.reset_physics_interpolation()
	bombs.append({"node": n, "v": velocity})


func update_bombs(dt: float) -> void:
	_bomb_t -= dt
	for i in range(bombs.size() - 1, -1, -1):
		var b = bombs[i]
		var n: Node3D = b.node
		b.v = fall_velocity(b.v, dt)
		n.position += b.v * dt
		var vd: Vector3 = b.v.normalized()
		if absf(vd.y) < 0.98:
			n.basis = Basis.looking_at(vd, Vector3.UP)
		if n.position.y <= 0.0:
			var p = Vector3(n.position.x, 4.0, n.position.z)
			for k in 10:
				g.fx.puff(p, Vector3(randf_range(-6, 6), randf_range(20, 60), randf_range(-6, 6)), Color(0.92, 0.96, 1.0), 30.0, 40.0, randf_range(1.5, 3.0), false, 0.9)
			g.fx.boom(p, true)
			n.queue_free()
			bombs.remove_at(i)


func shift(d: Vector3) -> void:
	for f in fighters:
		f.node.position -= d
	for b in bullets:
		b.p -= d
	for b in bombs:
		b.node.position -= d
