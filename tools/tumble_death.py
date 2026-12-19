"""Death clips for the monsters that have no skeleton: bat, bloodsucker, cobra and spider.

The rigging service takes only two- and four-legged bodies, so these models cannot bend. Their death is
the whole model moved as one piece, after what the sprite's death frames show: the cobra rears and topples
onto its side, the spider is thrown onto its back, the bat and the bloodsucker roll over out of their flight
and end as a flat heap. <name>_death.glb is <name>.glb with one animation, "Death", on the model's node,
as long as the sprite's death animation. The body always ends resting on the level its lowest point stood at.
A flyer's drop from its flying height is not part of the clip: the game lowers the monster, as it did the sprite.

    python tools/tumble_death.py                 # all four
    python tools/tumble_death.py cobra
"""
import argparse
from pathlib import Path

import numpy as np

from add_clip import add, quaternion, sprite_seconds
from fix_rig import Glb

KEYS = 31


def about(axis, degrees):
    """Rotation matrix for a turn about the x, y or z axis."""
    c, s = np.cos(np.radians(degrees)), np.sin(np.radians(degrees))
    i, j = [(1, 2), (2, 0), (0, 1)]["xyz".index(axis)]
    m = np.eye(3)
    m[i, i], m[i, j], m[j, i], m[j, j] = c, -s, s, c
    return m


def ease(u, start=0.0, end=1.0):
    u = np.clip((u - start) / (end - start), 0, 1)
    return u * u * (3 - 2 * u)


# name -> (turn at share u of the clip, scale at u, how much of the way down to its resting level it is at u,
#          hop: share of the model's height it is lifted at mid clip)
# The model faces +z with +y up; a turn about z rolls it over sideways. The flyers are modelled in flight, lying
# level with their wings raised, so they roll over and are then pressed flat: the heap the sprite ends as.
MOVES = {
    "cobra": (lambda u: about("z", -90 * ease(u, 0.3, 1.0)) @ about("x", -14 * np.sin(np.pi * ease(u, 0.0, 0.6))),
              lambda u: np.ones(3), lambda u: 1.0, 0.0),
    "spider": (lambda u: about("z", 180 * ease(u, 0.0, 0.85)),
               lambda u: 1 - 0.15 * ease(u, 0.3, 1.0) * np.array([1, 0, 1]), lambda u: 1.0, 0.22),
    "bat": (lambda u: about("z", 180 * ease(u, 0.25, 1.0) + 28 * np.sin(4 * np.pi * u) * (1 - u)),
            lambda u: 1 - 0.65 * ease(u, 0.5, 1.0) * np.array([0, 1, 0]), lambda u: u * u, 0.0),
    "bloodsucker": (lambda u: about("z", 360 * ease(u, 0.0, 0.9)),
                    lambda u: 1 - 0.65 * ease(u, 0.55, 1.0) * np.array([0, 1, 0]), lambda u: u * u, 0.0),
}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="*", default=list(MOVES))
    ap.add_argument("--models", type=Path, default=Path("assets/models"))
    ap.add_argument("--tables", type=Path, default=Path("extracted/tables"))
    a = ap.parse_args()
    for name in a.names:
        turn, scale, down, hop = MOVES[name]
        glb = Glb(a.models / f"{name}.glb")
        root = glb.doc["scenes"][0]["nodes"]
        assert len(root) == 1 and "mesh" in glb.doc["nodes"][root[0]], "expected one node holding the mesh"
        node = glb.doc["nodes"][root[0]]
        assert np.allclose(node.pop("matrix", np.eye(4).T.ravel()), np.eye(4).ravel()), "the model's node is already moved"
        points = glb.attr("POSITION").astype(float)
        points = points[::max(1, len(points) // 4000)]
        low, high = points.min(0), points.max(0)
        centre, height = (low + high) / 2, high[1] - low[1]
        seconds = sprite_seconds(a.models, a.tables, name, "death")
        shares = np.linspace(0, 1, KEYS)
        moves, turns, scales = [], [], []
        for u in shares:
            r, s = turn(u), scale(u)
            placed = (points - centre) * s @ r.T + centre
            # lowered so that it comes to rest on the level it stood on, and never passes below it
            lift = max(down(u) * (low[1] - placed[:, 1].min()), low[1] - placed[:, 1].min() if down(1.0) == down(0.0) else -np.inf)
            lift += hop * height * np.sin(np.pi * u)
            moves.append(centre - r @ (s * centre) + [0, lift, 0])
            turns.append(quaternion(r))
            scales.append(s)
        turns = np.array(turns)
        for k in range(1, KEYS):                       # the short way round from key to key
            if (turns[k] * turns[k - 1]).sum() < 0:
                turns[k] = -turns[k]
        at = add(glb, (shares * seconds).astype("f4").reshape(-1, 1), "SCALAR")
        samplers, channels = [], []
        for path, values, kind in (("translation", moves, "VEC3"), ("rotation", turns, "VEC4"), ("scale", scales, "VEC3")):
            samplers.append({"input": at, "output": add(glb, np.array(values), kind), "interpolation": "LINEAR"})
            channels.append({"sampler": len(samplers) - 1, "target": {"node": root[0], "path": path}})
        glb.doc["animations"] = [{"name": "Death", "channels": channels, "samplers": samplers,
                                  "extras": {"source": "tumble_death.py"}}]
        out = a.models / f"{name}_death.glb"
        glb.save(out)
        print(f"{out.name}: the whole model moved over {seconds:.2f} s")


if __name__ == "__main__":
    main()
