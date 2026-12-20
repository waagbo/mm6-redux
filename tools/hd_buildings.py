"""The buildings of an outdoor map for the high resolution view (tools/hd_terrain.py).

The game builds everything round from a few flat sides: a tower is a prism of eight
sides, a well one of twelve.  And it stands its buildings on squares with flat sides, so
where the ground falls away under a wall its foot hangs in the air.  This remakes the
models that need it:

- Round: wherever at least `RING` corners of a model lie on a circle at one height, what
  is built on that circle is taken for round.  With more than `POLYGON` sides it stands for
  something round (a well): its sides are redrawn as the surface they stand for (a
  cylinder, a cone, a disc), in pieces `ARC` wide, with the texture where it was.  With
  fewer it is a polygon on purpose (a tower of eight sides): its sides stay flat and only
  the corners between them are rounded, over `CORNER` of their distance from the axis on
  either side.  Everything else keeps its flat sides and sharp corners.
- Founded: a wall whose lower edge is open, and no more than `FOOT_REACH` above the
  ground or the water, is continued down into the ground with its own texture.  Not on
  what stands on wheels (`ON_WHEELS`): the room under a wagon is open in the game.

Only the shapes that are drawn change.  What one walks into and clicks on stays the
game's model.  The result is `buildings.gltf` beside the map's high resolution ground,
holding only the models that changed, under the names they have in the map's own mesh;
a face the viewer builds itself (it has an event) is in there as `face_<model>_<face>`.
"""
import numpy as np

from mm6 import gltf

RING = 6                        # corners on a circle before it counts as round (a hexagon)
TURN = np.radians(62.5)         # ... and none of its sides turns by more than this
REACH = np.radians(100)         # between two corners of a round thing further apart than this, an edge is straight
ARC = np.radians(7.5)           # a round side is drawn in straight pieces this wide
POLYGON = 8                     # a round thing of this many sides or fewer keeps them, with its corners rounded
CORNER = 0.1                    # ... over this share of the corner's distance from the axis, on either side
FOOT_REACH = 100                # game units (cm): a wall's foot this far above the ground is taken down to it
FOOT_DEPTH = 40                 # how far into the ground it goes
UNDERSIDE = 150                 # a face under a wall's foot wider than this is a deck: nothing is built below it
# Models that stand on wheels, by the start of their name: the circus wagons of Bootleg Bay
# (body, left and right wheels).  Their frame, axles, drawbar and the flat bottom of each
# wheel hang a little above the ground like a wall's foot on a slope, and taking them down
# closed the room under the wagon.  No measure of the shape tells them from the walls that
# are taken down elsewhere (a pier's deck or a guild's foot is as narrow and as high).
ON_WHEELS = ("wag_",)


def circle(p):
    """Centre and radius of the circle through points in the plane (least squares)."""
    a, b, c = np.linalg.lstsq(np.column_stack([p, np.ones(len(p))]), -(p ** 2).sum(1), rcond=None)[0]
    centre = np.array([-a / 2, -b / 2])
    return centre, float(np.sqrt(max(centre @ centre - c, 0.0)))


def wrap(a):
    return (a + np.pi) % (2 * np.pi) - np.pi


def cut(poly, q, m):
    """The pieces of a convex polygon (points) on either side of the plane through `q`
    with normal `m`."""
    h = (poly - q) @ m
    h[np.abs(h) < 1e-4] = 0
    if (h >= 0).all() or (h <= 0).all():
        return [poly]
    a, b = [], []
    for i in range(len(poly)):
        j = (i + 1) % len(poly)
        if h[i] >= 0:
            a.append(poly[i])
        if h[i] <= 0:
            b.append(poly[i])
        if h[i] * h[j] < 0:
            x = poly[i] + (poly[j] - poly[i]) * h[i] / (h[i] - h[j])
            a.append(x)
            b.append(x)
    return [np.array(x) for x in (a, b) if len(x) >= 3]


def turn_half(line):
    return (np.pi - line["psi"]) / 2


def clusters(r):
    """Indices of `r` in groups of nearly the same value (a ring's corners, which the game
    stores as whole numbers, are up to 4 % off their circle)."""
    order = np.argsort(r)
    sets, run = [], [order[0]]
    for k in order[1:]:
        if r[k] - r[run[-1]] <= max(2.0, 0.04 * r[k]):
            run.append(k)
        else:
            sets.append(run)
            run = [k]
    return sets + [run]


class Model:
    """One building: its faces, what of it is round, and what has to be added below."""

    def __init__(self, mod, index, dynamic):
        self.V = [tuple(float(c) for c in v) for v in mod.vertices]
        self.pid = {}                                   # position -> number: corners that coincide are one
        self.P = []
        self.faces = []
        for k, f in enumerate(mod.faces):
            if len(f.verts) < 3:
                continue
            n = np.array(f.normal, float) / 65536
            uv = np.column_stack([np.array(f.us, float) + f.du, np.array(f.vs, float) + f.dv])
            self.faces.append(dict(k=k, ids=[self.point(self.V[i]) for i in f.verts], n=n, uv=uv, tex=f.texture.lower(),
                                   drawn=gltf._drawable(f), dynamic=(index, k) in dynamic))
        self.axis = {}                                  # point -> (axis number, angle, radius, on the axis itself)
        self.centres = []                               # per axis: (centre, largest radius)
        self.count = []                                 # per axis: pieces a round edge is drawn in
        self.lines = []                                 # rounded corners of polygons (corners())
        self.P0 = [p.copy() for p in self.P]            # where the game has them
        self.rings()

    def point(self, p):
        if p not in self.pid:
            self.pid[p] = len(self.P)
            self.P.append(np.array(p))
        return self.pid[p]

    # ---- what is round ---------------------------------------------------------------------
    def rings(self):
        P = np.array(self.P)
        level = {}
        for i, p in enumerate(P):
            level.setdefault(round(p[2]), []).append(i)
        beside = {}                                     # point -> points it shares a level edge with
        for f in self.faces:
            for a, b in zip(f["ids"], f["ids"][1:] + f["ids"][:1]):
                if a != b and abs(P[a, 2] - P[b, 2]) < 0.5:
                    beside.setdefault(a, set()).add(b)
                    beside.setdefault(b, set()).add(a)

        def chain(a, b):
            """The corners between two that are joined by level edges straight from one to
            the other ([] if by a single edge), or None if they are not joined that way.
            A post standing on the rim of a well puts corners of its own on the rim's edge."""
            run = P[b, :2] - P[a, :2]
            length = np.hypot(*run)
            seen, at, path = {a}, a, []
            for _ in range(6):
                if b in beside.get(at, ()):
                    return path
                off = lambda i: abs(run[0] * (P[i, 1] - P[a, 1]) - run[1] * (P[i, 0] - P[a, 0])) / length
                step = [i for i in beside.get(at, ()) if i not in seen and off(i) < 2.0
                        and 0 < (P[i, :2] - P[a, :2]) @ run < length * length]
                if not step:
                    return None
                at = min(step, key=lambda i: (P[i, :2] - P[a, :2]) @ run)
                seen.add(at)
                path.append(at)
            return None

        def around(ids, centre):
            """Rings among points of one level: at least RING of them on one circle around
            `centre`, each joined to the next by an edge that turns by no more than TURN.
            Lists of (point, the points on the edge from it to the next).

            The edges matter: the eight points where the wall panels of a square house
            meet lie on a circle too, but its walls go round the corners between them."""
            ids = np.array(ids)
            d = P[ids, :2] - centre
            r = np.hypot(*d.T)
            found = []
            for s in clusters(r):
                if len(s) < RING or r[s].min() < 8:
                    continue
                th = np.arctan2(d[s, 1], d[s, 0])
                s = [int(ids[s[k]]) for k in np.argsort(th)]
                if np.diff(np.append(np.sort(th), th.min() + 2 * np.pi)).max() > TURN:
                    continue
                between = [chain(a, b) for a, b in zip(s, s[1:] + s[:1])]
                if all(c is not None for c in between):
                    found.append(list(zip(s, between)))
            return found

        # First the plain cases: corners joined by level edges that all lie on one circle
        # (or on two or three around the same centre).  They give the axes.
        rings, seen = [], set()
        for z, ids in level.items():
            for start in ids:
                if start in seen or start not in beside:
                    continue
                part, todo = [], [start]
                seen.add(start)
                while todo:
                    i = todo.pop()
                    part.append(i)
                    for j in beside[i] - seen:
                        seen.add(j)
                        todo.append(j)
                if len(part) < RING:
                    continue
                centre, _ = circle(P[part, :2])
                for ring in around(part, centre):
                    own = [a for a, _ in ring]
                    centre2, radius = circle(P[own, :2])
                    if around(own + [i for _, c in ring for i in c], centre2):     # still one around its own centre
                        rings.append((centre2, radius, len(own)))
        for centre, radius, sides in sorted(rings, key=lambda r: -r[1]):
            if not any(np.hypot(*(centre - c)) <= max(8.0, 0.04 * big) for c, big, _ in self.centres):
                self.centres.append((centre, radius, sides))
        # Then, around each of those axes: every ring of the model, the walls that go up
        # and down from a ring, and what is set into such a wall.
        link = {}                                       # point -> points it shares any edge with
        for f in self.faces:
            for a, b in zip(f["ids"], f["ids"][1:] + f["ids"][:1]):
                if a != b:
                    link.setdefault(a, set()).add(b)
                    link.setdefault(b, set()).add(a)
        for k, (c, big, sides) in enumerate(self.centres):
            smooth = sides > POLYGON                    # drawn round, not as a polygon with round corners
            polar = lambda i: (float(np.arctan2(*(P[i, :2] - c)[::-1])), float(np.hypot(*(P[i, :2] - c))))
            tip = max(3.0, 0.015 * big)
            for i in range(len(P)):
                if i not in self.axis and polar(i)[1] <= tip:
                    self.axis[i] = (k, 0.0, polar(i)[1], True)
            pairs, widest = [], [0.0]

            def ring_edge(a, b, between):
                """Two corners with a round edge between them, and the corners on that edge,
                which move from the straight line out onto the round one."""
                (ta, ra), (tb, rb) = polar(a), polar(b)
                for i, t, r in ((a, ta, ra), (b, tb, rb)):
                    if i not in self.axis:
                        self.axis[i] = (k, t, r, False)
                widest[0] = max(widest[0], abs(wrap(tb - ta)))
                for i in between:
                    if i not in self.axis:
                        t = polar(i)[0]
                        r = ra + (rb - ra) * wrap(t - ta) / wrap(tb - ta)
                        self.axis[i] = (k, t, r, False)
                        if smooth:
                            self.P[i] = np.array([c[0] + r * np.cos(t), c[1] + r * np.sin(t), P[i, 2]])
                pairs.append((a, b))

            for z, ids in level.items():
                ids = [i for i in ids if i not in self.axis]
                if len(ids) >= RING:
                    for ring in around(ids, c):
                        for (a, between), (b, _) in zip(ring, ring[1:] + ring[:1]):
                            ring_edge(a, b, between)

            # A round thing may narrow to a small square at its tip (a tower's roof under its
            # flag): four corners around the axis, joined to a wider ring below or above.
            for z, ids in level.items():
                ids = [i for i in ids if i not in self.axis]
                if len(ids) < 4:
                    continue
                r = np.array([polar(i)[1] for i in ids])
                for s4 in clusters(r):
                    four = sorted((ids[j] for j in s4), key=lambda i: polar(i)[0])
                    turns = [abs(wrap(polar(b)[0] - polar(a)[0])) for a, b in zip(four, four[1:] + four[:1])]
                    wider = lambda i: any(not self.axis[j][3] and self.axis[j][0] == k and self.axis[j][2] > 1.2 * polar(i)[1]
                                          for j in link.get(i, ()) if j in self.axis)
                    if (len(four) == 4 and r[s4].min() > tip and max(turns) < np.radians(110) and all(wider(i) for i in four)
                            and all(chain(a, b) == [] for a, b in zip(four, four[1:] + four[:1]))):
                        steady = widest[0]
                        for a, b in zip(four, four[1:] + four[:1]):
                            ring_edge(a, b, [])
                        widest[0] = steady          # its long edges do not make the rings' pieces finer
                        del pairs[-4:]              # and no walls are looked for above it

            def upright(a):
                """The corners straight above and below a ring's corner (and in or out from
                it), joined to it by edges: {height: corner}."""
                ta = polar(a)[0]
                out, todo, seen = {}, [a], {a}
                while todo:
                    i = todo.pop()
                    for j in link.get(i, ()):
                        if j in seen or self.axis.get(j, (k,))[0] != k:
                            continue
                        tj, rj = polar(j)
                        if rj > tip and abs(wrap(tj - ta)) < np.radians(2.0):
                            seen.add(j)
                            todo.append(j)
                            out.setdefault(round(P[j, 2]), j)
                return out

            # A wall that goes up from one edge of a ring ends in a round edge too, even where
            # that is no full ring (a tower with a house built against it).
            todo, known, panels = list(pairs), set(pairs), []
            while todo:
                a, b = todo.pop()
                ua, ub = upright(a), upright(b)
                for j in list(ua.values()) + list(ub.values()):
                    if j not in self.axis:
                        self.axis[j] = (k, *polar(j), False)
                for z, v1 in ua.items():
                    v2 = ub.get(z)
                    if v2 is None or v1 == v2:
                        continue
                    r1, r2 = polar(v1)[1], polar(v2)[1]
                    if abs(r1 - r2) > max(2.0, 0.04 * max(r1, r2)):
                        continue
                    if (v1, v2) not in known:
                        between = chain(v1, v2)
                        if between is None:
                            continue
                        known.add((v1, v2))
                        ring_edge(v1, v2, between)
                        todo.append((v1, v2))
                    panels.append((a, b, v1, v2))
            # What is set into such a wall (a door's frame, the panels around it) lies on the
            # flat side the game drew.  It moves out with the wall, and what lies behind it
            # (the door in its recess) by the same share.
            moved = set()
            for a, b, v1, v2 in panels if smooth else ():
                za, zv = P[a, 2], P[v1, 2]
                if abs(za - zv) < 1:
                    continue
                ta = polar(a)[0]
                span = wrap(polar(b)[0] - ta)
                for i in range(len(P)):
                    if i in self.axis or i in moved or not min(za, zv) - 0.5 <= P[i, 2] <= max(za, zv) + 0.5:
                        continue
                    ti, ri = polar(i)
                    share = wrap(ti - ta) / span
                    if not 0.01 < share < 0.99 or ri <= tip:
                        continue
                    up = (P[i, 2] - za) / (zv - za)
                    g1 = P[a, :2] + (P[v1, :2] - P[a, :2]) * up - c
                    g2 = P[b, :2] + (P[v2, :2] - P[b, :2]) * up - c
                    d, e = np.array([np.cos(ti), np.sin(ti)]), g2 - g1
                    across = d[0] * e[1] - d[1] * e[0]
                    if abs(across) < 1e-9:
                        continue
                    flat = (g1[0] * e[1] - g1[1] * e[0]) / across       # how far out the flat side is, this way
                    if not 0.6 * flat <= ri <= 1.03 * flat + 2:
                        continue
                    ra = self.axis[a][2] + (self.axis[v1][2] - self.axis[a][2]) * up
                    rb = self.axis[b][2] + (self.axis[v2][2] - self.axis[b][2]) * up
                    out = ra + (rb - ra) * share                         # ... and how far the round one
                    r = ri * out / flat
                    if abs(ri - flat) <= max(2.0, 0.01 * flat):
                        r = out
                        self.axis[i] = (k, ti, r, False)
                    self.P[i] = np.array([c[0] + r * d[0], c[1] + r * d[1], P[i, 2]])
                    moved.add(i)
            self.count.append(max(1, int(np.ceil(widest[0] / ARC - 1e-6))))

    def pieces(self, a, b):
        """In how many straight pieces the edge between two corners is drawn: 1 if it is
        straight, else as many as every round edge of that axis (two faces that share an
        edge must cut it alike, or light shows between them)."""
        if a not in self.axis or b not in self.axis:
            return 1
        (ka, ta, _, pa), (kb, tb, _, pb) = self.axis[a], self.axis[b]
        if ka != kb or pa or pb or self.centres[ka][2] <= POLYGON:
            return 1
        turn = abs(wrap(tb - ta))
        if turn < np.radians(0.5) or turn > REACH:
            return 1
        return self.count[ka]

    def along(self, a, b, n):
        """The points between two corners of a rounded edge drawn in `n` pieces."""
        (k, ta, ra, _), (_, tb, rb, _) = self.axis[a], self.axis[b]
        s = np.arange(1, n)[:, None] / n
        t = ta + wrap(tb - ta) * s[:, 0]
        r = ra + (rb - ra) * s[:, 0]
        c = self.centres[k][0]
        z = self.P[a][2] + (self.P[b][2] - self.P[a][2]) * s[:, 0]
        return np.column_stack([c[0] + r * np.cos(t), c[1] + r * np.sin(t), z])

    # ---- walls that end in the air -----------------------------------------------------------
    def found(self, ground, sea):
        """Add a face under every wall whose foot is open and a little above the ground.
        `ground(xy)`: height of the high resolution ground at points, in game units."""
        P = self.P
        share = {}
        for f in self.faces:
            for a, b in zip(f["ids"], f["ids"][1:] + f["ids"][:1]):
                share.setdefault((min(a, b), max(a, b)), []).append(f)
        plans, deep = [], {}
        for f in self.faces:
            n = f["n"]
            if not f["drawn"] or f["dynamic"] or abs(n[2]) > 0.7:
                continue
            ids = f["ids"]
            pts = np.array([P[i] for i in ids])
            fit = np.linalg.lstsq(np.column_stack([pts - pts[0], np.ones(len(pts))]), f["uv"], rcond=None)[0]
            for a, b in zip(ids, ids[1:] + ids[:1]):
                run = P[b] - P[a]
                if np.hypot(run[0], run[1]) < 1:
                    continue
                out = np.cross(run, n)                  # in the wall's plane, pointing away from the wall
                if out[2] > -0.3 * np.linalg.norm(out):
                    continue                            # not its lower edge
                under = [g for g in share[(min(a, b), max(a, b))] if g is not f and g["drawn"]]
                if any(g["n"][2] > -0.3 for g in under):
                    continue                            # it stands on something, or the wall goes on
                side = np.array([run[1], -run[0]]) / np.hypot(run[0], run[1])
                if any(np.ptp(np.array([P[i][:2] for i in g["ids"]]) @ side) > UNDERSIDE for g in under):
                    continue                            # the side of a deck: a bridge, a pier
                s = np.linspace(0, 1, max(2, int(np.hypot(run[0], run[1]) / 16) + 1))[:, None]
                line = P[a] + run * s
                floor = ground(line[:, :2])
                gap = line[:, 2] - np.maximum(floor, sea)
                if gap.max() < 3 or gap.max() > FOOT_REACH:
                    continue
                low = float(floor.min()) - FOOT_DEPTH
                plans.append((f, a, b, pts, fit))
                for i in (a, b):
                    deep[i] = min(deep.get(i, low), low)
        # Two walls that meet at a corner go down to the same depth there, so that their
        # faces below share the corner's edge.
        added = []
        for f, a, b, pts, fit in plans:
            new = [b, a, self.point((P[a][0], P[a][1], deep[a])), self.point((P[b][0], P[b][1], deep[b]))]
            for top, bottom in ((a, new[2]), (b, new[3])):
                if top in self.axis and bottom not in self.axis:
                    self.axis[bottom] = self.axis[top]
            q = np.array([P[i] for i in new])
            added.append(dict(k=-1, ids=new, n=f["n"], tex=f["tex"], drawn=True, dynamic=False,
                              uv=np.column_stack([q - pts[0], np.ones(4)]) @ fit))
        self.faces += added
        self.P0 += [p.copy() for p in self.P[len(self.P0):]]
        return len(added)

    # ---- rounded corners --------------------------------------------------------------------
    def corners(self):
        """The corners of the polygons (POLYGON sides or fewer): every line where two sides
        of one meet, up its walls or down its roof.  Each is drawn rounded: the last stretch
        of either side before it, `CORNER` of its distance from the axis wide, bends onto a
        quarter circle (or what the corner's angle makes of it) between the two.  Called
        after found(), so that the walls continued into the ground are rounded alike."""
        P = np.array(self.P)
        polygon = {k for k, (_, _, sides) in enumerate(self.centres) if sides <= POLYGON}
        share = {}
        for f in self.faces:
            ks = {self.axis.get(i, (None,))[0] for i in f["ids"]}
            if not f["drawn"] or len(ks) != 1 or not ks <= polygon or abs(f["n"][2]) > 0.95:
                continue
            for a, b in zip(f["ids"], f["ids"][1:] + f["ids"][:1]):
                if a != b:
                    share.setdefault((min(a, b), max(a, b)), []).append(f)
        for (a, b), fs in share.items():
            run = P[b] - P[a]
            length = np.linalg.norm(run)
            sides = []
            for f in fs:
                if not any(f["n"] @ g["n"] > 0.9999 for g in sides):
                    sides.append(f)
            if length < 1 or abs(run[2]) < 0.3 * length or len(sides) != 2:
                continue
            turn = np.arccos(np.clip(sides[0]["n"] @ sides[1]["n"], -1, 1))
            if not np.radians(10) <= turn <= REACH:
                continue
            k = self.axis[a][0]
            ell = run / length * np.sign(run[2])
            for line in self.lines:
                if (line["k"] == k and abs(line["l"] @ ell) > 0.9999
                        and np.linalg.norm(np.cross(P[a] - line["o"], line["l"])) < 0.5
                        and all(max(f["n"] @ m for m in line["n"]) > 0.9999 for f in sides)):
                    line["s"] += [(P[a] - line["o"]) @ line["l"], (P[b] - line["o"]) @ line["l"]]
                    break
            else:
                u = []
                for f in sides:                         # along each side, away from the corner
                    w = np.cross(f["n"], ell)
                    w /= np.linalg.norm(w)
                    inside = np.mean([P[i] for i in f["ids"]], axis=0) - P[a]
                    u.append(w if inside @ w > 0 else -w)
                self.lines.append(dict(k=k, o=P[a].copy(), l=ell, n=[f["n"] for f in sides], u=u,
                                       psi=float(np.pi - turn), s=[0.0, run @ ell]))
        for line in self.lines:
            lo, hi = min(line["s"]), max(line["s"])
            c = self.centres[line["k"]][0]
            far = lambda s: CORNER * float(np.hypot(*(line["o"][:2] + s * line["l"][:2] - c)))
            line["t"] = (lo, far(lo), hi, far(hi))
            line["steps"] = max(1, int(np.ceil(turn_half(line) / ARC - 1e-6)))
        return len(self.lines)

    @staticmethod
    def reach(line, s):
        """How far along either side of a corner it is rounded, at `s` along it."""
        lo, tlo, hi, thi = line["t"]
        return max(0.0, tlo if hi - lo < 1e-6 else tlo + (thi - tlo) * (s - lo) / (hi - lo))

    def planes(self, line, side):
        """Planes across one side of a corner where its bend is drawn in pieces: (point, normal)."""
        lo, _, hi, _ = line["t"]
        n, u = line["n"][side], line["u"][side]
        out = []
        for j in range(1, line["steps"] + 1):
            q1 = line["o"] + lo * line["l"] + j / line["steps"] * self.reach(line, lo) * u
            q2 = line["o"] + hi * line["l"] + j / line["steps"] * self.reach(line, hi) * u
            along = q2 - q1 if np.linalg.norm(q2 - q1) > 1e-6 else line["l"]
            m = np.cross(along, n)
            out.append((q1, m / np.linalg.norm(m)))
        return out

    def bend(self, p, n):
        """Where a point of a face with normal `n` goes when the corners are rounded, and the
        normal there (None: the face's own)."""
        shift, normal = np.zeros(3), None
        for line in self.lines:
            q = p - line["o"]
            s = q @ line["l"]
            v = q - s * line["l"]
            t = self.reach(line, s)
            if t <= 0:
                continue
            for side in (0, 1):
                n_s, u_s, u_o = line["n"][side], line["u"][side], line["u"][1 - side]
                d = v @ u_s
                if abs(v @ n_s) > 0.5 or not -0.5 < d < t:
                    continue
                base = line["o"] + s * line["l"]
                centre = base + (u_s + u_o) / np.linalg.norm(u_s + u_o) * t / np.cos(line["psi"] / 2)
                a1, a2 = base + t * u_s - centre, base + t * u_o - centre
                om = np.pi - line["psi"]
                f = 0.5 * (1 - max(d, 0.0) / t)
                arm = (np.sin((1 - f) * om) * a1 + np.sin(f * om) * a2) / np.sin(om)
                shift += centre + arm - p
                if max(abs(n @ m) for m in line["n"]) > 0.999:
                    normal = arm / np.linalg.norm(arm)
                    normal *= 1.0 if normal @ n > 0 else -1.0
                break
        return p + shift, normal

    def fillet(self, f, pts):
        """A face of a polygon drawn with its corners rounded, or None if no corner
        touches it."""
        n, uv = f["n"], f["uv"]
        P, N, T, I = [], [], [], []
        moved = False
        for tri in gltf.triangulate(pts, n):
            corner = pts[list(tri)]
            if np.abs(np.cross(corner[1] - corner[0], corner[2] - corner[0])).sum() == 0:
                continue
            knives = []
            for line in self.lines:
                for side in (0, 1):
                    q = corner - line["o"]
                    on = np.abs(q @ line["n"][side]) < 0.5
                    if on.sum() < 2:
                        continue
                    d = q[on] @ line["u"][side]
                    t = max(self.reach(line, s) for s in q[on] @ line["l"])
                    if d.min() < t and d.max() > -0.5:
                        knives += self.planes(line, side)
            pieces = [corner]
            for q, m in knives:
                pieces = [half for poly in pieces for half in cut(poly, q, m)]
            # texture coordinates where the point lay on the face, from the triangle's own
            span = np.column_stack([corner[1] - corner[0], corner[2] - corner[0]])
            for poly in pieces:
                base = sum(len(x) for x in P)
                w = np.linalg.lstsq(span, (poly - corner[0]).T, rcond=None)[0].T
                T.append(uv[tri[0]] + w @ np.array([uv[tri[1]] - uv[tri[0]], uv[tri[2]] - uv[tri[0]]]))
                xyz, nrm = [], []
                for p in poly:
                    to, normal = self.bend(p, n)
                    moved |= bool(np.abs(to - p).max() > 1e-3)
                    xyz.append(to)
                    nrm.append(n if normal is None else normal)
                P.append(np.array(xyz)), N.append(np.array(nrm))
                I += [(base, base + i, base + i + 1) for i in range(1, len(poly) - 1)]
        if not moved:
            return None
        return np.concatenate(P), np.concatenate(N), np.concatenate(T), I

    # ---- drawing ------------------------------------------------------------------------------
    def shape(self, f):
        """(points, normals, texture coordinates in texels, triangles, changed?) of a face."""
        ids, n, uv = f["ids"], f["n"], f["uv"]
        pts = np.array([self.P[i] for i in ids])
        if self.lines and any(self.axis[i][0] == line["k"] for i in ids if i in self.axis for line in self.lines):
            bent = self.fillet(f, pts)
            if bent is not None:
                return (*bent, True)
        edges = list(zip(ids, ids[1:] + ids[:1]))
        if all(self.pieces(a, b) == 1 for a, b in edges):
            moved = any(np.abs(self.P[i] - self.P0[i]).max() > 1e-3 for i in ids)
            return pts, np.tile(n, (len(ids), 1)), uv, gltf.triangulate(pts, n), moved
        if all(i in self.axis for i in ids) and len({self.axis[i][0] for i in ids}) == 1:
            round_ = [i for i in ids if not self.axis[i][3]]
            turn = np.array([wrap(self.axis[i][1] - self.axis[round_[0]][1]) for i in round_])
            if np.ptp(turn) <= REACH:
                return (*self.surface(f, pts), True)
        return (*self.outline(f, pts, edges), True)

    def surface(self, f, pts):
        """A face that is part of a round thing's own surface: a piece of a cylinder, a cone
        or a disc.  Between its corners the angle around the axis, the distance from it and
        the height all change evenly, which is exactly those shapes."""
        ids, n, uv = f["ids"], f["n"], f["uv"]
        k = self.axis[ids[0]][0]
        c = self.centres[k][0]
        first = next(self.axis[i][1] for i in ids if not self.axis[i][3])
        P, N, T, I = [], [], [], []
        for tri in gltf.triangulate(pts, n):
            if np.abs(np.cross(pts[tri[1]] - pts[tri[0]], pts[tri[2]] - pts[tri[0]])).sum() == 0:
                continue
            corner = [ids[t] for t in tri]
            pole = np.array([self.axis[i][3] for i in corner])
            theta = np.array([0.0 if self.axis[i][3] else first + wrap(self.axis[i][1] - first) for i in corner])
            r = np.array([self.axis[i][2] for i in corner])
            z = pts[list(tri), 2]
            m = max(self.pieces(corner[a], corner[b]) for a, b in ((0, 1), (1, 2), (2, 0)))
            W, at = [], {}
            for i in range(m + 1):
                for j in range(m + 1 - i):
                    at[(i, j)] = len(W)
                    W.append(((m - i - j) / m, i / m, j / m))
            W = np.array(W)

            def where(w):
                live = w * ~pole
                total = live.sum(1)
                # at the tip of a cone the angle means nothing: take a spot just inside
                w = np.where(total[:, None] < 1e-9, w * 0.999 + 0.001 / 3, w)
                live = w * ~pole
                t = (live @ theta) / live.sum(1)
                rr = w @ r
                return np.column_stack([c[0] + rr * np.cos(t), c[1] + rr * np.sin(t), w @ z])

            e = 1e-3
            normal = np.cross(where(W + e * np.array([-1, 1, 0])) - where(W - e * np.array([-1, 1, 0])),
                              where(W + e * np.array([-1, 0, 1])) - where(W - e * np.array([-1, 0, 1])))
            length = np.linalg.norm(normal, axis=1, keepdims=True)
            normal = np.where((length > 1e-12) & ((W * ~pole).sum(1) > 1e-9)[:, None], normal / np.maximum(length, 1e-12), n)
            normal *= np.where(normal @ n < 0, -1.0, 1.0)[:, None]
            xyz = where(W)
            xyz[W.max(1) == 1] = pts[list(tri)][W.argmax(1)[W.max(1) == 1]]       # the corners themselves, exactly
            base = sum(len(p) for p in P)
            P.append(xyz), N.append(normal), T.append(W @ uv[list(tri)])
            for i in range(m):
                for j in range(m - i):
                    I.append((base + at[(i, j)], base + at[(i + 1, j)], base + at[(i, j + 1)]))
                    if i + j < m - 1:
                        I.append((base + at[(i + 1, j)], base + at[(i + 1, j + 1)], base + at[(i, j + 1)]))
        return np.concatenate(P), np.concatenate(N), np.concatenate(T), I

    def outline(self, f, pts, edges):
        """A flat face with a round edge (the top of a tower, the water in a well): the same
        face with that edge drawn round."""
        n, uv = f["n"], f["uv"]
        fit = np.linalg.lstsq(np.column_stack([pts - pts[0], np.ones(len(pts))]), uv, rcond=None)[0]
        flat = np.abs(np.column_stack([pts - pts[0], np.ones(len(pts))]) @ fit - uv).max() < 0.5
        P, T = [], []
        for k, (a, b) in enumerate(edges):
            P.append(pts[k]), T.append(uv[k])
            m = self.pieces(a, b)
            if m > 1:
                for s, p in zip(np.arange(1, m) / m, self.along(a, b, m)):
                    P.append(p)
                    # the picture lies flat on the face where it did; else it is carried along the edge
                    T.append(np.append(p - pts[0], 1) @ fit if flat else uv[k] + (uv[(k + 1) % len(uv)] - uv[k]) * s)
        P = np.array(P)
        return P, np.tile(n, (len(P), 1)), np.array(T), gltf.triangulate(P, n)


def build(m, textures, tex_uri, path, title, dynamic, ground, sea):
    """Write the buildings of outdoor map `m` that are round or stand in the air to `path`.
    `dynamic`: (model, face) pairs the viewer builds itself.  `ground(xy)`: height of the
    high resolution ground at points; `sea`: the water level.  All in game units.
    Returns what was done, for the report."""
    b = gltf.Builder(textures, tex_uri)
    done = dict(models=len(m.models), round=0, founded=0, walls=0, faces=0, triangles=0, names=[])
    for index, mod in enumerate(m.models):
        model = Model(mod, index, dynamic)
        walls = 0 if mod.name.lower().startswith(ON_WHEELS) else model.found(ground, sea)
        model.corners()
        static, own, any_changed = [], [], False
        for f in model.faces:
            if not f["drawn"]:
                continue
            P, N, T, I, changed = model.shape(f)
            any_changed |= changed
            if f["dynamic"]:
                if changed:
                    own.append((f, (f["tex"], P, N, T, I)))
            else:
                static.append((f["tex"], P, N, T, I))
        if not any_changed and not walls:
            continue
        done["round"] += any_changed
        done["founded"] += walls > 0
        done["walls"] += walls
        done["names"].append(mod.name)
        done["triangles"] += sum(len(s[4]) for s in static) + sum(len(s[4]) for _, s in own)
        b.mesh(f"model_{index}_{mod.name}", static, {"model": index})
        for f, part in own:
            b.mesh(f"face_{index}_{f['k']}", [part], {"model": index, "face": f["k"]})
            done["faces"] += 1
    if not done["names"]:
        for p in (path, path.with_suffix(".bin")):
            p.unlink(missing_ok=True)
        return done
    b.write(path, title)
    return done
