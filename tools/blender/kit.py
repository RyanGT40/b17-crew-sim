# Modelling kit shared by the build scripts: simple shapes with real-scale texture mapping,
# flat labels from the atlases, and a glTF export that points at models/textures/.
#
# Points are given in game aircraft space: x right, y up, -z forward. A Kit places them in
# Blender so that the exported file lines up with either
#   "hull"  the aircraft model (Blender x, y, z = game z, x, y; nose at -X), or
#   "game"  Godot's own axes (for parts the game places itself, such as the guns).
import json
import math
import os
import shutil
import tempfile

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
TEX = os.path.join(ROOT, "models", "textures")

# Metres covered by one repeat of each tiling sheet (textures.py).
TILE = {"skin": 1.0, "ply": 0.6, "deck": 0.75, "fabric": 1.0, "mat": 0.25, "paint": 0.5, "crinkle": 0.09, "canvas": 0.09, "vinyl": 0.16, "rubber": 0.12, "metal": 0.25, "gun": 0.4}

# name: (sheet, sRGB colour the sheet is multiplied by, metalness, roughness)
# With a sheet that has an _orm map, metalness and roughness scale that map.
MATERIALS = {
    "alu": ("skin", (255, 255, 255), 1.0, 1.0),
    "alu_plain": ("skin", (255, 255, 255), 1.0, 1.0),        # where no stringers cross it: the game leaves out their shadows
    "strut": ("strut", (255, 255, 255), 1.0, 1.0),
    "ply": ("ply", (228, 234, 240), 1.0, 1.0),
    "ply_floor": ("deck", (178, 186, 196), 1.0, 1.0),          # greyed by boots
    "spruce": ("ply", (238, 240, 236), 1.0, 1.0),
    "ply_door": ("ply", (226, 224, 216), 1.0, 0.85),         # the bulkhead doors were varnished
    "lining": ("fabric", (88, 98, 74), 1.0, 1.0),            # bronze green cotton
    "mat": ("mat", (255, 255, 255), 1.0, 1.0),
    "bronze_green": ("paint", (84, 92, 68), 1.0, 1.0),
    "olive_drab": ("paint", (94, 90, 62), 1.0, 1.1),
    "bomb_olive": ("paint", (92, 90, 60), 1.0, 1.15),
    "band_yellow": ("paint", (226, 170, 36), 1.0, 1.0),
    "zinc": ("paint", (164, 168, 88), 1.0, 1.1),              # zinc chromate primer
    "oxygen_yellow": ("paint", (236, 178, 32), 1.0, 0.75),
    "grey": ("paint", (142, 146, 143), 1.0, 0.8),              # fire extinguishers were grey
    "red": ("paint", (168, 34, 26), 1.0, 0.8),
    "tip_blue": ("paint", (92, 138, 176), 1.0, 0.8),           # incendiary rounds
    "o2_green": ("paint", (52, 108, 66), 1.0, 0.75),           # walk-around bottles, so as not to mix them up with the fixed yellow ones
    "bakelite": ("paint", (58, 38, 28), 1.0, 0.6),
    "green": ("paint", (38, 112, 62), 1.0, 0.8),
    "black": ("paint", (40, 40, 42), 1.0, 0.85),
    "crinkle": ("crinkle", (255, 255, 255), 1.0, 1.0),
    "canvas_od": ("canvas", (112, 106, 76), 1.0, 1.0),
    "canvas_tan": ("canvas", (196, 176, 134), 1.0, 1.0),
    "cushion": ("vinyl", (62, 74, 56), 1.0, 0.95),             # dark green leathercloth
    "cushion_yellow": ("canvas", (176, 146, 78), 1.0, 0.9),    # seat cushions doubled as life preservers
    "webbing": ("canvas", (186, 176, 140), 1.0, 1.0),
    "black_web": ("canvas", (62, 62, 60), 1.0, 1.0),
    "bag_yellow": ("canvas", (228, 172, 46), 1.0, 1.0),        # the emergency radio, bright enough to find in the sea
    "crate": ("deck", (136, 122, 106), 1.0, 1.0),              # stained brown
    "gun": ("gun", (255, 255, 255), 1.0, 1.0),
    "jacket": ("jacket", (255, 255, 255), 0.72, 0.5),
    "equip": ("equip", (255, 255, 255), 1.0, 1.0),
    "stores": ("stores", (255, 255, 255), 1.0, 1.0),
    "instruments": ("instruments", (255, 255, 255), 0.0, 0.3),
    "marks": ("marks", (255, 255, 255), 0.0, 0.8),
    "bare": ("metal", (206, 206, 202), 1.0, 0.86),             # plain aluminium tube and castings
    "steel": ("metal", (156, 156, 158), 1.0, 1.0),
    "dark": (None, (13, 13, 14), 0.0, 0.8),
    "brass": ("metal", (222, 176, 96), 1.0, 0.78),
    "copper": ("metal", (206, 128, 88), 1.0, 0.82),
    "rubber": ("rubber", (34, 34, 35), 1.0, 1.0),
    "lamp": (None, (255, 226, 170), 0.0, 0.4),
    "amber": (None, (214, 120, 24), 0.0, 0.25),                # the call lamps, unlit
    "radium": (None, (232, 220, 172), 0.0, 0.6),               # luminous paint, by day
    "hull": (None, (178, 180, 186), 1.0, 0.36),                # outside skin; the game swaps in its airframe shader
    "well": (None, (74, 77, 66), 0.0, 0.75),                   # outside, but in its own shade: the engine lights this
    "undercarriage": (None, (92, 92, 94), 0.6, 0.5),           # and this
    "pane": (None, (24, 30, 34), 0.0, 0.08),                   # glass with something dark behind it
    "glass": (None, (196, 214, 214), 0.0, 0.06),               # the game swaps in its glass shader
}
CUTOUT = {"jacket": 0.5, "marks": 0.45}
GLOW = {"lamp": (1.0, 0.78, 0.45)}
ALPHA = {"glass": 0.16}

# Bands of the strut sheet, as fractions from its top edge.
FLANGE, CAP, FRAME_FLANGE, WEB = (0.0, 0.25), (0.25, 0.5), (0.5, 0.75), (0.75, 1.0)


def srgb_to_linear(c):
    c /= 255.0
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


class Kit:
    def __init__(self, axes="hull"):
        self.axes = axes
        self.coll = bpy.data.collections.new("Kit")
        bpy.context.scene.collection.children.link(self.coll)
        self.parts = []            # static props, merged per material on export
        self.nodes = []            # objects exported under their own names
        self.atlas = json.load(open(os.path.join(TEX, "atlas.json")))
        self._mats = {}
        self._shift = 0

    # --- spaces ----------------------------------------------------------------------------
    def B(self, x, y=None, z=None):
        """Game point -> Blender point."""
        if y is None:
            x, y, z = x
        return Vector((z, x, y)) if self.axes == "hull" else Vector((x, -z, y))

    def G(self, v):
        """Blender point -> game point."""
        return Vector((v.y, v.z, v.x)) if self.axes == "hull" else Vector((v.x, v.z, -v.y))

    def mat(self, name):
        if name not in self._mats:
            m = bpy.data.materials.new(name)
            sheet, rgb, metal, rough = MATERIALS[name]
            m.diffuse_color = [srgb_to_linear(c) for c in rgb] + [1.0]
            self._mats[name] = m
        return self._mats[name]

    # --- finishing a shape -------------------------------------------------------------------
    def _box_uv(self, bm, material, grain):
        """Projects each face along its main axis, in metres, with `grain` (a game axis) along u."""
        sheet = MATERIALS[material][0]
        tile = TILE.get(sheet, 1.0)
        uv = bm.loops.layers.uv.verify()
        self._shift += 1
        ox, oy = (self._shift * 0.377) % 1.0, (self._shift * 0.619) % 1.0
        axis = {"x": 0, "y": 1, "z": 2}[grain]
        for f in bm.faces:
            n = self.G(f.normal)
            k = max(range(3), key=lambda i: abs(n[i]))
            rest = [i for i in range(3) if i != k]
            a, b = (axis, [i for i in rest if i != axis][0]) if axis in rest else rest
            for l in f.loops:
                g = self.G(l.vert.co)
                l[uv].uv = (g[a] / tile + ox, g[b] / tile + oy)

    def add(self, name, bm, material, smooth_angle=40.0, keep=None, grain="z", uv=True):
        """Turns a bmesh (in Blender space) into an object with shading and texture mapping."""
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.normal_update()
        if uv:
            self._box_uv(bm, material, grain)
        lim = math.radians(smooth_angle)
        for f in bm.faces:
            f.smooth = True
        for e in bm.edges:
            e.smooth = len(e.link_faces) == 2 and e.calc_face_angle(math.pi) < lim
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        me.materials.append(self.mat(material))
        ob = bpy.data.objects.new(name, me)
        self.coll.objects.link(ob)
        (keep if keep is not None else self.parts).append(ob)
        return ob

    # --- shapes ---------------------------------------------------------------------------------
    def box(self, name, lo, hi, m, bevel=0.006, keep=None, grain=None, turn=None, soft=False):
        """Box between two game corners. turn = (axis, degrees[, pivot]) tilts it; soft rounds
        the bevel, for cushions."""
        a, b = self.B(lo), self.B(hi)
        size = Vector(abs(p - q) for p, q in zip(a, b))
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.scale(bm, vec=size, verts=bm.verts)
        bmesh.ops.translate(bm, vec=(a + b) / 2, verts=bm.verts)
        if bevel > 0 and min(size) > bevel * 2.5:
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=4 if soft else 1, profile=0.5, affect="EDGES")
        if grain is None:
            d = [abs(hi[i] - lo[i]) for i in range(3)]
            grain = "xyz"[d.index(max(d))]
        ob = self.add(name, bm, m, keep=keep, grain=grain, smooth_angle=85 if soft else 30)
        if turn:
            self.turn(ob, *turn)
        return ob

    def cushion(self, name, c, size, m, turn=0.0, crown=0.010, sat=0.0, keep=None):
        """A stuffed cushion centred at c. size is (x, y, z), and the smallest is its thickness.
        It has full edges with a piped seam round the middle, a crowned top (or front), and a
        dip of `sat` where people sit. turn tilts it about x, in degrees. Returns a function
        giving the surface point, and the direction off it, at (a, b) from the middle."""
        k = size.index(min(size))
        u, v = [i for i in range(3) if i != k]
        A, B, T = size[u] / 2, size[v] / 2, size[k] / 2
        R = min(T * 0.75, A * 0.5, B * 0.5)
        front = 1 if k == 1 else -1             # a back cushion's front looks forward
        ca, sa = math.cos(math.radians(turn)), math.sin(math.radians(turn))

        def full(d):
            q = 1 - min(max(d, 0.0), R) / R
            return math.sqrt(max(0.0, 1 - q * q))

        def at(a, b, top=True):
            w = T * full(A - abs(a)) * full(B - abs(b)) * (1 if top else -1)
            s, r = a / A, b / B
            if top:
                w += (1 - s * s) * (1 - r * r) * (crown - sat * math.exp(-(s / 0.6) ** 2 - ((r - 0.1) / 0.55) ** 2))
            s, r = (abs(a) - A + R) / R, (abs(b) - B + R) / R
            if s > 0 and r > 0:                 # round the corners off
                a, b = (math.copysign(A - R + R * s * math.sqrt(1 - r * r / 2), a),
                        math.copysign(B - R + R * r * math.sqrt(1 - s * s / 2), b))
            p = [0.0] * 3
            p[u], p[v], p[k] = a, b, w * front
            return Vector((c[0] + p[0], c[1] + p[1] * ca - p[2] * sa, c[2] + p[1] * sa + p[2] * ca))

        def steps(L):
            n = max(2, round(2 * (L - R) / 0.06))
            rim = [0.0, 0.08, 0.3, 0.65]
            return [-L + R * q for q in rim] + [(L - R) * (2 * i / n - 1) for i in range(n + 1)] + [L - R * q for q in reversed(rim)]
        U, V = steps(A), steps(B)
        bm = bmesh.new()
        top, low = [], []
        for i, a in enumerate(U):
            top.append([bm.verts.new(self.B(at(a, b))) for b in V])
            low.append([top[i][j] if i in (0, len(U) - 1) or j in (0, len(V) - 1) else bm.verts.new(self.B(at(a, b, False)))
                        for j, b in enumerate(V)])
        for g in (top, low):
            for i in range(len(U) - 1):
                for j in range(len(V) - 1):
                    bm.faces.new((g[i][j], g[i + 1][j], g[i + 1][j + 1], g[i][j + 1]))
        self.add(name, bm, m, keep=keep, grain="x", smooth_angle=80)
        rim = [at(a, V[0]) for a in U] + [at(U[-1], b) for b in V[1:]] + [at(a, V[-1]) for a in U[-2::-1]] + [at(U[0], b) for b in V[-2:0:-1]]
        self.tube(name + "_piping", rim, 0.0035, m, seg=5, keep=keep, closed=True)

        def surface(a, b, lift=0.0):
            p, e = at(a, b), 0.004
            n = (at(a + e, b) - p).cross(at(a, b + e) - p).normalized()
            if n.dot(p - at(a, b, False)) < 0:
                n = -n
            return p + n * lift, n
        return surface

    def strap(self, name, path, width, m, thick=0.0025, keep=None):
        """Flat webbing along path = [(point, direction off what it lies on), ...]."""
        bm = bmesh.new()
        rows, w = [], width / 2
        for i, (p, up) in enumerate(path):
            t = (path[min(i + 1, len(path) - 1)][0] - path[max(i - 1, 0)][0]).normalized()
            side = t.cross(up).normalized()
            up = side.cross(t)
            rows.append([bm.verts.new(self.B(p + side * a + up * b)) for a, b in ((-w, 0), (-w, thick), (w, thick), (w, 0))])
        for a, b in zip(rows, rows[1:]):
            for i in range(4):
                bm.faces.new((a[i], a[(i + 1) % 4], b[(i + 1) % 4], b[i]))
        bm.faces.new(rows[0])
        bm.faces.new(rows[-1])
        return self.add(name, bm, m, keep=keep, grain="x", smooth_angle=50)

    def turn(self, ob, axis, deg, pivot=None):
        """Rotates a finished part about a game axis (right-handed) through a game point."""
        ax = {"x": (1, 0, 0), "y": (0, 1, 0), "z": (0, 0, 1)}[axis]
        if pivot is None:
            c = [self.G(v.co) for v in ob.data.vertices]
            pivot = tuple((min(p[i] for p in c) + max(p[i] for p in c)) / 2 for i in range(3))
        p = self.B(pivot)
        ob.data.transform(Matrix.Translation(p) @ Matrix.Rotation(math.radians(deg), 4, self.B(ax)) @ Matrix.Translation(-p))

    def lathe(self, name, profile, origin, axis, m, seg=20, keep=None, start=0.0, caps=True):
        """Spins profile [(distance along axis, radius), ...] about `axis` ('x','y','z' or a game
        vector) through the game point `origin`. caps closes the two ends."""
        d = Vector({"x": (1, 0, 0), "y": (0, 1, 0), "z": (0, 0, 1)}[axis] if isinstance(axis, str) else axis).normalized()
        ref = Vector((0, 1, 0)) if abs(d.y) < 0.9 else Vector((1, 0, 0))
        u = ref.cross(d).normalized()
        v = d.cross(u)
        o = Vector(origin)
        bm = bmesh.new()
        rings = []
        for t, r in profile:
            c = o + d * t
            if r < 1e-6:
                rings.append([bm.verts.new(self.B(c))])
            else:
                rings.append([bm.verts.new(self.B(c + (u * math.cos(a) + v * math.sin(a)) * r))
                              for a in (start + 2 * math.pi * i / seg for i in range(seg))])
        for p, q in zip(rings, rings[1:]):
            for i in range(seg):
                j = (i + 1) % seg
                if len(p) == 1 and len(q) == 1:
                    continue
                if len(p) == 1:
                    bm.faces.new((p[0], q[j], q[i]))
                elif len(q) == 1:
                    bm.faces.new((p[i], p[j], q[0]))
                else:
                    bm.faces.new((p[i], p[j], q[j], q[i]))
        for r in (rings[0], rings[-1]):
            if caps and len(r) > 2:
                bm.faces.new(r)
        return self.add(name, bm, m, keep=keep)

    def cyl(self, name, c, r, length, axis, m, r2=None, seg=16, keep=None, bevel=0.0):
        """Cylinder centred at c; r at the low end of the axis, r2 at the high end."""
        r2 = r if r2 is None else r2
        h = length / 2
        prof = [(-h, r), (h, r2)] if not bevel else [(-h, r - bevel), (-h + bevel, r), (h - bevel, r2), (h, r2 - bevel)]
        return self.lathe(name, prof, c, axis, m, seg=seg, keep=keep)

    def tube(self, name, pts, r, m, seg=8, keep=None, closed=False):
        """Round pipe through game points, mitred at the corners. r may be a list, one per point."""
        P = [Vector(p) for p in pts]
        n = len(P)
        bm = bmesh.new()
        rings = []
        prev = None
        for i, p in enumerate(P):
            a = P[(i - 1) % n] if closed or i > 0 else None
            b = P[(i + 1) % n] if closed or i < n - 1 else None
            t = ((p - a).normalized() if a is not None else Vector()) + ((b - p).normalized() if b is not None else Vector())
            t.normalize()
            if prev is None:
                ref = Vector((0, 1, 0)) if abs(t.y) < 0.9 else Vector((1, 0, 0))
                u = ref.cross(t).normalized()
            else:
                u = (prev - t * prev.dot(t)).normalized()
            prev = u
            v = t.cross(u)
            rings.append([bm.verts.new(self.B(p + (u * math.cos(2 * math.pi * k / seg) + v * math.sin(2 * math.pi * k / seg)) * (r[i] if isinstance(r, list) else r))) for k in range(seg)])
        pairs = list(zip(rings, rings[1:])) + ([(rings[-1], rings[0])] if closed else [])
        for p, q in pairs:
            for k in range(seg):
                j = (k + 1) % seg
                bm.faces.new((p[k], p[j], q[j], q[k]))
        if not closed:
            bm.faces.new(rings[0])
            bm.faces.new(rings[-1])
        return self.add(name, bm, m, keep=keep, smooth_angle=60)

    def bend(self, pts, radius, steps=5):
        """Rounds the corners of a polyline, for pipes and cables."""
        P = [Vector(p) for p in pts]
        out = [P[0]]
        for a, b, c in zip(P, P[1:], P[2:]):
            d1, d2 = (a - b), (c - b)
            k = min(radius, d1.length * 0.45, d2.length * 0.45)
            p, q = b + d1.normalized() * k, b + d2.normalized() * k
            for i in range(steps + 1):
                t = i / steps
                out.append(p * (1 - t) ** 2 + b * 2 * t * (1 - t) + q * t * t)
        out.append(P[-1])
        return [tuple(p) for p in out]

    def prism(self, name, outline, axis, a, b, m, bevel=0.0, keep=None, grain=None):
        """Extrudes a 2-D outline along a game axis from a to b. The outline's two numbers are
        the remaining axes in x, y, z order."""
        i = "xyz".index(axis)
        rest = [j for j in range(3) if j != i]

        def pt(p, t):
            v = [0.0] * 3
            v[i], v[rest[0]], v[rest[1]] = t, p[0], p[1]
            return self.B(v)

        bm = bmesh.new()
        lo = [bm.verts.new(pt(p, a)) for p in outline]
        hi = [bm.verts.new(pt(p, b)) for p in outline]
        n = len(outline)
        bm.faces.new(lo)
        bm.faces.new(hi)
        for k in range(n):
            bm.faces.new((lo[k], lo[(k + 1) % n], hi[(k + 1) % n], hi[k]))
        if bevel:
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=1, affect="EDGES")
        return self.add(name, bm, m, keep=keep, grain=grain or axis, smooth_angle=30)

    def block(self, name, a, b, m, keep=None):
        """A block between two four-cornered faces, each four game points in the same order."""
        bm = bmesh.new()
        a, b = ([bm.verts.new(self.B(p)) for p in q] for q in (a, b))
        bm.faces.new(a)
        bm.faces.new(b)
        for i in range(4):
            j = (i + 1) % 4
            bm.faces.new((a[i], a[j], b[j], b[i]))
        return self.add(name, bm, m, keep=keep, grain="y", smooth_angle=30)

    def sweep(self, name, section, frames, m, bands=None, u0=0.0, keep=None, caps=True, roots=None):
        """Runs an open or closed cross-section along frames [(point, side, up), ...] (game
        vectors). section = [(side, up), ...]. bands gives each strip its part of the strut
        sheet; u runs along the sweep at the sheet's 0.5 m repeat. roots gives, for each frame, a
        point to use for the section's first one: where a frame's edge meets an uneven wall."""
        bm = bmesh.new()
        uv = bm.loops.layers.uv.verify()
        at = [[Vector(p) + Vector(s) * a + Vector(u) * b for a, b in section] for p, s, u in frames]
        for row, q in zip(at, roots or []):
            row[0] = Vector(q)
        rows = [[bm.verts.new(self.B(q)) for q in row] for row in at]
        dist, run = [u0], u0
        for (p, _, _), (q, _, _) in zip(frames, frames[1:]):
            run += (Vector(q) - Vector(p)).length
            dist.append(run)
        n = len(section)
        for i in range(len(rows) - 1):
            for k in range(n - 1):
                f = bm.faces.new((rows[i][k], rows[i][k + 1], rows[i + 1][k + 1], rows[i + 1][k]))
                t0, t1 = bands[k] if bands else (0.25, 0.5)
                for l, (row, side) in zip(f.loops, ((i, t0), (i, t1), (i + 1, t1), (i + 1, t0))):
                    l[uv].uv = (dist[row] / 0.5, 1.0 - side)
        if caps and n > 2:
            for r in (rows[0], rows[-1]):
                try:
                    f = bm.faces.new(r)
                    for l in f.loops:
                        l[uv].uv = (0.3, 0.6)
                except ValueError:
                    pass
        return self.add(name, bm, m, keep=keep, uv=False, smooth_angle=30)

    # --- labels -----------------------------------------------------------------------------------
    def face(self, name, region, centre, right, up, width=None, height=None, sheet="equip", lift=0.0, keep=None, mirror=False, uv_rect=None):
        """A flat picture from an atlas. right and up are game directions as seen by the reader;
        size defaults to the region's real size."""
        x0, y0, x1, y1, w_mm, h_mm = self.atlas[sheet][region]
        if uv_rect is not None:  # a picture supplied by the game, e.g. the navigator's chart
            x0, y0, x1, y1 = uv_rect
        if width is None and height is None:
            width, height = w_mm / 1000.0, h_mm / 1000.0
        elif height is None:
            height = width * h_mm / w_mm
        elif width is None:
            width = height * w_mm / h_mm
        r, u = Vector(right).normalized(), Vector(up).normalized()
        n = r.cross(u)
        c = Vector(centre) + n * lift
        bm = bmesh.new()
        uv = bm.loops.layers.uv.verify()
        corners = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
        vs = [bm.verts.new(self.B(c + r * (a * width / 2) + u * (b * height / 2))) for a, b in corners]
        f = bm.faces.new(vs)
        for l, (a, b) in zip(f.loops, corners):
            l[uv].uv = (x0 if a < 0 else x1, 1.0 - (y1 if b < 0 else y0))
        f.normal_update()
        if self.G(f.normal).dot(n) < 0:
            f.normal_flip()
        return self._flat(name, bm, sheet, keep)

    def _flat(self, name, bm, m, keep):
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        me.materials.append(self.mat(m))
        ob = bpy.data.objects.new(name, me)
        self.coll.objects.link(ob)
        (keep if keep is not None else self.parts).append(ob)
        return ob

    def wrap(self, name, region, origin, axis, up, r, height, facing, sheet="marks", keep=None, seg=10):
        """A label wrapped round a cylinder of radius r. axis: the cylinder's game direction,
        which the text's `up` follows when up is 'axis', or runs along when it is 'round'.
        facing: game direction the middle of the label looks."""
        x0, y0, x1, y1, w_mm, h_mm = self.atlas[sheet][region]
        width = height * w_mm / h_mm
        d = Vector(axis).normalized()
        f0 = Vector(facing)
        f0 = (f0 - d * f0.dot(d)).normalized()
        side = d.cross(f0)                          # to the reader's right, with the axis pointing up
        o = Vector(origin)
        bm = bmesh.new()
        uv = bm.loops.layers.uv.verify()
        arc, along = (width, height) if up == "axis" else (height, width)
        half = arc / 2 / r
        cols = []
        for i in range(seg + 1):
            t = -half + 2 * half * i / seg
            n = f0 * math.cos(t) + side * math.sin(t)
            cols.append([bm.verts.new(self.B(o + n * r + d * s)) for s in (-along / 2, along / 2)])
        for i in range(seg):
            f = bm.faces.new((cols[i][0], cols[i + 1][0], cols[i + 1][1], cols[i][1]))
            for l, (a, b) in zip(f.loops, ((i, 0), (i + 1, 0), (i + 1, 1), (i, 1))):
                s, t = a / seg, b
                if up == "axis":
                    p, q = s, t
                else:                               # text runs along the axis, its top toward -arc
                    p, q = t, 1 - s
                l[uv].uv = (x0 + (x1 - x0) * p, 1.0 - (y1 + (y0 - y1) * q))
            f.smooth = True
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        for f in bm.faces:
            c = self.G(f.calc_center_median()) - o
            if self.G(f.normal).dot(c - d * c.dot(d)) < 0:
                f.normal_flip()
        return self._flat(name, bm, sheet, keep)

    # --- output ---------------------------------------------------------------------------------------
    def join(self, name, obs, origin=None):
        """Merges objects into one node, with its origin at a game point."""
        bpy.ops.object.select_all(action="DESELECT")
        for o in obs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = obs[0]
        if len(obs) > 1:
            bpy.ops.object.join()
        ob = bpy.context.view_layer.objects.active
        ob.name = ob.data.name = name
        if origin is not None:
            p = self.B(origin)
            ob.data.transform(Matrix.Translation(-p))
            ob.location = p
        self.nodes.append(ob)
        return ob

    def merge(self, prefix, zone=None):
        """Merges the static props, one object per material; and per zone, if zone(point) gives
        the name of the one that a part's middle is in."""
        groups = {}
        for ob in self.parts:
            name = ob.data.materials[0].name
            if zone:
                vs = [self.G(v.co) for v in ob.data.vertices]
                name = zone((min(vs, key=lambda v: v.z) + max(vs, key=lambda v: v.z)) / 2) + "_" + name
            groups.setdefault(name, []).append(ob)
        for name, obs in sorted(groups.items()):
            self.join(prefix + name, obs, origin=(0, 0, 0))
        self.parts = []

    def triangles(self):
        return sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in self.coll.objects if o.type == "MESH")

    def export(self, path):
        path = os.path.abspath(path)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        bpy.ops.object.select_all(action="DESELECT")
        for o in self.coll.objects:
            o.select_set(True)
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLTF_SEPARATE", use_selection=True,
                                  export_apply=True, export_yup=True, export_tangents=False,
                                  export_vertex_color="NAME", export_vertex_color_name="Shade")
        dress(path)


def dress(path):
    """Gives a glTF's materials their sheets from models/textures/, by material name."""
    with open(path) as f:
        doc = json.load(f)
    rel = os.path.relpath(TEX, os.path.dirname(path)).replace(os.sep, "/")
    images = doc.setdefault("images", [])
    textures = doc.setdefault("textures", [])
    samplers = doc.setdefault("samplers", [])
    samplers.append({"magFilter": 9729, "minFilter": 9987, "wrapS": 10497, "wrapT": 10497})
    sampler = len(samplers) - 1
    index = {}

    def tex(sheet, kind):
        base = sheet + kind
        for ext in (".jpg", ".png"):
            if os.path.exists(os.path.join(TEX, base + ext)):
                if base not in index:
                    images.append({"uri": f"{rel}/{base}{ext}"})
                    textures.append({"source": len(images) - 1, "sampler": sampler})
                    index[base] = len(textures) - 1
                return {"index": index[base]}
        return None

    for m in doc.get("materials", []):
        if m["name"] not in MATERIALS:
            continue
        sheet, rgb, metal, rough = MATERIALS[m["name"]]
        pbr = m.setdefault("pbrMetallicRoughness", {})
        pbr["baseColorFactor"] = [round(srgb_to_linear(c), 4) for c in rgb] + [1.0]
        pbr["metallicFactor"], pbr["roughnessFactor"] = metal, min(rough, 1.0)
        if sheet:
            pbr["baseColorTexture"] = tex(sheet, "")
            n, o = tex(sheet, "_n"), tex(sheet, "_orm")
            if n:
                m["normalTexture"] = n
            if o:
                pbr["metallicRoughnessTexture"] = o
                m["occlusionTexture"] = o
        if m["name"] in CUTOUT:
            m["alphaMode"], m["alphaCutoff"] = "MASK", CUTOUT[m["name"]]
        if m["name"] in ALPHA:
            m["alphaMode"] = "BLEND"
            pbr["baseColorFactor"][3] = ALPHA[m["name"]]
        if m["name"] in GLOW:
            m["emissiveFactor"] = list(GLOW[m["name"]])
        m["doubleSided"] = True
    with open(path, "w") as f:
        json.dump(doc, f, indent=1)
