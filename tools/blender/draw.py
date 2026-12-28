# Small numpy drawing kit used by textures.py: tileable noise, shapes, normal maps and a
# single-stroke font. Arrays are [row, column], row 0 at the top of the image.
#
# The font is drawn here stroke by stroke, so no font file (or its licence) is involved.
# Constant-width strokes with round ends are also how engraved instrument panels of the
# period were lettered; with flat ends and gaps in the closed letters it reads as a stencil.
import math

import numpy as np


# --- noise ------------------------------------------------------------------------------

def field(w, h, beta, seed, sx=1.0, sy=1.0, lo=0.0, hi=1e9):
    """Tileable noise with mean 0 and deviation 1. Bigger beta is smoother. sx or sy > 1
    stretches features along x or y. lo/hi keep only that band of cycles per tile."""
    rng = np.random.default_rng(seed)
    f = np.fft.rfft2(rng.standard_normal((h, w)))
    kx = np.fft.rfftfreq(w) * w * sx
    ky = np.fft.fftfreq(h) * h * sy
    k = np.hypot(kx[None, :], ky[:, None])
    k[0, 0] = 1.0
    amp = k ** (-beta / 2.0) * ((k >= lo) & (k <= hi))
    amp[0, 0] = 0.0
    out = np.fft.irfft2(f * amp, s=(h, w))
    return ((out - out.mean()) / (out.std() + 1e-9)).astype(np.float32)


def blur(a, px):
    """Gaussian blur that wraps round the edges."""
    h, w = a.shape
    kx = np.fft.rfftfreq(w)
    ky = np.fft.fftfreq(h)
    g = np.exp(-2.0 * (math.pi * px) ** 2 * (kx[None, :] ** 2 + ky[:, None] ** 2))
    return np.fft.irfft2(np.fft.rfft2(a) * g, s=(h, w)).astype(np.float32)


def smooth(a, lo, hi):
    t = np.clip((a - lo) / (hi - lo), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def normal_map(height_mm, mm_per_px, wrap=True):
    """OpenGL-style (Y up) normal map from a height field in millimetres."""
    if wrap:
        dx = (np.roll(height_mm, -1, 1) - np.roll(height_mm, 1, 1)) / (2 * mm_per_px)
        dy = (np.roll(height_mm, -1, 0) - np.roll(height_mm, 1, 0)) / (2 * mm_per_px)
    else:
        dy, dx = np.gradient(height_mm, mm_per_px)
    n = np.dstack([-dx, dy, np.ones_like(dx)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return n * 0.5 + 0.5


# --- shapes: each returns or fills a coverage mask, 0..1 with soft edges ----------------

def _window(shape, x0, y0, x1, y1, pad=2):
    h, w = shape
    a, b = max(0, int(math.floor(x0 - pad))), min(w, int(math.ceil(x1 + pad)) + 1)
    c, d = max(0, int(math.floor(y0 - pad))), min(h, int(math.ceil(y1 + pad)) + 1)
    if a >= b or c >= d:
        return None
    yy, xx = np.mgrid[c:d, a:b]
    return (slice(c, d), slice(a, b)), xx + 0.5, yy + 0.5


def _put(mask, win, cov, erase=False):
    if erase:
        mask[win] = np.minimum(mask[win], 1.0 - cov)
    else:
        mask[win] = np.maximum(mask[win], cov)


def line(mask, a, b, width, flat=False, erase=False):
    """A stroke from a to b (pixels), round ended unless flat."""
    r = width / 2.0
    w = _window(mask.shape, min(a[0], b[0]) - r, min(a[1], b[1]) - r, max(a[0], b[0]) + r, max(a[1], b[1]) + r)
    if w is None:
        return
    win, xx, yy = w
    dx, dy = b[0] - a[0], b[1] - a[1]
    n = math.hypot(dx, dy)
    if n < 1e-6:
        d = np.hypot(xx - a[0], yy - a[1])
        _put(mask, win, np.clip(r - d + 0.5, 0, 1), erase)
        return
    ux, uy = dx / n, dy / n
    t = (xx - a[0]) * ux + (yy - a[1]) * uy
    s = np.abs(-(xx - a[0]) * uy + (yy - a[1]) * ux)
    if flat:
        cov = np.clip(r - s + 0.5, 0, 1) * np.clip(np.minimum(t, n - t) + 0.5, 0, 1)
    else:
        e = np.maximum(np.maximum(-t, t - n), 0.0)
        cov = np.clip(r - np.hypot(s, e) + 0.5, 0, 1)
    _put(mask, win, cov, erase)


def path(mask, pts, width, flat=False, erase=False):
    for a, b in zip(pts, pts[1:]):
        line(mask, a, b, width, flat, erase)


def disc(mask, cx, cy, r, erase=False):
    w = _window(mask.shape, cx - r, cy - r, cx + r, cy + r)
    if w:
        win, xx, yy = w
        _put(mask, win, np.clip(r - np.hypot(xx - cx, yy - cy) + 0.5, 0, 1), erase)


def ring(mask, cx, cy, r, width):
    ro = r + width / 2.0
    w = _window(mask.shape, cx - ro, cy - ro, cx + ro, cy + ro)
    if w:
        win, xx, yy = w
        d = np.abs(np.hypot(xx - cx, yy - cy) - r)
        _put(mask, win, np.clip(width / 2.0 - d + 0.5, 0, 1))


def rect(mask, x0, y0, x1, y1, r=0.0, erase=False):
    """Filled rectangle with corner radius r."""
    w = _window(mask.shape, x0, y0, x1, y1)
    if w:
        win, xx, yy = w
        qx = np.abs(xx - (x0 + x1) / 2) - (x1 - x0) / 2 + r
        qy = np.abs(yy - (y0 + y1) / 2) - (y1 - y0) / 2 + r
        d = np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - r
        _put(mask, win, np.clip(0.5 - d, 0, 1), erase)


def frame(mask, x0, y0, x1, y1, width, r=0.0):
    m = np.zeros_like(mask)
    rect(m, x0, y0, x1, y1, r)
    rect(m, x0 + width, y0 + width, x1 - width, y1 - width, max(0.0, r - width), erase=True)
    np.maximum(mask, m, out=mask)


# --- the font ------------------------------------------------------------------------------
# Glyphs sit in a box 1 unit high, y up. Each is (width, [polylines]).

def _arc(cx, cy, rx, ry, a0, a1):
    n = max(4, int(abs(a1 - a0) / 15))
    return [(cx + rx * math.cos(math.radians(a0 + (a1 - a0) * i / n)),
             cy + ry * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]


_O = _arc(.31, .69, .31, .31, 0, 180) + _arc(.31, .31, .31, .31, 180, 360) + [(.62, .69)]
_P = [(0, 0), (0, 1), (.34, 1)] + _arc(.34, .74, .26, .26, 90, -90) + [(0, .48)]
GLYPHS = {
    "A": (.64, [[(0, 0), (.32, 1), (.64, 0)], [(.12, .34), (.52, .34)]]),
    "B": (.62, [[(0, 0), (0, 1), (.34, 1)] + _arc(.34, .76, .24, .24, 90, -90) + [(0, .52)],
                [(.34, .52)] + _arc(.36, .26, .26, .26, 90, -90) + [(0, 0)]]),
    "C": (.6, [_arc(.31, .69, .31, .31, 30, 180) + _arc(.31, .31, .31, .31, 180, 330)]),
    "D": (.62, [[(0, 0), (0, 1), (.26, 1)] + _arc(.26, .64, .36, .36, 90, 0) + _arc(.26, .36, .36, .36, 0, -90) + [(0, 0)]]),
    "E": (.54, [[(.54, 1), (0, 1), (0, 0), (.54, 0)], [(0, .52), (.44, .52)]]),
    "F": (.52, [[(.52, 1), (0, 1), (0, 0)], [(0, .52), (.42, .52)]]),
    "G": (.62, [_arc(.31, .69, .31, .31, 35, 180) + _arc(.31, .31, .31, .31, 180, 360) + [(.62, .46), (.36, .46)]]),
    "H": (.6, [[(0, 0), (0, 1)], [(.6, 0), (.6, 1)], [(0, .52), (.6, .52)]]),
    "I": (.0, [[(0, 0), (0, 1)]]),
    "J": (.44, [[(.44, 1), (.44, .24)] + _arc(.22, .24, .22, .24, 0, -150)]),
    "K": (.6, [[(0, 0), (0, 1)], [(.58, 1), (0, .38)], [(.2, .59), (.6, 0)]]),
    "L": (.5, [[(0, 1), (0, 0), (.5, 0)]]),
    "M": (.72, [[(0, 0), (0, 1), (.36, .3), (.72, 1), (.72, 0)]]),
    "N": (.6, [[(0, 0), (0, 1), (.6, 0), (.6, 1)]]),
    "O": (.62, [_O]),
    "P": (.6, [_P]),
    "Q": (.62, [_O, [(.38, .22), (.64, -.05)]]),
    "R": (.6, [_P, [(.3, .48), (.6, 0)]]),
    "S": (.6, [_arc(.3, .75, .28, .25, 30, 270) + _arc(.3, .25, .3, .25, 90, -150)]),
    "T": (.6, [[(0, 1), (.6, 1)], [(.3, 1), (.3, 0)]]),
    "U": (.6, [[(0, 1), (0, .3)] + _arc(.3, .3, .3, .3, 180, 360) + [(.6, 1)]]),
    "V": (.62, [[(0, 1), (.31, 0), (.62, 1)]]),
    "W": (.84, [[(0, 1), (.21, 0), (.42, .8), (.63, 0), (.84, 1)]]),
    "X": (.6, [[(0, 0), (.6, 1)], [(0, 1), (.6, 0)]]),
    "Y": (.6, [[(0, 1), (.3, .5), (.6, 1)], [(.3, .5), (.3, 0)]]),
    "Z": (.58, [[(0, 1), (.58, 1), (0, 0), (.58, 0)]]),
    "0": (.56, [_arc(.28, .72, .28, .28, 0, 180) + _arc(.28, .28, .28, .28, 180, 360) + [(.56, .72)]]),
    "1": (.2, [[(0, .8), (.2, 1), (.2, 0)]]),
    "2": (.56, [_arc(.28, .72, .28, .28, 165, -35) + [(0, 0), (.56, 0)]]),
    "3": (.58, [_arc(.28, .75, .26, .25, 150, -90) + _arc(.28, .26, .3, .26, 90, -150)]),
    "4": (.6, [[(.44, 0), (.44, 1), (0, .3), (.6, .3)]]),
    "5": (.58, [[(.52, 1), (.08, 1), (.04, .55)] + _arc(.28, .32, .3, .32, 128, -150)]),
    "6": (.58, [[(.44, 1), (.03, .4)] + _arc(.29, .3, .29, .3, 160, 520)]),
    "7": (.56, [[(0, 1), (.56, 1), (.18, 0)]]),
    "8": (.56, [_arc(.28, .76, .24, .24, -90, 270), _arc(.28, .26, .28, .26, 90, 450)]),
    "9": (.58, [[(.14, 0), (.55, .6)] + _arc(.29, .7, .29, .3, -20, 340)]),
    ".": (.06, [_arc(.03, .05, .03, .03, 0, 360)]),
    ",": (.06, [[(.06, .04), (0, -.14)]]),
    "-": (.36, [[(0, .48), (.36, .48)]]),
    "/": (.44, [[(0, -.06), (.44, 1.06)]]),
    ":": (.06, [_arc(.03, .05, .03, .03, 0, 360), _arc(.03, .62, .03, .03, 0, 360)]),
    "'": (.1, [[(.05, 1), (.05, .8)]]),
    '"': (.18, [[(0, 1), (0, .8)], [(.18, 1), (.18, .8)]]),
    "(": (.2, [_arc(.36, .5, .36, .62, 122, 238)]),
    ")": (.2, [_arc(-.16, .5, .36, .62, 58, -58)]),
    "+": (.5, [[(0, .48), (.5, .48)], [(.25, .23), (.25, .73)]]),
    "#": (.6, [[(.12, 0), (.24, 1)], [(.38, 0), (.5, 1)], [(0, .34), (.58, .34)], [(.04, .68), (.6, .68)]]),
    "&": (.66, [[(.66, 0), (.12, .72)] + _arc(.3, .8, .2, .2, 200, -30) + [(.06, .36)] + _arc(.26, .24, .26, .24, 150, 340) + [(.62, .42)]]),
    "\u00b0": (.24, [_arc(.12, .88, .12, .12, 0, 360)]),
}
# Stencil bridges: where each closed letter is broken, so its middle would stay in the plate.
_MID = [(.3, -.15), (.3, 1.15)]
STENCIL_CUT = {c: _MID for c in "BDOPQ0689"}
STENCIL_CUT.update({"6": [(.29, -.15), (.29, .3)], "9": [(.29, .7), (.29, 1.15)], "A": [(.02, .6), (.3, .6)], "R": [(.3, .34), (.3, 1.15)], "4": [(.02, .56), (.34, .56)]})


def text_width(s, h, gap=0.26):
    return sum((0.42 if c == " " else GLYPHS[c][0] + gap) for c in s) * h - (gap * h if s else 0)


def text(mask, s, x, y, h, weight=0.13, gap=0.26, align="l", angle=0.0, stencil=False):
    """Draws s with its baseline starting at (x, y), cap height h (pixels). weight is the
    stroke width as a share of h. angle turns the line of text counter-clockwise."""
    if align != "l":
        x, y = (x - text_width(s, h, gap) * (0.5 if align == "c" else 1.0) * math.cos(math.radians(angle)),
                y + text_width(s, h, gap) * (0.5 if align == "c" else 1.0) * math.sin(math.radians(angle)))
    ca, sa = math.cos(math.radians(angle)), math.sin(math.radians(angle))
    target = np.zeros_like(mask) if stencil else mask
    pen = 0.0

    def at(gx, gy):
        u, v = pen + gx * h, gy * h
        return (x + u * ca - v * sa, y - u * sa - v * ca)

    for c in s:
        if c == " ":
            pen += 0.42 * h
            continue
        w, strokes = GLYPHS[c]
        for st in strokes:
            path(target, [at(*p) for p in st], weight * h)
        if stencil and c in STENCIL_CUT:
            a, b = STENCIL_CUT[c]
            line(target, at(*a), at(*b), 0.1 * h, flat=True, erase=True)
        pen += (w + gap) * h
    if stencil:
        np.maximum(mask, target, out=mask)
    return pen
