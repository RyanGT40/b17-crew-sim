# Splits every mesh into connected pieces (welding UV seams) and writes one JSON row per
# piece: object, material, triangle count, bounds. Used to find parts by position.
# blender -b -P tools/blender/dump_pieces.py -- <model.gltf> <out.json>
# Coordinates are Blender's: nose at -X, left wing at -Y, up +Z. Game space is
# (x, y, z) = (blender y, blender z, blender x).
import json
import sys
import bpy

args = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=args[0])

rows = []
for o in bpy.data.objects:
    if o.type != "MESH":
        continue
    me = o.data
    mw = o.matrix_world
    co = [mw @ v.co for v in me.vertices]
    key = {}
    rep = []
    for p in co:
        k = (round(p.x, 4), round(p.y, 4), round(p.z, 4))
        rep.append(key.setdefault(k, len(key)))
    par = list(range(len(key)))

    def find(x):
        while par[x] != x:
            par[x] = par[par[x]]
            x = par[x]
        return x

    for poly in me.polygons:
        vs = [rep[i] for i in poly.vertices]
        a = find(vs[0])
        for b in vs[1:]:
            par[find(b)] = a
    acc = {}
    for poly in me.polygons:
        r = find(rep[poly.vertices[0]])
        e = acc.setdefault(r, {"tris": 0, "lo": [1e9] * 3, "hi": [-1e9] * 3, "mat": set()})
        e["tris"] += len(poly.vertices) - 2
        e["mat"].add(poly.material_index)
        for i in poly.vertices:
            p = co[i]
            for k in range(3):
                e["lo"][k] = min(e["lo"][k], p[k])
                e["hi"][k] = max(e["hi"][k], p[k])
    for r, e in acc.items():
        rows.append({
            "obj": o.name,
            "mat": me.materials[min(e["mat"])].name if me.materials else "",
            "root": r,
            "tris": e["tris"],
            "lo": [round(x, 3) for x in e["lo"]],
            "hi": [round(x, 3) for x in e["hi"]],
        })
    print(o.name, len(acc), "pieces")

with open(args[1], "w") as f:
    json.dump(rows, f)
print("PIECES", len(rows))
