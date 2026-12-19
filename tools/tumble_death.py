"""Death clips for the monsters that have no skeleton: bat, bloodsucker, cobra and spider.

The rigging service takes only two- and four-legged bodies, so these models cannot bend. Their death is
the whole model moved as one piece, after what the sprite's death frames show: the cobra rears and topples
onto its side, the spider is thrown onto its back, the bat and the bloodsucker roll over out of their flight
and end as a flat heap. <name>_death.glb is <name>.glb with one animation, "Death", on the model's node,
as long as the sprite's death animation. The body always ends resting on the level its lowest point stood at.
A flyer's drop from its flying height is not part of the clip: the game lowers the monster, as it did the sprite.

    python tools/tumble_death.py                 # every creature below, every clip
    python tools/tumble_death.py cobra
    python tools/tumble_death.py bat --clips flinch fidget

The same way it makes <name>_flinch.glb ("Flinch", the recoil when hit) and <name>_fidget.glb ("Fidget", the
idle gesture), each as long as the sprite's and starting and ending in the model's own pose, so the viewer can
play them from standing. A creature on the ground keeps its lowest point on the ground through both; a flyer
moves freely. The dragon and the drake also get their death here; their burning in the sprite is not a move
and is not in the clip.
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
    # the dragons catch fire, twist and come down in a heap; the flames are the viewer's business
    "dragon": (lambda u: about("z", 75 * ease(u, 0.2, 1.0)) @ about("x", -25 * np.sin(np.pi * ease(u, 0.0, 0.7))),
               lambda u: 1 - 0.55 * ease(u, 0.45, 1.0) * np.array([0, 1, 0]), lambda u: u * u, 0.0),
    "drake": (lambda u: about("y", 70 * ease(u, 0.0, 0.8)) @ about("z", 110 * ease(u, 0.25, 1.0)),
              lambda u: 1 - 0.55 * ease(u, 0.45, 1.0) * np.array([0, 1, 0]), lambda u: u * u, 0.0),
}


def pulse(u, peak, end=1.0):
    """0 at the start, 1 at share peak of the clip, back to 0 by share end: a jolt and its recovery."""
    return ease(u, 0.0, peak) * (1 - ease(u, peak, end))


def wave(u, times=1):
    """A sway that starts and ends at 0."""
    return np.sin(2 * np.pi * times * u)


def shudder(u, times=3):
    """A quick shake that dies away, 0 at both ends."""
    return np.sin(2 * np.pi * times * u) * (1 - u)


NO_SCALE = lambda u: np.ones(3)
STILL = lambda u: np.zeros(3)

# name -> (turn at u, scale at u, shift at u as shares of the model's height, kept on the ground)
# Both start and end in the model's own pose. A turn about x with a negative angle lifts the front (+z).
FLINCH = {
    # rears up and back, hood high, shakes, and settles
    "cobra": (lambda u: about("x", -22 * pulse(u, 0.3) + 3 * shudder(u)),
              lambda u: 1 + 0.08 * pulse(u, 0.3) * np.array([0, 1, 0]), STILL, True),
    # the front is thrown up, showing the belly, and comes down again
    "spider": (lambda u: about("x", -28 * pulse(u, 0.4) + 3 * shudder(u)), NO_SCALE,
               lambda u: np.array([0, 0.06, -0.05]) * pulse(u, 0.4), True),
    # rears upright in the air with the wings spread, and drops back into flight
    "bat": (lambda u: about("x", -55 * pulse(u, 0.4, 0.95)), NO_SCALE,
            lambda u: np.array([0, 0.08, -0.12]) * pulse(u, 0.4, 0.95), False),
    # its flinch is drawn with its flight frames: the same bob as in flight
    "bloodsucker": (lambda u: about("z", 4 * wave(u)), NO_SCALE, lambda u: np.array([0, 0.06, 0]) * wave(u), False),
    # the head is thrown back and up, the body pushed back, then it flies on
    "dragon": (lambda u: about("x", -16 * pulse(u, 0.45) + 2 * shudder(u)), NO_SCALE,
               lambda u: np.array([0, 0.03, -0.08]) * pulse(u, 0.45), False),
    # curls over to one side and straightens out
    "drake": (lambda u: about("y", 30 * pulse(u, 0.45)) @ about("z", 18 * pulse(u, 0.45)), NO_SCALE,
              lambda u: np.array([0, 0, -0.06]) * pulse(u, 0.45), False),
}
FIDGET = {
    # sways the raised neck from side to side
    "cobra": (lambda u: about("y", 7 * wave(u)) @ about("z", 3 * wave(u)), NO_SCALE, STILL, True),
    # settles on its legs and turns a little
    "spider": (lambda u: about("y", 4 * wave(u)), lambda u: 1 - 0.05 * np.sin(np.pi * u) ** 2 * np.array([0, 1, 0]),
               STILL, True),
    # its fidget is its flight: the bob of the wing beat
    "bat": (lambda u: about("z", 5 * wave(u)), NO_SCALE, lambda u: np.array([0, 0.07, 0]) * wave(u), False),
    # tips its head up and down as it hovers
    "bloodsucker": (lambda u: about("x", 12 * wave(u)), NO_SCALE, lambda u: np.array([0, 0.05, 0]) * wave(u), False),
    "dragon": (lambda u: about("x", 3 * wave(u)), NO_SCALE, lambda u: np.array([0, 0.05, 0]) * wave(u), False),
    "drake": (lambda u: about("x", 3 * wave(u)), NO_SCALE, lambda u: np.array([0, 0.05, 0]) * wave(u), False),
}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="*", default=list(MOVES))
    ap.add_argument("--clips", nargs="+", choices=("death", "flinch", "fidget"), default=["death", "flinch", "fidget"])
    ap.add_argument("--models", type=Path, default=Path("assets/models"))
    ap.add_argument("--tables", type=Path, default=Path("extracted/tables"))
    a = ap.parse_args()
    for name, clip in ((n, c) for n in a.names for c in a.clips):
        if clip == "death":
            turn, scale, down, hop = MOVES[name]
            shift, grounded = None, None
        else:
            turn, scale, shift, grounded = (FLINCH if clip == "flinch" else FIDGET)[name]
        glb = Glb(a.models / f"{name}.glb")
        root = glb.doc["scenes"][0]["nodes"]
        assert len(root) == 1 and "mesh" in glb.doc["nodes"][root[0]], "expected one node holding the mesh"
        node = glb.doc["nodes"][root[0]]
        assert np.allclose(node.pop("matrix", np.eye(4).T.ravel()), np.eye(4).ravel()), "the model's node is already moved"
        points = glb.attr("POSITION").astype(float)
        points = points[::max(1, len(points) // 4000)]
        low, high = points.min(0), points.max(0)
        centre, height = (low + high) / 2, high[1] - low[1]
        seconds = sprite_seconds(a.models, a.tables, name, clip)
        shares = np.linspace(0, 1, KEYS)
        moves, turns, scales = [], [], []
        for u in shares:
            r, s = turn(u), scale(u)
            placed = (points - centre) * s @ r.T + centre
            if clip == "death":
                # lowered so that it comes to rest on the level it stood on, and never passes below it
                lift = max(down(u) * (low[1] - placed[:, 1].min()), low[1] - placed[:, 1].min() if down(1.0) == down(0.0) else -np.inf)
                lift += hop * height * np.sin(np.pi * u)
                moves.append(centre - r @ (s * centre) + [0, lift, 0])
            else:
                moved = centre - r @ (s * centre) + shift(u) * height
                if grounded:                           # its lowest point stays on the ground it stands on
                    moved[1] += low[1] - (placed[:, 1].min() + shift(u)[1] * height)
                moves.append(moved)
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
        glb.doc["animations"] = [{"name": clip.capitalize(), "channels": channels, "samplers": samplers,
                                  "extras": {"source": "tumble_death.py"}}]
        out = a.models / f"{name}_{clip}.glb"
        glb.save(out)
        print(f"{out.name}: the whole model moved over {seconds:.2f} s")


if __name__ == "__main__":
    main()
