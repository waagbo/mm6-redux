"""Posing a hand-built skeleton: turns, limbs that reach, planted feet and clips as tables of moments.

Plain numpy, no Blender. Everything is in glTF axes and in the model's own units, with the ground at y 0:
x the creature's left, y up, z its front. A pose is kept as each bone's turn away from the rest pose, so a
direction or a place written in a creature's file is read off the rest pose's renders and the sprite's frames.
"""
import math

import numpy as np

X, Y, Z = np.eye(3)
SIDES = {"Left": 1.0, "Right": -1.0}            # the sign of x on each side


def unit(v):
    v = np.asarray(v, float)
    return v / np.linalg.norm(v)


def rot(axis, degrees):
    """The turn by `degrees` about `axis`, right-handed."""
    x, y, z = unit(axis)
    c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
    return np.array([[c + x * x * (1 - c), x * y * (1 - c) - z * s, x * z * (1 - c) + y * s],
                     [y * x * (1 - c) + z * s, c + y * y * (1 - c), y * z * (1 - c) - x * s],
                     [z * x * (1 - c) - y * s, z * y * (1 - c) + x * s, c + z * z * (1 - c)]])


def turn(bow=0.0, twist=0.0, tilt=0.0):
    """bow: + tips the head forward; twist: + turns the front to the creature's left; tilt: + leans to its right."""
    return rot(Z, tilt) @ rot(Y, twist) @ rot(X, bow)


def between(a, b):
    """The smallest turn that takes direction a to direction b."""
    a, b = unit(a), unit(b)
    v, c = np.cross(a, b), float(np.dot(a, b))
    s = np.linalg.norm(v)
    if s < 1e-9:
        return np.eye(3) if c > 0 else rot(np.cross(a, X if abs(a[0]) < 0.9 else Y), 180)
    return rot(v, math.degrees(math.atan2(s, c)))


def angle(R):
    return math.degrees(math.acos(float(np.clip((np.trace(R) - 1) / 2, -1, 1))))


def frame(along, out):
    """A turn's columns: along, out (made square to it), and their cross."""
    a = unit(along)
    o = unit(np.asarray(out, float) - np.dot(out, a) * a)
    return np.stack([a, o, np.cross(a, o)], 1)


def smooth(x):
    x = np.clip(x, 0.0, 1.0)
    return x * x * (3 - 2 * x)


def through(u, points, loop=False):
    """The value at share u of a curve through (share, value) points, numbers or vectors.

    The curve passes every point without overshooting and without stopping at it (a monotone cubic), so a
    body keyed at the sprite's six moments moves through them and does not halt at each one. With loop=True
    the points are one turn of a cycle of length 1."""
    pts = sorted(((float(s), np.asarray(v, float)) for s, v in points), key=lambda p: p[0])
    if loop:
        pts = [(s - 1, v) for s, v in pts] + pts + [(s + 1, v) for s, v in pts]
        u = u % 1.0
    if len(pts) == 1 or u <= pts[0][0]:
        return pts[0][1]
    if u >= pts[-1][0]:
        return pts[-1][1]
    t = np.array([p[0] for p in pts])
    v = np.stack([p[1] for p in pts])
    h = np.diff(t)
    d = np.diff(v, axis=0) / h.reshape(-1, *[1] * (v.ndim - 1))
    k = int(np.clip(np.searchsorted(t, u, side="right") - 1, 0, len(h) - 1))

    def slope(i):
        if i == 0 or i == len(t) - 1:
            return np.zeros_like(v[0])
        a, b = d[i - 1], d[i]
        w1, w2 = 2 * h[i] + h[i - 1], h[i] + 2 * h[i - 1]
        with np.errstate(divide="ignore", invalid="ignore"):
            m = (w1 + w2) / (w1 / a + w2 / b)
        return np.where(a * b > 0, m, 0.0)

    s = (u - t[k]) / h[k]
    return ((1 + 2 * s) * (1 - s) ** 2 * v[k] + s * (1 - s) ** 2 * h[k] * slope(k)
            + s * s * (3 - 2 * s) * v[k + 1] + s * s * (s - 1) * h[k] * slope(k + 1))


def about(R=None, pivot=None, move=None):
    """The 4x4 that turns by R about pivot and then moves."""
    m = np.eye(4)
    if R is not None:
        m[:3, :3] = R
    if pivot is not None:
        m[:3, 3] = pivot - m[:3, :3] @ pivot
    if move is not None:
        m[:3, 3] += np.asarray(move, float)
    return m


class Skeleton:
    """Bones as (name, head joint, tail joint, parent) over a table of joints. Bone names are the rigging
    service's, without its "mixamorig:", because the checks (clip_hits, keep_ground) look for them."""

    def __init__(self, joints, extra=()):
        self.joints = {k: np.array(v, float) for k, v in joints.items()}
        bones = [("Hips", "Hips", "Spine", None), ("Spine", "Spine", "Spine1", "Hips"),
                 ("Spine1", "Spine1", "Spine2", "Spine"), ("Spine2", "Spine2", "Neck", "Spine1"),
                 ("Neck", "Neck", "Head", "Spine2"), ("Head", "Head", "HeadTop", "Neck")]
        for s in SIDES:
            for part, end, parent in (("Shoulder", "Arm", "Spine2"), ("Arm", "ForeArm", s + "Shoulder"),
                                      ("ForeArm", "Hand", s + "Arm"), ("Hand", "HandEnd", s + "ForeArm"),
                                      ("UpLeg", "Leg", "Hips"), ("Leg", "Foot", s + "UpLeg"),
                                      ("Foot", "ToeBase", s + "Leg"), ("ToeBase", "ToeEnd", s + "Foot")):
                bones.append((s + part, s + part, s + end, parent))
        bones += list(extra)
        self.bones = bones
        self.leaves = [("HeadTop_End", "Head")] + [(s + n, s + p) for s in SIDES
                                                  for n, p in (("HandMiddle4", "Hand"), ("Toe_End", "ToeBase"))]
        self.names = [b[0] for b in bones]
        self.parent = {b[0]: b[3] for b in bones} | dict(self.leaves)
        self.head = {b[0]: self.joints[b[1]] for b in bones}
        self.tail = {b[0]: self.joints[b[2]] for b in bones}


class Pose:
    """local[bone]: its turn about its rest joint in its parent's frame; a bone's world turn is its parent's
    world times its own."""

    def __init__(self, skeleton):
        self.sk = skeleton
        self.local = {}

    def world(self, bone):
        m = np.eye(4)
        while bone:
            if bone in self.local:
                m = self.local[bone] @ m
            bone = self.sk.parent[bone]
        return m

    def R(self, bone):
        return self.world(bone)[:3, :3] if bone else np.eye(3)

    def joint(self, bone):
        m = self.world(bone)
        return m[:3, :3] @ self.sk.head[bone] + m[:3, 3]

    def turn(self, bone, R):
        """Turn a bone further, in its own rest axes."""
        self.local[bone] = self.local.get(bone, np.eye(4)) @ about(R, self.sk.head[bone])

    def hold(self, bone, R):
        """Turn a bone about its joint so that its turn in the world is R."""
        parent = self.R(self.sk.parent[bone])
        self.local[bone] = about(parent.T @ R, self.sk.head[bone])

    def point(self, bone, child, direction):
        """Turn a bone the shortest way so that its child's joint lies along `direction`."""
        parent = self.R(self.sk.parent[bone])
        self.hold(bone, between(parent @ (self.sk.head[child] - self.sk.head[bone]), direction) @ parent)

    # ---- the body

    def body(self, shift=(0, 0, 0), bow=0.0, twist=0.0, tilt=0.0, spine=(0, 0, 0), neck=(0, 0, 0), hips=None):
        """Move and turn the hips (or give their whole turn as `hips`), bend the spine by (bow, twist, tilt)
        shared by its three bones and the neck and head by `neck`, shared by the two."""
        self.local["Hips"] = about(turn(bow, twist, tilt) if hips is None else hips, self.sk.head["Hips"], shift)
        for b in ("Spine", "Spine1", "Spine2"):
            self.turn(b, turn(*(np.asarray(spine, float) / 3)))
        for b in ("Neck", "Head"):
            self.turn(b, turn(*(np.asarray(neck, float) / 2)))

    # ---- legs

    def leg(self, side, ankle, pitch=0.0, yaw=0.0, toes=None, knee=None):
        """Put an ankle at a place, the knee bent forward (or toward `knee`) and the sole turned: pitch + lifts
        the heel, yaw + turns the toes to the creature's left. toes: the toes' own pitch in the world; left
        out, they go with the foot."""
        up, low, foot = (side + b for b in ("UpLeg", "Leg", "Foot"))
        a = np.linalg.norm(self.sk.head[low] - self.sk.head[up])
        b = np.linalg.norm(self.sk.head[foot] - self.sk.head[low])
        h = self.joint(up)
        to = np.asarray(ankle, float) - h
        d = float(np.clip(np.linalg.norm(to), abs(a - b) + 1e-4, (a + b) * 0.9985))
        u = unit(to)
        pole = rot(Y, yaw * 0.6) @ Z if knee is None else np.asarray(knee, float)
        v = unit(pole - np.dot(pole, u) * u)
        c = float(np.clip((a * a + d * d - b * b) / (2 * a * d), -1, 1))
        self.point(up, low, c * u + math.sqrt(1 - c * c) * v)
        self.point(low, foot, h + d * u - self.joint(low))
        self.hold(foot, rot(Y, yaw) @ rot(X, pitch))
        if toes is not None:
            self.hold(side + "ToeBase", rot(Y, yaw) @ rot(X, toes))
        return np.linalg.norm(to) - d            # how far the leg falls short

    def on_ball(self, side, ball, pitch, yaw=0.0):
        """Where the ankle is when the ball of the foot is at `ball` and the heel is lifted by `pitch` about it."""
        return np.asarray(ball, float) + rot(Y, yaw) @ rot(X, pitch) @ (
            self.sk.head[side + "Foot"] - self.sk.head[side + "ToeBase"])

    # ---- arms

    def arm(self, side, upper, fore, out, out_rest, give=0.6):
        """Point the upper arm and the forearm, and turn the forearm so that the side of it that faces
        `out_rest` in the rest pose faces `out`: for things strapped to a forearm, a shield or a blade.

        The forearm's roll is shared: the upper arm turns about its own length as far as that lowers the bend
        at the elbow, weighed by `give` against the turn it puts on the shoulder, so neither joint is wrung."""
        up, low = side + "Arm", side + "ForeArm"
        head = self.sk.head
        fore_rest = head[side + "Hand"] - head[low]
        R = frame(fore, out) @ frame(fore_rest, out_rest).T
        self.point(up, low, upper)
        base, axis = self.R(up), unit(upper)

        def wrung(t):
            return angle((rot(axis, t) @ base).T @ R) ** 2 + give * t * t

        best = min(range(-150, 151, 10), key=wrung)
        best = min(np.arange(best - 9, best + 9.1, 1.0), key=wrung)
        self.hold(up, rot(axis, best) @ base)
        self.hold(low, R)


def gait(pose, u, *, stride, duty, lift, ahead=0.5, drop=0.0, bob=0.0, sway=0.0, lean=0.0, twist=0.0, tilt=0.0,
         spine_twist=0.0, spine_bow=0.0, heel=30.0, narrow=0.0, run=False):
    """One cycle of walking or running in place, both feet and the body; the left foot lands at u 0.

    stride: what a cycle covers, in model units: a foot on the ground slides back at exactly that speed, so it
    stands still in the viewer. duty: the share of the cycle a foot is down. ahead: how much of that slide lies
    in front of the foot's rest place. heel: how far the heel has peeled off when the foot leaves."""
    wave = math.cos(4 * math.pi * u)
    side = math.sin(2 * math.pi * u)
    lead = math.cos(2 * math.pi * u)                      # +1 when the left foot is in front
    pose.body(shift=(sway * side, -drop + (bob * wave if run else -bob * wave), 0), bow=lean,
              twist=-twist * lead, tilt=tilt * side, spine=(spine_bow, (twist + spine_twist) * lead, -tilt * side),
              neck=(-(lean + spine_bow) * 0.8, -spine_twist * lead, 0))
    for s in SIDES:
        f = (u + (0.0 if s == "Left" else 0.5)) % 1.0
        ball = pose.sk.head[s + "ToeBase"].copy()
        ball[0] -= SIDES[s] * narrow
        front, back = stride * duty * ahead, -stride * duty * (1 - ahead)
        toes = 0.0
        if f < duty:
            k = f / duty
            z, y = front + (back - front) * k, 0.0
            pitch = heel * max(0.0, (k - 0.55) / 0.45) ** 1.5
        else:
            k = (f - duty) / (1 - duty)
            speed = -stride * (1 - duty)                   # the slide's own speed, per unit of k
            # a cubic that leaves and meets the ground at the slide's speed, so the foot neither stops nor skids
            z = ((1 + 2 * k) * (1 - k) ** 2 * back + k * (1 - k) ** 2 * speed
                 + k * k * (3 - 2 * k) * front + k * k * (k - 1) * speed)
            if run:
                y = lift * float(through(k, [(0, 0), (0.35, 1.0), (0.65, 0.72), (1, 0)]))
                pitch = float(through(k, [(0, heel), (0.32, heel + 30), (0.72, 8), (1, 0)]))
            else:
                y = lift * math.sin(math.pi * k) ** 1.3
                pitch = float(through(k, [(0, heel), (0.2, heel + 6), (0.65, -4), (1, 0)]))
            toes = -14 * math.sin(math.pi * k)
        pose.leg(s, pose.on_ball(s, ball + [0, y, z], pitch), pitch=pitch, toes=toes)
