extends SceneTree
## Where two files describe the same thing, they must agree. Scripts, shaders and the Blender
## scripts each keep their own copy of some numbers, because a shader can't read a script's
## constants and Blender can't run GDScript. This reads both copies and compares them, so that
## changing one and forgetting the other fails here instead of showing up as cloud where the game
## says the air is clear, or paint beside the runway it should be on.
##
## Where a script's value is a constant, it is read from the script itself. Shaders and Python are
## read as text, by a line that names what is compared, so a rewritten line fails loudly rather
## than passing unchecked. Sums written out on both sides are compared by the numbers in them.
##
## godot --headless --path . -s res://tools/pairs_check.gd

const Field = preload("res://scripts/field.gd")
const Cumulus = preload("res://scripts/cumulus.gd")
const Weather = preload("res://scripts/weather.gd")
const Cockpit = preload("res://scripts/cockpit.gd")
const Model = preload("res://scripts/b17_model.gd")
const DriftMeter = preload("res://scripts/drift_meter.gd")
const Beacons = preload("res://scripts/beacons.gd")
const Flights = preload("res://scripts/flights.gd")
const Radio = preload("res://scripts/radio.gd")
const CompassBox = preload("res://scripts/compass_box.gd")
const Sextant = preload("res://scripts/sextant.gd")
const Almanac = preload("res://scripts/almanac.gd")

const NUMBER := "(?<![\\w.])-?\\d+(?:\\.\\d+)?"
const TOL := 1e-4

var failures := 0
var compared := 0


func _init() -> void:
	airfield()
	cumulus()
	cloud_base()
	cloud_deck()
	sable_shade()
	switches()
	hatch_gun()
	drift_tube()
	beacons()
	compass_box()
	astrodome()
	table_lamp()
	open_sea()
	stars()
	bulkheads()
	counts()
	globals()
	walking_eye()
	print("PAIRS failures=%d, %d comparisons" % [failures, compared])
	quit(1 if failures else 0)


# --- helpers ---------------------------------------------------------------------------------

func fail(what: String) -> void:
	failures += 1
	printerr("FAIL: ", what)


func text(path: String) -> String:
	var s := FileAccess.get_file_as_string(path).replace("\r", "")
	if s.is_empty():
		fail("can't read " + path)
	return s


## The first line of path that contains anchor.
func line(path: String, anchor: String) -> String:
	for l in text(path).split("\n"):
		if anchor in l:
			return l
	fail("%s has no line with %s" % [path, anchor])
	return ""


## From the line that contains header up to the next blank line pair (a function, in this project).
func body(path: String, header: String) -> String:
	var s := text(path)
	var at := s.find(header)
	if at < 0:
		fail("%s has no %s" % [path, header])
		return ""
	var end := s.find("\n\n\n", at)
	return s.substr(at, (end if end > 0 else s.length()) - at)


func nums(s: String) -> Array:
	var out := []
	for m in RegEx.create_from_string(NUMBER).search_all(s):
		out.append(m.get_string().to_float())
	return out


func groups(pattern: String, s: String) -> Array:
	var out := []
	for m in RegEx.create_from_string(pattern).search_all(s):
		out.append(m.get_string(1))
	return out


func near(what: String, a: float, b: float, tol := TOL) -> void:
	compared += 1
	if absf(a - b) > tol:
		fail("%s: %s against %s" % [what, a, b])


func same(what: String, a: Array, b: Array, tol := TOL) -> void:
	compared += 1
	if a.size() != b.size():
		fail("%s: %s against %s" % [what, a, b])
		return
	for i in a.size():
		if absf(float(a[i]) - float(b[i])) > tol:
			fail("%s: %s against %s" % [what, a, b])
			return


func within(what: String, value: float, faces: Array, slack := 0.02) -> void:
	compared += 1
	if value < faces.min() - slack or value > faces.max() + slack:
		fail("%s: %.3f is not in the bulkhead at %s" % [what, value, faces])


func has_all(what: String, have: Array, need: Array) -> void:
	compared += 1
	var missing := need.filter(func(n): return n not in have)
	if not missing.is_empty():
		fail("%s: no %s" % [what, ", ".join(missing)])


## A shader constant's numbers: `const float NAME = ...;`.
func shader_const(path: String, name: String) -> Array:
	var m := RegEx.create_from_string("const \\w+ %s = ([^;]+);" % name).search(text(path))
	if m == null:
		fail("%s has no const %s" % [path, name])
		return []
	return nums(m.get_string(1))


## The two ends of a fade by how far behind the front's leading edge a place is.
func front_fade(s: String) -> Array:
	var m := RegEx.create_from_string("smoothstep\\((-?[\\d.]+), (-?[\\d.]+), (?:storm_)?behind\\(").search(s)
	return [] if m == null else [m.get_string(1).to_float(), m.get_string(2).to_float()]


# --- the pairs -------------------------------------------------------------------------------

## field.gd, airfield.gdshaderinc and the mown ground and boards in ocean.gdshader.
func airfield() -> void:
	var air := "res://shaders/airfield.gdshaderinc"
	var sea := "res://shaders/ocean.gdshader"
	var h := deg_to_rad(Field.HEADING)
	same("FIELD_AHEAD points along HEADING", shader_const(air, "FIELD_AHEAD"), [sin(h), -cos(h)], 1e-6)
	same("RUNWAY_HALF is half of LENGTH", shader_const(air, "RUNWAY_HALF"), [Field.LENGTH / 2])
	same("DRAIN", shader_const(air, "DRAIN"), [Field.DRAIN])
	same("PIT_EVERY", shader_const(air, "PIT_EVERY"), [Field.PIT_EVERY])
	same("HANGAR_0 and HANGAR_1 are HANGARS", shader_const(air, "HANGAR_0") + shader_const(air, "HANGAR_1"), Field.HANGARS)
	same("HANGAR_APRON", shader_const(air, "HANGAR_APRON"), [Field.HANGAR_APRON.x, Field.HANGAR_APRON.y])
	var across := groups("vec2\\(HANGAR_\\d, (-?[\\d.]+)\\)", text(air))
	if across.size() < 4:
		fail("airfield.gdshaderinc places the hangars' aprons %d times, not 4" % across.size())
	for a in across:
		near("the hangars' aprons lie at DOORS less HANGAR_APRON.y", a.to_float(), Field.DOORS - Field.HANGAR_APRON.y)
	near("the runway's half width", nums(line(air, "slab(q, vec2(0.0), vec2(RUNWAY_HALF,"))[1], Field.WIDTH / 2)
	var taxi := nums(line(air, "c = max(c, slab(q, vec2(0.0,"))
	same("the taxiway's place and half width", [taxi[1], taxi[2]] if taxi.size() > 2 else taxi,
		[Field.TAXI, Field.TAXI_WIDTH / 2])
	near("the drains' inner edge", nums(line(air, "float beyond = abs(q.y) -"))[0], Field.WIDTH / 2)

	var drawn := groups("(field_track\\(q, w, [^;]*?\\)\\))", body(air, "float field_tracks("))
	var want := []
	for t in Field.TRACKS:
		want.append([t[0].x, t[0].y, t[1].x, t[1].y])
	compared += 1
	if drawn.size() != want.size():
		fail("field_tracks() draws %d tracks and TRACKS has %d" % [drawn.size(), want.size()])
	else:
		for i in want.size():
			same("track %d" % i, nums(drawn[i]).slice(0, 4), want[i])
	var box := nums(line(air, "if (q.x < "))
	if box.size() >= 4:
		for t in Field.TRACKS:
			for p in t:
				compared += 1
				if p.x < box[0] or p.x > box[1] or p.y < box[2] or p.y > box[3]:
					fail("track point %s is outside the box field_tracks() draws in, %s" % [p, box.slice(0, 4)])

	same("the mown ground", nums(line(sea, "float mown = field_box(")).slice(1, 3), [Field.MOWN.x, Field.MOWN.y])
	var boards := nums(line(sea, "marks(q.x + RUNWAY_HALF, RUNWAY_HALF /"))
	var placed := nums(line("res://scripts/field.gd", "at.append(Transform3D(Basis(), _at(-LENGTH / 2 + i * LENGTH /"))
	var size := nums(line("res://scripts/field.gd", "board.size = Vector3("))
	if boards.size() >= 6 and placed.size() >= 4 and size.size() >= 1:
		near("boards: as many as field.gd stands up", boards[3] * 2, placed[1])
		near("boards: as long", boards[4], size[0])
		near("boards: as far out", boards[5], Field.WIDTH / 2 + placed[3])


## cumulus.gd, the shaders that draw the same bytes, and tools/clouds.py that writes them.
func cumulus() -> void:
	var banks := "res://shaders/banks.gdshaderinc"
	var read := nums(line(banks, "textureLod(banks, p.xzy / vec3("))
	var packed := nums(line("res://tools/clouds.py", "packed = np.clip(np.rint("))
	if read.size() < 6 or packed.size() < 2:
		fail("can't read how the cloud tile is packed")
		return
	same("the tile's size", read.slice(0, 3), [Cumulus.TILE, Cumulus.TILE, Cumulus.HEIGHT])
	var step: float = read[4] / 255.0
	var zero: float = read[5]
	near("clouds.py packs metres in the steps clearance() reads", packed[1], step)
	near("clouds.py packs 0 m where clearance() reads it", packed[0] * step, zero)
	same("clearance() stops a cell from the tile's floor and top", nums(line(banks, "if (p.y < ")),
		[Cumulus.CELL, Cumulus.HEIGHT - Cumulus.CELL])
	var bytes := nums(line("res://scripts/cumulus.gd", "return smoothstep("))
	var drawn := nums(line(banks, "return smoothstep(-")).slice(0, 2)
	same("bank_density() counts the same bytes as Cumulus.density()", drawn,
		[bytes[0] * step - zero, bytes[1] * step - zero] if bytes.size() >= 2 else [])
	var fade := front_fade(line("res://scripts/weather.gd", "broken * (1.0 - smoothstep("))
	same("the banks fade at the front as the weather has it, in banks.gdshaderinc",
		front_fade(line(banks, "return smoothstep(-")), fade)
	same("and in field_shade.gdshaderinc", front_fade(line("res://shaders/field_shade.gdshaderinc",
		"float shadow = bank_shade(")), fade)
	same("and in ocean.gdshader", front_fade(line("res://shaders/ocean.gdshader", "shadow *= 1.0 - smoothstep(")), fade)


## The storm's cloud base: weather.gd, storm_sky.gdshader and ceiling_density().
func cloud_base() -> void:
	var sky := "res://shaders/storm_sky.gdshader"
	var banks := "res://shaders/banks.gdshaderinc"
	same("storm_sky's CEILING and SCUD", shader_const(sky, "CEILING") + shader_const(sky, "SCUD"),
		[Weather.CEILING, Weather.SCUD])
	var base := nums(line("res://scripts/weather.gd", "lerpf(CEILING, SCUD, pow("))
	same("the cloud base's sum in storm_sky.gdshader", nums(line(sky, "mix(CEILING, SCUD, pow(")), base)
	same("and in ceiling_density()", nums(line(banks, "float base = mix(")),
		[Weather.CEILING, Weather.SCUD] + base)
	same("how thick the low cloud is, in ceiling_density()", nums(line(banks, "* smoothstep(base - ")),
		nums(line("res://scripts/weather.gd", "* smoothstep(under - ")))


## The solid layer of cloud: layer() in weather.gd says what it hides, and deck_clearance() draws it.
func cloud_deck() -> void:
	var said := body("res://scripts/weather.gd", "func layer(")
	var banks := "res://shaders/banks.gdshaderinc"
	var drawn := body(banks, "float deck_clearance(")
	for part in [["the layer's lumps", "var lumps := ([^;]*?)\n\tvar", "float lumps = ([^;]*);"],
			["how they change with height", "var h := ([^\n]*)", "float h = ([^;]*);"],
			["the slope of the gap's wall", "var rim: float = ([^\n]*)", "float rim = ([^;]*);"]]:
		var a := groups(part[1], said)
		var b := groups(part[2], drawn)
		if a.is_empty() or b.is_empty():
			fail("can't read %s on both sides" % part[0])
		else:
			same(part[0], nums(b[0]), nums(a[0]))
			# The same sum, and not only the same numbers in it.
			compared += 1
			if shape(a[0]) != shape(b[0]):
				fail("%s: %s against %s" % [part[0], shape(b[0]), shape(a[0])])
	same("how thick it is near its surface", nums(line(banks, "return smoothstep(-")).slice(0, 2),
		nums(line("res://scripts/weather.gd", "return smoothstep(-32.0, 136.0, layer(")).slice(0, 2))
	# The rays are followed only between these heights, so the lumps have to fit inside them.
	var high := 0.0
	for n in groups("([\\d.]+) \\* sin\\(\\d+\\.0 \\* \\w\\.\\w [+-] [\\d.]+ \\* (?:sin|\\w)", said):
		high += n.to_float()
	var ends := nums(line("res://shaders/clouds.gdshader", "cloud_deck.xy + vec2("))
	compared += 1
	if high < 100.0 or ends.size() < 2 or ends[1] < high or ends[0] > -32.0:
		fail("clouds.gdshader follows a ray from %s to the layer, and its lumps are %s m high" % [ends.slice(0, 2), high])
	# Far from its surface the lumps are left out, and the shade stops above it. Both have to be beyond the
	# lumps and every fade.
	var low := 0.0
	var top := 0.0
	for fade in groups("smoothstep\\((-?[\\d.]+, -?[\\d.]+), (?:raw|first|second|third|clearance\\()", text(banks) + text("res://shaders/clouds.gdshader")):
		low = maxf(low, -nums(fade)[0])
		top = maxf(top, nums(fade)[1])
	var far := nums(line(banks, "if (core > "))
	var above := nums(line(banks, "h > cloud_deck.y + "))
	compared += 1
	if low < 110.0 or top < 145.0 or far.size() < 2 or far[0] < high + top or -far[1] < high + low or above.is_empty() or above[-1] < high + low:
		fail("lumps of %s m and fades of %s and %s reach past where deck_clearance() (%s) or bank_shade() (%s) stops looking" % [high, low, top, far, above])
	# transmission() in weather.gd looks for cloud only between these heights.
	for id in Flights.LIST:
		var deck: Dictionary = Flights.LIST[id].get("deck", {})
		compared += 1
		if not deck.is_empty() and (deck.base - 32.0 < 500.0 or deck.top + high > Cumulus.HEIGHT):
			fail("%s has cloud from %s to %s m, past the heights transmission() looks at" % [id, deck.base, deck.top + high])


## A sum with its names taken out: the signs, the brackets and the functions.
func shape(s: String) -> String:
	s = RegEx.create_from_string("(?:at\\.distance_to|distance)\\([^()]*\\)").sub(s, "D", true)
	s = RegEx.create_from_string("\\b(?!sin\\b)[A-Za-z_][\\w.]*").sub(s, "x", true)
	return RegEx.create_from_string("[\\s\\\\\\d.]+").sub(s, "", true)


## Mercer is on the radio operator's cards as well as on the navigator's chart.
func beacons() -> void:
	var cards := {"radio.gd's card": Radio.NETS}
	for id in Flights.LIST:
		if not Flights.LIST[id].get("nets", []).is_empty():     # one flight is out of reach of them all
			cards[id + "'s card"] = Flights.LIST[id].nets
	for card in cards:
		var found := 0
		for net in cards[card]:
			if Beacons.LIST.has(net.name):
				found += 1
				var b: Dictionary = Beacons.LIST[net.name]
				same("%s on %s: frequency and time" % [net.name, card], [net.kc, net.start, net.period], [b.kc, 0, Beacons.CYCLE])
				compared += 1
				if net.message != b.call or not net.get("dash", false):
					fail("%s on %s calls %s, and on the chart %s" % [net.name, card, net.message, b.call])
		compared += 1
		if not found:
			fail("no beacon on %s" % card)


## The radio compass's control box, drawn over the navigator's chart and painted for the bulkhead. Both are
## laid out in inches from its top left corner.
func compass_box() -> void:
	var painted := body("res://tools/blender/stores.py", "@face(\"compass_box\"")
	for knob in CompassBox.KNOBS:
		var at: Vector2 = CompassBox.KNOBS[knob]
		compared += 1
		if not "%.2f * q, %.2f * q" % [at.x, at.y] in painted:
			fail("stores.py paints nothing at %s inches, where compass_box.gd has the %s knob" % [at, knob])
	same("where OFF, COMP, ANT and LOOP are", groups("\\(\"(?:OFF|COMP|ANT|LOOP)\", (-?\\d+)\\)", painted).map(func(a): return a.to_float()), CompassBox.POSITIONS)


## field_shade.gdshaderinc lights Sable's buildings as ocean.gdshader lights the ground.
func sable_shade() -> void:
	var sea := "res://shaders/ocean.gdshader"
	var field := "res://shaders/field_shade.gdshaderinc"
	same("darkness under the storm", nums(line(field, "float shade = smoothstep(")), nums(line(sea, "float shade = smoothstep(")))
	# The sea takes max(shade, 0.0) in its sum, and field_weather() before it hands shade on.
	compared += 1
	if not "max(shade, 0.0)" in line(field, "return vec3(shadow, "):
		fail("field_weather() no longer keeps the storm's darkness from going below 0, as ocean.gdshader does")
	same("shade, veil and cloud shadow on the colour", nums(line(field, "return albedo * (")),
		nums(line(sea, "ALBEDO *= (").replace("max(shade, 0.0)", "shade")))
	same("and on the shine", nums(line(field, "return specular * (")), nums(line(sea, "SPECULAR *= (1.0 - veil)")))


## A cockpit switch's name in instruments.py, cockpit.gd, bomber.gd and b17_model.gd.
func switches() -> void:
	var sheet := text("res://tools/blender/instruments.py")
	var block := sheet.substr(sheet.find("SWITCHES = ["), 400)
	block = block.substr(0, block.find("]\n") + 1)
	var names := groups("\\(\"(\\w+)\", \"", block)
	if names.is_empty():
		fail("instruments.py lists no SWITCHES")
	var handled := []
	for l in body("res://scripts/bomber.gd", "func operate(").split("\n"):
		if l.begins_with("\t\t\""):
			handled += groups("\"(\\w+)\"", l)
	var posed := []
	for l in body("res://scripts/b17_model.gd", "static func switches(").split("\n"):
		if l.begins_with("\t\t\t\""):
			posed += groups("\"(\\w+)\"", l)
	has_all("bomber.gd's operate() handles every switch", handled, names)
	has_all("cockpit.gd has a LABEL for every switch", Cockpit.LABELS.keys(), names)
	has_all("cockpit.gd has a KEY for every switch", Cockpit.KEYS.values(), names)
	has_all("operate() handles every key cockpit.gd sends", handled, Cockpit.KEYS.values())
	same("b17_model.gd's switches() moves the same switches", [posed.size()], [names.size()], 0)
	has_all("b17_model.gd's switches() moves every switch", posed, names)


## The hatch gun's mount: hatch_gun in props.py, and hatch_mount() in b17_model.gd.
func hatch_gun() -> void:
	var props := body("res://tools/blender/props.py", "def hatch_gun(")
	var up: Vector3 = Model.HATCH_UP
	near("HATCH_UP is a unit vector in the side plane", up.length() + absf(up.x), 1.0, 1e-5)
	near("HATCH_UP leans as far as props.py's ring", rad_to_deg(atan2(up.z, up.y)),
		groups("lean = (-?[\\d.]+)", props)[0].to_float() if not groups("lean = (-?[\\d.]+)", props).is_empty() else INF, 0.01)
	same("the ring's middle", nums(line("res://scripts/b17_model.gd", "const HATCH_AT :=")).slice(0, 3),
		nums(RegEx.create_from_string("Vector\\(\\(([^)]*)\\)\\)").search(props).get_string(1)))
	near("the gun sits as far aft on its chord", groups("track\\.z \\* ([\\d.]+)",
		body("res://scripts/b17_model.gd", "static func hatch_mount(")).back().to_float(),
		groups("offset = ([\\d.]+)", props)[0].to_float())


## The drift meter's eye, under the tube that props.py stands on the floor of the nose.
func drift_tube() -> void:
	var tube := RegEx.create_from_string("# drift recorder.*\\n\\s*x, z = (\\S+), (\\S+)").search(text("res://tools/blender/props.py"))
	if tube == null:
		fail("props.py doesn't say where the drift recorder stands")
		return
	same("the drift meter looks down its tube", [DriftMeter.AT.x, DriftMeter.AT.z],
		[tube.get_string(1).to_float(), tube.get_string(2).to_float()])


## Where the cabin's bulkheads stand: cabin.py builds them, the shader's ENDS, layout.gd's LINTELS
## and zone_at() all name the same places, to within the bulkhead's thickness.
func bulkheads() -> void:
	var cabin := "res://tools/blender/cabin.py"
	var aft: float = nums(line(cabin, "AFT = "))[0]
	var faces := []
	for anchor in ["STATION_4 = (", "STATION_5 = (", "\"waist\": {\"z\": (", "\"tail\": {\"z\": ("]:
		var l := line(cabin, anchor)
		var z := nums(groups("\"z\": \\(([^)]*)\\)", l)[0]) if "\"z\"" in l else nums(l.get_slice("#", 0))
		if "+ AFT" in l:
			z = z.map(func(v): return v + aft)
		faces.append(z)
	var ends := nums(groups("ENDS\\[5\\] = \\{([^}]*)\\}", text("res://shaders/cabin.gdshaderinc"))[0])
	var lintels := nums(line("res://scripts/layout.gd", "var LINTELS = ["))
	var zones := groups("if z < (-?[\\d.]+):", body("res://scripts/layout.gd", "func zone_at("))
	if ends.size() != 5 or lintels.size() != 8 or zones.size() != 6:
		fail("can't read ENDS, LINTELS or zone_at(): %s %s %s" % [ends, lintels, zones])
		return
	for i in 4:
		within("cabin.gdshaderinc's ENDS[%d]" % (i + 1), ends[i + 1], faces[i])
		within("layout.gd's LINTELS[%d]" % i, lintels[i * 2], faces[i])
		within("zone_at()'s limit %d" % (i + 2), zones[i + 2].to_float(), faces[i])
	near("the nose ends where zone_at() says", ends[0], zones[0].to_float(), 0.02)


## Counts hull.py asserts against layout.gd's tables.
func counts() -> void:
	var main := text("res://scripts/layout.gd")
	var stations := main.substr(main.find("var STATIONS = ["))
	stations = stations.substr(0, stations.find("\n]"))
	var hull := "res://tools/blender/hull.py"
	near("hull.py expects two places for each of layout.gd's STATIONS",
		groups("len\\(self\\.spots\\) == (\\d+)", text(hull))[0].to_float(),
		2 * groups("(\"exit\": Vector2\\()", stations).size(), 0)
	near("hull.py expects as many LINTELS", groups("len\\(self\\.lintels\\) == (\\d+)", text(hull))[0].to_float(),
		nums(line("res://scripts/layout.gd", "var LINTELS = [")).size() / 2, 0)


func astrodome() -> void:
	same("the navigator's eye is under the middle of the dome", [Sextant.AT.x, Sextant.AT.z],
		[0.0, nums(line("res://tools/blender/airframe.py", "DOME_Z, DOME_R ="))[0]])


## The light over the chart comes from the bulb that props.py hangs there, and shines the way its shade points.
func table_lamp() -> void:
	var bulb := nums(line("res://tools/blender/props.py", "K.lathe(\"nav_bulb\"").get_slice("], ", 1))
	var s := text("res://scripts/b17_model.gd")
	s = s.substr(s.find("func _night_lights"))
	var at := nums(s.get_slice("desk.position = Vector3(", 1).get_slice(")", 0))
	var way := nums(s.get_slice("looking_at(Vector3(", 1).get_slice(")", 0))
	same("the lamp over the chart shines the way its shade points", way, bulb.slice(3, 6))
	var head := Vector3(bulb[0], bulb[1], bulb[2])
	var light := Vector3(at[0], at[1], at[2])
	near("and from the bulb", light.distance_to(head + Vector3(way[0], way[1], way[2]).normalized() * 0.05), 0.0, 0.01)


## The bottom drops away outside the strait by the same sum for the eye and for the game.
func open_sea() -> void:
	same("how far the open sea's bottom sinks", nums(line("res://shaders/coast.gdshaderinc", "return strait.z > 0.0 ?").get_slice("?", 1)).slice(0, 2),
		nums(line("res://scripts/field.gd", "return 0.6 * smoothstep(STRAIT.z").get_slice("return", 1)).slice(0, 2))


## Every star in the navigator's almanac is drawn, where the almanac has it, and is the brightest thing there.
func stars() -> void:
	for name in Almanac.STARS:
		var at: Vector3 = Almanac.toward(name)
		var off := INF
		var magnitude := 9.0
		for s in Almanac.catalogue():
			var away := rad_to_deg(at.angle_to(Almanac.way(s[0], s[1])))
			if away < 0.3 and s[2] < magnitude:
				off = away
				magnitude = s[2]
		near("%s in models/stars.json, in minutes of arc" % name, 60.0 * off, 0.0, 1.0)
		compared += 1
		if magnitude > 2.9:
			fail("%s is only magnitude %.1f" % [name, magnitude])


## Global shader uniforms: declared in project.godot, with the type the shaders give them.
func globals() -> void:
	var declared := {}
	for p in ProjectSettings.get_property_list():
		if p.name.begins_with("shader_globals/"):
			declared[p.name.trim_prefix("shader_globals/")] = ProjectSettings.get_setting(p.name)["type"]
	var used := {}
	for f in DirAccess.get_files_at("res://shaders"):
		if f.get_extension() in ["gdshader", "gdshaderinc"]:
			for m in RegEx.create_from_string("global uniform (\\w+) (\\w+)").search_all(text("res://shaders/" + f)):
				used[m.get_string(2)] = true
				compared += 1
				if m.get_string(2) not in declared:
					fail("%s uses global %s, which project.godot doesn't declare" % [f, m.get_string(2)])
				elif declared[m.get_string(2)] != m.get_string(1):
					fail("%s takes %s as a %s, and project.godot as a %s" % [f, m.get_string(2), m.get_string(1), declared[m.get_string(2)]])
	for name in declared:
		compared += 1
		if name not in used:
			fail("project.godot declares global %s, which no shader uses" % name)
	for f in DirAccess.get_files_at("res://scripts"):
		if f.get_extension() == "gd":
			for name in groups("global_shader_parameter_set\\(\"(\\w+)\"", text("res://scripts/" + f)):
				compared += 1
				if name not in declared:
					fail("%s sets global %s, which project.godot doesn't declare" % [f, name])


## crew.gd's eye and pace, which hull.py's walk() repeats to check the way through.
func walking_eye() -> void:
	var crew := "res://scripts/crew.gd"
	var hull := "res://tools/blender/hull.py"
	same("the eye's height below the ceiling", nums(line(hull, "want = lambda f, c: min(")),
		nums(line(crew, "var target = minf(floor_y +")))
	same("how fast the eye follows it", nums(line(hull, "eye += (want(f, c) - eye) * min(")),
		nums(line(crew, "eye = lerpf(eye, target, minf(")))
	var pace := nums(line(crew, "var sp = "))
	var low := nums(line(crew, "var crawl = ").get_slice("#", 0))
	same("crawling and walking pace, and where crawling starts", nums(line(hull, "z += way * (")),
		[pace[0], low[-1], pace[1]] if pace.size() >= 2 and not low.is_empty() else [])
