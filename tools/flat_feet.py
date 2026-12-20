"""Keep the feet flat as in the stance: each Foot bone gets its rest-pose world orientation (and the toe its rest
local rotation), as far as --share says, so a borrowed motion's pointed toes and claws stay out of the ground.
    flat_feet.py <clip.glb> [--out o.glb] [--sides Left Right] [--share 1.0] [--until 1.0]
--until: only up to that share of the clip, eased out over the next 0.1 (a death that falls keeps its own feet)."""
import argparse, sys
import numpy as np
from add_clip import quaternion
from fix_rig import Glb
from steady_weapon import Clip, slerp
ap = argparse.ArgumentParser(); ap.add_argument("clip"); ap.add_argument("--out")
ap.add_argument("--sides", nargs="+", default=["Left", "Right"]); ap.add_argument("--share", type=float, default=1.0)
ap.add_argument("--until", type=float, default=1.0)
a = ap.parse_args()
g = Glb(a.clip); anim = g.doc["animations"][0]; c = Clip(g, anim); w = c.world()
nodes = g.doc["nodes"]; names = {n.get("name", "").split(":")[-1]: i for i, n in enumerate(nodes)}
rest = Clip(g, anim); rest.q = c.rest[None]; rest.t = np.array([n.get("translation", [0, 0, 0]) for n in nodes], float)[None]
rw = rest.world()[0]
u = c.times / c.times[-1]
wt = np.clip(1 - (u - a.until) / 0.1, 0, 1); wt = wt * wt * (3 - 2 * wt) * a.share
def rot(m):
    m = m[..., :3, :3]; return m / np.linalg.norm(m, axis=-2, keepdims=True)
for side in a.sides:
    foot, toe = names[side + "Foot"], names[side + "ToeBase"]
    parent = c.above[foot]
    q = c.q[:, foot].copy()
    for k in range(len(u)):
        want = rot(w[k, parent]).T @ rot(rw[foot])
        qw = quaternion(want)
        if qw @ q[k] < 0: qw = -qw
        q[k] = slerp(q[k], qw, wt[k])
    g.put(c.output[foot], q.astype("f4"))
    if toe in c.output:
        tq = slerp(c.q[:, toe], np.broadcast_to(c.rest[toe], c.q[:, toe].shape), wt[:, None])
        g.put(c.output[toe], tq.astype("f4"))
anim.setdefault("extras", {})["flatFeet"] = f"{a.sides} share {a.share} until {a.until}"
g.save(a.out or a.clip); print("feet flattened", a.out or a.clip)
