"""python mirror_z.py <in.glb> <out.glb>: mirror the model front to back (z -> -z), keeping
its faces turned outwards, so the side Meshy built from the picture, which it put at the back and
mirrored, faces +Z the right way round."""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[4] / "tools"))
import numpy as np
from fix_rig import Glb
g = Glb(sys.argv[1])
IDENTITY = [1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0]
assert len(g.doc["meshes"]) == 1 and len(g.doc["meshes"][0]["primitives"]) == 1
for n in g.doc["nodes"]:
    assert n.get("matrix", IDENTITY) == IDENTITY and not any(k in n for k in ("rotation", "scale", "translation")), n
at = g.prim["attributes"]
for name in ("POSITION", "NORMAL"):
    v = g.get(at[name]); v[:, 2] = -v[:, 2]; g.put(at[name], v)
    if name == "POSITION":
        a = g.doc["accessors"][at[name]]
        a["min"], a["max"] = v.min(0).tolist(), v.max(0).tolist()
if "TANGENT" in at:
    t = g.get(at["TANGENT"]); t[:, 2] = -t[:, 2]; t[:, 3] = -t[:, 3]; g.put(at["TANGENT"], t)
idx = g.get(g.prim["indices"]).reshape(-1, 3)
g.put(g.prim["indices"], idx[:, [0, 2, 1]].reshape(-1, 1))
g.save(sys.argv[2])
print("mirrored", sys.argv[2], "attributes", list(at))
