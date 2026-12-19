#!/usr/bin/env python3
"""Surface relief for the world textures: one normal map per wall, floor and ground picture.

    .venv/bin/python tools/bump_maps.py                  # makes what is missing
    .venv/bin/python tools/bump_maps.py --remake         # makes all of them again
    .venv/bin/python tools/bump_maps.py --only brick     # only names containing "brick"
    Godot --headless --path godot/mm6_redux --import

The game's pictures are painted: mortar lines, cracks and the gaps between planks are dark,
what stands out is light.  That is read as height and written to
godot/mm6_redux/textures_bump/<name>.png (outside assets/, which tools/build_godot.py
wipes): the lie of that height as a normal map in red and green, and in blue how open each
spot is (dark in joints and cracks), which the viewer uses to shade them where no light
falls straight on the wall.  The viewer lays it over a texture while relief is on (from the start;
key B, or `-- --no-bump` to start without); the pictures themselves are not changed.

The height is taken from the upscaled picture of assets/textures_hd where there is one,
else from the enlarged original the viewer build holds; the same map serves both texture
sets, since both show the same picture at the same size.  Maps are written at half that
size: the relief has no detail finer than that.
"""
import argparse
import sys
from multiprocessing import Pool
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
PLAIN = ROOT / "godot/mm6_redux/assets/textures"
HD = ROOT / "assets/textures_hd"
OUT = ROOT / "godot/mm6_redux/textures_bump"

SKIP = {"wtrtyl"}     # the water is drawn by a shader of its own
DEPTH = 7.0           # how far the relief stands out, in pixels of the picture
FLOOR = 0.045         # contrast below which a picture counts as smooth and is not stretched
HALF = 2              # the map is this many times smaller than the picture
HOLLOW = 1.7          # how much a spot lying below its surroundings is shaded
DARKEST = 0.45        # and the most shade a joint gets


def blur(a, sigma, wrap):
    """Gaussian blur of a 2D array; `wrap`: (down, across), whether the picture repeats that way."""
    r = max(1, int(sigma * 3 + 0.5))
    k = np.exp(-0.5 * (np.arange(-r, r + 1) / sigma) ** 2).astype(np.float32)
    k /= k.sum()
    out = a.astype(np.float32)
    for axis in (0, 1):
        pad = [(0, 0), (0, 0)]
        pad[axis] = (r, r)
        size = out.shape[axis]
        # A wrap pad cannot be wider than the picture; a narrow strip is padded in turns.
        p = out
        left = r
        while left > 0:
            step = min(left, size)
            pad[axis] = (step, step)
            p = np.pad(p, pad, mode="wrap" if wrap[axis] else "edge")
            left -= step
        acc = np.zeros_like(out)
        for i, w in enumerate(k):
            sl = [slice(None), slice(None)]
            sl[axis] = slice(i, i + size)
            acc += w * p[tuple(sl)]
        out = acc
    return out


def repeats(lum):
    """(down, across): does the picture go on into itself over that edge?  Most walls do
    sideways, many do not upwards; a slope worked out across an edge that does not repeat
    would draw a ridge along it."""
    out = []
    for axis in (0, 1):
        a = np.moveaxis(lum, axis, 0)
        seam = np.abs(a[0] - a[-1]).mean()
        within = np.abs(np.diff(a, axis=0)).mean()
        out.append(bool(seam < 2.5 * within + 0.01))
    return tuple(out)


def relief(rgb, alpha):
    """Height 0..1 of a picture, from how light it is.  Broad differences (a painted
    gradient, a dark lower half) are not height and are taken out; what is left are the
    joints, cracks and grain."""
    lum = rgb @ np.array([0.3, 0.55, 0.15], np.float32)
    wrap = repeats(lum)
    fine = blur(lum, 1.6, wrap) - blur(lum, 9, wrap)
    broad = blur(lum, 5, wrap) - blur(lum, 28, wrap)
    h = fine + 0.8 * broad
    h /= max(2.6 * float(h.std()), FLOOR)
    h = np.tanh(h) * 0.5 + 0.5
    if alpha is not None:       # nothing stands out along the edge of a see-through part
        h = 0.5 + (h - 0.5) * np.clip(blur(alpha, 3, wrap) * 2.0 - 1.0, 0, 1)
    return h, wrap


def normal_map(h, wrap):
    def slope(axis):
        p = np.pad(h, [(1, 1) if a == axis else (0, 0) for a in (0, 1)], mode="wrap" if wrap[axis] else "edge")
        lo = [slice(None), slice(None)]
        hi = [slice(None), slice(None)]
        lo[axis] = slice(0, h.shape[axis])
        hi[axis] = slice(2, h.shape[axis] + 2)
        return (p[tuple(hi)] - p[tuple(lo)]) * DEPTH / 2
    right = slope(1)
    down = slope(0)
    # Red: leaning left or right.  Green: up is +, the way Godot reads a normal map, and
    # up in the picture is towards its first row.
    n = np.stack([-right, down, np.ones_like(h)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n


def make(name):
    hd = HD / f"{name}.png"
    im = Image.open(hd if hd.exists() else PLAIN / f"{name}.png")
    alpha = None
    if im.mode in ("RGBA", "LA", "P"):
        im = im.convert("RGBA")
        a = np.asarray(im, np.float32)[..., 3] / 255
        alpha = a if a.min() < 0.99 else None
    rgb = np.asarray(im.convert("RGB"), np.float32) / 255
    h, wrap = relief(rgb, alpha)
    n = normal_map(h, wrap)
    # Godot works the third part of a normal out from the other two, which leaves blue free.
    n[..., 2] = np.clip(1.0 - HOLLOW * np.maximum(blur(h, 6, wrap) - h, 0), DARKEST, 1.0) * 2.0 - 1.0
    out = Image.fromarray(np.clip(n * 127.5 + 127.5 + 0.5, 0, 255).astype(np.uint8), "RGB")
    if min(out.size) >= 32 * HALF:
        out = out.resize((out.width // HALF, out.height // HALF), Image.Resampling.BOX)
    out.save(OUT / f"{name}.png", optimize=True)
    return name, bool(hd.exists()), wrap


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--remake", action="store_true", help="make the maps that are already there again")
    ap.add_argument("--only", default="", help="only textures whose name contains this")
    a = ap.parse_args()
    if not PLAIN.is_dir():
        sys.exit(f"{PLAIN} is missing: build the viewer's maps first (tools/build_godot.py)")
    OUT.mkdir(exist_ok=True)
    names = sorted(p.stem for p in PLAIN.glob("*.png") if p.stem not in SKIP and a.only in p.stem)
    todo = [n for n in names if a.remake or not (OUT / f"{n}.png").exists()]
    upscaled = 0
    with Pool() as pool:
        for k, (name, hd, wrap) in enumerate(pool.imap_unordered(make, todo, chunksize=4), 1):
            upscaled += hd
            if k % 100 == 0:
                print(f"  {k} of {len(todo)}")
    print(f"relief maps: {len(todo)} made ({upscaled} from the upscaled picture, "
          f"{len(todo) - upscaled} from the original), {len(names) - len(todo)} already there and kept")
    print(f"written to {OUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
