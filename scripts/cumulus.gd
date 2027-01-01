extends RefCounted
## A wind-driven tile in metres east, up and south. Both the renderer and a headless
## host use the very same bytes, including at the join between neighbouring tiles.
const SHEET = preload("res://models/cumulus.png")
const SIDE := 400
const LAYERS := 50
const CELL := 64.0
const TILE := SIDE * CELL
const HEIGHT := LAYERS * CELL
static var _data := PackedByteArray()
static var _slices: Array[Image] = []


static func prepare() -> void:
	if not _data.is_empty():
		return
	for i in LAYERS:
		var layer: Image = SHEET.get_region(Rect2i((i % 10) * SIDE, (i / 10) * SIDE, SIDE, SIDE))
		layer.convert(Image.FORMAT_R8)
		_slices.append(layer)
		_data.append_array(layer.get_data())


static func texture() -> ImageTexture3D:
	prepare()
	var volume := ImageTexture3D.new()
	var err := volume.create(Image.FORMAT_R8, SIDE, SIDE, LAYERS, false, _slices)
	assert(err == OK, "Couldn't upload cloud volume")
	return volume


## Coordinates of voxel centres, as for a linear-filtered 3D texture sampled at x,z,y.
static func density(p: Vector3) -> float:
	if p.y < CELL or p.y >= HEIGHT - CELL:
		return 0.0
	var q := p / CELL - Vector3.ONE * 0.5
	var x := floori(q.x)
	var y := floori(q.y)
	var z := floori(q.z)
	var a := posmod(x, SIDE)
	var b := (a + 1) % SIDE
	var c := posmod(z, SIDE)
	var lo := (y * SIDE + c) * SIDE
	var hi := (y * SIDE + (c + 1) % SIDE) * SIDE
	var top := SIDE * SIDE
	var lower := lerpf(lerpf(_data[lo + a], _data[lo + b], q.x - x),
		lerpf(_data[hi + a], _data[hi + b], q.x - x), q.z - z)
	var upper := lerpf(lerpf(_data[lo + top + a], _data[lo + top + b], q.x - x),
		lerpf(_data[hi + top + a], _data[hi + top + b], q.x - x), q.z - z)
	return smoothstep(124.0, 145.0, lerpf(lower, upper, q.y - y))
