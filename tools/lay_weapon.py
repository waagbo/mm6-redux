"""Lay a held weapon down at the end of a death clip.

The weapon is part of the mesh and follows the hand rigidly, so when the character ends up on the ground a
staff can be left standing straight up out of the fist. Over the last part of the clip this turns the wrist
by the smallest turn that brings the weapon's long axis level with the ground, eased in, so the body lies
with its weapon beside it, as in the sprite's last frame. Only the hand's rotation keys are rewritten, in
place; the clip is marked so a second run skips it.

    python tools/lay_weapon.py mage hermit goblin archer lizardman        # patches <name>_death.glb
"""
import argparse
from pathlib import Path

import numpy as np

from add_clip import quaternion
from fix_rig import Glb, plan
from steady_weapon import Clip, slerp, times, turn

FROM, TO = 0.4, 0.8       # shares of the clip between which the turn is eased in


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="+")
    ap.add_argument("--clip", default="death")
    ap.add_argument("--models", type=Path, default=Path("assets/models"))
    a = ap.parse_args()
    for name in a.names:
        path = a.models / f"{name}_{a.clip}.glb"
        glb = Glb(path)
        animation = glb.doc["animations"][0]
        if animation.get("extras", {}).get("laid"):
            print(path.name, "| weapon already laid down, skipped")
            continue
        skin = glb.doc["skins"][0]
        inverse = glb.get(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
        done = {}
        for side, (hand, _, weapon) in plan(glb)[3].items():
            clip = Clip(glb, animation)
            node = skin["joints"][hand]
            at = glb.attr("POSITION")[weapon].astype(float) @ inverse[hand][:3, :3].T + inverse[hand][:3, 3]
            long = np.linalg.svd(at - at.mean(0), full_matrices=False)[2][0]       # the weapon's long axis, in the hand
            world = clip.world()

            def turning(m):
                m = m[:, :3, :3] / np.linalg.norm(m[:, :3, :3], axis=1, keepdims=True)
                return m, np.array([quaternion(k) for k in m])

            frame, _ = turning(world[:, node])
            _, above = turning(world[:, clip.above[node]])
            axis = frame @ long
            axis /= np.linalg.norm(axis, axis=1, keepdims=True)
            level = axis * [1, 0, 1]
            upright = np.linalg.norm(level, axis=1) < 0.05                           # no level direction to turn towards
            level[upright] = level[~upright][-1] if (~upright).any() else [1, 0, 0]
            level /= np.linalg.norm(level, axis=1, keepdims=True)
            about = np.cross(axis, level)
            about /= np.maximum(np.linalg.norm(about, axis=1, keepdims=True), 1e-9)
            angle = np.arccos(np.clip((axis * level).sum(1), -1, 1))
            lift = turn(about, angle[:, None])                                       # in the world
            inverse_above = above * [-1, -1, -1, 1]
            laid = times(inverse_above, times(lift, times(above, clip.q[:, node])))
            share = np.clip((clip.times / clip.times[-1] - FROM) / (TO - FROM), 0, 1)
            share = (share * share * (3 - 2 * share))[:, None]
            glb.put(clip.output[node], slerp(clip.q[:, node], laid, share))
            done[side] = f"{np.degrees(angle[-1]):.0f} degrees"
            print(path.name, f"| {side.lower()} weapon stood {np.degrees(angle[-1]):.0f} degrees off the ground at the end, laid level")
        if done:
            animation.setdefault("extras", {})["laid"] = done
            glb.save(path)


if __name__ == "__main__":
    main()
