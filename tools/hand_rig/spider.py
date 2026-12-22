"""The Spider (Spider, Giant Spider, Huge Spider), rigged by hand for build.py: a body that is not a humanoid.

Eight legs of three parts, two feelers and two fangs hang on the front of the body; the abdomen turns at the waist.
Left is the creature's own left, and the legs are numbered from the front.
"""
import functools
import math

import numpy as np

from posing import SIDES, X, Y, JointedLeg, Pose, about, crawl, curve, rot, smooth, turn

JOINTS = {      # the trunk, read off orthographic renders with a 5 cm grid; the limbs' joints are found (limbs.py)
    "Body": (0, 0.43, 0.04), "Head": (0, 0.43, 0.25), "Abdomen": (0, 0.52, -0.14), "AbdomenEnd": (0, 0.65, -0.60),
}
BONES = [("Body", "Body", "Head", None), ("Abdomen", "Abdomen", "AbdomenEnd", "Body")]
TRUNK = [((0, 0.43, 0.04), (0.22, 0.17, 0.25)), ((0, 0.62, -0.38), (0.19, 0.19, 0.26))]
BLEND = 0.05            # the way along the skin over which one bone hands over to the next

TIPS = {                # where each limb of the left side ends
    "Leg1": (0.53, 0.02, 0.59), "Leg2": (0.80, 0.02, 0.21), "Leg3": (0.95, 0.02, -0.33), "Leg4": (0.57, 0.01, -0.53),
    "Feeler": (0.27, 0.24, 0.46), "Fang": (0.035, 0.25, 0.35),
}
PARTS = {n: ("Femur", "Tibia", "Tarsus") if n[:3] == "Leg" else ("", "End") if n == "Feeler" else ("",) for n in TIPS}
LIMBS = {s + n: ((SIDES[s] * x, y, z), tuple(s + n + part for part in PARTS[n]), "Body")
         for s in SIDES for n, (x, y, z) in TIPS.items()}
LEGS = [n for n in LIMBS if "Leg" in n]


def skin(s):
    s.give(s.body.trunk, "Abdomen", smooth((-0.10 - s.at[:, 2]) / 0.08))
    s.soften(np.ones(len(s.at), bool), 3)


# ------------------------------------------------------------------ what the clips share

@functools.cache
def legs(skeleton):
    return {n: JointedLeg(skeleton, LIMBS[n][1]) for n in LEGS}


def body(p, shift=(0, 0, 0), bow=0.0, twist=0.0, tilt=0.0, abdomen=0.0):
    """Move the body, and turn it about its middle (posing.turn). abdomen: + raises it against the body."""
    p.local["Body"] = about(turn(bow, twist, tilt), p.sk.head["Body"], shift)
    p.turn("Abdomen", rot(X, abdomen))


def fangs(p, gape, lift=0.0):
    """Spread the fangs by so many degrees each, and swing them up towards what is before her."""
    for s, sign in SIDES.items():
        p.turn(s + "Fang", rot(Y, sign * gape) @ rot(X, -lift))


def feelers(p, lift, out=0.0, tips=0.0):
    """lift, out, tips: a number for both sides, or (left, right)."""
    for i, (s, sign) in enumerate(SIDES.items()):
        up, aside, end = (v[i] if np.ndim(v) else v for v in (lift, out, tips))
        p.turn(s + "Feeler", rot(Y, sign * aside) @ rot(X, -up))
        p.turn(s + "FeelerEnd", rot(X, -end))


def standing(p, moved=None, prefer=None):
    """The angles of the legs with every claw on its place of the rest pose, or `moved` {leg: (x, y, z)} away from it. A
    leg stays as it is as far as the body lets it, or near `prefer` {leg: angles}."""
    out = {}
    for n, leg in legs(p.sk).items():
        out[n] = p.planted(leg, leg.claw + (moved or {}).get(n, (0, 0, 0)), (prefer or {}).get(n, leg.REST))
    return out


def bend(p, angles):
    for n, a in angles.items():
        p.bend(legs(p.sk)[n], a)


# ------------------------------------------------------------------ the clips
# A sprite frame of six lasts a sixth of the clip; its pose is met in the middle of it: 0.08, 0.25, 0.42, ...

METRE = 0.81 / 0.864                # model units in a metre: the viewer draws the Giant Spider 0.86 m tall
WALK, RUN = 0.75, 0.375             # seconds: the sprite's walk; the run is the viewer's own
CYCLES = 2                          # of short steps in either clip: in one, legs beside each other would cross
WALK_SPEED, RUN_SPEED = 1.4, 5.6    # metres a second these cover in the viewer (creatures.gd), for the middle tier.
                                    # Her three tiers are 0.67, 0.86 and 1.06 m tall and one clip serves them all
# where in its cycle each leg is: neighbours take turns, and the two pairs of a set do not land at once
PHASE = {"LeftLeg1": 0.0, "RightLeg2": 0.12, "LeftLeg3": 0.0, "RightLeg4": 0.12,
         "RightLeg1": 0.5, "LeftLeg2": 0.62, "RightLeg3": 0.5, "LeftLeg4": 0.62}


def crawling(p, u, ground, duty, lift, splay=0.0):
    """ground: the way the clip covers, in model units."""
    out = {}
    for n, leg in legs(p.sk).items():
        ahead, up = crawl(CYCLES * u + PHASE[n], stride=ground / CYCLES, duty=duty, lift=lift)
        out[n] = p.planted(leg, (leg.claw[0] * (1 + splay), up, leg.claw[2] + ahead))
    bend(p, out)


def walking(p, u):
    a = 2 * math.pi * CYCLES * u
    body(p, shift=(0.006 * math.sin(a), 0.008 * math.cos(2 * a), 0), bow=0.8 * math.sin(2 * a), twist=1.5 * math.sin(a),
         tilt=1.2 * math.cos(a), abdomen=2.0 * math.sin(2 * a + 1))
    fangs(p, 0)
    feelers(p, (5 * math.sin(a), -5 * math.sin(a)))
    crawling(p, u, WALK_SPEED * METRE * WALK, 0.54, 0.09)


def running(p, u):
    a = 2 * math.pi * CYCLES * u
    body(p, shift=(0.005 * math.sin(a), -0.04 + 0.008 * math.cos(2 * a), 0), bow=1 * math.sin(2 * a), twist=2 * math.sin(a),
         tilt=1.5 * math.cos(a), abdomen=-4 + 3 * math.sin(2 * a + 1))
    fangs(p, 6)
    feelers(p, (8 + 6 * math.sin(a), 8 - 6 * math.sin(a)))
    crawling(p, u, RUN_SPEED * METRE * RUN, 0.38, 0.09, splay=0.04)


def attack(p, u):
    # she rises on her hind legs with the head dipped and the fangs parting (1, 2), then swings the head up and strikes
    # low and forward with the fangs flung wide and the feelers out (3, 4), closes them (5) and stands again (6)
    body(p, shift=curve(u, (0, (0, 0, 0)), (0.08, (0, 0.015, -0.01)), (0.25, (0, 0.035, -0.05)), (0.42, (0, 0.0, 0.03)),
                        (0.58, (0, -0.075, 0.13)), (0.75, (0, -0.05, 0.08)), (0.92, (0, 0, 0.01)), (1, (0, 0, 0))),
         bow=float(curve(u, (0, 0), (0.08, 5), (0.25, 11), (0.42, 1), (0.58, -17), (0.75, -11), (0.92, 1), (1, 0))),
         abdomen=float(curve(u, (0, 0), (0.25, 8), (0.58, -6), (0.75, -3), (1, 0))))
    fangs(p, float(curve(u, (0, 0), (0.08, 3), (0.25, 18), (0.42, 42), (0.58, 50), (0.75, 26), (0.92, 2), (1, 0))),
          float(curve(u, (0, 0), (0.25, 0), (0.58, 12), (0.75, 8), (1, 0))))
    out = float(curve(u, (0, 0), (0.25, 4), (0.42, 14), (0.58, 42), (0.75, 28), (0.92, 4), (1, 0)))
    feelers(p, lift=out * 0.7, out=out * 0.5)
    bend(p, standing(p))


# where the claws of the front pairs hang at the height of the flinch, read off the sprite's fourth frame, and how each
# leg is held for that: rolled, so that it bends towards the ground from a body that stands on end
FLUNG = {"LeftLeg1": ((0.81, 0.57, 0.345), (4, 7, 4, -2, 42)), "LeftLeg2": ((0.66, 0.10, -0.07), (-4, -13, 13, 5, 55)),
         "RightLeg1": ((-0.52, 0.52, 0.36), (-15, 30, -20, 0, 50)), "RightLeg2": ((-0.12, 0.30, 0.42), (0, 25, -20, 0, 35))}
# and how far the claws she stands on step from their places, (x, z), and how those legs are held: the abdomen comes down
# between the hind pair, and leans on the left one unless its knee keeps clear
BRACED = {"LeftLeg3": ((-0.08, 0.10), (0, 0, 0, 0, 0)), "LeftLeg4": ((0.30, 0.09), (0, 7, 4, 12, 12)),
          "RightLeg3": ((0.08, 0.10), (0, 0, 0, 0, 0)), "RightLeg4": ((-0.24, 0.06), (0, 0, 0, 0, 0))}


def flinch(p, u):
    # thrown up and back onto the two hind pairs, the head swung to her left and the belly bare, both front pairs flung
    # up with their claws hanging (1-4); then she comes down (5, 6)
    body(p, shift=curve(u, (0, (0, 0, 0)), (0.08, (0, 0.03, -0.03)), (0.25, (0, 0.05, -0.08)), (0.42, (0, 0.08, -0.10)),
                        (0.58, (0.02, 0.11, -0.10)), (0.75, (0, 0.07, -0.08)), (0.92, (0, 0.03, -0.02)), (1, (0, 0, 0))),
         bow=float(curve(u, (0, 0), (0.08, -16), (0.25, -38), (0.42, -56), (0.58, -72), (0.75, -50), (0.92, -12), (1, 0))),
         tilt=float(curve(u, (0, 0), (0.08, -2), (0.25, -10), (0.42, -20), (0.58, -28), (0.75, -20), (0.92, -2), (1, 0))),
         abdomen=float(curve(u, (0, 0), (0.25, 6), (0.58, 14), (0.92, 2), (1, 0))))
    fangs(p, float(curve(u, (0, 0), (0.25, 6), (0.58, 26), (0.75, 18), (1, 0))))
    k = float(curve(u, (0, 0), (0.08, 0.2), (0.25, 0.75), (0.42, 1), (0.75, 1), (0.92, 0.25), (1, 0)))
    feelers(p, lift=(8 * k, -3 * k), out=(30 * k, 0))
    moved = {n: (x * k, 0, z * k) for n, ((x, z), _) in BRACED.items()}
    prefer = {n: np.array(angles, float) * k for n, (_, angles) in BRACED.items()}
    sway = 0.03 * math.sin(2 * math.pi * 2 * u)
    for n, (claw, angles) in FLUNG.items():
        moved[n] = (np.array(claw) + [0, sway, 0] - legs(p.sk)[n].claw) * k
        prefer[n] = np.array(angles, float) * k
    bend(p, standing(p, moved, prefer))


def fidget(p, u):
    # nearly still: the fangs part and close again, a front claw is lifted and set down, a breath
    k = math.sin(math.pi * u) ** 2
    body(p, shift=(0, 0.004 * k, 0), abdomen=1.2 * k)
    fangs(p, 20 * k)
    feelers(p, (6 * math.sin(2 * math.pi * u), -6 * math.sin(2 * math.pi * u)))
    tap = float(smooth((u - 0.2) / 0.25) * smooth((0.85 - u) / 0.3))
    bend(p, standing(p, {"LeftLeg1": (0.03 * tap, 0.035 * tap, -0.02 * tap)}))


DEAD = {"Leg1": (0, 0, 2, -72, 0), "Leg2": (0, 0, -10, -58, 0), "Leg3": (0, 0, -8, -55, 0), "Leg4": (0, 0, -14, -60, 0)}
DEAD_BOW = -9           # her back slopes; this lays its front end down too
SUNK = 0.245            # how far the body sinks until it lies on the ground
# the sprite's five frames, and then she turns over, for which it has none: they are met a little early to give it time
SINKS, FALLS, KICKS, DRAWS, ROLLS = 0.09, 0.26, 0.44, 0.61, 0.76
# in the middle of the roll: how much of its reach from root to claw each leg keeps, (x, y, z), and how it is held. All
# legs alike would pass their knees through each other
GATHERED = {"Leg1": ((0.52, 0.43, 0.47), (0, 17, -56, -40, 0)), "Leg2": ((0.31, 0.50, 0.61), (0, 16, -38, -36, 0)),
            "Leg3": ((0.44, 0.43, 0.55), (0, 23, -51, -53, 0)), "Leg4": ((0.54, 0.58, 0.61), (0, 15, -52, -49, 0))}


@functools.cache
def on_her_back(skeleton):
    """The angles of her legs when she lies dead: on her back, every knee on the ground and the claws curled up."""
    p = Pose(skeleton)
    body(p, tilt=180, bow=DEAD_BOW)
    p.local["Body"][1, 3] -= p.lowest_skin("Body", "Abdomen")
    return {n: p.lying(leg, DEAD[n[-4:]]) for n, leg in legs(skeleton).items()}


@functools.cache
def gathered(skeleton):
    """Their angles in the middle of the roll: each claw drawn in on its own side, so that none meets another."""
    out = {}
    for n, leg in legs(skeleton).items():
        reach, angles = GATHERED[n[-4:]]
        out[n] = leg.reach(leg.joints[0] + (leg.claw - leg.joints[0]) * reach, angles)
    return out


def sunk(u):
    """How much of the way down to the ground her body is."""
    return float(curve(u, (0, 0), (SINKS, 0.12), (FALLS, 0.6), (KICKS, 1), (1, 1)))


def sinking(u):
    """How her body goes down, and lies until she turns over."""
    return {"shift": (0, -SUNK * sunk(u), 0),
            "bow": float(curve(u, (0, 0), (FALLS, 3), (KICKS, -3), (DRAWS, -6), (ROLLS, -5), (1, DEAD_BOW))),
            "tilt": float(curve(u, (0, 0), (FALLS, -4), (KICKS, -6), (DRAWS, 0), (1, 0))),
            "abdomen": float(curve(u, (0, 0), (KICKS, -8), (ROLLS, -12), (1, 0)))}


def death(p, u):
    # the legs give way (1, 2), the body lies on the ground with first one hind leg and then both thrown up beside it,
    # the claws hanging (3, 4), and the claws are drawn in (5). In the last frame, the dead one, she lies on her back with
    # the legs curled over her. No frame shows her turning over: she rolls between the fifth and that one
    over = (u - ROLLS) / (1 - ROLLS)
    lying = sinking(u)
    lying["tilt"] -= float(curve(over, (0, 0), (0.47, 90), (0.95, 180), (1, 180)))
    body(p, **lying)
    fangs(p, float(curve(u, (0, 0), (FALLS, 12), (DRAWS, 30), (ROLLS, 40), (1, 34))), float(curve(u, (0, 0), (KICKS, 16), (1, 10))))
    limp = float(curve(u, (0, 0), (SINKS, 24), (KICKS, 30), (ROLLS, 24), (1, 20)))
    feelers(p, lift=limp, out=limp * 0.2)
    drawn = float(curve(u, (0, 0), (KICKS, 0), (ROLLS, 1), (1, 1)))
    kick = {"RightLeg4": curve(u, (SINKS, 0), (FALLS, 1), (KICKS, 1), (DRAWS, 0.7), (ROLLS, 0.4)),
            "LeftLeg4": curve(u, (SINKS, 0), (FALLS, 0.3), (KICKS, 0.5), (DRAWS, 1), (ROLLS, 0.4))}
    down = p if u <= ROLLS else Pose(p.sk)      # the legs stand on the ground until she rolls, and then go with her
    if down is not p:
        body(down, **sinking(ROLLS))
    moved, prefer = {}, {}
    for n, leg in legs(p.sk).items():
        k = float(kick.get(n, 0))
        moved[n] = (leg.joints[0] - leg.claw) * [1, 0, 1] * max(0.22 * drawn, 0.30 * k) + [0, 0.17 * k, 0]
        flat = sunk(u) * (1 - k)
        prefer[n] = (np.array([0, 0, -10, -35, 0]) * drawn + np.array([0, 20, 40, -80, 0]) * k
                     + np.array([0, -18, 22, -22, 0]) * flat)
    out = standing(down, moved, prefer)
    turning, laid = float(curve(over, (0, 0), (0.43, 1), (1, 1))), float(curve(over, (0.43, 0), (1, 1)))
    for n, last in on_her_back(p.sk).items():
        out[n] = out[n] + (gathered(p.sk)[n] - out[n]) * turning
        out[n] = out[n] + (last - out[n]) * laid
    bend(p, out)


CLIPS = {"walking": (WALK, walking), "running": (RUN, running), "attack": (0.75, attack), "flinch": (0.75, flinch),
         "fidget": (0.75, fidget), "death": (0.625, death)}
SETTLE = {"death"}
