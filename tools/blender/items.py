# Equipment the crew could one day pick up and use. Called by props.py.
#
# Each kind is modelled once, in its own space: its middle at the origin, up +Y, and the side you
# read facing +Z (the flare pistol's muzzle points -Z). place() puts a copy in the aircraft as a
# node of its own, Item_<kind>_<place>, and scripts/items.gd lists those when the game starts.
# What stays behind when the thing is taken (brackets, clips, straps, placards) goes through
# fixed() and is merged with the rest of the cabin.
#
# Where each one was kept, and what is only an estimate, is in docs/interior.md.
import math

import bmesh
from mathutils import Matrix, Vector

from kit import Kit
from turret import hose

O = (0, 0, 0)
HULL = Matrix(((0, 0, 1), (1, 0, 0), (0, 1, 0)))       # game axes to Blender's, as Kit.B() does for "hull"
OWN = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))       # and for "game"
K = L = None            # the cabin's kit, and one that works in an item's own space
MADE = {}
PLACED = []             # (kind, place, middle)


def start(kit):
    global K, L
    K, L = kit, Kit("game")
    L._mats = K._mats                                  # one set of materials between them


def frame(at, front, up=(0, 1, 0)):
    """Blender matrix from an item's own space to a place in the aircraft."""
    f = Vector(front).normalized()
    r = Vector(up).cross(f).normalized()
    u = f.cross(r)
    R = Matrix((r, u, f)).transposed()
    return Matrix.Translation(K.B(at)) @ (HULL @ R @ OWN.transposed()).to_4x4()


def place(kind, where, at, front, up=(0, 1, 0)):
    """Puts one of `kind` in the aircraft with its middle at `at`."""
    if kind not in MADE:
        parts = []
        KINDS[kind](parts)
        MADE[kind] = L.join("Proto_" + kind, parts, origin=O)
    ob = MADE[kind].copy()                             # shares the mesh, so ten bottles cost one
    ob.name = f"Item_{kind}_{where}"
    ob.matrix_world = frame(at, front, up)
    K.coll.objects.link(ob)
    K.nodes.append(ob)
    PLACED.append((kind, where, Vector(at)))
    return ob


def fixed(make, at, front, up=(0, 1, 0)):
    """Builds fittings in an item's own space and leaves them in the aircraft."""
    parts = []
    make(parts)
    M = frame(at, front, up)
    for ob in parts:
        ob.data.transform(M)
        L.coll.objects.unlink(ob)
        K.coll.objects.link(ob)
        K.parts.append(ob)


# --- shapes ----------------------------------------------------------------------------------

def stuffed(name, c, half, m, P, p=4.5, n=9, crease=0.0, pinch=None, seed=0.0):
    """A soft pack: a box with rounded faces, 2 x half in size. pinch(y) narrows it, y from -1 to
    1. Returns the height of its front at (x, y) from its middle."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=2.0)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges, cuts=n, use_grid_fill=True)
    for v in bm.verts:
        q = Vector((math.sin(v.co.x * math.pi / 2), math.sin(v.co.y * math.pi / 2), math.sin(v.co.z * math.pi / 2)))   # more points at the edges
        q /= sum(abs(e) ** p for e in q) ** (1 / p)
        g = Vector((q.x * half[0], q.y * half[1], q.z * half[2]))
        if pinch:
            s = pinch(q.y)
            g.x, g.z = g.x * s, g.z * s
        if crease:
            w = math.sin(g.x * 61 + 2.1 * math.sin(g.y * 47 + seed)) * math.sin(g.y * 53 + 1.7 * math.sin(g.z * 71 + seed * 2)) + 0.6 * math.sin(g.x * 113 + g.y * 97 + g.z * 89 + seed)
            g += q.normalized() * crease * w
        v.co = L.B(g + Vector(c))
    L.add(name, bm, m, keep=P, grain="x", smooth_angle=70)

    def front(x, y):
        s = pinch(y / half[1]) if pinch else 1.0
        return c[2] + half[2] * s * max(0.0, 1 - abs(x / half[0] / s) ** p - abs(y / half[1]) ** p) ** (1 / p)
    return front


def band(name, r, y, w, m, P, a0=-150, a1=150, thick=0.0022, at=(0, 0)):
    """A strap or clamp round an upright cylinder; angles from the back (180 is the front)."""
    pts = []
    for i in range(25):
        a = math.radians(a0 + (a1 - a0) * i / 24)
        n = Vector((math.sin(a), 0, -math.cos(a)))
        pts.append((Vector((at[0], y, at[1])) + n * r, n))
    L.strap(name, pts, w, m, thick=thick, keep=P)


def over(name, half, c, x, w, m, P, p=4.5, lift=0.0008, top=1.0, axis="y"):
    """A strap all round a stuffed pack, in the plane at x (or at y, with axis "x")."""
    path = []
    for i in range(41):
        a = math.tau * i / 40
        u, v = math.cos(a), math.sin(a)
        off = abs(x / half[0 if axis == "y" else 1]) ** p
        s = (max(0.0, 1 - off) / (abs(u) ** p + abs(v) ** p)) ** (1 / p)
        g = Vector((x, u * s * half[1], v * s * half[2])) if axis == "y" else Vector((u * s * half[0], x, v * s * half[2]))
        n = Vector((0, u ** 3 / half[1], v ** 3 / half[2])) if axis == "y" else Vector((u ** 3 / half[0], 0, v ** 3 / half[2]))
        path.append((Vector(c) + g + n.normalized() * lift, n.normalized()))
    L.strap(name, path, w, m, thick=0.0018, keep=P)


def snap(at, axis, P, r=0.0065):
    L.lathe("snap", [(0, r), (0.0016, r), (0.0030, r * 0.62), (0.0034, 0.0)], at, axis, "black", seg=12, keep=P)


def screws(name, spots, P, axis="z", r=0.0045):
    for s in spots:
        L.lathe(name, [(0, r), (0.0012, r), (0.0022, r * 0.6), (0.0022, 0.0)], s, axis, "steel", seg=8, keep=P)


# --- the things themselves ----------------------------------------------------------------------

def o2(P):
    """Walk-around unit AN6020-1: a type A-4 cylinder, 5 3/4 in across and 7 1/4 in long, painted
    green, under a type A-13 regulator. 13 in high in all (Index of Aeronautical Equipment)."""
    r = 0.073
    L.lathe("a4", [(-0.165, 0.0), (-0.1635, 0.022), (-0.157, 0.045), (-0.144, 0.0615), (-0.127, 0.071), (-0.112, r), (-0.034, r), (-0.019, 0.071), (-0.002, 0.0615), (0.011, 0.045), (0.0175, 0.024), (0.019, 0.017)], O, "y", "o2_green", seg=30, keep=P)
    L.lathe("a4_seam", [(-0.0765, r), (-0.0750, r + 0.0012), (-0.0705, r + 0.0012), (-0.0690, r)], O, "y", "o2_green", seg=30, keep=P, caps=False)
    L.lathe("a4_neck", [(0.016, 0.018), (0.022, 0.021), (0.034, 0.021), (0.037, 0.017)], O, "y", "brass", seg=6, keep=P)
    L.box("a13", (-0.036, 0.035, -0.046), (0.036, 0.117, 0.040), "crinkle", bevel=0.010, keep=P, soft=True)
    L.lathe("a13_cover", [(0.038, 0.034), (0.047, 0.034), (0.051, 0.030), (0.0525, 0.016), (0.0525, 0.0)], (0, 0.075, 0), "z", "black", seg=26, keep=P)
    for i in range(6):
        a = math.tau * i / 6
        L.lathe("a13_screw", [(0.047, 0.0024), (0.0490, 0.0020), (0.0490, 0.0)], (0.0305 * math.cos(a), 0.075 + 0.0305 * math.sin(a), 0), "z", "brass", seg=6, keep=P)
    ax, c = Vector((0, 0.80, 0.60)), Vector((0, 0.108, -0.020))                # the pressure gauge, tipped toward the user
    L.lathe("a13_gauge", [(0, 0.0265), (0.022, 0.0265), (0.0245, 0.0240), (0.0225, 0.0230)], tuple(c), tuple(ax), "black", seg=24, keep=P, caps=False)
    L.face("a13_dial", "a13_gauge", tuple(c + ax * 0.0222), (1, 0, 0), (0, 0.60, -0.80), width=0.047, sheet="stores", keep=P)
    L.lathe("a13_outlet", [(0, 0.0135), (0.020, 0.0135), (0.020, 0.0105), (0.004, 0.0105), (0.004, 0.0)], (0, 0.115, 0.026), "y", "bare", seg=16, keep=P)
    L.box("a13_door", (-0.013, 0.134, 0.012), (0.013, 0.1365, 0.040), "bare", bevel=0.0008, keep=P, turn=("x", -38, (0, 0.135, 0.040)))
    L.lathe("a13_filler", [(0.034, 0.0105), (0.044, 0.0105), (0.044, 0.0070), (0.060, 0.0070), (0.060, 0.0045), (0.050, 0.0045)], (0, 0.058, -0.010), "x", "brass", seg=12, keep=P)
    L.box("a13_clamp", (-0.011, 0.040, -0.0565), (0.011, 0.112, -0.0530), "steel", bevel=0.001, keep=P)          # clips to a flying jacket
    L.lathe("a13_clamp_pin", [(-0.014, 0.0), (-0.014, 0.0035), (0.014, 0.0035), (0.014, 0.0)], (0, 0.078, -0.0500), "x", "steel", seg=8, keep=P)
    L.wrap("a4_label", "o2_breathing", (0, -0.0735, 0), (0, 1, 0), "axis", r + 0.0020, 0.036, (0, 0, 1), keep=P)


def firstaid(P):
    """Kit, first-aid, aeronautic: rubberised duck with a zipper along it, a small pocket shut by
    a snap, and a lead seal to show whether it had been opened."""
    front = stuffed("kit", O, (0.125, 0.076, 0.039), "canvas_od", P, p=5, n=11, crease=0.0010, seed=1.0)
    y = 0.040
    z = front(0, y)
    L.box("kit_tape", (-0.106, y - 0.009, z - 0.004), (0.106, y + 0.009, z + 0.0012), "webbing", bevel=0, keep=P)
    L.tube("kit_teeth", [(-0.104, y, z + 0.0012), (0.104, y, z + 0.0012)], 0.0019, "brass", seg=6, keep=P)
    L.box("kit_slider", (0.092, y - 0.005, z + 0.001), (0.103, y + 0.005, z + 0.0055), "brass", bevel=0.001, keep=P)
    L.tube("kit_pull", [(0.098, y - 0.003, z + 0.004), (0.099, y - 0.020, z + 0.006)], 0.0016, "brass", seg=6, keep=P)
    L.tube("kit_seal_wire", [(0.099, y - 0.020, z + 0.006), (0.103, y - 0.027, z + 0.004)], 0.0006, "steel", seg=5, keep=P)
    L.lathe("kit_seal", [(-0.0016, 0.0), (-0.0016, 0.0050), (0.0016, 0.0050), (0.0016, 0.0)], (0.104, y - 0.031, z + 0.004), "z", "steel", seg=12, keep=P)
    z = front(0.066, -0.030)
    pocket = stuffed("kit_pocket", (0.066, -0.030, z), (0.040, 0.030, 0.011), "canvas_od", P, p=5, n=5)
    L.box("kit_flap", (0.026, -0.022, z + 0.009), (0.106, 0.002, z + 0.0125), "canvas_od", bevel=0.001, keep=P)
    snap((0.066, -0.013, z + 0.0125), "z", P)
    L.face("kit_text", "firstaid_kit", (-0.042, -0.020, front(-0.042, -0.020)), (1, 0, 0), (0, 1, 0), width=0.112, sheet="marks", lift=0.0014, keep=P)
    L.tube("kit_handle", L.bend([(-0.050, 0.062, -0.018), (-0.046, 0.092, -0.022), (0.046, 0.092, -0.022), (0.050, 0.062, -0.018)], 0.02, 4), 0.0050, "webbing", seg=6, keep=P)


def co2(P):
    """Carbon dioxide extinguisher. The B-17's were grey. Its horn folds down beside the bottle,
    and raising it turns on the gas."""
    r = 0.0555
    L.lathe("co2", [(-0.215, 0.0), (-0.212, 0.036), (-0.217, 0.040), (-0.217, 0.046), (-0.206, 0.051), (-0.190, r), (0.105, r), (0.128, 0.0500), (0.147, 0.0370), (0.158, 0.0230), (0.164, 0.0200)], O, "y", "grey", seg=28, keep=P)
    L.lathe("co2_collar", [(0.160, 0.0205), (0.162, 0.0240), (0.174, 0.0240), (0.177, 0.0200)], O, "y", "brass", seg=6, keep=P)
    L.lathe("co2_head", [(0.172, 0.0150), (0.176, 0.0185), (0.205, 0.0185), (0.212, 0.0130), (0.213, 0.0)], O, "y", "brass", seg=18, keep=P)
    L.lathe("co2_gland", [(-0.030, 0.0), (-0.030, 0.0100), (0.012, 0.0125), (0.012, 0.0)], (-0.004, 0.192, 0), "x", "brass", seg=14, keep=P)
    L.lathe("co2_safety", [(0.014, 0.0070), (0.030, 0.0070), (0.032, 0.0)], (0, 0.190, 0), "x", "bare", seg=6, keep=P)
    L.tube("co2_arm", L.bend([(-0.026, 0.192, 0), (-0.080, 0.192, 0), (-0.086, 0.110, 0)], 0.030, 6), 0.0085, "rubber", seg=10, keep=P)
    L.lathe("co2_ferrule", [(0, 0.0115), (0.026, 0.0115), (0.030, 0.0095)], (-0.0855, 0.122, 0), (-0.06, -1, 0), "bare", seg=12, keep=P)
    L.lathe("co2_horn", [(0.0, 0.0105), (0.030, 0.0130), (0.110, 0.0270), (0.166, 0.0350), (0.170, 0.0350), (0.170, 0.0325), (0.110, 0.0245), (0.030, 0.0105)], (-0.0868, 0.100, 0), (-0.03, -1, 0), "black", seg=20, keep=P, caps=False)
    L.wrap("co2_plate", "co2_label", (0, 0.010, 0), (0, 1, 0), "axis", r + 0.0010, 0.086, (0.35, 0, 1), sheet="stores", keep=P)


def ctc(P):
    """One-quart carbon tetrachloride hand pump, in brass."""
    r = 0.0395
    L.lathe("ctc", [(-0.183, 0.0), (-0.183, 0.0050), (-0.166, 0.0055), (-0.164, 0.0130), (-0.158, 0.0150), (-0.154, 0.0350), (-0.149, r), (-0.110, r), (-0.108, r + 0.0018), (-0.102, r + 0.0018), (-0.100, r), (0.096, r), (0.098, r + 0.0018),
                    (0.104, r + 0.0018), (0.106, r), (0.114, r), (0.117, 0.0420), (0.128, 0.0420), (0.132, 0.0350), (0.137, 0.0190), (0.146, 0.0160), (0.148, 0.0)], O, "y", "brass", seg=28, keep=P)
    L.lathe("ctc_rod", [(0.146, 0.0060), (0.170, 0.0060)], O, "y", "steel", seg=10, keep=P)
    L.lathe("ctc_handle", [(-0.046, 0.0), (-0.044, 0.0090), (-0.030, 0.0115), (0.0, 0.0100), (0.030, 0.0115), (0.044, 0.0090), (0.046, 0.0)], (0, 0.178, 0), "x", "brass", seg=14, keep=P)
    L.wrap("ctc_plate", "ctc_label", (0, 0.000, 0), (0, 1, 0), "axis", r + 0.0009, 0.082, (0, 0, 1), sheet="stores", keep=P)


def pistol(P):
    """Pyrotechnic pistol AN-M8: 37 mm bore, with lugs at the muzzle to lock it in the skin mount."""
    L.lathe("m8_barrel", [(0.010, 0.0), (0.010, 0.0215), (0.022, 0.0240), (0.030, 0.0225), (0.108, 0.0225), (0.110, 0.0245), (0.122, 0.0245), (0.122, 0.0190), (0.040, 0.0190), (0.040, 0.0)], (0, 0.030, 0.030), (0, 0, -1), "black", seg=24, keep=P)
    for s in (-1, 1):
        L.box("m8_lug", (s * 0.028 - 0.005, 0.026, -0.090), (s * 0.028 + 0.005, 0.034, -0.082), "black", bevel=0.001, keep=P)
        L.prism("m8_grip", [(-0.008, 0.042), (-0.006, 0.072), (-0.086, 0.104), (-0.096, 0.076), (-0.030, 0.044)], "x", s * 0.0085, s * 0.0150, "bakelite", bevel=0.0022, keep=P)
        L.lathe("m8_screw", [(0.0148, 0.0045), (0.0160, 0.0040), (0.0160, 0.0)], (0, -0.046, 0.074), (s, 0, 0), "steel", seg=8, keep=P)
    L.prism("m8_frame", [(0.052, -0.004), (0.054, 0.030), (0.040, 0.052), (0.004, 0.078), (-0.088, 0.110), (-0.101, 0.074), (-0.030, 0.040), (-0.004, 0.020), (0.004, -0.030), (0.010, -0.034)], "x", -0.0085, 0.0085, "black", bevel=0.0015, keep=P)
    L.prism("m8_hammer", [(0.040, 0.046), (0.062, 0.060), (0.060, 0.068), (0.036, 0.058)], "x", -0.0045, 0.0045, "steel", bevel=0.001, keep=P)
    L.tube("m8_guard", [(0, y, z) for y, z in ((0.004, -0.020), (-0.012, -0.022), (-0.026, -0.010), (-0.030, 0.010), (-0.028, 0.034), (-0.024, 0.042))], 0.0028, "black", seg=6, keep=P)
    L.prism("m8_trigger", [(0.004, 0.006), (0.004, 0.014), (-0.018, 0.010), (-0.020, 0.005)], "x", -0.0030, 0.0030, "steel", keep=P)


SIGNALS = (("red", "red"), ("green", "green"), ("band_yellow", "band_yellow"), ("red", "green"), ("red", "band_yellow"), ("green", "red"), ("red", "red"), ("green", "band_yellow"))


def signals(P):
    """Eight double star signals in a canvas carrier. The bands give the two colours they fire."""
    n = len(SIGNALS)
    L.box("sig_cloth", (-0.026 * n - 0.018, -0.036, -0.0245), (0.026 * n + 0.018, 0.030, -0.0215), "canvas_od", bevel=0.001, keep=P)
    path = []
    for i, (a, b) in enumerate(SIGNALS):
        x = (i - (n - 1) / 2) * 0.052
        L.lathe("signal", [(-0.049, 0.0), (-0.049, 0.0215), (-0.0465, 0.0215), (-0.0465, 0.0195), (0.049, 0.0195), (0.049, 0.0)], (x, 0, 0), "y", "bare", seg=20, keep=P)
        for m, y0, y1 in ((a, 0.0290, 0.0370), (b, 0.0395, 0.0475)):
            L.lathe("signal_band", [(y0, 0.0195), (y0, 0.0198), (y1, 0.0198), (y1, 0.0195)], (x, 0, 0), "y", m, seg=20, keep=P, caps=False)
        L.lathe("signal_primer", [(0.0490, 0.0040), (0.0494, 0.0)], (x, 0, 0), (0, -1, 0), "brass", seg=10, keep=P)
        path += [(Vector((x + 0.0207 * math.sin(t), -0.006, 0.0207 * math.cos(t))), Vector((math.sin(t), 0, math.cos(t)))) for t in (math.radians(d) for d in range(-90, 91, 18))]
        path.append((Vector((x + 0.026, -0.006, -0.0195)), Vector((0, 0, 1))))
    L.strap("sig_loops", path, 0.036, "webbing", thick=0.0014, keep=P)
    for s in (-1, 1):
        snap((s * (0.026 * n + 0.008), 0.018, -0.0215), "z", P)


def crank(P):
    """Hand crank for the starters, landing gear, flaps and bomb doors (AN4098-1)."""
    L.tube("crank_grip", [(-0.150 + i * 0.0075, 0.055, 0) for i in range(37)], [0.0150 if i % 2 else 0.0130 for i in range(37)], "bakelite", seg=14, keep=P)
    L.tube("crank_bar", L.bend([(-0.152, 0.055, 0), (0.172, 0.055, 0), (0.172, -0.090, 0), (0.232, -0.090, 0)], 0.028, 6), 0.0100, "steel", seg=12, keep=P)
    L.lathe("crank_end", [(-0.156, 0.0), (-0.156, 0.0140), (-0.150, 0.0155), (-0.146, 0.0155)], (0, 0.055, 0), "x", "steel", seg=14, keep=P)
    L.lathe("crank_socket", [(0.206, 0.0100), (0.210, 0.0150), (0.248, 0.0150), (0.250, 0.0135), (0.250, 0.0085), (0.232, 0.0085)], (0, -0.090, 0), "x", "steel", seg=16, keep=P)
    L.lathe("crank_pin", [(-0.019, 0.0), (-0.019, 0.0035), (0.019, 0.0035), (0.019, 0.0)], (0.238, -0.090, 0), "z", "steel", seg=8, keep=P)


def extension(P):
    """Extension for the crank, to reach the gear and flap sockets."""
    h = 0.39
    L.tube("ext_bar", [(0, -h, 0), (0, h, 0)], 0.0110, "steel", seg=14, keep=P)
    L.lathe("ext_socket", [(h - 0.030, 0.0110), (h - 0.026, 0.0170), (h + 0.020, 0.0170), (h + 0.022, 0.0150), (h + 0.022, 0.0090), (h, 0.0090)], O, "y", "steel", seg=16, keep=P)
    L.lathe("ext_tip", [(-h - 0.034, 0.0), (-h - 0.034, 0.0080), (-h - 0.004, 0.0085), (-h, 0.0115)], O, "y", "steel", seg=8, keep=P)
    for y in (h + 0.002, -h - 0.016):
        L.lathe("ext_pin", [(-0.020 if y > 0 else -0.013, 0.0), (-0.020 if y > 0 else -0.013, 0.0032), (0.020 if y > 0 else 0.013, 0.0032), (0.020 if y > 0 else 0.013, 0.0)], (0, y, 0), "x", "steel", seg=8, keep=P)


def radio578(P):
    """Emergency transmitter SCR-578 in its yellow bag, waisted so that it can be held between the
    knees and cranked, with the parachute it was dropped by strapped on top."""
    half, c = (0.150, 0.165, 0.108), (0, -0.062, 0)
    front = stuffed("gibson", c, half, "bag_yellow", P, p=4, n=13, crease=0.0016, pinch=lambda y: 1 - 0.17 * (1 - y * y) ** 2, seed=2.0)
    top = stuffed("gibson_chute", (0, 0.158, 0), (0.138, 0.062, 0.098), "canvas_od", P, p=4, n=9, crease=0.0014, seed=3.0)
    L.face("gibson_text", "scr578", (0, -0.140, front(0, -0.078) - 0.0), (1, 0, 0), (0, 1, 0), width=0.200, sheet="marks", lift=0.0020, keep=P)
    for x in (-0.062, 0.062):                          # webbing round both
        path = []
        for y, z in ((-0.2285, 0.0), (-0.2245, 0.085), (-0.200, 0.1115), (-0.062, 0.0955), (0.075, 0.1090), (0.110, 0.1010), (0.200, 0.0920), (0.2215, 0.060), (0.2215, -0.060), (0.200, -0.0920), (0.110, -0.1010), (0.075, -0.1090), (-0.062, -0.0955), (-0.200, -0.1115), (-0.2245, -0.085), (-0.2285, 0.0)):
            path.append((Vector((x, y, z)), Vector((0, y + 0.004, z)).normalized() if abs(y) > 0.21 else Vector((0, 0, math.copysign(1, z)))))
        L.strap("gibson_strap", path, 0.026, "webbing", keep=P)
        L.box("gibson_buckle", (x - 0.017, 0.094, 0.1045), (x + 0.017, 0.122, 0.1095), "steel", bevel=0.0015, keep=P)
    L.tube("gibson_handle", L.bend([(-0.062, 0.222, 0), (-0.055, 0.246, 0), (0.055, 0.246, 0), (0.062, 0.222, 0)], 0.02, 4), 0.0065, "webbing", seg=8, keep=P)


def chute(P):
    """Chest parachute pack, clipped to the harness only when it was needed."""
    half = (0.190, 0.122, 0.060)
    front = stuffed("pack", O, half, "canvas_od", P, p=5, n=13, crease=0.0016, seed=4.0)
    for x in (-0.070, 0.070):                          # the end flaps, folded over and pinned
        L.strap("pack_seam", [(Vector((x, y, front(x, y) + 0.0002)), Vector((0, 0, 1))) for y in (-0.100, -0.060, 0.0, 0.060, 0.100)], 0.012, "webbing", thick=0.0012, keep=P)
    for y in (-0.052, 0.052):                          # elastic bands that pulled the flaps open
        L.strap("pack_band", [(Vector((x, y, front(x, y) + 0.0014)), Vector((0, 0, 1))) for x in (-0.150, -0.110, -0.070, 0.0, 0.070, 0.110, 0.150)], 0.010, "black_web", thick=0.0016, keep=P)
        for s in (-1, 1):
            L.tube("pack_hook", [(s * 0.150, y - 0.006, front(0.150, y) + 0.002), (s * 0.162, y, front(0.158, y) + 0.003), (s * 0.150, y + 0.006, front(0.150, y) + 0.002)], 0.0016, "steel", seg=6, keep=P)
    z = front(0.118, 0) + 0.008                        # ripcord handle on the wearer's right
    L.tube("ripcord", [(0.098, -0.034, z), (0.132, -0.040, z), (0.140, 0.0, z), (0.132, 0.040, z), (0.098, 0.034, z)], 0.0042, "red", seg=8, keep=P, closed=True)
    L.box("ripcord_pocket", (0.090, -0.020, z - 0.009), (0.108, 0.020, z + 0.003), "canvas_od", bevel=0.002, keep=P)
    L.face("pack_text", "chute", (0, 0, front(0, 0)), (1, 0, 0), (0, 1, 0), width=0.098, sheet="marks", lift=0.0015, keep=P)
    for s in (-1, 1):                                  # snaps for the harness, behind
        L.tube("pack_ring", [(s * 0.105 + 0.021 * math.cos(a), 0.030 + 0.021 * math.sin(a), -0.0640) for a in (math.tau * i / 14 for i in range(14))], 0.0035, "steel", seg=6, keep=P, closed=True)
        L.tube("pack_handle", L.bend([(s * 0.184, -0.045, 0), (s * 0.206, -0.040, 0), (s * 0.206, 0.040, 0), (s * 0.184, 0.045, 0)], 0.015, 3), 0.0050, "webbing", seg=6, keep=P)


def octant(P):
    """The navigator's bubble octant, in its carrying case."""
    L.box("octant_case", (-0.115, -0.105, -0.072), (0.115, 0.105, 0.072), "bakelite", bevel=0.007, keep=P)
    L.box("octant_lid", (-0.1165, 0.040, -0.0735), (0.1165, 0.046, 0.0735), "black", bevel=0.001, keep=P)
    for x in (-0.112, 0.112):
        for y in (-0.102, 0.102):
            L.box("octant_corner", (x - 0.008, y - 0.008, -0.0745), (x + 0.008, y + 0.008, 0.0745), "steel", bevel=0.002, keep=P)
    for x in (-0.070, 0.070):
        L.box("octant_latch", (x - 0.010, 0.022, 0.072), (x + 0.010, 0.064, 0.0765), "brass", bevel=0.001, keep=P)
    L.tube("octant_handle", L.bend([(-0.050, 0.104, 0), (-0.046, 0.128, 0), (0.046, 0.128, 0), (0.050, 0.104, 0)], 0.016, 4), 0.0070, "bakelite", seg=8, keep=P)


def ammo(P):
    """Wooden packing box of 265 linked .50 calibre rounds, as opened in the waist."""
    x, y, z = 0.230, 0.150, 0.118
    L.box("crate", (-x, -y, -z), (x, y - 0.018, z), "crate", bevel=0.003, keep=P, grain="x")
    L.box("crate_lid", (-x - 0.004, y - 0.018, -z - 0.004), (x + 0.004, y, z + 0.004), "crate", bevel=0.003, keep=P, grain="x")
    for s in (-1, 1):
        for q in (-1, 1):
            L.box("crate_cleat", (min(s * x, s * (x + 0.018)), q * 0.095 - 0.022, -z), (max(s * x, s * (x + 0.018)), q * 0.095 + 0.022, z), "crate", bevel=0.003, keep=P, grain="z")
        L.tube("crate_rope", L.bend([(s * (x + 0.016), 0.074, -0.055), (s * (x + 0.030), 0.030, -0.045), (s * (x + 0.030), 0.030, 0.045), (s * (x + 0.016), 0.074, 0.055)], 0.03, 4), 0.0070, "webbing", seg=8, keep=P)
        L.box("crate_band", (s * 0.150 - 0.008, -y - 0.0008, -z - 0.0052), (s * 0.150 + 0.008, y + 0.0008, z + 0.0052), "steel", bevel=0, keep=P)
        L.face("crate_text", "crate_plate", (0, -0.012, s * z), (s, 0, 0), (0, 1, 0), width=0.270, sheet="stores", lift=0.0012, keep=P)


KINDS = {f.__name__: f for f in (o2, firstaid, co2, ctc, pistol, signals, crank, extension, radio578, chute, octant, ammo)}


# --- what holds them ---------------------------------------------------------------------------------

O2_BACK = 0.0900        # from an item's middle to the wall its bracket is screwed to
CO2_BACK = 0.0710
CTC_BACK = 0.0560


def o2_bracket(P):
    """Quarter-inch fir, painted bronze green: a slotted back, a base with a hole the bottle sits
    in, sloping sides and a spring clip (Hangar Thirteen's reproduction, from the drawings)."""
    b, t, zb, zf = 0.090, 0.0064, -0.0836, 0.0780
    L.box("o2_board", (-b, -0.186, zb - t), (b, 0.150, zb), "bronze_green", bevel=0.001, keep=P)
    for x in (-0.050, 0.050):
        for y in (0.030, 0.095):
            L.box("o2_slot", (x - 0.004, y - 0.018, zb - 0.001), (x + 0.004, y + 0.018, zb + 0.0004), "dark", bevel=0, keep=P)
    R = 0.0585
    for s in (-1, 1):
        half = [(0, zb), (s * b, zb), (s * b, zf), (0, zf)] + [(s * R * math.sin(a), R * math.cos(a)) for a in (math.pi * i / 12 for i in range(13))]
        L.prism("o2_base", half, "y", -0.1540, -0.1476, "bronze_green", keep=P)
        L.prism("o2_side", [(-0.186, zb), (-0.186, zf + t), (-0.1476, zf + t), (0.030, zb + 0.034), (0.150, zb)], "x", s * b, s * (b + t), "bronze_green", keep=P)
        arc = [(s * (0.073 + 0.0030) * math.sin(math.radians(d)), -0.050, -(0.073 + 0.0030) * math.cos(math.radians(d))) for d in range(22, 126, 13)]
        L.tube("o2_spring", [(s * 0.012, -0.050, zb + 0.002)] + arc + [(s * 0.070, -0.050, 0.058)], 0.0028, "steel", seg=6, keep=P)
    L.box("o2_lip", (-b, -0.186, zf), (b, -0.1476, zf + t), "bronze_green", bevel=0.001, keep=P)
    L.face("o2_lip_text", "o2_unit", (0, -0.1668, zf + t), (1, 0, 0), (0, 1, 0), width=0.156, sheet="marks", lift=0.0008, keep=P)
    screws("o2_screw", [(s * 0.076, y, zb) for s in (-1, 1) for y in (-0.120, 0.128)], P)


def recharger(P):
    """The 24 in hose at each station that refilled the portable bottles, looped on its hook."""
    L.lathe("rech_valve", [(-0.034, 0.0), (-0.034, 0.0090), (-0.010, 0.0090), (-0.010, 0.0140), (0.016, 0.0140), (0.016, 0.0095), (0.030, 0.0095), (0.030, 0.0)], (0, 0.060, 0.018), "x", "brass", seg=12, keep=P)
    L.box("rech_plate", (-0.054, 0.014, 0.0), (0.022, 0.080, 0.006), "bronze_green", bevel=0.001, keep=P)
    loop = L.bend([(0.030, 0.060, 0.018), (0.060, 0.054, 0.018), (0.058, -0.110, 0.020), (0.000, -0.168, 0.022), (-0.052, -0.110, 0.022), (-0.040, 0.010, 0.022), (-0.016, 0.024, 0.022)], 0.05, 6)
    L.tube("rech_hose", loop, 0.0062, "rubber", seg=8, keep=P)
    L.lathe("rech_end", [(-0.004, 0.0085), (0.026, 0.0085), (0.028, 0.0060), (0.040, 0.0060), (0.040, 0.0)], (-0.018, 0.023, 0.022), (0.88, 0.47, 0), "brass", seg=12, keep=P)
    L.face("rech_text", "recharger", (0, 0.108, 0), (1, 0, 0), (0, 1, 0), width=0.080, sheet="stores", lift=0.0016, keep=P)
    L.box("rech_back", (-0.041, 0.090, -0.001), (0.041, 0.126, 0.0010), "black", bevel=0, keep=P)
    L.tube("rech_hook", [(-0.046, 0.026, 0.004), (-0.046, 0.022, 0.020), (-0.046, 0.034, 0.032)], 0.0024, "steel", seg=6, keep=P)


def co2_bracket(P):
    z = -CO2_BACK
    L.box("co2_board", (-0.030, -0.170, z), (0.030, 0.100, z + 0.004), "bare", bevel=0.001, keep=P)
    for y in (-0.120, 0.082):
        band("co2_clamp", 0.0560, y, 0.018, "steel", P, -172, 172)
        L.box("co2_block", (-0.014, y - 0.012, z + 0.003), (0.014, y + 0.012, -0.0545), "bare", bevel=0.001, keep=P)
        L.box("co2_latch", (-0.012, y - 0.010, 0.0560), (0.016, y + 0.010, 0.0625), "steel", bevel=0.0015, keep=P)
        L.tube("co2_latch_arm", [(0.016, y, 0.0605), (0.030, y, 0.0560), (0.040, y, 0.0450)], 0.0030, "steel", seg=6, keep=P)
    screws("co2_screw", [(s * 0.020, y, z + 0.004) for s in (-1, 1) for y in (-0.155, 0.045)], P)


def ctc_bracket(P):
    z = -CTC_BACK
    L.box("ctc_board", (-0.024, -0.175, z), (0.024, 0.090, z + 0.003), "bare", bevel=0.001, keep=P)
    for y in (-0.070, 0.066):
        band("ctc_clip", 0.0400, y, 0.016, "steel", P, -118, 118)
        L.box("ctc_block", (-0.012, y - 0.010, z + 0.002), (0.012, y + 0.010, -0.0385), "bare", bevel=0.001, keep=P)
    L.lathe("ctc_cup", [(-0.170, 0.0), (-0.170, 0.0200), (-0.158, 0.0200), (-0.158, 0.0165)], O, "y", "bare", seg=16, keep=P)
    L.box("ctc_shelf", (-0.018, -0.175, z + 0.002), (0.018, -0.169, 0.012), "bare", bevel=0.001, keep=P)
    screws("ctc_screw", [(0, y, z + 0.003) for y in (-0.125, 0.0, 0.080)], P)


def holster(P):
    """Canvas holster for the flare pistol, screwed to the wall by its back. The item's own space
    has the muzzle at -Z, so this opens toward +Z."""
    rings = []
    bm = bmesh.new()
    for z, a, b in ((0.018, 0.034, 0.036), (-0.030, 0.032, 0.033), (-0.098, 0.030, 0.030), (-0.106, 0.022, 0.022)):
        rings.append([bm.verts.new(L.B((a * math.copysign(abs(math.sin(t)) ** 0.7, math.sin(t)), 0.028 + b * math.copysign(abs(math.cos(t)) ** 0.7, math.cos(t)), z))) for t in (math.tau * i / 20 for i in range(20))])
    for p, q in zip(rings, rings[1:]):
        for i in range(20):
            bm.faces.new((p[i], p[(i + 1) % 20], q[(i + 1) % 20], q[i]))
    bm.faces.new(rings[-1])
    L.add("holster", bm, "canvas_od", keep=P, smooth_angle=60)
    L.box("holster_back", (-0.044, 0.0615, -0.110), (0.044, 0.0650, 0.040), "canvas_od", bevel=0.001, keep=P)
    for z in (0.012, -0.060):
        L.box("holster_band", (-0.044, 0.0590, z - 0.009), (0.044, 0.0620, z + 0.009), "webbing", bevel=0, keep=P)
    screws("holster_screw", [(s * 0.036, 0.0650, z) for s in (-1, 1) for z in (-0.095, 0.028)], P, axis=(0, -1, 0))


def clips(spots, r, back, m="bare"):
    """Spring clips for a bar of radius r. spots: (x, y, along) with along the bar's direction."""
    def make(P):
        for x, y, along in spots:
            u = Vector(along).normalized()
            v = Vector((0, 0, 1)).cross(u)
            c = Vector((x, y, 0))
            path = [(c + (v * math.sin(a) - Vector((0, 0, 1)) * math.cos(a)) * r, v * math.sin(a) - Vector((0, 0, 1)) * math.cos(a)) for a in (math.radians(d) for d in range(-130, 131, 20))]
            L.strap("clip", path, 0.016, m, thick=0.0016, keep=P)
            h = [abs(u[0]) * 0.008 + abs(v[0]) * 0.012, abs(u[1]) * 0.008 + abs(v[1]) * 0.012]
            L.box("clip_foot", (x - h[0], y - h[1], -back), (x + h[0], y + h[1], -r), m, bevel=0.001, keep=P)
    return make
