#!/usr/bin/env python3
"""High resolution alternatives of the world textures, made by an image upscaler.

The game's bitmaps are at most 256 pixels wide.  build_godot.py enlarges them with a
Lanczos filter; this tool prepares them for a learned upscaler instead (Topaz Image
Upscale, "Low Resolution V2", x4, run through ElevenLabs) and cuts the result back
into one file per texture.  The originals in extracted/images/bitmaps are not touched:
the enlarged versions are written next to them, under assets/textures_hd.

    python tools/hd_textures.py pack   WORK      # WORK/sheets/sheet_NN.png + WORK/sheets.json
    ... upscale every sheet x4 and save it as WORK/up/sheet_NN.png ...
    python tools/hd_textures.py unpack WORK      # assets/textures_hd/<name>.png + links

A texture is drawn repeated, so each one goes on the sheet with a margin showing what
lies beyond its edges (its own opposite edge, or for a terrain tile the neighbouring
tiles).  The upscaler then sees the right surroundings, and the margin gives a second
rendering of the opposite edge to blend into, so the enlarged texture still repeats
without a seam.
"""
import argparse
import json
import os
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_godot  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
BITMAPS = ROOT / "extracted" / "images" / "bitmaps"
OUT = ROOT / "assets" / "textures_hd"
PROJECT = ROOT / "godot" / "mm6_redux"
SHEET = 1024          # the upscaler takes this to 4096, its largest output
MARGIN = 16           # source pixels of surroundings around each texture on the sheet
BLEND = 8             # source pixels over which an edge is blended into its other rendering
FACTOR = 4


def used(project):
    """Names of the textures the built maps show, and which of them are terrain tiles."""
    names = sorted(p.stem for p in (project / "assets" / "textures").glob("*.png"))
    terrain, wrap = set(), set()
    for g in (project / "assets").glob("*/map.gltf"):
        doc = json.loads(g.read_text())
        for mesh in doc["meshes"]:
            for prim in mesh["primitives"]:
                pbr = doc["materials"][prim["material"]]["pbrMetallicRoughness"]
                if "baseColorTexture" in pbr:
                    uri = doc["images"][doc["textures"][pbr["baseColorTexture"]["index"]]["source"]]["uri"]
                    (terrain if mesh["name"] == "terrain" else wrap).add(Path(uri).stem)
    return names, (terrain - wrap) - {"wtrtyl"}


def pack(a):
    names, terrain = used(a.project)
    if a.names:
        names = a.names
    names = [n for n in names if a.redo or not (OUT / f"{n}.png").exists()]
    images = {n: np.array(Image.open(BITMAPS / f"{n}.png").convert("RGBA")) for n in names}
    build_godot.PAD = MARGIN        # the neighbour margins of terrain tiles, at our width
    pads = build_godot.neighbour_pads({n: images[n] for n in names if n in terrain})
    tiles = []
    for n in names:
        im = images[n]
        p = pads.get(n)
        if p is None:
            p = np.pad(im, ((MARGIN, MARGIN), (MARGIN, MARGIN), (0, 0)), mode="wrap")
        keyed = bool((im[..., 3] < 255).any())
        rgb = build_godot.bleed(p) if keyed else p[..., :3]
        tiles.append((n, np.ascontiguousarray(rgb), n not in pads))
    tiles.sort(key=lambda t: (-t[1].shape[0], -t[1].shape[1], t[0]))

    sheets = []                     # each: list of shelves [y, height, x used]
    place = {}
    for n, t, wraps in tiles:
        h, w = t.shape[:2]
        assert w <= SHEET and h <= SHEET, n
        spot = None
        for i, shelves in enumerate(sheets):
            for s in shelves:
                if s[1] >= h and s[2] + w <= SHEET:
                    spot = (i, s)
                    break
            if spot is None:
                top = shelves[-1][0] + shelves[-1][1]
                if top + h <= SHEET:
                    shelves.append([top, h, 0])
                    spot = (i, shelves[-1])
            if spot:
                break
        if spot is None:
            sheets.append([[0, h, 0]])
            spot = (len(sheets) - 1, sheets[-1][0])
        i, s = spot
        place[n] = dict(sheet=i, x=s[2], y=s[0], w=w - 2 * MARGIN, h=h - 2 * MARGIN, wraps=wraps)
        s[2] += w

    out = a.work / "sheets"
    out.mkdir(parents=True, exist_ok=True)
    canvas = [np.full((SHEET, SHEET, 3), 96, np.uint8) for _ in sheets]
    for n, t, _ in tiles:
        p = place[n]
        canvas[p["sheet"]][p["y"]:p["y"] + t.shape[0], p["x"]:p["x"] + t.shape[1]] = t
    for i, c in enumerate(canvas):
        Image.fromarray(c).save(out / f"sheet_{i:02d}.png")
    (a.work / "sheets.json").write_text(json.dumps(dict(margin=MARGIN, factor=FACTOR, tiles=place), indent=1))
    filled = sum(t.shape[0] * t.shape[1] for _, t, _ in tiles) / (len(sheets) * SHEET * SHEET)
    print(f"{len(tiles)} textures ({len(pads)} terrain tiles) on {len(sheets)} sheets, {filled:.0%} filled")


def ramp(n):
    t = (np.arange(n) + 1) / n
    return t * t * (3 - 2 * t)


def seamless(q, m, b):
    """q: the enlarged texture with its top and left margin (m pixels).  Blend the last b
    columns and rows into the margin's rendering of them, which runs on into the first."""
    q = q.astype(np.float32)
    h, w = q.shape[:2]
    t = ramp(b)[None, :, None]
    q[:, w - b:] = q[:, w - b:] * (1 - t) + q[:, m - b:m] * t
    t = ramp(b)[:, None, None]
    q[h - b:] = q[h - b:] * (1 - t) + q[m - b:m] * t
    return np.clip(q[m:, m:] + 0.5, 0, 255).astype(np.uint8)


def alpha(name, factor, wraps):
    """The enlarged see-through mask, made the way build_godot.py makes it: beyond its
    edge a repeating texture meets itself, a terrain tile its neighbours."""
    im = np.array(Image.open(BITMAPS / f"{name}.png").convert("RGBA"))
    if not (im[..., 3] < 255).any():
        return None
    P = 4
    h, w = im.shape[:2]
    padded = np.pad(im[..., 3], P, mode="wrap" if wraps else "edge")
    big = Image.fromarray(np.ascontiguousarray(padded), "L").resize(((w + 2 * P) * factor, (h + 2 * P) * factor), Image.LANCZOS)
    return big.crop((P * factor, P * factor, (P + w) * factor, (P + h) * factor))


def unpack(a):
    meta = json.loads((a.work / "sheets.json").read_text())
    F, m = meta["factor"], meta["margin"] * meta["factor"]
    OUT.mkdir(parents=True, exist_ok=True)
    links = a.project / "textures_hd"
    links.mkdir(exist_ok=True)
    sheets, done, missing = {}, 0, set()
    for n, p in sorted(meta["tiles"].items()):
        i = p["sheet"]
        if i not in sheets:
            f = a.work / "up" / f"sheet_{i:02d}.png"
            sheets[i] = np.array(Image.open(f).convert("RGB")) if f.exists() else None
            if sheets[i] is not None:
                assert sheets[i].shape[:2] == (SHEET * F, SHEET * F), (f, sheets[i].shape)
        if sheets[i] is None:
            missing.add(i)
            continue
        x, y, w, h = p["x"] * F, p["y"] * F, p["w"] * F, p["h"] * F
        q = sheets[i][y:y + m + h, x:x + m + w]
        rgb = seamless(q, m, BLEND * F) if p["wraps"] else q[m:, m:]
        out = Image.fromarray(np.ascontiguousarray(rgb))
        mask = alpha(n, F, p["wraps"])
        if mask is not None:
            out.putalpha(mask)
        out.save(OUT / f"{n}.png")
        link = links / f"{n}.png"
        if not (link.exists() or link.is_symlink()):
            link.symlink_to(os.path.relpath(OUT / f"{n}.png", links))
        done += 1
    print(f"{done} textures written to {OUT.relative_to(ROOT)}" + (f"; sheets not upscaled yet: {sorted(missing)}" if missing else ""))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("step", choices=("pack", "unpack"))
    ap.add_argument("work", type=Path, help="folder for the sheets")
    ap.add_argument("--names", nargs="+", help="only these textures (default: all the built maps show)")
    ap.add_argument("--redo", action="store_true", help="also pack textures that already have a high resolution version")
    ap.add_argument("--project", type=Path, default=PROJECT)
    a = ap.parse_args()
    (pack if a.step == "pack" else unpack)(a)


if __name__ == "__main__":
    main()
