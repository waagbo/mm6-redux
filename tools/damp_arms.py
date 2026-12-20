"""Damp the arm swing of a walk or run: each arm bone's rotation is drawn towards its own average over the clip,
keeping that share of how far it leaves it.  The rigging service's walk swings the arms far forward and back, a
march where a sprite's arms hang nearly still (the Druid's).

    python tools/damp_arms.py druid walking --keep 0.4 --src assets/models/druid_walking.glb --dest assets/models/druid_walking.glb
"""
import argparse
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from fix_rig import Glb  # noqa: E402
from steady_weapon import Clip, slerp  # noqa: E402

ap = argparse.ArgumentParser()
ap.add_argument("name")
ap.add_argument("clip")
ap.add_argument("--keep", type=float, default=0.5)
ap.add_argument("--bones", nargs="+", default=["Arm", "ForeArm"])
ap.add_argument("--src", type=Path)
ap.add_argument("--dest", type=Path)
a = ap.parse_args()
glb = Glb(a.src)
nodes = glb.doc["nodes"]
anim = glb.doc["animations"][0]
clip = Clip(glb, dict(anim, channels=[c for c in anim["channels"] if c["target"]["path"] != "scale"]))
for side in ("Left", "Right"):
    for b in a.bones:
        n = next(i for i, nd in enumerate(nodes) if nd.get("name", "").split(":")[-1] == side + b)
        if n not in clip.output:
            continue
        q = clip.q[:, n].astype(float)
        ref = q[0]
        q = np.where(((q * ref).sum(-1) < 0)[:, None], -q, q)
        mean = q.mean(0)
        mean /= np.linalg.norm(mean)
        out = slerp(np.broadcast_to(mean, q.shape), q, np.full((len(q), 1), a.keep))
        glb.put(clip.output[n], out.astype(np.float32))
glb.save(a.dest)
print("wrote", a.dest)
