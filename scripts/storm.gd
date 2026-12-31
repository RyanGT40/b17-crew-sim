extends Node3D
## Draws the weather that weather.gd works out: the storm in the sky, the murk, the rain, the
## lightning and what light gets through. In steady weather it is switched off, and leaves the
## sky, sun and fog the way main.gd made them.
const SKY = preload("res://shaders/storm_sky.gdshader")
const RAIN = preload("res://shaders/rain.gdshader")
const BOX := 44.0            # as in rain.gdshader
const STREAKS := 1400
const FOG := Color("b9d3e8")

var g   # main.gd
var env: Environment
var sun: DirectionalLight3D
var _fine: Material
var _sky := ShaderMaterial.new()
var _rain := MultiMeshInstance3D.new()
var _bolt := MeshInstance3D.new()
var _slid := Vector3.ZERO
var _last := 0.0
var _seen := 0.0
var _struck := -1


func setup(world: Environment, light: DirectionalLight3D) -> void:
	env = world
	sun = light
	_fine = env.sky.sky_material
	_sky.shader = SKY
	_sky.set_shader_parameter("puffs", _puffs())
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = QuadMesh.new()
	mm.mesh.material = ShaderMaterial.new()
	mm.mesh.material.shader = RAIN
	mm.instance_count = STREAKS
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	for i in STREAKS:
		mm.set_instance_transform(i, Transform3D())
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), float(i) / STREAKS))
	_rain.multimesh = mm
	_rain.custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rain)
	var white := StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	white.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	white.cull_mode = BaseMaterial3D.CULL_DISABLED
	white.disable_fog = true
	_bolt.mesh = ImmediateMesh.new()
	_bolt.material_override = white
	_bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bolt)
	hide()


## Rounded heaps with creases between them, the way cumulus is.
static func _puffs() -> NoiseTexture3D:
	var n := FastNoiseLite.new()
	n.seed = 17
	n.noise_type = FastNoiseLite.TYPE_CELLULAR
	n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	n.cellular_jitter = 0.9
	n.frequency = 4.0 / 64.0
	n.fractal_octaves = 3
	n.fractal_gain = 0.45
	var tex := NoiseTexture3D.new()
	tex.width = 64
	tex.height = 64
	tex.depth = 64
	tex.seamless = true
	tex.invert = true
	tex.noise = n
	return tex


## At the start of every flight, and back on the title screen.
func begin(flight: Dictionary) -> void:
	visible = flight.has("front")
	env.sky.sky_material = _sky if visible else _fine
	env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL if visible else Sky.PROCESS_MODE_AUTOMATIC
	var up: Vector2 = flight.get("sun", Vector2(48, 215))   # its height, and its bearing
	sun.rotation = Vector3(-deg_to_rad(up.x), PI - deg_to_rad(up.y), 0)
	sun.visible = true
	sun.light_energy = 1.3
	_sky.set_shader_parameter("sunward", sun.basis.z)
	var bright := sun.light_color.srgb_to_linear() * sun.light_energy
	_sky.set_shader_parameter("sunlight", Vector3(bright.r, bright.g, bright.b))
	_last = 0.0
	env.fog_light_color = FOG
	env.fog_density = 0.00006
	env.fog_aerial_perspective = 0.6
	env.fog_sky_affect = 0.0 if visible else 1.0
	_struck = -1
	_bolt.hide()
	_share("storm_edge", Vector4(0, 1, -1e9, 1))
	_share("storm_eye", Vector4.ZERO)
	_share("storm_light", Vector4.ZERO)
	_share("storm_rain", 0.0)
	_share("cabin_light", Vector4(1, 0, 0, 0))


static func _share(what: String, value: Variant) -> void:
	RenderingServer.global_shader_parameter_set(what, value)


## Every frame, once the camera is placed. outside: the camera is not in the aircraft.
func draw(dt: float, cam: Camera3D, outside: bool) -> void:
	if not visible:
		return
	var w = g.weather
	var t: float = g.bomber._t
	var p := cam.global_position
	var eye := Vector2(g.ox + p.x, g.oz + p.z)
	var edge: float = w.behind(eye, t)
	var deep: float = w.depth(eye, t)
	var sight: float = w.sight(eye, p.y, t)
	var cloud: float = w.inside(eye, p.y, t)
	var glow: float = w.glow(eye, t)
	var rain: float = w.rain(eye, t) * (1.0 - 0.6 * cloud)
	var murk := 3.0 / sight
	var way := Vector2(sin(deg_to_rad(w.front.way)), -cos(deg_to_rad(w.front.way)))
	var grey := Color(0.115, 0.145, 0.185).lerp(Color(0.135, 0.155, 0.175), deep).lerp(Color(0.24, 0.26, 0.28), cloud)
	var calm := Vector3(grey.r, grey.g, grey.b)
	grey += Color(0.30, 0.34, 0.42) * glow * (0.35 + 0.65 * deep)
	_share("storm_edge", Vector4(way.x, way.y, edge, w.front.width))
	_share("storm_eye", Vector4(p.y, fposmod(eye.dot(-way.orthogonal()), 57600.0), murk, w.squall(eye, t)))
	_share("storm_light", Vector4(grey.r, grey.g, grey.b, glow))
	_share("storm_rain", rain)
	_share("cabin_light", Vector4(lerpf(1.0, 0.36, deep) + 0.8 * glow * deep, murk if outside else 0.0, 0, 0))

	# The cloud takes the sun as its edge passes over. After that the only hard light is lightning.
	var shaded := smoothstep(-300.0, 1700.0, edge)
	env.fog_density = murk
	env.fog_light_color = FOG.lerp(grey.linear_to_srgb(), smoothstep(0.0, 0.5, deep))
	env.fog_aerial_perspective = 1.0 - smoothstep(0.0, 0.5, deep)
	sun.light_energy = 1.3 * (1.0 - shaded)
	sun.visible = shaded < 0.99
	# This has the reflections and the light from the sky worked out again, which integrated
	# graphics feel. The storm is slow enough not to need it often, unless the view has jumped.
	_last -= dt
	if _last <= 0.0 or absf(edge - _seen) > 500.0:
		_last = 1.5
		_seen = edge
		_sky.set_shader_parameter("daylight", calm)

	var past: Vector3 = Vector3(g.bomber.wind.x, -7.5, g.bomber.wind.y) - g.bomber.vel
	_slid = (_slid + past * dt).posmod(BOX)
	_rain.visible = rain > 0.01
	if _rain.visible:
		_rain.position = p
		var m: ShaderMaterial = _rain.multimesh.mesh.material
		m.set_shader_parameter("slid", _slid)
		m.set_shader_parameter("streak", past * 0.014)
		m.set_shader_parameter("amount", rain)
		m.set_shader_parameter("tint", (grey * 2.6 + Color(0.05, 0.05, 0.05)).linear_to_srgb())
	_lightning(w, t, eye, sight, cam)


## Some flashes near the edge show as a bolt down to the sea.
func _lightning(w, t: float, eye: Vector2, sight: float, cam: Camera3D) -> void:
	var n := floori(t / w.SLOT)
	var f: Array = w.flash(n)
	if f.is_empty() or t < f[0] or t > f[0] + 0.45:
		_bolt.hide()
		return
	var from_eye: Vector2 = f[1] - eye
	var away := from_eye.length()
	var clear := exp(-2.0 * away / sight)
	if clear < 0.02 or away < 600.0:
		return
	if _struck != n:
		_struck = n
		var rng := RandomNumberGenerator.new()
		rng.seed = n
		var im: ImmediateMesh = _bolt.mesh
		im.clear_surfaces()
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		_fork(im, rng, Vector3(from_eye.x + cam.global_position.x, maxf(300.0, w.base(f[1], t)), from_eye.y + cam.global_position.z), 0.0, away * 0.0011, cam)
		im.surface_end()
	var since: float = t - f[0]
	_bolt.show()
	_bolt.material_override.albedo_color = Color(0.9, 0.93, 1.0, clear * f[2] * (exp(-since * 9.0) + (0.6 if since > 0.13 and since < 0.2 else 0.0)))


func _fork(im: ImmediateMesh, rng: RandomNumberGenerator, from: Vector3, to: float, wide: float, cam: Camera3D) -> void:
	var p := from
	var drop := (from.y - to) / 14.0
	while p.y > to + 1.0:
		var q := p + Vector3(rng.randfn(0, 0.55), -1.0, rng.randfn(0, 0.55)) * drop
		q.y = maxf(q.y, to)
		var side := (q - p).cross(p - cam.global_position).normalized() * wide
		for v in [p - side, p + side, q - side, q - side, p + side, q + side]:
			im.surface_add_vertex(v)
		if wide > 1.0 and rng.randf() < 0.22:
			_fork(im, rng, q, q.y * rng.randf_range(0.3, 0.8), wide * 0.4, cam)
		p = q
