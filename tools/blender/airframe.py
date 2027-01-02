# Completes the outside of the aircraft model where its guns come through (called by
# build_parts.py). The original pushes them through solid skin or glass, or leaves a hole:
#
#   cheek windows   had only a front frame standing before an open hole. On the real aircraft
#                   they were closed bulges, so the gun could point nearly straight ahead
#   nose cone       gets the metal ring that held the one-piece moulding, and the flat glass pane
#                   the bombardier aimed through
#   nose roof       gets the navigator's astrodome, which the model left out
#   cockpit roof    gets its two windows recut to size, with frames, seals and curtains
#   top turret      gets slots for its barrels, and the round well it stands up through. The
#                   model ran both skin and cabin roof straight across under the glass
#   radio hatch     loses the cross-frame that held its panes, and gets a finished edge
#   ball turret     gets a round well in the belly to hang in
#   tail            gets the opening its two guns sweep, and the canvas boot that closed it
#   tail wheel      hung in the air under unbroken skin. It gets a well, and the arm that held it
#
# It also stops the outside showing inside (the tailplane roots, and places where the coarse
# skin dips through the cabin wall), and moves the aerial off the middle of the radio hatch.
#
# Game aircraft space: x right, y up, -z forward. Blender's (x, y, z) is game (z, x, y).
import math

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

from cabin import axis_y

# Where each cheek gun passes through its front pane, and the way it points (right side;
# mirrored for the left). props.py places the guns on the same line.
CHEEK_AT = (1.010, -0.185, -9.634)
CHEEK_DIR = (0.21, -0.02, -0.977)
FRONT, REAR = -9.628, -9.072
# The bulge's outer face at its front: (y, |x|). Its rear edge laps onto the skin.
SIDE = [(-0.338, 1.066), (-0.285, 1.071), (-0.200, 1.063), (-0.100, 1.054), (0.020, 1.018), (0.095, 0.982), (0.120, 0.967), (0.168, 0.947)]

HATCH = [(-1.829, 0.398), (-1.466, 0.3655), (-1.131, 0.274)]     # radio hatch: z, half its width there
BALL = (0.0, -1.6, -0.165)          # the ball turret's centre
WELL_R = 0.56
TOP = (0.0, 1.42, -6.02)            # the point the top turret's guns elevate about
SLOT_X, SLOT_W = 0.155, 0.034       # its barrels, and half the width of the slot for each
TOP_R, TOP_COAMING = 0.4525, 0.500  # the hole under it: through the skin, just inside the dome's skirt, and the cabin roof
TOP_RING = 1.062                    # top of the fixed ring gear it turns in
TAIL = (0.0, 0.03)                  # x, y of the tail guns' opening
TAIL_W, TAIL_H = 0.325, 0.195       # half its width and height
TAIL_GUN = 0.145                    # its guns' distance from the centreline
WHEEL_TOP = -0.565                  # top of the tail wheel's well, just under the waist's floor
DOME_Z, DOME_R = -9.33, 0.215       # the astrodome's middle, and the radius of the hole under it
PANE_TOP, PANE_TILT = (0.0, -0.30, -11.295), 56      # where the flat in the nose cone starts, and its slope from level
# The clear part of the right-hand window over the pilots: where its straight edges would meet
# (x, z), and the radius of each corner. Measured from "Scrubbing bugs from the windscreen of a
# B-17" on Wikimedia Commons, after working out where the camera was from the windscreen's
# corners; the two windows came out alike to 2 cm.
ROOF_PANE = [((0.213, -7.285), 0.036), ((0.512, -7.300), 0.031), ((0.505, -7.662), 0.050), ((0.193, -7.920), 0.030)]


# --- tools -------------------------------------------------------------------------------------

def material(o):
    return o.data.materials[0].name if o.data.materials else ""


def tree_of(meshes, pieces, keep):
    """Ray tree of the pieces for which keep(object, faces) is true."""
    verts, faces = [], []
    for o in meshes:
        for comp in pieces(o):
            if keep(o, comp):
                for i in comp:
                    base = len(verts)
                    p = o.data.polygons[i]
                    verts.extend(o.data.vertices[v].co.copy() for v in p.vertices)
                    faces.append(list(range(base, base + len(p.vertices))))
    return BVHTree.FromPolygons(verts, faces)


def ray(tree, o, d, far=5.0):
    """(point, normal) in game space, or None."""
    loc, n, _, _ = tree.ray_cast(Vector((o[2], o[0], o[1])), Vector((d[2], d[0], d[1])).normalized(), far)
    return None if loc is None else (Vector((loc.y, loc.z, loc.x)), Vector((n.y, n.z, n.x)))


def clip(poly, planes, slack=0.0):
    """The part of a flat polygon that lies more than `slack` inside every plane."""
    for p, n in planes:
        p, n, out = Vector(p), Vector(n).normalized(), []
        d = [(v - p).dot(n) + slack for v in poly]
        for i, v in enumerate(poly):
            if (d[i - 1] < 0) != (d[i] < 0):
                out.append(poly[i - 1].lerp(v, d[i - 1] / (d[i - 1] - d[i])))
            if d[i] < 0:
                out.append(v)
        poly = out
        if len(poly) < 3:
            return []
    return poly


def size(poly):
    return sum(((b - poly[0]).cross(c - poly[0]) for b, c in zip(poly[1:], poly[2:])), Vector()).length / 2 if poly else 0.0


def cut(o, region, planes, box=None):
    """Removes the part of a mesh inside a convex shape. region(centre) limits which faces are
    looked at, and so does box, two corners that a face must overlap; planes are (point, outward
    normal), all in game space. Shading is kept by carrying the corner normals through the cut.
    Returns the area removed. Give a box when a sheet may run on past the hole: some of the
    model's strips are 2.5 m long, so the middle of one can be a long way from the end that
    crosses the opening."""
    me = o.data
    me.update()
    bm = bmesh.new()
    bm.from_mesh(me)
    normal = bm.loops.layers.float_vector.new("kept_normal")
    source = [n.vector.copy() for n in me.corner_normals]
    k = 0
    for f in bm.faces:
        for l in f.loops:
            l[normal] = source[k]
            k += 1

    def G(v):
        return Vector((v.y, v.z, v.x))
    def near(f):
        P = [G(v.co) for v in f.verts]
        return all(min(p[i] for p in P) < max(box[0][i], box[1][i]) and max(p[i] for p in P) > min(box[0][i], box[1][i]) for i in range(3))
    todo = [f for f in bm.faces if region(G(f.calc_center_median())) and (box is None or near(f))]
    for p, n in planes:
        p, n = Vector(p), Vector(n).normalized()
        geom = todo + list({e for f in todo for e in f.edges}) + list({v for f in todo for v in f.verts})
        got = bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-6, plane_co=Vector((p.z, p.x, p.y)), plane_no=Vector((n.z, n.x, n.y)))
        faces = {g for g in got["geom"] if isinstance(g, bmesh.types.BMFace)} | {f for f in todo if f.is_valid}
        todo = [f for f in faces if (G(f.calc_center_median()) - p).dot(n) < 0]
    area = sum(f.calc_area() for f in todo)
    P = [G(v.co) for f in todo for v in f.verts]
    bmesh.ops.delete(bm, geom=todo, context="FACES")
    if planes and P:                                   # nothing of the sheet that was cut may be left in the hole
        lo, hi = (Vector([f(p[i] for p in P) + e for i in range(3)]) for f, e in ((min, -0.01), (max, 0.01)))
        for f in bm.faces:
            Q = [G(v.co) for v in f.verts]
            if all(min(q[i] for q in Q) < hi[i] and max(q[i] for q in Q) > lo[i] for i in range(3)):
                left = clip(Q, planes, 0.003)
                if size(left) > 2e-5:
                    raise SystemExit(f"{o.name}: {size(left) * 1e4:.0f} cm2 was left in the hole at {tuple(round(c, 2) for c in left[0])}")
    kept = [tuple(l[normal]) for f in bm.faces for l in f.loops]
    bm.loops.layers.float_vector.remove(normal)
    out = bpy.data.meshes.new(me.name)
    for m in me.materials:
        out.materials.append(m)
    bm.to_mesh(out)
    bm.free()
    out.normals_split_custom_set([Vector(n).normalized() if Vector(n).length > 1e-6 else Vector((0, 0, 1)) for n in kept])
    o.data = out
    return area


def round_planes(centre, axes, half, n):
    """Planes of an elliptical hole: axes are the two game directions it lies in."""
    c, (u, v), (a, b) = Vector(centre), (Vector(axes[0]), Vector(axes[1])), half
    out = []
    for i in range(n):
        t = 2 * math.pi * (i + 0.5) / n
        d = (u * math.cos(t) * b + v * math.sin(t) * a).normalized()       # normal of the ellipse there
        out.append((c + u * math.cos(t) * a + v * math.sin(t) * b, d))
    return out


def sheet(K, name, rows, m, smooth=50):
    """A surface through a grid of game points."""
    bm = bmesh.new()
    vs = [[bm.verts.new(K.B(p)) for p in r] for r in rows]
    for a, b in zip(vs, vs[1:]):
        for i in range(len(a) - 1):
            bm.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
    return K.add(name, bm, m, smooth_angle=smooth)


def screw(K, name, p, n, r=0.0045, keep=None, m="hull"):
    K.lathe(name, [(0, r), (r * 0.33, r * 0.7), (r * 0.45, 0.0)], tuple(p), tuple(n), m, seg=6, keep=keep)


def smooth(points, steps=6):
    """A curve through every one of the points (Catmull-Rom)."""
    P = [Vector(p) for p in points]
    P = [P[0] * 2 - P[1]] + P + [P[-1] * 2 - P[-2]]
    out = []
    for a, b, c, d in zip(P, P[1:], P[2:], P[3:]):
        for i in range(steps):
            t = i / steps
            out.append(b * 2 * 0.5 + (c - a) * 0.5 * t + (a * 2 - b * 5 + c * 4 - d) * 0.5 * t * t + (b * 3 - a - c * 3 + d) * 0.5 * t ** 3)
    return out + [P[-2]]


# --- inside and outside kept apart ---------------------------------------------------------------

def tuck(shell, body):
    """Moves the cabin wall to at least 6 mm inside the skin wherever the two cross. Returns how
    many of its points moved."""
    me, moved = shell.data, set()
    for _ in range(4):
        push = {}
        for f in me.polygons:
            if abs(f.normal.x) > 0.6:                       # bulkheads
                continue
            P = [me.vertices[i].co.copy() for i in f.vertices]
            for p in P + [(a + b) / 2 for a, b in zip(P, P[1:] + P[:1])] + [sum(P, Vector()) / len(P)]:
                y0 = axis_y(p.x)
                d = Vector((p.y, p.z - y0, 0))
                r = d.length
                h = ray(body, (0, y0, p.x), d, r + 0.05) if r > 0.3 else None
                gap = math.hypot(h[0].x, h[0].y - y0) - r if h else 1.0
                if -0.05 < gap < 0.006:
                    for i in f.vertices:
                        push[i] = max(push.get(i, 0.0), 0.006 - gap)
        for i, a in push.items():
            v = me.vertices[i].co
            y0 = axis_y(v.x)
            r = math.hypot(v.y, v.z - y0)
            if r > 0.3:
                v.y -= v.y / r * a
                v.z -= (v.z - y0) / r * a
        moved |= push.keys()
    me.update()
    return len(moved)


def trim_inside(o, shell, s, zs, ys, clear):
    """Cuts away whatever part of a mesh reaches inside the cabin wall, up to `clear` outside it,
    on side s. Works in small cells, because the wall curves both ways."""
    dz, dy, area = 0.25, 0.06, 0.0
    own = BVHTree.FromPolygons([v.co.copy() for v in o.data.vertices], [list(p.vertices) for p in o.data.polygons])
    for i in range(round((zs[1] - zs[0]) / dz)):
        for j in range(round((ys[1] - ys[0]) / dy)):
            z0, y0 = zs[0] + i * dz, ys[0] + j * dy
            W = [ray(shell, (0, y, z), (s, 0, 0), 1.3) for y, z in ((y0, z0), (y0 + dy, z0), (y0, z0 + dz), (y0 + dy, z0 + dz))]
            if None in W:
                continue
            a, b, c, d = (abs(h[0].x) + clear for h in W)
            seen = [ray(own, (0, y0 + dy * p / 6, z0 + dz * q / 6), (s, 0, 0), max(a, b, c, d)) for p in range(7) for q in range(7)]
            if not any(seen):
                continue
            ky, kz = (b + d - a - c) / 2 / dy, (c + d - a - b) / 2 / dz
            face = ((s * (a + b + c + d) / 4, y0 + dy / 2, z0 + dz / 2), (s, -ky, -kz))
            area += cut(o, lambda q: q.x * s > 0, [face, ((0, y0, 0), (0, -1, 0)), ((0, y0 + dy, 0), (0, 1, 0)), ((0, 0, z0), (0, 0, -1)), ((0, 0, z0 + dz), (0, 0, 1))],
                        box=((0, y0, z0), (s * max(a, b, c, d), y0 + dy, z0 + dz)))
    return area


def trim(meshes, shell):
    """The model's tailplane roots end 8-17 cm inside the cabin, and the fillets over the wing
    roots have a hidden edge that does the same."""
    tail = wing = 0.0
    for o in meshes:
        if "tailplane" in o.name:
            tail += trim_inside(o, shell, 1 if sum(v.co.y for v in o.data.vertices) > 0 else -1, (5.80, 9.55), (-0.04, 0.68), 0.018)
        elif "texture" in material(o) and any(v.co.x < -10.5 and abs(v.co.y) < 1 for v in o.data.vertices) and any(v.co.x > 11 for v in o.data.vertices):
            wing += sum(trim_inside(o, shell, s, (-3.75, 0.25), (-0.95, 0.19), 0.020) for s in (-1, 1))
    return [round(tail, 2), round(wing, 2)]


def aerial(K, meshes, pieces, bounds, skin):
    """The wire from the fin came down to the right side of the radio room; the model runs it to
    the middle of the hatch, straight along the gun. Moves its front end and adds the insulator
    it entered by."""
    for o in meshes:
        for comp in pieces(o):
            lo, hi, _ = bounds(o, comp)
            if "texture" not in material(o) or hi.x - lo.x < 9 or hi.y - lo.y > 0.1:
                continue
            x, z = 0.60, -2.02
            h = ray(skin, (x, 0.3, z), (0.35, 1, 0))
            foot = h[0]
            n = h[1] if h[1].y > 0 else -h[1]
            tip = foot + n * 0.055
            front = [o.data.vertices[i].co for i in {i for f in comp for i in o.data.polygons[f].vertices}]
            z_front = min(v.x for v in front)
            y_front = sum(v.z for v in front if v.x < z_front + 0.05) / sum(1 for v in front if v.x < z_front + 0.05)
            for v in front:
                t = (hi.x - v.x) / (hi.x - z_front)
                v.y += t * tip.x
                v.z += t * (tip.y - y_front)
                v.x += t * (tip.z - z_front)
            o.data.update()
            K.lathe("lead_in", [(-0.004, 0.026), (0.004, 0.026), (0.007, 0.015), (0.020, 0.013), (0.023, 0.017), (0.027, 0.013), (0.050, 0.010), (0.056, 0.0)], tuple(foot), tuple(n), "rubber", seg=14)
            return [round(c, 2) for c in tip]
    raise SystemExit("no aerial wire found")


# --- nose ----------------------------------------------------------------------------------------

def cheeks(K, meshes, pieces, bounds, skin):
    # keep the front frame's plate, but not the loose wedges that ran back from its corners
    frames = 0
    for o in meshes:
        if "texture" not in material(o):
            continue
        wedges = []
        for comp in pieces(o):
            lo, hi, _ = bounds(o, comp)
            if len(comp) == 112 and -9.7 < lo.x and hi.x < -9.4 and hi.y - lo.y < 0.3:
                frames += 1
                for i in comp:
                    f = o.data.polygons[i]
                    if max(o.data.vertices[v].co.x for v in f.vertices) > -9.59:
                        wedges.append(K.G(f.center))
        if wedges:
            cut(o, lambda c: -9.7 < c.z < -9.4 and any((c - w).length < 1e-5 for w in wedges), [])
    if frames != 2:
        raise SystemExit(f"expected the front frames of two cheek windows, found {frames}")

    steps = (0.0, 0.07, 0.25, 0.45, 0.65, 0.80, 0.89, 1.0)
    zs = [FRONT + (REAR - FRONT) * t for t in steps]
    for s in (-1, 1):
        def on_skin(y, z, lift):
            h = ray(skin, (s * 1.7, y, z), (-s, 0, 0), 1.5)
            if h is None:
                raise SystemExit(f"no skin beside the cheek window at y={y:.2f} z={z:.2f}")
            return s * (abs(h[0].x) + lift)

        rear = [on_skin(y, REAR, 0.002) for y, _ in SIDE]

        def side(k, i):
            y, a = SIDE[k]
            return (s * a + (rear[k] - s * a) * steps[i], y, zs[i])

        last, n = len(SIDE) - 1, len(zs)
        # metal: a border round the side window, and the shelves that close top and bottom
        sheet(K, "cheek_sill", [[side(k, i) for k in (0, 1)] for i in range(n)], "hull")
        sheet(K, "cheek_head", [[side(k, i) for k in (last - 1, last)] for i in range(n)], "hull")
        sheet(K, "cheek_front", [[side(k, i) for k in range(1, last)] for i in (0, 1)], "hull")
        sheet(K, "cheek_rear", [[side(k, i) for k in range(1, last)] for i in (n - 2, n - 1)], "hull")
        sheet(K, "cheek_glass", [[side(k, i) for k in range(1, last)] for i in range(1, n - 1)], "glass")
        panes = []
        for y in (-0.255, -0.20, -0.14, -0.08, -0.02, 0.04, 0.09, 0.125):
            k = next(k for k in range(last) if SIDE[k + 1][0] >= y)
            (y0, a), (y1, b) = SIDE[k], SIDE[k + 1]
            panes.append([(on_skin(y, -9.652, -0.002), y, -9.655), (s * (a + (b - a) * (y - y0) / (y1 - y0) - 0.012), y, -9.616)])
        sheet(K, "cheek_panes", panes, "glass")
        for name, k, sag in (("cheek_belly", 0, -0.030), ("cheek_roof", last, 0.028)):
            rows = []
            for i in range(n):
                y = SIDE[k][0] + sag * math.sin(math.pi * steps[i])
                a, b = Vector(side(k, i)), Vector((on_skin(y, zs[i], -0.004), y, zs[i]))
                rows.append([tuple(a.lerp(b, q)) for q in (0.0, 0.5, 1.0)])
            sheet(K, name, rows, "hull", smooth=35)
        for k in (0, last - 1):
            for i in range(12):
                t = 0.04 + 0.92 * i / 11
                y = (SIDE[k][0] + SIDE[k + 1][0]) / 2
                xf = s * (SIDE[k][1] + SIDE[k + 1][1]) / 2
                xr = (rear[k] + rear[k + 1]) / 2
                screw(K, "cheek_screw", (xf + (xr - xf) * t, y, FRONT + (REAR - FRONT) * t), (s, 0.2 if k else -0.1, 0))
        # the socket in the front pane
        c, d = Vector((s * CHEEK_AT[0], CHEEK_AT[1], CHEEK_AT[2])), Vector((s * CHEEK_DIR[0], CHEEK_DIR[1], CHEEK_DIR[2])).normalized()
        K.lathe("cheek_socket", [(-0.022, 0.0255), (-0.020, 0.033), (-0.006, 0.041), (0.006, 0.041), (0.018, 0.034), (0.022, 0.0255)], tuple(c), tuple(d), "steel", seg=24, caps=False)
        K.lathe("cheek_boot", [(-0.020, 0.0255), (-0.060, 0.030), (-0.066, 0.0255)], tuple(c), tuple(d), "rubber", seg=20, caps=False)


def spline(P, k, closed):
    """k steps between each point and the next along a cubic curve through all of them."""
    n = len(P)
    ends = [P[-1]] + P + P[:2] if closed else [P[0] * 2 - P[1]] + P + [P[-1] * 2 - P[-2]]
    out = []
    for i in range(n if closed else n - 1):
        a, b, c, d = ends[i:i + 4]
        for q in range(k):
            t = q / k
            out.append(b + (c - a) * 0.5 * t + (a * 2 - b * 5 + c * 4 - d) * 0.5 * t * t + (b * 3 - a - c * 3 + d) * 0.5 * t ** 3)
    return out if closed else out + [P[-1]]


def nose_cone(K, meshes, pieces, bounds):
    """Rebuilds the clear nose with a rounder one through the same points, since the model's has
    32 sides, and puts a flat band with screws round its open edge. Returns the new cone."""
    for o in meshes:
        if "transparent" not in material(o):
            continue
        for comp in pieces(o):
            if bounds(o, comp)[0].x > -11.2:
                continue
            V = {tuple(round(c, 4) for c in o.data.vertices[v].co): K.G(o.data.vertices[v].co) for f in comp for v in o.data.polygons[f].vertices}
            V = sorted(V.values(), key=lambda p: p.z)
            tip = min(V, key=lambda p: math.hypot(p.x, p.y + 0.225))
            V.remove(tip)
            if len(V) % 32:
                raise SystemExit(f"the nose cone is not made of rings of 32: {len(V)} points")
            rings = [V[k:k + 32] for k in range(0, len(V), 32)]
            for r in rings:
                my = (min(p.y for p in r) + max(p.y for p in r)) / 2
                r.sort(key=lambda p: math.atan2(p.x, p.y - my))
            around = [spline(r, 4, True) for r in rings]
            n = len(around[0])
            rows = []
            for k in range(n):                               # each from the tip to the open edge
                across = around[0][(k + n // 2) % n]
                rows.append(spline([across, tip] + [r[k] for r in around], 4, False)[4:])
            bm = bmesh.new()
            top = bm.verts.new(K.B(tip))
            grid = [[bm.verts.new(K.B(p)) for p in row[1:]] for row in rows]
            for a, b in zip(grid, grid[1:] + grid[:1]):
                bm.faces.new((top, a[0], b[0]))
                for q in range(len(a) - 1):
                    bm.faces.new((a[q], a[q + 1], b[q + 1], b[q]))
            cone = K.add("nose_cone", bm, "glass", smooth_angle=60)
            gone = {K.G(o.data.polygons[i].center).freeze() for i in comp}
            cut(o, lambda c: c.z < -10.6 and any((c - g).length < 1e-5 for g in gone), [])
            edge = [row[-1] for row in rows]
            mid = (min(p.y for p in edge) + max(p.y for p in edge)) / 2
            fr = []
            for p in edge + edge[:1]:
                r = Vector((p.x, p.y - mid, 0)).normalized()
                fr.append((p + r * 0.001, Vector((0, 0, 1)), r))
            K.sweep("cone_ring", [(-0.030, -0.004), (-0.028, 0.0055), (0.024, 0.0055), (0.028, -0.004)], fr, "hull", caps=False)
            for p, _, r in fr[:-1:2]:
                screw(K, "cone_screw", p + r * 0.0055 + Vector((0, 0, -0.014)), r)
            return cone
    raise SystemExit("no nose cone found")


def circle(n):
    return [math.tau * i / n for i in range(n + 1)]


def astrodome(K, meshes, skin, shell):
    """The navigator's dome for star sights, fitted from late in B-17F production: a shallow cap
    of plexiglass on a low painted fairing. Size and place are from a three-view drawing, good to
    a few percent, and the shape from photographs. The model has plain skin there."""
    at, up = ray(skin, (0, 3, DOME_Z), (0, -1, 0))
    up = Vector((0, abs(up.y), up.z if up.y > 0 else -up.z)).normalized()
    side, aft = Vector((1, 0, 0)), Vector((0, -up.z, up.y))
    rise, rim, turn = 0.030, 0.258, circle(64)               # the flange stands this far off the skin

    def spot(t, r, h=0.0):
        return at + side * (r * math.cos(t)) + aft * (r * math.sin(t)) + up * h

    def drop(p):
        return ray(skin, p + up * 0.3, -up)[0]
    rows = []
    for t in turn:                                           # longer fore and aft than sideways
        far = 0.335 * abs(math.cos(t)) ** 2 + (0.40 if math.sin(t) > 0 else 0.45) * math.sin(t) ** 2
        stand = (spot(t, rim, rise) - drop(spot(t, rim))).dot(up)
        rows.append([drop(spot(t, rim + (far - rim) * q)) + up * (stand * (1 - q) ** 1.7 + 0.0015) for q in (0.0, 0.15, 0.33, 0.55, 0.78, 1.0)])
    sheet(K, "dome_fairing", rows, "hull", smooth=60)        # airframe.gdshader paints it
    fr = [(spot(t, 0.220, rise), (spot(t, 1) - at).normalized(), up) for t in turn]
    K.sweep("dome_flange", [(-0.004, -0.004), (-0.004, 0.0035), (0.034, 0.0035), (0.038, 0.0)], fr, "hull", caps=False)
    for p, o, n in fr[:-1:4]:
        screw(K, "dome_screw", p + o * 0.022 + n * 0.0035, n, 0.0038)
    r, h = 0.224, 0.120                                      # the cap: its base radius and height
    R = (r * r + h * h) / 2 / h
    far = math.asin(r / R)
    K.lathe("dome_glass", [(rise + h - R + R * math.cos(far * (1 - i / 9)), R * math.sin(far * (1 - i / 9)) if i < 9 else 0.0) for i in range(10)], tuple(at), tuple(up), "glass", seg=40, caps=False)

    # inside: a deep ring that the cut stringers end on
    def lining(p):
        got, q = None, p - up * 0.4
        while (h := ray(shell, q, up, 0.6)) is not None:
            got, q = h[0], h[0] + up * 0.001
        return got
    low = [(lining(spot(t, DOME_R + 0.010)) - at).dot(up) for t in turn[:-1]]
    for _ in range(12):                                      # the lining's facets would make it wavy
        low = [(low[i - 1] + 2 * low[i] + low[(i + 1) % len(low)]) / 4 for i in range(len(low))]
    low = [spot(t, 0.216, h - 0.028) for t, h in zip(turn, low + low[:1])]
    # Its top edge tucks in behind the flange.
    sheet(K, "dome_coaming", [[spot(t, 0.2168, rise), spot(t, 0.216, rise - 0.004), p] for t, p in zip(turn, low)], "strut")
    K.sweep("dome_lip", [(-0.002, 0.0), (-0.002, -0.003), (0.022, -0.003), (0.022, 0.0)], [(p, f[1], f[2]) for p, f in zip(low, fr)], "strut", caps=False)
    # Cut behind the coaming. Any closer in, and slivers of the cut skin stand in front of it.
    planes, area = round_planes(at, (side, aft), (DOME_R + 0.005, DOME_R + 0.005), 32), []
    for o in meshes:
        if "texture" in material(o) or "alu" in [m.name for m in o.data.materials]:
            a = cut(o, lambda c: c.y > 0.45 and -9.95 < c.z < -8.40 and abs(c.x) < 0.5, planes)
            if a > 0:
                area.append(round(a, 3))
    return area


def bomb_pane(K, o):
    """The flat pane the bombardier aimed through, tempered glass let into the plexiglass so that
    it didn't distort. From block G-15 it was wide at the top and narrow at the bottom, and
    stopped well short of the metal ring. The model's cone is round all over, so this cuts a
    slice off the cone o and moulds the rest down to the pane's edge."""
    a = math.radians(PANE_TILT)
    top, side = Vector(PANE_TOP), Vector((1, 0, 0))
    down, out = Vector((0, -math.sin(a), math.cos(a))), Vector((0, -math.cos(a), -math.sin(a)))
    cone = BVHTree.FromPolygons([v.co.copy() for v in o.data.vertices], [list(p.vertices) for p in o.data.polygons])
    on = lambda x, s: top + side * x + down * s
    path = K.bend([on(0, 0.080), on(0.155, 0.080), on(0.082, 0.665), on(-0.082, 0.665), on(-0.155, 0.080), on(0, 0.080)], 0.055)
    path = [Vector(p) for p in path]
    pts = []
    for p, q in zip(path, path[1:]):
        m = max(1, round((q - p).length / 0.035))
        pts += [p.lerp(q, i / m) for i in range(m)]
    mid, fr, rows = on(0, 0.36), [], []
    for i in range(len(pts) + 1):
        p, b, c = pts[i % len(pts)], pts[i % len(pts) - 1], pts[(i + 1) % len(pts)]
        w = (c - b).normalized().cross(out).normalized()
        fr.append((p, w if w.dot(p - mid) > 0 else -w, out))
        h = ray(cone, mid, p - mid, 1.0)
        if h is None or (h[0] - mid).length < (p - mid).length + 0.004:
            raise SystemExit(f"the aiming pane doesn't fit in the nose cone near {tuple(round(q, 2) for q in p)}")
        far, row = h[0] + (h[0] - p).normalized() * 0.003, []      # laps under the cone, to leave no gap
        for q in (0.0, 0.12, 0.28, 0.46, 0.64, 0.82, 1.0):
            r = p.lerp(far, q)
            up = ray(cone, r, out, 0.2)                            # how far the cone stood above the flat here
            row.append(r + out * ((up[0] - r).length if up else 0.0) * q * q * (3 - 2 * q))
        rows.append(row)
    sheet(K, "pane_surround", rows, "glass", smooth=80)
    bm = bmesh.new()
    bm.faces.new([bm.verts.new(K.B(p)) for p in pts])
    K.add("aiming_pane", bm, "glass")
    K.sweep("pane_edge", [(-0.007, -0.0025), (-0.007, 0.0025), (0.007, 0.0025), (0.007, -0.0025), (-0.007, -0.0025)], fr, "rubber", caps=False)
    return round(cut(o, lambda c: c.z < -10.60 and c.y < 0.2, [(top, -out)]), 3)


# --- turrets ---------------------------------------------------------------------------------------

def top_slots(K, meshes, pieces, bounds):
    """Slots for the top turret's barrels, through glass and frame, with metal edges. The model
    has this turret facing aft, so its front is toward +z. The edges turn with the turret: the
    game finds them by the node name Turret_top."""
    def is_top(o, comp):
        lo, hi, _ = bounds(o, comp)
        c, size = (lo + hi) / 2, hi - lo
        return ("texture" in material(o) or "transparent" in material(o)) and -6.55 < c.x < -5.5 and c.z > 1.1 and abs(c.y) < 0.55 and max(size) < 1.25
    dome = tree_of(meshes, pieces, is_top)

    def surface(x, e):
        """The outermost point of the dome above a barrel at x, elevated e degrees."""
        a = math.radians(e)
        d, p, far = Vector((0, math.sin(a), math.cos(a))), Vector((x, TOP[1], TOP[2])), None
        while (h := ray(dome, p, d, 0.8)) is not None:
            far, p = h[0], h[0] + d * 0.002
        if far is None:
            raise SystemExit(f"the top turret's dome is missing at x={x:.2f}, {e:.0f} degrees")
        return far
    edge, area = [], 0.0
    r, k = 0.010, 1.7                                        # corner radius, and the same in degrees
    for s in (-1, 1):
        ring = []
        for cx, ce, a0 in ((SLOT_W - r, 89 - k, 0), (r - SLOT_W, 89 - k, 90), (r - SLOT_W, k - 7, 180), (SLOT_W - r, k - 7, 270)):
            for i in range(4):
                a = math.radians(a0 + 30 * i)
                ring.append((s * SLOT_X + cx + r * math.cos(a), ce + k * math.sin(a)))
        ring = [(xa + (xb - xa) * i / m, ea + (eb - ea) * i / m) for (xa, ea), (xb, eb) in zip(ring, ring[1:] + ring[:1])
                for m in (max(1, round(abs(eb - ea) / 5)),) for i in range(m)]
        fr = []
        for i, (x, e) in enumerate(ring):
            p = surface(x, e)
            (xa, ea), (xb, eb) = ring[i - 1], ring[(i + 1) % len(ring)]
            t = (surface(xb, eb) - surface(xa, ea)).normalized()
            n = (surface(x, max(e, -4) + 3) - surface(x, max(e, -4) - 3)).cross(surface(x + 0.012, e) - surface(x - 0.012, e))
            if n.dot(p - Vector((x, TOP[1], TOP[2]))) < 0:
                n = -n
            n = (n - t * n.dot(t)).normalized()
            o = t.cross(n)
            if o.dot(p - surface(s * SLOT_X, min(max(e, 0), 80))) < 0:
                o = -o
            fr.append((p, o, n))
        K.sweep("slot_edge", [(-0.002, -0.014), (-0.002, 0.004), (0.014, 0.004), (0.016, 0.0)], fr + fr[:1], "hull", keep=edge, caps=False)
        for p, o, n in fr[::2]:
            screw(K, "slot_screw", p + n * 0.004 + o * 0.007, n, 0.003, keep=edge)
    for o in meshes:
        if not any(is_top(o, comp) for comp in pieces(o)):
            continue
        for s in (-1, 1):
            x = s * SLOT_X
            area += cut(o, lambda c: abs(c.x) < 0.48 and 1.13 < c.y < 1.72 and TOP[2] - 0.05 < c.z < -5.5 and math.hypot(c.x, c.z - TOP[2]) < 0.50,
                        [((x + SLOT_W, 0, 0), (1, 0, 0)), ((x - SLOT_W, 0, 0), (-1, 0, 0)), ((0, 1.366, 0), (0, -1, 0)), ((0, 0, TOP[2] + 0.004), (0, 0, -1))])
    K.join("Turret_top", edge)
    return round(area, 3)


def top_well(K, meshes, skin, shell):
    """Opens the roof under the top turret and lines the hole down to the ring it turns in. The
    gunner stood with his head and shoulders up in the dome (AN 11-45C-5, figure 4)."""
    area = []
    for o in meshes:
        lined = "alu" in [m.name for m in o.data.materials]
        if lined or "texture" in material(o):
            r = TOP_COAMING if lined else TOP_R
            a = cut(o, lambda c: 0.80 < c.y < 1.30, round_planes((TOP[0], 0, TOP[2]), ((1, 0, 0), (0, 0, 1)), (r, r), 48), ((-r, 0.80, TOP[2] - r), (r, 1.30, TOP[2] + r)))
            if a > 0:
                area.append(round(a, 3))
    rows = []
    for t in circle(64):
        out = Vector((math.cos(t), 0, math.sin(t)))
        low, high, side = (ray(tree, Vector((TOP[0], 3, TOP[2])) + out * r, (0, -1, 0))[0].y for tree, r in ((shell, TOP_COAMING + 0.004), (skin, TOP_R), (skin, TOP_COAMING)))
        rows.append([Vector((TOP[0], y, TOP[2])) + out * r for r, y in ((TOP_COAMING + 0.022, low - 0.003), (TOP_COAMING, low - 0.005), (TOP_COAMING, side - 0.012), (TOP_R + 0.001, high - 0.004))]
                    + [Vector((TOP[0], TOP_RING - 0.005, TOP[2])) + out * TOP_COAMING])
    for r in rows:                      # nothing of the lining may show outside: the skin falls away at the sides
        for q in range(9):
            p = r[2].lerp(r[3], q / 8)
            over = ray(skin, (p.x, 3, p.z), (0, -1, 0))[0].y - p.y
            if over < 0.002:
                raise SystemExit(f"the top turret's coaming comes within {over * 1000:.0f} mm of the outside at x={p.x:.2f}, z={p.z:.2f}")
    sheet(K, "top_flange", [r[:2] for r in rows], "bronze_green")
    sheet(K, "top_coaming", [[r[4], r[2], r[3]] for r in rows], "bronze_green", smooth=30)
    return area


def rounded(corners, step):
    """A closed outline with rounded corners. corners: [((x, z), radius), ...]. Returns
    [(point, outward direction), ...], with points at most step apart on the straights."""
    P, out = [Vector(c) for c, _ in corners], []

    def straight(q, p, d):
        n = math.ceil((p - q).length / step)
        return [(q.lerp(p, k / n), d) for k in range(1, n)]
    for i, (p, (_, r)) in enumerate(zip(P, corners)):
        a, b = (P[i - 1] - p).normalized(), (P[(i + 1) % len(P)] - p).normalized()
        half = a.angle(b) / 2
        c = p + (a + b).normalized() * (r / math.sin(half))
        e, f = ((p + w * (r / math.tan(half)) - c) / r for w in (a, b))
        turn = math.copysign(math.pi - 2 * half, e.x * f.y - e.y * f.x)
        n = math.ceil(abs(turn) * r / 0.005)
        arc = []
        for t in (turn * k / n for k in range(n + 1)):
            d = Vector((e.x * math.cos(t) - e.y * math.sin(t), e.x * math.sin(t) + e.y * math.cos(t)))
            arc.append((c + d * r, d))
        out += (straight(out[-1][0], arc[0][0], arc[0][1]) if out else []) + arc
    return out + straight(out[-1][0], out[0][0], out[0][1])


def pairs(line):
    """Each point of a closed outline with the one after it."""
    return zip(line, line[1:] + line[:1])


def along(line, pitch):
    """Points evenly spaced round a closed outline from rounded()."""
    total = sum((b[0] - a[0]).length for a, b in pairs(line))
    n, run, out = round(total / pitch), 0.0, []
    for (p, d), (q, e) in pairs(line):
        far = (q - p).length
        while len(out) < n and len(out) * total / n <= run + far:
            t = (len(out) * total / n - run) / far if far else 0.0
            out.append((p.lerp(q, t), d.lerp(e, t).normalized()))
        run += far
    return out


def roof_windows(K, meshes, pieces, bounds, skin, shell):
    """The two windows over the pilots. The model's were too small, with square corners and
    nothing round them, so its thin glass looked like holes in the roof. This recuts them, holds
    each pane under a strip outside and in a frame inside, and gathers their curtains aft."""
    old = []
    for o in meshes:
        if "transparent" in material(o):
            for comp in pieces(o):
                lo, hi, _ = bounds(o, comp)                  # Blender's axes: game z, x, y
                if -8.0 < lo.x and hi.x < -7.2 and lo.z > 1.0 and 0.2 < abs(lo.y + hi.y) / 2 < 0.6:
                    old.append((o, comp))
    if len(old) != 2:
        raise SystemExit(f"expected two windows over the pilots, found {len(old)}")
    ids = {(o.name, comp[0]) for o, comp in old}
    panes = tree_of(meshes, pieces, lambda o, comp: (o.name, comp[0]) in ids)

    def top(x, z, trees=(skin, panes)):
        for tree in trees:
            h = ray(tree, (x, 3, z), (0, -1, 0))
            if h is not None and h[0].y > 1.0:
                return h[0].y
        return None

    # The panes lie in the model's faceted roof, blurred by 10 mm to round off its folds
    X0, Z0, STEP = 0.08, -8.07, 0.005
    bell = np.exp(-0.5 * (np.arange(-6, 7) * STEP / 0.010) ** 2)

    def blurred(a):
        for axis in (0, 1):
            a = np.apply_along_axis(np.convolve, axis, a, bell, "same")
        return a
    roof = {}
    for s in (-1, 1):
        h = np.array([[top(s * (X0 + STEP * i), Z0 + STEP * k) or 0.0 for k in range(190)] for i in range(110)])
        roof[s] = blurred(h) / np.maximum(blurred((h > 0).astype(float)), 1e-9)

    def height(s, x, z):
        i, k, g = (x - X0) / STEP, (z - Z0) / STEP, roof[s]
        a, b = int(i), int(k)
        i, k = i - a, k - b
        return float((g[a, b] * (1 - i) + g[a + 1, b] * i) * (1 - k) + (g[a, b + 1] * (1 - i) + g[a + 1, b + 1] * i) * k)

    def spot(s, p, lift=0.0):
        """(point, normal) lift metres off that surface. p: distance from the centreline, and z."""
        e = 0.004
        dx = height(s, p.x + e, p.y) - height(s, p.x - e, p.y)
        dz = height(s, p.x, p.y + e) - height(s, p.x, p.y - e)
        n = Vector((-s * dx, 2 * e, -dz)).normalized()
        return Vector((s * p.x, height(s, p.x, p.y), p.y)) + n * lift, n

    def under(s, p, depth):
        """The point straight below it. The ceiling is 4 cm down, and on a sloping roof a point
        that far off at right angles would no longer be over the same place."""
        return spot(s, p)[0] - Vector((0, depth, 0))

    P, line = [Vector(c) for c, _ in ROOF_PANE], []
    for (p, d), (q, e) in pairs(rounded(ROOF_PANE, 0.035)):
        off = [max(abs(height(s, *(a + b) / 2) - (height(s, *a) + height(s, *b)) / 2) for s in (-1, 1)) for a, b in ((p, q), (p + d * 0.022, q + e * 0.022))]
        n = math.ceil(math.sqrt(max(off) / 0.0002))          # more points where the roof bends under it
        line += [(p.lerp(q, k / n), d.lerp(e, k / n).normalized()) for k in range(n)] if n > 1 else [(p, d)]
    ring, area, glass = line + line[:1], [], 0.0
    worst = max(abs(height(s, q.x, q.y) - top(s * q.x, q.y)) for s in (-1, 1) for p, d in line for q in (p, p + d * 0.015, p + d * 0.030))
    if worst > 0.008:
        raise SystemExit(f"the roof windows would stand {worst * 1000:.0f} mm off the roof")
    for s in (-1, 1):
        # outside: a flat strip over the pane's edge and the skin's
        def strip(p, d):
            """Its inner and outer edge on top, and the way it faces."""
            a, n = spot(s, p, 0.0028)
            q = p + d * 0.030
            return a, Vector((s * q.x, top(s * q.x, q.y), q.y)) + n * 0.0022, n
        rows = []
        for p, d in ring:
            a, b, n = strip(p, d)
            c, q = a.lerp(b, 0.667), p + d * 0.020
            c.y = max(c.y, (top(s * q.x, q.y, (skin,)) or 0.0) + 0.0018)
            rows.append([spot(s, p, 0.0002)[0], a, c, b, b - n * 0.004])
        sheet(K, "roof_strip", rows, "hull", smooth=40)
        for a, b, n in (strip(p, d) for p, d in along(line, 0.055)):
            screw(K, "roof_screw", a.lerp(b, 0.5) + n * 0.0004, n, 0.0040)
        # the pane, a little larger than the opening
        bm = bmesh.new()
        c = sum((p for p, _ in line), Vector((0, 0))) / len(line)
        rings = [[bm.verts.new(K.B(spot(s, c.lerp(p + d * 0.008, t))[0])) for p, d in line] for t in (0.35, 0.6, 0.8, 0.9, 1.0)]
        hub = bm.verts.new(K.B(spot(s, c)[0]))
        for i in range(len(line)):
            j = (i + 1) % len(line)
            bm.faces.new((hub, rings[0][i], rings[0][j]))
            for a, b in zip(rings, rings[1:]):
                bm.faces.new((a[i], a[j], b[j], b[i]))
        pane = K.add("roof_pane", bm, "glass", smooth_angle=60)
        glass = sum(f.area for f in pane.data.polygons)
        # inside: a rubber seal, then a raised frame screwed to the ceiling
        sheet(K, "roof_seal", [[spot(s, p - d * 0.0045, -0.0008)[0], spot(s, p - d * 0.0045, -0.0036)[0], spot(s, p + d * 0.002, -0.0036)[0]] for p, d in ring], "rubber")
        low, lip = [], []                                    # from the pane down to the ceiling: at most, and at the frame's edge
        for p, d in line:
            t = []
            for a in (0.014, 0.018, 0.022, 0.025, 0.028):
                q = p + d * a
                h = ray(shell, (s * q.x, 0.62, q.y), (0, 1, 0), 0.8)
                if h is not None:
                    t.append(spot(s, q)[0].y - h[0].y)
            if h is None:
                raise SystemExit(f"no ceiling beside the roof window at x={s * q.x:.2f} z={q.y:.2f}")
            low.append(max(t))
            lip.append(t[-1])
        even = []                                            # evened out, but never above the ceiling
        for (p, _), t in zip(line, low):
            w = [math.exp(-0.5 * ((p - q).length / 0.025) ** 2) for q, _ in line]
            even.append(max(t - 0.006, sum(x * y for x, y in zip(w, low)) / sum(w)))
        rows = []
        for (p, d), t, e in zip(ring, lip + lip[:1], even + even[:1]):
            section = [(0.0, 0.003), (0.0005, e + 0.007), (0.004, e + 0.010), (0.022, e + 0.010), (0.027, e + 0.007), (0.028, min(t, e) - 0.003)]
            rows.append([under(s, p + d * a, b) for a, b in section])
        sheet(K, "roof_frame", rows, "bronze_green", smooth=50)
        for p, d in along(line, 0.045):
            i = min(range(len(line)), key=lambda k: (line[k][0] - p).length)
            screw(K, "roof_frame_screw", under(s, p + d * 0.013, even[i] + 0.0102), -spot(s, p)[1], 0.0036, m="steel")
        # the curtain: a rail down each side of the window, and the cloth pushed back along them, as
        # in the Pilot Training Manual for the B-17, page 35A. Only the inner rail shows there
        def rail(side, z):
            """The middle of the rail at z, and the ceiling above it and the way that faces. side 0
            is the inner rail."""
            (a, b), d = ((P[0], P[3]), -0.034) if side == 0 else ((P[1], P[2]), 0.034)
            x = s * (a.x + (b.x - a.x) * (z - a.y) / (b.y - a.y) + d)
            h = ray(shell, (x, 0.62, z), (0, 1, 0), 0.8)
            if h is None:
                raise SystemExit(f"no ceiling over the roof curtain's rail at x={x:.2f} z={z:.2f}")
            return Vector((x, h[0].y - 0.0085, z)), h[0], h[1] if h[1].y < 0 else -h[1]
        for side, z0, z1 in ((0, -7.235, -7.935), (1, -7.165, -7.690)):
            run = [rail(side, z0 + (z1 - z0) * i / 14) for i in range(15)]
            K.tube("roof_curtain_rail", [run[0][1]] + [r[0] for r in run] + [run[-1][1]], 0.003, "steel", seg=6)
            for _, at, n in (run[0], run[-1]):
                K.lathe("roof_curtain_foot", [(-0.003, 0.007), (0.0015, 0.007), (0.0025, 0.0055), (0.0025, 0.0)], tuple(at), tuple(n), "bronze_green", seg=12)
        size = [0.8, 1.2, 0.6, 1.0, 1.3, 0.7, 1.1, 0.9]      # of each fold, from the back
        rows, done = [], 0.0
        for i in range(len(size) * 5 + 1):
            big, t = size[min(i // 5, len(size) - 1)], done / sum(size)
            done += big / 5
            turn = 2 * math.pi * i / 5
            a, b = rail(0, -7.250 - 0.095 * t)[0], rail(1, -7.180 - 0.135 * t)[0]
            r = 0.0048 + 0.0012 * big * (0.5 - 0.5 * math.cos(turn))
            hem = [(-r * math.cos(w), r * math.sin(w)) for w in map(math.radians, (110, 40, -40, -110))]      # looped round the rail
            row = [a + Vector((s * x, y, 0)) for x, y in hem]
            for k in range(1, 8):
                u = k / 8
                free = math.sin(math.pi * u)                 # 0 at the rails, 1 midway
                fold = big * (0.5 - 0.5 * math.cos(turn + 0.9 * free * math.sin(6.0 * t + 4.0 * u)))
                p = a.lerp(b, u)
                row.append(p + Vector((0, -r - 0.004 * free - (0.002 + 0.013 * free ** 0.6) * fold, 0.005 * free * math.sin(9.0 * t + 4.0 * u))))
            rows.append(row + [b + Vector((-s * x, y, 0)) for x, y in reversed(hem)])
        sheet(K, "roof_curtain", rows, "canvas_od", smooth=80)
        # and the openings themselves, just outside the clear part
        planes, last = [], None
        for (p, d), (_, e) in pairs(line):
            flat = d.angle(e) < 0.01                         # a straight edge always gets its own plane
            if last is None or d.angle(last) > (0.01 if flat else 0.3):
                q, last = p + d * 0.012, d
                planes.append(((s * q.x, 0, q.y), (s * d.x, 0, d.y)))
        for o in meshes:
            if "texture" in material(o) or "alu" in [m.name for m in o.data.materials]:
                a = cut(o, lambda c: c.y > 0.9, planes, ((s * 0.17, 1.0, -7.97), (s * 0.55, 1.35, -7.25)))
                if a > 0:
                    area.append(round(a, 3))
    gone = {K.G(o.data.polygons[i].center).freeze() for o, comp in old for i in comp}
    for o in {o for o, _ in old}:
        cut(o, lambda c: c.y > 1.0 and any((c - g).length < 1e-5 for g in gone), [])
    return {"cut": area, "pane": round(glass, 3), "fit_mm": round(worst * 1000, 1), "middle": [round(v, 3) for v in spot(1, c)[0]]}


def hatch_half(z):
    """Half the radio hatch's width at z."""
    for (z0, w0), (z1, w1) in zip(HATCH, HATCH[1:]):
        if z <= z1:
            return w0 + (w1 - w0) * (z - z0) / (z1 - z0)
    return HATCH[-1][1]


def radio_hatch(K, meshes, skin, shell):
    """Clears the opening and lines its edge."""
    planes = [((0, 0, HATCH[0][0]), (0, 0, -1)), ((0, 0, HATCH[-1][0]), (0, 0, 1))]
    for s in (-1, 1):
        for (z0, w0), (z1, w1) in zip(HATCH, HATCH[1:]):
            planes.append(((s * w0, 0, z0), (s * (z1 - z0), 0, w0 - w1)))
    area = []
    for o in meshes:
        if "texture" in material(o) or "alu" in [m.name for m in o.data.materials]:
            a = cut(o, lambda c: c.y > 0.88, planes, ((-0.42, 0.88, -1.85), (0.42, 1.40, -1.09)))
            if a > 0:
                area.append(round(a, 3))
    ring = [(w, z) for z, w in HATCH] + [(-w, z) for z, w in reversed(HATCH)]
    path = []
    for (xa, za), (xb, zb) in zip(ring, ring[1:] + ring[:1]):
        n = max(1, round(math.hypot(xb - xa, zb - za) / 0.055))
        path += [(xa + (xb - xa) * i / n, za + (zb - za) * i / n) for i in range(n)]
    outer, inner, rows = [], [], []
    m = len(path)
    for i in range(m + 1):
        (x, z), (xa, za), (xb, zb) = path[i % m], path[i % m - 1], path[(i + 1) % m]
        out = Vector((zb - za, 0, xa - xb)).normalized()
        if out.dot(Vector((x, 0, z + 1.48))) < 0:
            out = -out
        q = Vector((x, 0, z)) + out * 0.022
        a, b = ray(skin, (q.x, 0.55, q.z), (0, 1, 0)), ray(shell, (q.x, 0.55, q.z), (0, 1, 0))
        if a is None or b is None:
            raise SystemExit(f"no roof beside the radio hatch at x={q.x:.2f} z={q.z:.2f}")
        for h, keep, sign in ((a, outer, 1), (b, inner, -1)):
            n = h[1] if h[1].y * sign > 0 else -h[1]
            o = (out - n * out.dot(n)).normalized()
            keep.append((h[0] - o * 0.022, o, n))
        rows.append([outer[-1][0] - out * 0.002, inner[-1][0] - out * 0.002])
    sheet(K, "hatch_coaming", rows, "strut")
    K.sweep("hatch_edge", [(-0.004, -0.004), (-0.004, 0.005), (0.026, 0.005), (0.030, 0.0)], outer, "hull", caps=False)
    K.sweep("hatch_lip", [(-0.004, -0.004), (-0.004, 0.004), (0.022, 0.004), (0.024, 0.0)], inner, "strut", caps=False)
    for p, o, n in outer[:-1]:
        screw(K, "hatch_screw", p + o * 0.013 + n * 0.005, n, 0.004)
    return area


def belly_well(K, meshes, skin, shell):
    """The round opening the ball turret hangs in: skin and cabin floor cut away, a bolted rim,
    a skirt between the two, and a plate inside that hides the gap from the waist."""
    planes = round_planes((BALL[0], 0, BALL[2]), ((1, 0, 0), (0, 0, 1)), (WELL_R, WELL_R), 40)
    area = []
    for o in meshes:
        name = material(o)
        if "texture" in name or "alu" in [m.name for m in o.data.materials]:
            a = cut(o, lambda c: -1.40 < c.y < -0.95, planes, ((-WELL_R, -1.40, BALL[2] - WELL_R), (WELL_R, -0.95, BALL[2] + WELL_R)))
            if a > 0:
                area.append(round(a, 2))
    ring = [(BALL[0] + WELL_R * math.cos(t), BALL[2] + WELL_R * math.sin(t)) for t in (2 * math.pi * i / 40 for i in range(41))]
    low, rows = [], []
    for x, z in ring:
        a, b = ray(skin, (x, -2.6, z), (0, 1, 0)), ray(shell, (x, -2.6, z), (0, 1, 0))
        out = Vector((x - BALL[0], 0, z - BALL[2])).normalized()
        low.append((a[0], out, Vector((0, -1, 0))))
        rows.append([a[0], b[0], Vector((x, -1.022, z)) + out * 0.030])
    K.sweep("well_rim", [(-0.004, -0.004), (-0.004, 0.006), (0.040, 0.006), (0.043, 0.0)], low, "hull", caps=False)
    for p, out, d in low[:-1]:
        screw(K, "well_bolt", p + out * 0.022 + d * 0.006, d, 0.006)
    sheet(K, "well_skirt", rows, "strut")
    seal = [(0.375, -1.108), (0.375, -1.030), (0.383, -1.022)]
    K.lathe("well_lip", [(y - BALL[1], r) for r, y in seal], BALL, "y", "strut", seg=40, caps=False)
    sheet(K, "well_plate", [[Vector((BALL[0], -1.022, BALL[2])) + Vector((x - BALL[0], 0, z - BALL[2])).normalized() * r for r in (0.383, 0.592)] for x, z in ring], "bare")
    return area


def tail_opening(K, meshes, skin):
    """The oval the tail guns sweep, cut through skin and cabin, with a rim to hold the boot."""
    planes = round_planes((TAIL[0], TAIL[1], 0), ((1, 0, 0), (0, 1, 0)), (TAIL_W, TAIL_H), 32)
    area = []
    for o in meshes:
        if "texture" in material(o) or "alu" in [m.name for m in o.data.materials]:
            a = cut(o, lambda c: True, planes + [((0, 0, 10.88), (0, 0, -1))], ((-0.50, TAIL[1] - 0.34, 10.88), (0.50, TAIL[1] + 0.34, 13.0)))
            if a > 0:
                area.append(round(a, 2))
    fr = []
    for i in range(49):
        t = 2 * math.pi * i / 48
        x, y = TAIL[0] + TAIL_W * math.cos(t), TAIL[1] + TAIL_H * math.sin(t)
        h = ray(skin, (x, y, 13.0), (0, 0, -1))
        out = Vector((math.cos(t) * TAIL_H, math.sin(t) * TAIL_W, 0)).normalized()
        n = h[1] if h[1].z > 0 else -h[1]
        fr.append((h[0], (out - n * out.dot(n)).normalized(), n))
    K.sweep("tail_rim", [(-0.006, -0.030), (-0.006, 0.006), (0.026, 0.006), (0.030, 0.0)], fr, "hull", caps=False)
    for p, out, n in fr[:-1]:
        screw(K, "tail_snap", p + out * 0.011 + n * 0.006, n, 0.005)
    # its inner lip, which would mirror the sky inside the dark cabin
    K.sweep("tail_rim_in", [(-0.0070, -0.013), (-0.0070, -0.032), (0.045, -0.034)], fr, "strut", caps=False)
    tail_boot(K, [p - n * 0.012 + out * 0.004 for p, out, n in fr])
    return area


def tail_boot(K, rim):
    """The canvas over the opening: held at the rim, gathered round each barrel. It stretches as
    the guns swing, so each point carries the share of their movement it follows, from 0 at the
    rim to 1 at a barrel, in a second set of texture coordinates. cabin.gdshader does the rest."""
    hold = [q for a, b in zip(rim, rim[1:]) for q in (a, (a + b) / 2)]
    rings, mid = 20, 11.285                                 # about where the skin's own dome came to
    bm, rows, share = bmesh.new(), [], []
    for i in range(rings):
        rho = 1 - i / rings
        row = []
        for j, h in enumerate(hold):
            dx, dy = (h.x - TAIL[0]) * rho, (h.y - TAIL[1]) * rho
            gun = TAIL_GUN if dx > 0 else -TAIL_GUN
            near = math.hypot(dx - gun, dy)
            edge = (1 - rho) * math.hypot(h.x - TAIL[0], h.y - TAIL[1])
            inside = min(1.0, edge / 0.05)
            z = mid + (h.z - mid) * rho ** 2.2
            z += 0.022 * math.exp(-(near / 0.055) ** 2) * inside                 # drawn out along the barrel
            z += 0.0060 * math.sin(math.atan2(dy, dx - gun) * 9) * math.exp(-((near - 0.045) / 0.050) ** 2) * inside
            z += 0.0035 * math.sin(j * math.tau * 15 / len(hold)) * math.exp(-edge / 0.045) * inside    # gathers at the rim
            row.append(bm.verts.new(K.B((TAIL[0] + dx, TAIL[1] + dy, z))))
            share.append(edge / (edge + max(near - 0.036, 0.0)) if edge > 0 else 0.0)
        rows.append(row)
    n = len(hold)
    for p, q in zip(rows, rows[1:]):
        for j in range(n):
            bm.faces.new((p[j], p[(j + 1) % n], q[(j + 1) % n], q[j]))
    bm.faces.new(rows[-1])
    keep = []
    K.add("boot", bm, "canvas_od", keep=keep, smooth_angle=80)
    for s in (-1, 1):
        at = (TAIL[0] + s * TAIL_GUN, TAIL[1], mid)
        K.lathe("sleeve", [(-0.010, 0.056), (0.022, 0.043), (0.055, 0.034), (0.088, 0.030), (0.091, 0.0246)], at, "z", "canvas_od", seg=20, keep=keep, caps=False)
        K.lathe("sleeve_band", [(0.066, 0.0325), (0.066, 0.0345), (0.078, 0.0335), (0.078, 0.0305)], at, "z", "webbing", seg=20, keep=keep, caps=False)
    for ob in keep:
        follow = ob.data.uv_layers.new(name="Follow")
        for l in ob.data.loops:
            follow.data[l.index].uv = (share[l.vertex_index] if ob.name.startswith("boot") else 1.0, 0.0)
    K.join("Boot_tail", keep)


def tail_wheel(K, meshes, skin, shell, axle):
    """Taken from photographs of two B-17Gs and the remains of a third: one curved arm on the
    right side, from the axle up to a knuckle about a third of the wheel's diameter ahead of it,
    and a short collar into the well. The rest of the strut, which folded, is out of sight."""
    ax, ay, az = axle                                        # its centre with the wheel down
    zk = az - 0.23                                           # where the knuckle turns
    hx, z0, z1, r, top = 0.26, az - 0.39, az + 0.37, 0.10, WHEEL_TOP      # the well
    ring = []
    for cx, cz, a0 in ((hx - r, z1 - r, 0), (r - hx, z1 - r, 90), (r - hx, z0 + r, 180), (hx - r, z0 + r, 270)):
        ring += [(cx + r * math.cos(math.radians(a0 + 22.5 * i)), cz + r * math.sin(math.radians(a0 + 22.5 * i))) for i in range(5)]
    sides = list(zip(ring, ring[1:] + ring[:1]))
    planes = [((xa, 0, za), (zb - za, 0, xa - xb)) for (xa, za), (xb, zb) in sides]
    area = []
    for o in meshes:
        if "texture" in material(o) or "alu" in [m.name for m in o.data.materials]:
            a = cut(o, lambda c: abs(c.x) < 0.6 and -1.2 < c.y < -0.62 and z0 - 0.5 < c.z < z1 + 0.5, planes)
            if a > 0:
                area.append(round(a, 2))
    path = []
    for (xa, za), (xb, zb) in sides:
        n = max(1, round(math.hypot(xb - xa, zb - za) / 0.08))
        path += [(xa + (xb - xa) * i / n, za + (zb - za) * i / n) for i in range(n)]
    low, rows = [], []
    m = len(path)
    for i in range(m + 1):
        (x, z), (xa, za), (xb, zb) = path[i % m], path[i % m - 1], path[(i + 1) % m]
        out = Vector((zb - za, 0, xa - xb)).normalized()
        h = ray(skin, (x + out.x * 0.004, -2.0, z + out.z * 0.004), (0, 1, 0))
        n = h[1] if h[1].y < 0 else -h[1]
        low.append((h[0], (out - n * out.dot(n)).normalized(), n))
        rows.append([h[0], Vector((x, (h[0].y + top) / 2, z)), Vector((x, top, z))])
    K.sweep("tail_well_rim", [(-0.006, -0.004), (-0.006, 0.004), (0.024, 0.004), (0.027, 0.0)], low, "hull", caps=False)
    for p, out, n in low[:-1:2]:
        screw(K, "tail_well_screw", p + out * 0.011 + n * 0.004, n, 0.004)
    sheet(K, "tail_well_side", rows, "well")
    K.prism("tail_well_top", ring, "y", top - 0.002, top + 0.002, "well")
    for z in (z0 + 0.16, z1 - 0.16):
        K.box("tail_well_rib", (0.015 - hx, top - 0.040, z - 0.012), (hx - 0.015, top - 0.001, z + 0.012), "well", bevel=0.002)
    K.lathe("tail_collar", [(top, 0.050), (ay + 0.470, 0.050), (ay + 0.462, 0.070), (ay + 0.396, 0.070), (ay + 0.390, 0.046)], (0, 0, zk), "y", "undercarriage", seg=20)

    P = []
    K.lathe("tail_spindle", [(0.394, 0.0), (0.394, 0.040), (0.388, 0.052), (0.380, 0.063), (0.312, 0.063), (0.302, 0.052), (0.302, 0.0)], (0, ay, zk), "y", "undercarriage", seg=20, keep=P)
    K.box("tail_lug", (-0.018, ay + 0.318, zk - 0.100), (0.018, ay + 0.366, zk - 0.045), "undercarriage", bevel=0.006, keep=P)
    arm = smooth([(0.010, ay + 0.345, zk), (0.090, ay + 0.350, zk - 0.010), (0.166, ay + 0.310, zk - 0.004), (0.194, ay + 0.200, zk + 0.050), (0.195, ay + 0.075, zk + 0.165), (0.190, ay, az)])
    K.tube("tail_arm", [tuple(p) for p in arm], [0.043 - 0.009 * i / (len(arm) - 1) for i in range(len(arm))], "undercarriage", seg=14, keep=P)
    K.lathe("tail_axle", [(0.095, 0.030), (0.146, 0.030), (0.152, 0.046), (0.226, 0.046), (0.236, 0.036), (0.236, 0.020), (0.248, 0.018), (0.248, 0.0)], (0, ay, az), "x", "undercarriage", seg=18, keep=P)
    for s in (-1, 1):                                        # a dished cover over each side of the wheel, with its holes
        K.lathe("tail_disc", [(0.103, 0.030), (0.103, 0.062), (0.114, 0.084), (0.114, 0.118), (0.109, 0.127), (0.111, 0.131), (0.121, 0.135), (0.125, 0.142), (0.123, 0.151), (0.111, 0.157)],
                (0, ay, az), (s, 0, 0), "undercarriage", seg=48, keep=P, caps=False)       # its rolled lip closes on the tyre
        for k in range(8):
            a = math.tau * (k + 0.5) / 8
            K.lathe("tail_hole", [(0.1145, 0.013), (0.1145, 0.0)], (0, ay + 0.103 * math.sin(a), az + 0.103 * math.cos(a)), (s, 0, 0), "dark", seg=10, keep=P, caps=False)
    K.lathe("tail_cap", [(0.100, 0.044), (0.120, 0.042), (0.128, 0.030), (0.130, 0.0)], (0, ay, az), (-1, 0, 0), "undercarriage", seg=18, keep=P)
    K.join("Gear_T_arm", P, origin=axle)
    return area


def build(K, meshes, pieces, bounds, tail_axle):
    def big(o, comp):
        lo, hi, _ = bounds(o, comp)
        return "texture" in material(o) and max(hi - lo) >= 1.5
    def fuselage(o, comp):
        lo, hi, _ = bounds(o, comp)
        return "texture" in material(o) and hi.x - lo.x > 3 and hi.y < 1.4 and lo.y > -1.4 and hi.y - lo.y > 1
    cabin = next(o for o in meshes if "alu" in [m.name for m in o.data.materials])
    report = {"wall_points_tucked": tuck(cabin, tree_of(meshes, pieces, fuselage))}
    skin = tree_of(meshes, pieces, big)
    shell = tree_of(meshes, pieces, lambda o, comp: o is cabin)
    report["trimmed_tail_wing_m2"] = trim(meshes, shell)
    report["aerial_to"] = aerial(K, meshes, pieces, bounds, skin)
    report["aiming_pane_m2"] = bomb_pane(K, nose_cone(K, meshes, pieces, bounds))
    report["astrodome_m2"] = astrodome(K, meshes, skin, shell)
    report["roof_windows"] = roof_windows(K, meshes, pieces, bounds, skin, shell)
    if len(report["roof_windows"]["cut"]) != 4:
        raise SystemExit(f"expected to cut the skin and the ceiling on both sides, got {report['roof_windows']}")
    cheeks(K, meshes, pieces, bounds, skin)
    report["top_slots_m2"] = top_slots(K, meshes, pieces, bounds)
    report["top_well_m2"] = top_well(K, meshes, skin, shell)
    report["radio_hatch_m2"] = radio_hatch(K, meshes, skin, shell)
    report["belly_well_m2"] = belly_well(K, meshes, skin, shell)
    report["tail_opening_m2"] = tail_opening(K, meshes, skin)
    report["tail_well_m2"] = tail_wheel(K, meshes, skin, shell, tail_axle)
    for k, n in (("astrodome_m2", 2), ("top_well_m2", 2), ("radio_hatch_m2", 2), ("belly_well_m2", 2), ("tail_opening_m2", 2), ("tail_well_m2", 2)):
        if len(report[k]) != n:
            raise SystemExit(f"{k}: expected to cut the skin and the cabin, got {report[k]}")
    return report
