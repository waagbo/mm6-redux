"""Put right what the generator painted in the colour of what it touches: a calf in the red of the cape behind it.

    python tools/hand_rig/mend.py cleric [--model X.glb] [--out Y.glb]

Where two things touch in the reference views, the generator fuses them and paints one with the other's colour. Nobody
sees that on the model as it stands, but the rig cuts the two apart and every step shows it. The creature's file says
in mend(skin) which vertices are painted wrong, in which colours, and what the right one is. This paints the patches
in those colours over with the right one, the weave kept, and writes the texture back into
assets/models/<name>.glb. Run it once, before monster_skins.py and build.py, so that the skins and the clips have it.
"""
import argparse
import importlib
import io
import sys
from pathlib import Path
from types import SimpleNamespace

import numpy as np
from PIL import Image, ImageFilter

sys.path[:0] = [str(Path(__file__).resolve().parent), str(Path(__file__).resolve().parent.parent)]
from fix_rig import Glb
from monster_skins import glb_texture, shade, triangles

GUTTER = 8      # texels round each piece of the texture that are painted with it, for the smaller mipmaps
RIM = 12        # texels round a wrong patch that are painted with it: its colour runs into the right one there


def welded(glb, corners, texture):
    """The model as build.py's Skin has it, places on y 0, edges and colours of the vertices welded over the seams; only
    the colours are coarser, one texel for each triangle."""
    p, uv = glb.attr("POSITION").astype(float), glb.attr("TEXCOORD_0")
    p[:, 1] -= p[:, 1].min()
    _, first, weld = np.unique(np.round(p * 1e5).astype(np.int64), axis=0, return_index=True, return_inverse=True)
    own = weld.reshape(-1)[corners]
    middle = np.clip((uv[corners].mean(1) * len(texture)).astype(int), 0, len(texture) - 1)
    colour, seen = np.zeros((len(first), 3)), np.zeros(len(first))
    for k in range(3):
        np.add.at(colour, own[:, k], texture[middle[:, 1], middle[:, 0]])
        np.add.at(seen, own[:, k], 1)
    edges = np.unique(np.sort(np.concatenate([own[:, [0, 1]], own[:, [1, 2]], own[:, [2, 0]]]), 1), axis=0)
    edges, colour = edges[edges[:, 0] != edges[:, 1]], colour / np.maximum(seen, 1)[:, None]
    return SimpleNamespace(at=p[first], edges=edges, colour=colour), own


def with_gutter(drawn):
    """The triangle of each texel, those just outside every piece of the texture given to the triangle beside them."""
    for _ in range(GUTTER):
        for axis, step in ((0, 1), (0, -1), (1, 1), (1, -1)):
            drawn = np.where(drawn == 0, np.roll(drawn, step, axis), drawn)
    return drawn


def blurred(plane, radius):
    picture = Image.fromarray(np.clip(plane, 0, 255).astype(np.uint8))
    return np.asarray(picture.filter(ImageFilter.GaussianBlur(radius)), float)


def painted(px, there, wrong, right):
    """(px with what is of a wrong colour in `there` in the right one, how much of each texel is new, 0 to 1)."""
    near = np.stack([((shade(px) - shade(np.array(c, float))) ** 2).sum(-1) for c in (*wrong, right)]).argmin(0)
    good = there & (near == len(wrong))
    if good.sum() > 2000:                                       # the right colour as it is beside the patch
        right = np.median(px[good], 0)
    patch = Image.fromarray(((there & ~good) * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(2 * RIM + 1))
    new = blurred(np.asarray(patch), RIM / 3) / 255 * there
    light = px.mean(-1)
    weave = np.clip(light * blurred(there * 255, 4) / np.maximum(blurred(light * there, 4) * 255, 1), 0.88, 1.12)
    return px + new[..., None] * (weave[..., None] * right - px), new


def put_texture(glb, raw):
    """Replace the model's image by another JPEG, and move what lies behind it in the file."""
    views, blob = glb.doc["bufferViews"], bytearray()
    for k, view in enumerate(views):
        start = view.get("byteOffset", 0)
        data = raw if k == glb.doc["images"][0]["bufferView"] else bytes(glb.bin[start:start + view["byteLength"]])
        view["byteOffset"], view["byteLength"] = len(blob), len(data)
        blob += data + b"\0" * (-len(data) % 4)
    glb.doc["images"][0]["mimeType"] = "image/jpeg"
    glb.doc["buffers"][0]["byteLength"], glb.bin = len(blob), blob


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("name")
    ap.add_argument("--model", type=Path)
    ap.add_argument("--out", type=Path)
    a = ap.parse_args()
    model = a.model or Path(f"assets/models/{a.name}.glb")
    glb = Glb(model)
    texture = Image.open(io.BytesIO(glb_texture(model))).convert("RGB")
    corners, drawn = triangles(glb, texture.width)
    drawn = with_gutter(drawn)
    out = np.asarray(texture, float)
    skin, own = welded(glb, corners, out)
    for which, wrong, right in importlib.import_module(a.name).mend(skin):
        there = np.concatenate([[False], which[own].sum(1) >= 2])[drawn]
        out, new = painted(out, there, wrong, right)
        print(f"{a.name}: {int(which.sum())} vertices, {int((new > 0.5).sum())} of {int(there.sum())} texels repainted")
    raw = io.BytesIO()
    Image.fromarray(np.clip(out + 0.5, 0, 255).astype(np.uint8)).save(raw, "JPEG", quality=95, subsampling=0)
    put_texture(glb, raw.getvalue())
    glb.save(a.out or model)


if __name__ == "__main__":
    main()
