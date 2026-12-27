"""The Ooze (oozwaa): a flat slab with a rim of short knobs. It has no limbs, so its skin is a net of small bones
(blob.py), and each clip is a shape: a function from where a place on the slab is to where it goes.

It runs by heaving up behind and letting the heap run forward, strikes with an arm that rises out of its middle, throws
up knobs when it is hit, and dies by bursting: a hole opens in the middle, and a ragged puddle is left.

Everything here is in the sprite's pixels, from the middle of the slab: x its left, y up from the ground, z its front.
The sprite is drawn from a little above (about 10 degrees), so a place's height in the picture is y + 26 - 0.17 z.
"""
import numpy as np

from blob import Arm, Net, Tube, bell
from posing import curve, looped, smooth

MODEL = "assets/models/source/ooze_flat.glb"      # the generator's, by turn_y.py: -90 degrees, then 1.4714 1.468 1
STANDS = "fidget"
PX = 1.626 / 252                # the slab is 252 pixels wide in the front view
SEEN = 87 / 43                  # the picture is 87 pixels high, for it shows the top of the slab too, which is 43 high
WET = 0.25                      # slime
JOINTS = {"Body": (0, 15 * PX, 0), "BodyEnd": (0, 40 * PX, 0)}
BONES = [("Body", "Body", "BodyEnd", None)]


def knob(name, x, z, edge):
    """A small arm, whose disc is `edge` wide from its middle."""
    edge *= PX
    return Arm(name, (x * PX, z * PX), [(r * edge, n) for r, n in ((0.09, 5), (0.24, 6), (0.52, 7), (1.0, 9))],
               0.62 * edge, 12 * PX, [0.8 * edge, 0.5 * edge, 0.2 * edge])


RINGS = ((3.5, 6), (7, 7), (11, 7), (16, 8), (22, 8), (29, 9), (37, 10), (46, 11), (56, 12), (67, 14))
TENTACLE = Arm("Arm", (12 * PX, 10 * PX), [(r * PX, n) for r, n in RINGS], 46 * PX, 12 * PX,
               [r * PX for r in (45, 26, 10)])
BACK, LEFT, RIGHT = knob("Back", -52, -72, 34), knob("Left", -88, -4, 29), knob("Right", 84, -48, 25)
NET = Net("Slab", 28 * PX, 34 * PX, [TENTACLE, BACK, LEFT, RIGHT])
SOON = 0.045                    # the share of a clip in which an arm goes from a mound to its first pose


def skin(s):
    """All of it is the net's."""


def moment(k, frames=6):
    return (k + 0.5) / frames


def pieces(line):
    """A line's pieces as rows of (how long and which way it goes in the front view, how far it goes forward)."""
    x, y, z = np.diff(line, axis=0).T
    return np.stack([np.hypot(x, y), np.unwrap(np.arctan2(y, x)), z], 1)


def poses(u, rows):
    """What a table of an arm's poses gives at a share of the clip: (tube, how much of it has grown). Each row is one
    frame of the sprite: the line from root to tip and how thick it is there, or None where there is none yet. It comes
    up and goes down as a low mound that stands upright, SOON before the first of the rows and after the last. Between
    two of them its pieces turn: if their ends went straight, a tip that swings over would shrink through its arm."""
    there = [(moment(k), *r) for k, r in enumerate(rows) if r]
    (x, _, z), n = there[0][1][0], len(there[0][1])
    mound = [(x, 24 + 6 * k / (n - 1), z) for k in range(n)], np.linspace(there[0][2][0], 0.55 * there[0][2][0], n)
    first, last = there[0][0], there[-1][0]
    rows = [(first - SOON, *mound), *there, (last + SOON, *mound)]
    root, bends, thick = (curve(u, *((when, np.array(of(line, thick), float)) for when, line, thick in rows))
                          for of in (lambda line, _: line[0], lambda line, _: pieces(line), lambda _, thick: thick))
    long, way, ahead = bends.T
    line = root + np.cumsum([(0, 0, 0), *zip(long * np.cos(way), long * np.sin(way), ahead)], axis=0)
    much = curve(u, (max(0, first - 3 * SOON), 0), (first - SOON, 1), (last + SOON, 1), (1, 0))
    return Tube(line * PX, thick * PX), float(much)


def shape(p, change):
    """Mould the net by a function of places that is written in pixels."""
    NET.mould(p, lambda at: change(at / PX) * PX)


def arms(at, grown):
    """The places with those arms grown out of the slab: [(arm, tube, much)]. Their discs do not overlap."""
    return at + sum((arm.grown(at * PX, tube, much) / PX - at for arm, tube, much in grown if much > 0),
                    np.zeros_like(at))


def bulge(at, spot, wide, push):
    """The places round a spot pushed out."""
    return at + bell(np.linalg.norm(at - np.array(spot, float), axis=1), wide)[:, None] * np.array(push, float)


# --- the walk: a heap rises behind, sinks as the next one rises in front, and that one settles

#        a  b     c     d     e     f
BEHIND = [0, 1.00, 0.62, 0.05, 0, 0]
BEFORE = [0, 0.00, 0.42, 1.00, 0.96, 0.45]
UNDER = [0, 0.00, 0.08, 0.75, 1.00, 0.35]        # how far the skin below comes up with the heap in front
WHERE = [62, 66, 64, 57, 47, 55]                # the middle of that heap


def heaving(u, strong=1.0):
    behind, before, under = (float(looped(u, v)) * strong for v in (BEHIND, BEFORE, UNDER))
    where = float(looped(u, WHERE))

    def change(at):
        x, y, z = at.T
        high = np.clip(y / 32, 0, 1.2)
        side = 1 - 0.3 * (x / 126) ** 2
        rear, front = (bell(np.maximum(np.abs(z - middle) - 14, 0), 54) * side for middle in (-57, where))
        up = rear * behind * (38 + 24 * high) + front * (under * 56 * (1 - high) + before * 60 * high)
        # the rim: behind it leaves the ground, and in front it stands on three lobes with hollows between them
        hollow = smooth(0.4 - 0.65 * np.cos(2 * np.pi * (x - 6) / 74))
        nose = smooth((z - 95) / 30) * under * hollow * 30 * (1 - 0.5 * high) + smooth((-90 - z) / 50) * behind * 8
        return np.stack([x * (1 - 0.05 * (rear * behind + front * before)), y + up + nose,
                         z * (1 - 0.045 * max(behind, before))], 1)
    return change


def walking(p, u):
    shape(p, heaving(u))


def running(p, u):
    shape(p, heaving(u, 1.12))


# --- the attack: an arm rises out of the middle, curls over, whips round in a hoop and sinks back

ATTACK = [
    ([(6, 24, 6), (5, 27, 5), (3, 30, 4), (0, 32, 3), (-4, 34, 2), (-8, 35, 1), (-12, 36, 0)],
     [42, 36, 31, 28, 26, 24, 22]),
    ([(14, 28, 10), (18, 58, 10), (7, 82, 10), (8, 98, 10), (21, 113, 10), (19, 129, 12), (6, 146, 14)],
     [42, 33, 27, 25, 23, 20, 17]),
    ([(12, 28, 10), (8, 62, 10), (0, 88, 10), (4, 106, 12), (18, 118, 15), (36, 119, 19), (46, 111, 23)],
     [38, 29, 25, 24, 24, 24, 23]),
    ([(16, 28, 8), (13, 60, -2), (-10, 88, -8), (-8, 118, 4), (24, 134, 22), (64, 122, 44), (70, 82, 62)],
     [38, 27, 19, 18, 21, 25, 27]),
    ([(12, 28, 10), (8, 62, 10), (1, 88, 10), (2, 106, 10), (10, 122, 11), (24, 134, 13), (40, 138, 16)],
     [38, 29, 25, 24, 23, 22, 22]),
    ([(14, 28, 10), (16, 54, 10), (8, 74, 10), (14, 90, 10), (20, 104, 10), (14, 117, 13), (6, 129, 16)],
     [42, 34, 28, 25, 24, 21, 17]),
]


def attack(p, u):
    shape(p, lambda at: arms(at, [(TENTACLE, *poses(u, ATTACK))]))


# --- the flinch: knobs thrown up all over, highest in the third and the fourth frame

HUMP = ([(12, 26, 8), (14, 28, 7), (17, 30, 7), (20, 32, 6), (23, 34, 6), (26, 35, 6), (29, 36, 6)],
        [44, 40, 36, 32, 29, 26, 23])
BENT = ([(12, 28, 10), (10, 44, 8), (10, 56, 8), (24, 66, 8), (40, 75, 8), (36, 90, 10), (21, 100, 11)],
        [34, 23, 19, 17, 17, 17, 16])
HOOK = ([(14, 28, 10), (12, 42, 8), (14, 52, 8), (20, 59, 8), (29, 62, 8), (38, 60, 8), (45, 55, 8)],
        [40, 31, 26, 22, 20, 19, 18])
STUB = [(-52, 24, -72), (-51, 27, -71), (-50, 30, -70), (-49, 33, -69)], [24, 19, 16, 14]
THROWN = [(-52, 26, -72), (-48, 40, -68), (-45, 51, -66), (-43, 62, -64)], [25, 16, 15, 20]
SUNK = [(-54, 26, -72), (-52, 32, -70), (-49, 38, -68), (-44, 42, -66)], [26, 21, 19, 17]
CLUSTER = [(-84, 24, -4), (-82, 37, -4), (-90, 45, -2), (-103, 47, 0)], [20, 14, 14, 11]
LOW = [(-84, 22, -4), (-83, 29, -4), (-87, 33, -3), (-94, 35, 0)], [20, 15, 14, 11]
TWIG = [(82, 26, -48), (79, 36, -48), (80, 44, -48), (91, 45, -46)], [18, 12, 12, 11]
BUD = [(82, 24, -48), (81, 30, -48), (82, 35, -48), (87, 36, -47)], [18, 13, 12, 11]
KNOBS = [(TENTACLE, [None, HUMP, BENT, BENT, HOOK, HUMP]), (BACK, [None, STUB, THROWN, THROWN, SUNK, STUB]),
         (LEFT, [None, None, CLUSTER, CLUSTER, LOW, None]), (RIGHT, [None, None, TWIG, TWIG, BUD, None])]
#          frame: a     b     c  d  e     f
LUMPY = (0, 0.15, 1, 1, 0.55, 0.15)              # how far the lobes of the rim are out
LOBES = [((-120, 18, -22), 40, (-18, 15, 0)), ((-108, 10, 84), 42, (-20, 9, 8)), ((-38, 16, 126), 52, (0, 15, 12)),
         ((116, 16, -10), 34, (14, 15, 0)), ((62, 16, 120), 50, (6, 15, 10)), ((14, 26, 76), 50, (0, 15, 0))]


def flinch(p, u):
    much = float(curve(u, (0, 0), *((moment(k), v) for k, v in enumerate(LUMPY)), (1, 0)))

    def change(at):
        out = arms(at, [(arm, *poses(u, rows)) for arm, rows in KNOBS])
        for spot, wide, push in LOBES:
            out += bulge(at, spot, wide, np.array(push) * much) - at
        return out
    shape(p, change)


# --- the fidget: one slow bulge that wanders from its right side behind over to its left

def fidget(p, u):
    x, z = curve(u, (0, (-70, -40)), (0.4, (-62, -34)), (0.58, (-12, -8)), (0.76, (40, 4)), (1, (52, 10)))
    much = float(curve(u, (0, 0), (0.12, 0.08), (0.4, 1), (0.58, 0.85), (0.76, 1), (0.9, 0.6), (1, 0)))

    def change(at):
        far = np.hypot(at[:, 0] - x, at[:, 2] - z)
        up = np.clip(at[:, 1] / 28, 0, 1) * much * (22 * bell(far, 58) - 4 * bell(np.abs(far - 64), 24))
        return at + np.stack([0 * up, up, 0 * up], 1)
    shape(p, change)


# --- the death: a hole opens, the middle bursts up, and what is left runs out into a ragged puddle

#               a     b     c     d     e     lies
HOLE = [(0, 0), 24, 34, 42, 48, 56, 66]
CROWN = [(0, 0), 3, 16, 46, 54, 14, 0]
SWELL = [(0, 0), 0.0, 0.05, 0.4, 0.35, -0.35, 0]
SPREAD = [(0, 1), 1.0, 1.0, 0.94, 0.97, 1.16, 1.16]
FLAT = [(0, 0), 0, 0, 0, 0.1, 0.75, 1]


def death(p, u):
    def now(row):
        return float(curve(u, row[0], *((moment(k, 5), v) for k, v in enumerate(row[1:6])), (1, row[6])))
    hole, crown, swell, spread, flat = map(now, (HOLE, CROWN, SWELL, SPREAD, FLAT))
    opened = float(smooth(u / 0.1))

    def change(at):
        x, y, z = at.T
        d = np.stack([x - 12, z - 10])
        far, way = np.hypot(*d), np.arctan2(d[1], d[0])
        high = np.clip((y - 6) / 14, 0, 1)
        edge = hole * (1 + 0.16 * np.cos(3 * way + 1) + 0.1 * np.cos(5 * way))
        teeth = 0.62 + 0.38 * np.cos(5 * way + 0.6)
        sunk = smooth((edge - far) / (0.4 * hole + 1) + 0.5) * opened * high
        rim = bell(np.abs(far - edge - 6), 22) * high
        tall = y * (1 + swell * high * bell(np.maximum(far - 90, 0), 60)) * (1 - sunk) + 9 * sunk + crown * teeth * rim
        # the puddle: thin, with a few lumps, and tongues all round
        lumps = 0.5 + 0.5 * np.sin(x / 17 + 1.3) * np.cos(z / 21 + x / 60)
        out = np.hypot(x / 126, z / 147)
        thin = np.minimum(y, 5) * 0.6 + high * (4 + 11 * lumps * smooth((far - 10) / 40) * smooth((1.05 - out) / 0.3))
        around = np.arctan2(z, x)
        tongues = 1 + flat * smooth(out * 1.6 - 0.5) * (
            0.09 * np.cos(5 * around + 0.7) + 0.08 * np.cos(8 * around) + 0.04 * np.cos(13 * around + 2))
        wide = spread * tongues + 0.1 * rim * crown / 50 * 30 / np.maximum(far, 20)
        return np.stack([x * wide, tall * (1 - flat) + thin * flat, z * wide], 1)
    shape(p, change)


CLIPS = {"fidget": (0.75, fidget), "walking": (0.75, walking), "running": (0.5, running), "attack": (0.75, attack),
         "flinch": (0.75, flinch), "death": (0.625, death)}
SETTLE = set()          # none: the shapes keep to the ground by themselves
STRETCHED = {"attack", "flinch", "death"}
