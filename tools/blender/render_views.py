# Renders preview images of a model from fixed viewpoints, for checking edits.
# blender -b -P tools/blender/render_views.py -- <model.gltf|glb|blend> <out_dir> [view ...]
# Views: front side top bottom rear3q front3q gear_l interior_fwd interior_aft
# Env: ENGINE=WORKBENCH|EEVEE|CYCLES (default WORKBENCH), RES=width (default 900),
#      COLOR=OBJECT to colour each object differently (good for checking splits).
import math
import os
import sys
import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
src, out = args[0], args[1]
views = args[2:] or ["front3q", "side", "top", "bottom"]
os.makedirs(out, exist_ok=True)

# Several models can be joined with "+", e.g. the hull plus the interior.
srcs = src.split("+")
if srcs[0].endswith(".blend"):
    bpy.ops.wm.open_mainfile(filepath=srcs[0])
else:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=srcs[0])
for extra in srcs[1:]:
    if extra.endswith(".blend"):
        with bpy.data.libraries.load(extra) as (data_from, data_to):
            data_to.objects = list(data_from.objects)
        for o in data_to.objects:
            if o is not None:
                bpy.context.scene.collection.objects.link(o)
    else:
        bpy.ops.import_scene.gltf(filepath=extra)

scene = bpy.context.scene
engine = os.environ.get("ENGINE", "WORKBENCH")
scene.render.engine = {"EEVEE": "BLENDER_EEVEE", "CYCLES": "CYCLES"}.get(engine, "BLENDER_WORKBENCH")
res = int(os.environ.get("RES", "900"))
scene.render.resolution_x = res
scene.render.resolution_y = int(res * 0.62)
scene.render.film_transparent = False
if engine == "CYCLES":
    scene.cycles.samples = 24
    scene.cycles.device = "CPU"
if scene.render.engine == "BLENDER_WORKBENCH":
    sh = scene.display.shading
    sh.light = "STUDIO"
    sh.color_type = os.environ.get("COLOR", "TEXTURE")
    sh.show_cavity = True
    sh.show_object_outline = True
    sh.background_type = "VIEWPORT"
    sh.background_color = (0.55, 0.62, 0.7)
if scene.world is None:
    scene.world = bpy.data.worlds.new("w")
scene.world.color = (0.55, 0.62, 0.7)

# (camera location, look-at point, focal length mm) in Blender axes: nose at -X, up +Z.
V = {
    "front3q": ((-30, -24, 10), (0, 0, 0.5), 40),
    "rear3q": ((28, 24, 12), (0, 0, 0.5), 40),
    "side": ((0, -60, 0.8), (0, 0, 0.8), 50),
    "front": ((-60, 0, 0.8), (0, 0, 0.8), 50),
    "top": ((0, 0, 70), (0, 0, 0), 45),
    "bottom": ((0, 0, -70), (0, 0, 0), 45),
    "gear_l": ((-14, -9, -3.5), (-4.5, -3.0, -1.8), 35),
    "tail_top": ((7.6, -3.4, 16), (7.6, -3.4, 0), 50),
    "gear_side": ((-5.9, -4.7, -1.5), (-5.9, 0.0, -1.5), 16),
    "engine": ((-10.6, -4.6, -0.2), (-7.9, -3.0, -0.6), 45),
    "interior_fwd": ((6.0, 0.0, 0.3), (-4.0, 0.0, 0.0), 18),
    "interior_aft": ((-3.0, 0.0, 0.4), (8.0, 0.0, 0.0), 18),
}
cam_data = bpy.data.cameras.new("cam")
cam = bpy.data.objects.new("cam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam
cam_data.clip_start = 0.05
cam_data.clip_end = 500
inside = [v for v in views if v.startswith(("interior", "g:"))]
if inside:
    light = bpy.data.objects.new("lamp", bpy.data.lights.new("lamp", "POINT"))
    light.data.energy = 400
    scene.collection.objects.link(light)

def game_view(spec):
    """'g:NAME:x,y,z:tx,ty,tz:lens' with points in game aircraft space."""
    _, nm, p, t, lens = spec.split(":")
    p = [float(v) for v in p.split(",")]
    t = [float(v) for v in t.split(",")]
    return nm, ((p[2], p[0], p[1]), (t[2], t[0], t[1]), float(lens))


for name in views:
    if name.startswith("g:"):
        nm, v = game_view(name)
        V[nm] = v
        name = nm
    loc, at, lens = V[name]
    cam.location = loc
    d = Vector(at) - Vector(loc)
    # The camera looks down its local -Z with local +Y up. Straight-down views keep
    # the old convention (nose to the left of the frame).
    up = "Y" if name not in ("top", "bottom", "tail_top") else "X"
    cam.rotation_euler = d.to_track_quat("-Z", up).to_euler()
    cam_data.lens = lens
    if name.startswith("interior") or any(v.split(":")[1] == name for v in inside if v.startswith("g:")):
        light.location = loc
    scene.render.filepath = os.path.join(out, name + ".png")
    bpy.ops.render.render(write_still=True)
    print("WROTE", scene.render.filepath)
