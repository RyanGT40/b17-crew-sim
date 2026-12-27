# Measures the inside of the fuselage: for stations along its length, casts rays from the
# centreline outward and writes where they hit the skin. Used to fit interior props and
# frames to the walls.
# blender -b -P tools/blender/hull_profile.py -- models/b17/b17_parts.gltf <out.json>
# Output is in game aircraft space: x right, y up, z aft (-z is the nose).
import json
import math
import sys

import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

args = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=args[0])

verts, polys = [], []
for o in bpy.data.objects:
    if o.type != "MESH" or o.name.startswith(("Gear_", "Ctl_")):
        continue
    names = {m.name for m in o.data.materials if m}
    if any("guns" in n or "engine" in n for n in names):
        continue
    base = len(verts)
    mw = o.matrix_world
    verts += [mw @ v.co for v in o.data.vertices]
    polys += [[base + i for i in p.vertices] for p in o.data.polygons]
tree = BVHTree.FromPolygons(verts, polys)


def g2b(x, y, z):   # game -> blender
    return Vector((z, x, y))


ANG = [i * 15 for i in range(24)]   # 0 = right (+x), 90 = up, 180 = left, 270 = down
rows = []
z = -11.0
while z <= 11.6:
    hits = {}
    for cy in (0.0,):
        o = g2b(0.0, cy, z)
        for a in ANG:
            d = g2b(math.cos(math.radians(a)), math.sin(math.radians(a)), 0.0)
            loc, nrm, idx, dist = tree.ray_cast(o, d, 4.0)
            hits[a] = None if loc is None else [round(loc.y, 3), round(loc.z, 3)]
    rows.append({"z": round(z, 2), "hits": hits})
    z += 0.25
with open(args[1], "w") as f:
    json.dump(rows, f)
print("ROWS", len(rows))
