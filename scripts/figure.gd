extends Node3D
## One crewman in his flying gear, posed in code. tools/blender/build_crew.py makes the model.
##
## A pose says where his hips, eyes, hands and feet are, and the rest of him follows: the spine reaches
## from the hips to the head, and each arm and leg bends to reach. So his hands stay on a gun's grips as
## it swings, and his feet on whatever floor is there. Places are in this node's space, in metres: y up,
## and he faces -z when turned by nothing. Left and right are his own, 0 and 1.
##
## The bones are turned here rather than by Godot's own nodes for it, so the checks can read a pose
## without a display, in the frame it was asked for.

const Finish = preload("res://scripts/finish.gd")
const Geo = preload("res://scripts/geo.gd")
## The two jackets the squadron flew in that summer (docs/crew.md): a cloth B-10 with a fur collar, and a leather A-2.
## The men in them have different faces, and the same bones.
const WEARS := {"b10": preload("res://models/crew/crew.gltf"), "a2": preload("res://models/crew/crew_a2.gltf")}
const SIDES := ["_L", "_R"]
const FINGERS := ["index", "middle", "ring", "little"]
## How far each joint of a finger, and of the thumb, turns in a closed fist.
const FIST := [1.05, 1.35, 0.75]
const THUMB := [0.45, 0.55, 0.60]
## How much sooner than Godot would he's drawn with fewer triangles. In tiny ones the cabin's light is worked out
## several times a pixel, and integrated graphics took a third longer over two men at 1.4 m, for the same picture.
const COARSER := 0.25
const PROUD := 0.004              # metres the harness is drawn in front of itself: see cabin.gdshaderinc


class Pose:
	var hips := Vector3(0, 0.95, 0)                    ## midway between the hip joints
	var seat := Quaternion.IDENTITY                    ## how the pelvis is turned
	var chest := Quaternion.IDENTITY                   ## and the ribs, as far as the spine lets them
	var eye := Vector3(0, 1.65, -0.1)
	var look := Quaternion.IDENTITY
	var hand: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]                     ## the middle of what it holds
	var palm: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]    ## from hold()
	var curl: Array[float] = [0.35, 0.35]              ## 0 an open hand, 1 a fist
	var elbow: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]                    ## a place it points towards
	var foot: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]                     ## the floor under the ankle
	var sole: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]
	var toes: Array[float] = [0.0, 0.0]                ## bent up, in radians
	var knee: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]                     ## a place it points towards
	var paper := INF                                   ## how high the sheet is that he's writing on, if he is
	var sextant := false                               ## he has the sextant to his eye

	## Everything moved and turned together.
	func moved(by: Transform3D) -> Pose:
		var q := by.basis.get_rotation_quaternion()
		hips = by * hips
		eye = by * eye
		seat = q * seat
		chest = q * chest
		look = q * look
		for s in 2:
			hand[s] = by * hand[s]
			elbow[s] = by * elbow[s]
			foot[s] = by * foot[s]
			knee[s] = by * knee[s]
			palm[s] = q * palm[s]
			sole[s] = q * sole[s]
		return self

	## Part of the way from this pose to another.
	func towards(b: Pose, k: float) -> Pose:
		var o := Pose.new()
		o.hips = hips.lerp(b.hips, k)
		o.eye = eye.lerp(b.eye, k)
		o.seat = seat.slerp(b.seat, k)
		o.chest = chest.slerp(b.chest, k)
		o.look = look.slerp(b.look, k)
		for s in 2:
			o.hand[s] = hand[s].lerp(b.hand[s], k)
			o.elbow[s] = elbow[s].lerp(b.elbow[s], k)
			o.foot[s] = foot[s].lerp(b.foot[s], k)
			o.knee[s] = knee[s].lerp(b.knee[s], k)
			o.palm[s] = palm[s].slerp(b.palm[s], k)
			o.sole[s] = sole[s].slerp(b.sole[s], k)
			o.curl[s] = lerpf(curl[s], b.curl[s], k)
			o.toes[s] = lerpf(toes[s], b.toes[s], k)
		return o


## Read once from the model: where each joint is on the standing man, and how he's put together.
static var bone := {}
static var stands := PackedVector3Array()
static var over := PackedInt32Array()
static var hip_mid := Vector3.ZERO
static var limbs := []              # arms, then legs: [upper, lower, end, lengths, rest frames turned about]
static var _palms := []
static var _webbing := {}          # the harness's material with each jacket
static var _digits := []            # [hand, bone, axis, how far it turns] for each joint of each hand
static var _side := [{}, {}]        # the bones of each side by their plain names: looked up often
static var solved := PackedInt32Array()          # every bone but the fingers, which only follow how closed the hand is

var jacket: String                 # one of WEARS
var skel: Skeleton3D
var turned: Array[Quaternion] = []  # each bone in this node's space, after pose()
var joints := PackedVector3Array()
var body: MeshInstance3D
var harness: MeshInstance3D
var pencil: Node3D                  # in his right hand once he has needed one
var sextant: Node3D                 # and in both, before his eye
var _masks: Array[MeshInstance3D] = []
var _from: Array[Quaternion] = []
var _from_hips := Vector3.ZERO
var _local: Array[Quaternion] = []
var _hips := Vector3.ZERO


func _init(wearing := "b10") -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	jacket = wearing
	var model: Node = WEARS[jacket].instantiate()
	add_child(model)
	Finish.apply([model])
	skel = model.find_children("*", "Skeleton3D", true, false)[0]
	for m in model.find_children("*", "MeshInstance3D", true, false):
		m.lod_bias = COARSER
		match String(m.name):
			"body": body = m
			"harness": harness = m
			"mask_off": _masks.push_front(m)
			"mask_on": _masks.push_back(m)
	if not _webbing.has(jacket):
		_webbing[jacket] = harness.mesh.surface_get_material(0).duplicate()
		_webbing[jacket].set_shader_parameter("proud", PROUD)
	harness.material_override = _webbing[jacket]
	if bone.is_empty():
		_measure()
	turned.resize(stands.size())
	_local.resize(stands.size())
	joints.resize(stands.size())
	wear(false, true)


## on: the oxygen mask is over his face, not hanging. chute: he has his parachute harness on.
## mask: he has a mask at all.
func wear(on: bool, chute: bool, mask := true) -> void:
	_masks[0].visible = mask and not on
	_masks[1].visible = mask and on
	harness.visible = chute


func _measure() -> void:
	for i in skel.get_bone_count():
		bone[skel.get_bone_name(i)] = i
		over.append(skel.get_bone_parent(i))
		stands.append(skel.get_bone_global_rest(i).origin)
	hip_mid = (stands[bone.thigh_L] + stands[bone.thigh_R]) * 0.5
	for names in [["arm", "forearm", "hand"], ["thigh", "shin", "foot"]]:
		for side in SIDES:
			var a: int = bone[names[0] + side]
			var b: int = bone[names[1] + side]
			var c: int = bone[names[2] + side]
			var way := (stands[c] - stands[a]).normalized()
			var out := (stands[b] - stands[a]).slide(way) if names[0] == "arm" else Vector3.FORWARD.slide(way)
			var hinge := out.normalized().cross(way)
			limbs.append([a, b, c, stands[a].distance_to(stands[b]), stands[b].distance_to(stands[c]),
				_frame(stands[b] - stands[a], hinge).transposed(), _frame(stands[c] - stands[b], hinge).transposed()])
	for s in 2:
		var side: String = SIDES[s]
		var thumbward: Vector3 = stands[bone["index1" + side]] - stands[bone["little1" + side]]
		var along: Vector3 = stands[bone["middle1" + side]] - stands[bone["hand" + side]]
		var face := (-thumbward).cross(along).normalized() * (1.0 if s == 0 else -1.0)
		_palms.append(_frame(thumbward, face).transposed())
		for f in FINGERS:
			for j in 3:
				var root: int = bone["%s%d%s" % [f, j + 1, side]]
				var way := stands[bone["%s%d%s" % [f, mini(j + 2, 3), side]]] - stands[bone["%s%d%s" % [f, mini(j + 1, 2), side]]]
				_digits.append([s, root, way.cross(face).normalized(), FIST[j]])
		for j in 3:
			var way: Vector3 = stands[bone["thumb%d%s" % [mini(j + 2, 3), side]]] - stands[bone["thumb%d%s" % [mini(j + 1, 2), side]]]
			_digits.append([s, bone["thumb%d%s" % [j + 1, side]], way.cross(face - thumbward.normalized() * 0.8).normalized(), THUMB[j]])
		for n in ["collar", "wrist", "elbow", "shoulder", "grip", "toes", "knee", "seat"]:
			_side[s][n] = bone[n + side]
	var fingers := _digits.map(func(d): return d[1])
	for i in stands.size():
		if not i in fingers:
			solved.append(i)


## Axes with x along a and z square to a and b.
static func _frame(a: Vector3, b: Vector3) -> Basis:
	var x := a.normalized()
	var z := x.cross(b).normalized()
	return Basis(x, z.cross(x), z)


## How a hand is turned to hold a bar. along: the way the bar runs past his thumb. face: the way his palm faces.
static func hold(s: int, along: Vector3, face: Vector3) -> Quaternion:
	return (_frame(along, face) * _palms[s]).get_rotation_quaternion()


## Where his eye goes when he turns his head from straight ahead to `look`: his neck stays where it was.
static func turning(eye: Vector3, look: Quaternion) -> Vector3:
	var e := stands[bone.eye] - stands[bone.head]
	return eye + look * e - e


## Puts him in a pose. k: how far to get there from where keep() left him.
func pose(p: Pose, k := 1.0) -> void:
	_solve(p)
	for i in solved:
		_local[i] = (turned[over[i]].inverse() * turned[i]).normalized() if over[i] >= 0 else turned[i]
	for d in _digits:
		_local[d[1]] = Quaternion(d[2], d[3] * p.curl[d[0]])
	_hips = joints[0]
	if k < 1.0 and not _from.is_empty():
		_hips = _from_hips.lerp(_hips, k)
		for i in _local.size():
			_local[i] = _from[i].slerp(_local[i], k)
	skel.set_bone_pose_position(0, _hips)
	for i in _local.size():
		skel.set_bone_pose_rotation(i, _local[i])
	if p.paper != INF or pencil != null:
		_write(p.paper if k >= 1.0 else INF)
	if p.sextant or sextant != null:
		_sight(p.sextant and k >= 1.0)


## Puts a pencil in his right hand with its point on the paper: between the tips of his thumb and first finger,
## and over the fork between them.
func _write(paper: float) -> void:
	if pencil == null:
		pencil = _sharpened()
		add_child(pencil)
	pencil.visible = paper != INF
	if pencil.visible:
		var tips := (fingertip("thumb%d_R") + fingertip("index%d_R")) * 0.5
		var fork := (skel.get_bone_global_pose(bone.thumb1_R).origin + skel.get_bone_global_pose(bone.index1_R).origin) * 0.5 + Vector3.UP * 0.018
		var way := (tips - fork).normalized()
		pencil.transform = Transform3D(Basis(Quaternion(Vector3.DOWN, way)), tips + way * (paper - tips.y) / minf(way.y, -0.3))


## Its point is at the origin.
static func _sharpened() -> Node3D:
	var out := Node3D.new()
	for part in [["pencil_wood", "c79a62", 0.0008, 0.022, 0.0], ["pencil", "c8921f", 0.0035, 0.115, 0.022]]:     # name, colour, lower radius, length, from
		var c := CylinderMesh.new()
		c.bottom_radius = part[2]
		c.top_radius = 0.0035
		c.height = part[3]
		c.radial_segments = 6
		c.rings = 0
		var m := Geo.mat(Color(part[1]), 0.0, 0.5)
		m.resource_name = part[0]
		c.material = m
		var n := MeshInstance3D.new()
		n.mesh = c
		n.position.y = part[4] + part[3] * 0.5
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.add_child(n)
	Finish.apply([out])
	return out


## Holds the sextant up to the eye he has just been given. His hands are put to it by the pose.
func _sight(on: bool) -> void:
	if sextant == null:
		sextant = _instrument()
		add_child(sextant)
	sextant.visible = on
	sextant.transform = Transform3D(Basis(turned[bone.eye]), joints[bone.eye])


## The A-10A, near enough to know it by: a black case as big as a fist with a rubber eyepiece, a window for the
## star, the recording disc on its left side and the knob that turns the prism on its right. His eye is at the origin.
static func _instrument() -> Node3D:
	var out := Node3D.new()
	var black := Geo.mat(Color("1c1d1e"), 0.1, 0.55)
	black.resource_name = "sextant"
	var rubber := Geo.mat(Color("0d0d0d"), 0.0, 0.9)
	rubber.resource_name = "sextant_rubber"
	var bare := Geo.mat(Color("8f8c83"), 0.7, 0.4)
	bare.resource_name = "sextant_bare"
	var across := Vector3(0, 0, PI / 2)
	var parts := [Geo.box(out, Vector3(0.066, 0.092, 0.080), black, Vector3(0, 0.008, -0.088)),
		Geo.box(out, Vector3(0.034, 0.030, 0.040), black, Vector3(0, 0.064, -0.104)),
		Geo.cyl(out, 0.015, 0.018, 0.034, rubber, Vector3(0, 0, -0.034), Vector3(PI / 2, 0, 0)),
		Geo.cyl(out, 0.037, 0.037, 0.018, black, Vector3(-0.041, 0.016, -0.088), across, 24),
		Geo.cyl(out, 0.030, 0.030, 0.003, bare, Vector3(-0.0505, 0.016, -0.088), across, 24),
		Geo.cyl(out, 0.016, 0.016, 0.020, black, Vector3(0.042, 0.022, -0.100), across)]
	for part: MeshInstance3D in parts:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Finish.apply([out])
	return out


## Where a finger or thumb ends, as posed. which: "index%d_R", say.
func fingertip(which: String) -> Vector3:
	var last: int = bone[which % 3]
	return skel.get_bone_global_pose(last) * ((stands[last] - stands[bone[which % 2]]).normalized() * 0.024)


## Remembers how he is now, for pose() to start from.
func keep() -> void:
	_from = _local.duplicate()
	_from_hips = _hips


func _solve(p: Pose) -> void:
	_put(bone.hips, p.hips + p.seat * (stands[bone.hips] - hip_mid), p.seat)
	_spine(p)
	for s in 2:
		_arm(p, s)
		_leg(p, s)
	# The marks on him, for whoever wants to know where his eyes and hands came out.
	_follow(bone.eye)
	_follow(bone.grip_L)
	_follow(bone.grip_R)


func _put(i: int, at: Vector3, q: Quaternion) -> void:
	joints[i] = at
	turned[i] = q


## Carried along by the bone above it.
func _follow(i: int) -> void:
	_put(i, _joint(i), turned[over[i]])


func _joint(i: int) -> Vector3:
	return joints[over[i]] + turned[over[i]] * (stands[i] - stands[over[i]])


## The back bends as little as it can to bring the head where his eye has to be.
func _spine(p: Pose) -> void:
	var b := [bone.waist, bone.chest, bone.neck, bone.head]
	var bend := [p.seat.slerp(p.chest, 0.45), p.chest, p.chest.slerp(p.look, 0.45)]
	var at := PackedVector3Array([_joint(b[0])])
	var long := []
	for i in 3:
		var bit := stands[b[i + 1]] - stands[b[i]]
		long.append(bit.length())
		at.append(at[i] + bend[i] * bit)
	var root := at[0]
	var goal: Vector3 = p.eye - p.look * (stands[bone.eye] - stands[bone.head])
	# Lean the whole back towards it first. Left to the last joint, the neck does all the bending.
	var lean := Quaternion((at[3] - root).normalized(), (goal - root).normalized())
	for i in 3:
		at[i + 1] = root + lean * (at[i + 1] - root)
	for turn in 8:
		at[3] = goal
		for i in [2, 1, 0]:
			at[i] = at[i + 1] + (at[i] - at[i + 1]).normalized() * long[i]
		at[0] = root
		for i in 3:
			at[i + 1] = at[i] + (at[i + 1] - at[i]).normalized() * long[i]
	for i in 3:
		var was: Vector3 = (bend[i] * (stands[b[i + 1]] - stands[b[i]])).normalized()
		_put(b[i], at[i], Quaternion(was, (at[i + 1] - at[i]).normalized()) * bend[i])
	_put(b[3], at[3], p.look)


## Bends a limb to put its end at `to`, its middle joint towards `mid`. Returns where the end comes.
func _reach(limb: Array, from: Vector3, to: Vector3, mid: Vector3) -> Vector3:
	var la: float = limb[3]
	var lb: float = limb[4]
	var way := to - from
	var d := clampf(way.length(), absf(la - lb) + 0.02, (la + lb) * 0.998)
	way = way.normalized()
	var side := (mid - from).slide(way)
	side = side.normalized() if side.length_squared() > 1e-8 else way.cross(Vector3.RIGHT).normalized()
	var x := (la * la - lb * lb + d * d) / (2.0 * d)
	var joint := from + way * x + side * sqrt(maxf(la * la - x * x, 0.0))
	var end := from + way * d
	var hinge := side.cross(way)
	_put(limb[0], from, (_frame(joint - from, hinge) * limb[5]).get_rotation_quaternion())
	_put(limb[1], joint, (_frame(end - joint, hinge) * limb[6]).get_rotation_quaternion())
	return end


func _arm(p: Pose, s: int) -> void:
	var mine: Dictionary = _side[s]
	var limb: Array = limbs[s]
	var c: int = mine.collar
	var ribs: Quaternion = turned[bone.chest]
	var wrist := p.hand[s] - p.palm[s] * (stands[mine.grip] - stands[limb[2]])
	# The collarbone goes some of the way, further for a long reach.
	_put(c, _joint(c), ribs)
	var was: Vector3 = (ribs * (stands[limb[0]] - stands[c])).normalized()
	var way := wrist - _joint(limb[0])
	var far := clampf(way.length() / (limb[3] + limb[4]), 0.0, 1.0)
	turned[c] = Quaternion(was, was.slerp(way.normalized(), 0.10 + 0.32 * pow(far, 4.0))) * ribs
	joints[limb[2]] = _reach(limb, _joint(limb[0]), wrist, p.elbow[s])
	turned[limb[2]] = p.palm[s]
	_follow(mine.wrist)
	# The cloth on the forearm twists with the hand, more the nearer it is.
	var fore: Quaternion = turned[limb[1]]
	var axis := (stands[limb[2]] - stands[limb[1]]).normalized()
	var q := fore.inverse() * p.palm[s]
	var twist := Quaternion(axis.x, axis.y, axis.z, 0.0) * Vector3(q.x, q.y, q.z).dot(axis)
	twist.w = q.w
	if twist.length_squared() > 1e-6:
		turned[mine.wrist] = fore * twist.normalized()
	_between(mine.elbow, limb[0], limb[1])
	_between(mine.shoulder, c, limb[0])


func _leg(p: Pose, s: int) -> void:
	var mine: Dictionary = _side[s]
	var limb: Array = limbs[2 + s]
	var ankle := p.foot[s] + p.sole[s] * Vector3(0, stands[limb[2]].y, 0)
	joints[limb[2]] = _reach(limb, _joint(limb[0]), ankle, p.knee[s])
	turned[limb[2]] = p.sole[s]
	_follow(mine.toes)
	turned[mine.toes] = p.sole[s] * Quaternion(Vector3.RIGHT, p.toes[s])
	_between(mine.knee, limb[0], limb[1])
	_between(mine.seat, bone.hips, limb[0])


## The extra bones that keep cloth from folding flat where a limb bends: half way between two others.
func _between(i: int, a: int, b: int) -> void:
	_follow(i)
	turned[i] = turned[a].slerp(turned[b], 0.5)


## How far his right or left hand, or his eye, came out from where the pose wanted it.
func missed(p: Pose) -> Dictionary:
	return {"eye": joints[bone.eye].distance_to(p.eye), "left": joints[bone.grip_L].distance_to(p.hand[0]), "right": joints[bone.grip_R].distance_to(p.hand[1]),
		"left_foot": joints[bone.foot_L].distance_to(p.foot[0] + p.sole[0] * Vector3(0, stands[bone.foot_L].y, 0)),
		"right_foot": joints[bone.foot_R].distance_to(p.foot[1] + p.sole[1] * Vector3(0, stands[bone.foot_R].y, 0))}
