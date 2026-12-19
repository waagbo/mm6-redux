#!/usr/bin/env python3
"""Surface relief for the 3D models: one normal map per model, read from its own texture.

    .venv/bin/python tools/model_bump.py goblin barrel keg     # these models
    .venv/bin/python tools/model_bump.py --all                 # every model monsters.json and
                                                               # decorations.json list
    Godot --headless --path godot/mm6_redux --import

The same reading as tools/bump_maps.py gives the walls: what is dark in the picture (the
gaps between staves, the folds of a cloak, the rivets' shadows) lies lower, what is light
stands out.  A model's texture is an atlas of islands, one per piece of the surface, laid
out in UV space with unused ground between them; height is read inside the islands only,
and the ground around them is filled with what lies at their edge first, so its colour
draws no ridge along the rim of a piece.

Written to godot/mm6_redux/textures_bump/models/<model>.png (made again by this tool, never
committed): red and green the lie of the surface in the texture's own directions, blue the
shade in joints and gaps, as for the walls.  The viewer lays it over the model and its tier
skins while relief is switched on (key B); the textures themselves are not changed, and one
map serves all three tier skins, which are recolourings of the same atlas.
"""
import argparse
import io
import json
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from bump_maps import DARKEST, HOLLOW, blur, normal_map, relief  # noqa: E402
from bump_maps import DEPTH as WALL_DEPTH  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
MODELS = ROOT / "assets/models"
OUT = ROOT / "godot/mm6_redux/textures_bump/models"

SIZE = 2048           # the map's size: model atlases are 2048 to 4096 pixels across
DEPTH = 5.0           # how far the relief stands out, in pixels of the map
FLAT = (False, False)  # an atlas never repeats into itself


def read_glb(path):
    data = Path(path).read_bytes()
    n = struct.unpack_from("<I", data, 12)[0]
    doc, blob = json.loads(data[20:20 + n]), data[20 + n + 8:]

    def view(i):
        v = doc["bufferViews"][i]
        return blob[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]

    def accessor(i):
        a = doc["accessors"][i]
        kind = {5126: np.float32, 5125: np.uint32, 5123: np.uint16, 5121: np.uint8}[a["componentType"]]
        width = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
        v = doc["bufferViews"][a["bufferView"]]
        assert v.get("byteStride") in (None, np.dtype(kind).itemsize * width), "interleaved buffers are not handled"
        start = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        return np.frombuffer(blob, kind, a["count"] * width, start).reshape(a["count"], width)

    return doc, view, accessor


def atlas(path):
    """The model's base colour picture and its UV triangles (in 0..1, v down) that use it."""
    doc, view, accessor = read_glb(path)
    pictures, triangles = {}, {}
    for mesh in doc["meshes"]:
        for prim in mesh["primitives"]:
            mat = doc["materials"][prim["material"]] if "material" in prim else {}
            tex = mat.get("pbrMetallicRoughness", {}).get("baseColorTexture")
            if tex is None or "TEXCOORD_0" not in prim["attributes"]:
                continue
            source = doc["textures"][tex["index"]]["source"]
            uv = accessor(prim["attributes"]["TEXCOORD_0"]).astype(np.float64)
            idx = accessor(prim["indices"]).reshape(-1) if "indices" in prim else np.arange(len(uv))
            triangles.setdefault(source, []).append(uv[idx.reshape(-1, 3)])
            if source not in pictures:
                pictures[source] = Image.open(io.BytesIO(view(doc["images"][source]["bufferView"])))
    assert len(pictures) == 1, f"{path.name}: expected one base colour picture, found {len(pictures)}"
    source = next(iter(pictures))
    return pictures[source].convert("RGB"), np.concatenate(triangles[source])


def coverage(tris, size):
    """Which pixels of the atlas some triangle covers, a pixel wider all round."""
    im = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(im)
    px = tris * size
    for t in px:
        d.polygon([tuple(p) for p in t], fill=255, outline=255)
    m = np.asarray(im, np.float32) / 255
    return np.clip(blur(m, 0.7, FLAT) * 3, 0, 1)


def fill(lum, mask):
    """Grey outside the islands taken from what lies at their edge, wider and wider."""
    out = lum * mask
    have = mask.copy()
    for sigma in (2, 4, 8, 16, 32, 64):
        near = blur(lum * mask, sigma, FLAT) / np.maximum(blur(mask, sigma, FLAT), 1e-4)
        take = (have < 0.5) & (blur(mask, sigma, FLAT) > 1e-3)
        out[take] = near[take]
        have[take] = 1.0
    out[have < 0.5] = float((lum * mask).sum() / max(mask.sum(), 1))
    return out


def make(stem, size=SIZE, depth=DEPTH):
    path = MODELS / f"{stem}.glb"
    picture, tris = atlas(path)
    picture = picture.resize((size, size), Image.Resampling.LANCZOS)
    rgb = np.asarray(picture, np.float32) / 255
    mask = coverage(tris, size)
    lum = fill(rgb @ np.array([0.3, 0.55, 0.15], np.float32), mask)
    h, _ = relief(np.repeat(lum[..., None], 3, -1), None)
    n = normal_map(h * (depth / WALL_DEPTH), FLAT)     # normal_map gives the walls' depth
    # Along the rim of a piece the two sides of a seam lie apart in the atlas, so their slopes
    # do not meet: the surface is laid flat there rather than the height, which would draw a
    # crease of its own along every seam.
    rim = np.clip(blur(mask, 2.5, FLAT) * 2.0 - 1.0, 0, 1) ** 2
    n[..., :2] *= rim[..., None]
    n[..., 2] = np.sqrt(np.clip(1.0 - (n[..., :2] ** 2).sum(-1), 0, 1))
    n[..., 2] = np.clip(1.0 - HOLLOW * np.maximum(blur(h, 6, FLAT) - h, 0), DARKEST, 1.0) * 2.0 - 1.0
    OUT.mkdir(parents=True, exist_ok=True)
    Image.fromarray(np.clip(n * 127.5 + 127.5 + 0.5, 0, 255).astype(np.uint8), "RGB").save(OUT / f"{stem}.png", optimize=True)
    return float(mask.mean())


def listed():
    stems = []
    for name in ("monsters.json", "decorations.json"):
        p = MODELS / name
        if p.exists():
            stems += [Path(e["model"]).stem for e in json.loads(p.read_text()).values() if "model" in e]
    return stems


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("models", nargs="*", help="model names (assets/models/<name>.glb)")
    ap.add_argument("--all", action="store_true", help="every model monsters.json and decorations.json list")
    ap.add_argument("--size", type=int, default=SIZE, help="size of the map in pixels")
    ap.add_argument("--depth", type=float, default=DEPTH, help="how far the relief stands out")
    a = ap.parse_args()
    stems = listed() if a.all else a.models
    if not stems:
        ap.error("name the models, or --all")
    for stem in stems:
        used = make(stem, a.size, a.depth)
        print(f"{stem}: {OUT.relative_to(ROOT)}/{stem}.png ({used:.0%} of the atlas is surface)")


if __name__ == "__main__":
    main()
