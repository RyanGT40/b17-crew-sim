# Shading worked out once, when the model is built, and kept at every corner of every face:
#   red     how much of its surroundings that point can see. Creases, undersides and the floor
#           round a crate come out dark
#   green   0 on the narrow bevels along an edge, where paint rubs off first
# cabin.gdshaderinc multiplies the daylight by one, and bares metal with the other. Where a mesh
# has no such colours, both read as 1 and change nothing.
#
# Things that move, or can be taken away, are shaded by themselves: a bottle that is dark
# underneath because of its bracket would look wrong in somebody's hands.
import math

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

FAR = 0.42              # metres: what is further off than this casts no shade
ALONE = ("Item_", "Bomb_", "Door_", "Col_", "Wheel_", "Throttle", "Turret_top_", "Radio_carriage")
RAYS = []
for i in range(30):     # spread over a hemisphere, thicker toward the middle
    r, a = math.sqrt((i + 0.5) / 30), math.pi * (3 - math.sqrt(5)) * i
    RAYS.append((r * math.cos(a), r * math.sin(a), math.sqrt(1 - r * r)))


def fine(ob, step=0.06):
    """Cuts a floor into squares, so that it has somewhere to keep the shade of what stands on it."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for axis in (0, 1):
        lo, hi = min(v.co[axis] for v in bm.verts), max(v.co[axis] for v in bm.verts)
        n = Vector((axis == 0, axis == 1, 0))
        for i in range(math.floor(lo / step) + 1, math.ceil(hi / step)):
            level = [f for f in bm.faces if abs(f.normal.z) > 0.8 and min(v.co[axis] for v in f.verts) < i * step < max(v.co[axis] for v in f.verts)]
            geom = level + list({e for f in level for e in f.edges}) + list({v for f in level for v in f.verts})
            bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-5, plane_co=n * (i * step), plane_no=n)
    bm.to_mesh(ob.data)
    bm.free()


def tree(obs, points=(), faces=()):
    P, F = list(points), [tuple(f) for f in faces]
    for o in obs:
        base, mw = len(P), o.matrix_world
        P += [mw @ v.co for v in o.data.vertices]
        F += [tuple(base + i for i in p.vertices) for p in o.data.polygons]
    return BVHTree.FromPolygons(P, F)


def seen(T, p, n):
    """1 where nothing is near, less where things crowd in."""
    t = n.orthogonal().normalized()
    b = n.cross(t)
    shut = 0.0
    for x, y, z in RAYS:
        d = T.ray_cast(p, t * x + b * y + n * z, FAR)[3]
        if d is not None:
            shut += 1 - d / FAR
    return max(0.12, 1 - 1.15 * shut / len(RAYS))


def edges(me):
    """Which faces are bevels: under 13 mm across, beside a face at least three times as wide, with
    the surface turning 55 degrees or more over them. The sides of a thin tube have no such neighbour."""
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)      # sharp edges are split in some shapes
    out = {}

    def across(f):
        return f.calc_area() / max(max(e.calc_length() for e in f.edges), 1e-6)

    for f in bm.faces:
        wide = across(f)
        if wide > 0.013:
            continue
        turn, beside = 0.0, 0.0
        for e in sorted(f.edges, key=lambda e: -e.calc_length())[:2]:
            for g in e.link_faces:
                if g is not f and (g.calc_center_median() - f.calc_center_median()).dot(f.normal) < 0:
                    turn += f.normal.angle(g.normal, 0.0)
                    beside = max(beside, across(g))
        if beside > 3 * wide and math.radians(55) < turn < math.radians(170):
            c = f.calc_center_median()
            out[tuple(round(q, 4) for q in c)] = True
    bm.free()
    return out


def apply(objects, hull_points, hull_faces):
    bpy.context.view_layer.update()
    obs = [o for o in objects if o.type == "MESH"]
    for o in obs:
        if o.name.startswith("Interior_") and o.data.materials[0].name in ("ply_floor", "mat"):
            fine(o)
    solid = [o for o in obs if o.data.materials[0].name != "marks" and not o.name.startswith(("Door_", "Throttle", "Wheel_", "Col_"))]
    around, own, corners = tree(solid, hull_points, hull_faces), {}, 0
    for o in obs:
        me, mw = o.data, o.matrix_world
        if "Shade" in me.color_attributes:                  # shared with another copy of the same thing
            continue
        T = tree([o]) if o.name.startswith(ALONE) else around
        turn = mw.to_3x3()
        pos = [mw @ v.co for v in me.vertices]
        nrm = [(turn @ n.vector).normalized() for n in me.corner_normals]
        bevels = edges(me) if any(m and m.name not in ("marks",) for m in me.materials) else {}
        colour, memo = [1.0] * (4 * len(me.loops)), {}
        for p in me.polygons:
            c = sum((pos[i] for i in p.vertices), Vector()) / len(p.vertices)
            worn = 0.0 if tuple(round(q, 4) for q in sum((me.vertices[i].co for i in p.vertices), Vector()) / len(p.vertices)) in bevels else 1.0
            for l in p.loop_indices:
                v, n = me.loops[l].vertex_index, nrm[l]
                key = (v, round(n.x, 1), round(n.y, 1), round(n.z, 1))
                if key not in memo:
                    memo[key] = seen(T, pos[v] + (c - pos[v]) * 0.02 + n * 0.003, n)
                colour[l * 4], colour[l * 4 + 1] = memo[key], worn
        layer = me.color_attributes.new("Shade", "FLOAT_COLOR", "CORNER")
        layer.data.foreach_set("color", colour)
        me.color_attributes.active_color = layer
        corners += len(memo)
    return corners
