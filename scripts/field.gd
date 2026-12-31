extends Node3D
## Sable airfield: one hard runway the size of a wartime heavy bomber station's, a taxiway,
## an apron and the buildings round it. The sea shader paints the ground from the same numbers
## (airfield.gdshaderinc), and surface() tells the wheels what they are rolling on.
const Geo = preload("res://scripts/geo.gd")
const Bomber = preload("res://scripts/bomber.gd")

const CENTRE := Vector2(4800, 1200)      # metres east and south of the departure point
const HEADING := 310.0                   # the way flights take off
const LENGTH := 1829.0
const WIDTH := 46.0
const TAXI := 170.0                      # taxiway centreline, to the right of the runway
const TAXI_WIDTH := 23.0
const APRON := Rect2(-230, 170, 460, 150) # along, across
const MOWN := Vector2(1120, 400)         # half the length and width of the cleared ground
const WALL := 4
## [along, across, half length, half width] of everything solid enough to hit.
const BUILDINGS := [[-120, 372, 37, 18], [40, 372, 37, 18], [150, 352, 6, 6], [230, 380, 14, 5], [230, 400, 14, 5],
	[270, 380, 14, 5], [270, 400, 14, 5]]

var _islands: Image
var _detail: Image
var _sock: Node3D


static func ahead() -> Vector2:
	var a := deg_to_rad(HEADING)
	return Vector2(sin(a), -cos(a))


## Absolute east/south to metres along the runway from its middle, and to the right of it.
static func local(at: Vector2) -> Vector2:
	var d := at - CENTRE
	var f := ahead()
	return Vector2(d.dot(f), d.dot(Vector2(-f.y, f.x)))


static func world(p: Vector2) -> Vector2:
	var f := ahead()
	return CENTRE + f * p.x + Vector2(-f.y, f.x) * p.y


static func paved(p: Vector2) -> bool:
	if absf(p.x) <= LENGTH / 2 and absf(p.y) <= WIDTH / 2:
		return true
	if absf(p.x) <= LENGTH / 2 and absf(p.y - TAXI) <= TAXI_WIDTH / 2:
		return true
	if absf(absf(p.x) - LENGTH / 2 + TAXI_WIDTH / 2) <= TAXI_WIDTH / 2 and p.y >= 0 and p.y <= TAXI:
		return true
	# The corners are widened for the turn.
	if absf(absf(p.x) - LENGTH / 2 + 30) <= 30 and (absf(p.y - 161) <= 20.5 or absf(p.y - 38) <= 20):
		return true
	return APRON.has_point(p)


func surface(at: Vector2) -> int:
	var p := local(at)
	for b in BUILDINGS:
		if absf(p.x - b[0]) < b[2] and absf(p.y - b[1]) < b[3]:
			return WALL
	if paved(p):
		return Bomber.RUNWAY
	if absf(p.x) < MOWN.x and absf(p.y) < MOWN.y:
		return Bomber.GRASS
	return Bomber.ROUGH if height(at) >= 0.71 else Bomber.WATER


## The coast the sea shader draws, read back from the same two textures.
func height(at: Vector2) -> float:
	if _islands == null:
		return 0.0
	return _read(_islands, at / 24000.0) + (_read(_detail, at / 2400.0) - 0.5) * 0.10


static func _read(im: Image, uv: Vector2) -> float:
	var n := im.get_width()
	var p := uv * n - Vector2(0.5, 0.5)
	var i := Vector2i(p.floor())
	var f := p - p.floor()
	var top := lerpf(im.get_pixel(posmod(i.x, n), posmod(i.y, n)).r, im.get_pixel(posmod(i.x + 1, n), posmod(i.y, n)).r, f.x)
	var low := lerpf(im.get_pixel(posmod(i.x, n), posmod(i.y + 1, n)).r, im.get_pixel(posmod(i.x + 1, n), posmod(i.y + 1, n)).r, f.x)
	return lerpf(top, low, f.y)


## Everything here is placed relative to the runway: -z along it, +x to its right.
func setup(ocean: ShaderMaterial) -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	rotation.y = -deg_to_rad(HEADING)
	_buildings()
	_markers()
	for key in ["islands", "detail"]:
		var tex: NoiseTexture2D = ocean.get_shader_parameter(key)
		if tex.get_image() == null:
			await tex.changed
		var im := tex.get_image()
		if im.is_compressed():
			im.decompress()
		if key == "islands":
			_islands = im
		else:
			_detail = im
	_trees()


func shift(origin: Vector2) -> void:
	position = Vector3(CENTRE.x - origin.x, 0, CENTRE.y - origin.y)


func show_wind(wind: Vector2) -> void:
	var v := wind.length()
	if v > 0.5:
		_sock.global_rotation = Vector3(-lerpf(1.2, 0.0, minf(v / 9.0, 1.0)), atan2(-wind.x, -wind.y), 0)
	else:
		_sock.rotation = Vector3(-1.35, 0, 0)


func _at(along: float, across: float, y := 0.0) -> Vector3:
	return Vector3(across, y, -along)


func _buildings() -> void:
	var brick := Geo.mat(Color("8d8475"), 0.0, 0.95)
	var steel := Geo.mat(Color("5d6355"), 0.1, 0.8)
	var roof := Geo.mat(Color("474c42"), 0.1, 0.85)
	var dark := Geo.mat(Color("23272a"), 0.2, 0.35)
	var white := Geo.mat(Color("d9d7cd"), 0.0, 0.9)
	for i in 2:   # hangars, doors towards the apron
		var at := _at(BUILDINGS[i][0], BUILDINGS[i][1])
		Geo.box(self, Vector3(36, 9, 74), steel, at + Vector3(0, 4.5, 0))
		for side in [-1.0, 1.0]:
			Geo.box(self, Vector3(19.2, 0.4, 75), roof, at + Vector3(side * 9.1, 10.9, 0), Vector3(0, 0, -side * 0.21))
		Geo.box(self, Vector3(0.3, 7.6, 46), dark, at + Vector3(-18.1, 3.8, 0))
	var tower := _at(BUILDINGS[2][0], BUILDINGS[2][1])
	Geo.box(self, Vector3(11, 7, 10), white, tower + Vector3(0, 3.5, 0))
	Geo.box(self, Vector3(13, 0.3, 12), brick, tower + Vector3(0, 3.6, 0))   # balcony
	Geo.box(self, Vector3(5, 2.4, 6), dark, tower + Vector3(0, 8.2, 0))
	Geo.box(self, Vector3(5.6, 0.3, 6.6), white, tower + Vector3(0, 9.5, 0))
	for y in [1.9, 5.3]:
		for z in [-3.0, 0.0, 3.0]:
			Geo.box(self, Vector3(0.1, 1.3, 1.6), dark, tower + Vector3(-5.52, y, z))
	for i in range(3, BUILDINGS.size()):   # Nissen huts
		var hut := Geo.cyl(self, 4.6, 4.6, 27, steel, _at(BUILDINGS[i][0], BUILDINGS[i][1]), Vector3(PI / 2, 0, 0), 20)
		hut.name = "Hut%d" % i
		for end in [-13.55, 13.55]:
			Geo.box(self, Vector3(1.2, 2.1, 0.1), dark, hut.position + Vector3(0, 1.05, end))
	var truck := Geo.mat(Color("4d5236"), 0.1, 0.7)
	for t in [[-60, 306], [-20, 312], [110, 330], [-LENGTH / 2 - 20, 45]]:
		var p := _at(t[0], t[1])
		Geo.box(self, Vector3(2.3, 1.7, 5.2), truck, p + Vector3(0, 1.6, 0.8))
		Geo.box(self, Vector3(2.1, 1.5, 1.6), truck, p + Vector3(0, 1.3, -2.8))
		for w in [Vector3(-1, 0.45, -2.4), Vector3(1, 0.45, -2.4), Vector3(-1, 0.45, 2.2), Vector3(1, 0.45, 2.2)]:
			Geo.cyl(self, 0.45, 0.45, 0.3, dark, p + w, Vector3(0, 0, PI / 2), 10)
	var mast := _at(-LENGTH / 2 + 260, -70)
	Geo.cyl(self, 0.07, 0.1, 8, white, mast + Vector3(0, 4, 0))
	_sock = Node3D.new()
	add_child(_sock)
	_sock.position = mast + Vector3(0, 7.8, 0)
	Geo.cyl(_sock, 0.28, 0.55, 4.0, Geo.mat(Color("d8652c"), 0.0, 0.9), Vector3(0, 0, -2.1), Vector3(-PI / 2, 0, 0), 12)
	for n in find_children("*", "MeshInstance3D", true, false):
		n.visibility_range_end = 9000.0


func _scatter(mesh: Mesh, places: Array, far: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = places.size()
	for i in places.size():
		mm.set_instance_transform(i, places[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.visibility_range_end = far
	add_child(mi)


## White boards down both edges. They give the pilot height and speed in the last few feet.
func _markers() -> void:
	var board := BoxMesh.new()
	board.size = Vector3(1.6, 0.5, 0.5)
	board.material = Geo.mat(Color("eceadf"), 0.0, 0.8)
	var at := []
	for i in 37:
		for side in [-1.0, 1.0]:
			at.append(Transform3D(Basis(), _at(-LENGTH / 2 + i * LENGTH / 36, side * (WIDTH / 2 + 3), 0.25)))
	_scatter(board, at, 5000.0)


func _trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	var crowns := []
	var trunks := []
	for wood in 70:
		var c := Vector2(rng.randf_range(-2300, 2300), rng.randf_range(-1500, 1500))
		for i in rng.randi_range(8, 26):
			var p := c + Vector2(rng.randfn(0, 45), rng.randfn(0, 45))
			# Nothing tall under the approaches or on the mown ground.
			if absf(p.y) < 230 or (absf(p.x) < MOWN.x + 30 and absf(p.y) < MOWN.y + 30) or height(world(p)) < 0.735:
				continue
			var tall := rng.randf_range(7, 13)
			var turn := Basis(Vector3.UP, rng.randf() * TAU)
			crowns.append(Transform3D(turn.scaled(Vector3(tall * 0.42, tall * 0.40, tall * 0.42)), _at(p.x, p.y, tall * 0.62)))
			trunks.append(Transform3D(Basis().scaled(Vector3(1, tall * 0.4, 1)), _at(p.x, p.y, tall * 0.2)))
	var crown := SphereMesh.new()
	crown.radius = 1.0
	crown.height = 2.0
	crown.radial_segments = 9
	crown.rings = 5
	crown.material = Geo.mat(Color("2c4a22"), 0.0, 1.0)
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.16
	trunk.bottom_radius = 0.24
	trunk.height = 1.0
	trunk.radial_segments = 6
	trunk.material = Geo.mat(Color("4a3b2b"), 0.0, 1.0)
	_scatter(crown, crowns, 6000.0)
	_scatter(trunk, trunks, 1500.0)
