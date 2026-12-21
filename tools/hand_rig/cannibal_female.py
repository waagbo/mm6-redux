"""The female Cannibal (PeasantF4: Cannibal, Head Hunter, Witch Doctor), rigged by hand for build.py.

Her blade is a tusk strapped to the feathered cuff on her right forearm, with the hand open and empty beside
it, and her shield hangs by two straps on her left forearm. Both belong to the forearms, not to the hands. The
loincloth has bones of its own, so that the legs do not drag it apart.
"""
import math

import numpy as np

from posing import SIDES, X, Y, Z, frame, gait, rot, smooth, through, unit

JOINTS = {      # read off orthographic renders of the model with a 5 cm grid, and off slices through the arms
    "Hips": (-0.045, 1.05, 0.06), "Spine": (-0.045, 1.15, 0.06), "Spine1": (-0.045, 1.28, 0.06),
    "Spine2": (-0.045, 1.41, 0.05), "Neck": (-0.045, 1.56, 0.035), "Head": (-0.045, 1.65, 0.05),
    "HeadTop": (-0.045, 1.90, 0.03),
    "LeftShoulder": (0.02, 1.51, 0.03), "LeftArm": (0.175, 1.495, 0.015), "LeftForeArm": (0.31, 1.225, 0.01),
    "LeftHand": (0.415, 1.125, 0.20), "LeftHandEnd": (0.47, 1.06, 0.33),
    "RightShoulder": (-0.11, 1.51, 0.03), "RightArm": (-0.265, 1.495, 0.015), "RightForeArm": (-0.375, 1.225, 0.005),
    "RightHand": (-0.42, 1.03, 0.095), "RightHandEnd": (-0.48, 0.85, 0.19),
    "LeftUpLeg": (0.07, 0.95, 0.07), "LeftLeg": (0.09, 0.54, 0.10), "LeftFoot": (0.135, 0.11, 0.055),
    "LeftToeBase": (0.15, 0.035, 0.20), "LeftToeEnd": (0.16, 0.02, 0.30),
    "RightUpLeg": (-0.16, 0.95, 0.07), "RightLeg": (-0.18, 0.54, 0.10), "RightFoot": (-0.225, 0.11, 0.055),
    "RightToeBase": (-0.24, 0.035, 0.20), "RightToeEnd": (-0.25, 0.02, 0.30),
    "Loin": (-0.045, 0.90, 0.17), "Loin1": (-0.045, 0.63, 0.165), "LoinEnd": (-0.045, 0.40, 0.13),
}
EXTRA_BONES = [("Loin", "Loin", "Loin1", "Hips"), ("Loin1", "Loin1", "LoinEnd", "Loin")]

REST = {k: np.array(v, float) for k, v in JOINTS.items()}
SHIELD_FACE = np.array([0.877, 0.039, -0.476])      # where the shield's hide side faces as she stands
TUSK_SIDE = np.array([-0.92, 0.0, 0.39])            # the side of the right forearm that the tusk lies along


def skin(s):
    x, y, z = s.at.T
    grey = s.saturation < 0.36                       # feathers, ivory and beads; her skin is above 0.45
    brown = s.saturation > 0.40
    yellow = (s.colour[:, 1] / np.maximum(s.colour[:, 0], 1) > 0.72) & (s.saturation > 0.3)
    middle = np.abs(x - REST["Hips"][0])

    # the collar and its beads keep their shape on the chest
    s.give((yellow & (y > 1.45) & (y < 1.60) & (x < 0.15)) | (grey & (z > 0.13) & (middle < 0.15) & (y > 1.41) & (y < 1.56)), "Spine2")

    # the feather shoulder guard follows the arm the more, the further out it is
    pad = (s.saturation < 0.40) & (y > 1.355) & ((x < -0.20) | ((x < -0.11) & (y > 1.545) & ~yellow))
    s.give(pad, "RightShoulder")
    s.give(pad, "RightArm", 0.75 * smooth((-0.17 - x) / 0.16))

    # the shield arm: straps, shield and fist are one with the forearm; the elbow bends in the skin alone
    side = ((x > 0.19) & (y > 0.72)) | ((x > 0.205) & (y > 0.15)) | ((x > 0.12) & (z < -0.06) & (y < 0.72))
    sleeve = side & (s.near("LeftArm", "LeftForeArm") < 0.062) & (brown | (s.near("LeftArm", "LeftForeArm") < 0.045))
    s.take(sleeve, "LeftForeArm", "LeftHand")
    s.give(sleeve, "LeftForeArm", s.past("LeftForeArm", "LeftArm", "LeftHand", 0.10))
    s.give(side & ~sleeve & ((y < 1.36) | (x > 0.33)), "LeftForeArm")

    # the tusk arm: cuff and tusk are one with the forearm, the open hand turns at the wrist
    side = ((x < -0.25) & (y > 1.05) | (x < -0.30)) & (y < 1.36)
    cuff = side & grey
    arm = side & ~cuff
    s.take(arm, "RightForeArm", "RightHand")
    s.give(arm, "RightForeArm", s.past("RightForeArm", "RightArm", "RightHand", 0.10))
    s.give(arm, "RightHand", s.past("RightHand", "RightForeArm", "RightHandEnd", 0.07))
    s.give(cuff, "RightForeArm")

    # the loincloth and the feathers over it hang from the hips on their own bones, off the thighs
    cloth = (s.saturation < 0.455) & (z > 0.075) & (middle < 0.10) & (y > 0.38) & (y < 0.86)
    apron = cloth | ((s.saturation < 0.42) & (z > 0.075) & (middle < 0.105) & (y >= 0.86) & (y < 1.04))
    s.part(cloth & (y < 0.845), ~apron & (y < 0.86))         # the generator fused its edge to the left thigh
    s.give(apron, "Hips")
    s.give(apron, "Loin", smooth((0.97 - y) / 0.14))
    s.give(apron, "Loin1", smooth((0.70 - y) / 0.14))
    # the hip feathers beside it, and those behind, go half with the thighs under them
    s.give(grey & ~apron & (middle < 0.23) & (y > 0.82) & (y < 1.18), "Hips", 0.55)

    # soft borders where these meet the skin
    s.soften((middle < 0.24) & (y > 0.76) & (y < 1.12) & ~(cloth & (y < 0.80)), 14)
    s.soften((middle < 0.22) & (y > 1.42) & (y < 1.64), 4)
    s.soften(side & (y > 1.14) & (x > -0.43), 8)
    s.soften(sleeve | (pad & (x > -0.30)), 3)
    s.soften((x < -0.29) & (y > 1.33) & (y < 1.50), 6)


# ------------------------------------------------------------------ what the clips share

LIMP = -20, -40     # degrees back from straight down: the cloth of the dead, above and below its middle
MARGIN = 0.085      # from a leg's bone to the cloth over it: the cloth lies on the inner halves of the thighs


def swing_loin(p, flow=0.0, limp=0.0):
    """The loincloth hangs straight down until a leg comes before it, and then lies over that leg. `limp` (0 to 1) is
    how far it has sunk between the legs of a body on its back."""
    hips = p.R("Hips")
    root = p.joint("Hips")
    legs = [[hips.T @ (p.joint(s + b) - root) for b in ("UpLeg", "Leg", "Foot")] for s in SIDES]
    down = hips.T @ -Y
    hang = float(np.clip(math.degrees(math.atan2(down[2], -down[1])), -50, 50)) if down[1] < -0.3 else 0.0

    def clears(at):
        """Is a point of the cloth, in the hips' frame, in front of both legs?"""
        for hip, knee, ankle in legs:
            for a, b in ((hip, knee), (knee, ankle)):
                top, low = max(a[1], b[1]), min(a[1], b[1])
                if low <= at[1] <= top and top - low > 0.02:
                    z = a[2] + (b[2] - a[2]) * (a[1] - at[1]) / (a[1] - b[1])
                    if at[2] < z + MARGIN:
                        return False
        return True

    def lay(head, length, start, most):
        angle = start
        while angle < most and not all(clears(head + rot(X, -angle) @ [0, -length * k, 0]) for k in (0.5, 0.75, 1.0)):
            angle += 0.25
        return angle, head + rot(X, -angle) @ [0, -length, 0]

    first, knee = lay(REST["Loin"] - REST["Hips"], 0.27, max(hang, 0.0) + flow, 85)
    second, _ = lay(knee, 0.23, max(hang, first - 60), first + 20)
    first, second = first + (LIMP[0] - first) * limp, second + (LIMP[1] - second) * limp
    p.turn("Loin", rot(X, -first))
    p.turn("Loin1", rot(X, first - second))


REST_ARM = {s: (REST[s + "ForeArm"] - REST[s + "Arm"], REST[s + "Hand"] - REST[s + "ForeArm"], out)
            for s, out in (("Left", SHIELD_FACE), ("Right", TUSK_SIDE))}


def arms(p, u, table):
    """table: side -> [(share, upper arm, forearm, side)], directions in the world; None is the stance."""
    for s, rows in table.items():
        full = [(t, *(r if r[0] is not None else REST_ARM[s])) for t, *r in rows]
        a, b, c = (through(u, [(row[0], unit(row[k])) for row in full])
                   for k in (1, 2, 3))
        p.arm(s, a, b, c, REST_ARM[s][2])


def feet(p, u, table):
    """table: side -> [(share, how far the ball of the foot is from its rest place, heel lift, yaw)]."""
    for s, rows in table.items():
        off, pitch, yaw = (through(u, [(r[0], r[k]) for r in rows]) for k in (1, 2, 3))
        ball = REST[s + "ToeBase"] + off
        p.leg(s, p.on_ball(s, ball, float(pitch), float(yaw)), pitch=float(pitch), yaw=float(yaw),
              toes=min(0.0, float(pitch)) if off[1] < 0.02 else float(pitch) * 0.6)


def curve(u, *points):
    return through(u, points)


# ------------------------------------------------------------------ the clips
# A sprite frame of six lasts a sixth of the clip; its pose is met in the middle of it: 0.08, 0.25, 0.42, ...

METRE = 1.901 / 1.771   # model units in a metre: the viewer draws her 1.77 m tall
WALK, RUN = 0.75, 0.5625            # seconds: the sprite's walk; the run is the viewer's own
WALK_SPEED, RUN_SPEED = 1.4, 5.0    # metres a second these cover in the viewer (creatures.gd): the walk is fitted
                                    # to each tier's speed, the run is not and runs true for the middle one


def walking(p, u):
    u = (u + 0.5) % 1       # the sprite's walk starts on the other foot
    # shield held upright before her left side, turned half outwards; the tusk hangs beside the right thigh
    gait(p, u, stride=WALK_SPEED * METRE * WALK, duty=0.62, lift=0.09, drop=0.03, bob=0.012, sway=0.012, lean=3,
         twist=6, tilt=1.5, spine_twist=5, heel=34, narrow=0.035)
    swing = math.cos(2 * math.pi * u)
    k = math.cos(2 * math.pi * u - 0.5)
    arms(p, u, {"Left": [(0, (0.50, -0.55, 0.62 + 0.04 * k), (-0.62, 0.02 + 0.03 * swing, 0.78), (0.78, 0, 0.62))]})
    p.turn("RightArm", rot(X, -13 * swing + 2) @ rot(Z, -5))
    p.turn("RightForeArm", rot(X, -9 - 7 * k))
    p.turn("RightHand", rot(X, 6 * k))
    swing_loin(p)


def running(p, u):
    u = (u + 0.5) % 1
    # the sprite has one walk for both; this is that carriage at speed, the body leaning into it
    gait(p, u, stride=RUN_SPEED * METRE * RUN, duty=0.33, ahead=0.42, lift=0.23, drop=0.075, bob=0.03, sway=0.006,
         lean=13, twist=9, tilt=1.5, spine_twist=8, spine_bow=5, heel=42, narrow=0.055, run=True)
    swing = math.cos(2 * math.pi * u)
    k = math.cos(2 * math.pi * u - 0.4)
    arms(p, u, {"Left": [(0, (0.52, -0.52, 0.62 + 0.10 * k), (-0.60, 0.10 + 0.05 * k, 0.78), (0.78, 0.12, 0.60))]})
    p.turn("RightArm", rot(X, -36 * swing + 12) @ rot(Z, -12))
    p.turn("RightForeArm", rot(X, -48 - 22 * k))
    p.turn("RightHand", rot(X, 8 * k))
    swing_loin(p, flow=5)


def attack(p, u):
    # tusk arm straight out to the right (1), raised with the shield across her and the right foot off the
    # ground (2), stepping in (3), a deep lunge onto the right foot as the tusk sweeps down to her left and the
    # shield is flung back (4), coming up (5), and back to the stance (6)
    twist = float(curve(u, (0, 0), (0.09, -10), (0.25, -48), (0.42, 4), (0.57, 48), (0.75, 42), (0.92, 8), (1, 0)))
    spine = curve(u, (0, (0, 0, 0)), (0.09, (-3, -6, 0)), (0.25, (-9, -22, 0)), (0.42, (10, 4, 0)),
                  (0.57, (20, 14, 0)), (0.75, (12, 10, 0)), (0.92, (3, 2, 0)), (1, (0, 0, 0)))
    p.body(shift=curve(u, (0, (0, 0, 0)), (0.09, (0.05, -0.012, 0)), (0.25, (0.07, -0.02, -0.03)),
                       (0.42, (0.03, -0.12, 0.10)), (0.57, (0.02, -0.33, 0.20)), (0.75, (0.02, -0.20, 0.16)),
                       (0.92, (0.0, -0.025, 0.03)), (1, (0, 0, 0))),
           twist=twist, bow=float(curve(u, (0, 0), (0.25, -3), (0.42, 5), (0.57, 9), (0.75, 6), (1, 0))), spine=spine,
           neck=(-spine[0] * 0.7, -(twist + spine[1]) * 0.75, 0))
    none = (None, None, None)
    feet(p, u, {
        "Right": [(0, (0, 0, 0), 0, 0), (0.09, (-0.02, 0.04, -0.05), 22, -4), (0.25, (0.0, 0.17, -0.32), 52, -30),
                  (0.37, (0.06, 0.12, 0.20), 8, 10), (0.46, (0.25, 0.0, 0.42), 0, 34), (0.87, (0.25, 0.0, 0.42), 0, 34),
                  (0.94, (0.10, 0.05, 0.16), 14, 12), (1, (0, 0, 0), 0, 0)],
        "Left": [(0, (0, 0, 0), 0, 0), (0.25, (0, 0, 0), 0, -24), (0.44, (0, 0, 0), 6, 0),
                 (0.51, (-0.22, 0.05, -0.16), 40, 20), (0.58, (-0.40, 0.0, -0.24), 58, 34), (0.75, (-0.40, 0.0, -0.24), 46, 34),
                 (0.81, (-0.16, 0.05, -0.10), 24, 14), (0.88, (0, 0, 0), 0, 0), (1, (0, 0, 0), 0, 0)]})
    arms(p, u, {
        "Right": [(0, *none), (0.09, (-0.92, -0.30, 0.0), (-0.98, 0.08, 0.15), (0.05, 1, 0.1)),
                  (0.25, (-0.80, 0.35, -0.15), (-0.62, 0.77, 0.12), (0.70, 0.55, 0.35)),
                  (0.42, (-0.75, -0.15, 0.62), (0.30, -0.18, 0.92), (-0.1, 0.95, 0.2)),
                  (0.57, (0.15, -0.72, 0.66), (0.80, -0.38, 0.46), (0.05, 0.62, 0.78)),
                  (0.75, (0.05, -0.86, 0.50), (0.58, -0.66, 0.48), (-0.15, 0.45, 0.88)),
                  (0.90, (-0.32, -0.92, 0.18), (0.10, -0.88, 0.46), (-0.75, 0.0, 0.62)), (1, *none)],
        "Left": [(0, *none), (0.09, (0.50, -0.55, 0.62), (-0.55, 0.0, 0.83), (0.83, 0.0, 0.55)),
                 (0.25, (-0.48, -0.52, 0.71), (-0.95, 0.12, 0.28), (0.28, 0.0, 0.96)),
                 (0.42, (0.80, -0.55, 0.30), (-0.25, 0.0, 0.97), (0.97, 0.0, 0.25)),
                 (0.57, (0.88, -0.22, 0.16), (0.72, -0.30, 0.62), (0.66, 0.0, -0.75)),
                 (0.75, (0.82, -0.42, 0.08), (0.66, -0.34, 0.66), (0.72, 0.0, -0.69)), (0.92, *none), (1, *none)]})
    p.turn("RightHand", rot(X, float(curve(u, (0, 0), (0.09, 14), (0.25, -12), (0.57, 10), (1, 0)))))
    swing_loin(p)


def flinch(p, u):
    # struck: the head snaps back and she reels to her right behind the shield, one foot off the ground (1-3);
    # then she doubles over with the tusk arm before her face (4), comes up (5) and stands (6)
    twist = float(curve(u, (0, 0), (0.08, -10), (0.25, -16), (0.42, -10), (0.58, 4), (0.75, 3), (1, 0)))
    spine = curve(u, (0, (0, 0, 0)), (0.08, (-12, -6, 6)), (0.25, (-22, -8, 10)), (0.42, (-8, -6, 6)),
                  (0.58, (30, 6, 0)), (0.75, (14, 4, 0)), (0.92, (3, 0, 0)), (1, (0, 0, 0)))
    p.body(shift=curve(u, (0, (0, 0, 0)), (0.08, (0.0, -0.01, -0.04)), (0.25, (0.0, -0.02, -0.08)),
                       (0.42, (0.0, -0.02, -0.05)), (0.58, (0.01, -0.09, -0.04)), (0.75, (0.0, -0.04, 0.0)), (1, (0, 0, 0))),
           twist=twist, bow=float(curve(u, (0, 0), (0.08, -5), (0.25, -9), (0.42, -4), (0.58, 12), (0.75, 5), (1, 0))),
           tilt=float(curve(u, (0, 0), (0.25, 5), (0.58, 0), (1, 0))), spine=spine,
           neck=curve(u, (0, (0, 0, 0)), (0.08, (-26, -22, 8)), (0.25, (-22, -10, 6)), (0.42, (4, 0, 6)),
                      (0.58, (20, 0, 0)), (0.75, (6, 4, 0)), (1, (0, 0, 0))))
    none = (None, None, None)
    feet(p, u, {
        "Right": [(0, (0, 0, 0), 0, 0), (0.08, (-0.04, 0.03, 0.03), 4, -14), (0.25, (-0.07, 0.13, 0.08), -4, -22),
                  (0.42, (-0.06, 0.04, 0.04), 2, -18), (0.52, (-0.03, 0, 0), 0, -10), (0.85, (-0.02, 0, 0), 0, -4),
                  (1, (0, 0, 0), 0, 0)],
        "Left": [(0, (0, 0, 0), 0, 0), (1, (0, 0, 0), 0, 0)]})
    arms(p, u, {
        "Right": [(0, *none), (0.08, (-0.35, -0.93, -0.05), (-0.28, -0.66, 0.70), (-0.90, 0.35, -0.1)),
                  (0.25, (-0.62, -0.76, 0.16), (-0.72, 0.58, 0.38), (-0.62, -0.70, 0.3)),
                  (0.42, (-0.78, -0.45, 0.42), (-0.22, 0.93, 0.30), (-0.96, -0.2, -0.1)),
                  (0.58, (-0.45, -0.12, 0.88), (0.62, 0.58, 0.52), (-0.35, 0.05, 0.93)),
                  (0.75, (-0.52, -0.52, 0.68), (0.70, 0.10, 0.70), (-0.55, 0.3, 0.75)),
                  (0.90, (-0.48, -0.86, 0.14), (-0.10, -0.78, 0.62), (-0.95, 0.0, 0.1)), (1, *none)],
        "Left": [(0, *none), (0.08, (0.48, -0.50, 0.72), (-0.66, 0.10, 0.74), (0.74, 0.12, 0.66)),
                 (0.25, (0.52, 0.05, 0.85), (-0.70, -0.52, 0.48), (0.35, 0.32, 0.88)),
                 (0.42, (0.50, -0.45, 0.74), (-0.62, 0.02, 0.78), (0.76, 0.14, 0.63)),
                 (0.58, (0.76, -0.60, 0.22), (-0.10, -0.15, 0.98), (0.98, 0.15, 0.12)),
                 (0.75, (0.74, -0.65, 0.12), (0.20, -0.18, 0.96), (0.96, 0.10, -0.18)), (0.92, *none), (1, *none)]})
    swing_loin(p)


def fidget(p, u):
    # the sprite's six frames are the stance with hardly a pixel's change: a breath, and the weight shifting
    k = math.sin(math.pi * u) ** 2
    s = math.sin(2 * math.pi * u)
    p.body(shift=(0.006 * k, -0.003 * k, 0), spine=(-1.6 * k, 1.5 * s * k, 0), neck=(1.5 * k, 5 * s * k, 0))
    feet(p, u, {side: [(0, (0, 0, 0), 0, 0)] for side in SIDES})
    p.turn("LeftArm", rot(X, -1.2 * k))
    p.turn("RightArm", rot(Z, -1.6 * k))
    p.turn("RightForeArm", rot(X, -3 * k))
    p.turn("RightHand", rot(X, -5 * k))


def death(p, u):
    # struck back like the flinch (1), falling with the right foot off the ground (2), flat in the air with the
    # shield flung up (3), and on her back, head away to her right, arms out and the legs apart (4, 5, dead)
    back = float(curve(u, (0, 0), (0.10, 6), (0.30, 30), (0.50, 72), (0.70, 90), (1, 90)))
    yaw = float(curve(u, (0, 0), (0.10, 6), (0.30, 18), (0.50, 30), (0.70, 37), (1, 37)))
    p.body(shift=curve(u, (0, (0, 0, 0)), (0.10, (0, -0.01, -0.04)), (0.30, (-0.03, -0.04, -0.16)),
                       (0.50, (-0.08, -0.40, -0.30)), (0.70, (-0.10, -0.90, -0.36)), (1, (-0.10, -0.90, -0.36))),
           hips=rot(Y, yaw) @ rot(X, -back),
           spine=curve(u, (0, (0, 0, 0)), (0.10, (-10, -5, 6)), (0.30, (-16, -6, 8)), (0.50, (-10, 0, 4)),
                       (0.70, (0, 0, 0)), (1, (0, 0, 0))),
           neck=curve(u, (0, (0, 0, 0)), (0.10, (-22, -20, 8)), (0.30, (-14, -10, 4)), (0.50, (-20, 0, 0)),
                      (0.70, (4, 14, 0)), (1, (4, 16, 0))))
    rest = {s: (REST[s + "Leg"] - REST[s + "UpLeg"], REST[s + "Foot"] - REST[s + "Leg"], Z, Y) for s in SIDES}
    legs = {
        "Left": [(0, *rest["Left"]), (0.10, *rest["Left"]), (0.30, (0.10, -0.93, 0.30), (0.10, -0.94, 0.33), (0.05, 0.45, 0.88), (0, 0.88, -0.45)),
                 (0.50, (0.35, -0.55, 0.72), (0.42, -0.66, 0.62), (0.25, 0.62, 0.72), (-0.2, 0.75, -0.6)),
                 (0.70, (0.86, -0.10, 0.50), (0.88, -0.12, 0.46), (0.45, 0.82, 0.32), (-0.75, 0.5, -0.4)),
                 (1, (0.86, -0.10, 0.50), (0.88, -0.12, 0.46), (0.45, 0.82, 0.32), (-0.75, 0.5, -0.4))],
        "Right": [(0, *rest["Right"]), (0.10, (-0.10, -0.95, 0.22), (-0.12, -0.98, 0.0), (-0.15, -0.05, 0.98), (0, 1, 0.05)),
                  (0.30, (-0.22, -0.72, 0.66), (-0.08, -0.99, 0.08), (-0.15, -0.15, 0.97), (0, 0.98, 0.15)),
                  (0.50, (-0.02, -0.28, 0.96), (0.0, -0.80, 0.60), (-0.05, 0.40, 0.91), (0, 0.91, -0.4)),
                  (0.70, (0.22, 0.20, 0.95), (0.28, -0.40, 0.88), (0.05, 0.85, 0.52), (-0.2, 0.5, -0.84)),
                  (1, (0.22, 0.20, 0.95), (0.28, -0.40, 0.88), (0.05, 0.85, 0.52), (-0.2, 0.5, -0.84))]}
    for s, rows in legs.items():
        thigh, shin, toes, top = (through(u, [(r[0], unit(r[k])) for r in rows])
                                  for k in (1, 2, 3, 4))
        p.point(s + "UpLeg", s + "Leg", thigh)
        p.point(s + "Leg", s + "Foot", shin)
        p.hold(s + "Foot", frame(toes, top) @ frame(Z, Y).T)
    none = (None, None, None)
    lying = ((-0.95, 0.02, -0.10), (-0.98, 0.02, 0.18), (0.18, 0.0, 0.98))
    spread = ((0.80, -0.14, -0.58), (0.84, -0.02, -0.54), (0.0, -1.0, 0.0))
    arms(p, u, {
        "Right": [(0, *none), (0.10, (-0.42, -0.88, -0.10), (-0.42, -0.62, 0.66), (-0.86, 0.35, -0.2)),
                  (0.30, (-0.58, -0.76, 0.28), (-0.66, 0.62, 0.42), (-0.75, -0.62, 0.2)),
                  (0.50, (-0.88, -0.28, -0.10), (-0.78, 0.55, 0.28), (-0.50, -0.70, 0.5)), (0.70, *lying), (1, *lying)],
        "Left": [(0, *none), (0.10, (0.48, -0.50, 0.72), (-0.66, 0.10, 0.74), (0.74, 0.12, 0.66)),
                 (0.29, (0.52, 0.20, 0.84), (-0.70, -0.14, 0.68), (0.45, 0.65, 0.60)),
                 (0.40, (0.50, 0.48, 0.74), (-0.10, -0.28, 0.95), (0.62, 0.74, 0.28)),
                 (0.50, (0.35, 0.82, 0.42), (0.45, 0.84, 0.28), (0.20, 0.22, -0.95)), (0.70, *spread), (1, *spread)]})
    swing_loin(p, limp=float(curve(u, (0, 0), (0.45, 0), (0.72, 1), (1, 1))))


CLIPS = {"walking": (WALK, walking), "running": (RUN, running), "attack": (0.75, attack), "flinch": (0.75, flinch),
         "fidget": (0.75, fidget), "death": (0.625, death)}
SETTLE = {"walking", "death"}
