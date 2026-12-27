"""The Lich (Lich: Lich, Greater Lich, Power Lich), rigged by hand for build.py.

He is a skeleton in a cuirass, so nothing on him bends but the cuirass's waist, the neck, the boots and the loincloth:
sort() tells his bones apart, skin() cuts them where they meet, and each moves as one stiff piece. His head and his
crown come off as he dies.
"""
import math

import numpy as np

from limbs import Surface
from posing import SIDES, X, Y, Z, about, angle, curve, frame, gait, rot, smooth, through, unit

JOINTS = {          # read off orthographic renders of the model with a 5 cm grid
    "Hips": (0, 1.03, -0.02), "Spine": (0, 1.12, -0.02), "Spine1": (0, 1.19, -0.02), "Spine2": (0, 1.27, -0.03),
    "Neck": (0, 1.50, -0.045), "Head": (0, 1.622, -0.045), "HeadTop": (0, 1.80, -0.02),
    "LeftShoulder": (0.06, 1.48, -0.045), "LeftArm": (0.185, 1.455, -0.045), "LeftForeArm": (0.252, 1.163, -0.056),
    "LeftHand": (0.2545, 0.905, 0.030), "LeftHandEnd": (0.242, 0.69, 0.045),
    "RightShoulder": (-0.06, 1.48, -0.045), "RightArm": (-0.185, 1.455, -0.045),
    "RightForeArm": (-0.252, 1.163, -0.056),
    "RightHand": (-0.262, 0.933, 0.075), "RightHandEnd": (-0.265, 0.73, 0.14),
    "LeftUpLeg": (0.075, 0.995, -0.035), "LeftLeg": (0.10, 0.55, -0.035), "LeftFoot": (0.10, 0.125, -0.065),
    "LeftToeBase": (0.15, 0.03, 0.07), "LeftToeEnd": (0.19, 0.025, 0.165),
    "RightUpLeg": (-0.075, 0.995, -0.035), "RightLeg": (-0.10, 0.55, -0.035), "RightFoot": (-0.10, 0.125, -0.065),
    "RightToeBase": (-0.15, 0.03, 0.07), "RightToeEnd": (-0.19, 0.025, 0.165),
    "Crown": (0, 1.73, 0.0), "CrownTop": (0, 1.88, 0.0),
}
CLOTH = {           # its two chains of bones: how far out from the middle, and the (y, z) of the joints, belt first
    "Front": (0.045, [(0.985, 0.052), (0.86, 0.055), (0.70, 0.058)]),
    "Back": (0.045, [(0.985, -0.105), (0.84, -0.110), (0.67, -0.101)]),
}
EXTRA_BONES, CHAINS = [("Crown", "Crown", "CrownTop", "Head")], {}
for _cloth, (_out, _line) in CLOTH.items():
    for _s, _sign in SIDES.items():
        _names = [f"{_s}{_cloth}{k or ''}" for k in range(len(_line))]
        JOINTS |= {n: (_sign * _out, y, z) for n, (y, z) in zip(_names, _line)}
        EXTRA_BONES += [(a, a, b, up) for a, b, up in zip(_names, _names[1:], ["Hips", *_names])]
        CHAINS[_s, _cloth] = _names[:-1]
REST = {k: np.array(v, float) for k, v in JOINTS.items()}


# ------------------------------------------------------------------ the skin

def sort(s):
    """Which piece each vertex belongs to, as {name: which}. Each piece is sure of the skin that lies well inside it,
    and the rest goes to the piece it is nearest to along the surface."""
    x, y, z = s.at.T
    out, light, saturation = np.abs(x), s.colour.mean(1), s.saturation
    bone = (light > 150) & (saturation < 0.38)
    cloth = (saturation > 0.42) & (light > 80) & (light < 160)
    tan = cloth & (s.colour[:, 1] > 0.72 * s.colour[:, 0])      # what is not rust on the cuirass
    between = lambda low, high: (y > low) & (y < high)
    sure = {}

    # the crown's band stands round the dome of the skull, bone inside gold
    band = np.interp(z, [-0.11, 0.05, 0.07, 0.105], [1.701, 1.711, 1.705, 1.680])        # its lower edge
    around = np.hypot(x, z + 0.01)
    sure["crown"] = (y > band + 0.006) & (around > 0.083) | (y > 1.80)
    sure["skull"] = between(1.66, 1.80) & (y < band - 0.004) | between(1.55, 1.66) & (z > 0.01) | (
        between(1.74, 1.797) & (around < 0.072))
    sure["neck"] = between(1.50, 1.605) & (out < 0.05) & (z < -0.012) & bone

    # the black flaps over the shoulders are the cuirass's; the tan sleeves come out from under them
    rim = np.interp(y, [1.29, 1.545], [0.155, 0.245])           # how far out a flap's edge is
    sure["trunk"] = between(1.03, 1.52) & (out < 0.12) & ~((y > 1.49) & bone) | (
        (light < 75) & (y > 1.27) & (out < rim + 0.02) & ~cloth)
    for side, sign in SIDES.items():
        own = sign * x > 0
        sure[side + "Arm"] = own & (tan & (out > 0.135) & between(1.2, 1.5) | (
            bone & (out > 0.19) & between(1.175, 1.30)))
        elbow, wrist = (np.array(JOINTS[side + b]) for b in ("ForeArm", "Hand"))
        along = (s.at - elbow) @ unit(wrist - elbow) / np.linalg.norm(wrist - elbow)
        by_it = own & (out > 0.19) & (y < 1.145)
        sure[side + "ForeArm"] = by_it & (along < 1.0) | by_it & (along < 1.05) & (saturation < 0.2)
        sure[side + "Hand"] = by_it & (along > 1.05) & (saturation > 0.25) & (y > 0.6)
        knee = (np.abs(out - 0.107) < 0.027) & between(0.508, 0.55) & (z > -0.013)          # the kneecap
        sure[side + "UpLeg"] = own & (bone & (out > 0.09) & (out < 0.19) & between(0.565, 0.97) & (z < 0.01) | (
            between(0.545, 0.60) | knee))
        sure[side + "Leg"] = own & (y < np.interp(z, [-0.06, -0.02], [0.522, 0.512])) & ~knee
    middle = (out < 0.12) & cloth & (y < 1.0) & (y > 0.60)
    sure["front"], sure["back"] = middle & (z > 0.015), middle & (z < -0.085)
    surface, every = Surface(s.at, s.edges), np.ones(len(x), bool)
    far = [surface.distance(np.flatnonzero(where), every) for where in sure.values()]
    nearest = np.stack(far).argmin(0)
    return {name: nearest == k for k, name in enumerate(sure)}


def skin(s):
    x, y, z = s.at.T
    out, piece = np.abs(x), sort(s)
    s.weights[:] = 0
    for name, bone in {"crown": "Crown", "skull": "Head", "neck": "Spine2", "trunk": "Hips", "front": "Hips",
                       "back": "Hips"}.items():
        s.give(piece[name], bone)
    for side, sign in SIDES.items():
        for bone in ("Arm", "ForeArm", "Hand", "UpLeg", "Leg"):
            s.give(piece[side + bone], side + bone)
        leg = piece[side + "Leg"] & (y < 0.30)
        s.give(leg, side + "Foot", s.past(side + "Foot", side + "Leg", side + "ToeBase", 0.09))
        s.give(leg, side + "ToeBase", s.past(side + "ToeBase", side + "Foot", side + "ToeEnd", 0.06))

    # the belt is stiff, and so is the chest; the cuirass bends between them, the neck out of its collar, and the flap
    # over a shoulder gives way to the arm under it
    belt = 1.13 + 0.03 * smooth((z - 0.07) / 0.02)              # its buckle stands up before the belly
    for bone, height in (("Spine", 0), ("Spine1", 0.05), ("Spine2", 0.10)):
        s.give(piece["trunk"], bone, smooth((y - belt - height) / 0.06))
    column = piece["neck"] | piece["trunk"] & (y > 1.46) & (out < 0.045) & (s.saturation > 0.2)
    s.give(column, "Neck", smooth((y - 1.49) / 0.09))
    for side, sign in SIDES.items():
        flap = piece["trunk"] & (sign * x > 0) & (y > 1.25)
        s.give(flap, side + "Shoulder", smooth((out - 0.165) / 0.06))

    # the loincloth hangs on four chains of bones, the left ones handing over to the right ones in the middle
    left = smooth(0.5 + x / 0.08)
    for cloth in CLOTH:
        pairs = list(zip(CHAINS["Left", cloth], CHAINS["Right", cloth]))
        for (a, _), top in zip(pairs, (0.975, REST["Left" + cloth + "1"][1])):
            s.give(piece[cloth.lower()], a, smooth(0.5 + (top - y) / 0.05))
        for a, b in pairs:
            s.hand_over(a, b, 1 - left)

    # cut where bone meets bone, and the crown from the skull. It is a band round the dome, whose front is one with it:
    # that front goes too, and the wall between the two rings left in the skull is his forehead
    fused = piece["skull"] & (y > 1.735) & (z > 0.02)
    s.part(piece["crown"] | fused, piece["skull"], bare=piece["crown"], wall=piece["skull"])
    s.part(piece["skull"], piece["neck"])
    body = piece["trunk"] | piece["front"] | piece["back"]
    light = s.colour.mean(1)
    bone = (light > 170) & (s.saturation < 0.35)
    tan = (s.colour[:, 1] > 0.72 * s.colour[:, 0]) & (s.saturation > 0.42) & (light > 100)
    inside = (out < 0.05) & (np.abs(y - 1.006) < 0.007) & (np.abs(z + 0.022) < 0.06)        # of the belt, seen from below
    hem = np.interp(z, [-0.12, -0.05], [1.33, 1.30])            # of the flap over a shoulder
    for side in SIDES:
        for a, b, swell in (("Arm", "ForeArm", 0.015), ("ForeArm", "Hand", 0), ("UpLeg", "Leg", 0.025)):
            s.part(piece[side + a], piece[side + b], swell=swell, like=bone if swell else None)
        # an arm hole is black under the flap, and grey as the cuirass below it
        for where, own in ((y > hem, light < 40), (y <= hem, (light > 70) & (s.saturation < 0.2) & (y > 1.2))):
            s.part(piece[side + "Arm"] & where, piece["trunk"], like=piece[side + "Arm"] & tan | piece["trunk"] & own)
        s.part(piece[side + "UpLeg"], body, like=body & inside | piece[side + "UpLeg"] & bone)


# ------------------------------------------------------------------ what the clips share

AT_REST = {s: (REST[s + "ForeArm"] - REST[s + "Arm"], REST[s + "Hand"] - REST[s + "ForeArm"], sign * X,
               REST[s + "HandEnd"] - REST[s + "Hand"], -sign * X) for s, sign in SIDES.items()}


def arms(p, u, table):
    """table: side -> [(share, the way of the upper arm, of the forearm, of the bracer's red mark, of the fingers, of
    the palm)] in the world; None is as he stands."""
    for s, rows in table.items():
        upper, fore, mark, fingers, palm = (
            through(u, [(r[0], unit(AT_REST[s][k] if len(r) < 3 or r[k + 1] is None else r[k + 1])) for r in rows])
            for k in range(5))
        p.arm(s, upper, fore, mark, AT_REST[s][2])
        p.hold(s + "Hand", frame(fingers, palm) @ frame(*AT_REST[s][3:]).T)


def mirrored(way):
    return None if way is None else (-way[0], *way[1:])


def ankles(p, u, table):
    """table: side -> [(share, how far the ankle is from its rest place, pitch, yaw)], as Pose.leg has them."""
    for s, rows in table.items():
        off, pitch, yaw = (through(u, [(r[0], r[k]) for r in rows]) for k in (1, 2, 3))
        p.leg(s, REST[s + "Foot"] + off, pitch=float(pitch), yaw=float(yaw))


TORN = 12       # so many degrees one half of the loincloth may lag behind the other: it is narrow, and one piece


def loincloth(p, lean=0.0, lying=0.0, flung=0.0, limp=0.0):
    """Hang it over the thighs. lying (0 to 1): how far it lies along his body instead, as he falls head first and on
    his back; flung (0 to 1): how far its front stands up from there; limp (0 to 1): how far it has sunk between his
    legs."""
    balls = p.balls(*[(s + "Leg", s + "Foot", 0.040, 0.055) for s in SIDES],
                    skins=[(s + "UpLeg", 0.014, 160) for s in SIDES])
    aside = np.abs((balls[0] - p.joint("Hips")) @ p.R("Hips")[:, 0])
    legs = [a[aside < 0.075] for a in balls]        # a thigh farther out passes beside it
    for cloth, side in ("Front", -1), ("Back", 1):
        chains = [CHAINS[s, cloth] for s in SIDES]
        for bones in chains:
            p.drape(bones, legs, side=side, lean=-side * lean, clear=0.0)
        out = np.array([p.hung[tuple(bones)][2] for bones in chains])
        out = np.maximum(out, out.max(0) - TORN) * (1 - lying)
        if cloth == "Front":
            out += np.array([45, 55]) * flung + np.array([-20, -45]) * limp
        for bones, own in zip(chains, out):
            p.hang(bones, side, 0.0, own)


# ------------------------------------------------------------------ the clips
# A sprite frame of six lasts a sixth of the clip; its pose is met in the middle of it: 0.08, 0.25, 0.42, ...

METRE = 1.903 / 1.995   # model units in a metre: the viewer draws him 2.00 m tall
WALK, RUN = 0.75, 0.5625            # seconds: the sprite's walk; the run is the viewer's own
WALK_SPEED, RUN_SPEED = 1.4, 4.0    # metres a second these cover in the viewer (creatures.gd): the walk is fitted
                                    # to each tier's speed, the run is not and runs true for the middle one


def walking(p, u):
    u = (u + 0.75) % 1      # the sprite's left foot lands on its second frame
    duty = 0.62
    gait(p, u, stride=WALK_SPEED * METRE * WALK, duty=duty, lift=0.09, drop=0.035, bob=0.014, sway=0.012, lean=2,
         twist=5, tilt=1.5, spine_twist=5, heel=34, narrow=0.015)
    for s in SIDES:         # his shin flies up behind him, level, before the leg comes forward
        k = ((u + (0.0 if s == "Left" else 0.5)) % 1.0 - duty) / (1 - duty)
        if k > 0:
            kick = float(curve(k, (0, 0), (0.18, 1), (0.52, 0.12), (0.70, 0), (1, 0)))
            foot, turned = p.joint(s + "Foot"), p.R(s + "Foot")
            p.leg(s, foot + kick * np.array([0, 0.19, -0.10]))
            p.hold(s + "Foot", turned @ rot(X, 36 * kick))
    swing = math.cos(2 * math.pi * u)
    for s, sign in SIDES.items():
        p.turn(s + "Arm", rot(X, 12 * sign * swing - 3) @ rot(Z, 3 * sign))
        p.turn(s + "ForeArm", rot(X, 4 - 5 * sign * swing))
    loincloth(p, lean=2)


def running(p, u):
    # the sprite has one walk for both; this is that carriage at speed
    u = (u + 0.75) % 1
    gait(p, u, stride=RUN_SPEED * METRE * RUN, duty=0.34, ahead=0.42, lift=0.22, drop=0.06, bob=0.028, sway=0.006,
         lean=10, twist=8, tilt=1.5, spine_twist=8, spine_bow=4, heel=42, narrow=0.025, run=True)
    swing = math.cos(2 * math.pi * u)
    for s, sign in SIDES.items():
        p.turn(s + "Arm", rot(X, 32 * sign * swing + 4) @ rot(Z, 7 * sign))
        p.turn(s + "ForeArm", rot(X, -48 + 16 * sign * swing))
    loincloth(p, lean=8)


def attack(p, u):
    # the forearms come forward (1), the hands meet before the chest (2, 3), rise to the throat with the fingers up (4),
    # and stand beside the head, palms to the party, as the spell leaves (5); on their way down (6)
    k = float(curve(u, (0, 0), (0.42, -1), (0.75, 1), (1, 0)))
    p.body(spine=(-2 * k, 0, 0), neck=(2 * k, 0, 0))
    p.feet(u, {s: [(0, (0, 0, 0), 0, 0)] for s in SIDES})
    right = [(0, None),
             (0.083, (-0.10, -0.30, 0.03), (-0.01, -0.14, 0.23), (-0.95, 0.1, 0.1), (-0.05, -0.75, 0.60), (0.95, 0, 0.2)),
             (0.25, (-0.03, -0.22, 0.20), (0.13, 0.08, 0.22), (-0.85, 0.1, 0.5), (0.18, 0.35, 0.90), (0.90, 0.25, -0.35)),
             (0.42, (-0.03, -0.21, 0.21), (0.09, 0.09, 0.24), (-0.90, 0.1, 0.4), (0.12, 0.50, 0.85), (0.93, 0.1, -0.30)),
             (0.58, (-0.06, -0.18, 0.24), (0.12, 0.12, 0.20), (-0.75, 0.6, 0.3), (0.05, 0.97, 0.20), (0.75, -0.1, 0.60)),
             (0.75, (-0.11, -0.04, 0.29), (0.09, 0.12, 0.22), (-0.80, 0.5, 0.3), (0.05, 0.99, -0.05), (0.15, 0.05, 1)),
             (0.917, (-0.10, -0.29, 0.06), (0.10, -0.12, 0.215), (-0.80, -0.1, 0.5), (0.80, -0.10, 0.45), (0.1, -0.9, 0.0)),
             (1, None)]
    left = [(t, *map(mirrored, ways)) for t, *ways in right]
    left[-2] = (0.917, (0.10, -0.29, 0.06), (-0.02, -0.21, 0.17), (0.95, 0, 0.2), (0.30, -0.70, 0.55), (-0.6, -0.6, -0.3))
    arms(p, u, {"Right": right, "Left": left})
    loincloth(p)


FLUNG = {       # his arms as he is struck and as he starts to fall: the left one before his jaw, his face, over the crown
    ("Left", "first"): ((0.05, -0.30, 0.04), (-0.02, -0.05, 0.265), (0.95, 0, 0.1), (-0.10, -0.55, 0.80), (-0.9, 0.2, 0)),
    ("Left", "near"): (
        (0.095, -0.04, 0.294), (-0.06, 0.14, 0.225), (0.80, 0.3, 0.5), (-0.50, 0.55, -0.40), (-0.6, -0.1, -0.8)),
    ("Left", "face"): (
        (0.095, 0.07, 0.29), (-0.16, 0.20, 0.08), (0.65, 0.4, 0.6), (-0.80, 0.55, 0.15), (-0.2, -0.3, -0.9)),
    ("Left", "over"): (
        (0.085, 0.20, 0.225), (-0.17, 0.20, 0.06), (0.60, 0.5, 0.6), (-0.85, 0.50, 0.15), (-0.2, -0.4, -0.9)),
    ("Right", "first"): (
        (-0.07, -0.30, -0.04), (-0.06, -0.17, 0.20), (-0.9, 0.2, -0.2), (-0.20, -0.85, 0.40), (0.7, -0.1, 0.5)),
    ("Right", "near"): (
        (-0.125, -0.23, -0.17), (-0.14, -0.02, 0.23), (-0.8, 0.4, -0.4), (-0.85, -0.15, 0.50), (0.2, -0.6, 0.7)),
    ("Right", "face"): (
        (-0.135, -0.20, -0.197), (-0.15, 0.05, 0.22), (-0.8, 0.4, -0.4), (-0.90, 0.10, 0.40), (0.2, -0.5, 0.8)),
    ("Right", "over"): (
        (-0.185, -0.14, -0.20), (-0.15, 0.13, 0.187), (-0.7, 0.6, -0.3), (-0.85, 0.30, 0.40), (0.2, -0.5, 0.8)),
}


def flinch(p, u):
    # struck: the left hand flies up before his face (2) and over the crown (3), the right one out behind him, the head
    # turns to his left and the left leg kicks out; it all sinks again (4, 5) and he stands (6)
    p.body(shift=curve(u, (0, (0, 0, 0)), (0.083, (0.01, 0, 0)), (0.25, (0.05, -0.004, -0.02)),
                       (0.42, (0.05, -0.004, -0.03)), (0.58, (0.05, -0.004, -0.025)), (0.75, (0.045, -0.004, -0.015)),
                       (0.917, (0.01, 0, 0)), (1, (0, 0, 0))),
           spine=curve(u, (0, (0, 0, 0)), (0.25, (-6, 5, 0)), (0.42, (-9, 6, 0)), (0.75, (-4, 5, 0)), (1, (0, 0, 0))),
           neck=curve(u, (0, (0, 0, 0)), (0.083, (0, 6, 0)), (0.25, (0, 46, 0)), (0.42, (-12, 48, 0)), (0.58, (-6, 46, 0)),
                      (0.75, (-2, 34, 0)), (0.917, (0, 6, 0)), (1, (0, 0, 0))))
    ankles(p, u, {
        "Right": [(0, (0, 0, 0), 0, 0)],
        "Left": [(0, (0, 0, 0), 0, 0), (0.083, (0.03, 0.04, 0.10), -4, 6), (0.25, (0.185, 0.275, 0.60), -27, 32),
                 (0.42, (0.215, 0.395, 0.66), -27, 34), (0.58, (0.20, 0.335, 0.64), -27, 34),
                 (0.75, (0.14, 0.175, 0.50), -24, 30), (0.917, (0.02, 0.03, 0.10), -8, 8), (1, (0, 0, 0), 0, 0)]})
    arms(p, u, {s: [(0, None), (0.083, *FLUNG[s, "first"]), (0.25, *FLUNG[s, "face"]), (0.42, *FLUNG[s, "over"]),
                    (0.58, *FLUNG[s, "over"]), (0.75, *FLUNG[s, "near"]), (0.917, *FLUNG[s, "first"]), (1, None)]
                for s in SIDES})
    loincloth(p)


def fidget(p, u):
    # the sprite's six frames are the stance with hardly a pixel's change: a breath, and the weight shifting
    k, s = math.sin(math.pi * u) ** 2, math.sin(2 * math.pi * u)
    p.body(shift=(0.006 * k, -0.003 * k, 0), spine=(-1.6 * k, 1.5 * s * k, 0), neck=(1.5 * k, 5 * s * k, 0))
    p.feet(u, {side: [(0, (0, 0, 0), 0, 0)] for side in SIDES})
    for side, sign in SIDES.items():
        p.turn(side + "Arm", rot(Z, 1.6 * sign * k))
        p.turn(side + "ForeArm", rot(X, -3 * k))
        p.turn(side + "Hand", rot(X, -5 * k))
    loincloth(p)


def loose(p, bone, middle, at, turned, share):
    """Take a bone out of its parent's hands: `share` of the way from where that carries it to where its rest place
    `middle` is at `at` and it is turned by `turned`, in the world."""
    carried = p.world(bone)
    between = carried[:3, :3].T @ turned
    far = angle(between)
    v = np.array([between[2, 1] - between[1, 2], between[0, 2] - between[2, 0], between[1, 0] - between[0, 1]])
    R = carried[:3, :3] @ (rot(v, far * share) if np.linalg.norm(v) > 1e-9 else np.eye(3))
    place = carried[:3, :3] @ middle + carried[:3, 3]
    p.local[bone] = np.linalg.inv(p.world(p.sk.parent[bone])) @ about(R, middle, place + share * (at - place) - middle)


SKULL, CROWN = np.array([0, 1.66, 0.0]), np.array([0, 1.77, 0.0])       # their middles


def death(p, u):
    # flung up like the flinch (1), off the ground on his way backwards while the crown jumps off (2), then the head too
    # (3), both tumbling over him; the legs up (4), down on his shoulders (5); dead on his back, the feet to the party,
    # the left knee up, and head and crown upright behind him
    p.body(shift=curve(u, (0, (0, 0, 0)), (0.1, (0.05, 0, -0.03)), (0.3, (0.05, 0, -0.14)), (0.5, (0.04, 0, -0.26)),
                       (0.7, (0.02, 0, -0.34)), (0.9, (0, 0, -0.36)), (1, (0, 0, -0.36))),
           bow=float(curve(u, (0, 0), (0.1, -6), (0.3, -40), (0.5, -75), (0.7, -108), (0.9, -100), (1, -90))),
           spine=curve(u, (0, (0, 0, 0)), (0.1, (-6, 5, 0)), (0.3, (-4, 0, 0)), (0.7, (10, 0, 0)), (0.9, (14, 0, 0)),
                       (1, (0, 0, 0))),
           neck=curve(u, (0, (0, 0, 0)), (0.1, (0, 34, 0)), (0.3, (10, 40, 0)), (0.5, (0, 0, 0)), (1, (0, 0, 0))))
    rest = {s: (REST[s + "Leg"] - REST[s + "UpLeg"], REST[s + "Foot"] - REST[s + "Leg"], Z, Y) for s in SIDES}
    p.legs(u, {
        "Left": [(0, *rest["Left"]), (0.1, (0.07, -0.27, 0.35), (0.05, -0.38, 0.18), (0.45, 0.20, 0.85), (-0.1, 0.95, -0.2)),
                 (0.3, (0.30, -0.10, 0.93), (0.15, -0.60, 0.75), (0.45, 0.55, 0.70), (-0.15, 0.80, -0.60)),
                 (0.5, (0.40, 0.10, 0.90), (0.35, 0.05, 0.93), (0.20, 0.95, 0.10), (-0.2, 0.1, -0.95)),
                 (0.7, (0.15, 0.60, 0.79), (0.10, 0.85, 0.50), (0.05, 0.95, -0.25), (0, -0.25, -0.95)),
                 (0.9, (0.10, 0.80, 0.60), (0.05, 0.54, 0.84), (0.0, 0.95, 0.10), (0, 0.10, -0.95)),
                 (1, (0.10, 0.74, 0.66), (0.05, -0.80, 0.60), (0.10, -0.05, 1), (0, 1, 0.05))],
        "Right": [(0, *rest["Right"]), (0.1, *rest["Right"]),
                  (0.3, (-0.05, -0.64, 0.77), (0, -1, -0.05), (-0.10, -0.30, 0.95), (0, 0.95, 0.30)),
                  (0.5, (0, -0.40, 0.91), (0, -0.78, 0.60), (-0.05, 0.10, 1), (0, 1, -0.1)),
                  (0.7, (-0.05, 0.45, 0.89), (-0.05, 0.65, 0.75), (-0.10, 0.90, -0.30), (0, -0.3, -0.95)),
                  (0.9, (-0.05, 0.42, 0.90), (-0.07, 0.35, 0.93), (-0.15, 0.95, 0.10), (0, 0.1, -0.95)),
                  (1, (-0.22, 0.02, 0.97), (-0.20, -0.04, 0.98), (-0.25, 0.90, 0.25), (0, 0.25, -0.95))]})
    dead = {"Right": ((-0.33, -0.10, 0.94), (-0.46, -0.06, 0.88), (0, 1, 0), (-0.62, 0.0, 0.78), (0, 1, 0)),
            "Left": ((0.37, -0.10, 0.92), (0.45, -0.06, 0.88), (0, 1, 0), (0.45, -0.05, 0.90), (0, 1, 0))}
    arms(p, u, {
        "Left": [(0, None), (0.1, *FLUNG["Left", "near"]),
                 (0.3, (0.12, 0.20, 0.20), (-0.13, 0.20, 0.12), (0.7, 0.5, 0.5), (-0.75, 0.62, 0.20), (-0.2, -0.3, 0.9)),
                 (0.5, (0.10, 0.27, 0.10), (-0.17, 0.15, 0.15), (0.6, 0.7, 0.3), (-0.75, 0.55, 0.35), (-0.2, -0.4, 0.9)),
                 (0.7, (0.10, 0.98, 0.15), (-0.20, 0.95, 0.20), (0.9, 0.2, -0.3), (-0.45, 0.85, 0.20), (-0.2, 0, 0.95)),
                 (0.9, (0.55, 0.60, 0.55), (0.10, 0.95, 0.25), (0.9, -0.1, 0.4), (0.05, 0.98, 0.10), (0, -0.1, 1)),
                 (1, *dead["Left"])],
        "Right": [(0, None), (0.1, *FLUNG["Right", "near"]),
                  (0.3, (-0.20, -0.20, -0.10), (-0.16, 0.02, 0.20), (-0.4, 0.8, -0.4), (-0.95, 0.10, 0.30), (0.1, -0.4, 0.9)),
                  (0.5, (-0.27, -0.10, 0.02), (-0.18, 0.02, 0.20), (-0.4, 0.8, -0.4), (-0.95, 0.10, 0.30), (0.1, -0.3, 0.9)),
                  (0.7, (-0.95, 0.0, 0.25), (-0.80, 0.20, 0.55), (-0.2, 0.95, 0.0), (-0.92, 0.30, 0.25), (0.1, -0.2, 0.9)),
                  (0.9, (-0.70, 0.50, 0.30), (-0.45, 0.80, 0.35), (-0.8, 0.5, 0.0), (0.0, 0.98, 0.15), (0.1, -0.1, 1)),
                  (1, *dead["Right"])]})
    p.stand(*(b for b in p.sk.skin if b not in ("Head", "Crown", *sum(CHAINS.values(), []))))
    p.local["Hips"][1, 3] += float(curve(u, (0, 0), (0.1, 0), (0.3, 0.10), (0.5, 0.36), (0.7, 0.32), (0.9, 0.04),
                                         (0.97, 0), (1, 0)))
    if u > 0.2:
        back = float(curve(u, (0.2, 15), (0.3, 20), (0.5, 95), (0.7, 290), (0.9, 358), (0.98, 360), (1, 360)))
        aside = float(curve(u, (0.2, 40), (0.3, 40), (0.5, 0), (1, 0)))
        lean = float(curve(u, (0.2, 0), (0.7, 0), (0.9, -24), (0.98, 0), (1, 0)))
        at = curve(u, (0.2, (0.05, 1.66, -0.25)), (0.3, (0.04, 1.60, -0.42)), (0.5, (0.02, 1.37, -0.75)),
                   (0.7, (0, 1.10, -0.98)), (0.9, (0, 0.80, -1.08)), (0.98, (0, SKULL[1] - 1.546, -1.10)),
                   (1, (0, SKULL[1] - 1.546, -1.10)))
        loose(p, "Head", SKULL, at, rot(Z, lean) @ rot(Y, aside) @ rot(X, -back), float(smooth((u - 0.2) / 0.14)))
    if u > 0.12:
        back = float(curve(u, (0.12, 5), (0.3, 65), (0.5, 175), (0.7, 290), (0.9, 360), (1, 360)))
        lean = float(curve(u, (0.12, 0), (0.3, -10), (0.5, 8), (0.7, 35), (0.9, 5), (0.98, 0), (1, 0)))
        on = SKULL[1] - 1.546 + CROWN[1] - SKULL[1]             # on the skull again
        at = curve(u, (0.12, (0.05, 1.77, -0.05)), (0.3, (-0.04, 1.79, -0.47)), (0.5, (-0.02, 1.56, -0.92)),
                   (0.7, (-0.07, 1.28, -1.08)), (0.9, (-0.10, 1.04, -1.12)), (0.99, (0, on, -1.10)), (1, (0, on, -1.10)))
        loose(p, "Crown", CROWN, at, rot(Z, lean) @ rot(X, -back), float(smooth((u - 0.12) / 0.14)))
    loincloth(p, lying=float(curve(u, (0, 0), (0.4, 0), (0.7, 1), (1, 1))),
              flung=float(curve(u, (0, 0), (0.45, 0), (0.7, 1), (0.88, 0.8), (1, 0))),
              limp=float(curve(u, (0, 0), (0.75, 0), (1, 1))))


CLIPS = {"walking": (WALK, walking), "running": (RUN, running), "attack": (0.75, attack), "flinch": (0.75, flinch),
         "fidget": (0.75, fidget), "death": (0.625, death)}
SETTLE = {"walking"}
