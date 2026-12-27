"""A body without limbs: a net of small bones all over its skin, moved in each clip by a shape that the creature's file
writes as a function from where a place on the body is to where it goes.

For a body that swells, sinks and runs, and grows arms out of its own skin (the Ooze). Plain numpy, no Blender; glTF
axes and the model's own units (posing.py).

Each bone does what the shape does to the skin round it: it goes where the shape takes its place, turns as the skin
there turns, and stretches as the skin there does along and across. The skin between shares the bones round it. So a
clip says nothing of bones; `Net.follow` says how far the skin is from the shape.

The bones all start at one point, the root's. Where a bone starts does not matter to what it does here, but it does to
the viewer, which makes a ragdoll's body out of the root and every bone that is long enough (creatures.gd). This body
would get one, a stiff board that tips over. A skeleton without any length gives it none, and it shows the death clip.
"""
import math

import numpy as np

from posing import X, Y, Z, smooth, unit

STEP = 0.35                 # how far from a bone's place its turn and stretch are measured, in gaps to the next bone
SQUEEZED = (0.05, 9.0)      # the least and the most a bone makes the skin smaller or larger, along and across it
THICK = (0.3, 3.0)          # and out of it
FADE = 0.35                 # over how much of its radius an arm's own bones hand over to the net round them
EVEN = 0.75                 # how far out, as a share of an arm's root, the skin is pulled the same everywhere as it
                            # grows; less stretches the tip's skin more and the root's less


class Arm:
    """The part of the net that an arm can grow out of: rings of bones round a point on the top, close together in the
    middle, where the tip comes from, and wide outside.

    name: of its bones, <name>_<ring>_<number>; middle: (x, z) of it; rings: [(radius, how many bones)], from the
    innermost out; root: the radius of the skin that becomes the arm, the rest up to the outermost ring runs in to its
    root; above: the height over which the skin belongs to the top; finer: radii within which the build halves the
    mesh's edges, once for each."""

    def __init__(self, name, middle, rings, root, above, finer=()):
        self.name, self.middle, self.rings, self.root = name, np.array(middle, float), rings, root
        self.edge, self.above, self.finer = rings[-1][0], above, finer

    def flat(self, at):
        """(how far from the middle, the degrees round it) of places."""
        d = at[:, [0, 2]] - self.middle
        return np.hypot(*d.T), np.degrees(np.arctan2(d[:, 1], d[:, 0])) % 360

    def on_top(self, at, radius):
        """Which places are on the top, within that radius of the middle."""
        return (at[:, 1] > self.above) & (self.flat(at)[0] < radius)

    def lay(self, at, out):
        """Its bones on a skin, as rows of (name, place, the way the skin faces, the way along it, how far it is to the
        next bone). The first is in the middle."""
        lid = np.flatnonzero(self.on_top(at, self.edge * (1 + FADE)) & (out[:, 1] > 0.2))
        self.top = float(at[lid, 1].mean())
        rows, inner = [], 0.0
        for k, (r, many) in enumerate(((0.0, 1), *self.rings)):
            for j in range(many):
                t = 2 * math.pi * j / many
                along = np.array([math.cos(t), 0, math.sin(t)])
                x, z = self.middle + r * along[[0, 2]]
                near = lid[np.argsort(np.hypot(at[lid, 0] - x, at[lid, 2] - z))[:12]]
                gap = min(2 * math.pi * r / many, r - inner) if k else self.rings[0][0]
                place, facing = (x, at[near, 1].mean(), z), unit(out[near].mean(0) + Y)
                rows.append((f"{self.name}_{k:02d}_{j}", place, facing, along, gap))
            inner = r
        return rows

    def shares(self, at):
        """How much of a place on the top goes to each of its bones: the two rings beside it, and in each the two bones
        beside it."""
        far, way = self.flat(at)
        radii = np.array([0.0, *(r for r, _ in self.rings)])
        count = np.array([1, *(n for _, n in self.rings)])
        first = np.cumsum([0, *count])
        ring = np.clip(np.searchsorted(radii, far, side="right") - 1, 0, len(radii) - 2)
        out = smooth((far - radii[ring]) / (radii[ring + 1] - radii[ring]))
        share, each = np.zeros((len(at), first[-1])), np.arange(len(at))
        for k, part in ((ring, 1 - out), (ring + 1, out)):
            turn = way / 360 * count[k]
            low = np.floor(turn).astype(int)
            on = smooth(turn - low)
            np.add.at(share, (each, first[k] + low % count[k]), part * (1 - on))
            np.add.at(share, (each, first[k] + (low + 1) % count[k]), part * on)
        return share

    def grown(self, at, tube, much):
        """Where the places go as the arm grows into `tube` (much: 0 not at all, 1 wholly; between, let the tube stand
        upright, for skin that is half flat turns inside out as an arm leans over)."""
        far, way = self.flat(at)
        share = np.log1p(far / (EVEN * self.root)) / math.log1p(1 / EVEN)
        bump = at[:, 1] - self.top
        arm = tube.place(np.minimum(share, 1.0), way, 0.3 * bump)
        arm[:, 1] = np.maximum(arm[:, 1], 0.4 * self.top)           # one that leans low lies on the body
        wide = tube.thick[0]
        k = np.clip((far - self.root) / (self.edge - self.root), 0, 1)
        r, c = wide + (self.edge - wide) * k, np.radians(way)
        flat = np.stack([self.middle[0] + r * np.cos(c), at[:, 1], self.middle[1] + r * np.sin(c)], 1)
        w = smooth((1.25 * self.root - far) / (0.5 * self.root))[:, None]
        on = smooth((at[:, 1] - 0.25 * self.top) / (0.2 * self.top)) * (far < self.edge) * smooth(much)
        return at + (w * arm + (1 - w) * flat - at) * on[:, None]


class Net:
    """name: of its bones, <name>_<number>_0; apart: how far they are from each other on the top and the sides; under:
    the same on the bottom, that nobody sees; arms: the parts of it that arms grow out of, each an Arm. Those must not
    overlap."""

    def __init__(self, name, apart, under, arms=()):
        self.name, self.apart, self.under, self.arms = name, apart, under, arms

    def measure(self, at, out, root):
        """Lay the net over a skin: its places, the way it faces at each, and where the root bone, Body, is."""
        self.at, self.out, self.keys = at, out, []
        for k, one in enumerate(self.arms):
            for other in self.arms[:k]:
                assert np.hypot(*(one.middle - other.middle)) >= one.edge + other.edge, (
                    f"the discs of {other.name} and {one.name} overlap")
        rows, self.own = [], np.zeros((len(at), len(self.arms)))
        for k, arm in enumerate(self.arms):
            far, _ = arm.flat(at)
            top = smooth(1.5 * at[:, 1] / arm.above - 1)            # over a third of that height, below and above it
            self.own[:, k] = top * (1 - smooth((far - arm.edge) / (FADE * arm.edge)))
            rows += arm.lay(at, out)
        self.own /= np.maximum(self.own.sum(1, keepdims=True), 1)
        self.first = len(rows)                                      # of the bones that are no arm's
        # those: the place that is farthest from all bones so far, until none is too far
        bottom = (out[:, 1] < -0.7) & (at[:, 1] < 0.35 * at[:, 1].max())
        reach = np.where(bottom, self.under, self.apart)
        gone = np.where(self.own.sum(1) > 0.5, 0.0, 1e6)
        while (gone > reach).any():
            v = int((gone / reach).argmax())
            along = Z if abs(out[v] @ Z) < 0.8 else Y
            rows.append((f"{self.name}_{len(rows) - self.first:03d}_0", at[v], out[v], along, reach[v]))
            gone = np.minimum(gone, self.distance(at, out, at[v], out[v]))
        self.names = [r[0] for r in rows]
        self.places, facing, along, self.wide = (np.array([r[k] for r in rows], float) for k in (1, 2, 3, 4))
        self.axes = frames(facing, along)                           # along the skin, across it, out of it
        root = np.asarray(root, float)
        ends = root + 0.05 * self.axes[:, :, 0]
        self.joints = {n: root for n in self.names} | {n + "_end": e for n, e in zip(self.names, ends)}
        self.bones = [(n, n, n + "_end", "Body") for n in self.names]
        print(f"RIG   {self.name}: {len(at)} vertices, {len(self.names)} bones, {self.first} of them for the arms")

    @staticmethod
    def distance(at, out, place, facing):
        """How far skin is from a place on it. What faces the other way, on the other side of a flat body, is counted as
        farther off."""
        return np.linalg.norm(at - place, axis=1) * (1 + 0.6 * (1 - out @ facing))

    def shares(self):
        """How much of each vertex each bone moves: the four round it."""
        out = np.zeros((len(self.at), len(self.names)))
        far = np.stack([self.distance(self.at, self.out, p, n)
                        for p, n in zip(self.places[self.first:], self.axes[self.first:, :, 2])], 1)
        order = np.argsort(far, axis=1)[:, :5]
        near = np.take_along_axis(far, order, 1)
        part = (1 - near[:, :4] / np.maximum(near[:, 4:], 1e-9)).clip(0) ** 2 + 1e-9
        np.put_along_axis(out, self.first + order[:, :4], part / part.sum(1, keepdims=True), 1)
        out *= 1 - self.own.sum(1, keepdims=True)
        first = 0
        for arm, own in zip(self.arms, self.own.T):
            share = arm.shares(self.at)
            out[:, first:first + share.shape[1]] = share * own[:, None]
            first += share.shape[1]
        self.by = np.argsort(-out, axis=1)[:, :4]                   # the most that a vertex of the file can have
        self.share = np.take_along_axis(out, self.by, 1)
        self.share /= self.share.sum(1, keepdims=True)
        return out

    def mould(self, pose, shape):
        """Move the bones of a pose as `shape`, a function of places (n, 3) that gives where each goes. A clip's poses
        are moulded in their order, and then `follow` goes over them."""
        step = (STEP * self.wide)[:, None]
        a, b, n = self.axes.transpose(2, 0, 1)
        ways = np.concatenate([self.places, *(self.places + s * step * w for w in (a, b, n) for s in (1, -1))])
        to = shape(ways).reshape(7, -1, 3)
        assert np.isfinite(to).all(), "the shape sends a place nowhere"
        da, db, dn = ((to[1 + 2 * k] - to[2 + 2 * k]) / (2 * step) for k in range(3))
        long = lambda v: np.linalg.norm(v, axis=1, keepdims=True)
        out = np.cross(da, db)
        out = np.where(long(out) < 1e-6, n, out)
        out /= long(out)
        # the turn that is nearest to what the skin does in its own plane, where it may also be sheared
        a2 = da + np.cross(db, out)
        a2 -= (a2 * out).sum(1, keepdims=True) * out
        a2 = np.where(long(a2) < 1e-6, frames(out)[:, :, 0], a2)
        a2 /= long(a2)
        turn = np.stack([a2, np.cross(out, a2), out], 2)
        size = np.stack([(d * turn[:, :, k]).sum(1) for k, d in enumerate((da, db, dn))], 1)
        self.keys.append((pose, to[0], turn, size, shape(self.at)))

    def follow(self, loop=False):
        """Go over the poses of a clip, one key after the other. Where the skin folds, as on the inside of a bend, it
        turns inside out for a moment, and a bone that did so with it would flip over between two keys. So each takes,
        of the turns that lay its axes along the skin's, the one that follows on from the key before, and squeezes the
        skin where that has it backwards, unless it is wide there: then it has turned over. What jumps are left are
        spread over a few keys. Gives how far each place of the skin is from the shape at each key."""
        poses, places, turns, sizes, wanted = zip(*self.keys)
        self.keys = []
        turns, sizes = np.array(turns), np.array(sizes)
        ways = np.array([(1, 1, 1), (1, -1, -1), (-1, 1, -1), (-1, -1, 1)], float)
        for k in range(1, len(turns)):
            same = np.einsum("nij,nij,wj->nw", turns[k - 1], turns[k], ways)        # 3 the same turn, -1 half a turn
            backwards = np.maximum(-sizes[k][:, None] * ways, 0).sum(2)
            way = ways[((3 - same) / 4 + 0.7 * backwards).argmin(1)]
            turns[k], sizes[k] = turns[k] * way[:, None], sizes[k] * way
        q = quaternions(turns @ self.axes.transpose(0, 2, 1))
        for k in range(1, len(q)):
            q[k] *= np.where((q[k] * q[k - 1]).sum(1, keepdims=True) < 0, -1, 1)
        for _ in range(6):
            on = q.copy()
            on[1:-1] = (q[:-2] + 2 * q[1:-1] + q[2:]) / 4
            if loop:
                on[0] = on[-1] = (q[-2] * np.sign((q[-2] * q[0]).sum(1, keepdims=True)) + 2 * q[0]
                                  + q[1] * np.sign((q[1] * q[0]).sum(1, keepdims=True))) / 4
            q = on / np.linalg.norm(on, axis=2, keepdims=True)
        size = np.concatenate([np.clip(sizes[:, :, :2], *SQUEEZED), np.clip(sizes[:, :, 2:], *THICK)], 2)
        moves = np.einsum("knij,njl,knl,nml->knim", matrices(q), self.axes, size, self.axes)
        off = []
        for pose, to, move, want in zip(poses, places, moves, wanted):
            shift = to - np.einsum("nij,nj->ni", move, self.places)
            for name, R, t in zip(self.names, move, shift):
                m = np.eye(4)
                m[:3, :3], m[:3, 3] = R, t
                pose.local[name] = m
            skin = np.einsum("vk,vkij,vj->vi", self.share, move[self.by], self.at, optimize=True)
            skin += np.einsum("vk,vki->vi", self.share, shift[self.by])
            off.append(np.linalg.norm(skin - want, axis=1))
        return np.array(off)


def frames(out, along=None):
    """For each direction (n, 3) a turn whose third axis it is, and whose first lies as near as it can to `along`."""
    a = np.where(np.abs(out[:, 2:]) < 0.8, Z, Y) if along is None else along
    a = a - (a * out).sum(1, keepdims=True) * out
    a /= np.linalg.norm(a, axis=1, keepdims=True)
    return np.stack([a, np.cross(out, a), out], 2)


def quaternions(m):
    """Turns (..., 3, 3) as quaternions (..., 4), w first."""
    d = np.stack([m[..., k, k] for k in range(3)], -1)
    s = np.array([[1, 1, 1], [1, -1, -1], [-1, 1, -1], [-1, -1, 1]])
    q = np.sqrt(np.maximum(1 + d @ s.T, 0)) / 2                     # how large each part is
    x, y, z = (m[..., (k + 2) % 3, (k + 1) % 3] - m[..., (k + 1) % 3, (k + 2) % 3] for k in range(3))
    xy, yz, zx = (m[..., k, (k + 1) % 3] + m[..., (k + 1) % 3, k] for k in range(3))
    one = np.ones_like(x)
    rows = (one, x, y, z), (x, one, xy, zx), (y, xy, one, yz), (z, zx, yz, one)
    signs = np.stack([np.stack(r, -1) for r in rows], -2)
    k = q.argmax(-1)                                                # and their signs, by the largest
    sign = np.where(np.take_along_axis(signs, k[..., None, None], -2)[..., 0, :] < 0, -1, 1)
    q = q * sign
    return q / np.linalg.norm(q, axis=-1, keepdims=True)


def matrices(q):
    """Quaternions (..., 4), w first, as turns (..., 3, 3)."""
    w, x, y, z = np.moveaxis(q, -1, 0)
    return np.stack([np.stack(r, -1) for r in (
        (1 - 2 * (y * y + z * z), 2 * (x * y - w * z), 2 * (x * z + w * y)),
        (2 * (x * y + w * z), 1 - 2 * (x * x + z * z), 2 * (y * z - w * x)),
        (2 * (x * z - w * y), 2 * (y * z + w * x), 1 - 2 * (x * x + y * y)))], -2)


def bell(far, wide):
    """1 in the middle, falling smoothly to 0 at `wide`."""
    return smooth(1 - np.asarray(far) / wide)


class Tube:
    """An arm as a line through places in the world, from its root to its tip, and how thick it is at each of them. It
    ends in half a ball round the last."""

    def __init__(self, line, thick):
        line, thick = np.array(line, float), np.asarray(thick, float)
        u = np.linspace(0, len(line) - 1, 121)
        k = np.minimum(u.astype(int), len(line) - 2)
        s = (u - k)[:, None]
        pad = np.concatenate([[2 * line[0] - line[1]], line, [2 * line[-1] - line[-2]]])
        p, q, r, t = (pad[k + j] for j in range(4))                 # a smooth curve through the places (Catmull-Rom)
        self.line = 0.5 * (2 * q + (r - p) * s + (2 * p - 5 * q + 4 * r - t) * s ** 2
                           + (3 * q - p - 3 * r + t) * s ** 3)
        self.thick = np.interp(u, np.arange(len(line)), thick)
        self.way = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(self.line, axis=0), axis=1))])
        self.long = self.way[-1]
        ahead = np.gradient(self.line, axis=0)
        self.ahead = ahead / np.linalg.norm(ahead, axis=1, keepdims=True)
        side, sides = X, []
        for d in self.ahead:                                        # carried along the line without twisting
            side = unit(side - (side @ d) * d)
            sides.append(side)
        self.side = np.array(sides)

    def place(self, far, way, bump=0.0):
        """The place on its skin that is that share of the way from its tip (0) to its root (1), at those degrees
        round it, and `bump` out of the skin."""
        end = self.thick[-1]
        far = far * (self.long + end * math.pi / 2)
        cap = np.minimum(far / end, math.pi / 2)
        s = self.long - np.maximum(far - end * math.pi / 2, 0)
        middle, ahead, side = (np.stack([np.interp(s, self.way, t[:, k]) for k in range(3)], 1)
                               for t in (self.line, self.ahead, self.side))
        ahead /= np.linalg.norm(ahead, axis=1, keepdims=True)
        side -= (side * ahead).sum(1)[:, None] * ahead
        side /= np.linalg.norm(side, axis=1, keepdims=True)
        t = np.radians(way)[:, None]                                # from x towards z, as Arm.flat has it
        round_it = np.cos(t) * side + np.sin(t) * np.cross(side, ahead)
        thick = np.interp(s, self.way, self.thick) + bump
        return middle + (thick * np.sin(cap))[:, None] * round_it + (thick * np.cos(cap))[:, None] * ahead
