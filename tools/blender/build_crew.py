# Builds the crewman: body, flying gear, painted sheet and bones, in one glTF that scripts/figure.gd poses.
#
#   blender -b -P tools/blender/build_crew.py -- models/crew/crew.gltf            in a cloth B-10
#   blender -b -P tools/blender/build_crew.py -- models/crew/crew_a2.gltf a2      in a leather A-2
#
# The two have the same bones. The cloth takes two minutes to settle and is kept in the system's temp folder,
# so a second run is quicker.
# QUICK=1 bakes at a quarter of the size, for a look.
import json
import math
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import crew_clothes as clothes
import crew_kit as kit
import crew_paint as paint
from crew_body import Man, SECOND_FACE, SRC
from crew_clothes import Shell, suit, to_blender, to_game
from crew_gear import Piece
from crew_paint import ease

SIZE = 1024 if os.environ.get("QUICK") else 2048
# Which mesh each group of pieces goes in. The game draws the harness a little nearer the eye than it is, leaves
# it off the men in the dinghy, and swaps the two masks at 10,000 feet.
MESHES = {"suit": "body", "head": "body", "helmet": "body", "vest": "body", "harness": "harness", "mask_on": "mask_on", "mask_off": "mask_off"}
# Sharpness on the sheet, against plain cloth.
DENSITY = {"skin": 2.5, "eye": 2.6, "helmet": 1.45, "goggle_rubber": 1.4, "lens": 0.7, "mask": 1.4, "hose": 1.0, "rubber": 1.3, "boot": 0.85, "sole": 0.35,
           "glove": 1.05, "mouton": 1.0, "canvas": 0.8, "webbing": 1.15, "steel": 1.5, "brass": 1.6, "button": 1.4, "elastic": 1.2, "zip": 1.3, "talon": 1.3, "scarf": 0.8}
SHAPES = {"b10": None, "a2": SECOND_FACE}
FACES = {"b10": dict(photo="skin.jpg"), "a2": dict(photo="skin2.jpg", brows=(48, 36, 28), beard=0.8, seed=340)}
START = time.time()


def say(*a):
    print(f"[{time.time() - START:5.0f} s]", *a, flush=True)


# --- geometry ---------------------------------------------------------------------------------------------

def triangles(v, faces):
    out = []
    for f in faces:
        if len(f) == 4:
            a, b, c, d = f
            out += [(a, b, c), (a, c, d)] if np.linalg.norm(v[a] - v[c]) <= np.linalg.norm(v[b] - v[d]) else [(a, b, d), (b, c, d)]
        else:
            out += [(f[0], f[i], f[i + 1]) for i in range(1, len(f) - 1)]
    t = np.array(out)
    p = v[t]
    return t[np.linalg.norm(np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]), axis=1) > 1e-10]


def facing(v, t):
    p = v[t]
    return np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])


def corner_normals(v, t, sharp):
    """Smooth shading, except across edges sharper than `sharp` degrees."""
    big = facing(v, t)
    n = big / np.maximum(np.linalg.norm(big, axis=1, keepdims=True), 1e-14)
    at = [[] for _ in range(len(v))]
    for i, f in enumerate(t):
        for k in f:
            at[k].append(i)
    limit = math.cos(math.radians(sharp))
    out = np.zeros((len(t), 3, 3))
    for i, f in enumerate(t):
        for c, k in enumerate(f):
            near = np.array(at[k])
            out[i, c] = big[near[n[near] @ n[i] >= limit]].sum(axis=0)
    return out / np.maximum(np.linalg.norm(out, axis=2, keepdims=True), 1e-14)


def head_piece(man):
    faces = [f for f in man.groups["body"] if min(man.v[c[0], 1] for c in f) > 1.452]
    ids = sorted({c[0] for f in faces for c in f})
    at = {i: n for n, i in enumerate(ids)}
    p = Piece("face", man.v[ids], [[at[c[0]] for c in f] for f in faces], "skin", follow="skin", sharp=85, group="head")
    # Its sheet is MakeHuman's own, so its photographs of skin fit.
    p.sheet = {(tuple(sorted(at[q[0]] for q in f)), at[c[0]]): man.uv[c[1]] for f in faces for c in f}
    p.face_of = {}
    for f in faces:
        ids_ = [at[c[0]] for c in f]
        for a in range(len(ids_)):
            for b in range(len(ids_)):
                for c in range(len(ids_)):
                    if len({a, b, c}) == 3:
                        p.face_of[(ids_[a], ids_[b], ids_[c])] = tuple(sorted(ids_))
    return p


def visible(pieces, ground, rays=26, far=0.7):
    """Which triangles anyone could see: some ray from them gets away from the man."""
    v, f, n = [], [], 0
    for p in ground:
        v += [tuple(q) for q in p.v]
        f += [tuple(int(i) + n for i in t) for t in p.t]
        n = len(v)
    on = BVHTree.FromPolygons(v, f)
    golden = math.pi * (3 - math.sqrt(5))
    ball = np.array([(math.cos(golden * i) * math.sqrt(1 - z * z), z, math.sin(golden * i) * math.sqrt(1 - z * z)) for i, z in enumerate(np.linspace(-0.97, 0.97, rays * 2))])
    for p in pieces:
        k = facing(p.v, p.t)
        k /= np.maximum(np.linalg.norm(k, axis=1, keepdims=True), 1e-14)
        mid = p.v[p.t].mean(axis=1)
        spots = np.concatenate([mid[:, None], mid[:, None] + 0.85 * (p.v[p.t] - mid[:, None])], axis=1) + k[:, None] * 0.0012
        keep = np.zeros(len(p.t), bool)
        for i in range(len(p.t)):
            ways = ball[ball @ k[i] > 0.05]
            keep[i] = any(on.ray_cast(Vector(s), Vector(d), far)[0] is None for s in spots[i] for d in ways)
        for _ in range(2 if p.paint in ("cloth", "hide", "wool", "knit", "brown_knit", "vest", "canvas") else 1):        # cloth that moves may show a little more
            seen = np.zeros(len(p.v), bool)
            seen[p.t[keep].ravel()] = True
            keep |= seen[p.t].any(axis=1)
        p.keep = keep


# --- the sheet ----------------------------------------------------------------------------------------------

def corner_along(p, t):
    """Metres along and across for each corner, with the last face round a tube carried on past the join."""
    a = np.zeros((len(t), 3, 2)) if p.along is None else np.asarray(p.along)[t].astype(float)
    wrap = getattr(p, "wrap", None)
    if p.along is not None and wrap:
        axis, period = wrap
        c = a[:, :, axis]
        over = c.max(axis=1) - c.min(axis=1) > period * 0.5
        c[over] = np.where(c[over] < period * 0.5, c[over] + period, c[over])
        a[:, :, axis] = c
    return a


def blender_mesh(name, v, t, normals=None, uv=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(q) for q in to_blender(v)], [], [tuple(int(i) for i in f) for f in t])
    if uv is not None:
        me.uv_layers.new(name="sheet").data.foreach_set("uv", np.asarray(uv, np.float32).ravel())
    if normals is not None:
        me.normals_split_custom_set([tuple(n) for n in to_blender(normals.reshape(-1, 3))])
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def alone(ob):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def read_uv(ob):
    out = np.zeros(len(ob.data.loops) * 2, np.float32)
    ob.data.uv_layers.active.data.foreach_get("uv", out)
    return out.reshape(-1, 3, 2).astype(float)


def unwrap(p, t):
    if p.paint == "skin":
        uv = p.corner.copy()
    elif getattr(p, "strip", False):
        uv = p.corner[..., ::-1].copy()
    else:
        ob = blender_mesh("unwrap", p.v, t, uv=np.zeros((len(t), 3, 2)))
        alone(ob)
        halves = p.name in ("jacket", "trousers")
        if halves:                  # cut like a pattern into front and back
            me = ob.data
            n = Shell(Shell(p.v, [list(f) for f in t]).relaxed(25).v, [list(f) for f in t]).normals()
            front = n[t].mean(axis=1)[:, 2] < 0
            sides = {}
            for i, f in enumerate(t):
                for a, b in zip(f, np.roll(f, -1)):
                    sides.setdefault(frozenset((int(a), int(b))), []).append(front[i])
            for e in me.edges:
                s = sides[frozenset(e.vertices)]
                e.use_seam = bool(len(s) == 2 and s[0] != s[1])
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        if halves:
            bpy.ops.uv.unwrap(method="ANGLE_BASED", margin=0.0)
        else:
            bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.0)
        bpy.ops.object.mode_set(mode="OBJECT")
        uv = read_uv(ob)
        bpy.data.objects.remove(ob)
    d, e = uv[:, 1] - uv[:, 0], uv[:, 2] - uv[:, 0]
    flat = 0.5 * np.abs(d[:, 0] * e[:, 1] - d[:, 1] * e[:, 0]).sum()
    real = 0.5 * np.linalg.norm(facing(p.v, t), axis=1).sum()
    size = 1.0 if getattr(p, "strip", False) else math.sqrt(real / flat)
    uv = uv * size * DENSITY.get(p.paint, 1.0)
    # The cap on a strap's end has no area on its strip, and a triangle without area hangs Blender's packer.
    d, e = uv[:, 1] - uv[:, 0], uv[:, 2] - uv[:, 0]
    thin = np.abs(d[:, 0] * e[:, 1] - d[:, 1] * e[:, 0]) < 2e-9
    uv[thin] = uv[thin].mean(axis=1, keepdims=True) + np.array([[0, 0], [0.002, 0], [0, 0.002]])
    return uv


def islands(t, n):
    root = np.arange(n)
    while True:
        low = root[t].min(axis=1)
        new = root.copy()
        for c in range(3):
            np.minimum.at(new, t[:, c], low)
        new = new[new]
        if (new == root).all():
            return len(np.unique(root[np.unique(t)]))
        root = new


def pack(uvs):
    """Fits every island on the sheet."""
    n = sum(len(u) for u in uvs)
    allv = np.concatenate([u.reshape(-1, 2) for u in uvs])
    me = bpy.data.meshes.new("pack")
    # Corners that share a place on the sheet share a point here, which is how the packer tells islands.
    key, back, k = [], np.zeros(len(allv), int), 0
    for i, u in enumerate(uvs):
        q = np.round(u.reshape(-1, 2), 6)
        uniq, inv = np.unique(q, axis=0, return_inverse=True)
        back[k:k + len(q)] = inv.ravel() + sum(len(x) for x in key)
        key.append(np.concatenate([uniq, np.full((len(uniq), 1), float(i))], axis=1))
        k += len(q)
    pts = np.concatenate(key)
    me.from_pydata([tuple(q) for q in pts], [], [tuple(int(i) for i in f) for f in back.reshape(-1, 3)])
    say(islands(back.reshape(-1, 3), len(pts)), "islands to pack")
    me.uv_layers.new(name="sheet").data.foreach_set("uv", allv.astype(np.float32).ravel())
    ob = bpy.data.objects.new("pack", me)
    bpy.context.scene.collection.objects.link(ob)
    alone(ob)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, scale=True, margin_method="ADD", margin=0.0014, shape_method="CONCAVE")
    bpy.ops.object.mode_set(mode="OBJECT")
    out = read_uv(ob)
    bpy.data.objects.remove(ob)
    assert len(out) == n
    parts, k = [], 0
    for u in uvs:
        parts.append(out[k:k + len(u)])
        k += len(u)
    return parts


class Baker:
    def __init__(self):
        s = bpy.context.scene
        s.render.engine = "CYCLES"
        s.cycles.device = "CPU"
        s.cycles.use_denoising = False
        s.render.bake.margin = 0
        s.render.bake.use_clear = False
        s.world = bpy.data.worlds.new("w")
        s.world.light_settings.distance = 0.22
        self.mat = bpy.data.materials.new("bake")
        self.mat.use_nodes = True
        self.tree = self.mat.node_tree
        self.tree.nodes.clear()
        self.out = self.tree.nodes.new("ShaderNodeOutputMaterial")
        self.glow = self.tree.nodes.new("ShaderNodeEmission")
        self.pic = self.tree.nodes.new("ShaderNodeTexImage")
        self.tree.links.new(self.glow.outputs[0], self.out.inputs[0])
        self.tree.nodes.active = self.pic

    def image(self, fill=(0, 0, 0)):
        im = bpy.data.images.new("bake", SIZE, SIZE, alpha=False, float_buffer=True)
        im.colorspace_settings.name = "Non-Color"
        px = np.ones((SIZE * SIZE, 4), np.float32)
        px[:, :3] = fill
        im.pixels.foreach_set(px.ravel())
        im.update()
        return im

    @staticmethod
    def read(im):
        px = np.zeros(SIZE * SIZE * 4, np.float32)
        im.pixels.foreach_get(px)
        return px.reshape(SIZE, SIZE, 4)[..., :3].astype(float)

    def source(self, what):
        """what to record: an attribute's name, or "normal"."""
        for l in list(self.glow.inputs[0].links):
            self.tree.links.remove(l)
        if what == "normal":
            g = self.tree.nodes.new("ShaderNodeNewGeometry")
            m = self.tree.nodes.new("ShaderNodeVectorMath")
            m.operation = "MULTIPLY_ADD"
            m.inputs[1].default_value = m.inputs[2].default_value = (0.5, 0.5, 0.5)
            self.tree.links.new(g.outputs["Normal"], m.inputs[0])
            self.tree.links.new(m.outputs[0], self.glow.inputs[0])
        else:
            a = self.tree.nodes.new("ShaderNodeAttribute")
            a.attribute_name = what
            self.tree.links.new(a.outputs["Vector"], self.glow.inputs[0])

    def bake(self, im, obs, kind, samples=1, fine=None, space="TANGENT"):
        self.pic.image = im
        bpy.context.scene.cycles.samples = samples
        for ob in obs:
            alone(ob)
            more = {}
            if fine is not None:
                fine.select_set(True)
                more = dict(use_selected_to_active=True, cage_extrusion=0.012, max_ray_distance=0.030)
            if kind == "NORMAL":
                more["normal_space"] = space
            bpy.ops.object.bake(type=kind, margin=0, use_clear=False, **more)


def spread(maps, cover, times=8):
    """Carries each island's edge out into the gaps, so that no seam shows when the sheet is made smaller."""
    cover = cover.copy()
    for _ in range(times):
        for axis, step in ((0, 1), (0, -1), (1, 1), (1, -1)):
            near = np.roll(cover, step, axis)
            new = near & ~cover
            for m in maps:
                m[new] = np.roll(m, step, axis)[new]
            cover |= new


def paint_sheet(pieces, obs, fine, man, face):
    b = Baker()
    for ob in obs.values():
        ob.data.materials.append(b.mat)
    fine.data.materials.append(b.mat)
    fine.hide_render = True
    place, mark, shade, norm = b.image(), b.image(), b.image((1, 1, 1)), b.image()
    each = list(obs.values())
    for im, what in ((place, "place"), (mark, "mark"), (norm, "normal")):
        b.source(what)
        b.bake(im, each, "EMIT")
    say("baked places")
    for name, ob in obs.items():
        for other, o in obs.items():
            o.hide_render = not (o is ob or other == "body" or (other == "harness" and name in ("body", "cloth")) or (other == "cloth"))
        b.bake(shade, [ob], "AO", 8 if SIZE < 2048 else 48)
    say("baked shade")
    for o in obs.values():
        o.hide_render = False
    fine.hide_render = False
    folds, folds_w = b.image((0.5, 0.5, 1.0)), b.image()
    b.bake(folds, [obs["cloth"]], "NORMAL", 4, fine)
    b.bake(folds_w, [obs["cloth"]], "NORMAL", 4, fine, "OBJECT")
    say("baked folds")
    P, M, A, N = b.read(place) - 2.0, b.read(mark), b.read(shade)[..., 0], b.read(norm) * 2 - 1
    F, FW = b.read(folds) * 2 - 1, b.read(folds_w) * 2 - 1
    which = np.round(M[..., 2]).astype(int)
    cover = which > 0
    P, N, FW = to_game(P), to_game(N), to_game(FW)
    cloth = np.isin(which, [p.id for p in pieces if p.name in ("jacket", "trousers")])
    good = cloth & (F[..., 2] > 0.15)
    F[~good] = (0, 0, 1)
    N[good] = FW[good]
    N /= np.maximum(np.linalg.norm(N, axis=2, keepdims=True), 1e-9)

    def slope(a, axis):
        """Change per texel, without reaching across the edge of a piece."""
        up, down = np.roll(a, -1, axis), np.roll(a, 1, axis)
        ok_up, ok_down = np.roll(which, -1, axis) == which, np.roll(which, 1, axis) == which
        shape = ok_up.shape + (1,) * (a.ndim - 2)
        ok_up, ok_down = ok_up.reshape(shape), ok_down.reshape(shape)
        return (np.where(ok_up, up, a) - np.where(ok_down, down, a)) / np.maximum(ok_up.astype(float) + ok_down, 1)
    Pu, Pv = slope(P, 1), slope(P, 0)
    lu, lv = np.maximum(np.linalg.norm(Pu, axis=2), 1e-5), np.maximum(np.linalg.norm(Pv, axis=2), 1e-5)
    Ns = N.copy()
    for _ in range(3):
        for ax in (0, 1):
            Ns = (Ns + np.where((np.roll(which, 1, ax) == which)[..., None], np.roll(Ns, 1, ax), Ns) + np.where((np.roll(which, -1, ax) == which)[..., None], np.roll(Ns, -1, ax), Ns)) / 3
    bend = (slope(Ns, 1) * Pu).sum(axis=2) / lu ** 2 + (slope(Ns, 0) * Pv).sum(axis=2) / lv ** 2
    ridge = np.clip(bend / 110.0, -1, 1)
    rgb, rough, metal, high = np.full((SIZE, SIZE, 3), 90.0), np.full((SIZE, SIZE), 0.8), np.zeros((SIZE, SIZE)), np.zeros((SIZE, SIZE))
    photo = bpy.data.images.load(os.path.join(SRC, face["photo"]))
    photo.colorspace_settings.name = "Non-Color"
    px = np.zeros(photo.size[0] * photo.size[1] * 4, np.float32)
    photo.pixels.foreach_get(px)
    photo = px.reshape(photo.size[1], photo.size[0], 4)[..., :3].astype(float) * 255
    for p in pieces:
        k = which == p.id
        if not k.any():
            continue
        x = paint.Texels(P[k], N[k], M[k][:, :2] - 1.0, A[k], ridge[k], man)
        if p.paint == "skin":
            paint.skin(x, photo, M[k][:, :2] - 1.0, **{a: b for a, b in face.items() if a != "photo"})
        else:
            paint.PAINTS[p.paint](x, p.name)
        rgb[k], rough[k], metal[k], high[k] = x.rgb, x.rough, x.metal, x.h
    say("painted")
    # Height to slope, added to the folds.
    dx, dy = -slope(high, 1) / lu, -slope(high, 0) / lv
    steep = np.maximum(np.hypot(dx, dy) / 1.1, 1.0)
    n = np.stack([F[..., 0] + dx / steep, F[..., 1] + dy / steep, np.maximum(F[..., 2], 0.15)], axis=2)
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    shade_ = np.clip(A, 0.35, 1)               # the men in the dinghy have no harness on over what it shades
    rgb = rgb * (0.72 + 0.28 * shade_)[..., None]
    orm = np.stack([shade_, np.clip(rough, 0.04, 1), np.clip(metal, 0, 1)], axis=2)
    spread([rgb, n, orm], cover)
    say("sheet %.0f%% used" % (100 * cover.mean()))
    return np.clip(rgb / 255, 0, 1), n * 0.5 + 0.5, orm


def save(path, a, quality):
    im = bpy.data.images.new("out", SIZE, SIZE, alpha=False)
    im.colorspace_settings.name = "Non-Color"
    px = np.ones((SIZE, SIZE, 4), np.float32)
    px[..., :3] = a
    im.pixels.foreach_set(px.ravel())
    s = bpy.context.scene
    s.view_settings.view_transform = "Raw"
    s.render.image_settings.file_format = "JPEG"
    s.render.image_settings.quality = quality
    im.filepath_raw, im.file_format = path, "JPEG"
    im.save(filepath=path, quality=quality)


# --- bones ----------------------------------------------------------------------------------------------------

# Extra bones the game turns part of the way, so that cloth keeps its bulk where a limb bends or twists:
# (name, parent, the joint it sits on). `bend` ones turn half way between the two bones that meet there.
def helpers(man):
    out = []
    for s in "LR":
        out.append((f"elbow_{s}", f"arm_{s}", man.bone(f"forearm_{s}")[2], (f"arm_{s}", f"forearm_{s}")))
        out.append((f"knee_{s}", f"thigh_{s}", man.bone(f"shin_{s}")[2], (f"thigh_{s}", f"shin_{s}")))
        out.append((f"seat_{s}", "hips", man.bone(f"thigh_{s}")[2], ("hips", f"thigh_{s}")))
        out.append((f"shoulder_{s}", f"collar_{s}", man.bone(f"arm_{s}")[2], (f"collar_{s}", f"arm_{s}")))
        out.append((f"wrist_{s}", f"forearm_{s}", man.bone(f"hand_{s}")[2], None))
    return out


def nearest_weights(points, v, t, w):
    on = BVHTree.FromPolygons([tuple(q) for q in v], [tuple(int(i) for i in f) for f in t])
    out = np.zeros((len(points), w.shape[1]))
    for i, p in enumerate(points):
        at, _, k, _ = on.find_nearest(Vector(p))
        a, b, c = v[t[k]]
        at = np.array(at)
        m = np.stack([b - a, c - a], axis=1)
        u = np.clip(np.linalg.lstsq(m, at - a, rcond=None)[0], 0, 1)
        r = np.array([max(0.0, 1 - u.sum()), u[0], u[1]])
        out[i] = (r / r.sum()) @ w[t[k]]
    return out


def smooth_weights(w, t, times):
    e = np.unique(np.sort(np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]]), axis=1), axis=0)
    count = np.bincount(e.ravel(), minlength=len(w))[:, None]
    for _ in range(times):
        total = np.zeros_like(w)
        np.add.at(total, e[:, 0], w[e[:, 1]])
        np.add.at(total, e[:, 1], w[e[:, 0]])
        w = 0.5 * w + 0.5 * total / np.maximum(count, 1)
    return w


def weigh(pieces, man):
    """How much each point moves with each bone."""
    body = triangles(man.v, [[c[0] for c in f] for f in man.groups["body"]])
    s, ids = suit(man)
    suit_t, suit_w = triangles(s.v, s.faces), man.w[ids]
    lying = {}
    for p in pieces:
        if p.name in ("jacket", "trousers"):
            p.w = smooth_weights(nearest_weights(p.v, s.v, suit_t, suit_w), p.t_all, 10 if p.name == "jacket" else 6)
            lying[p.name] = p
    # Under the pad the cloth is strapped to his ribs, and goes with them whatever his arms do.
    coat = lying["jacket"]
    held = smooth_weights(coat.held[:, None], coat.t_all, 3)
    arms = [i for i, n in enumerate(man.names) if n.startswith(("collar_", "arm_", "forearm_"))]
    part = coat.w[:, arms] * held
    coat.w[:, arms] -= part
    coat.w[:, man.names.index("chest")] += part.sum(axis=1)
    jt = [lying["jacket"], lying["trousers"]]
    under_v = np.concatenate([q.v for q in jt])
    under_t = np.concatenate([jt[0].t_all, jt[1].t_all + len(jt[0].v)])
    under_w = np.concatenate([q.w for q in jt])
    names = {n: i for i, n in enumerate(man.names)}
    for p in pieces:
        if hasattr(p, "w"):
            continue
        if isinstance(p.follow, list):
            p.w = np.zeros((len(p.v), len(names)))
            for i, pairs in enumerate(p.follow):
                for b, k in pairs:
                    p.w[i, names[b]] += k
        elif p.follow == "skin":
            p.w = nearest_weights(p.v, man.v, body, man.w)
        elif p.follow == "cloth":
            if p.name.startswith(("boot", "sole")):
                p.w = nearest_weights(p.v, s.v, suit_t, suit_w)
            elif p.paint in ("steel", "brass", "button") or p.name in ("jerk_cord", "zip_thong"):
                p.w = np.repeat(nearest_weights(p.v.mean(axis=0)[None], under_v, under_t, under_w), len(p.v), axis=0)
            else:
                p.w = nearest_weights(p.v, under_v, under_t, under_w)
        else:
            p.w = np.zeros((len(p.v), len(names)))
            p.w[:, names[p.follow]] = 1
    more = helpers(man)
    for p in pieces:
        extra = np.zeros((len(p.v), len(more)))
        for i, (name, _, at, pair) in enumerate(more):
            if pair:
                a, b = names[pair[0]], names[pair[1]]
                m = np.minimum(p.w[:, a], p.w[:, b])
                extra[:, i] = 2 * m
                p.w[:, a] -= m
                p.w[:, b] -= m
            else:
                f = names["forearm_" + name[-1]]
                _, _, a, b = man.bone("forearm_" + name[-1])
                t = ((p.v - a) @ (b - a)) / ((b - a) @ (b - a))
                part = p.w[:, f] * ease(0.30, 0.95, t)
                extra[:, i] = part
                p.w[:, f] -= part
        p.w = np.concatenate([p.w, extra], axis=1)
    return man.names + [m[0] for m in more], more


# --- the file ---------------------------------------------------------------------------------------------------

def write(path, man, pieces, bones, more):
    lift = np.array([0, kit.SOLE, 0])
    blob, views, accessors = bytearray(), [], []

    def put(a, kind, target=None, limits=False):
        a = np.ascontiguousarray(a)
        code = {np.dtype("float32"): 5126, np.dtype("uint16"): 5123, np.dtype("uint32"): 5125, np.dtype("uint8"): 5121}[a.dtype]
        while len(blob) % 4:
            blob.append(0)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": a.nbytes, **({"target": target} if target else {})})
        blob.extend(a.tobytes())
        acc = {"bufferView": len(views) - 1, "componentType": code, "count": len(a), "type": kind}
        if limits:
            acc["min"], acc["max"] = a.min(axis=0).tolist(), a.max(axis=0).tolist()
        accessors.append(acc)
        return len(accessors) - 1
    nodes, root = [], {}
    for name, parent, a, _ in man.bones:
        root[name] = (parent, a)
    for name, parent, at, _ in more:
        root[name] = (parent, at)
    # Two marks with no cloth on them: where he looks from, and the middle of what each hand holds.
    marks = [("eye", "head", man.eye)]
    for s in "LR":
        k = [man.bone(f"{f}2_{s}")[2] for f in ("index", "middle", "ring", "little")]
        palm = (man.bone(f"hand_{s}")[2] + man.bone(f"middle1_{s}")[2]) / 2
        a, b = man.bone(f"index1_{s}")[2], man.bone(f"little1_{s}")[2]
        down = np.cross(b - a, man.bone(f"middle1_{s}")[2] - man.bone(f"hand_{s}")[2]) * (1 if s == "L" else -1)
        marks.append((f"grip_{s}", f"hand_{s}", 0.35 * np.mean(k, axis=0) + 0.65 * palm + down / np.linalg.norm(down) * 0.032))
    for name, parent, at in marks:
        root[name] = (parent, at)
    order = list(bones) + [m[0] for m in marks]
    index = {n: i for i, n in enumerate(order)}
    for n in order:
        parent, at = root[n]
        here = at + lift - (root[parent][1] + lift if parent else 0)
        nodes.append({"name": n, "translation": [round(float(q), 6) for q in here]})
    for n in order:
        parent = root[n][0]
        if parent:
            nodes[index[parent]].setdefault("children", []).append(index[n])
    inv = np.tile(np.eye(4, dtype=np.float32), (len(order), 1, 1))
    for n, i in index.items():
        inv[i, 3, :3] = -(root[n][1] + lift)
    skin = {"joints": list(range(len(order))), "inverseBindMatrices": put(inv.reshape(-1, 16).astype(np.float32), "MAT4"), "skeleton": index["hips"]}
    meshes = []
    for mesh in dict.fromkeys(MESHES.values()):
        rows, tris, n = [], [], 0
        for p in pieces:
            if MESHES[p.group] != mesh or not len(p.t):
                continue
            c = p.t.ravel()
            w = p.w[c]
            best = np.argsort(-w, axis=1)[:, :4]
            ww = np.take_along_axis(w, best, axis=1)
            ww = np.where(ww < 0.01, 0, ww)
            ww /= ww.sum(axis=1, keepdims=True)
            ww = np.round(ww * 255)
            ww[:, 0] += 255 - ww.sum(axis=1)
            best = np.where(ww > 0, best, 0)
            row = np.concatenate([p.v[c] + lift, p.n.reshape(-1, 3), p.uv.reshape(-1, 2), best, ww], axis=1)
            uniq, inv_ = np.unique(np.round(row, 5), axis=0, return_inverse=True)
            rows.append(uniq)
            tris.append(inv_.reshape(-1, 3) + n)
            n += len(uniq)
        r, t = np.concatenate(rows), np.concatenate(tris)
        uv = r[:, 6:8].copy()
        uv[:, 1] = 1 - uv[:, 1]
        prim = {"attributes": {"POSITION": put(r[:, :3].astype(np.float32), "VEC3", 34962, True), "NORMAL": put(r[:, 3:6].astype(np.float32), "VEC3", 34962),
                               "TEXCOORD_0": put(uv.astype(np.float32), "VEC2", 34962), "JOINTS_0": put(r[:, 8:12].astype(np.uint8), "VEC4", 34962),
                               "WEIGHTS_0": put(r[:, 12:16].astype(np.uint8), "VEC4", 34962)},
                "indices": put(t.ravel().astype(np.uint32), "SCALAR", 34963), "material": 0}
        accessors[prim["attributes"]["WEIGHTS_0"]]["normalized"] = True
        meshes.append({"name": mesh, "primitives": [prim]})
        say(f"{mesh}: {len(t)} triangles, {len(r)} points")
    first = len(nodes)
    nodes += [{"name": m["name"], "mesh": i, "skin": 0} for i, m in enumerate(meshes)]
    stem = os.path.splitext(os.path.basename(path))[0]
    doc = {"asset": {"version": "2.0", "generator": "tools/blender/build_crew.py"}, "scene": 0, "scenes": [{"name": "crew", "nodes": [index["hips"]] + list(range(first, len(nodes)))}],
           "nodes": nodes, "meshes": meshes, "skins": [skin], "accessors": accessors, "bufferViews": views, "buffers": [{"uri": stem + ".bin", "byteLength": len(blob)}],
           "materials": [{"name": "crew", "doubleSided": False, "normalTexture": {"index": 1}, "occlusionTexture": {"index": 2},
                          "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicRoughnessTexture": {"index": 2}}}],
           "textures": [{"source": i, "sampler": 0} for i in range(3)], "samplers": [{"magFilter": 9729, "minFilter": 9987}],
           "images": [{"uri": stem + k} for k in (".jpg", "_n.jpg", "_orm.jpg")]}
    with open(os.path.splitext(path)[0] + ".bin", "wb") as f:
        f.write(blob)
    with open(path, "w", newline="\n") as f:
        json.dump(doc, f, indent=1)
        f.write("\n")


def main():
    asked = sys.argv[sys.argv.index("--") + 1:]
    path, wears = os.path.abspath(asked[0]), asked[1] if len(asked) > 1 else "b10"
    kind = kit.WEARS[wears]
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    man = Man(SHAPES[wears])
    coat, coat_fine = clothes.jacket(man, **kind["cut"])
    slacks, slacks_fine = clothes.trousers(man)
    say("clothes settled")
    pieces = kit.dress(man, coat, slacks, kind) + [head_piece(man)]
    for i, p in enumerate(pieces):
        p.id = i + 1
        p.t_all = p.t = triangles(p.v, p.faces)
        m = getattr(p, "across", None)
        if m:                                              # webbing has no underside: it would share its strip of the sheet
            p.t_all = p.t = p.t[~np.isin(p.t % m, (0, m - 1)).all(axis=1)]
    for p in pieces:                                       # a twin takes its shape's triangles, turned over if mirrored
        twin = getattr(p, "twin", None)
        if twin is not None:
            p.t_all = p.t = twin.t_all[:, ::-1] if p.mirrored else twin.t_all
    body = [p for p in pieces if MESHES[p.group] == "body"]
    # Straps, zips and cords hide nothing for good. They shift as he bends, and as the mesh is simplified with
    # distance, so anything left out from under one shows as a hole in him.
    solid = lambda ps: [p for p in ps if not getattr(p, "strip", False)]
    visible(body, solid(body))
    visible([p for p in pieces if p.group == "harness"], solid([p for p in pieces if MESHES[p.group] in ("body", "harness")]))
    for g in ("mask_on", "mask_off"):
        visible([p for p in pieces if p.group == g], solid(body + [p for p in pieces if p.group == g]))
    for p in pieces:
        twin = getattr(p, "twin", None)
        if twin is not None:
            twin.keep = p.keep = twin.keep | p.keep
    total = sum(len(p.t) for p in pieces)
    say("heaviest:", sorted(((int(p.keep.sum()), p.name) for p in pieces), reverse=True)[:16])
    for p in pieces:
        p.n = corner_normals(p.v, p.t_all, p.sharp)[p.keep]
        p.t = p.t_all[p.keep]
        p.corner = corner_along(p, p.t)
        if p.paint == "skin":                       # where each corner is on the photograph
            p.corner = np.array([[p.sheet[(p.face_of[tuple(int(i) for i in f)], int(k))] for k in f] for f in p.t])
    gone = [p for p in pieces if p.keep.mean() < 0.06]     # a sliver of a hidden strap isn't worth a place on the sheet
    pieces = [p for p in pieces if p not in gone]
    say("left out, all but hidden:", sorted({p.name for p in gone}))
    say(f"{len(pieces)} pieces, {sum(len(p.t) for p in pieces)} triangles, {total - sum(len(p.t) for p in pieces)} more that nobody can see")
    own = [p for p in pieces if getattr(p, "twin", None) is None]
    flat = [unwrap(p, p.t) for p in own]
    say("unwrapped", sorted(((islands(np.unique(np.round(u.reshape(-1, 2), 6), axis=0, return_inverse=True)[1].reshape(-1, 3), u.size), p.name) for p, u in zip(own, flat)), reverse=True)[:8])
    bad = [p.name for p, u in zip(own, flat) if not np.isfinite(u).all()]
    bad += [p.name for p, u in zip(own, flat) if np.ptp(u.reshape(-1, 2), axis=0).max() > 6]
    if bad:
        raise SystemExit(f"not unwrapped: {bad}")
    for p, uv in zip(own, pack(flat)):
        p.uv = uv
    for p in pieces:
        if getattr(p, "twin", None) is not None:
            p.uv = p.twin.uv[:, ::-1] if p.mirrored else p.twin.uv
    say("packed")
    groups = {"cloth": [p for p in own if p.name in ("jacket", "trousers")], "body": [p for p in own if MESHES[p.group] == "body" and p.name not in ("jacket", "trousers")]}
    groups.update({g: [p for p in own if MESHES[p.group] == g] for g in ("harness", "mask_on", "mask_off")})
    obs = {}
    for g, ps in groups.items():
        n, v, t = 0, [], []
        for p in ps:
            v.append(p.v)
            t.append(p.t + n)
            n += len(p.v)
        ob = blender_mesh(g, np.concatenate(v), np.concatenate(t), np.concatenate([p.n for p in ps]), np.concatenate([p.uv for p in ps]))
        mark = np.concatenate([np.concatenate([p.corner + 1.0, np.full((len(p.t), 3, 1), float(p.id))], axis=2) for p in ps])
        ob.data.attributes.new("mark", "FLOAT_VECTOR", "CORNER").data.foreach_set("vector", mark.astype(np.float32).ravel())
        ob.data.attributes.new("place", "FLOAT_VECTOR", "POINT").data.foreach_set("vector", (to_blender(np.concatenate(v)) + 2.0).astype(np.float32).ravel())
        obs[g] = ob
    fine = Shell(np.concatenate([coat_fine.v, slacks_fine.v]), coat_fine.faces + [[i + len(coat_fine.v) for i in f] for f in slacks_fine.faces])
    me = bpy.data.meshes.new("fine")
    me.from_pydata([tuple(q) for q in to_blender(fine.v)], [], fine.faces)
    me.shade_smooth()
    fine_ob = bpy.data.objects.new("fine", me)
    bpy.context.scene.collection.objects.link(fine_ob)
    rgb, normal, orm = paint_sheet(own, obs, fine_ob, man, FACES[wears])
    stem = os.path.splitext(path)[0]
    save(stem + ".jpg", rgb, 92)
    save(stem + "_n.jpg", normal, 95)
    save(stem + "_orm.jpg", orm, 90)
    bones, more = weigh(pieces, man)
    write(path, man, pieces, bones, more)
    say("done")


main()
