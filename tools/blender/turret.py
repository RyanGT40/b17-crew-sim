# The top turret below its dome: a Sperry A-1A, the type fitted to 42-97385. Called by props.py.
#
# From the operation handbook AN 11-45C-5 (revised 10 January 1945), figures 4, 5, 10 and 26:
#   - a cylindrical unit housing hangs a few inches through a fixed ring in the roof
#   - two columns, about 45 in with their brackets, hang from it and carry the slip ring platform
#   - housing, columns and platform all turn together on a bearing over a base plate. Only the
#     base plate and the ring stay still
#   - the ammunition boxes hang three to a gun between the rails of a double V, its point forward
#   - the A-1A had a cushion for a seat, and foot rests that slide on the columns
# The model's dome is lower than the real one, so the sight is made to clear its glass.
#
# Two nodes come out of this, both built facing forward. b17_model.gd hangs Turret_top_frame on
# the mount that turns, and Turret_top_sight on the yoke that carries the guns.
import math

from mathutils import Vector

from airframe import SLOT_X, TOP, TOP_COAMING, TOP_RING

DECK = -0.31            # the flight deck's floor
PLATFORM = -0.13        # what the gunner steps up on
HOUSING = 0.985         # the bottom of the unit housing
FOOT, HEAD = 0.300, 0.412      # the columns' distance from the middle, at the bottom and top
Z = TOP[2]


def column(y):
    return FOOT + (HEAD - FOOT) * (y - PLATFORM) / (HOUSING - PLATFORM)


def cartridge(K, at, along, keep, kind=0):
    """A .50 calibre round, 138 mm long, from the middle of its base, in its belt link. The belts
    ran four armour-piercing, two incendiary and a tracer, told apart by the paint on their tips."""
    K.lathe("round_case", [(0, 0.0), (0, 0.0092), (0.0012, 0.0102), (0.0035, 0.0102), (0.0042, 0.0090), (0.0060, 0.0090), (0.0072, 0.0101), (0.075, 0.0094), (0.086, 0.0071), (0.099, 0.0070)], at, along, "brass", seg=12, keep=keep, caps=False)
    K.lathe("round_bullet", [(0.097, 0.0064), (0.115, 0.0056), (0.124, 0.0042)], at, along, "copper", seg=12, keep=keep, caps=False)
    K.lathe("round_tip", [(0.124, 0.0043), (0.131, 0.0028), (0.138, 0.0)], at, along, ("black", "black", "black", "black", "tip_blue", "tip_blue", "red")[kind % 7], seg=12, keep=keep, caps=False)
    for a, b in ((0.020, 0.036), (0.046, 0.060)):
        K.lathe("round_link", [(a, 0.0100), (a, 0.0113), (b, 0.0110), (b, 0.0098)], at, along, "gun", seg=12, keep=keep, caps=False)


def hose(K, name, pts, r, keep=None, m="rubber", pitch=0.0055):
    """Corrugated breathing hose."""
    P, out = [Vector(p) for p in K.bend(pts, 0.09, 8)], []
    for a, b in zip(P, P[1:]):
        n = max(1, round((b - a).length / pitch))
        out += [a.lerp(b, i / n) for i in range(n)]
    out.append(P[-1])
    K.tube(name, [tuple(p) for p in out], [r * (1.0 if i % 2 else 0.84) for i in range(len(out))], m, seg=8, keep=keep)


def frame(K):
    P = []
    # Unit housing: a drum with a flange turned in at the bottom
    K.lathe("top_housing", [(HOUSING, 0.396), (HOUSING, 0.4505), (1.343, 0.4505), (1.343, 0.4425), (HOUSING + 0.006, 0.4425), (HOUSING + 0.006, 0.396), (HOUSING, 0.396)],
            (0, 0, Z), "y", "bronze_green", seg=64, keep=P, caps=False)
    for i in range(24):
        a = math.tau * (i + 0.5) / 24
        K.lathe("top_flange_bolt", [(0, 0.0055), (0.004, 0.0055), (0.005, 0.0)], (0.422 * math.sin(a), HOUSING, Z + 0.422 * math.cos(a)), (0, -1, 0), "steel", seg=6, keep=P)
    # Its rim has a rubber bead. Stiffeners and a riveted band run round the front half, which is all the
    # gunner ever sees of it. Behind him the guns' receivers pass within 7 mm of the wall.
    K.tube("top_rim", [(0.4465 * math.sin(a), 1.345, Z + 0.4465 * math.cos(a)) for a in (math.tau * i / 64 for i in range(64))], 0.0055, "rubber", seg=8, keep=P, closed=True)

    def on_wall(deg, y, r=0.4425):
        return Vector((r * math.sin(math.radians(deg)), y, Z - r * math.cos(math.radians(deg))))
    for a, b in zip(range(-90, 90, 6), range(-84, 91, 6)):
        K.block("top_band", *[[tuple(on_wall(q, y, r)) for q, y in ((a, 1.290), (b, 1.290), (b, 1.322), (a, 1.322))] for r in (0.4400, 0.4430)], "bronze_green", keep=P)
        for y in (1.298, 1.314):
            K.lathe("top_band_rivet", [(0, 0.0036), (0.0012, 0.0030), (0.0020, 0.0)], tuple(on_wall((a + b) / 2, y, 0.4400)), tuple(on_wall((a + b) / 2, y, 0) - on_wall((a + b) / 2, y)), "bronze_green", seg=7, keep=P)
    for deg in range(-75, 76, 15):
        if deg in (60, 75):                              # his interphone box hangs there
            continue
        K.box("top_stiffener", (-0.0055, HOUSING + 0.020, Z - 0.4430), (0.0055, 1.290, Z - 0.4315), "bronze_green", bevel=0.0015, keep=P, turn=("y", -deg, (0, 0, Z)))
        for k in range(5):
            y = 1.050 + 0.052 * k
            for q in (-1.7, 1.7):
                K.lathe("top_stiffener_rivet", [(0, 0.0036), (0.0012, 0.0030), (0.0020, 0.0)], tuple(on_wall(deg + q, y)), tuple(on_wall(deg + q, y, 0) - on_wall(deg + q, y)), "bronze_green", seg=7, keep=P)

    def rail(name, a, b, w, y0, y1, m="bronze_green"):
        d = Vector((b[0] - a[0], b[1] - a[1])).normalized() * (w / 2)
        K.prism(name, [(p[0] + q * d.y, Z + p[1] - q * d.x) for p, q in ((a, 1), (b, 1), (b, -1), (a, -1))], "y", y0, y1, m, keep=P, grain="z")
    # The motor that drives it, between a hydraulic unit for each axis
    K.lathe("top_motor", [(-0.085, 0.0), (-0.085, 0.046), (-0.075, 0.054), (0.075, 0.054), (0.085, 0.046), (0.085, 0.0)], (0, 1.080, Z - 0.300), "x", "black", seg=20, keep=P)
    for s in (-1, 1):
        K.lathe("top_hydraulic", [(0.085, 0.030), (0.100, 0.030), (0.100, 0.050), (0.165, 0.050), (0.172, 0.040), (0.172, 0.0)], (0, 1.080, Z - 0.300), (s, 0, 0), "grey", seg=14, keep=P)
        rail("top_rail", (s * 0.050, -0.392), (s * 0.236, 0.300), 0.008, HOUSING + 0.002, HOUSING + 0.036)
        rail("top_rail", (s * 0.176, -0.372), (s * 0.366, 0.196), 0.008, HOUSING + 0.002, HOUSING + 0.036)
        K.box("top_motor_foot", (s * 0.110 - 0.012, HOUSING + 0.030, Z - 0.318), (s * 0.110 + 0.012, 1.045, Z - 0.282), "bronze_green", bevel=0, keep=P)
        # three boxes a side, hung in line under the rails
        a, b = Vector((s * 0.113, -0.382)), Vector((s * 0.301, 0.248))
        d = (b - a).normalized()
        deg = math.degrees(math.atan2(d.x, d.y))
        side = Vector((d.y, 0, -d.x))
        for k in range(3):
            c = a + d * (0.128 + 0.180 * k)
            x, z = c.x, Z + c.y
            pivot = (x, 0.86, z)
            K.box("top_can", (x - 0.043, 0.742, z - 0.083), (x + 0.043, 0.978, z + 0.083), "olive_drab", bevel=0.005, keep=P, turn=("y", deg, pivot))
            K.box("top_can_lip", (x - 0.046, 0.958, z - 0.086), (x + 0.046, 0.970, z + 0.086), "olive_drab", bevel=0.002, keep=P, turn=("y", deg, pivot))
            for q in (-1, 1):
                K.box("top_can_hook", (x + q * 0.044 - 0.003, 0.935, z - 0.012), (x + q * 0.044 + 0.003, HOUSING + 0.012, z + 0.012), "steel", bevel=0, keep=P, turn=("y", deg, pivot))
                n = side * q
                K.face("top_can_label", "top_can", tuple(Vector((x, 0.862, z)) + n * 0.0436), tuple(Vector((0, 1, 0)).cross(n)), (0, 1, 0), width=0.080, sheet="marks", lift=0.0008, keep=P)
        # the booster that pulls the belt out of the front box, and the belt on its way to the gun
        c = a + d * 0.128
        K.box("top_booster", (c.x - 0.050, HOUSING + 0.036, Z + c.y - 0.078), (c.x + 0.050, 1.084, Z + c.y + 0.078), "black", bevel=0.006, keep=P, turn=("y", deg, (c.x, 1.05, Z + c.y)))
        up = K.bend([(c.x, 1.080, Z - 0.170), (c.x + s * 0.010, 1.200, Z - 0.150), (s * (SLOT_X + 0.072), 1.290, Z - 0.110), (s * (SLOT_X + 0.074), 1.385, Z - 0.100)], 0.08, 5)
        run, last, n = 0.0, Vector(up[0]), 0
        for p in (Vector(q) for q in up[1:]):
            L = (p - last).length
            while run < L:
                q = last.lerp(p, run / L)
                cartridge(K, (q.x, q.y, q.z + 0.030), (0, 0, -1), P, n)
                run, n = run + 0.0245, n + 1
            run -= L
            last = p
        # column: a plate bracket, narrowing to the socket that takes the tube
        lean = ("z", -s * math.degrees(math.atan2(HEAD - FOOT, HOUSING - PLATFORM)), (s * HEAD, HOUSING, Z))
        plate = [(HOUSING + 0.002, -0.150), (HOUSING + 0.002, 0.150), (HOUSING - 0.030, 0.150), (0.640, 0.036), (0.585, 0.034), (0.585, -0.034), (0.640, -0.036), (HOUSING - 0.030, -0.150)]
        for dx in (-0.018, 0.018):
            K.prism("top_bracket", [(y, Z + z) for y, z in plate], "x", s * HEAD + dx - 0.002, s * HEAD + dx + 0.002, "bronze_green", keep=P)
            K.turn(P[-1], *lean)
        for q in (-1, 1):
            K.block("top_bracket_edge", *[[(s * HEAD + e, y, Z + q * z) for y, z in ((HOUSING - 0.030, 0.150), (0.640, 0.036), (0.640, 0.032), (HOUSING - 0.030, 0.146))] for e in (-0.018, 0.018)], "bronze_green", keep=P)
            K.turn(P[-1], *lean)
        K.lathe("top_socket", [(0.700, 0.026), (0.700, 0.033), (0.570, 0.033), (0.560, 0.030), (0.560, 0.024)], (s * HEAD, 0, Z), "y", "bronze_green", seg=18, keep=P, caps=False)
        K.turn(P[-1], *lean)
        for y in (0.590, 0.625, 0.660):
            K.lathe("top_socket_bolt", [(-0.042, 0.0), (-0.042, 0.007), (0.042, 0.007), (0.042, 0.0)], (s * HEAD, y, Z), "x", "steel", seg=6, keep=P)
            K.turn(P[-1], *lean)
        K.tube("top_column", [(s * column(0.690), 0.690, Z), (s * column(PLATFORM - 0.004), PLATFORM - 0.004, Z)], 0.0245, "bronze_green", seg=18, keep=P)
        K.lathe("top_column_foot", [(0, 0.044), (0.008, 0.044), (0.014, 0.030), (0.034, 0.028)], (s * FOOT, PLATFORM, Z), "y", "bronze_green", seg=18, keep=P)
        for q in range(4):
            K.lathe("top_foot_bolt", [(0.008, 0.0052), (0.013, 0.0052), (0.014, 0.0)], (s * FOOT + 0.036 * math.cos(math.pi / 4 + q * math.pi / 2), PLATFORM, Z + 0.036 * math.sin(math.pi / 4 + q * math.pi / 2)), "y", "steel", seg=6, keep=P)
        # holes every two inches for the foot rest to lock into
        for k in range(7):
            y = 0.080 + 0.051 * k
            K.lathe("top_column_hole", [(0.0246, 0.0052), (0.0249, 0.0)], (s * column(y), y, Z), (-s, 0, 0), "dark", seg=8, keep=P, caps=False)
        y = 0.105
        x = column(y)
        K.lathe("top_rest_collar", [(-0.030, 0.026), (-0.030, 0.034), (0.030, 0.034), (0.030, 0.026)], (s * x, y, Z), "y", "bare", seg=18, keep=P, caps=False)
        K.box("top_rest", (min(s * (x - 0.030), s * (x - 0.128)), y - 0.004, Z - 0.036), (max(s * (x - 0.030), s * (x - 0.128)), y + 0.008, Z + 0.036), "bare", bevel=0.004, keep=P)
        for k in range(4):
            e = s * (x - 0.052 - 0.020 * k)
            K.box("top_rest_grip", (e - 0.003, y + 0.007, Z - 0.032), (e + 0.003, y + 0.011, Z + 0.032), "bare", bevel=0, keep=P)
        K.prism("top_rest_web", [(s * (x - 0.030), y - 0.003), (s * (x - 0.115), y - 0.003), (s * (x - 0.032), y - 0.030)], "z", Z - 0.004, Z + 0.004, "bare", keep=P)
        K.tube("top_rest_catch", [(s * (x + 0.030), y + 0.012, Z), (s * (x + 0.052), y + 0.020, Z), (s * (x + 0.056), y - 0.018, Z)], 0.0045, "steel", seg=6, keep=P)
        # canvas bag for empty cases and links, hung ahead of the column and tied at its foot
        bag = K.bend([(s * 0.318, HOUSING + 0.004, Z - 0.205), (s * 0.330, 0.800, Z - 0.190), (s * 0.342, 0.420, Z - 0.128), (s * 0.316, 0.090, Z - 0.066), (s * 0.306, -0.040, Z - 0.034)], 0.25, 5)
        n = len(bag) - 1
        K.tube("top_shell_bag", bag, [0.052 + 0.026 * math.sin(math.pi * min(1.0, i / n * 1.12)) ** 0.8 - 0.030 * max(0.0, i / n - 0.82) / 0.18 + 0.003 * math.sin(i * 2.4) for i in range(n + 1)], "canvas_od", seg=14, keep=P)
        K.lathe("top_bag_ring", [(-0.008, 0.052), (-0.008, 0.056), (0.008, 0.056), (0.008, 0.052)], (s * 0.318, HOUSING - 0.004, Z - 0.205), "y", "steel", seg=18, keep=P, caps=False)
        K.tube("top_bag_tie", [(s * 0.306, -0.030, Z - 0.036), (s * 0.302, -0.060, Z - 0.018), (s * FOOT, -0.085, Z - 0.024)], 0.004, "webbing", seg=6, keep=P)
        # bearings for the gun yoke, on posts from the housing
        K.prism("top_trunnion_post", [(1.200, Z - 0.080), (1.200, Z + 0.080), (1.330, Z + 0.060), (1.432, Z + 0.024), (1.440, Z), (1.432, Z - 0.024), (1.330, Z - 0.060)], "x", min(s * 0.414, s * 0.426), max(s * 0.414, s * 0.426), "bronze_green", bevel=0.002, keep=P)
        K.box("top_trunnion_foot", (min(s * 0.420, s * 0.444), 1.200, Z - 0.050), (max(s * 0.420, s * 0.444), 1.260, Z + 0.050), "bronze_green", bevel=0.002, keep=P)
    # Slip ring platform: a flat top on ribs, round the bearing it turns on
    K.lathe("top_platform", [(0, 0.0), (0, 0.329), (0.005, 0.335), (0.020, 0.335), (0.022, 0.322), (0.024, 0.090), (0.092, 0.082), (0.1245, 0.078), (0.1265, 0.0)], (0, PLATFORM, Z), (0, -1, 0), "bronze_green", seg=48, keep=P)
    for k in range(10):
        a = math.tau * k / 10
        K.prism("top_platform_rib", [(0.082, PLATFORM - 0.023), (0.318, PLATFORM - 0.023), (0.310, PLATFORM - 0.034), (0.082, PLATFORM - 0.098)], "z", Z - 0.003, Z + 0.003, "bronze_green", keep=P)
        K.turn(P[-1], "y", math.degrees(a), (0, PLATFORM, Z))
    K.lathe("top_oxygen_swivel", [(0, 0.062), (0.004, 0.062), (0.005, 0.050), (0.026, 0.047), (0.038, 0.034), (0.042, 0.0)], (0, PLATFORM, Z), "y", "bronze_green", seg=20, keep=P)
    # Hand control in front of the gunner: a grip for each hand on a tilting head
    K.box("top_control", (-0.045, 1.115, Z - 0.262), (0.045, 1.190, Z - 0.182), "crinkle", bevel=0.006, keep=P)
    K.lathe("top_control_post", [(0, 0.020), (0.070, 0.020)], (0, 1.050, Z - 0.225), "y", "steel", seg=12, keep=P)
    for s in (-1, 1):
        K.tube("top_control_arm", K.bend([(s * 0.040, 1.165, Z - 0.222), (s * 0.094, 1.165, Z - 0.222), (s * 0.100, 1.176, Z - 0.206)], 0.02, 3), 0.008, "black", seg=8, keep=P)
        K.lathe("top_grip", [(-0.050, 0.010), (-0.044, 0.0150), (-0.012, 0.0170), (0.030, 0.0155), (0.050, 0.0160), (0.056, 0.010), (0.057, 0.0)], (s * 0.100, 1.180, Z - 0.202), (0, 0.94, 0.34), "black", seg=12, keep=P)
        K.box("top_trigger", (s * 0.100 - 0.006, 1.196, Z - 0.222), (s * 0.100 + 0.006, 1.224, Z - 0.206), "steel", bevel=0.002, keep=P)
    # Its switches on the left, and oxygen behind on the right (figures 10 and 12)
    for (deg, y, w, h, t, region, m) in ((-98, 1.225, 0.090, 0.150, 0.050, "top_switches", "crinkle"), (148, 1.270, 0.190, 0.090, 0.022, "top_oxygen", "crinkle"), (62, 1.225, 0.110, 0.088, 0.045, "jackbox", "crinkle")):
        a = math.radians(deg)
        out = Vector((math.sin(a), 0, -math.cos(a)))
        c = Vector((0, y, Z)) + out * (0.436 - t / 2)
        K.box("top_box", (c.x - w / 2, y - h / 2, c.z - t / 2 - 0.004), (c.x + w / 2, y + h / 2, c.z + t / 2 + 0.004), m, bevel=0.004, keep=P, turn=("y", -deg, tuple(c)))
        K.face("top_box_face", region, tuple(c - out * (t / 2 + 0.004)), tuple(Vector((0, 1, 0)).cross(-out)), (0, 1, 0), width=w - 0.004, height=h - 0.004,
               sheet="equip" if region == "jackbox" else "stores", lift=0.001, keep=P)
    K.lathe("top_regulator", [(0, 0.0), (0, 0.050), (0.030, 0.056), (0.044, 0.050), (0.050, 0.030), (0.050, 0.0)], (0.300, 1.115, Z + 0.262), (0.75, 0, 0.66), "black", seg=20, keep=P)
    K.box("top_regulator_arm", (0.316, 1.095, Z + 0.272), (0.342, 1.135, Z + 0.300), "bronze_green", bevel=0.002, keep=P)
    hose(K, "top_hose", [(0.292, 1.085, Z + 0.240), (0.270, 0.960, Z + 0.225), (0.200, 0.830, Z + 0.255), (0.120, 0.900, Z + 0.300), (0.110, 1.000, Z + 0.300)], 0.0150, P)
    K.tube("top_oxygen_pipe", K.bend([(0.225, 1.225, Z + 0.366), (0.262, 1.170, Z + 0.330), (0.318, 1.135, Z + 0.285)], 0.03), 0.0045, "copper", seg=6, keep=P)
    K.lathe("top_hose_end", [(0, 0.0165), (0.028, 0.0165), (0.030, 0.0120), (0.044, 0.0120)], (0.110, HOUSING - 0.012, Z + 0.300), "y", "bare", seg=12, keep=P)
    K.box("top_hose_clip", (0.092, HOUSING - 0.004, Z + 0.312), (0.128, HOUSING + 0.010, Z + 0.330), "steel", bevel=0, keep=P)
    # heater for the gunner's electric suit, on the right column
    x = column(0.80) - 0.018
    K.box("top_rheostat", (x - 0.046, 0.745, Z - 0.036), (x - 0.004, 0.855, Z + 0.036), "crinkle", bevel=0.004, keep=P)
    K.face("top_rheostat_face", "rheostat", (x - 0.046, 0.80, Z), (0, 0, 1), (0, 1, 0), width=0.066, height=0.104, sheet="stores", lift=0.001, keep=P)
    # The seat, unhooked from its right-hand end and hanging down by the left
    K.cushion("top_seat", (-0.262, 0.770, Z + 0.285), (0.125, 0.300, 0.050), "cushion", crown=0.006, keep=P)
    K.box("top_seat_strap", (-0.284, 0.915, Z + 0.281), (-0.240, HOUSING + 0.004, Z + 0.285), "webbing", bevel=0, keep=P)
    K.box("top_seat_strap", (-0.284, 0.500, Z + 0.283), (-0.240, 0.625, Z + 0.287), "webbing", bevel=0, keep=P)
    K.tube("top_seat_hook", [(-0.262, 0.502, Z + 0.285), (-0.262, 0.478, Z + 0.285), (-0.246, 0.466, Z + 0.285), (-0.240, 0.482, Z + 0.285)], 0.004, "steel", seg=6, keep=P)
    K.join("Turret_top_frame", P, origin=TOP)


def sight(K):
    """The computing sight and the yoke that carries it and the guns. y and z are from the pivot."""
    P = []
    X, Y, _ = TOP

    def box(name, x0, x1, y0, y1, z0, z1, m, bevel=0.003):
        K.box(name, (x0, Y + y0, Z + z0), (x1, Y + y1, Z + z1), m, bevel=bevel, keep=P)
    for s in (-1, 1):
        K.lathe("yoke_trunnion", [(0.198, 0.0), (0.198, 0.026), (0.400, 0.021), (0.400, 0.038), (0.414, 0.038), (0.414, 0.0)], (0, Y, Z), (s, 0, 0), "steel", seg=18, keep=P)
        K.prism("yoke_cheek", [(Y + y, Z + z) for y, z in ((0.045, -0.085), (0.045, 0.060), (-0.030, 0.150), (-0.150, 0.150), (-0.165, 0.050), (-0.165, -0.050), (-0.120, -0.110))],
                "x", min(s * 0.190, s * 0.200), max(s * 0.190, s * 0.200), "bronze_green", bevel=0.002, keep=P)
        box("sight_link", min(s * 0.088, s * 0.094), max(s * 0.088, s * 0.094), -0.182, -0.150, -0.150, 0.030, "bronze_green", 0.001)
    box("yoke_beam", -0.196, 0.196, -0.166, -0.146, -0.030, 0.045, "bronze_green")
    # body, with the range dial on its left and the target size knob on its right
    box("sight_body", -0.080, 0.080, -0.240, -0.128, -0.202, -0.052, "crinkle", 0.008)
    box("sight_cover", -0.072, 0.072, -0.228, -0.140, -0.054, -0.048, "black", 0.002)
    K.face("sight_plate", "sight_plate", (0, Y - 0.206, Z - 0.048), (1, 0, 0), (0, 1, 0), width=0.080, sheet="stores", lift=0.001, keep=P)
    for s, r in ((-1, 0.030), (1, 0.020)):
        K.lathe("sight_knob", [(0.080, r), (0.088, r), (0.088, r * 0.72), (0.102, r * 0.66), (0.104, 0.0)], (0, Y - 0.168, Z - 0.112), (s, 0, 0), "black", seg=20, keep=P)
    # optic head: a tilted glass that throws the ring of dots up in front of the target
    box("sight_head", -0.050, 0.050, -0.130, -0.112, -0.212, -0.140, "black", 0.004)
    K.lathe("sight_lens", [(0, 0.030), (0.002, 0.030), (0.0025, 0.0)], (0, Y - 0.112, Z - 0.176), "y", "pane", seg=20, keep=P)
    low, high = Vector((0, Y - 0.114, Z - 0.214)), Vector((0, Y - 0.030, Z - 0.156))
    K.block("sight_glass", *[[tuple(p + Vector((x, 0, e))) for p, x in ((low, -0.037), (low, 0.037), (high, 0.037), (high, -0.037))] for e in (-0.0012, 0.0012)], "glass", keep=P)
    for s in (-1, 1):
        K.tube("sight_post", [tuple(low + Vector((s * 0.039, 0, 0))), tuple(high + Vector((s * 0.039, 0.002, 0.0015)))], 0.0026, "black", seg=6, keep=P)
    K.join("Turret_top_sight", P, origin=TOP)


def build(K, S):
    # What stays still: the ring it turns in, and the base plate with its wiring box
    K.lathe("top_ring_gear", [(0, 0.4540), (0, 0.4860), (0.012, 0.4860), (0.012, 0.5005), (0.042, 0.5005), (0.042, 0.4540), (0, 0.4540)], (0, TOP_RING - 0.042, Z), "y", "steel", seg=64, caps=False)
    for i in range(120):
        a = math.tau * i / 120
        K.box("top_ring_tooth", (0.4835, TOP_RING - 0.041, Z - 0.0060), (0.4950, TOP_RING - 0.030, Z + 0.0060), "steel", bevel=0, turn=("y", math.degrees(a), (0, TOP_RING, Z)))
    for i in range(12):                      # lugs up to the coaming
        a = math.radians(15 + 30 * i)
        K.box("top_ring_lug", (0.4985, TOP_RING - 0.026, Z - 0.022), (TOP_COAMING + 0.010, TOP_RING + 0.004, Z + 0.022), "bronze_green", bevel=0.002, turn=("y", math.degrees(a), (0, TOP_RING, Z)))
    K.lathe("top_base", [(0, 0.128), (0.010, 0.128), (0.013, 0.092), (0.048, 0.086), (0.0525, 0.080), (0.0525, 0.0)], (0, DECK, Z), "y", "bronze_green", seg=28)
    for i in range(8):
        a = math.tau * (i + 0.5) / 8
        K.lathe("top_base_bolt", [(0.010, 0.007), (0.016, 0.007), (0.017, 0.0)], (0.110 * math.cos(a), DECK, Z + 0.110 * math.sin(a)), "y", "steel", seg=6)
    K.box("top_base_box", (-0.262, DECK + 0.004, Z - 0.052), (-0.080, DECK + 0.050, Z + 0.052), "bronze_green", bevel=0.005)
    K.tube("top_base_lead", K.bend([(-0.258, DECK + 0.026, Z), (-0.360, DECK + 0.022, Z), (-0.480, DECK + 0.020, Z + 0.18), (-0.480, DECK + 0.018, Z + 0.46)], 0.08), 0.011, "bare", seg=8)
    frame(K)
    sight(K)
    for s in (-1, 1):
        S.solid("top_column", (min(s * 0.275, s * 0.460), DECK, Z - 0.05), (max(s * 0.275, s * 0.460), 1.0, Z + 0.05))
