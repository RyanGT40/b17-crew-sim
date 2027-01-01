# The cabin as the interior builder sees it: the walking route from scripts/layout.gd, and rays
# cast against the aircraft model to fit props to its walls.
#
# All points are game aircraft space: x right, y up, -z forward.
import math
import os
import re

import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import cabin

NUM = r"-?[\d.]+"


def table(src, name, width):
    """Reads `var NAME = [[...], ...]` of plain numbers out of a GDScript file."""
    block = src[src.index(f"var {name} = ["):]
    block = block[:re.search(r"\n\]|\]\]", block).end()]
    rows = re.findall(r"\[\s*(" + NUM + r"(?:\s*,\s*" + NUM + r"){" + str(width - 1) + r"})\s*\]", block)
    return [[float(v) for v in r.split(",")] for r in rows]


class Hull:
    def __init__(self, model, layout_gd):
        src = open(layout_gd).read()
        self.segs = table(src, "SEGS", 7)
        self.lintels = table(src, "LINTELS", 2)
        self.lane = table(src, "LANE", 2)
        self.duck = float(re.search(r"const DUCK := (%s)" % NUM, src).group(1))
        assert len(self.segs) >= 10 and len(self.lintels) == 4 and len(self.lane) >= 4, (self.segs, self.lintels, self.lane)
        st = src[src.index("var STATIONS = ["):]
        st = st[:st.index("\n]")]
        self.spots = []
        for m in re.finditer(r'"name": "([^"]+)", "x": (%s), "z": (%s), "exit": Vector2\((%s), (%s)\)' % ((NUM,) * 4), st):
            self.spots += [(m.group(1), float(m.group(2)), float(m.group(3))), (m.group(1) + " exit", float(m.group(4)), float(m.group(5)))]
        assert len(self.spots) == 20, self.spots  # ten stations, each with an exit

        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=model)
        every, shell = ([], [], []), ([], [], [])
        for o in bpy.data.objects:
            if o.type != "MESH" or o.name.startswith(("Gear_", "Ctl_")) or any(m and "engine" in m.name for m in o.data.materials):
                continue
            mw = o.matrix_world
            names = [m.name if m else "" for m in o.data.materials]
            is_shell = "alu" in names or "transparent" in names
            for out in (every, shell) if is_shell else (every,):
                base = len(out[0])
                out[0].extend(mw @ v.co for v in o.data.vertices)
                for p in o.data.polygons:
                    out[1].append([base + i for i in p.vertices])
                    out[2].append(names[p.material_index] if names else "")
        self.points, self.faces, self.mats = every
        self.tree = BVHTree.FromPolygons(every[0], every[1])
        self.shell_mats = shell[2]
        self.shell_tree = BVHTree.FromPolygons(shell[0], shell[1])
        for o in list(bpy.data.objects):
            bpy.data.objects.remove(o)
        for m in list(bpy.data.meshes):
            bpy.data.meshes.remove(m)
        for m in list(bpy.data.materials):
            bpy.data.materials.remove(m)

    # --- the walking route ----------------------------------------------------------------
    def seg(self, z):
        for s in self.segs:
            if s[0] <= z < s[1]:
                return s
        return self.segs[0] if z < self.segs[0][0] else self.segs[-1]

    def _mix(self, z, a, b):
        s = self.seg(z)
        t = min(max((z - s[0]) / (s[1] - s[0]), 0.0), 1.0)
        return s[a] + (s[b] - s[a]) * t

    def floor_at(self, z):
        return self._mix(z, 2, 3)

    def ceiling_at(self, z):
        """Room for a head at z, as in layout.gd."""
        c = min(self._mix(q, 5, 6) for q in (z - self.duck, z, z + self.duck))
        for lz, top in self.lintels:
            if abs(z - lz) < self.duck:
                c = min(c, top)
        return c

    def walk(self, aft):
        """The path a player's eye takes along LANE, stepped as crew.gd does: [(x, y, z), ...].
        The eye eases toward its height, so it lags behind the ceiling on the way down."""
        z, end = (self.lane[0][0], self.lane[-1][0]) if aft else (self.lane[-1][0], self.lane[0][0])
        way, dt = (1 if aft else -1), 1 / 60
        want = lambda f, c: min(f + 1.55, max(c - 0.2, f + 0.35))
        eye = want(self.floor_at(z), self.ceiling_at(z))
        out = []
        while (end - z) * way > 0:
            f, c = self.floor_at(z), self.ceiling_at(z)
            z += way * (1.4 if c - f < 1.4 else 2.4) * dt
            eye += (want(f, c) - eye) * min(1.0, dt * 12.0)
            out.append((self.lane_x(z), eye, z))
        return out

    def lane_x(self, z):
        L = self.lane
        if z <= L[0][0]:
            return L[0][1]
        for (a, xa), (b, xb) in zip(L, L[1:]):
            if z <= b:
                return xa + (xb - xa) * (z - a) / (b - a)
        return L[-1][1]

    # --- rays ---------------------------------------------------------------------------------
    @staticmethod
    def _b(p):
        return Vector((p[2], p[0], p[1]))

    def ray(self, o, d, far=3.0, shell=False):
        """(point, distance, material, normal toward the ray) or None."""
        tree, mats = (self.shell_tree, self.shell_mats) if shell else (self.tree, self.mats)
        dv = self._b(d).normalized()
        loc, nrm, idx, dist = tree.ray_cast(self._b(o), dv, far)
        if loc is None:
            return None
        if nrm.dot(dv) > 0:
            nrm = -nrm
        return Vector((loc.y, loc.z, loc.x)), dist, mats[idx], Vector((nrm.y, nrm.z, nrm.x))

    def wall(self, z, y, side=1.0):
        """|x| of the hull wall at height y, station z, on one side."""
        h = self.ray((0.0, y, z), (side, 0.0, 0.0), shell=True)
        return abs(h[0].x) if h else 1.0

    def wall_min(self, z0, z1, y0, y1, side=1.0):
        """Narrowest wall |x| over a box's z and y range, so its outer edge stays inside."""
        return min(self.wall(z, y, side) for z in (z0, (z0 + z1) / 2, z1) for y in (y0, (y0 + y1) / 2, y1))

    def skin_y(self, x, z, up, y0=0.0):
        """Height of the skin straight above or below (x, y0, z)."""
        h = self.ray((x, y0, z), (0.0, 1.0 if up else -1.0, 0.0), shell=True)
        return h[0].y if h else (1.0 if up else -1.4)

    def bulkhead(self, x, y, z, f):
        """Where the bulkhead near station z really is, seen from behind it (f=1) or ahead (f=-1)."""
        h = self.ray((x, y, z + f * 0.10), (0.0, 0.0, -f), 0.2, shell=True)
        return h[0].z if h and abs(h[3].z) > 0.9 and abs(h[0].z - z) < 0.03 else z

    def inside(self, p, slack=0.004):
        """Whether p can be seen from the middle of the cabin, give or take `slack`."""
        for y in [cabin.axis_y(p[2])] + ([0.55] if -8.45 < p[2] < cabin.STATION_4[0] else []):      # the pilots' platform hides the walls from below
            o = Vector((0.0, y, p[2]))
            d = Vector(p) - o
            h = self.ray(o, d, d.length, shell=True)
            if h is None or d.length - h[1] < slack:
                return True
        return False

    def nestle(self, z, length, y, r, side, gap):
        """|x| for a cylinder of radius r lying along the cabin at height y, `gap` off the wall."""
        turn = [math.radians(d) for d in range(-90, 91, 15)]
        return min(self.wall(z + q * length, y + r * math.sin(a), side) - r * math.cos(a) for q in (-0.5, 0.0, 0.5) for a in turn) - gap

    def skin(self, z, deg):
        """Point and inward normal of the bare skin `deg` degrees round from the top (positive
        to the right), or None where there is a window or no wall."""
        a = math.radians(deg)
        h = self.ray((0.0, cabin.axis_y(z), z), (math.sin(a), math.cos(a), 0.0), 1.7, shell=True)
        if h is None or h[2] == "transparent":
            return None
        return h[0], h[3]
