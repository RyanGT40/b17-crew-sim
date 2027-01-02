extends Node3D
## The sun, clouds, rain and lightning. The rain and bolt are children of this node;
## its visibility tells the rest of the game whether there is a front. Fair-weather
## cloud draws separately, between solid scenery and the glass of the aircraft.
const Cumulus = preload("res://scripts/cumulus.gd")
const SKY = preload("res://shaders/storm_sky.gdshader")
const RAIN = preload("res://shaders/rain.gdshader")
const BOX := 44.0            # as in rain.gdshader
const STREAKS := 1400
const FOG := Color("b9d3e8")

var g   # main.gd
var env: Environment
var sun: DirectionalLight3D
var volume: ImageTexture3D
var _layer := MeshInstance3D.new()
var _cloud := ShaderMaterial.new()
var _sky := ShaderMaterial.new()
var _rain := MultiMeshInstance3D.new()
var _bolt := MeshInstance3D.new()
var _slid := Vector3.ZERO
var _last := 0.0
var _dark := false         # the sky was last lit for night,
var _hurry := 0            # and for so many more frames its reflections are worked out all at once
var _seen := 0.0
var _struck := -1


func setup(world: Environment, light: DirectionalLight3D) -> void:
	env = world
	sun = light
	var noise := _puffs()
	_sky.shader = SKY
	_sky.set_shader_parameter("puffs", noise)
	env.sky.sky_material = _sky
	env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.fog_sky_affect = 0.0
	_cloud.shader = preload("res://shaders/clouds.gdshader")
	_cloud.render_priority = -80
	_cloud.set_shader_parameter("puffs", noise)
	if DisplayServer.get_name() != "headless":
		volume = Cumulus.texture()
		_cloud.set_shader_parameter("banks", volume)
		g.ocean_mat.set_shader_parameter("banks", volume)
	var screen := QuadMesh.new()
	screen.size = Vector2(2, 2)
	_layer.mesh = screen
	_layer.material_override = _cloud
	_layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_layer.ignore_occlusion_culling = true
	_layer.extra_cull_margin = 100000.0
	_layer.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	g.add_child(_layer)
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


func set_quality(level: int) -> void:
	_cloud.set_shader_parameter("quality", level)
	env.ssao_enabled = level > 0


## At the start of every flight, and back on the title screen.
func begin(flight: Dictionary) -> void:
	visible = flight.has("front")
	g.night.begin(flight)
	if g.weather.night != _dark:
		# Spread over nine frames as usual, the new reflections would leave a flash of day on a night sea.
		_dark = g.weather.night
		env.sky.process_mode = Sky.PROCESS_MODE_QUALITY
		_hurry = 3
	_sky.set_shader_parameter("disc", 0.0 if g.weather.night else 1.0)
	_layer.visible = g.weather.cloudy()
	_last = 0.0
	_struck = -1
	_bolt.hide()
	_share("cloud_deck", Vector4.ZERO)
	_share("storm_edge", Vector4(0, 1, -1e9, 1))
	_share("storm_eye", Vector4.ZERO)
	_share("storm_light", Vector4.ZERO)
	_share("storm_rain", 0.0)
	_share("cabin_light", Vector4(1, 0, 1, 0))


static func _share(what: String, value: Variant) -> void:
	RenderingServer.global_shader_parameter_set(what, value)


## By night everything out of doors is as it is by day, and darker.
func _dim(c: Color) -> Color:
	var k: Vector3 = g.weather.light
	return Color(c.r * k.x, c.g * k.y, c.b * k.z)


## Every frame, once the camera is placed. outside: the camera is not in the aircraft.
func draw(dt: float, cam: Camera3D, outside: bool) -> void:
	var w = g.weather
	var t: float = g.bomber._t
	var p := cam.global_position
	var eye := Vector2(g.ox + p.x, g.oz + p.z)
	var air: Vector2 = w.cloud_at(eye, t)
	var toward: Vector3 = w.sunward(t, eye)
	var noon := smoothstep(0.02, 0.50, toward.y)
	var strength := lerpf(0.52, 1.0, noon)
	var edge: float = w.behind(eye, t) if visible else -1e9
	var deep: float = w.depth(eye, t)
	var cloud: float = w.overcast(eye, p.y, t)
	var glow: float = w.glow(eye, t) if visible else 0.0
	var rain: float = w.rain(eye, t) * (1.0 - 0.6 * cloud)
	# Cumulus is integrated only between the eye and the surface. Putting it in the
	# engine fog as well would fog the panel and leave a veil on exiting the cloud.
	var fine := 0.000067 * exp(-maxf(0.0, p.y) / 5500.0)
	var murk := lerpf(fine, 3.0 / w.sight(eye, p.y, t), smoothstep(0.0, 0.15, deep))
	var way: Vector2 = w._way
	var grey := Color(0.115, 0.145, 0.185).lerp(Color(0.135, 0.155, 0.175), deep).lerp(Color(0.24, 0.26, 0.28), cloud)
	grey = _dim(grey)
	var calm := Vector3(grey.r, grey.g, grey.b)
	grey += Color(0.30, 0.34, 0.42) * glow * (0.35 + 0.65 * deep)
	_share("storm_edge", Vector4(way.x, way.y, edge, w.front.get("width", 1.0)))
	_share("storm_eye", Vector4(p.y, fposmod(eye.dot(-way.orthogonal()), 57600.0), murk, w.squall(eye, t)))
	_share("storm_light", Vector4(grey.r, grey.g, grey.b, glow))
	_share("storm_rain", rain)
	_share("cloud_origin", Vector4(air.x, p.y, air.y, float(w.banks)))
	if not w.deck.is_empty():
		_share("cloud_deck", Vector4(w.deck.base, w.deck.top, w.deck.gap, 1))
		_share("cloud_gap", w.Field.CENTRE - eye)
	_share("solar", Vector4(toward.x, toward.y, toward.z, strength))

	# Shade the aircraft at its position, not at the chase camera. The sea and ground
	# get a separate projection; never dim the whole landscape when we cross a shadow.
	var pose: Transform3D = g.bomber.get_global_transform_interpolated()
	var aircraft := pose.origin + Vector3(g.ox, 0, g.oz)
	var beam: float = w.sun_beam(aircraft, toward, t)
	# The leading edge of a shadow can reach the low wing before the high one.
	var span := pose.basis.x * 15.8
	_share("wing_beam", Vector2(w.sun_beam(aircraft - span, toward, t), w.sun_beam(aircraft + span, toward, t)))
	var land := smoothstep(0.64, 0.78, g.field.height(Vector2(aircraft.x, aircraft.z)))
	var fill: float = lerpf(1.0, 0.36, deep) * lerpf(0.69, 1.0, beam) * strength * w.light.y + 0.8 * glow * deep
	_share("cabin_light", Vector4(fill, murk if outside else 0.0, beam, land))
	var shaded := smoothstep(-300.0, 1700.0, edge)
	env.fog_density = murk
	env.fog_light_color = _dim(FOG.srgb_to_linear()).linear_to_srgb().lerp(grey.linear_to_srgb(), smoothstep(0.0, 0.5, deep))
	env.fog_aerial_perspective = 1.0 - smoothstep(0.0, 0.5, deep)
	sun.basis = Basis.looking_at(-toward, Vector3.UP)
	var shine := _dim(Color("ffb67e").lerp(Color("fff1d8"), 1.0 if w.night else noon).srgb_to_linear())
	var power := maxf(shine.r, maxf(shine.g, shine.b))
	sun.light_energy = 1.3 * strength * (1.0 - shaded) * power
	sun.light_color = (shine / power).linear_to_srgb()
	sun.visible = shaded < 0.99
	if _hurry > 0:
		_hurry -= 1
		if _hurry == 0:
			env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	# Updating a local sky uniform redraws the reflection cube. Do that sparingly.
	_last -= dt
	if _last <= 0.0 or absf(edge - _seen) > 500.0:
		_last = 1.5
		_seen = edge
		_sky.set_shader_parameter("daylight", calm)
		_sky.set_shader_parameter("sunward", toward)
		var bright := shine * (1.3 * strength)
		_sky.set_shader_parameter("sunlight", Vector3(bright.r, bright.g, bright.b))
	if not visible:
		return
	var sight: float = w.sight(eye, p.y, t)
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
