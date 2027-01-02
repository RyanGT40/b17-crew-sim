extends Node3D
## The ditched crew: a yellow dinghy with three men in it waving, the dye they've put in the water (the
## sea shader paints that) and their red flares.
const Figure = preload("res://scripts/figure.gd")
const Geo = preload("res://scripts/geo.gd")
const Lamps = preload("res://scripts/lamps.gd")
## The wartime M11 parachute flare burned for 30 seconds, falling six feet a second (docs/storm.md).
const BURN := 30.0
const FALL := 1.83
## Where each man sits and which way he faces: one at each end and one amidships, feet to the middle.
const SEATS := [[Vector3(0.0, 0.12, -1.02), PI], [Vector3(0.0, 0.12, 1.02), 0.0], [Vector3(0.46, 0.12, 0.0), PI / 2]]
const CLEAR := 900.0         # metres past which nobody could see an arm move

var g   # main.gd
var at := Vector2.INF       # metres east and south of the departure point
var _raft := Node3D.new()
var _men := []
var _star: MultiMeshInstance3D
var lit := INF              # seconds since the last flare went up
var _puff := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_raft)
	var yellow := Geo.mat(Color("e8a21c"), 0.0, 0.6)
	var tube := Geo.torus(_raft, 0.95, 0.24, yellow, Vector3(0, 0.2, 0), Vector3.ZERO)
	tube.scale = Vector3(0.85, 1, 1.75)
	var boards := Geo.cyl(_raft, 0.95, 0.95, 0.05, Geo.mat(Color("4a3d20"), 0.0, 0.9), Vector3(0, 0.08, 0), Vector3.ZERO, 24)
	boards.scale = tube.scale
	for seat in SEATS:
		var man := Figure.new("b10" if _men.size() == 1 else "a2")
		man.position = seat[0]
		man.rotation.y = seat[1]
		man.wear(false, false, false)
		_raft.add_child(man)
		man.pose(waving(_men.size(), 0.0))
		_men.append(man)
	_star = Lamps.make([[Vector3.ZERO, 5.0, Color(2.6, 0.07, 0.04), false, 1.7]])
	add_child(_star)
	hide()


func begin(flight: Dictionary) -> void:
	at = flight.get("dinghy", Vector2.INF)
	visible = at.is_finite()
	lit = INF


## Sitting on the floor with his back to the side and his knees up, one arm waving over his head.
static func waving(i: int, t: float) -> Figure.Pose:
	var p := Figure.Pose.new()
	var beat := t * (4.0 + i) + i * 2.0
	var up := i % 2                             # which arm
	p.hips = Vector3(0, 0.12, 0)
	p.seat = Quaternion.from_euler(Vector3(0.25, 0, 0))
	p.chest = Quaternion.from_euler(Vector3(0.02, 0.10 * sin(beat), 0.05 * sin(beat)))
	p.look = Quaternion.from_euler(Vector3(0.35, 0.25 * sin(t * 0.4 + i * 2.1), 0))
	p.eye = Vector3(0, 0.80, 0.02)
	for s in 2:
		var q := 1.0 if s else -1.0
		p.foot[s] = Vector3(q * 0.13, 0.0, -0.58 - 0.05 * s)
		p.sole[s] = Quaternion.from_euler(Vector3(0, -0.15 * q, 0))
		p.knee[s] = Vector3(q * 0.28, 1.0, -0.6)
		if s == up:
			p.hand[s] = Vector3(q * (0.26 + 0.22 * sin(beat)), 1.12 - 0.05 * absf(sin(beat)), -0.10)
			p.palm[s] = Figure.hold(s, Vector3(-q, 0.2, 0), Vector3(0, 0, -1))
			p.elbow[s] = Vector3(q * 0.7, 0.6, -0.1)
			p.curl[s] = 0.1
		else:                                   # the other holds on
			p.hand[s] = Vector3(q * 0.44, 0.30, -0.02)
			p.palm[s] = Figure.hold(s, Vector3(0, 0.1, -1), Vector3(0, -1, 0))
			p.elbow[s] = Vector3(q * 0.7, 0.4, 0.5)
			p.curl[s] = 0.4
	return p


func shift(origin: Vector2) -> void:
	if at.is_finite():
		position = Vector3(at.x - origin.x, 0, at.y - origin.y)
	g.ocean_mat.set_shader_parameter("dye_at", at - origin if at.is_finite() else Vector2(1e7, 1e7))


## ago: how long it has been burning, for someone who joins while it is.
func fire(ago := 0.0) -> void:
	lit = ago
	_puff = 0.0


func burning() -> bool:
	return lit < BURN


## Every frame. A flare goes up for three seconds, then comes down slowly on the wind.
func draw(dt: float) -> void:
	if not visible:
		return
	var t := Time.get_ticks_msec() / 1000.0
	_raft.position.y = 0.07 + 0.05 * sin(t * 1.1)          # its floor stays above the sea
	_raft.rotation = Vector3(0.04 * sin(t * 1.3), 0.5 + 0.2 * sin(t * 0.21), 0.05 * sin(t * 0.9 + 1.0))
	if g.cam.global_position.distance_to(global_position) < CLEAR:
		for i in _men.size():
			_men[i].pose(waving(i, t))
	lit += dt
	_star.visible = burning()
	if not burning():
		return
	var up := minf(lit, 3.0)
	var air: Vector3 = g.weather.steady(at, 80.0, g.bomber._t)
	_star.position = Vector3(0, 100.0 * (1.0 - pow(1.0 - up / 3.0, 2)) - FALL * maxf(0.0, lit - 3.0), 0) + air * maxf(0.0, lit - 3.0)
	_star.multimesh.mesh.material.set_shader_parameter("power", (0.8 + 0.2 * randf()) * minf(1.0, (BURN - lit) / 3.0))
	_puff -= dt
	if _puff <= 0.0:
		_puff = 0.35
		g.fx.puff(global_position + _star.position, air + Vector3.UP, Color(0.85, 0.62, 0.58), 2.0, 2.2, 7.0, false, 0.45)
