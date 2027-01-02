## The other players, and your own figure seen from outside: who is where, and how he sits, stands, aims or
## crawls there. figure.gd turns these poses into a man. Everything is in aircraft space.
##
## The network says which station a crewmate has, or where he's walking (main.gd's pack_crew()). Where his
## hands go comes from the guns and controls themselves, as they're drawn that frame.

const Figure = preload("res://scripts/figure.gd")
const Model = preload("res://scripts/b17_model.gd")
const Pose = Figure.Pose
const SETTLE := 0.45              # seconds to take up a new pose
const MASK_HEIGHT := 3048.0       # masks went on at 10,000 feet, and came off there on the way down
## Walking: how far ahead of his hips a foot comes down, as part of a stride, and metres from ankle to ball.
const REACH := 0.27
const BALL := 0.14
const ROUND_HIM := 0.25           # metres from the middle of him to the outside of his jacket
## A flexible gun's spade grips in its mount's space: the gun's place on the mount, then build_guns.py's flex().
const SPADES := Vector3(0.058, 0.048, 0.580)
## The control wheel's rim from its hub (props.py): its radius, and the way its axle points.
const RIM := 0.190
const AXLE := Vector3(0, 0.3134, 0.9496)
const CHART := -0.3975             # how high the chart lies on the navigator's table (props.py)
const TIPTOE := 0.50              # radians his heels are raised to get his eyes into the astrodome

var g                             # main.gd
var own := {}                     # your own figure, kept only while you're looking from outside
var _t := 0.0
var _eye := Vector3.INF            # where you're looking from, in aircraft space


## Which jacket a player has on. It comes from his id, so every machine dresses him alike with nothing sent, and he
## keeps it when he changes places. The host is 1.
static func jacket(id: int) -> String:
	return "a2" if id % 2 else "b10"


## Called by main.gd for a new crewmate.
func make(id: int) -> Dictionary:
	var man := Figure.new(jacket(id))
	g.bomber.add_child(man)
	var head := Node3D.new()
	man.add_child(head)
	var l := Label3D.new()
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.0007
	l.font_size = 30
	l.outline_size = 8
	l.modulate = Color(1, 1, 1)
	head.add_child(l)
	l.position = Vector3(0, 0.26, 0)
	return {"id": id, "root": man, "body": man.body, "head": head, "label": l, "station": -2, "name": "",
		"tpos": Vector3(0, -0.31, -6.45), "tyaw": 0.0, "height": 1.55,        # where he's walking, from the network
		"aloft": 0,                                     # the navigator: 1 with his head in the astrodome, 2 with the sextant up
		"at": Vector3.INF, "yaw": 0.0, "stride": 0.0, "pace": 0.0, "high": 1.55,     # and as drawn
		"settle": 1.0, "phase": randf() * TAU,
		"plant": [Vector3.INF, Vector3.INF], "down": [false, false]}        # where his feet are, and whether they're on the floor


## The latest word on a crewmate: s is pack_crew() from his machine.
func hear(a: Dictionary, s: Array) -> void:
	var st: int = s[0]
	a.label.text = s[6]
	a.name = s[6]
	var aloft: int = s[7] if s.size() > 7 else 0
	if st != a.station or aloft != a.aloft:
		if a.station >= -1:
			a.root.keep()
			a.settle = 0.0
		if st != a.station or a.aloft == 0:
			a.at = Vector3.INF
			a.yaw = s[5]
		a.station = st
		a.aloft = aloft
	a.tpos = Vector3(s[1], s[2], s[4])
	a.tyaw = s[5]
	# Someone who has just arrived may not have ducked yet. crew.gd never goes below 0.35.
	a.height = maxf(minf(s[3], g.ceiling_at(s[4]) - 0.16) - s[2], 0.35)


## Every frame, after the camera: main.gd's _process().
func draw(dt: float) -> void:
	_t += dt
	_eye = _home() * g.cam.global_position
	var mine: bool = g.outside() and not g.dead
	if not own.is_empty() and (not mine or own.id != g.net.me()):          # back inside, or your id has changed
		own.root.queue_free()
		own = {}
	if mine and own.is_empty():
		own = make(g.net.me())
	if not own.is_empty():
		hear(own, g.pack_crew())
		own.label.hide()
		_place(own, dt)
	for id in g.avatars:
		_place(g.avatars[id], dt)


func _place(a: Dictionary, dt: float) -> void:
	a.settle = minf(1.0, a.settle + dt / SETTLE)
	var man = a.root
	var p: Pose = station_pose(a, a.station, dt) if a.station >= 0 else _afoot(a, dt)
	man.pose(p, smoothstep(0.0, 1.0, a.settle))
	man.wear(g.bomber.position.y > MASK_HEIGHT, true)
	man.visible = not _around(man, _eye)
	a.head.position = man.joints[man.bone.eye] if a.settle >= 1.0 else (a.head.position as Vector3).lerp(man.joints[man.bone.eye], minf(1.0, dt * 8.0))


## Your eye is inside him, as when you squeeze past a man at his gun. You'd see the inside of his jacket.
func _around(man, eye: Vector3) -> bool:
	var spine := PackedVector3Array()
	for n in ["hips", "waist", "chest", "neck", "eye"]:
		spine.append(man.joints[man.bone[n]])
	for i in 4:
		if Geometry3D.get_closest_point_to_segment(eye, spine[i], spine[i + 1]).distance_to(eye) < ROUND_HIM:
			return true
	return false


# --- at a station ------------------------------------------------------------------------------------------

## From the world to aircraft space, as they're drawn this frame.
func _home() -> Transform3D:
	return g.bomber.get_global_transform_interpolated().affine_inverse()


## A mount or control as it's drawn this frame, in aircraft space.
func _drawn(n: Node3D) -> Transform3D:
	return _home() * n.get_global_transform_interpolated()


static func _turn(pitch: float, yaw := 0.0, roll := 0.0) -> Quaternion:
	return Quaternion.from_euler(Vector3(pitch, yaw, roll))


func station_pose(a: Dictionary, st: int, dt := 0.0) -> Pose:
	match st:
		0: return _pilot(a)
		1: return _bombardier(a)
		2: return _top(a)
		3: return _ball()
		4, 5: return _waist(st)
		6: return _tail(a)
		g.NAV: return _in_dome(a, dt) if a.aloft else _navigator(a)
		g.RADIO: return _operator(a)
		g.HATCH: return _hatch()
	return _afoot(a, dt)


## Small movements of a man with nothing much to do. Seconds apart, and different for each.
func _idle(a: Dictionary, size: float, every := 5.0) -> float:
	var t: float = _t / every + a.phase
	return size * (sin(t * TAU) * 0.6 + sin(t * 2.31 * TAU + 1.3) * 0.4) * smoothstep(-0.2, 0.5, sin(t * 0.37 * TAU))


func _breath(a: Dictionary) -> float:
	return 0.003 * sin(_t * 1.7 + a.phase)


func _pilot(a: Dictionary) -> Pose:
	var p := Pose.new()
	var x := -0.39
	# The roof is low over him: he sits down into the seat with his back rounded.
	var c: Dictionary = g.bomber.parts.controls.Wheel_L
	var move: Transform3D = c.parent * c.node.transform * c.rest.affine_inverse()
	var hub: Vector3 = c.rest.origin
	var reach: float = (move * hub).z - hub.z                  # he goes some of the way with the column
	p.hips = Vector3(x, 0.450, -7.35)
	p.seat = _turn(0.28)
	p.chest = _turn(-0.30 + 1.9 * reach)
	p.look = _turn(-0.10 + _idle(a, 0.16, 7.0), _idle(a, 0.5, 9.0))
	p.eye = Figure.turning(Vector3(x + 0.02, 0.945 + _breath(a), -7.30 + 0.8 * reach), p.look)
	# His hands go with the wheel: at a quarter to three when it's level.
	var up := AXLE.cross(Vector3.RIGHT)
	for s in 2:
		var deg := deg_to_rad(165.0 if s == 0 else 15.0)
		var out := Vector3.RIGHT * cos(deg) + up * sin(deg)
		var thumb := (up * cos(deg) - Vector3.RIGHT * sin(deg)) * (-1.0 if s == 0 else 1.0)
		p.hand[s] = move * (hub + out * RIM)
		p.palm[s] = Figure.hold(s, move.basis * thumb, move.basis * (-out * 0.6 - AXLE * 0.8))
		p.curl[s] = 0.85
		p.elbow[s] = Vector3(x + (0.30 if s else -0.22), 0.05, -7.15)
		p.foot[s] = Vector3(x + (0.105 if s else -0.105), -0.045, -7.985)
		p.sole[s] = _turn(0.55, 0.06 * (-1 if s else 1))
		p.knee[s] = Vector3(x + (0.17 if s else -0.17), 1.2, -7.7)
	return p


func _bombardier(a: Dictionary) -> Pose:
	var p := Pose.new()
	var chin: Dictionary = g.bomber.parts.turrets.chin
	var aim := Vector2(chin.pitch, wrapf(chin.yaw, -PI, PI))
	p.hips = Vector3(0.02, -0.495, -10.19)
	p.seat = _turn(-0.20)
	p.chest = _turn(-0.33, 0.12 + clampf(aim.y, -0.5, 0.5) * 0.15, -0.10)        # leaning to the control
	p.look = _turn(clampf(aim.x, -0.9, 0.3), clampf(aim.y, -0.9, 0.9))
	p.eye = Figure.turning(Vector3(0.05, 0.10 + _breath(a), -10.40), p.look)
	# The turret's control stands on his right. His other hand steadies him on his knee.
	p.hand[1] = Vector3(0.46, -0.50, -10.21)               # the near one of its two grips
	p.palm[1] = Figure.hold(1, Vector3.UP, Vector3(-0.5, 0, -0.85))
	p.curl[1] = 0.9
	p.elbow[1] = Vector3(0.55, -0.35, -9.7)
	p.hand[0] = Vector3(-0.175, -0.400, -10.45)
	p.palm[0] = Figure.hold(0, Vector3(0.95, 0, -0.3), Vector3(0.1, -1, -0.1))
	p.curl[0] = 0.25
	p.elbow[0] = Vector3(-0.7, -0.4, -10.1)
	for s in 2:
		var q := 1.0 if s else -1.0
		p.foot[s] = Vector3(q * 0.25, g.floor_at(-10.6), -10.60)
		p.sole[s] = _turn(0, -0.25 * q)
		p.knee[s] = Vector3(q * 0.5, 0.2, -11.2)
	return p


## Standing in the turret, turning with it.
func _top(a: Dictionary) -> Pose:
	var tr: Dictionary = g.bomber.parts.turrets.top
	var at := _drawn(tr.node)
	var pitch: float = tr.pitch
	var low: float = g.floor_at(-6.0) - at.origin.y
	var p := Pose.new()
	p.eye = Vector3(0, -0.075 + _breath(a), 0.06 + 0.05 * pitch)
	p.look = _turn(pitch * 0.85)
	p.chest = _turn(-0.08 + 0.10 * pitch)
	p.seat = _turn(-0.10)
	p.hips = Vector3(0, -0.765, 0.07)
	for s in 2:
		var q := 1.0 if s else -1.0
		p.hand[s] = Vector3(q * 0.100, -0.240, -0.202)
		p.palm[s] = Figure.hold(s, Vector3(0, 0.94, 0.34), Vector3(-q * 0.55, 0.2, -0.8))
		p.curl[s] = 0.9
		p.elbow[s] = Vector3(q * 0.55, -0.75, 0.25)
		p.foot[s] = Vector3(q * 0.135, low, 0.03)
		p.sole[s] = _turn(0, -0.35 * q)
		p.knee[s] = Vector3(q * 0.35, -1.0, -1.0)
	return p.moved(at)


## Curled up in the ball with his back to its hatch, looking out between his feet.
func _ball() -> Pose:
	var tr: Dictionary = g.bomber.parts.turrets.ball
	var p := Pose.new()
	p.hips = Vector3(0, -0.315, 0.16)
	p.seat = _turn(0.75)
	p.chest = _turn(0.15)
	p.eye = Vector3(0, 0.155, 0.10)
	p.look = _turn(-0.05)
	for s in 2:
		var q := 1.0 if s else -1.0
		p.hand[s] = Vector3(q * 0.11, 0.17, -0.22)
		p.palm[s] = Figure.hold(s, Vector3(-q * 0.3, 1, 0), Vector3(-q * 0.4, 0, -0.9))
		p.curl[s] = 0.85
		p.elbow[s] = Vector3(q * 0.5, -0.1, 0.0)
		p.foot[s] = Vector3(q * 0.22, -0.27, -0.43)
		p.sole[s] = _turn(1.15, -0.1 * q)
		p.knee[s] = Vector3(q * 0.45, 0.6, -0.1)
	return p.moved(_drawn(tr.pivot))


## Hands on a flexible gun's spade grips.
func _on_grips(p: Pose, at: Transform3D) -> void:
	for s in 2:
		var q := 1.0 if s else -1.0
		p.hand[s] = at * Vector3(q * SPADES.x, SPADES.y, SPADES.z)
		p.palm[s] = Figure.hold(s, at.basis.y, at.basis * Vector3(-q * 0.35, 0, -0.95))
		p.curl[s] = 0.95
		p.elbow[s] = at * Vector3(q * 0.40, -0.60, SPADES.z + 0.35)


## Behind his gun, feet apart, crouching as far as it makes him. The two stand back to back, so each
## has his weight on the foot that's clear of the other.
func _waist(st: int) -> Pose:
	var tr: Dictionary = g.bomber.parts.turrets["waistL" if st == 4 else "waistR"]
	var at := _drawn(tr.pivot)
	var facing := atan2(at.basis.z.x, at.basis.z.z)
	# Close up to it, as your own view is: there's another man at his back.
	var eye := at * Vector3(0, 0.20, 0.62)
	eye.y = clampf(eye.y, g.floor_at(eye.z) + 0.72, g.ceiling_at(eye.z) - 0.13)
	var p := behind(eye, facing, g.floor_at(eye.z), 0.10)
	p.look = at.basis.get_rotation_quaternion()
	# Each keeps to his own side of a narrow cabin, his hips in under him and his feet on the boards.
	var side := -1.0 if st == 4 else 1.0
	p.hips.x = side * maxf(side * p.hips.x, 0.18)
	for s in 2:
		p.foot[s].x = side * clampf(side * p.foot[s].x, 0.02, 0.44)
	_sit_under(p)
	_on_grips(p, at)
	for s in 2:                                     # elbows in, clear of the wall
		p.elbow[s].x = side * minf(side * p.elbow[s].x, 0.05)
		p.elbow[s].y = minf(p.elbow[s].y, -0.5)
	return p


## Lowers his hips until his back is about straight, however near under his head they are.
func _sit_under(p: Pose) -> void:
	var neck := p.eye * 2.0 - Figure.turning(p.eye, p.look)       # where his eye would be if he looked ahead
	var out := Vector2(neck.x - p.hips.x, neck.z - p.hips.z).length()
	p.hips.y = minf(p.hips.y, neck.y - sqrt(maxf(0.09, 0.69 * 0.69 - out * out)))
	p.hips.y = maxf(p.hips.y, minf(p.foot[0].y, p.foot[1].y) + 0.38)


func _hatch() -> Pose:
	var tr: Dictionary = g.bomber.parts.turrets.radio
	var at := _drawn(tr.pivot)
	var facing := atan2(at.basis.z.x, at.basis.z.z)
	var eye := at * Vector3(0, 0.20, 0.80)
	eye.y = minf(eye.y, g.floor_at(eye.z) + 1.66)
	var p := behind(eye, facing, g.floor_at(eye.z), 0.0)
	p.look = at.basis.get_rotation_quaternion()
	_on_grips(p, at)
	return p


## Standing, stooping or crouching to get his eye somewhere. aside: metres his hips are to his left of it.
func behind(eye: Vector3, facing: float, low: float, aside: float) -> Pose:
	var p := stance(eye.y - low)
	p.hips.x -= aside
	for s in 2:
		p.foot[s].x -= aside
		p.knee[s].x -= aside
	var at := Transform3D(Basis(Vector3.UP, facing), Vector3(eye.x, low, eye.z))
	p.moved(at)
	p.eye = eye
	return p


## On the saddle with his knees on their pads, hunched over the guns under the low roof.
func _tail(a: Dictionary) -> Pose:
	var tr: Dictionary = g.bomber.parts.turrets.tail
	var at := _drawn(tr.pivot)
	var low: float = g.floor_at(9.6)
	var p := Pose.new()
	p.hips = Vector3(0, low + 0.365, 9.87)
	p.seat = _turn(-0.35, PI)
	p.chest = _turn(-0.75, PI)
	p.eye = Vector3(0, minf(low + 0.57, g.ceiling_at(9.6) - 0.12) + _breath(a), 10.36)
	p.look = at.basis.get_rotation_quaternion()
	for s in 2:
		var q := 1.0 if s else -1.0
		p.hand[s] = at * Vector3(q * 0.145, 0.0, 0.66)
		p.hand[s].y = clampf(p.hand[s].y, low + 0.07, low + 0.42)          # the guns' breeches go through the floor
		p.palm[s] = Figure.hold(s, at.basis.y, at.basis * Vector3(-q * 0.3, 0, -0.95))
		p.curl[s] = 0.85
		p.elbow[s] = Vector3(-q * 0.60, low + 0.25, 9.95)
		# kneeling: his shins lie back along the floor
		p.foot[s] = Vector3(-q * 0.19, low + 0.17, 9.70)
		p.sole[s] = _turn(-1.35, PI)
		p.knee[s] = Vector3(-q * 0.32, low - 1.0, 10.9)
	return p


## His chair isn't modelled, and the table is low. He kneels to it on one knee.
func _navigator(a: Dictionary) -> Pose:
	var low: float = g.floor_at(-9.4)
	var p := Pose.new()
	var busy := _idle(a, 1.0, 11.0)
	p.hips = Vector3(-0.46, low + 0.50, -9.53)
	p.seat = _turn(-0.10, PI + 0.10)
	p.chest = _turn(-0.42, PI + 0.06)
	p.look = _turn(-0.75 + 0.1 * busy, PI + 0.05 + 0.25 * busy)
	p.eye = Vector3(-0.60, low + 1.04 + _breath(a), -9.25)
	# A pencil in his right hand, and his left flat on the chart.
	p.hand[1] = Vector3(-0.72 + 0.05 * sin(_t * 1.3 + a.phase), -0.345, -8.97 + 0.04 * sin(_t * 0.9))
	p.palm[1] = Figure.hold(1, Vector3(0.75, 0.45, 0.2), Vector3(0.15, -0.9, -0.1))
	p.curl[1] = 0.65
	p.paper = CHART
	p.elbow[1] = Vector3(-1.2, -0.35, -9.5)
	p.hand[0] = Vector3(-0.52, -0.375, -9.00)
	p.palm[0] = Figure.hold(0, Vector3(-1, 0, 0.1), Vector3(0, -1, 0))
	p.curl[0] = 0.12
	p.elbow[0] = Vector3(-0.1, -0.5, -9.4)
	# Left knee down, right foot flat in front of him, and all of him clear of the aisle.
	p.foot[0] = Vector3(-0.34, low + 0.11, -9.93)
	p.sole[0] = _turn(-1.15, PI)
	p.toes[0] = 1.0
	p.knee[0] = Vector3(-0.34, low - 1.0, -8.9)
	p.foot[1] = Vector3(-0.60, low, -9.27)
	p.sole[1] = _turn(0, PI - 0.1)
	p.knee[1] = Vector3(-0.66, 0.3, -8.6)
	return p


## Up with his head in the astrodome, turning on the spot to face his star. It's a high dome for a man of five
## feet eight, so he's on his toes.
func _in_dome(a: Dictionary, dt: float) -> Pose:
	a.yaw = lerp_angle(a.yaw, a.tyaw, 1.0 - exp(-dt * 6.0))
	var at: Vector3 = g.Sextant.AT
	var low: float = g.floor_at(at.z)
	var p := stance(at.y - low)
	var up := BALL * sin(TIPTOE)
	p.hips = Vector3(0, 0.945 + up, 0.05)
	p.chest = _turn(0.02)
	p.look = _turn(0.0 if a.aloft == 2 else 0.35 + _idle(a, 0.15, 6.0), 0.0 if a.aloft == 2 else _idle(a, 0.35, 9.0))
	p.eye.y += _breath(a)
	p.sextant = a.aloft == 2
	for s in 2:
		var q := 1.0 if s else -1.0
		p.foot[s] = Vector3(q * 0.11, up, 0.06 - BALL * (1.0 - cos(TIPTOE)))
		p.sole[s] = _turn(-TIPTOE, -0.15 * q)
		p.toes[s] = TIPTOE * 0.8
		if a.aloft == 2:
			p.hand[s] = p.eye + Vector3(q * 0.060, -0.030, -0.088)
			p.palm[s] = Figure.hold(s, Vector3(0, 0.96, -0.28), Vector3(-q, 0, -0.1))
			p.curl[s] = 0.55
			p.elbow[s] = Vector3(q * 0.34, 0.95, -0.10)
	return p.moved(Transform3D(Basis(Vector3.UP, a.yaw), Vector3(at.x, low, at.z)))


func _operator(a: Dictionary) -> Pose:
	var p := Pose.new()
	var low: float = g.floor_at(-2.8)
	var desk := low + 0.74
	p.hips = Vector3(-0.60, low + 0.57, -2.80)
	p.seat = _turn(-0.05)
	p.chest = _turn(-0.22)
	p.look = _turn(-0.55 + _idle(a, 0.35, 6.0), _idle(a, 0.3, 8.0))
	p.eye = Figure.turning(Vector3(-0.59, low + 1.20 + _breath(a), -2.98), p.look)
	# Two fingers of his right hand on the key's knob, and his left hand on his log.
	p.hand[1] = Vector3(-0.401, desk + 0.0775, -3.306)
	p.palm[1] = Figure.hold(1, Vector3(-0.95, 0, 0.1), Vector3(0, -1, -0.25))
	p.curl[1] = 0.55
	p.elbow[1] = Vector3(0.0, 0.0, -2.7)
	p.hand[0] = Vector3(-0.70, desk + 0.030, -3.36)
	p.palm[0] = Figure.hold(0, Vector3(0.98, 0, -0.2), Vector3(0, -1, 0))
	p.curl[0] = 0.15
	p.elbow[0] = Vector3(-1.1, 0.0, -2.7)
	for s in 2:
		var q := 1.0 if s else -1.0
		p.foot[s] = Vector3(-0.60 + q * 0.16, low, -3.20 + 0.10 * s)
		p.sole[s] = _turn(0, -0.15 * q)
		p.knee[s] = Vector3(-0.60 + q * 0.25, 0.6, -3.9)
	return p


# --- on foot --------------------------------------------------------------------------------------------------

## How a man holds himself with his eye `high` above the floor and nothing in his hands, facing -z with the
## eye over the origin: upright at 1.6, stooping below that, squatting at about 0.7.
static func stance(high: float) -> Pose:
	var p := Pose.new()
	var k := clampf((1.62 - high) / 0.95, 0.0, 1.0)            # 0 upright, 1 right down
	var lean := lerpf(0.06, 0.95, pow(k, 0.8))
	p.eye = Vector3(0, high, 0)
	p.hips = Vector3(0, lerpf(0.935, 0.36, k), lerpf(0.10, 0.42, smoothstep(0.0, 0.75, k)))
	p.seat = _turn(-lean * 0.55)
	p.chest = _turn(-lean)
	p.look = Quaternion.IDENTITY
	for s in 2:
		var q := 1.0 if s else -1.0
		p.foot[s] = Vector3(q * lerpf(0.115, 0.19, k), 0, lerpf(0.10, 0.20, k) - 0.10 * q * (1.0 - 0.5 * k))
		p.sole[s] = _turn(0, -0.22 * q)
		p.knee[s] = Vector3(q * lerpf(0.14, 0.45, k), 0.5, -1.2)
		# His arms hang from his shoulders, until he's so low that his hands come to his knees.
		p.hand[s] = Vector3(q * lerpf(0.26, 0.21, k), maxf(high - 0.86, 0.34), lerpf(0.02, -0.10, k))
		p.palm[s] = Figure.hold(s, Vector3(0, 0.15, -1), Vector3(-q, 0, 0))
		p.elbow[s] = Vector3(q * lerpf(0.55, 0.30, k), 0.9, 0.8)
	return p


## On hands and knees, his eye `high` above the floor.
static func _crawl(high: float, stride: float, going: float) -> Pose:
	var p := Pose.new()
	p.eye = Vector3(0, high, 0)
	p.look = _turn(0.05)
	p.hips = Vector3(0, minf(0.50, high + 0.02), 0.72)
	p.seat = _turn(-1.25)
	p.chest = _turn(-1.40)
	for s in 2:
		var q := 1.0 if s else -1.0
		var step := sin(stride + (0.0 if s else PI))
		var up := maxf(0.0, cos(stride + (0.0 if s else PI))) * going
		p.hand[s] = Vector3(q * 0.19, 0.035 + 0.06 * up, 0.02 - 0.15 * step * going)
		p.palm[s] = Figure.hold(s, Vector3(-q, 0, -0.15), Vector3(0, -1, 0))
		p.curl[s] = 0.10
		p.elbow[s] = Vector3(q * 0.5, 0.25, 0.6)
		# the other knee goes with this hand
		p.foot[s] = Vector3(q * 0.13, 0.13, 1.16 + 0.13 * step * going)
		p.sole[s] = _turn(-1.35)
		p.toes[s] = 0.7
		p.knee[s] = Vector3(q * 0.16, -1.0, 0.45)
	return p


func _afoot(a: Dictionary, dt: float) -> Pose:
	if a.at == Vector3.INF or a.at.distance_to(a.tpos) > 2.0:
		a.at = a.tpos
		a.yaw = a.tyaw
		a.high = a.height
	var was: Vector3 = a.at
	var k := 1.0 - exp(-dt * 12.0)
	a.at = was.lerp(a.tpos, k)
	a.yaw = lerp_angle(a.yaw, a.tyaw, k)
	a.high = lerpf(a.high, a.height, k)
	var went: Vector3 = (a.at - was).rotated(Vector3.UP, -a.yaw)
	var flat := Vector2(went.x, went.z).length()
	if dt > 0.0:
		a.pace = lerpf(a.pace, flat / dt, 1.0 - exp(-dt * 8.0))
	# A step is as long as the way he's going lets it be. Backwards, the same steps run the other way.
	var down := clampf((1.5 - a.high) / 0.9, 0.0, 1.0)
	var step := lerpf(1.35, 0.80, down) * clampf(0.45 + a.pace / 2.4, 0.5, 1.0)
	a.stride = fposmod(a.stride + flat / step * TAU * (-1.0 if went.z > 0.001 else 1.0), TAU)
	var going: float = smoothstep(0.05, 0.7, a.pace)
	var p := _walking(a, going, step)
	var crawl := 1.0 - smoothstep(0.62, 0.92, a.high)
	if crawl > 0.0:
		p = p.towards(_crawl(a.high, a.stride, going), crawl) if crawl < 1.0 else _crawl(a.high, a.stride, going)
	p.moved(Transform3D(Basis(Vector3.UP, a.yaw), a.at))
	# The floor isn't level: his feet, knees and hands find it where they come down.
	for s in 2:
		p.foot[s].y += g.floor_at(p.foot[s].z) - a.at.y
		if crawl > 0.5:
			p.hand[s].y += g.floor_at(p.hand[s].z) - a.at.y
	# Going up or down a step, he sinks until the lower foot reaches.
	for s in 2:
		var ankle: Vector3 = p.foot[s] + p.sole[s] * Vector3(0, 0.094, 0)
		var out := Vector2(ankle.x - p.hips.x, ankle.z - p.hips.z).length()
		p.hips.y = minf(p.hips.y, ankle.y + sqrt(maxf(0.04, 0.85 * 0.85 - out * out)))         # his leg is 0.867
	return p


func _walking(a: Dictionary, going: float, step: float) -> Pose:
	var p := stance(a.high + _breath(a))
	p.chest = p.chest * _turn(0, 0.10 * sin(a.stride) * going)
	p.hips += Vector3(0.018 * cos(a.stride), -0.012 + 0.014 * cos(a.stride * 2.0), 0) * going
	p.look = _turn(-0.05, _idle(a, 0.35, 8.0) * (1.0 - going))
	p.eye = Figure.turning(p.eye, p.look)
	var here := Transform3D(Basis(Vector3.UP, a.yaw), a.at)
	for s in 2:
		var q := 1.0 if s else -1.0
		var t := fposmod(a.stride / TAU + (0.5 if s else 0.0), 1.0)
		# The foot is down for the first 0.6 of its turn, and stays where it was put while he goes over it. Then
		# it swings forward to where the next step comes down.
		var ahead := here * Vector3(q * 0.09, 0, p.hips.z - REACH * step)
		var under: Vector3
		var at: Vector3
		var tip: float
		var lift := 0.0
		if t < 0.6:
			under = here * Vector3(q * 0.09, 0, p.hips.z + (t - REACH) * step)
			if not a.down[s]:
				a.plant[s] = under
				a.down[s] = true
			at = a.plant[s]
			tip = 0.22 * (1.0 - smoothstep(0.0, 0.08, t)) - 0.85 * smoothstep(0.34, 0.6, t)     # heel first, and off the toes
		else:
			var u := (t - 0.6) / 0.4
			under = here * Vector3(q * 0.09, 0, p.hips.z + lerpf(0.6 - REACH, -REACH, smoothstep(0.0, 1.0, u)) * step)
			a.down[s] = false
			at = (a.plant[s] as Vector3).lerp(ahead, smoothstep(0.0, 1.0, u))
			tip = lerpf(-0.85, 0.22, smoothstep(0.0, 0.8, u))
			lift = 0.045 * sin(u * PI)
		if (at - under).length() > 0.45 * step:                     # he turned round, or was moved
			a.plant[s] = under
			at = under
		at = here.affine_inverse() * at
		if tip < 0.0:                                               # he comes up on the ball of his foot, which stays put
			lift += BALL * sin(-tip)
			at.z -= BALL * (1.0 - cos(tip))
		p.foot[s] = p.foot[s].lerp(Vector3(at.x, lift, at.z), going)
		p.sole[s] = p.sole[s].slerp(_turn(tip, -0.08 * q), going)
		p.toes[s] = maxf(0.0, -tip) * 0.8 * going
		p.knee[s] = p.knee[s].lerp(Vector3(q * 0.10, 0.5, -1.2), going)
		var swing := sin(a.stride + (PI if s else 0.0)) * going
		p.hand[s] += Vector3(0, 0.04 * absf(swing), 0.17 * swing - 0.05 * going)
	return p
