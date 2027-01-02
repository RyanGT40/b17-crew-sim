extends Node3D
## Game root: the flight, the crew stations and their guns, the avatars and the game's flow.
## The world and camera are in views.gd, the menus in title.gd, input in inputs.gd, sound in
## sound.gd and the scripted tours in tours.gd; layout.gd says where the crew can stand.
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
const DriftMeter = preload("res://scripts/drift_meter.gd")
const Sextant = preload("res://scripts/sextant.gd")
const RadioCompass = preload("res://scripts/radio_compass.gd")
const Beacons = preload("res://scripts/beacons.gd")
const Tutorial = preload("res://scripts/nav_tutorial.gd")
const Radio = preload("res://scripts/radio.gd")
const RadioDesk = preload("res://scripts/radio_desk.gd")
const Flights = preload("res://scripts/flights.gd")
const Field = preload("res://scripts/field.gd")
const Landing = preload("res://scripts/landing.gd")
const Weather = preload("res://scripts/weather.gd")
const Storm = preload("res://scripts/storm.gd")
const Night = preload("res://scripts/night.gd")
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
const Layout = preload("res://scripts/layout.gd")
const ViewsScript = preload("res://scripts/views.gd")
const TitleScript = preload("res://scripts/title.gd")
const InputsScript = preload("res://scripts/inputs.gd")
const SoundScript = preload("res://scripts/sound.gd")
const ToursScript = preload("res://scripts/tours.gd")
const CrewmatesScript = preload("res://scripts/crewmates.gd")

## The interior proxy sits here, far below the ocean, where nothing else has collision.
const PROXY_ORIGIN := Vector3(0, -6000, 0)


## Where the crew can stand, walk and sit, from layout.gd. Other scripts and the checks use them here.
var STATIONS = Layout.STATIONS
const NAV := Layout.NAV
const RADIO := Layout.RADIO
const HATCH := Layout.HATCH
const TURRET_ORDER := Layout.TURRET_ORDER
var LANE = Layout.LANE

var bomber
## The game's parts, each in a script of its own. Each is handed this node as g.
var views = ViewsScript.new()
var title = TitleScript.new()
var inputs = InputsScript.new()
var sound = SoundScript.new()
var tours = ToursScript.new()
var mates = CrewmatesScript.new()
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
var nav_window := false  # the navigator is at the port window,
var nav_drift := false   # across the nose at the drift meter,
var nav_dome := false    # or up in the astrodome. None of them: at the table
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
var drift = DriftMeter.new()
var sextant = Sextant.new()
var finder = RadioCompass.new()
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
var night = Night.new()
var mission = Mission.new()
var dinghy = Dinghy.new()
var orders = Orders.new()
var sticks = Sticks.new()
var glyphs = Glyphs.new()
var guide = Guide.new()
var devices: Label
var report := PackedStringArray()
var report_t := 0.0
var _was_down := false
var _sink := 0.0
var _rumble := 0.0
var over: Control
var over_text: Label
var over_btn: Button


var tour := ""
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
	for part in [views, title, inputs, sound, tours, mates]:
		part.g = self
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
	views.build()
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
	finder.g = self
	desk = Desk.new()
	desk.g = self
	hud.add_child(desk)
	drift.g = self
	hud.add_child(drift)
	sextant.g = self
	hud.add_child(sextant)
	radio_desk.g = self
	hud.add_child(radio_desk)
	hud.add_child(hud.sheet)
	finder.setup()
	lesson.g = self
	hud.add_child(lesson)
	orders.g = self
	hud.add_child(orders)
	title.build(layer)
	layer.add_child(guide)
	sound.setup()
	if tour != "":
		intro.get_child(0).position.y = 110


# --- world -----------------------------------------------------------------------


func _build_proxy() -> void:
	proxy = Node3D.new()
	proxy.position = PROXY_ORIGIN
	add_child(proxy)
	var body = StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	proxy.add_child(body)
	for s in Layout.SEGS:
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
	_cbox(body, Vector3(10, 10, 2), Transform3D(Basis(), Vector3(0, 0, Layout.SEGS[0][0] - 1.0)))
	_cbox(body, Vector3(10, 10, 2), Transform3D(Basis(), Vector3(0, 0, Layout.SEGS[Layout.SEGS.size() - 1][1] + 1.0)))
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


# --- menus -----------------------------------------------------------------------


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
		"cruise": at = f.get("at", at)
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
		if f.has("power"):
			bomber.throttle = f.power.x
			bomber.speed = f.power.y * 0.44704
		bomber.basis = Basis(Vector3.UP, -deg_to_rad(f.get("course", 0.0)))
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
	bomber.weave = deg_to_rad(f.get("weave", 0.0))
	Navigation.hour = weather.hour
	field.open = f.get("open", false)
	Model.show_night(bomber.parts, weather.night)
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
	var s := Field.STRAIT
	ocean_mat.set_shader_parameter("strait", Vector3(s.x - ox, s.y - oz, s.z if field.open else 0.0))


func nav_time() -> int:
	var t = net.tick if net.is_host() else net.est
	return maxi(0, floori((t - nav.epoch) * net.TICK))


## Seconds after midnight by the navigator's watch, for the almanac. The sky is drawn by it as well: between two
## clocks, every four seconds of difference would put his line a mile out.
func almanac_time() -> float:
	return Navigation.hour * 3600.0 + maxf(0.0, ((net.tick if net.is_host() else net.est) - nav.epoch) * net.TICK)


## Ticks since 0800, which is how the radio keeps time.
func air_tick() -> int:
	return maxi(0, int(net.tick if net.is_host() else net.est) - nav.epoch)


## The true heading. Nobody aboard can see it: they have the compass.
func heading() -> int:
	return Navigation.bearing(Vector2(-bomber.basis.z.x, -bomber.basis.z.z))


## Degrees the compass reads high. It finds magnetic north, and adds whatever variation the navigator
## has set on his master indicator. The pilots' dial repeats that.
func compass_error() -> int:
	return nav.variation - Navigation.VARIATION + flight().get("deviation", 0)


func compass() -> int:
	return posmod(heading() + compass_error(), 360)


func _new_log(epoch: int) -> void:
	var f := flight()
	nav.reset(epoch, f.start != "cruise" or f.has("at"), f.get("variation", Navigation.VARIATION),
		[f.estimate, roundi(f.course) + f.get("deviation", 0), roundi(f.power.y)] if f.has("estimate") else [])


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
	radio.reset(flight().get("radio", false), Beacons.nets(flight()))
	_departure()
	_new_log(net.tick)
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
	nav_drift = false
	nav_dome = false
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
	_new_log(net.tick if epoch < 0 else epoch)
	radio.reset(radio.exercise, Beacons.nets(flight()))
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
	if nav_dome:
		sextant.close()
	nav_window = open
	nav_drift = false
	nav_dome = false
	desk.refresh()
	cl_pitch = -0.36
	cl_yaw = 1.15
	dragging = false
	zoom = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if open else Input.MOUSE_MODE_VISIBLE


## Turn round from the table to the drift meter on the other side of the nose, or back.
func _set_drift(open: bool) -> void:
	_set_window(false)
	nav_drift = open
	if open:
		desk.cancel()
		desk.refresh()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## The radio compass, on the bulkhead behind the table. It is shown over the chart.
func _set_finder(open: bool) -> void:
	_set_window(false)
	desk.cancel()
	desk.computer.hide()
	desk.card.hide()
	desk.box.visible = open


## The star card, and the astrodome over the table, are only any use by night.
func _set_card(open: bool) -> void:
	var naming: int = desk.chart.picked
	_set_window(false)
	desk.cancel()
	desk.chart.picked = naming
	desk.computer.hide()
	desk.box.hide()
	desk.card.visible = open
	desk.card.queue_redraw()


func _set_dome(open: bool) -> void:
	_set_window(false)
	nav_dome = open
	if open:
		desk.cancel()
		desk.card.hide()
		sextant.open()
		desk.refresh()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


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
		finder.hand = 0.0
		finder.tell()
		if nav_dome:
			sextant.close()
		nav_window = false
		nav_drift = false
		nav_dome = false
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
	var aloft := 0 if mode != "nav" or not nav_dome else 2 if sextant.tool == "sextant" else 1
	return [-1 if mode == "walk" else cur, crew.position.x, crew.position.y - 0.4, crew.eye, crew.position.z,
		-deg_to_rad(sextant.yaw) if aloft else crew.yaw, my_name, aloft]


func update_avatar(id: int, s: Array) -> void:
	if not avatars.has(id):
		avatars[id] = mates.make(id)
	mates.hear(avatars[id], s)


func remove_avatar(id: int) -> void:
	if avatars.has(id):
		avatars[id].root.queue_free()
		avatars.erase(id)


func crew_map() -> Array:
	var out = []
	for id in avatars:
		var p: Vector3 = avatars[id].head.position
		out.append(Vector2(p.z, p.y))
	return out


# --- input -----------------------------------------------------------------------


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


## Stopped after a landing: the host can start the flight over.
func landed() -> bool:
	return bomber.down and bomber._gs < 1.0 and bomber.touches > 0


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
		tours.step(dt)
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
	bomber.hang(dt)
	radio.hiss = weather.interference(here(), bomber._t)
	if started and not dead:
		finder.tick(dt)
		sextant.tick()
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
	if host:
		net.record()
	net.send()


## Every rendered frame: camera, world dressing, effects, HUD, sound.
func _process(delta: float) -> void:
	var dt = minf(delta, 0.05)
	views.camera(dt)
	mates.draw(dt)
	dinghy.draw(dt)
	combat.draw_tracers(cam)
	fx.update(dt, cam)
	views.world(dt)
	shake = maxf(0.0, shake - dt * 1.5)
	hurt = maxf(0.0, hurt - dt * 1.5)
	msg_t -= dt
	report_t -= dt
	inputs.frame(dt)
	if controls.visible:
		for action in _control_rows:
			_control_rows[action].text = sticks.describe(action)
	if hud.visible:
		desk.refresh()
		drift.refresh()
		sextant.refresh()
		if radio_desk.visible:
			radio_desk.queue_redraw()
		if lesson.visible:
			lesson.queue_redraw()
		hud.queue_redraw()
	sound.fill()


func _walk(dt: float) -> void:
	var mv = Vector2(InputsScript.held(KEY_D) - InputsScript.held(KEY_A) + sticks.value("move_x"), InputsScript.held(KEY_W) - InputsScript.held(KEY_S) - sticks.value("move_y")).limit_length(1.0)
	if tours.walk:   # follow LANE, whichever way we face
		mv = Vector2(0, 1)
		var ahead = crew.position.z - signf(cos(crew.yaw)) * 0.35
		crew.yaw = atan2(crew.position.x - lane_x(ahead), crew.position.z - ahead)
	crew.yaw += (InputsScript.held(KEY_LEFT) - InputsScript.held(KEY_RIGHT)) * dt * 2.0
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
	zone = Layout.zone_at(crew.position.z)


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
		look(Vector2((InputsScript.held(KEY_RIGHT) - InputsScript.held(KEY_LEFT)) * r, (InputsScript.held(KEY_DOWN) - InputsScript.held(KEY_UP)) * r))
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
	if any:
		sound.gunfire()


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
		t = "Port window" if nav_window else "Drift meter" if nav_drift else "Astrodome" if nav_dome else "Chart table"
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
		"drift":
			return "{turn_grid} turn the grid  ·  {fine_grid} slowly  ·  {zoom} magnify  ·  {take_drift} log the reading  ·  {drift} chart  ·  {leave} leave"
		"dome":
			return "{look} look  ·  {zoom} closer  ·  {sextant} sextant  ·  {astrocompass} astrocompass  ·  {star_card} star card  ·  {dome} table  ·  {leave} leave"
		"sextant":
			return "{look} height and bearing  ·  {fine} slowly  ·  {pencil_run} %s  ·  {zoom} telescope  ·  {sextant} put it down  ·  {leave} leave" % ("stop the pencil" if sextant.running else "start the pencil")
		"astro":
			return "{look} turn it  ·  {zoom} closer  ·  {variation_west}{variation_east} set the compass  ·  {astrocompass} put it away  ·  {leave} leave"
		"chart", "compass":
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


# --- answered by the parts -------------------------------------------------------
# Other scripts and the checks call these on the game node.

func floor_at(z: float) -> float:
	return Layout.floor_at(z)


func ceiling_at(z: float) -> float:
	return Layout.ceiling_at(z)


func lane_x(z: float) -> float:
	return Layout.lane_x(z)


func in_reach(i: int, pos: Vector3, slack := 0.0) -> bool:
	return Layout.in_reach(i, pos, slack)


func _input(event: InputEvent) -> void:
	inputs.input(event)


func _unhandled_input(event: InputEvent) -> void:
	inputs.unhandled(event)


func seat() -> String:
	return inputs.seat()


func perform(name: String) -> void:
	inputs.perform(name)


func _key(k: Key) -> void:
	inputs.key(k)


func look(rel: Vector2) -> void:
	inputs.look(rel)


func local_pilot_input() -> Vector4:
	return inputs.local_pilot_input()


func local_brakes() -> Vector2:
	return inputs.local_brakes()


func cockpit_pick(p: Vector2) -> String:
	return inputs.cockpit_pick(p)


func _camera(dt: float) -> void:
	views.camera(dt)


func _world(dt := 0.0) -> void:
	views.world(dt)


## Only the scripted camera tests stage a walker at each stop (tours.gd).
func _tour_station(i: int) -> void:
	await tours.station(i)
