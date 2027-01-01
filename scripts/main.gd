extends Node3D
## Game root: world, camera, input, crew stations, avatars and game flow.
## Networking lives in net.gd (child node "Net"); this script calls into it.
##
## The simulation runs in _physics_process at a fixed 60 ticks a second. Godot's physics
## interpolation draws moving nodes smoothly between ticks; the camera, ocean, clouds and
## tracers are placed every frame in _process from the interpolated bomber.
##
## Command-line options (after `--`):
##   --tour, --tour=host, --tour=client   scripted runs that save screenshots to _shots/
##   --join=ADDRESS                       join address for the client tour (default 127.0.0.1)
##   --name=NAME                          crew name shown above your head
##   --quality=low|medium|high|ultra       local graphics preset for this run
##   --lag=MS                             delay every incoming network message (testing)
##   --norewind                           turn off lag compensation (testing)

const Geo = preload("res://scripts/geo.gd")
const Model = preload("res://scripts/b17_model.gd")
const BomberScript = preload("res://scripts/bomber.gd")
const Cockpit = preload("res://scripts/cockpit.gd")
const Norden = preload("res://scripts/norden.gd")
const Navigation = preload("res://scripts/navigation.gd")
const Desk = preload("res://scripts/nav_desk.gd")
const Tutorial = preload("res://scripts/nav_tutorial.gd")
const Radio = preload("res://scripts/radio.gd")
const RadioDesk = preload("res://scripts/radio_desk.gd")
const Flights = preload("res://scripts/flights.gd")
const Field = preload("res://scripts/field.gd")
const Landing = preload("res://scripts/landing.gd")
const Weather = preload("res://scripts/weather.gd")
const Storm = preload("res://scripts/storm.gd")
const Mission = preload("res://scripts/mission.gd")
const Dinghy = preload("res://scripts/dinghy.gd")
const Orders = preload("res://scripts/orders.gd")
const Sticks = preload("res://scripts/sticks.gd")
const Seats = preload("res://scripts/seats.gd")
const Glyphs = preload("res://scripts/glyphs.gd")
const Guide = preload("res://scripts/guide.gd")
const CrewScript = preload("res://scripts/crew.gd")
const CombatScript = preload("res://scripts/combat.gd")
const FxScript = preload("res://scripts/fx.gd")
const HudScript = preload("res://scripts/hud.gd")
const NetScript = preload("res://scripts/net.gd")

## The interior proxy sits here, far below the ocean, where nothing else has collision.
const PROXY_ORIGIN := Vector3(0, -6000, 0)

## Crew stations of the B-17G. x/z: where you stand to take it; exit: where you stand
## after leaving; cam: sight position in aircraft space; yaw/pitch limits: the gun's arc.
## Stations with an "eye" look along the gun itself: cam is then the point the gun turns
## about, and eye is where the head sits behind it (x right, y up, z back). See sight().
## inside: his head is in the turret, not under the cabin's roof. curled: there's no room to stand
## in it, so crewmates see only his head.
var STATIONS = [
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
const POINTER := 77      # the device number on clicks made with the gamepad
const POINTED := ["title", "lost", "chart", "radio"]   # seats worked with a pointer

## Which station fires each gun mount. On the B-17 every gun is manned directly.
const TURRET_ORDER := {"chin": [1], "top": [2], "ball": [3], "waistL": [4], "waistR": [5], "tail": [6], "radio": [HATCH]}

## Walkable cabin, nose to tail: [z0, z1, floor at z0, floor at z1, half width, ceiling at z0,
## ceiling at z1]. Measured from the model's cabin; the waist deck and radio room floor come
## from models/interior. tools/blender/hull.py reads this table, LINTELS, LANE and STATIONS.
var SEGS = [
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
var LINTELS = [[-5.50, 1.00], [-3.96, 0.80], [-0.82, 0.62], [7.61, 0.46]]
const DUCK := 0.45
## The way through on foot, [z, x]: down the middle, but round the ball turret's column and guard.
var LANE = [[-9.70, 0.0], [-0.62, 0.0], [-0.36, 0.40], [0.18, 0.40], [0.72, 0.0], [9.40, 0.0]]

var bomber
var crew
var combat
var fx
var hud
var net
var cam: Camera3D
var proxy: Node3D
var ocean: MeshInstance3D
var ocean_mat: ShaderMaterial

var started := false
var dead := false
var mode := "walk"      # pilot | walk | gun | nav | radio
var nav_window := false
var view := "chase"     # chase | cockpit (pilot only)
var cur := 0            # this player's station when not walking
var near := -1
var zone := ""
var my_name := "Crew"

## Shared crew-station state (the host owns `owners`; aim/fire come from each gunner).
var owners = _per_station(0)
var st_aim = _per_station(Vector2.ZERO)
var st_fire = _per_station(false)
var _fire_t = _per_station(0.0)
var _aim_t := 0.0
var avatars = {}

var aim_yaw := 0.0
var aim_pitch := 0.0
var cl_yaw := 0.0
var cl_pitch := 0.0
var panel_focus := 0.0
var cockpit = Cockpit.new()
var norden = Norden.new()
var nav = Navigation.new()
var desk
var lesson = Tutorial.new()
var radio = Radio.new()
var radio_desk = RadioDesk.new()
var optics := false  # local view, never another station
var orb_yaw := 0.0
var orb_pitch := 0.12
var chase_d := 48.0
var dragging := false
var firing := false
var zoom := false
var shake := 0.0
var hurt := 0.0         # the red flash when the bomber is hit
var ammo = _per_station(0)
var msg_text := ""
var msg_t := 0.0
var ox := 0.0
var oz := 0.0

var intro: Control
var status: Label
var ip_edit: LineEdit
var picker: OptionButton
var about: Label
var controls: Control
var _control_rows := {}
var flying := "cruise"      # the flight in progress, a key of Flights.LIST
var chosen := "cruise"      # the one picked on the title screen
var field = Field.new()
var landing = Landing.new()
var weather = Weather.new()
var storm = Storm.new()
var mission = Mission.new()
var dinghy = Dinghy.new()
var orders = Orders.new()
var sticks = Sticks.new()
var glyphs = Glyphs.new()
var guide = Guide.new()
var pointer := Vector2.INF
var devices: Label
var _pad_zoom := false
var real_mouse := true     # the checks turn it off, so a hand on the desk can't disturb them
var _warped := 0           # when the gamepad last moved the pointer
var _nudge := 0.0          # how far the mouse itself has just been moved
var _clicked := {}         # the gamepad controls that are holding a mouse button down
var _wheel_t := 0.0
var report := PackedStringArray()
var report_t := 0.0
var _pull := 0.0
var _was_down := false
var _sink := 0.0
var _quit_t := 0.0
var _rumble := 0.0
var over: Control
var over_text: Label
var over_btn: Button

var _eng_pb: AudioStreamGeneratorPlayback
var _gun: AudioStreamPlayer
var _phase = [0.0, 0.0, 0.0, 0.0]
var _lp := 0.0
var _boom := 0.0

var tour := ""
var _tour_t := 0.0
var _tour_i := 0
var _tour_walk := false
var _tour_log := 0.0
var _tour_input := Vector4.ZERO
var _tour_spawn := false
var _tour_aim := false
var _tour_pick := 0.0
var _tour_saves: Array[int] = []
var _force_chase := false
var _crew_prev := Vector3.ZERO
var _eye_prev := 0.0


func _per_station(initial) -> Array:
	var values := []
	values.resize(STATIONS.size())
	values.fill(initial)
	return values


func _load_guns() -> void:
	for i in STATIONS.size():
		ammo[i] = 1500 if STATIONS[i].has("yaw") else 0
	ammo[HATCH] = 300
	st_aim[HATCH] = Vector2(Model.HATCH_REST, PI)
	st_fire[HATCH] = false


func _ready() -> void:
	_load_guns()
	for a in OS.get_cmdline_user_args():
		if a == "--tour":
			tour = "solo"
		elif a.begins_with("--tour="):
			tour = a.substr(7)
		elif a.begins_with("--name="):
			my_name = a.substr(7)
	net = NetScript.new()
	net.name = "Net"
	net.g = self
	add_child(net)
	_build_world()
	bomber = BomberScript.new()
	add_child(bomber)
	bomber.surface = field.surface
	add_child(field)
	field.setup(ocean_mat)
	landing.g = self
	mission.g = self
	dinghy.g = self
	add_child(dinghy)
	_move_origin()
	fx = FxScript.new()
	fx.banks = storm.volume
	add_child(fx)
	combat = CombatScript.new()
	combat.g = self
	add_child(combat)
	_build_proxy()
	cam = Camera3D.new()
	cam.near = 0.05
	cam.far = 42000.0
	cam.fov = 58.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # placed every frame
	add_child(cam)
	cam.make_current()
	weather.set_up(flight())
	storm.begin(flight())
	glyphs.g = self
	guide.g = self
	var layer = CanvasLayer.new()
	add_child(layer)
	hud = HudScript.new()
	hud.g = self
	hud.visible = false
	layer.add_child(hud)
	desk = Desk.new()
	desk.g = self
	hud.add_child(desk)
	radio_desk.g = self
	hud.add_child(radio_desk)
	hud.add_child(hud.sheet)
	lesson.g = self
	hud.add_child(lesson)
	orders.g = self
	hud.add_child(orders)
	_build_menus(layer)
	layer.add_child(guide)
	_audio_setup()
	if tour != "":
		intro.get_child(0).position.y = 110


# --- world -----------------------------------------------------------------------

func _build_world() -> void:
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
	add_child(we)

	var sun = DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-48), deg_to_rad(-35), 0)
	sun.light_energy = 1.3
	sun.light_color = Color("fff1d8")
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 160.0
	sun.directional_shadow_split_1 = 0.05       # 8 m: the finest shadows are for the cabin
	sun.directional_shadow_split_2 = 0.15
	sun.directional_shadow_split_3 = 0.4
	add_child(sun)

	ocean = MeshInstance3D.new()
	ocean.mesh = _sheet()
	ocean_mat = ShaderMaterial.new()
	ocean_mat.shader = load("res://shaders/ocean.gdshader")
	ocean_mat.set_shader_parameter("islands", _noise(1024, 0.004, 5, 11, false))
	ocean_mat.set_shader_parameter("detail", _noise(512, 0.02, 4, 5, false))
	ocean_mat.set_shader_parameter("waves", _noise(512, 0.03, 3, 9, true))
	ocean_mat.set_shader_parameter("foam", _foam())
	ocean.material_override = ocean_mat
	ocean.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ocean.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(ocean)
	storm.g = self
	add_child(storm)
	storm.setup(env, sun)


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


func _build_proxy() -> void:
	proxy = Node3D.new()
	proxy.position = PROXY_ORIGIN
	add_child(proxy)
	var body = StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	proxy.add_child(body)
	for s in SEGS:
		var dz = s[1] - s[0]
		var dy = s[3] - s[2]
		var zm = (s[0] + s[1]) / 2.0
		var ym = (s[2] + s[3]) / 2.0
		var hw = s[4]
		var th = 0.2 if absf(dy) > 0.01 else 1.0
		var rb = Basis(Vector3.RIGHT, -atan2(dy, dz))
		# Floor (thin and tilted on ramps) and very thick walls, so nothing leaks between segments.
		# No ceiling: there is no jumping, and in the crawlways the body is taller than the gap.
		_cbox(body, Vector3(2 * hw + 6, th, sqrt(dz * dz + dy * dy)), Transform3D(rb, Vector3(0, ym, zm) - rb.y * th / 2))
		for side in [-1.0, 1.0]:
			_cbox(body, Vector3(3, 6, dz), Transform3D(Basis(), Vector3(side * (hw + 1.5), ym + 1.0, zm)))
	for bx in bomber.parts.get("solids", []):   # props that reach into the corridors
		_cbox(body, bx.size, Transform3D(Basis(), bx.get_center()))
	_cbox(body, Vector3(10, 10, 2), Transform3D(Basis(), Vector3(0, 0, SEGS[0][0] - 1.0)))
	_cbox(body, Vector3(10, 10, 2), Transform3D(Basis(), Vector3(0, 0, SEGS[SEGS.size() - 1][1] + 1.0)))
	crew = CrewScript.new()
	proxy.add_child(crew)
	_place_at(STATIONS[0].exit, PI)


func _place_at(p: Vector2, facing: float) -> void:
	crew.place(Vector3(p.x, floor_at(p.y) + 0.45, p.y), facing)


func _cbox(body: StaticBody3D, size: Vector3, xf: Transform3D) -> void:
	var cs = CollisionShape3D.new()
	var bs = BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.transform = xf
	body.add_child(cs)


func _seg(z: float) -> Array:
	for s in SEGS:
		if z >= s[0] and z < s[1]:
			return s
	return SEGS[0] if z < SEGS[0][0] else SEGS[SEGS.size() - 1]


func floor_at(z: float) -> float:
	var s = _seg(z)
	return lerpf(s[2], s[3], clampf((z - s[0]) / (s[1] - s[0]), 0, 1))


## Room for a head at z: the lowest thing within DUCK fore or aft, so that you are already
## down when you reach a doorway. hull.py has the same sum, to check the way through.
func ceiling_at(z: float) -> float:
	var c = INF
	for q in [z - DUCK, z, z + DUCK]:
		var s = _seg(q)
		c = minf(c, lerpf(s[5], s[6], clampf((q - s[0]) / (s[1] - s[0]), 0, 1)))
	for l in LINTELS:
		if absf(z - l[0]) < DUCK:
			c = minf(c, l[1])
	return c


## Where LANE runs at z.
func lane_x(z: float) -> float:
	for i in LANE.size() - 1:
		if z <= LANE[i + 1][0]:
			return lerpf(LANE[i][1], LANE[i + 1][1], clampf((z - LANE[i][0]) / (LANE[i + 1][0] - LANE[i][0]), 0, 1))
	return LANE[LANE.size() - 1][1]


func zone_at(z: float) -> String:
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


# --- menus -----------------------------------------------------------------------

func _build_menus(layer: CanvasLayer) -> void:
	var title_font = SystemFont.new()
	title_font.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Arial"])
	title_font.font_weight = 700
	var ink = Color("15181b")
	var card = StyleBoxFlat.new()
	card.bg_color = Color("e4e7ea")
	card.border_color = Color("1f3b66")
	card.border_width_top = 6
	card.set_content_margin_all(30)
	card.set_corner_radius_all(4)

	var button = func(text: String, primary: bool, on_press: Callable) -> Button:
		var sb = StyleBoxFlat.new()
		sb.bg_color = Color("b8322a") if primary else Color("1f3b66")
		sb.set_content_margin_all(12)
		sb.set_corner_radius_all(3)
		var sh = sb.duplicate()
		sh.bg_color = sb.bg_color.lightened(0.12)
		var b = Button.new()
		b.text = text
		b.add_theme_font_override("font", title_font)
		b.add_theme_font_size_override("font_size", 20)
		for k in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(k, sb if k == "normal" else sh)
		b.add_theme_color_override("font_color", Color.WHITE)
		b.add_theme_color_override("font_hover_color", Color.WHITE)
		b.add_theme_color_override("font_pressed_color", Color.WHITE)
		b.add_theme_color_override("font_focus_color", Color.WHITE)
		b.pressed.connect(on_press)
		return b

	var label = func(text: String, size: int) -> Label:
		var l = Label.new()
		l.text = text
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(430, 0)
		l.add_theme_font_size_override("font_size", size)
		l.add_theme_color_override("font_color", ink)
		return l

	var make_card = func(title: String) -> Array:
		var root = Control.new()
		root.set_anchors_preset(Control.PRESET_FULL_RECT)
		root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(root)
		var pc = PanelContainer.new()
		pc.add_theme_stylebox_override("panel", card)
		pc.position = Vector2(64, 150)
		root.add_child(pc)
		var vb = VBoxContainer.new()
		vb.add_theme_constant_override("separation", 14)
		pc.add_child(vb)
		var t = Label.new()
		t.text = title
		t.add_theme_font_override("font", title_font)
		t.add_theme_font_size_override("font_size", 54)
		t.add_theme_color_override("font_color", Color("1f3b66"))
		vb.add_child(t)
		return [root, vb]

	var r = make_card.call("B-17 Crew Sim")
	intro = r[0]
	intro.get_child(0).position.y = 48
	var vb: VBoxContainer = r[1]
	vb.add_child(label.call("Fly the B-17, plot a course, keep radio watch or man a gun. Up to six players share one bomber. Leave your seat and walk to the next station.", 17))
	picker = OptionButton.new()
	picker.name = "Flights"
	picker.add_theme_font_size_override("font_size", 18)
	picker.custom_minimum_size = Vector2(430, 44)
	for id in Flights.LIST:
		picker.add_item(Flights.LIST[id].name)
		picker.set_item_metadata(picker.item_count - 1, id)
	picker.item_selected.connect(func(i): choose(picker.get_item_metadata(i)))
	picker.get_popup().window_input.connect(_in_list)
	picker.get_popup().about_to_popup.connect(func():
		if sticks.on_pad:   # begin at the flight already chosen
			picker.get_popup().set_focused_item.call_deferred(picker.selected))
	Input.joy_connection_changed.connect(_on_joystick)
	vb.add_child(picker)
	about = label.call("", 15)
	about.custom_minimum_size.y = 40
	vb.add_child(about)
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.add_child(button.call("Fly solo", true, func(): start_game()))
	row.add_child(button.call("Host a crew", false, _on_host))
	var graphics: Button = button.call("", false, _cycle_quality)
	graphics.name = "Graphics"
	graphics.add_theme_font_size_override("font_size", 17)
	graphics.tooltip_text = "Change cloud detail and anti-aliasing on this computer. The weather stays the same."
	row.add_child(graphics)
	_setup_quality(graphics)
	vb.add_child(row)
	var jrow = HBoxContainer.new()
	jrow.add_theme_constant_override("separation", 10)
	ip_edit = LineEdit.new()
	ip_edit.text = "127.0.0.1"
	ip_edit.placeholder_text = "Host's IP address"
	ip_edit.custom_minimum_size = Vector2(220, 44)
	ip_edit.add_theme_font_size_override("font_size", 17)
	jrow.add_child(ip_edit)
	jrow.add_child(button.call("Join a crew", false, _on_join))
	vb.add_child(jrow)
	var lrow = HBoxContainer.new()
	lrow.add_theme_constant_override("separation", 10)
	var tutorial: Button = button.call("Navigator tutorial", false, _start_lesson)
	tutorial.name = "NavigatorTutorial"
	lrow.add_child(tutorial)
	lrow.add_child(button.call("Joystick / gamepad", false, func(): _show_controls(true)))
	vb.add_child(lrow)
	status = label.call("Hosting uses UDP port %d. On a home network, players join with the host's local IP address; over the internet the host must forward that port." % net.PORT, 14)
	vb.add_child(status)

	r = make_card.call("Aircraft lost")
	over = r[0]
	over_text = label.call("", 17)
	r[1].add_child(over_text)
	over_btn = button.call("Fly again", true, func(): net.restart())
	over_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	r[1].add_child(over_btn)
	over.visible = false

	r = make_card.call("Joystick / gamepad")
	controls = r[0]
	controls.get_child(0).position.y = 48
	r[1].add_theme_constant_override("separation", 5)
	devices = label.call("", 15)
	r[1].add_child(devices)
	r[1].add_child(label.call("A gamepad works as it is: its buttons are named on screen as you play. To change a control, press Set and make the movement shown.", 15))
	for action in Sticks.LABELS:
		var line = HBoxContainer.new()
		var title = label.call(Sticks.LABELS[action], 16)
		title.custom_minimum_size = Vector2(120, 0)
		var state = label.call("", 14)
		state.custom_minimum_size = Vector2(250, 0)
		var pick: Button = button.call("Set", false, func(): sticks.learn(action))
		for k in ["normal", "hover", "pressed", "focus"]:
			var tight = pick.get_theme_stylebox(k).duplicate()
			tight.set_content_margin_all(4)
			pick.add_theme_stylebox_override(k, tight)
		pick.add_theme_font_size_override("font_size", 15)
		pick.custom_minimum_size = Vector2(60, 0)
		for node in [title, state, pick]:
			line.add_child(node)
		r[1].add_child(line)
		_control_rows[action] = state
	var crow = HBoxContainer.new()
	crow.add_theme_constant_override("separation", 10)
	crow.add_child(button.call("Done", true, func(): _show_controls(false)))
	crow.add_child(button.call("Back to defaults", false, func(): sticks.forget()))
	r[1].add_child(crow)
	controls.visible = false
	choose("cruise" if tour != "" else "runway")


func _show_controls(open: bool) -> void:
	sticks.learning = ""
	devices.text = sticks.connected()
	controls.visible = open
	intro.visible = not open


## Local only. A check or tour must never change the player's settings. Command-line overrides
## are for comparing the same flight on different hardware.
const QUALITY := ["Low", "Medium", "High", "Ultra"]
const GRAPHICS_FILE := "user://graphics.cfg"
var _graphics: Button
var _quality := 2
var _save_quality := false


func _setup_quality(button: Button) -> void:
	_graphics = button
	_save_quality = tour.is_empty() and not "-s" in OS.get_cmdline_args() and not "--script" in OS.get_cmdline_args()
	var config := ConfigFile.new()
	if _save_quality and config.load(GRAPHICS_FILE) == OK:
		var saved = config.get_value("display", "quality", "High")
		if saved in QUALITY:
			_quality = QUALITY.find(saved)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--quality="):
			var name := arg.trim_prefix("--quality=").capitalize()
			if name in QUALITY:
				_quality = QUALITY.find(name)
	_apply_quality()


func _cycle_quality() -> void:
	_quality = (_quality + 1) % QUALITY.size()
	_apply_quality()
	if _save_quality:
		var config := ConfigFile.new()
		config.set_value("display", "quality", QUALITY[_quality])
		if config.save(GRAPHICS_FILE) != OK:
			status.text = "Couldn't save graphics settings. This choice lasts until you quit."


func _apply_quality() -> void:
	_graphics.text = "Graphics: " + QUALITY[_quality]
	get_viewport().msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_4X][_quality]
	storm.set_quality(_quality)


## Pick a flight by its key in Flights.LIST.
func choose(id: String) -> void:
	chosen = id
	about.text = Flights.of(id).about
	for i in picker.item_count:
		if picker.get_item_metadata(i) == id:
			picker.select(i)


func flight() -> Dictionary:
	return Flights.of(flying)


func _on_host() -> void:
	var err = net.host()
	if err != "":
		status.text = err
		return
	start_game()
	msg("Hosting · crewmates can join on port %d" % net.PORT, 4.0)


func _on_join() -> void:
	var addr = ip_edit.text.strip_edges()
	if addr == "":
		status.text = "Type the host's IP address first."
		return
	var err = net.join(addr)
	status.text = err if err != "" else "Connecting to %s…" % addr


## Waiting on the title screen also flies the bomber and moves the floating origin.
## Start every sortie over the same printed departure fix, even after a long wait.
func _departure() -> void:
	var f := flight()
	var at := Vector2.ZERO
	match f.start:
		"runway": at = Field.world(Vector2(60 - Field.LENGTH / 2, 0))
		"apron": at = Field.world(Vector2(-60, 195))
		"final": at = Field.world(Vector2(-6000 - Field.LENGTH / 2, 0))
	ox = at.x
	oz = at.y
	bomber.reset()
	bomber._t = f.get("clock", 0.0)
	_conditions()
	var yaw := -deg_to_rad(Field.HEADING)
	if f.start == "runway" or f.start == "apron":
		bomber.park_on(Vector3.ZERO, yaw + (PI if f.start == "apron" else 0.0))
	elif f.start == "final":
		bomber.position.y = 340.0
		bomber.speed = 64.0
		bomber.throttle = 0.55
		# Crabbed into the wind, so that it tracks towards the runway.
		var push: float = bomber.wind.dot(Vector2(-Field.ahead().y, Field.ahead().x))
		bomber.basis = Basis(Vector3.UP, yaw + asin(clampf(push / bomber.speed, -0.5, 0.5)))
	elif f.start == "cruise":
		bomber.position.y = f.get("height", bomber.position.y)
	if not bomber.down:
		bomber.ap_alt = bomber.position.y
		bomber.vel = bomber.flight_velocity(bomber.basis, bomber.speed)
	if f.get("cold", false):
		bomber.running = 0
	bomber.reset_physics_interpolation()
	_was_down = bomber.down   # starting on the ground is not a touchdown
	combat.spawn_t = f.get("fighters", INF)
	combat.bombs_left = f.get("bombs", combat.BOMBS)
	landing.reset(f.get("fail", false))
	mission.reset()


## What the flight sets for everyone, on every machine.
func _conditions() -> void:
	var f := flight()
	weather.set_up(f)
	bomber.weather = weather if f.has("front") else null
	bomber.wind = f.get("wind", Vector2.ZERO)
	bomber.lift = 0.0
	bomber.wet = 0.0
	bomber.load = f.get("load", 1.0)
	storm.begin(f)
	dinghy.begin(f)
	report_t = 0.0
	_was_down = bomber.down
	_move_origin()
	bomber.meet_air()


## Where the bomber is, in metres east and south of the departure point.
func here() -> Vector2:
	return Vector2(ox + bomber.position.x, oz + bomber.position.z)


func _move_origin() -> void:
	bomber.origin = Vector2(ox, oz)
	field.shift(bomber.origin)
	dinghy.shift(bomber.origin)
	ocean_mat.set_shader_parameter("origin_offset", Vector2(fposmod(ox, 24000.0), fposmod(oz, 24000.0)))
	ocean_mat.set_shader_parameter("fine_offset", Vector2(fposmod(ox, 240.0), fposmod(oz, 240.0)))
	ocean_mat.set_shader_parameter("field_centre", Field.CENTRE - bomber.origin)


func nav_time() -> int:
	var t = net.tick if net.is_host() else net.est
	return maxi(0, floori((t - nav.epoch) * net.TICK))


## Ticks since 0800, which is how the radio keeps time.
func air_tick() -> int:
	return maxi(0, int(net.tick if net.is_host() else net.est) - nav.epoch)


func heading() -> int:
	return Navigation.bearing(Vector2(-bomber.basis.z.x, -bomber.basis.z.z))


func _start_lesson() -> void:
	if net.online():
		status.text = "The tutorial is solo only. Wait for the connection to finish."
		return
	lesson.show()
	start_game("nav")
	enter_station(0)
	msg_t = 0.0


## Solo or host: start in the pilot seat. id: a flight other than the one on the title screen.
func start_game(id := "") -> void:
	started = true
	dead = false
	intro.visible = false
	hud.visible = true
	orb_yaw = 0.0
	orb_pitch = 0.12
	flying = id if id != "" else chosen
	radio.reset(flight().get("radio", false), flight().get("nets", Radio.NETS))
	_departure()
	nav.reset(net.tick, flight().start != "cruise")
	_load_guns()
	owners.fill(0)
	owners[0] = net.me()
	cur = 0
	mode = "pilot"
	view = "chase"
	if radio.exercise:
		msg("Radio watch · {leave} leaves the seat", 4.0)
	elif flight().start != "cruise":
		view = "cockpit"
		msg({"runway": "Lined up at Sable", "apron": "On the apron at Sable", "final": "On the approach to Sable"}[flight().start], 3.0)
	else:
		msg("In cruise · {view} for the cockpit", 2.5)
	if flight().has("orders"):
		orders.open()


func on_connected() -> void:
	status.text = "Connected · boarding…"


## Client: the host has accepted us. Start on foot behind the pilots.
func join_game(is_dead: bool) -> void:
	started = true
	intro.visible = false
	hud.visible = true
	mode = "walk"
	cur = 0
	_conditions()
	_place_at(STATIONS[0].exit, PI)
	msg("You've joined the crew", 2.5)
	if flight().has("orders"):
		orders.open()
	if is_dead:
		show_lost("The aircraft is down.", combat.kills)


func on_net_lost(text: String) -> void:
	_return_to_title()
	status.text = text


func _return_to_title() -> void:
	lesson.hide()
	desk.hide()
	nav_window = false
	nav.reset(0)
	radio.reset()
	radio_desk.hide()
	_reset_sight()
	cockpit.grabbing = false
	net.leave()
	for id in avatars.keys():
		remove_avatar(id)
	started = false
	dead = false
	combat.reset()
	orders.hide()
	flying = "cruise"
	bomber.reset()
	_conditions()
	owners.fill(0)
	st_fire.fill(false)
	mode = "walk"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.visible = false
	over.visible = false
	intro.visible = true


func restart(epoch := -1) -> void:
	_reset_sight()
	combat.reset()
	if net.is_host():
		_departure()
	else:
		_conditions()
	nav.reset(net.tick if epoch < 0 else epoch, flight().start != "cruise")
	radio.reset(radio.exercise, flight().get("nets", Radio.NETS))
	if mode == "nav":
		_set_window(false)
	_load_guns()
	dead = false
	over.visible = false
	hud.visible = true
	msg("Back in the air" if flight().start in ["cruise", "final"] else "Ready to go again", 2.0)


func show_lost(text: String, kills: int) -> void:
	dead = true
	near = -1     # no seat to take, and no prompt for one
	msg_t = 0.0
	radio_desk.hide()
	_reset_sight()
	cockpit.grabbing = false
	firing = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	over_text.text = text + "\nFighters downed: %d." % kills
	if not net.is_host():
		over_text.text += "\nWaiting for the host to fly again."
	over_btn.visible = net.is_host()
	over.visible = true


# --- stations --------------------------------------------------------------------

## Use aircraft-local walking coordinates, never the camera (or the smoothed avatar).
func in_reach(i: int, pos: Vector3, slack := 0.0) -> bool:
	if i < 0 or i >= STATIONS.size():
		return false
	var st = STATIONS[i]
	# The pilot's exit is just ahead of the top turret. Step up to its ladder first.
	var reach = 0.41 if i == 2 else 0.72
	return Vector2(pos.x - st.x, pos.z - st.z).length() <= reach + slack


func take_station(i: int) -> void:
	if not started or dead or mode != "walk" or not in_reach(i, crew.position):
		return
	if owners[i] != 0 and owners[i] != net.me():
		station_denied(i)
		return
	net.request_station(i)


func station_denied(i: int) -> void:
	if owners[i] != 0:
		msg("A crewmate is at the %s" % STATIONS[i].name.to_lower())
	else:
		msg("Step closer to the " + STATIONS[i].name.to_lower())


## Called once the host has given us the station.
func enter_station(i: int) -> void:
	near = -1
	zoom = false
	dragging = false
	cur = i
	var s = STATIONS[i]
	if i == 0:
		mode = "pilot"
		view = "cockpit"
		cl_yaw = 0.0
		cl_pitch = 0.0
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		msg("You have the controls")
	elif i == NAV:
		mode = "nav"
		desk.fresh.clear()
		desk.cancel()
		_set_window(false)
		msg_t = 0.0
	elif i == RADIO:
		mode = "radio"
		radio_desk.open()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		msg_t = 0.0
	else:
		mode = "gun"
		aim_yaw = s.yaw
		aim_pitch = Model.HATCH_REST if i == HATCH else clampf(0.08, s.pmin, s.pmax)
		st_aim[i] = Vector2(aim_pitch, aim_yaw)
		msg(s.name)


func _set_window(open: bool) -> void:
	if open and (desk.down.is_finite() or desk.pan.is_finite()):
		desk.cancel()   # the table won't get the button release at the window
	nav_window = open
	desk.refresh()
	cl_pitch = -0.36
	cl_yaw = 1.15
	dragging = false
	zoom = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if open else Input.MOUSE_MODE_VISIBLE


func leave_station() -> void:
	if mode == "walk":
		return
	if optics:
		_set_optics(false)
	if mode == "pilot":
		cockpit.grabbing = false
		msg("Brakes on" if bomber.down else "Autopilot engaged · holding %d ft" % roundi(bomber.position.y / 0.3048))
	if mode == "gun":
		st_fire[cur] = false
	if mode == "nav":
		nav_window = false
		desk.cancel()
		desk.hide()
	if mode in ["nav", "radio"]:
		radio_desk.send(false)
		radio_desk.hide()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	firing = false
	zoom = false
	dragging = false
	mode = "walk"
	net.release_station()
	_place_at(STATIONS[cur].exit, PI if cur <= 2 or cur in [NAV, RADIO] else 0.0)


func turret_station(id: String) -> int:
	for s in TURRET_ORDER[id]:
		if owners[s] != 0:
			return s
	return -1


func turrets_of(s: int) -> Array:
	var out = []
	for id in TURRET_ORDER:
		if turret_station(id) == s:
			out.append(id)
	return out


# --- crew avatars ----------------------------------------------------------------

func pack_crew() -> Array:
	return [-1 if mode == "walk" else cur, crew.position.x, crew.position.y - 0.4, crew.eye, crew.position.z, crew.yaw, my_name]


func update_avatar(id: int, s: Array) -> void:
	if not avatars.has(id):
		avatars[id] = _make_avatar()
	var a = avatars[id]
	a.label.text = s[6]
	var st: int = s[0]
	if st < 0:
		a.tpos = Vector3(s[1], s[2], s[4])
		a.tyaw = s[5]
		a.thead = Vector3(0, s[3] - s[2], 0)
	else:
		var S = STATIONS[st]
		var fl = floor_at(S.z)
		var c = sight(st, st_aim[st] if S.has("yaw") else Vector2.ZERO)
		a.tyaw = 0.0
		if S.get("curled", false):   # up in a ball in the turret: only the head shows
			a.tpos = c
			a.thead = Vector3.ZERO
		elif st == NAV:   # sit just forward of the port table, leaning over its corner
			a.tpos = Vector3(-0.37, fl, -9.44)
			a.tyaw = PI / 2
			a.thead = Basis(Vector3.UP, a.tyaw).inverse() * (c - a.tpos)
		elif st == RADIO:
			a.tpos = Vector3(-0.60, fl + 0.43, -2.82)
			a.thead = c - a.tpos
		elif st == HATCH:
			a.tyaw = PI
			a.tpos = Vector3(0, fl, -2.13)
			a.thead = Basis(Vector3.UP, PI) * (c - a.tpos)
		else:
			a.tpos = Vector3(S.x, fl, S.z)
			a.thead = Vector3((c.x - S.x) * 0.5, maxf(c.y - fl, 1.0), (c.z - S.z) * 0.4)
	a.body.visible = st < 0 or not STATIONS[st].get("curled", false)
	a.station = st
	a.name = s[6]


func _make_avatar() -> Dictionary:
	var root = Node3D.new()
	bomber.add_child(root)
	var body = Geo.add_mesh(root, CapsuleMesh.new(), Geo.mat(Color("5a3b26"), 0.0, 0.8))
	body.mesh.radius = 0.2
	body.mesh.height = 1.3
	var head = Geo.sphere(root, 0.13, Geo.mat(Color("c9a27e"), 0.0, 0.7), Vector3.ZERO, 16)
	Geo.box(head, Vector3(0.3, 0.1, 0.3), Geo.mat(Color("3d2a1c"), 0.0, 0.8), Vector3(0, 0.08, 0))   # flying cap
	var l = Label3D.new()
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.0007
	l.font_size = 30
	l.outline_size = 8
	l.modulate = Color(1, 1, 1)
	root.add_child(l)
	root.reset_physics_interpolation()
	return {"root": root, "body": body, "head": head, "label": l, "tpos": Vector3(0, -0.07, -6.6), "tyaw": 0.0,
		"thead": Vector3(0, 1.5, 0), "station": -1, "name": ""}


func _update_avatars(dt: float) -> void:
	var k = minf(1.0, dt * 12.0)
	for id in avatars:
		var a = avatars[id]
		var r: Node3D = a.root
		r.position = r.position.lerp(a.tpos, k)
		r.rotation.y = lerp_angle(r.rotation.y, a.tyaw, k)
		var h: Vector3 = a.head.position.lerp(a.thead, k)
		a.head.position = h
		a.body.position = Vector3(h.x * 0.5, h.y * 0.47, h.z * 0.5)
		a.body.scale = Vector3(0.82 if a.station == NAV else 1.0, clampf(h.y / 1.5, 0.45, 1.6), 1)
		a.label.position = h + Vector3(0, 0.32, 0)


func remove_avatar(id: int) -> void:
	if avatars.has(id):
		avatars[id].root.queue_free()
		avatars.erase(id)


func crew_map() -> Array:
	var out = []
	for id in avatars:
		var a = avatars[id]
		var p: Vector3 = a.root.transform * a.head.position
		out.append(Vector2(p.z, p.y))
	return out


# --- input -----------------------------------------------------------------------

func _k(key: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(key) else 0.0


func local_pilot_input() -> Vector4:
	if tour != "":
		return _tour_input
	var keys := _k(KEY_R) - _k(KEY_F)
	if keys != 0.0 or cockpit.grabbing:
		sticks.lever = -1.0
	var power: float = cockpit.input(bomber.throttle) if cockpit.grabbing else keys if keys != 0.0 else sticks.power(bomber.throttle)
	# A key is all or nothing, which is too much for a flare. A tap gives a third of the
	# elevator's travel; holding the key brings in the rest.
	var pull := _k(KEY_S) - _k(KEY_W)
	_pull = 0.0 if pull == 0.0 else pull * minf(1.0, maxf(0.33, absf(_pull) + 0.02) if pull * _pull >= 0.0 else 0.33)
	return Vector4(clampf(_pull + sticks.value("pitch"), -1, 1), clampf(_k(KEY_Q) - _k(KEY_E) - sticks.value("yaw"), -1, 1),
		clampf(_k(KEY_A) - _k(KEY_D) - sticks.value("roll"), -1, 1), power)


## Left and right toe brakes. Rudder held at the same time eases off the outside wheel.
func local_brakes() -> Vector2:
	if tour != "":
		return Vector2.ZERO
	var press := maxf(_k(KEY_SPACE) * 0.7, clampf(sticks.value("brake"), 0.0, 1.0))
	var yaw := clampf(_k(KEY_Q) - _k(KEY_E) - sticks.value("yaw"), -1.0, 1.0)
	return press * Vector2(1.0 - maxf(0.0, -yaw), 1.0 - maxf(0.0, yaw))


func cockpit_pick(p: Vector2) -> String:
	if mode != "pilot" or view != "cockpit" or not started or dead or _force_chase:
		return ""
	return cockpit.pick(cam, bomber.parts, p)


func _reset_sight() -> void:
	optics = false
	norden.clear()
	zoom = false
	dragging = false
	firing = false


func _set_optics(enabled: bool) -> void:
	optics = enabled
	zoom = false
	dragging = false
	firing = false
	st_fire[1] = false
	_aim_t = 0.0
	if enabled:
		norden.sweep = 0.82
		norden.drift = 0.0
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		net.request_mark(PackedFloat64Array())


func _unhandled_input(event: InputEvent) -> void:
	if orders.visible and event is InputEventMouseButton and event.pressed:
		orders.hide()
		return
	if mode == "radio" and event is InputEventKey and event.physical_keycode == KEY_SPACE and not event.echo:
		radio_desk.send(event.pressed, "space")
		return
	if mode == "radio" and event is InputEventMouse:
		if started and not dead and radio_desk.visible:
			radio_desk.mouse(event)
		return
	if mode == "nav" and not nav_window and event is InputEventMouse:
		if started and not dead:
			desk.mouse(event)
		return
	if event is InputEventMouseMotion:
		if cockpit.grabbing:
			cockpit.drag(event.relative.y, get_viewport().get_visible_rect().size.y)
		elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or dragging:
			look(event.relative)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if not started or dead:
			return
		if optics and mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
					norden.acquire(self)
				else:
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			chase_d = clampf(chase_d - 3, 22, 130)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			chase_d = clampf(chase_d + 3, 22, 130)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			zoom = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				var action = cockpit_pick(mb.position)
				if action == "throttle":
					cockpit.target = bomber.throttle
					cockpit.grabbing = true
					return
				if action != "":
					net.request_control(action)
					return
				dragging = true
				if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and mode == "gun":
					firing = true
				if mode != "pilot" and not dead:
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			else:
				cockpit.grabbing = false
				dragging = false
				firing = false
	elif event is InputEventKey and event.pressed:
		var repeat: bool = mode == "radio" and event.physical_keycode in [KEY_LEFT, KEY_RIGHT, KEY_COMMA, KEY_PERIOD]
		if not event.echo or repeat:
			_key(event.physical_keycode)


## Where the player is, as seats.gd names it.
func seat() -> String:
	if not started:
		return "title"
	if dead:
		return "lost"
	match mode:
		"pilot": return "ground" if bomber.down else "air"
		"nav": return "window" if nav_window else "chart"
		"radio": return "radio" if radio_desk.visible else "cabin"
		"gun": return "sight" if optics else "nose" if STATIONS[cur].get("bomb", false) else "gun"
	return "walk"


## Joysticks are read here, before any menu can take them for something else.
func _input(event: InputEvent) -> void:
	# The system reports a pointer we moved ourselves a little late, so don't take that for the mouse.
	if event is InputEventMouseMotion and event.device != POINTER and real_mouse and Time.get_ticks_msec() - _warped > 250:
		pointer = Vector2.INF
		_nudge += event.relative.length()
		if _nudge > 40.0:   # in use, and not just knocked
			sticks.on_pad = false
	if event is InputEventKey and event.pressed or event is InputEventMouseButton and event.pressed and event.device != POINTER:
		sticks.on_pad = false
		if guide.mode == "picture":
			guide.close()
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		get_viewport().set_input_as_handled()
		_joypad(event)


## Whatever is in front has the buttons, and the seat behind it never hears of them. What was already
## being held down when it came up can still be let go.
func _joypad(event: InputEvent) -> void:
	var assigning: bool = sticks.learning != ""
	var at := seat()
	var covered: bool = guide.mode != "" or orders.visible or controls.visible and at == "title"
	var act: String = sticks.event(event, "" if covered else at)
	_let_go(sticks.released)
	var control: String = sticks.pressed
	if assigning:
		return
	if guide.mode != "":
		if control != "":
			guide.press(control)
	elif orders.visible:
		if control != "":
			orders.hide()
	elif at == "radio" and control == "rs":   # a key to be held, not a switch
		radio_desk.send(true, "rs")
	elif at in POINTED and (control == "a" or control == "x" and at == "radio"):
		_clicked[control] = true
		_click(MOUSE_BUTTON_LEFT if control == "a" else MOUSE_BUTTON_RIGHT, true)
	elif act == "answer" and radio.notice(Radio.PILOT) != "":   # one button for both: whichever call is waiting
		perform("answer_radio")
	elif act != "":
		perform(act)


func _let_go(control: String) -> void:
	if control == "rs":
		radio_desk.send(false, "rs")
	elif _clicked.erase(control):
		_click(MOUSE_BUTTON_LEFT if control == "a" else MOUSE_BUTTON_RIGHT, false)


## The system lets go of everything on a gamepad that is unplugged, but by then it doesn't know it for one.
func _on_joystick(device: int, there: bool) -> void:
	if not there:
		for control in sticks.unplug(device):
			_let_go(control)
		if device == sticks.pad:
			radio_desk.send(false, "list")   # only a gamepad can choose it again
	devices.text = sticks.connected()


## The list of flights is a window of its own, so it gets the gamepad instead of _input() while it's open.
## It moves along with the D-pad by itself, but knows no button to choose with or to leave by.
func _in_list(event: InputEvent) -> void:
	if not (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	sticks.event(event, "")
	_let_go(sticks.released)
	var list := picker.get_popup()
	if sticks.pressed == "a" and list.get_focused_item() >= 0:
		choose(picker.get_item_metadata(list.get_focused_item()))
	if sticks.pressed in ["a", "b", "menu"]:
		list.hide()


## What a gamepad button, or a line in the list of actions, asks for. Names are in seats.gd.
func perform(name: String) -> void:
	match name:
		"menu": guide.open("list")
		"picture": guide.open("picture")
		"lean": zoom = not zoom
		"key": radio_desk.send(not radio_desk.holds("list"), "list")   # chosen from the list, it stays down until chosen again
		"flight_up", "flight_down":
			if intro.visible:
				choose(picker.get_item_metadata(posmod(picker.selected + (1 if name == "flight_down" else -1), picker.item_count)))
		"fly":
			if intro.visible and not net.online():
				start_game()
		"fly_again":
			if net.is_host():
				net.restart()
		_:
			var row := Seats.find(seat(), name)
			if not row.is_empty() and row[2] != KEY_NONE:
				_key(row[2])


func _click(which: MouseButton, on: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.device = POINTER
	ev.button_index = which
	ev.pressed = on
	ev.position = pointer if pointer.is_finite() else get_viewport().get_mouse_position()
	ev.global_position = ev.position
	get_viewport().push_input.call_deferred(ev, true)


## The gamepad's left stick moves the pointer in the menus and at the desks.
func _point(dt: float) -> void:
	var here := seat()
	var pointing: bool = here in POINTED and guide.mode == ""
	if sticks.on_pad and not pointing:
		if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	elif Input.mouse_mode == Input.MOUSE_MODE_HIDDEN:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not pointing or not sticks.on_pad or sticks.learning != "":
		return
	var area := get_viewport().get_visible_rect().size
	if not pointer.is_finite():
		pointer = get_viewport().get_mouse_position().clamp(Vector2.ZERO, area)
	var move: Vector2 = Vector2(sticks.value("move_x"), sticks.value("move_y"))
	if move != Vector2.ZERO:
		var ev := InputEventMouseMotion.new()
		ev.device = POINTER
		ev.position = (pointer + move * area.y * dt).clamp(Vector2.ZERO, area - Vector2.ONE)
		ev.global_position = ev.position
		ev.relative = ev.position - pointer
		pointer = ev.position
		get_viewport().push_input(ev, true)
		get_viewport().warp_mouse(pointer)
		_warped = Time.get_ticks_msec()
	if here == "chart":
		var slide: Vector2 = Vector2(sticks.value("look_x"), sticks.value("look_y"))
		if slide != Vector2.ZERO:
			desk.chart.pan_to(desk.chart.centre + slide * desk.chart.metres * 420.0 * dt)
		var closer: float = sticks.value("zoom")
		_wheel_t -= dt
		if absf(closer) > 0.4 and _wheel_t <= 0.0:
			_wheel_t = 0.16
			_click(MOUSE_BUTTON_WHEEL_UP if closer > 0 else MOUSE_BUTTON_WHEEL_DOWN, true)


## Once a frame: the pointer, buttons being held, zoom, and the picture on first use.
func _pad(dt: float) -> void:
	var here := seat()
	sticks.here = here
	_nudge = maxf(0.0, _nudge - 60.0 * dt)
	_point(dt)
	var act: String = sticks.wait(dt)
	if act != "":
		perform(act)
	if here in ["gun", "nose", "sight", "window"]:   # whatever was used last, or letting go of it could be missed
		var closer: bool = sticks.value("closer") > 0.4
		if closer != _pad_zoom:
			zoom = closer
			_pad_zoom = closer
	var turn: Vector2 = Vector2(sticks.value("look_x"), sticks.value("look_y"))
	if mode == "gun":
		turn += Vector2(sticks.value("move_x"), sticks.value("move_y")) * 0.22
	if turn != Vector2.ZERO and not here in POINTED:
		look(turn * Sticks.TURN * dt)
	# Show the picture once by itself, but never over someone's flying.
	if sticks.on_pad and not guide.shown and guide.mode == "" and started and not dead and tour == "" and not lesson.visible and (mode != "pilot" or bomber.parked):
		guide.open("picture")
	guide.step(dt)


func _key(k: Key) -> void:
	if k == KEY_M:
		AudioServer.set_bus_mute(0, not AudioServer.is_bus_mute(0))
		msg("Sound off" if AudioServer.is_bus_mute(0) else "Sound on", 1.5)
	elif k == KEY_ESCAPE:
		sticks.learning = ""
		guide.close()
		orders.hide()
		cockpit.grabbing = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if started and k == KEY_F10:
		if lesson.visible or dead or _quit_t > 0.0:
			_return_to_title()
		else:
			_quit_t = 3.0
			msg("Choose it again to end the flight" if sticks.on_pad else "Press F10 again to end the flight", 3.0)
		return
	if started and k == KEY_F1:
		if guide.mode == "":
			guide.open("list")
		else:
			guide.close()
		return
	if not started or dead:
		return
	if k == KEY_TAB:
		orders.toggle()
	elif k == KEY_E and mode == "walk" and near >= 0:
		if not lesson.visible or near == lesson.destination():
			take_station(near)
	elif k == KEY_X and mode != "walk":
		leave_station()
	elif k == KEY_J and mode in ["pilot", "nav"] and radio.call_id:
		net.request_radio("pilot" if mode == "pilot" else "navigator", radio.call_id)
	elif mode == "radio":
		radio_desk.key(k)
	elif k == KEY_V and mode == "nav":
		_set_window(not nav_window)
	elif mode == "nav" and (not nav_window or k == KEY_SPACE):
		desk.key(k)
	elif k == KEY_K and mode == "pilot" and nav.order != 0:
		net.request_nav("ack", Vector2.ZERO, Vector2.ZERO, nav.call_id)
	elif k == KEY_V and mode == "pilot":
		cockpit.grabbing = false
		zoom = false
		view = "cockpit" if view == "chase" else "chase"
	elif k == KEY_T and mode == "pilot":
		net.request_tower()
	elif k == KEY_ENTER and mode == "pilot" and net.is_host() and landed():
		net.restart()
	elif mode == "pilot" and Cockpit.KEYS.has(k):
		net.request_control(Cockpit.KEYS[k])
	elif k == KEY_N and mode == "gun" and cur == 1:
		_set_optics(not optics)
	elif optics and k == KEY_SPACE:
		norden.acquire(self)
	elif optics and k == KEY_C:
		net.request_mark(PackedFloat64Array())
	elif optics and k == KEY_A:
		net.request_arm()
	elif k == KEY_B and mode == "gun" and STATIONS[cur].get("bomb", false):
		if combat.bombs_left <= 0:
			msg("Bomb bay empty")
		else:
			net.request_bomb()


## Stopped after a landing: the host can start the flight over.
func landed() -> bool:
	return bomber.down and bomber._gs < 1.0 and bomber.touches > 0


func look(rel: Vector2) -> void:
	var s = 0.0022
	if optics:
		norden.adjust(rel, zoom)
	elif mode == "walk":
		crew.yaw -= rel.x * s
		crew.pitch = clampf(crew.pitch - rel.y * s, -1.35, 1.35)
	elif mode == "nav":
		cl_yaw = clampf(cl_yaw - rel.x * s, -1.5, 2.35)
		cl_pitch = clampf(cl_pitch - rel.y * s, -1.35, 1.2)
	elif mode == "gun":
		var st = STATIONS[cur]
		var k = 0.35 if zoom else 0.8
		aim_yaw = clampf(aim_yaw - rel.x * s * k, st.yaw - st.yaw_r, st.yaw + st.yaw_r)
		aim_pitch = clampf(aim_pitch - rel.y * s * k, st.pmin, st.pmax)
		if st.has("cone"):   # a mount that swings the same way in every direction
			var off = Vector2(aim_yaw - st.yaw, aim_pitch).limit_length(st.cone)
			aim_yaw = st.yaw + off.x
			aim_pitch = off.y
	elif view == "cockpit":
		if zoom:
			s *= 0.35
		cl_yaw = clampf(cl_yaw - rel.x * s, -2.3, 2.3)
		cl_pitch = clampf(cl_pitch - rel.y * s, -0.9, 0.9)
	else:
		orb_yaw -= rel.x * s * 1.5
		orb_pitch = clampf(orb_pitch + rel.y * s * 1.5, -0.5, 1.3)


# --- frame -----------------------------------------------------------------------

## Only the offline lesson can hold the flight. Walking and queued seat and
## pencil requests still run at the usual rate while the flight clock is stopped.
func _physics_process(dt: float) -> void:
	net.drain()
	if not lesson.visible:
		_tick(dt)
	elif lesson.flying():
		for i in lesson.RATE:
			_tick(dt)
	else:
		if mode == "walk":
			_walk(dt)
		bomber.animate(dt)


## One fixed simulation tick (60 a second).
func _tick(dt: float) -> void:
	_shift_origin()
	if tour != "":
		_tour(dt)
	var host = net.is_host()
	if not started:
		bomber.step(dt, Vector4.ZERO, false, true)
	elif host:
		if not dead:
			var manual = owners[0] != 0
			var inps = [[Vector4.ZERO, Vector2.ZERO]]
			if owners[0] == net.me():
				inps = [[local_pilot_input(), local_brakes()]]
			elif manual:
				inps = net.host_pilot_inputs()
			for i in inps.size():
				bomber.step(dt, inps[i][0], manual, false, i == 0, inps[i][1])
			landing.tick()
			mission.tick()
			if bomber.wreck != "":
				net.lost(bomber.wreck + mission.epilogue())
	else:
		if net.predicting():
			net.pilot_tick(local_pilot_input(), local_brakes())
		else:
			bomber.animate(dt)
		net.client_tick()
	radio.hiss = weather.interference(here(), bomber._t)
	if started and not dead:
		norden.tick(self)
		if mode == "walk":
			_walk(dt)
		if host:
			if owners[RADIO] != 0:
				net.publish_radio(radio.listen(net.tick - nav.epoch))
			combat.update_fighters(dt)
	if started and not host:
		combat.client_tick(dt)
	_guns(dt)
	combat.update_bombs(dt)
	Model.show_bombs(bomber.parts, combat.bombs_left, combat.BOMBS)
	combat.update_bullets(dt)
	_engine_fx()
	_wheel_fx(dt)
	_update_avatars(dt)
	if host:
		net.record()
	net.send()


## Every rendered frame: camera, world dressing, effects, HUD, sound.
func _process(delta: float) -> void:
	var dt = minf(delta, 0.05)
	_camera(dt)
	dinghy.draw(dt)
	combat.draw_tracers(cam)
	fx.update(dt, cam)
	_world(dt)
	shake = maxf(0.0, shake - dt * 1.5)
	hurt = maxf(0.0, hurt - dt * 1.5)
	msg_t -= dt
	report_t -= dt
	_quit_t -= dt
	_pad(dt)
	if controls.visible:
		for action in _control_rows:
			_control_rows[action].text = sticks.describe(action)
	if hud.visible:
		desk.refresh()
		if radio_desk.visible:
			radio_desk.queue_redraw()
		if lesson.visible:
			lesson.queue_redraw()
		hud.queue_redraw()
	_audio_fill()


func _walk(dt: float) -> void:
	var mv = Vector2(_k(KEY_D) - _k(KEY_A) + sticks.value("move_x"), _k(KEY_W) - _k(KEY_S) - sticks.value("move_y")).limit_length(1.0)
	if _tour_walk:   # follow LANE, whichever way we face
		mv = Vector2(0, 1)
		var ahead = crew.position.z - signf(cos(crew.yaw)) * 0.35
		crew.yaw = atan2(crew.position.x - lane_x(ahead), crew.position.z - ahead)
	crew.yaw += (_k(KEY_LEFT) - _k(KEY_RIGHT)) * dt * 2.0
	_crew_prev = crew.position
	_eye_prev = crew.eye
	crew.walk(dt, mv, ceiling_at)
	near = -1
	var best = 1.0
	for i in STATIONS.size():
		var st = STATIONS[i]
		var d = Vector2(crew.position.x - st.x, crew.position.z - st.z).length()
		if d < best and in_reach(i, crew.position):
			best = d
			near = i
	zone = zone_at(crew.position.z)


## A gunner's eye in aircraft space. aim: x pitch, y yaw.
func sight(s: int, aim: Vector2) -> Vector3:
	var st = STATIONS[s]
	if not st.has("eye"):
		return st.cam
	var facing := Basis.from_euler(Vector3(aim.x, aim.y, 0))
	if s == HATCH:
		# The ring and bead roll with the gun on its inclined track.
		return Model.hatch_mount(-facing.z).origin + Basis.looking_at(-facing.z, Model.HATCH_UP) * st.eye
	var p: Vector3 = st.cam + facing * st.eye
	if not st.get("inside", false):
		p.y = minf(p.y, ceiling_at(p.z) - 0.1)   # aiming steeply down lifts the head to the roof
	return p


func _aim_local(s: int) -> Vector3:
	var a: Vector2 = st_aim[s]
	return sight(s, a) + Basis.from_euler(Vector3(a.x, a.y, 0)) * Vector3.FORWARD * 520.0


## Low shots can hit the fin or the aerials running out to either side.
## Check the actual mount as well as the pointer while it catches up.
func hatch_masked() -> bool:
	var tr = bomber.parts.turrets.radio
	var a: Vector2 = st_aim[HATCH]
	return _in_tail_arc(a.x, a.y) or _in_tail_arc(tr.pitch, tr.yaw)


func _in_tail_arc(pitch: float, yaw: float) -> bool:
	return pitch < deg_to_rad(23) and absf(wrapf(yaw - PI, -PI, PI)) < deg_to_rad(6)


func _guns(dt: float) -> void:
	if mode == "gun" and not dead:
		var r = 260.0 * dt
		look(Vector2((_k(KEY_RIGHT) - _k(KEY_LEFT)) * r, (_k(KEY_DOWN) - _k(KEY_UP)) * r))
		st_aim[cur] = Vector2(aim_pitch, aim_yaw)
		st_fire[cur] = not optics and (firing or sticks.value("fire") > 0.4 or Input.is_physical_key_pressed(KEY_SPACE)) and ammo[cur] > 0 and not turrets_of(cur).is_empty()
		_aim_t -= dt
		if _aim_t <= 0.0:
			_aim_t = 0.049
			net.send_aim(cur, aim_pitch, aim_yaw, st_fire[cur])
	for id in bomber.parts.turrets:
		var s = -1 if dead else turret_station(id)
		if s < 0:
			bomber.idle_turret(id, dt)
		else:
			bomber.aim_turret(id, _aim_local(s), dt)
	Model.follow(bomber.parts)
	var any = false
	for s in STATIONS.size():
		if not STATIONS[s].has("yaw"):
			continue
		_fire_t[s] -= dt
		if dead or owners[s] == 0 or not st_fire[s] or _fire_t[s] > 0.0:
			continue
		if s == HATCH and (ammo[s] <= 0 or hatch_masked()):
			continue
		_fire_t[s] = 0.075
		var aw = bomber.to_global(_aim_local(s))
		var lag = net.st_lag[s] if net.is_host() else 0
		var mine = s == cur and mode == "gun"
		var remote = net.is_host() and owners[s] != net.me()
		for id in turrets_of(s):
			var m = bomber.muzzle(id)
			if s == HATCH:
				aw = m - bomber.parts.turrets.radio.pivot.global_basis.z * 520.0
			combat.fire(m, aw, bomber.vel, lag, mine, remote)
			if remote:
				net.remote_shots += 1
			fx.puff(m, bomber.vel, Color(1.0, 0.77, 0.42), 0.9, 0.0, 0.05, true)
			if (s == HATCH and net.is_host()) or (s != HATCH and mine):
				ammo[s] -= 1
		any = true
	if any and _gun:
		_gun.play()


## Host: a hostile bullet hit the bomber.
func on_bomber_hit(kind: String, lp: Vector3, wp: Vector3) -> void:
	if dead:
		return
	hit_fx(wp)
	var m = bomber.damage(kind, lp)
	if m != "":
		net.msg_all(m)
	if bomber.hp <= 0.0:
		net.lost("The airframe could not take any more.")


func hit_fx(wp: Vector3) -> void:
	fx.puff(wp, bomber.vel, Color(1, 0.88, 0.63), 1.6, 4.0, 0.15, true)
	shake = minf(1.0, shake + 0.25)
	hurt = minf(1.0, hurt + 0.25)


func _engine_fx() -> void:
	for i in 4:
		var e = bomber.eng[i]
		if e < 60 and randf() < (0.9 if e <= 0 else 0.35):
			var wp = bomber.to_global(Model.ENG_POS[i])
			fx.puff(wp, Vector3(randf_range(-2, 2), randf_range(1, 4), randf_range(-2, 2)), Color(0.12, 0.12, 0.12) if e <= 0 else Color(0.54, 0.54, 0.54), 2.5, 7.0, 2.2, false, 0.8)
			if e <= 0 and randf() < 0.4:
				fx.puff(wp, bomber.vel * 0.6, Color(1.0, 0.48, 0.12), 1.6, 2.0, 0.25, true)


## Dust and tyre smoke, and the shaking you feel through the seat, on every machine.
func _wheel_fx(dt: float) -> void:
	var on: int = field.surface(Vector2(ox + bomber.position.x, oz + bomber.position.z)) if bomber.down else 0
	if bomber.down and not _was_down and started:
		shake = minf(1.0, shake + clampf(_sink * 0.15, 0.03, 0.6))
		for i in 2:
			for n in 5:
				fx.puff(bomber.to_global(bomber.WHEELS[i]), Vector3(randf_range(-2, 2), randf_range(0.5, 3), randf_range(-2, 2)) + bomber.vel * 0.3,
					Color(0.82, 0.82, 0.80) if on == 0 else Color(0.55, 0.47, 0.33), 1.2, 6.0, 1.4, false, 0.5)
	_was_down = bomber.down
	_sink = -bomber.vel.y
	var pace: float = clampf(bomber._gs / 45.0, 0.0, 1.0) if bomber.down else 0.0
	_rumble = pace * [0.35, 0.8, 1.0, 1.0, 1.0][on]
	if pace > 0.1 and on > 0 and randf() < pace * 0.5:
		fx.puff(bomber.to_global(bomber.WHEELS[randi() % 2]), Vector3(0, 1.5, 0), Color(0.55, 0.47, 0.33), 1.5, 6.0, 1.6, false, 0.35)
	if bomber.down and bomber.harm & bomber.COLLAPSED and pace > 0.05:
		fx.puff(bomber.to_global(Vector3(randf_range(-1, 1), -1.7, -2)), bomber.vel * 0.4 + Vector3(0, 2, 0), Color(1.0, 0.65, 0.25), 0.8, 1.0, 0.25, true)
	if _rumble > 0.0:
		shake = maxf(shake, _rumble * 0.045)


## Looking at the bomber rather than out of it.
func outside() -> bool:
	return not started or dead or _force_chase or (mode == "pilot" and view == "chase")


func _camera(dt: float) -> void:
	var fov = 58.0
	var bt: Transform3D = bomber.get_global_transform_interpolated()
	RenderingServer.global_shader_parameter_set("cabin_from_world", Projection(bt.affine_inverse()))
	if mode != "pilot" or view != "cockpit":
		panel_focus = 0.0
	if outside():
		var oy = orb_yaw if started else Time.get_ticks_msec() * 0.00008 + 0.7
		var op = orb_pitch if started else 0.1
		var d = chase_d if started else 40.0
		cam.global_position = bt * Vector3(sin(oy) * cos(op) * d, sin(op) * d + 4.0, cos(oy) * cos(op) * d)
		cam.global_position.y = maxf(cam.global_position.y, 1.2)
		cam.look_at(bt * Vector3(0, 2, -3), bt.basis.y)
	elif optics:
		norden.camera(self, bt)
		return
	elif mode == "gun" and cur == HATCH:
		var pivot: Node3D = bomber.parts.turrets.radio.pivot
		cam.global_transform = pivot.get_global_transform_interpolated().translated_local(STATIONS[HATCH].eye)
		fov = 30.0 if zoom else 68.0
	else:
		bomber.instruments(bt)
		bomber.parts.instruments.set_shader_parameter("direction", norden.direction)
		var lp: Vector3
		var e: Vector3
		if mode == "pilot":
			lp = STATIONS[0].cam
			if not dragging:
				cl_yaw *= 1.0 - minf(1.0, dt * 0.8)
				cl_pitch *= 1.0 - minf(1.0, dt * 0.8)
			# Lean past the right horn of the wheel to see the gear switch.
			panel_focus = lerpf(panel_focus, 1.0 if zoom else 0.0, minf(1.0, dt * 8.0))
			lp += Vector3(0.16, 0, 0.02) * panel_focus
			e = Vector3(cl_pitch, cl_yaw, 0) + Vector3(-0.426, -0.27, 0) * panel_focus
			fov = 34.0 if zoom else 74.0
		elif mode == "walk":
			var fr = Engine.get_physics_interpolation_fraction()
			if _crew_prev.distance_to(crew.position) > 0.5:
				_crew_prev = crew.position   # teleported to a station: don't sweep across the cabin
				_eye_prev = crew.eye
			var cp = _crew_prev.lerp(crew.position, fr)
			lp = Vector3(cp.x, lerpf(_eye_prev, crew.eye, fr) + sin(crew.bob) * 0.025, cp.z)
			e = Vector3(crew.pitch, crew.yaw, 0)
			fov = 76.0
		elif mode == "nav":
			lp = STATIONS[NAV].cam
			e = Vector3(cl_pitch, cl_yaw, 0) if nav_window else Vector3(-1.02, 2.4, 0)
			fov = 31.0 if zoom else 57.0
		elif mode == "radio":
			lp = STATIONS[RADIO].cam
			e = Vector3(-0.46, 0, 0)
			fov = 53.0
		else:
			lp = sight(cur, Vector2(aim_pitch, aim_yaw))
			e = Vector3(aim_pitch, aim_yaw, 0)
			fov = 24.0 if zoom else 55.0
		if shake > 0.0:
			lp += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * shake * 0.04
		cam.global_transform = bt * Transform3D(Basis.from_euler(e), lp)
	cam.fov = lerpf(cam.fov, fov, minf(1.0, dt * 8.0))


func _world(dt := 0.0) -> void:
	storm.draw(dt, cam, outside())
	_sea()
	var bp = bomber.get_global_transform_interpolated().origin
	ocean.position = Vector3(bp.x, 0, bp.z)
	var t: float = bomber._t
	var sock: Vector3 = weather.air(Field.CENTRE, 8.0, t)
	field.show_wind(Vector2(sock.x, sock.z))
	var stormy: bool = storm.visible
	field.show_lights(stormy and weather.depth(Field.CENTRE, t) > 0.15)


## The wind the sea shows, ahead of the front and behind it, and where the floating origin lies in
## each wind's frame. Worked out here in double precision and wrapped to 2 km, which every wave
## and foam pattern in ocean.gdshader divides into, so that they don't jump when the origin moves.
const WAVE_WRAP := 2000.0
var _sea_wind := Vector4(INF, 0, 0, 0)
var _wave_offset := Vector4(INF, 0, 0, 0)


func _sea() -> void:
	var ahead: Vector2 = weather.calm
	var astern: Vector2 = weather.calm
	if not weather.front.is_empty():
		ahead = weather.front.ahead
		astern = weather.front.astern
	var wind := Vector4(ahead.x, ahead.y, astern.x, astern.y)
	if wind != _sea_wind:
		_sea_wind = wind
		RenderingServer.global_shader_parameter_set("sea_wind", wind)
	var offset := Vector4()
	var k := 0
	for w: Vector2 in [ahead, astern]:
		var a := w.normalized() if w.length() > 0.3 else Vector2.RIGHT
		offset[k] = fposmod(ox * a.x + oz * a.y, WAVE_WRAP)
		offset[k + 1] = fposmod(oz * a.x - ox * a.y, WAVE_WRAP)
		k += 2
	if offset != _wave_offset:
		_wave_offset = offset
		ocean_mat.set_shader_parameter("wave_offset", offset)


## Floating origin: keep the bomber near (0, y, 0) so 32-bit positions stay precise.
func _shift_origin() -> void:
	var d = Vector3(bomber.position.x, 0, bomber.position.z)
	if d.length() < 2000.0:
		return
	bomber.position -= d
	ox += d.x
	oz += d.z
	combat.shift(d)
	fx.shift(d)
	net.shift(d)
	bomber.reset_physics_interpolation()   # a shift is a teleport, not movement
	combat.reset_physics_interpolation()
	_move_origin()


# --- HUD text --------------------------------------------------------------------

func msg(text: String, secs := 3.0) -> void:
	msg_text = text
	msg_t = secs


func where_text() -> String:
	return "On foot" if mode == "walk" else STATIONS[cur].name


func zone_text() -> String:
	var t = ""
	if mode == "walk":
		t = zone
	elif mode == "pilot":
		t = "Chase camera" if view == "chase" else "Cockpit view"
	elif mode == "nav":
		t = "Port window" if nav_window else "Chart table"
	else:
		t = "Gun sight"
	if net.online():
		t += " · crew of %d" % (avatars.size() + 1)
	if combat.alive_count() == 0 and combat.kills == 0 and combat.spawn_t > 0 and is_finite(combat.spawn_t) and net.is_host():
		t += " · fighters in %d s" % int(ceil(combat.spawn_t))
	return t


## The line along the bottom. {names} become keys or gamepad buttons; see glyphs.gd.
func hints_text() -> String:
	if dead:
		return ("{fly_again} fly again  ·  " if net.is_host() and sticks.on_pad else "") + "{end} title screen"
	var all := ("  ·  {orders} orders" if flight().has("orders") else "") + "  ·  {menu} everything else"
	if radio.exercise and not radio.call_id and mode in ["pilot", "walk"]:
		return "{leave} leave seat  ·  walk aft through the bomb bay  ·  {take} at Radio operator  ·  copy Red Crown and pass it to the crew"
	match seat():
		"ground":
			if landed():
				return ("{again} fly it again  ·  " if net.is_host() else "") + "{tower} tower  ·  {leave} leave seat" + all
			return "{power_up}{power_down} throttles  ·  {rudder_left}{rudder_right} rudder  ·  {brakes} brakes  ·  {park} parking brake  ·  {tail_lock} tail wheel  ·  {flaps_up}{flaps_down} flaps" + all
		"air":
			return "{stick} pitch and bank  ·  {rudder_left}{rudder_right} rudder  ·  {power_up}{power_down} power  ·  {gear} gear  ·  {flaps_up}{flaps_down} flaps  ·  {view} view  ·  {lean} panel  ·  {tower} tower" + all
		"walk":
			return "{move} walk  ·  {look} look  ·  {take} take the station beside you  ·  nose forward, tail aft" + all
		"window":
			return "{look} look  ·  {zoom} lean in  ·  {window} chart  ·  {leave} leave"
		"chart":
			return "{window} look outside  ·  {leave} leave table"
		"sight":
			if norden.tracking():
				return "{arm} arm release  ·  {new_mark} new target  ·  {bomb} release by hand  ·  {zoom} magnify  ·  {norden} guns  ·  {leave} leave"
			return "{aim} moves the telescope  ·  {mark} mark  ·  {zoom} magnify  ·  {norden} guns  ·  {leave} leave"
	return "{aim} aim  ·  {fire} fire  ·  {zoom} closer  ·  {fine} fine aim" + ("  ·  {norden} Norden  ·  {bomb} release" if seat() == "nose" else "") + "  ·  {leave} leave" + all


func map_pos() -> Vector2:
	if mode == "walk":
		return Vector2(crew.position.z, crew.eye)
	return Vector2(STATIONS[cur].z, STATIONS[cur].cam.y)


## Local scene points, not chart positions. Use the same field on the host and at every seat.
func in_sight(eye: Vector3, at: Vector3) -> bool:
	var offset := Vector3(ox, 0, oz)
	return weather.transmission(eye + offset, at + offset, bomber._t) > 0.15


func nearest_text() -> String:
	var nd = INF
	for f in combat.fighters:
		if not f.dead and in_sight(cam.global_position, f.node.get_global_transform_interpolated().origin):
			nd = minf(nd, f.node.position.distance_to(bomber.position))
	return "—" if nd == INF else "%.1f km" % (nd / 1000.0)


# --- audio -----------------------------------------------------------------------

const ENG_MULT := [1.0, 1.042, 1.52, 2.02]

func _audio_setup() -> void:
	var gen = AudioStreamGenerator.new()
	gen.mix_rate = 22050
	gen.buffer_length = 0.15
	var ep = AudioStreamPlayer.new()
	ep.stream = gen
	ep.volume_db = -16.0
	add_child(ep)
	ep.play()
	_eng_pb = ep.get_stream_playback()
	var wav = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	var n = int(22050 * 0.07)
	var data = PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var v = randf_range(-1, 1) * pow(1.0 - float(i) / n, 3.0)
		data.encode_s16(i * 2, int(v * 26000))
	wav.data = data
	_gun = AudioStreamPlayer.new()
	_gun.stream = wav
	_gun.max_polyphony = 8
	_gun.volume_db = -8.0
	add_child(_gun)


func _audio_fill() -> void:
	if _eng_pb == null:
		return
	var base = 54.0 * (0.75 + bomber.throttle * 0.45) * (0.6 + bomber.engines_alive() / 4.0 * 0.4)
	var frames = _eng_pb.get_frames_available()
	var loud: float = bomber.engines_alive() / 4.0 * 0.6 + (0.4 if bomber.engines_alive() else 0.0)
	var rain := 0.0
	var thunder := 0.0
	if storm.visible:
		rain = weather.rain(here(), bomber._t) * lerpf(0.012, 0.04, clampf(bomber.speed / 85.0, 0.0, 1.0)) * (0.6 if outside() else 1.0)
		thunder = weather.thunder(here(), bomber._t) * 0.05
	var phones := PackedFloat32Array()
	if started and not dead and radio.power and (mode == "radio" or mode == "gun" and cur == HATCH):
		phones = radio.audio(air_tick(), frames)
	for i in frames:
		var s = 0.0
		for k in 4:
			_phase[k] = fmod(_phase[k] + base * ENG_MULT[k] / 22050.0, 1.0)
			s += _phase[k] * 2.0 - 1.0
		_lp += (s * 0.25 * loud - _lp) * 0.09
		if _rumble > 0.0:
			_lp += randf_range(-0.05, 0.05) * _rumble
		_boom -= _boom * 0.045
		if thunder > 0.0:
			_boom += randf_range(-thunder, thunder)
		var sound: float = _lp + _boom
		if rain > 0.0:
			sound += randf_range(-rain, rain)
		if not phones.is_empty():
			sound = sound * 0.36 + phones[i]
		_eng_pb.push_frame(Vector2(sound, sound))


# --- scripted tours (for checking the build) -------------------------------------

var TOURS = {
	"solo": [
		[0.8, "shot", "00_title"], [1.0, "solo"], [1.1, "spawn"], [2.2, "shot", "01_chase"], [2.4, "view", "cockpit"], [4.0, "shot", "02_cockpit"],
		[4.3, "leave"], [4.4, "walk", true], [6.2, "shot", "03_radio_room"], [8.6, "shot", "04_waist"], [9.25, "walk", false],
		[9.3, "yaw", PI / 2], [10.2, "shot", "05_waist_window"], [10.3, "yaw", PI], [10.4, "walk", true], [14.3, "shot", "06_tail"],
		[14.4, "walk", false], [14.6, "station", 2], [14.7, "aim", Vector2(0.04, 3.35)], [14.7, "fire", true], [16.2, "shot", "07_top"],
		[16.4, "station", 4], [16.5, "aim", Vector2(-0.25, 0.0)], [17.9, "shot", "08_left_waist_gun"],
		[18.1, "station", 6], [18.2, "aim", Vector2(-0.15, 0.0)], [19.6, "shot", "09_tail_guns"], [19.8, "fire", false],
		[19.9, "station", 1], [20.0, "aim", Vector2(-0.25, 0.0)], [20.0, "bomb"], [21.4, "shot", "10_nose"],
		[21.6, "station", 0], [21.7, "view", "chase"], [21.8, "orbit"], [23.2, "shot", "11_side"], [23.6, "quit"],
	],
	"host": [
		[0.5, "host"], [1.5, "view", "cockpit"], [2.0, "roll", 1.0], [4.0, "roll", 0.0], [5.0, "shot", "h1_cockpit"],
		[6.0, "spawn"], [8.0, "view", "chase"], [8.1, "orbit"], [9.5, "shot", "h2_chase"],
		[15.5, "leave"], [15.6, "place", Vector3(0.3, 2.31, 3.0)], [17.5, "shot", "h3_sees_gunner"],
		[23.0, "outside"], [23.2, "shot", "h4_client_flying"], [24.5, "inside"], [25.5, "quit"],
	],
	"laghost": [
		[0.5, "host"], [2.0, "leave"], [3.0, "spawnloop", true], [70.0, "quit"],
	],
	"lagclient": [
		[0.3, "join"], [3.0, "autoaim", true], [20.0, "shot", "l1_gunner"], [38.0, "autoaim", false], [38.2, "fire", false],
		[38.5, "station", 0], [39.0, "roll", 1.0], [41.5, "roll", 0.0], [43.0, "roll", -1.0], [45.0, "roll", 0.0],
		[45.5, "shot", "l2_pilot"], [47.0, "quit"],
	],
	"client": [
		[0.3, "join"], [2.5, "shot", "c1_sees_pilot"], [3.0, "yaw", PI], [3.1, "walk", true],
		[13.0, "walk", false], [13.2, "station", 3], [13.4, "fire", true], [15.0, "shot", "c2_left_gun"],
		[17.5, "fire", false], [18.2, "station", 0], [18.5, "roll", -1.0], [20.0, "roll", 0.0],
		[20.5, "shot", "c3_client_pilot"], [22.0, "quit"],
	],
}


## Only the scripted camera tests stage a walker at each stop. Remote tests must
## let a crew update reach the host before asking it to check the new position.
func _tour_station(i: int) -> void:
	leave_station()
	_place_at(Vector2(0, -6.78) if i == 0 else STATIONS[i].exit, 0.0)
	if not net.is_host():
		for frame in 6:
			await get_tree().physics_frame
	take_station(i)


func _tour(dt: float) -> void:
	_tour_t += dt
	_tour_log -= dt
	if _tour_log <= 0.0 and started:
		_tour_log = 1.0
		var roll = rad_to_deg(asin(clampf(bomber.basis.x.y, -1, 1)))
		print("%s t=%.1f abs=(%.0f, %.0f, %.0f) roll=%.0f owners=%s mode=%s cur=%d crew_z=%.2f avatars=%d fighters=%d kills=%d hp=%.1f seen_hits=%d remote_hits=%d/%d lag=%s corr=%.3f fps=%d" % [
			tour, _tour_t, ox + bomber.position.x, bomber.position.y, oz + bomber.position.z, roll, str(owners), mode, cur,
			crew.position.z, avatars.size(), combat.alive_count(), combat.kills, bomber.hp, combat.seen_hits, net.remote_hits, net.remote_shots,
			str(net.st_lag), net.corr_max, Engine.get_frames_per_second()])
		net.corr_max = 0.0
	if _tour_spawn and combat.alive_count() < 3:
		combat.spawn(500, 900)
	if _tour_aim and started and not dead:
		_tour_autoaim(dt)
	var steps: Array = TOURS[tour]
	while _tour_i < steps.size() and _tour_t >= steps[_tour_i][0]:
		var s = steps[_tour_i]
		_tour_i += 1
		match s[1]:
			"solo":
				start_game()
			"host":
				my_name = "Host"
				_on_host()
			"join":
				my_name = "Client"
				var addr = "127.0.0.1"
				for a in OS.get_cmdline_user_args():
					if a.begins_with("--join="):
						addr = a.substr(7)
				ip_edit.text = addr
				_on_join()
			"spawn":
				for i in 3:
					combat.spawn(500, 900)
			"shot":
				if DisplayServer.get_name() == "headless":
					continue
				var dir = ProjectSettings.globalize_path("res://_shots")
				DirAccess.make_dir_recursive_absolute(dir)
				# PNG compression on this tick stalls a remote pilot long enough to miss inputs.
				var frame := get_viewport().get_texture().get_image()
				var path: String = dir + "/" + s[2] + ".png"
				_tour_saves.append(WorkerThreadPool.add_task(func():
					if frame.save_png(path) != OK:
						push_error("Could not save " + path)))
				print("%s shot %s" % [tour, s[2]])
			"station":
				_tour_station(s[2])
			"leave":
				leave_station()
			"walk":
				_tour_walk = s[2]
			"yaw":
				crew.yaw = s[2]
			"place":
				leave_station()
				crew.place(Vector3(s[2].x, floor_at(s[2].z) + 0.45, s[2].z), s[2].y)
			"aim":   # pitch, and yaw from the station's own direction. Being given a station resets
				# the aim, a tick after "station" asks for it, so this has to come later than that
				aim_pitch = s[2].x
				aim_yaw = STATIONS[cur].yaw + s[2].y
			"fire":
				firing = s[2]
			"bomb":
				net.request_bomb()
			"roll":
				_tour_input.z = s[2]
			"view":
				view = s[2]
			"spawnloop":
				_tour_spawn = s[2]
			"autoaim":
				_tour_aim = s[2]
			"orbit":
				orb_yaw = 1.1
				orb_pitch = 0.25
				chase_d = 34.0
			"outside":
				_force_chase = true
				orb_yaw = 0.6
				orb_pitch = 0.15
			"inside":
				_force_chase = false
			"quit":
				for task in _tour_saves:
					WorkerThreadPool.wait_for_task_completion(task)
				get_tree().quit()


## Lag test: pick a gun station that can bear on the nearest fighter, lead it, and fire.
func _tour_autoaim(dt: float) -> void:
	var best = null
	var bd = 900.0
	for f in combat.fighters:
		if not f.dead:
			var d = f.node.position.distance_to(bomber.position)
			if d < bd:
				bd = d
				best = f
	if best == null:
		firing = false
		return
	_tour_pick -= dt
	var ld = bomber.basis.inverse() * (best.node.position - bomber.position)
	if _tour_pick <= 0.0:
		_tour_pick = 1.0
		for i in [2, 3, 4, 5, 6, 1]:
			if _arc_angles(i, ld) == Vector2.INF:
				continue
			if not (i == cur and mode == "gun") and owners[i] == 0:
				_tour_station(i)
			break
	if mode != "gun":
		return
	var sc: Vector3 = bomber.to_global(sight(cur, Vector2(aim_pitch, aim_yaw)))
	var p: Vector3 = best.node.position
	for k in 2:   # lead the target: where it will be when the bullet gets there
		var t = p.distance_to(sc) / 880.0
		p = best.node.position + (best.vel - bomber.vel) * t
	var a = _arc_angles(cur, bomber.basis.inverse() * (p - sc))
	firing = a != Vector2.INF
	if firing:
		aim_pitch = a.x
		aim_yaw = a.y


## Pitch and yaw for a direction in aircraft space, or Vector2.INF if outside station i's arc.
func _arc_angles(i: int, d: Vector3) -> Vector2:
	var st = STATIONS[i]
	if not st.has("yaw"):
		return Vector2.INF
	var yaw = atan2(-d.x, -d.z)
	var pitch = atan2(d.y, Vector2(d.x, d.z).length())
	var dy = wrapf(yaw - st.yaw, -PI, PI)
	if absf(dy) > st.yaw_r or pitch < st.pmin or pitch > st.pmax or Vector2(dy, pitch).length() > st.get("cone", INF):
		return Vector2.INF
	return Vector2(pitch, st.yaw + dy)

