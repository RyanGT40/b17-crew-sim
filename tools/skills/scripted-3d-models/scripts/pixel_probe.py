# What does a pixel in a game render show? Casts rays from the same camera into the same models.
#
#   blender -b -P pixel_probe.py -- view.json model.gltf [more.gltf ...]
#
# view.json: {"eye": [x,y,z], "to": [x,y,z], "fov": vertical degrees, "size": [w,h],
#             "pixels": [[px,py], ...]}
# Points are in glTF space (y up), which is also Godot's when the model is placed unrotated.
# Prints, for each pixel, the first three surfaces: object, material and point. "open air" as the
# first entry means a real hole. A deeper look is needed only when the first hit is a surprise.
import json
import math
import sys

import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

args = sys.argv[sys.argv.index("--") + 1:]
view = json.load(open(args[0]))
bpy.ops.wm.read_factory_settings(use_empty=True)
for path in args[1:]:
    bpy.ops.import_scene.gltf(filepath=path)
bpy.context.view_layer.update()

verts, faces, names = [], [], []
for o in bpy.data.objects:
    if o.type != "MESH":
        continue
    base = len(verts)
    verts += [o.matrix_world @ v.co for v in o.data.vertices]
    for p in o.data.polygons:
        faces.append([base + i for i in p.vertices])
        m = o.data.materials[p.material_index] if o.data.materials else None
        names.append(o.name + ":" + (m.name if m else "-"))
tree = BVHTree.FromPolygons(verts, faces)


def to_blender(v):
    return Vector((v[0], -v[2], v[1]))


eye, to = Vector(view["eye"]), Vector(view["to"])
fwd = (to - eye).normalized()
right = fwd.cross(Vector((0, 1, 0))).normalized()
up = right.cross(fwd)
w, h = view["size"]
t = math.tan(math.radians(view["fov"]) / 2)
for px, py in view["pixels"]:
    d = fwd + right * ((px + 0.5) / w * 2 - 1) * t * w / h + up * (1 - (py + 0.5) / h * 2) * t
    o, d, out = to_blender(eye), to_blender(d).normalized(), []
    for _ in range(3):
        loc, _, i, _ = tree.ray_cast(o, d)
        if loc is None:
            out.append("open air")
            break
        out.append("%s at (%.2f, %.2f, %.2f)" % (names[i], loc.x, loc.z, -loc.y))
        o = loc + d * 1e-4
    print("PIXEL", (px, py), " > ".join(out))
