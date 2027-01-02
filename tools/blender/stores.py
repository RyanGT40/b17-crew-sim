# The faces of the crew's equipment and stores, for the "stores" sheet. Called by textures.py.
#
# Each entry is (width mm, height mm, detail, painter). The sheet packs itself, so a new
# face only needs a new entry. Where the wording came from is in docs/interior.md; the rest is
# plain description of what the thing is.
import math

import numpy as np

from draw import field

WHITE = (0.86, 0.85, 0.80)
BLK = (0.045, 0.045, 0.048)
SILVER = (0.60, 0.60, 0.58)
INK = (0.10, 0.10, 0.10)
PAPER = (0.82, 0.79, 0.68)
GREEN = (0.145, 0.165, 0.105)
RED = (0.62, 0.07, 0.05)
FACES = {}
DETAIL = 1.45               # pixels per mm for each unit of a face's own detail


def face(name, w, h, k=2.5):
    def keep(fn):
        FACES[name] = (w, h, k, fn)
        return fn
    return keep


def corners(f, d=6, r=2.2):
    for x in (d, f.wm - d):
        for y in (d, f.hm - d):
            f.screw(x, y, r)


def toggle(f, x, y, up=True, r=4.6):
    f.disc(x, y, r, colour=SILVER, height=1.0, rough=0.3, metal=0.9)
    f.path([(x, y), (x, y - (8 if up else -8))], 3.2, colour=(0.72, 0.72, 0.70), height=2.0, rough=0.3, metal=0.9)


def plate(f, lines, size, bg=BLK, ink=WHITE, metal=0.0, top=None, edge=True, align="c", rough=0.45, lead=None):
    """A small engraved plate. A line may be (text, size)."""
    f.fill(bg, rough, metal, seed=len(lines) * 7 + int(f.wm))
    if edge:
        f.frame(1.6, 1.6, f.wm - 1.6, f.hm - 1.6, 0.6, 1.5, colour=ink)
    rows = [(s, size) if isinstance(s, str) else s for s in lines]
    total = sum(z * 1.0 for _, z in rows)
    gap = lead if lead is not None else (f.hm - 8 - total) / max(1, len(rows))
    y = (top if top is not None else 4 + gap / 2)
    for s, z in rows:
        y += z
        f.text(s, f.wm / 2 if align == "c" else 6, y, z, ink, align=align, weight=0.14)
        y += gap


def small_print(f, x0, y0, x1, y1, seed, size=2.6, ink=INK, para=6):
    """Lines of type too small to read: words as strokes, with ragged ends."""
    rng = np.random.default_rng(int(seed))
    y, n = y0 + size, 0
    while y < y1:
        x = x0 + (4 if n % para == 0 else 0)
        end = x1 - (rng.uniform(0.3, 0.7) * (x1 - x0) if n % para == para - 1 else rng.uniform(0, 8))
        while x < end:
            w = min(rng.uniform(2.5, 9) * size / 2.6, end - x)
            f.path([(x, y), (x + w, y)], size * 0.36, colour=ink, k=0.62)
            x += w + size * 0.55
        y += size * (1.55 if n % para != para - 1 else 2.3)
        n += 1


def table(f, x0, y0, x1, y1, rows, cols, ink, width=0.3):
    for r in range(rows + 1):
        y = y0 + (y1 - y0) * r / rows
        f.path([(x0, y), (x1, y)], width, colour=ink)
    for c in range(cols + 1):
        x = x0 + (x1 - x0) * c / cols
        f.path([(x, y0), (x, y1)], width, colour=ink)


def louvres(f, x0, x1, ys, colour):
    for y in ys:
        f.rect(x0, y, x1, y + 4.2, 1.8, colour=colour, height=-1.6)
        f.path([(x0 + 2, y), (x1 - 2, y)], 0.9, colour=tuple(min(1, c * 2.2) for c in colour), height=1.4)


# --- the top turret (AN 11-45C-5, figures 8 to 10) -------------------------------------------------

@face("top_switches", 90, 150, 3)
def _(f):
    f.fill(BLK, 0.5, seed=1, wrinkle=0.08)
    f.text("TURRET", 45, 14, 6)
    f.text("MAIN SWITCH", 45, 28, 4)
    f.rect(34, 34, 56, 58, 2, colour=(0.02, 0.02, 0.02), height=-1)
    f.path([(45, 50), (45, 36)], 5, colour=(0.62, 0.08, 0.05), height=3, rough=0.35)
    f.text("ON", 66, 42, 3.8)
    f.text("OFF", 66, 57, 3.8)
    f.text("GUN SELECTOR", 45, 74, 4)
    for x, s in ((24, "L.H."), (66, "R.H.")):
        toggle(f, x, 90)
        f.text(s, x, 104, 4)
    f.text("SIGHT LAMP", 45, 116, 4)
    f.knob(45, 131, 9)
    corners(f)


@face("top_oxygen", 190, 90, 3)
def _(f):
    f.fill(BLK, 0.5, seed=2, wrinkle=0.08)
    f.dial(50, 45, 32, 5, ["0", "100", "200", "300", "400", "500"], (225, -45), 0.82, title="LBS. PER SQ. IN.")
    f.disc(140, 45, 34, colour=(0.05, 0.05, 0.05), height=1.4, rough=0.35)
    f.rect(118, 33, 162, 57, 9, colour=(0.80, 0.80, 0.74), height=-1.0, rough=0.25)
    f.disc(140, 45, 7, colour=(0.05, 0.05, 0.05))
    f.text("OXYGEN FLOW", 140, 74, 4)
    corners(f)


@face("rheostat", 66, 104, 3)
def _(f):
    f.fill(BLK, 0.5, seed=3, wrinkle=0.08)
    f.text("ELECTRIC SUIT", 33, 12, 4.4)
    f.text("HEAT CONTROL", 33, 19, 3.6)
    for t in range(11):
        a = math.radians(225 - 27 * t)
        f.path([(33 + math.cos(a) * 20, 46 - math.sin(a) * 20), (33 + math.cos(a) * 24, 46 - math.sin(a) * 24)], 0.7, colour=WHITE)
    f.knob(33, 46, 14)
    f.text("OFF", 13, 70, 4)
    f.text("HIGH", 52, 70, 4)
    f.disc(33, 86, 9, colour=(0.03, 0.03, 0.03), height=1.5, rough=0.4)
    for x in (30, 36):
        f.disc(x, 86, 1.5, colour=(0.5, 0.42, 0.22), height=-1, metal=0.8, rough=0.4)
    corners(f, 5, 1.8)


@face("sight_plate", 80, 30, 3)
def _(f):
    plate(f, [("SIGHT, COMPENSATING", 4.2), ("TYPE K-3", 5), ("SPERRY GYROSCOPE CO. INC.", 3)], 4, bg=(0.30, 0.30, 0.29), metal=0.6)


# --- things people carry ---------------------------------------------------------------------------

@face("a13_gauge", 50, 50, 3)
def _(f):
    f.fill((0.05, 0.05, 0.05), 0.4, seed=4)
    for i in range(12):
        a0, a1 = (math.radians(225 - 7 * (i + q)) for q in (0, 1))
        f.path([(25 + math.cos(a) * 18, 25 - math.sin(a) * 18) for a in (a0, a1)], 3.0, colour=(0.62, 0.08, 0.05))
    f.dial(25, 25, 21, 5, ["0", "1", "2", "3", "4", "5"], (225, -45), 0.84, title="X100 PSI")


@face("co2_label", 150, 110, 2.5)
def _(f):
    f.fill((0.70, 0.69, 0.62), 0.55, seed=5)
    f.rect(0, 0, 150, 24, colour=RED)
    f.text("CARBON DIOXIDE", 75, 10, 7, WHITE)
    f.text("FIRE EXTINGUISHER", 75, 20, 6, WHITE)
    f.text("TO OPERATE", 75, 35, 6, RED)
    for i, s in enumerate(("STAND CLOSE TO FIRE", "RAISE HORN", "DIRECT GAS AT BASE OF FIRE")):
        f.text(f"{i + 1}. {s}", 10, 46 + i * 10, 5.2, INK, align="l")
    f.text("RETURN HORN TO SHUT OFF", 75, 80, 4.6, INK)
    f.text("DO NOT GRASP METAL HORN", 75, 90, 5, RED)
    f.text("RECHARGE AFTER EACH USE", 75, 101, 4.4, INK)


@face("ctc_label", 110, 90, 2.8)
def _(f):
    f.fill((0.62, 0.47, 0.22), 0.35, 0.8, seed=6)
    f.frame(2, 2, 108, 88, 0.8, 2, colour=(0.12, 0.09, 0.04))
    ink = (0.10, 0.07, 0.03)
    f.text("FIRE EXTINGUISHER", 55, 14, 6.4, ink)
    f.text("CARBON TETRACHLORIDE", 55, 24, 5, ink)
    f.path([(8, 29), (102, 29)], 0.6, colour=ink)
    for i, s in enumerate(("TURN HANDLE AND PUMP PLUNGER", "KEEP STREAM FULL AND STEADY", "RANGE 20 TO 30 FEET")):
        f.text(s, 55, 40 + i * 9, 4.4, ink)
    f.text("DANGER - GIVES OFF POISON GAS", 55, 72, 4.4, (0.42, 0.04, 0.02))
    f.text("VENTILATE AFTER USE", 55, 81, 4.4, (0.42, 0.04, 0.02))


@face("signals", 200, 90, 2.2)
def _(f):
    plate(f, [("SIGNALS, AIRCRAFT", 10), ("DOUBLE STAR", 7), ("FOR PISTOL, PYROTECHNIC, AN-M8", 6), ("KEEP FROM FIRE", 7)], 7, bg=(0.30, 0.31, 0.20), ink=(0.80, 0.66, 0.20), rough=0.7)


@face("spare_lamps", 150, 84, 2.5)
def _(f):
    f.fill((0.035, 0.035, 0.036), 0.32, seed=7)
    f.frame(4, 4, 146, 80, 1.0, 3, colour=(0.08, 0.08, 0.08), height=0.8)
    f.text("SPARE LAMPS", 75, 40, 13)
    f.text("REPLACE LAMPS WHEN USED", 75, 58, 5.4)
    corners(f, 9)


@face("recharger", 96, 40, 3)
def _(f):
    plate(f, ["PORTABLE OXYGEN", "RECHARGER"], 7.4)


# --- nose -------------------------------------------------------------------------------------------

# Radio compass SCR-269-G, as the navigator had it. The control box is laid out from the dimensioned drawing
# of the same panel in AN 08-30ARN7-2 (figure 2-6), in inches from its top left corner, and
# scripts/compass_box.gd draws it again close up over his chart. The indicator's dial is 5 inches across.
@face("compass_box", 190, 178, 2.5)
def _(f):
    q = 25.4

    def arc(r, a0, a1, n=40):
        return [(2.09 * q + math.sin(math.radians(a)) * r * q, 2.57 * q - math.cos(math.radians(a)) * r * q) for a in np.linspace(a0, a1, n)]

    def bar(x, y, r, deg, long):
        s, c = math.sin(math.radians(deg)), math.cos(math.radians(deg))
        f.disc(x, y, r * 1.14, colour=(0.02, 0.02, 0.02), rough=0.5)
        f.disc(x, y, r, colour=(0.055, 0.055, 0.06), height=2.0, rough=0.35)
        f.path([(x - s * r * 0.7, y + c * r * 0.7), (x + s * long, y - c * long)], r * 0.62, colour=(0.075, 0.075, 0.08), height=2.5, rough=0.3)
        f.path([(x + s * r * 0.3, y - c * r * 0.3), (x + s * long, y - c * long)], 1.1, colour=WHITE)

    f.fill(BLK, 0.5, seed=10, wrinkle=0.10)
    f.path(arc(1.61, -34, 34), 1.24 * q, colour=(0.03, 0.03, 0.03), height=1.4, rough=0.35)
    f.path(arc(1.61, -33, 33), 1.06 * q, colour=(0.80, 0.76, 0.60), height=-1.6, rough=0.25)
    for i in range(-18, 19):                 # the scale, parked at 300 kc
        long = 0.34 if i % 10 == 0 else 0.24 if i % 5 == 0 else 0.14
        f.path(arc(2.06, i * 2.4, i * 2.4, 1) + arc(2.06 - long, i * 2.4, i * 2.4, 1), 0.6 if i % 10 == 0 else 0.35, colour=INK)
    for i in (-10, 0, 10):
        x, y = arc(1.52, i * 2.4, i * 2.4, 1)[0]
        f.text(str(300 + i), x, y + 2.4, 5.2, INK)
    f.path(arc(1.10, 0, 0, 1) + arc(2.12, 0, 0, 1), 0.6, colour=(0.6, 0.08, 0.05))
    bar(2.09 * q, 2.57 * q, 9.2, -118, 13.5)
    for x, y, s in ((0.86, 2.99, "200-410"), (3.26, 2.61, "410-850"), (3.16, 3.16, "850-1750")):
        f.text(s, x * q, y * q, 4.4)
    f.knob(4.07 * q, 1.02 * q, 9)
    f.text("LIGHTS", 4.07 * q, 1.68 * q, 4.2)
    x, y, r = 6.05 * q, 1.39 * q, 1.18 * q     # the tuning meter
    f.disc(x, y, r, colour=(0.03, 0.03, 0.03), height=2.4, rough=0.35)
    f.disc(x, y, r * 0.86, colour=(0.80, 0.77, 0.66), height=-1.4, rough=0.25)
    for t in range(11):
        a = math.radians(-50 + 10 * t)
        f.path([(x + math.sin(a) * r * 1.02, y + 16 - math.cos(a) * r * 1.02), (x + math.sin(a) * r * 1.16, y + 16 - math.cos(a) * r * 1.16)], 0.6, colour=INK)
    f.text("TUNE FOR", x, y + 3, 3.4, INK)
    f.text("MAXIMUM", x, y + 8, 3.4, INK)
    f.path([(x, y + 16), (x + math.sin(math.radians(-50)) * r * 1.05, y + 16 - math.cos(math.radians(-50)) * r * 1.05)], 0.9, colour=INK)
    f.disc(x, y + 16, 5, colour=(0.05, 0.05, 0.05), height=0.8, rough=0.35)
    f.knob(4.36 * q, 3.57 * q, 16)
    f.text("AUDIO", 4.14 * q, 4.5 * q, 4.6)
    bar(6.48 * q, 3.57 * q, 9.2, 0, 13.0)
    f.text("LOOP", 6.48 * q, 2.80 * q, 4.6)
    f.text("L", 5.89 * q, 3.28 * q, 5.2)
    f.text("R", 7.07 * q, 3.28 * q, 5.2)
    x, y = 2.07 * q, 5.27 * q                  # the tuning crank
    f.disc(x, y, 24, colour=(0.02, 0.02, 0.02), rough=0.5)
    f.disc(x, y, 21, colour=(0.055, 0.055, 0.06), height=2.2, rough=0.35)
    f.path([(x, y), (x - 1.27 * q * 0.80, y)], 7.0, colour=(0.10, 0.10, 0.10), height=2.0, rough=0.3)
    f.disc(x - 1.27 * q * 0.80, y, 6.5, colour=(0.05, 0.05, 0.05), height=5.0, rough=0.25)
    f.text("TUNING", x, 6.72 * q, 4.6)
    f.disc(3.62 * q, 5.05 * q, 5.0, colour=(0.02, 0.02, 0.02), height=1.2, rough=0.35)
    f.disc(3.62 * q, 5.05 * q, 3.6, colour=(0.05, 0.20, 0.09), height=0.8, rough=0.15)
    bar(5.23 * q, 5.48 * q, 9.6, -72, 14.0)
    for s, a in (("OFF", -72), ("COMP", -28), ("ANT", 20), ("LOOP", 66)):
        f.text(s, (5.23 + math.sin(math.radians(a)) * 0.87) * q, (5.48 - math.cos(math.radians(a)) * 0.87) * q + 2, 4.6)
    f.disc(6.89 * q, 5.5 * q, 6.4, colour=(0.02, 0.02, 0.02), rough=0.5)
    f.disc(6.89 * q, 5.5 * q, 4.4, colour=(0.20, 0.05, 0.03), height=1.6, rough=0.3)
    f.text("CONTROL", 6.85 * q, 6.02 * q, 3.6)
    f.text("RADIO CONTROL BOX  BC-434-A", 5.05 * q, 6.72 * q, 3.8)
    for x, y in ((0.27, 0.27), (7.23, 6.73), (0.27, 6.73)):
        f.screw(x * q, y * q, 2.4)


# Without its pointer, which turns in the game: compass_needle in props.py.
@face("compass_ind", 143, 143, 2.6)
def _(f):
    c, r = 71.5, 58.7
    f.fill((0.06, 0.06, 0.062), 0.4, seed=11)
    f.disc(c, c, r + 7.5, colour=(0.04, 0.04, 0.04), height=1.8, rough=0.35)
    f.disc(c, c, r + 2.6, colour=(0.03, 0.03, 0.032), height=-1.0, rough=0.2)
    glow = (0.86, 0.80, 0.58)
    for d in range(0, 360, 2):
        a = math.radians(d)
        r0 = r - (6.9 if d % 30 == 0 else 5.0 if d % 10 == 0 else 2.3)
        f.path([(c + math.sin(a) * r0, c - math.cos(a) * r0), (c + math.sin(a) * r, c - math.cos(a) * r)], 0.8 if d % 10 == 0 else 0.45, colour=glow)
        if d % 30 == 0:
            f.text(str(d), c + math.sin(a) * (r - 13.3), c - math.cos(a) * (r - 13.3) + 2.8, 6.2, glow)
    for t in range(25):                      # the index at the top is the nose
        w = 3.7 * (1 - t / 24)
        f.path([(c - w, c - r - 5.6 + t * 0.24), (c + w, c - r - 5.6 + t * 0.24)], 0.4, colour=(0.84, 0.46, 0.26))
    f.text("RADIO COMPASS", c, c + 22, 5.4, glow)
    f.disc(132.5, 10.5, 7.6, colour=(0.02, 0.02, 0.02), height=1.2, rough=0.5)
    f.disc(132.5, 10.5, 6.0, colour=(0.10, 0.10, 0.105), height=2.0, rough=0.35)
    f.text("VAR.", 132.5, 12.2, 3.6)
    for x, y in ((6.5, 6.5), (6.5, 136.5), (136.5, 136.5)):
        f.screw(x, y, 2.4)


@face("compass_card", 120, 170, 3)
def _(f):
    f.fill(BLK, 0.45, seed=12)
    f.frame(2, 2, 118, 168, 0.8, 2, colour=WHITE)
    f.text("OPERATING INSTRUCTIONS FOR", 60, 13, 4.4)
    f.text("RADIO COMPASS SCR-269-G", 60, 21, 5.0)
    y = 32
    for head, n in (("DIRECTION FINDING", 5), ("VOICE RECEPTION", 4), ("CW RECEPTION", 4)):
        f.text(head, 60, y, 4.4)
        small_print(f, 8, y + 2, 112, y + 2 + n * 5.4, y, 3.0, WHITE, para=n)
        y += 10 + n * 6.6
    corners(f, 6, 1.8)


@face("glide_chart", 210, 230, 2.4)
def _(f):
    f.fill(BLK, 0.45, seed=13)
    f.frame(3, 3, 207, 227, 0.8, colour=WHITE)
    f.text("MAXIMUM AIRPLANE GLIDE & CLIMB", 105, 14, 5.6)
    f.text("ANGLES FOR BOMB RELEASE", 105, 22, 5.6)
    small_print(f, 56, 28, 154, 92, 31, 2.8, WHITE, para=5)
    for side in (0, 1):
        for i, s in enumerate(("100 LB.", "250 LB.", "500 LB.", "1000 LB.", "2000 LB.")):
            x0, y0 = 8 + side * 150, 30 + i * 37
            f.text(s, x0 + 22, y0 + 4, 3.4)
            table(f, x0, y0 + 6, x0 + 44, y0 + 32, 5, 3, WHITE, 0.4)
    f.ring(105, 152, 42, 0.8, colour=WHITE)
    f.path([(63, 152), (147, 152)], 0.6, colour=WHITE)
    for x in (-18, -7, 7, 18):
        f.path([(105 + x, 114), (105 + x, 190)], 1.6, colour=WHITE)
    f.text("BOMB POSITIONS", 105, 206, 4.2)
    corners(f, 8)


@face("data_cards", 200, 150, 2.4)
def _(f):
    f.fill((0.72, 0.69, 0.58), 0.85, seed=14, amount=0.02)
    f.text("BOMBING DATA", 100, 14, 7, INK)
    table(f, 12, 20, 188, 96, 8, 6, (0.35, 0.35, 0.35), 0.4)
    for r in range(8):
        for c in range(6):
            f.text(str(100 + (r * 37 + c * 61) % 820), 26.5 + c * 29.3, 27.5 + r * 9.5, 4, INK, weight=0.11)
    small_print(f, 12, 102, 188, 142, 33, 3.0)


@face("card_small", 100, 70, 3)
def _(f):
    f.fill(PAPER, 0.9, seed=15, amount=0.02)
    f.text("COMPASS CORRECTION CARD", 50, 10, 4.2, INK)
    table(f, 6, 14, 94, 62, 7, 4, (0.35, 0.35, 0.35), 0.3)
    for r, s in enumerate(("FOR", "N", "30", "60", "E", "120", "150")):
        for c in range(4):
            f.text(s if c % 2 == 0 else ("STEER" if r == 0 else str((r * 30 - 28 + c) % 360)), 17 + c * 22, 19.4 + r * 6.9, 3.2, INK, weight=0.11)


@face("nav_switches", 150, 110, 2.6)
def _(f):
    f.fill(BLK, 0.5, seed=16, wrinkle=0.08)
    f.text("NAVIGATOR", 75, 12, 5.6)
    for i, s in enumerate(("TABLE LT", "COMPARTMENT", "ASTROGRAPH", "DRIFT METER")):
        x = 24 + i * 34
        toggle(f, x, 40)
        f.text(s, x, 56, 3.4)
    f.knob(40, 82, 11)
    f.text("LIGHT CONTROL", 40, 103, 3.8)
    f.disc(108, 82, 11, colour=(0.03, 0.03, 0.03), height=1.6)
    f.text("SUIT HEATER", 108, 103, 3.8)
    corners(f)


@face("amplifier", 170, 130, 2.2)
def _(f):
    f.fill((0.40, 0.41, 0.40), 0.5, 0.2, seed=17)
    f.frame(4, 4, 166, 126, 1.2, 3, colour=(0.28, 0.29, 0.28), height=0.6)
    f.rect(46, 14, 124, 44, 2, colour=BLK)
    f.text("AMPLIFIER", 85, 27, 7)
    f.text("TURBO REGULATOR", 85, 38, 4.6)
    for x in (34, 85, 136):
        f.disc(x, 86, 20, colour=(0.30, 0.31, 0.30), height=3.0, rough=0.4, metal=0.6)
        f.disc(x, 86, 15, colour=(0.08, 0.08, 0.08), height=-1.5)
        for t in range(6):
            a = t * math.pi / 3
            f.disc(x + math.cos(a) * 8, 86 + math.sin(a) * 8, 1.7, colour=(0.6, 0.5, 0.3), metal=0.8, rough=0.35)
    corners(f, 10, 3)


@face("drift_plate", 90, 90, 2.8)
def _(f):
    f.fill((0.60, 0.60, 0.57), 0.35, 0.8, seed=18)
    f.disc(45, 45, 41, colour=(0.76, 0.74, 0.66), height=0.6, rough=0.5, metal=0.0)
    for d in range(-40, 41, 2):
        a = math.radians(90 - d * 3)
        r0 = 30 if d % 10 == 0 else 34
        f.path([(45 + math.cos(a) * r0, 45 - math.sin(a) * r0), (45 + math.cos(a) * 38, 45 - math.sin(a) * 38)], 0.5, colour=INK)
        if d % 20 == 0:
            f.text(str(abs(d)), 45 + math.cos(a) * 24, 47 - math.sin(a) * 24, 4.6, INK)
    f.text("DRIFT", 45, 62, 5, INK)
    f.disc(45, 45, 5, colour=(0.2, 0.2, 0.2), height=1.5, metal=0.6)


# --- flight deck --------------------------------------------------------------------------------------

@face("fuse_door", 300, 480, 1.7)
def _(f):
    f.fill(GREEN, 0.55, seed=20)
    f.frame(10, 10, 290, 470, 2.0, 6, colour=(0.09, 0.105, 0.065), height=-1.0)
    louvres(f, 60, 240, range(300, 420, 16), (0.075, 0.085, 0.055))
    f.rect(60, 50, 240, 200, 2, colour=PAPER, rough=0.8)
    f.text("FUSE LOCATION - STATION 4", 150, 66, 8, INK)
    table(f, 68, 74, 232, 192, 11, 4, (0.35, 0.35, 0.35), 0.6)
    for r in range(11):
        for c in range(4):
            f.text(("LDG GEAR", "FLAPS", "PITOT", "COWL", "BOOST", "WIPER", "PROP", "INV", "LTS", "OIL DIL", "STARTER")[(r + c * 3) % 11] if c % 2 == 0 else str((20, 30, 50, 100)[(r + c) % 4]), 88 + c * 41, 82.5 + r * 10.7, 4.8, INK)
    f.text("SPARE FUSES INSIDE DOOR", 150, 238, 9, WHITE)
    for y in (40, 440):
        f.disc(274, y, 9, colour=SILVER, height=4, metal=0.9, rough=0.35)
        f.path([(268, y), (280, y)], 2, colour=(0.2, 0.2, 0.2))


@face("fuel_diagram", 190, 210, 2.4)
def _(f):
    f.fill(BLK, 0.45, seed=21)
    f.frame(3, 3, 187, 207, 0.8, colour=WHITE)
    f.text("FUEL SYSTEM DIAGRAM", 95, 16, 7)
    for i in range(4):
        x = 22 + i * 42
        f.ring(x + 10, 44, 12, 0.9, colour=WHITE)
        f.text(f"ENG {i + 1}", x + 10, 46, 4)
        f.path([(x + 10, 56), (x + 10, 92)], 0.9, colour=(0.75, 0.16, 0.10))
        f.frame(x - 6, 92, x + 28, 122, 0.9, 3, colour=WHITE)
        f.text(("425", "213", "213", "425")[i], x + 10, 106, 5)
        f.text("GALLONS", x + 10, 114, 3.2)
        f.path([(x + 10, 122), (x + 10, 146)], 0.9, colour=(0.80, 0.62, 0.12))
    f.path([(32, 146), (158, 146)], 0.9, colour=(0.80, 0.62, 0.12))
    f.frame(75, 140, 115, 160, 0.9, 2, colour=WHITE)
    f.text("TRANSFER", 95, 149, 3.6)
    f.text("PUMP", 95, 155, 3.6)
    small_print(f, 14, 168, 176, 200, 37, 2.8, WHITE, para=5)


@face("print_list", 190, 150, 2.4)
def _(f):
    f.fill(BLK, 0.45, seed=22)
    f.frame(3, 3, 187, 147, 0.8, colour=WHITE)
    f.text("LIST OF BLUEPRINTS IN THIS AIRPLANE", 95, 15, 5.4)
    table(f, 12, 22, 178, 138, 11, 3, WHITE, 0.4)
    rng = np.random.default_rng(38)
    for r in range(11):
        for c in range(3):
            if c == 0:
                f.text(f"{rng.integers(1, 99)}-{rng.integers(1000, 9999)}", 39.5, 29.5 + r * 10.55, 4.2)
            else:
                small_print(f, 70 + (c - 1) * 55, 26.4 + r * 10.55, 118 + (c - 1) * 55, 31 + r * 10.55, r * 9 + c, 3.0, WHITE)


@face("tank_valve", 96, 96, 2.8)
def _(f):
    f.fill((0.30, 0.31, 0.29), 0.45, 0.3, seed=23)
    f.disc(48, 42, 33, colour=(0.05, 0.05, 0.05), height=1.0, rough=0.4)
    for d, s in ((90, "OFF"), (210, "INB'D"), (330, "OUTB'D")):
        a = math.radians(d)
        f.text(s, 48 + math.cos(a) * 21, 44 - math.sin(a) * 23, 4.4)
    f.path([(48, 42), (48, 24)], 4.4, colour=WHITE, height=2.0)
    f.disc(48, 42, 8, colour=(0.10, 0.10, 0.10), height=3.0)
    f.text("TANK SELECTOR VALVE", 48, 85, 4.6)
    f.text("FUEL TRANSFER", 48, 92, 3.6)
    corners(f, 6)


@face("accumulator", 190, 130, 2.4)
def _(f):
    f.fill((0.030, 0.030, 0.032), 0.35, seed=24)
    f.text("HYDRAULIC ACCUMULATOR", 95, 18, 7.4)
    f.text("CAUTION", 95, 32, 8, (0.80, 0.62, 0.12))
    small_print(f, 20, 38, 170, 118, 39, 4.0, WHITE, para=4)


@face("bomb_emergency", 120, 44, 3)
def _(f):
    plate(f, [("EMERGENCY BOMB RELEASE", 6.4), ("PULL TO OPEN DOORS AND RELEASE", 4.2)], 6, bg=RED)


@face("crank_card", 180, 80, 2.6)
def _(f):
    plate(f, [("EMERGENCY HAND CRANKS", 8), ("LANDING GEAR - WING FLAPS", 5.6), ("TAIL WHEEL - BOMB DOORS", 5.6), ("RETURN TO CLIPS AFTER USE", 5.0)], 6)


# --- bomb bay and radio room ------------------------------------------------------------------------------

@face("load_chart", 230, 170, 2.2)
def _(f):
    f.fill(BLK, 0.45, seed=30)
    f.frame(3, 3, 227, 167, 0.8, colour=WHITE)
    f.text("BOMB LOADING CHART", 115, 16, 8)
    table(f, 12, 26, 218, 156, 10, 6, WHITE, 0.45)
    for c, s in enumerate(("STATION", "100", "250", "500", "1000", "2000")):
        f.text(s, 29 + c * 34.4, 35, 4.8)
    for r in range(1, 10):
        for c in range(6):
            f.text(str(r) if c == 0 else ("X" if (r + c) % (c + 1) == 0 else "-"), 29 + c * 34.4, 35 + r * 13, 5)


@face("notice", 170, 210, 2.2)
def _(f):
    f.fill(PAPER, 0.9, seed=31, amount=0.02)
    f.text("NOTICE", 85, 26, 13, INK, weight=0.12)
    small_print(f, 16, 36, 154, 186, 41, 5.0, para=5)


@face("crew_chart", 200, 250, 2.0)
def _(f):
    f.fill((0.80, 0.78, 0.69), 0.9, seed=32, amount=0.02)
    f.text("INTERPHONE CALL SIGNS", 100, 22, 8, INK)
    f.path([(100, 34), (100, 210)], 0.8, colour=INK)
    for i, (a, b) in enumerate((("PILOT", "COPILOT"), ("NAVIGATOR", "BOMBARDIER"), ("ENGINEER", "RADIO"), ("BALL", "TAIL"), ("L WAIST", "R WAIST"))):
        y = 50 + i * 38
        f.path([(48, y - 12), (152, y - 12)], 0.8, colour=INK)
        for x, s in ((50, a), (150, b)):
            f.text(s, x, y, 7, INK)
            small_print(f, x - 30, y + 3, x + 30, y + 14, i * 7 + int(x), 3.6)


@face("modulator", 250, 110, 2.0)
def _(f):
    f.fill((0.60, 0.60, 0.58), 0.42, 0.75, seed=33)
    f.rect(56, 10, 194, 34, 2, colour=BLK, metal=0.0)
    f.text("MODULATOR UNIT BC-456-A", 125, 25, 6)
    for x, r in ((34, 18), (94, 13), (156, 13), (214, 18)):
        f.disc(x, 72, r, colour=(0.50, 0.50, 0.48), height=4.0, rough=0.35, metal=0.9)
        f.disc(x, 72, r * 0.68, colour=(0.06, 0.06, 0.06), height=-2, metal=0.0)
        for t in range(5):
            a = t * math.tau / 5
            f.disc(x + math.cos(a) * r * 0.38, 72 + math.sin(a) * r * 0.38, 1.6, colour=(0.62, 0.5, 0.28), metal=0.9)
    corners(f, 8, 2.6)


@face("dynamotor", 200, 90, 2.0)
def _(f):
    f.fill(BLK, 0.5, seed=34, wrinkle=0.08)
    f.rect(50, 16, 150, 60, 2, colour=(0.52, 0.52, 0.50), rough=0.4, metal=0.7)
    f.text("DYNAMOTOR UNIT", 100, 30, 6.4, INK)
    f.text("INPUT 28 V.", 100, 41, 5, INK)
    f.text("SIGNAL CORPS U.S. ARMY", 100, 52, 4.4, INK)
    corners(f, 9, 3)


@face("interphone_amp", 170, 110, 2.4)
def _(f):
    f.fill(BLK, 0.5, seed=35, wrinkle=0.10)
    f.text("INTERPHONE AMPLIFIER BC-347", 85, 16, 6)
    for x in (45, 125):
        f.rect(x - 26, 30, x + 26, 78, 3, colour=(0.09, 0.09, 0.092), height=1.6)
        for q in range(5):
            f.path([(x - 18, 38 + q * 8), (x + 18, 38 + q * 8)], 2.0, colour=(0.015, 0.015, 0.015), height=-1.5)
    f.knob(85, 90, 9)
    f.text("OUTPUT", 85, 107, 4)
    corners(f, 8)


@face("antenna_tuner", 330, 215, 1.8)
def _(f):
    f.fill(BLK, 0.5, seed=36, wrinkle=0.10)
    f.frame(5, 5, 325, 210, 1.6, colour=(0.15, 0.15, 0.15))
    f.text("ANTENNA TUNING UNIT BC-306-A", 165, 24, 8)
    f.disc(106, 112, 62, colour=(0.03, 0.03, 0.03), rough=0.4)
    for t in range(100):
        a = math.radians(t * 3.6)
        r0 = 50 if t % 10 else 45
        f.path([(106 + math.cos(a) * r0, 112 + math.sin(a) * r0), (106 + math.cos(a) * 58, 112 + math.sin(a) * 58)], 0.8, colour=WHITE)
    f.disc(106, 112, 40, colour=(0.075, 0.075, 0.08), height=5, rough=0.3)
    f.disc(122, 90, 9, colour=(0.05, 0.05, 0.05), height=5, rough=0.25)
    f.text("INDUCTANCE", 106, 192, 7)
    f.knob(238, 96, 25)
    for t in range(5):
        a = math.radians(160 - 35 * t)
        f.text(str(t + 1), 238 + math.cos(a) * 40, 99 - math.sin(a) * 40, 7)
    f.text("VARIOMETER SWITCH", 238, 146, 6.4)
    f.rect(190, 160, 286, 196, 2, colour=(0.52, 0.52, 0.50), metal=0.7, rough=0.4)
    f.text("150-800 KC", 238, 182, 7, INK)
    corners(f, 13, 4)


@face("antenna_relay", 130, 150, 2.5)
def _(f):
    f.fill(BLK, 0.5, seed=37, wrinkle=0.08)
    f.dial(65, 52, 34, 5, ["0", "2", "4", "6", "8", "10"], (140, 40), 0.35, face=(0.82, 0.79, 0.68), ink=(0.08, 0.08, 0.08))
    f.text("ANTENNA CURRENT", 65, 100, 6)
    f.text("RELAY UNIT BC-442-A", 65, 114, 5)
    for x in (34, 96):
        f.disc(x, 132, 7, colour=(0.62, 0.46, 0.22), height=4, metal=0.9, rough=0.3)
    corners(f, 8)


@face("iff_set", 330, 190, 1.9)
def _(f):
    f.fill(BLK, 0.5, seed=38, wrinkle=0.10)
    f.frame(5, 5, 325, 185, 1.6, colour=(0.15, 0.15, 0.15))
    f.text("RADIO RECEIVER AND TRANSMITTER BC-966-A", 165, 22, 7)
    f.rect(24, 40, 150, 92, 2, colour=(0.62, 0.07, 0.05), rough=0.5)
    f.text("DANGER", 87, 60, 12, WHITE)
    f.text("DETONATOR FITTED", 87, 78, 7, WHITE)
    for x, s in ((190, "GAIN"), (238, "TUNE"), (286, "CODE")):
        f.knob(x, 66, 16)
        f.text(s, x, 96, 6)
    for x in (60, 130, 200, 270):
        f.disc(x, 142, 20, colour=(0.46, 0.46, 0.44), height=4, rough=0.35, metal=0.9)
        f.disc(x, 142, 14, colour=(0.05, 0.05, 0.05), height=-2, metal=0.0)
    corners(f, 13, 4)


@face("iff_control", 120, 130, 2.6)
def _(f):
    f.fill(BLK, 0.5, seed=39, wrinkle=0.08)
    f.text("IFF CONTROL", 60, 14, 7)
    f.knob(60, 50, 17)
    for t in range(6):
        a = math.radians(210 - 48 * t)
        f.text(str(t + 1), 60 + math.cos(a) * 27, 52 - math.sin(a) * 27, 5.6)
    f.rect(12, 84, 56, 116, 2, colour=RED, height=1.2)
    f.text("EMERGENCY", 34, 102, 4.6)
    toggle(f, 88, 100)
    f.text("ON", 104, 95, 4.6)
    f.text("OFF", 104, 110, 4.6)
    corners(f, 6)


@face("camera_hatch", 150, 60, 2.6)
def _(f):
    plate(f, [("CAMERA WELL", 9), ("WING FLAP HAND CRANK", 5.6), ("CONNECTION BELOW", 5.6)], 6)


@face("raft_plate", 110, 40, 3)
def _(f):
    plate(f, [("LIFE RAFT RELEASE", 7), ("PULL", 7)], 7, bg=RED)


@face("bell_plate", 120, 60, 3)
def _(f):
    plate(f, [("ALARM BELL", 7.4), ("3 SHORT RINGS - STAND BY", 4.8), ("1 LONG RING - ABANDON AIRPLANE", 4.8)], 6)


@face("reel_control", 130, 130, 2.6)
def _(f):
    f.fill(BLK, 0.5, seed=40, wrinkle=0.08)
    f.text("TRAILING ANTENNA", 65, 15, 6)
    f.text("REEL CONTROL", 65, 24, 5)
    f.rect(36, 34, 94, 58, 2, colour=(0.02, 0.02, 0.02), height=-1.2, rough=0.25)
    for i, s in enumerate("0000"):
        f.rect(40 + i * 13, 37, 50 + i * 13, 55, 1, colour=(0.08, 0.08, 0.08))
        f.text(s, 45 + i * 13, 51, 10)
    f.knob(65, 88, 14)
    for x, s in ((28, "OUT"), (65, "OFF"), (102, "IN")):
        f.text(s, x, 118 if s == "OFF" else 92, 5.4)
    corners(f, 7)


# --- waist and tail -------------------------------------------------------------------------------------------

@face("oxygen_card", 120, 150, 2.6)
def _(f):
    f.fill(BLK, 0.45, seed=50)
    f.frame(2, 2, 118, 148, 0.8, 2, colour=WHITE)
    f.text("OXYGEN", 60, 18, 11)
    for i, s in enumerate(("USE ABOVE 10000 FEET", "CHECK MASK FOR LEAKS", "CHECK PRESSURE 400-425", "KEEP HOSE CLEAR OF ICE", "USE WALK AROUND BOTTLE", "WHEN LEAVING STATION", "NO OIL OR GREASE")):
        f.text(s, 60, 38 + i * 15, 5.2)
    corners(f, 6)


@face("door_release", 120, 44, 3)
def _(f):
    plate(f, [("EMERGENCY DOOR RELEASE", 6.4), ("PULL HANDLE - PUSH DOOR OUT", 4.4)], 6, bg=RED)


@face("crate_plate", 330, 230, 1.6)
def _(f):
    """The side of a wooden ammunition box: Douglas fir under brown stain, lettered in yellow."""
    grain = field(f.w, f.hh, 1.5, 51, sx=16)
    base = np.array([0.20, 0.145, 0.085], np.float32)[None, None, :] * (1 + 0.10 * grain)[:, :, None]
    f.s.col[f.win] = np.clip(base, 0, 1)
    f.s.r[f.win] = 0.75
    yellow = (0.78, 0.62, 0.20)
    f.text("265 CART. CAL. .50", 165, 60, 22, yellow, stencil=True)
    f.text("LINKED", 165, 94, 20, yellow, stencil=True)
    f.text("FOR AIRCRAFT USE ONLY", 165, 126, 13, yellow, stencil=True)
    f.text("4 A.P.  2 INC.  1 TR.", 165, 156, 13, yellow, stencil=True)
    f.path([(110, 192), (214, 192)], 13, colour=yellow)
    f.path([(214, 192), (244, 192)], 7, colour=yellow)


def paint(sheet):
    """Packs every face into the sheet in shelves, tallest first, and paints it."""
    x, y, row, n = 4, 4, 0, sheet.n
    for name, (w, h, k, fn) in sorted(FACES.items(), key=lambda e: (-round(e[1][1] * e[1][2]), e[0])):
        k *= DETAIL
        pw, ph = int(round(w * k)), int(round(h * k))
        if x + pw + 4 > n:
            x, y, row = 4, y + row + 6, 0
        f = sheet.region(name, x, y, w, h, k)
        fn(f)
        x += pw + 6
        row = max(row, ph)
    print(f"  {len(FACES)} faces, {(y + row) * 100 // n}% of the sheet's height")
