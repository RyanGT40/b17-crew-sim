extends Node3D
## The ditched crew: a yellow dinghy with three men in it, the dye they've put in the water (the
## sea shader paints that) and their red flares.
const Geo = preload("res://scripts/geo.gd")
const Lamps = preload("res://scripts/lamps.gd")
## The wartime M11 parachute flare burned for 30 seconds, falling six feet a second (docs/storm.md).
const BURN := 30.0
const FALL := 1.83

var g   # main.gd
var at := Vector2.INF       # metres east and south of the departure point
var _raft := Node3D.new()
var _arms := []
var _star: MultiMeshInstance3D
var lit := INF              # seconds since the last flare went up
var _puff := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_raft)
	var yellow := Geo.mat(Color("e8a21c"), 0.0, 0.6)
	var tube := Geo.torus(_raft, 0.95, 0.24, yellow, Vector3(0, 0.2, 0), Vector3.ZERO)
	tube.scale = Vector3(0.85, 1, 1.75)
	Geo.box(_raft, Vector3(1.3, 0.06, 2.7), Geo.mat(Color("4a3d20"), 0.0, 0.9), Vector3(0, 0.08, 0))
	var jacket := Geo.mat(Color("4b3a28"), 0.0, 0.9)
	var vest := Geo.mat(Color("f0c02a"), 0.0, 0.8)
	var skin := Geo.mat(Color("c9a27e"), 0.0, 0.7)
	for i in 3:
		var man := Node3D.new()
		man.position = Vector3([-0.12, 0.14, -0.05][i], 0.12, [-0.85, 0.0, 0.85][i])
		_raft.add_child(man)
		Geo.cyl(man, 0.19, 0.22, 0.62, jacket, Vector3(0, 0.33, 0), Vector3.ZERO, 10)
		Geo.box(man, Vector3(0.36, 0.34, 0.30), vest, Vector3(0, 0.42, 0))
		Geo.sphere(man, 0.12, skin, Vector3(0, 0.78, 0), 12)
		var arm := Node3D.new()
		arm.position = Vector3(0.2, 0.58, 0)
		man.add_child(arm)
		Geo.box(arm, Vector3(0.09, 0.62, 0.09), jacket, Vector3(0, 0.31, 0))
		_arms.append(arm)
	_star = Lamps.make([[Vector3.ZERO, 5.0, Color(2.6, 0.07, 0.04), false, 1.7]])
	add_child(_star)
	hide()


func begin(flight: Dictionary) -> void:
	at = flight.get("dinghy", Vector2.INF)
	visible = at.is_finite()
	lit = INF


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
	_raft.position.y = 0.16 * sin(t * 1.1)
	_raft.rotation = Vector3(0.07 * sin(t * 1.3), 0.5 + 0.2 * sin(t * 0.21), 0.09 * sin(t * 0.9 + 1.0))
	for i in _arms.size():
		_arms[i].rotation = Vector3(0, 0, 0.5 * sin(t * (4.0 + i) + i * 2.0))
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
