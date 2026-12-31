# Reworks the aircraft model's cabin shell (called by build_parts.py).
#
# The original shell is one smooth green surface with solid bulkheads. Here it gets:
#   - the bulkheads at both ends of the bomb bay moved 0.30 m aft. The model had the front one
#     0.21 m behind the middle of the top turret, which is 0.46 m in radius. On the real
#     aircraft there was about 0.42 m, and the whole turret turned, columns and all
#   - doorways through the four solid bulkheads, so there is a way from nose to tail
#   - its radio room floor removed. It sat at the hull's widest point, leaving 1.3 m of
#     headroom in the one compartment where a real crew could stand up. build_interior.py
#     lays a new one at RADIO_FLOOR
#   - a finish for each compartment. On the G only the flight deck and the nose's rear
#     bulkhead were lined, in smooth bronze green cotton; everything else was bare
#     aluminium, including the floor round the pilots' feet
#   - texture mapping at real scale, lined up with the stringers (every 10 degrees) and
#     frames (every 0.5 m) that build_interior.py adds
#
# Game aircraft space: x right, y up, -z forward. Blender's (x, y, z) is game (z, x, y).
import math

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

from kit import TILE

RADIO_FLOOR = -0.70
AFT = 0.30                              # how far the bomb bay's bulkheads move
STATION_4 = (-5.81 + AFT, -5.78 + AFT)  # their front and back faces
STATION_5 = (-4.28 + AFT, -4.23 + AFT)

# Doorways: the bulkhead's planes (game z), half width, sill, top, corner radius.
DOORS = {
    "bay_fwd": {"z": STATION_4, "hw": 0.28, "y0": -0.06, "y1": 1.00, "r": 0.20},      # the fuel transfer valves go under this sill
    "bay_aft": {"z": STATION_5, "hw": 0.28, "y0": RADIO_FLOOR + 0.12, "y1": 0.80, "r": 0.20},
    "waist": {"z": (-0.84, -0.80), "hw": 0.30, "y0": RADIO_FLOOR + 0.06, "y1": 0.62, "r": 0.20},
    "tail": {"z": (7.61,), "hw": 0.26, "y0": -0.18, "y1": 0.46, "r": 0.14},
}

# Height of the hull's axis along the cabin; stringers and texture radiate from it.
AXIS = [(-11.3, -0.35), (-8.5, -0.25), (-4.2, -0.12), (-0.8, -0.25), (2.3, -0.20), (5.3, -0.15), (7.6, -0.05), (9.0, 0.20), (11.4, 0.22)]


def axis_y(z):
    if z <= AXIS[0][0]:
        return AXIS[0][1]
    for (a, ya), (b, yb) in zip(AXIS, AXIS[1:]):
        if z <= b:
            return ya + (yb - ya) * (z - a) / (b - a)
    return AXIS[-1][1]


def outline(d, steps=5, grow=0.0):
    """Door outline as a convex polygon of (x, y), anticlockwise seen from the front."""
    hw, y0, y1, r = d["hw"] + grow, d["y0"] - grow, d["y1"] + grow, d["r"] + grow
    pts = [(-hw, y0), (hw, y0)]
    for i in range(steps + 1):
        a = math.pi / 2 * i / steps
        pts.append((hw - r + r * math.cos(a), y1 - r + r * math.sin(a)))
    for i in range(steps + 1):
        a = math.pi / 2 + math.pi / 2 * i / steps
        pts.append((-hw + r + r * math.cos(a), y1 - r + r * math.sin(a)))
    return pts


def game(v):
    return Vector((v.y, v.z, v.x))


def on_gun_plate(co):
    """The square plate the model stands in each waist window to carry its gun (Blender point).
    models/guns brings its own mount."""
    return 2.56 < co.x < 2.79 and -0.06 < co.z < 0.18 and 0.90 < abs(co.y) < 1.10


def _move_bulkheads(bm):
    """Slides the bomb bay's two bulkheads aft, keeping their edges on the hull. The cabin's walls
    have no points of their own in the stretches these cross. Returns how many points moved."""
    tree, moved = BVHTree.FromBMesh(bm), 0

    def reach(x, y0, d):
        return tree.ray_cast(Vector((x, 0, y0)), d, 2.0)[3]
    for v in bm.verts:
        near = min(STATION_4 + STATION_5, key=lambda z: abs(z - AFT - v.co.x))
        if abs(near - AFT - v.co.x) > 0.012:
            continue
        side = -1 if near in (STATION_4[0], STATION_5[0]) else 1        # the room this face looks into
        y0 = axis_y(v.co.x)
        d = Vector((0, v.co.y, v.co.z - y0))
        r = d.length
        was, now = reach(v.co.x + side * 0.02, y0, d.normalized()), reach(v.co.x + AFT, y0, d.normalized())
        k = now / r if was and now and abs(was - r) < 0.02 else 1.0       # on the hull's wall, or somewhere inside it
        v.co = Vector((v.co.x + AFT, v.co.y * k, y0 + (v.co.z - y0) * k))
        moved += 1
    return moved


def _cut_door(bm, z, pts):
    """Cuts a convex hole in the flat bulkhead at game z. Returns the area removed."""
    def wall():
        return [f for f in bm.faces if abs(f.normal.x) > 0.9 and abs(f.calc_center_median().x - z) < 0.012]

    n = len(pts)
    for (ax, ay), (bx, by) in zip(pts, pts[1:] + pts[:1]):
        fs = wall()
        geom = fs + list({e for f in fs for e in f.edges}) + list({v for f in fs for v in f.verts})
        nx, ny = by - ay, -(bx - ax)
        if math.hypot(nx, ny) < 1e-6:
            continue
        bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-5, plane_co=Vector((z, ax, ay)), plane_no=Vector((0, nx, ny)).normalized())
    gone = []
    for f in wall():
        c = f.calc_center_median()
        if all((bx - ax) * (c.z - ay) - (by - ay) * (c.y - ax) > -1e-6 for (ax, ay), (bx, by) in zip(pts, pts[1:] + pts[:1])):
            gone.append(f)
    area = sum(f.calc_area() for f in gone)
    bmesh.ops.delete(bm, geom=gone, context="FACES")
    return area


def _finish(c, n):
    """Material for a face of the shell, from its centre and normal (game space)."""
    wall, level = abs(n.z) > 0.75, abs(n.y) > 0.9
    if c.z < -8.47:                                             # nose
        if level and c.y < -0.9:
            return "ply_floor"
        return "lining" if wall and c.z > -8.6 else "alu"
    if c.z < STATION_4[0] + 0.01:                               # flight deck, and the crawlway below it
        if level and n.y > 0 and (-1.02 < c.y < -0.3) and abs(c.x) < 1.09:
            return "ply_floor"
        if c.y < -0.33 or (level and c.y < 0.0) or (wall and c.y < -0.05 and -7.4 < c.z < -6.6):
            return "alu_plain"
        if wall or c.y > 0.70 or abs(c.x) < 0.3:
            return "bronze_green"
        return "lining"
    if c.z > 7.62 and level and n.y > 0 and c.y < 0:            # tail crawlway floor
        return "ply_floor"
    return "alu_plain" if wall or c.z > 7.62 else "alu"


def _map(f, uv, name, n):
    """Real-scale texture coordinates for one face."""
    gs = [game(l.vert.co) for l in f.loops]
    c = sum(gs, Vector()) / len(gs)
    tile = TILE.get({"alu": "skin", "alu_plain": "skin", "lining": "fabric", "ply_floor": "deck", "bronze_green": "paint"}[name], 1.0)
    if name in ("alu", "alu_plain", "lining") and abs(n.z) < 0.75:
        # round the hull: u along the cabin, v round it (0 at the top). The left wall is turned
        # end for end, so that the mill stamps read upright from inside on both
        def turn(g):
            return math.atan2(g.x, g.y - axis_y(g.z))
        mid = turn(c)
        for l, g in zip(f.loops, gs):
            a = turn(g)
            while a - mid > math.pi:
                a -= 2 * math.pi
            while a - mid < -math.pi:
                a += 2 * math.pi
            s = 1.0 if mid >= 0 else -1.0
            l[uv].uv = (s * g.z, -s * a / math.radians(60)) if name != "lining" else (g.z, -a * 1.1)
    elif abs(n.z) >= 0.75:                                      # bulkheads: stiffeners run up and down
        s = 1.0 if n.z > 0 else -1.0
        for l, g in zip(f.loops, gs):
            l[uv].uv = (g.y / tile, -s * g.x / tile)
    elif abs(n.y) >= 0.75:
        for l, g in zip(f.loops, gs):
            l[uv].uv = (g.z / tile, g.x / tile)
    else:
        for l, g in zip(f.loops, gs):
            l[uv].uv = (g.z / tile, g.y / tile)


def repaint(objects, kit):
    """The pilots' seats and the control stand come with a 256-pixel sheet and a flat emerald green.
    Gives both the flight deck's own paint, at its real scale."""
    done = {}
    for ob in objects:
        names = [m.name for m in ob.data.materials if m]
        seat = any("seat" in n for n in names)
        if not seat and names != ["DefaultWhite"]:
            continue
        me = ob.data
        uv = me.uv_layers[0].data
        if not seat:
            image = next(n.image for n in me.materials[0].node_tree.nodes if n.type == "TEX_IMAGE")
            w, h = image.size
            px = image.pixels[:]
        chosen = []
        for f in me.polygons:
            if not seat:
                c = game(f.center)
                if not (abs(c.x) < 0.16 and -0.10 < c.y < 0.47 and -7.84 < c.z < -7.48):
                    continue
                u, v = (sum(uv[l].uv[i] for l in f.loop_indices) / len(f.loop_indices) for i in (0, 1))
                r, g, b = px[4 * (int(v % 1.0 * h) % h * w + int(u % 1.0 * w) % w):][:3]
                if g < 1.15 * max(r, b):                    # levers and knobs
                    continue
            chosen.append(f)
        if not chosen:
            continue
        me.materials.append(kit.mat("bronze_green"))
        for f in chosen:
            f.material_index = 0 if seat else len(me.materials) - 1
            n = game(f.normal)
            k = max(range(3), key=lambda i: abs(n[i]))
            a, b = [i for i in (2, 1, 0) if i != k]
            for l in f.loop_indices:
                g = game(me.vertices[me.loops[l].vertex_index].co)
                uv[l].uv = (g[a] / TILE["paint"], g[b] / TILE["paint"])
        if seat:
            me.materials.pop(index=0)
        done["seats" if seat else "stand"] = done.get("seats" if seat else "stand", 0) + len(chosen)
    if set(done) != {"seats", "stand"}:
        raise SystemExit(f"expected to repaint the seats and the control stand, found {done}")
    return done


def rework(ob, kit):
    """Rebuilds the cabin mesh `ob` in place. Returns a short report."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=2e-4)
    bm.normal_update()
    report = {}

    floor = [f for f in bm.faces if abs(f.normal.z) > 0.9 and STATION_5[1] - AFT - 0.02 < f.calc_center_median().x < -0.83 and -0.14 < f.calc_center_median().z < -0.08]
    report["radio_floor_removed_m2"] = round(sum(f.calc_area() for f in floor), 2)
    bmesh.ops.delete(bm, geom=floor, context="FACES")
    report["bulkhead_points_moved"] = _move_bulkheads(bm)      # after the floor, which its rays would hit
    bm.normal_update()
    plate = [f for f in bm.faces if all(on_gun_plate(v.co) for v in f.verts)]
    if len(plate) != 28:
        raise SystemExit(f"expected 28 faces in the waist gun plates, found {len(plate)}")
    bmesh.ops.delete(bm, geom=plate, context="FACES")

    for name, d in DOORS.items():
        for z in d["z"]:
            a = _cut_door(bm, z, outline(d))
            want = sum(p[0] * q[1] - q[0] * p[1] for p, q in zip(outline(d), outline(d)[1:] + outline(d)[:1])) / 2
            if abs(a - want) > 0.03 * want:
                raise SystemExit(f"doorway {name} at z={z}: cut {a:.3f} m2, expected {want:.3f}")
        report["door_" + name] = round(a, 2)

    bm.normal_update()
    uv = bm.loops.layers.uv.verify()
    slots = {}
    for f in bm.faces:
        n = game(f.normal)
        name = _finish(game(f.calc_center_median()), n)
        f.material_index = slots.setdefault(name, len(slots))
        f.smooth = True
        _map(f, uv, name, n)
    for e in bm.edges:
        e.smooth = len(e.link_faces) == 2 and e.calc_face_angle(math.pi) < math.radians(32) \
            and e.link_faces[0].material_index == e.link_faces[1].material_index
    me = bpy.data.meshes.new(ob.data.name)
    bm.to_mesh(me)
    bm.free()
    for extra in ("custom_normal",):
        if extra in me.attributes:
            me.attributes.remove(me.attributes[extra])
    for name in slots:
        me.materials.append(kit.mat(name))
    ob.data = me
    report["finishes"] = sorted(slots)
    return report
