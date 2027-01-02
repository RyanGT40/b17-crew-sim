# What goes on over the clothes: collar, band, gloves, boots, zip and pockets, the Mae West, the parachute
# harness with its back pad, the helmet with goggles and ear cups, and the oxygen mask, worn and hanging.
#
# A Piece is a mesh in game space with the paint it takes (crew_paint.py) and what it moves with: "cloth"
# follows whatever lies under it, a bone's name makes it rigid, and a list of (bone, weight) per point is
# used as it is.
import math

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree



def outward(v, faces):
    """The faces, each wound the same way as its neighbours and then, a connected part at a time, away from the
    middle. A cap is easily put on back to front, and takes its light and shade from inside the thing if it is."""
    v, faces = np.asarray(v, float), [[int(i) for i in f] for f in faces]
    round_ = lambda f: [(min(a, b), max(a, b), a < b) for a, b in zip(f, f[1:] + f[:1])]
    beside = {}
    for i, f in enumerate(faces):
        for a, b, up in round_(f):
            beside.setdefault((a, b), []).append((i, up))
    over = {}                          # whether each face reached so far has to be turned over
    for first in range(len(faces)):
        if first in over:
            continue
        over[first], part = False, [first]
        for i in part:                 # grows as it goes
            for a, b, up in round_(faces[i]):
                for j, other in beside[a, b]:
                    if j not in over:
                        over[j] = over[i] ^ (up == other)          # two faces run opposite ways along their edge
                        part.append(j)
        part = {i: faces[i][::-1] if over[i] else faces[i] for i in part}
        mid, total = v[sorted({k for f in part.values() for k in f})].mean(axis=0), 0.0
        for f in part.values():
            p = v[f]
            for i in range(1, len(f) - 1):
                total += np.cross(p[i] - p[0], p[i + 1] - p[0]) @ (p[[0, i, i + 1]].mean(axis=0) - mid)
        for i, f in part.items():
            faces[i] = f if total >= 0 else f[::-1]
    return faces


class Piece:
    def __init__(self, name, v, faces, paint, follow="cloth", along=None, sharp=45, group="suit"):
        self.name, self.paint, self.follow, self.sharp, self.group = name, paint, follow, sharp, group
        self.v, self.faces = np.asarray(v, float), outward(v, faces)
        self.along = along      # (metres along, metres across) for each point, for webbing and hose


def unit(v):
    v = np.asarray(v, float)
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


def curve(points, step=0.012, closed=False):
    """A smooth line through the points, as evenly spaced samples."""
    P = np.asarray(points, float)
    n = len(P)
    out = []
    for i in range(n if closed else n - 1):
        a, b = P[i], P[(i + 1) % n]
        before = P[(i - 1) % n] if closed or i > 0 else 2 * a - b
        after = P[(i + 2) % n] if closed or i + 2 < n else 2 * b - a
        for t in np.linspace(0, 1, 24, endpoint=False):
            out.append(0.5 * (2 * a + (b - before) * t + (2 * before - 5 * a + 4 * b - after) * t * t + (3 * a - before - 3 * b + after) * t ** 3))
    if not closed:
        out.append(P[-1])
    out = np.array(out + ([out[0]] if closed else []))
    s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(out, axis=0), axis=1))])
    k = max(2, round(s[-1] / step) + 1)
    at = np.linspace(0, s[-1], k)
    out = np.stack([np.interp(at, s, out[:, i]) for i in range(3)], axis=1)
    return out[:-1] if closed else out


CLEAR = 0.0025          # metres between webbing and what it lies on


class Ground:
    """What things are laid on: a tree over one or more meshes, with the way out of each."""

    def __init__(self, shells):
        v, f, n = [], [], 0
        for s in shells:
            v += [tuple(p) for p in s.v]
            f += [[i + n for i in q] for q in s.faces]
            n = len(v)
        self.tree = BVHTree.FromPolygons(v, f)
        self.v, self.faces = np.array(v), f

    def near(self, p):
        at, n, i, d = self.tree.find_nearest(Vector(p))
        return np.array(at), np.array(n), i, d

    def ray(self, p, d, far=3.0):
        at, n, i, _ = self.tree.ray_cast(Vector(p), Vector(unit(d)), far)
        return (None, None) if at is None else (np.array(at), np.array(n))

    def taut(self, path, lift, times=60, pull=0.5, ends=True):
        """Pulls a strap tight over the surface: shortens it, then lifts any point that has gone under."""
        p = path.copy()
        n = np.zeros_like(p)
        for k in range(times):
            mid = 0.5 * (p[:-2] + p[2:])
            p[1:-1] += pull * (mid - p[1:-1])
            for i in range(0 if k == times - 1 else 1, len(p) - (0 if k == times - 1 else 1)):
                at, out, _, _ = self.near(p[i])
                n[i] = out
                h = (p[i] - at) @ out
                if h < lift:
                    p[i] = at + out * lift
        return p, n


def blur(a, times=1, closed=False):
    a = a.copy()
    for _ in range(times):
        if closed:
            a = (np.roll(a, 1, 0) + 2 * a + np.roll(a, -1, 0)) / 4
        else:
            a[1:-1] = (a[:-2] + 2 * a[1:-1] + a[2:]) / 4
    return a


def grid(rows, close_u=False, close_v=False):
    nu, nv = len(rows), len(rows[0])
    f = []
    for i in range(nu if close_u else nu - 1):
        for j in range(nv if close_v else nv - 1):
            a, b, c, d = (i, j), ((i + 1) % nu, j), ((i + 1) % nu, (j + 1) % nv), (i, (j + 1) % nv)
            f.append([p * nv + q for p, q in (a, b, c, d)])
    return np.array(rows).reshape(-1, 3), f


def ribbon(name, path, normals, width, paint, thick=0.0028, ground=None, across=5, give=0.6, over=(), **kw):
    """Webbing: flat, with square edges, along a path. normals point off what it lies on. Given the ground, it
    also bends across its width to follow it, by `give`: 0 stays flat, 1 lies down everywhere. It rides up and
    over the pieces in `over`."""
    P, N = np.asarray(path), unit(blur(np.asarray(normals), 6 if ground is None else 12))
    T = unit(np.gradient(P, axis=0))
    S = unit(np.cross(T, N))
    N = unit(np.cross(S, T))
    w = np.broadcast_to(np.asarray(width, float), (len(P),))[:, None] / 2
    k, t = len(P), np.linspace(-1, 1, 2 if ground is None else across)
    face = P[:, None] + S[:, None] * (w * t)[:, :, None]
    if ground is not None:
        for turn in range(3):
            for i in range(k):
                for j in range(len(t)):
                    at, n, _, _ = ground.near(face[i, j])
                    h = (face[i, j] - at) @ n
                    face[i, j] += n * (CLEAR - h) * (1.0 if h < CLEAR else give)
            if turn < 2:
                face = blur(face, 2)
    if len(over):
        laid = Ground(over)
        need = np.zeros(k)
        for i in range(k):
            for p in face[i]:
                top, _ = laid.ray(p + N[i] * 0.025, -N[i], 0.030)
                need[i] = max(need[i], 0 if top is None else (top - p) @ N[i] + 0.0015)
        need = np.maximum(need, np.maximum(np.roll(need, 1), np.roll(need, -1)))      # clear of it a step either side
        rise = need.copy()
        for _ in range(8):
            rise = np.maximum(need, blur(rise))
        face += (N * rise[:, None])[:, None]
    rows = np.concatenate([face[:, :1], face + N[:, None] * thick, face[:, -1:]], axis=1)
    v, f = grid(rows, close_v=True)
    m = rows.shape[1]
    f += [list(range(m))[::-1], [(k - 1) * m + i for i in range(m)]]
    s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))])
    across_ = t[None] * w
    along = np.stack([np.repeat(s, m), np.concatenate([across_[:, :1] - thick, across_, across_[:, -1:] + thick], axis=1).ravel()], axis=1)
    out = Piece(name, v, f, paint, along=along, sharp=40, **kw)
    out.strip, out.across = True, m
    return out


def rod(name, path, r, paint, seg=8, closed=False, **kw):
    """A round cord, wire, hose or rolled edge. r may change along the path."""
    P = np.asarray(path, float)
    T = unit(np.roll(P, -1, 0) - np.roll(P, 1, 0)) if closed else unit(np.gradient(P, axis=0))
    u = unit(np.cross(T[0], [0, 1, 0] if abs(T[0][1]) < 0.9 else [1, 0, 0]))
    rows, r = [], np.broadcast_to(np.asarray(r, float), (len(P),))
    for i, p in enumerate(P):
        u = unit(u - T[i] * (u @ T[i]))
        w = np.cross(T[i], u)
        rows.append([p + r[i] * (math.cos(a) * u + math.sin(a) * w) for a in np.linspace(0, 2 * math.pi, seg, endpoint=False)])
    v, f = grid(rows, close_u=closed, close_v=True)
    if not closed:
        k = len(P)
        f += [list(range(seg))[::-1], [(k - 1) * seg + i for i in range(seg)]]
    s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))])
    along = np.stack([np.repeat(s, seg), np.tile(np.arange(seg) / seg, len(P)) * 2 * math.pi * np.repeat(r, seg)], axis=1)
    out = Piece(name, v, f, paint, along=along, sharp=60, **kw)
    out.strip, out.wrap = not closed, (1, 2 * math.pi * float(r.mean()))
    return out


def turned(name, profile, at, axis, paint, seg=24, up=(0, 1, 0), squash=1.0, **kw):
    """A turned shape: [(along the axis, radius), ...] about `axis` through `at`."""
    d = unit(axis)
    u = unit(np.cross(up, d)) if abs(unit(up) @ d) < 0.95 else unit(np.cross([1, 0, 0], d))
    w = np.cross(d, u) * squash
    rows = [[np.asarray(at) + d * t + max(r, 1e-5) * (math.cos(a) * u + math.sin(a) * w) for a in np.linspace(0, 2 * math.pi, seg, endpoint=False)] for t, r in profile]
    v, f = grid(rows, close_v=True)
    return Piece(name, v, f, paint, sharp=40, **kw)


def block(name, at, x, y, size, paint, soft=0.15, **kw):
    """A box centred at `at` with its width along x and height along y, its edges taken off."""
    x = unit(x)
    z = unit(np.cross(x, y))
    y = np.cross(z, x)
    a, b, c = (q / 2 for q in size)
    k = soft * min(a, b)
    ring = [(-a + k, -b), (a - k, -b), (a, -b + k), (a, b - k), (a - k, b), (-a + k, b), (-a, b - k), (-a, -b + k)]
    rows = [[np.asarray(at) + x * p * s + y * q * s + z * d for p, q in ring] for d, s in ((-c, 1.0), (c * 0.6, 1.0), (c, 1 - 0.25 * soft))]
    v, f = grid(rows, close_v=True)
    f += [list(range(8))[::-1], [16 + i for i in range(8)]]
    return Piece(name, v, f, paint, sharp=35, **kw)


def patch(name, ground, outline, aim, paint, lift=0.004, edge=0.004, cell=0.012, pillow=0.0, even=4, **kw):
    """Cloth laid on a surface. outline: a closed loop of points near it. aim: the direction to look along when
    dropping it on. Its edge turns down to the surface. pillow: how much thicker the middle is."""
    d = unit(aim)
    u = unit(np.cross([0, 1, 0], d)) if abs(d[1]) < 0.9 else np.array([1.0, 0, 0])
    w = np.cross(d, u)
    O = np.asarray(outline, float)
    flat = np.stack([O @ u, O @ w], axis=1)
    c = flat.mean(axis=0)
    # Rings shrinking to the middle keep an even edge whatever the outline is.
    size = np.sqrt(0.5 * abs(np.sum(flat[:, 0] * np.roll(flat[:, 1], -1) - np.roll(flat[:, 0], -1) * flat[:, 1])))
    n = max(3, round(size / 2 / cell))
    steps = [1.0, 1.0 - 0.10 / n] + [1.0 - (i + 0.35) / n for i in range(0, n)]
    back = (O @ d).min() - 0.25
    rows, drop = [], []
    for s in steps:
        ring = c + (flat - c) * s
        row = []
        for a, b in ring:
            at, _ = ground.ray(u * a + w * b + d * back, d)
            row.append(np.nan if at is None else at @ d)
        rows.append(ring)
        drop.append(row)
    depth = np.array(drop)
    good = np.isfinite(depth)
    depth[~good] = np.interp(np.flatnonzero(~good.ravel()), np.flatnonzero(good.ravel()), depth[good])
    for _ in range(even):
        depth = (np.roll(depth, 1, 1) + 2 * depth + np.roll(depth, -1, 1)) / 4
        depth[1:-1] = (depth[:-2] + 2 * depth[1:-1] + depth[2:]) / 4
    pts = []
    for i, s in enumerate(steps):
        h = -0.002 if i == 0 else lift + pillow * (1 - s * s) if i > 1 else lift * 0.8
        pts.append([u * a + w * b + d * (z - h) for (a, b), z in zip(rows[i], depth[i])])
    v, f = grid(pts, close_v=True)
    m = len(O)
    f.append([(len(steps) - 1) * m + i for i in range(m)][::-1])
    # metres round the edge, and in from it, for stitching
    s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(np.concatenate([flat, flat[:1]]), axis=0), axis=1))])
    deep = np.array([np.linalg.norm(flat - c, axis=1) * (1 - q) for q in steps])
    out = Piece(name, v, f, paint, along=np.stack([np.tile(s[:-1], len(steps)), deep.ravel()], axis=1), sharp=50, **kw)
    out.wrap = (0, s[-1])
    return out


def folded(name, rows, thick, paint, **kw):
    """A sheet of hide with a thickness. rows: its middle, as points along each of a row of sections. Its second
    measure is metres from the far edge of the section, for stitching."""
    C = np.asarray(rows, float)
    k, m = C.shape[:2]
    n = unit(np.cross(np.gradient(C, axis=0), np.gradient(C, axis=1)))
    v, f = grid(np.concatenate([C + n * thick / 2, (C - n * thick / 2)[:, ::-1]], axis=1), close_v=True)
    for i, last in ((0, False), (k - 1, True)):
        for j in range(m - 1):
            q = [i * 2 * m + a for a in (j, j + 1, 2 * m - 2 - j, 2 * m - 1 - j)]
            f.append(q if last else q[::-1])
    s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(C[:, 0], axis=0), axis=1))])
    left = np.stack([np.concatenate([np.cumsum(np.linalg.norm(np.diff(c, axis=0), axis=1)[::-1])[::-1], [0]]) for c in C])
    along = np.stack([np.repeat(s, 2 * m), np.concatenate([left, left[:, ::-1]], axis=1).ravel()], axis=1)
    return Piece(name, v, f, paint, along=along, sharp=60, **kw)


def loop(points, step=0.012):
    return curve(points, step, closed=True)


def squared(x0, x1, y0, y1, z, r=0.012, step=0.012):
    """A rectangle with round corners, facing the front or back, starting at its lower left."""
    pts = []
    for cx, cy, a0 in ((x1 - r, y0 + r, -90), (x1 - r, y1 - r, 0), (x0 + r, y1 - r, 90), (x0 + r, y0 + r, 180)):
        pts += [(cx + r * math.cos(math.radians(a0 + q)), cy + r * math.sin(math.radians(a0 + q)), z) for q in (0, 45, 90)]
    P = np.array(pts + [pts[0]])
    s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))])
    at = np.linspace(0, s[-1], max(12, round(s[-1] / step)), endpoint=False)
    return np.stack([np.interp(at, s, P[:, i]) for i in range(3)], axis=1)


def mirror(piece, name=None):
    q = Piece(name or piece.name.replace("_L", "_R"), piece.v * [-1, 1, 1], piece.faces, piece.paint, piece.follow, piece.along, piece.sharp, piece.group)
    if isinstance(q.follow, str):
        q.follow = q.follow.replace("_L", "_R")
    q.twin, q.mirrored = piece, True
    return q
