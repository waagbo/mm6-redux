"""Find the limbs of a body that is not a humanoid in its mesh: which vertices are a leg, where its bones go, how
the bones share its skin.

Plain numpy, no Blender. Everything is in glTF axes and the model's own units (posing.py). A creature's file says
where its trunk is (ellipsoids) and where each limb's tip is. What is left of the mesh without the trunk falls
apart into limbs, and each is known by the tip it reaches, so that a leg gets no skin of the leg beside it,
however close the two are: distances run along the surface, never across the air between.
"""
import heapq

import numpy as np

from posing import smooth, unit

BANDS = 18              # steps in which a limb's centre line is followed from the trunk to the tip
SHOULDER = 0.35         # how much of the way from a wing's root to the knot of its fingers its first bone takes
STRAY = 0.25            # a part whose tip is farther than this from every limb's is a shred of the trunk (a spike)


def facing(at, own):
    """The way out of the skin at each of its vertices. own: the three vertices of each triangle."""
    way, out = np.cross(at[own[:, 1]] - at[own[:, 0]], at[own[:, 2]] - at[own[:, 0]]), np.zeros((len(at), 3))
    for k in range(3):
        np.add.at(out, own[:, k], way)
    return out / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-12)


class Surface:
    """The welded mesh as places joined by edges."""

    def __init__(self, at, edges):
        self.at = at
        self.near = [[] for _ in at]
        for (a, b), long in zip(edges.tolist(), np.linalg.norm(at[edges[:, 0]] - at[edges[:, 1]], axis=1).tolist()):
            self.near[a].append((b, long))
            self.near[b].append((a, long))

    def parts(self, where):
        """The pieces that those vertices fall apart into, as arrays of vertices."""
        left, out = set(np.flatnonzero(where).tolist()), []
        while left:
            todo = [left.pop()]
            piece = list(todo)
            while todo:
                for v, _ in self.near[todo.pop()]:
                    if v in left:
                        left.remove(v)
                        todo.append(v)
                        piece.append(v)
            out.append(np.array(sorted(piece)))
        return out

    def nearest(self, sure):
        """Which of the pieces of skin in `sure`, {name: which}, each vertex is nearest to along the surface, as its
        number in there."""
        every = np.ones(len(self.at), bool)
        return np.stack([self.distance(np.flatnonzero(where), every) for where in sure.values()]).argmin(0)

    def distance(self, start, within, limit=np.inf):
        """The way along the surface from the nearest of `start` to each vertex of `within`; infinite elsewhere."""
        far = np.full(len(self.at), np.inf)
        far[start] = 0
        heap = [(0.0, int(v)) for v in start]
        while heap:
            d, v = heapq.heappop(heap)
            if d > far[v] or d > limit:
                continue
            for w, long in self.near[v]:
                if within[w] and d + long < far[w]:
                    far[w] = d + long
                    heapq.heappush(heap, (far[w], w))
        return far


class Limb:
    """own: its vertices. far: how far along the surface each is from where the limb leaves the trunk. line: its
    centre line from there to the tip, with `length` the way along it to each point.

    axis: the way a limb points that is hollow at its end, a neck with an open mouth. The farthest point of its
    surface lies inside the mouth, so its line is followed along that direction and not along the surface."""

    def __init__(self, surface, own, ring, axis=None):
        within = np.zeros(len(surface.at), bool)
        within[own] = True
        at = surface.at
        self.own, self.ring = own, ring
        self.far = surface.distance(ring, within)[own]
        way = self.far if axis is None else np.maximum((at[own] - at[ring].mean(0)) @ np.asarray(axis, float), 0)
        self.tip = at[own[way.argmax()]]
        line, edges = [at[ring].mean(0)], np.linspace(0, way.max(), BANDS + 1)
        for a, b in zip(edges, edges[1:]):
            band = own[(way >= a) & (way <= b)]
            if len(band):
                line.append(at[band].mean(0))
        line = np.array(line)
        line[1:-1] = (line[:-2] + line[1:-1] + line[2:]) / 3
        self.line = line
        self.length = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])

    def place(self, along):
        """The point of the centre line that far along it."""
        return np.array([np.interp(along, self.length, self.line[:, k]) for k in range(3)])

    def along(self, at):
        """How far along the centre line each place's nearest point on it is."""
        a, ab = self.line[:-1], np.diff(self.line, axis=0)
        t = np.clip(((at[:, None] - a) * ab).sum(2) / (ab * ab).sum(1), 0, 1)
        i = np.linalg.norm(at[:, None] - a - t[..., None] * ab, axis=2).argmin(1)
        return self.length[i] + t[np.arange(len(at)), i] * np.linalg.norm(ab[i], axis=1)

    def even(self, bones):
        """Where to cut the limb into that many bones of one length."""
        return np.linspace(0, self.length[-1], bones + 1)

    def leg(self):
        """Where to cut a leg into femur, tibia and tarsus: at the knee, its highest point, and at the ankle, the
        point that lies farthest off the straight line from there to the tip."""
        knee = 1 + int(self.line[1:-1, 1].argmax())
        down = unit(self.line[-1] - self.line[knee])
        off = np.linalg.norm(np.cross(self.line[knee:] - self.line[knee], down), axis=1)
        return np.array([0, self.length[knee], self.length[knee + int(off.argmax())], self.length[-1]])

    def wing(self, at, knot):
        """(Where to cut a wing into root, arm and fingers, in distances along its skin (`far`); its four joints.)
        knot: the place where its fingers meet. All skin farther out than that hangs on the fingers and moves as one
        sheet: cut along a line instead, the web between two fingers would be shared by bones on either side of it."""
        root = self.line[0]
        reach = self.far[np.linalg.norm(at[self.own] - knot, axis=1).argmin()]
        return (np.array([0, SHOULDER * reach, reach, self.far.max()]),
                [root, root + SHOULDER * (knot - root), np.asarray(knot, float), self.tip])

    def shares(self, along, cuts, blend):
        """How much of its own skin each bone moves, by how far along the limb each vertex is: all of it between two
        cuts, blended over `blend` to either side of a cut (less where a bone is short)."""
        bones = len(cuts) - 1
        past = [np.ones(len(along))]
        for k in range(1, bones):
            half = min(blend, 0.4 * (cuts[k + 1] - cuts[k]), 0.4 * (cuts[k] - cuts[k - 1]))
            past.append(smooth((along - cuts[k] + half) / (2 * half)))
        past.append(np.zeros(len(along)))
        return np.stack([past[k] - past[k + 1] for k in range(bones)], 1)


def find(surface, trunk, tips, hollow):
    """(the limbs {name: Limb}, which vertices are the trunk). trunk: [(middle, radii)] of the ellipsoids that hold
    it; tips: {name: place}; hollow: {name: axis} of the limbs that Limb follows along an axis. A piece that reaches no
    limb's tip stays with the trunk."""
    at = surface.at
    body = np.zeros(len(at), bool)
    for middle, radii in trunk:
        body |= (((at - middle) / radii) ** 2).sum(1) < 1
    limbs, cut = {}, body.copy()
    for own in sorted(surface.parts(~cut), key=len, reverse=True):
        ring = np.array([v for v in own if any(cut[w] for w, _ in surface.near[v])], int)
        limb = name = None
        if len(ring) and len(own) > 20:
            solid = Limb(surface, own, ring)
            each = {n: Limb(surface, own, ring, hollow[n]) if n in hollow else solid for n in tips}
            name = min(tips, key=lambda n: np.linalg.norm(each[n].tip - tips[n]))
            limb = each[name]
        if not limb or name in limbs or np.linalg.norm(limb.tip - tips[name]) > STRAY:
            body[own] = True
        else:
            limbs[name] = limb
    missing = [n for n in tips if n not in limbs]
    if missing:
        raise SystemExit(f"no limb reaches the tip given for {', '.join(missing)}: move the tip, or the trunk's "
                         "ellipsoids, which must cut the limb off")
    return limbs, body
