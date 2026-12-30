"""The Ghost (Ghost: Ghost, Evil Spirit and Specter), rigged by hand for build.py.

A skeleton in a torn shroud that hangs in the air. There is no body in it: the model is two sheets, the cape behind and
the jerkin with its tatters before, that meet in the shoulders and the sleeves, with a skull and two bare forearms. So
nothing has to be kept out of anything, and the shroud is not let fall as cloth but moulded (blob.py): each clip says
where a place on it goes. Skull, forearms and hands are stiff, and hang on an armature that only this file knows (FIGURE).

All bones start at one point, as the Ooze's: the viewer then shows his death clip, and no ragdoll. Places are in the
model's units, x his left, y up from the lowest tatter as he stands, z his front; his ground is a hover below that.
"""
import numpy as np

from blob import Net
from posing import SIDES, X, Y, Z, Pose, Skeleton, curve, looped, rot, smooth, through

PX = 1.8965 / 241               # a pixel of the sprite, whose first frame is 241 high
GROUND = -30 * PX               # and hangs 30 above the ground: "hover" in monsters.json, as a share of his height

# ------------------------------------------------------------------ the armature

REST = {k: np.array(v, float) for k, v in {
    "Hips": (0, 0.95, 0.24), "Spine": (0, 1.05, 0.24), "Spine1": (0, 1.18, 0.24), "Spine2": (0, 1.32, 0.24),
    "Neck": (0, 1.54, 0.23), "Head": (0, 1.63, 0.24), "HeadTop": (0, 1.87, 0.26),
    "Shoulder": (0.05, 1.53, 0.21), "Arm": (0.165, 1.53, 0.215), "ForeArm": (0.275, 1.375, 0.30),
    "Hand": (0.398, 1.226, 0.52), "HandEnd": (0.47, 1.09, 0.70)}.items()}
_joints = {k: REST[k] for k in ("Hips", "Spine", "Spine1", "Spine2", "Neck", "Head", "HeadTop")}
_bones = [("Hips", "Hips", "Spine", None), ("Spine", "Spine", "Spine1", "Hips"), ("Spine1", "Spine1", "Spine2", "Spine"),
          ("Spine2", "Spine2", "Neck", "Spine1"), ("Neck", "Neck", "Head", "Spine2"), ("Head", "Head", "HeadTop", "Neck")]
for _s, _sign in SIDES.items():
    _joints |= {_s + k: REST[k] * [_sign, 1, 1] for k in ("Shoulder", "Arm", "ForeArm", "Hand", "HandEnd")}
    _bones += [(_s + a, _s + a, _s + b, up) for a, b, up in (
        ("Shoulder", "Arm", "Spine2"), ("Arm", "ForeArm", _s + "Shoulder"), ("ForeArm", "Hand", _s + "Arm"),
        ("Hand", "HandEnd", _s + "ForeArm"))]
FIGURE = Skeleton(_joints, _bones)

# ------------------------------------------------------------------ the skin

# the stiff ones, and what of the armature each goes with. They are not called ForeArm and Hand: what is, the checks measure
# along, and these have no length
STIFF = {"Skull": "Head"} | {s + own: s + b for s in SIDES for own, b in (("Bones", "ForeArm"), ("Fingers", "Hand"))}
JOINTS = {"Body": (0, 1.0, 0.24), "BodyEnd": (0, 1.05, 0.24)}
BONES = [("Body", "Body", "BodyEnd", None), *((b, "Body", "BodyEnd", "Body") for b in STIFF)]
HOOD = 1.66                     # from here up all goes with the head


def bare(at):
    """Which places are on the bones that stick out of the sleeves."""
    x, y, z = np.abs(at[:, 0]), at[:, 1], at[:, 2]
    return (x > 0.32) & (z > 0.40) & (y > 1.0) & (y < 1.775) & (z + 0.55 * (x - 0.36) > 0.415)


def nearest(at, a, b):
    """The places on the line between two places that are nearest to others."""
    return a + np.clip((at - a) @ (b - a) / ((b - a) @ (b - a)), 0, 1)[:, None] * (b - a)


def line(at, a, b):
    """How far places are from the line between two others."""
    return np.linalg.norm(at - nearest(at, a, b), axis=1)


def before(at):
    """How far a place belongs to the sheet before him (1) and not to the cape behind (0)."""
    x, y, z = np.abs(at[:, 0]), at[:, 1], at[:, 2]
    high = np.interp(x, [0, 0.2, 0.3, 0.4], [0.16, 0.165, 0.25, 0.36])
    low = np.interp(x, [0, 0.2, 0.3, 0.4], [0.10, 0.14, 0.21, 0.30])
    return smooth((z - low - (high - low) * smooth((y - 0.4) / 0.4)) / 0.06 + 0.5)


def midway(at, out):
    """For places on a thin sheet, the places midway to its other side."""
    to = at.copy()
    for some in np.array_split(np.arange(len(at)), len(at) // 500 + 1):
        far = np.linalg.norm(at[some, None] - at, axis=2) + 9 * (out[some] @ out.T > -0.3)
        near = np.argsort(far, axis=1)[:, :6]
        d = np.take_along_axis(far, near, 1)
        w = np.where(d < 0.06, 1 / (d + 0.004) ** 2, 0)
        some, w, near = some[w.sum(1) > 0], w[w.sum(1) > 0], near[w.sum(1) > 0]
        to[some] = (w[:, :, None] * at[near]).sum(1) / w.sum(1, keepdims=True)
    return (at + to) / 2


class Shroud(Net):
    """The net over what is not stiff. A bone on the one sheet moves no skin of the other, and both layers of a sheet
    alike, or its lining comes out through it: they lie 0.014 apart."""

    def measure(self, at, out, root):
        self.soft = ~bare(at) & (at[:, 1] < HOOD + 0.02)
        super().measure(at[self.soft], out[self.soft], root)

    def shares(self):
        """Both layers by the places midway between them, so that they go together."""
        out, at, places = np.zeros((len(self.soft), len(self.names))), self.at, self.places
        self.at = midway(at, self.out)
        self.places = self.at[np.linalg.norm(at[:, None] - places, axis=2).argmin(0)]
        out[self.soft] = super().shares()
        self.at, self.places = at, places
        return out

    @staticmethod
    def distance(at, out, place, facing):
        apart = np.abs(before(at) - before(np.asarray(place)[None])) * smooth((1.45 - at[:, 1]) / 0.1)
        return np.linalg.norm(at - place, axis=1) + 0.3 * apart

    def mould(self, pose, shape):
        """Cloth gets no thinner as it swings, though the shapes below move both layers alike and so press them together."""
        super().mould(pose, shape)
        self.keys[-1][3][:, 2] = 1


NET = Shroud("Shroud", 0.115, 0.115)


def skin(s):
    y, stiff = s.at[:, 1], bare(s.at)
    s.give((y >= HOOD - 0.03) & ~stiff, "Skull", smooth((y - HOOD + 0.03) / 0.03))
    for side, sign in SIDES.items():
        own = stiff & (sign * s.at[:, 0] > 0)
        s.give(own, side + "Bones")
        a, b = _joints[side + "ForeArm"], _joints[side + "Hand"]
        along = (s.at - a) @ (b - a) / ((b - a) @ (b - a))
        s.give(own, side + "Fingers", smooth((along - 0.97) / 0.10))
        # the sleeve's end, which the net is too wide for where the elbow bends
        s.give(~stiff & (sign * s.at[:, 0] > 0.2), side + "Bones",
               smooth(along / 0.35) * (1 - smooth((line(s.at, a, b) - 0.05) / 0.07)))
    print("RIG   stiff:", {b: int((s.weights[:, s.column[b]] > 0.5).sum()) for b in STIFF})


def inwards(at, out):
    """How far the skin faces what the cloth hangs round, -1 to 1: its lining does, and not its outside. Down where he is
    two sheets that is what lies between them, at the shoulders the arm in the sleeve, and above them the neck."""
    x, y, z = np.abs(at[:, 0]), at[:, 1], at[:, 2]
    front, high = 2 * before(at) - 1, smooth((y - 1.10) / 0.12)
    own = np.stack([x, y, z], 1)
    arm = nearest(own, REST["Arm"], REST["ForeArm"])
    sleeve = smooth((x - 0.15) / 0.06)[:, None]
    neck = np.stack([0 * x, np.minimum(y, 1.75), 0.24 - 0.10 * front * (1 - smooth((y - 1.52) / 0.06))], 1)
    round_it = neck * (1 - sleeve) + arm * sleeve
    low = np.stack([0 * x, y, 0.05 - 0.5 * front], 1)
    way = own - round_it * high[:, None] - low * (1 - high[:, None])
    way[:, 0] *= np.sign(at[:, 0])
    return -(way * out).sum(1) / np.maximum(np.linalg.norm(way, axis=1), 1e-6)


ONE_SIDED = True                # the shroud's two layers cross where it is stretched: see mend.py
DARK = (34, 34, 35)
GREY = (96, 98, 96), (140, 142, 141), (200, 200, 200)


def mend(s):
    """What the generator painted wrong, for mend.py: it lined the shroud and the hood in the grey of the outside, where
    the sprite has charcoal and round the skull hardly anything but dark."""
    ahead = np.where((before(s.at) > 0.5) & (s.at[:, 1] < 1.5), 0.35 - s.out[:, 2], 1.0)        # its lining looks back
    bones = line(np.abs(s.at * [1, 0, 0]) + s.at * [0, 1, 1], REST["ForeArm"], REST["Hand"]) - 0.05
    return [(np.stack([inwards(s.at, s.out) - 0.1, ahead, np.where(bare(s.at), -1.0, bones)], 1), GREY, DARK, 0.35)]


# ------------------------------------------------------------------ how the shroud goes with the armature

TRUNK = ("Hips", "Spine", "Spine1", "Spine2", "Neck", "Head")
HEIGHTS = ((1.00, 0.05), (1.12, 0.06), (1.25, 0.06), (1.52, 0.05), (1.60, 0.05))    # where one hands over to the next


def moved(m, at):
    return at @ m[:3, :3].T + m[:3, 3]


def trunk(fig, at):
    """Where the places go with the trunk, the neck and the head."""
    out = moved(fig.world("Hips"), at)
    for b, (high, wide) in zip(TRUNK[1:], HEIGHTS):
        k = smooth((at[:, 1] - high + wide) / (2 * wide))[:, None]
        out = out * (1 - k) + moved(fig.world(b), at) * k
    return out


def arm(fig, side, at):
    """Where the places go with an arm."""
    up, low = (fig.sk.head[side + b] for b in ("Arm", "ForeArm"))
    bend = low - up
    k = smooth(0.5 + (at - low) @ (bend / np.linalg.norm(bend)) / 0.12)[:, None]
    return moved(fig.world(side + "Arm"), at) * (1 - k) + moved(fig.world(side + "ForeArm"), at) * k


def off_arm(side, at):
    """How far places are from an arm's bones as he stands."""
    up, low, hand = (REST[b] * [SIDES[side], 1, 1] for b in ("Arm", "ForeArm", "Hand"))
    return np.minimum(line(at, up, low), line(at, low, hand))


CUFF = 0.36                     # the x of a sleeve's end
# how much less the cloth goes up, and sideways, with the arm, and how far below
LIFT, DRAG = (0.55, 1.25), (0.75, 0.95)


def worn(fig, at):
    """Where the places go with the armature: what lies on an arm goes with it, and what hangs under it is lifted and
    drawn along, less and less the farther down it is."""
    base = out = trunk(fig, at)
    for side, sign in SIDES.items():
        up, low, hand = (fig.sk.head[side + b] for b in ("Arm", "ForeArm", "Hand"))
        x = np.clip(sign * at[:, 0], abs(up[0]), CUFF)
        held = np.stack([np.interp(x, [abs(q[0]) for q in (up, low, hand)], [q[k] for q in (up, low, hand)])
                         for k in range(3)], 1)                     # the place on the arm that it hangs under
        held[:, 0] *= sign
        goes = arm(fig, side, held) - trunk(fig, held)
        below = np.maximum(held[:, 1] - at[:, 1], 0)
        level = 1 - DRAG[0] * smooth(below / DRAG[1])
        share = np.stack([level, 1 - LIFT[0] * smooth(below / LIFT[1]), level], 1)
        hung = base + goes * share * smooth((sign * at[:, 0] - 0.12) / 0.17)[:, None]
        near = off_arm(side, at)
        lies = (1 - smooth((near - 0.05) / 0.10)) * smooth((sign * at[:, 0] - 0.12) / 0.08)
        lies = np.maximum(lies, smooth((sign * at[:, 0] - 0.32) / 0.03) * smooth((at[:, 2] - 0.36) / 0.05)
                          * (1 - smooth((near - 0.06) / 0.05)))[:, None]
        mine = hung * (1 - lies) + arm(fig, side, at) * lies
        out = np.where((sign * at[:, 0] > 0)[:, None], mine, out)
    return out


# ------------------------------------------------------------------ how it billows

# the ridge of the tail from the side, (z, y) from under the jerkin to the tip, in the six frames he hangs in
TAIL = np.array([
    [(-0.03, 0.80), (-0.10, 0.60), (-0.25, 0.42), (-0.46, 0.28), (-0.69, 0.11)],        # far out behind: as modelled
    [(-0.03, 0.80), (-0.09, 0.59), (-0.20, 0.39), (-0.32, 0.17), (-0.39, -0.10)],
    [(-0.03, 0.80), (-0.08, 0.59), (-0.16, 0.37), (-0.21, 0.13), (-0.18, -0.16)],       # hanging down
    [(-0.03, 0.80), (-0.10, 0.60), (-0.21, 0.39), (-0.27, 0.15), (-0.21, -0.14)],
    [(-0.03, 0.80), (-0.07, 0.59), (-0.18, 0.38), (-0.34, 0.18), (-0.53, -0.03)],
    [(-0.03, 0.80), (-0.09, 0.60), (-0.24, 0.42), (-0.45, 0.27), (-0.70, 0.08)]])
SWING = [0.0, 0.04, 0.21, 0.36, 0.40, 0.10]     # how far the tatters before him swing forward at their tips
WIDE = [0.0, 0.32, 0.72, 0.80, 0.72, 0.14]      # how much wider the hem is than as modelled


def ridge(at):
    """(Where along the tail's ridge places are, 0 under the jerkin to 4 at its tip, how near they are to it: 1 on it, 0 at
    the cape's edges, and how far they are off it, in z and y)."""
    t = np.linspace(0, 4, 161)
    way = np.stack([np.interp(t, range(5), TAIL[0][:, k]) for k in (0, 1)], 1)
    apart = (at[:, 2, None] - way[:, 0]) ** 2 + (at[:, 1, None] - way[:, 1]) ** 2
    near = apart.min(1)
    share = np.exp((near[:, None] - apart) / 0.05 ** 2)             # not the nearest place, or the cloth goes in jerks
    along = share @ t / share.sum(1)
    off = at[:, [2, 1]] - np.stack([np.interp(along, t, way[:, k]) for k in (0, 1)], 1)
    return along, 1 - smooth(np.sqrt(near) / 0.42) * smooth((0.85 - at[:, 1]) / 0.1), off


def heading(way):
    """Which way a line of (z, y) goes at each of its places, in radians."""
    return np.unwrap(np.arctan2(*np.gradient(way, axis=0).T[::-1]))


def strewn(at, n, degrees, short=1.0, top=1.42):
    """How far places go when the strands they hang on swing up: n: the way each swings, degrees: how far, short: how
    much of a strand's length is left to be seen, top: the height that they hang from."""
    d, a = np.maximum(top - at[:, 1], 0)[:, None], np.radians(degrees)[:, None]
    return d * (short * np.sin(a) * n + (1 - short * np.cos(a)) * Y)


def off_first(rows, u):
    """What those six rows give at a share of a round, less what they give at its start, for he stands as he is modelled."""
    return looped(u, rows) - np.asarray(rows[0], float)


def swayed(at, tail, swing, wide, aside=0.0):
    """How far the shroud is from where it hangs as modelled. tail: how the ridge of its tail goes, five rows of (z, y);
    swing: how far the tatters before him go forward; wide: how much wider the hem gets; aside: how far the hem goes to
    his left, a number or (cape, tatters)."""
    x, y, z = at.T
    front = before(at)
    down = np.clip((0.95 - y) / 0.90, 0, 1.05)
    along, back, off = ridge(at)
    go = np.stack([np.interp(along, range(5), tail[:, k]) for k in (0, 1)], 1)
    a = np.interp(along, range(5), heading(TAIL[0] + tail) - heading(TAIL[0])) * back      # its folds turn with the ridge
    c, s = np.cos(a), np.sin(a)
    turned = np.stack([c * off[:, 0] - s * off[:, 1], s * off[:, 0] + c * off[:, 1]], 1) - off
    out = np.zeros_like(at)
    out[:, 2] = (go[:, 0] * (0.30 + 0.70 * back) + turned[:, 0]) * (1 - front) + front * swing * down ** 2
    out[:, 1] = (go[:, 1] * (0.15 + 0.85 * back) + turned[:, 1]) * (1 - front) + front * 0.10 * abs(swing) * down ** 3
    out[:, 0] = x * wide * (1 - 0.45 * front) * smooth(down / 0.75)
    out[:, 1] += 0.20 * wide * (1 - front) * smooth((np.abs(x) - 0.08) / 0.25) * down ** 2      # its corners rise with that
    out[:, 0] += np.dot(np.broadcast_to(aside, 2), [1 - front, front]) * down ** 1.5
    return out


def hanging(u, much=1.0):
    """swayed()'s numbers at a share of his round."""
    return off_first(TAIL, u) * much, float(off_first(SWING, u)) * much, float(off_first(WIDE, u)) * much


def dress(p, fig, change):
    """Pose the bones: the stiff ones as the armature's, the net's by where `change` sends the shroud."""
    for own, b in STIFF.items():
        p.local[own] = fig.world(b)
    NET.mould(p, change)


# ------------------------------------------------------------------ the clips
# A sprite frame of six lasts a sixth of the clip; its pose is met in the middle of it: 0.083, 0.25, 0.417, ...

FIRST = 1 / 12                  # he stands as in the first frame, so his rounds begin in its middle
PACE = 2.4 / 1.4                # the viewer plays the walk that many times as fast for the Ghost, who flies 2.4 m a second
WALK = 0.75 * PACE              # so that the shroud billows in it at the sprite's pace, 0.75 s. The Evil Spirit (2.6 m) and the
                                # Specter (3.0) have the same clip and billow faster, in 0.69 and 0.64 s
BOB = [0.0, 0.02, 0.0, -0.02, -0.04, -0.02]             # his head goes up and down by a few pixels
RISES = [0.0, 0.7, 1.0, 0.6, -0.1, -0.3]                # the left hand rises and sinks, the right a little after it


def hovering(p, u, lean=0.0, much=1.0):
    u = u + FIRST
    fig = Pose(FIGURE)
    fig.body(shift=(0, float(off_first(BOB, u)), 0), bow=lean, neck=(-0.7 * lean, 0, 0))
    for side, late in (("Left", 0.0), ("Right", 0.17)):
        k = float(looped(u - late, RISES) - looped(FIRST - late, RISES))
        fig.turn(side + "ForeArm", rot(X, -9 * k))
        fig.turn(side + "Hand", rot(X, -16 * k))
    sway = hanging(u, much)
    dress(p, fig, lambda at: worn(fig, at) + swayed(at, *sway))


def walking(p, u):
    hovering(p, u)


def running(p, u):
    hovering(p, u, lean=12, much=0.7)


def fidget(p, u):
    hovering(p, u)


def hands(fig, u, table):
    """Bend the hands: side -> [(share, degrees up from the forearm's line, degrees to his left)]."""
    for s, rows in table.items():
        up, left = (float(through(u, [(r[0], r[k]) for r in rows])) for k in (1, 2))
        fig.turn(s + "Hand", rot(Y, left) @ rot(X, -up))


def billows(u, *rows):
    """swayed()'s numbers at a share of a clip that starts and ends as he stands: rows of (share, which of the six frames
    the tail hangs as, how far the tatters swing, how much wider the hem, how far aside the cape and the tatters)."""
    still = TAIL[0]
    rows = [(0, 0, 0.0, 0.0, (0, 0)), *rows, (1, 0, 0.0, 0.0, (0, 0))]
    tail = curve(u, *((r[0], TAIL[r[1]] - still) for r in rows))
    return (tail, *(curve(u, *((r[0], np.array(r[k], float)) for r in rows)) for k in (2, 3, 4)))


# the right edge of the shroud as the hand sweeps across: at heights on it, how far that goes out to his right, and up. It
# is drawn out to a point at his waist, and the hem comes up under it
SWEPT = ([0.0, 0.24, 0.52, 0.81, 1.00, 1.19, 1.38], [-0.04, 0.06, 0.20, 0.40, 0.52, 0.30, 0.0],
         [0.32, 0.26, 0.16, 0.06, 0.0, -0.06, 0.0])


def swept(at, much):
    """How far places go with the sleeve that trails behind the right hand."""
    x, y, _ = at.T
    side = smooth((0.02 - x) / 0.36) ** 1.5
    far = np.interp(y, SWEPT[0], SWEPT[1]) * side
    high = np.interp(y, SWEPT[0], SWEPT[2]) * side + 0.24 * np.clip((0.95 - y) / 0.9, 0, 1) ** 2 * (1 - side)
    return much * np.stack([-far, high, -0.15 * far], 1)


def attack(p, u):
    # the right hand comes up (1), goes high to the side as he leans towards it, the left before the chest (2, 3), sinks out
    # to the side (4), is swept across the hip to the left with the sleeve trailing (5), and both hang again (6)
    fig = Pose(FIGURE)
    fig.body(shift=curve(u, (0, (0, 0, 0)), (0.25, (0.02, 0, 0)), (0.42, (0.02, 0.0, 0)), (0.58, (0.03, 0, 0)),
                         (0.75, (0.05, 0, 0)), (1, (0, 0, 0))),
             twist=float(curve(u, (0, 0), (0.083, -4), (0.25, -16), (0.42, -20), (0.58, -8), (0.75, 34), (0.92, 4), (1, 0))),
             tilt=float(curve(u, (0, 0), (0.083, 1), (0.25, 8), (0.42, 9), (0.58, 3), (0.75, -2), (1, 0))),
             neck=curve(u, (0, (0, 0, 0)), (0.25, (0, 14, -5)), (0.42, (0, 16, -5)), (0.75, (0, -8, 0)), (1, (0, 0, 0))))
    fig.wrists(u, {
        "Right": [(0, None, None), (0.083, (-0.40, 1.38, 0.44), (-0.6, -0.8, 0)), (0.25, (-0.61, 1.62, 0.28), (-0.4, -0.9, 0.1)),
                  (0.42, (-0.57, 1.70, 0.28), (-0.5, -0.8, 0.1)), (0.58, (-0.62, 1.54, 0.30), (-0.3, -0.9, 0)),
                  (0.67, (-0.30, 1.32, 0.60), (-0.6, -0.7, 0)), (0.75, (0.08, 1.15, 0.52), (-0.8, -0.5, 0.2)),
                  (0.84, (-0.20, 1.18, 0.58), (-0.8, -0.5, 0)), (0.92, (-0.36, 1.23, 0.52), None), (1, None, None)],
        "Left": [(0, None, None), (0.083, (0.37, 1.26, 0.48), None), (0.25, (0.12, 1.46, 0.56), (0.3, -0.8, 0.5)),
                 (0.42, (0.06, 1.56, 0.56), (0.3, -0.8, 0.5)), (0.58, (0.36, 1.28, 0.46), None),
                 (0.75, (0.36, 1.16, 0.36), (0.9, -0.2, -0.4)), (0.92, (0.39, 1.23, 0.50), None), (1, None, None)]})
    hands(fig, u, {"Right": [(0, 0, 0), (0.083, 55, -30), (0.25, 40, -15), (0.42, 40, 0), (0.58, 15, -35), (0.67, 10, 10),
                             (0.75, 5, 50), (0.84, 0, 20), (1, 0, 0)],
                   "Left": [(0, 0, 0), (0.25, 10, -20), (0.42, 20, -30), (0.58, 0, 0), (0.75, -25, 0), (1, 0, 0)]})
    sway = billows(u, (0.083, 1, 0.05, 0.12, (0.04, 0.03)), (0.25, 2, 0.10, 0.45, (0.01, 0.02)),
                   (0.42, 2, 0.10, 0.50, (0.0, 0.02)), (0.58, 3, 0.10, 0.80, (0.02, 0.0)),
                   (0.75, 4, 0.10, 0.10, (0.02, 0.0)), (0.92, 4, 0.10, 0.60, (-0.02, 0.0)))
    trail = float(curve(u, (0, 0), (0.60, 0), (0.75, 1), (0.84, 0.45), (0.92, 0.10), (1, 0)))

    def change(at):
        return worn(fig, at) + swayed(at, *sway) + swept(at, trail)
    dress(p, fig, change)


def struck(fig, u, table):
    """Both arms thrown up. table: [(share, right wrist, how far that hand is bent up, left wrist, the same)]. The hands
    point out to the sides."""
    fig.wrists(u, {s: [(r[0], r[k], None if r[k] is None else (sign * 0.1, -1, -0.1)) for r in table]
                   for s, sign, k in (("Right", -1, 1), ("Left", 1, 3))})
    hands(fig, u, {s: [(r[0], r[k], 0 if r[k - 1] is None else sign * 45) for r in table]
                   for s, sign, k in (("Right", -1, 2), ("Left", 1, 4))})


def flinch(p, u):
    # both arms go out (1) and up (2), highest with the body bent to its left and the head thrown back (3), and sink again
    fig = Pose(FIGURE)
    k = float(curve(u, (0, 0), (0.083, 0.15), (0.25, 0.6), (0.42, 1), (0.58, 0.5), (0.75, 0.12), (1, 0)))
    fig.body(shift=(0.0, 0.05 * k, -0.03 * k), tilt=4 * k, spine=(-9 * k, 0, -8 * k), neck=(-22 * k, 6 * k, 0))
    struck(fig, u, [(0, None, 0, None, 0), (0.083, (-0.38, 1.33, 0.46), 30, (0.41, 1.25, 0.48), 30),
                    (0.25, (-0.38, 1.50, 0.42), 60, (0.42, 1.32, 0.46), 35),
                    (0.42, (-0.31, 1.86, 0.32), 20, (0.46, 1.62, 0.38), 25),
                    (0.58, (-0.38, 1.54, 0.40), 45, (0.42, 1.40, 0.44), 45),
                    (0.75, (-0.39, 1.31, 0.47), 30, (0.41, 1.26, 0.48), 30),
                    (0.92, None, 8, None, 8), (1, None, 0, None, 0)])
    sway = billows(u, (0.083, 1, 0.02, 0.40, (0, 0)), (0.25, 2, 0.05, 0.70, (0.0, 0.0)),
                   (0.42, 2, 0.10, 0.55, (-0.04, -0.02)), (0.58, 3, 0.15, 1.00, (0.0, 0)),
                   (0.75, 3, 0.20, 1.00, (-0.04, 0)), (0.92, 5, 0.06, 0.40, (0, 0)))
    dress(p, fig, lambda at: worn(fig, at) + swayed(at, *sway))


# the heap he ends as: how high over the ground what was at a height is, and how far out from under his neck
HEAP = [0.0, 0.3, 0.6, 0.9, 1.2, 1.45], [0.012, 0.07, 0.15, 0.24, 0.30, 0.34], [0.54, 0.46, 0.36, 0.26, 0.21, 0.16]


def heap(at, middle):
    """The shroud fallen together round a place on the ground, in folds: the sheet before him lies before that place and
    the cape behind it, so that no cloth lies in other cloth."""
    x, y, _ = at.T
    front = before(at)
    a = np.clip(x / 0.40, -1, 1) * np.pi / 2
    a = front * a + (1 - front) * (np.where(x < 0, -np.pi, np.pi) - a)
    fold = np.cos(6 * a + 1.5 * np.sin(2 * a + 1)) * smooth((1.0 - y) / 0.5)     # the net is too wide for folds higher up
    out = np.interp(y, HEAP[0], HEAP[2]) * (1 + 0.10 * fold)
    high = np.interp(y, HEAP[0], HEAP[1]) * (1 + 0.25 * fold)
    return np.stack([middle[0] + out * np.sin(a), GROUND + high, middle[2] + 0.85 * out * np.cos(a)], 1)


def death(p, u):
    # arms out (1), up (2) and highest (3), the shroud spreads (4), the body falls and it opens wide over him (5), and all
    # of it lies in a low heap on the ground, skull and hands on top
    fig = Pose(FIGURE)
    fall = float(curve(u, (0, 0), (0.30, 0.03), (0.50, 0.05), (0.70, -0.13), (0.90, -0.92), (0.98, -1.50), (1, -1.50)))
    k = float(curve(u, (0, 0), (0.10, 0.15), (0.30, 0.6), (0.50, 1), (0.70, 0.9), (0.90, 0.3), (1, 0)))
    down = float(curve(u, (0, 0), (0.70, 0), (0.90, 0.35), (0.98, 1), (1, 1)))
    fig.body(shift=(-0.03 * k - 0.05 * down, fall, -0.02 * k), tilt=4 * k, spine=(-9 * k, 0, -8 * k),
             neck=(-20 * k - 38 * down, 0, -12 * down))
    struck(fig, u, [(0, None, 0, None, 0), (0.10, (-0.38, 1.35, 0.46), 35, (0.41, 1.26, 0.48), 30),
                    (0.30, (-0.37, 1.55, 0.40), 60, (0.42, 1.38, 0.44), 45),
                    (0.50, (-0.31, 1.88, 0.32), 20, (0.46, 1.65, 0.36), 25),
                    (0.70, (-0.36, 1.66, 0.34), 20, (0.50, 1.53, 0.36), 20),
                    (0.90, (-0.40, 0.84, 0.34), 60, (0.54, 0.72, 0.38), 20),
                    (0.98, (-0.42, 0.06, 0.36), 10, (0.30, -0.08, 0.46), 25),
                    (1, (-0.42, 0.06, 0.36), 10, (0.30, -0.08, 0.46), 25)])
    still = TAIL[0]
    tail = curve(u, (0, 0 * still), (0.10, TAIL[1] - still), (0.30, TAIL[2] - still), (1, TAIL[2] - still))
    swing, wide = (float(curve(u, *rows)) for rows in (
        ((0, 0), (0.30, 0.05), (0.50, 0.12), (0.70, 0.22), (1, 0.3)),
        ((0, 0), (0.10, 0.45), (0.30, 0.65), (0.50, 0.75), (0.70, 0.6), (0.90, 0.2), (1, 0.2))))
    blown = float(curve(u, (0, 0), (0.30, 0), (0.50, 0.05), (0.70, 0.24), (0.90, 1), (1, 1)))
    lies = float(curve(u, (0, 0), (0.86, 0), (0.98, 1), (1, 1)))
    middle = moved(fig.world("Spine2"), REST["Neck"][None])[0]

    def change(at):
        flies = worn(fig, at) + swayed(at, tail, swing, wide)
        # he falls faster than the shroud: it opens to both sides of him, but for the tail that hangs down, and for the
        # jerkin and what is under it, which only swings up before him at the end. Nothing of it gets wider than the hem
        front, (along, back, _), aside = before(at), ridge(at), smooth((np.abs(at[:, 0]) - 0.05) / 0.25)
        n = np.zeros_like(at)
        n[:, 0] = np.clip(at[:, 0] / 0.32, -1, 1)
        n[:, 2] = (2 * front - 1) * np.sqrt(1 - n[:, 0] ** 2)
        much = blown * (1 - 0.8 * back * smooth((along - 0.8) / 2.5) * (1 - front) * (1 - aside))
        still_on = front * (1 - aside) * (1 - blown ** 2)
        much *= 1 - still_on
        flies += strewn(at, n, much * (76 + 10 * n[:, 0] ** 2), 1 - 0.45 * much[:, None], 1.34 - 0.42 * still_on)
        # what reaches the ground runs out along it, before him or behind
        over = flies[:, 1] - GROUND - 0.015
        up = (np.hypot(over, 0.3 * blown * smooth((1.40 - at[:, 1]) / 0.4)) - over) / 2
        flies += up[:, None] * (Y + 0.7 * (2 * front - 1)[:, None] * Z)
        on = lies * smooth((1.53 - at[:, 1]) / 0.12)
        for sd in SIDES:                                            # sleeves stay on the arms
            on = on * smooth((off_arm(sd, at) - 0.04) / 0.16)
        return flies * (1 - on[:, None]) + heap(at, middle) * on[:, None]
    dress(p, fig, change)


CLIPS = {"walking": (WALK, walking), "running": (0.75, running), "attack": (0.75, attack), "flinch": (0.75, flinch),
         "fidget": (0.75, fidget), "death": (0.625, death)}
SETTLE = set()          # none: he hovers, and in the death the heap lies on the ground
