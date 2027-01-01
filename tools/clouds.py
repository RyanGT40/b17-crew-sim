"""Build models/cumulus.png from the project root (Python, NumPy, Pillow).

Fifty horizontal slices, packed ten across. Each byte is signed clearance in
8 m steps with 128 on the surface and higher values inside. Empty air is a
useful part of the texture: it tells the ray how far it can skip ahead.
"""
from pathlib import Path

import numpy as np
from PIL import Image

N, H, CELL = 400, 50, 64
SIZE = N * CELL
rng = np.random.default_rng(398)
u = rng.uniform
field = np.full((H, N, N), -1024, dtype=np.float32)
y = (np.arange(H)[:, None, None] + .5) * CELL


def axis(c, r):
    a = np.arange(np.floor((c - r) / CELL), np.ceil((c + r) / CELL), dtype=int)
    return a % N, (a + .5) * CELL - c


def bank(x, z, base, r, height):
    # Build up from a broad, fairly level base with rising towers surrounded
    # by smaller turrets. Wrap the *indices*, not the shape at tile edges.
    ix, east = axis(x, r * 2 + 1100)
    iz, south = axis(z, r * 1.7 + 1100)
    shape = np.full((H, len(iz), len(ix)), -1024, dtype=np.float32)
    dx, dz = east[None, None, :], south[None, :, None]

    def lobe(cx, cz, cy, a, b, h, reach):
        # Distance to a nest of ellipsoids. The short axis bounds the step.
        span = a + reach
        i, j = np.searchsorted(east, [cx - span, cx + span])
        k, l = np.searchsorted(south, [cz - b - reach, cz + b + reach])
        t, v = np.searchsorted(y[:, 0, 0], [cy - h - reach, cy + h + reach])
        d = ((dx[:, :, i:j] - cx) / a) ** 2 + ((dz[:, k:l] - cz) / b) ** 2
        d = (1 - np.sqrt(d + ((y[t:v] - cy) / h) ** 2)) * min(a, b, h)
        region = shape[t:v, k:l, i:j]
        np.maximum(region, d, out=region)

    lobe(0, 0, base + height * .18, r, .7 * r, height * .32, 1100)
    for n in range(12):
        x0, z0 = (u(-.96, .96) * r, u(-.54, .54) * r) if n else (0, 0)
        w = r * u(.21, .49) if n else r * .54
        h = height * u(.27, .94) if n else height
        top = base + h * .53
        lobe(x0, z0, top, w, .9 * w, .53 * h, 800)
        for _ in range(8):
            a = u(0, 2 * np.pi)
            b = u(-.22, 1.45)
            s = u(.22, .53) * min(h, w)
            lobe(x0 + w * .81 * np.cos(a) * np.cos(b), z0 + w * .78 * np.sin(a) * np.cos(b),
                 top + h * .47 * np.sin(b), s, .94 * s, s * u(.85, 1.35), 240)
    shape = np.minimum(shape, y - base)
    region = np.ix_(np.arange(H), iz, ix)
    field[region] = np.maximum(field[region], shape)


def turbulence(step):
    # Periodic value noise; the horizontal spacing divides the tile.
    a = u(-1, 1, (H // step + 2, N // step, N // step)).astype(np.float32)
    for axis, size in enumerate([H, N, N]):
        t = np.arange(size) / step
        i = t.astype(int)
        f = (t - i).astype(np.float32)
        f = (f * f * (3 - 2 * f)).reshape([size if d == axis else 1 for d in range(3)])
        a = np.take(a, i, axis) * (1 - f) + np.take(a, (i + 1) % a.shape[axis], axis) * f
    return a


# The departure gap and the bank north of it make a repeatable flight check.
bank(0, -4000, 1020, 1060, 1060)
bank(-2600, -6500, 980, 1490, 1760)
bank(3200, -2800, 1150, 1250, 1010)
for n in range(78):
    x, z = u(-SIZE / 2, SIZE / 2, 2)
    if abs(x) < 3300 and -6100 < z < 2400:
        continue
    r = u(480, 1480)
    if n % 5:
        bank(x, z, u(810, 1220), r, min(1600, r * u(.42, 1.35)))
    else:
        bank(x, z, u(1950, 2280), r, u(330, 630))

for step, power in [(8, 107), (4, 75), (2, 48), (1, 29)]:
    field += turbulence(step) * power * np.clip((field + 430) / 300, 0, 1)
field = np.minimum(field, 3100 - y)
packed = np.clip(np.rint(128 + field / 8), 0, 255).astype(np.uint8)
print('Overhead cover %.1f%%' % (100 * (packed.max(axis=0) > 128).mean()))
sheet = packed.reshape(5, 10, N, N).transpose(0, 2, 1, 3).reshape(5 * N, 10 * N)
Image.fromarray(sheet).save(Path('models/cumulus.png'))
