extends Node3D
## The sky of a night flight: the stars as they stood over the North Atlantic on 13 April 1944, two
## planets and the moon. They are drawn at no distance at all, so only the clock and the aircraft's
## place on the earth move them. The sums are in almanac.gd. What the navigator measures is what is
## drawn: he brings these points into the sextant's bubble.
const Almanac = preload("res://scripts/almanac.gd")
const MAGNITUDES := {"JUPITER": -2.1, "MARS": 1.1}
const DISC := 0.26                     # the moon's radius, degrees
const GLARE := 11.0                    # and how far from it its glare can be made out
## Moonlight is sunlight, so a night is lit as a day is and then turned down by this much, more in the
## red than the blue, as it looks to the eye. Really even a full moon is some 400,000 times dimmer than
## the sun, but an eye that has been an hour in the dark makes up most of that.
const MOONLIT := Vector3(0.027, 0.036, 0.053)

var g
var _stars := MeshInstance3D.new()
var _moon := MeshInstance3D.new()


func setup() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for part in [[_stars, preload("res://shaders/stars.gdshader"), -100], [_moon, preload("res://shaders/moon.gdshader"), -99]]:
		var material := ShaderMaterial.new()
		material.shader = part[1]
		material.render_priority = part[2]      # behind the cloud, as the lamps of the field are
		part[0].material_override = material
		part[0].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part[0].ignore_occlusion_culling = true
		part[0].custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))
		add_child(part[0])
	var card := QuadMesh.new()
	card.size = Vector2(2, 2)
	_moon.mesh = card
	_moon.material_override.set_shader_parameter("reach", tan(deg_to_rad(GLARE)) / tan(deg_to_rad(DISC)))
	hide()


func begin(flight: Dictionary) -> void:
	visible = flight.get("night", false)
	RenderingServer.global_shader_parameter_set("sky_light", MOONLIT if visible else Vector3.ONE)
	if visible and _stars.mesh == null:
		_stars.mesh = _cards()


## Once the camera is placed. at: where the eye is over the earth. t: seconds after midnight, Greenwich.
func draw(cam: Camera3D, at: Vector2, t: float) -> void:
	if not visible:
		return
	var sky := Almanac.frame(at, t)
	_stars.global_transform = Transform3D(sky, cam.global_position)
	var way := sky * Almanac.toward("MOON", t)
	var up := (sky.y - way * sky.y.dot(way)).normalized()     # the moon's north, near enough
	var wide := tan(deg_to_rad(GLARE))
	_moon.global_transform = Transform3D(Basis(way.cross(up) * wide, up * wide, -way), cam.global_position + way)
	_moon.material_override.set_shader_parameter("sunward", sky * Almanac.toward("SUN"))


## Two triangles for each star. A star has no size, so its card is laid out in pixels by the shader:
## VERTEX is the way to it, UV the corner, UV2 its magnitude and how much it twinkles.
static func _cards() -> ArrayMesh:
	var all := Almanac.catalogue().duplicate()
	for planet in Almanac.PLANETS:
		var p: Vector2 = Almanac.PLANETS[planet]
		all.append([p.x, p.y, MAGNITUDES[planet], 0.8 if planet == "JUPITER" else 1.5, true])
	var ways := PackedVector3Array()
	var corners := PackedVector2Array()
	var looks := PackedVector2Array()
	var tints := PackedColorArray()
	var order := PackedInt32Array()
	for star in all:
		var k := ways.size()
		for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			ways.append(Almanac.way(star[0], star[1]))
			corners.append(corner)
			looks.append(Vector2(star[2], 0.0 if star.size() > 4 else 1.0))   # a planet shines steadily
			tints.append(_tint(star[3]))
		for i in [0, 1, 2, 0, 2, 3]:
			order.append(k + i)
	var parts := []
	parts.resize(Mesh.ARRAY_MAX)
	parts[Mesh.ARRAY_VERTEX] = ways
	parts[Mesh.ARRAY_TEX_UV] = corners
	parts[Mesh.ARRAY_TEX_UV2] = looks
	parts[Mesh.ARRAY_COLOR] = tints
	parts[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)
	return mesh


## A star's colour from its B-V: blue-white below nothing, yellow like the sun at 0.65, orange past 1.2.
## Paler than the figures would make it, as stars look to the eye.
static func _tint(colour: float) -> Color:
	var cool := Color(0.78, 0.87, 1.0).lerp(Color(1.0, 0.98, 0.94), smoothstep(-0.25, 0.55, colour))
	return cool.lerp(Color(1.0, 0.76, 0.54), smoothstep(0.55, 1.75, colour))
