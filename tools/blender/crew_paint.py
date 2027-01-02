# Colours and surface detail for the crew's sheet. Every texel knows which piece it's on, where that is on the
# man, which way it faces and how shaded it is; the paints below turn that into colour, roughness, metal and
# a height in metres. Colours are sRGB, 0 to 255, judged from the museum and 398th photographs.
import numpy as np


def ease(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def _hash(i, j, k, seed):
    n = (i * 374761393 + j * 668265263 + k * 2147483647 + seed * 974634777) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


def noise(p, size, seed=0):
    """Smooth value noise, -1 to 1, with features about `size` metres across."""
    q = np.asarray(p, float) / size + 100.0
    i = np.floor(q).astype(np.int64)
    f = q - i
    f = f * f * (3 - 2 * f)
    out = 0
    for a in (0, 1):
        for b in (0, 1):
            for c in (0, 1):
                w = (f[:, 0] if a else 1 - f[:, 0]) * (f[:, 1] if b else 1 - f[:, 1]) * (f[:, 2] if c else 1 - f[:, 2])
                out = out + w * _hash(i[:, 0] + a, i[:, 1] + b, i[:, 2] + c, seed)
    return out * 2 - 1


def fbm(p, size, seed=0, octaves=4):
    out, amp = 0, 1.0
    for o in range(octaves):
        out = out + amp * noise(p, size / 2 ** o, seed + o * 17)
        amp *= 0.5
    return out / 1.9


def line(d, width):
    """1 on a line, easing to 0 at its edges. d: metres from it."""
    return 1 - ease(width * 0.4, width, np.abs(d))


class Texels:
    """What a paint is given for the texels of one piece."""

    def __init__(self, p, n, along, ao, ridge, man):
        self.p, self.n, self.s, self.t, self.ao, self.ridge, self.man = p, n, along[:, 0], along[:, 1], ao, ridge, man
        k = len(p)
        self.rgb = np.zeros((k, 3))
        self.rough, self.metal, self.h = np.full(k, 0.8), np.zeros(k), np.zeros(k)

    def base(self, rgb, vary=0.06, size=0.08, seed=0):
        self.rgb[:] = rgb
        self.rgb *= (1 + vary * fbm(self.p, size, seed))[:, None]

    def mix(self, rgb, amount):
        a = np.clip(amount, 0, 1)[:, None]
        self.rgb = self.rgb * (1 - a) + np.asarray(rgb, float) * a

    def dim(self, amount):
        self.rgb *= (1 - np.clip(amount, 0, 1))[:, None]

    def seam(self, d, run, stitch=0.0035, puckers=0.0006, twin=0.004):
        """A sewn seam: a groove, a row of stitches beside it, and the cloth puckering along it.
        d: metres from the seam. run: metres along it."""
        near = np.abs(d) < 0.03
        self.h -= 0.0006 * line(d, 0.0022)
        self.h += puckers * np.exp(-(d / 0.012) ** 2) * np.sin(run * 2 * np.pi / 0.014 + 3 * np.sin(run * 60)) * near
        self.dim(0.35 * line(d, 0.0020))
        row = line(np.abs(d) - twin, 0.0011) * (np.mod(run, stitch) < stitch * 0.62)
        self.rgb = self.rgb * (1 + 0.16 * row[:, None])
        self.h += 0.0002 * row


def jacket_seams(x):
    """Where either jacket is sewn together: round each armhole, under the sleeves and down the sides."""
    man, p = x.man, x.p
    for s, side in ((-1, "L"), (1, "R")):
        a, b = man.bone("arm_" + side)[2], man.bone("arm_" + side)[3]
        way = (b - a) / np.linalg.norm(b - a)
        lean = way * [1, 0.35, 1]
        lean /= np.linalg.norm(lean)
        here = (p[:, 0] * s > 0.10) & (p[:, 1] > 1.20)
        d = np.where(here, (p - a) @ lean + 0.006, 1.0)
        x.seam(d, p[:, 1] + p[:, 2])                              # the armhole
        arm = (p[:, 0] * s > 0.27)
        x.seam(np.where(arm & (x.n[:, 1] < 0), p[:, 2] - a[2] + 0.35 * (np.abs(p[:, 0]) - 0.27) - 0.004, 1.0), p[:, 0])
    body = (np.abs(p[:, 0]) < 0.30) & (p[:, 1] < 1.30) & (np.abs(x.n[:, 0]) > 0.5)
    x.seam(np.where(body, p[:, 2] + 0.022, 1.0), p[:, 1])


def cloth(x, name):
    """Olive drab: the jacket's tighter weave a little greener than the trousers'."""
    trousers = name == "trousers"
    x.base((92, 86, 58) if trousers else (88, 86, 56), 0.07, 0.10, 3)
    x.rgb *= (1 + 0.035 * noise(x.p, 0.004, 5))[:, None]
    x.rough[:] = 0.86
    x.h += 0.00035 * fbm(x.p * [1, 1.6, 1], 0.016, 8, 3)              # crumpled at every size
    x.rgb *= (1 + 0.20 * np.clip(x.ridge, -1, 1))[:, None]            # faded on the folds
    x.mix((112, 104, 76), 0.35 * np.clip(x.ridge, 0, 1))
    p = x.p
    if name == "jacket":
        jacket_seams(x)
        x.seam(np.where((p[:, 2] > 0) & (np.abs(p[:, 0]) < 0.20), p[:, 1] - 1.385, 1.0), p[:, 0])
    elif trousers:
        x.seam(np.where(np.abs(x.n[:, 0]) > 0.45, p[:, 2] + 0.014, 1.0), p[:, 1])
        x.seam(np.where(p[:, 1] > 0.80, p[:, 0], 1.0), p[:, 1] + p[:, 2])
        knee = np.exp(-((p[:, 1] - 0.50) / 0.10) ** 2) * (x.n[:, 2] < -0.2)
        x.mix((74, 66, 46), 0.35 * knee * (0.6 + 0.4 * fbm(p, 0.05, 31)))
    dirt = ease(0.15, 0.9, fbm(p, 0.13, 21)) * 0.20
    if name == "jacket":
        dirt = dirt + 0.30 * ease(0.36, 0.47, np.abs(p[:, 0])) * (0.6 + 0.4 * fbm(p, 0.03, 23))       # the cuffs
    x.mix((58, 50, 35), dirt)


def leather(x, rgb, worn, rough=0.55, grain=0.0016, amount=0.5, seed=40):
    x.base(rgb, 0.12, 0.05, seed)
    g = noise(x.p, grain, seed + 1) + 0.6 * noise(x.p, grain * 2.3, seed + 2)
    x.h += 0.00012 * g
    x.h += 0.0004 * fbm(x.p, 0.018, seed + 3, 3)
    rub = ease(0.0, 0.9, fbm(x.p, 0.022, seed + 4)) * (0.35 + 0.65 * np.clip(x.ridge + 0.3, 0, 1)) * ease(0.5, 0.95, x.ao)
    x.mix(worn, amount * rub)
    x.rough[:] = rough + 0.10 * fbm(x.p, 0.02, seed + 5) + 0.12 * rub


def hide(x, name):
    """The A-2's seal brown horsehide: cracked into fine creases where it bends, and rubbed paler on its folds and
    edges."""
    leather(x, (56, 35, 24), (112, 76, 49), 0.45, 0.0017, 0.50, 300)
    p = x.p
    bends = 0.35 + 0.65 * ease(0.30, 0.40, np.abs(p[:, 0])) if name == "jacket" else 0.3        # most on the sleeves
    crack = np.clip(1 - np.abs(fbm(p * [1, 1.5, 1], 0.024, 311, 3)) / 0.055, 0, 1) * bends
    x.h -= 0.0005 * crack
    x.dim(0.30 * crack)
    x.mix((138, 98, 64), 0.30 * np.clip(x.ridge - 0.25, 0, 1))
    if name == "jacket":
        jacket_seams(x)
        x.seam(np.where((p[:, 2] < -0.05) & (p[:, 0] > 0) & (p[:, 0] < 0.06), p[:, 0] - 0.012, 1.0), p[:, 1], 0.0032, 0.0002, 0.0)   # beside the zip
        x.seam(np.where(np.abs(p[:, 0]) < 0.24, p[:, 1] - 0.994, 1.0), p[:, 0] + p[:, 2], 0.0032, 0.0008, 0.003)
    else:                                                             # a row of stitches round each edge
        edge = 0.022 - np.abs(x.t) if name == "placket" else x.t
        x.seam(edge - 0.0045, x.s, 0.0032, 0.0002, 0.0)
        x.mix((120, 84, 54), 0.45 * ease(0.0030, 0.0004, edge))


def wool(x, name):
    """Olive drab trousers, browner and paler than the flying ones."""
    cloth(x, "trousers")
    x.rgb *= [1.13, 1.05, 1.08]


def helmet(x, name):
    leather(x, (60, 42, 31), (108, 80, 58), 0.52, 0.0014, 0.45)
    if name == "helmet":
        p = x.p
        top = p[:, 1] > 1.60
        for s in (-1, 1):                         # the double seam down each side of the crown
            d = np.where(top, p[:, 0] - s * (0.036 + 0.05 * (1.735 - p[:, 1])), 1.0)
            x.seam(d, p[:, 2] + 0.5 * p[:, 1], 0.003, 0.0003)
        x.seam(np.where(np.abs(x.n[:, 0]) > 0.3, p[:, 1] - 1.682, 1.0), p[:, 2], 0.003, 0.0003)
        x.seam(np.where(p[:, 2] > -0.02, p[:, 0], 1.0), p[:, 1], 0.003, 0.0003)


def glove(x, name):
    """Horsehide, stitched round each finger, with three raised lines down the back of the hand."""
    leather(x, (70, 52, 34), (122, 96, 66), 0.66, 0.0013, 0.6, 60)
    _, _, a, b = x.man.bone("hand_L")
    way = (b - a) / np.linalg.norm(b - a)
    k1, k4 = x.man.bone("index1_L")[2], x.man.bone("little1_L")[2]
    across = (k4 - k1) - way * ((k4 - k1) @ way)
    across /= np.linalg.norm(across)
    up = np.cross(way, across)
    up *= np.sign(up[1])
    run, side, back = (x.p - a) @ way, (x.p - (k1 + k4) / 2) @ across, x.n @ up
    hand = (run > 0.02) & (run < 0.100) & (back > 0.35)
    for s in (-0.021, 0.0, 0.021):
        d = np.where(hand, side - s * (0.72 + 2.8 * run), 1.0)
        x.h += 0.0011 * np.exp(-(d / 0.0016) ** 2)
        x.dim(0.35 * line(np.abs(d) - 0.0030, 0.0012))
        x.mix((140, 116, 84), 0.5 * line(d, 0.0016))
    x.seam(np.where(run > 0.03, back * 0.012, 1.0), run, 0.0035, 0.0003, 0.0018)
    x.h += 0.0010 * fbm(x.p, 0.011, 66, 3) * ease(0.12, 0.02, np.abs(run - 0.03))
    x.dim(0.18 * ease(0.2, 0.9, -back))


def boot(x, name):
    leather(x, (74, 53, 36), (126, 98, 70), 0.66, 0.0022, 0.55, 80)
    p = x.p
    x.seam(np.where(p[:, 2] > -0.03, np.abs(p[:, 0]) - 0.198, 1.0), p[:, 1], 0.004, 0.0004)
    x.mix((40, 36, 32), 0.75 * ease(0.055, 0.030, p[:, 1]))           # a rubber foxing round the foot
    x.mix((92, 82, 64), 0.25 * ease(0.14, 0.03, p[:, 1]) * (0.5 + 0.5 * fbm(p, 0.03, 91)))


def boot_strap(x, name):
    leather(x, (56, 34, 22), (104, 72, 46), 0.55, 0.0014, 0.4, 84)


def sole(x, name):
    x.base((38, 36, 34), 0.10, 0.03, 70)
    x.h -= 0.0008 * line(x.p[:, 1] + 0.006, 0.003)
    x.mix((88, 80, 64), 0.35 * (0.5 + 0.5 * fbm(x.p, 0.04, 71)))
    x.rough[:] = 0.9


def fur(x, rgb, tip, length, seed):
    x.base(rgb, 0.16, 0.02, seed)
    q = x.p * [1.0, 0.55, 1.0]
    lock = fbm(q, 0.009, seed + 1, 3) + 0.5 * noise(x.p, 0.0016, seed + 2)
    x.h += length * lock
    x.mix(tip, 0.55 * np.clip(lock, 0, 1))
    x.dim(0.45 * np.clip(-lock, 0, 1))
    x.rough[:] = 0.96


def mouton(x, name):
    fur(x, (58, 38, 25), (98, 68, 46), 0.0011, 100)


def knit(x, name, rgb=(74, 70, 44), grime=(56, 48, 33)):
    x.base(rgb, 0.06, 0.05, 120)
    rib = np.cos(x.s * 2 * np.pi / 0.0052)
    x.h += 0.0006 * rib
    x.dim(0.28 * np.clip(-rib, 0, 1))
    x.mix(grime, 0.35 * (0.5 + 0.5 * fbm(x.p, 0.05, 121)))
    x.rough[:] = 0.95


def brown_knit(x, name):
    knit(x, name, (66, 46, 34), (46, 36, 28))


def scarf(x, name):
    x.base((158, 146, 116), 0.06, 0.04, 130)
    x.h += 0.0003 * np.sin(x.p[:, 1] * 2 * np.pi / 0.003) + 0.0003 * noise(x.p, 0.003, 131)
    x.rough[:] = 0.95


def webbing(x, name, rgb=(190, 182, 152)):
    x.base(rgb, 0.05, 0.06, 140)
    s, t = x.s, x.t
    x.h += 0.00010 * np.sin(s * 2 * np.pi / 0.0034) * np.sign(np.sin(t * 2 * np.pi / 0.0105))
    x.dim(0.10 * (0.5 - 0.5 * np.sin(s * 2 * np.pi / 0.0034)))
    edge = np.abs(t) / max(np.abs(t).max(), 1e-6)
    x.dim(0.22 * ease(0.86, 1.0, edge))
    grime = np.clip(0.30 * fbm(x.p, 0.07, 141) + 0.16, 0, 1)
    x.mix((112, 98, 70), grime)
    x.rough[:] = 0.88


def vest_web(x, name):
    webbing(x, name, (170, 152, 106))


def vest(x, name):
    """Rubberised cotton, faded and creased from being folded."""
    x.base((196, 152, 52), 0.06, 0.07, 150)
    fold = fbm(x.p * [1, 1.4, 1], 0.030, 151, 4)
    x.h += 0.0012 * fold
    x.mix((214, 180, 96), 0.35 * np.clip(fold, 0, 1))
    x.mix((132, 94, 38), 0.45 * np.clip(-fold, 0, 1) ** 1.5)
    x.mix((96, 72, 38), 0.30 * ease(0.2, 0.9, fbm(x.p, 0.10, 152)))
    if name == "lobe":                                                # the welded edge round each lobe
        d = np.abs(np.abs(x.p[:, 0]) - 0.078) - 0.055
        x.h -= 0.0005 * line(d, 0.002)
    x.rough[:] = 0.66


def canvas(x, name):
    x.base((138, 120, 82), 0.07, 0.06, 160)
    x.rgb *= (1 + 0.05 * noise(x.p, 0.0025, 161))[:, None]
    x.h += 0.00025 * noise(x.p, 0.003, 162)
    p = x.p
    for y in (1.13, 1.20, 1.27, 1.34, 1.41):                          # quilting
        x.seam(p[:, 1] - y, p[:, 0], 0.004, 0.0008, 0.0)
    x.mix((84, 70, 46), 0.35 * ease(0.1, 0.9, fbm(p, 0.08, 163)))
    x.rough[:] = 0.92


def metal(x, rgb, grime, seed, rough=0.42):
    x.base(rgb, 0.05, 0.02, seed)
    x.metal[:] = 1.0
    x.rough[:] = rough + 0.12 * fbm(x.p, 0.01, seed + 1)
    dirt = np.clip(1.15 - x.ao, 0, 1) * 0.7 + 0.15 * ease(0.2, 0.9, fbm(x.p, 0.012, seed + 2))
    x.mix(grime, dirt)
    x.metal *= 1 - 0.7 * np.clip(dirt, 0, 1)


def steel(x, name):
    metal(x, (158, 158, 154), (70, 64, 54), 170)


def brass(x, name):
    metal(x, (176, 142, 84), (72, 56, 34), 180)


def button(x, name):
    x.base((48, 42, 30), 0.05, 0.01, 185)
    x.rough[:] = 0.45


def rubber(x, name):
    x.base((34, 34, 34), 0.08, 0.02, 190)
    x.mix((74, 70, 64), 0.25 * ease(0.1, 0.9, fbm(x.p, 0.02, 191)))
    x.rough[:] = 0.68


def goggle_rubber(x, name):
    x.base((66, 68, 66), 0.06, 0.02, 200)
    x.mix((104, 104, 98), 0.25 * np.clip(x.ridge, 0, 1))
    x.rough[:] = 0.72


def lens(x, name):
    x.base((66, 72, 64), 0.03, 0.05, 205)
    dust = ease(0.1, 0.9, fbm(x.p, 0.03, 206))
    x.mix((96, 98, 88), 0.18 * dust)
    x.rough[:] = 0.07 + 0.10 * dust


def elastic(x, name):
    x.base((120, 112, 86), 0.05, 0.03, 210)
    x.h += 0.0003 * np.sin(x.t * 2 * np.pi / 0.0032)
    x.dim(0.12 * (0.5 - 0.5 * np.sin(x.t * 2 * np.pi / 0.0032)))
    x.mix((70, 62, 46), 0.35 * ease(0.0, 0.9, fbm(x.p, 0.03, 211)))
    x.rough[:] = 0.9


def mask(x, name):
    """Grey-green moulded rubber."""
    x.base((72, 84, 76), 0.06, 0.03, 220)
    x.mix((104, 112, 100), 0.20 * ease(0.1, 0.9, fbm(x.p, 0.02, 221)))
    x.h += 0.0001 * noise(x.p, 0.004, 222)
    x.rough[:] = 0.62


def hose(x, name):
    x.base((66, 76, 69), 0.05, 0.03, 230)
    ring = np.cos(x.s * 2 * np.pi / 0.0085)                          # corrugated
    x.h += 0.0016 * ring
    x.dim(0.45 * np.clip(-ring, 0, 1))
    x.rough[:] = 0.66


def zip_(x, name, tape=(82, 78, 52)):
    """Cotton tape with brass teeth down the middle."""
    x.base(tape, 0.05, 0.03, 240)
    x.h += 0.00015 * np.sin(x.s * 2 * np.pi / 0.003)
    teeth = np.abs(x.t) < 0.0030
    step = np.mod(x.s + np.where(x.t > 0, 0.0014, 0.0), 0.0028) < 0.0017
    x.rgb[teeth] = np.where(step[teeth, None], (170, 140, 86), (52, 42, 28))
    x.metal[teeth] = np.where(step[teeth], 0.9, 0.2)
    x.rough[teeth] = 0.42
    x.h += 0.0009 * line(x.t, 0.004)
    for s in (-1, 1):
        x.seam(x.t - s * 0.0105, x.s, 0.003, 0.0, 0.0)
    x.rough[~teeth] = 0.9


def talon(x, name):
    zip_(x, name, (54, 40, 30))


def eye(x, name):
    """The iris faces straight ahead at rest."""
    c = (x.p.min(axis=0) + x.p.max(axis=0)) / 2
    d = x.p - c
    r = np.linalg.norm(d[:, :2], axis=1) + np.where(d[:, 2] > 0, 1.0, 0.0)
    x.base((206, 198, 188), 0.02, 0.004, 250)
    x.mix((188, 150, 138), 0.5 * ease(0.007, 0.012, r))
    ring = np.arctan2(d[:, 1], d[:, 0])
    iris = 1 - ease(0.0056, 0.0061, r)
    streak = 0.5 + 0.5 * np.sin(ring * 37 + 3 * np.sin(ring * 11))
    x.mix((92, 78, 56), iris)
    x.mix((58, 46, 30), iris * 0.6 * streak)
    x.mix((28, 24, 20), iris * ease(0.0046, 0.0058, r) * 0.8)
    x.mix((6, 6, 7), 1 - ease(0.0021, 0.0026, r))
    x.rough[:] = 0.08


PAINTS = {"cloth": cloth, "hide": hide, "wool": wool, "brown_knit": brown_knit, "talon": talon, "glove": glove, "boot": boot, "sole": sole, "zip": zip_, "boot_strap": boot_strap, "strap_leather": boot_strap,
          "steel": steel, "knit": knit, "mouton": mouton, "scarf": scarf, "brass": brass, "button": button, "vest": vest, "vest_web": vest_web,
          "webbing": webbing, "canvas": canvas, "helmet": helmet, "rubber": rubber, "goggle_rubber": goggle_rubber, "lens": lens, "elastic": elastic,
          "mask": mask, "hose": hose, "eye": eye}


def sample(image, uv):
    """Bilinear lookup in an image held bottom row first."""
    h, w = image.shape[:2]
    x, y = np.clip(uv[:, 0], 0, 1) * (w - 1), np.clip(uv[:, 1], 0, 1) * (h - 1)
    i, j = np.minimum(x.astype(int), w - 2), np.minimum(y.astype(int), h - 2)
    u, v = (x - i)[:, None], (y - j)[:, None]
    return ((image[j, i] * (1 - u) + image[j, i + 1] * u) * (1 - v) + (image[j + 1, i] * (1 - u) + image[j + 1, i + 1] * u) * v)


def skin(x, photo, uv, brows=(70, 52, 38), beard=0.5, seed=300):
    """A photographed skin (MakeHuman's, CC0), with the brows it leaves out, a day's beard and paler lips."""
    x.rgb = sample(photo, uv)
    p = x.p
    ax = np.abs(p[:, 0])
    lips = np.exp(-((p[:, 1] - 1.5515) / 0.009) ** 2 - (ax / 0.024) ** 4) * (p[:, 2] < -0.12)
    grey = x.rgb.mean(axis=1, keepdims=True)
    x.rgb = x.rgb * (1 - 0.35 * lips[:, None]) + (0.55 * grey + 0.45 * np.array([168, 118, 100])) * 0.35 * lips[:, None]
    line_y = 1.6465 + 0.0045 * np.sin(np.clip((ax - 0.012) / 0.042, 0, 1) * np.pi * 0.75) - 0.004 * ease(0.040, 0.056, ax)
    thick = 0.0042 * ease(0.010, 0.018, ax) * (1 - 0.65 * ease(0.032, 0.056, ax))
    hair = 0.55 + 0.45 * noise(np.stack([p[:, 0] * 1.0 + (p[:, 1] - 1.64) * np.sign(p[:, 0]) * 0.8, p[:, 1] * 0.3, p[:, 2]], 1), 0.0011, seed)
    brow = np.exp(-((p[:, 1] - line_y) / np.maximum(thick, 1e-4)) ** 2) * (ax > 0.010) * (ax < 0.058) * (p[:, 2] < -0.09)
    x.mix(brows, 0.95 * brow * hair)
    chin = ease(1.566, 1.545, p[:, 1]) * ease(1.478, 1.505, p[:, 1])
    chin = np.maximum(chin, ease(0.028, 0.046, ax) * ease(1.59, 1.565, p[:, 1])) * (p[:, 2] < -0.045) * (1 - lips)
    x.mix((118, 104, 96), beard * 0.45 * chin * (0.7 + 0.3 * noise(p, 0.0012, seed + 1)))
    x.h += 0.00008 * noise(p, 0.0016, seed + 2) + 0.00010 * noise(p, 0.004, seed + 3)
    x.rough[:] = 0.56 + 0.06 * fbm(p, 0.02, seed + 4) - 0.10 * lips
