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

if src.endswith(".blend"):
    bpy.ops.wm.open_mainfile(filepath=src)
else:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)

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
if "interior" in " ".join(views):
    light = bpy.data.objects.new("lamp", bpy.data.lights.new("lamp", "POINT"))
    light.data.energy = 400
    scene.collection.objects.link(light)

for name in views:
    loc, at, lens = V[name]
    cam.location = loc
    d = Vector(at) - Vector(loc)
    up = "Y" if name in ("top", "bottom", "tail_top") else "Z"
    cam.rotation_euler = d.to_track_quat("-Z", up).to_euler()
    cam_data.lens = lens
    if name.startswith("interior"):
        light.location = loc
    scene.render.filepath = os.path.join(out, name + ".png")
    bpy.ops.render.render(write_still=True)
    print("WROTE", scene.render.filepath)
