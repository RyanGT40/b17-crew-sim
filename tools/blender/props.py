# The cabin's equipment, compartment by compartment, nose to tail. Called by
# build_interior.py, which supplies the kit (K), the fitted hull (H) and these helpers:
#   S.solid(name, lo, hi)            collision box for something the player could walk into
#   S.chute(id, start, out, bullet)  where an ammunition chute leaves its box
#   S.gun_at(id, at, to)             a gun nobody mans: barrel axis from `at` toward `to`
#
# Layout follows the B-17G as described by the Hangar Thirteen Foundation's survey of wartime
# photographs and manuals, and the Haynes B-17 manual's walk through the aircraft. "Left" is
# the aircraft's left (-x). Walls are lettered by station: 3 is the bulkhead behind the nose,
# 4 behind the flight deck, 5 and 6 either end of the radio room.
import math

from mathutils import Vector

from airframe import CHEEK_AT, CHEEK_DIR, hatch_half
from cabin import RADIO_FLOOR
from kit import CAP, FLANGE, FRAME_FLANGE, WEB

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
    """A pair of brackets holding a box off the wall behind it."""
    n, _ = FACING[facing]
    k = 0 if n[0] else 2
    c = [(a + b) / 2 for a, b in zip(lo, hi)]
    c[k] = (lo[k] if n[k] > 0 else hi[k]) + n[k] * 0.002
    for q in (-1, 1):
        p = list(c)
        p[2 - k] += q * ((hi[2 - k] - lo[2 - k]) / 2 - 0.014)
        to_wall(name + "_bracket", p, facing, 0.007, (hi[1] - lo[1]) * 0.36, m)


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
        mount(name, a, b, facing, "black" if m == "crinkle" else m)
    return a, b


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


def extinguisher(name, c, face):
    """CO2 bottle with trigger head and horn. Aircraft ones were grey, not red."""
    K.lathe(name, [(-0.20, 0.0), (-0.20, 0.045), (-0.185, 0.058), (0.10, 0.058), (0.14, 0.045), (0.165, 0.020), (0.175, 0.020)], c, "y", "grey", seg=20)
    x, y, z = c
    f = Vector(face)
    K.box(name + "_head", (x - 0.017, y + 0.172, z - 0.017), (x + 0.017, y + 0.215, z + 0.017), "brass", bevel=0.003)
    a, b = Vector((x, y + 0.205, z)), Vector((x, y + 0.235, z)) + f * 0.085
    K.tube(name + "_grip", [tuple(a), tuple(b)], 0.007, "black", seg=6)
    side = f.cross(Vector((0, 1, 0)))
    p = Vector((x, y + 0.19, z)) + side * 0.02
    K.tube(name + "_hose", K.bend([tuple(p), tuple(p + side * 0.055), tuple(p + side * 0.060 - Vector((0, 0.12, 0)))], 0.03), 0.007, "rubber", seg=6)
    K.lathe(name + "_horn", [(0, 0.010), (0.16, 0.030), (0.16, 0.026), (0.02, 0.008)], tuple(p + side * 0.060 - Vector((0, 0.12, 0))), (0, -1, 0), "black", seg=14, caps=False)
    K.wrap(name + "_label", "co2", (x, y - 0.04, z), (0, 1, 0), "axis", 0.0590, 0.036, face)
    for dy in (-0.125, 0.065):                # clamps, on a bracket from the wall
        K.lathe(name + "_clamp", [(-0.010, 0.0585), (-0.010, 0.0612), (0.010, 0.0612), (0.010, 0.0585)], (x, y + dy, z), "y", "steel", seg=20)
        to_wall(name + "_bracket", tuple(Vector((x, y + dy, z)) - f * 0.050), "+z" if f.z > 0 else "-z", 0.022, 0.011)


def first_aid(c, facing, w=0.20, h=0.15, d=0.07):
    n, r = FACING[facing]
    k = 0 if n[0] else 2
    lo, hi = [0] * 3, [0] * 3
    for i in range(3):
        half = h / 2 if i == 1 else abs(r[i]) * w / 2
        lo[i], hi[i] = c[i] - half, c[i] + half
    lo[k], hi[k] = sorted((c[k], c[k] - n[k] * d))
    K.box("first_aid", lo, hi, "canvas_od", bevel=0.012)
    mount("first_aid", lo, hi, facing)
    sign("cross", (c[0], c[1] + 0.018, c[2]), facing, w=0.075, sheet="marks", lift=0.002)
    sign("firstaid", (c[0], c[1] - 0.048, c[2]), facing, w=0.10, sheet="marks", lift=0.002)


def oxygen_station(wall_x, y, z, facing, jack=True, gap=0.128):
    """Regulator, flow indicator and interphone box, as fitted at every crew position."""
    s = -1 if facing == "+x" else 1          # which way is outboard
    x = wall_x
    unit("o2_reg", "oxygen", (x, y, z), facing, 0.05, w=0.115, fix=True)
    unit("o2_flow", "flow", (x, y, z + gap), facing, 0.05, w=0.115, fix=True)
    if jack:
        unit("jack", "jackbox", (x, y - 0.118, z), facing, 0.045, w=0.110, fix=True)
    # the mask hose hangs from the bottom of the regulator, with its coupling on the end
    pts = [(x + s * 0.024, y - 0.05, z + gap), (x + s * 0.024, y - 0.11, z + gap), (x - s * 0.035, y - 0.24, z + gap + 0.01), (x - s * 0.030, y - 0.40, z + gap + 0.005)]
    K.tube("o2_hose", K.bend(pts, 0.09, 6), 0.013, "rubber", seg=8)
    K.lathe("o2_hose_end", [(-0.012, 0.0150), (0.030, 0.0150), (0.034, 0.0115), (0.052, 0.0115), (0.052, 0.0)], pts[-1], (0, -1, 0), "bare", seg=10)


def lever(name, a, b, knob_r, m="bare", knob="black", r=0.0035, keep=None):
    K.tube(name, [a, b], r, m, seg=6, keep=keep)
    d = (Vector(b) - Vector(a)).normalized()
    K.lathe(name + "_knob", [(-knob_r, 0.0), (-knob_r * 0.7, knob_r * 0.72), (0, knob_r), (knob_r * 0.7, knob_r * 0.72), (knob_r, 0.0)], b, tuple(d), knob, seg=10, keep=keep)


# --- nose ------------------------------------------------------------------------------------

def nose():
    fl = -1.01
    # Bombardier's seat, over the clear cover of the chin turret
    K.lathe("chin_cover", [(0, 0.262), (0.045, 0.262), (0.060, 0.252), (0.060, 0.228)], (0, fl, -10.24), "y", "bare", seg=32, caps=False)
    K.lathe("chin_dome", [(0.058, 0.231), (0.075, 0.155), (0.080, 0.0)], (0, fl, -10.24), "y", "pane", seg=32)
    K.lathe("bomb_seat_post", [(0.075, 0.05), (0.085, 0.028), (0.33, 0.028)], (0, fl, -10.26), "y", "steel", seg=14)
    K.cushion("bomb_seat", (0, -0.637, -10.26), (0.38, 0.082, 0.36), "cushion", sat=0.010)
    K.box("bomb_seat_pan", (-0.175, -0.70, -10.43), (0.175, -0.675, -10.09), "bronze_green", bevel=0.004)
    K.cushion("bomb_seat_back", (0, -0.30, -10.04), (0.34, 0.24, 0.046), "cushion", turn=8, crown=0.006)
    for s in (-1, 1):
        K.tube("bomb_seat_arm", K.bend([(s * 0.12, -0.69, -10.12), (s * 0.12, -0.69, -10.02), (s * 0.12, -0.24, -10.00)], 0.05), 0.010, "bronze_green")
    S.solid("bomb_seat", (-0.19, fl, -10.44), (0.19, -0.18, -10.00))

    # Norden sight, on the centreline behind the flat pane: stabiliser below, sight head on top
    sb = max(H.skin_y(0.0, z, False, -0.6) for z in (-10.72, -10.64)) + 0.002
    K.lathe("norden_post", [(0, 0.05), (0.02, 0.05), (0.03, 0.026), (-0.73 - sb, 0.026)], (0.0, sb, -10.68), "y", "steel", seg=14)
    unit("norden_stab", "norden", (0.0, -0.655, -10.555), "+z", 0.26, w=0.215)
    K.lathe("norden_head", [(0, 0.095), (0.09, 0.095), (0.10, 0.085), (0.13, 0.060), (0.13, 0.0)], (-0.01, -0.572, -10.70), "y", "black", seg=22)
    K.lathe("norden_tube", [(0, 0.022), (0.10, 0.022), (0.10, 0.030), (0.135, 0.026), (0.135, 0.0)], (-0.01, -0.47, -10.72), (0, 0.80, 0.60), "black", seg=14)
    K.lathe("norden_knob", [(0, 0.020), (0.03, 0.020), (0.03, 0.0)], (0.085, -0.52, -10.70), "x", "bare", seg=12)

    # Bomb control panel on the left wall, under the forward window
    w = H.wall_min(-10.36, -10.04, -0.70, -0.40, -1)
    unit("bomb_panel", "bombpanel", (-w + 0.09, -0.53, -10.20), "+x", 0.07, w=0.33, fix=True)
    K.tube("bomb_conduit", K.bend([(-w + 0.05, -0.645, -10.10), (-w + 0.05, -0.90, -10.10), (-w + 0.12, -0.99, -9.9)], 0.06), 0.012, "bare")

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
        hang = mount - d * 0.72
        x = hang.x * 0.80
        top = H.skin_y(x, hang.z, True) - 0.006
        K.tube("gun_cord", [(hang.x, hang.y + 0.06, hang.z), (x, top - 0.045, hang.z)], 0.006, "webbing", seg=6)
        K.tube("cord_eye", [(x + 0.014 * math.cos(a), top - 0.030 + 0.014 * math.sin(a), hang.z) for a in (2 * math.pi * i / 12 for i in range(12))], 0.003, "steel", seg=5, closed=True)
        K.lathe("cord_plate", [(-0.016, 0.004), (-0.004, 0.020), (0.0, 0.020), (0.0, 0.0)], (x, top + 0.002, hang.z), "y", "steel", seg=12)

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
    z3 = H.bulkhead(-0.6, 0.02, -8.48, -1)      # Station 3, the rear bulkhead
    K.lathe("nav_lamp_foot", [(0, 0.024), (0.006, 0.024), (0.011, 0.009), (0.020, 0.008)], (-0.86, -0.16, z3), (0, 0, -1), "black", seg=12)
    lamp = K.bend([(-0.86, -0.16, z3 - 0.005), (-0.86, -0.10, -8.62), (-0.76, -0.12, -8.72)], 0.05)
    K.tube("nav_lamp_neck", lamp, 0.006, "black", seg=6)
    K.lathe("nav_lamp", [(0, 0.014), (0.03, 0.022), (0.065, 0.040), (0.062, 0.036), (0.03, 0.016)], (-0.76, -0.12, -8.72), (0.15, -1, -0.1), "black", seg=14, caps=False)
    K.lathe("nav_bulb", [(0.03, 0.0), (0.035, 0.014), (0.055, 0.016), (0.062, 0.0)], (-0.76, -0.12, -8.72), (0.15, -1, -0.1), "lamp", seg=10)
    S.solid("nav_table", (-w, fl, -9.12), (-0.40, -0.38, -8.50))

    # On the rear bulkhead: oxygen and interphone either side of the crawlway
    for x, s in ((-0.60, -1), (0.52, 1)):
        unit("s3_reg", "oxygen", (x, 0.02, -8.545), "-z", 0.045, w=0.12, fix=True)
        unit("s3_flow", "flow", (x + s * 0.135, 0.02, -8.545), "-z", 0.045, w=0.12, fix=True)
        unit("s3_jack", "jackbox", (x, -0.105, -8.545), "-z", 0.045, w=0.11, fix=True)
    K.box("spare_lamps", (0.10, 0.20, -8.545), (0.19, 0.27, z3 + 0.001), "crinkle", bevel=0.005)
    first_aid((0.42, 0.26, -8.57), "-z")
    extinguisher("ext_nose", (0.43, -0.62, -8.57), (0, 0, -1))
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
    K.lathe("drift", [(0, 0.075), (0.02, 0.075), (0.03, 0.050), (0.56, 0.050), (0.57, 0.066), (0.67, 0.066), (0.68, 0.050), (0.68, 0.0)], (0.68, fl, -8.80), "y", "crinkle", seg=20)
    K.lathe("drift_eye", [(0, 0.022), (0.07, 0.022), (0.07, 0.030), (0.10, 0.026), (0.10, 0.0)], (0.66, -0.36, -8.80), (-0.75, 0.66, 0), "black", seg=12)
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
        K.cushion("seat_back_cushion", (x, 0.556, -6.998), (0.37, 0.43, 0.060), "cushion_yellow", turn=19.5)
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
    # hydraulic panel: motor, pump, filter and pipes
    w = H.wall_min(-6.58, -6.05, -0.29, -0.02, 1)
    K.box("hyd_plate", (w - 0.035, -0.285, -6.58), (w - 0.020, -0.01, -6.05), "bronze_green", bevel=0.002)
    K.lathe("hyd_motor", [(-0.12, 0.030), (-0.12, 0.062), (0.05, 0.062), (0.05, 0.045), (0.12, 0.040), (0.12, 0.0)], (w - 0.093, -0.20, -6.42), "z", "black", seg=18)
    K.lathe("hyd_filter", [(-0.075, 0.0), (-0.075, 0.030), (-0.06, 0.036), (0.05, 0.036), (0.05, 0.042), (0.075, 0.042), (0.075, 0.0)], (w - 0.074, -0.135, -6.15), "y", "bare", seg=16)
    for k, z in enumerate((-6.28, -6.25, -6.22)):
        K.tube("hyd_pipe", K.bend([(w - 0.05, -0.20 + k * 0.045, -6.32), (w - 0.05, -0.20 + k * 0.045, z), (w - 0.05, -0.03, z), (w - 0.05, -0.03, -5.86)], 0.03), 0.0065, "copper", seg=6)

    # Station 4 bulkhead, either side of the bomb bay door
    zb = -5.815
    unit("fuse_panel", "fusebox", (-0.535, 0.40, zb - 0.06), "-z", 0.055, m="bronze_green", h=0.38, fix=True)
    for x in (-0.62, -0.535, -0.45):
        K.tube("fuse_conduit", [(x, 0.26, zb - 0.03), (x, -0.30, zb - 0.03)], 0.011, "bare", seg=8)
    extinguisher("ext_deck", (-0.40, -0.02, zb - 0.075), (0, 0, -1))
    K.lathe("reservoir", [(-0.20, 0.0), (-0.20, 0.075), (-0.18, 0.088), (0.18, 0.088), (0.20, 0.075), (0.20, 0.0)], (0.43, 0.46, zb - 0.11), "y", "bronze_green", seg=22)
    K.lathe("accumulator", [(-0.22, 0.0), (-0.21, 0.035), (-0.17, 0.055), (0.17, 0.055), (0.21, 0.035), (0.22, 0.0)], (0.62, 0.36, zb - 0.09), "y", "steel", seg=20)
    for x, y0 in ((0.43, 0.26), (0.62, 0.14)):
        K.tube("hyd_line", K.bend([(x, y0, zb - 0.09), (x, -0.05, zb - 0.05), (0.80, -0.08, zb - 0.05)], 0.04), 0.008, "copper", seg=6)
    for y in (0.36, 0.56):
        K.lathe("reservoir_strap", [(-0.012, 0.089), (-0.012, 0.092), (0.012, 0.092), (0.012, 0.089)], (0.43, y, zb - 0.11), "y", "steel", seg=22)
    # fuel transfer valves under the door sill, with the leather scuff pad between them
    K.box("scuff_pad", (-0.115, DECK + 0.02, zb - 0.012), (0.115, -0.075, zb + 0.002), "cushion", bevel=0.004)
    for s in (-1, 1):
        K.lathe("xfer_valve", [(0, 0.052), (0.006, 0.052), (0.008, 0.020), (0.026, 0.018), (0.026, 0.0)], (s * 0.185, -0.19, zb), (0, 0, -1), "bare", seg=18)
        K.box("xfer_handle", (s * 0.185 - 0.040, -0.196, zb - 0.034), (s * 0.185 + 0.040, -0.184, zb - 0.026), "black", bevel=0.003, turn=("z", s * 30))
    sign("transfer", (-0.36, -0.245, zb), "-z", w=0.13)
    K.face("floor_sign", "turret_floor", (0.0, DECK, -6.40), (1, 0, 0), (0, 0, -1), width=0.20, lift=0.002)

    # Sperry upper turret: base on the floor, two legs up to the ring, ammunition cans in V braces
    zt = -6.02
    K.lathe("turret_base", [(0, 0.235), (0.022, 0.230), (0.026, 0.18), (0.030, 0.07), (0.045, 0.065), (0.050, 0.0)], (0, DECK, zt), "y", "bronze_green", seg=32)
    yr = 1.075
    K.lathe("turret_ring", [(0, 0.385), (0, 0.432), (0.040, 0.432), (0.040, 0.385)], (0, yr, zt), "y", "bronze_green", seg=40, caps=False)
    K.lathe("turret_ring_low", [(0, 0.385), (0.040, 0.385)], (0, yr, zt), "y", "steel", seg=40, caps=False)
    for s in (-1, 1):
        leg = K.bend([(s * 0.20, DECK + 0.03, zt), (s * 0.375, DECK + 0.13, zt), (s * 0.415, 0.30, zt), (s * 0.415, yr + 0.005, zt)], 0.10)
        K.tube("turret_leg", leg, 0.028, "bronze_green", seg=12)
        K.box("turret_foot", (s * 0.30 - 0.05, 0.02, zt - 0.06), (s * 0.30 + 0.05, 0.035, zt + 0.06), "bare", bevel=0.004)
        K.tube("turret_foot_arm", [(s * 0.35, 0.026, zt), (s * 0.41, 0.03, zt)], 0.012, "bronze_green", seg=8)
        for q in (-1, 1):
            K.tube("turret_brace", [(s * 0.415, 0.52, zt), (s * 0.385, yr + 0.01, zt + q * 0.16)], 0.012, "bronze_green", seg=8)
            K.box("turret_can", (s * 0.40 - 0.045, 0.72, zt + q * 0.105 - 0.075), (s * 0.40 + 0.045, 1.03, zt + q * 0.105 + 0.075), "olive_drab", bevel=0.006)
            sign("top_can", (s * 0.40 - s * 0.045, 0.88, zt + q * 0.105), "-x" if s > 0 else "+x", w=0.085, sheet="marks")
        S.solid("turret_leg", (s * 0.415 - 0.05, DECK, zt - 0.05) if s > 0 else (-0.465, DECK, zt - 0.05), (0.465, 1.1, zt + 0.05) if s > 0 else (-0.365, 1.1, zt + 0.05))


def _span(a, b):
    return tuple(min(p, q) for p, q in zip(a, b)), tuple(max(p, q) for p, q in zip(a, b))


# --- bomb bay --------------------------------------------------------------------------------------

BAY = (-5.775, -4.279)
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
    zs = (-5.52, -4.56)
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
        rope = [(s * 0.325, 0.03, z0 + 0.03), (s * 0.212, 0.005, -5.52), (s * 0.205, -0.035, -5.04), (s * 0.212, 0.005, -4.56), (s * 0.325, 0.03, z1 - 0.03)]
        K.tube("rope", K.bend(rope, 0.2, 4), 0.008, "webbing", seg=6)
        for z in (z0 + 0.016, z1 - 0.016):
            K.lathe("rope_eye", [(-0.016, 0.0), (-0.016, 0.014), (0.016, 0.014), (0.016, 0.0)], (s * 0.325, 0.03, z), "z", "steel", seg=8)
    bombs = []
    for level, y in enumerate(BOMB_Y):
        for s in (-1, 1):
            w = min(H.wall(-5.04 + q, y + e, s) for q in (-0.6, 0, 0.5) for e in (-BOMB_R, 0, BOMB_R))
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
        K.join(f"Bomb_{i}", bomb(f"bomb_{i}", s * x, y, -5.04, s))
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
    z5, z6 = -4.233, -0.844
    # Operator's table in the forward left corner. On the G, with its bare walls, it was plain wood.
    top = fl + 0.74
    w = H.wall_min(z5 + 0.02, -3.52, top - 0.03, top, -1)
    x0, x1 = -w + 0.02, -0.345
    K.box("radio_desk", (x0, top - 0.024, z5), (x1, top, -3.52), "ply", bevel=0.004, grain="x")
    K.box("radio_desk_lip", (x0, top - 0.040, -3.535), (x1, top + 0.012, -3.515), "spruce", bevel=0.003, grain="x")
    for x in (x0 + 0.06, x1 - 0.03):
        K.tube("radio_desk_leg", [(x, fl, -3.56), (x, top - 0.02, -3.56)], 0.014, "bare", seg=10)
    S.solid("radio_desk", (x0, fl, z5), (x1, top + 0.02, -3.52))
    # liaison receiver, its key and the log
    rw = H.wall_min(z5 + 0.02, -3.94, top + 0.02, top + 0.285, -1)
    xc = -min(rw - 0.245, 0.62)
    # One 1024 x 416 viewport: 716 pixels of receiver, the rest for the logbook.
    faces = []
    unit("bc348", "bc348", (xc, top + 0.142, -3.945), "+z", 0.26, keep=faces, uv_rect=(0, 0, 716 / 1024, 1))
    for s in (-1, 1):
        K.box("bc348_foot", (xc + s * 0.19 - 0.02, top, -4.19), (xc + s * 0.19 + 0.02, top + 0.010, -3.96), "rubber", bevel=0)
    K.box("key_base", (-0.47, top, -3.76), (-0.39, top + 0.012, -3.63), "black", bevel=0.003)
    lever("key_arm", (-0.43, top + 0.022, -3.74), (-0.43, top + 0.030, -3.635), 0.012, r=0.0035)
    K.lathe("key_post", [(0, 0.010), (0.026, 0.008), (0.026, 0.0)], (-0.43, top + 0.010, -3.70), "y", "brass", seg=10)
    K.face("radio_log", "log", (-0.63, top, -3.68), (0.99, 0, 0.12), (0.12, 0, -0.99), width=0.13, lift=0.002,
           keep=faces, uv_rect=(716 / 1024, 0, 1, 1))
    K.join("Radio_faces", faces)
    K.tube("radio_pencil", [(-0.57, top + 0.006, -3.62), (-0.52, top + 0.006, -3.74)], 0.0035, "band_yellow", seg=6)
    K.tube("headset", [(-0.80 + 0.075 * math.cos(a), top + 0.014, -3.72 + 0.075 * math.sin(a)) for a in (math.pi * (0.1 + 1.0 * i / 12) for i in range(13))], 0.005, "black", seg=6)
    for q in (0.1, 1.1):
        K.lathe("earpiece", [(0, 0.030), (0.022, 0.026), (0.022, 0.0)], (-0.80 + 0.075 * math.cos(math.pi * q), top + 0.003, -3.72 + 0.075 * math.sin(math.pi * q)), "y", "black", seg=14)
    # posture chair, dark green cushions
    cx, cz = -0.60, -3.12
    K.lathe("chair_base", [(0, 0.115), (0.012, 0.115), (0.03, 0.035), (0.05, 0.026), (0.40, 0.026)], (cx, fl, cz), "y", "bronze_green", seg=20)
    K.cushion("chair_seat", (cx, fl + 0.4375, cz), (0.38, 0.075, 0.38), "cushion", sat=0.010)
    K.cushion("chair_back", (cx, fl + 0.77, cz + 0.2375), (0.32, 0.22, 0.046), "cushion", turn=8, crown=0.006)
    K.tube("chair_arm", K.bend([(cx, fl + 0.39, cz + 0.05), (cx, fl + 0.39, cz + 0.27), (cx, fl + 0.80, cz + 0.275)], 0.08), 0.013, "bronze_green")
    S.solid("chair", (cx - 0.17, fl, cz - 0.17), (cx + 0.17, fl + 0.9, cz + 0.27))
    # left of the station 5 door: alarm bell, call light; interphone and oxygen over the desk
    K.lathe("bail_bell", [(0, 0.045), (0.015, 0.052), (0.035, 0.040), (0.045, 0.015), (0.045, 0.0)], (-0.42, 0.62, z5), "z", "bare", seg=20)
    K.lathe("call_light", [(0, 0.022), (0.014, 0.022), (0.022, 0.014), (0.026, 0.0)], (-0.42, 0.74, z5), "z", "lamp", seg=14)
    unit("radio_jack", "jackbox", (-0.44, 0.40, z5 + 0.050), "+z", 0.045, w=0.11, fix=True)
    w = H.wall_min(-3.45, -3.10, 0.02, 0.45, -1)
    oxygen_station(-w + 0.065, 0.30, -3.36, "+x", jack=False)

    # Command radios right of the door: transmitters over receivers, in bare metal cases
    sh = 0.28
    for y in (0.045, 0.045 + sh):
        K.box("cmd_shelf", (0.325, y - 0.014, z5), (0.79, y, z5 + 0.30), "bare", bevel=0.002)
        for x in (0.335, 0.78):
            K.tube("cmd_strut", [(x, y - 0.012, z5 + 0.28), (x, y - 0.16, z5 + 0.01)], 0.008, "bare", seg=6)
    for i in range(3):
        unit(f"cmd_rx{i}", f"rx{i}", (0.40 + i * 0.152, 0.045 + 0.102, z5 + 0.29), "+z", 0.27, m="bare")
    for i in range(2):
        unit(f"cmd_tx{i}", f"tx{i}", (0.40 + i * 0.152, 0.045 + sh + 0.102, z5 + 0.29), "+z", 0.27, m="bare")
    K.box("ant_relay", (0.665, 0.045 + sh, z5 + 0.08), (0.765, 0.045 + sh + 0.13, z5 + 0.25), "crinkle", bevel=0.005)
    for i in range(5):
        x = 0.37 + i * 0.085
        K.tube("cmd_cable", K.bend([(x, 0.03, z5 + 0.03), (x, -0.12, z5 + 0.03), (0.76, -0.20 - i * 0.012, z5 + 0.03)], 0.05), 0.007, "rubber", seg=5)
    S.solid("cmd_radios", (0.33, fl, z5), (0.80, 0.6, z5 + 0.31))
    extinguisher("ext_radio", (0.47, -0.42, z5 + 0.075), (0, 0, 1))
    K.box("modulator", (0.60, fl, z5 + 0.02), (0.86, fl + 0.19, z5 + 0.26), "crinkle", bevel=0.006)

    # Station 6. Left side (as you face aft, the right): tuner, transmitter, spare tuning unit
    x = -(H.wall_min(z6 - 0.24, z6 - 0.01, -0.30, 0.30, -1) - 0.29)
    unit("bc375", "bc375", (x, 0.005, z6 - 0.24), "-z", 0.23, h=0.60)
    unit("spare_tu", "tuning", (x, -0.47, z6 - 0.22), "-z", 0.21, w=0.43)
    for y in (-0.30, -0.585):
        K.box("tx_shelf", (x - 0.28, y - 0.012, z6 - 0.25), (x + 0.28, y, z6), "bare", bevel=0.002)
    K.box("ant_tuner", (-0.66, 0.335, z6 - 0.20), (-0.36, 0.475, z6), "crinkle", bevel=0.006)
    for xx in (-0.58, -0.44):
        K.lathe("ant_tuner_knob", [(0, 0.030), (0.004, 0.030), (0.004, 0.018), (0.022, 0.016), (0.022, 0.0)], (xx, 0.405, z6 - 0.20), (0, 0, -1), "black", seg=16)
    S.solid("bc375", (x - 0.28, fl, z6 - 0.25), (x + 0.273, 0.48, z6))
    # Right side: the stack of tuning units, with the emergency hand cranks clipped above
    x = 0.60
    for i in range(4):
        y = fl + 0.115 + i * 0.212
        unit(f"tu_{i}", "tuning", (x, y, z6 - 0.215), "-z", 0.20, w=0.43)
        K.box("tu_rack", (x - 0.225, y - 0.107, z6 - 0.21), (x + 0.225, y - 0.101, z6), "bare", bevel=0)
        for s in (-1, 1):
            K.tube("tu_handle", K.bend([(x + s * 0.17, y + 0.030, z6 - 0.216), (x + s * 0.17, y + 0.030, z6 - 0.245), (x + s * 0.17, y - 0.030, z6 - 0.245), (x + s * 0.17, y - 0.030, z6 - 0.216)], 0.012, 3), 0.0045, "bare", seg=6)
    S.solid("tuning_units", (x - 0.22, fl, z6 - 0.25), (x + 0.24, 0.17, z6))
    for k, y in enumerate((0.235, 0.300)):
        K.tube("hand_crank", K.bend([(0.40, y, z6 - 0.03), (0.72, y, z6 - 0.03), (0.72, y + 0.11 - k * 0.02, z6 - 0.03), (0.80 - k * 0.04, y + 0.11 - k * 0.02, z6 - 0.03)], 0.02), 0.011, "red" if k else "steel", seg=8)
        for xx in (0.46, 0.64):
            K.box("crank_clip", (xx - 0.010, y - 0.015, z6 - 0.036), (xx + 0.010, y + 0.015, z6 + 0.001), "bare", bevel=0.002)
    first_aid((0.475, 0.44, z6 - 0.075), "-z", w=0.18)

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
    # inside the ring as the gun elevates. See hatch_mount in b17_model.gd.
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


def waist():
    ball_hanger()
    z6 = -0.803
    # Aft face of station 6: transmitter dynamotor on its shelf, and the wall fuse box
    K.box("dyn_shelf", (0.40, -0.52, z6), (0.80, -0.505, z6 + 0.24), "bare", bevel=0.002)
    K.lathe("dynamotor", [(-0.15, 0.0), (-0.15, 0.060), (-0.13, 0.075), (0.13, 0.075), (0.15, 0.060), (0.15, 0.0)], (0.60, -0.42, z6 + 0.12), "x", "black", seg=20)
    K.box("dyn_base", (0.46, -0.505, z6 + 0.05), (0.74, -0.475, z6 + 0.19), "crinkle", bevel=0.003)
    unit("waist_fuses", "fusebox", (-0.62, 0.05, z6 + 0.06), "+z", 0.055, m="bare", h=0.28, fix=True)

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
        oxygen_station(s * (w - 0.065), 0.14, 3.46 if s > 0 else 3.46, f)

    # spare oxygen bottles low on the left wall, extinguisher-free: the G carried none back here
    r, L = 0.128, 0.56
    spots = [(H.nestle(0.92, L, y, r, -1, 0.012), y) for y in (-0.72, -0.44)]
    for i, (x, y) in enumerate(spots):
        bottle(f"o2_waist_{i}", (-x, y, 0.92), "z", r, L, face=(1, 0.35, 0))
    S.solid("o2_waist", (-1.05, -1.06, 0.64), (-(min(x for x, _ in spots) - r - 0.01), -0.30, 1.20))
    # yellow bag of the emergency transmitter, near the ball turret
    w = H.wall_min(0.62, 0.98, H.floor_at(0.8), -0.60, 1)
    K.box("gibson_girl", (w - 0.27, H.floor_at(0.8) + 0.005, 0.62), (w - 0.03, H.floor_at(0.8) + 0.33, 0.98), "cushion_yellow", bevel=0.055, grain="y", soft=True)
    for z in (0.72, 0.88):
        K.box("gibson_strap", (w - 0.273, H.floor_at(0.8) + 0.002, z - 0.013), (w - 0.029, H.floor_at(0.8) + 0.332, z + 0.013), "webbing", bevel=0)
    S.solid("gibson_girl", (w - 0.27, -1.06, 0.62), (w, H.floor_at(0.8) + 0.33, 0.98))

    # the conduit on the right ends in a box ahead of the door
    x, y = H.wall(4.36, -0.245, 1), -0.245
    unit("door_box", "jackbox", (x - 0.095, y, 4.38), "-x", 0.045, w=0.11, fix=True)
    # the entry door's lock and red emergency handle; build_interior.py makes the rest of it
    xh = H.wall(4.75, -0.16, 1)
    K.box("door_lock", (xh - 0.035, -0.20, 4.70), (xh - 0.004, -0.12, 4.80), "black", bevel=0.004)
    lever("door_handle", (xh - 0.03, -0.16, 4.75), (xh - 0.045, -0.16, 4.90), 0.012, knob="red", r=0.007)
    # flare pistol case and thermos on the left, small things a crew leaves about
    w = H.wall_min(4.30, 4.56, -0.30, -0.10, -1)
    K.box("flare_box", (-w + 0.02, -0.30, 4.30), (-w + 0.14, -0.12, 4.56), "canvas_od", bevel=0.014)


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
        K.box("knee_pad", (s * 0.17 - 0.075, fl, 10.02), (s * 0.17 + 0.075, fl + 0.055, 10.34), "cushion", bevel=0.018, soft=True)
        w = H.wall_min(9.55, 9.75, 0.29, 0.41, s)      # above the chute
        unit("tail_reg", "oxygen" if s < 0 else "jackbox", (s * (w - 0.055), 0.35, 9.62), f, 0.045, w=0.11, fix=True)
    # bicycle-type saddle, and the armour he sat behind
    K.lathe("saddle_post", [(0, 0.05), (0.012, 0.05), (0.02, 0.020), (0.23, 0.020)], (0, fl, 9.90), "y", "steel", seg=14)
    K.prism("saddle", [(-0.04, 10.04), (0.04, 10.04), (0.065, 9.92), (0.135, 9.80), (0.115, 9.74), (-0.115, 9.74), (-0.135, 9.80), (-0.065, 9.92)], "y", fl + 0.225, fl + 0.285, "cushion", bevel=0.012)
    S.solid("saddle", (-0.13, fl, 9.74), (0.13, fl + 0.285, 10.04))
