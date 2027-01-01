## The cabin as the crew walk it: the stations, the floor and ceiling nose to tail, the doorways you
## duck through and the way through on foot. Nothing here moves, so every machine reads the same
## tables. tools/blender/hull.py reads SEGS, LINTELS, LANE, DUCK and STATIONS out of this file to fit
## the interior to them, and tools/pairs_check.gd compares them with the cabin the builder makes.
const Model = preload("res://scripts/b17_model.gd")

## Crew stations of the B-17G. x/z: where you stand to take it; exit: where you stand
## after leaving; cam: sight position in aircraft space; yaw/pitch limits: the gun's arc.
## Stations with an "eye" look along the gun itself: cam is then the point the gun turns
## about, and eye is where the head sits behind it (x right, y up, z back). See sight() in main.gd.
## inside: his head is in the turret, not under the cabin's roof. curled: there's no room to stand
## in it, so crewmates see only his head.
## Station numbers travel over the network: append, never renumber.
static var STATIONS = [
	{"name": "Pilot seat", "x": -0.42, "z": -7.1, "exit": Vector2(0.0, -6.45), "cam": Vector3(-0.42, 0.95, -7.0)},
	{"name": "Bombardier & chin turret", "x": 0.0, "z": -10.2, "exit": Vector2(0.0, -9.7), "cam": Vector3(0, -0.05, -10.6), "yaw": 0.0, "yaw_r": 1.5, "pmin": -1.2, "pmax": 0.45, "bomb": true},
	{"name": "Top turret", "x": 0.0, "z": -6.0, "exit": Vector2(0.0, -6.38), "cam": Vector3(0, 1.42, -6.02), "eye": Vector3(0, -0.07, 0.02), "inside": true, "yaw": 0.0, "yaw_r": 99.0, "pmin": -0.05, "pmax": 1.45},
	{"name": "Ball turret", "x": 0.0, "z": 0.5, "exit": Vector2(0.0, 0.78), "cam": Vector3(0, -1.6, -0.165), "eye": Vector3(0, 0, -0.33), "inside": true, "curled": true, "yaw": 0.0, "yaw_r": 99.0, "pmin": -1.55, "pmax": 0.05},
	{"name": "Left waist gunner", "x": -0.45, "z": 2.68, "exit": Vector2(-0.3, 2.68), "cam": Vector3(-0.92, 0.17, 2.68), "eye": Vector3(0, 0.15, 0.6), "yaw": PI / 2, "yaw_r": 1.1, "pmin": -1.0, "pmax": 0.9},
	{"name": "Right waist gunner", "x": 0.45, "z": 2.68, "exit": Vector2(0.3, 2.68), "cam": Vector3(0.92, 0.17, 2.68), "eye": Vector3(0, 0.15, 0.6), "yaw": -PI / 2, "yaw_r": 1.1, "pmin": -1.0, "pmax": 0.9},
	{"name": "Tail gunner", "x": 0.0, "z": 9.9, "exit": Vector2(0.0, 9.35), "cam": Vector3(0, 0.26, 11.4), "yaw": PI, "yaw_r": 0.5, "pmin": -0.5, "pmax": 0.5, "cone": 0.5},
	{"name": "Navigator's table", "x": -0.32, "z": -9.02, "exit": Vector2(0.0, -9.06), "cam": Vector3(-0.46, 0.12, -9.18)},
	{"name": "Radio operator", "x": -0.56, "z": -2.82, "exit": Vector2(0.0, -2.82), "cam": Vector3(-0.59, 0.49, -2.87)},
	{"name": "Radio hatch gun", "x": 0.0, "z": -1.96, "exit": Vector2(0.0, -1.96), "cam": Model.HATCH_AT, "eye": Vector3(0, 0.202, 0.32), "yaw": PI, "yaw_r": Model.HATCH_SWING, "pmin": Model.HATCH_LOW, "pmax": Model.HATCH_HIGH},
]
const NAV := 7
const RADIO := 8
const HATCH := 9

## Which station fires each gun mount. On the B-17 every gun is manned directly.
const TURRET_ORDER := {"chin": [1], "top": [2], "ball": [3], "waistL": [4], "waistR": [5], "tail": [6], "radio": [HATCH]}

## Walkable cabin, nose to tail: [z0, z1, floor at z0, floor at z1, half width, ceiling at z0,
## ceiling at z1]. Measured from the model's cabin; the waist deck and radio room floor come
## from models/interior.
static var SEGS = [
	[-10.9, -8.48, -1.01, -1.01, 0.62, 0.55, 0.62],    # nose: bombardier and navigator
	[-8.48, -7.26, -1.01, -1.01, 0.26, -0.33, -0.33],  # crawlway under the pilots
	[-7.26, -7.12, -1.01, -0.86, 0.26, -0.33, -0.33],
	[-7.12, -6.62, -0.86, -0.31, 0.26, -0.33, 1.10],   # steps up between their seats
	[-6.62, -6.42, -0.31, -0.31, 0.62, 1.20, 1.20],    # flight deck
	[-6.42, -6.24, -0.31, -0.13, 0.62, 1.20, 1.00],    # up on the top turret's platform
	[-6.24, -5.66, -0.13, -0.13, 0.30, 1.00, 1.00],    # between its columns
	[-5.66, -5.46, -0.13, -0.10, 0.27, 1.00, 1.00],    # over the sill of the bomb bay door
	[-5.46, -4.70, -0.10, -0.95, 0.27, 1.20, 1.20],    # down to the catwalk
	[-4.70, -4.22, -0.95, -0.95, 0.27, 1.20, 1.20],    # between the racks
	[-4.22, -3.96, -0.95, -0.70, 0.27, 1.20, 1.15],
	[-3.96, -2.10, -0.70, -0.70, 0.80, 1.15, 1.15],    # radio room
	[-2.10, -0.84, -0.70, -0.70, 0.80, 0.62, 0.62],    # its aft end, under the hatch gun
	[-0.84, -0.70, -0.70, -0.833, 0.30, 0.72, 0.72],   # through the door and down into the waist
	[-0.70, -0.46, -0.833, -1.06, 0.95, 0.72, 0.72],
	[-0.46, 3.60, -1.06, -0.85, 0.95, 0.72, 0.64],     # waist, past the ball turret and the waist guns
	[3.60, 5.24, -0.85, -0.716, 0.72, 0.64, 0.613],    # rear waist
	[5.24, 5.46, -0.716, -0.545, 0.40, 0.613, 0.610],  # up over the tail wheel's housing
	[5.46, 6.44, -0.545, -0.545, 0.40, 0.610, 0.594],
	[6.44, 6.62, -0.545, -0.604, 0.40, 0.594, 0.591],
	[6.62, 7.28, -0.604, -0.55, 0.72, 0.591, 0.58],
	[7.28, 7.78, -0.55, -0.18, 0.27, 0.60, 0.55],      # crawl through to the tail
	[7.78, 9.70, -0.18, -0.18, 0.33, 0.58, 0.58],      # tail, as far as the gunner's saddle
]
## Doorways through the bulkheads, [z, top]: you duck under these.
static var LINTELS = [[-5.50, 1.00], [-3.96, 0.80], [-0.82, 0.62], [7.61, 0.46]]
const DUCK := 0.45
## The way through on foot, [z, x]: down the middle, but round the ball turret's column and guard.
static var LANE = [[-9.70, 0.0], [-0.62, 0.0], [-0.36, 0.40], [0.18, 0.40], [0.72, 0.0], [9.40, 0.0]]


static func seg(z: float) -> Array:
	for s in SEGS:
		if z >= s[0] and z < s[1]:
			return s
	return SEGS[0] if z < SEGS[0][0] else SEGS[SEGS.size() - 1]


static func floor_at(z: float) -> float:
	var s = seg(z)
	return lerpf(s[2], s[3], clampf((z - s[0]) / (s[1] - s[0]), 0, 1))


## Room for a head at z: the lowest thing within DUCK fore or aft, so that you are already
## down when you reach a doorway. hull.py has the same sum, to check the way through.
static func ceiling_at(z: float) -> float:
	var c = INF
	for q in [z - DUCK, z, z + DUCK]:
		var s = seg(q)
		c = minf(c, lerpf(s[5], s[6], clampf((q - s[0]) / (s[1] - s[0]), 0, 1)))
	for l in LINTELS:
		if absf(z - l[0]) < DUCK:
			c = minf(c, l[1])
	return c


## Where LANE runs at z.
static func lane_x(z: float) -> float:
	for i in LANE.size() - 1:
		if z <= LANE[i + 1][0]:
			return lerpf(LANE[i][1], LANE[i + 1][1], clampf((z - LANE[i][0]) / (LANE[i + 1][0] - LANE[i][0]), 0, 1))
	return LANE[LANE.size() - 1][1]


static func zone_at(z: float) -> String:
	if z < -8.47:
		return "Nose: bombardier and navigator"
	if z < -7.0:
		return "Crawlway under the pilots"
	if z < -5.5:
		return "Flight deck"
	if z < -3.96:
		return "Bomb bay catwalk"
	if z < -0.82:
		return "Radio room"
	if z < 7.61:
		return "Waist"
	return "Tail"


## Whether station i is in reach from pos. Use aircraft-local walking coordinates, never the
## camera (or the smoothed avatar). The player's machine checks it, and the host again.
static func in_reach(i: int, pos: Vector3, slack := 0.0) -> bool:
	if i < 0 or i >= STATIONS.size():
		return false
	var st = STATIONS[i]
	# The pilot's exit is just ahead of the top turret. Step up to its ladder first.
	var reach = 0.41 if i == 2 else 0.72
	return Vector2(pos.x - st.x, pos.z - st.z).length() <= reach + slack
