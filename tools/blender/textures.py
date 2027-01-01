# Paints every texture this project adds to the B-17 into models/textures/.
#
# Lettering, faces and rivets are generated here from shapes, noise and the stroke font in
# draw.py. The grain of wood, duck, leather, rubber and handled metal comes from the CC0
# photographs in scans/ (see its README, and CREDITS.md). Lettering follows real B-17 examples
# where a source was found; docs/dev/sources.md lists them.
#
# blender -b -P tools/blender/textures.py -- models/textures [name ...]
#
# Tiling sheets (metres covered by one repeat is TILE in kit.py):
#   skin      bare aluminium cabin skin: mill stamps, lap seams, rivets
#   strut     bare aluminium stringers and frames, with rows of rivets
#   panel     exterior skin detail: panel joints and rivet rows (normal + shading only)
#   ply       Douglas fir plywood        deck     the same, walked on
#   fabric    quilted cabin lining       mat      pyramid-tread rubber
#   paint     wear for painted metal     crinkle  wrinkle-finish black
#   canvas    cotton duck and webbing    vinyl    leathercloth seat covers
#   metal     bare castings and tube     rubber   hoses, seals and leads
#   gun       parkerised steel           jacket   the gun's perforated barrel jacket
# The sheets for paint and crinkle keep two masks where others have occlusion and metalness:
# red says how readily an edge there wears, and blue where the paint is gone (cabin.gdshaderinc).
#   glass     scratches and wipe marks on plexiglass
#   instruments  pilots' dials and legends, on a fixed grid shared with the instrument shader
# Atlases (the regions are listed in atlas.json, in fractions of the sheet):
#   equip     radio faces, dials, placards, chart (opaque)
#   stores    the crew's portable equipment and the smaller fittings; its faces are in stores.py
#   marks     stencils and small labels (cut out with alpha)
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy
import numpy as np

import draw
from draw import blur, disc, field, frame, line, normal_map, path, rect, ring, smooth, text

args = sys.argv[sys.argv.index("--") + 1:]
OUT = os.path.abspath(args[0])
ONLY = set(args[1:])
os.makedirs(OUT, exist_ok=True)
ATLAS = {}


def save(name, a, jpg=True):
    """Writes an array (0..1; one, three or four channels) as an image."""
    if a.ndim == 2:
        a = np.dstack([a, a, a])
    h, w = a.shape[:2]
    alpha = a.shape[2] == 4
    px = np.ones((h, w, 4), np.float32)
    px[:, :, :a.shape[2]] = np.clip(a, 0, 1)
    im = bpy.data.images.new(name, w, h, alpha=alpha)
    im.colorspace_settings.name = "Non-Color"        # write the numbers as they are
    im.pixels.foreach_set(px[::-1].ravel())
    ext = "jpg" if jpg and not alpha else "png"
    im.filepath_raw = os.path.join(OUT, f"{name}.{ext}")
    im.file_format = "JPEG" if ext == "jpg" else "PNG"
    if ext == "jpg":
        im.save(quality=93)
    else:
        im.save()
    bpy.data.images.remove(im)
    print(f"  {name}.{ext} {w}x{h} {os.path.getsize(os.path.join(OUT, f'{name}.{ext}')) // 1024} KB")


def scan(name, n=1024):
    """A photographed surface from scans/, n pixels square: the stored values, 0..1. All repeat."""
    im = bpy.data.images.load(os.path.join(os.path.dirname(os.path.abspath(__file__)), "scans", name + ".jpg"))
    im.colorspace_settings.name = "Non-Color"
    w, h = im.size
    a = np.empty(w * h * 4, np.float32)
    im.pixels.foreach_get(a)
    bpy.data.images.remove(im)
    a = a.reshape(h, w, 4)[::-1, :, :3]
    if n != w:
        t = np.arange(n) * w / n
        i, f = t.astype(int), (t % 1.0).astype(np.float32)
        a = a[i] * (1 - f)[:, None, None] + a[(i + 1) % h] * f[:, None, None]
        a = a[:, i] * (1 - f)[None, :, None] + a[:, (i + 1) % w] * f[None, :, None]
    return a


def level(a):
    """One channel of a scan with its mean at 0 and deviation 1."""
    a = a[:, :, 0] if a.ndim == 3 else a
    return (a - a.mean()) / (a.std() + 1e-6)


def tilt(n, height=None, px=1.0, k=1.0):
    """A scan's normal map, k times as deep, with a height field in millimetres laid over it."""
    v = (n * 2 - 1) * np.array([k, k, 1.0], np.float32)
    if height is not None:
        v[:, :, :2] += (normal_map(height, px) * 2 - 1)[:, :, :2]
    v /= np.linalg.norm(v, axis=2, keepdims=True)
    return v * 0.5 + 0.5


def handled(N, seed):
    """Where hands and boots have been on bare metal: fingerprints in patches, and scratches."""
    patch = smooth(field(N, N, 2.6, seed), 0.1, 1.6)
    prints = scan("prints", N)[:, :, 0] * patch
    scratches = np.clip(scan("scratches_b", N)[:, :, 0] * 1.2 + scan("scratches_a", N)[:, :, 0] * (0.25 + 0.75 * patch), 0, 1)
    return prints, scratches


def rgb(r, g, b):
    return np.array([r, g, b], np.float32) / 255.0


def tint(shade, colour):
    return shade[:, :, None] * colour[None, None, :]


def over(col, mask, colour, k=1.0):
    m = (mask * k)[:, :, None]
    return col * (1 - m) + np.asarray(colour, np.float32)[None, None, :] * m


def orm(occ, rough, metal):
    one = np.ones_like(rough)
    return np.dstack([one * occ, rough, one * metal])


def rivets(h, xs, ys, r, height, dent=0.0):
    """Adds round-headed rivets (all in pixels; height in mm) and a slight dimple around each."""
    H, W = h.shape
    k = int(r * 3) + 2
    yy, xx = np.mgrid[-k:k + 1, -k:k + 1]
    for x, y in zip(xs, ys):
        ix, iy = int(round(x)), int(round(y))
        d = np.hypot(xx + ix - x, yy + iy - y)
        dome = height * np.sqrt(np.clip(1 - (d / r) ** 2, 0, 1)) - dent * np.exp(-((d - r) / (r * 0.9)) ** 2) * (d > r)
        np.add.at(h, ((yy + iy) % H, (xx + ix) % W), dome)


def row(a, b, pitch):
    n = max(1, int(round((b - a) / pitch)))
    return a + (np.arange(n) + 0.5) * (b - a) / n


# --- tiling sheets -------------------------------------------------------------------------

def skin():
    """1 m along the cabin by 60 degrees round it (six stringer bays), 1 px = 0.5 mm."""
    N, k = 2048, 2
    grain = field(N, N, 0.6, 1, sx=14)                     # rolling marks run along the cabin
    cloud = field(N, N, 2.6, 2)
    smear = field(N, N, 2.0, 3, sx=5)
    prints, scratches = handled(N, 8)
    dull = level(scan("metal_r", N))                       # oxide, in clouds
    base = 0.865 + 0.014 * grain + 0.014 * smear - 0.007 * dull
    h = np.zeros((N, N), np.float32)
    rough = 0.27 + 0.010 * cloud + 0.028 * smear + 0.030 * grain + 0.024 * dull + 0.18 * prints - 0.05 * scratches
    # Mill stamps: sheets came printed all over, in rows that all read the same way.
    ink = np.zeros((N, N), np.float32)
    for y, x in ((235, 330), (405, 90), (575, 440), (745, 200), (915, 30)):
        for wx in (-512, 0, 512, 1024):
            text(ink, "ALCLAD 24S-T   .032", (x + wx) * k, y * k, 12 * k, weight=0.14)
    worn = smooth(field(N, N, 1.6, 6), -0.9, 1.3)
    ink *= 0.10 + 0.34 * worn
    # One lap seam along the cabin, one butt joint round it; rows of rivets beside each.
    seam_y = N * 5.0 / 60.0
    r_px, hd = 3.6 * k, 1.1
    for dy in (-11, 11):
        rivets(h, row(0, N, 26 * k), np.full(39, seam_y + dy * k), r_px, hd, 0.12)
    h[int(seam_y) - 2 * k:, :][:4 * k] -= 0.35
    seam_x = N * 0.25
    for dx in (-10, 10):
        rivets(h, np.full(39, seam_x + dx * k), row(0, N, 26 * k), r_px, hd, 0.12)
    h[:, int(seam_x) - k:int(seam_x) + k] -= 0.5
    marks = np.clip(blur(np.abs(h), 1.6 * k) * 1.1, 0, 1)    # grime rings the rivets and laps
    h += 0.42 * blur(field(N, N, 3.4, 4), 6 * k)             # oil-canning between ribs, which bends the reflections
    # Dirt gathers where the skin meets the stringers (every 10 degrees) and the frames (0.5 m).
    y = np.arange(N)[:, None] / N
    x = np.arange(N)[None, :] / N
    d_str = np.abs(((y * 6 + 0.5) % 1.0) - 0.5) / 6 * 1000
    d_frm = np.abs(((x * 2 + 0.5) % 1.0) - 0.5) / 2 * 1000
    occ = 1 - 0.45 * np.exp(-(d_str / 24.0) ** 2) - 0.40 * np.exp(-(d_frm / 32.0) ** 2)
    occ = np.clip(occ, 0.3, 1.0)                             # goes in the occlusion channel only
    drips = smooth(field(N, N, 1.9, 7, sx=1, sy=6), 1.0, 2.8)
    dirt = np.clip(0.50 * marks + 0.10 * drips, 0, 1)
    col = tint(np.clip(base + 0.10 * scratches, 0, 1), np.array([1.0, 0.990, 0.970], np.float32))
    col = over(col, prints, rgb(150, 142, 126), 0.16)
    col = over(col, ink, rgb(52, 62, 88))
    col = over(col, dirt, rgb(74, 66, 52), 0.4)
    save("skin", col)
    save("skin_n", tilt(normal_map(h, 1.0 / k), -0.05 * scratches, 1.0 / k), jpg=False)
    save("skin_orm", orm(occ, np.clip(rough + 0.3 * dirt + 0.12 * ink, 0.16, 0.9), np.clip(0.93 - 0.30 * dirt - 0.3 * ink - 0.10 * prints, 0, 1)))


def strut():
    """Four bands across v, 0.5 m long: stringer flange, stringer cap, frame flange, frame web."""
    W, H, k = 2048, 512, 2
    px = 500.0 / W
    h = np.zeros((H, W), np.float32)
    b = H // 4
    prints, scratches = (a[:H] for a in handled(W, 14))
    # these two only repeat along the strut; every band is cut from the middle of the sheet
    base = 0.85 + 0.014 * field(W, H, 0.6, 11, sx=16) + 0.008 * field(W, H, 2.4, 12, sx=6)
    rivets(h, row(0, W, 26 / px), np.full(19, b * 0.5), 3.3 / px * 1.0, 1.0, 0.1)
    rivets(h, row(0, W, 32 / px) + 7 * k, np.full(16, b * 2.5), 3.6 / px * 1.0, 1.1, 0.1)
    for i in range(1, 4):
        h[i * b - 2 * k:i * b + 2 * k, :] -= 0.3
    grime = np.clip(smooth(field(W, H, 2.4, 13), 0.4, 2.6) + 0.8 * np.clip(blur(np.abs(h), 1.6 * k), 0, 1), 0, 1)
    col = tint(np.clip(base + 0.08 * scratches, 0, 1), np.array([1.0, 0.99, 0.97], np.float32))
    col = over(col, grime, rgb(96, 88, 74), 0.08)
    save("strut", col)
    save("strut_n", normal_map(h, px), jpg=False)
    save("strut_orm", orm(1.0, np.clip(0.31 + 0.08 * grime + 0.14 * prints - 0.05 * scratches, 0, 1), np.clip(0.93 - 0.10 * grime, 0, 1)))


def panel():
    """Exterior skin, 2 x 2 m: overlapping sheets, each with its rivet rows. The model's own
    sheet still gives the colours and markings; this only adds relief and sheet-to-sheet tone."""
    N = 2048
    px = 2000.0 / N                                          # mm per pixel
    h = np.zeros((N, N), np.float32)
    tone = np.zeros((N, N), np.float32)
    rng = np.random.default_rng(22)
    ys = [0.0, 0.27, 0.5, 0.77]                              # sheet edges across the tile
    for i, y0 in enumerate(ys):
        y1 = ys[i + 1] if i + 1 < len(ys) else 1.0
        cuts = sorted((np.array([0.12, 0.62]) + 0.21 * i) % 1.0)
        for j, c0 in enumerate(cuts):
            c1 = cuts[(j + 1) % len(cuts)] + (1.0 if j + 1 == len(cuts) else 0.0)
            v = rng.normal(0, 1)
            cols = (np.arange(int(c0 * N), int(c1 * N))) % N
            tone[np.ix_(range(int(y0 * N), int(y1 * N)), cols)] = v
            x = c0 * N
            seg = np.arange(int(y0 * N), int(y1 * N))
            for k in (-1, 0, 1):
                h[seg, (int(x) + k) % N] -= 0.7
            for dx in (-13 / px, 13 / px):
                yy = row(y0 * N, y1 * N, 28 / px)
                rivets(h, np.full(len(yy), x + dx), yy, 3.4 / px, 0.9, 0.18)
        for k in (-1, 0, 1):
            h[(int(y0 * N) + k) % N, :] -= 0.7
        for dy in (-13 / px, 13 / px):
            xx = row(0, N, 28 / px)
            rivets(h, xx, np.full(len(xx), y0 * N + dy), 3.4 / px, 0.9, 0.18)
        for q in (1 / 3, 2 / 3):                             # stringer rows inside the sheet
            xx = row(0, N, 38 / px)
            rivets(h, xx, np.full(len(xx), (y0 + (y1 - y0) * q) * N), 3.2 / px, 0.8, 0.14)
    for x in (0.0, 0.25, 0.5, 0.75):                         # frame rows
        yy = row(0, N, 38 / px)
        rivets(h, np.full(len(yy), x * N + 0.05 * N), yy, 3.2 / px, 0.8, 0.14)
    streak = field(N, N, 1.6, 24, sx=9, sy=1)
    cloud = field(N, N, 1.6, 25)
    shade = 1.0 + 0.020 * tone + 0.010 * streak + 0.003 * cloud
    shade -= 0.90 * np.clip(blur(np.clip(-h - 0.35, 0, 1), 1.2), 0, 0.6)
    shade -= 0.10 * np.clip(blur(np.clip(h, 0, 1), 2.0), 0, 1)   # a trace of dirt round the rivets
    h = 2.2 * h + 0.8 * blur(field(N, N, 3.2, 21), 14)
    save("panel", np.clip(shade * 0.5, 0, 1))                # stored at half: 0.5 means unchanged
    save("panel_n", normal_map(h, px), jpg=False)
    save("panel_r", np.clip(0.5 + 0.05 * tone + 0.03 * streak + 0.015 * cloud, 0, 1))


def _fir(N=1024):
    """Douglas fir from the photograph, evened out and brought to the colour of a fresh sheet."""
    c = scan("plywood", N)
    even = np.dstack([c[:, :, i] / blur(c[:, :, i], N / 7) for i in range(3)])
    return np.clip(1 + (even - 1) * 0.80, 0, 2) * np.array([0.735, 0.612, 0.462], np.float32)[None, None, :], level(scan("plywood_r", N))


def ply():
    """Fir plywood, 0.6 x 0.6 m, grain along u, under a thin coat of varnish."""
    col, r = _fir()
    save("ply", np.clip(col, 0, 1))
    save("ply_n", tilt(scan("plywood_n"), k=0.8))
    save("ply_orm", orm(1.0, np.clip(0.52 + 0.05 * r, 0, 1), 0.0))


def deck():
    """The same after some months of boots: varnish worn off, dirt in the grain, heel marks."""
    N = 1024
    col, r = _fir(N)
    trod = smooth(field(N, N, 2.2, 36), -0.6, 1.8)
    grain = np.clip(-level(col[:, :, 1] - blur(col[:, :, 1], 6)), 0, 3) / 3
    heel = np.zeros((N, N), np.float32)
    rng = np.random.default_rng(37)
    for _ in range(46):
        x, y, a, l = rng.uniform(0, N), rng.uniform(0, N), rng.uniform(-0.5, 0.5), rng.uniform(10, 46)
        for wx in (-N, 0, N):
            for wy in (-N, 0, N):
                line(heel, (x + wx, y + wy), (x + wx + math.cos(a) * l, y + wy + math.sin(a) * l), rng.uniform(1.5, 5))
    heel = blur(heel, 1.2) * smooth(field(N, N, 1.2, 38), -0.6, 1.0)
    col = over(col, np.clip(0.30 * trod + 0.55 * grain, 0, 1), rgb(98, 84, 66), 0.62)
    col = over(col, heel, rgb(38, 34, 30), 0.45)
    col = over(col, scan("scratches_a", N)[:, :, 0], rgb(206, 180, 142), 0.45)
    save("deck", np.clip(col, 0, 1))
    save("deck_n", tilt(scan("plywood_n", N), -0.06 * scan("scratches_a", N)[:, :, 0], 0.9, k=1.1))
    save("deck_orm", orm(1.0, np.clip(0.66 + 0.05 * r + 0.10 * trod - 0.12 * heel, 0, 1), 0.0))


def fabric():
    """Cabin lining, 1 x 1 m. Smooth green cotton in sewn panels held by snap fasteners; the
    tubes of padding stitched behind it only just show."""
    N = 1024
    y = np.arange(N) / N
    tube = 0.45 * (0.5 - 0.5 * np.cos(y * math.pi * 28))[:, None] * smooth(field(N, N, 2.6, 45), -1.5, 1.5)
    d = np.abs(((np.arange(N) / N * 2 + 0.5) % 1.0) - 0.5) / 2 * 1000       # a sewn seam each 0.5 m
    pull = np.exp(-d / 60.0)[None, :]
    pucker = field(N, N, 1.8, 42, sx=5, sy=1, lo=6) * pull                   # cloth gathers at the seam
    h = tube * (1 - 0.7 * pull) + 0.55 * blur(pucker, 3) + 0.9 * blur(field(N, N, 3.4, 41), 8)
    h -= (2.4 * np.exp(-(d / 4.0) ** 2))[None, :]
    seam = np.exp(-(d / 5.0) ** 2)[None, :] * np.ones((N, 1))
    stitch = np.zeros((N, N), np.float32)
    snaps = np.zeros((N, N), np.float32)
    for c in (0, N // 2):
        for yy in range(0, N, 8):
            line(stitch, ((c + 9) % N, yy), ((c + 9) % N, yy + 5), 1.6)
        for yy in row(0, N, 128):
            disc(snaps, c + 22, yy, 5.0)
    h += 1.2 * snaps
    thread = field(N, N, 0.0, 44, lo=180)
    crease = np.clip(1 - tube / 0.45, 0, 1)
    lum = 0.88 * (1 + 0.02 * field(N, N, 2.2, 43) + 0.02 * thread - 0.35 * seam - 0.04 * crease - 0.10 * stitch)
    col = over(tint(lum, np.ones(3, np.float32)), snaps, (0.42, 0.40, 0.34))
    save("fabric", col)
    save("fabric_n", normal_map(h, 1.0))
    save("fabric_orm", orm(np.clip(1 - 0.5 * seam - 0.12 * crease, 0, 1), 0.92 - 0.45 * snaps, 0.8 * snaps))


def mat():
    """Pyramid-tread rubber matting, 0.25 x 0.25 m."""
    N = 512
    n = 20
    u = np.abs(((np.arange(N) / N * n) % 1.0) - 0.5) * 2
    h = 1.9 * np.clip(1 - np.maximum(u[None, :], u[:, None]), 0, 0.8)
    dust = np.clip(1 - h / 0.8, 0, 1) * (0.55 + 0.12 * field(N, N, 1.0, 51))
    wear = np.clip((h - 0.9) / 0.6, 0, 1)
    col = tint(0.10 + 0.08 * wear + 0.006 * field(N, N, 0.5, 53), np.array([1, 1, 1.01], np.float32))
    col = over(col, np.clip(dust, 0, 1), rgb(112, 104, 88), 0.40)
    save("mat", col)
    save("mat_n", normal_map(h, 250.0 / N), jpg=False)
    save("mat_orm", orm(np.clip(0.55 + 0.35 * h, 0, 1), np.clip(0.82 - 0.12 * wear + 0.1 * dust, 0, 1), 0.0))


def paint():
    """Wear for painted metal, 0.5 x 0.5 m. Multiplied by each paint's own colour. Red: how
    readily an edge wears. Blue: scratches and chips, where bare metal shows."""
    N = 1024
    cloud, fine = field(N, N, 2.3, 61), field(N, N, 0.6, 62)
    scr = np.clip(scan("scratches_a", N)[:, :, 0] * smooth(field(N, N, 1.8, 64), 0.2, 1.8) * 1.5, 0, 1)
    chips = smooth(field(N, N, 1.1, 66, lo=10), 2.75, 3.05) * smooth(field(N, N, 2.4, 67), 0.2, 1.4)
    gone = np.clip(0.55 * scr + chips, 0, 1)
    lum = np.clip(0.90 + 0.009 * cloud + 0.012 * fine - 0.012 * np.clip(level(scan("metal_r", N)), 0, 3), 0, 1)
    h = 0.05 * field(N, N, 1.2, 65) - 0.09 * blur(gone, 0.8)
    save("paint", np.repeat(lum[:, :, None], 3, 2))
    save("paint_n", normal_map(h, 500.0 / N))
    ready = np.clip(0.5 + 0.22 * field(N, N, 1.0, 68, lo=4), 0, 1)
    save("paint_orm", orm(ready, np.clip(0.58 + 0.05 * cloud + 0.03 * fine + 0.10 * scan("prints", N)[:, :, 0], 0, 1), gone))


def crinkle():
    """Black wrinkle finish, 0.2 x 0.2 m. Red and blue as for paint."""
    N = 512
    a = field(N, N, 0.0, 71, lo=26, hi=44)
    h = 0.35 * blur(np.abs(a), 1.0)
    lum = 0.05 + 0.028 * smooth(h, 0.05, 0.6) + 0.006 * field(N, N, 2.0, 72)
    save("crinkle", np.repeat(lum[:, :, None], 3, 2))
    save("crinkle_n", normal_map(h, 200.0 / N))
    save("crinkle_orm", orm(np.clip(0.5 + 0.22 * field(N, N, 1.0, 74, lo=4), 0, 1), np.clip(0.50 + 0.06 * field(N, N, 1.8, 73), 0, 1), 0.0))


def canvas():
    """Heavy cotton duck, 9 x 9 cm. Tinted per use."""
    c = scan("duck")
    lum = c.mean(2)
    lum = 0.86 * (1 + 1.25 * (lum / blur(lum, 150) - 1))
    save("canvas", np.repeat(np.clip(lum, 0, 1)[:, :, None], 3, 2))
    save("canvas_n", tilt(scan("duck_n"), k=1.2))
    save("canvas_orm", orm(1.0, np.clip(0.92 + 0.02 * level(lum), 0, 1), 0.0))


def vinyl():
    """Leathercloth on the seats, 16 x 16 cm: fine grain, polished by use."""
    N = 1024
    h = level(scan("leather_h"))
    shine = smooth(field(N, N, 2.4, 85), -0.8, 1.6)
    save("vinyl", np.repeat(np.clip(0.86 + 0.030 * h, 0, 1)[:, :, None], 3, 2))
    save("vinyl_n", tilt(scan("leather_n"), k=0.9))
    save("vinyl_orm", orm(np.clip(0.94 + 0.05 * h, 0, 1), np.clip(0.60 - 0.12 * shine + 0.03 * h, 0, 1), 0.0))


def rubber():
    """Moulded rubber, 12 x 12 cm, with a bloom of dust."""
    c = scan("rubber").mean(2)
    save("rubber", np.repeat(np.clip(0.88 + 0.05 * level(c), 0, 1)[:, :, None], 3, 2))
    save("rubber_n", tilt(scan("rubber_n"), k=0.8))
    save("rubber_orm", orm(1.0, np.clip(0.78 + 0.05 * level(scan("rubber_r")), 0, 1), 0.0))


def metal():
    """Bare castings, tube and fittings, 25 x 25 cm. Tinted for aluminium, steel and brass."""
    N = 1024
    prints, scratches = handled(N, 95)
    dull = level(scan("metal_r"))
    save("metal", np.repeat(np.clip(0.93 - 0.030 * dull + 0.05 * scratches - 0.05 * prints, 0, 1)[:, :, None], 3, 2))
    save("metal_n", normal_map(0.018 * field(N, N, 1.0, 96) - 0.03 * scratches, 250.0 / N))
    save("metal_orm", orm(1.0, np.clip(0.42 + 0.055 * dull + 0.16 * prints - 0.06 * scratches, 0, 1), np.clip(0.97 - 0.12 * prints, 0, 1)))


def gun():
    """Parkerised steel with worn high spots, 0.4 x 0.4 m."""
    N = 512
    cloud = field(N, N, 2.2, 91)
    fine = field(N, N, 0.5, 92)
    wear = 0.6 * smooth(field(N, N, 1.4, 93, sx=2), 1.9, 3.6)
    lum = 0.155 + 0.007 * cloud + 0.010 * fine
    col = tint(lum, np.array([0.98, 1.0, 1.02], np.float32))
    col = over(col, wear, (0.42, 0.42, 0.43), 0.55)
    save("gun", col)
    save("gun_n", normal_map(0.03 * fine + 0.05 * cloud, 400.0 / N))
    save("gun_orm", orm(1.0, np.clip(0.50 + 0.06 * cloud + 0.03 * fine - 0.16 * wear, 0, 1), np.clip(0.72 + 0.2 * wear, 0, 1)))


def jacket():
    """The AN/M2's barrel jacket unrolled: 711 mm long by 151 mm round. Six staggered rows of
    ten 19 mm holes, 57 mm apart, measured from Figure 1 of the 1943 GM training manual."""
    W, H = 1024, 256
    sx, sy = W / 711.0, H / 151.0
    solid = np.ones((H, W), np.float32)
    yy, xx = np.mgrid[0:H, 0:W]
    lip = np.zeros((H, W), np.float32)
    for r in range(6):
        cy = (r + 0.5) * H / 6
        for k in range(10):
            cx = (79 + 57 * k + (28.5 if r % 2 else 0)) * sx
            d = np.hypot((xx - cx) / sx, (yy - cy) / sy)
            solid = np.minimum(solid, np.clip((d - 9.5) * sx + 0.5, 0, 1))
            lip = np.maximum(lip, np.exp(-((d - 10.4) / 1.0) ** 2))
    fine = field(W, H, 0.6, 95)
    cloud = field(W, H, 2.0, 96)
    lum = 0.155 + 0.010 * fine + 0.007 * cloud
    col = tint(lum, np.array([0.98, 1.0, 1.02], np.float32))
    col = over(col, lip, (0.34, 0.34, 0.35), 0.5)
    save("jacket", np.dstack([col, solid]))
    save("jacket_n", normal_map(0.03 * fine - 0.35 * lip, 1 / sx), jpg=False)


# --- equipment faces ------------------------------------------------------------------------

class Sheet:
    """An opaque atlas: colour, relief (mm), roughness and metalness, painted in millimetres."""

    def __init__(self, size, up=1):
        """up draws the same layout that many times larger."""
        self.up, size = up, size * up
        self.n = size
        self.col = np.zeros((size, size, 3), np.float32)
        self.h = np.zeros((size, size), np.float32)
        self.r = np.full((size, size), 0.6, np.float32)
        self.m = np.zeros((size, size), np.float32)
        self.regions = {}

    def region(self, name, x, y, w_mm, h_mm, scale):
        x, y, scale = x * self.up, y * self.up, scale * self.up
        s = Face(self, x, y, w_mm, h_mm, scale)
        self.regions[name] = [x / self.n, y / self.n, (x + s.w) / self.n, (y + s.hh) / self.n, w_mm, h_mm]
        assert x + s.w <= self.n and y + s.hh <= self.n, (name, x + s.w, y + s.hh)
        return s


class Face:
    def __init__(self, sheet, x, y, w_mm, h_mm, scale):
        self.s, self.x, self.y, self.k = sheet, x, y, scale
        self.w, self.hh = int(round(w_mm * scale)), int(round(h_mm * scale))
        self.wm, self.hm = w_mm, h_mm
        self.win = (slice(y, y + self.hh), slice(x, x + self.w))

    def mask(self):
        return np.zeros((self.hh, self.w), np.float32)

    def lay(self, mask, colour=None, k=1.0, height=0.0, rough=None, metal=None):
        rows, cols = np.flatnonzero(mask.any(axis=1)), np.flatnonzero(mask.any(axis=0))
        if not len(rows):
            return
        a, b, c, d = rows[0], rows[-1] + 1, cols[0], cols[-1] + 1          # only the part that was drawn on
        mask, win = mask[a:b, c:d], (slice(self.y + a, self.y + b), slice(self.x + c, self.x + d))
        if colour is not None:
            self.s.col[win] = over(self.s.col[win], mask, colour, k)
        if height:
            self.s.h[win] += mask * height
        if rough is not None:
            self.s.r[win] = self.s.r[win] * (1 - mask) + rough * mask
        if metal is not None:
            self.s.m[win] = self.s.m[win] * (1 - mask) + metal * mask

    def fill(self, colour, rough=0.6, metal=0.0, seed=0, amount=0.05, wrinkle=0.0):
        one = np.ones((self.hh, self.w), np.float32)
        self.lay(one, colour, rough=rough, metal=metal)
        n = 1 + amount * field(self.w, self.hh, 2.2, 700 + seed)
        self.s.col[self.win] *= n[:, :, None]
        if wrinkle:
            self.s.h[self.win] += wrinkle * np.abs(blur(field(self.w, self.hh, 0.0, 800 + seed, lo=self.w / 9.0, hi=self.w / 4.0), 0.7))

    # the drawing calls below take millimetres from the face's top left corner
    def rect(self, x0, y0, x1, y1, r=0.0, **k):
        m = self.mask()
        rect(m, x0 * self.k, y0 * self.k, x1 * self.k, y1 * self.k, r * self.k)
        self.lay(m, **k)

    def frame(self, x0, y0, x1, y1, width, r=0.0, **k):
        m = self.mask()
        frame(m, x0 * self.k, y0 * self.k, x1 * self.k, y1 * self.k, max(1.0, width * self.k), r * self.k)
        self.lay(m, **k)

    def disc(self, x, y, r, **k):
        m = self.mask()
        disc(m, x * self.k, y * self.k, r * self.k)
        self.lay(m, **k)

    def ring(self, x, y, r, width, **k):
        m = self.mask()
        ring(m, x * self.k, y * self.k, r * self.k, max(1.0, width * self.k))
        self.lay(m, **k)

    def path(self, pts, width, **k):
        m = self.mask()
        path(m, [(a * self.k, b * self.k) for a, b in pts], max(1.0, width * self.k))
        self.lay(m, **k)

    def text(self, s, x, y, size, colour=(0.86, 0.85, 0.80), align="c", weight=0.13, **k):
        m = self.mask()
        text(m, s, x * self.k, y * self.k, size * self.k, weight=weight, align=align, **{a: b for a, b in k.items() if a in ("angle", "stencil", "gap")})
        self.lay(m, colour)

    def screw(self, x, y, r=2.6):
        self.disc(x, y, r, colour=(0.55, 0.54, 0.52), height=0.8, rough=0.4, metal=0.8)
        self.path([(x - r * 0.7, y - r * 0.3), (x + r * 0.7, y + r * 0.3)], 0.6, colour=(0.12, 0.12, 0.12))

    def knob(self, x, y, r):
        """A bakelite knob seen from the front, with its pointer line."""
        self.disc(x, y, r * 1.16, colour=(0.02, 0.02, 0.02), rough=0.5)
        self.disc(x, y, r, colour=(0.055, 0.055, 0.06), height=2.0, rough=0.35)
        self.disc(x, y, r * 0.72, colour=(0.075, 0.075, 0.08), height=1.0, rough=0.3)
        self.path([(x, y - r * 0.2), (x, y - r * 0.92)], 1.0, colour=(0.85, 0.84, 0.8))

    def dial(self, x, y, r, n=10, labels=None, sweep=(225, -45), needle=0.3, face=(0.035, 0.035, 0.038), ink=(0.86, 0.85, 0.76), title=None):
        """A round instrument: bezel, ticks, figures and a needle."""
        self.disc(x, y, r * 1.12, colour=(0.05, 0.05, 0.05), height=1.6, rough=0.35)
        self.disc(x, y, r, colour=face, height=-1.0, rough=0.25)
        for i in range(n * 5 + 1):
            a = math.radians(sweep[0] + (sweep[1] - sweep[0]) * i / (n * 5))
            big = i % 5 == 0
            r0 = r * (0.78 if big else 0.86)
            self.path([(x + math.cos(a) * r0, y - math.sin(a) * r0), (x + math.cos(a) * r * 0.94, y - math.sin(a) * r * 0.94)],
                      0.5 if big else 0.28, colour=ink)
        for i, s in enumerate(labels or []):
            a = math.radians(sweep[0] + (sweep[1] - sweep[0]) * i / max(1, len(labels) - 1))
            self.text(s, x + math.cos(a) * r * 0.58, y - math.sin(a) * r * 0.58 + r * 0.07, r * 0.15, ink)
        if title:
            self.text(title, x, y + r * 0.80, r * 0.12, ink)
        a = math.radians(sweep[0] + (sweep[1] - sweep[0]) * needle)
        self.path([(x - math.cos(a) * r * 0.16, y + math.sin(a) * r * 0.16), (x + math.cos(a) * r * 0.8, y - math.sin(a) * r * 0.8)], r * 0.045, colour=ink)
        self.disc(x, y, r * 0.08, colour=(0.1, 0.1, 0.1), height=0.4)


WHITE = (0.86, 0.85, 0.80)
BLK = (0.045, 0.045, 0.048)
SILVER = (0.60, 0.60, 0.58)


def store(name, S, mm):
    """Writes an opaque atlas. Relief, roughness and metalness go in at half its size: mm is what
    a pixel of those covers."""
    save(name, S.col)
    save(name + "_n", normal_map(blur(S.h, 1.4)[::2, ::2], mm, wrap=False), jpg=False)
    save(name + "_orm", np.dstack([np.ones_like(S.r), S.r, S.m])[::2, ::2])
    ATLAS[name] = S.regions


def stores():
    import stores as faces
    S = Sheet(4096)
    faces.paint(S)
    store("stores", S, 0.55)


def equip():
    S = Sheet(2048, up=2)
    # BC-348 liaison receiver: 457 x 267 mm
    f = S.region("bc348", 0, 0, 457, 267, 2.0)
    f.fill(BLK, 0.55, seed=1, wrinkle=0.12)
    f.frame(3, 3, 454, 264, 1.0, colour=(0.12, 0.12, 0.12))
    f.rect(150, 22, 330, 118, 6, colour=(0.03, 0.03, 0.03), height=1.5, rough=0.4)
    f.rect(160, 32, 320, 100, 3, colour=(0.80, 0.76, 0.60), height=-2.0, rough=0.25)
    bands = ([200, 260, 320, 380, 440, 500], [1.5, 2, 2.5, 3, 3.5], [3.5, 4, 4.5, 5, 5.5, 6], [6, 7, 8, 9, 9.5], [9.5, 10.5, 11.5, 12.5, 13.5], [13.5, 14.5, 15.5, 16.5, 18])
    for i in range(6):
        y = 45 + i * 10
        f.path([(166, y), (314, y)], 0.35, colour=(0.1, 0.1, 0.1))
        for t in range(37):
            f.path([(168 + t * 4, y), (168 + t * 4, y - (4 if t % 6 == 0 else 2.2))], 0.3, colour=(0.1, 0.1, 0.1))
        for t, v in enumerate(bands[i]):
            f.text(f"{v:g}", 172 + t * 136 / (len(bands[i]) - 1), y - 5.0, 2.8, (0.1, 0.1, 0.1), weight=0.12)
    f.path([(236, 32), (236, 100)], 0.7, colour=(0.6, 0.08, 0.05))
    f.text("MEGACYCLES", 240, 113, 4.5)
    f.text("RADIO RECEIVER BC-348-Q", 240, 17, 5.6)
    for x, y, r, s in ((60, 74, 15, "ANT ALIGN"), (60, 196, 13, "VOL"), (128, 196, 13, "BEAT FREQ"), (212, 190, 19, "BAND SWITCH"), (300, 196, 13, "DIAL LIGHTS")):
        f.knob(x, y, r)
        f.text(s, x, y + r + 12, 4.6)
    f.disc(392, 172, 34, colour=(0.03, 0.03, 0.03), rough=0.4, height=0.6)       # tuning crank
    f.disc(392, 172, 27, colour=(0.09, 0.09, 0.095), rough=0.3, height=3.0)
    f.disc(405, 158, 7, colour=(0.05, 0.05, 0.05), rough=0.25, height=5.0)
    f.text("TUNING", 392, 222, 5.0)
    for x, s in ((372, "CRYSTAL"), (412, "CW OSC")):
        f.disc(x, 62, 5.5, colour=SILVER, rough=0.3, metal=0.9, height=1.0)
        f.path([(x, 62), (x, 50)], 3.4, colour=(0.7, 0.7, 0.68), height=2.0, rough=0.3, metal=0.9)
        f.text(s, x, 78, 4.0)
    f.text("OFF  AVC  MVC", 60, 176, 4.2)
    for x, y in ((9, 9), (448, 9), (9, 258), (448, 258), (120, 9), (360, 9), (228, 258)):
        f.screw(x, y)
    for x in (30, 58):
        f.disc(x, 244, 6, colour=(0.5, 0.48, 0.42), rough=0.35, metal=0.8)
        f.disc(x, 244, 3, colour=(0.02, 0.02, 0.02))
    f.text("TEL", 44, 233, 4.5)

    # BC-375 liaison transmitter: 546 x 600 mm, with a tuning unit plugged in below
    f = S.region("bc375", 0, 560, 546, 600, 1.4)
    f.fill(BLK, 0.55, seed=2, wrinkle=0.10)
    f.frame(4, 4, 542, 596, 1.6, colour=(0.13, 0.13, 0.13))
    f.text("RADIO TRANSMITTER BC-375-E", 273, 24, 8)
    for x, s, lab in ((110, "PLATE CURRENT", ["0", "2", "4"]), (273, "FILAMENT", ["0", "8", "16"]), (436, "ANT CURRENT", ["0", "4", "8"])):
        f.dial(x, 84, 36, 6, lab, (140, 40), 0.26, face=(0.82, 0.79, 0.68), ink=(0.08, 0.08, 0.08))
        f.text(s, x, 142, 6)
    for i, (x, y, s) in enumerate(((80, 200, "A"), (190, 200, "K"), (300, 200, "M"), (410, 200, "N"), (500, 200, "P"))):
        f.knob(x, y, 17)
        f.text(s, x, y - 26, 8)
    f.path([(12, 246), (534, 246)], 1.4, colour=(0.02, 0.02, 0.02), height=-1.0)
    f.rect(22, 262, 524, 584, 6, colour=(0.05, 0.05, 0.053), height=2.0, rough=0.5)
    f.frame(22, 262, 524, 584, 1.6, 6, colour=(0.16, 0.16, 0.16))
    f.text("TRANSMITTER TUNING UNIT TU-5-B", 273, 286, 8)
    f.text("1500 TO 3000 KC", 273, 302, 7)
    for x, s in ((130, "MO TUNING"), (416, "PA TUNING")):
        f.disc(x, 392, 58, colour=(0.03, 0.03, 0.03), rough=0.4)
        for t in range(100):
            a = math.radians(t * 3.6)
            r0 = 49 if t % 5 else 45
            f.path([(x + math.cos(a) * r0, 392 + math.sin(a) * r0), (x + math.cos(a) * 55, 392 + math.sin(a) * 55)], 0.6, colour=WHITE)
        f.disc(x, 392, 36, colour=(0.075, 0.075, 0.08), height=4, rough=0.3)
        f.disc(x + 16, 374, 8, colour=(0.05, 0.05, 0.05), height=5, rough=0.25)
        f.text(s, x, 468, 7)
    f.knob(273, 392, 20)
    f.text("BAND CHANGE", 273, 428, 6)
    f.rect(150, 494, 396, 566, 2, colour=(0.78, 0.75, 0.64), rough=0.7)
    f.text("CALIBRATION CHART", 273, 508, 6, (0.12, 0.12, 0.12))
    for r in range(5):
        for c in range(4):
            f.text(f"{1500 + 75 * (r * 4 + c)}", 180 + c * 62, 520 + r * 10, 5, (0.15, 0.15, 0.15), weight=0.1)
    for x, y in ((12, 12), (534, 12), (12, 588), (534, 588), (34, 274), (512, 274), (34, 572), (512, 572)):
        f.screw(x, y, 4)

    # SCR-274-N command set: receivers and transmitters, each 140 x 200 mm. Most were bare metal.
    bands = [("BC-453-A", "190-550 KC", (0.60, 0.60, 0.58)), ("BC-454-A", "3-6 MC", (0.62, 0.62, 0.60)), ("BC-455-A", "6-9.1 MC", (0.58, 0.58, 0.56))]
    for i, (name, band, base) in enumerate(bands):
        f = S.region(f"rx{i}", 930 + i * 290, 0, 140, 200, 2.0)
        f.fill(base, 0.42, 0.75, seed=10 + i)
        f.rect(16, 16, 124, 78, 5, colour=(0.05, 0.05, 0.05), height=1.5, rough=0.45, metal=0.0)
        m = f.mask()
        disc(m, 70 * f.k, 92 * f.k, 59 * f.k)
        rect(m, 0, 72 * f.k, 140 * f.k, 200 * f.k, erase=True)
        f.lay(m, (0.82, 0.79, 0.66), height=-1.0, rough=0.3)
        figs = (("190", "280", "370", "460", "550"), ("3", "3.75", "4.5", "5.25", "6"), ("6", "6.8", "7.6", "8.4", "9.1"))[i]
        for t in range(25):
            a = math.radians(148 - t * 116 / 24)
            r0 = 50 if t % 6 else 46
            f.path([(70 + math.cos(a) * r0, 92 - math.sin(a) * r0), (70 + math.cos(a) * 55, 92 - math.sin(a) * 55)], 0.6, colour=(0.08, 0.08, 0.08))
        for t, v in enumerate(figs):
            a = math.radians(144 - t * 108 / 4)
            f.text(v, 70 + math.cos(a) * 38, 94 - math.sin(a) * 38, 5, (0.08, 0.08, 0.08))
        a = math.radians((103, 76, 50)[i])
        f.path([(70 + math.cos(a) * 24, 92 - math.sin(a) * 24), (70 + math.cos(a) * 55, 92 - math.sin(a) * 55)], 0.9, colour=(0.65, 0.1, 0.06))
        f.disc(70, 122, 21, colour=(0.05, 0.05, 0.05), height=3, rough=0.35, metal=0.0)
        f.disc(80, 114, 5.5, colour=(0.09, 0.09, 0.09), height=3, rough=0.25, metal=0.0)
        f.text(name, 70, 160, 7, (0.08, 0.08, 0.08))
        f.text(band, 70, 171, 6, (0.08, 0.08, 0.08))
        f.rect(40, 178, 100, 194, 2, colour=(0.05, 0.05, 0.05), height=1.2, metal=0.0)
        f.text("RECEIVER", 70, 189, 5.4)
        for x, y in ((7, 7), (133, 7), (7, 193), (133, 193)):
            f.screw(x, y)
    for i, (name, band) in enumerate((("BC-457-A", "4-5.3 MC"), ("BC-458-A", "5.3-7 MC"))):
        f = S.region(f"tx{i}", 930 + i * 290, 420, 140, 200, 2.0)
        f.fill((0.59, 0.59, 0.57), 0.42, 0.75, seed=20 + i)
        for y, s in ((48, "FREQUENCY"), (128, "ANT COUPLING")):
            f.disc(46, y, 30, colour=(0.045, 0.045, 0.045), height=1.2, rough=0.4, metal=0.0)
            for t in range(40):
                a = math.radians(t * 9)
                f.path([(46 + math.cos(a) * (22 if t % 5 else 19), y + math.sin(a) * (22 if t % 5 else 19)), (46 + math.cos(a) * 26, y + math.sin(a) * 26)], 0.6, colour=WHITE)
            f.disc(46, y, 13, colour=(0.08, 0.08, 0.08), height=4, rough=0.3)
            f.text(s, 46, y + 41, 5.4, (0.08, 0.08, 0.08))
        f.disc(106, 54, 17, colour=(0.05, 0.05, 0.05), height=1, rough=0.2, metal=0.0)
        f.ring(106, 54, 17, 2, colour=(0.72, 0.72, 0.70), height=1, metal=0.9, rough=0.3)
        f.knob(106, 122, 13)
        f.text("ANT IND", 106, 148, 5, (0.08, 0.08, 0.08))
        f.text(name, 70, 186, 7, (0.08, 0.08, 0.08))
        f.text(band, 70, 195, 5, (0.08, 0.08, 0.08))
        for x, y in ((7, 7), (133, 7), (7, 193), (133, 193)):
            f.screw(x, y)

    # Oxygen regulator, bomb-control panel, fuse box
    f = S.region("oxygen", 1530, 420, 120, 120, 2.0)
    f.fill((0.10, 0.10, 0.105), 0.5, seed=30)
    f.dial(60, 60, 44, 5, ["0", "100", "200", "300", "400", "500"], (225, -45), 0.71, title="OXYGEN PSI")
    for x, y in ((8, 8), (112, 8), (8, 112), (112, 112)):
        f.screw(x, y)
    f = S.region("flow", 1790, 420, 120, 120, 2.0)
    f.fill((0.10, 0.10, 0.105), 0.5, seed=31)
    f.disc(60, 60, 40, colour=(0.04, 0.04, 0.04), height=1.2)
    f.rect(34, 44, 86, 76, 10, colour=(0.8, 0.8, 0.74), height=-1.0, rough=0.25)
    f.disc(60, 60, 8, colour=(0.05, 0.05, 0.05))
    f.text("FLOW INDICATOR", 60, 112, 6)

    f = S.region("bombpanel", 800, 860, 330, 230, 1.6)
    f.fill(BLK, 0.5, seed=32, wrinkle=0.08)
    f.frame(3, 3, 327, 227, 1.2, colour=(0.14, 0.14, 0.14))
    f.dial(60, 60, 34, 5, ["0", "1", "2", "3", "4", "5"], (225, -45), 0.5, title="ALTITUDE")
    f.dial(145, 60, 34, 6, ["50", "150", "250", "350"], (225, -45), 0.55, title="AIRSPEED")
    f.dial(240, 66, 44, 10, ["5", "15", "25", "35", "50"], (225, -45), 0.11, title="INTERVAL FT")
    f.text("BOMB RELEASE", 110, 118, 7)
    for r in range(2):
        for c in range(8):
            x, y = 26 + c * 24, 138 + r * 34
            f.disc(x, y, 4.2, colour=(0.75, 0.12, 0.05) if (r, c) == (0, 0) else (0.55, 0.40, 0.08), height=1, rough=0.2)
            f.path([(x, y + 14), (x, y + 8)], 2.6, colour=(0.7, 0.7, 0.68), height=2, metal=0.9, rough=0.3)
    f.text("RELEASE", 236, 134, 5)
    f.text("RACK", 290, 134, 5)
    f.text("SELECT", 210, 170, 4)
    f.text("TRAIN", 236, 184, 4)
    f.text("SALVO", 263, 170, 4)
    f.knob(236, 158, 15)
    f.knob(290, 158, 12)
    f.rect(216, 192, 312, 212, 2, colour=(0.70, 0.08, 0.05), height=1.5)
    f.text("BOMB DOORS", 264, 206, 7, WHITE)
    for x, y in ((9, 9), (321, 9), (9, 221), (321, 221)):
        f.screw(x, y)

    f = S.region("fusebox", 1340, 860, 220, 300, 1.4)
    f.fill((0.20, 0.215, 0.16), 0.6, seed=33)
    f.frame(6, 6, 214, 294, 2, 6, colour=(0.12, 0.13, 0.09), height=-1.0)
    f.rect(40, 40, 180, 130, 3, colour=(0.80, 0.77, 0.66), rough=0.7)
    f.text("FUSE PANEL", 110, 56, 9, (0.1, 0.1, 0.1))
    for r in range(6):
        f.path([(50, 68 + r * 10), (170, 68 + r * 10)], 0.7, colour=(0.3, 0.3, 0.3))
    for x in (50, 170):
        f.disc(x, 262, 9, colour=SILVER, height=3, metal=0.9, rough=0.35)
    f.text("SPARE FUSES INSIDE", 110, 170, 7)

    # Station chart: a made-up coast with a plotted course, 420 x 560 mm
    f = S.region("chart", 1660, 700, 330, 440, 1.1)
    f.fill((0.80, 0.77, 0.66), 0.92, seed=40, amount=0.02)
    land = field(f.w, f.hh, 3.4, 41)
    gx = np.linspace(-1.4, 1.4, f.w)[None, :]
    land = land + 1.6 * gx
    f.lay(smooth(land, 0.30, 0.34), (0.74, 0.72, 0.55), 0.8)
    f.lay(np.clip(1 - np.abs(land - 0.32) / 0.035, 0, 1), (0.25, 0.33, 0.42))
    f.lay(smooth(0.30 - land, 0.0, 0.03), (0.62, 0.72, 0.74), 0.55)
    for i in range(1, 7):
        f.path([(i * 47, 0), (i * 47, 440)], 0.4, colour=(0.45, 0.45, 0.42))
        f.path([(0, i * 62), (330, i * 62)], 0.4, colour=(0.45, 0.45, 0.42))
    legs = [(38, 60), (110, 128), (196, 150), (262, 262), (226, 338), (120, 300), (52, 100)]
    f.path(legs, 1.3, colour=(0.65, 0.10, 0.07))
    for a, b in legs:
        f.ring(a, b, 5, 1.0, colour=(0.65, 0.10, 0.07))
    for i, (a, b) in enumerate(legs[:-1]):
        f.text(str(i + 1), a + 12, b - 4, 8, (0.15, 0.15, 0.3))
    f.rect(90, 404, 240, 430, colour=(0.80, 0.77, 0.66))
    f.frame(90, 404, 240, 430, 0.6, colour=(0.2, 0.2, 0.2))
    f.text("PLOTTING CHART", 165, 421, 9, (0.15, 0.15, 0.15))
    f.frame(8, 8, 322, 432, 0.8, colour=(0.2, 0.2, 0.2))

    # Placards
    def placard(name, x, y, w, h, k, lines, bg=(0.04, 0.04, 0.04), ink=WHITE, size=8.0, metal=0.0):
        f = S.region(name, x, y, w, h, k)
        f.fill(bg, 0.45, metal, seed=len(S.regions))
        f.frame(2, 2, w - 2, h - 2, 0.8, 2, colour=ink)
        step = (h - 8) / len(lines)
        for i, s in enumerate(lines):
            f.text(s, w / 2, 4 + step * (i + 0.5) + size * 0.5, size, ink)
        for px, py in ((6, 6), (w - 6, 6), (6, h - 6), (w - 6, h - 6)):
            f.screw(px, py, 1.8)
        return f

    def cartridge(f, x, y, size, left):
        """The little cartridge drawn on Boeing's loading placards."""
        s = -1 if left else 1
        f.rect(min(x - s * size * .5, x + s * size * .2), y - size * .09, max(x - s * size * .5, x + s * size * .2), y + size * .09, 0, colour=WHITE)
        f.path([(x + s * size * .2, y), (x + s * size * .5, y)], size * .1, colour=WHITE)

    f = placard("tail_box", 0, 1420, 260, 76, 2.0, ["WHEN USING FLEXIBLE CHUTE", "LOAD POINTS INBOARD", "", "WHEN USING FIXED TRACK", "LOAD POINTS OUTBOARD", ""], size=6.0)
    cartridge(f, 130, 33, 44, True)
    cartridge(f, 130, 67, 44, False)
    f = placard("cheek_box", 540, 1420, 260, 76, 2.0, ["LOAD FOR R.H. GUN", "", "LOAD FOR L.H. GUN", ""], size=8.5)
    cartridge(f, 130, 30, 56, False)
    cartridge(f, 130, 63, 56, True)
    f = placard("radio_box", 1330, 1570, 150, 50, 2.0, ["LOAD POINTS AFT", ""], size=9)
    cartridge(f, 75, 36, 52, False)
    placard("turret_floor", 1080, 1420, 240, 50, 2.0, ["LIFT FLOOR FOR", "TURRET CLEARANCE"], size=11)
    placard("transfer", 1580, 1420, 180, 60, 2.0, ["TRANSFER VALVES", "ENGINE TANKS", "OFF        ON"], size=9)
    placard("data", 0, 1580, 150, 84, 2.0, ["BOEING AIRCRAFT COMPANY", "MODEL B-17G-45-BO", "SERIAL AF 42-97385", "SEATTLE WASH. U.S.A."], bg=(0.55, 0.55, 0.53), ink=(0.06, 0.06, 0.06), size=6.6, metal=0.7)
    # a page from the operator's log, in his handwriting
    f = S.region("log", 320, 1600, 110, 150, 2.0)
    f.fill((0.82, 0.79, 0.68), 0.92, seed=50, amount=0.02)
    f.text("RADIO LOG", 55, 14, 6, (0.15, 0.15, 0.15))
    rng = np.random.default_rng(50)
    for r in range(12):
        y = 26 + r * 10
        f.path([(8, y + 2), (102, y + 2)], 0.3, colour=(0.45, 0.5, 0.6))
        xx = 12
        while xx < 92 and r < 9:
            l = rng.uniform(4, 13)
            f.path([(xx + t, y + rng.uniform(-1.6, 0.4)) for t in np.arange(0, l, 1.3)], 0.45, colour=(0.12, 0.13, 0.25))
            xx += l + 3

    def checklist(name, x, y, k, title, items):
        """A page of the approved B-17F and G check list, revised 1 March 1944, as printed in the
        AAF pilot training manual. A / breaks a line where the page did or would."""
        f = S.region(name, x, y, 110, 150, k)
        f.fill((0.82, 0.79, 0.68), 0.92, seed=len(S.regions), amount=0.015)
        ink = (0.10, 0.10, 0.10)
        f.text("APPROVED B-17F AND G CHECK LIST", 55, 10, 3.6, ink, weight=0.16)
        f.text(title, 55, 19, 4.8, ink, weight=0.18)
        rows = [(f"{i + 1}. {s}" if j == 0 else s, 0 if j == 0 else 7) for i, it in enumerate(items) for j, s in enumerate(it.split("/"))]
        size = min(3.6, min((98 - dx) / draw.text_width(s, 1.0) for s, dx in rows))
        for i, (s, dx) in enumerate(rows):
            f.text(s, 6 + dx, 22 + 124 / len(rows) * (i + 0.8), size, ink, align="l", weight=0.15)
    checklist("checklist", 1800, 2, 2.2, "BEFORE STARTING", [
        "PILOT'S PREFLIGHT-COMPLETE", "FORM 1A-CHECKED", "CONTROLS AND SEATS-CHECKED", "FUEL TRANSFER VALVES & SWITCH-OFF",
        "INTERCOOLERS-COLD", "GYROS-UNCAGED", "FUEL SHUT-OFF SWITCHES-OPEN", "GEAR SWITCH-NEUTRAL", "COWL FLAPS-OPEN RIGHT-/OPEN LEFT-LOCKED",
        "TURBOS-OFF", "IDLE CUT-OFF-CHECKED", "THROTTLES-CLOSED", "HIGH RPM-CHECKED", "AUTOPILOT-OFF", "DE-ICERS AND ANTI-ICERS,/WING AND PROP-OFF",
        "CABIN HEAT-OFF", "GENERATORS-OFF"])
    checklist("checklist2", 560, 1600, 2.0, "STARTING ENGINES", [
        "FIRE GUARD AND CALL CLEAR-/LEFT RIGHT", "MASTER SWITCH-ON", "BATTERY SWITCHES AND INVERTERS-/ON & CHECKED", "PARKING BRAKES-HYDRAULIC CHECK-/ON-CHECKED",
        "BOOSTER PUMPS-PRESSURE-/ON & CHECKED", "CARBURETOR FILTERS-OPEN", "FUEL QUANTITY-GALLONS PER TANK", "START ENGINES: BOTH MAGNETOS ON/AFTER ONE REVOLUTION",
        "FLIGHT INDICATOR & VACUUM/PRESSURES CHECKED", "RADIO-ON", "CHECK INSTRUMENTS-CHECKED", "CREW REPORT", "RADIO CALL & ALTIMETER-SET"])

    # Yoke hub badge, throttle lettering, Norden face
    f = S.region("yoke_hub", 800, 1600, 90, 60, 2.0)
    f.fill((0.05, 0.05, 0.052), 0.4, seed=60)
    f.text("B-17", 45, 36, 16, (0.75, 0.74, 0.68))
    # top of the control pedestal: the G had one electronic turbo knob where the F had four levers
    f = S.region("quadrant", 1000, 1700, 240, 120, 2.0)
    f.fill((0.08, 0.085, 0.07), 0.55, seed=61)
    f.text("TURBO BOOST SELECTOR", 60, 112, 6)
    f.text("MIXTURE", 180, 112, 8)
    for t in range(11):
        a = math.radians(225 - 27 * t)
        f.path([(60 + math.cos(a) * 32, 54 - math.sin(a) * 32), (60 + math.cos(a) * 37, 54 - math.sin(a) * 37)], 0.9, colour=WHITE)
        f.text(str(t), 60 + math.cos(a) * 44, 57 - math.sin(a) * 44, 7)
    for e in range(4):
        f.rect(149 + e * 18, 14, 155 + e * 18, 94, 2, colour=(0.01, 0.01, 0.01), height=-2.5)

    # pilot's electrical panel, on the wall by his left arm. It was bronze green, not black.
    f = S.region("pilot_elec", 6, 1760, 210, 200, 1.4)
    f.fill((0.145, 0.165, 0.105), 0.55, seed=63)
    f.frame(3, 3, 207, 197, 1.0, colour=(0.08, 0.09, 0.06))
    for i in range(4):
        f.dial(30 + i * 50, 32, 18, 4, ["0", "150", "300"], (225, -45), 0.3 + 0.03 * i)
        f.text(f"GEN {i + 1}", 30 + i * 50, 62, 5.5)
    for r, row_labels in enumerate((("BAT 1", "BAT 2", "BAT 3", "INV", "HYD PUMP"), ("GEN 1", "GEN 2", "GEN 3", "GEN 4", "PITOT"), ("POS LTS", "FORM LTS", "PASSING", "ALARM", "HTR"))):
        for c, s in enumerate(row_labels):
            x, y = 26 + c * 40, 84 + r * 38
            f.disc(x, y, 5, colour=SILVER, height=1.0, rough=0.3, metal=0.9)
            f.path([(x, y), (x, y - 9)], 3.2, colour=(0.72, 0.72, 0.70), height=2.0, rough=0.3, metal=0.9)
            f.text(s, x, y + 15, 5.0)

    # co-pilot's auxiliary panel: filter lights, starters, fire extinguisher
    f = S.region("copilot_aux", 1090, 1535, 200, 140, 1.1)
    f.fill(BLK, 0.5, seed=64, wrinkle=0.08)
    f.frame(3, 3, 197, 137, 1.2, colour=(0.14, 0.14, 0.14))
    f.text("CARB AIR FILTERS", 62, 14, 6)
    for i in range(4):
        f.disc(22 + i * 27, 28, 6, colour=(0.55, 0.38, 0.06), height=1, rough=0.2)
    f.text("STARTERS", 62, 60, 6)
    for i in range(4):
        x = 22 + i * 27
        f.disc(x, 80, 5, colour=SILVER, height=1.0, rough=0.3, metal=0.9)
        f.path([(x, 80), (x, 71)], 3.4, colour=(0.72, 0.72, 0.70), height=2.0, rough=0.3, metal=0.9)
        f.text(str(i + 1), x, 97, 7)
    f.text("ENGINE FIRE", 158, 14, 6)
    f.knob(158, 42, 15)
    for x in (142, 174):
        f.rect(x - 11, 88, x + 11, 100, 3, colour=(0.62, 0.06, 0.04), height=3)
    f.text("PULL", 158, 116, 7)

    # spare tuning unit for the liaison transmitter, as stacked on the aft bulkhead
    f = S.region("tuning", 790, 1236, 430, 200, 0.86)
    f.fill(BLK, 0.55, seed=65, wrinkle=0.08)
    f.frame(4, 4, 426, 196, 1.8, colour=(0.15, 0.15, 0.15))
    f.text("TRANSMITTER TUNING UNIT", 215, 22, 10)
    for x in (86, 344):
        f.disc(x, 104, 48, colour=(0.03, 0.03, 0.03), rough=0.4)
        for t in range(50):
            a = math.radians(t * 7.2)
            f.path([(x + math.cos(a) * 38, 104 + math.sin(a) * 38), (x + math.cos(a) * 45, 104 + math.sin(a) * 45)], 1.1, colour=WHITE)
        f.disc(x, 104, 30, colour=(0.075, 0.075, 0.08), height=4, rough=0.3)
    f.knob(215, 82, 17)
    f.rect(160, 122, 270, 176, 2, colour=(0.76, 0.73, 0.62), rough=0.7)
    for r in range(4):
        f.path([(168, 134 + r * 11), (262, 134 + r * 11)], 1.2, colour=(0.3, 0.3, 0.3))
    for x, y in ((14, 14), (416, 14), (14, 186), (416, 186)):
        f.screw(x, y, 5)

    # interphone jack box, one at every station
    f = S.region("jackbox", 330, 1908, 110, 88, 1.55)
    f.fill(BLK, 0.5, seed=66, wrinkle=0.08)
    f.knob(55, 48, 14)
    for t, s in enumerate(("COMP", "LIAISON", "COMMAND", "INTER", "CALL")):
        a = math.radians(198 - 54 * t)
        f.text(s, 55 + math.cos(a) * 36, 50 - math.sin(a) * 27, 5.6)
    for x, y in ((7, 7), (103, 7), (7, 81), (103, 81)):
        f.screw(x, y, 2.4)
    f = S.region("norden", 1520, 1700, 170, 130, 2.0)
    f.fill((0.045, 0.045, 0.048), 0.5, seed=62, wrinkle=0.10)
    f.dial(50, 48, 30, 6, ["0", "20", "40", "60"], (225, -45), 0.4, title="RATE")
    f.dial(124, 48, 24, 5, ["0", "5", "10"], (225, -45), 0.6, title="TRAIL")
    for x in (30, 70, 110, 146):
        f.knob(x, 104, 9)
    store("equip", S, 0.5)


# --- stencils --------------------------------------------------------------------------------

def marks():
    """Cut-out lettering, 1 px = 0.25 mm. The colour is in the sheet; alpha cuts it out."""
    W, H = 4096, 2048
    col = np.zeros((H, W, 3), np.float32)
    a = np.zeros((H, W), np.float32)
    regions = {}
    k = 4.0
    pen = [6, 6, 0]                     # x, y, tallest so far in this row

    def label(name, lines, size, colour=(0.05, 0.05, 0.05), stencil=True, weight=0.17, gap=0.3, worn=0.3):
        w = max(draw.text_width(s, size * k, gap) for s in lines) + size * k * 0.6
        h = (len(lines) * 1.55 - 0.35) * size * k + size * k * 0.3
        w, h = int(math.ceil(w)), int(math.ceil(h))
        if pen[0] + w > W - 6:
            pen[0], pen[1], pen[2] = 6, pen[1] + pen[2] + 10, 0
        x, y = pen[0], pen[1]
        assert y + h < H, name
        m = np.zeros((h, w), np.float32)
        for i, s in enumerate(lines):
            text(m, s, w / 2, size * k * (1.15 + 1.55 * i), size * k, weight=weight, gap=gap, align="c", stencil=stencil)
        if worn:
            m *= np.clip(1.15 - worn * smooth(field(w, h, 1.2, 900 + len(regions)), 0.4, 1.9) * 2.4, 0, 1)
        a[y:y + h, x:x + w] = m
        col[y:y + h, x:x + w] = colour
        regions[name] = [x / W, y / H, (x + w) / W, (y + h) / H, w / k, h / k]
        pen[0] += w + 10
        pen[2] = max(pen[2], h)

    ink, white, yellow = (0.05, 0.05, 0.05), (0.85, 0.84, 0.79), (0.85, 0.62, 0.08)
    label("oxygen", ["AVIATORS", "BREATHING", "OXYGEN"], 26, ink)
    label("o2_spec", ["TYPE G-1", "NON-SHATTERABLE", "MAX PRESS. 450 PSI"], 13, ink)
    label("waist_box", ["CAL. .50", "300 ROUNDS"], 28, ink)
    label("cheek_rounds", ["CAL. .50", "300 RDS PER GUN"], 20, ink)
    label("tail_rounds", ["CAL. .50", "565 ROUNDS"], 24, ink)
    label("bomb", ["500 LB. G.P.", "AN-M64", "TNT"], 30, ink)
    label("bomb_lot", ["LOT 7-43", "POP"], 15, ink)
    label("co2", ["CARBON DIOXIDE", "FIRE EXTINGUISHER"], 11, ink, stencil=False)
    label("firstaid", ["FIRST AID"], 22, white, stencil=False)
    label("armor", ["ARMOR PLATE", "DO NOT DRILL"], 14, white)
    label("nostep", ["NO STEP"], 24, ink)
    label("wd42", ["42-97385"], 40, ink)
    label("top_can", ["CAL. .50", "133 ROUNDS"], 13, yellow)
    label("o2_unit", ["PORTABLE OXYGEN UNIT"], 9, white, stencil=False, worn=0.15)
    label("o2_breathing", ["BREATHING", "OXYGEN"], 13, white, worn=0.2)
    label("firstaid_kit", ["KIT, FIRST-AID", "AERONAUTIC"], 12, ink, stencil=False, worn=0.2)
    label("scr578", ["EMERGENCY RADIO", "SCR-578-A"], 20, ink)
    label("us_army", ["U.S. ARMY"], 17, ink)
    label("chute", ["PARACHUTE", "TYPE A-3"], 12, ink, stencil=False)
    label("fragile", ["BOMBSIGHT", "HANDLE WITH CARE"], 12, white)
    # colour bands and a red cross
    x, y = pen[0], pen[1]
    c = int(60 * k)
    cross = np.zeros((c, c), np.float32)
    rect(cross, 23 * k, 7 * k, 37 * k, 53 * k)
    rect(cross, 7 * k, 23 * k, 53 * k, 37 * k)
    a[y:y + c, x:x + c] = cross
    col[y:y + c, x:x + c] = (0.62, 0.05, 0.04)
    regions["cross"] = [x / W, y / H, (x + c) / W, (y + c) / H, 60, 60]
    # Colour runs out past the letters so shrunken copies don't pick up a dark rim.
    save("marks", np.dstack([col, a]))
    ATLAS["marks"] = regions


def glass():
    """What catches the light on a clean plexiglass pane, 0.5 x 0.5 m: hairline scratches, the
    arcs left by wiping it, and a little dust."""
    N = 512
    rng = np.random.default_rng(171)
    hair, wiped = np.zeros((N, N), np.float32), np.zeros((N, N), np.float32)

    def stroke(mask, pts, w):
        for wx in (-N, 0, N):
            for wy in (-N, 0, N):
                path(mask, [(x + wx, y + wy) for x, y in pts], w)
    for _ in range(130):
        x, y, a, l, bend = rng.uniform(0, N), rng.uniform(0, N), rng.uniform(0, 2 * math.pi), 10 + 80 * rng.uniform(0, 1) ** 3, rng.uniform(-0.5, 0.5)
        pts = [(x, y)]
        for k in range(6):
            x, y, a = x + math.cos(a) * l / 6, y + math.sin(a) * l / 6, a + bend / 6
            pts.append((x, y))
        one = np.zeros((N, N), np.float32)
        stroke(one, pts, 0.9)
        hair = np.maximum(hair, one * rng.uniform(0.15, 1.0) ** 2)
    for _ in range(7):
        x, y, r, a, span = rng.uniform(0, N), rng.uniform(0, N), rng.uniform(70, 190), rng.uniform(0, 2 * math.pi), rng.uniform(0.8, 1.9)
        one = np.zeros((N, N), np.float32)
        for k in range(9):
            q = r + k * rng.uniform(2.5, 4.5)
            stroke(one, [(x + q * math.cos(a + span * i / 14), y + q * math.sin(a + span * i / 14)) for i in range(15)], rng.uniform(0.8, 2.2))
        wiped = np.maximum(wiped, one * rng.uniform(0.4, 1.0))
    cloud = field(N, N, 2.2, 172)
    dust = smooth(field(N, N, 0.4, 173), 2.6, 3.6)
    save("glass", np.clip(0.45 * hair + 0.34 * blur(wiped, 1.3) * smooth(cloud, -1.2, 1.2) + 0.45 * blur(dust, 0.6) + 0.30 * smooth(cloud, -0.8, 2.6), 0, 1))


def instruments():
    from instruments import paint_faces
    sheet = Sheet(2048)
    paint_faces(sheet)
    save("instruments", sheet.col, jpg=False)


def _gd_const(path, name):
    """A constant dictionary out of a GDScript file, written as plain literals."""
    import ast
    import re
    src = open(path, encoding="utf-8").read()
    start = src.index(f"const {name} := ") + len(f"const {name} := ")
    depth, end = 0, start
    for i, ch in enumerate(src[start:], start):
        depth += ch in "{["
        depth -= ch in "}]"
        if depth == 0:
            end = i + 1
            break
    body = re.sub(r"#[^\n]*", "", src[start:end])
    return ast.literal_eval(body)


def _sd_box(px, py, cx, cy, hx, hy):
    dx = np.abs(px - cx) - hx
    dy = np.abs(py - cy) - hy
    return np.hypot(np.maximum(dx, 0), np.maximum(dy, 0)) + np.minimum(np.maximum(dx, dy), 0)


def _sd_rbox(px, py, x0, x1, y0, y1, r):
    return _sd_box(px, py, (x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) / 2 - r, (y1 - y0) / 2 - r) - r


def _sd_polygon(px, py, pts):
    """Exact signed distance to a polygon (negative inside)."""
    v = np.asarray(pts, np.float64)
    d = (px - v[0, 0]) ** 2 + (py - v[0, 1]) ** 2
    s = np.ones_like(px)
    j = len(v) - 1
    for i in range(len(v)):
        ex, ey = v[j, 0] - v[i, 0], v[j, 1] - v[i, 1]
        wx, wy = px - v[i, 0], py - v[i, 1]
        t = np.clip((wx * ex + wy * ey) / (ex * ex + ey * ey), 0.0, 1.0)
        d = np.minimum(d, (wx - ex * t) ** 2 + (wy - ey * t) ** 2)
        c1 = py >= v[i, 1]
        c2 = py < v[j, 1]
        c3 = ex * wy > ey * wx
        flip = (c1 & c2 & c3) | (~c1 & ~c2 & ~c3)
        s = np.where(flip, -s, s)
        j = i
    return s * np.sqrt(d)


def _sd_stroke(px, py, a, b, w):
    """A straight stroke of width w from a to b, its ends cut square to it."""
    ax, ay = a
    dx, dy = b[0] - ax, b[1] - ay
    n = math.hypot(dx, dy)
    ux, uy = dx / n, dy / n
    lx = (px - ax) * ux + (py - ay) * uy - n / 2
    ly = -(px - ax) * uy + (py - ay) * ux
    return _sd_box(lx, ly, 0.0, 0.0, n / 2, w / 2)


def _glyph(ch, px, py, x0, x1, y0, y1, s):
    """Block capitals and numerals of constant stroke s in the box x0..x1, y0..y1: bars and
    strokes, with the outer corners of the round ones eased. An estimate of the style: the
    398th's account of its markings says their order, size and letter shape were not standard."""
    xm, ym = (x0 + x1) / 2, (y0 + y1) / 2
    w = x1 - x0

    def bar(xa, xb, ya, yb):
        return _sd_box(px, py, (xa + xb) / 2, (ya + yb) / 2, (xb - xa) / 2, (yb - ya) / 2)

    top, bottom, middle = bar(x0, x1, y1 - s, y1), bar(x0, x1, y0, y0 + s), bar(x0, x1, ym - s / 2, ym + s / 2)
    left, right = bar(x0, x0 + s, y0, y1), bar(x1 - s, x1, y0, y1)
    upper_left, lower_left = bar(x0, x0 + s, ym, y1), bar(x0, x0 + s, y0, ym)
    upper_right, lower_right = bar(x1 - s, x1, ym, y1), bar(x1 - s, x1, y0, ym)
    box = bar(x0, x1, y0, y1)
    ease = _sd_rbox(px, py, x0, x1, y0, y1, 0.3 * w)
    if ch == "O":
        inner = _sd_rbox(px, py, x0 + s, x1 - s, y0 + s, y1 - s, max(0.3 * w - s, 0.02 * w))
        return np.maximum(ease, -inner)
    if ch == "-":
        return bar(x0, x1, ym - s / 2, ym + s / 2)
    if ch == "X":
        a = _sd_stroke(px, py, (x0 + 0.5 * s, y1), (x1 - 0.5 * s, y0), s * 1.1)
        b = _sd_stroke(px, py, (x1 - 0.5 * s, y1), (x0 + 0.5 * s, y0), s * 1.1)
        return np.maximum(np.minimum(a, b), box)
    if ch == "W":
        t, u = y1, y0
        k = 0.5 * s / 0.95                      # keep the outer strokes inside the box
        pts = [(x0 + k, t), (xm - 0.25 * w, u), (xm, y0 + 0.68 * (y1 - y0)), (xm + 0.25 * w, u), (x1 - k, t)]
        d = np.minimum.reduce([_sd_stroke(px, py, pts[i], pts[i + 1], s) for i in range(4)])
        return np.maximum(d, box)
    if ch == "7":
        d = np.minimum(top, _sd_stroke(px, py, (x1 - 0.5 * s, y1 - s), (x0 + 0.35 * w, y0), s * 1.1))
        return np.maximum(d, box)
    parts = {
        "2": [top, upper_right, middle, lower_left, bottom],
        "3": [top, right, bar(x0 + 0.3 * w, x1, ym - s / 2, ym + s / 2), bottom],
        "5": [top, upper_left, middle, lower_right, bottom],
        "8": [top, middle, bottom, left, right],
        "9": [top, upper_left, middle, right, bottom],
    }[ch]
    return np.maximum(np.minimum.reduce(parts), ease)


def _text(px, py, s, boxes, y0, y1, stroke):
    return np.minimum.reduce([_glyph(ch, px, py, b[0], b[1], y0, y1, stroke) for ch, b in zip(s, boxes)])


def markings():
    """The aircraft's markings as distance fields, one paint to a channel, for
    airframe.gdshader. Designs, their places in the sheet and their sizes come from
    scripts/markings.gd; 0.5 is the paint's edge and SPREAD texels either side are kept."""
    gd = os.path.join(OUT, "..", "..", "scripts", "markings.gd")
    designs = _gd_const(gd, "DESIGNS")
    shapes = _gd_const(gd, "SHAPES")
    SPREAD = 8.0
    sheet = np.zeros((512, 1024, 3), np.float32)
    for name, d in designs.items():
        x, y, w, h = d["rect"]
        k = d["scale"]
        px, py = np.meshgrid((np.arange(w) + 0.5 - w / 2) / k, (h / 2 - (np.arange(h) + 0.5)) / k)
        S = shapes[name]
        if name == "insignia":
            # the star's points touch the circle; its side points' top edges are at sin 18 deg
            star = []
            for i in range(10):
                a = math.radians(90 + 36 * i)
                r = 1.0 if i % 2 == 0 else math.sin(math.radians(18)) / math.sin(math.radians(126))
                star.append((r * math.cos(a), r * math.sin(a)))
            tip = math.cos(math.radians(18))
            top = math.sin(math.radians(18))
            bars = np.minimum(_sd_box(px, py, tip + S["bar"] / 2 - 0.25, top - S["depth"] / 2, S["bar"] / 2 + 0.25, S["depth"] / 2),
                              _sd_box(px, py, -tip - S["bar"] / 2 + 0.25, top - S["depth"] / 2, S["bar"] / 2 + 0.25, S["depth"] / 2))
            disc = np.hypot(px, py) - S["radius"]
            field_ = [np.minimum(disc, bars) - S["border"], np.minimum(_sd_polygon(px, py, star), np.maximum(bars, -disc)), np.full_like(px, 1.0)]
        elif name == "fin":
            t = S["triangle"]
            hw = t["width"] / 2
            tri = _sd_polygon(px, py, [(t["x"] - hw, t["base"]), (t["x"] + hw, t["base"]), (t["x"], t["base"] + hw * math.sqrt(3))])
            wv = S["w"]
            w_ = _glyph("W", px, py, wv["x"] - wv["width"] / 2, wv["x"] + wv["width"] / 2, wv["y"] - wv["height"] / 2, wv["y"] + wv["height"] / 2, wv["stroke"])
            yellow = []
            for part in ("serial", "letter"):
                q = S[part]
                n = len(q["text"])
                gap = 0.34 * q["height"] if n > 1 else 0.0
                cw = (q["width"] - gap * (n - 1)) / n
                boxes = [(q["x"] - q["width"] / 2 + i * (cw + gap), q["x"] - q["width"] / 2 + i * (cw + gap) + cw) for i in range(n)]
                yellow.append(_text(px, py, q["text"], boxes, q["y"] - q["height"] / 2, q["y"] + q["height"] / 2, q["stroke"]))
            field_ = [tri, w_, np.minimum(*yellow)]
        else:
            field_ = [_text(px, py, S["text"], S["boxes"], S["y"] - S["height"] / 2, S["y"] + S["height"] / 2, S["stroke"]), np.full_like(px, 1.0), np.full_like(px, 1.0)]
        for c in range(3):
            sheet[y:y + h, x:x + w, c] = np.clip(0.5 - field_[c] * k / (2 * SPREAD), 0.0, 1.0)
    save("markings", sheet, jpg=False)


def exterior():
    """The model's own sheet with its national insignia, codes, fin markings and wing triangle
    painted out, so that markings() can draw them sharp. Each is filled in from the paint or
    metal round it, a pixel's ring at a time, so a patch of fin fills red and a patch of wing
    fills with metal. The sheet's red, olive and nose art stay; the regions are where the
    sheet's own markings lie."""
    src = os.path.join(OUT, "..", "b17", "textures", "DefaultWhite_texture.png_baseColor.png")
    im = bpy.data.images.load(src)
    im.colorspace_settings.name = "Non-Color"
    w, h = im.size
    a = np.array(im.pixels[:], np.float32).reshape(h, w, 4)[::-1, :, :3].copy()
    bpy.data.images.remove(im)
    c = a * 255.0
    r, g, b = c[..., 0], c[..., 1], c[..., 2]
    blue = (np.abs(r - 25) < 40) & (np.abs(g - 46) < 40) & (np.abs(b - 74) < 45) & (b > r + 18)
    white = (c.min(2) > 200) & (b - r < 22)
    black = c.max(2) < 60
    yellow = (r > 150) & (g > 110) & (b < 100)
    regions = {
        # x0, y0, x1, y1 on the 1024 sheet, and what to take out there
        "fuselage star, right side": ((335, 680, 420, 728), blue | white),
        "fuselage star, left side": ((620, 800, 705, 845), blue | white),
        "codes, right side": ((212, 686, 332, 728), black),
        "codes, left side": ((732, 806, 825, 848), black),
        "star on the left wing": ((85, 325, 180, 380), blue | white),
        "star under the right wing": ((85, 515, 180, 570), blue | white),
        "triangle on the right wing": ((765, 525, 835, 585), black | white),
        "fin, one side": ((85, 742, 182, 885), black | white | yellow),
        "fin, other side": ((855, 866, 952, 1008), black | white | yellow),
    }
    hole = np.zeros((h, w), bool)
    for name, ((x0, y0, x1, y1), what) in regions.items():
        m = np.zeros((h, w), bool)
        m[y0:y1, x0:x1] = what[y0:y1, x0:x1]
        for _ in range(2):                      # and the soft edge round each
            m[1:, :] |= m[:-1, :]
            m[:-1, :] |= m[1:, :]
            m[:, 1:] |= m[:, :-1]
            m[:, :-1] |= m[:, 1:]
        box = np.zeros((h, w), bool)
        box[max(y0 - 3, 0):y1 + 3, max(x0 - 3, 0):x1 + 3] = True
        hole |= m & box
        print(f"    {name}: {int((m & box).sum())} px")
    known = ~hole
    out = a.copy()
    for _ in range(200):
        if known.all():
            break
        s = np.zeros_like(out)
        n = np.zeros((h, w), np.float32)
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                if dx == 0 and dy == 0:
                    continue
                k = np.roll(np.roll(known, dy, 0), dx, 1)
                s += np.roll(np.roll(out, dy, 0), dx, 1) * k[..., None]
                n += k
        ring = ~known & (n > 0)
        out[ring] = s[ring] / n[ring][:, None]
        known = known | ring
    # Filling a ring at a time leaves streaks along the diagonals. Relaxing the filled pixels
    # towards the mean of their four neighbours, with the rest held, smooths them out.
    for _ in range(300):
        mean = (np.roll(out, 1, 0) + np.roll(out, -1, 0) + np.roll(out, 1, 1) + np.roll(out, -1, 1)) * 0.25
        out[hole] = mean[hole]
    save("exterior", out, jpg=False)


ALL = {f.__name__: f for f in (skin, strut, panel, ply, fabric, mat, paint, crinkle, canvas, vinyl, rubber, metal, deck, gun, jacket, equip, stores, marks, glass, instruments, markings, exterior)}
atlas_file = os.path.join(OUT, "atlas.json")
if os.path.exists(atlas_file):
    ATLAS.update(json.load(open(atlas_file)))
for name, fn in ALL.items():
    if not ONLY or name in ONLY:
        print(name)
        fn()
with open(atlas_file, "w") as f:
    json.dump(ATLAS, f, indent=1, sort_keys=True)
print("TEXTURES", sum(os.path.getsize(os.path.join(OUT, n)) for n in os.listdir(OUT) if n.endswith((".png", ".jpg"))) // 1024, "KB")
