# Completes the outside of the aircraft model where its guns come through (called by
# build_parts.py). The original pushes them through solid skin or glass, or leaves a hole:
#
#   cheek windows   had only a front frame standing before an open hole. On the real aircraft
#                   they were closed bulges, so the gun could point nearly straight ahead
#   nose cone       gets the metal ring that held the one-piece moulding
#   top turret      gets slots for its barrels
#   radio hatch     loses the cross-frame that held its panes, and gets a finished edge
#   ball turret     gets a round well in the belly to hang in
#   tail            gets the opening its two guns sweep, and the canvas boot that closed it
#
# It also stops the outside showing inside (the tailplane roots, and places where the coarse
# skin dips through the cabin wall), and moves the aerial off the middle of the radio hatch.
#
# Game aircraft space: x right, y up, -z forward. Blender's (x, y, z) is game (z, x, y).
import math

import bmesh
import bpy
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
TAIL = (0.0, 0.03)                  # x, y of the tail guns' opening
TAIL_W, TAIL_H = 0.325, 0.195       # half its width and height
TAIL_GUN = 0.145                    # its guns' distance from the centreline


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


def cut(o, region, planes, box=None):
    """Removes the part of a mesh inside a convex shape. region(centre) limits which faces are
    looked at, and so does box, two corners that a face must overlap; planes are (point, outward
    normal), all in game space. Shading is kept by carrying the corner normals through the cut.
    Returns the area removed."""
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
    bmesh.ops.delete(bm, geom=todo, context="FACES")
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


def screw(K, name, p, n, r=0.0045, keep=None):
    K.lathe(name, [(0, r), (r * 0.33, r * 0.7), (r * 0.45, 0.0)], tuple(p), tuple(n), "hull", seg=6, keep=keep)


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


def cone_ring(K, meshes, pieces, bounds):
    """A flat band with screws round the open edge of the nose cone."""
    for o in meshes:
        if "transparent" not in material(o):
            continue
        for comp in pieces(o):
            if bounds(o, comp)[0].x > -11.2:
                continue
            count = {}
            for i in comp:
                for e in o.data.polygons[i].edge_keys:
                    k = tuple(sorted(tuple(round(c, 3) for c in o.data.vertices[v].co) for v in e))
                    count[k] = count.get(k, 0) + 1
            pts = {p for k, n in count.items() if n == 1 for p in k}
            my, mz = sum(p[1] for p in pts) / len(pts), sum(p[2] for p in pts) / len(pts)
            loop = [K.G(Vector(p)) for p in sorted(pts, key=lambda p: math.atan2(p[1] - my, p[2] - mz))]
            dense = [q for a, b in zip(loop, loop[1:] + loop[:1]) for q in (a, a.lerp(b, 0.5))]
            fr = []
            for p in dense + dense[:1]:
                r = Vector((p.x, p.y - mz, 0)).normalized()
                fr.append((p + r * 0.001, Vector((0, 0, 1)), r))
            K.sweep("cone_ring", [(-0.030, 0.0), (-0.028, 0.0055), (0.024, 0.0055), (0.028, 0.0)], fr, "hull", caps=False)
            for p, _, r in fr[:-1]:
                screw(K, "cone_screw", p + r * 0.0055 + Vector((0, 0, -0.014)), r)
            return len(loop)
    raise SystemExit("no nose cone found")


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
            a = cut(o, lambda c: abs(c.x) < 0.42 and c.y > 0.88 and -1.85 < c.z < -1.09, planes)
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
            a = cut(o, lambda c: math.hypot(c.x, c.z - BALL[2]) < 0.95 and -1.40 < c.y < -0.95, planes)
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
    sheet(K, "well_plate", [[Vector((BALL[0], -1.022, BALL[2])) + Vector((x - BALL[0], 0, z - BALL[2])).normalized() * r for r in (0.383, 0.592)] for x, z in ring], "strut")
    return area


def tail_opening(K, meshes, skin):
    """The oval the tail guns sweep, cut through skin and cabin, with a rim to hold the boot."""
    planes = round_planes((TAIL[0], TAIL[1], 0), ((1, 0, 0), (0, 1, 0)), (TAIL_W, TAIL_H), 32)
    area = []
    for o in meshes:
        if "texture" in material(o) or "alu" in [m.name for m in o.data.materials]:
            a = cut(o, lambda c: abs(c.x) < 0.50 and abs(c.y - TAIL[1]) < 0.34 and c.z > 10.93, planes)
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


def build(K, meshes, pieces, bounds):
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
    report["cone_ring_points"] = cone_ring(K, meshes, pieces, bounds)
    cheeks(K, meshes, pieces, bounds, skin)
    report["top_slots_m2"] = top_slots(K, meshes, pieces, bounds)
    report["radio_hatch_m2"] = radio_hatch(K, meshes, skin, shell)
    report["belly_well_m2"] = belly_well(K, meshes, skin, shell)
    report["tail_opening_m2"] = tail_opening(K, meshes, skin)
    for k, n in (("radio_hatch_m2", 2), ("belly_well_m2", 2), ("tail_opening_m2", 2)):
        if len(report[k]) != n:
            raise SystemExit(f"{k}: expected to cut the skin and the cabin, got {report[k]}")
    return report
