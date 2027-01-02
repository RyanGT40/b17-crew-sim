# The cabin's equipment, compartment by compartment, nose to tail. Called by
# build_interior.py, which supplies the kit (K), the fitted hull (H) and these helpers:
#   S.solid(name, lo, hi)            collision box for something the player could walk into
#   S.chute(id, start, out, bullet)  where an ammunition chute leaves its box
#   S.gun_at(id, at, to)             a gun nobody mans: barrel axis from `at` toward `to`
#
# Layout follows the B-17G's illustrated parts book (AN 01-20EG-4) where it says what was fitted
# to 42-97385, the pilots' training manual for the emergency equipment, the Hangar Thirteen
# Foundation's survey of wartime photographs, and the Haynes B-17 manual. docs/interior.md has
# the list. Things the crew could pick up are modelled in items.py and hung here. "Left" is
# the aircraft's left (-x). Walls are lettered by station: 3 is the bulkhead behind the nose,
# 4 behind the flight deck, 5 and 6 either end of the radio room.
import math

import bmesh
from mathutils import Matrix, Vector

from airframe import CHEEK_AT, CHEEK_DIR, hatch_half
import cabin
from cabin import RADIO_FLOOR, STATION_4, STATION_5
import items
from kit import FLANGE, WEB
import turret

K = H = S = None

FACING = {"+x": ((1, 0, 0), (0, 0, -1)), "-x": ((-1, 0, 0), (0, 0, 1)), "+z": ((0, 0, 1), (1, 0, 0)), "-z": ((0, 0, -1), (-1, 0, 0))}


# --- shared pieces ------------------------------------------------------------------------

def to_wall(name, c, facing, hw, hh, m="bare", reach=0.30):
    """A block from c back to the wall behind, its far end cut to the wall's shape."""
    n, r = (Vector(v) for v in FACING[facing])
    near = [Vector(c) + r * (a * hw) + Vector((0, b * hh, 0)) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    gap = [h[1] if h else None for h in (H.ray(p, -n, reach, shell=True) for p in near)]
    if not any(gap):
        raise SystemExit(f"{name}: no wall within {reach} m behind {tuple(round(v, 2) for v in c)}")
    least = min(g for g in gap if g)
    far = []
    for p, g in zip(near, gap):
        g = (g or least) - 0.001
        while g > 0.003 and not H.inside(p - n * g):      # a frame stands in front of the wall here
            g -= 0.003
        far.append(p - n * g)
    K.block(name, near, far, m)


def mount(name, lo, hi, facing, m="bare"):
    """Four short lengths of angle holding a box off the wall behind it."""
    n, _ = FACING[facing]
    k = 0 if n[0] else 2
    c = [(a + b) / 2 for a, b in zip(lo, hi)]
    c[k] = (lo[k] if n[k] > 0 else hi[k]) + n[k] * 0.002
    for q in (-1, 1):
        p = list(c)
        p[2 - k] += q * ((hi[2 - k] - lo[2 - k]) / 2 - 0.012)
        for e in (-1, 1):
            to_wall(name + "_bracket", (p[0], p[1] + e * ((hi[1] - lo[1]) / 2 - 0.016), p[2]), facing, 0.0085, 0.0085, m)


def unit(name, region, c, facing, depth, m="crinkle", w=None, h=None, sheet="equip", bevel=0.004, fix=False, keep=None, uv_rect=None):
    """A box of equipment with a picture from the atlas on its front. c: centre of the front.
    fix brackets it to the wall behind."""
    n, r = FACING[facing]
    x0, y0, x1, y1, w_mm, h_mm = K.atlas[sheet][region]
    if w is None and h is None:
        w, h = w_mm / 1000, h_mm / 1000
    w = w or h * w_mm / h_mm
    h = h or w * h_mm / w_mm
    a = [c[i] - abs(r[i]) * w / 2 - (h / 2 if i == 1 else 0) for i in range(3)]
    b = [c[i] + abs(r[i]) * w / 2 + (h / 2 if i == 1 else 0) for i in range(3)]
    k = 0 if n[0] else 2
    lo, hi = sorted((c[k], c[k] - n[k] * depth))
    a[k], b[k] = lo, hi
    K.box(name, a, b, m, bevel=bevel)
    K.face(name + "_face", region, c, r, (0, 1, 0), width=w - 0.004, height=h - 0.004, sheet=sheet, lift=0.0012,
           keep=keep, uv_rect=uv_rect)
    if fix:
        mount(name, a, b, facing)
    return a, b


def compass_ind(c):
    """The navigator's radio compass indicator, I-82-A. Its pointer is a node of its own with its origin on
    the spindle, pointing at 0. b17_model.gd turns it."""
    unit("compass_ind", "compass_ind", c, "-z", 0.070, m="black", fix=True, sheet="stores")
    r, z = 0.0587 * 139 / 143, c[2] - 0.0034
    w, head = 0.0009, 0.0042
    outline = [(-w, -0.84), (w, -0.84), (w, 0.70), (head, 0.70), (0, 0.90), (-head, 0.70), (-w, 0.70)]
    bits = []
    K.prism("compass_pointer", [(c[0] + x, c[1] + y * r) for x, y in outline], "z", z, z + 0.0007, "radium", keep=bits)
    K.lathe("compass_spindle", [(-0.0012, 0.0), (-0.0012, 0.0030), (-0.0004, 0.0040), (0.0032, 0.0040)], (c[0], c[1], z), "z", "black", seg=14, keep=bits)
    K.join("Nav_compass_needle", bits, origin=(c[0], c[1], z))


def sign(region, c, facing, w=None, sheet="equip", lift=0.0015):
    n, r = FACING[facing]
    return K.face("sign_" + region, region, c, r, (0, 1, 0), width=w, sheet=sheet, lift=lift)


def bottle(name, c, axis, r, length, m="oxygen_yellow", label="oxygen", face=(1, 0, 0), straps=True, h=None):
    """Compressed-gas cylinder with domed ends, valve, straps and stencil."""
    d = 0.62 * r
    prof = [(-length / 2 + d * (1 - math.sin(a)), r * math.cos(a)) for a in (math.radians(v) for v in (84, 65, 45, 25, 8))]
    prof += [(-t, q) for t, q in reversed(prof)]
    K.lathe(name, prof, c, axis, m, seg=24)
    u = Vector({"x": (1, 0, 0), "y": (0, 1, 0), "z": (0, 0, 1)}[axis])
    e = Vector(c) + u * (length / 2 - 0.004)
    K.lathe(name + "_valve", [(0, 0.016), (0.022, 0.016), (0.022, 0.010), (0.040, 0.010), (0.040, 0.017), (0.052, 0.017), (0.052, 0.0)], tuple(e), axis, "brass", seg=10)
    if straps:
        for t in (-0.27, 0.27):
            K.lathe(name + "_strap", [(-0.013, r + 0.0005), (-0.013, r + 0.003), (0.013, r + 0.003), (0.013, r + 0.0005)], tuple(Vector(c) + u * (t * length)), axis, "steel", seg=24)
    if label:                                # reads the right way up from the side it faces
        along = tuple(u) if axis == "y" else (0, 0, -1 if face[0] > 0 else 1)
        K.wrap(name + "_label", label, c, along, "axis" if axis == "y" else "round", r + 0.0015, h or min(0.15, length * 0.3), face)
    if axis == "z":                          # cradles back to the wall
        s = -1 if face[0] > 0 else 1
        for t in (-0.27, 0.27):
            to_wall(name + "_cradle", (c[0] + s * r * 0.80, c[1], c[2] + t * length), "+x" if s < 0 else "-x", 0.014, r * 0.62, "strut")


def ammo_box(name, lo, hi, outlet, label=None, label_face=None, placard=None, placard_face=None):
    """Plywood ammunition box: fir panels between spruce battens, a sliding lid with a thumb
    groove, and a flanged roller where the belt leaves. outlet: z of the feed opening."""
    x0, y0, z0 = lo
    x1, y1, z1 = hi
    b, t = 0.024, 0.005
    K.box(name, (x0 + t, y0, z0 + t), (x1 - t, y1 - 0.006, z1 - t), "ply", bevel=0.0015, grain="z")
    for z, s in ((z0, 1), (z1, -1)):
        for x, q in ((x0, 1), (x1, -1)):
            K.box(name + "_post", tuple(min(p, p + d) for p, d in zip((x, y0, z), (q * b, 0, s * b))), tuple(max(p, p + d) for p, d in zip((x, y1, z), (q * b, 0, s * b))), "spruce", bevel=0.002, grain="y")
        for y in (y0 + 0.03, y1 - 0.055):
            K.box(name + "_cross", (x0 + b, y, min(z, z + s * 0.018)), (x1 - b, y + b, max(z, z + s * 0.018)), "spruce", bevel=0.002, grain="x")
    for x, q in ((x0, 1), (x1, -1)):
        K.box(name + "_rail", (min(x, x + q * 0.018), y1 - 0.030, z0 + 0.004), (max(x, x + q * 0.018), y1 + 0.004, z1 - 0.004), "spruce", bevel=0.002, grain="z")
    fwd = abs(outlet - z0) < abs(outlet - z1)
    a, c = (z0 + 0.10, z1 - 0.01) if fwd else (z0 + 0.01, z1 - 0.10)
    K.box(name + "_lid", (x0 + 0.02, y1 - 0.010, a), (x1 - 0.02, y1 - 0.001, c), "ply", bevel=0.001, grain="z")
    K.lathe(name + "_thumb", [(0, 0.020), (0.0012, 0.020), (0.0012, 0.0)], ((x0 + x1) / 2, y1 - 0.0012, c - 0.05 if fwd else a + 0.05), "y", "dark", seg=14)
    K.box(name + "_mouth", (x0 + 0.02, y1 - 0.012, min(outlet, outlet) - 0.026), (x1 - 0.02, y1 - 0.005, outlet + 0.026), "dark", bevel=0)
    zr = outlet + (0.034 if fwd else -0.034)
    w = (x1 - x0) / 2 - 0.022
    K.lathe(name + "_roller", [(-w, 0.0), (-w, 0.018), (-w + 0.004, 0.018), (-w + 0.004, 0.009), (w - 0.004, 0.009), (w - 0.004, 0.018), (w, 0.018), (w, 0.0)], ((x0 + x1) / 2, y1 + 0.004, zr), "x", "bare", seg=12)
    if label:
        c = {"-x": (x0 + t, 0, 0), "+x": (x1 - t, 0, 0), "+z": (0, 0, z1 - t), "-z": (0, 0, z0 + t)}[label_face]
        mid = [c[i] or (lo[i] + hi[i]) / 2 for i in range(3)]
        span = (z1 - z0) if "x" in label_face else (x1 - x0)
        sign(label, tuple(mid), label_face, w=min(span - 0.06, K.atlas["marks"][label][4] / 1000), sheet="marks", lift=0.0015)
    if placard:
        c = {"-x": (x0 + t, 0, 0), "+x": (x1 - t, 0, 0)}[placard_face]
        sign(placard, (c[0], y1 - 0.095, (z0 + z1) / 2), placard_face, w=min(z1 - z0 - 0.06, 0.26))


BRACKETS = {"o2": (items.o2_bracket, items.O2_BACK, 0.096, -0.186, 0.150),
            "co2": (items.co2_bracket, items.CO2_BACK, 0.030, -0.170, 0.100),
            "ctc": (items.ctc_bracket, items.CTC_BACK, 0.024, -0.175, 0.090)}


def hang(kind, where, y, facing, x=None, z=None):
    """A bottle in its bracket: on the bulkhead whose face is at z, or on the side of the hull at
    station z, its board upright on blocks cut to the wall."""
    make, back, hw, lo, hi = BRACKETS[kind]
    n, _ = FACING[facing]
    if n[2]:
        at = (x, y, z + n[2] * back)
    else:
        s = -n[0]
        w = H.wall_min(z - hw, z + hw, y + lo, y + hi, s) - 0.014
        at = (s * (w - back), y, z)
        for q in (-1, 1):
            for h in (lo + 0.030, hi - 0.030):
                to_wall(kind + "_block", (s * (w - 0.002), y + h, z + q * (hw - 0.013)), facing, 0.012, 0.014)
    items.fixed(make, at, n)
    items.place(kind, where, at, n)


def recharge(y, facing, x=None, z=None):
    """The hose that refills walk-around bottles."""
    n, _ = FACING[facing]
    if n[2]:
        at = (x, y, z)
    else:
        s = -n[0]
        w = H.wall_min(z - 0.045, z + 0.045, y + 0.02, y + 0.13, s) - 0.006
        at = (s * w, y, z)
        for h in (0.060, 0.108):
            to_wall("rech_block", (s * (w - 0.001), y + h, z), facing, 0.018, 0.012)
    items.fixed(items.recharger, at, n)


def against(o, d, off):
    """The point `off` in from the lining that a ray from o along d meets, and the way it faces."""
    p, _, _, n = H.ray(o, d, shell=True)
    return p + n * off, n


def gap_behind(at, n, x, y, up=(0, 1, 0), default=0.0):
    """How far the wall is behind a point (x, y) of something flat at `at` that faces n, or
    `default` if there is no wall there."""
    n = Vector(n).normalized()
    r = Vector(up).cross(n).normalized()
    h = H.ray(Vector(at) + r * x + n.cross(r) * y + n * 0.002, -n, 0.12, shell=True)
    return h[1] - 0.002 if h else default


def first_aid(where, at, n):
    """A kit on its four studs. at: its middle; n: the way it faces, off the wall 51 mm behind."""
    def studs(P):
        for x in (-0.092, 0.092):
            for y in (-0.050, 0.050):
                items.L.lathe("kit_stud", [(-gap_behind(at, n, x, y, default=0.053) - 0.002, 0.0060), (-0.030, 0.0060)], (x, y, 0), "z", "black", seg=8, keep=P)
    items.fixed(studs, tuple(at), tuple(n))
    items.place("firstaid", where, tuple(at), tuple(n))


def wall_plate(region, at, n, w=None, sheet="stores", m="black", tray=0.0, up=(0, 1, 0)):
    """A placard on a thin plate, on posts that reach the wall behind. tray: the depth of a rim round it."""
    x0, y0, x1, y1, w_mm, h_mm = K.atlas[sheet][region]
    w = w or w_mm / 1000
    h = w * h_mm / w_mm
    L = items.L

    def make(P):
        e = 0.006 if tray else 0.0
        L.box("plate", (-w / 2 - e, -h / 2 - e, -0.003), (w / 2 + e, h / 2 + e, 0.0), m, bevel=0, keep=P)
        L.face("plate_face", region, (0, 0, 0), (1, 0, 0), (0, 1, 0), width=w, sheet=sheet, lift=0.0008, keep=P)
        if tray:
            for a, b in (((-w / 2 - e, -h / 2 - e), (w / 2 + e, -h / 2)), ((-w / 2 - e, h / 2), (w / 2 + e, h / 2 + e)), ((-w / 2 - e, -h / 2), (-w / 2, h / 2)), ((w / 2, -h / 2), (w / 2 + e, h / 2))):
                L.box("tray", (*a, -0.003), (*b, tray), m, bevel=0.0008, keep=P)
        for x in (-w / 2 + 0.008, w / 2 - 0.008):
            for y in (-h / 2 + 0.008, h / 2 - 0.008):
                L.lathe("plate_post", [(-max(0.004, gap_behind(at, n, x, y, up) + 0.002), 0.0045), (-0.002, 0.0045)], (x, y, 0), "z", "bare", seg=6, keep=P)
    items.fixed(make, tuple(at), tuple(n), up)


def printed(region, surface, a, b, width, sheet="marks"):
    """Lettering that follows a cushion. surface is what K.cushion returned; (a, b) is the middle."""
    x0, y0, x1, y1, w_mm, h_mm = K.atlas[sheet][region]
    height = width * h_mm / w_mm
    bm = bmesh.new()
    uv = bm.loops.layers.uv.verify()
    n, m = 12, 5
    rows = [[bm.verts.new(K.B(surface(a + width * (i / n - 0.5), b + height * (j / m - 0.5), 0.0012)[0])) for i in range(n + 1)] for j in range(m + 1)]
    for j in range(m):
        for i in range(n):
            f = bm.faces.new((rows[j][i], rows[j][i + 1], rows[j + 1][i + 1], rows[j + 1][i]))
            for l, (p, q) in zip(f.loops, ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))):
                l[uv].uv = (x0 + (x1 - x0) * (1 - p / n), 1.0 - (y1 + (y0 - y1) * q / m))
    K._flat("printed", bm, sheet, None)


def alarm_bell(at, n, up=(0, 1, 0)):
    """The bail-out bell, with the amber lamp that called a man to the interphone."""
    L = items.L

    def make(P):
        L.lathe("bell_base", [(0, 0.030), (0.010, 0.030), (0.012, 0.0)], (0, 0, 0), "z", "black", seg=18, keep=P)
        L.lathe("bell", [(0.012, 0.050), (0.016, 0.052), (0.030, 0.047), (0.040, 0.034), (0.046, 0.016), (0.047, 0.0)], (0, 0, 0), "z", "bare", seg=26, keep=P)
        L.lathe("bell_nut", [(0.046, 0.007), (0.052, 0.007), (0.054, 0.0)], (0, 0, 0), "z", "steel", seg=6, keep=P)
        L.box("bell_coils", (-0.020, -0.094, 0.0), (0.020, -0.050, 0.026), "black", bevel=0.003, keep=P)
        L.tube("bell_clapper", [(0.0, -0.058, 0.024), (0.014, -0.050, 0.026)], 0.0030, "steel", seg=6, keep=P)
        L.lathe("call_base", [(0, 0.019), (0.012, 0.019), (0.014, 0.015)], (0, 0.090, 0), "z", "black", seg=16, keep=P)
        L.lathe("call_lamp", [(0.012, 0.014), (0.020, 0.0135), (0.027, 0.0085), (0.029, 0.0)], (0, 0.090, 0), "z", "amber", seg=14, keep=P)
    items.fixed(make, tuple(at), tuple(n), up)


def desk_lamp(foot, elbow, head, aim):
    """A lamp on a jointed arm, clamped to the edge of a table."""
    f, e, h = Vector(foot), Vector(elbow), Vector(head)
    K.lathe("lamp_clamp", [(-0.030, 0.0), (-0.030, 0.012), (-0.024, 0.012), (-0.024, 0.006), (0.0, 0.006), (0.0, 0.016), (0.010, 0.016), (0.014, 0.008), (0.022, 0.008)], tuple(f), "y", "black", seg=12)
    for a, b in ((f + Vector((0, 0.018, 0)), e), (e, h)):
        side = (b - a).cross(Vector((0, 1, 0))).normalized() * 0.006
        for q in (-1, 1):
            K.tube("lamp_arm", [tuple(a + side * q), tuple(b + side * q)], 0.0028, "black", seg=6)
    for p in (e, h, f + Vector((0, 0.018, 0))):
        d = (e - f).cross(Vector((0, 1, 0))).normalized()
        K.lathe("lamp_joint", [(-0.012, 0.0), (-0.012, 0.0075), (0.012, 0.0075), (0.012, 0.0)], tuple(p), tuple(d), "steel", seg=10)
    K.lathe("lamp_shade", [(-0.012, 0.0), (-0.010, 0.012), (0.022, 0.016), (0.050, 0.036), (0.062, 0.038), (0.062, 0.0355), (0.050, 0.0335), (0.022, 0.0135)], tuple(h), aim, "black", seg=18, caps=False)
    K.lathe("lamp_bulb", [(-0.011, 0.0), (-0.009, 0.0115), (0.022, 0.010), (0.030, 0.013), (0.044, 0.014), (0.052, 0.008), (0.054, 0.0)], tuple(h), aim, "lamp", seg=12)


def oxygen_station(wall_x, y, z, facing, jack=True, gap=0.128, heat=True):
    """Regulator, flow indicator, interphone box and suit heater, as fitted at every crew position."""
    s = -1 if facing == "+x" else 1          # which way is outboard
    x = wall_x
    unit("o2_reg", "oxygen", (x, y, z), facing, 0.05, w=0.115, fix=True)
    unit("o2_flow", "flow", (x, y, z + gap), facing, 0.05, w=0.115, fix=True)
    if jack:
        unit("jack", "jackbox", (x, y - 0.118, z), facing, 0.045, w=0.110, fix=True)
    if heat:                                 # for the electrically heated suit
        unit("suit_heat", "rheostat", (x, y - 0.118, z + gap), facing, 0.045, w=0.062, fix=True, sheet="stores")
    # the mask hose hangs from the bottom of the regulator, with its coupling on the end
    pts = [(x + s * 0.024, y - 0.05, z + gap / 2), (x + s * 0.024, y - 0.10, z + gap / 2), (x - s * 0.035, y - 0.24, z + gap / 2 + 0.01), (x - s * 0.030, y - 0.40, z + gap / 2 + 0.005)]
    turret.hose(K, "o2_hose", pts, 0.0150, pitch=0.0075)
    K.lathe("o2_hose_end", [(-0.012, 0.0150), (0.030, 0.0150), (0.034, 0.0115), (0.052, 0.0115), (0.052, 0.0)], pts[-1], (0, -1, 0), "bare", seg=10)


def leaf(P, outline, z0, z1, m, window=None):
    """A flat door leaf between z0 and z1. window = (x0, y0, x1, y1) leaves a hole in it: the leaf
    is then made in two halves that meet above and below the hole."""
    if not window:
        K.prism("leaf", outline, "z", z0, z1, m, keep=P, grain="y")
        return
    x0, y0, x1, y1 = window
    lo, hi = min(p[1] for p in outline), max(p[1] for p in outline)
    for s, edge in ((-1, x0), (1, x1)):
        side = sorted((p for p in outline if p[0] * s > 0.001), key=lambda p: p[1])
        K.prism("leaf", [(0, lo)] + side + [(0, hi), (0, y1), (edge, y1), (edge, y0), (0, y0)], "z", z0, z1, m, keep=P, grain="y")


def door(name, d, z, f, angle, faces, window=None):
    """A plywood bulkhead door, hinged on the aircraft's left, as a node that turns about its hinge:
    0 degrees is shut. d: the doorway it shuts; z: the bulkhead's face; f: which way that looks;
    faces: placards, as (region, x, y, width, 1 for the face you see when it's shut or -1)."""
    P = []
    g, t = 0.006, 0.019
    hw, y0, y1, r = d["hw"] + 0.012, d["y0"] + 0.004, d["y1"] + 0.012, d["r"]
    arc = [(hw - r + r * math.cos(a), y1 - r + r * math.sin(a)) for a in (math.pi / 2 * i / 8 for i in range(9))]
    outline = [(-hw + 0.03, y0), (hw - 0.03, y0), (hw, y0 + 0.03)] + arc + [(-x, y) for x, y in reversed(arc)] + [(-hw, y0 + 0.03)]
    a, b = sorted((z + f * g, z + f * (g + t)))
    leaf(P, outline, a, b, "ply_door", window)
    front, back = z + f * (g + t), z + f * g
    n = Vector((0, 0, f))
    right = Vector((f, 0, 0))
    if window:                                          # a frame round the opening, and expanded metal in it
        x0, w0, x1, w1 = window
        for p, q in (((x0 - 0.022, w0 - 0.022), (x1 + 0.022, w0)), ((x0 - 0.022, w1), (x1 + 0.022, w1 + 0.022)), ((x0 - 0.022, w0), (x0, w1)), ((x1, w0), (x1 + 0.022, w1))):
            for e in (front, back):
                K.box("door_bead", (*p, e - 0.004), (*q, e + 0.004), "spruce", bevel=0.001, keep=P)
        mid, step, W, Hh = (front + back) / 2, 0.026, x1 - x0, w1 - w0
        for i in range(int((W + Hh) / step) + 1):
            c = i * step
            for q in (1, -1):
                pts = [(max(0.0, c - Hh), min(c, Hh)), (min(c, W), max(0.0, c - W))]
                pts = [(x0 + u if q > 0 else x1 - u, w0 + v, mid + q * 0.0012) for u, v in pts]
                if (Vector(pts[0]) - Vector(pts[1])).length > 0.01:
                    K.tube("door_mesh", pts, 0.0016, "bare", seg=4, keep=P)
    for e, q in ((front, 1), (back, -1)):               # battens across the leaf
        for y in (y0 + 0.035, y0 + 0.40) if window else (y0 + 0.035, (y0 + y1) / 2, y1 - r - 0.02):
            K.box("door_batten", (-hw + 0.012, y - 0.022, min(e, e + q * f * 0.005)), (hw - 0.012, y + 0.022, max(e, e + q * f * 0.005)), "ply_door", bevel=0.001, keep=P, grain="x")
    yl = (y0 + y1) / 2 - 0.06
    for e, q in ((front, 1), (back, -1)):               # latch plate and lever, both sides
        c = e + q * f * 0.0052
        K.box("door_latch", (hw - 0.092, yl - 0.055, min(c, c - q * f * 0.004)), (hw - 0.014, yl + 0.055, max(c, c - q * f * 0.004)), "bare", bevel=0.001, keep=P)
        K.lathe("door_spindle", [(0, 0.011), (0.020, 0.009), (0.024, 0.0)], (hw - 0.048, yl, c), (0, 0, q * f), "bare", seg=12, keep=P)
        K.tube("door_lever", K.bend([(hw - 0.048, yl, c + q * f * 0.017), (hw - 0.120, yl, c + q * f * 0.020), (hw - 0.150, yl - 0.006, c + q * f * 0.012)], 0.02, 3), 0.0068, "bare", seg=8, keep=P)
    for y in (y0 + 0.12, y1 - r - 0.06):                # hinges
        K.lathe("door_hinge", [(-0.040, 0.0), (-0.040, 0.0075), (0.040, 0.0075), (0.040, 0.0)], (-hw - 0.004, y, z + f * 0.0075), "y", "steel", seg=10, keep=P)
        K.box("door_hinge_leaf", (-hw - 0.002, y - 0.036, min(front, front + f * 0.002)), (-hw + 0.045, y + 0.036, max(front, front + f * 0.002)), "steel", bevel=0, keep=P)
        K.box("door_hinge_plate", (-hw - 0.050, y - 0.036, min(z, z + f * 0.0025)), (-hw - 0.004, y + 0.036, max(z, z + f * 0.0025)), "steel", bevel=0)
    for region, x, y, w, q in faces:
        e, k = (front, 1) if q > 0 else (back, -1)
        K.face("door_card", region, (x, y, e + k * f * 0.0055), right * k, (0, 1, 0), width=w, sheet="stores", lift=0.0008, keep=P)
    ob = K.join("Door_" + name, P, origin=(-hw - 0.004, y0, z + f * 0.0075))
    ob.matrix_world = Matrix.Translation(ob.location) @ Matrix.Rotation(math.radians(angle), 4, "Z")
    return ob


def pull_handle(at, n, up=(0, 1, 0)):
    """A red T-handle on a cable, for things worked in an emergency."""
    L = items.L

    def make(P):
        L.box("pull_clip", (-0.030, -0.012, 0.0), (0.030, 0.012, 0.010), "bare", bevel=0.001, keep=P)
        L.lathe("pull_rod", [(0.004, 0.0045), (0.052, 0.0045)], (0, 0, 0), "z", "steel", seg=8, keep=P)
        L.lathe("pull_bar", [(-0.052, 0.0), (-0.050, 0.0085), (0.050, 0.0085), (0.052, 0.0)], (0, 0, 0.056), "x", "red", seg=12, keep=P)
    items.fixed(make, tuple(at), tuple(n), up)


def lever(name, a, b, knob_r, m="bare", knob="black", r=0.0035, keep=None):
    K.tube(name, [a, b], r, m, seg=6, keep=keep)
    d = (Vector(b) - Vector(a)).normalized()
    K.lathe(name + "_knob", [(-knob_r, 0.0), (-knob_r * 0.7, knob_r * 0.72), (0, knob_r), (knob_r * 0.7, knob_r * 0.72), (knob_r, 0.0)], b, tuple(d), knob, seg=10, keep=keep)


# --- nose ------------------------------------------------------------------------------------

def bombardier_seat(fl):
    """A thick cushion on two bent tubes that stand astride the chin turret's cover, with a lap
    strap, and a small oval back on a single strut (parts book, figure 83)."""
    K.lathe("chin_cover", [(0, 0.262), (0.045, 0.262), (0.060, 0.252), (0.060, 0.228)], (0, fl, -10.24), "y", "bare", seg=32, caps=False)
    K.lathe("chin_dome", [(0.058, 0.231), (0.075, 0.155), (0.080, 0.0)], (0, fl, -10.24), "y", "pane", seg=32)
    for s in (-1, 1):
        feet = [(min(0.275, H.wall_min(z - 0.026, z + 0.026, fl + 0.002, fl + 0.030, s) - 0.034), z) for z in (-10.40, -10.06)]
        (xa, za), (xb, zb) = feet
        K.tube("bomb_seat_leg", K.bend([(s * xa, fl + 0.004, za), (s * 0.160, -0.705, -10.40), (s * 0.160, -0.705, -10.11), (s * xb, fl + 0.004, zb)], 0.07, 6), 0.0125, "bronze_green", seg=12)
        for x, z in feet:
            K.lathe("bomb_seat_foot", [(0, 0.026), (0.004, 0.026), (0.012, 0.014)], (s * x, fl, z), "y", "steel", seg=14)
    for z in (-10.36, -10.16):
        K.tube("bomb_seat_cross", [(-0.160, -0.705, z), (0.160, -0.705, z)], 0.0090, "bronze_green", seg=8)
    K.box("bomb_seat_pan", (-0.175, -0.698, -10.43), (0.175, -0.680, -10.09), "bronze_green", bevel=0.004)
    seat = K.cushion("bomb_seat", (0, -0.630, -10.26), (0.40, 0.100, 0.37), "cushion", sat=0.012)
    for s in (-1, 1):
        belt = [(Vector((s * 0.204, -0.690, -10.20)), Vector((s, 0, 0))), (Vector((s * 0.203, -0.625, -10.21)), Vector((s, 0.3, 0)).normalized())]
        belt += [seat(s * a, b, 0.0015) for a, b in ((0.170, 0.040), (0.120, 0.035), (0.070, 0.030), (0.020, 0.028))]
        K.strap("bomb_seat_belt", belt, 0.045, "webbing")
    p, _ = seat(0.0, 0.028, 0.005)
    K.box("bomb_seat_buckle", (p.x - 0.027, p.y - 0.003, p.z - 0.024), (p.x + 0.027, p.y + 0.005, p.z + 0.024), "steel", bevel=0.002)
    K.cushion("bomb_seat_back", (0, -0.350, -10.035), (0.30, 0.165, 0.055), "cushion", turn=8, crown=0.012)
    K.strap("bomb_seat_strut", [(Vector(p), Vector(n)) for p, n in (((0, -0.698, -10.14), (0, -1, 0)), ((0, -0.698, -10.05), (0, -1, 0.1)), ((0, -0.680, -10.012), (0, -0.7, 0.7)), ((0, -0.62, -9.998), (0, 0, 1)), ((0, -0.36, -9.998), (0, -0.1, 1)), ((0, -0.30, -10.004), (0, -0.1, 1)))], 0.040, "bronze_green", thick=0.005)
    S.solid("bomb_seat", (-0.20, fl, -10.44), (0.20, -0.27, -9.99))


def nose():
    fl = -1.01
    z3 = H.bulkhead(-0.6, 0.02, -8.48, -1)      # Station 3, the rear bulkhead
    bombardier_seat(fl)

    # Norden sight, on the centreline behind the flat pane: stabiliser below, sight head on top
    sb = max(H.skin_y(0.0, z, False, -0.6) for z in (-10.72, -10.64)) + 0.002
    K.lathe("norden_post", [(0, 0.05), (0.02, 0.05), (0.03, 0.026), (-0.73 - sb, 0.026)], (0.0, sb, -10.68), "y", "steel", seg=14)
    unit("norden_stab", "norden", (0.0, -0.655, -10.555), "+z", 0.26, w=0.215)
    K.lathe("norden_head", [(0, 0.095), (0.09, 0.095), (0.10, 0.085), (0.13, 0.060), (0.13, 0.0)], (-0.01, -0.572, -10.70), "y", "black", seg=22)
    K.lathe("norden_tube", [(0, 0.022), (0.10, 0.022), (0.10, 0.030), (0.135, 0.026), (0.135, 0.0)], (-0.01, -0.47, -10.72), (0, 0.80, 0.60), "black", seg=14)
    K.lathe("norden_knob", [(0, 0.020), (0.03, 0.020), (0.03, 0.0)], (0.085, -0.52, -10.70), "x", "bare", seg=12)

    # Left wall, forward: bomb control panel under the window, and the bombardier's charts over it
    w = H.wall_min(-10.36, -10.04, -0.70, -0.40, -1)
    unit("bomb_panel", "bombpanel", (-w + 0.09, -0.53, -10.20), "+x", 0.07, w=0.33, fix=True)
    K.tube("bomb_conduit", K.bend([(-w + 0.05, -0.645, -10.10), (-w + 0.05, -0.90, -10.10), (-w + 0.12, -0.99, -9.9)], 0.06), 0.012, "bare")
    at, n = against((0, 0.125, -9.785), (-1, 0, 0), 0.020)
    wall_plate("glide_chart", at, n, w=0.165)
    at, n = against((0, -0.085, -9.785), (-1, 0, 0), 0.022)
    wall_plate("data_cards", at, n, w=0.165, m="bronze_green", tray=0.016)

    # Right wall, forward: the bombardier's oxygen and interphone, and a walk-around bottle
    w = H.wall_min(-10.22, -9.95, -0.17, 0.08, 1)
    oxygen_station(w - 0.065, 0.02, -10.15, "-x")
    hang("o2", "nose_right", -0.17, "-x", z=-9.79)
    recharge(0.10, "-x", z=-9.79)

    # Chin turret controls on their swinging arm, stowed to the right
    x = 0.53
    foot = max(H.skin_y(x + q, -10.02, False, -0.5) for q in (-0.05, 0.05)) - 0.004
    K.lathe("chin_arm_base", [(0, 0.055), (0.018, 0.055), (0.03, 0.03), (0.06, 0.03)], (x, foot, -10.02), "y", "black", seg=16)
    K.tube("chin_arm", K.bend([(x, foot + 0.05, -10.02), (x, -0.60, -10.02), (x + 0.03, -0.52, -10.18)], 0.08), 0.020, "black", seg=10)
    K.box("chin_yoke", (x - 0.05, -0.555, -10.24), (x + 0.11, -0.495, -10.16), "crinkle", bevel=0.008)
    for s in (-1, 1):
        K.lathe("chin_grip", [(-0.055, 0.012), (-0.045, 0.017), (0.045, 0.016), (0.055, 0.010)], (x + 0.03 + s * 0.10, -0.50, -10.21), "y", "black", seg=10)

    # Two ammunition boxes for the cheek guns, strapped together on the right
    x0 = min(0.32, H.wall_min(-9.72, -9.30, fl + 0.01, -0.62, 1) - 0.36)
    for i in (0, 1):
        a = x0 + i * 0.178
        ammo_box(f"cheek_box_{i}", (a, fl, -9.72), (a + 0.174, -0.60, -9.30), -9.66,
                 label="cheek_rounds" if i == 0 else None, label_face="+z",
                 placard="cheek_box" if i == 0 else None, placard_face="-x")
    for y in (-0.90, -0.70):
        K.box("cheek_strap", (x0 - 0.002, y, -9.722), (x0 + 0.354, y + 0.025, -9.298), "webbing", bevel=0)
    S.solid("cheek_boxes", (x0, fl, -9.72), (x0 + 0.352, -0.58, -9.30))
    # Right gun: straight up from the outer box. Left gun: round in front of the bombardier.
    S.chute("cheekR", (x0 + 0.265, -0.585, -9.66), (0, 1, 0), (0, 0, 0), via=[(0.63, -0.28, -9.50)])
    S.chute("cheekL", (x0 + 0.087, -0.585, -9.66), (0, 0.6, -0.8), (0, 0, 0),
            via=[(0.40, -0.62, -9.95), (0.36, -0.86, -10.32), (0.02, -0.885, -10.47), (-0.33, -0.83, -10.30), (-0.53, -0.77, -9.99), (-0.62, -0.42, -9.62)])
    for s, side in ((-1, "L"), (1, "R")):
        mount = Vector((s * CHEEK_AT[0], CHEEK_AT[1], CHEEK_AT[2]))      # the socket in the window's front pane
        d = Vector((s * CHEEK_DIR[0], CHEEK_DIR[1], CHEEK_DIR[2])).normalized()
        S.gun_at("cheek" + side, tuple(mount - d * 0.20), tuple(mount + d))
        # held up by bungee cord from the ceiling
        hang_at = mount - d * 0.72
        x = hang_at.x * 0.80
        top = H.skin_y(x, hang_at.z, True) - 0.006
        K.tube("gun_cord", [(hang_at.x, hang_at.y + 0.06, hang_at.z), (x, top - 0.045, hang_at.z)], 0.006, "webbing", seg=6)
        K.tube("cord_eye", [(x + 0.014 * math.cos(a), top - 0.030 + 0.014 * math.sin(a), hang_at.z) for a in (2 * math.pi * i / 12 for i in range(12))], 0.003, "steel", seg=5, closed=True)
        K.lathe("cord_plate", [(-0.016, 0.004), (-0.004, 0.020), (0.0, 0.020), (0.0, 0.0)], (x, top + 0.002, hang_at.z), "y", "steel", seg=12)

    # Navigator's table against the left wall, below the cheek gun's butt
    w = H.wall_min(-9.12, -8.52, -0.44, -0.38, -1)
    K.box("nav_table", (-w + 0.02, -0.425, -9.12), (-0.40, -0.400, -8.50), "ply", bevel=0.004, grain="z")
    K.box("nav_edge", (-0.415, -0.440, -9.12), (-0.395, -0.392, -8.50), "spruce", bevel=0.003, grain="z")
    K.tube("nav_leg", [(-0.43, fl, -9.08), (-0.43, -0.425, -9.08)], 0.013, "bare")
    # Both sheets face the navigator. Godot prints them side by side on a single 1024 x 576 texture.
    papers = []
    K.face("nav_chart", "chart", (-0.68, -0.3985, -8.80), (0, 0, -1), (-1, 0, 0), width=0.44, height=0.33,
           lift=0.001, keep=papers, uv_rect=(0, 0, 0.75, 1))
    K.face("nav_log", "log", (-0.485, -0.3985, -8.66), (0, 0, -1), (-1, 0, 0), width=0.10, height=0.14,
           lift=0.002, keep=papers, uv_rect=(0.75, 0, 1, 358 / 576))
    K.join("Nav_papers", papers)
    K.tube("nav_pencil", [(-0.56, -0.394, -8.70), (-0.46, -0.394, -8.80)], 0.0035, "band_yellow", seg=6)
    for s in (-1, 1):                       # dividers lying open on the chart
        K.tube("nav_dividers", [(-0.72, -0.394, -8.86), (-0.72 + s * 0.018, -0.394, -8.75)], 0.0018, "steel", seg=5)
    K.lathe("nav_lamp_foot", [(0, 0.024), (0.006, 0.024), (0.011, 0.009), (0.020, 0.008)], (-0.86, -0.16, z3), (0, 0, -1), "black", seg=12)
    lamp = K.bend([(-0.86, -0.16, z3 - 0.005), (-0.86, -0.10, -8.62), (-0.76, -0.12, -8.72)], 0.05)
    K.tube("nav_lamp_neck", lamp, 0.006, "black", seg=6)
    K.lathe("nav_lamp", [(0, 0.014), (0.03, 0.022), (0.065, 0.040), (0.062, 0.036), (0.03, 0.016)], (-0.76, -0.12, -8.72), (0.15, -1, -0.1), "black", seg=14, caps=False)
    K.lathe("nav_bulb", [(0.03, 0.0), (0.035, 0.014), (0.055, 0.016), (0.062, 0.0)], (-0.76, -0.12, -8.72), (0.15, -1, -0.1), "lamp", seg=10)
    # under it, the amplifiers for the turbo regulators and autopilot, on a rack
    for row in range(2):
        y = fl + 0.028 + row * 0.150
        K.box("amp_rack", (-0.700, y - 0.012, -9.045), (-0.470, y, -8.505), "bare", bevel=0.002)
        for i in range(3):
            unit("turbo_amp", "amplifier", (-0.480, y + 0.062, -8.600 - i * 0.178), "+x", 0.20, m="grey", w=0.160, sheet="stores")
    for z in (-9.040, -8.512):
        for x in (-0.694, -0.476):
            K.tube("amp_post", [(x, fl, z), (x, fl + 0.310, z)], 0.0070, "bare", seg=6)
    S.solid("nav_table", (-w, fl, -9.12), (-0.40, -0.38, -8.50))

    # Rear bulkhead, left of the crawlway: the navigator's oxygen, interphone and radio compass
    for x, s in ((-0.60, -1), (0.52, 1)):
        unit("s3_reg", "oxygen", (x, 0.02, z3 - 0.050), "-z", 0.045, w=0.12, fix=True)
        unit("s3_flow", "flow", (x + s * 0.135, 0.02, z3 - 0.050), "-z", 0.045, w=0.12, fix=True)
        unit("s3_jack", "jackbox", (x, -0.105, z3 - 0.050), "-z", 0.045, w=0.11, fix=True)
        turret.hose(K, "s3_hose", [(x + s * 0.068, -0.03, z3 - 0.030), (x + s * 0.068, -0.10, z3 - 0.030), (x + s * 0.075, -0.24, z3 - 0.075), (x + s * 0.070, -0.33, z3 - 0.060)], 0.0150, pitch=0.0075)
        K.lathe("s3_hose_end", [(-0.012, 0.0150), (0.030, 0.0150), (0.034, 0.0115), (0.052, 0.0115), (0.052, 0.0)], (x + s * 0.070, -0.33, z3 - 0.060), (0, -1, 0), "bare", seg=10)
    unit("compass_box", "compass_box", (-0.365, 0.180, z3 - 0.115), "-z", 0.105, fix=True, sheet="stores")
    compass_ind((-0.552, 0.170, z3 - 0.075))
    unit("nav_switches", "nav_switches", (-0.735, -0.100, z3 - 0.045), "-z", 0.040, w=0.125, fix=True, sheet="stores")
    for x in (-0.150, -0.020):
        wall_plate("compass_card", (x, 0.085, z3 - 0.004), (0, 0, -1), w=0.115)
    hang("o2", "nose_navigator", -0.140, "-z", x=-0.365, z=z3)
    recharge(-0.150, "-z", x=-0.190, z=z3)
    alarm_bell((-0.345, -0.560, z3), (0, 0, -1))
    # right of it: spare lamps, and the fire extinguisher
    unit("spare_lamps", "spare_lamps", (0.165, 0.235, z3 - 0.075), "-z", 0.070, m="black", w=0.150, fix=True, sheet="stores")
    hang("co2", "nose", -0.610, "-z", x=0.395, z=z3)
    at, n = against((0, 0.235, -8.80), (1, 0, 0), 0.051)
    first_aid("nose", at, n)
    # what the two of them brought aboard: parachute packs and the octant in its case
    items.place("chute", "navigator", (0.560, fl + 0.068, -9.075), (0, 1, 0), (-1, 0, 0))
    items.place("chute", "bombardier", (-0.565, fl + 0.068, -9.440), (0, 1, 0), (1, 0, 0))
    items.place("octant", "navigator", (0.600, fl + 0.106, -8.590), (0, 0, -1))
    # navigator's shelf over the rear window, with the compass amplifier on it
    w = H.wall_min(-9.0, -8.56, 0.09, 0.26, -1)
    K.box("nav_shelf", (-w + 0.01, 0.075, -9.02), (-w + 0.23, 0.088, -8.54), "bare", bevel=0.002)
    for z in (-8.94, -8.62):
        to_wall("shelf_bracket", (-w + 0.10, 0.063, z), "+x", 0.008, 0.013)
    K.box("amplifier", (-w + 0.03, 0.088, -8.96), (-w + 0.20, 0.235, -8.70), "crinkle", bevel=0.006)
    K.box("amplifier_lid", (-w + 0.027, 0.205, -8.963), (-w + 0.203, 0.211, -8.697), "black", bevel=0.001)
    sign("data", (-w + 0.20, 0.158, -8.785), "+x", w=0.085)
    for z in (-8.94, -8.86):                     # its plugs, and the leads down the wall from them
        K.lathe("amplifier_plug", [(0, 0.017), (0.012, 0.017), (0.012, 0.013), (0.034, 0.013), (0.034, 0.0)], (-w + 0.20, 0.135, z), "x", "bare", seg=12)
    for x in (-w + 0.055, -w + 0.175):
        for z in (-8.935, -8.725):
            K.lathe("amplifier_foot", [(0, 0.009), (0.004, 0.009), (0.006, 0.0)], (x, 0.235, z), "y", "steel", seg=8)
    # drift recorder: a periscope through the floor under the rear right window
    x, z = 0.68, -8.80
    K.lathe("drift", [(0, 0.075), (0.02, 0.075), (0.03, 0.050), (0.52, 0.050), (0.53, 0.058), (0.56, 0.058)], (x, fl, z), "y", "crinkle", seg=22)
    K.lathe("drift_ring", [(0.560, 0.064), (0.575, 0.064), (0.580, 0.058)], (x, fl, z), "y", "bare", seg=32)
    K.box("drift_head", (x - 0.080, fl + 0.580, z - 0.070), (x + 0.062, fl + 0.690, z + 0.070), "crinkle", bevel=0.012)
    K.face("drift_dial", "drift_plate", (x - 0.012, fl + 0.690, z), (0, 0, -1), (1, 0, 0), width=0.088, sheet="stores", lift=0.001)
    K.lathe("drift_eye", [(0, 0.024), (0.040, 0.024), (0.040, 0.029), (0.058, 0.030), (0.074, 0.036), (0.076, 0.033), (0.058, 0.022), (0.050, 0.0)], (x - 0.074, fl + 0.640, z), (-0.86, 0.50, 0), "rubber", seg=18)
    for q in (-1, 1):
        K.lathe("drift_knob", [(0.068, 0.020), (0.074, 0.022), (0.088, 0.022), (0.092, 0.018), (0.092, 0.0)], (x - 0.010, fl + 0.632, z), (0, 0, q), "black", seg=18)
    # heating duct along the right wall to the bombsight window
    duct = [(H.wall(z, -0.80, 1) - 0.085, -0.80, z) for z in (-8.62, -8.95, -9.3, -9.65, -10.0, -10.3)]
    K.tube("heat_duct", duct, 0.050, "bare", seg=12)
    for z in (-9.0, -9.9):
        x = H.wall(z, -0.80, 1) - 0.085
        K.lathe("duct_clip", [(-0.012, 0.052), (-0.012, 0.055), (0.012, 0.055), (0.012, 0.052)], (x, -0.80, z), "z", "steel", seg=14)
    # wiring along the walls, out of the bulkhead and into a junction box
    for s in (-1, 1):
        end = s * (H.wall_min(-10.42, -10.28, 0.16, 0.26, s) - 0.006)
        K.box("junction", *_span((end, 0.175, -10.42), (end - s * 0.050, 0.260, -10.29)), "crinkle", bevel=0.004)
        for y in (0.205, 0.230):
            pts = [(s * (H.wall(z, y, s) - 0.040), y, z) for z in (-8.50, -8.8, -9.05)] + [(s * (H.wall(-9.35, y, s) - 0.055), y, -9.35)] + \
                  [(s * (H.wall(z, y, s) - 0.040), y, z) for z in (-9.7, -10.0)] + [(end - s * 0.025, y, -10.30)]
            K.tube("nose_wire", pts, 0.006, "rubber", seg=5)


# --- flight deck --------------------------------------------------------------------------------

SEAT_X = 0.39
PLATFORM = -0.07        # the pilots' floor
DECK = -0.31            # the top turret's floor


def control_column(side, name):
    """One pilot's column and wheel, as two nodes the game moves with the controls."""
    x = side * SEAT_X
    base, hub = Vector((x, PLATFORM + 0.02, -7.86)), Vector((x, 0.49, -7.70))
    P = []
    K.lathe("col_boot", [(-0.02, 0.085), (0.0, 0.080), (0.05, 0.045), (0.09, 0.034)], tuple(base), tuple((hub - base).normalized()), "rubber", seg=16, keep=P)
    K.tube("col_tube", [tuple(base), tuple(hub - (hub - base).normalized() * 0.03)], 0.026, "bronze_green", seg=14, keep=P)
    ax = Vector((0, 0.33, 1)).normalized()            # the wheel's axle, toward the pilot
    K.lathe("col_head", [(-0.075, 0.0), (-0.075, 0.038), (-0.02, 0.046), (0.018, 0.046), (0.024, 0.030), (0.024, 0.0)], tuple(hub), tuple(ax), "bronze_green", seg=18, keep=P)
    K.join("Col_" + name, P, origin=tuple(base))
    W = []
    c = hub + ax * 0.045
    u, v = Vector((1, 0, 0)), ax.cross(Vector((1, 0, 0)))          # right and up in the wheel's plane

    def at(deg, r, lift=0.0):
        a = math.radians(deg)
        return tuple(c + u * (r * math.cos(a)) + v * (r * math.sin(a)) + ax * lift)

    # three spokes and a rim open at the top
    R = 0.190
    K.tube("wheel_rim", [at(d, R) for d in (*range(148, 392, 7), 392)], 0.0140, "black", seg=10, keep=W)
    for d in (148, 392):
        K.lathe("wheel_tip", [(-0.004, 0.0125), (0.006, 0.0095), (0.010, 0.0)], at(d, R), tuple((Vector(at(d + (-1 if d == 148 else 1), R)) - Vector(at(d, R))).normalized()), "black", seg=10, keep=W)
    for d in (180, 270, 360):
        K.tube("wheel_spoke", [at(d, 0.030), at(d, R - 0.006, -0.002)], 0.0085, "bronze_green", seg=8, keep=W)
    K.lathe("wheel_hub", [(-0.022, 0.0), (-0.022, 0.040), (0.010, 0.046), (0.016, 0.040), (0.016, 0.0)], tuple(c), tuple(ax), "black", seg=18, keep=W)
    K.face("wheel_badge", "yoke_hub", tuple(c + ax * 0.0168), tuple(u), tuple(v), width=0.054, keep=W)
    K.lathe("mic_button", [(0, 0.007), (0.007, 0.007), (0.009, 0.0)], at(172, R, 0.011), tuple(ax), "red", seg=8, keep=W)
    K.join("Wheel_" + name, W, origin=tuple(c))
    # rudder pedals, hung from under the panel
    for dx in (-0.105, 0.105):
        px = x + dx
        K.box("pedal", (px - 0.050, PLATFORM + 0.075, -8.236), (px + 0.050, PLATFORM + 0.215, -8.222), "bare", bevel=0.004, turn=("x", -18))
        for k in range(5):
            y = PLATFORM + 0.095 + k * 0.024
            K.box("pedal_rib", (px - 0.044, y, -8.224 - (k - 2) * 0.0085), (px + 0.044, y + 0.007, -8.214 - (k - 2) * 0.0085), "rubber", bevel=0)
        for q in (-1, 1):
            K.tube("pedal_arm", [(px + q * 0.040, PLATFORM + 0.17, -8.244), (px + q * 0.040, 0.36, -8.36)], 0.007, "bronze_green", seg=6)
    # the shaft they swing on, held off the bulkhead
    K.lathe("pedal_shaft", [(-0.170, 0.0), (-0.170, 0.012), (0.170, 0.012), (0.170, 0.0)], (x, 0.36, -8.36), "x", "bronze_green", seg=10)
    for q in (-1, 1):
        K.box("pedal_hanger", (x + q * 0.158 - 0.006, 0.335, H.bulkhead(x, 0.36, -8.47, 1) - 0.001), (x + q * 0.158 + 0.006, 0.385, -8.342), "bronze_green", bevel=0.002)


def flight_deck():
    control_column(-1, "L")
    control_column(1, "R")
    K.tube("torque_tube", [(-SEAT_X, PLATFORM + 0.02, -7.86), (SEAT_X, PLATFORM + 0.02, -7.86)], 0.022, "bronze_green", seg=12)

    # Pedestal top, on the model's own block (x +-0.14, top 0.46, z -7.77 to -7.49)
    top = 0.466
    K.box("quad_plate", (-0.125, top - 0.012, -7.755), (0.125, top, -7.625), "black", bevel=0.003)
    K.face("quadrant", "quadrant", (0, top, -7.69), (1, 0, 0), (0, 0, -1), width=0.24, lift=0.001)
    K.lathe("turbo_knob", [(0, 0.021), (0.004, 0.023), (0.020, 0.021), (0.024, 0.017), (0.024, 0.0)], (-0.06, top, -7.696), "y", "black", seg=18)
    for e in range(4):
        x = -0.12 + 0.152 + e * 0.018
        lever("mixture", (x, top - 0.01, -7.70), (x, top + 0.045, -7.712), 0.0075, knob="red")
    # Throttles: levers for engines 1 to 4, with crossbars in two rows so one hand moves all four
    P = []
    piv = Vector((0, 0.36, -7.625))
    d = Vector((0, 0.62, 0.785)).normalized()
    up = Vector((1, 0, 0)).cross(d) * -1
    for e, x in enumerate((-0.066, -0.022, 0.022, 0.066)):
        outer = e in (0, 3)
        tip = piv + d * 0.215 + up * (0.026 if outer else -0.026) + Vector((x, 0, 0))
        K.tube("thr_lever", [tuple(piv + Vector((x, 0, 0)) + d * 0.06), tuple(tip)], 0.0055, "bare", seg=6, keep=P)
        s = -1 if e < 2 else 1
        a, b = (s * 0.012, s * 0.104)
        K.lathe("thr_bar", [(a, 0.0), (a, 0.0085), (b, 0.0085), (b, 0.0)] if a < b else [(b, 0.0), (b, 0.0085), (a, 0.0085), (a, 0.0)], (0, tip.y, tip.z), "x", "black", seg=10, keep=P)
    K.join("Throttle", P, origin=tuple(piv))
    # the slotted plate they come up through, laid over the back of the block
    crest = [(H.ray((0.0, 0.8, z), (0, -1, 0))[0].y, z) for z in (-7.606, -7.585, -7.565, -7.545, -7.530, -7.518, -7.508)]
    K.prism("thr_plate", [(y + 0.0022, z) for y, z in crest] + [(y - 0.002, z) for y, z in reversed(crest)], "x", -0.086, 0.086, "black")
    for x in (-0.066, -0.022, 0.022, 0.066):
        K.prism("thr_slot", [(y + 0.0028, z) for y, z in crest[:-1]] + [(y, z) for y, z in reversed(crest[:-1])], "x", x - 0.004, x + 0.004, "dark")
    # propeller levers below, out of slots in the block's rear face
    face = H.ray((0.0, 0.372, -7.2), (0, 0, -1))[0].z
    K.box("prop_plate", (-0.080, 0.348, face - 0.004), (0.080, 0.398, face + 0.003), "black", bevel=0.001)
    for e in range(4):
        x = -0.054 + e * 0.036
        K.box("prop_slot", (x - 0.004, 0.354, face + 0.002), (x + 0.004, 0.392, face + 0.0036), "dark", bevel=0)
        lever("prop_lever", (x, 0.374, face - 0.004), (x, 0.386, face + 0.066), 0.0085, knob="black")
    # elevator trim wheel on the pedestal's left, rudder trim wheel on the floor ahead
    K.lathe("elev_trim", [(-0.011, 0.100), (-0.011, 0.128), (0.011, 0.128), (0.011, 0.100)], (-0.170, 0.17, -7.66), "x", "black", seg=28, caps=False)
    K.lathe("elev_trim_web", [(-0.003, 0.0), (-0.003, 0.102), (0.003, 0.102), (0.003, 0.0)], (-0.170, 0.17, -7.66), "x", "bare", seg=28)
    K.lathe("elev_trim_axle", [(-0.180, 0.0), (-0.180, 0.014), (-0.150, 0.014), (-0.150, 0.022), (-0.088, 0.022)], (0, 0.17, -7.66), "x", "bare", seg=12)
    lever("elev_trim_knob", (-0.176, 0.25, -7.70), (-0.205, 0.25, -7.70), 0.010)
    K.lathe("rud_trim", [(0, 0.028), (0.045, 0.028), (0.045, 0.105), (0.065, 0.112), (0.070, 0.100), (0.055, 0.030), (0.080, 0.026), (0.080, 0.0)], (0, PLATFORM, -8.06), "y", "black", seg=28)

    # Seats: yellow cushions (they doubled as life preservers) lying on the slopes of the
    # model's own pan and back, padding over its thin armrests, and olive drab armour behind
    for s in (-1, 1):
        x = s * SEAT_X
        seat = K.cushion("seat_cushion", (x, 0.318, -7.32), (0.40, 0.085, 0.41), "cushion_yellow", turn=8, sat=0.012)
        back = K.cushion("seat_back_cushion", (x, 0.556, -6.998), (0.37, 0.43, 0.060), "cushion_yellow", turn=19.5)
        printed("us_army", back, 0.0, 0.110, 0.170)
        for q in (-1, 1):
            K.cushion("armrest", (x + q * 0.2595, 0.383, -7.2375), (0.056, 0.046, 0.300), "cushion", crown=0.003)
            # lap belt: up the side of the cushion and across to the buckle
            belt = [(Vector((x + q * 0.213, 0.262, -7.145)), Vector((q, 0, 0))), (Vector((x + q * 0.210, 0.322, -7.160)), Vector((q, 0.35, 0)).normalized())]
            belt += [seat(q * a, b, 0.0015) for a, b in ((0.176, 0.140), (0.145, 0.122), (0.105, 0.098), (0.065, 0.074), (0.020, 0.050))]
            K.strap("belt", belt, 0.045, "webbing")
        p, _ = seat(0.0, 0.040, 0.006)
        K.box("belt_buckle", (p.x - 0.027, p.y - 0.004, p.z - 0.024), (p.x + 0.027, p.y + 0.004, p.z + 0.024), "steel", bevel=0.002, turn=("x", 8))
        K.box("belt_release", (p.x - 0.018, p.y + 0.004, p.z - 0.012), (p.x + 0.014, p.y + 0.008, p.z + 0.012), "bare", bevel=0.001, turn=("x", 8, tuple(p)))
        plate = [(x - 0.205, 0.04), (x + 0.205, 0.04), (x + 0.205, 0.60), (x + 0.16, 0.78), (x + 0.09, 0.93), (x - 0.09, 0.93), (x - 0.16, 0.78), (x - 0.205, 0.60)]
        K.prism("armour", plate, "z", -6.822, -6.813, "olive_drab", bevel=0.002)
        sign("armor", (x, 0.13, -6.813), "+z", w=0.125, sheet="marks")
        for yb in (0.10, 0.56):
            for q in (-1, 1):                   # bolted to arms from the seat's back
                K.cyl("armour_bolt", (x + q * 0.15, yb, -6.811), 0.007, 0.006, "z", "olive_drab", seg=6)
                back = H.ray((x + q * 0.15, yb, -6.83), (0, 0, -1), 0.35)
                K.tube("armour_arm", [(x + q * 0.15, yb, -6.818), (x + q * 0.15, yb, back[0].z - 0.004)], 0.010, "bronze_green", seg=8)
        K.box("card_holder", (x - 0.085, 0.40, -6.813), (x + 0.085, 0.63, -6.806), "black", bevel=0.002)
        if s > 0:                               # "on the wiring diagram box on the back of the copilot's seat"
            first_aid("deck", (x, 0.262, -6.813 + 0.051), (0, 0, 1))
            items.fixed(items.ctc_bracket, (0.300, PLATFORM + items.CTC_BACK, -7.170), (0, 1, 0), (0, 0, -1))
            items.place("ctc", "deck", (0.300, PLATFORM + items.CTC_BACK, -7.170), (0, 1, 0), (0, 0, -1))
        K.face("seat_card", "checklist" if s < 0 else "checklist2", (x, 0.515, -6.806), (1, 0, 0), (0, 1, 0), width=0.145, lift=0.002)

    # Side walls: the pilot's electrical panel, the co-pilot's starters
    w = H.wall_min(-7.75, -7.50, 0.10, 0.34, -1)
    unit("pilot_elec", "pilot_elec", (-w + 0.075, 0.23, -7.62), "+x", 0.06, m="bronze_green", w=0.25, fix=True)
    w = H.wall_min(-7.82, -7.58, 0.24, 0.46, 1)
    unit("copilot_aux", "copilot_aux", (w - 0.075, 0.35, -7.70), "-x", 0.06, w=0.24, fix=True)
    for s, f in ((-1, "+x"), (1, "-x")):
        w = H.wall_min(-7.40, -7.10, 0.14, 0.44, s)
        oxygen_station(s * (w - 0.065), 0.36, -7.34, f)
    # intercooler levers on the floor by the co-pilot, and his hydraulic hand pump
    K.box("intercooler", (0.80, PLATFORM, -7.92), (0.96, PLATFORM + 0.13, -7.78), "crinkle", bevel=0.006)
    for e in range(4):
        x = 0.826 + e * 0.036
        lever("intercooler_lever", (x, PLATFORM + 0.12, -7.85), (x, PLATFORM + 0.225, -7.815), 0.010)
    K.lathe("hand_pump", [(0, 0.035), (0.10, 0.035), (0.11, 0.018), (0.16, 0.018)], (0.84, PLATFORM, -7.50), "y", "bronze_green", seg=14)
    lever("hand_pump_bar", (0.84, PLATFORM + 0.13, -7.50), (0.80, PLATFORM + 0.44, -7.42), 0.013)
    # command radio controls overhead and the standby compass on the windscreen post
    yc = min(H.skin_y(x, z, True, 0.6) for x in (-0.1, 0.1) for z in (-7.45, -7.31))
    K.box("radio_ctl", (-0.105, yc - 0.055, -7.45), (0.105, yc + 0.002, -7.31), "crinkle", bevel=0.006)
    for x in (-0.066, 0.0, 0.066):
        K.lathe("radio_ctl_dial", [(0, 0.025), (0.004, 0.025), (0.004, 0.014), (0.017, 0.012), (0.017, 0.0)], (x, yc - 0.055, -7.38), (0, -1, 0), "black", seg=16)
    K.lathe("compass", [(-0.045, 0.0), (-0.045, 0.034), (0.020, 0.040), (0.030, 0.034), (0.030, 0.0)], (0, 0.885, -8.20), "z", "black", seg=18)
    K.lathe("compass_face", [(0.0305, 0.0), (0.0305, 0.030)], (0, 0.885, -8.20), "z", "dark", seg=16)
    post = H.ray((0, 0.885, -8.23), (0, 0.25, -1), 0.5)
    K.tube("compass_arm", [(0, 0.885, -8.23), tuple(post[0])], 0.009, "black", seg=8)

    # Oxygen: five bottles on the left wall, three on the right above the hydraulics
    r, L = 0.128, 0.56
    left = [(-6.31, -0.165), (-6.31, 0.105), (-6.31, 0.375), (-6.97, -0.02), (-6.97, 0.25)]
    right = [(-6.31, 0.155), (-6.31, 0.425), (-6.97, 0.25)]
    for s, spots in ((-1, left), (1, right)):
        inner = 9.0
        for i, (z, y) in enumerate(spots):
            x = H.nestle(z, L, y, r, s, 0.012)
            inner = min(inner, x - r) if z > -6.6 else inner
            bottle(f"o2_deck_{s}_{i}", (s * x, y, z), "z", r, L, face=(-s, 0.35, 0))
        S.solid("o2_deck", *[tuple(v) for v in _span((s * (inner - 0.015), DECK, -6.60), (s * 1.1, 0.55, -6.03))])
    zb = STATION_4[0] - 0.005                # just ahead of the rear bulkhead
    # hydraulic panel: motor, pump, filter and pipes
    w = H.wall_min(-6.58, -6.05, -0.29, -0.02, 1)
    K.box("hyd_plate", (w - 0.035, -0.285, -6.58), (w - 0.020, -0.01, -6.05), "bronze_green", bevel=0.002)
    K.lathe("hyd_motor", [(-0.12, 0.030), (-0.12, 0.062), (0.05, 0.062), (0.05, 0.045), (0.12, 0.040), (0.12, 0.0)], (w - 0.093, -0.20, -6.42), "z", "black", seg=18)
    K.lathe("hyd_filter", [(-0.075, 0.0), (-0.075, 0.030), (-0.06, 0.036), (0.05, 0.036), (0.05, 0.042), (0.075, 0.042), (0.075, 0.0)], (w - 0.074, -0.135, -6.15), "y", "bare", seg=16)
    for k, z in enumerate((-6.28, -6.25, -6.22)):
        K.tube("hyd_pipe", K.bend([(w - 0.05, -0.20 + k * 0.045, -6.32), (w - 0.05, -0.20 + k * 0.045, z), (w - 0.05, -0.03, z), (w - 0.05, -0.03, zb - 0.045)], 0.03), 0.0065, "copper", seg=6)

    # Behind the pilot: the flare pistol in its holster, signals for it on the roof, and the
    # emergency bomb release by his left hand
    at, n = against((0, 0.640, -6.700), (-1, 0, 0), 0.066)
    items.fixed(items.holster, tuple(at), (0, 1, 0), tuple(-n))
    items.place("pistol", "deck", tuple(at), (0, 1, 0), tuple(-n))
    at, n = against((-0.20, 0.60, -6.800), (-0.24, 1, 0), 0.028)
    items.place("signals", "deck", tuple(at), tuple(n), (1, 0, 0))
    at, n = against((0, 0.430, -7.560), (-1, 0, 0), 0.020)
    wall_plate("bomb_emergency", at, n, w=0.110, m="red")
    pull_handle(*against((0, 0.480, -7.560), (-1, 0, 0), 0.002))
    # a walk-around bottle, and the engineer's parachute beside the turret
    hang("o2", "deck_right", -0.115, "-x", z=-6.685)
    recharge(0.020, "-x", z=-6.830)
    at, n = against((0, 0.130, -5.775), (-1, 0, 0), 0.074)
    items.place("chute", "engineer", tuple(at), tuple(n))
    K.strap("chute_strap", [(at + n * 0.062 + Vector((0, y, 0)), n) for y in (0.150, 0.090, 0.0, -0.090, -0.150)], 0.040, "webbing")
    for y in (0.150, -0.150):
        to_wall("chute_ring", (at.x + n.x * 0.062, at.y + y, at.z), "+x", 0.022, 0.005, "steel")

    # Station 4 bulkhead, left of the bomb bay door: the one big fuse box of the G, its corner cut
    # off to follow the hull
    x0, x1, y0, y1 = -0.735, -0.375, 0.115, 0.660
    K.prism("fuse_panel", [(x0, y0), (x1, y0), (x1, y1), (x0 + 0.130, y1), (x0, y1 - 0.190)], "z", zb - 0.075, zb + 0.004, "bronze_green", bevel=0.003)
    K.face("fuse_door", "fuse_door", ((x0 + x1) / 2 + 0.018, y0 + 0.232, zb - 0.075), (-1, 0, 0), (0, 1, 0), width=0.265, sheet="stores", lift=0.0015)
    K.box("fuse_door_edge", ((x0 + x1) / 2 + 0.018 - 0.137, y0 + 0.015, zb - 0.0765), ((x0 + x1) / 2 + 0.018 + 0.137, y0 + 0.449, zb - 0.074), "bronze_green", bevel=0)
    for x in (-0.690, -0.640, -0.590):
        K.tube("fuse_conduit", [(x, y0 + 0.004, zb - 0.030), (x, -0.300, zb - 0.030)], 0.011, "bare", seg=8)
        K.lathe("conduit_nut", [(0, 0.016), (0.014, 0.016)], (x, y0 - 0.012, zb - 0.030), "y", "bare", seg=6)
        K.box("conduit_clip", (x - 0.016, -0.130, zb - 0.042), (x + 0.016, -0.118, zb + 0.003), "bare", bevel=0.001)
    wall_plate("fuel_diagram", (-0.500, 0.800, zb - 0.004), (0, 0, -1), w=0.170)
    # right of it: a fire extinguisher, the hydraulic reservoir and accumulator, and the blueprints
    hang("co2", "deck", -0.060, "-z", x=0.378, z=zb + 0.004)
    K.lathe("reservoir", [(-0.200, 0.0), (-0.200, 0.075), (-0.180, 0.088), (0.180, 0.088), (0.200, 0.075), (0.200, 0.0)], (0.430, 0.500, zb - 0.110), "y", "black", seg=26)
    K.lathe("accumulator", [(-0.220, 0.0), (-0.214, 0.040), (-0.205, 0.064), (0.190, 0.064), (0.202, 0.050), (0.215, 0.020), (0.240, 0.018), (0.240, 0.0)], (0.645, 0.380, zb - 0.086), "y", "black", seg=24)
    K.wrap("accumulator_text", "accumulator", (0.645, 0.390, zb - 0.086), (0, 1, 0), "axis", 0.0650, 0.090, (-0.25, 0, -1), sheet="stores")
    for x, r, ys, d in ((0.430, 0.088, (0.390, 0.610), 0.110), (0.645, 0.064, (0.240, 0.510), 0.086)):
        for y in ys:
            K.lathe("hyd_clamp", [(-0.011, r + 0.0004), (-0.011, r + 0.0030), (0.011, r + 0.0030), (0.011, r + 0.0004)], (x, y, zb - d), "y", "steel", seg=26)
            K.box("hyd_bracket", (x - 0.030, y - 0.012, zb - d + r * 0.86), (x + 0.030, y + 0.012, zb + 0.004), "bare", bevel=0.002)
    K.lathe("sight_glass", [(-0.110, 0.0), (-0.110, 0.0080), (0.110, 0.0080), (0.110, 0.0)], (0.338, 0.500, zb - 0.150), "y", "pane", seg=10)
    for y in (0.392, 0.608):
        K.tube("sight_glass_end", [(0.338, y, zb - 0.150), (0.372, y, zb - 0.132)], 0.0085, "brass", seg=8)
    for x, y0, d, k in ((0.430, 0.300, 0.110, 0), (0.645, 0.162, 0.086, 1)):
        y = 0.215 - k * 0.090
        K.tube("hyd_line", K.bend([(x, y0 + 0.004, zb - d), (x, y, zb - 0.050), (0.800, y, zb - 0.050), (0.800, -0.030, zb - 0.050)], 0.035), 0.008, "copper", seg=8)
    wall_plate("print_list", (0.520, 0.800, zb - 0.004), (0, 0, -1), w=0.170)
    # armour over the doorway, to cover the gunner's legs from behind
    arch = [(0.330 * math.cos(a), 0.900 + 0.235 * math.sin(a)) for a in (math.pi * i / 16 for i in range(17))]
    inner = [(0.300 * math.cos(a), 0.905 + 0.120 * math.sin(a)) for a in (math.pi * i / 16 for i in range(17))]
    K.prism("armour_arch", arch + inner[::-1], "z", zb - 0.018, zb - 0.010, "olive_drab")
    for i in (2, 5, 8, 11, 14):
        x, y = (arch[i][0] + inner[i][0]) / 2, (arch[i][1] + inner[i][1]) / 2
        K.lathe("armour_bolt", [(-0.016, 0.010), (0.010, 0.010), (0.010, 0.0075), (0.015, 0.0075), (0.016, 0.0)], (x, y, zb - 0.010), (0, 0, -1), "olive_drab", seg=6)
    # fuel transfer: a tank selector valve each side under the door's sill, the pump switch between
    K.box("scuff_pad", (-0.110, DECK + 0.02, zb - 0.012), (0.110, -0.075, zb + 0.002), "bakelite", bevel=0.004)
    for s in (-1, 1):
        unit("tank_valve", "tank_valve", (s * 0.182, -0.215, zb - 0.044), "-z", 0.048, m="grey", w=0.098, sheet="stores")
        K.prism("tank_handle", [(-0.030, -0.005), (0.026, -0.008), (0.034, 0.0), (0.026, 0.008), (-0.030, 0.005)], "z", zb - 0.062, zb - 0.053, "black", bevel=0.001)
        K.parts[-1].data.transform(Matrix.Translation(K.B((s * 0.182, -0.209, 0))) @ Matrix.Rotation(math.radians(90 + s * 12), 4, "X"))
        K.lathe("tank_spindle", [(0, 0.008), (0.022, 0.008), (0.024, 0.0)], (s * 0.182, -0.209, zb - 0.043), (0, 0, -1), "steel", seg=10)
    sign("transfer", (-0.330, -0.280, zb), "-z", w=0.110)

    turret.build(K, S)


def _span(a, b):
    return tuple(min(p, q) for p, q in zip(a, b)), tuple(max(p, q) for p, q in zip(a, b))


# --- bomb bay --------------------------------------------------------------------------------------

BAY = (STATION_4[1] + 0.005, STATION_5[0] + 0.001)
CATWALK = -0.95
BOMB_Y = (-0.86, -0.46, -0.06, 0.34)
BOMB_R = 0.178


def bomb(name, x, y, z, side):
    """500 lb AN-M64 with box fin, nose and tail fuzes and its two lugs. 14 in across; the
    model's bay is too short for the real 59 in length, so the body is 13 cm short."""
    P = []
    r = BOMB_R
    prof = [(-0.655, 0.030), (-0.650, 0.042), (-0.60, 0.082), (-0.53, 0.122), (-0.44, 0.155), (-0.34, 0.173), (-0.24, r), (0.26, r), (0.33, 0.170), (0.44, 0.128), (0.56, 0.072), (0.60, 0.058), (0.60, 0.0)]
    K.lathe(name, prof, (x, y, z), "z", "bomb_olive", seg=24, keep=P)
    for t, q in ((-0.475, 0.1445), (0.385, 0.1500)):         # yellow bands at nose and tail
        K.lathe("band", [(t - 0.013, q - 0.0055 if t < 0 else q + 0.0055), (t + 0.013, q + 0.0055 if t < 0 else q - 0.0055)], (x, y, z), "z", "band_yellow", seg=24, keep=P, caps=False)
    K.lathe("fuze", [(-0.735, 0.0), (-0.735, 0.010), (-0.715, 0.012), (-0.715, 0.020), (-0.650, 0.027)], (x, y, z), "z", "brass", seg=12, keep=P)
    for k in range(4):
        a = math.pi / 2 * k + 0.4
        K.box("vane", (x - 0.002, y + 0.008, z - 0.732), (x + 0.012, y + 0.042, z - 0.729), "bare", bevel=0, keep=P, turn=("z", math.degrees(a), (x, y, z)))
    f0, f1, h = 0.40, 0.66, 0.165                              # box fin
    for k in range(4):
        fin = K.prism("fin", [(0.070, f0 + 0.05), (0.235, f0 + 0.10), (0.235, f1), (0.055, f1)], "y", -0.0015, 0.0015, "bomb_olive", keep=P)
        fin.data.transform(_place((x, y, z), 45 + 90 * k))
        K.box("fin_box", (x - h, y + h - 0.0015, z + f0 + 0.13), (x + h, y + h + 0.0015, z + f1), "bomb_olive", bevel=0, keep=P, turn=("z", 90 * k, (x, y, z)))
    K.lathe("tail_fuze", [(0.60, 0.030), (0.64, 0.026), (0.66, 0.014), (0.68, 0.0)], (x, y, z), "z", "brass", seg=10, keep=P)
    for q in (-0.178, 0.178):
        a = [(x, y + r - 0.004 + 0.028 * math.sin(t), z + q + 0.022 * math.cos(t)) for t in (math.pi * i / 8 for i in range(9))]
        K.tube("lug", a, 0.0065, "steel", seg=6, keep=P)
    facing = (-side, 0.12, 0)
    K.wrap("stencil", "bomb", (x, y, z - 0.02), (0, 0, side), "round", r + 0.0012, 0.13, facing, keep=P)
    K.wrap("lot", "bomb_lot", (x, y, z + 0.215), (0, 0, side), "round", r + 0.0012, 0.05, facing, keep=P)
    return P


def _place(c, deg):
    """Blender matrix: moves a part modelled at the origin to game point c, turned about z."""
    from mathutils import Matrix
    return Matrix.Translation(K.B(c)) @ Matrix.Rotation(math.radians(deg), 4, "X")


def ladder(name, pts, z, m="strut", w=0.055, d=0.034):
    """A bomb rack upright: a channel with lightening holes."""
    P = [Vector(p) for p in pts]
    fr = []
    for i, p in enumerate(P):
        t = (P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]).normalized()
        fr.append((p, Vector((0, 0, 1)), Vector((-t.y, t.x, 0))))
    K.sweep(name, [(-w / 2, -d), (-w / 2, 0), (w / 2, 0), (w / 2, -d)], fr, m, bands=[FLANGE, WEB, FLANGE], caps=False)


def bomb_bay():
    z0, z1 = BAY
    # catwalk: a boxed aluminium beam barely wider than a boot
    K.box("catwalk", (-0.125, CATWALK - 0.085, z0), (0.125, CATWALK - 0.012, z1), "strut", bevel=0.004)
    K.box("catwalk_top", (-0.119, CATWALK - 0.013, z0), (0.119, CATWALK - 0.003, z1), "bare", bevel=0.002)
    K.box("catwalk_mat", (-0.080, CATWALK - 0.006, z0), (0.080, CATWALK, z1), "mat", bevel=0)
    zs = (-5.22, -4.26)
    for s in (-1, 1):
        for z in zs:
            top = H.skin_y(s * 0.33, z, True) - 0.02
            ladder("rack_in", [(s * 0.140, CATWALK - 0.05, z), (s * 0.225, 0.10, z), (s * 0.33, top, z)] if s > 0 else [(s * 0.33, top, z), (s * 0.225, 0.10, z), (s * 0.140, CATWALK - 0.05, z)], z)
            xo = 0.84
            y0, y1 = 0.0, 0.0                    # as far as the hull lets its outer corners go
            while all(H.inside((s * xo, y0 - 0.002, z + q), 0.001) for q in (-0.028, 0.028)):
                y0 -= 0.002
            while all(H.inside((s * xo, y1 + 0.002, z + q), 0.001) for q in (-0.028, 0.028)):
                y1 += 0.002
            ladder("rack_out", [(s * xo, y1, z), (s * xo, y0, z)] if s > 0 else [(s * xo, y0, z), (s * xo, y1, z)], z)
            foot = H.skin_y(s * 0.30, z, False, -1.1)
            K.tube("rack_brace", [(s * 0.118, CATWALK - 0.045, z), (s * 0.30, foot + 0.006, z)], 0.012, "bare", seg=6)
            K.lathe("brace_foot", [(0, 0.030), (0.004, 0.030), (0.010, 0.016)], (s * 0.30, foot + 0.001, z), "y", "bare", seg=10)
        # rope handrail through eyes on the racks
        rope = [(s * 0.325, 0.03, z0 + 0.03), (s * 0.212, 0.005, -5.22), (s * 0.205, -0.035, -4.74), (s * 0.212, 0.005, -4.26), (s * 0.325, 0.03, z1 - 0.03)]
        K.tube("rope", K.bend(rope, 0.2, 4), 0.008, "webbing", seg=6)
        for z in (z0 + 0.016, z1 - 0.016):
            K.lathe("rope_eye", [(-0.016, 0.0), (-0.016, 0.014), (0.016, 0.014), (0.016, 0.0)], (s * 0.325, 0.03, z), "z", "steel", seg=8)
    bombs = []
    for level, y in enumerate(BOMB_Y):
        for s in (-1, 1):
            w = min(H.wall(-4.74 + q, y + e, s) for q in (-0.6, 0, 0.5) for e in (-BOMB_R, 0, BOMB_R))
            inner = 0.225 + 0.105 * max(0.0, (y - 0.10) / 1.0) + 0.045
            x = min(0.62, w - BOMB_R - 0.03)
            if x - BOMB_R < inner:
                raise SystemExit(f"bomb at y={y} does not clear the rack (x={x:.2f}, rack at {inner:.2f})")
            bombs.append((level, s, x, y))
            # shackle: arms from the inner rack to the bomb's lugs
            yh = y + BOMB_R + 0.045
            xr = 0.140 + 0.085 * (yh - CATWALK) / 1.05 if yh < 0.10 else 0.225 + 0.105 * (yh - 0.10) / 1.0
            for z in zs:
                K.box("shackle_arm", _span((s * xr, yh, z - 0.016), (s * x, yh + 0.022, z + 0.016))[0], _span((s * xr, yh, z - 0.016), (s * x, yh + 0.022, z + 0.016))[1], "strut", bevel=0)
            K.box("shackle", (s * x - 0.013, yh - 0.012, zs[0] - 0.02), (s * x + 0.013, yh + 0.030, zs[1] + 0.02), "steel", bevel=0.003)
    for i, (level, s, x, y) in enumerate(sorted(bombs)):
        K.join(f"Bomb_{i}", bomb(f"bomb_{i}", s * x, y, -4.74, s))
    # on the forward bulkhead: the second emergency release, and the sockets the crank fits to
    # wind the wheels down
    wall_plate("bomb_emergency", (-0.360, -0.330, z0 + 0.004), (0, 0, 1), w=0.120, m="red")
    pull_handle((-0.360, -0.385, z0 - 0.004), (0, 0, 1))
    for s in (-1, 1):
        K.lathe("crank_gear", [(-0.004, 0.048), (0.020, 0.048), (0.028, 0.030), (0.040, 0.020), (0.050, 0.020), (0.050, 0.013), (0.030, 0.013), (0.030, 0.0)], (s * 0.360, -0.180, z0), "z", "bare", seg=18)
        K.tube("crank_shaft", [(s * 0.360, -0.180, z0 + 0.012), (s * (H.wall(z0 + 0.012, -0.180, s) - 0.004), -0.180, z0 + 0.012)], 0.011, "bare", seg=8)
    hang("o2", "bay", -0.450, "-z", x=0.350, z=z1 + 0.003)
    # relief tube, on the left behind the dome light
    x = -(H.wall(z0 + 0.10, 0.62, -1) - 0.050)
    K.lathe("relief_horn", [(0, 0.034), (0.004, 0.036), (0.030, 0.022), (0.060, 0.010), (0.070, 0.010)], (x, 0.62, z0 + 0.10), (0, -1, 0), "rubber", seg=16, caps=False)
    K.tube("relief_tube", K.bend([(x, 0.555, z0 + 0.10), (x - 0.030, 0.30, z0 + 0.06), (-(H.wall(z0 + 0.05, -0.40, -1) - 0.020), -0.40, z0 + 0.05)], 0.12), 0.0095, "rubber", seg=8)
    to_wall("relief_clip", (x - 0.020, 0.570, z0 + 0.10), "+x", 0.010, 0.006, "steel")
    # fuel transfer pump on the forward bulkhead, just above the catwalk
    K.lathe("xfer_pump", [(-0.10, 0.0), (-0.10, 0.045), (0.02, 0.045), (0.02, 0.060), (0.09, 0.060), (0.09, 0.0)], (0.30, -0.62, z0 + 0.10), "y", "bare", seg=18)
    for y in (-0.68, -0.57):
        to_wall("xfer_bracket", (0.30, y, z0 + 0.065), "+z", 0.030, 0.012)
    ends = [H.wall(z0 + 0.05, y, s) for y, s in ((-0.36, 1), (-0.78, -1))]
    K.tube("xfer_pipe", K.bend([(0.30, -0.53, z0 + 0.10), (0.30, -0.40, z0 + 0.05), (ends[0], -0.36, z0 + 0.05)], 0.06), 0.017, "bare", seg=10)
    K.tube("xfer_pipe2", K.bend([(0.30, -0.70, z0 + 0.10), (0.24, -0.80, z0 + 0.06), (-ends[1], -0.78, z0 + 0.05)], 0.06), 0.017, "bare", seg=10)
    return len(bombs)


# --- radio room --------------------------------------------------------------------------------------

def radio_room():
    fl = RADIO_FLOOR
    z5, z6 = STATION_5[1] - 0.003, -0.844
    # Operator's table in the forward left corner. On the G, with its bare walls, it was plain wood.
    top = fl + 0.74
    w = H.wall_min(z5 + 0.02, -3.22, top - 0.03, top, -1)
    x0, x1 = -w + 0.02, -0.345
    K.box("radio_desk", (x0, top - 0.024, z5), (x1, top, -3.22), "ply", bevel=0.004, grain="x")
    K.box("radio_desk_lip", (x0, top - 0.040, -3.235), (x1, top + 0.012, -3.215), "spruce", bevel=0.003, grain="x")
    for x in (x0 + 0.06, x1 - 0.03):
        K.tube("radio_desk_leg", [(x, fl, -3.26), (x, top - 0.02, -3.26)], 0.014, "bare", seg=10)
    S.solid("radio_desk", (x0, fl, z5), (x1, top + 0.02, -3.22))
    # liaison receiver, its key and the log
    rw = H.wall_min(z5 + 0.02, -3.64, top + 0.02, top + 0.285, -1)
    xc = -min(rw - 0.245, 0.62)
    # One 1024 x 416 viewport: 716 pixels of receiver, the rest for the logbook.
    faces = []
    unit("bc348", "bc348", (xc, top + 0.142, -3.645), "+z", 0.26, keep=faces, uv_rect=(0, 0, 716 / 1024, 1))
    for s in (-1, 1):
        K.box("bc348_foot", (xc + s * 0.19 - 0.02, top, -3.89), (xc + s * 0.19 + 0.02, top + 0.010, -3.66), "rubber", bevel=0)
    K.box("key_base", (-0.47, top, -3.46), (-0.39, top + 0.012, -3.33), "black", bevel=0.003)
    lever("key_arm", (-0.43, top + 0.022, -3.44), (-0.43, top + 0.030, -3.335), 0.012, r=0.0035)
    K.lathe("key_post", [(0, 0.010), (0.026, 0.008), (0.026, 0.0)], (-0.43, top + 0.010, -3.40), "y", "brass", seg=10)
    K.face("radio_log", "log", (-0.63, top, -3.38), (0.99, 0, 0.12), (0.12, 0, -0.99), width=0.13, lift=0.002,
           keep=faces, uv_rect=(716 / 1024, 0, 1, 1))
    K.join("Radio_faces", faces)
    K.tube("radio_pencil", [(-0.57, top + 0.006, -3.32), (-0.52, top + 0.006, -3.44)], 0.0035, "band_yellow", seg=6)
    K.tube("headset", [(-0.80 + 0.075 * math.cos(a), top + 0.014, -3.42 + 0.075 * math.sin(a)) for a in (math.pi * (0.1 + 1.0 * i / 12) for i in range(13))], 0.005, "black", seg=6)
    for q in (0.1, 1.1):
        K.lathe("earpiece", [(0, 0.030), (0.022, 0.026), (0.022, 0.0)], (-0.80 + 0.075 * math.cos(math.pi * q), top + 0.003, -3.42 + 0.075 * math.sin(math.pi * q)), "y", "black", seg=14)
    desk_lamp((x1 - 0.045, top, -3.860), (x1 - 0.120, top + 0.215, -3.800), (x1 - 0.150, top + 0.330, -3.600), (-0.25, -1, 0.25))
    # under it, by the wall, the interphone amplifier and its dynamotor
    unit("interphone_amp", "interphone_amp", (x0 + 0.165, fl + 0.056, -3.610), "+z", 0.20, w=0.170, sheet="stores")
    unit("interphone_dyn", "dynamotor", (x0 + 0.375, fl + 0.046, -3.610), "+z", 0.13, m="black", w=0.200, sheet="stores")
    K.tube("interphone_lead", K.bend([(x0 + 0.165, fl + 0.105, -3.72), (x0 + 0.165, fl + 0.40, z5 + 0.020), (x0 + 0.165, top - 0.020, z5 + 0.020)], 0.05), 0.0070, "rubber", seg=6)
    # posture chair: small green cushions on four splayed tubes, the back on a curved strip
    cx, cz = -0.60, -2.82
    for sx in (-1, 1):
        for sz in (-1, 1):
            K.tube("chair_leg", K.bend([(cx + sx * 0.210, fl + 0.004, cz + sz * 0.210), (cx + sx * 0.085, fl + 0.360, cz + sz * 0.085), (cx + sx * 0.020, fl + 0.392, cz + sz * 0.020)], 0.05), 0.0115, "bronze_green", seg=10)
            K.lathe("chair_foot", [(0, 0.017), (0.018, 0.015), (0.020, 0.012)], (cx + sx * 0.210, fl, cz + sz * 0.210), "y", "rubber", seg=12)
    ring = [(cx + sx * 0.156, fl + 0.158, cz + sz * 0.156) for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    K.tube("chair_brace", ring, 0.0070, "bronze_green", seg=8, closed=True)
    K.lathe("chair_plate", [(0.386, 0.110), (0.402, 0.110)], (cx, fl, cz), "y", "bronze_green", seg=20)
    seat = K.cushion("chair_seat", (cx, fl + 0.4375, cz), (0.38, 0.075, 0.36), "cushion", sat=0.010)
    K.cushion("chair_back", (cx, fl + 0.755, cz + 0.2375), (0.31, 0.165, 0.050), "cushion", turn=8, crown=0.008)
    K.strap("chair_strip", [(Vector((cx, fl + y, cz + z)), Vector((0, a, b)).normalized()) for y, z, a, b in ((0.396, 0.040, -1, 0), (0.394, 0.180, -1, 0.1), (0.420, 0.255, -0.7, 0.7), (0.520, 0.282, 0, 1), (0.660, 0.276, 0, 1), (0.790, 0.268, 0, 1))], 0.045, "bronze_green", thick=0.005)
    for sx in (-1, 1):
        belt = [(Vector((cx + sx * 0.194, fl + 0.400, cz + 0.060)), Vector((sx, 0, 0))), (Vector((cx + sx * 0.193, fl + 0.450, cz + 0.055)), Vector((sx, 0.3, 0)).normalized())]
        K.strap("chair_belt", belt + [seat(sx * q, v, 0.0015) for q, v in ((0.165, 0.050), (0.110, 0.040), (0.060, 0.030), (0.018, 0.024))], 0.045, "webbing")
    p, _ = seat(0.0, 0.024, 0.005)
    K.box("chair_buckle", (p.x - 0.027, p.y - 0.003, p.z - 0.024), (p.x + 0.027, p.y + 0.005, p.z + 0.024), "steel", bevel=0.002)
    S.solid("chair", (cx - 0.17, fl, cz - 0.17), (cx + 0.17, fl + 0.9, cz + 0.27))
    # left of the station 5 door: alarm bell and call light, interphone, and the control for the
    # trailing aerial; oxygen on the wall behind his shoulder
    alarm_bell((-0.420, 0.640, z5), (0, 0, 1))
    wall_plate("bell_plate", (-0.560, 0.640, z5 + 0.004), (0, 0, 1), w=0.115)
    unit("radio_jack", "jackbox", (-0.440, 0.400, z5 + 0.050), "+z", 0.045, w=0.11, fix=True)
    unit("reel_control", "reel_control", (-0.575, 0.412, z5 + 0.055), "+z", 0.050, w=0.110, fix=True, sheet="stores")
    w = H.wall_min(-3.15, -2.80, 0.02, 0.45, -1)
    oxygen_station(-w + 0.065, 0.30, -3.06, "+x", jack=False)
    recharge(0.020, "+x", z=-2.700)
    door("5", cabin.DOORS["bay_aft"], STATION_5[1], 1, -88.5, [("oxygen_card", 0.0, 0.560, 0.130, 1), ("print_list", 0.0, 0.300, 0.190, 1), ("notice", 0.0, -0.170, 0.170, 1), ("load_chart", 0.0, 0.420, 0.260, -1)])

    # Command radios right of the door: transmitters over receivers, in bare metal cases
    sh = 0.28
    for y in (0.045, 0.045 + sh):
        K.box("cmd_shelf", (0.325, y - 0.014, z5), (0.79, y, z5 + 0.30), "bare", bevel=0.002)
        for x in (0.335, 0.78):
            K.tube("cmd_strut", [(x, y - 0.012, z5 + 0.28), (x, y - 0.115, z5 + 0.01)], 0.008, "bare", seg=6)
    for i in range(3):
        unit(f"cmd_rx{i}", f"rx{i}", (0.40 + i * 0.152, 0.045 + 0.102, z5 + 0.29), "+z", 0.27, m="bare")
    for i in range(2):
        unit(f"cmd_tx{i}", f"tx{i}", (0.40 + i * 0.152, 0.045 + sh + 0.102, z5 + 0.29), "+z", 0.27, m="bare")
    unit("ant_relay", "antenna_relay", (0.722, 0.045 + sh + 0.0645, z5 + 0.25), "+z", 0.17, w=0.112, sheet="stores")
    for i in range(5):
        x, y = 0.40 + i * 0.075, -0.010 - i * 0.017
        K.tube("cmd_cable", K.bend([(x, 0.034, z5 + 0.030), (x, y, z5 + 0.020), (H.wall(z5 + 0.02, y, 1) - 0.010, y, z5 + 0.020)], 0.03), 0.0065, "rubber", seg=6)
    S.solid("cmd_radios", (0.33, -0.02, z5), (0.80, 0.6, z5 + 0.31))
    unit("iff_control", "iff_control", (0.420, 0.660, z5 + 0.058), "+z", 0.050, w=0.105, fix=True, sheet="stores")
    # below them the extinguisher and two walk-around bottles, and the modulator on the floor
    hang("co2", "radio", -0.385, "+z", x=0.440, z=z5)
    for x, where in ((0.645, "radio_1"), (0.842, "radio_2")):
        hang("o2", where, -0.300, "+z", x=x, z=z5)
    unit("modulator", "modulator", (0.690, fl + 0.056, z5 + 0.250), "+z", 0.22, m="bare", w=0.250, sheet="stores")
    K.lathe("modulator_dyn", [(-0.085, 0.0), (-0.085, 0.030), (-0.075, 0.038), (0.060, 0.038), (0.070, 0.030), (0.085, 0.030), (0.085, 0.0)], (0.690, fl + 0.146, z5 + 0.130), "x", "black", seg=18)
    # hatch over the camera well, flush with the floor. The crank for the flaps goes in here too
    zc, hw, y = -2.270, 0.235, RADIO_FLOOR
    K.box("pit_seam", (-hw - 0.006, y - 0.001, zc - hw - 0.006), (hw + 0.006, y + 0.0008, zc + hw + 0.006), "dark", bevel=0)
    K.box("pit_hatch", (-hw, y - 0.001, zc - hw), (hw, y + 0.0030, zc + hw), "ply_floor", bevel=0.001, grain="x")
    K.face("pit_plate", "camera_hatch", (0, y + 0.0030, zc), (1, 0, 0), (0, 0, -1), width=0.150, sheet="stores", lift=0.001)
    for s in (-1, 1):
        K.lathe("pit_cup", [(0.0030, 0.030), (0.0042, 0.030), (0.0042, 0.024), (0.0034, 0.022), (0.0034, 0.0)], (s * 0.170, y, zc), "y", "steel", seg=20)
        K.tube("pit_ring", [(s * 0.170 + 0.017 * math.cos(a), y + 0.0062, zc + 0.017 * math.sin(a)) for a in (math.tau * i / 16 for i in range(16))], 0.0026, "steel", seg=6, closed=True)
        for q in (-1, 1):
            K.lathe("pit_screw", [(0.0030, 0.0055), (0.0038, 0.0050), (0.0038, 0.0)], (s * (hw - 0.018), y, zc + q * (hw - 0.018)), "y", "steel", seg=10)
    # life raft releases in the roof ahead of the hatch
    for sx in (-1, 1):
        at, n = against((sx * 0.170, 0.50, -2.330), (0, 1, 0), 0.002)
        pull_handle(at, n, (0, 0, 1))
        at, n = against((sx * 0.170, 0.50, -2.390), (0, 1, 0), 0.010)
        wall_plate("raft_plate", at, n, w=0.105, m="red", up=(0, 0, -1))
    w = H.wall_min(-2.35, -1.95, fl + 0.02, fl + 0.24, -1)
    items.place("chute", "radio", (-(w - 0.078), fl + 0.124, -2.150), (1, 0.10, 0))

    # Station 6. Left side (as you face aft, the right): transmitter with its aerial tuner on top
    # and a spare tuning unit below. The first aid kit is clipped above them.
    x = -(H.wall_min(z6 - 0.24, z6 - 0.01, -0.45, 0.13, -1) - 0.29)
    unit("bc375", "bc375", (x, -0.170, z6 - 0.24), "-z", 0.23, h=0.60)
    unit("spare_tu", "tuning", (x, -0.578, z6 - 0.22), "-z", 0.21, w=0.43)
    for y in (-0.470, -0.680):
        K.box("tx_shelf", (x - 0.28, y - 0.012, z6 - 0.25), (x + 0.28, y, z6), "bare", bevel=0.002)
    unit("ant_tuner", "antenna_tuner", (-0.525, 0.232, z6 - 0.20), "-z", 0.200, w=0.300, sheet="stores")
    for q in (-1, 1):
        K.lathe("ant_insulator", [(0, 0.016), (0.008, 0.016), (0.012, 0.010), (0.020, 0.014), (0.026, 0.010), (0.034, 0.013), (0.040, 0.006), (0.052, 0.006), (0.052, 0.0)], (-0.600 + q * 0.055, 0.3275, z6 - 0.165), "y", "bakelite", seg=14)
    first_aid("radio", (-0.470, 0.440, z6 - 0.051), (0, 0, -1))
    S.solid("bc375", (x - 0.28, fl, z6 - 0.25), (x + 0.273, 0.34, z6))
    # Right side: the stack of tuning units, with the hand cranks clipped above them and one of the
    # crank's extensions upright by the door
    x = 0.60
    for i in range(4):
        y = fl + 0.115 + i * 0.212
        unit(f"tu_{i}", "tuning", (x, y, z6 - 0.215), "-z", 0.20, w=0.43)
        K.box("tu_rack", (x - 0.225, y - 0.107, z6 - 0.21), (x + 0.225, y - 0.101, z6), "bare", bevel=0)
        for sx in (-1, 1):
            K.tube("tu_handle", K.bend([(x + sx * 0.17, y + 0.030, z6 - 0.216), (x + sx * 0.17, y + 0.030, z6 - 0.245), (x + sx * 0.17, y - 0.030, z6 - 0.245), (x + sx * 0.17, y - 0.030, z6 - 0.216)], 0.012, 3), 0.0045, "bare", seg=6)
    S.solid("tuning_units", (x - 0.22, fl, z6 - 0.25), (x + 0.24, 0.17, z6))
    for i, (y, back) in enumerate(((0.285, 0.030), (0.365, 0.072))):
        w = H.wall_min(z6 - 0.09, z6 - 0.01, y + 0.03, y + 0.08, 1)
        at = (min(0.60, w - 0.185), y, z6 - back)
        items.fixed(items.clips([(-0.100, 0.055, (1, 0, 0)), (0.060, 0.055, (1, 0, 0))], 0.0156, back), at, (0, 0, -1))
        items.place("crank", f"radio_{i + 1}", at, (0, 0, -1))
    wall_plate("crank_card", (0.470, 0.505, z6 - 0.004), (0, 0, -1), w=0.150)
    at = (0.350, -0.110, z6 - 0.034)
    items.fixed(items.clips([(0, -0.250, (0, 1, 0)), (0, 0.250, (0, 1, 0))], 0.0116, 0.034), at, (0, 0, -1))
    items.place("extension", "radio_1", at, (0, 0, -1))
    y = -0.335                                  # and one along the right wall
    w = H.wall_min(-3.30, -2.40, y - 0.01, y + 0.01, 1) - 0.036
    items.fixed(items.clips([(0, -0.250, (0, 1, 0)), (0, 0.250, (0, 1, 0))], 0.0116, 0.034), (w, y, -2.850), (-1, 0, 0), (0, 0, 1))
    for z in (-3.10, -2.60):
        to_wall("ext_block", (w + 0.033, y, z), "-x", 0.012, 0.008)
    items.place("extension", "radio_2", (w, y, -2.850), (-1, 0, 0), (0, 0, 1))
    door("6", cabin.DOORS["waist"], cabin.DOORS["waist"]["z"][0], -1, 88.5, [("crew_chart", 0.0, 0.265, 0.185, -1), ("notice", -0.060, -0.250, 0.170, -1), ("notice", 0.020, -0.250, 0.150, 1)], window=(-0.185, 0.030, 0.185, 0.470))

    hatch_gun()


def hatch_gun():
    """The radio gun, pointing aft and up out of the open hatch. Late F and early G models
    carried it on a ring across the opening; the beam and gun could be run round it."""
    lean = 16.3                                             # the ring lies along the sloping roof
    c, r = Vector((0.0, 1.0025, -1.46)), 0.30
    up = Vector((0, math.cos(math.radians(lean)), math.sin(math.radians(lean))))
    aft = Vector((0, -up.z, up.y))

    def ring(deg):
        a = math.radians(deg)
        return c + Vector((math.cos(a) * r, 0, 0)) + aft * (math.sin(a) * r)
    K.tube("gun_ring", [tuple(ring(i * 7.5)) for i in range(48)], 0.0125, "steel", seg=12, closed=True)
    for deg in (38, 142, 218, 322):                         # hung from the hatch sill at four points
        p = ring(deg)
        edge = hatch_half(p.z)
        x = math.copysign(edge + 0.050, p.x)
        foot, _, _, n = H.ray((x, 0.5, p.z), (0, 1, 0), shell=True)
        under = (math.copysign(edge - 0.014, p.x), min(p.y, foot.y) - 0.042, p.z)      # down past the sill, then out
        K.tube("ring_clip", K.bend([tuple(p), under, tuple(foot + n * 0.006)], 0.03), 0.008, "steel", seg=8)
        K.lathe("ring_collar", [(-0.016, 0.0165), (0.016, 0.0165)], tuple(p), tuple((ring(deg + 2) - ring(deg - 2)).normalized()), "steel", seg=12)
        K.lathe("ring_foot", [(0.001, 0.024), (0.006, 0.024), (0.009, 0.013), (0.014, 0.011)], tuple(foot), tuple(n), "steel", seg=14)
        t = n.cross(Vector((1, 0, 0))).normalized()
        for q in (-0.0175, 0.0175):
            K.lathe("ring_bolt", [(0.005, 0.0045), (0.009, 0.0045), (0.010, 0.0)], tuple(foot + t * q), tuple(n), "steel", seg=6)

    # A short chord near the aft rim leaves the breech and the gunner's head
    # inside the ring as the gun elevates. See hatch_mount in b17_model.gd: tools/pairs_check.gd
    # compares the lean, the ring's middle and this offset with it.
    offset = 0.24
    half = math.sqrt(r * r - offset * offset)
    hub = c + aft * offset
    carriage = []

    def tilted(name, lo, hi, m, bevel=0.003):
        K.box(name, tuple(hub + Vector(lo)), tuple(hub + Vector(hi)), m, bevel=bevel, turn=("x", lean, tuple(hub)), keep=carriage)
    tilted("ring_beam", (-half + 0.02, -0.016, -0.019), (half - 0.02, 0.014, 0.019), "black")
    for q in (-1, 1):
        tilted("beam_truck", (q * half - 0.026, -0.024, -0.034), (q * half + 0.022, 0.022, 0.034), "black")
    tilted("gun_carriage", (-0.062, 0.010, -0.046), (0.062, 0.022, 0.046), "steel")
    K.lathe("carriage_socket", [(-0.040, 0.022), (-0.036, 0.030), (0.026, 0.030), (0.030, 0.0195)], tuple(hub), tuple(up), "steel", seg=18, keep=carriage)
    K.tube("carriage_lock", [tuple(hub - aft * 0.040 + up * 0.014), tuple(hub - aft * 0.075 - up * 0.004), tuple(hub - aft * 0.085 - up * 0.060)], 0.005, "steel", seg=6, keep=carriage)
    # Runtime pivot: trunnions 168 mm above the ring, along its normal.
    K.join("Radio_carriage", carriage, origin=tuple(hub + up * 0.168))

    # Its plywood box hung from the roof on aluminium plates, cut to the slope of the hull. The
    # belt left the inboard end, passed under the gun, and rose into the gun's right side.
    zc, d, xi, y0, y1 = -1.575, 0.0875, 0.31, 0.38, 0.72
    wall = {y: min(H.wall(z, y, 1) for z in (zc - d, zc, zc + d)) - 0.040 for y in (0.38, 0.44, 0.50, 0.55, 0.60, 0.65, 0.72)}
    xt = wall[0.72]
    xb = min([xt + (w - xt) * (y1 - y0) / (y1 - y) for y, w in wall.items() if y < y1])
    side = [(xi, y0), (xb, y0), (xb + 0.004, y0 + 0.018), (xt, y1), (xi, y1)]
    K.prism("radio_box", side, "z", zc - d, zc + d, "ply", bevel=0.0015, grain="x")
    for z, q in ((zc - d, -1), (zc + d, 1)):
        a, b = z, z + q * 0.006
        K.prism("radio_box_batten", [(xi, y0), (xb - 0.006, y0), (xb - 0.024, y0 + 0.022), (xi, y0 + 0.022)], "z", a, b, "spruce", bevel=0.001, grain="x")
        K.prism("radio_box_batten", [(xb, y0 + 0.010), (xb, y0 + 0.030), (xt, y1), (xt - 0.030, y1)], "z", a, b, "spruce", bevel=0.001, grain="y")
        K.box("radio_box_post", (xi - 0.001, y0, min(a, b)), (xi + 0.022, y1, max(a, b)), "spruce", bevel=0.001, grain="y")
        roof = H.skin_y(0.425, z, True, 0.5) - 0.004          # a plate each side, up to the roof beside the hatch
        plate = [(xi + 0.030, y1 - 0.115), (xi + 0.012, y1 - 0.02), (xi + 0.020, y1 + 0.06), (0.400, roof - 0.03), (0.425, roof), (min(0.47, xt + 0.03), roof - 0.10), (xt - 0.004, y1 - 0.02), (xi + 0.060, y1 - 0.120)]
        a, b = z + q * 0.006, z + q * 0.009
        K.prism("radio_box_plate", plate, "z", min(a, b), max(a, b), "bare", bevel=0)
        ya, yb = H.skin_y(0.405, z, True, 0.5) - 0.005, H.skin_y(0.450, z, True, 0.5) - 0.005      # an angle foot along the roof
        K.prism("radio_box_foot", [(0.405, ya), (0.450, yb), (0.450, yb - 0.004), (0.405, ya - 0.004)], "z", min(z, z + q * 0.034), max(z, z + q * 0.034), "bare", bevel=0)
        K.lathe("plate_bolt", [(0, 0.007), (-0.004, 0.007), (-0.0055, 0.0)], (0.4275, (ya + yb) / 2 - 0.004, z + q * 0.021), "y", "steel", seg=6)
        for x, y in ((xi + 0.036, y1 - 0.090), (xi + 0.032, y1 - 0.030), (xt - 0.030, y1 - 0.030), (0.425, roof - 0.030), (0.432, roof - 0.070)):
            K.lathe("plate_bolt", [(0, 0.007), (0.004, 0.007), (0.0055, 0.0)], (x, y, b), (0, 0, q), "steel", seg=6)
    for x in (xi + 0.035, xt - 0.035):                       # tension bands that held the loading door
        K.box("radio_box_band", (x - 0.010, y1 - 0.001, zc - d - 0.008), (x + 0.010, y1 + 0.002, zc + d + 0.008), "bare", bevel=0)
        K.box("radio_box_hook", (x - 0.010, y1 - 0.045, zc - d - 0.010), (x + 0.010, y1 + 0.002, zc - d - 0.007), "bare", bevel=0)
    K.box("radio_box_mouth", (xi - 0.002, y1 - 0.085, zc - 0.074), (xi + 0.004, y1 - 0.030, zc + 0.074), "dark", bevel=0)
    K.lathe("radio_box_roller", [(-0.074, 0.0), (-0.074, 0.015), (-0.048, 0.015), (-0.044, 0.007), (0.050, 0.007), (0.054, 0.012), (0.074, 0.012), (0.074, 0.0)], (xi - 0.006, y1 - 0.095, zc), "z", "bare", seg=12)
    sign("radio_box", (xi, y0 + 0.12, zc), "-x", w=0.13, lift=0.0015)
    S.chute("radio", (xi - 0.022, y1 - 0.052, zc), (-1, -0.45, 0), (0, 0, 1),
            via=[(0.10, 0.50, zc), (-0.10, 0.575, zc), (-0.20, 0.84, zc - 0.03)])


# --- waist -----------------------------------------------------------------------------------------------

def ball_hanger():
    """What holds the ball turret: a tube from the roof to a spider over the ring gear."""
    zt, yr = -0.165, -1.04
    K.lathe("ring_gear", [(0, 0.592), (0.045, 0.592), (0.045, 0.606), (0.030, 0.606), (0.030, 0.632), (0, 0.632)], (0, yr, zt), "y", "steel", seg=56, caps=False)
    for i in range(72):                       # gear teeth
        a = 2 * math.pi * i / 72
        c = (0.6385 * math.cos(a), yr + 0.012, zt + 0.6385 * math.sin(a))
        if abs(c[0]) < min(H.wall(c[2], c[1], 1), H.wall(c[2], c[1], -1)) - 0.024 and c[2] > -0.79:
            K.box("tooth", (c[0] - 0.009, yr, c[2] - 0.0055), (c[0] + 0.009, yr + 0.022, c[2] + 0.0055), "steel", bevel=0, turn=("y", -math.degrees(a)))
    roof = min(H.skin_y(x, zt, True) for x in (-0.12, 0, 0.12))
    K.lathe("hanger", [(0, 0.085), (0.018, 0.085), (0.022, 0.056), (roof - 0.075 + 0.52, 0.056), (roof - 0.075 + 0.52, 0.085), (roof - 0.05 + 0.52, 0.085)], (0, -0.52, zt), "y", "olive_drab", seg=22)
    K.lathe("hanger_hub", [(-0.09, 0.0), (-0.09, 0.085), (-0.06, 0.120), (0.0, 0.120), (0.015, 0.100), (0.015, 0.0)], (0, -0.52, zt), "y", "olive_drab", seg=24)
    for y in (0.06, -0.13):
        K.lathe("hanger_collar", [(-0.016, 0.056), (-0.016, 0.066), (0.016, 0.066), (0.016, 0.056)], (0, y, zt), "y", "olive_drab", seg=22)
        for s in (-1, 1):
            K.box("hanger_lug", (s * 0.074 - 0.012, y - 0.013, zt - 0.007), (s * 0.074 + 0.012, y + 0.013, zt + 0.007), "olive_drab", bevel=0.002)
            K.lathe("hanger_bolt", [(-0.014, 0.0), (-0.014, 0.006), (-0.009, 0.006), (0.009, 0.006), (0.014, 0.006), (0.014, 0.0)], (s * 0.076, y, zt), "z", "steel", seg=6)
    K.box("hanger_gearbox", (-0.082, -0.500, zt - 0.074), (0.082, -0.385, zt + 0.086), "olive_drab", bevel=0.010)
    for x in (-0.062, 0.062):
        for y in (-0.482, -0.403):
            K.lathe("hanger_bolt", [(0, 0.0065), (0.005, 0.0065), (0.006, 0.0)], (x, y, zt + 0.086), "z", "steel", seg=6)
    K.lathe("hanger_motor", [(-0.140, 0.0), (-0.140, 0.034), (-0.132, 0.041), (0.132, 0.041), (0.140, 0.034), (0.140, 0.0)], (0, -0.442, zt + 0.126), "x", "black", seg=20)
    for x in (-0.050, 0.050):
        K.lathe("hanger_motor_band", [(-0.007, 0.0415), (-0.007, 0.0440), (0.007, 0.0440), (0.007, 0.0415)], (x, -0.442, zt + 0.126), "x", "steel", seg=20)
    K.box("hanger_junction", (-0.145, -0.386, zt - 0.010), (-0.050, -0.288, zt + 0.060), "bare", bevel=0.003)
    K.lathe("hanger_plug", [(0, 0.015), (0.020, 0.015), (0.024, 0.011), (0.034, 0.011)], (-0.112, -0.386, zt + 0.025), (0, -1, 0), "bare", seg=14)
    turret.hose(K, "ball_conduit", [(-0.112, -0.416, zt + 0.025), (-0.150, -0.500, zt + 0.050), (-0.270, -0.590, zt + 0.150), (-0.250, -0.760, zt + 0.255), (-0.080, -0.860, zt + 0.290), (0.090, -0.900, zt + 0.330), (0.180, -0.960, zt + 0.420), (0.190, -1.010, zt + 0.440)], 0.0185, m="black", pitch=0.0085)
    K.lathe("ball_conduit_foot", [(-0.004, 0.032), (0.004, 0.032), (0.008, 0.023), (0.030, 0.023)], (0.190, -1.022, zt + 0.440), "y", "bare", seg=16)
    for s in (-1, 1):
        arm = K.bend([(s * 0.09, -0.565, zt), (s * 0.40, -0.60, zt), (s * 0.585, -0.80, zt), (s * 0.600, yr + 0.045, zt)], 0.12)
        K.tube("spider", arm, 0.032, "olive_drab", seg=12)
        K.box("spider_foot", (s * 0.60 - 0.035, yr + 0.040, zt - 0.075), (s * 0.60 + 0.035, yr + 0.062, zt + 0.075), "olive_drab", bevel=0.004)
    # box structure in the roof between two frames
    for s in (-1, 1):
        y = min(H.skin_y(s * 0.13, z, True) for z in (-0.5, -0.17, 0.0))
        K.box("roof_beam", (s * 0.13 - 0.022, y - 0.085, -0.52), (s * 0.13 + 0.022, y - 0.004, 0.02), "strut", bevel=0.003)
    for z in (-0.30, -0.05):
        K.box("roof_cross", (-0.13, roof - 0.080, z - 0.02), (0.13, roof - 0.045, z + 0.02), "strut", bevel=0.003)
    hose = K.bend([(0.10, roof - 0.07, zt + 0.10), (0.13, 0.20, zt + 0.12), (0.12, -0.25, zt + 0.10), (0.05, -0.46, zt + 0.07)], 0.2, 5)
    K.tube("turret_conduit", hose, 0.014, "rubber", seg=8)
    S.solid("hanger", (-0.07, -1.06, zt - 0.07), (0.07, 0.75, zt + 0.07))


def armour_sheet(name, s, a0, a1, z0, z1, taper, off=0.062, t=0.0065):
    """Armour bent to the hull's curve, on rubber spacers. a0, a1: degrees above the horizontal, from
    the middle of the cabin; taper: how much shorter the edge at a1 is, at each end."""
    n, y0 = 8, cabin.axis_y((z0 + z1) / 2)
    rows = []
    for i in range(n + 1):
        a = math.radians(a0 + (a1 - a0) * i / n)
        d = Vector((s * math.cos(a), math.sin(a), 0))
        near = min(H.ray((0, y0, z), d, shell=True)[1] for z in (z0, (z0 + z1) / 2, z1)) - off
        e = taper * i / n
        rows.append([Vector((0, y0, z)) + d * near for z in (z0 + e, z1 - e)] + [d])
    bm = bmesh.new()
    grid = [[bm.verts.new(K.B(p + d * q)) for p in (p0, p1) for q in (0, t)] for p0, p1, d in rows]
    for g, h in zip(grid, grid[1:]):
        for i, j in ((0, 2), (2, 3), (3, 1), (1, 0)):
            bm.faces.new((g[i], g[j], h[j], h[i]))
    for g in (grid[0], grid[-1]):
        bm.faces.new((g[0], g[2], g[3], g[1]))
    K.add(name, bm, "olive_drab", smooth_angle=25)
    for i in (1, n - 1):
        p0, p1, d = rows[i]
        for q in (0.06, 0.36, 0.64, 0.94):
            p = p0.lerp(p1, q)
            K.lathe(name + "_bolt", [(-0.0055, 0.0), (-0.005, 0.0085), (0.0, 0.0085)], tuple(p), tuple(d), "olive_drab", seg=6)
            far = H.ray(p + d * (t + 0.001), d, shell=True)[1]
            K.lathe(name + "_spacer", [(t, 0.013), (t + far, 0.013)], tuple(p), tuple(d), "rubber", seg=8)
    p0, p1, d = rows[n // 2]
    up = Vector((-s * d.y, abs(d.x), 0))
    K.face(name + "_text", "armor", tuple(p0.lerp(p1, 0.5)), tuple(up.cross(-d)), tuple(up), width=0.150, sheet="marks", lift=0.0045)


def aerial_reel(at):
    """The trailing aerial's reel: the drum, its motor, and the tube the wire ran out through."""
    x, y, z = at
    K.lathe("reel_drum", [(-0.040, 0.0), (-0.040, 0.098), (-0.034, 0.098), (-0.034, 0.066), (0.034, 0.066), (0.034, 0.098), (0.040, 0.098), (0.040, 0.0)], at, "x", "bare", seg=28)
    K.lathe("reel_wire", [(-0.033, 0.080), (0.033, 0.080)], at, "x", "copper", seg=28, caps=False)
    K.lathe("reel_motor", [(0.040, 0.0), (0.040, 0.046), (0.100, 0.046), (0.108, 0.036), (0.108, 0.0)], at, "x", "black", seg=18)
    K.box("reel_frame", (x + 0.036, y - 0.110, z - 0.055), (x + 0.044, y + 0.110, z + 0.055), "bronze_green", bevel=0.002)
    for h in (-0.095, 0.095):
        to_wall("reel_bracket", (x + 0.042, y + h, z), "-x", 0.030, 0.010, "bronze_green")
    foot, n = against((x - 0.020, y, z + 0.090), (0, -1, 0), 0.001)
    K.tube("reel_tube", [(x - 0.004, y - 0.020, z + 0.082), tuple(foot + n * 0.004)], 0.0125, "bare", seg=10)
    K.lathe("reel_flange", [(0, 0.030), (0.005, 0.030), (0.008, 0.016)], tuple(foot), tuple(n), "bare", seg=14)


def saddle(y):
    """A broad bicycle-type saddle: leathercloth over padding on a steel pan. y: under the pan."""
    n, m, front, long = 26, 22, 10.050, 0.320

    def ease(a, b, t):
        t = min(1.0, max(0.0, (t - a) / (b - a)))
        return t * t * (3 - 2 * t)

    def half(t):                                        # half its width, from the nose to the back
        end = max(0.0, (0.14 - t) / 0.14, (t - 0.80) / 0.20)
        return (0.036 + 0.106 * ease(0.16, 0.80, t)) * math.sqrt(1 - 0.94 * end ** 2.4)
    bm, rows = bmesh.new(), []
    for i in range(n + 1):
        t = 0.5 - 0.5 * math.cos(math.pi * i / n)
        w, seat = half(t), ease(0.25, 0.75, t)
        top = (0.050 + 0.012 * ease(0.70, 0.98, t) + 0.008 * (1 - ease(0.0, 0.30, t))) * (1 - 0.45 * max(0.0, (0.10 - t) / 0.10, (t - 0.93) / 0.07) ** 2)
        row = []
        for j in range(m + 1):
            u = math.sin(math.radians(-90 + 180 * j / m))
            dip = 0.008 * seat * (1 - ease(0.88, 1.0, t)) * math.exp(-(w * u / 0.050) ** 2)
            row.append(bm.verts.new(K.B((w * u, y + top * max(0.0, 1 - abs(u) ** 2.8) ** 0.5 - dip, front - long * t))))
        rows.append(row)
    for p, q in zip(rows, rows[1:]):
        for j in range(m):
            bm.faces.new((p[j], p[j + 1], q[j + 1], q[j]))
    bm.faces.new(rows[0])
    bm.faces.new(rows[-1][::-1])
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    K.add("saddle", bm, "cushion", smooth_angle=80)
    T = [0.02 + 0.96 * i / 20 for i in range(21)]
    edge = [(half(t), front - long * t) for t in T] + [(-half(t), front - long * t) for t in reversed(T)]
    K.prism("saddle_pan", [(x * 0.97, z) for x, z in edge], "y", y - 0.004, y + 0.002, "steel")
    K.tube("saddle_piping", [(x, y + 0.002, z) for x, z in edge], 0.0032, "cushion", seg=6, closed=True)
    for s in (-1, 1):
        K.tube("saddle_spring", [(s * 0.075 + 0.017 * math.cos(a), y - 0.006 - 0.0042 * a / math.tau * 2.2, 9.795 + 0.017 * math.sin(a)) for a in (math.tau * i / 12 for i in range(61))], 0.0030, "steel", seg=5)
        K.tube("saddle_rail", K.bend([(s * 0.075, y - 0.052, 9.795), (s * 0.030, y - 0.052, 9.840), (s * 0.018, y - 0.040, 9.900), (s * 0.012, y - 0.006, 10.010)], 0.03, 4), 0.0050, "steel", seg=6)
        K.strap("saddle_belt", [(Vector((s * x, yy, z)), Vector((s, 0.25, 0)).normalized()) for x, yy, z in ((0.118, y - 0.004, 9.775), (0.150, y - 0.024, 9.775), (0.158, y - 0.100, 9.780), (0.154, y - 0.175, 9.790))], 0.044, "webbing")
        K.box("saddle_buckle", (s * 0.156 - 0.003, y - 0.215, 9.765), (s * 0.156 + 0.003, y - 0.172, 9.815), "steel", bevel=0.001)
    K.box("saddle_clamp", (-0.034, y - 0.058, 9.862), (0.034, y - 0.034, 9.918), "steel", bevel=0.003)


def rear_armour():
    """The tail gunner's armour, by figure 163 of the parts book: three plates one above another,
    narrow where they pass between the two guns. They stand just clear of the guns' full swing."""
    z, t = 10.232, 0.0065
    fl = H.skin_y(0.0, z, False)
    low, mid, top = fl + 0.018, 0.045, 0.205

    def plate(name, outline, a, b):
        K.prism(name, outline + [(-x, yy) for x, yy in reversed(outline)], "z", a, b, "olive_drab", bevel=0.0012)

    def bolts(at, a):
        for x, yy in at:
            for s in (-1, 1):
                K.lathe("rear_bolt", [(-0.0050, 0.0), (-0.0045, 0.0080), (0.0, 0.0080)], (s * x, yy, a), "z", "olive_drab", seg=6)
    plate("rear_plate_low", [(0.128, low), (0.150, low + 0.010), (0.158, low + 0.032), (0.158, low + 0.095), (0.100, mid - 0.004)], z, z + t)
    plate("rear_plate_mid", [(0.098, mid), (0.106, mid + 0.046), (0.176, mid + 0.082), (0.182, top - 0.012), (0.174, top)], z, z + t)
    bolts([(0.132, low + 0.024), (0.132, low + 0.092), (0.070, mid - 0.022), (0.036, mid - 0.022)], z)
    bolts([(0.070, mid + 0.022), (0.036, mid + 0.022), (0.150, top - 0.022), (0.090, top - 0.022), (0.030, top - 0.022)], z)
    # hinges between the lower two, an angle under the top one, which leans away from him
    for s in (-1, 1):
        K.box("rear_hinge", (s * 0.053 - 0.030, mid - 0.034, z - 0.0028), (s * 0.053 + 0.030, mid + 0.034, z), "steel", bevel=0.0008)
        K.tube("rear_hinge_pin", [(s * 0.053 - 0.030, mid - 0.002, z - 0.004), (s * 0.053 + 0.030, mid - 0.002, z - 0.004)], 0.0036, "steel", seg=8)
    K.box("rear_angle", (-0.172, top - 0.004, z + t), (0.172, top, z + t + 0.024), "olive_drab", bevel=0.0008)
    turn = ("x", 20, (0, top, z))
    K.box("rear_plate_top", (-0.176, top + 0.002, z), (0.176, top + 0.086, z + t), "olive_drab", bevel=0.0012, turn=turn)
    # feet on the floor, and a stay to the wall on each side
    for s in (-1, 1):
        K.box("rear_foot", (s * 0.105 - 0.020, fl, z - 0.004), (s * 0.105 + 0.020, low + 0.030, z), "bronze_green", bevel=0.001)
        K.box("rear_foot", (s * 0.105 - 0.020, fl, z - 0.030), (s * 0.105 + 0.020, fl + 0.005, z), "bronze_green", bevel=0.001)
        far, n = against((s * 0.150, 0.135, z + 0.014), (s, 0, 0), 0.001)
        K.tube("rear_stay", [(s * 0.158, 0.150, z + 0.011), tuple(far)], 0.0060, "steel", seg=8)
        K.lathe("rear_stay_foot", [(0, 0.017), (0.003, 0.017), (0.005, 0.009)], tuple(far), tuple(n), "steel", seg=12)
    K.face("rear_text", "armor", (0, (mid + 0.082 + top) / 2 - 0.004, z), (-1, 0, 0), (0, 1, 0), width=0.110, sheet="marks", lift=0.0006)


def ball_guard():
    """The curved sheet that stands behind the ball turret in a wartime photograph of a G's waist,
    with its placard. The real one goes all the way across. Ours stops short on the right, to leave
    the walkway clear."""
    zt, r, top, thick = -0.165, 0.660, -0.655, 0.0025
    turns = [math.radians(-104 + 86 * i / 24) for i in range(25)]
    bm, rows, rim = bmesh.new(), [], []
    for a in turns:
        d = Vector((math.sin(a), 0, math.cos(a)))
        foot = max(H.skin_y(d.x * r, zt + d.z * r, False), -1.055) + 0.003
        rows.append([bm.verts.new(K.B(Vector((0, yy, zt)) + d * q)) for yy, q in ((foot, r), (top, r), (top, r + thick), (foot, r + thick))])
        rim.append(tuple(Vector((0, top, zt)) + d * (r + thick / 2)))
    for p, q in zip(rows, rows[1:]):
        for i in range(4):
            bm.faces.new((p[i], q[i], q[(i + 1) % 4], p[(i + 1) % 4]))
    bm.faces.new(rows[0])
    bm.faces.new(rows[-1][::-1])
    K.add("ball_guard", bm, "alu_plain", smooth_angle=40)
    K.tube("ball_guard_rim", rim, 0.0050, "bare", seg=8)
    end = turns[-1]
    d = Vector((math.sin(end), 0, math.cos(end)))
    K.tube("ball_guard_post", [tuple(Vector((0, yy, zt)) + d * (r + thick / 2)) for yy in (-1.050, top)], 0.0070, "bare", seg=8)
    K.wrap("floor_sign", "turret_floor", (0, -0.800, zt), (0, 1, 0), "axis", r + thick + 0.0008, 0.038, (-0.55, 0, 1), sheet="equip")
    for a in (-88, -68, -46, -24):                        # feet, screwed to the floor
        d = Vector((math.sin(math.radians(a)), 0, math.cos(math.radians(a))))
        foot = max(H.skin_y(d.x * r, zt + d.z * r, False), -1.055)
        K.lathe("ball_guard_bolt", [(0, 0.0070), (0.004, 0.0060), (0.005, 0.0)], tuple(Vector((0, foot + 0.030, zt)) + d * (r + thick)), tuple(d), "steel", seg=8)
    for a0, a1 in ((-88, -62), (-62, -40), (-40, -18)):
        P = [Vector((math.sin(math.radians(a)), 0, math.cos(math.radians(a)))) * r for a in (a0, (a0 + a1) / 2, a1)]
        S.solid("ball_guard", (min(p.x for p in P) - 0.01, -1.06, zt + min(p.z for p in P) - 0.01), (max(p.x for p in P) + 0.01, top, zt + max(p.z for p in P) + 0.01))


def waist():
    ball_hanger()
    ball_guard()
    z6 = -0.803
    # Aft face of station 6. On the aircraft's left the liaison set's dynamotor, with the IFF set
    # on the shelf over it; on the right the fuse box and a first aid kit
    for y, d in ((-0.520, 0.24), (-0.270, 0.27)):
        K.box("dyn_shelf", (-0.800, y, z6), (-0.400, y + 0.013, z6 + d), "bare", bevel=0.002)
        for x in (-0.785, -0.415):
            K.tube("shelf_strut", [(x, y + 0.002, z6 + d - 0.02), (x, y - 0.150, z6 + 0.004)], 0.0075, "bare", seg=6)
    K.lathe("dynamotor", [(-0.150, 0.0), (-0.150, 0.060), (-0.130, 0.075), (0.130, 0.075), (0.150, 0.060), (0.150, 0.0)], (-0.600, -0.402, z6 + 0.120), "x", "black", seg=22)
    K.box("dyn_base", (-0.740, -0.508, z6 + 0.050), (-0.460, -0.462, z6 + 0.190), "crinkle", bevel=0.003)
    sign_at = (-0.600, -0.485, z6 + 0.190)
    K.face("dyn_plate", "dynamotor", sign_at, (1, 0, 0), (0, 1, 0), width=0.092, sheet="stores", lift=0.001)
    unit("iff_set", "iff_set", (-0.600, -0.257 + 0.0955, z6 + 0.260), "+z", 0.250, w=0.330, sheet="stores")
    for q in (-1, 1):
        K.tube("iff_handle", K.bend([(-0.600 + q * 0.140, -0.115, z6 + 0.260), (-0.600 + q * 0.140, -0.115, z6 + 0.290), (-0.600 + q * 0.140, -0.210, z6 + 0.290), (-0.600 + q * 0.140, -0.210, z6 + 0.260)], 0.014, 3), 0.0050, "bare", seg=8)
    unit("waist_fuses", "fusebox", (0.620, 0.050, z6 + 0.060), "+z", 0.055, m="bare", h=0.28, fix=True)
    first_aid("waist", (0.500, 0.310, z6 + 0.051), (0, 0, 1))

    for s, f in ((-1, "+x"), (1, "-x")):
        # Wooden box on the wall ahead of each gun, high up, on a bracket that stops it swaying
        z0, z1, y0, y1 = 1.46, 1.90, -0.42, 0.06
        w = H.wall_min(z0, z1, y0, y1, s)
        xo, xi = w - 0.055, w - 0.245
        lo, hi = _span((s * xi, y0, z0), (s * xo, y1, z1))
        ammo_box("waist_box", lo, hi, 1.83, label="waist_box", label_face=f)
        for z in (z0 + 0.07, z1 - 0.07):
            K.box("box_bracket", *_span((s * xo, y0 + 0.04, z - 0.02), (s * (w - 0.002), y1 - 0.06, z + 0.02)), "bare", bevel=0.002)
        K.box("box_ledge", *_span((s * (xi - 0.005), y0 - 0.016, z0), (s * (w - 0.002), y0, z1)), "strut", bevel=0.002)
        for z in (z0 + 0.07, z1 - 0.07):
            K.tube("box_stay", [(s * (xi + 0.02), y0 - 0.012, z), (s * (H.wall(z, y0 - 0.20, s) - 0.003), y0 - 0.20, z)], 0.008, "bare", seg=6)
        S.solid("waist_box", lo, hi)
        S.chute("waist" + ("L" if s < 0 else "R"), (s * (xi + xo) / 2, y1 + 0.018, 1.83), (-s * 0.55, 0.83, 0), (s, 0, 0), via=[])
        # gun mount: bracket from the sill to the pintle
        ws = H.wall_min(2.52, 2.84, -0.17, -0.06, s) - 0.004
        K.box("mount_plate", *_span((s * (ws - 0.012), -0.17, 2.52), (s * (ws + 0.004), -0.055, 2.84)), "steel", bevel=0.003)
        K.prism("mount_arm", [(s * ws, -0.160), (s * 0.885, -0.115), (s * 0.885, -0.080), (s * ws, -0.075)], "z", 2.645, 2.715, "steel", bevel=0.003)
        for y in (-0.150, -0.075):
            for z in (2.545, 2.605, 2.755, 2.815):
                K.lathe("mount_bolt", [(0, 0.0075), (0.005, 0.0075), (0.006, 0.0)], (s * (ws - 0.012), y, z), (-s, 0, 0), "steel", seg=6)
        K.lathe("mount_socket", [(0, 0.030), (0.004, 0.034), (0.070, 0.034), (0.072, 0.0195)], (s * 0.92, -0.125, 2.68), "y", "steel", seg=18)
        # oxygen, interphone, heated-suit box aft of the window
        w = H.wall_min(3.42, 3.70, -0.15, 0.22, s)
        oxygen_station(s * (w - 0.065), 0.14, 3.46, f)
        at, n = against((0, 0.150, 3.735), (s, 0, 0), 0.030)
        wall_plate("oxygen_card", at, n, w=0.100)
        # armour above and below the window
        armour_sheet("armour_low", s, -8, -37, 2.10, 3.27, 0.10)
        armour_sheet("armour_high", s, 63, 78, 2.22, 3.15, 0.08)

    # two of the fixed oxygen bottles, low on the left wall
    r, L = 0.128, 0.56
    spots = [(H.nestle(0.92, L, y, r, -1, 0.012), y) for y in (-0.72, -0.44)]
    for i, (x, y) in enumerate(spots):
        bottle(f"o2_waist_{i}", (-x, y, 0.92), "z", r, L, face=(1, 0.35, 0))
    S.solid("o2_waist", (-1.05, -1.06, 0.64), (-(min(x for x, _ in spots) - r - 0.01), -0.30, 1.20))
    # emergency transmitter in its yellow bag, strapped to the right wall aft of station 6
    fy = H.floor_at(0.80)
    w = H.wall_min(0.65, 0.95, fy + 0.01, fy + 0.42, 1)
    items.place("radio578", "waist", (w - 0.125, fy + 0.2300, 0.800), (-1, 0, 0))
    for z in (0.655, 0.945):
        to_wall("gibson_anchor", (w - 0.012, fy + 0.170, z), "-x", 0.012, 0.018, "steel")
    S.solid("radio578", (w - 0.24, fy - 0.02, 0.645), (w, fy + 0.45, 0.955))
    # walk-around bottles: two on the left and one on the right
    hang("o2", "waist_left_1", -0.090, "+x", z=1.270)
    hang("o2", "waist_left_2", -0.060, "+x", z=4.020)
    hang("o2", "waist_right", -0.090, "-x", z=1.200)
    recharge(0.040, "+x", z=1.090)
    recharge(-0.020, "+x", z=4.180)
    recharge(0.040, "-x", z=1.035)
    # the trailing aerial's reel, low on the right behind the gun
    w = H.wall_min(3.60, 3.86, -0.58, -0.36, 1)
    aerial_reel((w - 0.125, -0.470, 3.740))
    # parachute packs for the two gunners and the man in the ball, and a box of spare rounds
    for s, z, who in ((-1, 2.020, "waist_left"), (1, 2.020, "waist_right"), (-1, 1.330, "ball")):
        items.place("chute", who, (s * 0.450, H.floor_at(z) + 0.068, z), (0, 1, 0), (-s, 0, 0))
    z = 3.700
    w = H.wall_min(z - 0.26, z + 0.26, H.floor_at(z) + 0.01, H.floor_at(z) + 0.30, -1)
    items.place("ammo", "waist", (-min(w - 0.130, 0.520), H.floor_at(z) + 0.1512, z), (1, 0, 0))
    S.solid("ammo_box", (-min(w - 0.130, 0.520) - 0.12, H.floor_at(z), z - 0.27), (-min(w - 0.130, 0.520) + 0.12, H.floor_at(z) + 0.30, z + 0.27))

    # the conduit on the right ends in a box ahead of the door
    x, y = H.wall(4.36, -0.245, 1), -0.245
    unit("door_box", "jackbox", (x - 0.095, y, 4.38), "-x", 0.045, w=0.11, fix=True)
    # the entry door's lock and red emergency handle; build_interior.py makes the rest of it
    xh = H.wall(4.75, -0.16, 1)
    K.box("door_lock", (xh - 0.035, -0.20, 4.70), (xh - 0.004, -0.12, 4.80), "black", bevel=0.004)
    lever("door_handle", (xh - 0.03, -0.16, 4.75), (xh - 0.045, -0.16, 4.90), 0.012, knob="red", r=0.007)
    at, n = against((0, 0.120, 4.330), (1, 0, 0), 0.030)
    wall_plate("door_release", at, n, w=0.110, m="red")
    hang("ctc", "waist", 0.000, "-x", z=5.420)              # "aft of the main entrance door"


# --- tail --------------------------------------------------------------------------------------------------

def tail():
    fl = H.skin_y(0.0, 9.9, False)
    zb = 7.61
    for s, f in ((-1, "+x"), (1, "-x")):
        # 565-round boxes either side of the crawlway; their belts run aft to the guns
        # (fifteen layers of 36 rounds, and low enough for the chute to clear the frames over it)
        z0, z1, y0, y1 = 8.55, 9.35, fl, 0.165
        w = H.wall_min(z0, z1, y0 + 0.03, y1, s)
        xi = 0.345
        lo, hi = _span((s * xi, y0, z0), (s * min(w - 0.012, xi + 0.17), y1, z1))
        ammo_box("tail_box", lo, hi, 9.28, label="tail_rounds", label_face=f, placard="tail_box", placard_face=f)
        xc = (lo[0] + hi[0]) / 2
        S.chute("tail" + ("L" if s < 0 else "R"), (xc, y1 + 0.018, 9.28), (-s * 0.20, 0.55, 0.80), (0, 0, 0),
                via=[(s * 0.372, 0.215, 9.62), (s * 0.40, 0.08, 10.20)])
        K.box("knee_pad", (s * 0.17 - 0.075, fl, 9.90), (s * 0.17 + 0.075, fl + 0.055, 10.19), "cushion", bevel=0.018, soft=True)
        w = H.wall_min(9.55, 9.75, 0.29, 0.41, s)      # above the chute
        unit("tail_reg", "oxygen" if s < 0 else "jackbox", (s * (w - 0.055), 0.35, 9.62), f, 0.045, w=0.11, fix=True)
    # bicycle-type saddle on its springs, with a lap belt
    K.lathe("saddle_post", [(0, 0.05), (0.012, 0.05), (0.02, 0.020), (0.19, 0.020), (0.195, 0.014), (0.215, 0.014)], (0, fl, 9.89), "y", "steel", seg=18)
    saddle(fl + 0.232)
    S.solid("saddle", (-0.13, fl, 9.74), (0.13, fl + 0.285, 10.04))
    rear_armour()
    # a walk-around bottle, a first aid kit and his parachute, on the way in to his seat
    hang("o2", "tail", 0.050, "+x", z=8.200)
    recharge(0.110, "+x", z=8.380)
    at, n = against((0, 0.200, 8.200), (1, 0, 0), 0.051)
    first_aid("tail", at, n)
    w = H.wall_min(7.82, 8.26, fl + 0.02, fl + 0.22, 1)
    items.place("chute", "tail", (w - 0.075, fl + 0.128, 8.040), (-1, 0.10, 0))
    alarm_bell(*against((0, 0.440, 9.350), (1, 0, 0), 0.002))
