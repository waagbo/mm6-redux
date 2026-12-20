"""Make <name>_<clip>.glb from a model's rigged file and an animation file the rigging service returned for it.

The service returns every animation as a whole new model file, with its own (unrepaired) skin weights, a
machine-made clip name, and one clip per action when several actions were asked for. This takes only the
motion: the keys are copied onto the bones of <name>_rigged.glb, which carries the weights fix_rig.py
repaired (turned into that file's frame where the service stood the skeleton under a differently turned
root), several clips are joined end to end into one, and the result is retimed to the length the sprite
animation has in the game (DSFT ticks of 1/16 s), so an attack lasts as long as the original did.

    python tools/add_clip.py goblin attack downloads/goblin_attack_raw.glb
    python tools/add_clip.py archer attack raw.glb --seconds 1.2     # or give the length yourself
    python tools/add_clip.py mage attack raw.glb --soften Hips Spine Spine1 Spine2 --keep 0.5
                                                                     # halve how far those bones leave their first pose
    python tools/add_clip.py goblin attack raw.glb --stand 0.15      # start and end in the model's own pose, eased
                                                                     # over that share of the clip at each end; for
                                                                     # models whose rest pose is the sprite's stance
    python tools/add_clip.py goblin death raw.glb --cut 1.1 2.4 --stand 0.15 --stay
                                                                     # only that stretch of the motion (in its own
                                                                     # seconds), and no return to the rest pose at the
                                                                     # end: a death ends lying down
    python tools/add_clip.py mage death raw.glb --travel 0.3         # keep that share of how far the motion carries
                                                                     # the character over the ground
    python tools/add_clip.py mage flinch raw.glb --stand 0.15 --hold RightShoulder RightArm RightForeArm RightHand
                                                                     # keep the staff arm near the rest pose (the
                                                                     # sprite's carry) with a quarter of the motion
"""
import argparse
import json
from pathlib import Path

import numpy as np

from fix_rig import Glb
from steady_weapon import matrix, slerp, times as product

ACTION = {"attack": "actAttack", "walking": "actWalk", "death": "actDie", "stun": "actStun", "flinch": "actStun",
          "fidget": "actFidget"}    # flinch: the recoil when hit, which the tables call stun
WIDTH = {"translation": ("VEC3", 3), "rotation": ("VEC4", 4), "scale": ("VEC3", 3)}
GAP = 1 / 30        # between joined clips


def sprite_seconds(models, tables, name, clip):
    """How long the monster's sprite animation for this clip lasts in the game."""
    monster = json.loads((models / "monsters.json").read_text())[name]["tiers"][0]["monster"]
    looks = {m["name"]: m for m in json.loads((tables / "dmonlist.json").read_text())}
    group = looks[monster][ACTION[clip]].lower()
    first = next(f for f in json.loads((tables / "dsft.json").read_text()) if f["group"].lower() == group)
    return first["totalTime"] / 16


def motion(raw):
    """(node name, path) -> (times, values) over all of the file's clips, one after another."""
    names = [n.get("name") for n in raw.doc["nodes"]]
    out, start = {}, 0.0
    for animation in raw.doc["animations"]:
        length = 0.0
        for channel in animation["channels"]:
            sampler = animation["samplers"][channel["sampler"]]
            times, values = raw.get(sampler["input"]).ravel().astype(float), raw.get(sampler["output"])
            # the service marks channels that never change as stepped; anything else stepped is not handled
            assert sampler.get("interpolation", "LINEAR") == "LINEAR" or np.ptp(values, axis=0).max() < 1e-5
            key = (names[channel["target"]["node"]], channel["target"]["path"])
            had = out.get(key, (np.zeros(0), np.zeros((0, values.shape[1]), "f4")))
            out[key] = (np.concatenate([had[0], times + start]), np.concatenate([had[1], values]))
            length = max(length, times.max())
        start += length + GAP
    # a scale that stays at 1 is only noise from the service's conversion
    out = {k: v for k, v in out.items() if k[1] != "scale" or np.abs(v[1] - 1).max() > 1e-4}
    return out, start - GAP


def cut(keys, start, end):
    """The keys between two times of the motion, with a key exactly at each of them, counted from the first."""
    out = {}
    for (name, path), (at, values) in keys.items():
        inside = (at > start) & (at < end)
        edge = np.stack([[np.interp(t, at, values[:, k]) for k in range(values.shape[1])] for t in (start, end)])
        if path == "rotation":
            edge /= np.linalg.norm(edge, axis=1, keepdims=True)
        out[name, path] = (np.concatenate([[0.0], at[inside] - start, [end - start]]),
                           np.concatenate([edge[:1], values[inside], edge[1:]]).astype("f4"))
    return out, end - start


def rest_world(glb, i):
    """World matrix of node i with every node at rest."""
    nodes = glb.doc["nodes"]
    n = nodes[i]
    local = matrix(np.array(n.get("translation", [0, 0, 0]), float), np.array(n.get("rotation", [0, 0, 0, 1]), float),
                   np.array(n.get("scale", [1, 1, 1]), float))
    above = next((k for k, parent in enumerate(nodes) if i in parent.get("children", [])), None)
    return local if above is None else rest_world(glb, above) @ local


def standing(glb, moving):
    """Node name -> world matrix of its parent, for the moving nodes that hang from nodes that stay still."""
    nodes = glb.doc["nodes"]
    above = {c: i for i, n in enumerate(nodes) for c in n.get("children", [])}
    return {n.get("name"): rest_world(glb, above[i]) if i in above else np.eye(4) for i, n in enumerate(nodes)
            if n.get("name") in moving and nodes[above.get(i, i)].get("name") not in moving}


def quaternion(m):
    """xyzw quaternion of a rotation matrix."""
    w = np.sqrt(max(0.0, 1 + m[0, 0] + m[1, 1] + m[2, 2])) / 2
    if w > 1e-6:
        return np.array([m[2, 1] - m[1, 2], m[0, 2] - m[2, 0], m[1, 0] - m[0, 1], 4 * w * w]) / (4 * w)
    k = int(np.argmax(np.diag(m)[:3]))
    i, j = (k + 1) % 3, (k + 2) % 3
    r = np.sqrt(1 + m[k, k] - m[i, i] - m[j, j])
    q = np.zeros(4)
    q[k], q[i], q[j], q[3] = r / 2, (m[i, k] + m[k, i]) / (2 * r), (m[j, k] + m[k, j]) / (2 * r), (m[j, i] - m[i, j]) / (2 * r)
    return q


def add(glb, values, kind):
    """Append an array to the file's buffer and return its new accessor."""
    values = np.ascontiguousarray(values, "f4")
    glb.bin += b"\0" * (-len(glb.bin) % 4)
    glb.doc["bufferViews"].append({"buffer": 0, "byteOffset": len(glb.bin), "byteLength": values.nbytes})
    glb.bin += values.tobytes()
    glb.doc["buffers"][0]["byteLength"] = len(glb.bin)
    accessor = {"bufferView": len(glb.doc["bufferViews"]) - 1, "componentType": 5126, "count": len(values), "type": kind}
    if kind == "SCALAR":
        accessor["min"], accessor["max"] = [float(values.min())], [float(values.max())]
    glb.doc["accessors"].append(accessor)
    return len(glb.doc["accessors"]) - 1


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("name")
    ap.add_argument("clip")
    ap.add_argument("raw", type=Path, help="the animation file from the rigging service")
    ap.add_argument("--seconds", type=float, help="length of the result; default: the sprite animation's")
    ap.add_argument("--soften", nargs="+", default=[], help="bones whose motion away from their first key is reduced")
    ap.add_argument("--keep", type=float, default=0.5, help="share of that motion that is kept")
    ap.add_argument("--hold", nargs="+", default=[], help="bones kept near the rest pose (the sprite's carry of a "
                    "weapon) all through the clip, with --held of the motion around it")
    ap.add_argument("--held", type=float, default=0.25, help="share of the motion kept on the --hold bones")
    ap.add_argument("--stand", type=float, default=0, help="share of the clip, at each end, eased from and to the rest pose")
    ap.add_argument("--stay", action="store_true", help="with --stand: ease from the rest pose only, not back to it")
    ap.add_argument("--cut", type=float, nargs=2, metavar=("FROM", "TO"), help="use only this stretch of the motion, in its seconds")
    ap.add_argument("--travel", type=float, default=1, help="share of the motion's travel over the ground that is kept")
    ap.add_argument("--models", type=Path, default=Path("assets/models"))
    ap.add_argument("--tables", type=Path, default=Path("extracted/tables"))
    a = ap.parse_args()

    glb, raw = Glb(a.models / f"{a.name}_rigged.glb"), Glb(a.raw)
    keys, length = motion(raw)
    if a.cut:
        keys, length = cut(keys, *a.cut)
    moving = {name for name, _ in keys}
    there, here = standing(raw, moving), standing(glb, moving)
    for name, parent in there.items():
        turn = np.linalg.inv(here[name]) @ parent           # from the service's parent frame to this file's
        if np.allclose(turn, np.eye(4), atol=1e-5):
            continue
        assert np.allclose(turn[:3, :3] @ turn[:3, :3].T, np.eye(3), atol=1e-4), f"{name}: parents differ by more than a turn"
        if (name, "translation") in keys:
            at, values = keys[name, "translation"]
            keys[name, "translation"] = (at, values @ turn[:3, :3].T + turn[:3, 3])
        if (name, "rotation") in keys:
            at, values = keys[name, "rotation"]
            keys[name, "rotation"] = (at, product(np.broadcast_to(quaternion(turn[:3, :3]), values.shape), values.astype(float)))
        print(f"{name}: keys turned into the rigged file's frame")
    if a.travel != 1:
        for name in there:
            at, values = keys[name, "translation"]
            frame = here[name][:3, :3]                          # the root bone's parent: its axes in the world
            moved = (values - values[0]) @ frame.T
            moved[:, [0, 2]] *= a.travel                        # the ground is the world's x and z
            keys[name, "translation"] = (at, values[0] + moved @ np.linalg.inv(frame).T)
    seconds = a.seconds or sprite_seconds(a.models, a.tables, a.name, a.clip)
    node = {n.get("name"): i for i, n in enumerate(glb.doc["nodes"])}
    missing = sorted({name for name, _ in keys} - set(node))
    assert not missing, f"the rigged file has no bones named {missing}"
    unknown = set(a.soften + a.hold) - {name.split(":")[-1] for name, _ in keys}
    assert not unknown, f"--soften/--hold: the clip moves no bones named {sorted(unknown)}"
    for (name, path), (at, values) in keys.items():
        if name.split(":")[-1] in a.hold and path == "rotation":
            rest = glb.doc["nodes"][node[name]].get("rotation", [0, 0, 0, 1])
            keys[name, path] = (at, slerp(np.broadcast_to(np.array(rest, float), values.shape), values.astype(float), a.held))
    for (name, path), (at, values) in keys.items():
        if name.split(":")[-1] in a.soften:
            first = np.broadcast_to(values[0].astype(float), values.shape)
            keys[name, path] = (at, slerp(first, values.astype(float), a.keep) if path == "rotation"
                                else first + a.keep * (values - first))
    if a.stand:
        for (name, path), (at, values) in keys.items():
            n = glb.doc["nodes"][node[name]]
            rest = np.array(n.get(path, {"translation": [0, 0, 0], "rotation": [0, 0, 0, 1], "scale": [1, 1, 1]}[path]), float)
            share = np.clip((at if a.stay else np.minimum(at, length - at)) / (a.stand * length), 0, 1)
            share = (share * share * (3 - 2 * share))[:, None]                 # eased
            rest = np.broadcast_to(rest, values.shape)
            keys[name, path] = (at, slerp(rest, values.astype(float), share) if path == "rotation"
                                else rest + share * (values - rest))
    channels, samplers, inputs = [], [], {}
    for (name, path), (at, values) in keys.items():
        times = (at * seconds / length).astype("f4")
        if times.tobytes() not in inputs:
            inputs[times.tobytes()] = add(glb, times, "SCALAR")
        samplers.append({"input": inputs[times.tobytes()], "output": add(glb, values, WIDTH[path][0]),
                         "interpolation": "LINEAR"})
        channels.append({"sampler": len(samplers) - 1, "target": {"node": node[name], "path": path}})
    glb.doc["animations"] = [{"name": a.clip.capitalize(), "channels": channels, "samplers": samplers,
                              "extras": {"source": a.raw.name, "sourceSeconds": round(length, 3)}}]
    out = a.models / f"{a.name}_{a.clip}.glb"
    glb.save(out)
    print(f"{out.name}: {len(channels)} channels, {length:.2f} s retimed to {seconds:.2f} s")


if __name__ == "__main__":
    main()
