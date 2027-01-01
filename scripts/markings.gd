extends RefCounted
## The aircraft's markings, drawn apart from its metal by airframe.gdshader.
##
## Each design is a set of shapes in models/textures/markings.png: distance fields painted by
## tools/blender/textures.py (markings), which reads DESIGNS and SHAPES out of this file. Each
## placement lays one design flat on the skin, so the lettering stays sharp however close the
## camera comes. Places and sizes are the model's own sheet's, which follows 42-97385's
## markings; docs/finish.md gives the sources, and finish_check.gd holds them to those.
##
## Model axes, as on the sheet and in airframe.gdshader: x aft, y up, z to the left.

## Paints, in linear sRGB, from the Munsell notations of ANA Bulletin 157 (28 September 1943),
## under illuminant C and adapted to D65.
const INSIGNIA_WHITE := Color(0.815, 0.807, 0.739)     # ANA 601, 8.3Y 9.17/0.6
const BLACK := Color(0.0376, 0.0381, 0.0390)           # ANA 604, 3.2PB 2.28/0.1
const INSIGNIA_BLUE := Color(0.0382, 0.0438, 0.0623)   # ANA 605, 5.7PB 2.47/1.55
const ORANGE_YELLOW := Color(0.789, 0.384, 0.016)      # ANA 614, 0.5Y 7.16/11.0
const INSIGNIA_RED := Color(0.428, 0.045, 0.051)       # ANA 619, 5.2R 4.16/10.65

## Where the designs are in the atlas, in texels of a 1024 by 512 sheet: rect [x, y, w, h]
## and texels to one unit of the design. The national insignia's unit is its radius; the
## others are drawn in metres. Each channel is one paint, laid over the one before.
const ATLAS_SIZE := Vector2(1024, 512)
const DESIGNS := {
	"insignia": {"rect": [0, 0, 424, 232], "scale": 96.0},
	"fin": {"rect": [432, 0, 272, 448], "scale": 150.0},
	"codes": {"rect": [0, 240, 384, 152], "scale": 150.0},
}

## The shapes in each design, about its middle, x to the right as read and y up. textures.py
## draws them; the check reads the sizes here. The national insignia is the one adopted on 28
## June 1943, with the blue border that replaced its red one from September 1943, as Mikesh
## describes it: the bars continue the top edges of the two side points out one radius, are
## half a radius deep, and a border one eighth of a radius wide runs round the whole.
const SHAPES := {
	"insignia": {"radius": 1.0, "bar": 1.0, "depth": 0.5, "border": 0.125},
	# the group's triangle, black with a white W, then the serial and the aircraft's letter in
	# yellow. On the fin the triangle's base is 2.875 m above the model's origin.
	"fin": {
		"triangle": {"x": 0.0, "base": 0.06, "width": 1.58},
		"w": {"x": 0.0, "y": 0.45, "height": 0.62, "width": 0.66, "stroke": 0.12},
		"serial": {"text": "297385", "x": 0.0, "y": -0.25, "height": 0.36, "width": 1.70, "stroke": 0.06},
		"letter": {"text": "X", "x": 0.0, "y": -0.975, "height": 0.76, "width": 0.57, "stroke": 0.11},
	},
	# the letters are block capitals, a letter O rather than the sheet's zero; each sits in
	# its box (left and right edges, metres from the middle)
	"codes": {"text": "3O-X", "boxes": [[-1.165, -0.645], [-0.528, 0.112], [0.229, 0.529], [0.645, 1.165]], "y": 0.0, "height": 0.84, "stroke": 0.12},
}

## One placement: which design, where the point `in` of the design lies on the skin (its middle
## unless given), which way its right and up point (their cross product faces out), how many
## design units to a metre of skin, and the depth either side of `at` that the skin may lie
## within. "part" is how much of the design it shows, a half size in design units about `in`.
const PLACES := [
	{"name": "fuselage star left", "design": "insignia", "at": Vector3(1.00, -0.29, 1.0), "right": Vector3(1, 0, 0), "up": Vector3(0, 1, 0), "per_m": 1.0 / 0.533, "depth": 0.6},
	{"name": "fuselage star right", "design": "insignia", "at": Vector3(1.00, -0.29, -1.0), "right": Vector3(-1, 0, 0), "up": Vector3(0, 1, 0), "per_m": 1.0 / 0.533, "depth": 0.6},
	{"name": "codes left", "design": "codes", "at": Vector3(4.465, -0.20, 0.9), "right": Vector3(1, 0, 0), "up": Vector3(0, 1, 0), "per_m": 1.0, "depth": 0.6},
	{"name": "codes right", "design": "codes", "at": Vector3(4.465, -0.20, -0.9), "right": Vector3(-1, 0, 0), "up": Vector3(0, 1, 0), "per_m": 1.0, "depth": 0.6},
	{"name": "fin left", "design": "fin", "at": Vector3(7.84, 2.815, 0.0), "right": Vector3(1, 0, 0), "up": Vector3(0, 1, 0), "per_m": 1.0, "depth": 0.35},
	{"name": "fin right", "design": "fin", "at": Vector3(7.84, 2.815, 0.0), "right": Vector3(-1, 0, 0), "up": Vector3(0, 1, 0), "per_m": 1.0, "depth": 0.35},
	# Wing markings point forward, so they read from behind: on top, right is the aircraft's
	# right (-z); underneath, seen from below, it is the left (+z).
	{"name": "star on the left wing", "design": "insignia", "at": Vector3(-3.01, 0.44, 11.57), "right": Vector3(0, 0, -1), "up": Vector3(-1, 0, 0), "per_m": 1.0 / 0.69, "depth": 0.4},
	{"name": "star under the right wing", "design": "insignia", "at": Vector3(-3.01, 0.03, -11.57), "right": Vector3(0, 0, 1), "up": Vector3(-1, 0, 0), "per_m": 1.0 / 0.69, "depth": 0.4},
	# The fin's triangle, 1.89 m across here. The 398th's own account of its markings puts one
	# under the left wing as well, which the sheet leaves out.
	{"name": "triangle on the right wing", "design": "fin", "part": [0.82, 0.71], "in": [0.0, 0.744], "at": Vector3(-3.375, 0.42, -12.335), "right": Vector3(0, 0, -1), "up": Vector3(-1, 0, 0), "per_m": 1.58 / 1.89, "depth": 0.4},
	{"name": "triangle under the left wing", "design": "fin", "part": [0.82, 0.71], "in": [0.0, 0.744], "at": Vector3(-3.375, 0.03, 12.335), "right": Vector3(0, 0, 1), "up": Vector3(-1, 0, 0), "per_m": 1.58 / 1.89, "depth": 0.4},
]

## The paints of each design's three channels. Alpha 0 leaves a channel unused.
const PAINTS := {
	"insignia": [INSIGNIA_BLUE, INSIGNIA_WHITE, Color(0, 0, 0, 0)],
	"fin": [BLACK, INSIGNIA_WHITE, ORANGE_YELLOW],
	"codes": [BLACK, Color(0, 0, 0, 0), Color(0, 0, 0, 0)],
}


## Hands the placements to an airframe material, as the arrays airframe.gdshader reads.
static func apply(m: ShaderMaterial) -> void:
	var o := PackedVector4Array()
	var r := PackedVector4Array()
	var u := PackedVector4Array()
	var a := PackedVector4Array()
	var c0 := PackedVector4Array()
	var c1 := PackedVector4Array()
	var c2 := PackedVector4Array()
	for p in PLACES:
		var d: Dictionary = DESIGNS[p.design]
		var rect: Array = d.rect
		var half: Array = p.get("part", [rect[2] * 0.5 / d.scale - 0.02, rect[3] * 0.5 / d.scale - 0.02])
		var mid: Array = p.get("in", [0.0, 0.0])
		o.append(Vector4(p.at.x, p.at.y, p.at.z, p.per_m))
		r.append(Vector4(p.right.x, p.right.y, p.right.z, p.depth))
		u.append(Vector4(p.up.x, p.up.y, p.up.z, d.scale))
		# middle of the design in the atlas, texels to a unit, and the half size shown
		a.append(Vector4((rect[0] + rect[2] * 0.5 + mid[0] * d.scale) / ATLAS_SIZE.x, (rect[1] + rect[3] * 0.5 - mid[1] * d.scale) / ATLAS_SIZE.y, half[0], half[1]))
		var paints: Array = PAINTS[p.design]
		c0.append(_v(paints[0]))
		c1.append(_v(paints[1]))
		c2.append(_v(paints[2]))
	m.set_shader_parameter("mark_at", o)
	m.set_shader_parameter("mark_right", r)
	m.set_shader_parameter("mark_up", u)
	m.set_shader_parameter("mark_atlas", a)
	m.set_shader_parameter("mark_paint0", c0)
	m.set_shader_parameter("mark_paint1", c1)
	m.set_shader_parameter("mark_paint2", c2)
	m.set_shader_parameter("marks", load("res://models/textures/markings.png"))


static func _v(c: Color) -> Vector4:
	return Vector4(c.r, c.g, c.b, c.a)


## Where a placement puts a point of its design on the skin: x right and y up in design units.
static func to_skin(p: Dictionary, design_xy: Vector2) -> Vector3:
	var mid: Array = p.get("in", [0.0, 0.0])
	return p.at + (p.right * (design_xy.x - mid[0]) + p.up * (design_xy.y - mid[1])) / p.per_m