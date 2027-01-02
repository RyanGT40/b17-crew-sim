# The items one airman of the 398th wears, each placed from the crews' photographs (docs/crew.md gives the
# sources) and the measured body. Numbers are metres on the standing man: x to his right, y up, -z ahead.
import math

import numpy as np
from mathutils import Vector
from mathutils.geometry import tessellate_polygon

from crew_clothes import envelope, Shell, suit
from crew_gear import block, blur, curve, folded, grid, Ground, loop, mirror, outward, patch, Piece, ribbon, rod, squared, turned, unit
from crew_paint import ease

SKULL = np.array([0.0, 1.635, -0.055])
SOLE = 0.022            # how much the boots lift him

# The two jackets, and what goes with each. cut: for jacket() in crew_clothes.py. zip: how much of it shows, and
# its paint. at: the middle of a pocket, and the degrees it faces round to the side. pocket: its width, and its
# bottom and top from there. flap: the same, and how far its point hangs. stud: how far up the flap's button is, if it shows.
WEARS = {
    # A cloth B-10 with a mouton collar, laid open over the vest and harness.
    "b10": dict(cut={}, outer="cloth", legs="cloth", knit="knit", zip=(0.030, "zip"), at=(0.118, 1.060, 20), pocket=(0.150, -0.070, 0.055),
                flap=(0.155, 0.012, 0.059, 0.011), stud=(0.014, "button")),
    # A leather A-2: trimmer and stiffer, with worn sleeves and a shirt collar that the vest goes round.
    "a2": dict(cut=dict(fit=(0.024, 0.022), spare=(0.022, 0.12, 0.12), bend=5.0, seed=11, ripple=(0.011, 0.072), creases=dict(deep=0.012, apart=0.035)), outer="hide", legs="wool",
               knit="brown_knit", zip=(0.011, "talon"), at=(0.112, 1.064, 18), pocket=(0.150, -0.066, 0.080), flap=(0.154, 0.032, 0.084, 0.019), scallop=1.5, stud=None),
}


def body_shell(man, want):
    faces = [[c[0] for c in f] for f in man.groups["body"]]
    faces = [f for f in faces if all(want[i] for i in f)]
    ids = sorted({i for f in faces for i in f})
    at = {i: n for n, i in enumerate(ids)}
    return Shell(man.v[ids], [[at[i] for i in f] for f in faces])


# --- hands and feet ---------------------------------------------------------------------------------

def glove(man, yarn):
    """Brown leather, tucked under the jacket's knit cuff. The left hand's, with the cuff."""
    _, _, a, b = man.bone("forearm_L")
    L = np.linalg.norm(b - a)
    t = (man.v - a) @ (b - a) / L / L
    near = np.linalg.norm(man.v - a - np.clip(t, 0, 1.0)[:, None] * (b - a), axis=1)
    s = body_shell(man, (man.v[:, 0] < -0.25) & (t > 0.70) & ((near < 0.09) | (t > 1)))
    hand = s.cut(a + (b - a) * 0.90, b - a)
    soft = hand.relaxed(2)
    hand = Shell(soft.v + soft.normals() * 0.0040, hand.faces)
    # The cuff: a knitted tube from inside the sleeve to the wrist, gripping at the end.
    arm = s.cut(a + (b - a) * 0.74, b - a).cut(a + (b - a) * 1.005, a - b).finer(1)
    t = (arm.v - a) @ (b - a) / L / L
    room = 0.0095 - 0.0045 * ease(0.85, 0.99, t) - 0.006 * ease(0.985, 1.0, t)
    knit = Shell(arm.v + arm.normals() * room[:, None], arm.faces)
    u = unit(np.cross(b - a, [0, 1, 0]))
    w = np.cross(unit(b - a), u)
    turn = np.arctan2((knit.v - a) @ w, (knit.v - a) @ u) / (2 * np.pi)
    cuff = Piece("cuff_L", knit.v, knit.faces, yarn, follow="skin", along=np.stack([(turn + 0.5) * 0.26, t * L], axis=1), sharp=80)
    cuff.wrap = (0, 0.26)
    return [Piece("glove_L", hand.v, hand.faces, "glove", follow="skin", sharp=100), cuff]


def boot(man):
    """A-6: shearling-lined, zipped up the front, with a strap round the instep. The trousers hide its top. The left."""
    s, _ = suit(man)
    s = s.cut((0, 0.270, 0), (0, -1, 0))
    k = {i for i, p in enumerate(s.v) if p[0] < 0}
    faces = [f for f in s.faces if f[0] in k]
    ids = sorted({i for f in faces for i in f})
    at = {i: n for n, i in enumerate(ids)}
    s = Shell(s.v[ids], [[at[i] for i in f] for f in faces]).finer(1)
    n = s.normals()
    y = s.v[:, 1]
    room = 0.013 + 0.007 * ease(0.08, 0.15, y) - 0.009 * ease(0.19, 0.25, y) + 0.004 * ease(0.06, 0.02, y)
    s = Shell(s.v + n * room[:, None], s.faces).relaxed(10)
    v = s.v.copy()
    v[:, 1] = np.maximum(v[:, 1], -0.001 + 0.15 * np.clip(v[:, 1] + 0.001, 0, None))
    low = v[v[:, 1] < 0.045][:, [0, 2]]
    out = [Piece("boot_L", v, s.faces, "boot", sharp=80)]
    # The sole follows the boot's outline seen from above.
    c = low.mean(axis=0)
    ang = np.arctan2(low[:, 1] - c[1], low[:, 0] - c[0])
    far = np.linalg.norm(low - c, axis=1)
    edge = []
    for q in np.linspace(-np.pi, np.pi, 56, endpoint=False):
        w = np.abs(np.angle(np.exp(1j * (ang - q)))) < 0.16
        edge.append(far[w].max() if w.any() else np.nan)
    edge = np.array(edge)
    edge = np.where(np.isfinite(edge), edge, np.nanmean(edge))
    edge = blur(edge[:, None], 2, True)[:, 0] + 0.003
    q = np.linspace(-np.pi, np.pi, 56, endpoint=False)
    rows = []
    for h, grow in ((0.0155, -0.030), (0.0150, -0.006), (0.013, 0.0), (-0.004, 0.001), (-0.019, -0.001), (-SOLE, -0.004)):
        rows.append([(c[0] + math.cos(a) * (r + grow), h, c[1] + math.sin(a) * (r + grow)) for a, r in zip(q, edge)])
    f_v, f_f = grid(rows, close_v=True)
    f_f += [[(len(rows) - 1) * 56 + i for i in t] for t in tessellate_polygon([[Vector(p) for p in rows[-1]]])]        # the underside
    out.append(Piece("sole_L", f_v, f_f, "sole", sharp=35))
    G = Ground([Shell(v, s.faces)])
    rim = max(Shell(v, s.faces).rims(), key=len)
    x = v[rim][:, 0].mean()
    front = []
    for h in np.linspace(0.085, 0.262, 17):
        p, _ = G.ray((x - 0.012 * (0.283 - h) / 0.2, h, -0.45), (0, 0, 1))
        if p is not None:
            front.append(p)
    front, n = G.taut(blur(np.array(front), 3), 0.0015, times=6)
    out.append(ribbon("boot_zip_L", front, n, 0.026, "zip", thick=0.002))
    for h, tilt in ((0.118, 0.30),):
        ring = []
        mid = v[np.abs(v[:, 1] - h) < 0.02].mean(axis=0)
        for a in np.linspace(0, 2 * np.pi, 40, endpoint=False):
            d = np.array([math.sin(a), 0, math.cos(a)])
            p, k = G.ray(mid + d * 0.3 + [0, h - mid[1] - tilt * math.cos(a) * 0.055, 0], -d)
            ring.append(mid + d * 0.05 if p is None else p + d * 0.002)
        ring = blur(np.array(ring + [ring[0]]), 2)
        out.append(ribbon("boot_strap_L", ring, unit(ring - mid) * [1, 0, 1], 0.020, "boot_strap", thick=0.0025))
        out.append(block("boot_buckle_L", ring[30] + unit(ring[30] - mid) * 0.004, (0, 0, 1), (0, 1, 0), (0.026, 0.028, 0.004), "steel"))
    return out


# --- the jacket's trimmings ---------------------------------------------------------------------------

def band(under, yarn):
    """The knitted band round the hips that the jacket blouses over."""
    rows = []
    for h, lift in ((0.990, -0.006), (0.980, 0.002), (0.968, 0.007), (0.945, 0.009), (0.925, 0.0085), (0.908, 0.008), (0.902, 0.0055), (0.903, 0.001)):
        row = []
        for a in np.linspace(0, 2 * np.pi, 72, endpoint=False):
            d = np.array([math.sin(a), 0, -math.cos(a)])
            p, _ = under.ray(np.array([0, h, -0.018]) + d * 0.45, -d)
            row.append(p + d * lift)
        rows.append(blur(np.array(row), 3, True))
    rows = blur(np.array(rows), 1)
    v, f = grid(rows, close_v=True)
    s = np.repeat(np.linspace(0, 1, len(rows)), 72)
    out = Piece("band", v, f, yarn, along=np.stack([np.tile(np.arange(72) / 72 * 1.05, len(rows)), s * 0.1], axis=1), sharp=70)
    out.wrap = (0, 1.05)
    return out


def collar(G, coat, straps):
    """Mouton, laid open over the shoulders. Each section rises from the neck seam, rolls over and follows the
    cloth outwards, riding over the straps that lie there."""
    ring = max(coat.rims(), key=lambda r: coat.v[r][:, 1].mean())
    ring = coat.v[ring]
    mid = np.array([0, ring[:, 1].mean(), ring[:, 2].mean()])
    a = np.arctan2(ring[:, 0], -(ring[:, 2] - mid[2]))
    order = np.argsort(a)
    a, ring = a[order], ring[order]
    wrap = np.concatenate([a - 2 * np.pi, a, a + 2 * np.pi])
    around = np.linspace(0.16, 2 * np.pi - 0.16, 72)
    walks, roots = [], []
    for q in around:
        s = np.array([np.interp(q, wrap, np.tile(ring[:, i], 3)) for i in range(3)])
        front = math.cos(q)
        reach = 0.080 + 0.020 * max(0.0, front) ** 3
        o = unit((s - mid) * [1, 0, 1])
        walk, p = [], s + o * 0.004
        for _ in range(14):
            at, n, _, _ = G.near(p)
            walk.append((at, n))
            away = at - mid - np.array([0, 0.03, 0])
            away = unit(away - n * (away @ n))
            p = at + away * reach / 12
        walks.append(walk)
        roots.append((s, o))
    height = np.zeros((len(walks), 14))
    for i, walk in enumerate(walks):
        for j, (at, n) in enumerate(walk):
            top, _ = straps.ray(at + n * 0.07, -n, 0.07)
            height[i, j] = 0 if top is None else max(0.0, (top - at) @ n)
    for _ in range(2):                          # as high as its neighbours, then eased: fur on hide bridges the gaps
        height[1:-1] = np.maximum(height[1:-1], np.maximum(height[:-2], height[2:]))
        height[:, 1:-1] = np.maximum(height[:, 1:-1], np.maximum(height[:, :-2], height[:, 2:]))
    for _ in range(4):
        height = blur(blur(height).T).T
    rows = []
    for (s, o), walk, high in zip(roots, walks, height):
        walk = [(at + n * h, n) for (at, n), h in zip(walk, high)]
        rows.append([s - o * 0.008 - [0, 0.012, 0], s - o * 0.007 + [0, 0.010, 0], s - o * 0.003 + [0, 0.026, 0], s + o * 0.006 + [0, 0.036, 0],
                     s + o * 0.018 + [0, 0.035, 0]]
                    + [at + n * lift + np.array([0, 1, 0]) * rise for (at, n), lift, rise in
                       ((walk[2], 0.020, 0.010), (walk[3], 0.020, 0.004), (walk[5], 0.018, 0.0), (walk[7], 0.018, 0), (walk[9], 0.017, 0), (walk[11], 0.015, 0), (walk[12], 0.010, 0), (walk[12], 0.003, 0))])
    rows = np.array(rows)
    for _ in range(5):
        rows[1:-1] = (rows[:-2] + 2 * rows[1:-1] + rows[2:]) / 4
        rows[:, 1:-1] = (rows[:, :-2] + 6 * rows[:, 1:-1] + rows[:, 2:]) / 8
    v, f = grid(rows)
    m = rows.shape[1]
    f += [list(range(m)), [(len(rows) - 1) * m + i for i in range(m)][::-1]]
    return Piece("collar", v, f, "mouton", sharp=80)


def shirt_collar(G, coat):
    """The A-2's: two layers of hide that stand round the neck and fold down to a point on each side of the zip. Each
    section goes up from the neck seam, over the roll and down to its place on the collar's edge."""
    ring = coat.v[max(coat.rims(), key=lambda r: coat.v[r][:, 1].mean())]
    mid = np.array([0, ring[:, 1].mean(), ring[:, 2].mean()])
    a = np.arctan2(ring[:, 0], -(ring[:, 2] - mid[2]))
    order = np.argsort(a)
    wrap = np.concatenate([a[order] + t for t in (-2 * np.pi, 0, 2 * np.pi)])
    full, open_, aside = 2 * np.pi, 0.14, 1.30
    around = np.concatenate([np.linspace(open_, aside, 22)[:-1], np.linspace(aside, full - aside, 37)[:-1], np.linspace(full - aside, full - open_, 22)])
    up, rows = np.array([0, 1.0, 0]), []
    low = ring[:, 1].min()
    for q in around:
        s = np.array([np.interp(q, wrap, np.tile(ring[order][:, i], 3)) for i in range(3)])
        o = unit((s - mid) * [1, 0, 1])
        side, near = (1 if q < np.pi else -1), min(q, full - q)
        # The edge lies on the shoulders and back a little way out from the seam...
        edge = s + o * 0.002
        for _ in range(8):
            at, n, _, _ = G.near(edge)
            away = unit((o - up * 0.25) - n * ((o - up * 0.25) @ n))
            edge = at + away * 0.0047
        # ...and in front runs up to them from its points, 5.5 cm either side of the zip.
        t = min(1.0, max(0.0, (near - open_) / (aside - open_)))
        x, y = 0.054 + 0.047 * t ** 0.8, low - 0.058 + 0.062 * t ** 1.25
        front, _ = G.ray((side * x, y, -0.6), (0, 0, 1))
        k = float(ease(aside + 0.15, aside - 0.45, np.array(near)))
        edge = G.near(edge * (1 - k) + front * k)
        edge = edge[0] + edge[1] * 0.0050
        stand = 0.034 - 0.014 * math.exp(-((near - open_) / 0.45) ** 2)
        roll = s + o * 0.008 + up * stand
        line = [s - o * 0.003 - up * 0.012, s - o * 0.004 + up * stand * 0.45, s - o * 0.002 + up * stand * 0.88, s + o * 0.002 + up * (stand + 0.003), roll]
        bulge = unit(o + up * 0.8)
        line += [roll + (edge - roll) * t_ + bulge * 0.005 * math.sin(math.pi * t_) for t_ in (0.16, 0.36, 0.58, 0.80, 1.0)]
        rows.append(line)
    rows = np.array(rows)
    for turn in range(3):
        rows[1:-1] = (rows[:-2] + 2 * rows[1:-1] + rows[2:]) / 4
        for i in range(len(rows)):
            for j in range(4, rows.shape[1]):
                at, n, _, _ = G.near(rows[i, j])
                h = (rows[i, j] - at) @ n
                if h < 0.0045:
                    rows[i, j] = at + n * 0.0045
    return folded("collar", rows, 0.0032, "hide")


def scarf(man):
    """A wool scarf tucked in at the neck."""
    s, _ = suit(man)
    neck = man.bone("neck")[2]
    s = s.cut(neck + np.array([0, -0.028, 0.012]), np.array([0, 1, -0.45])).finer(1)
    n = s.normals()
    y, a = s.v[:, 1], np.arctan2(s.v[:, 0], -s.v[:, 2])
    fold = np.sin((y * 190 + 1.7 * np.sin(a) + 0.8 * np.sin(2 * a + 1)))
    lift = 0.011 + 0.0035 * fold
    top = y > y.max() - 0.012
    return Piece("scarf", s.v + n * np.where(top, 0.004, lift)[:, None], s.faces, "scarf", follow="skin", sharp=80)


def at_front(G, x, y, turn):
    """A point on the front, with axes across and up it. turn: how far round to his side it faces, in degrees."""
    q = math.radians(turn) * (1 if x >= 0 else -1)
    d = np.array([-math.sin(q), 0, math.cos(q)])
    p, _ = G.ray(np.array([x, y, 0]) - d * 0.5, d)
    return p, unit(np.cross([0, 1, 0], d)), d


def zip_and_pockets(G, top, kind):
    """The zip up the front, and patch pockets with a flap over each."""
    out = []
    path = []
    for y in np.linspace(0.908, top, 46):
        p, _ = G.ray((0, y, -0.6), (0, 0, 1))
        path.append(p)
    path, _ = G.taut(blur(np.array(path), 2), 0.0012, times=1)
    n = np.tile([0, 0, -1.0], (len(path), 1))
    out.append(ribbon("zip", path, n, *kind["zip"], thick=0.0022))
    p = path[-3]
    out.append(block("zip_slide", p + [0, 0, -0.005], (1, 0, 0), (0, 1, 0), (0.011, 0.014, 0.006), "brass"))
    hang = curve([p + [0, -0.004, -0.008], p + [0.004, -0.030, -0.010], p + [0.006, -0.055, -0.006]], 0.008)
    out.append(ribbon("zip_thong", hang, np.tile([0, 0, -1.0], (len(hang), 1)), 0.009, "strap_leather", thick=0.002))
    if kind["outer"] == "hide":                          # a strip of hide sewn down beside the zip, on past the band
        beside = np.array([G.ray((-0.029, y, -0.6), (0, 0, 1))[0] for y in np.linspace(0.908, top - 0.012, 44)])
        beside, _ = G.taut(blur(beside, 2), 0.0012, times=1)
        out.append(ribbon("placket", beside, np.tile([0, 0, -1.0], (len(beside), 1)), 0.044, "hide", thick=0.0030, ground=G, give=0.8))
    for side in (-1, 1):
        x, y, turn = kind["at"]
        c, u, d = at_front(G, side * x, y, turn)
        def lay(name, w, lo, hi, lift, point=0.0, **kw):
            o = squared(-w / 2, w / 2, lo, hi, 0.0, r=0.010, step=0.011)
            o[:, 1] -= point * np.clip(1 - np.abs(o[:, 0]) / (w / 2), 0, 1) ** kind.get("scallop", 1) * (o[:, 1] < (lo + hi) / 2)
            return patch(name, G, c + u * o[:, :1] + np.array([0, 1, 0]) * o[:, 1:2], d, kind["outer"], lift=lift, **kw)
        out.append(lay("pocket", *kind["pocket"], 0.0045, pillow=0.005))
        flap = lay("flap", *kind["flap"][:3], 0.0115, point=kind["flap"][3])
        out.append(flap)
        if not kind["stud"]:                             # an A-2's snap is out of sight under the flap
            continue
        high, stud = kind["stud"]
        k = flap.v[np.argmin(np.linalg.norm(flap.v - (c - d * 0.01 + [0, high, 0]), axis=1))]
        out.append(turned(stud, [(0, 0.0085), (0.0025, 0.0085), (0.0035, 0.006), (0.002, 0.004), (0.002, 0)], k, -d, stud, seg=14))
    return out


def shoulder_straps(G, outer):
    out = []
    for side in (-1, 1):
        o = np.array([(x * side, 0, z) for x, z in ((0.172, -0.030), (0.172, 0.014), (0.130, 0.016), (0.085, 0.014), (0.072, -0.006), (0.085, -0.028), (0.130, -0.031))])
        o[:, 1] = 1.60
        out.append(patch("shoulder_strap", G, loop(o, 0.010), (0, -1, 0), outer, lift=0.004))
    return out


# --- life vest and parachute harness ------------------------------------------------------------------

def vest(G, sewn):
    """The B-4 life vest, flat until the cord is pulled: two lobes down the chest joined behind the neck, and a belt
    that goes over `sewn`, the pockets and their flaps."""
    out = []
    for side in (-1, 1):
        o = [(0.010, 1.112), (0.075, 1.104), (0.135, 1.112), (0.160, 1.17), (0.158, 1.27), (0.150, 1.36), (0.142, 1.43), (0.128, 1.472), (0.092, 1.478), (0.070, 1.43), (0.043, 1.36), (0.014, 1.305), (0.010, 1.21)]
        o = np.array([(x * side, y, -0.25) for x, y in o])[::side]
        out.append(patch("lobe", G, loop(o, 0.012), (-0.10 * side, 0, 0.995), "vest", lift=0.006, pillow=0.011, cell=0.011, group="vest"))
    L = Ground([envelope([G, *out])])
    # The yoke is one piece with the lobes: at each end it widens to match, and sinks into them with no edge to see.
    yoke = [(-0.096, 1.375, -0.22), (-0.105, 1.44, -0.16), (-0.108, 1.50, -0.05), (-0.085, 1.51, 0.04), (0, 1.51, 0.09), (0.085, 1.51, 0.04), (0.108, 1.50, -0.05), (0.105, 1.44, -0.16), (0.096, 1.375, -0.22)]
    p, n = L.taut(curve([L.near(q)[0] for q in yoke]), 0.002, times=30)
    from_end = lambda s: np.minimum(s, s.max() - s)
    s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))])
    strip = ribbon("yoke", p, n, 0.060 + 0.022 * ease(0.17, 0.09, from_end(s)), "vest", thick=0.006, ground=L, give=0.8, group="vest")
    strip.v = strip.v - np.array([L.near(q)[1] for q in strip.v]) * (0.017 * ease(0.075, 0.005, from_end(strip.along[:, 0])))[:, None]
    out.append(strip)
    belt = []
    for a in np.linspace(0, 2 * np.pi, 72, endpoint=False):
        d = np.array([math.sin(a), 0, -math.cos(a)])
        q, _ = L.ray(np.array([0, 1.135 + 0.012 * math.cos(a), -0.03]) + d * 0.27, -d)      # inside the sleeves
        belt.append(q)
    belt = blur(np.array(belt), 10, True)
    belt, n = L.taut(np.array(list(belt) + [belt[0]]), 0.002, times=12)
    out.append(ribbon("vest_belt", belt, n, 0.032, "vest_web", thick=0.0025, ground=L, over=sewn, group="vest"))
    for side in (-1, 1):                                # the gas bottles' levers and their cords
        c, u, d = at_front(L, side * 0.072, 1.124, 6)
        out.append(block("inflator", c - d * 0.010, u, (0, 1, 0), (0.040, 0.026, 0.018), "steel", group="vest", soft=0.3))
        cord = curve([c - d * 0.018, c - d * 0.022 + [0.010 * side, -0.030, 0], c - d * 0.012 + [0.014 * side, -0.065, 0]], 0.008)
        out.append(rod("jerk_cord", cord, 0.0018, "webbing", seg=5, group="vest"))
        out.append(turned("jerk_knob", [(-0.006, 0.003), (-0.003, 0.0065), (0.003, 0.0065), (0.006, 0.003)], cord[-1], (0, 1, 0), "button", seg=10, group="vest"))
    return out


def back_pad(G):
    o = np.array([(-0.140, 1.085, 0.2), (0.0, 1.075, 0.2), (0.140, 1.085, 0.2), (0.150, 1.20, 0.2), (0.140, 1.34, 0.2), (0.105, 1.452, 0.2), (0.0, 1.465, 0.2), (-0.105, 1.452, 0.2), (-0.140, 1.34, 0.2), (-0.150, 1.20, 0.2)])
    return patch("back_pad", G, loop(o, 0.014), (0, 0, -1), "canvas", lift=0.012, pillow=0.004, cell=0.016, even=14, group="harness")


def harness(G, pad, sewn):
    """The A-3: webbing over the shoulders to a snap hook on each side of the chest, crossed on the back pad, with a
    chest strap and a loop round each thigh. Group 2: the hooks are on the harness. It goes over `sewn`, as the vest does."""
    W, out = 0.043, []
    G = Ground([envelope([G, pad])])
    kw = dict(group="harness")

    def strap(name, pts, width=W, lift=0.0035, times=50, **more):
        p, n = G.taut(curve([G.near(q)[0] for q in pts]), lift, times=times)
        return ribbon(name, p, n, width, "webbing", thick=0.003, ground=G, over=sewn + [q for q in out if q.paint == "webbing"], **{**kw, **more}), p, n
    hooks = {}
    for s in (-1, 1):
        r, p, n = strap("sling", [(s * 0.100, 1.300, -0.25), (s * 0.108, 1.37, -0.22), (s * 0.120, 1.44, -0.15), (s * 0.132, 1.52, -0.03), (s * 0.118, 1.48, 0.08), (s * 0.068, 1.395, 0.16),
                                  (0, 1.300, 0.17), (-s * 0.072, 1.20, 0.16), (-s * 0.130, 1.105, 0.13), (-s * 0.178, 1.045, 0.04), (-s * 0.190, 1.022, -0.012)], lift=0.0035 if s < 0 else 0.0068)
        out.append(r)
        hooks[s] = (p[0], n[0])
        r, _, _ = strap("rib", [(s * 0.100, 1.245, -0.25), (s * 0.128, 1.17, -0.20), (s * 0.170, 1.08, -0.10), (s * 0.186, 1.035, -0.01), (s * 0.186, 1.014, 0.024)])
        out.append(r)
        r, _, _ = strap("thigh", [(s * 0.186, 1.036, 0.030), (s * 0.188, 1.005, -0.02), (s * 0.176, 0.965, -0.08), (s * 0.130, 0.905, -0.14), (s * 0.070, 0.862, -0.13), (s * 0.030, 0.830, -0.06), (s * 0.028, 0.828, 0.02),
                                  (s * 0.062, 0.862, 0.10), (s * 0.118, 0.925, 0.13), (s * 0.166, 0.985, 0.09), (s * 0.188, 1.012, 0.02), (s * 0.188, 1.036, -0.022)], times=40)
        out.append(r)
    r, across, cn = strap("chest", [(-0.108, 1.252, -0.25), (-0.05, 1.250, -0.25), (0, 1.249, -0.25), (0.05, 1.250, -0.25), (0.108, 1.252, -0.25)], lift=0.006)
    out.append(r)
    r, _, _ = strap("loin", [(-0.188, 1.020, -0.020), (-0.184, 1.038, 0.04), (-0.13, 1.06, 0.13), (0, 1.075, 0.16), (0.13, 1.06, 0.13), (0.184, 1.038, 0.04), (0.188, 1.020, -0.020)], lift=0.0065)
    out.append(r)
    chest = dict(follow="chest", group="harness")
    for s, (p, n) in hooks.items():
        # The snap hook: an eye the webbing is sewn through, and a hook with a sprung gate hanging from it.
        x, y = unit(np.cross([0, 1, 0], n)), np.array([0, 1, 0])
        y = unit(y - n * n[1])
        c = p + n * 0.008
        eye = [c + x * a + y * b for a, b in ((-0.025, 0.006), (0.025, 0.006), (0.025, -0.008), (0.012, -0.014), (-0.012, -0.014), (-0.025, -0.008))]
        out.append(rod("hook_eye", curve(eye, 0.007, True), 0.0034, "steel", seg=8, closed=True, **chest))
        nose = [c + x * a + y * b + n * 0.002 for a, b in ((-0.011, -0.012), (-0.017, -0.028), (-0.014, -0.046), (0.0, -0.054), (0.014, -0.046), (0.016, -0.032))]
        out.append(rod("hook", curve(nose, 0.006), 0.0042, "steel", seg=8, **chest))
        out.append(block("hook_gate", c + x * 0.010 - y * 0.024 + n * 0.002, y, x, (0.036, 0.008, 0.005), "steel", **chest))
        out.append(block("hook_base", c - y * 0.013 + n * 0.001, x, y, (0.030, 0.012, 0.009), "steel", **chest))
        k = out[1 if s < 0 else 4]
        g = k.v.reshape(-1, 7, 3)[:, 1:-1].mean(axis=1)
        q = g[len(g) // 4]
        _, m, _, _ = G.near(q)
        t = unit(g[len(g) // 4 + 1] - q)
        out.append(block("adjuster", q + m * 0.005, np.cross(t, m), t, (0.054, 0.030, 0.005), "steel", group="harness"))
    k = len(across) // 2
    c, n = across[k], unit(cn[k] * [0, 0, 1])
    # The bayonet fastener between the chest straps: two forged plates hooked together, a K from in front.
    for s in (-1, 1):
        out.append(block("bayonet", c + [s * 0.017, 0, 0] + n * 0.007, (1, 0, 0), (0, 1, 0), (0.016, 0.046, 0.007), "steel", **chest))
        out.append(rod("bayonet_arm", [c + np.array([s * 0.010, 0.017, 0]) + n * 0.010, c + n * 0.011, c + np.array([s * 0.010, -0.017, 0]) + n * 0.010], 0.0038, "steel", seg=7, **chest))
    return out


# --- the head -------------------------------------------------------------------------------------------

def head_shell(man):
    """The face and neck. What the helmet hides is left out later, by visible() in build_crew.py."""
    return body_shell(man, man.v[:, 1] > 1.44)


class Skull:
    """The head as a distance from its middle in every direction, without the ears: what a helmet is shaped on."""

    def __init__(self, man):
        s = head_shell(man)
        g = Ground([s])
        self.az = np.radians(np.arange(-180, 181, 4.0))
        self.el = np.radians(np.arange(-72, 91, 4.0))
        r = np.zeros((len(self.el), len(self.az)))
        for i, e in enumerate(self.el):
            for j, a in enumerate(self.az):
                d = self.way(a, e)
                p, _ = g.ray(SKULL + d * 0.35, -d)
                r[i, j] = 0.09 if p is None else (p - SKULL) @ d
                x = abs(d[0]) * r[i, j]
                if x > 0.0745 and -0.10 < (d * r[i, j])[2] < 0.08:
                    r[i, j] *= 0.0745 / x
        for _ in range(3):
            r[1:-1] = (r[:-2] + 2 * r[1:-1] + r[2:]) / 4
            r[:, 1:-1] = (r[:, :-2] + 2 * r[:, 1:-1] + r[:, 2:]) / 4
            r[:, 0] = r[:, -1] = (r[:, 1] + r[:, -2]) / 2
        self.r = r

    @staticmethod
    def way(a, e):
        """az 0 is straight ahead, positive to his right."""
        return np.array([math.sin(a) * math.cos(e), math.sin(e), -math.cos(a) * math.cos(e)])

    def at(self, a, e, lift=0.0):
        a = (a + np.pi) % (2 * np.pi) - np.pi
        i = np.clip((e - self.el[0]) / (self.el[1] - self.el[0]), 0, len(self.el) - 1.001)
        j = np.clip((a - self.az[0]) / (self.az[1] - self.az[0]), 0, len(self.az) - 1.001)
        i0, j0 = int(i), int(j)
        u, v = i - i0, j - j0
        r = (1 - u) * ((1 - v) * self.r[i0, j0] + v * self.r[i0, j0 + 1]) + u * ((1 - v) * self.r[i0 + 1, j0] + v * self.r[i0 + 1, j0 + 1])
        return SKULL + self.way(a, e) * (r + lift)


# The helmet's edge: [degrees round from the front, degrees up or down from the skull's middle].
EDGE = [(0, 20), (20, 20), (40, 19), (54, 15), (61, 2), (66, -20), (71, -40), (78, -49), (95, -51), (125, -47), (155, -38), (180, -34)]


def edge_at(a):
    a = abs((a + np.pi) % (2 * np.pi) - np.pi)
    return np.radians(np.interp(np.degrees(a), [e[0] for e in EDGE], [e[1] for e in EDGE]))


def helmet(man, K):
    """The A-11: seal brown leather over the skull and down to the jaw, black rubber cups over the ears, a chin strap."""
    kw = dict(follow="head", group="helmet")
    half = sorted(set(np.concatenate([np.arange(0, 50, 5.0), np.arange(50, 80, 2.0), np.arange(80, 181, 6.0), [180.0]])))
    az = np.radians(np.array([-a for a in half[::-1]][1:-1] + half))
    rows = []
    for a in az:
        e1 = edge_at(a)
        rows.append([K.at(a, np.radians(89.5) + (e1 - np.radians(89.5)) * t, 0.0075) for t in np.linspace(0, 1, 26)])
    rows = np.array(rows)
    v, f = grid(rows, close_u=True)
    out = [Piece("helmet", v, f, "helmet", sharp=80, **kw)]
    rim = blur(rows[:, -1], 1, True)
    out.append(rod("helmet_edge", rim, 0.0026, "helmet", seg=6, closed=True, **kw))
    G = Ground([Shell(v, f)])
    for s in (-1, 1):
        c = np.array([s * 0.0800, 1.617, -0.046])
        d = unit([s, 0.06, -0.10])
        out.append(turned("cup_seat", [(-0.014, 0.050), (0.000, 0.051), (0.005, 0.049), (0.006, 0.040)], c, d, "helmet", seg=32, **kw))
        out.append(turned("cup", [(-0.004, 0.0435), (0.008, 0.0445), (0.015, 0.0415), (0.0185, 0.034), (0.0165, 0.029), (0.0185, 0.0265), (0.0245, 0.021), (0.0260, 0.012), (0.0260, 0.0)], c, d, "rubber", seg=32, **kw))
        for y, z in ((1.588, -0.092), (1.566, -0.083), (1.546, -0.070)):       # snaps for the mask
            q, n = G.ray((s * 0.25, y, z), (-s, 0, 0))
            if q is not None:
                out.append(turned("snap", [(0, 0.0052), (0.002, 0.0052), (0.0035, 0.003), (0.0035, 0)], q, (s, 0, 0), "brass", seg=10, **kw))
    H = Ground([head_shell(man), Shell(v, f)])
    chin = [(-0.076, 1.572, -0.070), (-0.068, 1.540, -0.092), (-0.045, 1.512, -0.115), (0, 1.500, -0.122), (0.045, 1.512, -0.115), (0.068, 1.540, -0.092), (0.076, 1.572, -0.070)]
    p, n = H.taut(curve([H.near(q)[0] for q in chin], 0.008), 0.0025, times=30)
    out.append(ribbon("chin_strap", p, n, 0.017, "helmet", thick=0.0025, **kw))
    k = len(p) * 5 // 6
    out.append(block("chin_buckle", p[k] + n[k] * 0.004, unit(np.cross(n[k], p[k + 1] - p[k])), unit(p[k + 1] - p[k]), (0.022, 0.016, 0.003), "brass", **kw))
    nape = [K.at(a, np.radians(-16), 0.0095) for a in np.radians(np.linspace(118, 242, 26))]
    out.append(ribbon("nape_strap", nape, unit(np.array(nape) - SKULL), 0.013, "helmet", thick=0.0022, **kw))
    return out, G


def goggles(K, G):
    """B-8s pushed up on the forehead: one wide lens in a grey rubber frame."""
    kw = dict(follow="head", group="helmet")
    y0, out = 1.7015, []

    def place(s, h, lift):
        # s metres round the head, h metres up the goggles, which lean back with the forehead
        a = s / 0.098
        d = np.array([math.sin(a), 0, -math.cos(a)])
        e = math.asin(np.clip((y0 - 1.635) / 0.11, -1, 1))
        base = K.at(a, e, 0.0)
        r = math.hypot(base[0], base[2] - SKULL[2])
        return np.array([0, y0 + h * 0.90, SKULL[2]]) + d * (r + lift - 0.40 * h)
    shape = []
    for q in np.linspace(0, 2 * np.pi, 64, endpoint=False):
        c, s = math.cos(q), math.sin(q)
        w = 0.083 * np.sign(c) * abs(c) ** 0.72
        h = (0.033 if s > 0 else 0.031) * np.sign(s) * abs(s) ** 0.80
        if s < 0:
            h += 0.017 * math.exp(-(w / 0.017) ** 2)          # room for the nose
        shape.append((w, h))
    rim = np.array([place(w, h, 0.030) for w, h in shape])
    seat = np.array([place(w * 1.06, h * 1.16, 0.0085) for w, h in shape])
    mid = np.array([place(w * 1.07, h * 1.18, 0.018) for w, h in shape])
    v, f = grid([seat, mid, rim], close_v=True)
    out.append(Piece("goggle_skirt", v, f, "goggle_rubber", sharp=70, **kw))
    out.append(rod("goggle_frame", rim, 0.0044, "goggle_rubber", seg=8, closed=True, **kw))
    rings = [[place(w * t, h * t + 0.002 * (1 - t), 0.030 + 0.004 * (1 - t * t)) for w, h in shape] for t in (1.0, 0.75, 0.5, 0.22)]
    v, f = grid(rings, close_v=True)
    f.append([3 * len(shape) + i for i in range(len(shape))][::-1])
    out.append(Piece("goggle_lens", v, f, "lens", sharp=80, **kw))
    strap = []
    for a in np.radians(np.linspace(50, 310, 60)):
        t = 1 - abs(math.degrees(a) - 180) / 130
        y = y0 - 0.002 - 0.040 * ease(0.05, 0.85, np.array(t))
        e = math.asin(np.clip((y - 1.635) / 0.105, -1, 1))
        p = K.at(a, e, 0.0075)
        strap.append(p + K.way(a, 0) * (0.0035 + 0.014 * (1 - ease(0.0, 0.10, np.array(t)))))
    strap = np.array(strap)
    out.append(ribbon("goggle_strap", strap, unit((strap - SKULL) * [1, 0.25, 1]), 0.029, "elastic", thick=0.0022, **kw))
    return out


def mask_cup(H):
    """The A-14's face piece, as it sits on the face, with its hose elbow, microphone and valve."""
    half = [(0.0, 1.634), (0.011, 1.630), (0.022, 1.614), (0.035, 1.594), (0.046, 1.570), (0.049, 1.548), (0.041, 1.528), (0.022, 1.515), (0.0, 1.511)]
    ring = loop([(x, y, -0.3) for x, y in half] + [(-x, y, -0.3) for x, y in half[-2:0:-1]], 0.0085)
    edge = np.array([H.ray(p, (0, 0, 1))[0] for p in ring])
    edge = blur(edge, 2, True)
    mid = np.array([0, 1.566, 0])
    rows = []
    for s, out in ((1.06, 0.001), (1.03, 0.006), (0.97, 0.014), (0.88, 0.024), (0.74, 0.035), (0.56, 0.043), (0.36, 0.047), (0.16, 0.049), (0.02, 0.0495)):
        row = []
        for p in edge:
            q = mid + (p * [1, 1, 0] - mid) * s
            front = -0.138 - 0.030 * math.exp(-((q[1] - 1.588) / 0.030) ** 2 - (q[0] / 0.020) ** 2)
            t = float(ease(0.0, 0.55, np.array(1 - min(s, 1.0))))
            row.append([q[0], q[1], p[2] * (1 - t) + front * t - out])
        rows.append(row)
    rows = np.array(rows)
    v, f = grid(rows, close_v=True)
    f = outward(v, f)
    inside = v - Shell(v, f).normals() * 0.0025                     # seen when it hangs open
    parts = [Piece("mask_face", np.concatenate([v, inside]), f + [[i + len(v) for i in q[::-1]] for q in f], "mask", sharp=80)]
    parts.append(turned("mask_mike", [(-0.010, 0.0165), (0.006, 0.0165), (0.009, 0.0145), (0.009, 0.0)], (0, 1.580, -0.214), (0, 0.10, -1), "rubber", seg=20))
    parts.append(turned("mask_valve", [(-0.010, 0.0130), (0.004, 0.0130), (0.006, 0.0110), (0.006, 0.0)], (0, 1.551, -0.198), (0, -0.35, -1), "rubber", seg=18))
    return parts


HOSE_END = np.array([-0.118, 1.262, 0.0])       # clipped to his left harness strap


def mask(man, H, chest):
    """Returns the pieces of the mask as worn, and hanging from its left strap."""
    clip, n, _, _ = chest.near(HOSE_END + [0, 0, -0.30])
    clip = clip + n * 0.020

    def hose(name, start, way, group):
        drop = curve([start, start + np.asarray(way) * 0.045, start * 0.45 + clip * 0.55 + [0, 0.02, -0.055], clip + [0.004, 0.055, -0.020], clip], 0.010)
        for i, p in enumerate(drop):
            at, out, _, _ = chest.near(p)
            d = (p - at) @ out
            if d < 0.018:
                drop[i] = at + out * 0.018
        drop = blur(drop, 2)
        t = np.linspace(0, 1, len(drop))
        w = [[("head", 1 - k), ("chest", k)] for k in ease(0.05, 0.75, t)]
        tube = rod(name, drop, 0.0145, "hose", seg=12, group=group)
        tube.follow = [q for q in w for _ in range(12)]
        end = turned(name + "_end", [(-0.030, 0.0155), (-0.004, 0.0155), (-0.004, 0.0185), (0.004, 0.0185), (0.004, 0.0130), (0.022, 0.0130), (0.022, 0.0)], clip, unit(drop[-1] - drop[-3]), "steel", seg=16, follow="chest", group=group)
        return [tube, end]
    worn = []
    for p in mask_cup(H):
        p.follow, p.group = "head", "mask_on"
        worn.append(p)
    for s in (-1, 1):
        for a, b in (((s * 0.046, 1.583, -0.135), (s * 0.084, 1.588, -0.090)), ((s * 0.047, 1.552, -0.135), (s * 0.082, 1.558, -0.083))):
            q, m = H.taut(curve([H.near(a)[0] + [0, 0, -0.010], (np.array(a) + b) / 2, H.near(b)[0]], 0.008), 0.004, times=12)
            worn.append(ribbon("mask_strap", q, m, 0.014, "elastic", thick=0.002, follow="head", group="mask_on"))
    worn += hose("hose_on", np.array([0, 1.519, -0.168]), (0, -0.75, -0.65), "mask_on")
    # Hanging: the same cup, unhooked on his right and swung round to hang at the left of his jaw.
    hang = []
    yaw, roll = math.radians(112), math.radians(-28)
    Y = np.array([[math.cos(yaw), 0, math.sin(yaw)], [0, 1, 0], [-math.sin(yaw), 0, math.cos(yaw)]])
    Z = np.array([[math.cos(roll), -math.sin(roll), 0], [math.sin(roll), math.cos(roll), 0], [0, 0, 1]])
    was, now = np.array([0, 1.572, -0.155]), np.array([-0.142, 1.512, -0.088])
    for p, same in zip(mask_cup(H), worn):
        p.twin, p.mirrored = same, False
        p.v = (p.v - was) @ (Y @ Z).T + now
        p.follow, p.group, p.name = "head", "mask_off", p.name + "_off"
        hang.append(p)
    a, b = np.array([-0.083, 1.586, -0.088]), now + (np.array([-0.046, 1.583, -0.135]) - was) @ (Y @ Z).T
    line = curve([a, (a + b) / 2 + [-0.008, 0.006, 0], b], 0.008)
    hang.append(ribbon("mask_strap_off", line, np.tile(unit([-1, 0.2, -0.2]), (len(line), 1)), 0.014, "elastic", thick=0.002, follow="head", group="mask_off"))
    start = now + (np.array([0, 1.519, -0.168]) - was) @ (Y @ Z).T
    hang += hose("hose_off", start, unit((np.array([0, -0.75, -0.65])) @ (Y @ Z).T), "mask_off")
    return worn, hang


def eyes(man):
    out = []
    for side, g in (("L", "helper-l-eye"), ("R", "helper-r-eye")):
        faces = [[c[0] for c in f] for f in man.groups[g]]
        ids = sorted({i for f in faces for i in f})
        at = {i: n for n, i in enumerate(ids)}
        out.append(Piece("eye_" + side, man.v[ids], [[at[i] for i in f] for f in faces], "eye", follow="head", group="head", sharp=80))
    return out


def pressed(cloth, pad, by=0.010):
    """Flattens the cloth where the pad is strapped over it, or its folds stand through as he bends."""
    G = Ground([pad])
    over = lambda p: G.ray(p + [0, 0, 0.3], (0, 0, -1))[0]
    lo, hi = pad.v.min(axis=0), pad.v.max(axis=0)
    cloth.held = np.zeros(len(cloth.v))                  # build_crew.py keeps these points still on his ribs
    for i in np.flatnonzero((cloth.v[:, 2] > 0) & (cloth.v[:, :2] > lo[:2]).all(axis=1) & (cloth.v[:, :2] < hi[:2]).all(axis=1)):
        at = over(cloth.v[i])
        if at is not None:
            well_in = all(over(cloth.v[i] + np.array(d)) is not None for d in ((0.014, 0, 0), (-0.014, 0, 0), (0, 0.014, 0), (0, -0.014, 0)))
            cloth.v[i, 2] = min(cloth.v[i, 2], at[2] - (by if well_in else 0.003))
            cloth.held[i] = 1


def snug(pieces, cloth, sewn):
    """Stops the build if a strip sewn to the cloth stands clear of it, or if the cloth or anything sewn on it comes
    up through a strap."""
    bare, G, faults = Ground(cloth), Ground(cloth + sewn), []
    for p in pieces:
        if p.name in ("zip", "placket"):
            clear = max(bare.near(q)[3] for q in p.v)
            print(f"{p.name}: no more than {clear * 1000:.1f} mm from the cloth")
            if clear > 0.0065:
                faults.append(f"the {p.name} stands {clear * 1000:.1f} mm clear of the cloth")
        elif hasattr(p, "across") and p.group in ("vest", "harness"):
            m, deep = p.across, 0.0
            n = Shell(p.v, p.faces).normals()
            for i in range(m, len(p.v) - m):
                legs = abs(p.v[i, 0]) < 0.03 and p.v[i, 1] < 0.85           # pressed together, with a strap between them
                if 1 < i % m < m - 2 and not legs:              # along its top, away from the edges
                    top, way = G.ray(p.v[i] + n[i] * 0.02, -n[i], 0.02)
                    if top is not None and way @ n[i] > 0.2:
                        deep = max(deep, (top - p.v[i]) @ n[i])
            if deep > 0.001:
                faults.append(f"something comes {deep * 1000:.1f} mm up through the {p.name}")
    if faults:
        raise SystemExit("; ".join(faults))


def dress(man, coat, slacks, kind):
    """Everything he wears, in order, so that each thing lies on what's under it. kind: one of WEARS."""
    legs = Ground([slacks])
    out = [Piece("jacket", coat.v, coat.faces, kind["outer"], sharp=80), Piece("trousers", slacks.v, slacks.faces, kind["legs"], sharp=80)]
    left = glove(man, kind["knit"]) + boot(man)
    out += left + [mirror(p) for p in left]
    hips = band(legs, kind["knit"])
    out.append(hips)
    G = Ground([coat, Shell(hips.v, hips.faces), slacks])
    neck = max(coat.rims(), key=lambda r: coat.v[r][:, 1].mean())
    front = coat.v[neck][np.argmin(coat.v[neck][:, 2])]
    trim = zip_and_pockets(G, front[1] - 0.004, kind) + shoulder_straps(G, kind["outer"])
    out += trim + [scarf(man)]
    within = []                                 # what the vest goes on over, besides the jacket
    if kind["outer"] == "hide":
        points = shirt_collar(Ground([coat] + [p for p in trim if p.name == "shoulder_strap"]), coat)
        out.append(points)
        within = [points] + [p for p in trim if p.name in ("pocket", "flap", "placket")]
    sewn = [p for p in trim if p.name in ("pocket", "flap")]
    life = vest(Ground([envelope([coat, hips, slacks] + within)]), sewn)
    V = Ground([envelope([coat, hips, slacks] + within[:1] + [p for p in life + trim if p.name in ("lobe", "yoke", "vest_belt", "pocket", "flap")])])
    pad = back_pad(V)
    pressed(out[0], pad)
    rig = harness(V, pad, sewn)
    under = Ground([p for p in life + rig + [pad] if p.name in ("lobe", "yoke", "sling", "back_pad")])
    out += life + [pad] + rig
    if not within:
        out.append(collar(Ground([coat]), coat, under))
    K = Skull(man)
    cap, H = helmet(man, K)
    out += cap + goggles(K, H)
    worn, hang = mask(man, Ground([head_shell(man)]), Ground([V, pad] + [p for p in rig if p.name in ("sling", "chest")]))
    out += worn + hang + eyes(man)
    snug(out, [coat, hips, slacks], sewn)
    return out
