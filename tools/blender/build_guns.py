# Builds models/guns/guns.gltf: the .50-calibre AN/M2 at its real size, and the parts of its
# ammunition feed chute. The aircraft model's own guns are about two thirds of full size.
#
# Proportions are measured from Figure 1 of the General Motors training manual "Browning
# Machine Gun, Caliber .50, M2, Aircraft Basic" (a US government publication, hosted by the
# San Francisco Maritime National Park Association), scaled to 57 in (1.448 m) overall.
# The chute's 5 7/8 in width is from the manual drawing shown by the Hangar Thirteen Foundation.
#
# Output nodes, in Godot's axes (-Z out of the muzzle, +Y up):
#   AN_M2          the basic gun, for turrets. Origin: barrel axis at the receiver's front face
#   AN_M2_flex     hand-held version: spade grips, ring and post sight, recoil cradle
#   AN_M2_far      a plain stand-in for either, seen from outside the aircraft
#   Yoke           fork the flex cradle hangs in; turns with the gun but doesn't tilt
#   Chute_link     one 25 mm link with a round in it. X across (bullet at +X), Z along the
#                  chute, open side +Y. Chute_link_far is the same in few triangles
#   Chute_end_red, Chute_end_green   end fittings: red for left-hand feed, green for right
#   Ball_shell     the Sperry ball turret, 46 in across like the model's own, looking along
#                  -Z. Origin at its centre; pitches and turns with the guns
#   Ball_yoke      the arms it hangs from, which only turn
#
# blender -b -P tools/blender/build_guns.py -- models/guns/guns.gltf
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bmesh
import bpy
from mathutils import Vector

from kit import Kit

OUT = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)
K = Kit(axes="game")

REAR = 0.594          # receiver length behind the front face (z = 0)
TOP, BOTTOM_F, BOTTOM_R = 0.069, -0.055, -0.072
HALF = 0.036
JACKET_L, JACKET_R, COLLAR_L = 0.711, 0.024, 0.047
MUZZLE = COLLAR_L + JACKET_L + 0.014
PIVOT_Z = 0.10        # balance point where the cradle hangs


def jacket(P):
    """Perforated barrel jacket. Its texture is the jacket unrolled, holes cut by alpha."""
    seg = 24
    bm = bmesh.new()
    uv = bm.loops.layers.uv.verify()
    rows = []
    for t in (0.0, 1.0):
        z = -COLLAR_L - JACKET_L * t
        rows.append([bm.verts.new(K.B(JACKET_R * math.sin(2 * math.pi * i / seg), JACKET_R * math.cos(2 * math.pi * i / seg), z)) for i in range(seg)])
    for i in range(seg):
        j = (i + 1) % seg
        f = bm.faces.new((rows[0][i], rows[0][j], rows[1][j], rows[1][i]))
        for l, (u, v) in zip(f.loops, ((0, i), (0, i + 1), (1, i + 1), (1, i))):
            l[uv].uv = (u, 1 - v / seg)
    K.add("jacket", bm, "jacket", keep=P, uv=False, smooth_angle=60)
    # the inside of the tube, seen through the holes, and its plain front bearing ring
    K.lathe("bearing", [(0, 0.0245), (0.030, 0.0245), (0.032, 0.0235), (0.032, 0.014)], (0, 0, -COLLAR_L - JACKET_L), "z", "gun", seg=24, keep=P)


def gun(P):
    K.lathe("muzzle", [(0.004, 0.0066), (0, 0.0078), (0, 0.0118), (0.002, 0.0125), (0.02, 0.0125), (0.03, 0.0138), (0.05, 0.0138)], (0, 0, -MUZZLE), "z", "gun", seg=16, keep=P, caps=False)
    K.lathe("bore", [(0.004, 0.0066), (0.06, 0.0066), (0.06, 0.0)], (0, 0, -MUZZLE), "z", "dark", seg=12, keep=P, caps=False)
    K.lathe("barrel", [(0.05, 0.0138), (MUZZLE - 0.01, 0.0150)], (0, 0, -MUZZLE), "z", "dark", seg=14, keep=P)      # in shadow inside the jacket
    jacket(P)
    K.lathe("collar", [(-COLLAR_L, 0.026), (-COLLAR_L, 0.033), (-0.036, 0.0405), (0, 0.0405)], (0, 0, 0), "z", "gun", seg=24, keep=P)
    for a in range(0, 360, 60):          # spanner notches round the collar
        r = math.radians(a)
        K.box("notch", (0.0385 * math.sin(r) - 0.004, 0.0385 * math.cos(r) - 0.004, -0.030), (0.0385 * math.sin(r) + 0.004, 0.0385 * math.cos(r) + 0.004, -0.012), "gun", bevel=0, keep=P)
    # receiver: side plates over a deeper rear end
    side = [(BOTTOM_F, 0.0), (BOTTOM_F, 0.30), (BOTTOM_R, 0.36), (BOTTOM_R, REAR), (0.052, REAR), (0.052, 0.0)]
    K.prism("receiver", side, "x", -HALF, HALF, "gun", bevel=0.0015, keep=P, grain="z")
    # top plate and feed cover
    K.box("top_plate", (-HALF, 0.050, 0.383), (HALF, 0.064, REAR - 0.002), "gun", bevel=0.002, keep=P)
    K.box("top_bracket", (-0.018, 0.063, 0.42), (0.018, 0.069, 0.56), "gun", bevel=0.0015, keep=P)
    for z in (0.44, 0.49, 0.54):
        K.cyl("bracket_screw", (0, 0.0695, z), 0.0055, 0.003, "y", "gun", seg=8, keep=P)
    cover = [(-0.034, 0.052), (0.034, 0.052), (0.034, 0.062), (0.026, TOP + 0.004), (-0.026, TOP + 0.004), (-0.034, 0.062)]
    K.prism("cover", cover, "z", 0.058, 0.383, "gun", bevel=0.001, keep=P)
    K.box("cover_rib", (-0.006, TOP + 0.002, 0.10), (0.006, TOP + 0.009, 0.36), "gun", bevel=0.001, keep=P)
    K.lathe("cover_latch", [(-0.045, 0.004), (-0.045, 0.008), (0.045, 0.008), (0.045, 0.004)], (0, TOP + 0.001, 0.372), "x", "gun", seg=10, keep=P)
    K.lathe("cover_hinge", [(-0.040, 0.0), (-0.040, 0.0075), (0.040, 0.0075), (0.040, 0.0)], (0, 0.060, 0.050), "x", "gun", seg=10, keep=P)
    # feedway: the wider block the belt passes through, open at both sides
    for s in (-1, 1):
        K.box("feed_top", (min(s * 0.034, s * 0.0515), 0.047, 0.066), (max(s * 0.034, s * 0.0515), 0.054, 0.222), "gun", bevel=0.001, keep=P)
        K.box("feed_floor", (min(s * 0.034, s * 0.0515), 0.006, 0.066), (max(s * 0.034, s * 0.0515), 0.012, 0.222), "gun", bevel=0.001, keep=P)
        K.box("feed_front", (min(s * 0.034, s * 0.0515), 0.006, 0.060), (max(s * 0.034, s * 0.0515), 0.054, 0.067), "gun", bevel=0.001, keep=P)
        K.box("feed_rear", (min(s * 0.034, s * 0.0515), 0.006, 0.221), (max(s * 0.034, s * 0.0515), 0.054, 0.228), "gun", bevel=0.001, keep=P)
        K.box("feed_mouth", (min(s * 0.0355, s * 0.0375), 0.012, 0.067), (max(s * 0.0355, s * 0.0375), 0.047, 0.221), "dark", bevel=0, keep=P)
        # rivets and bolts on the side plates
        for z, y in ((0.018, 0.034), (0.040, 0.034), (0.018, -0.040), (0.040, -0.040), (0.050, -0.004), (0.26, 0.038), (0.30, 0.038), (0.34, 0.038),
                     (0.40, 0.040), (0.45, 0.040), (0.50, 0.040), (0.55, 0.040), (0.40, -0.060), (0.48, -0.060), (0.56, -0.060)):
            K.lathe("rivet", [(0, 0.0046), (0.0018, 0.0032), (0.0024, 0.0)], (s * HALF, y, z), (s, 0, 0), "gun", seg=8, keep=P)
        # slot the bolt handle runs in
        K.box("slot", (min(s * (HALF - 0.001), s * (HALF + 0.0004)), 0.006, 0.25), (max(s * (HALF - 0.001), s * (HALF + 0.0004)), 0.019, 0.50), "dark", bevel=0, keep=P)
    # charging handle on the right
    K.box("slide", (HALF, -0.012, 0.18), (HALF + 0.010, 0.004, 0.44), "gun", bevel=0.002, keep=P)
    K.lathe("handle", [(0, 0.005), (0.030, 0.005), (0.032, 0.010), (0.055, 0.011), (0.060, 0.007), (0.060, 0.0)], (HALF + 0.004, 0.0, 0.255), "x", "gun", seg=12, keep=P)
    # mounting lugs under the front and rear
    K.prism("lug_front", [(BOTTOM_F + 0.002, -0.030), (BOTTOM_F - 0.022, -0.024), (BOTTOM_F - 0.022, 0.004), (BOTTOM_F + 0.002, 0.012)], "x", -0.014, 0.014, "gun", bevel=0.001, keep=P)
    K.cyl("lug_pin", (0, BOTTOM_F - 0.012, -0.010), 0.007, 0.034, "x", "bare", seg=12, keep=P)
    K.box("lug_rear", (-0.012, BOTTOM_R - 0.022, 0.545), (0.012, BOTTOM_R + 0.002, 0.580), "gun", bevel=0.002, keep=P)
    # back plate and its buffer tube
    K.box("back_plate", (-0.035, -0.074, REAR - 0.001), (0.035, 0.058, REAR + 0.010), "gun", bevel=0.003, keep=P)
    K.lathe("buffer", [(0, 0.0185), (0.066, 0.0185), (0.068, 0.0165), (0.071, 0.0165), (0.071, 0.010), (0.066, 0.0)], (0, -0.003, REAR + 0.010), "z", "gun", seg=18, keep=P)


def flex(P):
    """Hand-held fittings."""
    z = REAR + 0.010
    for y in (0.044, -0.058):            # frames that carry the grips
        K.box("grip_bar", (-0.066, y - 0.005, z), (0.066, y + 0.005, z + 0.016), "gun", bevel=0.002, keep=P)
        for s in (-1, 1):
            K.box("grip_arm", (s * 0.058 - 0.008, y - 0.005, z), (s * 0.058 + 0.008, y + 0.005, z + 0.088), "gun", bevel=0.002, keep=P)
    for s in (-1, 1):
        K.lathe("grip", [(-0.047, 0.010), (-0.044, 0.0145), (-0.020, 0.0165), (0.010, 0.0155), (0.036, 0.0145), (0.039, 0.010)], (s * 0.058, -0.004, z + 0.076), "y", "black", seg=14, keep=P)
    K.box("trigger", (-0.028, 0.050, z + 0.012), (0.028, 0.056, z + 0.050), "gun", bevel=0.002, keep=P, turn=("x", 12))
    # ring sight at the back of the cover, bead on a post near the muzzle
    ring = [(0.030 * math.cos(a), 0.150 + 0.030 * math.sin(a), 0.350) for a in (2 * math.pi * i / 24 for i in range(24))]
    K.tube("sight_ring", ring, 0.0017, "black", seg=6, keep=P, closed=True)
    inner = [(0.013 * math.cos(a), 0.150 + 0.013 * math.sin(a), 0.350) for a in (2 * math.pi * i / 16 for i in range(16))]
    K.tube("sight_inner", inner, 0.0011, "black", seg=5, keep=P, closed=True)
    for a in range(0, 360, 90):
        r = math.radians(a)
        K.tube("sight_spoke", [(0.013 * math.cos(r), 0.150 + 0.013 * math.sin(r), 0.350), (0.030 * math.cos(r), 0.150 + 0.030 * math.sin(r), 0.350)], 0.0009, "black", seg=4, keep=P)
    K.box("sight_leg", (-0.003, 0.070, 0.346), (0.003, 0.121, 0.354), "black", bevel=0.001, keep=P)
    K.box("sight_foot", (-0.014, 0.070, 0.334), (0.014, 0.077, 0.366), "black", bevel=0.001, keep=P)
    K.lathe("bead_clamp", [(-0.010, 0.0250), (-0.010, 0.0275), (0.010, 0.0275), (0.010, 0.0250)], (0, 0, -0.700), "z", "gun", seg=20, keep=P)
    K.lathe("bead_post", [(0.024, 0.0028), (0.146, 0.0016), (0.147, 0.0032), (0.150, 0.0040), (0.153, 0.0032), (0.154, 0.0)], (0, 0, -0.700), "y", "black", seg=8, keep=P)
    # recoil cradle: two rails under the receiver joined at the ends
    for s in (-1, 1):
        K.box("cradle_rail", (s * 0.046 - 0.006, -0.074, -0.020), (s * 0.046 + 0.006, -0.036, 0.330), "zinc", bevel=0.002, keep=P)
        K.cyl("cradle_buffer", (s * 0.046, -0.084, 0.165), 0.013, 0.26, "z", "steel", seg=12, keep=P, bevel=0.002)
        K.cyl("trunnion", (s * 0.060, -0.052, PIVOT_Z), 0.013, 0.030, "x", "steel", seg=14, keep=P, bevel=0.002)
    for z0 in (-0.020, 0.310):
        K.box("cradle_tie", (-0.050, -0.092, z0), (0.050, -0.074, z0 + 0.020), "zinc", bevel=0.002, keep=P)


def yoke(P):
    """Fork that carries the cradle's trunnions, on a pintle. Same origin as the gun."""
    for s in (-1, 1):
        K.prism("yoke_arm", [(-0.030, PIVOT_Z - 0.020), (-0.030, PIVOT_Z + 0.020), (-0.150, PIVOT_Z + 0.030), (-0.165, PIVOT_Z - 0.030)], "x",
                s * 0.074 - 0.005, s * 0.074 + 0.005, "zinc", bevel=0.0015, keep=P)
    K.box("yoke_base", (-0.079, -0.176, PIVOT_Z - 0.034), (0.079, -0.160, PIVOT_Z + 0.034), "zinc", bevel=0.003, keep=P)
    K.lathe("pintle", [(-0.176, 0.030), (-0.190, 0.030), (-0.192, 0.018), (-0.250, 0.018)], (0, 0, PIVOT_Z), "y", "steel", seg=18, keep=P)


def gun_far(P):
    K.lathe("far_barrel", [(-MUZZLE, 0.0125), (-MUZZLE + 0.02, 0.0125), (-MUZZLE + 0.02, 0.024), (-COLLAR_L, 0.024), (-COLLAR_L, 0.037), (0, 0.037)], (0, 0, 0), "z", "gun", seg=8, keep=P, caps=False)
    K.box("far_receiver", (-HALF, BOTTOM_F, 0), (HALF, TOP - 0.01, REAR), "gun", bevel=0, keep=P)


def round50(P, y):
    """A .50-calibre round lying along x with its bullet at +x: 138 mm overall."""
    x0 = -0.069
    K.lathe("case", [(0, 0.0), (0, 0.0102), (0.076, 0.0092), (0.0835, 0.0071), (0.099, 0.0071)], (x0, y, 0), "x", "brass", seg=8, keep=P, caps=False)
    K.lathe("bullet", [(0.099, 0.0065), (0.118, 0.0054), (0.1385, 0.0)], (x0, y, 0), "x", "copper", seg=8, keep=P, caps=False)
    # M2 link: two loops round this case, one round the next, joined by a flat strap
    for a, b in ((0.030, 0.040), (0.050, 0.060)):
        K.lathe("belt_link", [(a, 0.0112), (b, 0.0110)], (x0, y, 0), "x", "gun", seg=8, keep=P, caps=False)
    K.box("belt_strap", (x0 + 0.032, y + 0.0085, 0.0), (x0 + 0.058, y + 0.0112, 0.0255), "gun", bevel=0, keep=P)


def chute_link(P, far=False):
    # Over 400 of these are drawn, so it is folded from single sheets
    W, H, L = 0.149, 0.040, 0.0285          # pitch is 25 mm, so each link laps the next
    ends = [(Vector((0, 0, z)), Vector((1, 0, 0)), Vector((0, 1, 0))) for z in (-L / 2, L / 2)]
    for s in (-1, 1):
        K.sweep("side", [(s * (W / 2 - 0.030), H / 2), (s * W / 2, H / 2), (s * W / 2, -H / 2), (s * (W / 2 - 0.030), -H / 2)], ends, "steel", keep=P, caps=False)
    K.sweep("bar", [(-W / 2, -H / 2 - 0.0015), (W / 2, -H / 2 - 0.0015)], [(p * 0.42, a, b) for p, a, b in ends], "steel", keep=P, caps=False)
    if far:
        K.lathe("case", [(0, 0.0102), (0.090, 0.0085)], (-0.069, 0, 0), "x", "brass", seg=4, start=math.pi / 4, keep=P, caps=False)
        K.lathe("bullet", [(0.090, 0.0065), (0.1385, 0.0)], (-0.069, 0, 0), "x", "copper", seg=4, start=math.pi / 4, keep=P, caps=False)
    else:
        round50(P, 0.0)


def chute_end(P, colour):
    W, H = 0.156, 0.047
    t = 0.0016
    for z0, z1, m in ((-0.030, 0.012, "steel"), (0.012, 0.024, colour), (0.024, 0.030, "steel")):
        for s in (-1, 1):
            K.box("cs", (s * W / 2 - t, -H / 2, z0), (s * W / 2 + t, H / 2, z1), m, bevel=0, keep=P)
            K.box("ct", (-W / 2, s * H / 2 - t, z0), (W / 2, s * H / 2 + t, z1), m, bevel=0, keep=P)
    for s in (-1, 1):
        K.box("latch", (s * W / 2, -0.008, -0.022), (s * (W / 2 + 0.009), 0.008, 0.020), "steel", bevel=0.001, keep=P)


BALL_R = 0.585
WINDOW_R = 0.215        # the gunner looks out between the guns through this


def on_ball(yaw, pitch, r=BALL_R):
    """Point on the ball, and the outward direction there. Angles in degrees from -Z."""
    a, b = math.radians(yaw), math.radians(pitch)
    d = (math.sin(a) * math.cos(b), math.sin(b), -math.cos(a) * math.cos(b))
    return tuple(c * r for c in d), d


def ball(P):
    t0 = math.asin(WINDOW_R / BALL_R)
    n = 26
    arc = [(-BALL_R * math.cos(t0 + (math.pi - t0) * i / n), BALL_R * math.sin(t0 + (math.pi - t0) * i / n)) for i in range(n + 1)]
    arc[-1] = (BALL_R, 0.0)
    K.lathe("ball", arc, (0, 0, 0), "z", "hull", seg=48, keep=P, caps=False)
    z0 = -BALL_R * math.cos(t0)
    # the window: a heavy ring frame with its bolts, and flat glass set just inside
    K.lathe("win_ring", [(z0 + 0.012, WINDOW_R - 0.022), (z0 - 0.014, WINDOW_R - 0.020), (z0 - 0.018, WINDOW_R - 0.012),
                         (z0 - 0.014, WINDOW_R + 0.014), (z0 + 0.016, WINDOW_R + 0.024)], (0, 0, 0), "z", "hull", seg=48, keep=P, caps=False)
    K.lathe("win_inner", [(z0 + 0.012, WINDOW_R - 0.022), (z0 + 0.030, WINDOW_R - 0.018), (z0 + 0.030, WINDOW_R + 0.01)], (0, 0, 0), "z", "black", seg=48, keep=P, caps=False)
    K.lathe("win_glass", [(z0, 0.0), (z0, WINDOW_R - 0.020)], (0, 0, 0), "z", "glass", seg=48, keep=P, caps=False)
    for i in range(16):
        a = 2 * math.pi * (i + 0.5) / 16
        K.lathe("win_bolt", [(0, 0.0055), (0.004, 0.005), (0.005, 0.0)], (WINDOW_R * math.cos(a), WINDOW_R * math.sin(a), z0 - 0.0165), (0, 0, -1), "steel", seg=6, keep=P)
    # riveted seams: two hoops round the ball and four ribs from the window to the back
    for deg in (62, 108, 146):
        t = math.radians(deg)
        K.lathe("hoop", [(-(BALL_R + 0.0004) * math.cos(t - 0.03), (BALL_R + 0.0004) * math.sin(t - 0.03)), (-(BALL_R + 0.0035) * math.cos(t - 0.027), (BALL_R + 0.0035) * math.sin(t - 0.027)),
                         (-(BALL_R + 0.0035) * math.cos(t + 0.027), (BALL_R + 0.0035) * math.sin(t + 0.027)), (-(BALL_R + 0.0004) * math.cos(t + 0.03), (BALL_R + 0.0004) * math.sin(t + 0.03))],
                (0, 0, 0), "z", "hull", seg=48, keep=P, caps=False)
        for side in (-0.019, 0.019):
            m = int(2 * math.pi * BALL_R * math.sin(t) / 0.055)
            for i in range(m):
                a = 2 * math.pi * i / m
                d = Vector((math.sin(t + side) * math.cos(a), math.sin(t + side) * math.sin(a), -math.cos(t + side)))
                K.lathe("rivet", [(0, 0.0038), (0.002, 0.0)], tuple(d * (BALL_R + 0.0034)), tuple(d), "hull", seg=5, keep=P, caps=False)
    # gun ports: a raised collar round each slot, dark inside
    for s in (-1, 1):
        x = s * 0.300
        zf = -math.sqrt(BALL_R ** 2 - 0.300 ** 2)
        K.lathe("port", [(0.16, 0.074), (0.0, 0.070), (-0.035, 0.058), (-0.035, 0.036), (0.05, 0.036)], (x, 0, zf), "z", "hull", seg=24, keep=P, caps=False)
        K.lathe("port_dark", [(-0.028, 0.0365), (-0.028, 0.0)], (x, 0, zf), "z", "dark", seg=20, keep=P, caps=False)
        # small observation panes above and below each gun
        for pitch in (34, -34):
            c, d = on_ball(s * 40, pitch, BALL_R - 0.004)
            K.lathe("pane_ring", [(0.0, 0.082), (0.010, 0.078), (0.012, 0.064), (0.004, 0.060)], c, d, "hull", seg=24, keep=P, caps=False)
            K.lathe("pane", [(0.0055, 0.0), (0.0055, 0.0615)], c, d, "pane", seg=24, keep=P, caps=False)
        # trunnion where the yoke takes the weight
        K.lathe("trunnion", [(-0.05, 0.13), (0.014, 0.12), (0.016, 0.055), (0.040, 0.050), (0.040, 0.0)], (s * (BALL_R - 0.012), 0, 0), (s, 0, 0), "hull", seg=28, keep=P)
    # the gunner's hatch on his back, with hinges and handle
    corners = [(-27, -30), (27, -30), (27, 34), (-27, 34)]
    hatch = [on_ball(180 + a + (c - a) * i / 10, b + (d - b) * i / 10, BALL_R + 0.0025)[0]
             for (a, b), (c, d) in zip(corners, corners[1:] + corners[:1]) for i in range(10)]
    K.tube("hatch_seam", hatch, 0.0045, "dark", seg=5, keep=P, closed=True)
    for a in (-20, 20):
        c, d = on_ball(180 + a * 0.8, -30, BALL_R + 0.006)
        K.lathe("hinge", [(-0.035, 0.0), (-0.035, 0.009), (0.035, 0.009), (0.035, 0.0)], c, (1, 0, 0), "steel", seg=8, keep=P)
    c, d = on_ball(180, 24, BALL_R + 0.012)
    K.lathe("handle", [(-0.045, 0.0), (-0.045, 0.007), (0.045, 0.007), (0.045, 0.0)], c, (1, 0, 0), "steel", seg=8, keep=P)


def ball_yoke(P):
    R1, R2 = BALL_R + 0.020, BALL_R + 0.042
    for s in (-1, 1):
        pts = [(s * r * math.cos(math.radians(a)), r * math.sin(math.radians(a))) for r, seq in ((R1, range(-14, 73, 6)), (R2, range(70, -15, -6))) for a in seq]
        K.prism("arm", pts, "z", -0.095, 0.095, "hull", keep=P)
        K.lathe("arm_hub", [(0, 0.105), (0.018, 0.095), (0.020, 0.0)], (s * (R2 - 0.006), 0, 0), (s, 0, 0), "hull", seg=24, keep=P)


for name, make in (("AN_M2", [gun]), ("AN_M2_flex", [gun, flex]), ("AN_M2_far", [gun_far]), ("Yoke", [yoke]), ("Chute_link", [chute_link]),
                   ("Chute_link_far", [lambda P: chute_link(P, True)]),
                   ("Chute_end_red", [lambda P: chute_end(P, "red")]), ("Chute_end_green", [lambda P: chute_end(P, "green")]), ("Ball_shell", [ball]), ("Ball_yoke", [ball_yoke])):
    parts = []
    for fn in make:
        fn(parts)
    ob = K.join(name, parts)
    n = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    c = [K.G(v.co) for v in ob.data.vertices]
    size = [round(max(p[i] for p in c) - min(p[i] for p in c), 3) for i in range(3)]
    print(f"GUNS {name}: {n} triangles, {size[0]} x {size[1]} x {size[2]} m")
K.export(OUT)
print("WROTE", OUT)
