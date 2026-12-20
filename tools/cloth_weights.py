"""Loosen a long cloak or cape from the legs of an auto-rigged humanoid.

The rigging service binds everything below the hips to the nearest leg bone, cloth included, so a cloak that
hangs beside or behind the legs is pulled along with each stride like a trouser leg: the hem follows the feet.
This finds the cloth by its distance from the leg bones in the rest pose (leg flesh lies close around them,
cloth hangs clear of them with a gap between) and gives what the legs held of it partly to the hips and the
rest to both legs evenly, so it hangs from the hips and sways a little with the stride as a skirt does,
instead of being dragged by one foot.  What the feet held moves to the shins: cloth does not tip with the
ankle.  Only the joint and weight buffers are rewritten, in place, in the rigged file and every clip.

Only for cloth that hangs outside the legs, open at the front: a cloak or cape (the Druid's).  A skirt, robe or
pair of wide trousers that closes around the legs must keep its leg weights: loosened, the legs push through it
and its hem tears (tried on the peasant woman's skirt and the hermit's trousers).  Look at the side and back
rows of the walking sheet before and after, and keep the change only where the cloth now hangs whole.

    python tools/cloth_weights.py druid                     # patches druid_rigged.glb and all its clips
    python tools/cloth_weights.py druid --report            # says how much it would change, writes nothing

Run it once, after fix_rig.py (it marks the files it changed and leaves them alone after); a clip made later with add_clip.py takes its weights from the rigged file.
"""
import argparse
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from fix_rig import Glb, components, to_segment  # noqa: E402

CLEAR = (0.062, 0.072)  # of the character's height: from the nearest leg bone, where cloth begins and where it is wholly cloth
BELOW = 0.05            # of the height: how far under the hip joints the change has fully come in (none above them)
HIPS = 0.5              # share of the legs' weight that goes to the hips
CLIPS = ("rigged", "walking", "running", "attack", "flinch", "fidget", "death")


def plan(glb, clear=CLEAR, hips=HIPS):
    """New (joints, weights) and the per-vertex share that was treated as cloth."""
    names, rest, _ = glb.joints()
    short = [n.split(":")[-1] for n in names]
    at = {n: i for i, n in enumerate(short)}
    pos = glb.attr("POSITION").astype(float)
    joints = glb.attr("JOINTS_0").astype(int)
    weights = glb.attr("WEIGHTS_0").astype(float)
    height = pos[:, 1].max() - pos[:, 1].min()

    near = np.full(len(pos), np.inf)
    for side in ("Left", "Right"):
        chain = [rest[at[side + b]] for b in ("UpLeg", "Leg", "Foot", "ToeBase", "Toe_End") if side + b in at]
        for a, b in zip(chain, chain[1:]):
            near = np.minimum(near, to_segment(pos, a, b))
    top = min(rest[at["LeftUpLeg"]][1], rest[at["RightUpLeg"]][1])
    cloth = np.clip((near / height - clear[0]) / (clear[1] - clear[0]), 0, 1)
    cloth *= np.clip((top - pos[:, 1]) / (BELOW * height), 0, 1)
    feet = [at[s + b] for s in ("Left", "Right") for b in ("Foot", "ToeBase", "Toe_End") if s + b in at]
    sole = (weights * np.isin(joints, feet)).sum(1)
    cloth *= np.clip((0.6 - sole) / 0.3, 0, 1)        # a sole or toe the feet hold is boot, not hem
    # the mesh comes in pieces, one per island of the texture: a piece that is mostly leg (a boot's flared
    # top, a knee guard) stays wholly leg, so its rim is not torn off towards the hips
    tri = glb.get(glb.prim["indices"]).reshape(-1, 3)
    piece = components(len(pos), np.concatenate([tri[:, [0, 1]], tri[:, [1, 2]], tri[:, [2, 0]]]), np.ones(len(pos), bool))
    share = np.bincount(piece, cloth > 0.5, len(pos)) / np.maximum(np.bincount(piece, None, len(pos)), 1)
    cloth[share[piece] < 0.5] = 0

    count = len(short)
    full = np.zeros((len(pos), count))
    np.add.at(full, (np.arange(len(pos))[:, None].repeat(4, 1), joints), weights)
    new = full.copy()
    hip = at["Hips"]
    total = 0.0
    for level, into in (("UpLeg", "UpLeg"), ("Leg", "Leg"), ("Foot", "Leg"), ("ToeBase", "Leg")):
        left, right = at.get("Left" + level), at.get("Right" + level)
        if left is None or right is None:
            continue
        held = new[:, left] + new[:, right]
        total = total + held
        new[:, left] = 0
        new[:, right] = 0
        new[:, hip] += held * hips
        new[:, at["Left" + into]] += held * (1 - hips) / 2
        new[:, at["Right" + into]] += held * (1 - hips) / 2
    blend = full * (1 - cloth[:, None]) + new * cloth[:, None]

    order = np.argsort(-blend, axis=1)[:, :4]
    top4 = np.take_along_axis(blend, order, 1)
    top4 /= top4.sum(1, keepdims=True)
    return order, top4, cloth * (total > 0)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="+")
    ap.add_argument("--models", type=Path, default=Path("assets/models"))
    ap.add_argument("--clear", type=float, nargs=2, default=CLEAR, help="cloth begins / is whole at these shares of the height from the leg bones")
    ap.add_argument("--hips", type=float, default=HIPS, help="share of the legs' weight on the cloth that goes to the hips")
    ap.add_argument("--report", action="store_true")
    a = ap.parse_args()
    for name in a.names:
        rigged = Glb(a.models / f"{name}_rigged.glb")
        if rigged.doc.get("asset", {}).get("extras", {}).get("cloth_weights"):
            print(f"{name}: done before; start again from the files as the rig and add_clip.py wrote them")
            continue
        joints, weights, cloth = plan(rigged, tuple(a.clear), a.hips)
        print(f"{name}: {int((cloth > 0.5).sum())} of {len(cloth)} vertices are cloth hanging clear of the legs")
        if a.report:
            continue
        kind = rigged.doc["accessors"][rigged.prim["attributes"]["JOINTS_0"]]["componentType"]
        for clip in CLIPS:
            path = a.models / f"{name}_{clip}.glb"
            if not path.exists():
                continue
            glb = Glb(path)
            extras = glb.doc.setdefault("asset", {}).setdefault("extras", {})
            if extras.get("cloth_weights"):
                print("  ", path.name, "already done, skipped")
                continue
            extras["cloth_weights"] = [round(v, 4) for v in (*a.clear, a.hips)]
            assert np.array_equal(glb.attr("POSITION"), rigged.attr("POSITION")), f"{path.name}: mesh differs from the rigged file"
            glb.put(glb.prim["attributes"]["JOINTS_0"], joints.astype({5121: "u1", 5123: "u2"}[kind]))
            glb.put(glb.prim["attributes"]["WEIGHTS_0"], weights)
            glb.save(path)
            print("  ", path.name)


if __name__ == "__main__":
    main()
