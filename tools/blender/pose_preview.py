# Poses the moving parts of a build_parts.py .blend and saves a copy, for rendering
# with render_views.py. Mirrors the kinematics in scripts/b17_model.gd.
# blender -b <parts.blend> -P tools/blender/pose_preview.py -- <out.blend> <gear 0..1> [ctl_deg] [flaps 0..1]
import math
import sys

import bpy
from mathutils import Matrix, Vector

args = sys.argv[sys.argv.index("--") + 1:]
out, gear = args[0], float(args[1])
ctl = math.radians(float(args[2])) if len(args) > 2 else 0.0

GEAR_UP = math.radians(float(__import__("os").environ.get("GEAR_UP", "58")))   # leg swing, forward
TAIL_UP = 0.44   # tail wheel rise, metres
O = bpy.data.objects


def rot_about_x_local(ob, a):
    ob.matrix_world = ob.matrix_world @ Matrix.Rotation(a, 4, "X")


def circle_hit(a, ra, b, rb):
    """2D circle intersection in the (x, z) plane; the higher one, so the knee folds up
    into the nacelle. At rest the linkage is locked almost straight, so this is
    continuous with the rest pose."""
    d = (b - a).length
    t = (ra * ra - rb * rb + d * d) / (2 * d)
    h = math.sqrt(max(ra * ra - t * t, 0.0))
    m = a + (b - a) * (t / d)
    perp = Vector((-(b - a).y, (b - a).x)) / d
    c1, c2 = m + perp * h, m - perp * h
    return c1 if c1.y > c2.y else c2


def xz(v):
    return Vector((v.x, v.z))


for s in "LR":
    leg, drag, link, knee = O[f"Gear_{s}_leg"], O[f"Gear_{s}_drag"], O[f"Gear_{s}_link"], O[f"Gear_{s}_knee"]
    P, A, B, K = (xz(o.matrix_world.translation) for o in (leg, drag, link, knee))
    # Leg: the wheel swings forward (-X) and up about the lateral pivot.
    # (x, z) plane with x forward-negative: the leg points down and slightly forward, so
    # swinging the wheel forward and up is a clockwise (negative) rotation here.
    th = -GEAR_UP * gear
    c, sn = math.cos(th), math.sin(th)
    r = B - P
    B2 = P + Vector((r.x * c - r.y * sn, r.x * sn + r.y * c))
    K2 = circle_hit(A, (K - A).length, B2, (K - B).length)

    def ang(v):
        return math.atan2(v.y, v.x)

    for ob, base, frm, to in ((leg, P, B, B2), (drag, A, K, K2)):
        da = ang(to - base) - ang(frm - base)
        y = ob.matrix_world.translation.y
        ob.matrix_world = (Matrix.Translation((base.x, y, base.y)) @ Matrix.Rotation(-da, 4, "Y")
                           @ Matrix.Translation((-base.x, -y, -base.y)) @ ob.matrix_world)
    da = ang(K2 - B2) - ang(K - B)
    y = link.matrix_world.translation.y
    link.matrix_world = (Matrix.Translation((B2.x, y, B2.y)) @ Matrix.Rotation(-da, 4, "Y")
                         @ Matrix.Translation((-B.x, -y, -B.y)) @ link.matrix_world)
    print(f"gear {s}: axle {tuple(round(v, 2) for v in B)} -> {tuple(round(v, 2) for v in B2)}, "
          f"knee {tuple(round(v, 2) for v in K)} -> {tuple(round(v, 2) for v in K2)}")

for n in ("Gear_T", "Gear_T_arm"):
    O[n].location.z += TAIL_UP * gear
for n in ("Ctl_aileron_L", "Ctl_aileron_R", "Ctl_elevator_L", "Ctl_elevator_R", "Ctl_rudder"):
    rot_about_x_local(O[n], ctl)
if len(args) > 3:
    angle = math.radians(45) * float(args[3])
    rot_about_x_local(O["Ctl_flap_L"], -angle)
    rot_about_x_local(O["Ctl_flap_R"], angle)
bpy.ops.wm.save_as_mainfile(filepath=out)
