# Measures the B-17 model against published B-17G dimensions and prints a comparison.
# blender -b -P tools/blender/measure.py -- models/b17/b17_parts.gltf [out.json]
#
# Reference figures (metres): USAF Standard Aircraft Characteristics, B-17G; the Boeing
# specification tables quoted in Aircraft Profile 205 and Haynes' B-17 manual.
# Blender axes: nose at -X, left wing at -Y, up +Z.
import json
import math
import sys

import bpy
from mathutils import Vector

IN = 0.0254
FT = 0.3048
REF = {
    "span": (103 * FT + 9.38 * IN, "103 ft 9.38 in"),
    "length_short_nose": (74 * FT + 3.9 * IN, "74 ft 3.9 in, later G with revised nose, no tail guns"),
    "height_tail_down": (19 * FT + 1 * IN, "19 ft 1 in, on its wheels, tail down"),
    "stabilizer_span": (43 * FT, "43 ft 0 in"),
    "wheel_track": (21 * FT + 1.52 * IN, "21 ft 1.52 in"),
    "main_wheel_dia": (56 * IN, "56 in"),
    "tail_wheel_dia": (26 * IN, "26 in"),
    "prop_dia": (11 * FT + 7 * IN, "11 ft 7 in"),
    "aileron_span": (18 * FT + 11.08 * IN, "18 ft 11.08 in"),
    "wing_root_chord": (228 * IN, "228 in (at the centreline)"),
    "dihedral_deg": (4.5, "4.5 deg"),
    "le_sweep_deg": (8.15, "8 deg 9 min"),
    "engine_dia": (55.125 * IN, "55.125 in (R-1820 engine, bare)"),
}

args = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=args[0])


def verts(pred=lambda o: True):
    out = []
    for o in bpy.data.objects:
        if o.type == "MESH" and pred(o):
            mw = o.matrix_world
            out += [mw @ v.co for v in o.data.vertices]
    return out


def mats(o):
    return {m.name for m in o.data.materials if m}


def is_gun(o):
    return any("guns" in m for m in mats(o))


M = {}
airframe = verts(lambda o: not is_gun(o))
M["span"] = max(v.y for v in airframe) - min(v.y for v in airframe)
# length: nose tip to tail cone, ignoring guns and the antenna wire
body = [v for v in airframe if abs(v.y) < 0.6]
M["length_short_nose"] = max(v.x for v in body) - min(v.x for v in body)

tail = verts(lambda o: o.name.startswith(("Airframe_tailplane", "Ctl_elevator")))
M["stabilizer_span"] = max(v.y for v in tail) - min(v.y for v in tail)


def wheel(o_name, pick):
    vs = verts(lambda o: o.name == o_name)
    vs = [v for v in vs if pick(v)]
    lo = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    hi = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    return lo, hi


# the leg object is wheel + strut; the wheel is everything below the strut's lower end
# Tyre width from its lower half (the strut ends at z -2.52); height from the whole tyre.
wl = wheel("Gear_L_leg", lambda v: v.z < -2.6)
wr = wheel("Gear_R_leg", lambda v: v.z < -2.6)
lo_all = wheel("Gear_L_leg", lambda v: v.z < -1.6 and abs(v.y) > abs((wl[0].y + wl[1].y) / 2) - 0.05)
M["main_wheel_dia"] = lo_all[1].z - lo_all[0].z
M["wheel_track"] = (wr[0].y + wr[1].y) / 2 - (wl[0].y + wl[1].y) / 2
wt = wheel("Gear_T", lambda v: True)
M["tail_wheel_dia"] = wt[1].z - wt[0].z

# tail-down height: ground line touching the main wheels and the tail wheel
A = Vector(((wl[0].x + wl[1].x) / 2, wl[0].z))
B = Vector(((wt[0].x + wt[1].x) / 2, wt[0].z))
d = (B - A).normalized()
n = Vector((-d.y, d.x))
if n.y < 0:
    n = -n
M["height_tail_down"] = max((Vector((v.x, v.z)) - A).dot(n) for v in airframe)
M["ground_angle_deg"] = math.degrees(math.atan2(B.y - A.y, B.x - A.x))

# propellers: blades are the thin "texture" pieces ahead of each engine; hub from the
# game's measured centres (aircraft space -> Blender)
HUBS = [(-7.84, -6.505, -0.225), (-8.42, -3.02, -0.625), (-8.42, 3.015, -0.625), (-7.84, 6.505, -0.225)]
props = []
for hx, hy, hz in HUBS:
    # blade vertices only: in the thin disc of the blades, and not the wing behind them
    # (the wing's leading edge meets the inboard blade plane near the root)
    vs = [v for v in airframe if abs(v.x - hx) < 0.12 and math.hypot(v.y - hy, v.z - hz) < 2.2
          and not (v.z > hz + 0.25 and abs(v.y) < abs(hy))]
    r = max(math.hypot(v.y - hy, v.z - hz) for v in vs)
    props.append(2 * r)
# The inboard blade planes cross the wing root, which spoils those two readings; the
# blades are identical, so use the outboard pair.
M["prop_dia"] = (props[0] + props[3]) / 2
M["prop_dia_each"] = [round(p, 3) for p in props]

ail = verts(lambda o: o.name == "Ctl_aileron_R")
M["aileron_span"] = max(v.y for v in ail) - min(v.y for v in ail)

# wing: cross-sections of the wing skin, cut through its edges (the mesh is low-poly, so
# few vertices fall on any given station). Only the main wing panels: big "texture"
# pieces away from the nacelles, ahead of the tail.
wing_edges = []
for o in bpy.data.objects:
    if o.type != "MESH" or not (o.name.startswith("Airframe_") or o.name.startswith("Ctl_aileron")) \
            or not any("texture" in m for m in mats(o)):
        continue
    mw = o.matrix_world
    co = [mw @ v.co for v in o.data.vertices]
    for e in o.data.edges:
        a_, b_ = co[e.vertices[0]], co[e.vertices[1]]
        if -9.0 < a_.x < 1.5 and -9.0 < b_.x < 1.5 and -1.4 < a_.z < 1.2 and -1.4 < b_.z < 1.2:
            wing_edges.append((a_, b_))


def slice_at(y):
    pts = []
    for a_, b_ in wing_edges:
        if (a_.y - y) * (b_.y - y) < 0:
            t = (y - a_.y) / (b_.y - a_.y)
            pts.append(a_.lerp(b_, t))
    return pts


rows = []
for y in (1.6, 4.6, 8.5, 10.5, 12.5, 14.0, 15.0):
    s = slice_at(y)
    if len(s) < 4:
        continue
    le = min(s, key=lambda v: v.x)
    te = max(s, key=lambda v: v.x)
    rows.append((y, le.x, te.x, (le.z + te.z) / 2))
M["wing_slices"] = [[round(c, 3) for c in r] for r in rows]
# planform area: chord every 0.1 m out to the tip, and the outer panel's line carried
# in through the fuselage to the centreline (how wing area is quoted)
area = 0.0
yy = 1.3
c_in = None
while yy < 15.76:
    s_ = slice_at(yy)
    if len(s_) >= 2:
        c = max(v.x for v in s_) - min(v.x for v in s_)
        area += c * 0.1
        if c_in is None:
            c_in = c
    yy += 0.1
area += (c_in or 0) * 1.3
M["wing_area"] = 2 * area
# (not compared: the cut runs through nacelles and root fillets, and published tip chord
# and area figures disagree with each other)
# root chord: extrapolate LE and TE lines of the outer slices to the centreline
# clean panel stations only: between the nacelles (4.6) and before the rounded tip (12.5)
(y1, le1, te1, z1), (y2, le2, te2, z2) = rows[1], rows[4]
le0 = le1 - (le2 - le1) / (y2 - y1) * y1
te0 = te1 - (te2 - te1) / (y2 - y1) * y1
M["wing_root_chord"] = te0 - le0
M["le_sweep_deg"] = math.degrees(math.atan2(le2 - le1, y2 - y1))
M["dihedral_deg"] = math.degrees(math.atan2(z2 - z1, y2 - y1))

# engines: the cylinder banks (dense engine meshes) seen from the front
eng = verts(lambda o: "DefaultWhite_engine.png" in mats(o))
dias = []
for hx, hy, hz in HUBS:
    vs = [v for v in eng if math.hypot(v.y - hy, v.z - hz) < 1.0 and abs(v.x - hx) < 0.8]
    if vs:
        dias.append(max(v.y for v in vs) - min(v.y for v in vs))
M["engine_dia"] = max(dias) if dias else 0.0

print("\n%-20s %9s %9s %8s  %s" % ("measure", "model", "B-17G", "diff", "reference"))
out = {}
for k, (ref, note) in REF.items():
    v = M[k]
    diff = (v - ref) / ref * 100 if "deg" not in k else v - ref
    unit = "%" if "deg" not in k else "deg"
    print("%-20s %9.3f %9.3f %+7.1f%s  %s" % (k, v, ref, diff, unit, note))
    out[k] = {"model": round(v, 4), "ref": round(ref, 4), "diff": round(diff, 2), "unit": unit, "note": note}
print("extra:", json.dumps({k: M[k] for k in ("prop_dia_each", "ground_angle_deg", "wing_slices")}))
if len(args) > 1:
    with open(args[1], "w") as f:
        json.dump({"compare": out, "extra": {k: M[k] for k in ("prop_dia_each", "ground_angle_deg", "wing_slices")}}, f, indent=1)
