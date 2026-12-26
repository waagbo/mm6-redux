"""A cloak that falls as cloth: a net of small bones over a garment that goes round the body, moved in each clip by a
simulation that hangs it from its collar and lets it lie on the posed body.

For cloth that chains of bones cannot carry (Pose.drape): one that wraps both arms, that a raised arm lifts and that
spreads on the ground under the fallen. Plain numpy, no Blender; glTF axes and the model's own units (posing.py).

The garment is laid out flat first. A place on it is `round`, the degrees about the body's upright axis from the middle
of the back, + to the creature's left, and `down`, the way from the height of the shoulders: below them the drop, above
them the angle up over the dome, times DOME. On that sheet lie two nets. The fine one, a point every FINE, is what
falls: points held at their distances, pulled down, blown by the wind he walks against, and kept off the skin and the
ground. The coarse one is the bones: each follows the fine points round it, and shares the skin with its neighbours.
"""
import math
from types import SimpleNamespace

import numpy as np

from posing import FPS, smooth

FINE = (10.0, 0.05)         # degrees round, units down between two points of the fine net
DOME = 0.3                  # how long an angle of 1 above the shoulders is
STEPS = 20                  # steps of the simulation between two keys
THICK = 0.018               # how far the middle of the cloth stays off the skin, where it is not nearer at rest
FLOOR = 0.008               # and off the ground
WIDE = 0.035                # and of an arm, which could slip between two points
CLEAR = 0.010               # how far its own skin does
WEFT = 0.04                 # how much of the net round a place tells which way the cloth lies there
MANY = 2000                 # points of the body's skin, arms apart, that it is kept off


def nearest(x, q):
    """Which of the places q is nearest to each of x."""
    x, q = x.astype(np.float32), q.astype(np.float32)
    return ((q * q).sum(1) - 2 * x @ q.T).argmin(1)


def even(track, reach, loop):
    """A track of (keys, ...) with each key mixed with those up to `reach` before and after it."""
    last, ring = len(track) - 1, np.arange(-reach, reach + 1)
    wave = np.cos(math.pi / 2 * ring / (reach + 1)) ** 2
    return sum(w * track[[(k + r) % last if loop else min(max(k + r, 0), last) for k in range(last + 1)]]
               for r, w in zip(ring, wave)) / wave.sum()


def turned(source, target, share):
    """The turns R (n, 3, 3) and shifts t (n, 3) that bring each bone's points at `source` nearest to `target`; share:
    how much each point counts for each bone."""
    total = share.sum(1)[:, None]
    a, b = share @ source / total, share @ target / total
    spread = np.einsum("np,pi,pj->nij", share, source, target) - total[:, :, None] * a[:, :, None] * b[:, None, :]
    u, _, vt = np.linalg.svd(spread)
    flip = np.sign(np.linalg.det(u @ vt))
    vt[:, 2] *= flip[:, None]
    R = np.transpose(u @ vt, (0, 2, 1))
    return R, b - np.einsum("nij,nj->ni", R, a)


class Cloak:
    """name: of its bones, which are called <name>_<column>_<row>; hangs_on: the bone that carries its collar; lies_on:
    the bones, this one among them, whose skin the shoulders of the garment go with;
    middle: (x, z) of the axis it goes round; shoulders: the height from which `down` counts; held: the `down` above
    which it is one with that bone; columns, rows: where the coarse net has its bones; stem: (columns, rows) of those
    that the others hang on, a chain down each column, so that the viewer's ragdoll has some long bones to throw; closed:
    it goes all the way round, so that where its mesh is too coarse to tell where a point of the fine net lies, a wider
    look round tells it, and the net has no holes."""

    def __init__(self, name, hangs_on, *, lies_on, middle, shoulders, held, columns, rows, stem, closed=False):
        self.name, self.hangs_on, self.lies_on = name, hangs_on, list(lies_on)
        self.middle, self.shoulders, self.held = middle, shoulders, held
        self.columns, self.rows, self.stem = np.array(columns, float), np.array(rows, float), stem
        self.closed = closed

    def flat(self, at):
        """(round, down) of places on it."""
        x, z = at[:, 0] - self.middle[0], at[:, 2] - self.middle[1]
        up = at[:, 1] - self.shoulders
        return np.degrees(np.arctan2(x, -z)), np.where(up > 0, -DOME * np.arctan2(up, np.hypot(x, z)), -up)

    def sheet(self, at):
        """(round, down) of its own skin, both layers by the middle between them. On the dome `down` hangs on how far out
        a place is: read off its own place, the lining would go with other bones than the cloth before it, and come
        through."""
        apart = ((at[:, None] - self.rest[None]) ** 2).sum(-1)
        count = np.exp(-(apart - apart.min(1, keepdims=True)) / WEFT ** 2)
        count /= count.sum(1, keepdims=True)
        middle = count @ self.rest
        spread = np.einsum("vp,pi,pj->vij", count, self.rest, self.rest) - middle[:, :, None] * middle[:, None, :]
        way = np.linalg.eigh(spread)[1][:, :, 0]                                # square to the cloth there
        off = ((at - middle) * way).sum(1) * smooth((at[:, 1] - self.shoulders) / WEFT)
        return self.flat(at - off[:, None] * way)

    # ---- the nets

    def measure(self, at, which):
        """Lay both nets over the skin `which`, and make the coarse one's joints and bones."""
        self.skin = at[which]
        self.lay = self.flat(self.skin)
        rounds = np.arange(-180, 180, FINE[0])
        downs = np.arange(self.held - 2 * FINE[1], self.lay[1].max() + FINE[1], FINE[1])
        self.cell = -np.ones((len(downs), len(rounds)), int)
        points, flat = [], []
        for i, down in enumerate(downs):
            for j, around in enumerate(rounds):
                place = self.place(around, down, FINE)
                if place is None and self.closed and down <= self.lay[1].max():
                    place = self.place(around, down, (2 * FINE[0], 1.5 * FINE[1]))
                if place is not None:
                    self.cell[i, j] = len(points)
                    points.append(place)
                    flat.append((around, down))
        self.rest, self.net = np.array(points), np.array(flat)
        self.free = (self.net[:, 1] > self.held + 1e-9).astype(float)

        self.names, self.knots = [], []
        wide = (np.diff(self.columns).mean(), np.diff(self.rows).mean())
        self.joints, self.bones, parents = {}, [], {}
        there = {}
        for c, around in enumerate(self.columns):
            for r, down in enumerate(self.rows):
                place = self.place(around, down, (wide[0] * 0.5, wide[1] * 0.4))
                if place is not None:
                    there[c, r] = place
        stems = [(c, r) for c in self.stem[0] for r in self.stem[1] if (c, r) in there]
        order = stems + [k for k in there if k not in stems]
        for c, r in order:
            name = f"{self.name}_{c:02d}_{r}"
            if (c, r) in stems:
                above = [q for k, q in stems if k == c and q < r]
                parent = f"{self.name}_{c:02d}_{max(above)}" if above else self.hangs_on
            else:
                near = min(stems, key=lambda k: np.linalg.norm(there[k] - there[c, r]))
                parent = f"{self.name}_{near[0]:02d}_{near[1]}"
            self.joints |= {name: there[c, r], name + "_end": there[c, r] - [0, 0.04, 0]}
            self.bones.append((name, name, name + "_end", parent))
            self.names.append(name)
            self.knots.append((c, r))
        self.at = np.array([there[k] for k in self.knots])
        self.share = self.shares(*self.net.T)                   # of each fine point, for the bones
        print(f"RIG   {self.name}: {len(self.skin)} vertices, {len(self.rest)} points that fall, {len(self.names)} bones")

    def place(self, around, down, window):
        """Where the middle of the cloth is at a place of the sheet, or None where there is no cloth."""
        a = (self.lay[0] - around + 180) % 360 - 180
        b = self.lay[1] - down
        near = (np.abs(a) < 1.2 * window[0]) & (np.abs(b) < 1.2 * window[1])
        if near.sum() < 6 or not ((np.abs(a) < 0.6 * window[0]) & (np.abs(b) < 0.6 * window[1])).any():
            return None
        a, b = a[near] / window[0], b[near] / window[1]
        count = np.exp(-2 * (a * a + b * b))
        base = np.stack([np.ones(len(a)), a, b], 1)
        lhs = (base * count[:, None]).T @ base + np.diag([0, 0.02, 0.02]) * count.sum()
        return np.linalg.solve(lhs, (base * count[:, None]).T @ self.skin[near])[0]

    def shares(self, around, down):
        """How much of each place on the sheet each bone moves: the four round it, or those of them there are."""
        out = np.zeros((len(around), len(self.names)))
        column = {k: n for n, k in enumerate(self.knots)}
        many = len(self.columns)
        closest = np.hypot(((around[:, None] - self.columns[[c for c, _ in self.knots]] + 180) % 360 - 180) * 0.005,
                           down[:, None] - self.rows[[r for _, r in self.knots]]).argmin(1)
        wrapped = np.append(self.columns, self.columns[0] + 360)
        around = (around - self.columns[0]) % 360 + self.columns[0]
        c = np.clip(np.searchsorted(wrapped, around, side="right") - 1, 0, many - 1)
        r = np.clip(np.searchsorted(self.rows, down, side="right") - 1, 0, len(self.rows) - 2)
        a = (around - wrapped[c]) / (wrapped[c + 1] - wrapped[c])
        b = np.clip((down - self.rows[r]) / (self.rows[r + 1] - self.rows[r]), 0, 1)
        for v in range(len(around)):
            for dc, dr, w in ((0, 0, (1 - a[v]) * (1 - b[v])), (1, 0, a[v] * (1 - b[v])), (0, 1, (1 - a[v]) * b[v]),
                              (1, 1, a[v] * b[v])):
                k = column.get(((c[v] + dc) % many, r[v] + dr))
                if k is not None:
                    out[v, k] += w
            if out[v].sum() < 0.05:
                out[v, closest[v]] = 1
        return out / out.sum(1, keepdims=True)

    def weigh(self, skin, which):
        """Give the skin `which` to the bones, from where the collar holds it on down."""
        around, down = self.sheet(skin.at[which])
        shares = np.zeros((int(which.sum()), len(skin.skeleton.names)))
        shares[:, [skin.column[n] for n in self.names]] = self.shares(around, down)
        hold = smooth((self.rows[0] - down) / (self.rows[0] - self.held + FINE[1]))[:, None]
        skin.weights[which] = skin.weights[which] * hold + shares * (1 - hold)
        loose = hold[:, 0] < 0.01
        at, around, down = skin.at[which][loose], around[loose], down[loose]            # what the bones alone move
        near = np.zeros((len(at), len(self.net)))               # and which fine points each of these lies between
        for v, (a, d) in enumerate(zip(around, down)):
            apart = np.hypot(((self.net[:, 0] - a + 180) % 360 - 180) / FINE[0], (self.net[:, 1] - d) / FINE[1])
            few = np.argsort(apart)[:4]
            near[v, few] = np.maximum(1.5 - apart[few], 1e-3)
        self.hangs = at, self.shares(around, down), near / near.sum(1, keepdims=True)

    # ---- falling

    def threads(self):
        """What holds the points together: [(a, b, how long at rest, how much of a stretch and of a squeeze is taken back
        in a step)], in groups in which no point comes twice."""
        out = []
        rows, columns = self.cell.shape
        i, j = np.mgrid[:rows, :columns]
        for di, dj, group, stretch, squeeze in (
                (1, 0, i % 2, 1.0, 0.6), (0, 1, j % 2, 1.0, 0.15), (1, 1, i % 2, 0.3, 0.05), (1, -1, i % 2, 0.3, 0.05),
                (2, 0, i // 2 % 2, 0.02, 0.06), (0, 2, j // 2 % 2, 0.02, 0.06)):
            a = self.cell[:rows - di]
            b = np.roll(self.cell, -dj, 1)[di:]
            for g in range(2):
                pick = (a >= 0) & (b >= 0) & (group[:rows - di] == g)
                p, q = a[pick], b[pick]
                if len(p):
                    loose = self.GIVE + (1 - self.GIVE) * (1 - np.maximum(self.firm[p], self.firm[q])) ** 3
                    out.append((p, q, np.linalg.norm(self.rest[p] - self.rest[q], axis=1), stretch * loose, squeeze * loose))
        return out

    def step(self, x, v, carried, going, h, wind, skins, floor, near, calm=0.0):
        """One step of h seconds. carried: where each point would be if the cloth were one with the skin it lies on, and
        going: how fast that moves; skins: (places, their ways out, the places a step before) of the body; near: the
        nearest of these to each point, or None to look for it; calm: how much of its speed it loses in a second, more
        than the air takes, to come to rest."""
        pull = np.zeros_like(x)
        pull[:, 1] = -self.gravity * (1 - self.firm)        # the shoulders bear what lies on them
        pull += self.DRAG * (np.array([0, 0, -wind]) - v) - calm * v
        pull += self.hold * (carried - x) + self.follows * (going - v)
        v = v + h * pull
        v += self.STIFF * (v[self.beside].mean(1) - v)
        new = x + h * v
        held = self.free == 0
        new[held] = carried[held]
        for a, b, long, stretch, squeeze in self.pairs:
            way = new[a] - new[b]
            now = np.sqrt((way * way).sum(1))
            off = now - long
            both = np.maximum(self.free[a] + self.free[b], 1e-9)
            way *= (off * np.where(off > 0, stretch, squeeze) / (now * both))[:, None]
            new[a] -= way * self.free[a][:, None]
            new[b] += way * self.free[b][:, None]
        q, n, before = skins
        k = nearest(new, q) if near is None else near
        way = new - q[k]
        out = (way * n[k]).sum(1)
        beside = np.sqrt(np.maximum((way * way).sum(1) - out * out, 0))
        off = self.off[self.body.small[k].astype(int), np.arange(len(k))]
        deep = np.where((out < off) & (beside < np.where(out < 0, 0.07, 0.04)), off - out, 0) * self.free
        skin = q[k] - before[k]                                         # how far the skin there went in this step
        slid = new - x - skin
        slid -= (slid * n[k]).sum(1, keepdims=True) * n[k]
        far = np.maximum(np.sqrt((slid * slid).sum(1)), 1e-9)
        new -= slid * np.minimum(1, self.GRIP * deep / far)[:, None]
        under = np.maximum(floor + FLOOR - new[:, 1], 0) * self.free
        new[:, ::2] -= (new - x)[:, ::2] * (np.minimum(1, under * 200) * 0.3)[:, None]
        v = (new - x) / h                                               # what pushes it out does not throw it off
        into = np.minimum(((v - skin / h) * n[k]).sum(1), 0) * (deep > 0)
        v -= into[:, None] * n[k]
        v[:, 1] = np.where(under > 0, np.maximum(v[:, 1], 0), v[:, 1])
        push = np.clip(self.PUSH + (skin * n[k]).sum(1) / h, self.PUSH, 1)
        new += (push * deep)[:, None] * n[k]
        new[:, 1] = np.where(self.free > 0, np.maximum(new[:, 1], floor + FLOOR), new[:, 1])
        return new, v, k

    DRAG, GRIP, STIFF = 1.6, 0.3, 0.08      # the air's hold on it; friction; how much a point goes with its neighbours
    PUSH = 0.25                             # of its way out of still skin that a point takes in a step: at once, it jitters
    GIVE = 0.01                             # what is left of the threads' hold where the cloth lies on the shoulders
    ROUNDS = 5                              # of the push that clears its skin at the end
    HOLD = 4000.0, 12.0                     # the pull to its shape at rest, on the shoulders and where it hangs free
    LIES = 0.0, 0.35                        # `down` from which it lies on the shoulders less and less, until it hangs

    def lie(self, body):
        """What each point lies on: how much of its way it goes with each bone, as the skin of shoulders, upper arms and
        chest nearest to it does, and how firmly."""
        sk = body.sk
        apart = np.linalg.norm(self.rest[:, None] - body.at[None], axis=2)
        few = np.argsort(apart, 1)[:, :16]
        count = 1 / np.take_along_axis(apart, few, 1) ** 2
        shares = (body.weights[few] * count[:, :, None]).sum(1) / count.sum(1)[:, None]
        carry = [sk.names.index(b) for b in self.lies_on]
        shares[:, sk.names.index(self.hangs_on)] += 1 - shares[:, carry].sum(1)
        shares = shares[:, carry]
        shares[self.free == 0] = np.eye(len(carry))[self.lies_on.index(self.hangs_on)]
        for _ in range(6):
            mixed = (shares + shares[self.beside].sum(1)) / (1 + self.beside.shape[1])
            shares = np.where(self.free[:, None] > 0, mixed, shares)
        self.firm = firm = 1 - smooth((self.net[:, 1] - self.LIES[0]) / (self.LIES[1] - self.LIES[0]))
        self.carry = shares
        self.hold = (self.HOLD[1] + (self.HOLD[0] - self.HOLD[1]) * firm)[:, None]
        self.follows = 1.4 * np.sqrt(self.hold) * firm[:, None]

    def carried(self, pose, places):
        """Where each point would be if it were one with what it lies on; places: where it is as he stands."""
        m = np.einsum("pb,bij->pij", self.carry, np.stack([pose.world(b) for b in self.lies_on]))
        return np.einsum("pij,pj->pi", m[:, :3, :3], places) + m[:, :3, 3]

    def ready(self, body, metre):
        """Let it hang on the body as it stands: where it comes to rest is what its bones' rest pose stands for."""
        self.gravity = 9.81 * metre
        self.body = body
        self.beside = np.arange(len(self.rest))[:, None].repeat(4, 1)
        for (i, j), v in np.ndenumerate(self.cell):
            for k, (di, dj) in enumerate(((1, 0), (-1, 0), (0, 1), (0, -1))):
                if v >= 0 and 0 <= i + di < len(self.cell):
                    w = self.cell[i + di, (j + dj) % self.cell.shape[1]]
                    self.beside[v, k] = w if w >= 0 else v
        self.lie(body)
        self.pairs = self.threads()
        q, n = body.at, body.out
        apart = np.linalg.norm(self.rest[:, None] - q[None], axis=2)
        k = apart.argmin(1)
        off = ((self.rest - q[k]) * n[k]).sum(1)
        self.off = np.stack([np.clip(off, -0.01, THICK), np.clip(off, -0.01, WIDE)])
        x, v = self.rest.copy(), np.zeros_like(self.rest)
        still, near = np.zeros_like(x), None
        for s in range(int(1.2 * FPS * STEPS)):
            x, v, near = self.step(x, v, self.rest, still, 1 / (FPS * STEPS), 0.0, (q, n, q), 0.0, near if s % 8 else None,
                                   calm=8.0)
        self.hung = x
        off = np.linalg.norm(x - self.rest, axis=1)
        at, _, near = self.hangs
        k = nearest(near @ x, q)
        self.gap = np.clip(((at - q[k]) * n[k]).sum(1), -0.01, CLEAR)
        print(f"RIG   {self.name} hangs {off.mean():.4f} off the mesh, at most {off.max():.4f}; moves on at "
              f"{np.linalg.norm(v, axis=1).max():.4f} a second")

    def fall(self, poses, *, wind, loop, floor):
        """Hang it in the poses of a clip, which stand on their ground already. loop: the clip goes round and round;
        otherwise it starts and, where the last pose is the first again, ends as it hangs at rest."""
        n = len(poses) - 1
        skins = [self.body.posed(p) for p in poses]
        frames = [p.world(self.hangs_on) for p in poses]
        carried = [self.carried(p, self.rest) for p in poses]
        x, v, near, h = self.hung.copy(), np.zeros_like(self.hung), None, 1 / (FPS * STEPS)
        rounds, seen = 4 if loop else 1, []
        before = self.body.at
        for s in range(240 if loop else 0):                     # from the stance into the first pose of a round
            t = smooth((s + 1) / 240)
            q, out = (a + (b - a) * t for a, b in zip((self.body.at, self.body.out), skins[0]))
            out /= np.linalg.norm(out, axis=1, keepdims=True)
            x, v, near = self.step(x, v, self.rest + (carried[0] - self.rest) * t, np.zeros_like(x), h, wind * t,
                                   (q, out, before), floor, near if s % 2 else None)
            before = q
        for _ in range(rounds):
            track = [x]
            for k in range(n):
                (qa, na), (qb, nb) = skins[k], skins[k + 1]
                before, going = qa, (carried[k + 1] - carried[k]) * FPS
                for s in range(1, STEPS + 1):
                    t = s / STEPS
                    q, out = qa + (qb - qa) * t, na + (nb - na) * t
                    out /= np.linalg.norm(out, axis=1, keepdims=True)
                    x, v, near = self.step(x, v, carried[k] + (carried[k + 1] - carried[k]) * t, going, h, wind,
                                           (q, out, before), floor, near if s % 2 else None)
                    before = q
                track.append(x)
            seen.append(np.array(track))
        track = seen[-1]
        back = np.allclose(poses[0].world("Hips"), poses[-1].world("Hips"), atol=1e-3)
        share = np.arange(n + 1) / n
        if loop:                                            # what is left of the difference between two rounds
            w = smooth((share - 0.5) / 0.5)[:, None, None]
            off = np.linalg.norm(track[-1] - track[0], axis=1).max()
            print(f"RIG   {self.name}: round {rounds} ends {off:.4f} from its start")
            track = track * (1 - w) + (seen[-2] + (track[0] - seen[-2][-1])) * w
        elif back:
            w = smooth((share - 0.75) / 0.25)[:, None, None]
            hung = np.array([self.carried(p, self.hung) for p in poses])
            off = np.linalg.norm(track[-1] - hung[-1], axis=1).max()
            print(f"RIG   {self.name}: at the end {off:.4f} from where it hangs")
            track = track * (1 - w) + hung * w
        self.follow(poses, even(track, 2, loop), frames, skins, floor, loop)

    def follow(self, poses, track, frames, skins, floor, loop):
        """Turn the bones of each pose as the fine points round them went, and then shift them until the cloak's own skin,
        which they bend more coarsely, is clear of the body and the ground as well."""
        share = self.share.T + 1e-6
        slack = (share @ (self.hung - self.rest)) / share.sum(1)[:, None]       # what the mesh lies off its hanging shape
        moves = []
        for x, frame in zip(track, frames):
            R, t = turned(self.hung, x, share)
            moves.append((R, t + np.einsum("nij,nj->ni", R, slack) - slack @ frame[:3, :3].T))
        at, own, near = self.hangs
        parted = [np.einsum("vb,bij,vj->vi", own, R, at) + own @ t for R, t in moves]
        shifts = np.zeros((len(poses), len(self.names), 3))

        def push(k, times):
            """Shift the bones of pose k where its skin is in the body."""
            q, n = skins[k]
            j = nearest(near @ track[k], q)                     # the fine net knows on which side of a hand it is
            for _ in range(times):
                now = parted[k] + own @ shifts[k]
                way = now - q[j]
                out = (way * n[j]).sum(1)
                beside = np.sqrt(np.maximum((way * way).sum(1) - out * out, 0))
                deep = np.where((out < self.gap) & (beside < 0.06) & (out > -0.10) & self.body.shown[j], self.gap - out, 0)
                off = deep[:, None] * n[j]
                off[:, 1] += np.maximum(floor + 0.002 - now[:, 1], 0)
                some = (deep > 0) | (now[:, 1] < floor + 0.002)
                if not some.any():
                    break
                shifts[k] += 1.2 * own[some].T @ off[some] / np.maximum(own[some].sum(0), 0.6)[:, None]

        for _ in range(self.ROUNDS):                        # pushed out and evened out in turns, so that nothing twitches
            for k in range(len(poses)):
                push(k, 4)
            shifts[:] = even(shifts, 3, loop)
            if not loop:                                    # the stance it starts from, and ends in, is left as it is
                shifts *= np.minimum(1, np.arange(len(poses)) / 6)[:, None, None]
        for k in range(len(poses)):
            push(k, 10)
        for pose, (R, t), shift in zip(poses, moves, shifts):
            for name, turn, to in zip(self.names, R, t + shift):
                m = np.eye(4)
                m[:3, :3], m[:3, 3] = turn, to
                pose.local[name] = np.linalg.inv(pose.world(pose.sk.parent[name])) @ m


APART = 0.035           # between the places on a hidden limb


def limb_skin(joints, limbs):
    """at, out and bones: places on limbs that a garment hides, as rounded rods, their ways out, and the bone of each.
    limbs: (the joint each starts at, which is its bone, the joint it ends at, its radius at the one and at the other)."""
    at, out, bones = [], [], []
    for a, b, ra, rb in limbs:
        start, way = np.array(joints[a], float), np.array(joints[b], float) - joints[a]
        long = np.linalg.norm(way)
        way = way / long
        side = np.cross(way, [1.0, 0, 0] if abs(way[0]) < 0.9 else [0, 1.0, 0])
        side /= np.linalg.norm(side)
        for k in np.linspace(0, 1, 2 + int(long / APART)):
            r = ra + (rb - ra) * k
            rings = [(0.0, 1.0)] + ([(-0.7, 0.7), (-1.0, 0.0)] if k == 0 else [(0.7, 0.7), (1.0, 0.0)] if k == 1 else [])
            for up, wide in rings:                          # the two ends are domes
                around = np.linspace(0, 2 * math.pi, max(1, round(2 * math.pi * r * wide / APART)), endpoint=False)
                for t in around:
                    n = up * way + wide * (math.cos(t) * side + math.sin(t) * np.cross(way, side))
                    at.append(start + way * long * k + r * n)
                    out.append(n)
                    bones.append(a)
    return SimpleNamespace(at=np.array(at), out=np.array(out), bones=bones)


class Wearer:
    """The skin that a cloak lies on: places on it, their ways out, and how the bones move them. Skin that faces inwards,
    a hem's lining, is left out. rods: the limbs that the garment hides and that have no skin of their own (limb_skin),
    all of which count."""

    def __init__(self, skeleton, at, out, weights, rods=None):
        self.sk = skeleton
        lead = weights.argmax(1)
        head = np.array([skeleton.head[n] for n in skeleton.names])[lead]
        tail = np.array([skeleton.tail[n] for n in skeleton.names])[lead]
        t = np.clip(((at - head) * (tail - head)).sum(1) / ((tail - head) ** 2).sum(1), 0, 1)[:, None]
        away = at - (head + t * (tail - head))
        small = np.isin(lead, [j for j, n in enumerate(skeleton.names) if n.endswith(("Arm", "Hand"))])
        keep = (away * out).sum(1) > np.where(small, 0.2, 0.65) * np.linalg.norm(away, axis=1)
        large = np.flatnonzero(keep & ~small)
        large = large[np.linspace(0, len(large) - 1, min(MANY, len(large))).astype(int)]
        keep = np.sort(np.concatenate([large, np.flatnonzero(keep & small)]))
        self.small = small[keep]                    # an arm fits between two points of the fine net: these keep farther off
        self.at, self.weights = at[keep], weights[keep]
        beside = np.argsort(((self.at[:, None] - self.at[None]) ** 2).sum(-1), 1)[:, :10]     # a hem's rim faces every way
        way = out[keep]
        way = (way[beside] * ((way[beside] * way[:, None]).sum(-1, keepdims=True) > 0.5)).sum(1)
        self.out = way / np.linalg.norm(way, axis=1, keepdims=True)
        if rods:
            self.small = np.append(self.small, np.zeros(len(rods.at), bool))
            self.at, self.out = np.concatenate([self.at, rods.at]), np.concatenate([self.out, rods.out])
            own = np.eye(len(skeleton.names))[[skeleton.names.index(b) for b in rods.bones]]
            self.weights = np.concatenate([self.weights, own])
        self.shown = np.arange(len(self.at)) < keep.sum()   # what a hidden limb grazes shows nowhere: it stays as it falls
        self.moved = np.flatnonzero(self.weights.max(0) > 0)

    def posed(self, pose):
        m = np.stack([pose.world(self.sk.names[j]) for j in self.moved])
        w = self.weights[:, self.moved]
        each = np.einsum("vb,bij->vij", w, m)
        out = np.einsum("vij,vj->vi", each[:, :3, :3], self.out)
        return (np.einsum("vij,vj->vi", each[:, :3, :3], self.at) + each[:, :3, 3],
                out / np.linalg.norm(out, axis=1, keepdims=True))
