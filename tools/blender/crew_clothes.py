# The jacket and trousers. Each is cut from the body suit that comes with MakeHuman's mesh, moved out to
# make room for the heated suit and lining, and given more cloth than it needs. Blender's cloth simulation then
# settles it on the man with the cuffs, waist and neck held, so the spare length gathers into folds the way it
# does in the 398th's photographs.
import hashlib
import os
import tempfile

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

from crew_paint import ease, fbm

CACHE = os.path.join(tempfile.gettempdir(), "b17_crew_cache")


def to_blender(p):
    p = np.asarray(p, float)
    return np.stack([p[..., 0], -p[..., 2], p[..., 1]], axis=-1)


def to_game(p):
    p = np.asarray(p, float)
    return np.stack([p[..., 0], p[..., 2], -p[..., 1]], axis=-1)


class Shell:
    """A mesh in game space: points and faces, with a name for each vertex's place along the limbs."""

    def __init__(self, v, faces):
        self.v, self.faces = np.asarray(v, float), [list(f) for f in faces]

    def bm(self):
        b = bmesh.new()
        for p in to_blender(self.v):
            b.verts.new(p)
        b.verts.ensure_lookup_table()
        for f in self.faces:
            b.faces.new([b.verts[i] for i in f])
        b.normal_update()
        return b

    @staticmethod
    def of(b):
        b.verts.index_update()
        return Shell(to_game([v.co for v in b.verts]), [[v.index for v in f.verts] for f in b.faces])

    def normals(self):
        n = np.zeros_like(self.v)
        for f in self.faces:
            p = self.v[f]
            k = np.cross(p[1] - p[0], p[2] - p[0])
            if len(f) == 4:
                k = np.cross(p[2] - p[0], p[3] - p[1])
            n[f] += k
        return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)

    def cut(self, at, keep):
        """Keeps the side of the plane through `at` that `keep` points to, in game space."""
        b = self.bm()
        bmesh.ops.bisect_plane(b, geom=b.verts[:] + b.edges[:] + b.faces[:], dist=1e-5, plane_co=Vector(to_blender(at)),
                               plane_no=Vector(to_blender(keep)), clear_inner=True)
        bmesh.ops.remove_doubles(b, verts=b.verts, dist=0.004)
        out = Shell.of(b)
        b.free()
        return out

    def finer(self, times=1):
        """Smoothly subdivided. The points it had come first, in the same order."""
        me = bpy.data.meshes.new("finer")
        me.from_pydata([tuple(p) for p in self.v], [], self.faces)
        ob = bpy.data.objects.new("finer", me)
        bpy.context.scene.collection.objects.link(ob)
        m = ob.modifiers.new("s", "SUBSURF")
        m.levels = m.render_levels = times
        m.boundary_smooth = "PRESERVE_CORNERS"
        done = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
        out = Shell([v.co[:] for v in done.vertices], [list(p.vertices) for p in done.polygons])
        bpy.data.objects.remove(ob)
        return out

    def evened(self, times=80):
        """The same surface with its points spread evenly. The suit packs its rows across the chest closer than
        cloth can lie to itself, and the simulation pushes them apart into a crease."""
        pairs = np.array(sorted({tuple(sorted(e)) for f in self.faces for e in zip(f, f[1:] + f[:1])}))
        count = np.bincount(pairs.ravel(), minlength=len(self.v))[:, None]
        on, v = tree(self), self.v.copy()
        rim = np.zeros(len(v), bool)
        for loop in self.rims():
            rim[loop] = True
        for k in range(times):
            total = np.zeros_like(v)
            np.add.at(total, pairs[:, 0], v[pairs[:, 1]])
            np.add.at(total, pairs[:, 1], v[pairs[:, 0]])
            v[~rim] += 0.5 * (total / count - v)[~rim]
            for i in np.flatnonzero(~rim):
                v[i] = on.find_nearest(Vector(v[i]))[0]
        return Shell(v, self.faces)

    def relaxed(self, times):
        """Smoothed, so that no muscle shows through thick cloth. Each rim is only smoothed along itself."""
        pairs = np.array(sorted({tuple(sorted(e)) for f in self.faces for e in zip(f, f[1:] + f[:1])}))
        count = np.bincount(pairs.ravel(), minlength=len(self.v))[:, None]
        v, rim = self.v.copy(), [i for loop in self.rims() for i in loop]
        for _ in range(times):
            total = np.zeros_like(v)
            np.add.at(total, pairs[:, 0], v[pairs[:, 1]])
            np.add.at(total, pairs[:, 1], v[pairs[:, 0]])
            v += np.where(count > 0, 0.5 * (total / np.maximum(count, 1) - v), 0)
            v[rim] = self.v[rim]
        for loop in self.rims():
            for _ in range(times):
                v[loop] = (np.roll(v[loop], 1, 0) + 2 * v[loop] + np.roll(v[loop], -1, 0)) / 4
        return Shell(v, self.faces)

    def rims(self):
        """The loops of vertices round each opening."""
        count = {}
        for f in self.faces:
            for a, b in zip(f, f[1:] + f[:1]):
                count[frozenset((a, b))] = count.get(frozenset((a, b)), 0) + 1
        near = {}
        for e, n in count.items():
            if n == 1:
                a, b = e
                near.setdefault(a, []).append(b)
                near.setdefault(b, []).append(a)
        out, left = [], set(near)
        while left:
            loop = [left.pop()]
            while True:
                step = [q for q in near[loop[-1]] if q in left]
                if not step:
                    break
                loop.append(step[0])
                left.discard(step[0])
            out.append(loop)
        return out


def suit(man):
    faces = [[c[0] for c in f] for f in man.groups["helper-tights"]]
    ids = sorted({i for f in faces for i in f})
    at = {i: n for n, i in enumerate(ids)}
    return Shell(man.v[ids], [[at[i] for i in f] for f in faces]), np.array(ids)


def along(man, p, names):
    """How far along a chain of bones each point lies: metres from its root, and the bone's direction there."""
    best = np.full(len(p), np.inf)
    s, d = np.zeros(len(p)), np.zeros((len(p), 3))
    start = 0.0
    for name in names:
        _, _, a, b = man.bone(name)
        L = np.linalg.norm(b - a)
        t = (p - a) @ (b - a) / L
        near = np.linalg.norm(p - a - np.clip(t, 0, L)[:, None] * (b - a) / L, axis=1)
        pick = near < best - 1e-6
        best[pick], s[pick], d[pick] = near[pick], start + t[pick], (b - a) / L
        start += L
    return s, d, best


def settle(name, shell, rest, hold, body, frames=70, stiff=40.0, bend=60.0, weight=0.5, grip=4.0, gravity=1.0, itself=True):
    """Lets the cloth go. rest: the same points laid out at the lengths the cloth wants. hold: 1 for
    each point that is kept where it starts. body: what it lies on. Returns the points afterwards."""
    key = hashlib.sha1(repr(("slack", frames, stiff, bend, weight, grip, gravity, itself, bpy.app.version)).encode())
    for a in (shell.v, rest, hold, body.v):
        key.update(np.round(np.asarray(a, float), 5).tobytes())
    saved = os.path.join(CACHE, f"{name}_{key.hexdigest()[:16]}.npy")
    if os.path.exists(saved):
        return np.load(saved)
    sc = bpy.context.scene
    made = []

    def put(n, s):
        me = bpy.data.meshes.new(n)
        me.from_pydata([tuple(p) for p in to_blender(s.v)], [], s.faces)
        ob = bpy.data.objects.new(n, me)
        sc.collection.objects.link(ob)
        made.append(ob)
        return ob
    under = put("under", body)
    under.modifiers.new("hit", "COLLISION")
    under.collision.thickness_outer = 0.004
    under.collision.cloth_friction = grip
    ob = put(name, shell)
    ob.shape_key_add(name="Basis")
    k = ob.shape_key_add(name="rest")
    k.value = 0.0                               # a new key comes switched on, and the cloth would start with no slack
    for i, p in enumerate(to_blender(rest)):
        k.data[i].co = p
    g = ob.vertex_groups.new(name="hold")
    for i, w in enumerate(hold):
        if w > 0:
            g.add([i], float(w), "REPLACE")
    m = ob.modifiers.new("cloth", "CLOTH")
    c, h = m.settings, m.collision_settings
    c.quality = 9
    c.mass = weight
    c.tension_stiffness = c.compression_stiffness = stiff
    c.shear_stiffness = stiff * 0.4
    c.bending_stiffness = bend
    c.tension_damping = c.compression_damping = 12
    c.shear_damping = 8
    c.bending_damping = 1.0
    c.air_damping = 2.0
    c.vertex_group_mass = "hold"
    c.pin_stiffness = 20
    c.rest_shape_key = k
    c.use_dynamic_mesh = False
    c.effector_weights.gravity = gravity
    h.collision_quality = 4
    h.distance_min = 0.004
    h.use_self_collision = itself
    h.self_distance_min = 0.002
    h.self_friction = grip
    m.point_cache.frame_start, m.point_cache.frame_end = 1, frames
    sc.frame_start, sc.frame_end = 1, frames
    begin = to_blender(shell.v)
    for f in range(1, frames + 1):
        sc.frame_set(f)
        done = ob.evaluated_get(bpy.context.evaluated_depsgraph_get())
        now = np.array([v.co for v in done.data.vertices])
        far = np.linalg.norm(now - begin, axis=1)
        if not far.max() < 0.25:
            first = np.argsort(-np.nan_to_num(far, nan=1e9))[:4]
            raise SystemExit(f"{name}: the simulation blew up at frame {f}, from {np.round(to_game(begin[first]), 3).tolist()}. "
                             "Look for cloth that starts inside what it lies on, or inside itself.")
    out = to_game(now)
    pairs = np.array(sorted({tuple(sorted(e)) for f in shell.faces for e in zip(f, f[1:] + f[:1])}))
    have, want = (np.linalg.norm(a[pairs[:, 0]] - a[pairs[:, 1]], axis=1) for a in (out, rest))
    print(f"{name}: edges hold {have.sum() / want.sum():.3f} of the length they want; where there's slack, {np.median((have / want)[want > 1.05 * np.linalg.norm(shell.v[pairs[:, 0]] - shell.v[pairs[:, 1]], axis=1)]):.3f}")
    for o in made:
        bpy.data.objects.remove(o)
    os.makedirs(CACHE, exist_ok=True)
    np.save(saved, out)
    return out


def tree(shell):
    return BVHTree.FromPolygons([tuple(p) for p in shell.v], shell.faces)


def envelope(shells, cell=0.006):
    """One closed skin round several garments, without the layers hidden inside it. Straps are laid on this:
    laid on the garments themselves, they slip in under a hem."""
    v, f = [], []
    for s in shells:
        n = len(v)
        v += [tuple(p) for p in s.v]
        f += [[i + n for i in q] for q in s.faces]
        for ring in Shell(s.v, s.faces).rims():
            v.append(tuple(np.asarray(s.v)[ring].mean(axis=0)))
            f += [[ring[k] + n, ring[(k + 1) % len(ring)] + n, len(v) - 1] for k in range(len(ring))]
    me = bpy.data.meshes.new("envelope")
    me.from_pydata(v, [], f)
    ob = bpy.data.objects.new("envelope", me)
    bpy.context.scene.collection.objects.link(ob)
    m = ob.modifiers.new("r", "REMESH")
    m.mode, m.voxel_size = "VOXEL", cell
    done = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    out = Shell([q.co[:] for q in done.vertices], [list(p.vertices) for p in done.polygons])
    bpy.data.objects.remove(ob)
    return out


def lightened(shell, count):
    """The same cloth in about `count` triangles, close where it folds and wide where it's smooth."""
    me = bpy.data.meshes.new("light")
    me.from_pydata([tuple(p) for p in shell.v], [], shell.faces)
    ob = bpy.data.objects.new("light", me)
    bpy.context.scene.collection.objects.link(ob)
    m = ob.modifiers.new("d", "DECIMATE")
    m.ratio, m.use_collapse_triangulate = count / sum(len(f) - 2 for f in shell.faces), True
    done = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    out = Shell([q.co[:] for q in done.vertices], [list(p.vertices) for p in done.polygons])
    bpy.data.objects.remove(ob)
    return out


def turned_in(shell, by=0.018, up=0.012):
    """A hem at every opening: the cloth turned inwards, so that nothing shows between it and what it ends on."""
    v, f = shell.v, [list(q) for q in shell.faces]
    after = {(a, b) for q in f for a, b in zip(q, q[1:] + q[:1])}
    for ring in shell.rims():
        p = v[ring]
        mid = p.mean(axis=0)
        near = np.argsort(np.linalg.norm(v - mid, axis=1))[:400]
        back = v[near].mean(axis=0) - mid                       # towards the rest of the garment
        inward = (mid - p) / np.linalg.norm(mid - p, axis=1, keepdims=True)
        n, m = len(v), len(ring)
        v = np.concatenate([v, p + inward * by + back / np.linalg.norm(back) * up])
        for i in range(m):
            a, b, a2, b2 = ring[i], ring[(i + 1) % m], n + i, n + (i + 1) % m
            f.append([b, a, a2, b2] if (a, b) in after else [a, b, b2, a2])
    return Shell(v, f)


def rippled(shell, run, where, seed, size=0.004, apart=0.042):
    """Faint uneven ripples across a sleeve or leg, for its folds to start from. Perfectly smooth cloth with
    length to spare is squeezed instead of folding. run: metres along the limb."""
    wander = 1.1 * fbm(shell.v, 0.11, seed) + 0.5 * fbm(shell.v, 0.045, seed + 9)
    wave = np.sin(2 * np.pi * (run / apart + wander)) * (0.55 + 0.45 * fbm(shell.v, 0.07, seed + 5))
    return Shell(shell.v + shell.normals() * (size * wave * where)[:, None], shell.faces)


def lifted(shell, body, gap):
    """Cloth with every point at least `gap` off the body. Cloth that starts nearer than it can lie explodes."""
    on, v = tree(body), shell.v.copy()
    for turn in range(3):
        for i, p in enumerate(v):
            at, n, _, _ = on.find_nearest(Vector(p))
            d = (Vector(p) - at).dot(n)
            if d < gap:
                v[i] = at + n * gap
        if turn < 2:
            v = Shell(v, shell.faces).relaxed(1).v
    return Shell(v, shell.faces)


def creased(shell, man, deep=0.0060, apart=0.031, seed=21):
    """Worn hide: rings of creases round each sleeve from just above the elbow to the cuff, and long drapes above
    them. Hide keeps the folds it has been worn into, and cloth simulated from new has none, so these are pressed
    in to match the jackets in the Darner crew's photograph. deep: metres from ridge to valley."""
    v, n, move = shell.v, shell.relaxed(4).normals(), np.zeros(len(shell.v))
    valley = lambda turns: np.abs(np.sin(np.pi * turns)) ** 0.7                 # sharp at the bottom, broad on top
    for side in "LR":
        k = np.flatnonzero((v[:, 0] < 0) == (side == "L"))
        p, s = v[k], seed + (40 if side == "R" else 0)
        (_, _, a, elbow), (_, _, _, wrist) = man.bone("arm_" + side), man.bone("forearm_" + side)
        upper, end = np.linalg.norm(elbow - a), np.linalg.norm(elbow - a) + np.linalg.norm(wrist - elbow) * CUFF
        run, way, near = along(man, p, ["arm_" + side, "forearm_" + side])
        foot = np.where((run < upper)[:, None], a + way * run[:, None], elbow + way * (run - upper)[:, None])
        ahead = np.array([0, 0, -1.0]) - way * -way[:, 2:3]
        ahead /= np.linalg.norm(ahead, axis=1, keepdims=True)
        out = p - foot
        turn = np.arctan2((out * np.cross(way, ahead)).sum(axis=1), (out * ahead).sum(axis=1))
        arm = near < 0.12
        # Two sets of rings that lean opposite ways, so that they run into each other and fork.
        one = run / apart + 0.30 * np.cos(turn - 0.6) + 0.45 * fbm(p, 0.09, s)
        two = run / (apart * 1.27) - 0.38 * np.cos(turn + 0.9) + 0.45 * fbm(p, 0.08, s + 3)
        rings = np.minimum(valley(one), 0.40 + 0.60 * valley(two)) - 0.58
        much = (0.70 + 0.45 * fbm(p, 0.10, s + 7)) * (0.85 + 0.15 * np.cos(turn))
        move[k] += arm * deep * much * rings * ease(upper * 0.66, upper * 1.0, run) * ease(end + 0.001, end - 0.024, run)
        long = valley(turn / (2 * np.pi) * 5 + 0.25 * np.sin(run * 11) + 0.35 * fbm(p, 0.12, s + 11)) - 0.64
        move[k] += arm * deep * 0.75 * long * ease(0.03, 0.10, run) * ease(upper * 1.02, upper * 0.72, run)
    return Shell(v + n * move[:, None], shell.faces)


WAIST_J, WAIST_T = 0.965, 1.010        # the jacket's lower seam and the trousers' waist, metres up
ANKLE = 0.278                          # the trousers are gathered here, over the boots, and hang a little lower
CUFF = 0.77                            # how far down the forearm the sleeves end, over their knit cuffs


def jacket(man, level=2, fit=(0.030, 0.027), spare=(0.036, 0.20, 0.20), bend=1.5, gravity=0.4, seed=3, ripple=(0.010, 0.060), creases=None, **cloth):
    """Returns the cloth of the jacket, without band, cuffs or collar: (for the game, as it settled). fit: the room
    in the body and the sleeves, in metres. spare: how far it blouses, and the extra length in each metre of sleeve
    above and below the elbow. creases: for creased(), if it's hide."""
    s, _ = suit(man)
    s = s.cut((0, WAIST_J, 0), (0, 1, 0))
    for side in "LR":
        _, _, a, b = man.bone("forearm_" + side)
        s = s.cut(a + (b - a) * CUFF, a - b)
    neck = man.bone("neck")[2]
    s = s.cut(neck + np.array([0, 0.005, 0.012]), np.array([0, -1, 0.45])).finer(1).evened()
    if level > 1:
        s = s.finer(level - 1)
    p, n = s.v, s.normals()
    side = np.where(p[:, 0] < 0, "L", "R")
    arm = np.zeros(len(p))
    run, way = np.zeros(len(p)), np.zeros((len(p), 3))
    upper, lower = (np.linalg.norm(man.bone(b)[3] - man.bone(b)[2]) for b in ("arm_L", "forearm_L"))
    for q in "LR":
        k = side == q
        t, d, near = along(man, p[k], ["arm_" + q, "forearm_" + q])
        arm[k] = ease(0.015, 0.075, t) * (near < 0.10)
        run[k], way[k] = t, d
    y = p[:, 1]
    # Room for shirt, heated suit and lining. The blouse is there from the start: pushed up from the band,
    # stiff cloth creases across the chest instead.
    up = np.clip((y - WAIST_J) / 0.19, 0, 1)
    room = fit[0] + 0.002 * ease(0, 0.5, up) + spare[0] * np.sin(np.pi * up ** 0.7) - 0.014 * ease(1.44, 1.50, y)
    end = upper + lower * CUFF
    sleeve = fit[1] - 0.011 * ease(end - 0.030, end, run)
    room = room * (1 - arm) + sleeve * arm
    # It starts nearly down on the shoulders. Dropped on them, the slack gathers in a crease across the chest.
    top = ease(0.30, 0.80, n[:, 1]) * (1 - arm)
    room = room * (1 - top) + 0.021 * (fit[0] / 0.030) * top
    start = Shell(p + n * room[:, None], s.faces).relaxed(6 * level * level)
    rest = start.v.copy()
    start = rippled(start, run, arm * ease(end, end - 0.03, run), seed, *ripple)
    rest[:, 1] -= 0.02 * np.clip(y - WAIST_J, 0, 1) * (1 - arm)
    rest += way * ((spare[1] * np.clip(run, 0, None) + (spare[2] - spare[1]) * np.clip(run - upper, 0, None)) * arm)[:, None]
    hold = np.zeros(len(p))
    for loop in start.rims():
        hold[loop] = 1.0
    out = Shell(settle("jacket", start, rest, hold, man_under(man, 0.012), bend=bend, gravity=gravity, **cloth), s.faces)
    if creases is not None:
        out = creased(out.relaxed(2).finer(1), man, **creases)
        return turned_in(lightened(out.relaxed(2), 8600)), out.relaxed(1)
    return turned_in(lightened(out.relaxed(3), 7000)), out.relaxed(1)


def trousers(man, cell=0.009, spare=0.11, bend=3.0, gravity=0.4, seed=5, **cloth):
    """Returns the trousers, gathered over the boots: (for the game, as they settled)."""
    s, _ = suit(man)
    s = s.cut((0, WAIST_T + 0.03, 0), (0, -1, 0)).cut((0, ANKLE - 0.03, 0), (0, 1, 0))
    # The suit's rows pinch together along the crotch, which no simulation survives: start from an even skin.
    s = Shell(s.v + s.normals() * 0.012, s.faces)
    s = envelope([s], cell).relaxed(12).cut((0, WAIST_T, 0), (0, -1, 0)).cut((0, ANKLE, 0), (0, 1, 0))
    p, n = s.v, s.normals()
    y = p[:, 1]
    room = 0.008 + 0.012 * ease(0.86, 0.72, y) - 0.010 * ease(0.95, WAIST_T, y) - 0.016 * ease(0.335, 0.292, y)
    under = man_under(man, 0.010, 14)               # cloth doesn't follow the cleft of the seat
    start = lifted(Shell(p + n * room[:, None], s.faces).relaxed(6), under, 0.010)
    rest = start.v.copy()
    start = rippled(start, y, ease(0.62, 0.50, y) * ease(0.291, 0.32, y), seed)
    rest[:, 1] -= spare * np.clip(0.90 - y, 0, 1)
    hold = np.zeros(len(p))
    for loop in start.rims():
        hold[loop] = 1.0
    hold[(y > 0.985) | (y < 0.291)] = 1.0           # held or free: points half held send the simulation wild
    out = Shell(settle("trousers", start, rest, hold, under, bend=bend, gravity=gravity, **cloth), s.faces)
    return turned_in(lightened(out.relaxed(2), 4800)), out


def man_under(man, room, smooth=0):
    """What the cloth lies on: the body suit, filled out by what's worn beneath."""
    s, _ = suit(man)
    s = s.finer(1)
    if smooth:
        s = s.evened(20).relaxed(smooth)
    return Shell(s.v + s.normals() * room, s.faces)
