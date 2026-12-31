# Builds models/b17/b17_parts.gltf from helijah's B-17G (models/b17/scene.gltf, CC BY 4.0).
#
# The source is one static model split only by material. This script cuts the moving
# parts out into their own named nodes, each with its origin on its pivot, so the game
# can move them without guessing:
#
#   Gear_L_leg / Gear_R_leg     wheel + oleo strut, origin at the strut's top pivot
#   Gear_L_drag / Gear_R_drag   drag brace, origin at its nacelle end
#   Gear_L_link / Gear_R_link   knee-to-axle link, origin at its axle end
#   Gear_L_knee / Gear_R_knee   empty at the knee joint (drag and link meet here)
#   Gear_T, Gear_T_arm          tail wheel, and the arm that holds it (airframe.py); origin at the wheel's centre
#   Ctl_aileron_L/R, Ctl_flap_L/R, Ctl_elevator_L/R, Ctl_rudder
#                               control surfaces, origin on the hinge line, local +X
#                               along the hinge (outboard, or up for the rudder)
#   Turret_top                  metal edges of the top turret's gun slots; turns with it
#   Boot_tail                   canvas round the tail guns; its shader stretches it as they swing
#   Panel_*                     pilots' instruments, with a single sheet for all the live dials
#   Airframe_*                  everything else (the game still splits the chin and top
#                               turret housings and the propellers out of these by
#                               material and position)
#
# It also reworks the cabin shell (cabin.py: doorways, floors, finishes), and removes the
# parts that models/guns replaces: every gun, and the ball turret, which was a glass
# sphere with ribs. The waist window panes go too: this aircraft, a G-45-BO, had open ones.
# airframe.py then opens the skin where the guns come through, and closes the cheek windows.
#
# Optional: DECIMATE=0.25 reduces the very dense radial engines to that ratio.
#
# blender -b -P tools/blender/build_parts.py -- models/b17/scene.gltf models/b17/b17_parts.gltf
#
# Blender axes: nose at -X, left wing at -Y, up +Z. Game aircraft space is
# (x, y, z) = (blender y, blender z, blender x).
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import airframe
import cabin
import instruments
from kit import Kit, dress

args = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = args[0], args[1]
DECIMATE = float(os.environ.get("DECIMATE", "0"))

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)

# Bake every transform into the meshes so everything is in one space, then drop the empties.
meshes = [o for o in bpy.data.objects if o.type == "MESH"]
for o in meshes:
    mw = o.matrix_world.copy()
    o.parent = None
    o.data.transform(mw)
    o.matrix_world = Matrix.Identity(4)
for o in list(bpy.data.objects):
    if o.type == "EMPTY":
        bpy.data.objects.remove(o)


def pieces(o):
    """Connected pieces of a mesh, welding split vertices. Returns lists of face indices."""
    me = o.data
    key, rep = {}, []
    for v in me.vertices:
        k = (round(v.co.x, 4), round(v.co.y, 4), round(v.co.z, 4))
        rep.append(key.setdefault(k, len(key)))
    par = list(range(len(key)))

    def find(x):
        while par[x] != x:
            par[x] = par[par[x]]
            x = par[x]
        return x

    for p in me.polygons:
        a = find(rep[p.vertices[0]])
        for i in p.vertices[1:]:
            par[find(rep[i])] = a
    out = {}
    for p in me.polygons:
        out.setdefault(find(rep[p.vertices[0]]), []).append(p.index)
    return list(out.values())


def bounds(o, faces):
    vs = {i for f in faces for i in o.data.polygons[f].vertices}
    co = [o.data.vertices[i].co for i in vs]
    lo = Vector((min(c.x for c in co), min(c.y for c in co), min(c.z for c in co)))
    hi = Vector((max(c.x for c in co), max(c.y for c in co), max(c.z for c in co)))
    return lo, hi, co


def near(a, b, tol=0.03):
    return all(abs(x - y) < tol for x, y in zip(a, b))


def label(o, faces):
    """Which moving part a piece belongs to, by its bounds. Signatures are measured
    from this model with tools/blender/dump_pieces.py."""
    mat = o.data.materials[o.data.polygons[faces[0]].material_index].name if o.data.materials else ""
    if "texture" not in mat:
        return ""
    lo, hi, _ = bounds(o, faces)
    n = sum(len(o.data.polygons[f].vertices) - 2 for f in faces)
    s = "L" if (lo.y + hi.y) < 0 else "R"
    ay = (abs(lo.y), abs(hi.y))
    lo_ay, hi_ay = min(ay), max(ay)
    # Main gear: wheel, strut, drag brace and link, under the inboard nacelles.
    if -7.4 < lo.x and hi.x < -4.4 and 2.6 < lo_ay and hi_ay < 3.5 and lo.z < -1.55:
        if n == 1600:
            return f"Gear_{s}_leg"        # wheel
        if near((lo.x, lo.z, hi.x, hi.z), (-5.549, -2.518, -4.634, -0.715)):
            return f"Gear_{s}_leg"        # oleo strut
        if near((lo.x, lo.z, hi.x, hi.z), (-7.292, -1.719, -6.193, -0.626)):
            return f"Gear_{s}_drag"
        if near((lo.x, lo.z, hi.x, hi.z), (-6.243, -2.445, -5.429, -1.666)):
            return f"Gear_{s}_link"
    if n == 1600 and 5.5 < lo.x < 6.5 and abs(lo.y + hi.y) < 0.05:
        return "Gear_T"
    if o.name == "Object_43":
        if n == 146 and lo_ay > 8.5:
            return f"Ctl_aileron_{s}"
        if n == 24 and near((lo.x, hi.x, lo_ay, hi_ay), (-2.211, -0.687, 1.433, 8.811)):
            return f"Ctl_flap_{s}"
        if n == 336 and lo.x > 5.5:
            return f"Ctl_elevator_{s}"   # whole tailplane; the elevator is cut out below
        if n == 182 and lo.x > 8.5:
            return "Ctl_rudder"
    return ""


def replaced(o, faces):
    """Pieces that models/guns/guns.gltf replaces: all the guns, and the ball turret."""
    mat = o.data.materials[o.data.polygons[faces[0]].material_index].name if o.data.materials else ""
    if "guns" in mat:
        return "guns"
    if "texture" in mat or "transparent" in mat:
        lo, hi, _ = bounds(o, faces)
        c, size = (lo + hi) / 2, hi - lo
        if -0.8 < c.x < 0.45 and c.z < -1.05 and abs(c.y) < 0.65 and max(size) < 1.25:
            return "ball"
        if "transparent" in mat and 2.1 < c.x < 3.3 and abs(c.y) > 0.5:
            return "waist glass"        # the waist was open until the staggered windows of the G-50-BO
        if "transparent" in mat and -1.9 < c.x < -1.0 and abs(c.y) < 0.45 and c.z > 0.9:
            return "hatch glass"        # the radio hatch came off to use its gun
    return ""


removed = {}
for o in list(meshes):
    drop = []
    for faces in pieces(o):
        why = replaced(o, faces)
        if why:
            drop += faces
            removed[why] = removed.get(why, 0) + 1
            continue
        if "interior" not in o.data.materials[0].name:      # cabin.py does the inside of these
            plate = [f for f in faces if all(cabin.on_gun_plate(o.data.vertices[i].co) for i in o.data.polygons[f].vertices)]
            drop += plate
            if plate:
                removed["faces of waist gun plates"] = removed.get("faces of waist gun plates", 0) + len(plate)
    if drop:
        gone = set(drop)
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bm.faces.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index in gone], context="FACES")
        bm.to_mesh(o.data)
        bm.free()
        if not o.data.polygons:
            meshes.remove(o)
            bpy.data.objects.remove(o)
print("REMOVED " + json.dumps(removed))
if removed.get("ball", 0) < 10 or removed.get("guns", 0) < 40:
    raise SystemExit(f"expected to find the guns and the ball turret, got {removed}")

# Cut labelled pieces out of every mesh into per-label meshes.
parts = {}     # label -> list of bmesh-able mesh copies
for o in meshes:
    labs = {}
    for faces in pieces(o):
        lab = label(o, faces)
        if lab:
            labs.setdefault(lab, []).extend(faces)
    for lab, faces in labs.items():
        keep = set(faces)
        dup = o.copy()
        dup.data = o.data.copy()
        dup.name = lab
        bpy.context.scene.collection.objects.link(dup)
        bm = bmesh.new()
        bm.from_mesh(dup.data)
        bm.faces.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index not in keep], context="FACES")
        bm.to_mesh(dup.data)
        bm.free()
        parts.setdefault(lab, []).append(dup)
    if labs:
        cut = {f for faces in labs.values() for f in faces}
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bm.faces.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index in cut], context="FACES")
        bm.to_mesh(o.data)
        bm.free()

# Join each part's pieces (they can come from different source meshes / materials).
objs = {}
for lab, lst in parts.items():
    bpy.ops.object.select_all(action="DESELECT")
    for d in lst:
        d.select_set(True)
    bpy.context.view_layer.objects.active = lst[0]
    if len(lst) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = lab
    ob.data.name = lab
    objs[lab] = ob



def split_faces(ob, test, new_name):
    """Moves the faces of `ob` whose vertices all pass `test(co)` into a new object."""
    me = ob.data
    sel = {p.index for p in me.polygons if all(test(me.vertices[i].co) for i in p.vertices)}
    dup = ob.copy()
    dup.data = me.copy()
    dup.name = dup.data.name = new_name
    bpy.context.scene.collection.objects.link(dup)
    for target, drop in ((dup, lambda i: i not in sel), (ob, lambda i: i in sel)):
        bm = bmesh.new()
        bm.from_mesh(target.data)
        bm.faces.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if drop(f.index)], context="FACES")
        bm.to_mesh(target.data)
        bm.free()
    return dup, len(sel)


# The tailplane comes as one piece. The elevator is the part aft of the hinge loop
# (x ~ 7.94) between the root gap and the tip cap (|y| 0.67 to 5.61); the mesh has edge
# loops on all three lines, so no face is cut.
for s in "LR":
    tail = objs.pop(f"Ctl_elevator_{s}")
    tail.name = tail.data.name = f"tailplane_{s}"   # gets the Airframe_ prefix below
    meshes.append(tail)
    elev, n = split_faces(tail, lambda c: c.x > 7.90 and 0.66 < abs(c.y) < 5.62, f"Ctl_elevator_{s}")
    straddle = sum(1 for p in tail.data.polygons
                   if 0.7 < abs(p.center.y) < 5.6 and min(tail.data.vertices[i].co.x for i in p.vertices) < 7.85
                   and max(tail.data.vertices[i].co.x for i in p.vertices) > 8.0)
    print(f"elevator {s}: {n} faces, {straddle} faces straddle the hinge")
    objs[elev.name] = elev

expected = {f"Gear_{s}_{p}" for s in "LR" for p in ("leg", "drag", "link")} | {"Gear_T"} | {
    f"Ctl_{c}_{s}" for c in ("aileron", "flap", "elevator") for s in "LR"} | {"Ctl_rudder"}
missing = expected - set(objs)
if missing:
    raise SystemExit(f"missing parts: {sorted(missing)}")


# --- dimensional corrections ------------------------------------------------------------
# Measured against published B-17G figures with tools/blender/measure.py. Applied before
# the pivots are found, so the gear rig and hinge lines follow.
IN, FT = 0.0254, 0.3048


def move_verts(ob, fn):
    for v in ob.data.vertices:
        v.co = fn(v.co.copy())
    ob.data.update()


# Tail wheel: 26 in diameter (the model's is 0.55 m). Scaled about its axle.
t = objs["Gear_T"]
tc = sum((v.co for v in t.data.vertices), Vector()) / len(t.data.vertices)
dia = max(v.co.z for v in t.data.vertices) - min(v.co.z for v in t.data.vertices)
k_t = 26 * IN / dia
move_verts(t, lambda c: tc + (c - tc) * k_t)
# Horizontal tail: 43 ft span (the model's is 12.83 m). Stretched outboard of the root, so
# the root stays where it meets the fuselage.
tail_parts = [o for o in meshes if o.name.startswith("tailplane_")] + [objs["Ctl_elevator_L"], objs["Ctl_elevator_R"]]
root = min(abs(v.co.y) for o in tail_parts for v in o.data.vertices)
half = max(abs(v.co.y) for o in tail_parts for v in o.data.vertices)
k_s = (43 * FT / 2 - root) / (half - root)
for o in tail_parts:
    move_verts(o, lambda c: Vector((c.x, math.copysign(root + (abs(c.y) - root) * k_s, c.y), c.z)))
# Main gear track: 21 ft 1.52 in between tyre centres (the model's is 6.31 m). Each
# leg moves outboard; it stays within its nacelle.
legs = {s: [objs[f"Gear_{s}_{p}"] for p in ("leg", "drag", "link")] for s in "LR"}
# tyre width from its lower half, below the strut's end (z -2.52)
tyre_y = {s: [abs(v.co.y) for v in objs[f"Gear_{s}_leg"].data.vertices if v.co.z < -2.6] for s in "LR"}
track = sum((min(y) + max(y)) / 2 for y in tyre_y.values())
shift = (21 * FT + 1.52 * IN - track) / 2
for s, side in (("L", -1.0), ("R", 1.0)):
    for o in legs[s]:
        move_verts(o, lambda c: c + Vector((0.0, side * shift, 0.0)))
CORRECTIONS = {"tail_wheel_scale": round(k_t, 4), "stabilizer_stretch": round(k_s, 4),
               "track_shift_each_side_m": round(shift, 4)}
print("CORRECTIONS " + json.dumps(CORRECTIONS))


def verts(ob):
    return [v.co.copy() for v in ob.data.vertices]


def end_mean(co, axis, high, band=0.04):
    vals = [c[axis] for c in co]
    edge = max(vals) if high else min(vals)
    sel = [c for c in co if abs(c[axis] - edge) < band]
    return sum(sel, Vector()) / len(sel)


def set_frame(ob, origin, x_axis=None):
    """Moves the object's origin to `origin` (and optionally points local +X along
    `x_axis`) without moving the mesh in the world."""
    if x_axis is None:
        m = Matrix.Translation(origin)
    else:
        x = x_axis.normalized()
        ref = Vector((0, 0, 1)) if abs(x.z) < 0.9 else Vector((1, 0, 0))
        y = ref.cross(x).normalized()
        z = x.cross(y)
        m = Matrix((x, y, z)).transposed().to_4x4()
        m.translation = origin
    ob.data.transform(m.inverted())
    ob.matrix_world = m


info = {}
for s in "LR":
    leg, drag, link = objs[f"Gear_{s}_leg"], objs[f"Gear_{s}_drag"], objs[f"Gear_{s}_link"]
    co = verts(leg)
    # Strut top = pivot: highest vertices of the leg (the strut, not the wheel).
    pivot = end_mean(co, 2, True)
    dco = verts(drag)
    d_hi, d_lo = end_mean(dco, 2, True), end_mean(dco, 2, False)   # nacelle end is the top
    lco = verts(link)
    l_hi, l_lo = end_mean(lco, 2, True), end_mean(lco, 2, False)   # knee is the top
    knee = (d_lo + l_hi) / 2
    axle = l_lo
    side = Vector((0, -1 if s == "L" else 1, 0))   # outboard
    set_frame(leg, pivot, side)
    set_frame(drag, d_hi, side)
    set_frame(link, axle, side)
    k = bpy.data.objects.new(f"Gear_{s}_knee", None)
    bpy.context.scene.collection.objects.link(k)
    k.location = knee
    wlo = min(c.z for c in co)
    info[s] = {"pivot": list(pivot), "drag_top": list(d_hi), "drag_low": list(d_lo), "link_top": list(l_hi),
               "axle": list(axle), "knee": list(knee), "wheel_bottom_z": wlo}

t = objs["Gear_T"]
tco = verts(t)
set_frame(t, sum(tco, Vector()) / len(tco))
info["T"] = {"centre": list(t.matrix_world.translation)}


def hinge(ob, span_axis, flip=False):
    """Hinge line = leading edge (minimum X) at both spanwise ends."""
    co = verts(ob)
    vals = [c[span_axis] for c in co]
    lo_v, hi_v = min(vals), max(vals)
    ends = []
    for edge in (lo_v, hi_v):
        sel = [c for c in co if abs(c[span_axis] - edge) < 0.12 * (hi_v - lo_v)]
        mx = min(c.x for c in sel)
        front = [c for c in sel if c.x < mx + 0.03]
        ends.append(sum(front, Vector()) / len(front))
    a, b = ends
    if flip:
        a, b = b, a
    return a, b


for s in "LR":
    for c in ("aileron", "flap", "elevator"):
        ob = objs[f"Ctl_{c}_{s}"]
        a, b = hinge(ob, 1)
        if s == "L":            # point local +X outboard
            a, b = b, a
        if abs(a.y) > abs(b.y):
            a, b = b, a
        set_frame(ob, a, b - a)
        info[ob.name] = {"inner": list(a), "outer": list(b)}
ob = objs["Ctl_rudder"]
a, b = hinge(ob, 2)
set_frame(ob, a, b - a)
info["Ctl_rudder"] = {"bottom": list(a), "top": list(b)}

# --- the cabin shell --------------------------------------------------------------------
shells = [o for o in meshes if any(m and "interior" in m.name for m in o.data.materials)]
if len(shells) != 1:
    raise SystemExit(f"expected one cabin mesh, found {[o.name for o in shells]}")
shop = Kit("hull")
print("CABIN " + json.dumps(cabin.rework(shells[0], shop)))
print("REPAINT " + json.dumps(cabin.repaint([o for o in bpy.context.scene.objects if o.type == "MESH"], shop)))

for o in meshes:
    o.name = "Airframe_" + o.name

# --- openings for the guns, and what the nose lacks ------------------------------------------
print("AIRFRAME " + json.dumps(airframe.build(shop, meshes, pieces, bounds, shop.G(objs["Gear_T"].matrix_world.translation))))
shop.merge("Airframe_fit_")

instruments.build(shop, meshes)
shop.merge("Panel_")

if DECIMATE > 0:
    before = after = 0
    for o in meshes:
        mats = {m.name for m in o.data.materials}
        if "DefaultWhite_engine.png" in mats and len(o.data.vertices) > 15000:
            before += len(o.data.polygons)
            mod = o.modifiers.new("dec", "DECIMATE")
            mod.ratio = DECIMATE
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier="dec")
            after += len(o.data.polygons)
    info["decimate"] = {"ratio": DECIMATE, "faces_before": before, "faces_after": after}

print("PARTS_INFO " + json.dumps(info, default=lambda v: [round(x, 3) for x in v]))
if OUT.endswith(".blend"):
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(OUT))
elif OUT.endswith(".gltf"):
    # .gltf + .bin next to the source, reusing its textures/ folder instead of
    # writing a second copy of every image.
    import shutil
    import tempfile
    tmp = tempfile.mkdtemp()
    name = os.path.basename(OUT)
    bpy.ops.export_scene.gltf(filepath=os.path.join(tmp, name), export_format="GLTF_SEPARATE",
                              export_texture_dir="tex", export_extras=True, export_apply=True, export_yup=True)
    out_dir = os.path.dirname(os.path.abspath(OUT))
    have = set(os.listdir(os.path.join(out_dir, "textures")))
    with open(os.path.join(tmp, name)) as f:
        doc = json.load(f)
    for img in doc.get("images", []):
        base = os.path.basename(img["uri"])
        if base not in have:
            raise SystemExit(f"exported image {base} is not in textures/")
        img["uri"] = "textures/" + base
    with open(os.path.abspath(OUT), "w") as f:
        json.dump(doc, f, indent=1)
    for b in doc["buffers"]:
        shutil.copy(os.path.join(tmp, b["uri"]), os.path.join(out_dir, b["uri"]))
    shutil.rmtree(tmp)
    dress(os.path.abspath(OUT))      # the cabin's finishes, from models/textures
else:
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT), export_format="GLB", export_extras=True,
                              export_apply=True, export_yup=True)
print("WROTE", OUT)
