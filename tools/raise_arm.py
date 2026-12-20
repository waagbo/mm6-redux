"""Add a turn of one arm to a clip, eased in and out: the upper arm out sideways (negative: in towards the body)
and forward (negative: back), in the shoulder's frame as steady_weapon.py turns it, the forearm bent up and the
wrist turned; fully applied between two shares of the clip.  For a contact the motion makes and no other tool
removes: a hand that brushes a thigh, a staff that grazes the ground.  Keep turns small (a few degrees) and
look at the front row of the sheet: arms held out from the body read as a body builder's swagger.

    python tools/raise_arm.py goblin flinch Right --out 45 --forward 20 --elbow 60 --from 0.2 --to 0.6 \
        --src assets/models/goblin_flinch.glb --dest assets/models/goblin_flinch.glb
    --from -1 --to 2 --ease 0.5 applies it over the whole clip (--ease 0 is not allowed).
"""
import argparse
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from fix_rig import Glb  # noqa: E402
from steady_weapon import Clip, turn, times, slerp  # noqa: E402

ap = argparse.ArgumentParser()
ap.add_argument("name")
ap.add_argument("clip")
ap.add_argument("side")
ap.add_argument("--src", type=Path)
ap.add_argument("--out", type=float, default=0)
ap.add_argument("--forward", type=float, default=0)
ap.add_argument("--elbow", type=float, default=0)
ap.add_argument("--wrist", type=float, nargs=3, default=[0, 0, 0])
ap.add_argument("--from", dest="a", type=float, default=0.2)
ap.add_argument("--to", dest="b", type=float, default=0.6)
ap.add_argument("--ease", type=float, default=0.2, help="share of the clip over which it comes in and goes out (> 0)")
ap.add_argument("--dest", type=Path)
a = ap.parse_args()

glb = Glb(a.src)
nodes = glb.doc["nodes"]
anim = glb.doc["animations"][0]
clip = Clip(glb, dict(anim, channels=[c for c in anim["channels"] if c["target"]["path"] != "scale"]))
skin = glb.doc["skins"][0]
joint = skin["joints"]
names = [nodes[n].get("name", "").split(":")[-1] for n in joint]
inverse = glb.get(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
bind = np.linalg.inv(inverse)
idx = lambda b: joint[names.index(b)]
across = bind[names.index("LeftArm"), :3, 3] - bind[names.index("RightArm"), :3, 3]
across /= np.linalg.norm(across)
forward = np.cross(across, [0, 1, 0])


def frame_of(bone):
    f = bind[names.index(bone), :3, :3]
    return (f / np.linalg.norm(f, axis=0)).T


s = a.side
sign = 1 if s == "Left" else -1
u = (clip.times - clip.times[0]) / (clip.times[-1] - clip.times[0])
e = a.ease
share = np.clip(np.minimum((u - (a.a - e)) / e, ((a.b + e) - u) / e), 0, 1)
share = share * share * (3 - 2 * share)

f = frame_of(f"{s}Shoulder")
upper = times(turn(f @ forward, np.radians(sign * a.out)), turn(-(f @ across), np.radians(a.forward)))
f = frame_of(f"{s}Arm")
elbow = turn(-(f @ across), np.radians(a.elbow))
wrist = np.array([0, 0, 0, 1.0])
for k, d in enumerate(a.wrist):
    if d:
        wrist = times(turn(np.eye(3)[k], np.radians(d)), wrist)

for bone, by, pre in ((f"{s}Arm", upper, True), (f"{s}ForeArm", elbow, True), (f"{s}Hand", wrist, False)):
    n = idx(bone)
    if n not in clip.output:
        print("no keys on", bone)
        continue
    q = clip.q[:, n]
    by = np.broadcast_to(by, q.shape)
    target = times(by, q) if pre else times(q, by)
    glb.put(clip.output[n], slerp(q, target, share[:, None]).astype(np.float32))
glb.save(a.dest)
print("wrote", a.dest)
