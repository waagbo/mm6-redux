"""python turn_y.py <in.glb> <out.glb> <degrees> [<x> <y> <z>]: turn an unrigged model about the up axis, so
the side that should face the player faces +Z. Positive degrees turn +X towards -Z (so 90 brings
a front that Meshy put at -X round to +Z, and -90 one it put at +X); 180 turns it fully round,
which, unlike mirror_z.py, keeps left and right. Render it from yaw 0 after turning to check.
x y z: how many times its size it gets each way after that, for a body whose outline came out narrower from one side
than the sprite's (the Ooze)."""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[4] / "tools"))
import numpy as np
from fix_rig import Glb
g = Glb(sys.argv[1])
a = np.radians(float(sys.argv[3]))
IDENTITY = [1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0]
assert len(g.doc["meshes"]) == 1 and len(g.doc["meshes"][0]["primitives"]) == 1
assert "skins" not in g.doc, "rigged: turning the mesh alone would part it from its skeleton"
for n in g.doc["nodes"]:
    assert n.get("matrix", IDENTITY) == IDENTITY and not any(k in n for k in ("rotation", "scale", "translation")), n
c, s = np.cos(a), np.sin(a)
turn = np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])       # x' = x c + z s, z' = -x s + z c
size = np.array([float(v) for v in sys.argv[4:]] or [1.0] * 3)
assert len(size) == 3 and (size > 0).all(), "the sizes are three numbers above 0: x y z"
at = g.prim["attributes"]
for name in ("POSITION", "NORMAL", "TANGENT"):
    if name in at:
        v = g.get(at[name])
        v[:, :3] = v[:, :3] @ turn.T * (1 / size if name == "NORMAL" else size)
        if name != "POSITION" and sys.argv[4:]:
            v[:, :3] /= np.linalg.norm(v[:, :3], axis=1, keepdims=True)
        g.put(at[name], v)
        if name == "POSITION":
            acc = g.doc["accessors"][at[name]]
            acc["min"], acc["max"] = v.min(0).tolist(), v.max(0).tolist()
g.save(sys.argv[2])
print("turned", sys.argv[3], "degrees:", sys.argv[2], "size", (g.get(at["POSITION"]).max(0) - g.get(at["POSITION"]).min(0)).round(3).tolist())
