# Builds models/interior/interior.gltf: the props that fill the B-17's bare cabin.
#
# Everything is made here from primitives, so it is this project's own work (see
# CREDITS.md). Props are fitted to the real inside of the hull by casting rays against
# b17_parts.gltf, and kept clear of the walking corridors (SEGS, read from main.gd).
#
# Output nodes:
#   Interior_<material>   static props, merged per material
#   Bomb_0 .. Bomb_7      the bomb load, in drop order (the game hides them as bombs go)
#   Solid_<name>          empties whose unit cube, as transformed, is a collision box for
#                         a prop that reaches into a walking corridor
#
# blender -b -P tools/blender/build_interior.py -- models/b17/b17_parts.gltf models/interior/interior.gltf
#
# Coordinates below are game aircraft space: x right, y up, -z forward (the nose).
# Blender's are (x, y, z) = (game z, game x, game y).
import json
import math
import os
import re
import shutil
import sys
import tempfile

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

args = sys.argv[sys.argv.index("--") + 1:]
HULL, OUT = args[0], args[1]
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

# --- the walking corridors, from main.gd ---------------------------------------------
src = open(os.path.join(ROOT, "scripts", "main.gd")).read()
block = src[src.index("var SEGS = ["):]
block = block[:block.index("\n]")]
SEGS = [[float(v) for v in m.split(",")] for m in re.findall(r"\[\s*(-?[\d.]+(?:\s*,\s*-?[\d.]+){5})\s*\]", block)]
assert len(SEGS) >= 8, SEGS


def seg(z):
    for s in SEGS:
        if s[0] <= z < s[1]:
            return s
    return SEGS[0] if z < SEGS[0][0] else SEGS[-1]


def floor_at(z):
    s = seg(z)
    return s[2] + (s[3] - s[2]) * min(max((z - s[0]) / (s[1] - s[0]), 0.0), 1.0)


# --- the hull, for raycasts -------------------------------------------------------------
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=HULL)
verts, polys, pmat = [], [], []
for o in bpy.data.objects:
    if o.type != "MESH" or o.name.startswith(("Gear_", "Ctl_")):
        continue
    if any(m and ("guns" in m.name or "engine" in m.name) for m in o.data.materials):
        continue
    base = len(verts)
    mw = o.matrix_world
    verts += [mw @ v.co for v in o.data.vertices]
    for p in o.data.polygons:
        polys.append([base + i for i in p.vertices])
        m = o.data.materials[p.material_index] if o.data.materials else None
        pmat.append(m.name if m else "")
tree = BVHTree.FromPolygons(verts, polys)
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
for m in list(bpy.data.meshes):
    bpy.data.meshes.remove(m)


def B(x, y, z):
    """Game point -> Blender point."""
    return Vector((z, x, y))


def ray(o, d, far=3.0):
    loc, nrm, idx, dist = tree.ray_cast(B(*o), B(*d).normalized(), far)
    if loc is None:
        return None
    return (loc.y, loc.z, loc.x), dist, pmat[idx]


def wall(z, y, side=1.0):
    """|x| of the hull wall at height y, station z, on one side."""
    h = ray((0.0, y, z), (side, 0.0, 0.0))
    return abs(h[0][0]) if h else 1.0


def skin_y(x, z, up, y0=0.0):
    """Height of the skin (or floor) straight above or below (x, y0, z)."""
    h = ray((x, y0, z), (0.0, 1.0 if up else -1.0, 0.0))
    return h[0][1] if h else (1.0 if up else -1.4)


def wall_min(z0, z1, y0, y1, side=1.0):
    """Narrowest wall |x| over a box's z and y range, so its outer edge stays inside."""
    return min(wall(z, y, side) for z in (z0, (z0 + z1) / 2, z1) for y in (y0, (y0 + y1) / 2, y1))


# --- materials ----------------------------------------------------------------------------
MATS = {}


def mat(name, rgb, rough=0.7, metal=0.0):
    if name not in MATS:
        m = bpy.data.materials.new(name)
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
        m.diffuse_color = (*rgb, 1.0)       # what Blender's preview renderer shows
        MATS[name] = m
    return MATS[name]


ZINC = ("zinc_chromate", (0.42, 0.48, 0.22), 0.75)      # interior primer
OD = ("olive_drab", (0.18, 0.19, 0.11), 0.8)
BLACK = ("crinkle_black", (0.035, 0.035, 0.04), 0.55)
DIAL = ("dial_face", (0.72, 0.68, 0.55), 0.4)
YELLOW = ("oxygen_yellow", (0.8, 0.58, 0.06), 0.45, 0.1)
RED = ("extinguisher_red", (0.55, 0.05, 0.04), 0.4, 0.1)
WOOD = ("plywood", (0.42, 0.3, 0.17), 0.85)
CANVAS = ("canvas", (0.36, 0.31, 0.21), 0.95)
STEEL = ("steel", (0.45, 0.45, 0.47), 0.4, 0.8)
BOMB = ("bomb_olive", (0.2, 0.22, 0.13), 0.6, 0.1)
BAND = ("bomb_band", (0.75, 0.6, 0.08), 0.5)
PAPER = ("chart_paper", (0.78, 0.74, 0.62), 0.9)

PARTS = []          # (object, material key) for static props
COLL = bpy.data.collections.new("Interior")
bpy.context.scene.collection.children.link(COLL)


def _obj(name, bm, m):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat(*m))
    ob = bpy.data.objects.new(name, me)
    COLL.objects.link(ob)
    return ob


def box(name, lo, hi, m, bevel=0.008, keep=None):
    """Axis-aligned box between game corners lo and hi."""
    lo, hi = B(*lo), B(*hi)
    size = Vector(abs(a - b) for a, b in zip(hi, lo))
    c = (lo + hi) / 2
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=size, verts=bm.verts)
    bmesh.ops.translate(bm, vec=c, verts=bm.verts)
    if bevel > 0 and min(size) > bevel * 3:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=1, affect="EDGES")
    ob = _obj(name, bm, m)
    (keep if keep is not None else PARTS).append(ob)
    return ob


def cyl(name, c, r, length, axis, m, r2=None, seg=16, keep=None):
    """Cylinder (or cone, with r2) centred at game point c along game axis 'x', 'y' or 'z'."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=r if r2 is None else r2, depth=length)
    rot = {"y": Matrix.Identity(3), "z": Matrix.Rotation(math.pi / 2, 3, "Y"),
           "x": Matrix.Rotation(-math.pi / 2, 3, "X")}[axis]
    bmesh.ops.rotate(bm, verts=bm.verts, matrix=rot)
    bmesh.ops.translate(bm, vec=B(*c), verts=bm.verts)
    ob = _obj(name, bm, m)
    (keep if keep is not None else PARTS).append(ob)
    return ob


SOLIDS = []


def solid(name, lo, hi):
    """A collision box for the walking proxy (game corners)."""
    e = bpy.data.objects.new("Solid_" + name, None)
    a, b = B(*lo), B(*hi)
    e.location = (a + b) / 2
    e.scale = Vector(abs(p - q) for p, q in zip(a, b))
    COLL.objects.link(e)
    SOLIDS.append(e)


def strip(name, zs, half, y, thick, m):
    """A floor plank along z: half(z) half-width, y(z) top surface height."""
    bm = bmesh.new()
    rows = []
    for z in zs:
        h, t = half(z), y(z)
        rows.append([bm.verts.new(B(x, yy, z)) for x, yy in ((-h, t), (h, t), (h, t - thick), (-h, t - thick))])
    for a, b in zip(rows, rows[1:]):
        for i in range(4):
            bm.faces.new((a[i], a[(i + 1) % 4], b[(i + 1) % 4], b[i]))
    bm.faces.new(list(reversed(rows[0])))
    bm.faces.new(rows[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    PARTS.append(_obj(name, bm, m))


def frange(a, b, step):
    out, v = [], a
    while v <= b + 1e-6:
        out.append(round(v, 4))
        v += step
    return out


report = {}

# --- ring frames ----------------------------------------------------------------------------
# Bands on the inside of the skin every 0.5 m, broken where a ray meets glass or something
# inside the cabin, and stopped at the floor (in the bomb bay, at the bay doors).
nframes = 0
for z in frange(-9.5, 10.5, 0.5):
    if abs(z + 6.0) < 0.2:      # top turret ring
        continue
    s = seg(z)
    fl = -1.38 if -5.9 <= z < -4.1 else floor_at(z)
    yc = (fl + s[5]) / 2 if not (-5.9 <= z < -4.1) else 0.0
    pts = []
    for i in range(0, 360, 5):
        a = math.radians(i)
        h = ray((0.0, yc, z), (math.cos(a), math.sin(a), 0.0))
        ok = h is not None and h[1] > 0.3 and h[0][1] > fl + 0.04 and "transparent" not in h[2]
        pts.append((Vector(h[0]), h[1]) if ok else None)
    # A ray that stops well short of its neighbours hit equipment, not the skin: drop it.
    n = len(pts)
    clean = []
    for i, p in enumerate(pts):
        a2, b2 = pts[(i - 3) % n], pts[(i + 3) % n]
        if p is not None and a2 is not None and b2 is not None and p[1] < 0.8 * (a2[1] + b2[1]) / 2:
            p = None
        clean.append(p[0] if p is not None else None)
    pts = clean
    # split into runs of consecutive good points (the list wraps round)
    if all(p is not None for p in pts):
        runs = [pts + [pts[0]]]
    else:
        k = pts.index(None)
        pts = pts[k:] + pts[:k]
        runs, cur = [], []
        for p in pts:
            if p is None:
                if len(cur) > 1:
                    runs.append(cur)
                cur = []
            else:
                cur.append(p)
        if len(cur) > 1:
            runs.append(cur)
    centre = Vector((0.0, yc, z))
    for r, run in enumerate(runs):
        bm = bmesh.new()
        quads = []
        for p in run:
            inward = (centre - p)
            inward.z = 0
            q = p + inward.normalized() * 0.055
            quads.append([bm.verts.new(B(v.x, v.y, z + dz)) for v, dz in ((p, -0.022), (q, -0.022), (q, 0.022), (p, 0.022))])
        for a, b in zip(quads, quads[1:]):
            for i in range(4):
                bm.faces.new((a[i], a[(i + 1) % 4], b[(i + 1) % 4], b[i]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        PARTS.append(_obj(f"frame_{z}_{r}", bm, ZINC))
        nframes += 1
report["frames"] = nframes

# --- nose: navigator and bombardier ---------------------------------------------------------
fl = -1.01
w = wall_min(-9.98, -9.45, -0.33, -0.29, -1)
box("nav_table", (-w + 0.02, -0.33, -9.98), (-0.42, -0.29, -9.45), WOOD)
box("nav_chart", (-w + 0.08, -0.29, -9.9), (-0.5, -0.285, -9.55), PAPER, bevel=0)
box("nav_leg", (-0.47, fl, -9.55), (-0.43, -0.33, -9.51), STEEL)
cyl("nav_lamp", (-w + 0.12, -0.18, -9.88), 0.03, 0.22, "y", BLACK, r2=0.012)
solid("nav_table", (-w, fl, -9.98), (-0.42, -0.29, -9.45))
# Norden bombsight, right of centre so the chin-turret sight looks past it.
sb = max(skin_y(0.32, z, False, -0.6) for z in (-10.72, -10.64)) + 0.02    # the nose floor curves up off the centreline
cyl("sight_stand", (0.28, (sb - 0.72) / 2, -10.68), 0.035, -0.72 - sb, "y", STEEL)
box("sight_body", (0.17, -0.72, -10.84), (0.39, -0.48, -10.54), BLACK)
cyl("sight_eyepiece", (0.28, -0.44, -10.6), 0.03, 0.09, "y", BLACK)
for sd in (-1, 1):
    w = wall_min(-10.25, -9.95, fl + 0.01, fl + 0.24, sd)
    box(f"cheek_ammo_{sd}", (sd * (w - 0.24), fl, -10.25), (sd * (w - 0.02), fl + 0.24, -9.95), OD)
report["nose_wall_at_table"] = round(wall(-9.7, -0.3, -1), 3)

# --- flight deck --------------------------------------------------------------------------------
for i, z in enumerate((-6.5, -6.28)):
    f = floor_at(z)
    w = wall_min(z - 0.1, z + 0.1, f + 0.03, f + 0.58, 1)
    cyl(f"o2_deck_{i}", (w - 0.12, f + 0.27, z), 0.095, 0.48, "y", YELLOW)
    cyl(f"o2_deck_cap_{i}", (w - 0.12, f + 0.54, z), 0.03, 0.07, "y", STEEL)
f = floor_at(-6.45)
w = wall_min(-6.52, -6.38, f + 0.02, f + 0.5, -1)
cyl("extinguisher", (-w + 0.09, f + 0.22, -6.45), 0.065, 0.4, "y", RED)
cyl("extinguisher_neck", (-w + 0.09, f + 0.46, -6.45), 0.02, 0.08, "y", STEEL)
for sd in (-1, 1):
    f = floor_at(-6.0)
    w = wall_min(-6.2, -5.85, f + 0.01, f + 0.3, sd)
    box(f"top_ammo_{sd}", (sd * (w - 0.24), f, -6.2), (sd * (w - 0.02), f + 0.3, -5.85), OD)
    solid(f"top_ammo_{sd}", (sd * (w - 0.24), f, -6.2), (sd * (w - 0.02), f + 0.3, -5.85))

# --- bomb bay: catwalk, racks and the load ---------------------------------------------
zb0, zb1 = -5.9, -4.1
strip("catwalk", frange(zb0, zb1, 0.3), lambda z: 0.12, floor_at, 0.04, WOOD)
for z in frange(zb0 + 0.3, zb1 - 0.3, 0.6):
    box(f"catwalk_strut_{z}", (-0.02, -1.38, z - 0.02), (0.02, floor_at(z) - 0.04, z + 0.02), STEEL)
BOMB_Y = [-0.92, -0.52, -0.12, 0.28]
RACK_X = 0.84
LANE = (-0.28, 0.33)   # centre aisle no solid prop may reach (walk line x 0..0.08, plus 0.25)
BOMB_R = 0.178
bombs = []
for level, y in enumerate(BOMB_Y):
    for sd in (-1, 1):
        w = min(wall(-5.0, y - BOMB_R, sd), wall(-5.0, y + BOMB_R, sd), wall(-5.0, y, sd))
        x = min(0.64, w - BOMB_R - 0.03)
        if x - BOMB_R < 0.34:
            raise SystemExit(f"bomb at y={y} would reach the catwalk (x={x:.2f})")
        bx = sd * x
        parts = []
        zc = -5.0
        cyl("b_body", (bx, y, zc - 0.05), BOMB_R, 0.8, "z", BOMB, keep=parts)
        # cones: r is the forward end, r2 the aft end
        cyl("b_nose", (bx, y, zc - 0.6), 0.05, 0.3, "z", BOMB, r2=BOMB_R, keep=parts)
        cyl("b_band", (bx, y, zc - 0.38), BOMB_R + 0.004, 0.05, "z", BAND, keep=parts)
        cyl("b_tail", (bx, y, zc + 0.48), BOMB_R, 0.26, "z", BOMB, r2=0.07, keep=parts)
        for k in range(4):
            # a thin radial plate, made pointing +x and turned about the bomb's axis
            a = math.pi / 4 + k * math.pi / 2
            fin = box("b_fin", (bx + 0.06, y - 0.004, zc + 0.42), (bx + 0.21, y + 0.004, zc + 0.68),
                      BOMB, bevel=0, keep=parts)
            pivot = B(bx, y, 0.0)
            fin.data.transform(Matrix.Translation(pivot) @ Matrix.Rotation(a, 4, "X") @ Matrix.Translation(-pivot))
        bombs.append((level, sd, parts, bx, y))
        # rack: two posts outboard of the bomb and a shackle arm to each
        for zp in (zb0 + 0.3, zb1 - 0.3):
            xo = min(RACK_X, wall_min(zp - 0.03, zp + 0.03, y + BOMB_R - 0.02, y + BOMB_R + 0.02, sd) - 0.02)
            box(f"shackle_{level}_{sd}_{zp:.1f}", (min(bx, sd * xo), y + BOMB_R - 0.02, zp - 0.03),
                (max(bx, sd * xo), y + BOMB_R + 0.02, zp + 0.03), STEEL, bevel=0)
for sd in (-1, 1):
    for zp in (zb0 + 0.3, zb1 - 0.3):
        xs = sd * RACK_X
        # the post runs between the skin above and below its outer edge
        xe = sd * (RACK_X + 0.03)
        y0 = max(skin_y(xe, zp - 0.04, False), skin_y(xe, zp + 0.04, False)) + 0.01
        y1 = min(skin_y(xe, zp - 0.04, True), skin_y(xe, zp + 0.04, True)) - 0.01
        box(f"rack_post_{sd}_{zp:.1f}", (xs - 0.025, y0, zp - 0.04), (xs + 0.025, y1, zp + 0.04), STEEL)
# Drop order: bottom level first, left then right.
bombs.sort(key=lambda b: (b[0], b[1]))
for i, (level, sd, parts, bx, y) in enumerate(bombs):
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = ob.data.name = f"Bomb_{i}"
report["bombs"] = [[round(b[3], 2), b[4]] for b in bombs]

# --- radio room -----------------------------------------------------------------------------
# The floor here is at the hull's widest point and the walls close in above it, so the
# desk is a little low and reaches 0.32 m from the wall (into the corridor: solid).
fl = -0.11
top = fl + 0.62
w = wall_min(-3.05, -2.15, top - 0.04, top, -1)
dx0, dx1 = -w + 0.02, -w + 0.34
box("radio_desk", (dx0, top - 0.04, -3.05), (dx1, top, -2.15), WOOD)
for zl in (-3.00, -2.20):
    box(f"radio_desk_leg_{zl}", (dx1 - 0.05, fl, zl - 0.02), (dx1 - 0.01, top - 0.04, zl + 0.02), STEEL)
solid("radio_desk", (dx0, fl, -3.05), (dx1, top, -2.15))
rx = -wall_min(-2.85, -2.42, top, top + 0.22, -1) + 0.02      # receiver's back edge
box("receiver", (rx, top, -2.85), (rx + 0.24, top + 0.22, -2.42), BLACK)
cyl("receiver_dial", (rx + 0.245, top + 0.13, -2.62), 0.06, 0.012, "x", DIAL, seg=20)
for k, zk in enumerate((-2.78, -2.48)):
    cyl(f"receiver_knob_{k}", (rx + 0.255, top + 0.05, zk), 0.02, 0.03, "x", BLACK, seg=10)
box("key", (dx1 - 0.12, top, -2.35), (dx1 - 0.02, top + 0.025, -2.27), BLACK)
box("log_book", (dx1 - 0.2, top, -3.00), (dx1 - 0.04, top + 0.02, -2.88), PAPER, bevel=0)
# liaison transmitter on the right, command sets on top of it
w = wall_min(-3.98, -3.33, fl + 0.01, fl + 0.58, 1)
tx0, tx1, ttop = w - 0.34, w - 0.03, fl + 0.58
box("transmitter", (tx0, fl, -3.98), (tx1, ttop, -3.33), BLACK)
for k, yk in enumerate((fl + 0.42, fl + 0.22)):
    cyl(f"transmitter_dial_{k}", (tx0 - 0.005, yk, -3.65), 0.06, 0.012, "x", DIAL, seg=20)
wt = wall_min(-3.95, -3.36, ttop, ttop + 0.19, 1)
for k, (z0, z1) in enumerate(((-3.95, -3.66), (-3.63, -3.36))):
    box(f"command_set_{k}", (wt - 0.27, ttop, z0), (wt - 0.04, ttop + 0.19, z1), BLACK)
    cyl(f"command_dial_{k}", (wt - 0.275, ttop + 0.11, (z0 + z1) / 2), 0.04, 0.01, "x", DIAL, seg=16)
solid("transmitter", (tx0, fl, -3.98), (tx1, ttop + 0.19, -3.33))
w = wall_min(-2.2, -1.85, fl + 0.01, fl + 0.36, 1)
box("tuning_units", (w - 0.28, fl, -2.2), (w - 0.03, fl + 0.36, -1.85), OD)
solid("tuning_units", (w - 0.28, fl, -2.2), (w - 0.03, fl + 0.36, -1.85))
# operator's seat, facing the desk
# pushed in under the desk edge; only its post is solid, so the centre aisle stays clear
sx = dx1 + 0.08
cyl("radio_seat_post", (sx, fl + 0.17, -2.60), 0.025, 0.34, "y", STEEL)
box("radio_seat", (sx - 0.15, fl + 0.34, -2.75), (sx + 0.15, fl + 0.4, -2.45), CANVAS)
box("radio_seat_back", (sx + 0.11, fl + 0.4, -2.73), (sx + 0.15, fl + 0.72, -2.47), CANVAS)
solid("radio_seat_post", (sx - 0.04, fl, -2.64), (sx + 0.04, fl + 0.34, -2.56))
report["radio"] = {"desk_x": [round(dx0, 2), round(dx1, 2)], "seat_x": round(sx, 2), "transmitter_x": [round(tx0, 2), round(tx1, 2)]}

# --- waist ------------------------------------------------------------------------------------
# The deck spans the hull at its own underside, so its edges stay inside the skin.
strip("waist_floor", frange(-0.55, 7.4, 0.25),
      lambda z: max(0.15, min(0.62, wall(z, floor_at(z) - 0.03, 1) - 0.02, wall(z, floor_at(z) - 0.03, -1) - 0.02)),
      floor_at, 0.03, WOOD)
# ball turret support yoke
zt = -0.17
ft = floor_at(zt)
# the ceiling curves down at the sides: the beam sits under the skin at the posts' outer edge
ybeam = min(skin_y(sd * 0.6, z, True) for sd in (-1, 1) for z in (zt - 0.05, zt + 0.05)) - 0.02
for sd in (-1, 1):
    box(f"yoke_post_{sd}", (sd * 0.55 - 0.04, ft, zt - 0.05), (sd * 0.55 + 0.04, ybeam - 0.08, zt + 0.05), STEEL)
    solid(f"yoke_post_{sd}", (sd * 0.55 - 0.04, ft, zt - 0.05), (sd * 0.55 + 0.04, ybeam, zt + 0.05))
box("yoke_beam", (-0.59, ybeam - 0.08, zt - 0.05), (0.59, ybeam, zt + 0.05), STEEL)
cyl("yoke_hub", (0.0, ybeam - 0.15, zt), 0.09, 0.14, "y", STEEL)
report["yoke_beam_y"] = round(ybeam, 2)
# waist gun ammo boxes, forward of each gunner's spot
for sd in (-1, 1):
    z0, z1 = 1.75, 2.2
    f = floor_at(z1)
    w = wall_min(z0, z1, f + 0.01, f + 0.43, sd)
    xi = w - 0.24
    box(f"waist_ammo_{sd}", (sd * xi if sd > 0 else -w + 0.01, f, z0), (sd * (w - 0.01) if sd > 0 else -xi, f + 0.4, z1), OD)
    solid(f"waist_ammo_{sd}", (min(sd * xi, sd * (w - 0.01)), f, z0), (max(sd * xi, sd * (w - 0.01)), f + 0.4, z1))
    box(f"waist_ammo_lid_{sd}", (min(sd * xi, sd * (w - 0.01)) - 0.005, f + 0.4, z0 - 0.005),
        (max(sd * xi, sd * (w - 0.01)) + 0.005, f + 0.43, z1 + 0.005), OD)
# oxygen bottles on the left wall, extinguisher on the right
for i, z in enumerate((0.95, 1.22)):
    w = wall_min(z - 0.1, z + 0.1, -0.29, 0.19, -1)
    cyl(f"o2_waist_{i}", (-w + 0.11, -0.05, z), 0.095, 0.48, "y", YELLOW)
    box(f"o2_strap_{i}", (-w + 0.01, -0.12, z - 0.1), (-w + 0.03, -0.08, z + 0.1), STEEL, bevel=0)
w = wall_min(1.03, 1.17, -0.4, 0.0, 1)
cyl("extinguisher_waist", (w - 0.09, -0.2, 1.1), 0.065, 0.4, "y", RED)
# oxygen line along the left wall from the radio room to the tail
pts = []
for z in frange(-3.9, 9.8, 0.5):
    y = 0.42 if z < 7.4 else 0.55
    if -1.6 <= z < 3.6:
        y = 0.35
    pts.append((-(wall(z, y, -1) - 0.03), y, z))
for a, b in zip(pts, pts[1:]):
    va, vb = Vector(a), Vector(b)
    d = vb - va
    ob = cyl("o2_line", ((va + vb) / 2)[:], 0.012, d.length + 0.01, "z", STEEL, seg=6)
    # turn the segment (made along game z = Blender X) to follow the wall
    c = B(*((va + vb) / 2)[:])
    rot = Vector((1.0, 0.0, 0.0)).rotation_difference(B(*d[:]).normalized()).to_matrix().to_4x4()
    ob.data.transform(Matrix.Translation(c) @ rot @ Matrix.Translation(-c))

# --- rear waist and tail ---------------------------------------------------------------
# The hull narrows aft: put it at the aft-most spot where it fits beside the centre aisle
# and clear of the waist gunners.
fits = []
for z0 in frange(3.3, 7.0, 0.05):
    z1 = z0 + 0.35
    f = floor_at(z1)
    w = wall_min(z0, z1, f + 0.01, f + 0.36, 1)
    if w - 0.34 >= LANE[1] + 0.01:
        fits.append((z0, z1, f, w))
if fits:
    z0, z1, f, w = fits[-1]
    box("toilet", (w - 0.34, f, z0), (w - 0.03, f + 0.34, z1), OD)
    box("toilet_lid", (w - 0.33, f + 0.34, z0 + 0.01), (w - 0.04, f + 0.36, z1 - 0.01), BLACK)
    solid("toilet", (w - 0.34, f, z0), (w - 0.03, f + 0.36, z1))
report["toilet_z"] = round(fits[-1][0], 2) if fits else None
fl = -0.18
for sd in (-1, 1):
    w = wall_min(9.4, 9.9, fl + 0.01, fl + 0.3, sd)
    lo, hi = sorted((sd * 0.36, sd * (w - 0.02)))
    box(f"tail_ammo_{sd}", (lo, fl, 9.4), (hi, fl + 0.3, 9.9), OD)
    box(f"knee_pad_{sd}", (sd * 0.17 - 0.08, fl, 10.42), (sd * 0.17 + 0.08, fl + 0.06, 10.68), CANVAS)
cyl("tail_seat_post", (0.0, fl + 0.15, 10.85), 0.025, 0.3, "y", STEEL)
box("tail_seat", (-0.13, fl + 0.3, 10.75), (0.13, fl + 0.36, 10.98), CANVAS)

# --- check nothing pokes through the skin ---------------------------------------------
# Each prop's vertices must lie inside the hull wall at their own height (frames sit on
# the skin by construction; the catwalk struts and rack posts reach down into the bay).
outside = {}
for ob in PARTS + [o for o in COLL.objects if o.name.startswith("Bomb_")]:
    if ob.name.startswith(("frame_", "catwalk_strut", "o2_line")):
        continue
    bad = 0
    vs = list(ob.data.vertices)
    for v in vs[:: max(1, len(vs) // 60)]:
        g = Vector((v.co.y, v.co.z, v.co.x))
        side = 1.0 if g.x >= 0 else -1.0
        if abs(g.x) < 0.05:
            continue
        if abs(g.x) > wall(g.z, g.y, side) + 0.004:
            bad += 1
    if bad:
        outside[ob.name] = bad
report["outside_hull"] = outside

# --- check the corridors are still walkable ---------------------------------------------
# Besides a wide enough gap, the centre aisle must be clear end to end, so walking
# straight down the cabin never runs into a prop (the crew capsule is 0.25 m in radius).

# Every 5 cm along the cabin: the widest clear gap across the corridor, below head height,
# must fit the crew capsule (0.5 m) with room to spare. Station and exit spots must be clear.
boxes = []
for e in SOLIDS:
    c = Vector((e.location.y, e.location.z, e.location.x))          # back to game axes
    h = Vector((e.scale.y, e.scale.z, e.scale.x)) / 2
    boxes.append((e.name, c - h, c + h))
problems = []
narrowest = (9.0, None)
for z in frange(SEGS[0][0] + 0.05, SEGS[-1][1] - 0.05, 0.05):
    s, f = seg(z), floor_at(z)
    hw = s[4]
    cuts = sorted((max(lo.x, -hw), min(hi.x, hw)) for n, lo, hi in boxes
                  if lo.z - 0.25 < z < hi.z + 0.25 and lo.y < f + 1.2 and hi.y > f + 0.05 and hi.x > -hw and lo.x < hw)
    best, x = 0.0, -hw
    for a, b in cuts:
        best = max(best, a - x)
        x = max(x, b)
    best = max(best, hw - x)
    if best < narrowest[0]:
        narrowest = (best, z)
    if best < 0.6:
        problems.append(f"corridor only {best:.2f} m clear at z={z}")
st = src[src.index("var STATIONS = ["):]
st = st[:st.index("\n]")]
spots = []
for m in re.finditer(r'"name": "([^"]+)", "x": (-?[\d.]+), "z": (-?[\d.]+), "exit": Vector2\((-?[\d.]+), (-?[\d.]+)\)', st):
    spots += [(m.group(1), float(m.group(2)), float(m.group(3))), (m.group(1) + " exit", float(m.group(4)), float(m.group(5)))]
assert len(spots) == 14, spots
for name, x, z in spots:
    for n, lo, hi in boxes:
        if lo.x - 0.25 < x < hi.x + 0.25 and lo.z - 0.25 < z < hi.z + 0.25 and hi.y > floor_at(z) + 0.05:
            problems.append(f"{name} at ({x}, {z}) is inside {n}")
for n, lo, hi in boxes:
    zc = (lo.z + hi.z) / 2
    if hi.x > LANE[0] and lo.x < LANE[1] and lo.y < floor_at(zc) + 1.2 and hi.y > floor_at(zc) + 0.05:
        problems.append(f"{n} reaches the centre aisle (x {lo.x:.2f} to {hi.x:.2f})")
report["narrowest_corridor"] = [round(narrowest[0], 2), narrowest[1]]
if problems:
    raise SystemExit("walkway check failed:\n  " + "\n  ".join(problems))

# --- merge, check, export -------------------------------------------------------------------
groups = {}
for ob in PARTS:
    groups.setdefault(ob.data.materials[0].name, []).append(ob)
for name, obs in groups.items():
    bpy.ops.object.select_all(action="DESELECT")
    for ob in obs:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    if len(obs) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = ob.data.name = "Interior_" + name
tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in COLL.objects if o.type == "MESH")
report["triangles"] = tris
report["solids"] = len(SOLIDS)
report["objects"] = sorted(o.name for o in COLL.objects if o.type == "MESH")
print("INTERIOR " + json.dumps(report))

if OUT.endswith(".blend"):
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(OUT))
else:
    os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT), export_format="GLTF_SEPARATE", use_selection=True,
                              export_apply=True, export_yup=True)
print("WROTE", OUT)
