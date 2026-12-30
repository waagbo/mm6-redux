"""Posing a hand-built skeleton: turns, limbs that reach, planted feet and clips as tables of moments, for a
humanoid (Pose.body, leg, feet, arm; gait; grip for a staff; drape for a cape, and flow), for a body on jointed legs
(JointedLeg; Pose.planted, lying, bend; crawl) and for one with wings, a neck and a tail (Pose.wing, curl; looped for
the beat).

Plain numpy, no Blender. Everything is in glTF axes and in the model's own units, with its feet at y 0 (a flyer
hovers, so its ground is lower: build.ground): x the creature's left, y up, z its front. A pose is kept as each
bone's turn away from the rest pose, so a direction or a place written in a creature's file is read off the rest
pose's renders and the sprite's frames.
"""
import math

import numpy as np

FPS = 80                                        # keys a second in every clip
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


def through(u, points):
    """The value at share u of a curve through (share, value) points, numbers or vectors.

    The curve passes every point without overshooting and without stopping at it (a monotone cubic), so a
    body keyed at the sprite's six moments moves through them and does not halt at each one."""
    pts = sorted(((float(s), np.asarray(v, float)) for s, v in points), key=lambda p: p[0])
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


def curve(u, *points):
    """through(), with the points written out: curve(u, (0, 0), (0.42, 5), (1, 0))."""
    return through(u, points)


def looped(u, values):
    """The value at share u of a cycle that repeats, where value k of n is met in the middle of its share, as a sprite
    frame's pose is."""
    n = len(values)
    return through(u % 1.0, [((k + 0.5) / n, values[k % n]) for k in range(-2, n + 2)])


def partly(R, share):
    """That share (0 to 1) of the turn R; a half turn, whose axis that does not tell, is given back whole."""
    v = np.array([R[2, 1] - R[1, 2], R[0, 2] - R[2, 0], R[1, 0] - R[0, 1]])
    return rot(v, angle(R) * share) if np.linalg.norm(v) > 1e-9 else np.eye(3) if angle(R) < 90 else R


def halfway(R):
    """The turn that done twice is R."""
    return partly(R, 0.5)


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


def two_bones(a, b, to, pole, most):
    """The way of the first of two bones, a and b long, and where the second ends, when they reach along `to`, or as near
    as `most` of their length lets them, with the joint between them towards `pole`."""
    d = float(np.clip(np.linalg.norm(to), abs(a - b) + 1e-4, (a + b) * most))
    u = unit(to)
    v = unit(np.asarray(pole, float) - np.dot(pole, u) * u)
    c = float(np.clip((a * a + d * d - b * b) / (2 * a * d), -1, 1))
    return c * u + math.sqrt(1 - c * c) * v, d * u


def elbow(joints, side):
    """The way an elbow points as the creature stands."""
    way, out = (joints[side + b] - joints[side + "Arm"] for b in ("Hand", "ForeArm"))
    return unit(out - np.dot(out, unit(way)) * unit(way))


class Skeleton:
    """Bones as (name, head joint, tail joint, parent) over a table of joints, a parent before its children; the
    first is the root, which carries the whole body. leaves: (name, bone) for a tip past a bone's end, which moves
    no skin: the checks and the viewer's ragdoll look for one."""

    def __init__(self, joints, bones, leaves=()):
        self.joints = {k: np.array(v, float) for k, v in joints.items()}
        self.leaves = list(leaves)
        self.names = [b[0] for b in bones]
        self.root = self.names[0]
        self.parent = {b[0]: b[3] for b in bones} | dict(self.leaves)
        self.head = {b[0]: self.joints[b[1]] for b in bones}
        self.tail = {b[0]: self.joints[b[2]] for b in bones}
        self.skin = {}                              # bone -> places of skin that it leads (build.py fills it in)
        self.out = {}                               # bone -> the way its third axis points, where that matters (a net's)

    @classmethod
    def humanoid(cls, joints, extra=()):
        """The rigging service's bones and names, without its "mixamorig:", because the checks (clip_hits,
        keep_ground) look for them."""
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
        return cls(joints, bones, [("HeadTop_End", "Head")] + [
            (s + n, s + p) for s in SIDES for n, p in (("HandMiddle4", "Hand"), ("Toe_End", "ToeBase"))])


class JointedLeg:
    """A leg of femur, tibia and tarsus, as an insect or a spider has: it swings about the body's up at its root
    and bends in its own plane at the root, the knee and the ankle.

    A pose of it is five angles away from the rest pose, in degrees: yaw (+ turns it to the creature's left), lift
    (+ raises it), knee and ankle (+ opens the joint, - folds the claw in under the body), and roll, which tips the
    plane it bends in out of the upright (+ sends the claw towards the tail, on either side)."""

    STIFF = np.array([1.0, 1.0, 1.0, 2.0, 6.0])     # how much each angle minds being changed: the roll most

    REST = (0, 0, 0, 0, 0)

    def __init__(self, skeleton, bones):
        self.bones, self.parent = bones, skeleton.parent[bones[0]]
        self.joints = [skeleton.head[b] for b in bones]
        self.skin = [skeleton.skin[b] for b in bones]
        self.claw = self.skin[-1][self.skin[-1][:, 1].argmin()]     # the point it stands on
        out = (self.claw - self.joints[0]) * [1, 0, 1]
        self.out = unit(out) * (1 if out[0] > 0 else -1)    # the axis it rolls about
        self.across = unit(np.cross(out, Y))        # the axis its three joints bend about

    def turns(self, angles):
        """The turn of each part in its parent's frame."""
        yaw, lift, knee, ankle, roll = angles
        return [rot(Y, yaw) @ rot(self.out, roll) @ rot(self.across, lift), rot(self.across, knee), rot(self.across, ankle)]

    def posed(self, angles, points=None):
        """Its three joints, its claw and (points: a list for each part) other places on it, in the body's frame."""
        R, at, joints, moved = np.eye(3), self.joints[0], [], []
        ends = self.joints[1:] + [self.claw]
        for k, turned in enumerate(self.turns(angles)):
            R = R @ turned
            joints.append(at)
            if points is not None:
                moved.append(at + (points[k] - self.joints[k]) @ R.T)
            at = at + R @ (ends[k] - self.joints[k])
        return (joints, at) if points is None else (joints, at, np.concatenate(moved))

    def reach(self, place, prefer=REST):
        """The angles that bring the claw to a place in the body's frame, or towards it, and stay as near to the
        preferred ones as that allows. Five angles for three measures: there are always some to spare."""
        prefer = np.asarray(prefer, float)
        angles, give = prefer.copy(), np.diag(1 / self.STIFF)
        for _ in range(12):
            joints, claw = self.posed(angles)
            out = rot(Y, angles[0]) @ self.out
            across = rot(out, angles[4]) @ rot(Y, angles[0]) @ self.across
            J = np.radians(np.stack([np.cross(Y, claw - joints[0]), *(np.cross(across, claw - j) for j in joints),
                                     np.cross(out, claw - joints[0])], 1))
            miss = place - claw + J @ (angles - prefer)
            step = prefer + give @ J.T @ np.linalg.solve(J @ give @ J.T + 1e-7 * np.eye(3), miss) - angles
            angles = angles + step * min(1.0, 25 / max(np.abs(step).max(), 1e-9))
        return angles


class Pose:
    """local[bone]: its turn about its rest joint in its parent's frame, and how it is squeezed, if it is; a bone's
    world turn is its parent's world times its own."""

    def __init__(self, skeleton):
        self.sk = skeleton
        self.local = {}
        self.hung = {}                              # chain of cloth bones -> how drape() hung it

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

    def squeeze(self, bone, across=1.0, high=1.0):
        """Make a bone's skin, with all that hangs on it, `across` times as wide from its left to its right as it is at
        rest, and `high` times as thick the other way: a sleeve pressed flat. After the bone is posed: what is posed
        later does not know of it. The bone has to lie square to x at rest, or Blender cannot key it."""
        up = np.cross(unit(self.sk.tail[bone] - self.sk.head[bone]), X)
        S = np.eye(3) + (across - 1) * np.outer(X, X) + (high - 1) * np.outer(up, up)
        self.local[bone] = self.local.get(bone, np.eye(4)) @ about(S, self.sk.head[bone])

    def lowest_skin(self, *bones):
        """The height of the lowest skin that those bones lead."""
        return min(float((self.world(b)[1, :3] @ self.sk.skin[b].T).min() + self.world(b)[1, 3]) for b in bones)

    def stand(self, *bones):
        """Put the whole body on the ground by the lowest skin that those bones lead: for a fall, whose height the legs
        decide. Then place what a hand holds and hang the cloth, which must not be what he stands on."""
        self.local.setdefault(self.sk.root, np.eye(4))[1, 3] -= self.lowest_skin(*bones)

    # ---- the body

    def body(self, shift=(0, 0, 0), bow=0.0, twist=0.0, tilt=0.0, spine=(0, 0, 0), neck=(0, 0, 0), hips=None):
        """Move and turn the hips (or give their whole turn as `hips`), bend the spine by (bow, twist, tilt)
        shared by its three bones and the neck and head by `neck`, shared by the two."""
        self.local["Hips"] = about(turn(bow, twist, tilt) if hips is None else hips, self.sk.head["Hips"], shift)
        for b in ("Spine", "Spine1", "Spine2"):
            self.turn(b, turn(*(np.asarray(spine, float) / 3)))
        for b in ("Neck", "Head"):
            self.turn(b, turn(*(np.asarray(neck, float) / 2)))

    # ---- jointed legs

    def leg_lowest(self, leg, angles):
        """The height of a leg's lowest skin if it were bent to those angles."""
        m = self.world(leg.parent)
        return float((leg.posed(angles, leg.skin)[2] @ m[1, :3]).min() + m[1, 3])

    def planted(self, leg, claw, prefer=JointedLeg.REST):
        """The angles that put a claw at a place in the world, with no skin of the leg below it: as the leg tilts,
        another point of its tip becomes the lowest."""
        back = np.linalg.inv(self.world(leg.parent))
        want, aim = float(claw[1]), np.asarray(claw, float).copy()
        for _ in range(4):
            angles = leg.reach((back @ np.append(aim, 1))[:3], prefer)
            off = want - self.leg_lowest(leg, angles)
            aim[1] = np.clip(aim[1] + off, want - 0.1, want + 0.1)      # a place out of reach is not chased
        return angles

    def lying(self, leg, angles):
        """Those angles with the lift changed so far that the leg's lowest point lies on the ground."""
        angles = np.asarray(angles, float)
        by = lambda d: self.leg_lowest(leg, angles + [0, d, 0, 0, 0])
        spread = np.arange(-60, 61, 2.0)
        heights = np.array([by(d) for d in spread])
        cross = np.flatnonzero(heights[:-1] * heights[1:] <= 0)
        if not len(cross):
            return angles + [0, spread[np.abs(heights).argmin()], 0, 0, 0]
        k = cross[np.abs(spread[cross]).argmin()]
        a, b = heights[k], heights[k + 1]
        return angles + [0, spread[k] + 2.0 * a / (a - b), 0, 0, 0]

    def bend(self, leg, angles):
        for bone, R in zip(leg.bones, leg.turns(angles)):
            self.local[bone] = about(R, self.sk.head[bone])

    # ---- wings, necks and tails

    def wing(self, bones, R):
        """Turn a wing as one sheet so that its turn in the world is R. Its root and its arm each take half of what
        that is against the body, so that the skin between body and wing is wrung at neither."""
        half = halfway(self.R(self.sk.parent[bones[0]]).T @ R)
        self.turn(bones[0], half)
        self.turn(bones[1], half)

    def curl(self, bones, bow=0.0, twist=0.0):
        """Bend a chain of bones by these degrees in all, each bone by its share (turn() has the signs, for what
        points forward: a tail goes up with a bow of +)."""
        for b in bones:
            self.turn(b, turn(bow / len(bones), twist / len(bones)))

    # ---- a humanoid's legs

    def leg(self, side, ankle, pitch=0.0, yaw=0.0, toes=None):
        """Put an ankle at a place, or as near as the leg reaches, the knee bent forward and the sole turned:
        pitch + lifts the heel, yaw + turns the toes to the creature's left. toes: the toes' own pitch in the
        world; left out, they go with the foot."""
        up, low, foot = (side + b for b in ("UpLeg", "Leg", "Foot"))
        a = np.linalg.norm(self.sk.head[low] - self.sk.head[up])
        b = np.linalg.norm(self.sk.head[foot] - self.sk.head[low])
        h = self.joint(up)
        thigh, end = two_bones(a, b, np.asarray(ankle, float) - h, rot(Y, yaw * 0.6) @ Z, 0.9985)
        self.point(up, low, thigh)
        self.point(low, foot, h + end - self.joint(low))
        self.hold(foot, rot(Y, yaw) @ rot(X, pitch))
        if toes is not None:
            self.hold(side + "ToeBase", rot(Y, yaw) @ rot(X, toes))

    def on_ball(self, side, ball, pitch, yaw=0.0):
        """Where the ankle is when the ball of the foot is at `ball` and the heel is lifted by `pitch` about it."""
        return np.asarray(ball, float) + rot(Y, yaw) @ rot(X, pitch) @ (
            self.sk.head[side + "Foot"] - self.sk.head[side + "ToeBase"])

    def feet(self, u, table):
        """Both feet at share u of a clip in which they step. table: side -> [(share, how far the ball of the foot is
        from its rest place, heel lift, yaw)]."""
        for s, rows in table.items():
            off, pitch, yaw = (through(u, [(r[0], r[k]) for r in rows]) for k in (1, 2, 3))
            ball = self.sk.head[s + "ToeBase"] + off
            self.leg(s, self.on_ball(s, ball, float(pitch), float(yaw)), pitch=float(pitch), yaw=float(yaw),
                     toes=min(0.0, float(pitch)) if off[1] < 0.02 else float(pitch) * 0.6)

    # ---- limbs in the air

    def legs(self, u, table):
        """Legs that stand on nothing, as the falling and the dead have them. table: side -> [(share, the way of the
        thigh, of the shin, of the toes, and of the foot's upper side)]."""
        for s, rows in table.items():
            thigh, shin, toes, top = (through(u, [(r[0], unit(r[k])) for r in rows]) for k in (1, 2, 3, 4))
            self.point(s + "UpLeg", s + "Leg", thigh)
            self.point(s + "Leg", s + "Foot", shin)
            self.hold(s + "Foot", frame(toes, top) @ frame(Z, Y).T)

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

    def reach(self, side, wrist, pole):
        """Bring a wrist to a place, or as near as the arm reaches, with the elbow towards `pole`; the hand goes with the
        forearm."""
        up, low, hand = (side + b for b in ("Arm", "ForeArm", "Hand"))
        upper, lower = self.halves(side, wrist, pole)
        self.point(up, low, upper)
        self.point(low, hand, lower)

    def halves(self, side, wrist, pole):
        """The ways of the upper arm and the forearm that bring a wrist to a place, or as near as the arm reaches, with
        the elbow towards `pole`."""
        up, low, hand = (side + b for b in ("Arm", "ForeArm", "Hand"))
        a = np.linalg.norm(self.sk.head[low] - self.sk.head[up])
        b = np.linalg.norm(self.sk.head[hand] - self.sk.head[low])
        upper, end = two_bones(a, b, np.asarray(wrist, float) - self.joint(up), pole, 0.998)
        return upper, end - a * upper

    def arms(self, u, table):
        """Arms that hold nothing at share u of a clip. table: side -> [(share, the way of the upper arm, of the
        forearm)]; None is as the creature stands."""
        head = self.sk.head
        for s, rows in table.items():
            for k, (bone, child) in enumerate(((s + "Arm", s + "ForeArm"), (s + "ForeArm", s + "Hand")), 1):
                self.point(bone, child, through(u, [(r[0], unit(head[child] - head[bone] if r[k] is None else r[k]))
                                                    for r in rows]))

    def wrists(self, u, table):
        """The same by where the wrists are. table: side -> [(share, the place of the wrist, the way of the elbow)]."""
        for s, rows in table.items():
            place = through(u, [(r[0], self.sk.head[s + "Hand"] if r[1] is None else r[1]) for r in rows])
            pole = through(u, [(r[0], elbow(self.sk.head, s) if r[2] is None else unit(r[2])) for r in rows])
            self.reach(s, place, pole)

    # ---- a held staff or blade

    def grip(self, side, fist, along, pole, held):
        """Bring a fist to a place with the staff in it pointing `along`. held is (the middle of the grip, the way the
        staff points) in the rest pose; pole is the way the elbow points.

        Where the hand sits round the staff is free: it goes where the wrist bends least and the forearm rolls least
        away from how the arm carries it, which counts less. The forearm takes over the hand's roll, so the wrist only
        bends. Both grow past any arm's measure when the staff points along the forearm: then
        give the fist another place or the elbow another way."""
        up, low, hand = (side + b for b in ("Arm", "ForeArm", "Hand"))
        head, (middle, staff) = self.sk.head, held
        upper_rest, fore_rest = head[low] - head[up], head[hand] - head[low]
        a, b = np.linalg.norm(upper_rest), np.linalg.norm(fore_rest)
        shoulder, fist, along = self.joint(up), np.asarray(fist, float), unit(along)
        carried, straight = self.R(self.sk.parent[up]), between(staff, along)

        def reached(about):
            """(How bad, the turn of the hand, the way of the upper arm, of the forearm and the forearm's turn)."""
            turned = rot(along, about) @ straight
            upper, end = two_bones(a, b, fist - turned @ (middle - head[hand]) - shoulder, pole, 0.998)
            fore = unit(end - a * upper)
            wrist = between(turned @ fore_rest, fore)
            arm = between(carried @ upper_rest, upper) @ carried
            rolled = angle((between(arm @ fore_rest, fore) @ arm).T @ wrist @ turned)
            return angle(wrist) ** 2 + 0.4 * rolled ** 2, turned, upper, fore, wrist @ turned

        best = min(range(-180, 180, 10), key=lambda t: reached(t)[0])
        low_end, high_end = best - 10.0, best + 10.0
        for _ in range(20):
            third = (high_end - low_end) / 3
            if reached(low_end + third)[0] < reached(high_end - third)[0]:
                high_end -= third
            else:
                low_end += third
        _, turned, upper, fore, forearm = reached((low_end + high_end) / 2)
        self.arm(side, upper, fore, forearm @ staff, staff)
        self.hold(hand, turned)

    def fists(self, u, table, held):
        """What the hands hold at share u of a clip. table: side -> [(share, the place of the fist, the way of what it
        holds, the way of the elbow)]; None is as the creature stands. held: side -> grip()'s held."""
        for s, rows in table.items():
            still = *held[s], elbow(self.sk.head, s)
            rows = [(r[0], *(still[k] if r[k + 1] is None else r[k + 1] for k in range(3))) for r in rows]
            self.grip(s, through(u, [(r[0], r[1]) for r in rows]),
                      *(through(u, [(r[0], unit(r[k])) for r in rows]) for k in (2, 3)), held[s])

    # ---- cloth

    def balls(self, *limbs, skins=()):
        """What cloth lies on, as balls, for drape(). limbs: (joint, joint, radius at the first, at the second), balls
        along the line between two joints, the first a bone's; skins: (bone, radius, how many), balls on the skin that a
        bone leads, for what is no round limb (other cloth). Returns their middles in the world as posed, their
        middles at rest and their radii."""
        posed, rest, wide = [], [], []
        for a, b, ra, rb in limbs:
            steps = np.linspace(0, 1, max(2, 1 + round(np.linalg.norm(self.sk.joints[b] - self.sk.joints[a]) / 0.035)))
            ends = [self.joint(n) if n in self.sk.head else (self.world(o) @ np.append(self.sk.joints[n], 1))[:3]
                    for n, o in ((a, a), (b, a))]
            for k in steps:
                posed.append(ends[0] + (ends[1] - ends[0]) * k)
                rest.append(self.sk.joints[a] + (self.sk.joints[b] - self.sk.joints[a]) * k)
                wide.append(ra + (rb - ra) * k)
        for bone, radius, many in skins:
            at, m = self.sk.skin[bone], self.world(bone)
            at = at[::max(1, len(at) // many)]
            posed.extend(at @ m[:3, :3].T + m[:3, 3])
            rest.extend(at)
            wide.extend([radius] * len(at))
        return np.array(posed), np.array(rest), np.array(wide)

    def drape(self, bones, balls, side=1, lean=0.0, sway=0.0, bend=35.0, fold=40.0, clear=-0.004):
        """Let a chain of cloth bones hang. side: +1 for cloth behind what it covers (a cape), -1 for cloth before it (an
        apron). It hangs straight down, or `lean` degrees out from that (a number, or one for each bone), and `sway`
        degrees to the creature's left; what it would pass through pushes it farther out, bone by bone. `bend` is the
        most by which a bone turns from the one above it before that. Cloth that would reach below the ground, as a cape
        does when its wearer crouches, or that is pushed out by more than `fold` degrees against the bone above, as by a
        raised heel, leans out as a whole: its lowest bone alone would stick out as a tail and dig its edges in.

        What is pushed clear is the skin the bones lead (140 points or so for each), judged along the front-to-back line
        of the bone the chain hangs on. Skin that at rest is already nearer than the balls' radii may stay so. `clear` is
        how much farther off than at rest the cloth has to stay, from a hand's breadth below its root on down: at the
        root itself it cannot give way."""
        head, parent = self.sk.head, self.sk.parent[bones[0]]
        world = self.world(parent)
        back = np.linalg.inv(world)
        middles, at_rest, wide = balls
        middles = middles @ back[:3, :3].T + back[:3, 3]
        down = back[:3, :3] @ -Y
        plumb = side * math.degrees(math.atan2(-down[2], -down[1])) if math.hypot(down[1], down[2]) > 0.2 else 0.0
        plumb = plumb + 360 if plumb < -180 else plumb
        lean = np.broadcast_to(np.asarray(lean, float), (len(bones),))

        def depth(at, mid):
            """How far each point is on the wrong side of the balls."""
            low, top = at[:, :2].min(0), at[:, :2].max(0)
            by = ((mid[:, :2] > low - wide[:, None]) & (mid[:, :2] < top + wide[:, None])).all(1)
            if not by.any():
                return np.full(len(at), -np.inf)
            off = at[:, None, :2] - mid[None, by, :2]
            high = wide[by] ** 2 - (off ** 2).sum(-1)
            deep = side * (at[:, None, 2] - mid[None, by, 2]) + np.sqrt(np.maximum(high, 0))
            return np.where(high > 0, deep, -np.inf).max(1)

        skins = [self.sk.skin.get(b, self.sk.tail[b][None]) for b in bones]
        skins = [s[::max(1, len(s) // 140)] for s in skins]
        root = head[bones[0]][1]
        allowed = [np.maximum(depth(s, at_rest), 0) + np.interp(root - s[:, 1], [0.05, 0.15], [0.004, -clear]) for s in skins]
        turned = lambda out: rot(Z, sway) @ rot(X, side * out)

        def hung(more):
            """(Each bone's angle, how bad that is: 0 is good) with the chain leaning out `more` degrees farther."""
            joint, before, angles, bad = head[bones[0]], 0.0, [], 0.0
            for bone, skin, free, own in zip(bones, skins, allowed, lean):
                placed = lambda out: joint + (skin - head[bone]) @ turned(out).T
                deep = lambda out: float((depth(placed(out), middles) - free).max())
                start = out = float(np.clip(plumb + own + more, before - bend, before + bend))
                if deep(start) > 0:
                    tries, depths = np.arange(start, start + 91, 3.0), []
                    while len(depths) < len(tries) and not (depths and depths[-1] <= 0):
                        depths.append(deep(tries[len(depths)]))
                    out = tries[int(np.argmin(depths))]
                    if min(depths) <= 0:                    # between the last that fouls and the first that does not
                        low, high = out - 3.0, out
                        for _ in range(6):
                            half = (low + high) / 2
                            low, high = (half, high) if deep(half) > 0 else (low, half)
                        out = high
                under = -float((placed(out) @ world[1, :3]).min()) - world[1, 3]
                bad = max(bad, under * 300, out - before - fold if angles else 0)
                joint, before = joint + turned(out) @ (self.sk.tail[bone] - head[bone]), out
                angles.append(out)
            return angles, bad

        angles, bad = hung(0.0)
        if bad > 0:
            tries = [(more, *hung(more)) for more in np.arange(4.0, 49.0, 4.0)]
            more, angles, bad = next((t for t in tries if t[2] <= 0), min(tries, key=lambda t: t[2]))
            if bad <= 0:
                low, high = more - 4.0, more
                for _ in range(5):
                    half = (low + high) / 2
                    low, high = (low, half) if hung(half)[1] <= 0 else (half, high)
                angles = hung(high)[0]
        self.hang(bones, side, sway, angles)

    def loose(self, bone, middle, at, turned, share):
        """Take a bone out of its parent's hands, as a head that comes off: `share` (0 to 1) of the way from where that
        carries it to where its rest place `middle` is at `at` and it is turned by `turned`, in the world."""
        carried = self.world(bone)
        R = carried[:3, :3] @ partly(carried[:3, :3].T @ turned, share)
        place = carried[:3, :3] @ middle + carried[:3, 3]
        self.local[bone] = (np.linalg.inv(self.world(self.sk.parent[bone]))
                            @ about(R, middle, place + share * (at - place) - middle))

    def hang(self, bones, side, sway, angles):
        """Turn a chain of cloth bones to those angles, in degrees out from the line of the bone it hangs on."""
        parent = self.R(self.sk.parent[bones[0]])
        self.hung[tuple(bones)] = side, sway, np.array(angles, float)
        for bone, out in zip(bones, angles):
            self.hold(bone, parent @ rot(Z, sway) @ rot(X, side * out))


def flow(poses, loop):
    """Make the cloth that drape() hung in the poses of a clip move as cloth does. Each pose hangs it alone, and what
    touches it now at the hem and now farther up makes it jump from one to the next. Here each bone goes as far out as
    the farthest that it needs within four poses to either side, and gets there smoothly: never less far out than a
    pose asked for, so still clear of what pushed it. loop: the last pose is the first again; otherwise the first and
    the last stay as they are."""
    n, reach = len(poses) - 1, 4

    def near(k):
        """The poses within reach of pose k."""
        wide = reach if loop else min(reach, k, n - k)
        return [j % n if loop else j for j in range(k - wide, k + wide + 1)]

    for bones, (side, *_) in poses[0].hung.items():
        far = np.array([p.hung[bones][2] for p in poses])
        most = np.array([far[near(k)].max(0) for k in range(n + 1)])
        for k, pose in enumerate(poses):
            wide = len(near(k)) // 2
            share = np.cos(math.pi / 2 * np.arange(-wide, wide + 1) / (wide + 1)) ** 2
            smoothed = share @ most[near(k)] / share.sum()          # beside an end, that end would pull it in
            pose.hang(bones, side, pose.hung[bones][1], np.maximum(smoothed, far[k]))


def swung(k, front, back, speed):
    """Where a foot in the air is, k of the way from `back` to `front`: a cubic that leaves and meets the ground at
    the slide's own `speed` (per unit of k), so the foot neither stops nor skids."""
    return ((1 + 2 * k) * (1 - k) ** 2 * back + k * (1 - k) ** 2 * speed
            + k * k * (3 - 2 * k) * front + k * k * (k - 1) * speed)


def crawl(u, *, stride, duty, lift):
    """(how far ahead of its rest place, how high) a claw is, at share u of its own cycle, which starts as it lands.
    stride and duty as in gait(). Keep stride x duty, the ground a claw sweeps, shorter than the gap between the tips
    of neighbouring legs, or the legs cross at the ends of their sweeps."""
    u, reach = u % 1.0, stride * duty / 2
    if u < duty:
        return reach - stride * u, 0.0
    k = (u - duty) / (1 - duty)
    return swung(k, reach, -reach, -stride * (1 - duty)), lift * math.sin(math.pi * k)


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
            z = swung(k, front, back, -stride * (1 - duty))
            if run:
                y = lift * float(through(k, [(0, 0), (0.35, 1.0), (0.65, 0.72), (1, 0)]))
                pitch = float(through(k, [(0, heel), (0.32, heel + 30), (0.72, 8), (1, 0)]))
            else:
                y = lift * math.sin(math.pi * k) ** 1.3
                pitch = float(through(k, [(0, heel), (0.2, heel + 6), (0.65, -4), (1, 0)]))
            toes = -14 * math.sin(math.pi * k)
        pose.leg(s, pose.on_ball(s, ball + [0, y, z], pitch), pitch=pitch, toes=toes)
