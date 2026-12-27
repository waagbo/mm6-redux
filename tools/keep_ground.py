"""Keep a rigged creature's body out of the ground in a clip: where the posed body would go below the ground it
stands on in its rest pose, the hips are lifted by as much, key by key. With --settle it also brings a body
down that floats above that ground.

A borrowed motion is made for a skeleton of other proportions, so a recoil, a crouch or a fall can push a toe,
a knee or a lying body below the ground the creature stood on. clip_hits.py reports that as SINKS. What a hand
holds is left out, both as the ground's measure and as what sinks: a staff tip in the ground is the arm's
fault (steady_weapon.py, add_clip.py --hold), not a reason to float the body.

    python tools/keep_ground.py goblin --clips flinch            # lift where needed, write the clip back
    python tools/keep_ground.py rat --clips walking running attack flinch fidget death --measure
    python tools/keep_ground.py mage --clips walking fidget --settle keys   # also lower where it floats
    python tools/keep_ground.py mage --clips running --settle once          # one amount: the flight stays

Floating is the other half: the viewer stands every clip on the ground of the rest pose, so a walk whose
lowest point never comes down to it hovers a few centimetres the whole time, which clip_hits.py does not
report (the HD peasants' walks floated 3-5 cm, a death still lay 7 cm up). --measure prints how far each clip
floats. --settle keys lowers the hips wherever the body floats, so its lowest point lies on the ground at
every key: right for a walk, a stance, an attack or a death. --settle once lowers the whole clip by the one
amount that makes its lowest moment touch: right for a run, whose flight phase must stay in the air. What a
hand holds is left out here too, so after settling look for a staff tip pushed into the ground.
A flyer's ground is as far under its feet as it hovers ("hover" in monsters.json): its clips hang above it as they
should, and only its death comes down to it.
"""
import argparse
import json
from pathlib import Path

import numpy as np

from fix_rig import Glb, plan
from steady_weapon import Clip

ALLOWED = 0.01          # share of the height a body may go below its ground before it is lifted


def lowest(clip, world, glb, keep):
    """Lowest height of the kept vertices of the skinned mesh at every key of the clip's world matrices."""
    skin = glb.doc["skins"][0]
    node = skin["joints"]
    inverse = glb.get(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
    rows = (world[:, node] @ inverse)[:, :, 1, :]                      # (keys, joints, 4): the height row
    pos = np.concatenate([glb.attr("POSITION").astype(float), np.ones((len(keep), 1))], 1)[keep]
    joints, weights = glb.attr("JOINTS_0").astype(int)[keep], glb.attr("WEIGHTS_0").astype(float)[keep]
    weights /= weights.sum(1, keepdims=True)
    out = np.empty(len(world))
    for k in range(len(world)):
        out[k] = (np.einsum("pwi,pi->pw", rows[k][joints], pos) * weights).sum(1).min()
    return out


def no_matrices(glb):
    """Give every node set by a matrix as translation, rotation and scale instead (the same transform)."""
    for n in glb.doc["nodes"]:
        if "matrix" not in n:
            continue
        m = np.array(n.pop("matrix"), float).reshape(4, 4).T
        scale = np.linalg.norm(m[:3, :3], axis=0)
        r = m[:3, :3] / scale
        w = np.sqrt(max(0.0, 1 + r[0, 0] + r[1, 1] + r[2, 2])) / 2
        x = np.copysign(np.sqrt(max(0.0, 1 + r[0, 0] - r[1, 1] - r[2, 2])) / 2, r[2, 1] - r[1, 2])
        y = np.copysign(np.sqrt(max(0.0, 1 - r[0, 0] + r[1, 1] - r[2, 2])) / 2, r[0, 2] - r[2, 0])
        z = np.copysign(np.sqrt(max(0.0, 1 - r[0, 0] - r[1, 1] + r[2, 2])) / 2, r[1, 0] - r[0, 1])
        n["translation"], n["rotation"], n["scale"] = m[:3, 3].tolist(), [x, y, z, w], scale.tolist()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="+")
    ap.add_argument("--models", type=Path, default=Path("assets/models"))
    ap.add_argument("--clips", nargs="+", default=["walking", "running", "attack", "flinch", "fidget", "death"])
    ap.add_argument("--measure", action="store_true", help="only report how deep the body goes; change nothing")
    ap.add_argument("--settle", choices=["keys", "once"],
                    help="also lower a floating body: at every key, or by one amount for the whole clip")
    a = ap.parse_args()
    listing = next((p for p in (a.models / "monsters.json", Path("assets/models/monsters.json")) if p.exists()), None)
    listed = json.loads(listing.read_text()) if listing else {}
    for name in a.names:
        for kind in a.clips:
            path = a.models / f"{name}_{kind}.glb"
            if not path.exists():
                continue
            glb = Glb(path)
            no_matrices(glb)
            animation = glb.doc["animations"][0]
            keep = np.ones(len(glb.attr("POSITION")), bool)
            names = glb.joints()[0]
            if any(n.endswith("Hand") for n in names):           # a four-legged body holds nothing
                for _, _, weapon in plan(glb)[3].values():
                    keep &= ~weapon
            # bones that are scaled in the clip (an archer's arrow, shown and hidden) are not body
            scaled = {c["target"]["node"] for c in animation["channels"] if c["target"]["path"] == "scale"
                      and np.abs(glb.get(animation["samplers"][c["sampler"]]["output"]) - 1).max() > 1e-3}
            joints, weights = glb.attr("JOINTS_0"), glb.attr("WEIGHTS_0")
            skin = glb.doc["skins"][0]["joints"]
            shown = np.zeros(len(keep), bool)
            for j, n in enumerate(skin):
                if n in scaled:
                    shown |= ((joints == j) & (weights > 0)).any(1)
            if shown.mean() < 0.5:                                  # else it is the body that swells (hand_rig/blob.py)
                keep &= ~shown
                animation = dict(animation, channels=[c for c in animation["channels"] if c["target"]["path"] != "scale"])
            pos = glb.attr("POSITION")[keep]
            height = float(pos[:, 1].max() - pos[:, 1].min())
            clip = Clip(glb, animation)
            rest = Clip(glb, animation)
            rest.q, rest.t = clip.rest[None], np.array([n.get("translation", [0, 0, 0]) for n in glb.doc["nodes"]],
                                                        float)[None]
            rest.sizes = None
            ground = lowest(rest, rest.world(), glb, keep)[0] - listed.get(name, {}).get("hover", 0) * height
            world = clip.world()
            below = ground - lowest(clip, world, glb, keep)
            sunk = below > ALLOWED * height
            gap = -below                                             # > 0 where the body floats
            line = (f"body goes {max(0.0, below.max()) / height:.1%} of its height below its ground, at "
                    f"{int(sunk.sum())} of {len(below)} keys; its lowest moment is {gap.min() / height:+.1%} "
                    f"from the ground, its highest {gap.max() / height:+.1%}")
            drop = np.zeros_like(gap)
            if a.settle == "keys":
                drop = np.clip(gap, 0, None)
            elif a.settle == "once" and gap.min() > 0:
                drop = np.full_like(gap, gap.min())
            floats = (drop > 0.001 * height).any()
            if a.measure or not (sunk.any() or floats):
                print(path.name, "|", line + ("" if sunk.any() or floats else "; left as it is"))
                continue
            lift = np.clip(below - ALLOWED * height, 0, None) - drop
            nodes = glb.doc["nodes"]
            above = {c: i for i, n in enumerate(nodes) for c in n.get("children", [])}
            hips = next(j for j in skin if above.get(j) not in skin)   # the skeleton's top: Hips, or a beast's root
            parent = world[:, above[hips], :3, :3] if hips in above else np.tile(np.eye(3), (len(world), 1, 1))
            step = np.linalg.solve(parent, np.stack([np.zeros_like(lift), lift, np.zeros_like(lift)], 1)[..., None])[..., 0]
            channel = next((c for c in animation["channels"]
                            if c["target"]["node"] == hips and c["target"]["path"] == "translation"), None)
            assert channel, f"{path.name}: the hips have no translation keys to lift"
            sampler = animation["samplers"][channel["sampler"]]
            at = glb.get(sampler["input"]).ravel()
            moved = glb.get(sampler["output"]).astype(float) + np.stack(
                [np.interp(at, clip.times, step[:, k]) for k in range(3)], 1)
            glb.put(sampler["output"], moved.astype(np.float32))
            glb.save(path)
            check = Clip(glb, animation)
            after = ground - lowest(check, check.world(), glb, keep)
            glb.doc["animations"][0].setdefault("extras", {})["grounded"] = line
            glb.save(path)
            print(path.name, "|", line + f"; hips moved by {lift.min() / height:+.1%}..{lift.max() / height:+.1%}, "
                  f"now {max(0.0, after.max()) / height:.1%} below at most and {(-after).min() / height:+.1%} at "
                  f"its lowest moment")


if __name__ == "__main__":
    main()
