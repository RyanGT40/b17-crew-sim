# Pilots' instrument panel. build_parts.py fits the hardware to the original panel and
# textures.py paints the scales. All positions here are millimetres in aircraft axes.
# The first four rows of the 8 x 8 sheet are round faces; the rest are placards.
# Each cell is 64 units across, with the outer two on every edge left for mipmaps.
import math

import bmesh
import bpy
from mathutils import Matrix

INK = (0.96, 0.94, 0.82)
AMBER = (1.0, 0.69, 0.24)
RED = (0.91, 0.21, 0.11)
BLACK = (0.055, 0.053, 0.052)

# Cell, centre, outside radius. The old panel has actual holes, not painted circles.
DIALS = [
    (0, -109, 754, 33), (1, -40, 756, 34),    # heading, gyro horizon
    (2, -188, 677, 27.7), (3, -132, 677, 27.8), (4, -76, 677, 27.7), (5, -20, 677, 27.6),
    (6, 40, 751, 27.6), (7, 97, 751, 27.6),  # manifold pressure
    (8, 40, 694, 27.6), (9, 97, 694, 27.6),  # tachometers
    (10, 162, 725, 26.6), (11, 215.5, 725, 26.6),
    (12, 162, 668, 26.6), (13, 215.5, 668, 26.6),
    (14, 160, 612, 26.6), (14, 214, 612, 26.6),
    (15, 107, 550, 26.8), (15, 161, 550, 26.8),
    (16, 220, 550, 26.8), (16, 274, 550, 26.8),
    (17, 97, 634, 25.8), (18, -345, 713, 30), (19, -274, 729, 39.5),
    (20, -430, 610, 22.5), (21, -352, 610, 21), (22, -299, 610, 21),
    (23, -410, 552, 21), (24, -351, 552, 21), (23, -291, 552, 21), (24, -233, 552, 21),
    (25, 271, 718, 20), (26, 271, 660, 23), (27, 19, 617, 7),
]

# Centre, width, height, engraved lines. The two on the right are on the angled return.
PLATES = [
    (-487, 643, 69, 25, ["FLYING", "FORTRESS"]),
    (-493, 539, 94, 34, ["WARNING", "CHECK OXYGEN SUPPLY", "BEFORE HIGH ALTITUDE FLIGHT"]),
    (-179, 749, 59, 42, ["CUTOUT FOR", "BLIND LANDING", "INDICATOR"]),
    (-337, 580, 92, 11, ["OXYGEN   FLOW AND PRESS."]),
    (-134, 565, 139, 15, ["PROPELLER FEATHERING"]),
    (18, 596, 76, 12, ["LANDING GEAR DOWN"]),
    (271, 594, 56, 13, ["FUEL QUANTITY"]),
    (134, 581, 71, 8, ["CYL. HEAD TEMP."]),
    (248, 581, 68, 8, ["CARB. AIR TEMP."]),
    (353, 621, 100, 23, ["CARBURETOR", "AIR FILTERS"]),
    (353, 557, 100, 50, ["FUEL TRANSFER", "SELECT TANK", "OPEN VALVE", "START PUMP"]),
    (456, 566, 93, 16, ["OIL DILUTION"]),
    (-493, 577, 69, 12, ["PANEL LIGHTS"]),
    (-253, 608, 28, 40, ["STATIC", "AIR", "NORMAL", "ALT."]),
    (24, 549, 73, 31, ["B-17G", "AAF 42-97385"]),
]

# Compact game layout at the forward end of the pedestal, not a factory switch diagram.
SWITCHES = [("gear", "GEAR"), ("flaps_down", "FLAP DN"), ("flaps_up", "FLAP UP"),
            ("trim_down", "TRIM DN"), ("trim_up", "TRIM UP"), ("autopilot", "A.P.")]
PLATES += [(-145 + i * 52, 496, 49, 15, [title]) for i, (_, title) in enumerate(SWITCHES)]


def point(deg, r):
    a = math.radians(deg)
    return 32 + r * math.sin(a), 32 - r * math.cos(a)


def scale(f, values, start=-135, end=135, steps=5, height=4.6, rotate=False):
    """Clockwise from twelve. The shader uses the same end stops for the moving hands."""
    total = (len(values) - 1) * steps
    for i in range(total + 1):
        a = start + (end - start) * i / total
        big = i % steps == 0
        f.path([point(a, 23 if big else 26), point(a, 28.2)], 1.05 if big else 0.52, colour=INK)
        if big and not (i == total and end - start == 360):
            x, y = point(a, 19)
            dx, dy = point(a if rotate else 0, height / 2)
            f.text(str(values[i // steps]), x + 32 - dx, y + 32 - dy, height, INK, weight=0.16, angle=-a if rotate else 0)


def paint_faces(sheet):
    def cell(i):
        n = sheet.n // 8
        f = sheet.region(i, i % 8 * n, i // 8 * n, 64, 64, n / 64)
        f.rect(0, 0, 64, 64, colour=BLACK)
        return f

    f = cell(0)
    scale(f, "N 3 6 E 12 15 S 21 24 W 30 33 N".split(), 0, 360, 6, 5.4, True)
    f.ring(32, 32, 12, 0.5, colour=INK)
    f = cell(1)
    for a in (-90, -60, -45, -30, -20, -10, 0, 10, 20, 30, 45, 60, 90):
        f.path([point(a, 23 if a % 30 == 0 else 25), point(a, 28)], 1.2, colour=INK)
    f = cell(2)
    scale(f, range(11), 0, 360, height=6)
    f.text("ALT", 32, 24, 3.8)
    f.text("FEET", 32, 44, 3.2)
    f = cell(3)
    scale(f, range(50, 401, 50), 30, 336, 5, 4.1)
    f.text("AIR SPEED", 32, 27, 3.1)
    f.text("M.P.H.", 32, 42, 3.2)
    f = cell(4)
    for a, letter in [(-35, "L"), (0, ""), (35, "R")]:
        f.path([point(a, 21), point(a, 28)], 2.0, colour=INK)
        f.text(letter, *point(a * 2, 21), 6, INK)
    f.text("TURN", 32, 57, 3.8)
    f.path([(x, 44 - (x - 32) ** 2 / 90) for x in range(12, 53)], 7, colour=INK)
    for x in (27, 37):
        f.path([(x, 40), (x, 47)], 0.9, colour=BLACK)
    f = cell(5)
    scale(f, [4, 3, 2, 1, 0, 1, 2, 3, 4], -250, 70, 5, 5.0)
    f.text("UP", 23, 27, 3.0)
    f.text("DOWN", 23, 40, 2.5)
    f.text("1000 FT", 37, 31, 2.6)
    f.text("MIN", 37, 36, 2.6)
    for i, (title, unit, top, limit) in enumerate([
            ("MANIFOLD", "IN. HG", 60, 46), ("R.P.M.", "X 100", 30, 25),
            ("FUEL", "LB/SQ IN", 24, None), ("OIL", "LB/SQ IN", 180, None)]):
        for side in range(2):
            f = cell(6 + i * 2 + side)
            scale(f, range(0, top + 1, top // 6), height=4.4)
            if limit:
                a = -135 + 270 * limit / top
                f.path([point(a, 22), point(a, 29)], 1.6, colour=RED)
            f.text(title, 32, 26, 3.2)
            f.text(unit, 32, 42, 2.8)
            f.text(str(1 + side * 2), 26, 55, 5, INK)
            f.text(str(2 + side * 2), 38, 55, 5, AMBER)
    # The airframe has no thermal, electrical, oxygen or navigation systems yet.
    for i, (name, low, high) in enumerate([("OIL", 0, 100), ("CYL", 0, 300), ("CARB", -50, 50)]):
        f = cell(14 + i)
        f.text(name, 32, 14, 4.2)
        f.text("°C", 32, 56, 4.0)
        for sign in (-1, 1):
            for j in range(11):
                x, y = point(sign * (50 + 8 * j), 25)
                f.path([(x, y), point(sign * (50 + 8 * j), 21 if j % 5 == 0 else 23)], 0.8, colour=INK)
            f.text(str(high), 32 + 12 * sign, 22, 3.7)
            f.text(str(low), 32 + 12 * sign, 46, 3.7)
            f.path([(32 + 3 * sign, 36), (32 + 21 * sign, 29 + sign)], 1.6, colour=INK)
            f.disc(32 + 3 * sign, 36, 2, colour=AMBER)
    for i, title, values, angle in [
            (17, "FLAPS", ["UP", 1, 2, 3, "DN"], -135), (18, "RADIO", [0, 6, 12, 18, 24, 30, 0], 0),
            (19, "P.D.I.", ["L", 2, 1, 0, 1, 2, "R"], 0), (20, "VOLTS", range(0, 41, 10), 54),
            (21, "HYD.", range(0, 2001, 500), 0), (22, "SUCTION", range(0, 11, 2), -4),
            (24, "OXYGEN", range(0, 501, 100), 83), (25, "AIR °C", range(-60, 61, 30), 9),
            (26, "FUEL", ["E", "1/4", "1/2", "3/4", "F"], 90)]:
        f = cell(i)
        lo, hi = {18: (0, 360), 19: (-65, 65)}.get(i, (-135, 135))
        scale(f, values, lo, hi, height=3.7 if i == 21 else 4.5)
        f.text(title, 32, 43, 4.0)
        if i not in (17, 19):  # flaps and pilot direction indicator have live hands
            f.path([point(angle, -6), point(angle, 24)], 1.8, colour=INK)
            f.disc(32, 32, 2.8, colour=AMBER)
    f = cell(23)
    f.text("OXYGEN", 32, 20, 4.2)
    f.frame(9, 24, 55, 39, 1.2, 3, colour=INK)
    f.rect(20, 26, 44, 37, 2, colour=AMBER)
    f.text("FLOW", 32, 49, 4)
    cell(27)  # gear lamp
    for i, (_, _, w, h, lines) in enumerate(PLATES):
        f = cell(32 + i)
        sx, sy = 60 * w / max(w, h), 60 * h / max(w, h)
        f.frame(33 - sx / 2, 33 - sy / 2, 31 + sx / 2, 31 + sy / 2, 0.48, 0.6, colour=INK)
        line = (sy - 2) / len(lines)
        for j, s in enumerate(lines):
            size = min(line * 0.58, (sx - 5) / len(s))
            f.text(s, 32, 32 + (j + 0.5 - len(lines) / 2) * line + size / 2, size, AMBER if s == "WARNING" else INK, weight=0.16)


def strip_old_faces(meshes):
    """Remove the old dials and three switches, not the panel, screws or windscreen.
    The lenses are part of a single mesh with most of the aircraft's glazing."""
    def inside(v):
        z, x, y = v.co
        return -8.080 < z < -7.988 and -0.46 < x < 0.32 and 0.50 < y < 0.80

    removed, lenses = 0, 0
    for ob in meshes[:]:
        me = ob.data
        if me.vertices and all(inside(v) for v in me.vertices):
            meshes.remove(ob)
            bpy.data.objects.remove(ob, do_unlink=True)
            removed += 1
        elif any("transparent" in m.name for m in me.materials):
            bm = bmesh.new()
            bm.from_mesh(me)
            drop = [v for v in bm.verts if inside(v)]
            if drop:
                lenses += len(drop)
                bmesh.ops.delete(bm, geom=drop, context="VERTS")
                bm.to_mesh(me)
            bm.free()
    if removed != 19 or not lenses:
        raise ValueError(f"unexpected instrument panel: {removed} objects, {lenses} lens vertices")


def build(K, meshes):
    strip_old_faces(meshes)
    front = -8.0057

    def pos(x, y, depth=0):
        return x / 1000, y / 1000, front + depth / 1000

    def turn(x, y, profile, mat, n=12, caps=True):
        K.lathe("fitting", [(d / 1000, r / 1000) for d, r in profile], pos(x, y), "z", mat, seg=n, caps=caps)

    def face(i, x, y, depth, outline):
        # The disc stops inside the rim; don't shade a whole square and discard its corners.
        bm = bmesh.new()
        uv = bm.loops.layers.uv.verify()
        f = bm.faces.new([bm.verts.new(K.B(pos(x + u, y + v, depth))) for u, v in outline])
        scale = 30 / (64 * max(max(abs(u), abs(v)) for u, v in outline))
        for loop, (u, v) in zip(f.loops, outline):
            loop[uv].uv = ((i % 8 + 0.5 + u * scale) / 8, 1 - (i // 8 + 0.5 - v * scale) / 8)
        return K.add("face", bm, "instruments", uv=False)

    # Some original cutouts are oval, and the engine pairs share openings. A dark
    # backing closes the slivers between the round cases without covering the yellow paint.
    K.box("backing", pos(-316, 519, -3), pos(305, 771, -0.3), "crinkle", bevel=0)
    for j, (i, x, y, r) in enumerate(DIALS):
        for _, a, b, s in DIALS[:j]:
            if math.hypot(x - a, y - b) < r + s:
                raise ValueError(f"overlapping bezels at {x}, {y} and {a}, {b}")
        if i < 6:
            K.box("mount", pos(x - r, y - r, -1), pos(x + r, y + r, 2), "crinkle", bevel=0.0014)
            for dx in (-0.81, 0.81):
                for dy in (-0.81, 0.81):
                    turn(x + r * dx, y + r * dy, [(2, 2.2), (3, 1.7)], "steel", 8)
        inner = r * 0.855
        n = 32 if r > 25 else 20
        depth = min(r / 32, 1)
        turn(x, y, [(-1, r), (4 * depth, r), (6 * depth, r * 0.95), (8 * depth, r * 0.94),
                    (8 * depth, inner), (4 * depth, inner)], "black", n, False)
        face(i, x, y, 5 * depth, [(inner * math.cos(a * math.tau / n), inner * math.sin(a * math.tau / n)) for a in range(n)])
    # The standby compass sits on the windscreen post, on the housing built by props.py.
    face(0, 0, 885, -163, [(29 * math.cos(i * math.tau / 24), 29 * math.sin(i * math.tau / 24)) for i in range(24)])

    angled, outer = [], []
    for i, (x, y, w, h, _) in enumerate(PLATES):
        a, b = w / 2, h / 2
        depth = 126.8 if y < 505 else 0.8
        plate = face(32 + i, x, y, depth, [(-a, -b), (a, -b), (a, b), (-a, b)])
        if x > 392:
            outer.append(plate)
        elif x > 313:
            angled.append(plate)
        else:
            for _, dx, dy, r in DIALS:
                if math.hypot(max(abs(x - dx) - a, 0), max(abs(y - dy) - b, 0)) < r:
                    raise ValueError(f"placard {i} overlaps a bezel at {dx}, {dy}")
    # Four feathering buttons in two pairs; the warning lamps and test switch to their right.
    for x in (-188, -157, -82, -51):
        turn(x, 618, [(0, 13), (4, 13), (5, 11)], "steel", 16)
        turn(x, 618, [(4, 8), (10, 8), (12, 11), (16, 11), (18, 9)], "red", 16)
    for x, y in [(-380, 655), (-339, 655), (-298, 655), (-381, 542), (-262, 542), (44, 617)]:
        turn(x, y, [(0, 8), (4, 8), (6, 6)], "steel")
        turn(x, y, [(5, 5), (8, 5), (10, 3)], "red")
    for x, y in [(-505, 604), (-476, 604), (-217, 648), (-10, 722), (-6, 617), (271, 622)]:
        turn(x, y, [(0, 8), (5, 8), (6, 6), (13, 9), (17, 8)], "black")

    def switches(positions):
        for x, y in positions:
            turn(x, y, [(0, 7), (4, 7)], "steel", 6)
            K.tube("toggle", [pos(x, y, 3), pos(x, y - 8, 19)], 0.0027, "steel", seg=8)

    # The right end of the panel bends back in two flats. Fit each bank to its own plane.
    end = len(K.parts)
    switches([(x, y) for x in (330, 376) for y in (655, 677, 699, 721)])
    for ob in K.parts[end:] + angled:
        K.turn(ob, "y", -math.degrees(math.atan2(92.2, 78.8)), pivot=pos(353, 0))
        ob.data.transform(Matrix.Translation(K.B(0, 0, 0.0461)))
    end = len(K.parts)
    switches([(x, 602) for x in (420, 444, 468, 492)])
    for ob in K.parts[end:] + outer:
        ob.data.transform(Matrix.Translation(K.B(0, 0, 0.0922)))

    # The back overlaps the bottom of the panel. Join each handle on its own pivot;
    # the pick targets in the game follow these nodes, including during a bank.
    K.box("pedestal", pos(-175, 413, -4), pos(145, 509, 126), "crinkle", bevel=0.004)
    for x in (-165, -67, 37, 135):
        for y in (425, 478):
            turn(x, y, [(125, 3), (128, 2.3)], "steel", 8)
    for i, (action, _) in enumerate(SWITCHES):
        x = -145 + 52 * i
        pivot = pos(x, 454, 130)
        turn(x, 454, [(125, 14), (128, 15), (132, 13)], "steel", 8)
        turn(x, 454, [(132, 11), (134, 10)], "black")
        bits = []
        K.tube("stem", [pivot, pos(x, 454, 159)], 0.004, "steel", keep=bits)
        if action == "gear":
            K.lathe("wheel", [(-0.008, 0.012), (-0.006, 0.014), (0.006, 0.014), (0.008, 0.012)],
                    pos(x, 454, 160), "x", "red", seg=16, keep=bits)
        else:
            w = 15 if action.startswith("flaps") else 10
            K.box("paddle", pos(x - w, 445, 151), pos(x + w, 463, 168), "black", bevel=0.003, keep=bits)
            K.box("index", pos(x - w + 3, 453, 167), pos(x + w - 3, 455, 169), "bare", bevel=0, keep=bits)
        K.join("Panel_switch_" + action, bits, origin=pivot)
    print(f"PANEL {len(DIALS)} faces plus standby compass, {len(PLATES)} placards")
