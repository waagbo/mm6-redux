"""Put right what the generator painted in the colour of what it touches: a calf in the red of the cape behind it.

    python tools/hand_rig/mend.py cleric [--model X.glb] [--out Y.glb]

Where two things touch in the reference views, the generator fuses them and paints one with the other's colour. Nobody
sees that on the model as it stands, but the rig cuts the two apart and every step shows it. The creature's file says
in mend(skin) where it is painted wrong, in which colours, and what the right one is. This paints the patches in those
colours over with the right one, the weave kept, and writes the texture back into assets/models/<name>.glb, or into the
file's MODEL. Run it once, before monster_skins.py and build.py, so that the skins and the clips have it. With STANDS in
the file, build.py comes before monster_skins.py: it writes the <name>.glb that the skins are made from.

mend(skin) returns [(where, [wrong colours], right colour)], and after these, if it is not the usual, how much lighter or
darker than the right colour a texel may stay (painted()'s weave). where is either True for each vertex painted wrong,
and the patch then ends along the edges of the triangles (cleric.py), or some measures of each vertex, (n, k) numbers:
the patch is where all k are above 0, also between the vertices, so its edge can cross a triangle (thief.py).

ONE_SIDED = True in the file has only the outside of the skin drawn, in the model and in every clip built from it. That is
for cloth of two layers close together: a lining that comes through its outside as the cloth moves then turns its back to
whoever looks, and is not seen. The skin must be closed, or there are holes in it.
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
from limbs import facing
from monster_skins import glb_texture, shade, triangles

GUTTER = 8      # texels round each piece of the texture that are painted with it, for the smaller mipmaps
RIM = 12        # texels round a wrong patch that are painted with it: its colour runs into the right one there


def welded(glb, corners, texture):
    """The model as build.py's Skin has it, places on y 0, edges and colours of the vertices welded over the seams; only
    the colours are coarser, one texel for each triangle. And out, the way the skin faces at each."""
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
    return SimpleNamespace(at=p[first], edges=edges, colour=colour, out=facing(p[first], own)), own


def with_gutter(drawn):
    """The triangle of each texel, those just outside every piece of the texture given to the triangle beside them."""
    for _ in range(GUTTER):
        for axis, step in ((0, 1), (0, -1), (1, 1), (1, -1)):
            drawn = np.where(drawn == 0, np.roll(drawn, step, axis), drawn)
    return drawn


def between(values, uv, corners, drawn):
    """What each texel has of values (corners of the welded triangles, k) given at the vertices, laid between them."""
    y, x = np.nonzero(drawn)
    of = drawn[y, x] - 1
    a, b, c = (uv[corners[of, k]] for k in range(3))
    p = np.stack([x + 0.5, y + 0.5], 1) / len(drawn)
    cross = lambda u, v: u[:, 0] * v[:, 1] - u[:, 1] * v[:, 0]
    whole = cross(b - a, c - a)
    share = np.stack([cross(b - p, c - p), cross(c - p, a - p), cross(a - p, b - p)], 1)
    share = np.clip(share / np.where(whole == 0, 1, whole)[:, None], 0, 1)
    out = np.zeros((*drawn.shape, values.shape[-1]))
    out[y, x] = (values[of] * share[:, :, None]).sum(1) / np.maximum(share.sum(1), 1e-9)[:, None]
    return out


def blurred(plane, radius):
    picture = Image.fromarray(np.clip(plane, 0, 255).astype(np.uint8))
    return np.asarray(picture.filter(ImageFilter.GaussianBlur(radius)), float)


def painted(px, there, wrong, right, weave=0.12):
    """(px with what is of a wrong colour in `there` in the right one, how much of each texel is new, 0 to 1). weave: how
    much lighter or darker than that a texel may stay."""
    near = np.stack([((shade(px) - shade(np.array(c, float))) ** 2).sum(-1) for c in (*wrong, right)]).argmin(0)
    good = there & (near == len(wrong))
    if good.sum() > 2000:                                       # the right colour as it is beside the patch
        right = np.median(px[good], 0)
    patch = Image.fromarray(((there & ~good) * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(2 * RIM + 1))
    new = blurred(np.asarray(patch), RIM / 3) / 255 * there
    light = px.mean(-1)
    weave = np.clip(light * blurred(there * 255, 4) / np.maximum(blurred(light * there, 4) * 255, 1), 1 - weave, 1 + weave)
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
    creature = importlib.import_module(a.name)
    model = a.model or Path(getattr(creature, "MODEL", f"assets/models/{a.name}.glb"))
    glb = Glb(model)
    texture = Image.open(io.BytesIO(glb_texture(model))).convert("RGB")
    corners, drawn = triangles(glb, texture.width)
    drawn = with_gutter(drawn)
    out = np.asarray(texture, float)
    skin, own = welded(glb, corners, out)
    for which, wrong, right, *weave in creature.mend(skin):
        if which.dtype == bool:
            there = np.concatenate([[False], which[own].sum(1) >= 2])[drawn]
        else:                                               # where all of these are above 0, between the vertices too
            there = (between(which[own], glb.attr("TEXCOORD_0"), corners, drawn) > 0).all(-1)
        out, new = painted(out, there, wrong, right, *weave)
        print(f"{a.name}: {int((new > 0.5).sum())} of {int(there.sum())} texels repainted")
    raw = io.BytesIO()
    Image.fromarray(np.clip(out + 0.5, 0, 255).astype(np.uint8)).save(raw, "JPEG", quality=95, subsampling=0)
    put_texture(glb, raw.getvalue())
    if getattr(creature, "ONE_SIDED", False):
        _, times = np.unique(np.sort(own[:, [[0, 1], [1, 2], [2, 0]]].reshape(-1, 2), 1), axis=0, return_counts=True)
        assert (times == 2).all(), f"the skin is open along {(times != 2).sum()} edges"
        for material in glb.doc["materials"]:
            material["doubleSided"] = False
    glb.save(a.out or model)


if __name__ == "__main__":
    main()
