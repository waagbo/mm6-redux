"""The Cleric (Cleric: Acolyte, Cleric and Priest of Baa), rigged by hand for build.py.

His staff is one with his left hand, a walking stick that he plants once a cycle. The cape hangs from his shoulders and
the long tunic from his belt, in front and behind, each on bones of its own that lie over whatever they cover
(Pose.drape). The generator fused all of it where it touches: sort() tells the pieces apart.
"""
import math

import numpy as np

from limbs import Surface
from posing import SIDES, X, Y, Z, curve, frame, gait, rot, smooth, swung, through, unit

MID = -0.165        # the x of the middle of his body: the staff out to his left shifts the model
JOINTS = {          # read off orthographic renders of the model with a 5 cm grid, and off slices through it
    "Hips": (MID, 0.98, -0.02), "Spine": (MID, 1.08, -0.02), "Spine1": (MID, 1.20, -0.02),
    "Spine2": (MID, 1.33, -0.03), "Neck": (MID, 1.52, -0.04), "Head": (MID, 1.63, -0.03), "HeadTop": (MID, 1.88, -0.03),
    "LeftShoulder": (-0.10, 1.48, -0.03), "LeftArm": (0.07, 1.42, -0.03), "LeftForeArm": (0.25, 1.285, -0.01),
    "LeftHand": (0.43, 1.285, 0.14), "LeftHandEnd": (0.56, 1.29, 0.28),
    "RightShoulder": (-0.23, 1.48, -0.03), "RightArm": (-0.375, 1.41, -0.02), "RightForeArm": (-0.435, 1.17, -0.025),
    "RightHand": (-0.435, 0.93, 0.065), "RightHandEnd": (-0.42, 0.78, 0.09),
    "LeftUpLeg": (-0.07, 0.93, -0.02), "LeftLeg": (-0.015, 0.50, -0.056), "LeftFoot": (0.015, 0.10, -0.085),
    "LeftToeBase": (0.02, 0.03, 0.06), "LeftToeEnd": (0.03, 0.02, 0.15),
    "RightUpLeg": (-0.27, 0.93, -0.02), "RightLeg": (-0.327, 0.50, -0.056), "RightFoot": (-0.355, 0.10, -0.085),
    "RightToeBase": (-0.365, 0.03, 0.05), "RightToeEnd": (-0.372, 0.02, 0.14),
    "LeftCalf": (0.0, 0.31, -0.088), "RightCalf": (-0.34, 0.31, -0.088),        # no bones, but what the cloth lies on
    "LeftHeel": (0.01, 0.03, -0.11), "RightHeel": (-0.345, 0.03, -0.11),
}
# cloth: (the bone it hangs on, how far out from the middle its two chains are, (y, z) of their joints)
CLOTH = {
    "Cape": ("Spine2", 0.185, [(1.36, -0.17), (1.06, -0.20), (0.74, -0.22), (0.42, -0.24), (0.06, -0.25)]),
    "Front": ("Hips", 0.095, [(0.95, 0.10), (0.76, 0.11), (0.56, 0.11), (0.34, 0.10)]),
    "Back": ("Hips", 0.095, [(0.93, -0.13), (0.76, -0.14), (0.58, -0.16), (0.38, -0.18)]),
}
EXTRA_BONES, CHAINS = [], {}
for _cloth, (_parent, _out, _line) in CLOTH.items():
    for _s, _sign in SIDES.items():
        _names = [f"{_s}{_cloth}{k or ''}" for k in range(len(_line))]
        JOINTS |= {n: (MID + _sign * _out, y, z) for n, (y, z) in zip(_names, _line)}
        EXTRA_BONES += [(a, a, b, up) for a, b, up in zip(_names, _names[1:], [_parent, *_names])]
        CHAINS[_s, _cloth] = _names[:-1]

REST = {k: np.array(v, float) for k, v in JOINTS.items()}
GRIP = np.array([0.527, 1.29, 0.247])               # the middle of the fist; the staff stands upright through it
FOOT = GRIP * [1, 0, 1]                             # where the staff stands
LONG = GRIP[1]                                      # from the fist down to the staff's foot


# ------------------------------------------------------------------ the skin

LEG = [0, 0.10, 0.30, 0.50, 0.62, 0.75, 0.90]       # heights at which slices gave a leg's middle and its radius
LEG_OUT = [0.19, 0.185, 0.176, 0.156, 0.133, 0.115, 0.10]
LEG_Z = [-0.085, -0.085, -0.088, -0.056, -0.03, -0.02, -0.02]
LEG_WIDE = [0.02, 0.06, 0.074, 0.080, 0.086, 0.090, 0.090]
# the calves, where cape and tunic are one with them, are measured finer: the x and z of the middle of an ellipse at each
# height, and its half axes
CALF = [0.20, 0.25, 0.30, 0.35, 0.40, 0.45, 0.50]
CALF_AT = {"Left": ([0.0115, 0.0093, 0.0045, 0.0018, -0.0022, -0.0064, -0.0129],
                    [-0.089, -0.0915, -0.093, -0.088, -0.083, -0.077, -0.060]),
           "Right": ([-0.3565, -0.3514, -0.3463, -0.3441, -0.3408, -0.3345, -0.3248],
                     [-0.0888, -0.0904, -0.0912, -0.0925, -0.0895, -0.0798, -0.067])}
CALF_WIDE = [0.059, 0.0627, 0.0705, 0.0773, 0.078, 0.0738, 0.0685], [0.065, 0.066, 0.071, 0.0785, 0.080, 0.079, 0.088]


def off_calf(x, y, z):
    """How far each place is outside the nearest calf's ellipse, and the place on the ellipse that is nearest."""
    far = []
    for side in SIDES:
        middle = [np.interp(y, CALF, at) for at in CALF_AT[side]]
        round_it = np.hypot(*((v - m) / np.interp(y, CALF, half) for v, m, half in zip((x, z), middle, CALF_WIDE)))
        far.append((round_it, *(m + (v - m) / round_it for v, m in zip((x, z), middle))))
    left = far[0][0] < far[1][0]
    around, on_x, on_z = (np.where(left, a, b) for a, b in zip(*far))
    return 0.077 * (around - 1), np.stack([on_x, y, on_z], 1)


def sort(s):
    """Which piece each vertex belongs to, as {name: which}. Each piece is sure of the skin that lies well inside it,
    and the rest goes to the piece it is nearest to along the surface. Before and beside the thighs, where the tunic is
    one with the hose, its hem is where the colours change; elsewhere the paint is not to be trusted (mend)."""
    x, y, z = s.at.T
    surface, every = Surface(s.at, s.edges), np.ones(len(x), bool)
    off = np.abs(x - MID)
    green = s.colour[:, 0] < 0.76 * s.colour[:, 1]
    out, middle, wide = (np.interp(y, LEG, v) for v in (LEG_OUT, LEG_Z, LEG_WIDE))
    leg = np.hypot(off - out, z - middle) - wide                                    # how far off a leg's skin
    arm = np.hypot(x + 0.437, z - np.interp(y, [0.98, 1.2], [0.043, -0.04]))        # from the middle of the right arm
    between = lambda low, high: (y > low) & (y < high)

    # behind the calves: the skin that lies on their ellipses is a calf, one piece for each leg, and nothing else is
    behind = between(0.22, 0.49) & (z < -0.05)
    outside, _ = off_calf(x, y, z)
    calf = np.zeros(len(x), bool)
    on_it = behind & (outside < np.interp(y, [0.28, 0.34, 0.43, 0.48], [0.002, 0.006, 0.006, 0.003]))
    for piece in sorted(surface.parts(on_it), key=len)[-2:]:
        calf[piece] = True

    # the z between the cape and what is before it: the tunic's back below the belt, the back and the arm above it
    low = np.maximum(
        np.interp(y, [0.40, 0.50, 0.60, 0.75, 0.85, 0.95], [-0.225, -0.215, -0.20, -0.195, -0.19, -0.185]),
        np.interp(off, [0.15, 0.20, 0.24, 0.27, 0.285], [-9, -0.165, -0.125, -0.10, 0.2]))
    high = np.interp(off, [0.12, 0.17, 0.20, 0.24, 0.30, 0.335, 0.40],
                     [-0.183, -0.15, -0.115, -0.105, -0.105, -0.07, -0.05])
    high = np.where(y > 1.2, np.minimum(high, -0.105), high)
    hand = (x < -0.39) & (y > 0.70) & (z > -0.02)
    staff = (x > 0.40) & ((y < 1.2) | (y > 1.38))
    cape = ((y > 0.35) & (y <= 0.95) & (z < low - 0.01)
            | (y <= 0.35) & ((z < -0.20) | (x < -0.47) | (x > 0.16))
            | between(0.95, 1.32) & (z < high - 0.01) & (arm > 0.088) & (x < 0.3))

    fused = between(0.30, 0.57) & ((np.hypot(x, z + 0.155) < 0.04) | (np.hypot(x + 0.35, z + 0.15) < 0.04))
    beside = between(0.55, 0.92) & (z > -0.03) & (off > out + 0.03) & (off < 0.24)       # the thigh's outer side
    inner_knee = (between(0.485, 0.57) & (x > -0.10) & (x < -0.012) & (leg < 0.02)
                  & (z > np.interp(y, [0.50, 0.57], [-0.148, -0.14])))
    legs = (beside & (leg < 0.008) | (y < 0.80) & (leg < 0.004)
            | between(0.60, 0.82) & (np.abs(off - out + 0.02) < 0.03) & (z > -0.126) & (z < -0.05)
            | between(0.80, 0.90) & (np.abs(off - 0.19) < 0.015) & (z > -0.035) & (z < -0.005)
            | between(0.80, 0.90) & (off < 0.14) & (z > -0.10) & (z < 0.07))

    front = (beside & green & (z > 0) | between(0.3, 0.88) & (off < 0.13) & (z > 0.075)
             | between(0.3, 0.62) & (off < 0.25) & (z > 0.045) & (leg > 0.01))
    corner = between(0.485, 0.57) & (x > 0.012) & (x < 0.05) & (z < -0.12) & (z > -0.148) & (leg > 0.006)
    back = (corner | between(0.38, 0.88) & (off < 0.10) & (z < -0.128) & (z > low + 0.004)
            | between(0.56, 0.66) & (off > 0.19) & (off < 0.24) & (z > -0.135) & (z < -0.10)
            | between(0.68, 0.92) & (leg + wide > 0.11) & (off < 0.245) & (z > -0.11) & (z < -0.04))
    body = (x < 0.4) & (between(0.99, 1.33) & (z > high + 0.02) | (y > 1.40)) | hand | (arm < 0.07) & between(0.9, 1.25)

    sure = {"cape": cape & ~staff & ~hand & ~calf,
            "legs": calf | inner_knee | legs & ~behind & ~fused & ~(beside & green),
            "front": front, "back": back & ~calf, "staff": staff, "body": body}
    far = np.stack([surface.distance(np.flatnonzero(where), every) for where in sure.values()])
    cloth = (behind & ~calf & (z < -0.10) & (on_it | (outside > 0.006))              # it stands off a calf
             | between(0.18, 0.60) & (leg > 0.018) & ~calf & ~inner_knee
             | between(0.10, 0.23) & (z < np.interp(y, [0.10, 0.15, 0.20], [-0.175, -0.168, -0.158])))
    far[1, cloth] = np.inf
    far[3, between(0.38, 0.455) & (x > -0.04) & (x < 0.06)] = np.inf        # the cape, just below the tunic's corner
    nearest = far.argmin(0)
    return {name: nearest == k for k, name in enumerate(sure)}


HOSE, TUNIC, CAPE = (132, 134, 74), (51, 82, 49), (126, 58, 28)     # their colours in the model's texture


def mend(s):
    """What the generator painted in the colour of what it touches: [(which, the colours that are wrong there, the right
    one)]. For mend.py, which puts it right in the model's texture."""
    x, y, z = s.at.T
    piece = sort(s)
    calves = (np.hypot(x, z + 0.155) < 0.07) | (np.hypot(x + 0.35, z + 0.15) < 0.06)
    return [(piece["legs"] & (y > 0.10), (CAPE, TUNIC), HOSE), (piece["back"], (CAPE, HOSE), TUNIC),
            (piece["body"] & (x < -0.36) & (y > 1.0) & (y < 1.27), (CAPE,), TUNIC),     # the right sleeve and
            (piece["body"] & (x < -0.24) & (z > -0.14) & (y > 1.17) & (y < 1.33), (CAPE,), TUNIC),      # armpit
            (piece["cape"] & (y > 0.25) & (y < 0.62) & calves, (HOSE, TUNIC), CAPE),
            ((x > 0.08) & (x < 0.152) & (y > 1.41) & (y < 1.50) & (z < 0), (TUNIC,), CAPE)]     # its hem, too far up


def hang(s, where, cloth, top, blend, seam):
    """Give a piece of cloth to its two chains of bones: from `top` on down, one bone handing over to the next over
    `blend`, and the left chain to the right one over `seam`."""
    y = s.at[:, 1]
    left = smooth(0.5 + (s.at[:, 0] - MID) / seam)
    for a, b in zip(CHAINS["Left", cloth], CHAINS["Right", cloth]):
        at = top if a == CHAINS["Left", cloth][0] else REST[a][1]
        s.give(where, a, smooth(0.5 + (at - y) / blend))
    for a, b in zip(CHAINS["Left", cloth], CHAINS["Right", cloth]):
        s.hand_over(a, b, 1 - left)


def skin(s):
    x, y, z = s.at.T
    piece = sort(s)
    middle = np.abs(x - MID)

    # the staff and the fist round it are one with the hand; the wrist bends in the sleeve's end
    left = (x > 0.25) & ~piece["cape"]
    s.take(left, "LeftHand")
    s.give(left, "LeftHand", s.past("LeftHand", "LeftForeArm", "LeftHandEnd", 0.07))
    s.give(piece["staff"] | (x > 0.47), "LeftHand")

    # the right hand hangs beside the thigh, and neither takes skin of the other
    arm = (piece["body"] & (y < 1.25) & ((y > 0.95) | (z > 0))
           & (x < np.interp(y, [0.70, 0.88, 1.0, 1.1, 1.2], [-0.39, -0.385, -0.37, -0.35, -0.372])))
    s.take(arm, "RightForeArm", "Hips", "Spine", "Spine1", "RightUpLeg", "RightLeg")
    s.give(arm, "RightForeArm", s.past("RightForeArm", "RightArm", "RightHand", 0.10))
    s.give(arm, "RightHand", s.past("RightHand", "RightForeArm", "RightHandEnd", 0.07))
    s.take(~arm & (y < 1.25), "RightHand", "RightForeArm")
    for side, sign in SIDES.items():
        beside = np.where(piece["body"], smooth((0.245 - sign * (x - MID)) / 0.06), 0)
        s.hand_over(side + "Arm", "Spine1", beside * smooth((1.34 - y) / 0.18))

    # the cloth, cut free where it only touches: the tunic from the legs up to its slits, the right sleeve from the side
    # it hangs against, and last the cape from all of them: calf and tunic, both one with it, else share a patch
    cape, front, back = piece["cape"], piece["front"] & (y < 0.88), piece["back"] & (y < 0.88)
    s.part(front | back, piece["legs"] & (y < 0.88))
    s.part(arm & (y < 1.19), piece["body"] & ~arm & (y < 1.19))
    fold = cape & (np.abs(x - 0.02) < 0.06) & (y > 0.12) & (y < 0.65)       # behind the left calf it is two layers deep
    s.part(cape & (y < 1.33), ~cape & (y < 1.33), bare=fold)
    s.give(cape & (y < 1.45), "Spine2")

    hang(s, cape, "Cape", 1.33, 0.14, 0.28)
    for where, cloth, before in ((front | (y >= 0.88) & (y < 1.0) & (z > 0.05) & (middle < 0.21), "Front", 1),
                                 (back | (y >= 0.88) & (y < 1.0) & (z < -0.09) & (middle < 0.18) & ~cape, "Back", -1)):
        s.give(where, "Hips", smooth((1.0 - y) / 0.10))
        hang(s, where, cloth, 0.90, 0.12, 0.16)

    # behind the shoulders the collar's cape stays on the back when an arm moves
    collar = (s.colour[:, 0] > 1.25 * s.colour[:, 1]) & (x < 0.30) & (y > 1.25) & (y < 1.56)
    for _ in range(3):                                      # with its green hem
        collar[s.edges[collar[s.edges].any(1)]] = True
    for side in SIDES:
        s.hand_over(side + "Arm", "Spine2", np.where(collar, smooth((-0.03 - z) / 0.08), 0))

    # soft borders where these meet the skin
    s.soften(collar & (y > 1.30) & (z < 0), 5)
    s.soften(~cape & ~piece["staff"] & (middle < 0.24) & (y > 0.80) & (y < 1.06), 10)
    s.soften((middle < 0.20) & (y > 1.42) & (y < 1.60), 4)
    s.soften((x < -0.30) & piece["body"] & (y > 1.10) & (y < 1.36), 8)


# ------------------------------------------------------------------ what the clips share

HELD = GRIP, Y
_way = REST["LeftHand"] - REST["LeftArm"]
ELBOW = REST["LeftForeArm"] - REST["LeftArm"]
ELBOW = unit(ELBOW - np.dot(ELBOW, unit(_way)) * unit(_way))        # the way the staff's elbow points as he stands


def staff(p, u, rows):
    """rows: [(share, the place of the fist, the way the staff points, and the elbow, or None as he stands)]."""
    fist, along, elbow = (through(u, [(r[0], r[k] if k == 1 else unit(ELBOW if r[k] is None else r[k])) for r in rows])
                          for k in (1, 2, 3))
    p.grip("Left", fist, along, elbow, HELD)


def leaning(foot, x, z):
    """(The place of the fist, the way the staff points) for a staff whose foot is at `foot` and whose fist is over
    (x, z)."""
    along = np.array([x - foot[0], 0, z - foot[2]]) / LONG
    along[1] = math.sqrt(1 - along @ along)
    return foot + along * LONG, along


REST_ARM = REST["RightForeArm"] - REST["RightArm"], REST["RightHand"] - REST["RightForeArm"]


def free_arm(p, u, rows):
    """The right arm. rows: [(share, upper arm, forearm)], directions in the world; None is as he stands."""
    upper, fore = (through(u, [(r[0], unit(REST_ARM[k] if r[k + 1] is None else r[k + 1])) for r in rows])
                   for k in (0, 1))
    p.point("RightArm", "RightForeArm", upper)
    p.point("RightForeArm", "RightHand", fore)


def cloth(p, lean=0.0, sway=0.0, flow=0.0, lying=0.0, arms=False):
    """Hang the tunic over the legs and the cape over both. lean, sway: how far the cape flies out behind and to his
    left; flow: how far the tunic does; lying (0 to 1): how far he lies on his face, the cloth then along the body;
    arms: whether the right arm swings so far back that it pushes the cape."""
    limbs = [(a, b, ra, rb) for s in SIDES for a, b, ra, rb in (
        (s + "UpLeg", s + "Leg", 0.092, 0.086), (s + "Leg", s + "Calf", 0.086, 0.078),
        (s + "Leg", s + "Foot", 0.086, 0.066),
        (s + "Foot", s + "Heel", 0.055, 0.04), (s + "Foot", s + "ToeEnd", 0.055, 0.045))]
    under = p.balls(*limbs)
    before = p.balls(*limbs, skins=[(s + "UpLeg", 0.012, 200) for s in SIDES])      # in front the thigh is not round
    for s in SIDES:
        p.drape(CHAINS[s, "Front"], before, side=-1, lean=-flow, bend=40 * (1 - lying), fold=12, clear=0.004)
        p.drape(CHAINS[s, "Back"], under, side=1, lean=flow, bend=40 * (1 - lying), clear=0.004)
    thick = 0.03 - 0.015 * lying                            # the back of the tunic lies between the legs and the cape
    over = p.balls(*[(a, b, ra + thick, rb + thick) for a, b, ra, rb in limbs], ("Spine2", "Hips", 0.14, 0.15),
                   *[("RightArm", "RightForeArm", 0.07, 0.06), ("RightForeArm", "RightHand", 0.06, 0.05)] * arms,
                   skins=[(b, 0.022, 60) for s in SIDES for b in CHAINS[s, "Back"]])
    for s in SIDES:
        p.drape(CHAINS[s, "Cape"], over, lean=lean, sway=sway)


# ------------------------------------------------------------------ the clips
# A sprite frame of six lasts a sixth of the clip; its pose is met in the middle of it: 0.08, 0.25, 0.42, ...

METRE = 1.903 / 1.757   # model units in a metre: the viewer draws him 1.76 m tall
WALK, RUN = 0.75, 0.5625            # seconds: the sprite's walk; the run is the viewer's own
WALK_SPEED, RUN_SPEED = 1.4, 3.6    # metres a second these cover in the viewer (creatures.gd): the walk is fitted
                                    # to each tier's speed, the run is not and runs true for the middle one


def walking(p, u):
    # he walks past his staff: it is planted ahead of the left foot as that lands, and lifted when it is far behind
    u = (u + 0.23) % 1      # the sprite's walk starts with the right foot on its way forward
    stride, duty = WALK_SPEED * METRE * WALK, 0.62
    gait(p, u, stride=stride, duty=duty, lift=0.09, drop=0.03, bob=0.012, sway=0.012, lean=2, twist=5, tilt=1.5,
         spine_twist=4, heel=34, narrow=0.07)
    f, ahead = (u + 0.02) % 1, 0.42
    if f < duty:
        foot = np.array([0.42, 0, ahead - stride * f])
    else:
        k = (f - duty) / (1 - duty)
        foot = np.array([0.42, 0.08 * math.sin(math.pi * k),
                         swung(k, ahead, ahead - stride * duty, -stride * (1 - duty))])
    fist, along = leaning(foot, 0.40, float(curve(f, (0, 0.42), (duty, 0.22), (1, 0.42))))
    p.grip("Left", fist, along, ELBOW, HELD)
    swing = math.cos(2 * math.pi * u)
    p.turn("RightArm", rot(X, -5 * swing) @ rot(Z, -4))
    p.turn("RightForeArm", rot(X, -5 - 3 * swing))
    cloth(p, lean=9 + 2 * math.sin(4 * math.pi * u))


def running(p, u):
    # the sprite has one walk for both; this is that carriage at speed, the staff carried upright off the ground
    u = (u + 0.23) % 1
    gait(p, u, stride=RUN_SPEED * METRE * RUN, duty=0.36, ahead=0.42, lift=0.18, drop=0.06, bob=0.025, sway=0.006,
         lean=10, twist=7, tilt=1.5, spine_twist=6, spine_bow=4, heel=40, narrow=0.075, run=True)
    swing = math.cos(2 * math.pi * u)
    p.grip("Left", np.array([0.37, 1.33 + 0.015 * math.cos(4 * math.pi * u), 0.30 - 0.05 * swing]),
           (-0.02, 0.98, 0.18 + 0.04 * swing), ELBOW, HELD)
    p.turn("RightArm", rot(X, -24 * swing - 2) @ rot(Z, -10))
    p.turn("RightForeArm", rot(X, -48 - 16 * swing))
    cloth(p, lean=[20, 24, 26, 28], flow=4, arms=True)


def attack(p, u):
    # the staff out to his left (1), levelled at belt height with its head towards the party and the right arm flung
    # out (2, 3), raised again (4, 5), and out to his left as he stands (6)
    p.body(shift=curve(u, (0, (0, 0, 0)), (0.083, (0.03, -0.01, 0)), (0.25, (0.07, -0.07, 0.03)),
                       (0.42, (0.08, -0.07, 0.04)),
                       (0.58, (0.06, -0.05, 0.03)), (0.75, (0.03, -0.02, 0.01)), (1, (0, 0, 0))),
           twist=float(curve(u, (0, 0), (0.083, 6), (0.25, -4), (0.42, -3), (0.58, 0), (1, 0))),
           spine=curve(u, (0, (0, 0, 0)), (0.083, (-2, 4, 0)), (0.25, (7, -8, 0)), (0.42, (6, -7, 0)),
                       (0.58, (3, -2, 0)),
                       (0.75, (1, 0, 0)), (1, (0, 0, 0))),
           neck=curve(u, (0, (0, 0, 0)), (0.083, (0, -9, 0)), (0.25, (-6, 11, 0)), (0.42, (-5, 9, 0)),
                      (0.58, (-3, 2, 0)),
                      (0.75, (0, 0, 0)), (1, (0, 0, 0))))
    p.feet(u, {
        "Right": [(0, (0, 0, 0), 0, 0), (1, (0, 0, 0), 0, 0)],
        "Left": [(0, (0, 0, 0), 0, 0), (0.083, (-0.03, 0.02, 0.0), 14, 0), (0.22, (0.16, 0, 0.08), 0, 14),
                 (0.52, (0.16, 0, 0.08), 0, 14), (0.62, (0.10, 0.03, 0.05), 10, 8), (0.75, (0.03, 0.01, 0.01), 6, 3),
                 (0.88, (0, 0, 0), 0, 0), (1, (0, 0, 0), 0, 0)]})
    staff(p, u, [(0, GRIP, Y, None), (0.083, (0.53, 1.33, 0.25), (0, 0.985, 0.17), None),
                 (0.12, (0.50, 1.32, 0.26), (-0.03, 0.93, 0.36), None),
                 (0.25, (0.13, 1.14, 0.34), (-0.52, 0.03, 0.855), (0.8, -0.35, 0.4)),
                 (0.42, (0.18, 1.16, 0.36), (-0.42, 0.17, 0.89), (0.9, -0.4, 0.1)),
                 (0.58, (0.29, 1.21, 0.36), (-0.18, 0.50, 0.85), (0.78, -0.49, -0.39)),
                 (0.75, (0.35, 1.245, 0.34), (-0.04, 0.69, 0.72), None),
                 (0.917, (0.51, 1.29, 0.28), (0.04, 0.98, 0.18), None), (1, GRIP, Y, None)])
    free_arm(p, u, [(0, None, None), (0.083, (-0.30, -0.95, 0.05), (-0.05, -0.97, 0.25)),
                    (0.25, (-0.55, -0.83, 0.10), (-0.32, -0.92, 0.22)),
                    (0.42, (-0.54, -0.83, 0.10), (-0.30, -0.93, 0.22)),
                    (0.75, (-0.28, -0.96, 0.02), (-0.05, -0.95, 0.30)), (1, None, None)])
    cloth(p, lean=float(curve(u, (0, 0), (0.25, 5), (0.42, 3), (0.75, 1), (1, 0))),
          sway=float(curve(u, (0, 0), (0.17, -7), (0.60, -7), (0.78, 0), (1, 0))), arms=True)      # away from the staff


def flinch(p, u):
    # struck: his head turns away to his left and the free arm comes up across the face (1-3), then down across the
    # chest (4) to the ribs (5) and back (6); the staff leans out with its foot where it stood in front of him
    p.body(shift=curve(u, (0, (0, 0, 0)), (0.083, (0.01, -0.05, -0.02)), (0.25, (0.02, -0.08, -0.05)),
                       (0.42, (0.02, -0.07, -0.05)),
                       (0.58, (0.01, -0.045, -0.03)), (0.75, (0.0, -0.03, -0.01)), (0.917, (0, -0.01, 0)),
                       (1, (0, 0, 0))),
           twist=float(curve(u, (0, 0), (0.083, 8), (0.25, 12), (0.42, 12), (0.58, 8), (0.75, 4), (1, 0))),
           spine=curve(u, (0, (0, 0, 0)), (0.083, (-4, 6, -3)), (0.25, (-8, 8, -5)), (0.42, (-7, 8, -5)),
                       (0.58, (2, 6, -3)),
                       (0.75, (4, 3, -1)), (1, (0, 0, 0))),
           neck=curve(u, (0, (0, 0, 0)), (0.083, (4, 30, 0)), (0.25, (8, 26, 0)), (0.42, (8, 22, 0)),
                      (0.58, (6, 20, 0)),
                      (0.75, (2, 9, 0)), (1, (0, 0, 0))))
    p.feet(u, {side: [(0, (0, 0, 0), 0, 0)] for side in SIDES})
    rows = [(0, (0.527, 0, 0.247), 0.527, 0.247), (0.083, (0.10, 0.05, 0.43), 0.33, 0.35),
            (0.25, (-0.09, 0.07, 0.50), 0.30, 0.33),
            (0.42, (-0.13, 0.05, 0.50), 0.32, 0.34), (0.58, (-0.18, 0.0, 0.48), 0.34, 0.35),
            (0.75, (-0.19, 0.0, 0.43), 0.33, 0.33),
            (0.88, (0.30, 0.05, 0.33), 0.33, 0.31), (1, (0.527, 0, 0.247), 0.527, 0.247)]
    staff(p, u, [(t, *leaning(np.array(foot), x, z), None) for t, foot, x, z in rows])
    free_arm(p, u, [(0, None, None), (0.083, (-0.15, -0.02, 0.98), (0.93, 0.36, 0.10)),
                    (0.25, (-0.10, 0.28, 0.95), (0.70, 0.70, 0.12)),
                    (0.42, (-0.10, 0.22, 0.97), (0.70, 0.68, 0.20)), (0.58, (-0.20, -0.25, 0.95), (0.90, 0.0, 0.40)),
                    (0.75, (-0.20, -0.80, 0.55), (0.35, -0.15, 0.90)),
                    (0.917, (-0.10, -0.98, 0.10), (0.05, -0.75, 0.65)), (1, None, None)])
    cloth(p, lean=float(curve(u, (0, 0), (0.25, 4), (0.58, 0), (1, 0))))


def fidget(p, u):
    # the sprite's six frames are the stance with hardly a pixel's change: a breath, and the weight shifting
    k = math.sin(math.pi * u) ** 2
    s = math.sin(2 * math.pi * u)
    p.body(shift=(0.006 * k, -0.003 * k, 0), spine=(-1.6 * k, 1.5 * s * k, 0), neck=(1.5 * k, 5 * s * k, 0))
    p.feet(u, {side: [(0, (0, 0, 0), 0, 0)] for side in SIDES})
    p.grip("Left", *leaning(FOOT, GRIP[0] + 0.004 * k, GRIP[2] - 0.004 * k), ELBOW, HELD)
    p.turn("RightArm", rot(Z, -1.6 * k))
    p.turn("RightForeArm", rot(X, -3 * k))
    p.turn("RightHand", rot(X, -4 * k))
    cloth(p, lean=0.8 * k)


def death(p, u):
    # struck but standing (1), the right foot off the ground behind him (2), tipping over to his left (3), sinking on
    # to his knees (4), falling on his face (5); dead on his belly, head towards the party, the staff's arm out
    lying = float(curve(u, (0, 0), (0.60, 0), (0.92, 1), (1, 1)))
    p.body(shift=curve(u, (0, (0, 0, 0)), (0.10, (0, -0.01, 0)), (0.30, (0.0, -0.03, 0.0)),
                       (0.50, (0.015, -0.05, 0.04)),
                       (0.70, (0.03, -0.36, 0.12)), (0.88, (0.03, -0.64, 0.27)), (0.97, (0, -0.83, 0.35)),
                       (1, (0, -0.83, 0.35))),
           bow=float(curve(u, (0, 0), (0.30, 3), (0.50, 8), (0.70, 28), (0.88, 70), (0.97, 90), (1, 90))),
           tilt=float(curve(u, (0, 0), (0.10, -2), (0.30, -10), (0.50, -30), (0.70, -28), (0.88, -8), (0.97, 0),
                            (1, 0))),
           spine=curve(u, (0, (0, 0, 0)), (0.10, (4, 6, 0)), (0.30, (8, 8, -4)), (0.50, (8, 6, -4)), (0.70, (16, 0, 0)),
                       (0.88, (8, 0, 0)), (0.97, (0, 0, 0)), (1, (0, 0, 0))),
           neck=curve(u, (0, (0, 0, 0)), (0.10, (2, 6, 0)), (0.30, (-4, 6, 0)), (0.50, (-8, 0, 0)), (0.70, (-22, 0, 0)),
                      (0.88, (-16, 16, 0)), (0.97, (-6, 40, 0)), (1, (-6, 40, 0))))
    rest = {s: (REST[s + "Leg"] - REST[s + "UpLeg"], REST[s + "Foot"] - REST[s + "Leg"], Z, Y) for s in SIDES}
    flat = (0, -0.35, -0.94), (0, -0.94, 0.35)                      # the foot of the dead: toes behind, sole up
    legs = {
        "Left": [(0, *rest["Left"]), (0.10, *rest["Left"]),
                 (0.30, (-0.02, -0.99, 0.06), (-0.03, -0.99, -0.12), (0.05, 0, 1), Y),
                 (0.50, (-0.26, -0.94, 0.20), (-0.25, -0.95, -0.18), (0.0, -0.1, 1), (-0.1, 1, 0.1)),
                 (0.70, (-0.05, -0.62, 0.78), (-0.10, -0.72, -0.68), (0, -0.75, 0.66), (0, 0.66, 0.75)),
                 (0.88, (0.08, -0.68, -0.30), (0.05, -0.12, -0.99), *flat),
                 (0.97, (0.10, 0.05, -1), (0.08, -0.15, -1), *flat),
                 (1, (0.10, 0.05, -1), (0.08, -0.15, -1), *flat)],
        "Right": [(0, *rest["Right"]),
                  (0.10, (-0.12, -0.99, 0.05), (-0.06, -0.96, -0.25), (0, -0.25, 0.97), (0, 0.97, 0.25)),
                  (0.30, (-0.10, -0.97, 0.15), (-0.08, -0.55, -0.83), (-0.1, -0.85, 0.5), (0, 0.5, 0.85)),
                  (0.50, (-0.50, -0.80, 0.30), (-0.38, -0.60, -0.70), (-0.2, -0.8, 0.5), (0, 0.5, 0.8)),
                  (0.70, (-0.30, -0.80, 0.50), (-0.15, -0.35, -0.92), (0, -0.95, -0.2), (0, -0.2, 0.95)),
                  (0.88, (-0.15, -0.70, 0.05), (-0.05, -0.10, -0.99), *flat),
                  (0.97, (-0.12, 0.05, -1), (-0.10, -0.15, -1), *flat),
                  (1, (-0.12, 0.05, -1), (-0.10, -0.15, -1), *flat)]}
    for s, rows in legs.items():
        thigh, shin, toes, top = (through(u, [(r[0], unit(r[k])) for r in rows]) for k in (1, 2, 3, 4))
        p.point(s + "UpLeg", s + "Leg", thigh)
        p.point(s + "Leg", s + "Foot", shin)
        p.hold(s + "Foot", frame(toes, top) @ frame(Z, Y).T)
    staff(p, u, [(0, GRIP, Y, None), (0.10, (0.36, 1.33, 0.25), (-0.10, 0.99, 0), None),
                 (0.30, (0.32, 1.28, 0.25), (0.12, 0.99, 0), None),
                 (0.50, (0.42, 1.22, 0.24), (0.46, 0.87, 0.12), None),
                 (0.70, (0.50, 0.90, 0.40), (0.22, 0.72, 0.66), None),
                 (0.88, (0.47, 0.42, 0.75), (0.12, 0.30, 0.95), (0.3, 0.5, -0.8)),
                 (0.97, (0.47, 0.05, 0.95), (0.08, 0.02, 1), (0.3, 0.6, -0.7)),
                 (1, (0.47, 0.05, 0.95), (0.08, 0.02, 1), (0.3, 0.6, -0.7))])
    dead = (-0.85, -0.05, 0.25), (-0.55, -0.08, 0.83)
    free_arm(p, u, [(0, None, None), (0.10, (-0.35, -0.90, 0.20), (0.60, -0.30, 0.70)),
                    (0.30, (-0.45, -0.85, 0.25), (0.45, -0.35, 0.80)),
                    (0.50, (-0.70, -0.65, 0.25), (-0.30, -0.45, 0.80)),
                    (0.70, (-0.80, -0.50, 0.30), (-0.50, -0.50, 0.70)),
                    (0.88, (-0.86, -0.30, 0.35), (-0.50, -0.45, 0.74)), (0.97, *dead), (1, *dead)])
    cloth(p, lean=float(curve(u, (0, 0), (0.30, 6), (0.50, 14), (0.70, 20), (0.95, 0), (1, 0))),
          sway=float(curve(u, (0, 0), (0.30, -6), (0.50, -22), (0.70, -12), (0.95, 0), (1, 0))), lying=lying)


CLIPS = {"walking": (WALK, walking), "running": (RUN, running), "attack": (0.75, attack), "flinch": (0.75, flinch),
         "fidget": (0.75, fidget), "death": (0.625, death)}
SETTLE = {"walking", "death"}
