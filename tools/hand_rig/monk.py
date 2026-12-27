"""The Monk (Monk: Novice, Initiate and Master Monk), rigged by hand for build.py.

He stands with his arms folded in his sleeves, and is modelled with them open (MODEL), as he lowers them in his attack:
built folded, sleeves and chest would be one lump. The clips fold them, and monk.glb, the monk who stands, is the
fidget's first pose. His habit hides his legs, so it falls as cloth (cloth.py) over legs that nobody sees (HIDDEN).
"""
import math

import numpy as np

from cloth import Cloak
from posing import SIDES, X, Y, Z, about, curve, elbow, gait, rot, smooth, through

MODEL = "assets/models/source/monk_open.glb"
STANDS = "fidget"

MID, DEEP = -0.02, -0.13        # the x and z of the middle of his body
JOINTS = {                      # read off slices through the model and renders of it with a 5 cm grid
    "Hips": (MID, 1.0, DEEP), "Spine": (MID, 1.10, DEEP), "Spine1": (MID, 1.21, DEEP), "Spine2": (MID, 1.34, DEEP),
    "Neck": (MID, 1.50, -0.15), "Head": (MID, 1.60, -0.12), "HeadTop": (MID, 1.90, -0.12),
    "RightShoulder": (-0.09, 1.47, -0.16), "RightArm": (-0.235, 1.47, -0.18), "RightForeArm": (-0.35, 1.19, -0.10),
    "RightHand": (-0.35, 1.205, 0.165), "RightHandEnd": (-0.35, 1.216, 0.365),
    "LeftShoulder": (0.05, 1.49, -0.16), "LeftArm": (0.195, 1.49, -0.18), "LeftForeArm": (0.35, 1.25, -0.10),
    "LeftHand": (0.35, 1.275, 0.165), "LeftHandEnd": (0.35, 1.294, 0.365),
}
for _name, _at in {"UpLeg": (0.10, 0.95, DEEP), "Leg": (0.105, 0.51, -0.11), "Foot": (0.11, 0.09, -0.15),
                   "ToeBase": (0.11, 0.035, -0.02), "ToeEnd": (0.11, 0.035, 0.07)}.items():
    for _s, _sign in SIDES.items():
        JOINTS[_s + _name] = (MID + _sign * _at[0], *_at[1:])
EXTRA_BONES = []
HIDDEN = [(s + a, s + b, ra, rb) for s in SIDES for a, b, ra, rb in (
    ("UpLeg", "Leg", 0.075, 0.06), ("Leg", "Foot", 0.06, 0.055))]          # no feet: they would kick up the hem
SOLES = 0.09 - 0.055            # so far above the ground the hidden shins end as he stands
LEGS = [s + b for s in SIDES for b in ("UpLeg", "Leg", "Foot", "ToeBase")]
REST = {k: np.array(v, float) for k, v in JOINTS.items()}

METRE = 1.903 / 1.799           # model units in a metre: the viewer draws him 1.80 m tall
WAIST = 1.10                    # the cord lies just below; from here down the habit is one round
CLOAK = Cloak("Habit", "Hips", lies_on=("Hips",), middle=(MID, DEEP), shoulders=WAIST, held=0.05,
              columns=np.arange(-180, 180, 22.5), rows=(0.08, 0.20, 0.36, 0.54, 0.72, 0.90, 1.05),
              stem=((0, 4, 8, 12), (0, 2, 4, 6)), closed=True)
CLOAK.LIES = 0.05, 0.22         # it hangs from the hips, and not from shoulders
CLOAK.HOLD = 4000.0, 60.0       # thick wool, that keeps its round


# ------------------------------------------------------------------ the skin


def armhole(y):
    """How far out from his middle an arm begins."""
    return np.interp(y, [1.0, 1.25, 1.35, 1.50], [0.235, 0.225, 0.225, 0.19])


def sort(s):
    """The habit's wall, and the flat piece that closes it underneath."""
    x, y, z = s.at.T
    out = np.hypot(x - MID, z - DEEP)
    habit, under = (y < WAIST + 0.02) & (out < np.where(y < 0.95, 0.40, 0.265)), (y < 0.02) & (out < 0.17)
    return {"cloak": habit & ~under, "under": under}


WRIST = {               # the wrists lie in the sleeves, grown to the roof of them: (z, x, y) down the middle of each
    "Right": np.array([(0.06, -0.374, 1.185), (0.10, -0.373, 1.198), (0.13, -0.373, 1.203), (0.16, -0.362, 1.205),
                       (0.18, -0.360, 1.200), (0.20, -0.355, 1.205)]),
    "Left": np.array([(0.06, 0.374, 1.236), (0.10, 0.374, 1.245), (0.13, 0.376, 1.256), (0.16, 0.376, 1.260),
                      (0.18, 0.366, 1.258), (0.21, 0.360, 1.265)])}
CUFF = {"Right": 0.19, "Left": 0.21}                                        # the z where the roof of the sleeve ends


def in_wrist(at, side):
    """How far within the skin of a wrist a place is, below 0 where it is outside, and the way there from its middle."""
    x, y, z = at.T
    way = WRIST[side]
    off = np.stack([x - np.interp(z, way[:, 0], way[:, 1]), y - np.interp(z, way[:, 0], way[:, 2])], 1)
    return np.interp(z, [CUFF[side] - 0.04, CUFF[side]], [0.043, 0.055]) - np.hypot(*off.T), off


# the colours in the model's texture, as MATERIALS in tools/monster_skins.py has them
WOOL, LIT, HAND, CORD, DARK = (77, 33, 17), (109, 64, 43), (230, 166, 155), (216, 198, 172), (14, 4, 4)


def mend(s):
    """What the generator painted wrong, for mend.py: it carried the wool of the sleeves on over the wrists in them, and
    lined the hood with it where the sprite has nothing but dark. The way the skin faces tells wrist from sleeve and
    lining from hood. On the back of the cuffs it is the other way round, hand and cord on the sleeve; place tells them."""
    x, y, z = s.at.T
    wool = (40, 16, 9), WOOL, LIT, (150, 100, 80)
    inwards = np.array([MID, 1.62, -0.05]) - s.at
    facing = (inwards * s.out).sum(1) / np.linalg.norm(inwards, axis=1)
    out = [(np.stack([facing - 0.1, 0.108 - np.abs(x - MID), 1.77 - y, 0.12 - z, z + 0.24, y - 1.524,
                      np.maximum(y - 1.555, -0.02 - z)], 1), wool, DARK, 0.3)]
    for side, sign in SIDES.items():
        deep, off = in_wrist(s.at, side)
        away = (off * s.out[:, :2]).sum(1) / np.maximum(np.hypot(*off.T), 1e-6)
        mine = sign * x - 0.2
        out += [(np.stack([deep, away + 0.2, z - 0.07, mine], 1), wool, HAND, 0.05),
                (np.stack([-deep, off[:, 1] - 0.038, z - CUFF[side] + 0.04, CUFF[side] + 0.003 - z, mine], 1),
                 (HAND, CORD), LIT)]
    return out


def skin(s):
    x, y, z = s.at.T
    habit = np.any(list(sort(s).values()), 0)
    s.take(np.ones(len(x), bool), *LEGS)
    s.take(habit, "Spine1", *(a + b for a in SIDES for b in ("Shoulder", "Arm", "ForeArm", "Hand")))
    top = y > 1.46
    s.give(top, "Neck", smooth((y - 1.50) / 0.08) * (np.abs(x - MID) < 0.24))
    s.give(top, "Head", smooth((y - 1.55) / 0.07) * (np.abs(x - MID) < 0.24))

    # an arm is its sleeve: heat cannot tell the inner layer of one from the wrist in it, so its bones share it by place
    for side, sign in SIDES.items():
        arm = ~habit & (sign * (x - MID) > armhole(y)) & (y < 1.60)
        s.take(~arm, side + "ForeArm", side + "Hand")
        s.take(arm, "Spine", "Hips", "Spine1")
        own = arm & (sign * (x - MID) > armhole(y) + 0.03) & (y < 1.42)
        s.give(own, side + "Arm")
        s.give(arm, side + "ForeArm", s.past(side + "ForeArm", side + "Arm", side + "Hand", 0.16) * own)
        s.soften(arm & (z < 0.05), 4)
        hand = arm & ((in_wrist(s.at, side)[0] > 0) & (z > 0.12) | (z > CUFF[side]) & (s.colour[:, 2] > 90))
        s.give(hand, side + "Hand", smooth((z - 0.145) / 0.04))
    s.soften(~habit & (y > 1.20) & (y < 1.55) & (np.abs(x - MID) > 0.14) & (np.abs(x - MID) < 0.30) & (z < 0.05), 8)
    s.give(habit, "Hips", smooth((1.14 - y) / 0.08))
    CLOAK.weigh(s, habit)


# ------------------------------------------------------------------ the arms

# folded: where each wrist is, and how wide and high its sleeve is then. The right cuff slips into the left one
SHUT = {"Right": ((-0.035, 1.235, 0.105), (0.40, 0.66)), "Left": ((0.0, 1.24, 0.105), (0.58, 0.82))}


def arms(p, u, table, seat=None):
    """The arms at share u of a clip. table: side -> [(share, the place of the wrist, the way of the elbow, of the
    sleeve's upper side, how far the hand is bent back, how far the arms are folded)]; None is as they are modelled. seat:
    a turn and a shift that the places and ways go through, for arms that go with a body that leans."""
    for s, rows in table.items():
        low, hand = s + "ForeArm", s + "Hand"
        rest = p.sk.head[hand], elbow(p.sk.joints, s), Y, 0, 0
        rows = [(r[0], *(rest[k] if r[k + 1] is None else r[k + 1] for k in range(5))) for r in rows]
        place, pole, roof, bent, shut = (through(u, [(r[0], r[k]) for r in rows]) for k in range(1, 6))
        if seat is not None:
            place, pole, roof = (seat @ np.append(place, 1))[:3], seat[:3, :3] @ pole, seat[:3, :3] @ roof
        shut = float(shut)          # folded, the shoulders come forward, the sleeve lies flat on the chest and the hand is
        p.turn(s + "Shoulder", rot(Y, -10 * SIDES[s] * shut))                                       # drawn into it
        p.arm(s, *p.halves(s, place, pole), roof, Y)
        p.turn(hand, rot(X, -float(bent)))
        p.squeeze(low, *(1 + (k - 1) * shut for k in SHUT[s][1]))
        inside = float(smooth(shut / 0.6))
        p.local[hand] = p.local[hand] @ about((1 - 0.8 * inside) * np.eye(3), p.sk.head[hand], (0, 0, -0.06 * inside))


FOLDED = {s: (SHUT[s][0], (sign * 0.85, -0.45, -0.05), Y, 0, 1) for s, sign in SIDES.items()}


def folded(p):
    """The arms folded before the belly, and going with it."""
    m = p.world("Spine1")
    arms(p, 0, {s: [(0, *FOLDED[s])] for s in SIDES}, seat=m)


# ------------------------------------------------------------------ the clips
# A sprite frame of six lasts a sixth of the clip; its pose is met in the middle of it: 0.08, 0.25, 0.42, ...

WALK, RUN = 0.75, 0.5               # seconds: the sprite's walk; the run is the viewer's own
WALK_SPEED, RUN_SPEED = 1.4, 4.4    # metres a second these cover in the viewer (creatures.gd): the walk is fitted
                                    # to each tier's speed, the run is not and runs true for the middle one
WIND = {"walking": WALK_SPEED * METRE, "running": RUN_SPEED * METRE}


def walking(p, u):
    u = (u + 0.23) % 1      # where the hem swings as the sprite's does: out over the right leg first
    gait(p, u, stride=WALK_SPEED * METRE * WALK, duty=0.40, lift=0.012, drop=0.015, bob=0.010, sway=0.010, lean=2, twist=4,
         tilt=1.5, spine_twist=4, heel=8, narrow=0.03)
    folded(p)


def running(p, u):
    # the sprite has one walk for both; this is that carriage at speed, bent forward with the arms still folded
    u = (u + 0.23) % 1
    gait(p, u, stride=RUN_SPEED * METRE * RUN, duty=0.19, ahead=0.5, lift=0.012, drop=0.025, bob=-0.012, sway=0.006,
         lean=8, twist=5, tilt=1.5, spine_twist=6, spine_bow=4, heel=8, narrow=0.03)
    folded(p)


def standing(p, u):
    p.feet(u, {side: [(0, (0, 0, 0), 0, 0)] for side in SIDES})


def attack(p, u):
    # hands clasped before the belly (1), apart with the palms to each other (2), raised to the sides at the chest, palms
    # to the party (3), the left beside the head and the right at the shoulder (4), lowered to the sides (5), and back
    # at the belt (6)
    p.body(shift=curve(u, (0, (0, 0, 0)), (0.42, (0, -0.004, 0)), (0.58, (0.004, 0, 0)), (0.75, (0, -0.006, 0)),
                       (1, (0, 0, 0))),
           spine=curve(u, (0, (0, 0, 0)), (0.25, (1, 0, 0)), (0.42, (-2, 1, 0)), (0.58, (-4, 3, 2)), (0.75, (2, 0, 0)),
                       (0.92, (1, 0, 0)), (1, (0, 0, 0))),
           neck=curve(u, (0, (0, 0, 0)), (0.42, (2, 0, 0)), (0.58, (4, -3, -2)), (0.75, (0, 0, 0)), (1, (0, 0, 0))))
    standing(p, u)
    arms(p, u, {
        "Right": [(0, *FOLDED["Right"]), (0.083, (-0.155, 1.19, 0.125), (-0.9, -0.3, -0.2), Y, 0, 0.08),
                  (0.25, (-0.23, 1.23, 0.15), (-0.8, -0.5, -0.2), (-0.7, 0.7, 0), 10, 0),
                  (0.42, (-0.31, 1.24, 0.08), (-0.6, -0.8, -0.1), (0, 0.5, -0.85), 58, 0),
                  (0.58, (-0.38, 1.42, 0.05), (-0.6, -0.8, -0.1), (0, 0.3, -0.95), 35, 0),
                  (0.75, None, None, None, 0, 0),
                  (0.92, (-0.24, 1.22, 0.10), (-0.9, -0.2, -0.3), (-0.3, 0.9, 0.3), -15, 0.1),
                  (1, *FOLDED["Right"])],
        "Left": [(0, *FOLDED["Left"]), (0.083, (0.12, 1.25, 0.18), (0.9, -0.3, -0.2), Y, 0, 0.08),
                 (0.25, (0.19, 1.24, 0.15), (0.8, -0.5, -0.2), (0.7, 0.7, 0), 10, 0),
                 (0.42, (0.29, 1.34, 0.10), (0.6, -0.8, -0.1), (0, 0.5, -0.85), 40, 0),
                 (0.58, (0.37, 1.47, 0.03), (0.6, -0.8, -0.1), (0, 0.3, -0.95), 35, 0),
                 (0.75, None, None, None, 0, 0),
                 (0.92, (0.22, 1.25, 0.10), (0.9, -0.2, -0.3), (0.3, 0.9, 0.3), -15, 0.1),
                 (1, *FOLDED["Left"])]})


def flinch(p, u):
    # five frames: the stance still (1), he leans over to his right and turns his head, the left elbow going up beside the
    # hood and the right hand coming out of its sleeve (2, 3), and he straightens again (4, 5)
    lean = float(curve(u, (0, 0), (0.10, 1), (0.30, 7), (0.50, 13), (0.70, 7), (0.90, 1), (1, 0)))
    k = lean / 13
    p.body(shift=(-0.02 * k, -0.01 * k, 0), tilt=0.15 * lean, spine=(2 * k, -4 * k, 0.7 * lean), neck=(0, -8 * k, 0.4 * lean))
    standing(p, u)
    halfway = {"Right": ((-0.10, 1.26, 0.12), (-0.8, -0.45, -0.35), Y, 0, 0.5),
               "Left": ((0.04, 1.32, 0.13), (0.9, 0.2, 0.12), (-0.1, 0.95, 0), 0, 0.85)}
    struck = {"Right": ((-0.15, 1.31, 0.13), (-0.8, -0.5, -0.3), Y, 0, 0.12),
              "Left": ((0.06, 1.44, 0.16), (0.8, 0.6, 0.2), (-0.4, 0.9, 0), 0, 0.6)}
    arms(p, u, {s: [(0, *FOLDED[s]), (0.10, *FOLDED[s]), (0.30, *halfway[s]), (0.50, *struck[s]), (0.70, *halfway[s]),
                    (0.90, *FOLDED[s]), (1, *FOLDED[s])] for s in SIDES})


def fidget(p, u):
    # the sprite's frames are the stance with hardly a pixel's change: a breath, and the hood turning a little
    k = math.sin(math.pi * u) ** 2
    s = math.sin(2 * math.pi * u)
    p.body(shift=(0.005 * k, -0.002 * k, 0), spine=(-1.5 * k, 1.2 * s * k, 0), neck=(1.5 * k, 4 * s * k, 0))
    standing(p, u)
    folded(p)


def death(p, u):
    # five frames and the dead one: both hands come out (1) and go up beside the hood as he sinks straight down inside the
    # habit (2, 3), he tips over to his right (4) and falls on his face (5); dead in a heap, the arms out. The sprite's
    # habit never spreads to the side: he falls forward over his knees, and his legs trail out of sight behind him
    p.body(shift=curve(u, (0, (0, 0, 0)), (0.50, (0, 0, 0)), (0.63, (0, 0, 0.06)), (0.83, (0, 0, 0.22)),
                       (0.97, (0, 0, 0.28)), (1, (0, 0, 0.28))),
           bow=float(curve(u, (0, 0), (0.10, 0), (0.30, 2), (0.50, 14), (0.63, 32), (0.71, 48), (0.83, 72), (0.97, 90),
                           (1, 90))),
           twist=float(curve(u, (0, 0), (0.30, 0), (0.50, -6), (0.71, -16), (0.97, -20), (1, -20))),
           tilt=float(curve(u, (0, 0), (0.30, 4), (0.50, 9), (0.63, 12), (0.83, 5), (0.97, 0), (1, 0))),
           spine=curve(u, (0, (0, 0, 0)), (0.30, (-4, 0, 5)), (0.50, (6, 0, 9)), (0.63, (18, 0, 10)), (0.83, (6, 0, 5)),
                       (0.97, (-3, 0, 0)), (1, (-3, 0, 0))),
           neck=curve(u, (0, (0, 0, 0)), (0.30, (-4, 0, 3)), (0.50, (6, -5, 4)), (0.63, (10, -5, 0)), (0.83, (-12, 0, 0)),
                      (0.97, (-16, 0, 0)), (1, (-16, 0, 0))))
    flat = Z, Y
    under = (0, -0.25, -0.97), (0, -0.97, 0.25)                 # the toes point back, the sole up
    straight = REST["RightLeg"] - REST["RightUpLeg"], REST["RightFoot"] - REST["RightLeg"]
    p.legs(u, {s: [
        (0, *straight, *flat),
        (0.10, (0.05 * sign, -0.80, 0.60), (0, -0.80, -0.60), *flat),
        (0.30, (0.08 * sign, -0.48, 0.88), (0, -0.62, -0.78), (0, -0.5, 0.86), (0, 0.86, 0.5)),
        (0.50, (0.20 * sign, -0.90, 0.40), (0, -0.06, -1), *under),
        (0.61, (0.32 * sign, -0.85, -0.05), (0.05, 0, -1), *under),               # the knees part, to let the hips by
        (0.70, (0.25 * sign + 0.08, -0.60, -0.70), (0.10, 0, -1), *under),
        (0.83, (0.15 * sign + 0.14, -0.30, -0.93), (0.15, 0, -0.99), *under),
        (0.97, (0.05 * sign + 0.20, -0.14, -0.97), (0.20, 0, -0.98), *under),
        (1, (0.05 * sign + 0.20, -0.14, -0.97), (0.20, 0, -0.98), *under)]
        for s, sign in SIDES.items()})
    p.stand(*(b for b in LEGS if b in p.sk.skin), "Hips", "Spine", "Spine1", "Spine2", "Head")
    p.local["Hips"][1, 3] += SOLES * (1 - smooth(u / 0.10))     # standing, he is that much higher than on his shins' ends
    # a sleeve hangs a hand's breadth below its wrist: on the ground it lies on its side
    arms(p, u, {
        "Right": [(0, *FOLDED["Right"]), (0.10, (-0.155, 1.05, 0.125), (-0.9, -0.3, -0.2), Y, 0, 0.08),
                  (0.30, (-0.37, 1.11, 0.02), (-0.8, -0.7, 0.1), (0, 0.3, -0.95), 5, 0),
                  (0.50, (-0.52, 0.86, 0.04), (-0.7, -0.8, 0.1), (0.2, 0.3, -0.9), 5, 0),
                  (0.70, (-0.56, 0.50, 0.36), (-0.7, -0.4, -0.5), (0.2, 0.7, -0.7), 10, 0),
                  (0.85, (-0.56, 0.24, 0.64), (-0.75, 0.2, -0.5), (0.5, 0.7, 0), 10, 0),
                  (0.97, (-0.56, 0.12, 0.78), (-0.8, 0.5, -0.3), (0.85, 0.5, -0.15), 25, 0),
                  (1, (-0.56, 0.12, 0.78), (-0.8, 0.5, -0.3), (0.85, 0.5, -0.15), 25, 0)],
        "Left": [(0, *FOLDED["Left"]), (0.10, (0.12, 1.11, 0.18), (0.9, -0.3, -0.2), Y, 0, 0.08),
                 (0.30, (0.20, 1.13, 0.04), (0.8, -0.7, 0.1), (0, 0.3, -0.95), 5, 0),
                 (0.50, (0.22, 1.10, 0.08), (0.8, -0.6, 0.1), (0, 0.3, -0.95), 5, 0),
                 (0.70, (0.20, 0.74, 0.62), (0.9, -0.35, -0.1), (0.2, 0.6, -0.8), 5, 0),
                 (0.85, (0.10, 0.40, 0.88), (0.9, 0.1, 0), (0.5, 0.8, -0.3), 0, 0),
                 (0.97, (0.03, 0.13, 1.02), (0.9, 0.2, 0.1), (0.85, 0.35, 0.4), 28, 0),
                 (1, (0.03, 0.13, 1.02), (0.9, 0.2, 0.1), (0.85, 0.35, 0.4), 28, 0)]})


CLIPS = {"walking": (WALK, walking), "running": (RUN, running), "attack": (0.75, attack), "flinch": (0.625, flinch),
         "fidget": (0.75, fidget), "death": (0.625, death)}
SETTLE = set()          # none: his feet have no skin to stand on; p.stand puts the dying one down by his legs
