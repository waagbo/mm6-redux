"""The Blood Sucker (Blood Sucker, Brain Sucker, Soul Sucker), rigged by hand for build.py: a flyer with a neck that
ends in an open mouth, a long tail, two wings and four short legs.

Left is the creature's own left. The sprite's figure rises and sinks by a third of its height as the wings beat, and
its canvas leaves a gap below it: it hovers there, and falls through that gap when it dies (build.py, "hover").
"""
import numpy as np

from posing import SIDES, X, Y, Z, about, curve, frame, looped, rot, smooth

JOINTS = {              # the trunk, read off orthographic renders with a 5 cm grid; the limbs' joints are found (limbs.py)
    "Body": (0, 0.25, -0.24), "Chest": (0, 0.27, -0.10), "ChestEnd": (0, 0.29, 0.18),
}
BONES = [("Body", "Body", "Chest", None), ("Chest", "Chest", "ChestEnd", "Body")]
TRUNK = [((0, 0.27, -0.05), (0.19, 0.19, 0.31))]
BLEND = 0.04            # the way along the skin over which one bone hands over to the next

NECK, TAIL = ("Neck1", "Neck2"), tuple(f"Tail{k}" for k in range(1, 7))
WING = ("Wing", "WingArm", "WingFingers")
LIMBS = {
    "Neck": ((0, 0.53, 0.95), (*NECK, "Head", "Mouth"), "Chest"),
    "Tail": ((0, 0.64, -0.95), TAIL, "Body"),
}
for s, x in SIDES.items():
    LIMBS |= {s + "Wing": ((x * 0.77, 1.34, 0.04), tuple(s + b for b in WING), "Chest"),
              s + "Fore": ((x * 0.24, 0.13, 0.19), (s + "Fore", s + "ForeEnd"), "Chest"),
              s + "Hind": ((x * 0.19, 0.00, -0.15), (s + "Hind", s + "HindEnd"), "Body")}
HOLLOW = {"Neck": (0, 0, 1)}
CUTS = {"Neck": (0, 0.17, 0.34, 0.80, 1)}                       # two short bones to bend, the head, the mouth's rim
WINGS = {s + "Wing": (x * 0.28, 0.79, 0.14) for s, x in SIDES.items()}


def skin(s):
    s.hand_over("Body", "Chest", smooth((s.at[:, 2] + 0.26) / 0.18))
    s.soften(np.ones(len(s.at), bool), 3)


# ------------------------------------------------------------------ what the clips share

SPAN, CHORD = np.array([0.52, 0.94, 0.04]), np.array([0.34, 0.05, -0.23])    # of the left wing as it was made: from the
#                                                   shoulder to its top joint, and from the knot along its lower finger


def moment(y=0.0, z=0.0, hips=0.0, chest=0.0, neck=0.0, head=0.0, tail=0.0, tip=0.0, span=SPAN, chord=CHORD, legs=0.0,
           gape=1.0):
    """A pose of the flight, as one row of numbers that a curve can run through.

    y, z: how far the body is lifted and thrown forward. hips, chest: how far each half of the trunk points its front
    up, in the world. neck, head, tail, tip: how far each bends down from there (the tail's front half and its end).
    span, chord: the ways the left wing points and trails, in the world; the right one mirrors it. legs: how far they
    swing back. gape: how many times its size the mouth is."""
    return np.array([y, z, hips, chest, neck, head, tail, tip, *span, *chord, legs, gape], float)


def sheet(p, side, span, chord):
    """Turn a wing so that it points along span and trails along chord, both given for that side in the world."""
    x = np.array([SIDES[side], 1, 1])
    p.wing([side + b for b in WING], frame(span, chord) @ frame(SPAN * x, CHORD * x).T)


def fly(p, row, lean=0.0):
    """Put a moment on the pose. lean: how far the whole body tips forward beside that."""
    (y, z, hips, chest, neck, head, tail, tip), span, chord, (legs, gape) = np.split(row, (8, 11, 14))
    p.local["Body"] = about(rot(X, lean - hips), p.sk.head["Body"], (0, y, z))
    p.turn("Chest", rot(X, hips - chest))
    p.curl(NECK, neck)
    p.turn("Head", rot(X, head))
    p.curl(TAIL[:3], -tail)
    p.curl(TAIL[3:], -tip)
    p.local["Mouth"] = about(np.eye(3) * gape, p.sk.head["Mouth"])
    for s, x in SIDES.items():
        sheet(p, s, span * [x, 1, 1], chord * [x, 1, 1])
        for leg, share in (("Fore", 1.0), ("Hind", 0.6)):
            p.turn(s + leg, rot(X, legs * share))


# ------------------------------------------------------------------ the clips
# A sprite frame of six lasts a sixth of the clip; its pose is met in the middle of it: 0.08, 0.25, 0.42, ...
# Read off the frames laid over a grid in the model's units, the flight from the front and from its side.

BEAT = 0.75                         # seconds of the sprite's wing beat
PLAYED = 2.0                        # the viewer plays the walk that many times faster for all three tiers (creatures.gd)
FLIGHT = [
    moment(),
    # the arms go down first and the web trails behind, edge on
    moment(y=-0.03, neck=12, head=-5, span=(0.60, 0.50, 0.12), chord=(0.10, 0.30, -0.90)),
    # the wings push the body up, tail and head hang
    moment(y=0.14, hips=40, chest=20, neck=65, head=-8, tail=15, tip=5,
           span=(0.50, -0.85, -0.30), chord=(0.30, 0.10, -0.50), legs=20),
    moment(y=0.40, hips=28, chest=10, neck=50, head=10, tail=22, tip=70,
           span=(0.25, -0.85, -0.35), chord=(0.05, 0.00, -1.00), legs=25),
    moment(y=0.46, hips=3, neck=20, head=17, tail=25, tip=62, span=(0.60, -0.42, 0.10), chord=(-0.10, -0.37, -0.60), legs=10),
    # it sinks again with the wings spread wide
    moment(y=0.30, neck=13, head=4, tail=10, tip=45, span=(1.00, 0.15, 0.30), chord=(0.10, -0.35, -0.45)),
]


def once(u, rows, at=None):
    """The rows met one after another in a clip that starts and ends in the stance; at: their shares of the clip."""
    at = at or [(k + 0.5) / len(rows) for k in range(len(rows))]
    return curve(u, (0, moment()), *zip(at, rows), (1, moment()))


def walking(p, u):
    fly(p, looped(u, FLIGHT))


def running(p, u):
    fly(p, looped(u, FLIGHT), lean=8)


def flinch(p, u):
    # the sprite's flinch is its flight; the blow also throws it back and up a little
    hit = float(curve(u, (0, 0), (0.25, 1), (0.55, 0.6), (1, 0)))
    fly(p, once(u, FLIGHT) + hit * (moment(z=-0.12) - moment()), lean=-10 * hit)


ATTACK = [
    moment(z=-0.03, neck=15, head=-10, tail=-10, tip=-20),
    # it shoots at its prey, the mouth wide open and the wings swept back behind it, and then up
    moment(z=0.35, hips=-5, chest=-5, neck=25, head=-15, span=(0.35, 0.25, -0.90), chord=(0.45, -0.85, -0.10), gape=2.4),
    moment(z=0.60, hips=-5, chest=-5, neck=32, head=-20, span=(0.30, 0.90, -0.15), chord=(0.25, -0.30, -0.80), gape=3.0),
    # it springs back and up, head and tail hanging
    moment(y=0.53, z=0.05, hips=-20, chest=-20, neck=71, head=6, tail=100, tip=80,
           span=(0.50, 0.35, 0.60), chord=(0.10, -1.00, 0.00), legs=10),
    moment(y=0.46, hips=-15, chest=-15, neck=56, head=-4, tail=80, tip=70,
           span=(0.70, 0.60, 0.35), chord=(0.15, -0.60, -0.30), legs=10),
    moment(y=0.23, hips=-8, chest=-8, neck=50, head=-28, tail=20, tip=30,
           span=(0.67, 0.78, 0.10), chord=(0.30, -0.05, -0.30)),
]


def attack(p, u):
    fly(p, once(u, ATTACK))


FIDGET = [      # it stands upright in the air, its belly bare and its face to the front, for one deep beat
    moment(y=0.02, hips=42, chest=42, head=45, tail=-10, span=(1.00, 0.05, 0.10), chord=(0.10, -0.60, -0.40)),
    moment(y=0.00, hips=42, chest=42, head=45, tail=-10, span=(0.95, 0.08, 0.10), chord=(0.30, -0.20, -0.60)),
    moment(y=-0.09, hips=28, chest=28, neck=24, head=18, tail=-10, span=(0.80, 0.12, 0.15), chord=(0.10, 0.05, -1.00)),
    moment(y=0.06, hips=35, chest=35, neck=65, head=0, tail=35, tip=75,
           span=(0.80, -0.55, 0.00), chord=(0.20, 0.10, -0.80), legs=15),
    moment(y=0.12, hips=42, chest=42, neck=43, head=11, tail=28, tip=65,
           span=(0.35, -0.80, -0.10), chord=(0.00, -0.05, -1.00), legs=15),
    moment(y=0.09, hips=42, chest=42, head=45, tail=23, tip=55, span=(0.70, -0.35, 0.10), chord=(-0.10, -0.35, -0.60)),
]


def fidget(p, u):
    # the sprite is upright from its first frame to its last; the rows are met closer together, to rise and come down
    fly(p, once(u, FIDGET, (0.15, 0.28, 0.41, 0.54, 0.67, 0.80)))


MIDDLE = np.array(TRUNK[0][0])          # of the trunk, about which it turns as it falls


def falling(at, nose, back, neck=0.0, head=0.0, tail=0.0, tip=0.0, sweep=0.0, left=(SPAN, CHORD), right=(SPAN, CHORD),
            splay=0.0):
    """A pose of the death as one row: the trunk's middle, the ways its nose and its back point, how the neck and head
    bend down, the tail down at its root and along the rest of it (tip) and to its left (sweep),
    where either wing points and trails in the world, and how far the hind legs are spread."""
    return np.array([*at, *nose, *back, neck, head, tail, tip, sweep, *np.ravel(left), *np.ravel(right), splay], float)


MIRROR = np.array([-1, 1, 1])
# The sprite's five frames, and then the fall, for which it has none: they are met early, the later the more, to give it time
# to come down before the clip ends.
DEATH = [
    (0.00, falling(MIDDLE, Z, Y, right=(SPAN * MIRROR, CHORD * MIRROR))),
    # it is thrown upright with its belly to the front, the tail lashing to its right
    (0.10, falling((-0.02, 0.38, 0), (0.20, 0.95, 0.10), (-0.35, 0, -0.94), neck=35, head=-18, tail=5, tip=25, sweep=-130,
                   left=((0.35, 0.75, -0.55), (0.80, -0.30, -0.10)), right=((0.05, 0.70, -0.70), (-0.50, -0.40, -0.70)))),
    (0.25, falling((-0.04, 0.32, 0), (0.40, 0.90, 0.05), (-0.10, 0, -1.00), neck=30, head=-15, tail=5, tip=25, sweep=-110,
                   left=((0.50, 0.60, -0.60), (0.50, -0.80, -0.30)), right=((-0.20, 0.50, -0.85), (-0.30, -0.60, -0.40)))),
    # it turns its back to its left and the tail lashes round to that side, curled up under it or it would whip the ground
    (0.33, falling((-0.02, 0.37, 0), (0.15, 0.95, 0.02), (0.20, 0, -0.98), neck=25, head=-22, tail=-20, tip=-110,
                   left=((0.65, 0.62, -0.20), (0.47, -0.84, -0.15)), right=((0.15, 0.40, -0.87), (0.00, -0.75, -0.40)))),
    (0.40, falling((0.00, 0.43, 0), (-0.10, 1.00, 0), (0.50, 0, -0.87), neck=20, head=-30, tail=-4, tip=-16, sweep=100,
                   left=((0.75, 0.60, 0.20), (0.40, -0.80, 0.00)), right=((0.50, 0.30, -0.80), (0.30, -0.80, -0.30)))),
    # curled into a ring, head and tail nearly meeting
    (0.54, falling((0.02, 0.30, 0), (-0.45, 0.85, 0), (0.70, 0.20, -0.70), neck=-24, head=-34, tail=-5, tip=-25, sweep=200,
                   left=((0.50, 0.85, -0.10), (0.90, 0.00, -0.20)), right=((0.60, 0.50, -0.80), (0.60, -0.20, -0.60)))),
    (0.68, falling((0.08, 0.10, 0), (-0.50, 0.75, 0.30), (0.75, 0.40, -0.50), neck=7, head=-40, tail=-4, tip=-16, sweep=90,
                   left=((0.55, -0.35, 0.60), (0.30, -0.80, -0.10)), right=((-0.70, -0.40, -0.30), (-0.10, -0.80, -0.20)))),
    # and drops flat on its belly, facing the front, the wings spread on the ground
    (0.93, falling((0.15, -0.30, 0), (0.05, 0, 1.00), (0, 1, 0), neck=45, head=-18, tail=13, tip=47, sweep=40,
                   left=((0.45, -0.26, 0.85), (0.80, -0.28, -0.50)), right=((-0.45, -0.26, 0.85), (-0.80, -0.28, -0.50)), splay=62)),
]


def death(p, u):
    at, nose, back, (neck, head, tail, tip, sweep), left, right, (splay,) = np.split(curve(u, *DEATH), (3, 6, 9, 14, 20, 26))
    p.local["Body"] = about(frame(nose, back) @ frame(Z, Y).T, MIDDLE, at - MIDDLE)
    p.curl(NECK, neck)
    p.turn("Head", rot(X, head))
    p.curl(TAIL, twist=-sweep)
    p.curl(TAIL[:1], -tail)
    p.curl(TAIL[1:], -tip)
    for s, x, wing in zip(SIDES, SIDES.values(), (left, right)):
        sheet(p, s, wing[:3], wing[3:])
        p.turn(s + "Hind", rot(Z, x * splay))


CLIPS = {"walking": (BEAT * PLAYED, walking), "running": (0.6, running), "attack": (0.75, attack), "flinch": (0.75, flinch),
         "fidget": (0.75, fidget), "death": (0.625, death)}
SETTLE = ()             # its ground is the one it hovers over: the death falls past it, and the build stops it there
