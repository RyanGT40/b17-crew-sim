extends Node3D
## Sable airfield: one hard runway the size of a wartime heavy bomber station's, a taxiway, an apron,
## two T2 hangars and the buildings round them, laid out to the Air Ministry's Class A standard
## (docs/sable.md). The sea shader paints the ground from the same numbers (airfield.gdshaderinc),
## and surface() tells the wheels what they are rolling on.
const Geo = preload("res://scripts/geo.gd")
const Bomber = preload("res://scripts/bomber.gd")
const Lamps = preload("res://scripts/lamps.gd")
const Radio = preload("res://scripts/radio.gd")
const PLAIN = preload("res://shaders/field.gdshader")
const CLADDING = preload("res://shaders/cladding.gdshader")

const CENTRE := Vector2(4800, 1200)      # metres east and south of the departure point
const STRAIT := Vector3(0, -5000, 15000) # its middle, and how far out its islands go when there's an ocean round it
const HEADING := 310.0                   # the way flights take off
const LENGTH := 1829.0
const WIDTH := 46.0
const TAXI := 170.0                      # taxiway centreline, to the right of the runway
const TAXI_WIDTH := 23.0
const APRON := Rect2(-230, 170, 460, 150) # along, across
const MOWN := Vector2(1120, 400)         # half the length and width of the cleared ground
const WALL := 4
const RING := LENGTH / 2 + 1900.0        # the outer circle of lights
const AIM := 250.0                       # along the runway from its near end, where approaches are aimed
const PUNDIT := "SB"                     # what its beacon flashes by night
const FLASH := 0.25                      # seconds to a dot
## Class A: the 600 ft landing strip is cleared and levelled for another 300 ft each side, and from
## each end a funnel spreads 15 degrees out each way on a plane rising 1 in 50. Nothing may stand in
## the one or above the other (funnel_limit()).
const STRIP := 91.44                     # half the landing strip, 300 ft
const CLEARED := 182.88                  # half the ground kept clear, 600 ft
const SPLAY := 15.0
const RISE := 50.0
## Two T2 hangars, 113 ft 6 in across their ends and 239 ft 7 in long, 25 ft clear under the doors
## and 29 ft to the eaves, clad in corrugated iron painted black. Six leaves close each end. They
## hang under a head that stands out from the end, on three tracks that run out past the walls on
## outriggers. The roof's pitch and the head's depth are read off photographs.
const T2_SPAN := 34.5948
const T2_LENGTH := 73.025
const T2_DOOR := 7.62
const T2_EAVES := 8.8392
const T2_PITCH := 13.0
const T2_HEAD := 1.25
const T2_BAY := T2_LENGTH / 23.0         # stanchions: built in 23 bays
const HANGARS := [-60.0, 40.0]           # the middle of each, along the runway
const DOORS := 354.0                     # across: where their ends towards the runway stand
const HANGAR_APRON := Vector2(20.0, 17.0) # half the paving in front of each, out to the apron
## Porous tarmac along each edge of the runway over a French drain, with catch pits in it: the Air
## Ministry's way from 1941 to early 1944. The width and the spacing are estimates.
const DRAIN := 1.8288                    # 6 ft
const PIT_EVERY := 30.48                 # 100 ft
## Tracks worn across the grass by vehicles going to and fro, from and to, in metres along the
## runway and across it. airfield.gdshaderinc draws the same ones, and tools/pairs_check.gd
## compares the two.
const TRACKS := [
	[Vector2(252, 372), Vector2(224, 322)],    # the huts to the apron
	[Vector2(64, 362), Vector2(214, 376)],     # the hangars to the huts, behind the tower
	[Vector2(-232, 300), Vector2(-300, 198)],  # off the apron, and clear of the taxiway
	[Vector2(-300, 198), Vector2(-838, 198)],  # out to where the fire tender waits
	[Vector2(-838, 198), Vector2(-876, 214)],
	[Vector2(150, 345), Vector2(150, 322)],    # the tower to the apron
]
## [along, across, half length, half width] of the buildings, solid to the wheels. surface() also
## knows the vehicles, the equipment and the hangars' outrigger posts, which go in _solid.
const BUILDINGS := [[-60.0, DOORS + T2_LENGTH / 2, T2_SPAN / 2, T2_LENGTH / 2 + T2_HEAD],
	[40.0, DOORS + T2_LENGTH / 2, T2_SPAN / 2, T2_LENGTH / 2 + T2_HEAD],
	[150, 352, 6, 6], [230, 380, 14, 5], [230, 400, 14, 5], [270, 380, 14, 5], [270, 400, 14, 5]]
const FT := 0.3048
const INCH := 0.0254

## What was built, for the checks: {name, box}, the box in this node's space (x across the runway,
## z back along it, y up).
var parts := []
## Where the trees are: across, height of the crown's top, back along the runway.
var tree_tops := PackedVector3Array()
var _solid := []
var _islands: Image
var _detail: Image
var _noise: Texture2D
var _banks: Texture3D
var _sock: Node3D
var open := false        # out past the strait there is only sea, on a flight that goes there
var _lamps: MultiMeshInstance3D
var _pundit: MultiMeshInstance3D
static var _letters := ""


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
	for h in HANGARS:
		if absf(p.x - h) <= HANGAR_APRON.x and absf(p.y - (DOORS - HANGAR_APRON.y)) <= HANGAR_APRON.y:
			return true
	return APRON.has_point(p)


## How high anything may stand at p, metres along and across the runway, under the approach funnel
## at either end. INF where the funnel doesn't reach.
static func funnel_limit(p: Vector2) -> float:
	var d := absf(p.x) - LENGTH / 2
	if d <= 0.0 or absf(p.y) > STRIP + d * tan(deg_to_rad(SPLAY)):
		return INF
	return d / RISE


## The catch pits down both edges of the runway, in the drain: metres along and across.
static func pits() -> Array:
	var out := []
	for side in [-1.0, 1.0]:
		for k in floori(LENGTH / PIT_EVERY):
			out.append(Vector2(-LENGTH / 2 + PIT_EVERY * (k + 0.5), side * (WIDTH / 2 + DRAIN / 2)))
	return out


func surface(at: Vector2) -> int:
	var p := local(at)
	for b in BUILDINGS:
		if absf(p.x - b[0]) < b[2] and absf(p.y - b[1]) < b[3]:
			return WALL
	for b in _solid:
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
	return _read(_islands, at / 24000.0) + (_read(_detail, at / 2400.0) - 0.5) * 0.10 - _sunk(at)


## On a flight that leaves the strait, its islands stop where the chart does (coast.gdshaderinc).
func _sunk(at: Vector2) -> float:
	return 0.6 * smoothstep(STRAIT.z, STRAIT.z + 4000.0, at.distance_to(Vector2(STRAIT.x, STRAIT.y))) if open else 0.0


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
	_noise = ocean.get_shader_parameter("detail")
	_banks = ocean.get_shader_parameter("banks")
	_buildings()
	_vehicles()
	_equipment()
	_merge()
	_markers()
	_lighting()
	for n in find_children("*", "MeshInstance3D", true, false):
		n.visibility_range_end = 9000.0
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


## Sable's plain solid things are lit as the ground round them is, in cloud shadow too.
func _plain(color: Color, metal := 0.0, rough := 0.8) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = PLAIN
	m.set_shader_parameter("colour", color)
	m.set_shader_parameter("metal", metal)
	m.set_shader_parameter("rough", rough)
	if _banks != null:
		m.set_shader_parameter("banks", _banks)
	return m


func _cladding(settings: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = CLADDING
	m.set_shader_parameter("detail", _noise)
	if _banks != null:
		m.set_shader_parameter("banks", _banks)
	for k in settings:
		m.set_shader_parameter(k, settings[k])
	return m


## Something solid the checks should know of: its name and where it stands.
func _part(what: String, box: AABB) -> void:
	parts.append({"name": what, "box": box})


## Something solid to the wheels as well, with its box in this node's space.
func _obstacle(what: String, box: AABB) -> void:
	_part(what, box)
	var c := box.get_center()
	_solid.append([-c.z, c.x, box.size.z / 2, box.size.x / 2])


func _buildings() -> void:
	var brick := _plain(Color("8d8475"), 0.0, 0.95)
	var steel := _plain(Color("5d6355"), 0.1, 0.8)
	var dark := _plain(Color("23272a"), 0.2, 0.35)
	var white := _plain(Color("d9d7cd"), 0.0, 0.9)
	var iron := _plain(Color("1c1e1c"), 0.3, 0.6)
	var leaf := Vector2(T2_SPAN / 6 + 0.16, T2_DOOR - 0.03)
	var skins := [_cladding({"bay": T2_BAY}), _cladding({"weathered": 1.0}), _cladding({"leaf": leaf}), iron]
	for i in HANGARS.size():
		_hangar(i, skins)
	var tower := _at(BUILDINGS[2][0], BUILDINGS[2][1])
	Geo.box(self, Vector3(11, 7, 10), white, tower + Vector3(0, 3.5, 0))
	Geo.box(self, Vector3(13, 0.3, 12), brick, tower + Vector3(0, 3.6, 0))   # balcony
	Geo.box(self, Vector3(5, 2.4, 6), dark, tower + Vector3(0, 8.2, 0))
	Geo.box(self, Vector3(5.6, 0.3, 6.6), white, tower + Vector3(0, 9.5, 0))
	Geo.cyl(self, 0.28, 0.34, 0.5, dark, tower + Vector3(0, 9.9, 0))         # the pundit's lamp stands on it
	for y in [1.9, 5.3]:
		for z in [-3.0, 0.0, 3.0]:
			Geo.box(self, Vector3(0.1, 1.3, 1.6), dark, tower + Vector3(-5.52, y, z))
	_part("tower", AABB(tower + Vector3(-6.5, 0, -6), Vector3(13, 10.15, 12)))
	for i in range(3, BUILDINGS.size()):   # Nissen huts
		var hut := Geo.cyl(self, 4.6, 4.6, 27, steel, _at(BUILDINGS[i][0], BUILDINGS[i][1]), Vector3(PI / 2, 0, 0), 20)
		hut.name = "Hut%d" % i
		for end in [-13.55, 13.55]:
			Geo.box(self, Vector3(1.2, 2.1, 0.1), dark, hut.position + Vector3(0, 1.05, end))
		_part("hut_%d" % i, AABB(hut.position + Vector3(-4.6, -4.6, -13.6), Vector3(9.2, 9.2, 27.2)))
	var mast := _at(-LENGTH / 2 + 260, -200)    # off the cleared ground, on the left of the approach
	Geo.cyl(self, 0.07, 0.1, 8, white, mast + Vector3(0, 4, 0))
	_sock = Node3D.new()
	add_child(_sock)
	_sock.position = mast + Vector3(0, 7.8, 0)
	Geo.cyl(_sock, 0.28, 0.55, 4.0, _plain(Color("d8652c"), 0.0, 0.9), Vector3(0, 0, -2.1), Vector3(-PI / 2, 0, 0), 12)
	_part("sock", AABB(mast + Vector3(-2.5, 0, -2.5), Vector3(5, 8.4, 5)))


## A T2, its ends facing across the runway. Walls, gables and heads in one clad surface; the roof,
## which weathers differently; the twelve door leaves; and the outriggers' steel.
func _hangar(i: int, skins: Array) -> void:
	var name := "T2_%d" % i
	var z0: float = -HANGARS[i]
	var half := T2_SPAN / 2
	var x0 := DOORS
	var x1 := DOORS + T2_LENGTH
	var ridge := T2_EAVES + half * tan(deg_to_rad(T2_PITCH))
	var corner := Vector3(x0, 0, z0 - half)
	var walls := Faces.new(corner)
	var roof := Faces.new(corner)
	var leaves := Faces.new(corner, true)
	var steel := Faces.new(corner)
	for s: float in [-1.0, 1.0]:
		var z := z0 + s * half
		walls.quad(Vector3(x0, 0, z), Vector3(x1, 0, z), Vector3(x1, T2_EAVES, z), Vector3(x0, T2_EAVES, z), Vector3(0, 0, s), Vector3.UP)
		_part(name + "/wall", AABB(Vector3(x0, 0, z - 0.05), Vector3(T2_LENGTH, T2_EAVES, 0.1)))
	# The roof oversails the walls and the gables a little. Its corrugations run down the slope.
	var over := 0.35
	var verge := 0.3
	var drop := over * tan(deg_to_rad(T2_PITCH))
	for s in [-1.0, 1.0]:
		var eave := Vector3(0, T2_EAVES - drop, z0 + s * (half + over))
		var down := Vector3(0, eave.y - ridge, eave.z - z0).normalized()
		var n := Vector3(0, half, s * (ridge - T2_EAVES)).normalized()
		var a := Vector3(x0 - verge, ridge, z0)
		var b := Vector3(x1 + verge, ridge, z0)
		var c := Vector3(x1 + verge, eave.y, eave.z)
		var d := Vector3(x0 - verge, eave.y, eave.z)
		roof.quad(a, b, c, d, n, down)
		roof.quad(a, b, c, d, -n, down)
		# the edge of the sheets along the eaves, and at each gable
		roof.quad(d, c, c + Vector3(0, -0.12, 0), d + Vector3(0, -0.12, 0), Vector3(0, 0, s), Vector3.UP)
		for x in [x0 - verge, x1 + verge]:
			var o := Vector3(signf(x - x0 - 1.0), 0, 0)
			roof.quad(Vector3(x, ridge, z0), Vector3(x, eave.y, eave.z), Vector3(x, eave.y - 0.12, eave.z), Vector3(x, ridge - 0.12, z0), o, Vector3.UP)
		_part(name + "/roof", AABB(d, Vector3.ZERO).expand(b).expand(a).expand(c))
	var wide := T2_SPAN / 6
	for end in 2:
		var x := x0 if end == 0 else x1
		var o := -1.0 if end == 0 else 1.0
		var out := Vector3(o, 0, 0)
		# The gable, in the end frame above the head.
		walls.tri(Vector3(x, T2_EAVES, z0 - half), Vector3(x, T2_EAVES, z0 + half), Vector3(x, ridge, z0), out, Vector3.UP)
		# The head over the doors stands out from the end and carries the leaves' top tracks.
		var head := AABB(Vector3(minf(x, x + o * T2_HEAD), T2_DOOR, z0 - half), Vector3(T2_HEAD, T2_EAVES - T2_DOOR, T2_SPAN))
		walls.box(head.get_center(), head.size)
		_part(name + "/head", head)
		# Six leaves on three tracks, the middle two in front, so that they slide out past the walls.
		for j in 6:
			var track: int = [2, 1, 0, 0, 1, 2][j]
			var face := x + o * (T2_HEAD - 0.30 - 0.30 * track)
			var back := face - o * 0.2
			var za := z0 - half + j * wide - 0.08
			var zb := za + wide + 0.16
			var y0 := 0.03
			var y1 := T2_DOOR
			var frame := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
			leaves.quad(Vector3(face, y0, za), Vector3(face, y0, zb), Vector3(face, y1, zb), Vector3(face, y1, za), out, Vector3.UP, frame)
			var rim := PackedVector2Array([Vector2(0, 0), Vector2(0, 0), Vector2(0, 0), Vector2(0, 0)])
			for edge in [[za, -1.0], [zb, 1.0]]:
				var z: float = edge[0]
				leaves.quad(Vector3(face, y0, z), Vector3(back, y0, z), Vector3(back, y1, z), Vector3(face, y1, z), Vector3(0, 0, edge[1]), Vector3.UP, rim)
			leaves.quad(Vector3(face, y1, za), Vector3(back, y1, za), Vector3(back, y1, zb), Vector3(face, y1, zb), Vector3.UP, Vector3(0, 0, 1), rim)
			_part(name + "/leaf", AABB(Vector3(minf(face, back), y0, za), Vector3(0.2, y1 - y0, zb - za)))
		# The leaves stand on three tracks, so there are slits between them: the dark inside shows.
		steel.quad(Vector3(x, 0, z0 - half), Vector3(x, 0, z0 + half), Vector3(x, T2_DOOR, z0 + half), Vector3(x, T2_DOOR, z0 - half), out, Vector3.UP)
		# Outriggers carry the tracks out past each wall, a leaf's width: a frame of a top chord, a
		# post at its end, the bottom rail on the ground and a brace across.
		for s: float in [-1.0, 1.0]:
			var xc := x + o * (T2_HEAD - 0.2)
			var wall := z0 + s * half
			var tip := z0 + s * (half + wide)
			var top := T2_EAVES - 0.4
			var chord := AABB(Vector3(xc - 0.15, top, minf(wall, tip)), Vector3(0.3, 0.4, wide))
			steel.box(chord.get_center(), chord.size)
			steel.box(Vector3(xc, 0.09, (wall + tip) / 2), Vector3(0.3, 0.18, wide))
			var post := AABB(Vector3(xc - 0.14, 0, tip - s * 0.28 - 0.14), Vector3(0.28, top, 0.28))
			steel.box(post.get_center(), post.size)
			var from := Vector3(xc, 0.4, wall)
			var to := Vector3(xc, top, tip - s * 0.28)
			steel.box((from + to) / 2, Vector3(0.16, 0.16, from.distance_to(to)), Basis.looking_at(to - from, Vector3(1, 0, 0)))
			_part(name + "/outrigger", chord.merge(post))
			_obstacle(name + "/post", post)
	var mesh := ArrayMesh.new()
	for f in [walls, roof, leaves, steel]:
		f.commit(mesh)
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mesh
	for k in skins.size():
		mi.set_surface_override_material(k, skins[k])
	add_child(mi)


## Trucks about the apron, and the fire tender waiting beside the end of the runway in use.
func _vehicles() -> void:
	var truck := _plain(Color("4d5236"), 0.1, 0.7)
	var dark := _plain(Color("23272a"), 0.2, 0.35)
	var k := 0
	for t in [[-60, 306], [-20, 312], [110, 330], [-880, 222]]:
		var p := _at(t[0], t[1])
		Geo.box(self, Vector3(2.3, 1.7, 5.2), truck, p + Vector3(0, 1.6, 0.8))
		Geo.box(self, Vector3(2.1, 1.5, 1.6), truck, p + Vector3(0, 1.3, -2.8))
		for w in [Vector3(-1, 0.45, -2.4), Vector3(1, 0.45, -2.4), Vector3(-1, 0.45, 2.2), Vector3(1, 0.45, 2.2)]:
			Geo.cyl(self, 0.45, 0.45, 0.3, dark, p + w, Vector3(0, 0, PI / 2), 10)
		_obstacle("truck_%d" % k, AABB(p + Vector3(-1.15, 0, -3.6), Vector3(2.3, 2.45, 7.0)))
		k += 1


## What stands by the hangars, each the size of the real thing: a tractor with a train of bomb
## trailers between the hangars, another tractor, and a stack of drums. docs/sable.md has the sources.
func _equipment() -> void:
	var olive := _plain(Color("4a4a33"), 0.05, 0.75)
	var dark := _plain(Color("202221"), 0.2, 0.6)
	var bomb := _plain(Color("3b3d33"), 0.2, 0.55)
	var drum := _plain(Color("556044"), 0.2, 0.6)
	var along := -10.0
	var x := 325.1
	_tractor("M2_0", along, x + 2.11, olive, dark)
	x += 166 * INCH + 1.2
	for t in 3:
		_trailer("M5_%d" % t, along, x + 17.5 * FT / 2, olive, dark, bomb)
		x += 17.5 * FT + 1.2
	_tractor("M2_1", 72.0, 336.0, olive, dark)
	# 55 gallon drums, 23 in across and 34.5 in high, two rows of four.
	for k in 8:
		var p := _at(-84.0 + (k % 4) * 0.62, 341.0 + (k / 4) * 0.62)
		Geo.cyl(self, 0.292, 0.292, 0.876, drum, p + Vector3(0, 0.438, 0), Vector3.ZERO, 12)
		_obstacle("drum_%d" % k, AABB(p + Vector3(-0.292, 0, -0.292), Vector3(0.584, 0.876, 0.584)))


## The tower, the huts, the vehicles and the equipment are built of many small boxes and cylinders.
## Drawn one by one they would cost a draw call each, so once built they are merged into one mesh
## for each material. The hangars are already one mesh each, and the sock, which turns, stays apart.
func _merge() -> void:
	var merged := {}
	for child in get_children():
		var mi := child as MeshInstance3D
		if mi == null or mi.name.begins_with("T2_") or mi.material_override == null:
			continue
		var st: SurfaceTool = merged.get(mi.material_override)
		if st == null:
			st = SurfaceTool.new()
			merged[mi.material_override] = st
		for k in mi.mesh.get_surface_count():
			st.append_from(mi.mesh, k, mi.transform)
		remove_child(mi)
		mi.queue_free()
	for m in merged:
		var mi := MeshInstance3D.new()
		mi.mesh = merged[m].commit()
		mi.material_override = m
		add_child(mi)


## An M2 high-speed tractor, 166 in long, 70 in wide and 68 in high, facing the apron.
func _tractor(what: String, along: float, across: float, body: Material, dark: Material) -> void:
	var c := _at(along, across)
	var long := 166 * INCH
	var wide := 70 * INCH
	var high := 68 * INCH
	for s in [-1.0, 1.0]:
		Geo.box(self, Vector3(long, 0.78, 0.42), dark, c + Vector3(0, 0.39, s * (wide / 2 - 0.21)))
	Geo.box(self, Vector3(long - 0.5, 0.85, wide - 0.84), body, c + Vector3(0.1, 0.95, 0))
	Geo.box(self, Vector3(1.1, high - 1.35, wide - 0.5), body, c + Vector3(-long / 2 + 0.8, 1.35 + (high - 1.35) / 2, 0))
	Geo.box(self, Vector3(0.9, 0.35, wide - 0.2), body, c + Vector3(0.9, 1.55, 0))
	_obstacle(what, AABB(c + Vector3(-long / 2, 0, -wide / 2), Vector3(long, high, wide)))


## An M5 bomb trailer, 17 ft 6 in long, 7 ft 4 in wide and 3 ft 11.5 in high, with eight 500 lb
## bombs (about 59 in by 14 in) in two rows.
func _trailer(what: String, along: float, across: float, body: Material, dark: Material, bomb: Material) -> void:
	var c := _at(along, across)
	var long := 17.5 * FT
	var wide := (7.0 + 4.0 / 12.0) * FT
	var high := (3.0 + 11.5 / 12.0) * FT
	Geo.box(self, Vector3(long - 0.9, 0.16, wide), body, c + Vector3(0.45, 0.62, 0))
	Geo.box(self, Vector3(0.9, 0.08, 0.12), dark, c + Vector3(-long / 2 + 0.45, 0.45, 0))    # drawbar
	for w in [Vector3(-1.5, 0.3, -0.92), Vector3(-1.5, 0.3, 0.92), Vector3(1.9, 0.3, -0.92), Vector3(1.9, 0.3, 0.92)]:
		Geo.cyl(self, 0.3, 0.3, 0.22, dark, c + w, Vector3(PI / 2, 0, 0), 10)
	for p in [Vector3(-long / 2 + 0.95, 0, -wide / 2 + 0.06), Vector3(-long / 2 + 0.95, 0, wide / 2 - 0.06), Vector3(long / 2 - 0.06, 0, -wide / 2 + 0.06), Vector3(long / 2 - 0.06, 0, wide / 2 - 0.06)]:
		Geo.box(self, Vector3(0.1, high - 0.62, 0.1), body, c + p + Vector3(0, 0.62 + (high - 0.62) / 2, 0))
	for row in [-0.95, 0.95]:
		for k in 4:
			Geo.cyl(self, 0.18, 0.18, 1.5, bomb, c + Vector3(0.45 + row, 0.88, (k - 1.5) * 0.52), Vector3(0, 0, PI / 2), 12)
	_obstacle(what, AABB(c + Vector3(-long / 2, 0, -wide / 2), Vector3(long, high, wide)))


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
	board.material = _plain(Color("eceadf"), 0.0, 0.8)
	for part in 6:   # in short lengths: further off they are only paint, which doesn't flicker
		var at := []
		for i in range(part * 6, part * 6 + (7 if part == 5 else 6)):
			for side in [-1.0, 1.0]:
				at.append(Transform3D(Basis(), _at(-LENGTH / 2 + i * LENGTH / 36, side * (WIDTH / 2 + 3), 0.25)))
		_scatter(board, at, 700.0)


## Airfield Lighting Mark II, as far as landing on 310° needs it. The ring, the lead-in, the funnels,
## the lamps along the runway and the bar 800 yards from its far end follow a wartime RAF note of
## its measurements (docs/storm.md). Most of the ring stands in the sea here, so its lamps are on
## floats. The angle of approach lights are moved to where this game's approaches are aimed.
func _lighting() -> void:
	const YARD := 0.9144
	var white := Color(2.6, 2.4, 2.0)
	var out := []
	var put := func(along: float, across: float, y: float, size := 1.0, guide := false) -> void:
		out.append([_at(along, across, y), size, Color.WHITE if guide else white, guide])
	var end := -LENGTH / 2
	for i in 45:
		var a := TAU * i / 45
		put.call(cos(a) * RING, sin(a) * RING, 3.0)
	# Off the ring on the left-hand side of the approach, two lamps together to mark the place.
	var from := Vector2(-cos(0.49), -sin(0.49)) * RING
	var to := Vector2(end - 1600 * YARD, -100 * YARD)
	put.call(from.x + 9.0, from.y + 9.0, 6.0)
	for i in 6:
		var p := from.lerp(to, i / 6.0)
		put.call(p.x, p.y, 6.0)
	for side in [-1.0, 1.0]:
		for i in 3:
			put.call(end - (1500 + 71 * i) * YARD, side * (100 + 71 * i) * YARD, 6.0)
		for i in 2:
			put.call(end - (1000 + 152 * i) * YARD, side * (55 + 88 * i) * YARD, 5.0)
		put.call(end - 500 * YARD, side * 38 * YARD, 3.0)
		for i in 21:
			put.call(end + i * LENGTH / 20, side * (WIDTH / 2 + 1.5), 0.5, 0.6)
		for y in [1.5, 2.4, 3.3]:   # totem poles at both ends
			for x in [-1.0, 1.0]:
				put.call(x * LENGTH / 2, side * (WIDTH / 2 + 50 * YARD), y, 0.5)
		put.call(end + AIM, side * (WIDTH / 2 + 16 * YARD), 1.0, 1.6, true)
	for i in 5:
		put.call(LENGTH / 2 - 800 * YARD, (i - 2) * 8.0, 0.2, 0.6)
	_lamps = Lamps.make(out)
	add_child(_lamps)
	_lamps.hide()
	_pundit = Lamps.make([[_at(BUILDINGS[2][0], BUILDINGS[2][1], 10.4), 1.5, Color(3.0, 0.10, 0.05), false, 0.7]])
	add_child(_pundit)
	_pundit.hide()


func show_lights(on: bool) -> void:
	_lamps.visible = on


func lit() -> bool:
	return _lamps.visible


## By night the field shows no lights until an aircraft is close, only its pundit: a red lamp on the tower that flashes
## two letters in Morse, so that a crew can tell one blacked-out field from the next. away: metres from the eye.
func pundit(on: bool, t: float, away: float) -> void:
	_pundit.visible = on and flashing(t)
	_pundit.multimesh.mesh.material.set_shader_parameter("power", minf(1.0, pow(9000.0 / maxf(away, 1.0), 2)) * smoothstep(41000.0, 30000.0, away))


static func flashing(t: float) -> bool:
	if _letters.is_empty():
		_letters = Radio.keying(PUNDIT).bits + "0".repeat(12)
	return _letters[floori(t / FLASH) % _letters.length()] == "1"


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
			# Nor above the funnel: its lowest point under the crown is the one nearest the centreline.
			var reach := tall * 0.42
			if tall * 1.02 > funnel_limit(Vector2(p.x, maxf(0.0, absf(p.y) - reach))):
				continue
			crowns.append(Transform3D(turn.scaled(Vector3(reach, tall * 0.40, reach)), _at(p.x, p.y, tall * 0.62)))
			trunks.append(Transform3D(Basis().scaled(Vector3(1, tall * 0.4, 1)), _at(p.x, p.y, tall * 0.2)))
			tree_tops.append(_at(p.x, p.y, tall * 1.02))
	var crown := SphereMesh.new()
	crown.radius = 1.0
	crown.height = 2.0
	crown.radial_segments = 9
	crown.rings = 5
	crown.material = _plain(Color("2c4a22"), 0.0, 1.0)
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.16
	trunk.bottom_radius = 0.24
	trunk.height = 1.0
	trunk.radial_segments = 6
	trunk.material = _plain(Color("4a3b2b"), 0.0, 1.0)
	_scatter(crown, crowns, 6000.0)
	_scatter(trunk, trunks, 1500.0)


## Faces for one surface of a mesh, in metres, with texture coordinates across (u) and along (v) the
## corrugations measured from `origin`, so that the cladding shader can draw ribs 3 in apart.
class Faces:
	var st := SurfaceTool.new()
	var origin: Vector3
	var framed: bool

	func _init(from: Vector3, with_frame := false) -> void:
		origin = from
		framed = with_frame
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

	## A four-sided face a b c d, in order round it, seen from `out`, the corrugations along `ribs`
	## (in the face). frame: where each corner is on a door leaf, 0 to 1 each way.
	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, ribs: Vector3, frame := PackedVector2Array()) -> void:
		var corners := [a, b, c, d]
		var order := [0, 1, 2, 0, 2, 3]
		if (b - a).cross(c - a).dot(out) > 0.0:   # Godot draws a face wound clockwise from the front
			order = [0, 2, 1, 0, 3, 2]
		_add(corners, order, out, ribs, frame)

	func tri(a: Vector3, b: Vector3, c: Vector3, out: Vector3, ribs: Vector3) -> void:
		var order := [0, 1, 2]
		if (b - a).cross(c - a).dot(out) > 0.0:
			order = [0, 2, 1]
		_add([a, b, c], order, out, ribs, PackedVector2Array())

	## A box round `centre`, `size` along the basis' axes. Ribs run up its sides.
	func box(centre: Vector3, size: Vector3, basis := Basis()) -> void:
		var h := size / 2
		var axes := [basis.x, basis.y, basis.z]
		for k in 3:
			var i: Vector3 = axes[(k + 1) % 3] * h[(k + 1) % 3]
			var j: Vector3 = axes[(k + 2) % 3] * h[(k + 2) % 3]
			for s in [-1.0, 1.0]:
				var n: Vector3 = axes[k] * s
				var c: Vector3 = centre + n * h[k]
				quad(c - i - j, c + i - j, c + i + j, c - i + j, n, basis.z if k == 1 else basis.y)

	func _add(corners: Array, order: Array, out: Vector3, ribs: Vector3, frame: PackedVector2Array) -> void:
		var across := ribs.cross(out).normalized()
		for k in order:
			var p: Vector3 = corners[k]
			st.set_normal(out)
			st.set_uv(Vector2((p - origin).dot(across), (p - origin).dot(ribs)))
			if framed:
				st.set_uv2(frame[k] if frame.size() > k else Vector2.ZERO)
			st.add_vertex(p)

	func commit(mesh: ArrayMesh) -> void:
		st.generate_tangents()
		st.commit(mesh)
