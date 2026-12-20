"""Add a turn to bones on top of a clip, about an axis of the body (given in the rest pose's mesh frame, so x bows
forward, z leans sideways, y turns), with a weight that rises from 0 at share S0 to 1 at S1, holds to S2 and falls
back to 0 at S3 (smoothstep). The turn is applied in each bone's own frame, so it follows the body as it moves.

    bend.py clip.glb --out o.glb --bend S0 S1 S2 S3 DEG AX AY AZ Bone [Bone ...] (repeatable)"""
import argparse, sys
import numpy as np
from fix_rig import Glb
from steady_weapon import times

ap = argparse.ArgumentParser()
ap.add_argument("clip"); ap.add_argument("--out")
ap.add_argument("--bend", nargs="+", action="append", default=[])
a = ap.parse_args()
glb = Glb(a.clip)
anim = glb.doc["animations"][0]
skin = glb.doc["skins"][0]
nodes = glb.doc["nodes"]
names = {nodes[n].get("name", "").split(":")[-1]: n for n in range(len(nodes))}
inverse = glb.get(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
rot_ch = {ch["target"]["node"]: anim["samplers"][ch["sampler"]] for ch in anim["channels"] if ch["target"]["path"] == "rotation"}

def smooth(x):
    x = np.clip(x, 0, 1); return x * x * (3 - 2 * x)

for b in a.bend:
    s0, s1, s2, s3, deg, ax, ay, az = map(float, b[:8])
    for bone in b[8:]:
        n = names[bone]
        j = skin["joints"].index(n)
        R = np.linalg.inv(inverse[j])[:3, :3]; R = R / np.linalg.norm(R, axis=0)
        axis = R.T @ np.array([ax, ay, az]); axis = axis / np.linalg.norm(axis)
        s = rot_ch[n]
        t = glb.get(s["input"]).ravel().astype(float); u = t / t[-1]
        w = np.where(u < s1, smooth((u - s0) / max(s1 - s0, 1e-9)), np.where(u <= s2, 1.0, 1 - smooth((u - s2) / max(s3 - s2, 1e-9))))
        ang = np.radians(deg) * w
        r = np.concatenate([axis[None, :] * np.sin(ang / 2)[:, None], np.cos(ang / 2)[:, None]], 1)
        q = glb.get(s["output"]).astype(float)
        glb.put(s["output"], times(q, r).astype("f4"))
    anim.setdefault("extras", {}).setdefault("bend", []).append(b)
glb.save(a.out or a.clip)
print(a.out or a.clip, "bent:", "; ".join(" ".join(b) for b in a.bend))
