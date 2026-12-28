# Builds models/interior/interior.gltf: everything inside the B-17's cabin that isn't the
# aircraft model's own shell.
#
# This file makes the structure (frames, stringers, floors, door and window surrounds) and
# checks the result. The equipment is in props.py. It is all modelled here from simple
# shapes, so it is this project's own work (see CREDITS.md). Everything is fitted to the
# hull by casting rays against b17_parts.gltf, and kept clear of the walking route that
# scripts/main.gd defines (SEGS, LINTELS, LANE, STATIONS).
#
# Output nodes:
#   Interior_<zone>_<material>   static props and structure, merged per compartment and
#                            material, so the game can skip the compartments you are not near
#   Bomb_0 .. Bomb_7         the bomb load, in drop order (the game hides them as bombs go)
#   Col_L/R, Wheel_L/R       control columns and wheels, origins on their pivots
#   Throttle                 the four throttle levers, origin on their pivot
#   Solid_<name>             empties whose unit cube, as transformed, is a collision box
#   Chute_<id>_p0, _d, _x, _v0..   where an ammunition chute leaves its box: position, a point
#                            the way it heads, a point the way the bullets point, and points
#                            it passes on its way to the gun
#   Gun_<id>_at, _to         a gun nobody mans: a point on its barrel axis, and one further on
#
# blender -b -P tools/blender/build_interior.py -- models/b17/b17_parts.gltf models/interior/interior.gltf
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import cabin
import props
from hull import Hull
from kit import CAP, FLANGE, FRAME_FLANGE, ROOT, WEB, Kit

args = sys.argv[sys.argv.index("--") + 1:]
H = Hull(args[0], os.path.join(ROOT, "scripts", "main.gd"))
OUT = args[1]
K = Kit("hull")
report = {}


def frange(a, b, step):
    n = int(round((b - a) / step))
    return [round(a + (b - a) * i / n, 4) for i in range(n + 1)]


class Site:
    """Collision boxes, chute paths and gun positions, exported as empties."""

    def __init__(self):
        self.boxes = []

    def _empty(self, name, p, size=None):
        e = bpy.data.objects.new(name, None)
        e.location = K.B(p)
        if size is not None:
            b = K.B(size)
            e.scale = Vector((abs(b.x), abs(b.y), abs(b.z)))
        K.coll.objects.link(e)

    def solid(self, name, lo, hi):
        lo, hi = Vector([min(a, b) for a, b in zip(lo, hi)]), Vector([max(a, b) for a, b in zip(lo, hi)])
        lo.y = min(lo.y, H.floor_at((lo.z + hi.z) / 2) - 0.02)      # the crew's body is only 0.8 m tall: no walking under
        self._empty(f"Solid_{name}_{len(self.boxes)}", (lo + hi) / 2, hi - lo)
        self.boxes.append((name, lo, hi))

    def chute(self, cid, start, out, bullet, via=()):
        p = Vector(start)
        self._empty(f"Chute_{cid}_p0", p)
        self._empty(f"Chute_{cid}_d", p + Vector(out).normalized() * 0.1)
        if Vector(bullet).length > 0:           # otherwise either way round will do
            self._empty(f"Chute_{cid}_x", p + Vector(bullet).normalized() * 0.1)
        for i, v in enumerate(via):
            self._empty(f"Chute_{cid}_v{i}", v)

    def gun_at(self, gid, at, to, up=None):
        """at: the gun's origin; to: a point ahead of it; up: a point above its mount."""
        self._empty(f"Gun_{gid}_at", at)
        self._empty(f"Gun_{gid}_to", to)
        if up is not None:
            self._empty(f"Gun_{gid}_up", up)


S = Site()
props.K, props.H, props.S = K, H, S

# --- structure ------------------------------------------------------------------------------
# From the flight deck's rear bulkhead aft the G was bare metal, so its frames (every 0.5 m
# here) and stringers (every 10 degrees) all show. The nose has its own in the model.
RUNS = [(-5.76, -4.30), (-4.215, -0.86), (-0.78, 7.59), (7.63, 10.70)]
FRAME_Z = [z for z in frange(-5.5, 10.5, 0.5)]


def lowest(z):
    """Structure below this is out of sight under a floor."""
    if z < -4.26:
        return -1.30
    if z < -0.82:
        return cabin.RADIO_FLOOR
    if z < 7.6:
        return H.floor_at(z) - 0.16
    return H.floor_at(z)


def inward(deg):
    a = math.radians(deg)
    return Vector((-math.sin(a), -math.cos(a), 0.0))


def bare(z, deg):
    s = H.skin(z, deg)
    if s is None or s[0].y < lowest(z):
        return None
    if 2.145 < z < 3.21 and -0.085 < s[0].y < 0.635:      # the waist windows' frames take over here
        return None
    return s[0]


def spans(test, values):
    """Runs of consecutive values where test(v) gives a point, with their ends refined."""
    out, cur, last = [], [], None
    for v in values:
        p = test(v)
        if p is not None and not cur and last is not None:
            a, b = last, v                      # find where it starts
            for _ in range(6):
                m = (a + b) / 2
                a, b = (a, m) if test(m) is not None else (m, b)
            cur.append((b, test(b)))
        if p is not None:
            cur.append((v, p))
        elif cur:
            a, b = cur[-1][0], v                # and where it ends
            for _ in range(6):
                m = (a + b) / 2
                a, b = (m, b) if test(m) is not None else (a, m)
            if a > cur[-1][0] + 1e-6:
                cur.append((a, test(a)))
            out.append(cur)
            cur = []
        last = v
    if cur:
        out.append(cur)
    return [r for r in out if len(r) > 1]


def follow_skin(run, deg, off=0.002, depth=3):
    """Adds points to a run along the cabin wherever the skin strays from the line between two."""
    out = [run[0]]
    for (z0, p0), (z1, p1) in zip(run, run[1:]):
        def halve(a, pa, b, pb, n):
            m = (a + b) / 2
            p = bare(m, deg)
            if n and p is not None and (p - (pa + pb) / 2).length > off:
                halve(a, pa, m, p, n - 1)
                out.append((m, p))
                halve(m, p, b, pb, n - 1)
        halve(z0, p0, z1, p1, depth)
        out.append((z1, p1))
    return out


def stringers():
    n = 0
    hat = [(-0.0150, 0.0010), (-0.0080, 0.0140), (0.0080, 0.0140), (0.0150, 0.0010)]
    for deg in range(-170, 181, 10):
        for z0, z1 in RUNS:
            tail = z0 > 7.6                      # its roof climbs into the fin: shorter steps, and
            for run in spans(lambda z: bare(z, deg), frange(z0, z1, 0.10 if tail else 0.25)):
                run = follow_skin(run, deg)
                # square to the skin, which is not always square to the hull's axis
                off = [Vector((s.x, s.y, 0)).normalized() for s in (H.skin(z, deg)[1] for z, _ in run)]
                off = [sum(off[max(i - 1, 0):i + 2], Vector()).normalized() for i in range(len(off))]
                fr = [(p - q * 0.002, Vector((0, 0, 1)).cross(q), q) for (_, p), q in zip(run, off)]
                k = 0.8 if tail else 1.0          # and a lighter section, to fit the crease below the fin
                K.sweep("stringer", [(a * k, b * k) for a, b in hat], fr, "strut", bands=[FLANGE, CAP, FLANGE], u0=run[0][0], caps=False)
                n += 1
    return n


def frames():
    n = 0
    depth = 0.052
    channel = [(0.0, -0.002), (0.0, depth), (0.022, depth), (0.022, depth - 0.010)]
    for z in FRAME_Z:
        if any(abs(z - e) < 0.12 for r in RUNS for e in r):
            continue                              # a bulkhead is there already
        tail = z > 7.6                            # as with the stringers, sit square to the skin here
        for run in spans(lambda d: bare(z, d), [d * 2.5 for d in range(-70, 73)] if tail else list(range(-175, 181, 5))):
            fr = [(p, Vector((0, 0, 1)), inward(d)) for d, p in run]
            if tail:
                off = [Vector((s.x, s.y, 0)).normalized() for s in (H.skin(z, d)[1] for d, _ in run)]
                off = [sum(off[max(i - 2, 0):i + 3], Vector()).normalized() for i in range(len(off))]
                fr = [(p, Vector((0, 0, 1)), q) for (_, p), q in zip(run, off)]
            K.sweep("frame", channel, fr, "strut", bands=[WEB, FRAME_FLANGE, (0.70, 0.75)], caps=False)
            n += 1
    return n


def loop_frames(pts, normals=None):
    """Frames for a closed outline: points with mitred outward directions."""
    out = []
    n = len(pts)
    for i in range(n + 1):
        a, p, b = pts[(i - 1) % n], pts[i % n], pts[(i + 1) % n]
        t0, t1 = (p - a).normalized(), (b - p).normalized()
        yield p, t0, t1, i % n


def door_trims():
    for name, d in cabin.DOORS.items():
        pts = [Vector((x, y, 0)) for x, y in cabin.outline(d)]
        z0, z1 = min(d["z"]) - 0.006, max(d["z"]) + 0.006
        fr = []
        for p, t0, t1, _ in loop_frames(pts):
            o0, o1 = Vector((t0.y, -t0.x, 0)), Vector((t1.y, -t1.x, 0))
            o = (o0 + o1).normalized()
            fr.append((Vector((p.x, p.y, z0)), Vector((0, 0, 1)), o / max(0.5, o.dot(o0))))
        w = z1 - z0
        m = "bronze_green" if name == "bay_fwd" else "strut"
        K.sweep("door_" + name, [(0, 0.030), (0, -0.007), (w, -0.007), (w, 0.030)], fr, m, bands=[FRAME_FLANGE, CAP, FRAME_FLANGE], caps=False)
        for z, f in ((z0, -1), (z1, 1)):        # screws round the lip
            for x, y in cabin.outline(d, 3, 0.018)[::1]:
                K.lathe("door_rivet", [(0, 0.0042), (0.0014, 0.0030), (0.0020, 0.0)], (x, y, z), (0, 0, f), m, seg=6)


def window(s, zc, yc, z_lim, y_lim, name, depth):
    """Finds a window's opening in the shell, from a point (zc, yc) inside it, and lines it
    with a pressed frame that reaches `depth` out toward the skin. s: side. Returns its edges."""
    def open_at(z, y):
        return H.ray((0.0, y, z), (s, 0, 0), 1.3, shell=True) is None

    def edge(f, a, b):
        for _ in range(12):
            m = (a + b) / 2
            a, b = (m, b) if f(m) else (a, m)
        return (a + b) / 2
    if not open_at(zc, yc):
        raise SystemExit(f"no opening where the {name} was expected")
    z0, z1 = (edge(lambda z: open_at(z, yc), zc, q) for q in z_lim)
    y0, y1 = (edge(lambda y: open_at(zc, y), yc, q) for q in y_lim)
    r, pts = 0.05, []
    for cz, cy, a0 in ((z1 - r, y1 - r, 0), (z0 + r, y1 - r, 90), (z0 + r, y0 + r, 180), (z1 - r, y0 + r, 270)):
        for i in range(5):
            a = math.radians(a0 + 22.5 * i)
            pts.append((cz + r * math.cos(a), cy + r * math.sin(a)))
    dense = []
    for (za, ya), (zb, yb) in zip(pts, pts[1:] + pts[:1]):
        m = max(1, int(math.hypot(zb - za, yb - ya) / 0.08))
        dense += [(za + (zb - za) * i / m, ya + (yb - ya) * i / m) for i in range(m)]
    mid_z, mid_y = (z0 + z1) / 2, (y0 + y1) / 2

    def on_skin(z, y):
        """The shell just outside the opening, carried back to its edge."""
        dz, dy = z - mid_z, y - mid_y
        q = math.hypot(dz, dy)
        for off in (0.02, 0.04, 0.07, 0.10, 0.14):
            h = H.ray((0.0, y + dy / q * off, z + dz / q * off), (s, 0, 0), 1.4, shell=True)
            if h:
                return Vector((h[0].x, y, z)), h[3]
        raise SystemExit(f"no skin beside the {name} at z={z:.2f}, y={y:.2f}")
    P = [on_skin(z, y) for z, y in dense]
    fr = []
    for p, t0, t1, i in loop_frames([q[0] for q in P]):
        t = (t0 + t1).normalized()
        n = P[i][1]
        n = (n - t * n.dot(t)).normalized()
        o = t.cross(n).normalized()
        if o.dot(p - Vector((p.x, mid_y, mid_z))) < 0:
            o = -o
        fr.append((p, o, n))
    K.sweep(name, [(-0.012, -depth), (-0.012, 0.012), (0.045, 0.012), (0.045, -0.002)], fr, "strut",
            bands=[CAP, FRAME_FLANGE, (0.70, 0.75)], caps=False)
    for p, o, n in fr[:-1]:
        K.lathe("window_rivet", [(0, 0.0045), (0.0016, 0.0032), (0.0022, 0.0)], tuple(p + o * 0.027 + n * 0.012), tuple(n), "strut", seg=6)
    return [round(v, 3) for v in (z0, z1, y0, y1)]


def floor_strip(name, zs, half, y, thick, m):
    """A floor along z: half(z) gives each edge's |x| as (left, right), y(z) its top."""
    bm = bmesh.new()
    rows = []
    for z in zs:
        l, r = half(z)
        t = y(z)
        rows.append([bm.verts.new(K.B(x, yy, z)) for x, yy in ((-l, t), (r, t), (r, t - thick), (-l, t - thick))])
    for a, b in zip(rows, rows[1:]):
        for i in range(4):
            bm.faces.new((a[i], a[(i + 1) % 4], b[(i + 1) % 4], b[i]))
    bm.faces.new(list(reversed(rows[0])))
    bm.faces.new(rows[-1])
    K.add(name, bm, m, grain="z", smooth_angle=20)


def floors():
    def edges(limit, dy=0.0, gap=0.015):
        def half(z):
            y = H.floor_at(z) + dy
            return tuple(min(limit(z), min(H.wall(z, y - 0.03, s), H.wall(z, y, s)) - gap) for s in (-1, 1))
        return half
    # Radio room: plywood under pyramid-tread rubber matting, wall to wall
    zs = frange(-4.222, -0.848, 0.21)
    floor_strip("radio_floor", zs, edges(lambda z: 2.0), lambda z: cabin.RADIO_FLOOR - 0.006, 0.02, "ply_floor")
    floor_strip("radio_mat", zs, edges(lambda z: 2.0, gap=0.020), lambda z: cabin.RADIO_FLOOR, 0.006, "mat")
    # Flight deck: a mat round the turret, up to the steps
    floor_strip("deck_mat", frange(-6.60, -5.83, 0.2), lambda z: (0.60, 0.60), lambda z: -0.31 + 0.005, 0.005, "mat")
    # Waist: a plywood walkway, wide where the gunners stand, with the skin showing either side
    wide = lambda z: 0.60 if z < 3.55 else (0.60 - (z - 3.55) * 0.5 if z < 4.05 else 0.35)
    zs = frange(0.56, 7.30, 0.21)
    floor_strip("waist_floor", zs, edges(wide), H.floor_at, 0.016, "ply_floor")
    for z in zs[2::5]:                          # cleats and the edge battens' screws
        l, r = edges(wide)(z)
        K.box("cleat", (-l + 0.02, H.floor_at(z) - 0.055, z - 0.02), (r - 0.02, H.floor_at(z) - 0.016, z + 0.02), "spruce", bevel=0)
    # boards round the ball turret, over the ring gear
    for s in (-1, 1):
        w = min(H.wall(z, -1.02, s) for z in (-0.7, -0.4, 0.0, 0.3, 0.55)) - 0.02
        K.box("ball_walk", (min(s * 0.40, s * w), -1.000, -0.785), (max(s * 0.40, s * w), -0.984, 0.60), "ply_floor", bevel=0.002, grain="z")
        for z in (-0.62, 0.30):
            K.box("ball_walk_leg", (min(s * 0.42, s * (w - 0.01)), -1.035, z - 0.02), (max(s * 0.42, s * (w - 0.01)), -1.000, z + 0.02), "spruce", bevel=0)
    # Lower half of the tail bulkhead, which the model leaves open, with a step up through it
    zb = 7.612
    pts = []
    for d in range(-178, 179, 4):
        h = H.ray((0.0, -0.30, zb - 0.02), (math.sin(math.radians(d)), math.cos(math.radians(d)), 0), 1.4, shell=True)
        if h and h[0].y < -0.18:
            pts.append((d, h[0].x * 0.997, h[0].y))
    pts.sort(key=lambda q: math.atan2(q[1], -(q[2] + 0.18)))
    K.prism("tail_wall", [(-0.655, -0.176)] + [(x, y) for _, x, y in pts] + [(0.655, -0.176)], "z", zb - 0.004, zb + 0.004, "strut")
    K.box("tail_step", (-0.17, H.floor_at(7.3) + 0.03, 7.36), (0.17, H.floor_at(7.3) + 0.19, 7.60), "spruce", bevel=0.004)


def stiffeners():
    """Vertical hat sections on the bulkheads you see from the bare compartments."""
    hat = [(-0.016, 0.0), (-0.009, 0.015), (0.009, 0.015), (0.016, 0.0)]
    n = 0
    for z, f, y_lo in ((-5.777, 1, -1.30), (-4.283, -1, -1.30), (-4.227, 1, cabin.RADIO_FLOOR), (-0.843, -1, cabin.RADIO_FLOOR), (-0.797, 1, -1.10), (7.607, -1, -0.17)):
        door = next(d for d in cabin.DOORS.values() if any(abs(q - z) < 0.02 for q in d["z"]))
        for k in range(-6, 7):
            x = k / 6.0
            if abs(x) > H.wall(z + f * 0.02, 0.1, math.copysign(1.0, x)) - 0.03:
                continue                          # the hull is narrower than this here
            top, bot = H.skin_y(x, z + f * 0.02, True, 0.1) - 0.01, max(y_lo, H.skin_y(x, z + f * 0.02, False, 0.1) + 0.01)
            inside = abs(x) < door["hw"] + 0.045
            for a, b in ([(door["y1"] + 0.045, top), (bot, door["y0"] - 0.045)] if inside else [(bot, top)]):
                if b - a < 0.08 or abs(x) > 1.05:
                    continue
                fr = [(Vector((x, y, z)), Vector((1, 0, 0)), Vector((0, 0, f))) for y in (a, b)]
                K.sweep("stiffener", hat, fr, "strut", bands=[FLANGE, CAP, FLANGE], u0=a, caps=False)
                n += 1
    return n


def runs_along():
    """Pipes and cables that run the length of the cabin."""
    # oxygen line and a wiring bundle on the left, a conduit on the right
    for y, r, m, s in ((-0.265, 0.0075, "copper", -1), (-0.300, 0.0075, "copper", -1), (-0.345, 0.013, "rubber", -1), (-0.30, 0.012, "bare", 1)):
        for z0, z1 in ((-4.20, -0.87), (-0.77, 7.55)):
            pts = []
            for z in frange(z0, z1, 0.45):
                yy = y + max(0.0, z - 3.6) * 0.075
                pts.append((s * (H.wall(z, yy, s) - 0.058 - r), yy, z))
            K.tube("line", pts, r, m, seg=6)
    # control cables under the roof, in pairs over fairleads
    for x in (-0.20, -0.17, -0.055, 0.055, 0.17, 0.20):
        pts = []
        for z in frange(-0.70, 7.5, 1.02):
            pts.append((x, H.skin_y(x, z, True, 0.0) - 0.088, z))
        K.tube("cable", pts, 0.0028, "steel", seg=4)
    for z in (0.5, 1.5, 3.5, 4.5, 5.5, 6.5):
        for s in (-1, 1):
            y = min(H.skin_y(s * x, z, True) for x in (0.14, 0.23)) - 0.075
            K.box("fairlead", (min(s * 0.14, s * 0.235), y - 0.020, z + 0.022), (max(s * 0.14, s * 0.235), y + 0.012, z + 0.030), "ply", bevel=0.002, grain="x")
    # dome lights
    for z in (-3.2, 1.1, 4.1, 6.1):
        y = H.skin_y(0, z, True) - 0.002
        K.lathe("dome_base", [(0, 0.055), (0.012, 0.055), (0.016, 0.045)], (0, y, z), (0, -1, 0), "black", seg=18)
        K.lathe("dome_lens", [(0.014, 0.046), (0.028, 0.036), (0.036, 0.018), (0.038, 0.0)], (0, y, z), (0, -1, 0), "lamp", seg=16)


report["stringers"] = stringers()
report["frames"] = frames()
door_trims()
report["waist_windows"] = [window(s, 2.68, 0.25, (1.9, 3.5), (-0.4, 0.74), "waist_window", 0.095) for s in (-1, 1)]
report["cheek_windows"] = [window(s, -9.34, -0.08, (-9.9, -8.9), (-0.6, 0.45), "cheek_window", 0.060) for s in (-1, 1)]
floors()
report["stiffeners"] = stiffeners()
runs_along()
first_prop = len(K.parts)

props.nose()
props.flight_deck()
report["bombs"] = props.bomb_bay()
props.radio_room()
props.waist()
props.tail()

# --- checks ------------------------------------------------------------------------------------
problems = []

# 1. Nothing pokes out through the cabin wall, looking from the middle of the hull at the same
#    station. The window frames may: reaching out toward the skin is what they are for.
#    On the flight deck the pilots' platform hides the walls from below, so look from above it too.
#    A point on a bulkhead may belong to the compartment on either side.
OPENINGS = {"waist_window", "cheek_window", "window_rivet"}


def beyond_wall(g):
    """How far a point is outside the cabin wall, or 0."""
    far = 9.0
    for z in (g.z, g.z - 0.025, g.z + 0.025):
        for y in [cabin.axis_y(z)] + ([0.55] if -8.45 < z < -5.8 else []):
            o, d = Vector((0.0, y, z)), Vector((g.x, g.y - y, 0.0))
            h = H.ray(o, d, d.length, shell=True) if d.length > 0.05 else None
            if h is None:
                return 0.0
            far = min(far, (d.length - h[1]) * abs(d.normalized().dot(h[3])))      # square to the wall
    return far


outside = {}
for ob in K.coll.objects:
    name = ob.name.split(".")[0]
    if ob.type != "MESH" or name in OPENINGS:
        continue
    vs = list(ob.data.vertices)
    for v in vs[:: max(1, len(vs) // 80)]:
        g = K.G(ob.matrix_world @ v.co)
        far = beyond_wall(g)
        if far > outside.get(name, (0.012,))[0]:
            outside[name] = (round(far, 3), tuple(round(c, 2) for c in g))
for name, (far, g) in outside.items():
    problems.append(f"{name} reaches {far} m through the cabin wall at {g}")

# 2. The way through is clear: the crew capsule (0.25 m radius) follows LANE nose to tail.
CAPSULE = 0.25
for z in frange(H.lane[0][0], H.lane[-1][0], 0.02):
    x, f = H.lane_x(z), H.floor_at(z)
    for n, lo, hi in S.boxes:
        if lo.y < f + 0.80 and hi.y > f + 0.08:
            dx = max(lo.x - x, 0.0, x - hi.x)
            dz = max(lo.z - z, 0.0, z - hi.z)
            if math.hypot(dx, dz) < CAPSULE + 0.01:
                problems.append(f"{n} is {math.hypot(dx, dz):.2f} m from the way through at z={z}")
                break
    if abs(x) + CAPSULE > H.seg(z)[4] + 0.02:
        problems.append(f"the way through leaves its corridor at z={z}")

# 3. Every station can be reached on foot, and leaving one doesn't put you inside something.
for name, x, z in H.spots:
    if name.endswith(" exit"):
        for n, lo, hi in S.boxes:
            if lo.x - CAPSULE < x < hi.x + CAPSULE and lo.z - CAPSULE < z < hi.z + CAPSULE and lo.y < H.floor_at(z) + 0.8 and hi.y > H.floor_at(z) + 0.08:
                problems.append(f"{name} at ({x}, {z}) is inside {n}")
    else:
        d = min(math.hypot(x - H.lane_x(q), z - q) for q in frange(H.lane[0][0], H.lane[-1][0], 0.05))
        if d > 0.95:
            problems.append(f"{name} is {d:.2f} m from the way through; you can take it from 1 m")

# 4. The player's eye never passes through anything on the way (6 cm margin), either way.
pv, pf = [], []
names = []
for ob in K.coll.objects:
    if ob.type == "MESH" and ob.data.materials[0].name != "marks":
        base = len(pv)
        pv += [ob.matrix_world @ v.co for v in ob.data.vertices]
        for p in ob.data.polygons:
            pf.append([base + i for i in p.vertices])
            names.append(ob.name)
ptree = BVHTree.FromPolygons(pv, pf)
hits = {}
for way in ("aft", "forward"):
    path = [Vector(p) for p in H.walk(way == "aft")][::2]
    for dx, dy in ((0, 0), (0.06, 0), (-0.06, 0), (0, 0.06), (0, -0.06)):
        off = Vector((dx, dy, 0))
        for a, b in zip(path, path[1:]):
            d = b - a
            h = H.ray(a + off, d, d.length)
            if h:
                hits.setdefault((way, "the model's " + (h[2] or "?")), (round(a.z, 2), round(a.y + dy, 2)))
            loc, _, idx, _ = ptree.ray_cast(K.B(a + off), K.B(d).normalized(), d.length)
            if loc is not None:
                hits.setdefault((way, names[idx].split(".")[0]), (round(a.z, 2), round(a.y + dy, 2)))
for (way, n), (z, y) in hits.items():
    problems.append(f"walking {way}, the eye passes through {n} at z={z}, y={y}")
report["solids"] = len(S.boxes)

# --- export -----------------------------------------------------------------------------------------
ZONES = [("nose", -8.47), ("deck", -5.80), ("bay", -4.26), ("radio", -0.82), ("waist", 7.61)]      # and where each ends
report["triangles_static"] = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in K.parts)
heavy = {}
for o in K.parts:
    k = o.name.split(".")[0]
    heavy[k] = heavy.get(k, 0) + sum(len(p.vertices) - 2 for p in o.data.polygons)
report["heaviest"] = dict(sorted(heavy.items(), key=lambda t: -t[1])[:12])
K.merge("Interior_", lambda g: next((n for n, end in ZONES if g.z < end), "tail"))
report["triangles"] = K.triangles()
report["groups"] = sum(o.name.startswith("Interior_") for o in K.coll.objects)
print("INTERIOR " + json.dumps(report))
if problems:
    print("CHECK FAILED:\n  " + "\n  ".join(dict.fromkeys(problems)))
    if not os.environ.get("ANYWAY"):
        raise SystemExit(1)
if OUT.endswith(".blend"):
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(OUT))
else:
    K.export(OUT)
print("WROTE", OUT)
