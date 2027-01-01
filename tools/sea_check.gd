extends SceneTree
## The sea and the coast as a crew sees them, measured against the chart and published sea states.
## Needs a display. Pictures straight down and towards the sun, with the flight clock held still.
##  - The drawn coast has to agree with field.height(), which the chart and the wheels use.
##  - The grain of the waves has to turn with the wind.
##  - Whitecap cover follows Monahan and O'Muircheartaigh (1980): W = 3.84e-6 U^3.41, U in m/s.
##  - The sun's glitter spreads as Cox and Munk (1954) measured: sigma^2 = 0.003 + 5.12e-3 U.
##  - Surf where the wind blows onto a shore, wet sand above the waterline, shallows in patches.
##  - The dinghy's dye lies down wind, and shows from a mile in the storm but not from two.
const GATE := Vector2(-2350, -8250)   # the label of Gate I. on the chart (nav_chart.gd)
const COAST_LIMIT := 0.015            # share of the picture drawn on the wrong side of the coast
var game
var failures := 0
var folder := "res://_shots/sea"


func check(ok: bool, what: String) -> void:
	if not ok:
		print("SEA PROBLEM: ", what)
		failures += 1


func _initialize() -> void:
	await process_frame
	if DisplayServer.get_name() == "headless":
		printerr("Sea check needs a display.")
		quit(1)
		return
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--"):
			folder = arg
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	game = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	for key in ["islands", "detail", "waves"]:
		var tex: NoiseTexture2D = game.ocean_mat.get_shader_parameter(key)
		if tex.get_image() == null:
			await tex.changed
	for i in 100:
		if game.field.height(GATE) > 0.0:
			break
		await process_frame
	game.choose("nav")
	game.start_game()
	game.hud.hide()
	game.bomber.hide()
	game.bomber._t = 0.0
	await coast()
	await grain_and_caps()
	await glitter()
	await shore()
	await dye()
	print("SEA failures=", failures)
	quit(int(failures > 0))


# --- the chart's coast ---------------------------------------------------------------------

func coast() -> void:
	await place(GATE, 3000.0)
	var image := await shot(Vector3(0, 3000, 0), Vector3.DOWN, Vector3.FORWARD, 55.0)
	keep(image, "coast")
	var land := 0
	var wrong := 0
	var total := 0
	for y in range(2, image.get_height(), 4):
		for x in range(2, image.get_width(), 4):
			var chart: bool = game.field.height(ground(Vector2(x, y))) >= 0.71
			total += 1
			land += int(chart)
			wrong += int(chart != drawn_land(image.get_pixel(x, y)))
	print("Coast: %.1f%% of the view is land on the chart, %.2f%% drawn on the wrong side" % [100.0 * land / total, 100.0 * wrong / total])
	check(land > total / 20 and land < total * 4 / 5, "Gate Island not in view")
	check(wrong < total * COAST_LIMIT, "coast drawn away from the chart's")


# --- waves and whitecaps -------------------------------------------------------------------

func grain_and_caps() -> void:
	var sea := open_sea()
	check(sea.is_finite(), "no open sea to look at")
	if not sea.is_finite():
		return
	await place(sea, 700.0)
	sun(25.0, 215.0)
	# Straight down: perspective adds no grain of its own, and the sun is far out of view.
	var look := Vector3.DOWN
	var eye := Vector3(0, 700, 0)
	var grain := []
	for wind in [Vector2(8, 0), Vector2(0, 8)]:
		game.weather.calm = wind
		var image := await shot(eye, look, Vector3.FORWARD, 30.0)
		keep(image, "grain_%s" % ("east" if wind.x > 0 else "south"))
		grain.append(tensor(image))
	# What the wind changed, with the light's own grain taken out. East is 0° in the picture.
	var xx: float = grain[0][0] - grain[1][0]
	var yy: float = grain[0][1] - grain[1][1]
	var xy: float = grain[0][2] - grain[1][2]
	var angle := rad_to_deg(0.5 * atan2(2.0 * xy, xx - yy))
	var total: float = grain[0][0] + grain[0][1] + grain[1][0] + grain[1][1]
	var strength := sqrt((xx - yy) * (xx - yy) + 4.0 * xy * xy) / total
	print("Grain: turning the wind from east to south turns the waves by %.0f° from the expected 90°, strength %.2f" % [absf(angle), strength])
	check(absf(angle) < 20.0 and strength > 0.05, "the waves don't turn with the wind")
	var covers := []
	for u in [3.0, 7.0, 11.0, 15.0]:
		game.weather.calm = Vector2(u, 0).rotated(0.6)
		var image := await shot(eye, look, Vector3.FORWARD, 30.0)
		keep(image, "caps_%d" % u)
		var cover := whitecaps(image)
		var monahan := 3.84e-6 * pow(u, 3.41)
		print("Whitecaps at %d m/s: %.2f%% of the sea. Monahan and O'Muircheartaigh: %.2f%%" % [u, 100.0 * cover, 100.0 * monahan])
		covers.append(cover)
		if u > 5.0:
			check(cover > monahan / 2.5 and cover < monahan * 2.5, "whitecaps at %d m/s" % u)
	check(covers[0] < 0.001, "white horses in a light breeze")
	check(covers[1] < covers[2] and covers[2] < covers[3], "whitecaps don't grow with the wind")


# --- the sun's glitter ---------------------------------------------------------------------

func glitter() -> void:
	var sea := open_sea()
	if not sea.is_finite():
		return
	sun(35.0, 180.0)
	var s: Vector3 = game.weather.sunward(0.0)
	var flat := Vector2(s.x, s.z).normalized()
	# The sun's mirror image lies towards the sun, 1500 m / tan 35° away. Put that over open water.
	await place(sea - flat * 1500.0 / tan(deg_to_rad(35.0)), 1500.0)
	var eye := Vector3(0, 1500, 0)
	var look := Vector3(s.x, -s.y, s.z)
	var env: Environment = game.storm.env
	var keep_env := [env.tonemap_mode, env.tonemap_exposure, env.glow_enabled]
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.glow_enabled = false
	env.tonemap_exposure = 1.0
	var fov := 50.0
	var centre := Vector2(root.size) / 2.0
	var side := Vector2(centre.y / tan(deg_to_rad(fov / 2.0)) * tan(deg_to_rad(14.0)), 0.0)
	# Keep the brightest glitter measured, at 3 m/s, below white.
	game.weather.calm = Vector2(3, 0).rotated(0.4)
	for i in 5:
		var peak := box(await shot(eye, look, Vector3.UP, fov), centre)
		if peak < 0.85:
			break
		env.tonemap_exposure *= 0.8 / peak
	var sun_light: DirectionalLight3D = game.storm.sun
	var rows := []
	for u in [3.0, 7.0, 11.0]:
		game.weather.calm = Vector2(u, 0).rotated(0.4)
		var image := await shot(eye, look, Vector3.UP, fov)
		keep(image, "glitter_%d" % u)
		# The same view without the sun's highlight: what's left is the sky's reflection and the sea.
		var specular := sun_light.light_specular
		sun_light.light_specular = 0.0
		var dull := await shot(eye, look, Vector3.UP, fov)
		sun_light.light_specular = specular
		var peak := box(image, centre) - box(dull, centre)
		var off := (box(image, centre + side) - box(dull, centre + side) + box(image, centre - side) - box(dull, centre - side)) / 2.0
		var ratio := off / maxf(peak, 1e-4)
		var expected := exp(-facet(centre + side, s) / (0.003 + 5.12e-3 * u))
		print("Glitter at %d m/s, 14° from the centre: %.2f of the peak. Cox and Munk: %.2f" % [u, ratio, expected])
		rows.append(ratio)
		check(absf(ratio - expected) < 0.15, "glitter at %d m/s" % u)
	check(rows[0] < rows[1] and rows[1] < rows[2], "glitter doesn't spread with the wind")
	env.tonemap_mode = keep_env[0]
	env.tonemap_exposure = keep_env[1]
	env.glow_enabled = keep_env[2]


## tan² of the tilt a facet needs to send the sun to the eye through this pixel.
func facet(px: Vector2, s: Vector3) -> float:
	var n: Vector3 = (s - game.cam.project_ray_normal(px)).normalized()
	return (n.x * n.x + n.z * n.z) / (n.y * n.y)


# --- the shore -----------------------------------------------------------------------------

func shore() -> void:
	sun(25.0, 215.0)
	var wind := Vector2(1, 0)
	game.weather.calm = wind * 11.0
	var middle := land_near(GATE)
	var white := {"windward": 0, "leeward": 0}
	var seen := {"windward": 0, "leeward": 0}
	var kept := {}
	var wet := []
	var dry := []
	var landward := 0
	var points := 0
	var shallow := []
	for k in 24:
		var p := coast_from(middle, Vector2.from_angle(TAU * k / 24.0))
		if not p.is_finite():
			continue
		var n := seaward(p)
		var facing := n.dot(wind)
		points += 1
		await place(p, 250.0)
		var image := await shot(Vector3(0, 250, 0), Vector3.DOWN, Vector3.FORWARD, 45.0)
		var side := "windward" if facing < -0.6 else ("leeward" if facing > 0.6 else "")
		if side != "":
			if not kept.has(side):
				kept[side] = true
				keep(image, "shore_" + side)
			for d in range(4, 44, 3):
				var c := colour(image, p + n * d)
				if game.field.height(p + n * d) < 0.705 and c.a > 0.0:
					seen[side] += 1
					white[side] += int(is_white(c))
		# Just above the waterline, then the brightest land a little further up.
		var up := 0.0
		for d in range(8, 31, 2):
			var c := colour(image, p - n * d)
			if c.a > 0.0 and drawn_land(c):
				up = maxf(up, light(c))
		for d in [1.5, 2.5, 3.5]:
			var c := colour(image, p - n * d)
			landward += int(drawn_land(c))
			if up > 0.0:
				wet.append(light(c))
				dry.append(up)
		# The shallows from 700 m, every pixel of them at one depth, on eight sides of the island.
		if k % 3 == 0:
			await place(p, 700.0)
			var wide := await shot(Vector3(0, 700, 0), Vector3.DOWN, Vector3.FORWARD, 45.0)
			if k == 0:
				keep(wide, "shallows")
			for y in range(4, wide.get_height(), 8):
				for x in range(4, wide.get_width(), 8):
					var h: float = game.field.height(ground(Vector2(x, y)))
					if h > 0.675 and h < 0.697:
						shallow.append(light(wide.get_pixel(x, y)))
	var onto := float(white.windward) / maxi(seen.windward, 1)
	var off := float(white.leeward) / maxi(seen.leeward, 1)
	print("Surf: %.0f%% white where the wind blows onto the shore, %.0f%% where it blows off (%d and %d samples)" % [100 * onto, 100 * off, seen.windward, seen.leeward])
	check(seen.windward >= 20 and seen.leeward >= 20, "too few shores to judge the surf")
	check(onto > 0.2 and off < onto / 2.0, "no surf where the wind blows onto the shore")
	var wet_mean := mean(wet)
	var dry_mean := mean(dry)
	print("Shore, in linear light: %.3f just above the waterline, %.3f for the brightest land above it (%d samples); %d of %d points 1.5 to 3.5 m inland drawn as land" % [wet_mean, dry_mean, wet.size(), landward, 3 * points])
	check(landward >= 3 * points * 0.8, "the waterline isn't where the chart puts it")
	# Wet sand reflects about half to two thirds as much light as dry.
	check(wet.size() >= 30 and wet_mean < dry_mean * 0.75, "no wet ground at the waterline")
	shallow.sort()
	# Weed grows in beds off the rocks, so only some of the shallows are dark: the darkest twentieth.
	var low: float = shallow[shallow.size() / 20] if shallow.size() > 10 else 0.0
	var middle_value: float = shallow[shallow.size() / 2] if shallow.size() > 10 else 0.0
	print("Shallows, at one depth: darkest twentieth %.3f, median %.3f (%d samples). Dry shore %.3f" % [low, middle_value, shallow.size(), dry_mean])
	check(shallow.size() > 200 and low < middle_value * 0.75, "the shallows are one even colour")
	# Water a few feet deep over sand sends back about a tenth of the daylight, the beach beside
	# it four tenths. The sky's reflection on the water narrows that from the air.
	check(middle_value < dry_mean * 0.6, "the shallows are as bright as the beach")


# --- the dinghy's dye ----------------------------------------------------------------------

func dye() -> void:
	game._return_to_title()
	game.choose("storm")
	game.start_game()
	game.hud.hide()
	game.bomber.hide()
	var t := 900.0
	game.bomber._t = t
	var at: Vector2 = game.flight()["dinghy"]
	var air: Vector3 = game.weather.steady(at, 0.0, t)
	var wind := Vector2(air.x, air.z)
	await place(at, 150.0)
	var eye := Vector3(0, 150, 0)
	var spread := await dye_difference(eye, Vector3.DOWN, Vector3.FORWARD, 90.0)
	keep(root.get_texture().get_image(), "dye_above")
	var points := []
	for y in range(1, spread.get_height(), 3):
		for x in range(1, spread.get_width(), 3):
			if spread.get_pixel(x, y).g > 0.05:
				points.append(ground(Vector2(x, y)))
	check(points.size() > 30, "no dye to be seen from above")
	if points.size() > 30:
		var centre := Vector2.ZERO
		for q in points:
			centre += q
		centre /= points.size()
		var c := Vector3.ZERO
		for q in points:
			var d: Vector2 = q - centre
			c += Vector3(d.x * d.x, d.y * d.y, d.x * d.y)
		var axis := 0.5 * atan2(2.0 * c.z, c.x - c.y)
		var off := absf(fmod(rad_to_deg(axis - wind.angle()) + 270.0, 180.0) - 90.0)
		print("Dye: long axis %.0f° from the wind of %.1f m/s; its middle %.0f m down wind of the dinghy" % [off, wind.length(), (centre - at).dot(wind.normalized())])
		check(off < 15.0, "the dye isn't laid down wind")
		check((centre - at).dot(wind.normalized()) > 20.0, "the dye isn't down wind of the dinghy")
	var across := wind.normalized().orthogonal()
	var sight: float = game.weather.sight(at, 20.0, t)
	game.storm._rain.hide()
	var contrast := []
	for d in [0.5 * sight, 1.5 * sight]:
		await place(at - across * d, 150.0)
		var target := Vector3(at.x - game.ox, 0, at.y - game.oz)
		var image := await dye_difference(eye, target - eye, Vector3.UP, 40.0)
		if contrast.is_empty():
			keep(root.get_texture().get_image(), "dye_in_murk")
		var plain := root.get_texture().get_image()
		var px: Vector2 = game.cam.unproject_position(target)
		var most := 0.0
		var sea := PackedFloat32Array()
		for y in range(int(px.y) - 30, int(px.y) + 31, 2):
			for x in range(int(px.x) - 220, int(px.x) + 221, 2):
				if x >= 1 and y >= 1 and x < image.get_width() - 1 and y < image.get_height() - 1:
					# Three pixels across, so one odd pixel doesn't count.
					var three := (image.get_pixel(x - 1, y).g + image.get_pixel(x, y).g + image.get_pixel(x + 1, y).g) / 3.0
					most = maxf(most, three)
					sea.append(plain.get_pixel(x, y).g)
		sea.sort()
		contrast.append(most / maxf(sea[sea.size() / 2], 0.01) if sea.size() > 0 else 0.0)
	game.storm._rain.show()
	print("Dye in the storm, from 500 ft, visibility %d m: contrast %.3f at half that distance, %.3f at one and a half" % [sight, contrast[0], contrast[1]])
	# 3% is about the least contrast an eye can make out on something this long. At a low angle
	# the surface reflects the grey sky over the dye in the water, so it doesn't get much more.
	check(contrast[0] > 0.03, "dye can't be seen at half the visibility")
	check(contrast[1] < 0.01, "dye shows through the murk beyond the visibility")


func keep(image: Image, label: String) -> void:
	image.save_png(ProjectSettings.globalize_path(folder.path_join(label + ".png")))


## The picture with the dye less the picture without it, in each channel's brightness.
func dye_difference(eye: Vector3, look: Vector3, up: Vector3, fov: float) -> Image:
	var with := await shot(eye, look, up, fov)
	game.ocean_mat.set_shader_parameter("dye_at", Vector2(1e7, 1e7))
	var without := await shot(eye, look, up, fov)
	game.dinghy.shift(game.bomber.origin)
	await shot(eye, look, up, fov)
	for y in with.get_height():
		for x in with.get_width():
			var a := with.get_pixel(x, y)
			var b := without.get_pixel(x, y)
			with.set_pixel(x, y, Color(absf(a.r - b.r), absf(a.g - b.g), absf(a.b - b.b)))
	return with


# --- tools ---------------------------------------------------------------------------------

func place(at: Vector2, height: float) -> void:
	game.ox = at.x
	game.oz = at.y
	var b = game.bomber
	b.position = Vector3(0, height, 0)
	game._move_origin()
	b.reset_physics_interpolation()
	for i in 3:
		await physics_frame
	await process_frame


func shot(eye: Vector3, look: Vector3, up: Vector3, fov: float) -> Image:
	var cam: Camera3D = game.cam
	cam.fov = fov
	cam.global_transform = Transform3D(Basis.looking_at(look, up), eye)
	game._world()
	# The sky's reflections are rebuilt over several frames after a move, and the sea shows them.
	for i in 20:
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func sun(elevation: float, toward: float) -> void:
	game.weather._sun = Basis.from_euler(Vector3(-deg_to_rad(elevation), PI - deg_to_rad(toward), 0)).z
	game.storm._last = 0.0    # the sky's own sun follows on the next draw


## A horizontal direction from a bearing in degrees: north is -z, east +x.
static func bearing(degrees: float) -> Vector3:
	return Vector3(sin(deg_to_rad(degrees)), 0, -cos(deg_to_rad(degrees)))


## Chart position of the sea under a pixel.
func ground(px: Vector2) -> Vector2:
	var cam: Camera3D = game.cam
	var o := cam.project_ray_origin(px)
	var d := cam.project_ray_normal(px)
	var g := o + d * (o.y / -d.y)
	return Vector2(g.x + game.ox, g.z + game.oz)


## The picture's colour at a chart position, or transparent black outside the picture.
func colour(image: Image, at: Vector2) -> Color:
	var px: Vector2 = game.cam.unproject_position(Vector3(at.x - game.ox, 0, at.y - game.oz))
	if px.x < 0 or px.y < 0 or px.x >= image.get_width() or px.y >= image.get_height():
		return Color(0, 0, 0, 0)
	return image.get_pixel(int(px.x), int(px.y))


## Land, even hazy from 10,000 ft, is greener than it is blue: 0.05 to 0.17 at Gate Island, where
## the sea was -0.15 to -0.03. Surf and foam are neutral, so they count with the water.
static func drawn_land(c: Color) -> bool:
	return c.g - c.b > 0.03


## Foam: bright and neutral. Sunlit sand is as bright but yellow, and hazy grass green.
static func is_white(c: Color) -> bool:
	return minf(c.r, minf(c.g, c.b)) > 0.6 and absf(c.g - c.b) < 0.05 and absf(c.r - c.g) < 0.08


## The light a pixel shows, linear, for comparing how much two surfaces reflect.
static func light(c: Color) -> float:
	return c.srgb_to_linear().get_luminance()


## Mean linear brightness in a 7 by 7 box.
static func box(image: Image, at: Vector2) -> float:
	var sum := 0.0
	for y in range(int(at.y) - 3, int(at.y) + 4):
		for x in range(int(at.x) - 3, int(at.x) + 4):
			sum += image.get_pixel(x, y).srgb_to_linear().get_luminance()
	return sum / 49.0


static func mean(values: Array) -> float:
	var sum := 0.0
	for v in values:
		sum += v
	return sum / maxi(values.size(), 1)


## Sums of the brightness gradient's products, xx, yy and xy, over a picture at half size.
static func tensor(image: Image) -> Array:
	var small := image.duplicate()
	small.resize(image.get_width() / 2, image.get_height() / 2, Image.INTERPOLATE_BILINEAR)
	var xx := 0.0
	var yy := 0.0
	var xy := 0.0
	for y in range(1, small.get_height() - 1):
		for x in range(1, small.get_width() - 1):
			var gx: float = small.get_pixel(x + 1, y).get_luminance() - small.get_pixel(x - 1, y).get_luminance()
			var gy: float = small.get_pixel(x, y + 1).get_luminance() - small.get_pixel(x, y - 1).get_luminance()
			xx += gx * gx
			yy += gy * gy
			xy += gx * gy
	return [xx, yy, xy]


## Share of the picture that is foam: much brighter than the sea around it, and grey or white.
static func whitecaps(image: Image) -> float:
	var values := PackedFloat32Array()
	for y in range(0, image.get_height(), 4):
		for x in range(0, image.get_width(), 4):
			values.append(image.get_pixel(x, y).get_luminance())
	values.sort()
	var sea := values[values.size() / 2]
	var foam := 0
	var total := 0
	for y in range(0, image.get_height(), 2):
		for x in range(0, image.get_width(), 2):
			var c := image.get_pixel(x, y)
			total += 1
			foam += int(c.get_luminance() > sea + 0.25 and maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b)) < 0.2)
	return float(foam) / total


## Open water at least 1200 m from anything shallow, searched outwards from the departure point.
func open_sea() -> Vector2:
	for r in range(3000, 15000, 1000):
		for k in 16:
			var p := Vector2.from_angle(TAU * k / 16.0) * r
			var clear: bool = game.field.height(p) < 0.55
			for j in 8:
				clear = clear and game.field.height(p + Vector2.from_angle(TAU * j / 8.0) * 1200.0) < 0.55
			if clear:
				return p
	return Vector2.INF


## The highest ground within a kilometre of a chart label.
func land_near(label: Vector2) -> Vector2:
	var best := label
	for y in range(-1000, 1001, 50):
		for x in range(-1000, 1001, 50):
			var p := label + Vector2(x, y)
			if game.field.height(p) > game.field.height(best):
				best = p
	return best


## Where a line out from the middle of an island first reaches the chart's waterline.
func coast_from(middle: Vector2, way: Vector2) -> Vector2:
	var step := 25.0
	for i in 200:
		var far := middle + way * step * (i + 1)
		if game.field.height(far) < 0.71:
			var a := middle + way * step * i
			var b := far
			for j in 14:
				var m := (a + b) / 2.0
				if game.field.height(m) >= 0.71:
					a = m
				else:
					b = m
			return (a + b) / 2.0
	return Vector2.INF


## Out to sea, across the height contour.
func seaward(p: Vector2) -> Vector2:
	var e := 12.0
	var gx: float = game.field.height(p + Vector2(e, 0)) - game.field.height(p - Vector2(e, 0))
	var gy: float = game.field.height(p + Vector2(0, e)) - game.field.height(p - Vector2(0, e))
	return -Vector2(gx, gy).normalized()
