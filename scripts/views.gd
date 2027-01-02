## The world round the bomber and the camera looking at it: the sky, the sun and the sea, and
## where the eye is at each seat. main.gd builds the world through this once, then places the
## camera and draws the weather every frame.
const Field = preload("res://scripts/field.gd")

var g
## The wind the sea shows, ahead of the front and behind it, and where the floating origin lies in
## each wind's frame. Worked out here in double precision and wrapped to 2 km, which every wave
## and foam pattern in ocean.gdshader divides into, so that they don't jump when the origin moves.
const WAVE_WRAP := 2000.0
var _sea_wind := Vector4(INF, 0, 0, 0)
var _wave_offset := Vector4(INF, 0, 0, 0)


func build() -> void:
	var env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_hdr_threshold = 1.3
	env.fog_enabled = true
	env.fog_light_color = Color("b9d3e8")
	env.fog_density = 0.00006
	env.fog_aerial_perspective = 0.6
	env.ssao_enabled = true
	var we = WorldEnvironment.new()
	we.environment = env
	g.add_child(we)

	var sun = DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-48), deg_to_rad(-35), 0)
	sun.light_energy = 1.3
	sun.light_color = Color("fff1d8")
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 160.0
	sun.directional_shadow_split_1 = 0.05       # 8 m: the finest shadows are for the cabin
	sun.directional_shadow_split_2 = 0.15
	sun.directional_shadow_split_3 = 0.4
	g.add_child(sun)

	g.ocean = MeshInstance3D.new()
	g.ocean.mesh = _sheet()
	g.ocean_mat = ShaderMaterial.new()
	g.ocean_mat.shader = load("res://shaders/ocean.gdshader")
	g.ocean_mat.set_shader_parameter("islands", _noise(1024, 0.004, 5, 11, false))
	g.ocean_mat.set_shader_parameter("detail", _noise(512, 0.02, 4, 5, false))
	g.ocean_mat.set_shader_parameter("waves", _noise(512, 0.03, 3, 9, true))
	g.ocean_mat.set_shader_parameter("foam", _foam())
	g.ocean.material_override = g.ocean_mat
	g.ocean.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.ocean.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	g.add_child(g.ocean)
	g.storm.g = g
	g.add_child(g.storm)
	g.storm.setup(env, sun)
	g.add_child(g.night)
	g.night.setup()


## Flat rings, fine under the bomber and wider further out. One huge square would leave the
## graphics card too little precision for depth near the camera. The shader finds its own positions.
func _sheet() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	st.add_vertex(Vector3.ZERO)
	var rings := [10.0, 25.0, 60.0, 150.0, 400.0, 1000.0, 2500.0, 7000.0, 20000.0, 60000.0]
	for r in rings:
		for i in 32:
			st.add_vertex(Vector3(cos(TAU * i / 32) * r, 0, sin(TAU * i / 32) * r))
	for i in 32:
		var j := (i + 1) % 32
		for k in [0, 1 + i, 1 + j]:
			st.add_index(k)
		for n in rings.size() - 1:
			var a := 1 + 32 * n
			for k in [a + i, a + 32 + i, a + j, a + j, a + 32 + i, a + 32 + j]:
				st.add_index(k)
	return st.commit()


## Whitecaps: noise whose values are spread evenly from 0 to 1. The sea draws foam where a value is
## above 1 - W, so the foam covers the fraction W of the water that the wind calls for.
func _foam() -> ImageTexture:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.03
	n.fractal_octaves = 3
	n.seed = 23
	var side := 512
	var raw := n.get_seamless_image(side, side).get_data()
	# Sort by value, with a fixed scatter to order equal bytes, and keep where each came from.
	var keys := PackedInt64Array()
	keys.resize(raw.size())
	for i in raw.size():
		keys[i] = ((raw[i] * 1024 + (i * 7919) % 1021) << 19) | i
	keys.sort()
	var even := PackedFloat32Array()
	even.resize(raw.size())
	for rank in keys.size():
		even[keys[rank] & 0x7FFFF] = (rank + 0.5) / keys.size()
	var image := Image.create_from_data(side, side, false, Image.FORMAT_RF, even.to_byte_array())
	image.convert(Image.FORMAT_RH)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func _noise(size: int, freq: float, octaves: int, seed_value: int, normal: bool) -> NoiseTexture2D:
	var n = FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = octaves
	n.seed = seed_value
	var t = NoiseTexture2D.new()
	t.width = size
	t.height = size
	t.seamless = true
	t.as_normal_map = normal
	if normal:
		t.bump_strength = 4.0
	t.generate_mipmaps = true
	t.noise = n
	return t


func camera(dt: float) -> void:
	var fov = 58.0
	var bt: Transform3D = g.bomber.get_global_transform_interpolated()
	RenderingServer.global_shader_parameter_set("cabin_from_world", Projection(bt.affine_inverse()))
	if g.mode != "pilot" or g.view != "cockpit":
		g.panel_focus = 0.0
	if g.outside():
		var oy = g.orb_yaw if g.started else Time.get_ticks_msec() * 0.00008 + 0.7
		var op = g.orb_pitch if g.started else 0.1
		var d = g.chase_d if g.started else 40.0
		g.cam.global_position = bt * Vector3(sin(oy) * cos(op) * d, sin(op) * d + 4.0, cos(oy) * cos(op) * d)
		g.cam.global_position.y = maxf(g.cam.global_position.y, 1.2)
		g.cam.look_at(bt * Vector3(0, 2, -3), bt.basis.y)
	elif g.optics:
		g.norden.camera(g, bt)
		return
	elif g.mode == "nav" and g.nav_drift:
		g.drift.camera(bt)
		return
	elif g.mode == "nav" and g.nav_dome:
		g.sextant.camera(bt)
		return
	elif g.mode == "gun" and g.cur == g.HATCH:
		var pivot: Node3D = g.bomber.parts.turrets.radio.pivot
		g.cam.global_transform = pivot.get_global_transform_interpolated().translated_local(g.STATIONS[g.HATCH].eye)
		fov = 30.0 if g.zoom else 68.0
	else:
		g.bomber.instruments(bt, deg_to_rad(g.compass_error()))
		g.bomber.parts.instruments.set_shader_parameter("direction", g.norden.direction)
		var lp: Vector3
		var e: Vector3
		if g.mode == "pilot":
			lp = g.STATIONS[0].cam
			if not g.dragging:
				g.cl_yaw *= 1.0 - minf(1.0, dt * 0.8)
				g.cl_pitch *= 1.0 - minf(1.0, dt * 0.8)
			# Lean past the right horn of the wheel to see the gear switch.
			g.panel_focus = lerpf(g.panel_focus, 1.0 if g.zoom else 0.0, minf(1.0, dt * 8.0))
			lp += Vector3(0.16, 0, 0.02) * g.panel_focus
			e = Vector3(g.cl_pitch, g.cl_yaw, 0) + Vector3(-0.426, -0.27, 0) * g.panel_focus
			fov = 34.0 if g.zoom else 74.0
		elif g.mode == "walk":
			var fr = Engine.get_physics_interpolation_fraction()
			if g._crew_prev.distance_to(g.crew.position) > 0.5:
				g._crew_prev = g.crew.position   # teleported to a station: don't sweep across the cabin
				g._eye_prev = g.crew.eye
			var cp = g._crew_prev.lerp(g.crew.position, fr)
			lp = Vector3(cp.x, lerpf(g._eye_prev, g.crew.eye, fr) + sin(g.crew.bob) * 0.025, cp.z)
			e = Vector3(g.crew.pitch, g.crew.yaw, 0)
			fov = 76.0
		elif g.mode == "nav":
			lp = g.STATIONS[g.NAV].cam
			e = Vector3(g.cl_pitch, g.cl_yaw, 0) if g.nav_window else Vector3(-1.02, 2.4, 0)
			fov = 31.0 if g.zoom else 57.0
		elif g.mode == "radio":
			lp = g.STATIONS[g.RADIO].cam
			e = Vector3(-0.46, 0, 0)
			fov = 53.0
		else:
			lp = g.sight(g.cur, Vector2(g.aim_pitch, g.aim_yaw))
			e = Vector3(g.aim_pitch, g.aim_yaw, 0)
			fov = 24.0 if g.zoom else 55.0
		if g.shake > 0.0:
			lp += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * g.shake * 0.04
		g.cam.global_transform = bt * Transform3D(Basis.from_euler(e), lp)
	g.cam.fov = lerpf(g.cam.fov, fov, minf(1.0, dt * 8.0))


func world(dt := 0.0) -> void:
	g.storm.draw(dt, g.cam, g.outside())
	var eye: Vector3 = g.cam.global_position
	g.night.draw(g.cam, Vector2(g.ox + eye.x, g.oz + eye.z), g.almanac_time())
	_sea()
	var bp = g.bomber.get_global_transform_interpolated().origin
	g.ocean.position = Vector3(bp.x, 0, bp.z)
	var t: float = g.bomber._t
	var sock: Vector3 = g.weather.air(Field.CENTRE, 8.0, t)
	g.field.show_wind(Vector2(sock.x, sock.z))
	var stormy: bool = g.storm.visible
	var away := Vector3(g.ox + eye.x - Field.CENTRE.x, eye.y, g.oz + eye.z - Field.CENTRE.y).length()
	g.field.show_lights(stormy and g.weather.depth(Field.CENTRE, t) > 0.15 or g.weather.night and g.here().distance_to(Field.CENTRE) < 8000.0)
	g.field.pundit(g.weather.night, t, away)


func _sea() -> void:
	var ahead: Vector2 = g.weather.calm
	var astern: Vector2 = g.weather.calm
	if not g.weather.front.is_empty():
		ahead = g.weather.front.ahead
		astern = g.weather.front.astern
	var wind := Vector4(ahead.x, ahead.y, astern.x, astern.y)
	if wind != _sea_wind:
		_sea_wind = wind
		RenderingServer.global_shader_parameter_set("sea_wind", wind)
	var offset := Vector4()
	var k := 0
	for w: Vector2 in [ahead, astern]:
		var a := w.normalized() if w.length() > 0.3 else Vector2.RIGHT
		offset[k] = fposmod(g.ox * a.x + g.oz * a.y, WAVE_WRAP)
		offset[k + 1] = fposmod(g.oz * a.x - g.ox * a.y, WAVE_WRAP)
		k += 2
	if offset != _wave_offset:
		_wave_offset = offset
		g.ocean_mat.set_shader_parameter("wave_offset", offset)
