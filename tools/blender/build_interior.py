# Builds models/interior/interior.gltf: everything inside the B-17's cabin that isn't the
# aircraft model's own shell.
#
# This file makes the structure (frames, stringers, floors, door and window surrounds) and
# checks the result. The equipment is in props.py. It is all modelled here from simple
# shapes, so it is this project's own work (see CREDITS.md). Everything is fitted to the
# hull by casting rays against b17_parts.gltf, and kept clear of the walking route that
# scripts/layout.gd defines (SEGS, LINTELS, LANE, STATIONS).
#
# Output nodes:
#   Interior_<zone>_<material>   static props and structure, merged per compartment and
#                            material, so the game can skip the compartments you are not near
#   Bomb_0 .. Bomb_7         the bomb load, in drop order (the game hides them as bombs go)
#   Col_L/R, Wheel_L/R       control columns and wheels, origins on their pivots
#   Throttle                 the four throttle levers, origin on their pivot
#   Turret_top_frame, _sight what turns with the top turret, and what its guns carry with them
#   Item_<kind>_<place>      things the crew could pick up, listed by scripts/items.gd
#   Door_5, Door_6           the radio room's doors, origins on their hinges. Turned 0 they are shut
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
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

import airframe
import cabin
import items
import props
import shade
import turret
from hull import Hull
from kit import CAP, FLANGE, FRAME_FLANGE, ROOT, WEB, Kit

args = sys.argv[sys.argv.index("--") + 1:]
H = Hull(args[0], os.path.join(ROOT, "scripts", "layout.gd"))
OUT = args[1]
K = Kit("hull")
report = {}


def frange(a, b, step):
    n = max(1, int(round((b - a) / step)))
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
items.start(K)

# --- structure ------------------------------------------------------------------------------
# From the flight deck's rear bulkhead aft the G was bare metal, so its frames (every 0.5 m
# here) and stringers (every 10 degrees) all show. The nose has its own in the model.
S4, S5 = cabin.STATION_4, cabin.STATION_5
RUNS = [(S4[1] + 0.02, S5[0] - 0.02), (S5[1] + 0.015, -0.86), (-0.78, 7.59), (7.63, 10.70)]
CUPOLA = 9.42                           # the tail gunner's head goes up into the fin aft of this
FRAME_Z = [CUPOLA - 0.012 if z == 9.5 else z for z in frange(-5.5, 10.5, 0.5)]      # one frame edges the cupola


def lowest(z):
    """Structure below this is out of sight under a floor."""
    if z < S5[0] + 0.02:
        return -1.30
    if z < -0.82:
        return cabin.RADIO_FLOOR
    if z < 7.6:
        return min(H.floor_at(z), -0.85 + max(0.0, z - 3.6) * 0.0815) - 0.16      # not the hump over the tail wheel
    return H.floor_at(z) + 0.02


def inward(deg):
    a = math.radians(deg)
    return Vector((-math.sin(a), -math.cos(a), 0.0))


DOOR = (4.62, 5.24, -0.70, 0.30)        # the entry door, on the right: its z and y limits


def bare(z, deg):
    s = H.skin(z, deg)
    if s is None or s[0].y < lowest(z):
        return None
    if 7.6 < z < CUPOLA and abs(s[0].x) < 0.30 and s[0].y > 0.45:      # tail_roof() closes this off
        return None
    if s[0].x > 0 and DOOR[0] - 0.03 < z < DOOR[1] + 0.03 and DOOR[2] - 0.03 < s[0].y < DOOR[3] + 0.03:
        return None
    if 2.145 < z < 3.21 and -0.085 < s[0].y < 0.635:      # the waist windows' frames take over here
        return None
    if 5.55 < z < 6.42 and s[0].y < -0.60 and abs(s[0].x) < 0.31:      # the tail wheel's well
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
        if tail:
            n += hoop(z, [(0.0, -0.002), (0.0, 0.030), (0.022, 0.030), (0.022, 0.020)])      # shallow: the chutes pass inside them
        for run in spans(lambda d: bare(z, d) if not tail or (bare(z, d) or Vector()).y > 0.52 else None, [d * 2.5 for d in range(-70, 73)] if tail else list(range(-177, 181, 3))):
            fr = [(p, Vector((0, 0, 1)), inward(d)) for d, p in run]
            if tail:
                off = [Vector((s.x, s.y, 0)).normalized() for s in (H.skin(z, d)[1] for d, _ in run)]
                off = [sum(off[max(i - 2, 0):i + 3], Vector()).normalized() for i in range(len(off))]
                fr = [(p, Vector((0, 0, 1)), q) for (_, p), q in zip(run, off)]
            K.sweep("frame", channel, fr, "strut", bands=[WEB, FRAME_FLANGE, (0.70, 0.75)], caps=False)
            n += 1
    return n


def oval(z):
    """The tail's cross-section without the shaft its cabin has up into the fin, as an ellipse:
    half width, height of the middle, and how far it reaches above and below that."""
    lo, hi = 7.70, 10.6
    if not _ovals:
        for q in frange(lo, hi, 0.1):
            P = [H.skin(q, s * d) for s in (-1, 1) for d in range(4, 178, 3)]
            P = [(abs(h[0].x), h[0].y) for h in P if h and h[0].y > H.floor_at(q) + 0.012]
            a, yc = max(P)
            yc = sum(y for x, y in P if x > a - 0.004) / sum(1 for x, y in P if x > a - 0.004)
            reach = lambda pts: sorted(abs(y - yc) / math.sqrt(1 - (x / a) ** 2) for x, y in pts)
            up = reach([p for p in P if 0.31 < p[0] < 0.97 * a and p[1] > yc])
            down = reach([p for p in P if p[0] < 0.985 * a and p[1] < yc - 0.03])
            _ovals.append((a, yc, up[len(up) // 2], down[len(down) // 2] if down else 0.7))
    k = min(max((z - lo) / 0.1, 0.0), len(_ovals) - 1.0)
    near = [(abs(i - k), o) for i, o in enumerate(_ovals)]
    w = [(max(0.0, 1 - d / 4), o) for d, o in near]
    return [sum(q * o[i] for q, o in w) / sum(q for q, _ in w) for i in range(4)]


_ovals = []


def on_oval(z, t):
    """The point of the oval t radians round from the top, and the way in from it."""
    a, yc, up, down = oval(z)
    b = up if math.cos(t) >= 0 else down
    p = Vector((a * math.sin(t), yc + b * math.cos(t), z))
    return p, -Vector((p.x / a ** 2, (p.y - yc) / b ** 2, 0)).normalized()


def hoop(z, channel):
    """A tail frame: a true oval whose web reaches out to the wall, wherever that is."""
    turn = [math.radians(d) for d in range(-128, 129, 4)]
    n = 0
    for part in ([turn] if z < CUPOLA else [[t for t in turn if t < 0], [t for t in turn if t > 0]]):
        fr, roots = [], []
        for t in part:
            p, inside = on_oval(z, t)
            if p.y < H.floor_at(z) + 0.012 or (z > CUPOLA and abs(p.x) < 0.30):
                continue
            h = H.ray(p + inside * 0.030, -inside, 0.075, shell=True)
            if h and (h[0] - p).dot(inside) > 0:      # the wall is a little inside the oval here
                p = h[0]
            fr.append((p, Vector((0, 0, 1)), inside))
            roots.append(h[0] - inside * 0.002 if h else p - inside * 0.026)
        K.sweep("frame", channel, fr, "strut", bands=[WEB, FRAME_FLANGE, (0.70, 0.75)], caps=False, roots=roots)
        n += 1
    return n


def tail_roof():
    """Skin across the foot of the shaft, as far aft as the gunner's cupola, with its stringers
    and a wall that closes the shaft off there."""
    zs = frange(7.618, CUPOLA, 0.1)
    bm = bmesh.new()
    X = [0.31 * i / 8 for i in range(-8, 9)]

    def at(x, z, lift=0.0):
        p, inside = on_oval(z, math.asin(x / oval(z)[0]))
        p -= inside * lift
        p.y = min(p.y, H.skin_y(x, z, True, 0.2) - 0.004 + lift)      # its edges tuck under the wall
        return p
    rows = [[bm.verts.new(K.B(at(x, z, 0.003))) for x in X] for z in zs]
    for a, b in zip(rows, rows[1:]):
        for i in range(len(X) - 1):
            bm.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
    K.add("tail_roof", bm, "alu", grain="z", smooth_angle=60)
    hat = [(-0.0120, 0.0), (-0.0064, 0.0112), (0.0064, 0.0112), (0.0120, 0.0)]
    ends = zs[:-1] + [CUPOLA - 0.010]                # up to the frame that edges the cupola
    for x in (-0.295, -0.195, -0.098, 0.0, 0.098, 0.195, 0.295):
        fr = []
        for z in ends:
            _, inside = on_oval(z, math.asin(x / oval(z)[0]))
            fr.append((at(x, z), Vector((0, 0, 1)).cross(inside), inside))
        K.sweep("stringer", hat, fr, "strut", bands=[FLANGE, CAP, FLANGE], caps=False)
    # a sill along each side of the cupola, which the cut frames end on
    for s in (-1, 1):
        fr = []
        for z in frange(CUPOLA + 0.008, 10.68, 0.1):
            p, inside = on_oval(z, s * math.asin(0.292 / oval(z)[0]))
            fr.append((p, Vector((0, 0, 1)).cross(inside), inside))
        K.sweep("cupola_sill", [(-0.024, -0.006), (-0.024, 0.033), (0.024, 0.033), (0.024, -0.006)], fr, "strut", bands=[WEB, FRAME_FLANGE, WEB])
    side = [(min(H.wall(CUPOLA, y, 1), H.wall(CUPOLA, y, -1), 0.31) - 0.002, y) for y in frange(0.60, 0.97, 0.06)]
    arc = [(x, at(x, CUPOLA).y) for x in X[::2]]
    K.prism("tail_shaft_wall", [(x, y) for x, y in arc] + side + [(-x, y) for x, y in reversed(side)], "z", CUPOLA - 0.003, CUPOLA + 0.003, "alu")


def door():
    """The entry door's rubber seal, the frame round it that the hull's own frames end on, and
    the stiffeners across it."""
    z0, z1, y0, y1 = DOOR

    def loop(out, lift):
        a, b, c, d, r = z0 - out, z1 + out, y0 - out, y1 + out, 0.06 + out
        pts = []
        for cz, cy, a0 in ((b - r, d - r, 0), (a + r, d - r, 90), (a + r, c + r, 180), (b - r, c + r, 270)):
            pts += [(cz + r * math.cos(math.radians(a0 + 15 * i)), cy + r * math.sin(math.radians(a0 + 15 * i))) for i in range(7)]
        ring = []
        for (za, ya), (zb, yb) in zip(pts, pts[1:] + pts[:1]):
            m = max(1, round(math.hypot(zb - za, yb - ya) / 0.05))
            for i in range(m):
                z, y = za + (zb - za) * i / m, ya + (yb - ya) * i / m
                h = H.ray((0.0, y, z), (1, 0, 0), shell=True)
                ring.append([h[0], h[3]])
        for _ in range(4):
            ring = [[Vector(((p[0].x + 2 * q[0].x + s[0].x) / 4, q[0].y, q[0].z)), (p[1] + 2 * q[1] + s[1]).normalized()]
                    for p, q, s in zip(ring[-1:] + ring[:-1], ring, ring[1:] + ring[:1])]
        return [(p + n * lift, n) for p, n in ring]
    K.tube("door_seal", [tuple(p) for p, _ in loop(0.0, 0.010)], 0.010, "rubber", seg=6, closed=True)
    ring, fr = loop(0.018, 0.0), []
    for i in range(len(ring) + 1):
        (p, n), a, b = ring[i % len(ring)], ring[i % len(ring) - 1][0], ring[(i + 1) % len(ring)][0]
        t = (b - a).normalized()
        o = t.cross(n).normalized()
        out = o.y * (p.y - (y0 + y1) / 2) + o.z * (p.z - (z0 + z1) / 2) > 0      # the wall leans, so leave x out of it
        fr.append((p, o if out else -o, n))
    K.sweep("door_frame", [(0.0, -0.002), (0.0, 0.034), (0.036, 0.034), (0.036, -0.002)], fr, "strut", bands=[WEB, FRAME_FLANGE, WEB], caps=False)
    for y in (y0 + 0.26, y0 + 0.50, y0 + 0.74):
        fr = []
        for z in frange(z0 + 0.05, z1 - 0.05, 0.1):
            h = H.ray((0.0, y, z), (1, 0, 0), shell=True)
            fr.append((h[0], Vector((0, 0, 1)).cross(h[3]), h[3]))
        K.sweep("door_rib", [(-0.0150, 0.0010), (-0.0080, 0.0140), (0.0080, 0.0140), (0.0150, 0.0010)], fr, "strut", bands=[FLANGE, CAP, FLANGE], caps=False)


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
        x, y = d["hw"] + 0.06, (d["y0"] + d["y1"]) / 2      # its lips lie on the bulkhead's two faces
        z0, z1 = H.bulkhead(x, y, min(d["z"]), -1) - 0.002, H.bulkhead(x, y, max(d["z"]), 1) + 0.002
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
                K.lathe("door_rivet", [(0, 0.0042), (0.0022, 0.0)], (x, y, z), (0, 0, f), m, seg=6, caps=False)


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
    r, pts = 0.075, []
    for cz, cy, a0 in ((z1 - r, y1 - r, 0), (z0 + r, y1 - r, 90), (z0 + r, y0 + r, 180), (z1 - r, y0 + r, 270)):
        for i in range(7):
            a = math.radians(a0 + 15 * i)
            pts.append((cz + r * math.cos(a), cy + r * math.sin(a)))
    dense = []
    for (za, ya), (zb, yb) in zip(pts, pts[1:] + pts[:1]):
        m = max(1, int(math.hypot(zb - za, yb - ya) / 0.05))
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
    for _ in range(6):                             # the shell's facets would make the frame wavy
        P = [(Vector(((a[0].x + 2 * p[0].x + b[0].x) / 4, p[0].y, p[0].z)), (a[1] + p[1] * 2 + b[1]).normalized())
             for a, p, b in zip(P[-1:] + P[:-1], P, P[1:] + P[:1])]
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
        K.lathe("window_rivet", [(0, 0.0045), (0.0024, 0.0)], tuple(p + o * 0.027 + n * 0.012), tuple(n), "strut", seg=6, caps=False)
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
    zs = frange(S5[1] + 0.008, -0.848, 0.21)
    floor_strip("radio_floor", zs, edges(lambda z: 2.0), lambda z: cabin.RADIO_FLOOR - 0.006, 0.02, "ply_floor")
    floor_strip("radio_mat", zs, edges(lambda z: 2.0, gap=0.020), lambda z: cabin.RADIO_FLOOR, 0.006, "mat")
    # Flight deck: a mat round the turret, up to the steps
    floor_strip("deck_mat", frange(-6.60, S4[0] - 0.02, 0.2), lambda z: (0.60, 0.60), lambda z: -0.31 + 0.005, 0.005, "mat")
    # Waist: a plywood walkway, wide where the gunners stand, with the skin showing either side
    plank = [(3.55, 0.60), (4.05, 0.35), (5.02, 0.35), (5.24, 0.17), (6.62, 0.17), (6.84, 0.35)]      # narrow over the tail wheel

    def wide(z):
        if z <= plank[0][0]:
            return plank[0][1]
        for (a, wa), (b, wb) in zip(plank, plank[1:]):
            if z <= b:
                return wa + (wb - wa) * (z - a) / (b - a)
        return plank[-1][1]
    zs = frange(0.56, 7.30, 0.21)
    bends = [s[0] for s in H.segs if zs[0] < s[0] < zs[-1]]
    floor_strip("waist_floor", sorted([z for z in zs if all(abs(z - b) > 0.04 for b in bends)] + bends), edges(wide), H.floor_at, 0.016, "ply_floor")
    # it runs over the housing that the tail wheel folds up into, from the skin up
    hump, w = [z for z in zs if 5.24 < z < 6.62], 0.275
    top, za, zb = airframe.WHEEL_TOP + 0.005, 5.585, 6.375
    rim = [(-w, z) for z in frange(za, zb, 0.08)] + [(x, zb) for x in frange(-w, w, 0.055)[1:]] + [(w, z) for z in frange(zb, za, -0.08)[1:]] + [(x, za) for x in frange(w, -w, -0.055)[1:]]
    airframe.sheet(K, "wheel_housing", [[Vector((x, H.skin_y(x * 1.03, z + (0.012 if z > 6 else -0.012) * (z in (za, zb)), False, -0.6) - 0.004, z)), Vector((x, top, z))] for x, z in rim], "alu", smooth=20)
    K.box("housing_top", (-w, top - 0.004, za), (w, top, zb), "alu", bevel=0)
    for z in (5.65, 6.31):                       # straps across it, above the roof of the well
        K.box("housing_strap", (-w - 0.003, airframe.WHEEL_TOP + 0.003, z - 0.012), (w + 0.003, airframe.WHEEL_TOP + 0.009, z + 0.012), "strut", bevel=0.001)
    for z in [z for z in zs[2::5] if z not in hump]:      # cleats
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
    K.box("tail_step", (-0.17, H.floor_at(7.3) + 0.155, 7.36), (0.17, H.floor_at(7.3) + 0.19, zb - 0.003), "spruce", bevel=0.004)
    for s in (-1, 1):                            # on two boards down to the skin
        low = max(H.skin_y(s * x, z, False) for x in (0.12, 0.145) for z in (7.38, 7.60)) + 0.001
        K.box("step_side", (s * 0.1325 - 0.0125, low, 7.375), (s * 0.1325 + 0.0125, H.floor_at(7.3) + 0.156, zb - 0.003), "spruce", bevel=0.002)


def stiffeners():
    """Vertical hat sections on the bulkheads you see from the bare compartments."""
    hat = [(-0.016, 0.0), (-0.009, 0.015), (0.009, 0.015), (0.016, 0.0)]
    n = 0
    for z, f, y_lo in ((S4[1] + 0.0042, 1, -1.30), (S5[0] + 0.0019, -1, -1.30), (S5[1] - 0.004, 1, cabin.RADIO_FLOOR), (-0.8444, -1, cabin.RADIO_FLOOR), (-0.8035, 1, -1.10), (7.6108, -1, -0.17)):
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
                at = H.bulkhead(x, (a + b) / 2, z, f) + f * 0.0005
                fr = [(Vector((x, y, at)), Vector((1, 0, 0)), Vector((0, 0, f))) for y in (a, b)]
                K.sweep("stiffener", hat, fr, "strut", bands=[FLANGE, CAP, FLANGE], u0=a, caps=False)
                n += 1
    return n


def runs_along():
    """Pipes and cables that run the length of the cabin."""
    # oxygen line and a wiring bundle on the left, a conduit on the right
    for y, r, m, s in ((-0.265, 0.0075, "copper", -1), (-0.300, 0.0075, "copper", -1), (-0.345, 0.013, "rubber", -1), (-0.30, 0.012, "bare", 1)):
        for z0, z1 in ((S5[1] + 0.03, -0.87), (-0.77, 7.55 if s < 0 else 4.35)):      # the right one stops short of the door
            pts = []
            for z in frange(z0, z1, 0.45):
                yy = y + max(0.0, z - 3.6) * 0.075
                pts.append((s * (H.wall(z, yy, s) - 0.0535 - r), yy, z))
            K.tube("line", pts, r, m, seg=6)
            for z in FRAME_Z:                     # clamped to every frame
                if z0 < z - 0.1 and z + 0.1 < z1:
                    yy = y + max(0.0, z - 3.6) * 0.075
                    x = H.wall(z, yy, s)
                    K.box("line_clamp", *(tuple(f(a, b) for a, b in zip((s * (x - 0.048), yy - r - 0.004, z + 0.004), (s * (x - 0.0545 - 2 * r), yy + r + 0.004, z + 0.017))) for f in (min, max)), "bare", bevel=0)
    # control cables under the roof, in pairs over fairleads
    for x in (-0.20, -0.17, -0.055, 0.055, 0.17, 0.20):
        pts = []
        for z in frange(-0.70, 7.5, 1.02):
            pts.append((x, H.skin_y(x, z, True, 0.0) - 0.088, z))
        K.tube("cable", pts, 0.0028, "steel", seg=4)
    for z in (0.5, 1.5, 3.5, 4.5, 5.5, 6.5):
        for s in (-1, 1):
            y = min(H.skin_y(s * x, z, True) for x in (0.14, 0.23)) - 0.075
            K.box("fairlead", (min(s * 0.14, s * 0.235), y - 0.020, z + 0.0215), (max(s * 0.14, s * 0.235), y + 0.034, z + 0.030), "ply", bevel=0.002, grain="x")
    # dome lights
    for z in (-3.2, 1.1, 4.1, 6.1):
        y = H.skin_y(0, z, True) - 0.002
        K.lathe("dome_base", [(0, 0.055), (0.012, 0.055), (0.016, 0.045)], (0, y, z), (0, -1, 0), "black", seg=18)
        K.lathe("dome_lens", [(0.014, 0.046), (0.028, 0.036), (0.036, 0.018), (0.038, 0.0)], (0, y, z), (0, -1, 0), "lamp", seg=16)


report["stringers"] = stringers()
report["frames"] = frames()
tail_roof()
door()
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
        for y in [cabin.axis_y(z)] + ([0.55] if -8.45 < z < S4[0] else []):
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

# 5. Nothing hangs in mid-air: every part comes within TOUCH of the aircraft, or of another part
#    that is held up. Still pictures don't show this reliably; a gap looks like a shadow.
TOUCH = 0.004


class Shape:
    def __init__(self, ob):
        m = ob.matrix_world
        vs = [m @ v.co for v in ob.data.vertices]
        self.name = ob.name.split(".")[0]
        self.tree = BVHTree.FromPolygons(vs, [tuple(p.vertices) for p in ob.data.polygons])
        self.points = vs + [(vs[a] + vs[b]) / 2 for a, b in (e.vertices for e in ob.data.edges)] + [m @ p.center for p in ob.data.polygons]
        self.lo = Vector([min(v[i] for v in vs) - TOUCH for i in range(3)])
        self.hi = Vector([max(v[i] for v in vs) + TOUCH for i in range(3)])

    def close(self, tree, other=None):
        ps = self.points if other is None else [p for p in self.points if all(other.lo[i] <= p[i] <= other.hi[i] for i in range(3))]
        return any(tree.find_nearest(p, TOUCH)[0] is not None for p in ps)

    def touches(self, other):
        if any(self.lo[i] > other.hi[i] or other.lo[i] > self.hi[i] for i in range(3)):
            return False
        return bool(self.tree.overlap(other.tree)) or self.close(other.tree, other) or other.close(self.tree, self)


loose = [Shape(ob) for ob in K.coll.objects if ob.type == "MESH"]
held = [s for s in loose if s.tree.overlap(H.tree) or s.close(H.tree)]
loose = [s for s in loose if s not in held]
while held and loose:
    s = held.pop()
    more = [q for q in loose if s.touches(q)]
    loose = [q for q in loose if q not in more]
    held += more
for s in loose:
    problems.append(f"{s.name} at {tuple(round(c, 2) for c in K.G((s.lo + s.hi) / 2))} isn't attached to anything")

# 6. Everything a crew member could pick up can be seen from somewhere on the way through where it is
#    also near enough to take. A thing hidden behind a radio would be no use to a player who needs it.
REACH = float(re.search(r"const REACH := ([\d.]+)", open(os.path.join(ROOT, "scripts", "items.gd")).read()).group(1))
for ob in [o for o in K.coll.objects if o.name.startswith("Item_")]:
    ps = [K.G(ob.matrix_world @ v.co) for v in ob.data.vertices][::max(1, len(ob.data.vertices) // 60)]
    mid = K.G(ob.matrix_world.translation)
    best = 0.0
    for z in frange(max(H.lane[0][0], mid.z - REACH), min(H.lane[-1][0], mid.z + REACH), 0.08):
        f = H.floor_at(z)
        eye = Vector((H.lane_x(z), min(f + 1.55, max(H.ceiling_at(z) - 0.2, f + 0.35)), z))
        if (mid - eye).length > REACH:
            continue
        clear = 0
        for p in ps:
            d = p - eye
            loc, _, idx, _ = ptree.ray_cast(K.B(eye), K.B(d).normalized(), d.length - 0.01)
            clear += (loc is None or names[idx] == ob.name) and H.ray(eye, d, d.length - 0.02) is None
        best = max(best, clear / len(ps))
    if best < 0.25:
        problems.append(f"{ob.name} at {tuple(round(c, 2) for c in mid)}: " + ("out of reach of the way through" if best == 0 else f"only {best:.0%} of it can be seen from the way through"))
report["items"] = {}

# 7. The top turret can turn all the way round, down to its platform, without hitting anything.
frame = next(o for o in K.coll.objects if o.name == "Turret_top_frame")
moving = {"Turret_top_frame", "Turret_top_sight"}
near = [Shape(o) for o in K.coll.objects if o.type == "MESH" and o.name not in moving]
near = [s for s in near if s.lo.x < turret.Z + 0.6 and s.hi.x > turret.Z - 0.6]
axis, mw = K.B((0, 0, turret.Z)), frame.matrix_world
polys = [tuple(p.vertices) for p in frame.data.polygons]
hits = {}
for deg in range(0, 360, 6):
    R = Matrix.Translation(axis) @ Matrix.Rotation(math.radians(deg), 4, "Z") @ Matrix.Translation(-axis)
    vs = [R @ (mw @ v.co) for v in frame.data.vertices]
    tree = BVHTree.FromPolygons(vs, polys)
    for other, tr in [(s.name, s.tree) for s in near] + [("the model", H.tree)]:
        pairs = tree.overlap(tr)
        if tr is H.tree:                                # its own dome is part of the model, and turns with it
            own = lambda j: all(math.hypot(p.x, p.z - turret.Z) < 0.475 and p.y > 1.13 for p in (K.G(H.points[i]) for i in H.faces[j]))
            pairs = [q for q in pairs if not own(q[1])]
        for i, j in pairs[:1]:
            hits.setdefault(other + ("'s " + H.mats[j] if tr is H.tree else ""), []).append((deg, tuple(round(c, 3) for c in K.G(vs[polys[i][0]]))))
for other, at in hits.items():
    problems.append(f"the top turret hits {other} at {len(at)} of 60 headings, first {at[0][0]} degrees at {at[0][1]}")
for kind, _, _ in items.PLACED:
    report["items"][kind] = report["items"].get(kind, 0) + 1

# --- export -----------------------------------------------------------------------------------------
ZONES = [("nose", -8.47), ("deck", S4[0] + 0.01), ("bay", S5[0] + 0.02), ("radio", -0.82), ("waist", 7.61)]      # and where each ends
report["triangles_static"] = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in K.parts)
heavy = {}
for o in K.parts:
    k = o.name.split(".")[0]
    heavy[k] = heavy.get(k, 0) + sum(len(p.vertices) - 2 for p in o.data.polygons)
report["heaviest"] = dict(sorted(heavy.items(), key=lambda t: -t[1])[:12])
K.merge("Interior_", lambda g: next((n for n, end in ZONES if g.z < end), "tail"))
report["shaded"] = shade.apply(K.coll.objects, H.points, H.faces)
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
