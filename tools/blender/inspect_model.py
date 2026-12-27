# Prints what is inside a glTF: objects, materials, vertex counts, bounds.
# blender -b -P tools/blender/inspect_model.py -- models/b17/scene.gltf
import sys
import bpy
from mathutils import Vector

path = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=path)

for o in bpy.data.objects:
    line = f"{o.type:6} {o.name!r} parent={o.parent.name if o.parent else None!r}"
    if o.type == "MESH":
        me = o.data
        pts = [o.matrix_world @ Vector(c) for c in o.bound_box]
        lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
        hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
        line += f" verts={len(me.vertices)} tris~{sum(len(p.vertices) - 2 for p in me.polygons)}"
        line += f" mats={[m.name for m in me.materials]}"
        line += f" lo={tuple(round(x, 2) for x in lo)} hi={tuple(round(x, 2) for x in hi)}"
    print(line)

print("\nMATERIALS")
for m in bpy.data.materials:
    imgs = [n.image.name for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image] if m.use_nodes else []
    print(f"  {m.name!r} images={imgs}")
print("\nIMAGES")
for i in bpy.data.images:
    print(f"  {i.name!r} {tuple(i.size)}")
