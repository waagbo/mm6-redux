"""The Thief (Thief: Thief, Burglar and Rogue), rigged by hand for build.py.

His hooded cloak wraps both arms and closes before the chest, so it falls as cloth (cloth.py) and his arms lift it. The
hood goes with the head. In the attack he has a dagger in each hand, and in no other clip.
"""
import math

import numpy as np

from cloth import Cloak
from limbs import Surface
from posing import SIDES, X, Y, Z, curve, gait, rot, smooth, through, unit

MID = -0.005        # the x of the middle of his body
JOINTS = {          # read off orthographic renders of the model with a 5 cm grid, and off slices through it
    "Hips": (MID, 0.95, 0.0), "Spine": (MID, 1.05, 0.0), "Spine1": (MID, 1.18, 0.0), "Spine2": (MID, 1.32, 0.0),
    "Neck": (MID, 1.54, 0.0), "Head": (MID, 1.64, 0.02), "HeadTop": (MID, 1.87, 0.03),
}
for _name, _at in {"Shoulder": (0.055, 1.47, -0.01), "Arm": (0.20, 1.43, -0.01), "ForeArm": (0.275, 1.12, 0.02),
                   "Hand": (0.33, 0.935, 0.09), "HandEnd": (0.33, 0.82, 0.11), "UpLeg": (0.095, 0.88, 0.0),
                   "Leg": (0.14, 0.50, 0.0), "Foot": (0.17, 0.10, -0.045), "ToeBase": (0.175, 0.03, 0.08),
                   "ToeEnd": (0.175, 0.02, 0.17)}.items():
    for _s, _sign in SIDES.items():
        JOINTS[_s + _name] = (MID + _sign * _at[0], *_at[1:])
EXTRA_BONES = []
REST = {k: np.array(v, float) for k, v in JOINTS.items()}

METRE = 1.903 / 1.715   # model units in a metre: the viewer draws him 1.72 m tall
CLOAK = Cloak("Cloak", "Spine2", lies_on=("Spine2", "LeftShoulder", "LeftArm", "RightShoulder", "RightArm"), middle=(MID, 0.0), shoulders=1.30, held=-0.25,
              columns=(-155, -130, -110, -90, -70, -48, -24, 0, 24, 48, 70, 90, 110, 130, 155, 180),
              rows=(-0.23, -0.12, 0.0, 0.12, 0.24, 0.38, 0.55, 0.75, 0.95, 1.12),
              stem=((3, 5, 9, 11), (1, 4, 6, 8)))


# ------------------------------------------------------------------ the skin

def sort(s):
    """Which piece each vertex belongs to, as {name: which}. The cloak is a shell of two layers round a whole body, grown
    together with it only at the left bracer, before the chest and in the collar. Each piece is sure of the skin that
    lies well inside it, and the rest goes to the piece it is nearest to along the surface."""
    x, y, z = s.at.T
    surface, every = Surface(s.at, s.edges), np.ones(len(x), bool)
    off = np.abs(x - MID)
    wide = np.interp(y, [1.10, 1.30, 1.40, 1.50], [0.345, 0.325, 0.285, 0.245])
    out = np.hypot(off / wide, z / np.interp(y, [1.4, 1.5], [0.155, 0.13]))         # 1 is between body and cloak
    middle = [np.interp(y, [0.83, 0.94, 1.12, 1.43], v) for v in ([0.33, 0.323, 0.275, 0.20], [0.11, 0.08, 0.02, -0.01])]
    arm = np.hypot(off - middle[0], z - middle[1])
    before = (z > 0) & ((off < 0.24) & (y < 1.22) | (off < 0.10) & (y < 1.36))      # the satchel, the chest
    cloak = (y < 1.47) & (out > np.where((y > 1.38) & (off > 0.2), 0.93, 1.09)) & ((arm > 0.085) | (y > 1.12)) & ~before
    cloak &= ~((y < 1.0) & (off < 0.2) & (z > -0.15))
    cloak |= (x > 0.349) & (z < 0.06) & (y > 0.85) & (y < 1.08)
    body = ((y > 0.9) & (y < 1.47) & (out < np.where(y > 1.36, 0.92, 0.9)) & ((off < 0.2) | (y > 1.36))
            | (y < 0.9) & (off < 0.225) & (z > -0.11) | (y > 1.56)
            | (y > 0.8) & (y < 1.38) & (arm < 0.075) & (off < middle[0]))
    sure = {"cloak": cloak, "body": body}
    far = {name: surface.distance(np.flatnonzero(where), every) for name, where in sure.items()}
    nearest = np.stack(list(far.values())).argmin(0)
    nearest[(x > 0.3325) & (y > 0.965) & (y < 1.026) & (z > 0.07) & (z < 0.11)] = 0     # a shred of cloak on the bracer
    return {name: nearest == k for k, name in enumerate(sure)}


GREEN, THREAD = (42, 52, 35), (92, 100, 82)         # the cloak and its lit threads, as the generator painted them, 0 to 255
SHIRT, SKIN = (75, 108, 84), (195, 145, 135)
STEEL, LEATHER, JERKIN = (176, 172, 172), (83, 48, 36), (60, 45, 35)


def mend(s):
    """What the generator painted in the green of the cloak that lies on it: [(measures of each vertex that are above 0
    there, the colours that are wrong there, the right one, how much of the weave stays)]. For mend.py, which puts it
    right in the model's texture."""
    from monster_skins import shade         # here, for Blender has no PIL
    x, y, _ = s.at.T
    body, colours = sort(s)["body"], np.array((GREEN, SHIRT, SKIN, STEEL, LEATHER, JERKIN), float)
    green = ((shade(s.colour)[:, None] - shade(colours)) ** 2).sum(-1).argmin(1) == 0
    a, b = s.edges.T
    beside = green.copy()
    beside[a[green[b]]] = beside[b[green[a]]] = True
    mine = np.where(body & beside, 1.0, -1.0)
    armhole = np.interp(y, [0.8, 1.2, 1.27, 1.30], [0.24, 0.185, 0.195, 0.25])
    out = [(np.stack([mine, armhole - np.abs(x - MID), y - 1.0, 1.46 - y], 1), (GREEN,), JERKIN)]
    for side, sign in SIDES.items():
        elbow, wrist = REST[side + "ForeArm"], REST[side + "Hand"]
        along, arm = (s.at - elbow) @ (wrist - elbow) / ((wrist - elbow) ** 2).sum(), sign * (x - MID) - armhole
        out += [(np.stack([mine, arm, 0.40 - along], 1), (GREEN,), SHIRT),
                (np.stack([mine, arm, along - 0.40, 0.96 - along], 1), (GREEN, THREAD), STEEL, 0.05),
                (np.stack([np.where(body, 1.0, -1.0), arm, along - 0.96], 1), (GREEN, THREAD), SKIN, 0.02)]
    return out


def skin(s):
    x, y, z = s.at.T
    piece = sort(s)
    cloak, body = piece["cloak"], piece["body"]
    off = np.abs(x - MID)
    s.part(cloak & (y < 1.47), body & (y < 1.47))

    # the hood goes with the head, and the collar stays on the shoulders
    top = (cloak & (y > 1.45)) | (y > 1.56)
    s.give(top, "Spine2")
    s.give(top, "Neck", smooth((y - 1.52) / 0.08))
    s.give(top, "Head", smooth((y - 1.57) / 0.08))

    # an arm hangs beside the trunk and the thigh, and none takes skin of the other
    for side, sign in SIDES.items():
        out = sign * (x - MID)
        arm = body & (y < 1.40) & (out > np.interp(y, [0.8, 1.2, 1.30, 1.40], [0.24, 0.185, 0.178, 0.165]))
        s.take(arm & (y < 1.27), "Spine", "Hips", "Spine1", "Spine2", side + "UpLeg")
        s.take(body & (y < 1.27) & ~arm, side + "ForeArm", side + "Hand", side + "Arm")
        s.hand_over(side + "Shoulder", "Spine2", smooth((y - 1.42) / 0.08) * smooth((0.20 - off) / 0.10))
        s.hand_over(side + "Arm", "Spine2", smooth((y - 1.42) / 0.08) * smooth((0.20 - off) / 0.10))
    s.soften(body & (y > 1.40) & (y < 1.60), 6)
    s.soften(body & (y > 1.16) & (y < 1.42) & (off > 0.13) & (off < 0.24), 6)
    s.soften(body & (y > 0.86) & (y < 1.02) & (off < 0.2), 4)
    CLOAK.weigh(s, cloak & (y < 1.60))


# ------------------------------------------------------------------ the clips
# A sprite frame of six lasts a sixth of the clip; its pose is met in the middle of it: 0.08, 0.25, 0.42, ...

WALK, RUN = 0.75, 0.5               # seconds: the sprite's walk; the run is the viewer's own
WALK_SPEED, RUN_SPEED = 1.4, 5.2    # metres a second these cover in the viewer (creatures.gd): the walk is fitted
                                    # to each tier's speed, the run is not and runs true for the middle one
WIND = {"walking": WALK_SPEED * METRE, "running": RUN_SPEED * METRE}


def walking(p, u):
    u = (u + 0.23) % 1      # the sprite's walk starts with the right foot on its way forward
    gait(p, u, stride=WALK_SPEED * METRE * WALK, duty=0.62, lift=0.09, drop=0.03, bob=0.012, sway=0.012, lean=3, twist=5,
         tilt=1.5, spine_twist=5, heel=34, narrow=0.07)
    swing = math.cos(2 * math.pi * u)
    for s, sign in SIDES.items():
        p.turn(s + "Arm", rot(X, sign * 12 * swing + 2))
        p.turn(s + "ForeArm", rot(X, sign * 5 * swing - 10))


def running(p, u):
    # the sprite has one walk for both; this is that carriage at speed, the elbows bent and the cloak streaming
    u = (u + 0.23) % 1
    gait(p, u, stride=RUN_SPEED * METRE * RUN, duty=0.33, ahead=0.42, lift=0.23, drop=0.075, bob=0.03, sway=0.006,
         lean=12, twist=7, tilt=1.5, spine_twist=8, spine_bow=5, heel=42, narrow=0.075, run=True)
    swing = math.cos(2 * math.pi * u)
    for s, sign in SIDES.items():
        p.turn(s + "Arm", rot(X, sign * 30 * swing + 4))
        p.turn(s + "ForeArm", rot(X, sign * 16 * swing - 52))


def standing(p, u):
    p.feet(u, {side: [(0, (0, 0, 0), 0, 0)] for side in SIDES})


# The daggers: the middle of each fist, and the way its blade points out of it at rest. The hands hang half closed
# round a line from back to front; the blade leans down from that by as much as a fist holds it aslant.
FIST = {s: np.array([MID + sign * 0.314, 0.853, 0.110]) for s, sign in SIDES.items()}
SLANT = unit((0, -0.60, 0.80))
DAGGERS = {"attack": {s: (FIST[s], SLANT, -Y) for s in SIDES}}
BLADE = 0.105       # a share of his height


def bent(side):
    """The way an elbow points as he stands."""
    way, elbow = (REST[side + b] - REST[side + "Arm"] for b in ("Hand", "ForeArm"))
    return unit(elbow - np.dot(elbow, unit(way)) * unit(way))


def fists(p, u, table):
    """side -> [(share, the place of the fist, the way of the blade, and of the elbow)]; None is as he stands."""
    for s, rows in table.items():
        rows = [(r[0], FIST[s] if r[1] is None else np.array(r[1], float), SLANT if r[2] is None else unit(r[2]),
                 bent(s) if r[3] is None else unit(r[3])) for r in rows]
        place, blade, elbow = (through(u, [(r[0], r[k]) for r in rows]) for k in (1, 2, 3))
        p.grip(s, place, blade, elbow, (FIST[s], SLANT))


def wrists(p, u, table):
    """side -> [(share, the place of the wrist, and the way of the elbow)]; None is as he stands."""
    for s, rows in table.items():
        rows = [(r[0], REST[s + "Hand"] if r[1] is None else np.array(r[1], float),
                 bent(s) if r[2] is None else unit(r[2])) for r in rows]
        place, elbow = (through(u, [(r[0], r[k]) for r in rows]) for k in (1, 2))
        p.reach(s, place, elbow)


def arms(p, u, table):
    """side -> [(share, the way of the upper arm, of the forearm)]; None is as he stands."""
    for s, rows in table.items():
        for k, (bone, child) in enumerate(((s + "Arm", s + "ForeArm"), (s + "ForeArm", s + "Hand"))):
            p.point(bone, child, through(u, [(r[0], unit(REST[child] - REST[bone] if r[k + 1] is None else r[k + 1]))
                                             for r in rows]))


def attack(p, u):
    # the right arm out low (1), its dagger raised high (2), the left one's raised high with the right before the thigh
    # (3), the right out at the belt with the left across it (4), both down at his sides (5, 6)
    p.body(shift=curve(u, (0, (0, 0, 0)), (0.083, (0, -0.025, 0)), (0.25, (-0.015, -0.05, 0)), (0.42, (0.015, -0.055, 0)),
                       (0.58, (0, -0.035, 0)), (0.75, (0, -0.008, 0)), (1, (0, 0, 0))),
           twist=float(curve(u, (0, 0), (0.083, -4), (0.25, 5), (0.42, -5), (0.58, 0), (1, 0))),
           spine=curve(u, (0, (0, 0, 0)), (0.083, (2, -6, 3)), (0.25, (-3, 6, -5)), (0.42, (0, -8, 6)),
                       (0.58, (4, 3, 0)), (0.75, (1, 0, 0)), (1, (0, 0, 0))),
           neck=curve(u, (0, (0, 0, 0)), (0.083, (0, 8, -2)), (0.25, (2, -9, 4)), (0.42, (0, 11, -5)),
                      (0.58, (-3, -3, 0)), (0.75, (0, 0, 0)), (1, (0, 0, 0))))
    standing(p, u)
    fists(p, u, {
        "Right": [(0, None, None, None),
                  (0.083, (-0.56, 1.04, 0.24), (-0.64, -0.72, 0.28), (-0.4, -0.6, -0.6)),
                  (0.25, (-0.63, 1.66, 0.14), (-0.50, 0.86, 0.10), (-0.2, -1, -0.1)),
                  (0.33, (-0.45, 1.36, 0.40), (0.10, 0.40, 0.90), (-0.7, -0.7, -0.2)),
                  (0.42, (-0.17, 0.89, 0.29), (0.93, -0.28, 0.20), (-0.8, -0.2, -0.5)),
                  (0.58, (-0.34, 1.12, 0.31), (-0.48, 0.84, 0.25), (-0.6, -0.7, -0.4)),
                  (0.75, (-0.37, 0.95, 0.22), (-0.42, 0.10, 0.88), None),
                  (0.917, (-0.345, 0.88, 0.14), (-0.30, -0.30, 0.88), None), (1, None, None, None)],
        "Left": [(0, None, None, None),
                 (0.083, (0.30, 0.90, 0.18), (-0.16, -0.65, 0.75), None),
                 (0.25, (0.31, 1.00, 0.24), (-0.13, -0.90, 0.40), None),
                 (0.31, (0.55, 1.08, 0.24), (0.64, -0.60, 0.40), (0.4, -0.6, -0.6)),
                 (0.42, (0.57, 1.70, 0.14), (0.45, 0.89, 0.08), (0.2, -1, -0.1)),
                 (0.50, (0.42, 1.36, 0.40), (-0.20, 0.72, 0.66), (0.7, -0.7, -0.2)),
                 (0.58, (0.19, 0.98, 0.32), (-0.78, 0.52, 0.32), (0.7, -0.5, -0.5)),
                 (0.75, (0.28, 0.92, 0.22), (-0.05, 0.05, 1), None),
                 (0.917, (0.31, 0.87, 0.15), (0, -0.35, 0.94), None), (1, None, None, None)]})


def flinch(p, u):
    # struck: turned away to his left and bent, the right foot off the ground and both hands drawn in before the chest
    # (1), and from there back to the stance (2-6)
    p.body(shift=curve(u, (0, (0, 0, 0)), (0.083, (0.02, -0.02, -0.03)), (0.25, (0.02, -0.02, -0.03)),
                       (0.42, (0.012, -0.012, -0.02)), (0.58, (0.004, -0.005, -0.008)), (1, (0, 0, 0))),
           twist=float(curve(u, (0, 0), (0.083, 13), (0.25, 11), (0.42, 7), (0.58, 3), (1, 0))),
           spine=curve(u, (0, (0, 0, 0)), (0.083, (12, 8, -2)), (0.25, (10, 7, -2)), (0.42, (6, 4, -1)),
                       (0.58, (2, 2, 0)), (1, (0, 0, 0))),
           neck=curve(u, (0, (0, 0, 0)), (0.083, (-6, -6, 0)), (0.25, (-5, -5, 0)), (0.42, (-3, -3, 0)), (1, (0, 0, 0))))
    p.feet(u, {"Left": [(0, (0, 0, 0), 0, 0)],
               "Right": [(0, (0, 0, 0), 0, 0), (0.083, (0.02, 0.05, 0.05), 24, 6), (0.25, (0.02, 0.03, 0.05), 20, 6),
                         (0.42, (0.01, 0.01, 0.03), 9, 3), (0.55, (0, 0, 0), 0, 0), (1, (0, 0, 0), 0, 0)]})
    wrists(p, u, {
        "Right": [(0, None, None), (0.083, (-0.14, 1.24, 0.30), (-0.85, -0.35, -0.1)),
                  (0.25, (-0.20, 1.18, 0.30), (-0.8, -0.5, -0.2)), (0.42, (-0.28, 1.10, 0.27), (-0.6, -0.6, -0.4)),
                  (0.58, (-0.325, 1.02, 0.20), None), (0.75, (-0.335, 0.96, 0.13), None), (1, None, None)],
        "Left": [(0, None, None), (0.083, (0.32, 1.20, 0.30), (0.8, -0.5, -0.3)),
                 (0.25, (0.325, 1.14, 0.29), (0.7, -0.6, -0.3)), (0.42, (0.33, 1.06, 0.25), (0.5, -0.5, -0.5)),
                 (0.58, (0.325, 1.00, 0.18), None), (0.75, (0.325, 0.95, 0.12), None), (1, None, None)]})


def fidget(p, u):
    # the sprite's frames are the stance with hardly a pixel's change: a breath, and the weight shifting
    k = math.sin(math.pi * u) ** 2
    s = math.sin(2 * math.pi * u)
    p.body(shift=(0.006 * k, -0.003 * k, 0), spine=(-1.6 * k, 1.5 * s * k, 0), neck=(1.5 * k, 5 * s * k, 0))
    standing(p, u)
    for side in SIDES:
        p.turn(side + "ForeArm", rot(X, -3 * k))


def death(p, u):
    # struck and leaning back (1), sinking backwards with the left foot off the ground (2, 3), sitting with the head
    # bowed (4), falling back (5); dead on his back, feet towards the party and the left knee up
    p.body(bow=float(curve(u, (0, 0), (0.10, -10), (0.30, -19), (0.50, -25), (0.70, -22), (0.90, -58), (0.98, -90), (1, -90))),
           twist=float(curve(u, (0, 0), (0.10, -4), (0.50, -4), (0.98, 0), (1, 0))),
           spine=curve(u, (0, (0, 0, 0)), (0.10, (-3, -4, 0)), (0.30, (3, -4, 0)), (0.50, (10, 0, 0)), (0.70, (14, 0, 0)),
                       (0.90, (6, 0, 0)), (0.98, (0, 0, 0)), (1, (0, 0, 0))),
           neck=curve(u, (0, (0, 0, 0)), (0.10, (8, -8, 0)), (0.30, (24, -8, 0)), (0.50, (42, -6, 0)), (0.70, (50, 0, 0)),
                      (0.90, (34, 0, 0)), (0.98, (4, 10, 0)), (1, (4, 10, 0))))
    flat = Z, Y
    p.legs(u, {
        "Right": [(0, REST["RightLeg"] - REST["RightUpLeg"], REST["RightFoot"] - REST["RightLeg"], *flat),
                  (0.10, (-0.12, -0.95, 0.26), (-0.08, -0.95, -0.28), *flat),
                  (0.30, (-0.12, -0.72, 0.68), (-0.08, -0.97, -0.20), *flat),
                  (0.50, (-0.12, 0.04, 0.99), (-0.06, -0.98, 0.16), *flat),
                  (0.70, (-0.14, 0.86, 0.49), (-0.06, -0.90, 0.43), (0, 0.42, 0.90), (0, 0.90, -0.42)),
                  (0.90, (-0.16, 0.80, 0.57), (-0.06, -0.80, 0.60), (-0.1, 0.78, 0.62), (0, 0.62, -0.78)),
                  (1, (-0.20, 0.52, 0.83), (-0.08, -0.66, 0.75), (-0.15, 0.96, 0.22), (0, 0.22, -0.96))],
        "Left": [(0, REST["LeftLeg"] - REST["LeftUpLeg"], REST["LeftFoot"] - REST["LeftLeg"], *flat),
                 (0.10, (0.10, -0.90, 0.42), (0.06, -0.96, -0.26), (0, -0.10, 0.99), (0, 0.99, 0.10)),
                 (0.30, (0.10, -0.38, 0.92), (0.03, -0.98, 0.10), (0, -0.12, 0.99), (0, 0.99, 0.12)),
                 (0.50, (0.12, 0.16, 0.98), (0.04, -0.96, 0.28), (0.1, 0.10, 0.99), (0, 0.99, -0.10)),
                 (0.70, (0.14, 0.86, 0.49), (0.06, -0.90, 0.43), (0.1, 0.42, 0.90), (0, 0.90, -0.42)),
                 (0.90, (0.12, 0.88, 0.47), (0.06, -0.88, 0.47), (0.1, 0.62, 0.78), (0, 0.78, -0.62)),
                 (1, (0.12, 0.87, 0.47), (0.05, -0.92, 0.38), (0.1, 0.62, 0.78), (0, 0.78, -0.62))]})
    # the right foot stays where it stood until he sits, and then slides a little towards the party
    ankle = REST["RightFoot"] + curve(u, (0, (0, 0, 0)), (0.55, (0, 0, 0)), (0.90, (0, 0, 0.18)), (1, (0, 0, 0.25)))
    p.local["Hips"][[0, 2], 3] += (ankle - p.joint("RightFoot"))[[0, 2]]
    arms(p, u, {
        "Right": [(0, None, None), (0.10, (-0.50, -0.85, 0.12), (-0.30, -0.93, 0.18)),
                  (0.30, (-0.58, -0.78, 0.22), (-0.38, -0.86, 0.32)), (0.50, (-0.66, -0.68, 0.30), (-0.55, -0.62, 0.55)),
                  (0.70, (-0.75, -0.58, 0.30), (-0.62, -0.34, 0.70)), (0.90, (-0.72, -0.55, 0.42), (-0.55, -0.45, 0.70)),
                  (0.98, (-0.62, -0.10, 0.77), (-0.40, -0.06, 0.91)), (1, (-0.62, -0.10, 0.77), (-0.40, -0.06, 0.91))],
        "Left": [(0, None, None), (0.10, (0.46, -0.88, 0.10), (0.36, -0.92, 0.14)),
                 (0.30, (0.44, -0.89, 0.12), (0.32, -0.90, 0.30)), (0.50, (0.46, -0.87, -0.15), (0.34, -0.88, 0.32)),
                 (0.70, (0.56, -0.76, -0.32), (0.46, -0.84, 0.30)), (0.90, (0.70, -0.50, 0.50), (0.52, -0.15, 0.84)),
                 (0.98, (0.62, -0.07, 0.78), (0.42, -0.02, 0.91)), (1, (0.62, -0.07, 0.78), (0.42, -0.02, 0.91))]})


CLIPS = {"walking": (WALK, walking), "running": (RUN, running), "attack": (0.75, attack), "flinch": (0.75, flinch),
         "fidget": (0.75, fidget), "death": (0.625, death)}
SETTLE = {"walking", "death"}
