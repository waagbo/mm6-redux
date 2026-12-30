"""Normals for a clip that stretches its skin, so that the viewer shades it as the shape it has.

Godot turns a skin's normals with the same matrices that move the skin. That is right as long as bones only turn and
move. Where they stretch it, a normal has to lean the other way than the skin does, and it leans with it instead: skin
drawn out to three times its length shows its lumps nine times too steep. The Ooze's arm was shaded 55 degrees off on
average, and looked like crumpled foil.

A clip cannot key normals, but each clip is a file with a mesh of its own. fit() gives that mesh the normals at rest
that come out nearest to the skin's own over the whole clip. The body as it stands is shaded a little smoother for it.
"""
import numpy as np

import limbs
from fix_rig import Glb
from steady_weapon import Clip

EVERY = 4               # keys from one that counts to the next
OLD = 0.1               # how much the normals as they were count, against the clip's keys together
ROUNDS = 8              # of the fit: each weighs the keys by how much they stretch the normal that the last one found


def degrees(moves, way, face):
    """How far off the skin is shaded at each key and vertex."""
    seen = np.einsum("kvij,vj->kvi", moves, way)
    seen /= np.maximum(np.linalg.norm(seen, axis=-1, keepdims=True), 1e-12)
    return np.degrees(np.arccos(np.clip((seen * face).sum(-1), -1, 1)))


def fit(path):
    """Write the normals into a clip's file. Returns how far off its worst key is shaded on average, before and after,
    in degrees, over the skin that is off at all."""
    glb = Glb(path)
    clip, skin = Clip(glb, glb.doc["animations"][0]), glb.doc["skins"][0]
    inverse = glb.get(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
    at, normal = glb.attr("POSITION").astype(float), glb.attr("NORMAL").astype(float)
    _, first, weld = np.unique(at.round(5), axis=0, return_index=True, return_inverse=True)
    weld = weld.ravel()
    own = weld[glb.get(glb.prim["indices"]).reshape(-1, 3)]
    at, old, joints, weights = at[first], normal[first], glb.attr("JOINTS_0")[first], glb.attr("WEIGHTS_0")[first]
    bones = clip.world()[::EVERY, skin["joints"]] @ inverse
    moves = np.stack([np.einsum("vb,vbij->vij", weights, key[joints]) for key in bones])
    placed = np.einsum("kvij,vj->kvi", moves[..., :3, :3], at) + moves[..., :3, 3]
    face, moves = np.stack([limbs.facing(p, own) for p in placed]), moves[..., :3, :3]
    way, keep = old, OLD * len(moves)
    for _ in range(ROUNDS):         # least squares: moves @ way / long is to be face at every key, and way what it was
        long = np.maximum(np.linalg.norm(np.einsum("kvij,vj->kvi", moves, way), axis=-1), 1e-3)
        left = np.einsum("kvji,kvjl,kv->vil", moves, moves, long ** -2) + keep * np.eye(3)
        right = np.einsum("kvji,kvj,kv->vi", moves, face, 1 / long) + keep * old
        way = np.linalg.solve(left, right[..., None])[..., 0]
        way /= np.maximum(np.linalg.norm(way, axis=1, keepdims=True), 1e-12)
    before, after = degrees(moves, old, face), degrees(moves, way, face)
    off = before.max(0) > 10
    glb.put(glb.prim["attributes"]["NORMAL"], way[weld])
    glb.save(path)
    return before[:, off].mean(1).max(), after[:, off].mean(1).max()
