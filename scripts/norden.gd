extends RefCounted
## A game sight over this map's flat sea and islands. The player sets sweep and drift,
## then the simulated stabilizer follows the selected point. No real sight tables.
var sweep := 0.82      # radians forward from the vertical
var drift := 0.0
var mark := PackedFloat64Array()  # shared absolute X/Z; never shift with the local origin
var armed := false
var released := false
var seconds := 0.0
var cross_track := 0.0
var direction := 0.0
# Angles ahead of the vertical, to the mark and to where a bomb let go now would land.
# They close on each other through the run, and an armed sight releases when they meet.
var sighting := 0.0
var dropping := 0.0
var level := false


func tracking() -> bool:
	return mark.size() == 2


func clear() -> void:
	mark = PackedFloat64Array()
	armed = false
	released = false
	direction = 0.0
	seconds = 0.0
	cross_track = 0.0


func point(g) -> Vector3:
	return Vector3(mark[0] - g.ox, 0, mark[1] - g.oz)


func adjust(delta: Vector2, fine: bool) -> void:
	if not tracking():
		var k := 0.00028 if fine else 0.00085
		sweep = clampf(sweep - delta.y * k, 0.05, 1.20)
		drift = clampf(drift + delta.x * k, -0.68, 0.68)


func camera(g, bt: Transform3D) -> void:
	# Optical exit under the nose, independent of chin turret aim. The forward
	# reference keeps the image upright even when tracking straight down.
	var eye := bt * Vector3(0, -1.35, -11.35)
	var forward := Vector3(-bt.basis.z.x, 0, -bt.basis.z.z).normalized()
	if forward.is_zero_approx():
		forward = Vector3.FORWARD
	var axis := forward.rotated(Vector3.UP, -drift) * sin(sweep) + Vector3.DOWN * cos(sweep)
	if tracking():
		axis = (point(g) - eye).normalized()
	g.cam.global_transform = Transform3D(Basis.looking_at(axis, forward), eye)
	g.cam.fov = 10.0 if g.zoom else 24.0


func acquire(g) -> void:
	if tracking():
		return
	var axis: Vector3 = -g.cam.global_basis.z
	if axis.y >= -0.01:
		return
	var eye: Vector3 = g.cam.global_position
	var p := eye - axis * (eye.y / axis.y)
	g.net.request_mark(PackedFloat64Array([p.x + g.ox, p.z + g.oz]))


func aligned() -> bool:
	return level and absf(cross_track) <= 35.0


func tick(g) -> void:
	var b = g.bomber
	if not tracking():
		direction = 0.0
		b.steer = 0.0
		return
	var speed := Vector3(b.vel.x, 0, b.vel.z)
	var along := speed.normalized()
	var impact: Vector3 = g.combat.forecast()
	var offset := point(g) - impact
	seconds = offset.dot(along) / maxf(1.0, speed.length())
	cross_track = offset.dot(along.cross(Vector3.UP))
	sighting = atan2((point(g) - b.position).dot(along), b.position.y)
	dropping = atan2((impact - b.position).dot(along), b.position.y)
	level = b.basis.y.y > 0.98 and not b.stalled()
	direction = clampf(cross_track / 175.0, -1.0, 1.0) if seconds > 0.0 and not released else 0.0
	b.steer = direction
	if not g.net.is_host() or not armed or seconds > 0.0:
		return
	# A single crossing, never a delayed drop after a missed run or during a turn.
	armed = false
	if seconds >= -0.1 and aligned() and g.combat.can_bomb():
		g.net.release_bomb()
	else:
		g.net.msg_all("Run missed · release inhibited")


func cue() -> String:
	if released:
		return "RELEASED"
	if seconds <= 0.0:
		return "PAST RELEASE"
	if absf(cross_track) > 35.0:
		return "STEER LEFT" if cross_track < 0 else "STEER RIGHT"
	return "ON COURSE" if level else "LEVEL WINGS"
