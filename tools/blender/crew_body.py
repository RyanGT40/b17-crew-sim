# The man under the flying gear: MakeHuman's base mesh, shaped by its targets into a lean man in his
# early twenties, with its skeleton reduced to the joints the game poses. The sources in crew/ are
# MakeHuman's own files, and CC0 (crew/README.md).
#
# Points come out in game axes, in metres: x right, y up, facing -z, standing barefoot on y = 0.
import json
import os

import numpy as np

SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "crew")

# target file: weight. MakeHuman mixes its "macro" targets the same way. Height and build are for the
# average airman's 5 ft 8 in, on the thin side.
BUILD = {
    "caucasian-male-young": 1.0,
    "universal-male-young-averagemuscle-averageweight": 0.55,
    "universal-male-young-averagemuscle-minweight": 0.45,
    "male-young-averagemuscle-averageweight-idealproportions": 0.5,
}
HEIGHT = 1.735
# The man in the A-2 has a face of his own: a broader jaw, a bridge to his nose, fuller cheeks. These go on top of
# BUILD. None of them moves a joint or an eye, so that both men pose alike, nor the height of the brows and lips,
# which crew_paint.py paints on.
SECOND_FACE = {
    "nose-hump-incr": 0.75, "nose-scale-vert-incr": 0.35, "nose-width2-incr": 0.6, "nose-nostrils-width-incr": 0.5, "nose-point-width-incr": 0.8,
    "chin-width-incr": 0.5, "chin-bones-incr": 0.55, "chin-cleft-incr": 0.7, "chin-height-decr": 0.35,
    "l-cheek-bones-incr": 0.5, "r-cheek-bones-incr": 0.5, "l-cheek-volume-incr": 0.35, "r-cheek-volume-incr": 0.35,
    "mouth-scale-horiz-incr": 0.7, "mouth-lowerlip-volume-incr": 0.5, "eyebrows-trans-forward": 0.2,
}

# The game's bones, parent first: (name, parent, joint at its root, joint at its tip, MakeHuman bones whose
# weights it takes). L and R are the man's own left and right.
SPINE = [
    ("hips", None, "root____tail", "spine04____head", ["root", "spine05", "pelvis.L", "pelvis.R"]),
    ("waist", "hips", "spine04____head", "spine02____head", ["spine04", "spine03"]),
    ("chest", "waist", "spine02____head", "neck01____head", ["spine02", "spine01", "breast.L", "breast.R"]),
    ("neck", "chest", "neck01____head", "head____head", ["neck01", "neck02", "neck03"]),
    ("head", "neck", "head____head", "head____tail", None),        # and every bone of the face
]
LIMBS = [
    ("collar", "chest", "clavicle.%s____head", "upperarm01.%s____head", ["clavicle.%s", "shoulder01.%s"]),
    ("arm", "collar", "upperarm01.%s____head", "lowerarm01.%s____head", ["upperarm01.%s", "upperarm02.%s"]),
    ("forearm", "arm", "lowerarm01.%s____head", "wrist.%s____head", ["lowerarm01.%s", "lowerarm02.%s"]),
    ("hand", "forearm", "wrist.%s____head", "finger3-1.%s____head", ["wrist.%s"] + ["metacarpal%d.%%s" % i for i in (1, 2, 3, 4)]),
    ("thigh", "hips", "upperleg01.%s____head", "lowerleg01.%s____head", ["upperleg01.%s", "upperleg02.%s"]),
    ("shin", "thigh", "lowerleg01.%s____head", "foot.%s____head", ["lowerleg01.%s", "lowerleg02.%s"]),
    ("foot", "shin", "foot.%s____head", "toe3-1.%s____head", ["foot.%s"]),
    ("toes", "foot", "toe3-1.%s____head", "toe3-3.%s____tail", ["toe%d-%d.%%s" % (i, j) for i in range(1, 6) for j in range(1, 4)]),
]
FINGERS = ["thumb", "index", "middle", "ring", "little"]


def read_obj(path):
    """Vertices, texture coordinates, and faces by group as lists of (vertex, uv) pairs."""
    v, vt, groups, g = [], [], {}, ""
    with open(path) as f:
        for line in f:
            p = line.split()
            if not p:
                continue
            if p[0] == "v":
                v.append([float(q) for q in p[1:4]])
            elif p[0] == "vt":
                vt.append([float(q) for q in p[1:3]])
            elif p[0] == "g":
                g = p[1]
            elif p[0] == "f":
                groups.setdefault(g, []).append([tuple(int(q or 0) - 1 for q in c.split("/")[:2]) for c in p[1:]])
    return np.array(v), np.array(vt), groups


def add_target(v, name, weight):
    with open(os.path.join(SRC, "targets", name + ".target")) as f:
        for line in f:
            p = line.split()
            if len(p) == 4 and p[0] != "#":
                v[int(p[0])] += weight * np.array([float(q) for q in p[1:]])


class Man:
    def __init__(self, face=None):
        v, self.uv, self.groups = read_obj(os.path.join(SRC, "base.obj"))
        for name, w in {**BUILD, **(face or {})}.items():
            add_target(v, name, w)
        body = sorted({c[0] for f in self.groups["body"] for c in f})
        v = np.stack([-v[:, 0], v[:, 1], -v[:, 2]], axis=1)
        low, high = v[body, 1].min(), v[body, 1].max()
        self.scale = HEIGHT / (high - low)
        v[:, 1] -= low
        self.v = v * self.scale
        with open(os.path.join(SRC, "default.mhskel")) as f:
            skel = json.load(f)
        with open(os.path.join(SRC, "default_weights.mhw")) as f:
            source = json.load(f)["weights"]
        self.joint = {k: self.v[ids].mean(axis=0) for k, ids in skel["joints"].items()}
        self.bones = []          # (name, parent, root, tip)
        take = {}
        used = set()
        for name, parent, a, b, src in SPINE:
            self.bones.append((name, parent, self.joint[a], self.joint[b]))
            take[name] = src
            used.update(src or [])
        for side in "LR":
            for name, parent, a, b, src in LIMBS:
                up = parent if parent in ("chest", "hips") else f"{parent}_{side}"
                self.bones.append((f"{name}_{side}", up, self.joint[a % side], self.joint[b % side]))
                take[f"{name}_{side}"] = [s % side for s in src]
                used.update(s % side for s in src)
            for i, finger in enumerate(FINGERS):
                for j in (1, 2, 3):
                    mh = f"finger{i + 1}-{j}.{side}"
                    up = f"hand_{side}" if j == 1 else f"{finger}{j - 1}_{side}"
                    self.bones.append((f"{finger}{j}_{side}", up, self.joint[mh + "____head"], self.joint[mh + "____tail"]))
                    take[f"{finger}{j}_{side}"] = [mh]
                    used.add(mh)
        take["head"] = [b for b in source if b not in used]
        self.names = [b[0] for b in self.bones]
        W = np.zeros((len(self.v), len(self.names)))
        for i, name in enumerate(self.names):
            for src in take[name]:
                for k, w in source.get(src, []):
                    W[k, i] += w
        total = W.sum(axis=1, keepdims=True)
        self.w = W / np.where(total > 0, total, 1)
        self.eye = (self._middle("helper-l-eye") + self._middle("helper-r-eye")) / 2

    def _middle(self, group):
        ids = sorted({c[0] for f in self.groups[group] for c in f})
        return (self.v[ids].min(axis=0) + self.v[ids].max(axis=0)) / 2

    def bone(self, name):
        return self.bones[self.names.index(name)]
