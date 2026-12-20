#!/usr/bin/env python3
"""High resolution terrain for an outdoor map of the Godot viewer.

The game stores the ground as 128 x 128 heights (one every 5.12 m, in steps of 0.32 m)
and one picture per square.  This rebuilds it the way a current game would hold it:

  height.f32   the heights resampled 4 x finer with a curve that keeps flat ground flat,
               the stair steps of the 0.32 m rounding taken out, and a sea bed that falls
               away from the shore instead of a flat sheet at sea level
  slope.rgh    the lie of the ground 16 x finer, for lighting, with small unevenness
  splat.png    how much of the map's two other kinds of ground (grass, volcanic rock,
               tropical leaves or swamp: `layers` in terrain.json says which) and of cobbles each
               32 cm of ground shows (the rest is earth), and how far it is from the water
               line.  Read from the game's own squares, including the shapes drawn in its
               transition squares
  shore_*.r8   the ragged water line of the game's shore squares at their own resolution
               (4 cm): which kind of shore square each square of the map is, and for each
               kind the distance of every pixel to its water line
  shore_wide.rg8  how far that line is moved to round the corners of the coast's 5 m
               staircase, and the distance to it for squares without an outline
  shade.png    how much sky each spot sees (hills and buildings shut it out), whether it
               is a crest or a hollow, and a soft shadow under trees and rocks
  terrain.json what the viewer needs to know about the above, and places to look at it from
  buildings.gltf  the buildings that are drawn differently on this ground: round where
               the game builds round from flat sides, and with their walls taken down
               into the ground where the game leaves them in the air (hd_buildings.py)

All of that is one map's own and goes to terrain_hd/<map>/.  The pictures every map shares
go to terrain_hd/materials/, and are made only if they are not there yet:

  <layer>_a/_n.png   the ground materials, made from the game's own squares: colour,
                     relief, surface direction and roughness.  A map uses four of them
  noise.png, water_n.png, water_tile.png   repeating patterns the shaders use
  materials.json     which picture each was made from

Nothing is painted by hand and no picture comes from outside the game.  The viewer shows
this in place of the original ground when G is pressed (godot/mm6_redux/terrain_hd.gd).

    python tools/hd_terrain.py --map oute3
    python tools/hd_terrain.py --map oute2 --check      # only say whether the map can be done
"""
import argparse
import collections
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
import hd_buildings  # noqa: E402
from mm6 import maps  # noqa: E402
from mm6.lod import Lod, unpack_map  # noqa: E402

TILE = 5.12           # metres per map square
STEP = 0.32           # metres per height unit
N = 127               # squares along a side
SEA = -0.03           # the viewer's water level
MESH = 4              # mesh and collision points per square
FINE = 16             # lighting and material points per square
SIZE = 512            # ground material pictures
BANK = 0.9            # metres inland of the water line where the ground's small unevenness sets in
SHALLOW = 0.03        # metres of water over the ground right at the water line
STRAND = 1.92         # metres to either side of the water line that the ground stays that shallow (1.5 mesh cells)
SHORE_RANGE = 4.0     # metres either side of the water line that the shore map tells apart
SHORE_REACH = 1.28    # the same for the outlines of the shore squares
ROUNDING = 1.2        # metres: how far the corners of the coast's 5 m staircase are rounded (0 = not at all)
SHIFT_RANGE = 1.28    # metres the rounding can move the water line at most

# The ground materials: the square each is made from, how far its relief stands out
# (texels) and how rough it is.  Earth is what lies under the others.  Cobbles have no
# square of their own: see Terrain.cobbles.  All of them are made once for every map.
MATERIALS = dict(dirt=("dirttyl", 9.0, 0.92), grass=("grastyl", 5.0, 0.86),
                 rock=("voltyl", 6.0, 0.78), cobble=("drsrns", 12.0, 0.72),
                 tropical=("troptyl", 7.0, 0.74), swamp=("swmtyl", 6.0, 0.8))
PATTERNS = ("noise.png", "water_n.png", "water_tile.png")
# The shader holds four layers: earth, two kinds of ground, cobbles.  Every map has earth
# and roads and at most two of these kinds; which two is the map's own (Terrain.layers),
# in this order.  A map with fewer keeps grass and rock in the free places, as before.
KINDS = ("grass", "rock", "tropical", "swamp")
# Kinds that grow on the ground: they give way on cliffs and where the sea washes over the
# shore, and show drier and lusher patches.  Volcanic rock does none of that; the moss of
# the swamp does.
GROWS = ("grass", "tropical", "swamp")
# Materials with standing water between what grows: the swamp's teal pools.  The water is
# flat, smooth and shiny; what stands out of it keeps the material's own relief.
WET = ("swamp",)


def family(name):
    """What a ground square of the game shows besides earth: 'dirt' (nothing), 'grass',
    'rock', 'tropical', 'swamp', 'cobble', 'shore' (earth and water), 'water', or None if
    this tool has not been taught to read it."""
    if name == "dirttyl":
        return "dirt"
    if name == "wtrtyl":
        return "water"
    if name.startswith("wtrdr"):
        return "shore"
    if name == "grastyl" or name.startswith("grdrt"):
        return "grass"
    if name == "voltyl" or name.startswith("voldrt"):
        return "rock"
    if name.startswith("trop"):
        return "tropical"
    if name.startswith("swm"):
        return "swamp"
    if name.startswith("drsr"):
        return "cobble"
    return None


# ---- small numeric helpers (numpy only) ---------------------------------------------

def blur(a, sigma, wrap=False):
    """Gaussian blur of a 2D array."""
    if sigma <= 0:
        return a.copy()
    r = max(1, int(sigma * 3 + 0.5))
    k = np.exp(-0.5 * (np.arange(-r, r + 1) / sigma) ** 2)
    k /= k.sum()
    out = a.astype(np.float32)
    for axis in (0, 1):
        pad = [(0, 0), (0, 0)]
        pad[axis] = (r, r)
        p = np.pad(out, pad, mode="wrap" if wrap else "edge")
        acc = np.zeros_like(out)
        for i, w in enumerate(k):
            sl = [slice(None), slice(None)]
            sl[axis] = slice(i, i + out.shape[axis])
            acc += w * p[tuple(sl)]
        out = acc
    return out


def smoothstep(lo, hi, x):
    t = np.clip((x - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


def pchip(y, k, axis):
    """Resample k x finer along `axis` with a monotone cubic: it passes through every value,
    never overshoots, and stays level between two equal values."""
    y = np.moveaxis(y.astype(np.float64), axis, 0)
    d = np.diff(y, axis=0)
    m = np.zeros_like(y)
    a, b = d[:-1], d[1:]
    same = a * b > 0
    m[1:-1][same] = 2 * a[same] * b[same] / (a[same] + b[same])
    m[0], m[-1] = d[0], d[-1]
    out = np.empty((d.shape[0] * k + 1,) + y.shape[1:])
    for j in range(k):
        t = j / k
        h00, h10 = 2 * t**3 - 3 * t**2 + 1, t**3 - 2 * t**2 + t
        h01, h11 = -2 * t**3 + 3 * t**2, t**3 - t**2
        out[j:-1:k] = h00 * y[:-1] + h10 * m[:-1] + h01 * y[1:] + h11 * m[1:]
    out[-1] = y[-1]
    return np.moveaxis(out, 0, axis)


def distance(mask, cap):
    """Distance in cells from every cell to the nearest set cell, exact up to `cap`."""
    big = float(cap * 4)
    g = np.where(mask, 0.0, big)
    for sl_a, sl_b in ((slice(1, None), slice(None, -1)), (slice(None, -1), slice(1, None))):
        # one sweep down and one up: distance along a column
        rng = range(1, g.shape[0]) if sl_a.start == 1 else range(g.shape[0] - 2, -1, -1)
        step = -1 if sl_a.start == 1 else 1
        for r in rng:
            np.minimum(g[r], g[r + step] + 1, out=g[r])
    g = np.minimum(g, big)
    best = np.full(g.shape, big * big)
    sq = g * g
    for k in range(-cap, cap + 1):
        shifted = np.full(g.shape, big * big)
        if k >= 0:
            shifted[:, : g.shape[1] - k] = sq[:, k:]
        else:
            shifted[:, -k:] = sq[:, :k]
        np.minimum(best, shifted + k * k, out=best)
    return np.minimum(np.sqrt(best), cap)


def signed(field, reach):
    """Distance in cells to the 0.5 line of a smooth field, + where it is above, exact up to
    `reach`.  Whole cells are too coarse next to the line: there the distance is read off
    the field itself (its value over its steepness)."""
    inside = field > 0.5
    far = np.where(inside, distance(~inside, reach) - 0.5, 0.5 - distance(inside, reach))
    gy, gx = np.gradient(field)
    near = np.clip((field - 0.5) / np.maximum(np.hypot(gx, gy), 0.03), -3, 3)
    return blur(np.where(np.abs(far) < 1.5, near, far), 0.6)


def fbm(shape, beta, seed, lo=0.0, hi=1e9, wrap=True):
    """Fractal noise with power falling as 1/f^beta between two wavelengths (in cells),
    scaled to unit deviation.  Periodic over `shape`."""
    rng = np.random.default_rng(seed)
    fy = np.fft.fftfreq(shape[0])[:, None]
    fx = np.fft.rfftfreq(shape[1])[None, :]
    f = np.hypot(fy, fx)
    f[0, 0] = 1
    amp = f ** (-beta / 2)
    amp[(f > 1 / max(lo, 2.0)) | (f < 1 / hi)] = 0
    amp[0, 0] = 0
    spec = amp * np.exp(2j * np.pi * rng.random(amp.shape))
    out = np.fft.irfft2(spec, s=shape)
    return (out / out.std()).astype(np.float32)


def to8(a):
    return (np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)


# ---- the map --------------------------------------------------------------------------

class Terrain:
    def __init__(self, game, ex, hd, stem):
        self.ex, self.hd, self.stem = ex, hd, stem
        lod = Lod(game / "data/Games.lod")
        self.m = maps.parse_odm(unpack_map(lod.get(stem + ".odm")))
        dtile = json.loads((ex / "tables" / "dtile.json").read_text())
        self.dec = {d["name"].lower(): d for d in json.loads((ex / "tables" / "ddeclist.json").read_text())}
        t = np.frombuffer(self.m.tiles, np.uint8).reshape(128, 128)
        self.names = [[dtile[maps.tile_id(self.m, int(t[r, c]))]["name"].lower() for c in range(N)] for r in range(N)]
        self.base = np.frombuffer(self.m.height, np.uint8).reshape(128, 128).astype(np.float64) * STEP

    def unknown(self):
        """{square name: how many} for the squares of this map `family` cannot read."""
        return collections.Counter(n for row in self.names for n in row if family(n) is None)

    def kinds(self):
        """The KINDS of ground this map shows, in KINDS order."""
        seen = {family(n) for row in self.names for n in row}
        return [k for k in KINDS if k in seen]

    def layers(self):
        """The four materials the shader mixes on this map: earth, the map's two kinds of
        ground (grass and rock where it has fewer), cobbles."""
        two = self.kinds()
        for k in ("grass", "rock"):
            if len(two) < 2 and k not in two:
                two.append(k)
        two.sort(key=KINDS.index)
        return ["dirt", *two, "cobble"]

    def missing(self):
        """Square pictures this map needs that have not been extracted from the game."""
        need = {n for row in self.names for n in row} | {m[0] for m in MATERIALS.values()} | {"wtrtyl"}
        return sorted(n for n in need if not (self.ex / "images" / "bitmaps" / f"{n}.png").exists())

    def picture(self, name, original=False):
        """A ground square of the game: its upscaled version unless the original is asked for."""
        p = self.hd / f"{name}.png"
        if original or not p.exists():
            p = self.ex / "images" / "bitmaps" / f"{name}.png"
        return np.array(Image.open(p).convert("RGBA")).astype(np.float32) / 255

    # ---- what the ground is made of ---------------------------------------------------
    def cover(self, res, layers):
        """Per `res` x `res` cells of a square: share of land, of the two middle `layers`
        (the map's kinds of ground) and of cobbles.

        The game's transition squares carry two materials each, one of them earth; which
        is which is read from the colour and from the see-through part of the shore
        squares, which is water.  Earth is the only red-brown one among those read so far:
        green minus red is above -20/255 for the grass, rock, cobbles, tropical leaves and
        swamp and below it for earth.  The tropical squares clear it widely (95 % of the
        leaves at +0.067 or more, 95 % of the earth at -0.094 or less), and so do the
        swamp's (its moss and pools at +0.055 or more, its earth at -0.13 or less).  A
        red-brown ground such as sand or cracked earth needs a rule of its own here."""
        cells = {}

        def cell(name):
            if name not in cells:
                im = self.picture(name, original=True)
                not_earth = (im[..., 1] - im[..., 0] > -20 / 255).astype(np.float32)
                zero, one = np.zeros_like(not_earth), np.ones_like(not_earth)
                kind = family(name)
                land = (im[..., 3] > 0.5).astype(np.float32) if kind == "shore" else (zero if kind == "water" else one)
                first = not_earth if kind == layers[1] else zero
                second = not_earth if kind == layers[2] else zero
                cobble = not_earth if kind == "cobble" else zero
                stack = np.stack([land, first * land, second * land, cobble * land])
                f = stack.shape[1] // res
                cells[name] = stack.reshape(4, res, f, res, f).mean((2, 4))
            return cells[name]

        out = np.zeros((4, N * res, N * res), np.float32)
        for r in range(N):
            for c in range(N):
                out[:, r * res:(r + 1) * res, c * res:(c + 1) * res] = cell(self.names[r][c])
        return out

    # ---- buildings ----------------------------------------------------------------------
    def buildings(self, res):
        """Height of the highest building face over each cell (0 where there is none)."""
        size = N * res
        top = np.zeros((size, size), np.float32)
        px = lambda v: ((v[:, 0] / 100 / TILE + 64) * res, (64 - v[:, 1] / 100 / TILE) * res)
        for mod in self.m.models:
            V = np.array(mod.vertices, float)
            faces = sorted((f for f in mod.faces if len(f.verts) >= 3), key=lambda f: V[list(f.verts), 2].max())
            x, y = px(V)
            lo = (max(int(x.min()) - 2, 0), max(int(y.min()) - 2, 0))
            hi = (min(int(x.max()) + 3, size), min(int(y.max()) + 3, size))
            if hi[0] <= lo[0] or hi[1] <= lo[1]:
                continue
            im = Image.new("F", (hi[0] - lo[0], hi[1] - lo[1]), 0.0)
            draw = ImageDraw.Draw(im)
            for f in faces:
                idx = list(f.verts)
                pts = [(x[i] - lo[0], y[i] - lo[1]) for i in idx]
                draw.polygon(pts, fill=float(V[idx, 2].max() / 100))
            part = top[lo[1]:hi[1], lo[0]:hi[0]]
            np.maximum(part, np.array(im), out=part)
        return top

    def remade(self, mesh, project, out):
        """The buildings that are round, or whose walls end in the air above this ground,
        drawn again for it (hd_buildings.py).  `mesh`: the ground's heights."""
        scene = project / "assets" / self.stem / "scene.json"
        if not scene.exists():
            sys.exit(f"{scene} is missing: the map has to be built first (make build)")
        dynamic = {tuple(int(k) for k in f["id"].split(".")) for f in json.loads(scene.read_text())["faces"]}
        textures = {}
        for name in {f.texture.lower() for mod in self.m.models for f in mod.faces if f.texture}:
            p = self.ex / "images" / "bitmaps" / f"{name}.png"
            if p.exists():
                im = Image.open(p)
                textures[name] = (*im.size, im.mode == "RGBA" and im.getextrema()[3][0] < 255)

        def ground(xy):         # game units in, game units out
            last = mesh.shape[0] - 1.001
            u = np.clip((xy[:, 0] / 100 / TILE + 64) * MESH, 0, last)
            v = np.clip((64 - xy[:, 1] / 100 / TILE) * MESH, 0, last)
            c, r = u.astype(int), v.astype(int)
            fx, fy = u - c, v - r
            top = mesh[r, c] * (1 - fx) + mesh[r, c + 1] * fx
            bottom = mesh[r + 1, c] * (1 - fx) + mesh[r + 1, c + 1] * fx
            return (top * (1 - fy) + bottom * fy) * 100

        return hd_buildings.build(self.m, textures, "../../assets/textures", out / "buildings.gltf",
                                  f"{self.stem} buildings", dynamic, ground, SEA * 100)

    # ---- heights --------------------------------------------------------------------------
    def heights(self, shore, rounded, built, dry):
        """The ground `FINE` x finer: (N * FINE + 1) squared, in metres.

        `shore`: metres to the water line per fine cell (negative in the water).
        `rounded`: the same for a water line with the corners of the game's staircase cut.
        `built`: building tops per fine cell.  `dry`: share of land per fine cell."""
        H = self.base
        # Where something is built, and along the coast, every stored height is kept as it
        # is.  Elsewhere the 0.32 m rounding is undone: each height may move by half a step
        # towards the smooth surface through its neighbours, which removes the terraces.
        near = blur((built[::FINE, ::FINE] > 0).astype(np.float32), 1.0) > 0.02
        pinned = np.zeros(H.shape, bool)
        pinned[:N, :N] |= near
        pinned[1:, :N] |= near
        pinned[:N, 1:] |= near
        pinned[1:, 1:] |= near
        pinned |= H == 0
        soft = np.clip(blur(H, 0.8), H - STEP / 2, H + STEP / 2)
        H = np.where(pinned, H, soft)
        fine = pchip(pchip(H, FINE, 0), FINE, 1).astype(np.float32)

        # Small unevenness: next to nothing on level ground, more on slopes, none where
        # buildings stand or in the water.
        gy, gx = np.gradient(blur(fine, FINE / 2), TILE / FINE)
        steep = smoothstep(0.08, 0.7, np.hypot(gx, gy))
        size = fine.shape[0]
        lumps = fbm((size, size), 2.6, 11, lo=6, hi=FINE * 6) * (0.012 + 0.09 * steep)
        calm = 1 - smoothstep(0.0, 0.25, blur(np.pad((built > 0).astype(np.float32), ((0, 1), (0, 1)), mode="edge"), 6))
        land = np.pad(smoothstep(BANK, BANK + 1.5, shore), ((0, 1), (0, 1)), mode="edge")
        fine = fine + lumps * calm * land

        # The sea bed: the game keeps water squares level with the beach.  Here the ground
        # falls away from the shore, gently at first and levelling out at 5 m.
        #
        # The water line itself is drawn by the shaders from the outlines of the game's
        # shore squares, which are far finer than this grid (4 cm against 1.28 m).  So the
        # ground cannot follow it; instead a strand runs along the whole shore, `STRAND`
        # metres to either side of the line, where the ground lies level just under the
        # surface (SHALLOW).  The water is drawn over the part of it the outline says is
        # water, and what the outline says is land shows as land.  Every triangle the line
        # crosses is then wholly under the surface (or water would be missing on it), and
        # none falls away (or a glancing eye would look through the undrawn water over
        # its land at the bed beyond).
        pad = lambda x: np.pad(x, ((0, 1), (0, 1)), mode="edge")
        strand = SEA - SHALLOW
        cell = TILE / FINE
        to_water = pad(distance(dry < 0.999, 16) * cell)       # metres to the nearest cell with any water
        out = pad(np.maximum(distance(dry > 0, 44) * cell - STRAND, 0))      # metres beyond the strand
        # Land comes down to the strand over a metre and a half; ground the game keeps
        # exactly at sea level rises a few centimetres instead, so it does not lie wet.
        fine = strand + (fine - strand) * smoothstep(STRAND, STRAND + 1.6, to_water)
        fine = np.maximum(fine, strand + (0.07 - strand) * smoothstep(STRAND, STRAND + 2.5, to_water))
        # Further out the bed falls away along the rounded line, so the shallows do not
        # show the staircase of the game's squares as steps of colour.  The fall sets in
        # gradually and the bed is smoothed: a crease in it shows through the water as a
        # straight line.
        deep = np.minimum(pad(np.maximum(-rounded, 0)), 0.5 * out)       # no wall where the strand ends
        gentle = deep * deep / (deep + 2.5)
        ripple = fbm((size, size), 2.2, 5, lo=24, hi=FINE * 10) * 0.12 * smoothstep(2.0, 9.0, deep)
        drop = 0.1 * np.minimum(out, 3.0) + 0.12 * np.clip(out - 3.0, 0.0, 9.0) + 5.0 * (1 - np.exp(-gentle / 7.0))
        fine = np.where(out > 0, np.minimum(fine, strand) - drop + ripple, fine)
        fine = fine + (blur(fine, 8) - fine) * smoothstep(0.3, 2.0, out)
        # The strand itself, exactly: under the surface wherever there is water within
        # reach of a triangle, and no deeper wherever there is land within reach of one.
        fine = np.where(to_water <= STRAND, np.minimum(fine, strand), fine)
        return np.where(out > 0, fine, np.maximum(fine, strand))

    def outlines(self):
        """({shore square name: number from 1}, their outlines as distance maps: one byte per
        pixel, 128 = the water line, SHORE_REACH metres either side spread over the rest)."""
        names = sorted({n for row in self.names for n in row if n.startswith("wtrdr")})
        maps_, pad = [], int(round(SHORE_REACH / TILE * 128))
        for name in names:
            im = self.picture(name, original=True)
            land = np.pad(im[..., 3] > 0.5, pad, mode="edge")       # the outline runs on past the square
            cells = np.where(land, distance(~land, pad) - 0.5, 0.5 - distance(land, pad))[pad:-pad, pad:-pad]
            metres = blur(cells, 0.7) * TILE / im.shape[0]
            maps_.append(to8(0.5 + metres / (2 * SHORE_REACH)))
        return {n: i + 1 for i, n in enumerate(names)}, np.stack(maps_) if maps_ else np.zeros((0, 128, 128), np.uint8)

    def rim(self):
        """Colour of the dark wet rim the game's shore squares draw where earth meets water:
        the mean of the three pixels of land nearest the water, as sRGB 0-1."""
        seen = []
        for name in sorted({n for row in self.names for n in row if n.startswith("wtrdr")}):
            im = self.picture(name, original=True)
            land = im[..., 3] > 0.5
            near = land & (distance(~land, 4) <= 3)
            seen.append(im[near][:, :3])
        return np.concatenate(seen).mean(0) if seen else np.array([0.26, 0.28, 0.28])

    # ---- baked shading ----------------------------------------------------------------------
    def sky_view(self, ground, built):
        """Share of the sky each cell sees, with hills and buildings as the things in the way."""
        # Only what is built stands in the way besides the ground itself, and a tower
        # counts as no taller than a house: its shade would reach across half a hill.
        occ = np.where(built > 0, np.maximum(ground, np.minimum(built, ground + 6.0)), ground)
        dist = (1, 2, 3, 5, 8, 12, 18, 26)
        total = np.zeros_like(ground)
        dirs = 12
        for k in range(dirs):
            ang = 2 * np.pi * (k + 0.5) / dirs
            horizon = np.zeros_like(ground)
            for d in dist:
                dy, dx = int(round(np.sin(ang) * d)), int(round(np.cos(ang) * d))
                shifted = np.roll(occ, (-dy, -dx), (0, 1))
                metres = np.hypot(dy, dx) * TILE / FINE * 2
                np.maximum(horizon, (shifted - ground) / metres, out=horizon)
            total += 1 / (1 + horizon * horizon)
        return np.maximum(blur(total / dirs, 1.5), 0.3)

    def blobs(self, res):
        """A soft patch of shade under every tree, rock and other standing decoration."""
        size = N * res
        shade = np.zeros((size, size), np.float32)
        for o in self.m.decorations:
            rec = self.dec.get(o.name.lower())
            if not rec or rec["radius"] <= 0 or rec["height"] <= 0 or rec["flags"] & 0x60:
                continue
            reach = rec["radius"] / 100 * (2.6 if "tree" in o.name.lower() else 1.3)   # crowns are wider than trunks
            cx, cy = (o.pos[0] / 100 / TILE + 64) * res, (64 - o.pos[1] / 100 / TILE) * res
            r = reach / TILE * res
            x0, x1 = max(int(cx - r * 1.5), 0), min(int(cx + r * 1.5) + 2, size)
            y0, y1 = max(int(cy - r * 1.5), 0), min(int(cy + r * 1.5) + 2, size)
            if x1 <= x0 or y1 <= y0:
                continue
            yy, xx = np.mgrid[y0:y1, x0:x1]
            d = np.hypot(xx - cx, yy - cy) / r
            part = shade[y0:y1, x0:x1]
            np.maximum(part, 1 - smoothstep(0.35, 1.4, d), out=part)
        return shade

    # ---- ground materials ---------------------------------------------------------------------
    def material(self, name, rgb, depth, rough):
        """colour + relief (alpha), and surface direction + roughness + crevice shade.
        `depth`: how far the relief stands out, in texels."""
        lum = rgb @ np.array([0.3, 0.55, 0.15], np.float32)
        relief = 0.65 * blur(lum, 1.6, True) + 0.35 * blur(lum, 7, True)
        relief = (relief - relief.min()) / max(np.ptp(relief), 1e-6)
        dx = (np.roll(relief, -1, 1) - np.roll(relief, 1, 1)) * depth / 2
        dy = (np.roll(relief, -1, 0) - np.roll(relief, 1, 0)) * depth / 2
        n = np.stack([-dx, -dy, np.ones_like(dx)], -1)
        n /= np.linalg.norm(n, axis=-1, keepdims=True)
        crevice = np.clip(0.55 + 0.9 * (relief - blur(relief, 10, True)) + 0.45 * relief, 0, 1)
        roughness = np.clip(rough + 0.12 * (0.5 - relief), 0, 1)
        if name in WET:
            # Standing water is bluer than anything that grows in it (blue minus red: the
            # swamp's moss about -0.1, its pools about +0.17).  It lies flat at the foot
            # of the relief and shines.
            water = smoothstep(0.0, 0.12, rgb[..., 2] - rgb[..., 0])
            water = np.maximum(water, blur(water, 1.0, True))
            relief = relief * (1 - water) + np.percentile(relief, 5) * water
            dx = (np.roll(relief, -1, 1) - np.roll(relief, 1, 1)) * depth / 2
            dy = (np.roll(relief, -1, 0) - np.roll(relief, 1, 0)) * depth / 2
            n = np.stack([-dx, -dy, np.ones_like(dx)], -1)
            n /= np.linalg.norm(n, axis=-1, keepdims=True)
            roughness = roughness * (1 - water) + 0.12 * water
        # Take most of the painted shadow out of the colour; the light puts it back.
        flat = rgb / np.maximum(0.45 + 0.55 * (blur(lum, 2.5, True) / max(lum.mean(), 1e-6))[..., None], 0.2)
        flat = np.clip(0.5 * rgb + 0.5 * flat, 0, 1)
        a = np.dstack([to8(flat), to8(relief)])
        b = np.dstack([to8(n[..., 0] * 0.5 + 0.5), to8(n[..., 1] * 0.5 + 0.5), to8(roughness), to8(crevice)])
        return Image.fromarray(a, "RGBA"), Image.fromarray(b, "RGBA")

    def cobbles(self):
        """The game has cobbles only as a strip inside its road squares.  Cut the strip out
        of the straight north-south road and lay it beside its mirror image, which repeats."""
        im = self.picture("drsrns")
        size = im.shape[0]
        grey = (im[..., 1] - im[..., 0] > -20 / 255).mean(0)
        cols = np.flatnonzero(grey > 0.9)
        inset = max(2, size // 100)
        x0, x1 = cols.min() + inset, cols.max() + 1 - inset
        strip = im[:, x0:x1, :3]
        both = np.concatenate([strip, strip[:, ::-1]], 1)
        wide = np.array(Image.fromarray(to8(both), "RGB").resize((SIZE, SIZE), Image.LANCZOS)).astype(np.float32) / 255
        return wide, 2 * (x1 - x0) / size * TILE       # picture, metres it covers across

    def square(self, name):
        im = self.picture(name)[..., :3]
        if im.shape[0] != SIZE:
            im = np.array(Image.fromarray(to8(im), "RGB").resize((SIZE, SIZE), Image.LANCZOS)).astype(np.float32) / 255
        return im

    def upscaled(self, name):
        return (self.hd / f"{name}.png").exists()

    def materials(self, folder, remake=False):
        """The pictures all maps share, in `folder`: the ground materials and the shaders'
        repeating patterns.  A picture that is already there is left alone; only what is
        missing is made (everything with `remake`).  Returns (made, kept) file names."""
        folder.mkdir(parents=True, exist_ok=True)
        record_path = folder / "materials.json"
        record = json.loads(record_path.read_text()) if record_path.exists() else {}
        known = {l["name"]: l for l in record.get("layers", [])}
        made, kept, layers = [], [], []
        for name, (source, depth, rough) in MATERIALS.items():
            files = [f"{name}_a.png", f"{name}_n.png"]
            if not remake and name in known and all((folder / f).exists() for f in files):
                kept += files
                layers.append(known[name])
                if self.upscaled(source) and not known[name].get("upscaled"):
                    print(f"  note: {name} was made from the game's own picture; an upscaled {source}.png "
                          f"is there now, and --remake-textures would use it")
                continue
            across = TILE
            if name == "cobble":
                rgb, across = self.cobbles()
            else:
                rgb = self.square(source)
            colour, surface = self.material(name, rgb, depth, rough)
            colour.save(folder / files[0])
            surface.save(folder / files[1])
            made += files
            layers.append(dict(name=name, source=source, upscaled=self.upscaled(source),
                               across=[round(float(across), 4), TILE]))
        if not remake and all((folder / f).exists() for f in PATTERNS):
            kept += PATTERNS
        else:
            # Two patterns to push outlines about, one to mix scales, one fine.
            noise = np.dstack([to8(0.5 + 0.22 * fbm((512, 512), 2.4, s, lo=lo, hi=hi)) for s, lo, hi in
                               ((1, 8, 256), (2, 8, 256), (3, 40, 512), (4, 3, 64))])
            Image.fromarray(noise, "RGBA").save(folder / "noise.png")
            # Water surface direction from the game's own water square: its bright lines are crests.
            water = self.square("wtrtyl")
            lum = blur(water @ np.array([0.3, 0.55, 0.15], np.float32), 2.0, True)
            lum = (lum - lum.min()) / max(np.ptp(lum), 1e-6)
            dx = (np.roll(lum, -1, 1) - np.roll(lum, 1, 1)) * 14
            dy = (np.roll(lum, -1, 0) - np.roll(lum, 1, 0)) * 14
            Image.fromarray(np.dstack([to8(0.5 - dx * 0.5), to8(0.5 - dy * 0.5), to8(lum)]), "RGB").save(folder / "water_n.png")
            Image.fromarray(to8(water), "RGB").save(folder / "water_tile.png")
            made += PATTERNS
            record["water"] = dict(source="wtrtyl", upscaled=self.upscaled("wtrtyl"))
        record["layers"] = layers
        if made or not record_path.exists():
            record_path.write_text(json.dumps(record, indent=1))
        return made, kept

    # ---- where to look ----------------------------------------------------------------------
    def views(self, index):
        """Places to judge the result from, picked from the map itself, as
        [name, eye x, metres above the ground, eye z, look-at x, metres above the ground, look-at z]
        in the viewer's metres: over the land, at the shore from three distances, at the
        highest hill, along a road, where grass or rock meets earth, and where tropical
        leaves and swamp do."""
        land = np.argwhere(index == 0)
        if not len(land):
            return []
        mid = land.mean(0)
        at = lambda r, c: ((c + 0.5 - 64) * TILE, (r + 0.5 - 64) * TILE)
        nearest = lambda cells: cells[np.argmin(((np.asarray(cells) - mid) ** 2).sum(1))]
        named = lambda test: [(r, c) for r in range(N) for c in range(N) if test(self.names[r][c])]
        mx, mz = at(*mid)
        out = [["above", mx, 170.0, mz + 200.0, mx, 0.0, mz]]
        shore = np.argwhere((index > 0) & (index < 255))
        if len(shore):
            r, c = nearest(shore)
            x, z = at(r, c)
            r0, c0 = max(r - 3, 0), max(c - 3, 0)
            near = index[r0:r + 4, c0:c + 4]
            wet, dry = np.argwhere(near == 255), np.argwhere(near == 0)
            d = (wet.mean(0) - dry.mean(0))[::-1] if len(wet) and len(dry) else np.array([1.0, 0.0])
            d = d / max(np.hypot(*d), 1e-6)         # towards the water, as (x, z)
            out.append(["shore", x - d[0] * 9, 2.2, z - d[1] * 9, x + d[0] * 4, 0.0, z + d[1] * 4])
            out.append(["rim", x - d[0] * 4.5, 1.7, z - d[1] * 4.5, x + d[0] * 1.5, 0.0, z + d[1] * 1.5])
            out.append(["bay", x - d[0] * 40, 16.0, z - d[1] * 40, x + d[0] * 10, 0.0, z + d[1] * 10])
        r, c = np.unravel_index(np.argmax(self.base), self.base.shape)
        px, pz = (c - 64) * TILE, (r - 64) * TILE
        d = np.array([mx - px, mz - pz])
        d = d / max(np.hypot(*d), 1e-6) if np.hypot(*d) > 1 else np.array([0.0, 1.0])
        out.append(["hill", px + d[0] * 70, 9.0, pz + d[1] * 70, px, 0.0, pz])
        for tile, dx, dz in (("drsrew", 30.0, 0.0), ("drsrns", 0.0, 30.0)):
            cells = named(lambda n: n == tile)
            if cells:
                x, z = at(*nearest(cells))
                out.append(["road", x - dx / 6, 1.7, z - dz / 6, x + dx, 0.3, z + dz])
                break
        cells = named(lambda n: n.startswith(("grdrt", "voldrt")))
        if cells:
            x, z = at(*nearest(cells))
            out.append(["meet", x + 4.0, 1.7, z + 5.0, x, 0.0, z])
        cells = named(lambda n: n.startswith("trop") and n != "troptyl")
        if cells:
            x, z = at(*nearest(cells))
            out.append(["leaves", x + 4.0, 1.7, z + 5.0, x, 0.0, z])
        cells = named(lambda n: n.startswith("swmdr"))
        if cells:
            # Swamp lies on slopes as often as not (Castle Ironfist): where it meets earth
            # on the most level ground, so the view shows the swamp and not a bank.
            spread = lambda rc: np.ptp(self.base[max(rc[0] - 1, 0):rc[0] + 3, max(rc[1] - 1, 0):rc[1] + 3])
            r, c = min(cells, key=lambda rc: (round(spread(rc) / STEP), np.sum((np.asarray(rc) - mid) ** 2)))
            x, z = at(r, c)
            out.append(["swamp", x + 4.0, 1.7, z + 5.0, x, 0.0, z])
        return [[v[0]] + [round(float(n), 1) for n in v[1:]] for v in out]


def build(a):
    t = Terrain(a.game, a.extracted, a.textures_hd, a.map)
    unknown, missing = t.unknown(), t.missing()
    if unknown:
        listed = ", ".join(f"{n} ({k})" for n, k in unknown.most_common())
        sys.exit(f"{a.map}: {sum(unknown.values())} of its {N * N} squares show ground this tool cannot read: "
                 f"{listed}.\nIt reads earth, grass, volcanic rock, tropical ground, swamp, roads, shore and water. "
                 f"A new kind of ground has to be added to family(), KINDS and MATERIALS, and to the shader "
                 f"(.claude/skills/hd-terrain/references/new-ground.md).")
    if len(t.kinds()) > 2:
        sys.exit(f"{a.map}: it shows {', '.join(t.kinds())}: the shader holds only two kinds of ground "
                 f"besides earth and cobbles.")
    if missing:
        sys.exit(f"{a.map}: these square pictures are not in {t.ex / 'images' / 'bitmaps'}: {', '.join(missing)}")
    layers = t.layers()
    if a.check:
        kinds = collections.Counter(family(n) for row in t.names for n in row)
        print(f"{a.map}: can be done. Squares: " + ", ".join(f"{k} {v}" for k, v in kinds.most_common())
              + f". Layers: {', '.join(layers)}")
        return
    out = a.project / "terrain_hd" / a.map
    out.mkdir(parents=True, exist_ok=True)
    made, kept = t.materials(a.project / "terrain_hd" / "materials", a.remake_textures)
    res = FINE

    land, first, second, cobble = t.cover(res, layers)
    built = t.buildings(res)

    # Water line: the outline the game draws in its shore squares, as it is.  This map
    # of it, one value every 32 cm, serves everything broad (sea bed, wet ground, where
    # grass stops); the line itself is drawn from the shore squares' own outlines below.
    cell = TILE / res
    shore = signed(blur(land, 0.8), 40) * cell        # metres, + on land

    # The game's coast is a staircase of 5 m squares.  Its corners are rounded a little:
    # a second water line is drawn through the same squares with a wider brush, and what
    # it differs by from the first (both without the ragged detail, so that stays) is how
    # far the water line is moved at each spot.  It is nothing along a straight shore.
    if ROUNDING > 0:
        plain = signed(blur(land, 1.5), 14) * cell
        wide = signed(blur(land, ROUNDING / cell), 14) * cell
        shift = blur(wide - plain, 1.5) * (1 - smoothstep(2.2, 3.6, np.abs(plain)))
        shift = np.clip(shift, -SHIFT_RANGE, SHIFT_RANGE)
    else:
        shift = np.zeros_like(shore)
    # Two things the shaders need of this, every 64 cm: the shift, and the distance to
    # the game's line for the squares that have no outline of their own.
    half = lambda x: x.reshape(N * res // 2, 2, N * res // 2, 2).mean((1, 3))
    np.dstack([to8(0.5 + half(shift) / (2 * SHIFT_RANGE)),
               to8(0.5 + np.clip(half(shore), -SHORE_REACH, SHORE_REACH) / (2 * SHORE_REACH))]).tofile(out / "shore_wide.rg8")
    shore = shore + shift
    # Where there is land and where water once the line has moved: a cell counts as both
    # if either line says so, which keeps the strand under all of it.
    land = np.clip(np.where(shore > 0, np.maximum(land, 0.5), np.minimum(land, 0.5)), 0, 1)

    # The ragged outline, at the resolution the game drew it: for every kind of shore
    # square, the distance from each of its 128 x 128 pixels to its water line, and for
    # every square of the map which kind it is (0 = land, 255 = water).
    kinds, outlines = t.outlines()
    index = np.array([[kinds.get(n, 255 if n.startswith("wtr") else 0) for n in row] for row in t.names], np.uint8)
    index.tofile(out / "shore_index.r8")
    outlines.tofile(out / "shore_tiles.r8")

    smooth = blur(land, 7.0) + 0.10 * fbm((N * res, N * res), 2.4, 21, lo=16, hi=160) > 0.5
    rounded = blur((distance(~smooth, 40) - distance(smooth, 40)) * TILE / res, 1.5)
    fine = t.heights(shore, rounded, built, land)
    mesh = fine[::FINE // MESH, ::FINE // MESH]
    np.ascontiguousarray(mesh, np.float32).tofile(out / "height.f32")
    np.ascontiguousarray(t.base, np.float32).tofile(out / "base.f32")
    remade = t.remade(mesh, a.project, out)
    gy, gx = np.gradient(fine, TILE / FINE)
    np.ascontiguousarray(np.dstack([gx, gy]), np.float16).tofile(out / "slope.rgh")

    # What the ground is made of.  The squares' outlines are softened so the shader can
    # redraw them from the relief of the materials themselves.
    soft = lambda x, s: np.clip(blur(x, s), 0, 1)
    splat = np.dstack([to8(soft(first, 3.0)), to8(soft(second, 3.0)), to8(soft(cobble, 0.7)),
                       to8(0.5 + shore / (2 * SHORE_RANGE))])
    Image.fromarray(splat, "RGBA").save(out / "splat.png")

    half = fine[:-1:2, :-1:2]
    sky = t.sky_view(half, built[::2, ::2])
    sky = np.array(Image.fromarray(sky).resize((N * res, N * res), Image.BILINEAR))
    wide = blur(fine[:-1, :-1], 10)
    crest = np.clip(0.5 + (fine[:-1, :-1] - wide) * 0.9, 0, 1)        # above its surroundings = crest
    shade = np.dstack([to8(sky), to8(crest), to8(t.blobs(res))])
    Image.fromarray(shade, "RGB").save(out / "shade.png")

    meta = dict(map=a.map, squares=N, square=TILE, mesh=MESH, fine=FINE, sea=SEA,
                size=mesh.shape[0], fine_size=fine.shape[0], splat_size=N * res,
                low=float(mesh.min()), high=float(mesh.max()), shore_range=SHORE_RANGE, shore_reach=SHORE_REACH, shore_shift=SHIFT_RANGE, rounding=ROUNDING, shore_kinds=int(outlines.shape[0]),
                shore_pixels=int(outlines.shape[1]) if len(outlines) else 0, rim=[round(float(v), 4) for v in t.rim()],
                layers=[dict(name=n, grows=n in GROWS) for n in layers], views=t.views(index))
    (out / "terrain.json").write_text(json.dumps(meta, indent=1))

    if a.preview:        # a picture from above, to check the result without the viewer
        shared = a.project / "terrain_hd" / "materials"
        mean = [np.array(Image.open(shared / f"{n}_a.png").convert("RGB")).reshape(-1, 3).mean(0) / 255 for n in layers]
        g, r, c = (splat[..., i].astype(np.float32)[..., None] / 255 for i in range(3))
        d = np.clip(1 - g - r - c, 0, 1)
        col = d * mean[0] + g * mean[1] + r * mean[2] + c * mean[3]
        light = np.clip(0.75 - 0.8 * gx[:-1, :-1] - 0.5 * gy[:-1, :-1], 0.2, 1.4)[..., None]
        col = col * light * (shade[..., 0:1] / 255.0) * (1 - 0.4 * shade[..., 2:3] / 255.0)
        depth = np.clip((SEA - fine[:-1, :-1]) / 3.0, 0, 1)[..., None]
        col = col * (1 - depth) + np.array([0.08, 0.2, 0.42]) * depth
        Image.fromarray(to8(col), "RGB").save(a.preview)

    slopes = np.hypot(gx, gy)[fine > 0.05]
    print(f"{a.map}: {mesh.shape[0]} x {mesh.shape[0]} heights ({TILE / MESH:.2f} m apart), "
          f"{fine.shape[0]} x {fine.shape[0]} for lighting, materials every {TILE / res * 100:.0f} cm "
          f"({', '.join(layers)})")
    print(f"  ground from {mesh.min():.2f} to {mesh.max():.2f} m; steeper than 45 degrees: "
          f"{(slopes > 1).mean() * 100:.1f} % of the land")
    print(f"  shared pictures in terrain_hd/materials: {len(made)} made ({', '.join(made) or 'none'}), "
          f"{len(kept)} already there and kept")
    grid = fine[::FINE, ::FINE]
    moved = np.abs(grid - t.base)[t.base > 0]
    print(f"  stored heights moved by at most {moved.max():.2f} m (mean {moved.mean():.3f} m)")
    print(f"  buildings: {len(remade['names'])} of {remade['models']} drawn again: {remade['round']} round or with rounded corners, "
          f"{remade['founded']} with {remade['walls']} walls taken down into the ground; {remade['triangles']} triangles")
    print(f"  written to {out}")


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--game", type=Path, default=Path("game"))
    ap.add_argument("--extracted", type=Path, default=Path("extracted"))
    ap.add_argument("--textures-hd", type=Path, default=Path("assets/textures_hd"))
    ap.add_argument("--project", type=Path, default=Path("godot/mm6_redux"))
    ap.add_argument("--map", default="oute3")
    ap.add_argument("--preview", type=Path, help="also save a picture of the result seen from above")
    ap.add_argument("--check", action="store_true", help="only say whether the map can be done; write nothing")
    ap.add_argument("--remake-textures", action="store_true",
                    help="make the shared ground materials again even though they are there")
    build(ap.parse_args())


if __name__ == "__main__":
    main()
