"""Put a dagger in the right hand of a rigged character's clip.

The peasants' attack sprites show a dagger that their standing and walking sprites do not, so it is not part
of their model. This adds a small dagger mesh to <name>_<clip>.glb as a child of the right-hand bone, so it
follows the hand through the clip: the grip lies along the palm and the blade runs on past the fingers, so it
leads the hand in a stab. (The rig has no finger bones, so the open hand cannot close around it.) The character's own mesh, skin and animation are untouched; a second run does nothing.

    python tools/hold_dagger.py peasant_male peasant_female            # their _attack.glb
"""
import argparse
from pathlib import Path

import numpy as np

from add_clip import rest_world
from fix_rig import Glb

NAME = "Dagger"
# sizes as shares of the character's height
GRIP, GUARD, BLADE = 0.055, 0.045, 0.125        # lengths: grip, guard (across), blade
THICK, WIDE = 0.011, 0.02                       # grip thickness, blade width at the guard
STEEL, LEATHER = [0.74, 0.76, 0.8, 1], [0.24, 0.14, 0.07, 1]


def box(lo, hi):
    """Flat-shaded box between two corners: (positions, normals) of its 12 triangles."""
    lo, hi = np.minimum(lo, hi), np.maximum(lo, hi)
    faces = []
    for axis in range(3):
        u, v = (axis + 1) % 3, (axis + 2) % 3
        for side, at in ((1, hi), (-1, lo)):
            corner = np.zeros((4, 3))
            corner[:, axis] = at[axis]
            corner[:, u] = [lo[u], hi[u], hi[u], lo[u]]
            corner[:, v] = [lo[v], lo[v], hi[v], hi[v]]
            order = [0, 1, 2, 0, 2, 3] if side > 0 else [0, 2, 1, 0, 3, 2]
            normal = np.zeros(3)
            normal[axis] = side
            faces.append((corner[order], np.tile(normal, (6, 1))))
    return np.concatenate([f[0] for f in faces]), np.concatenate([f[1] for f in faces])


def blade(length, wide, thick):
    """Flat-shaded blade along +x from the origin: a diamond section tapering to a point."""
    ring = np.array([[0, wide / 2, 0], [0, 0, thick / 2], [0, -wide / 2, 0], [0, 0, -thick / 2]])
    shoulder = ring * [1, 0.85, 1] + [length * 0.7, 0, 0]
    tip = np.array([length, 0, 0])
    tris = []
    for k in range(4):
        a, b, c, d = ring[k], ring[(k + 1) % 4], shoulder[(k + 1) % 4], shoulder[k]
        tris += [(a, b, c), (a, c, d), (d, c, tip)]
    tris += [(ring[0], ring[2], ring[1]), (ring[0], ring[3], ring[2])]
    pos = np.array(tris).reshape(-1, 3)
    normal = np.cross(pos[1::3] - pos[0::3], pos[2::3] - pos[0::3])
    normal /= np.linalg.norm(normal, axis=1, keepdims=True)
    return pos, np.repeat(normal, 3, axis=0)


def add(glb, values, kind, target):
    values = np.ascontiguousarray(values, "f4")
    glb.bin += b"\0" * (-len(glb.bin) % 4)
    glb.doc["bufferViews"].append({"buffer": 0, "byteOffset": len(glb.bin), "byteLength": values.nbytes, "target": target})
    glb.bin += values.tobytes()
    glb.doc["buffers"][0]["byteLength"] = len(glb.bin)
    glb.doc["accessors"].append({"bufferView": len(glb.doc["bufferViews"]) - 1, "componentType": 5126, "count": len(values),
                                 "type": kind, "min": values.min(0).tolist(), "max": values.max(0).tolist()})
    return len(glb.doc["accessors"]) - 1


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="+")
    ap.add_argument("--clip", default="attack")
    ap.add_argument("--models", type=Path, default=Path("assets/models"))
    a = ap.parse_args()
    for name in a.names:
        path = a.models / f"{name}_{a.clip}.glb"
        glb = Glb(path)
        nodes = glb.doc["nodes"]
        if any(n.get("name") == NAME for n in nodes):
            print(path.name, "| already holds a dagger, skipped")
            continue
        names, rest, _ = glb.joints()
        at = lambda part: rest[next(i for i, n in enumerate(names) if n.endswith(part))]
        pos = glb.attr("POSITION")
        height = float(pos[:, 1].max() - pos[:, 1].min())
        wrist, finger = at("RightHand"), at("RightHandMiddle4")
        across = at("LeftArm") - at("RightArm")
        up = np.array([0.0, 1, 0])
        forward = np.cross(across / np.linalg.norm(across), up)         # the thumb side of a hand held out sideways
        along = (finger - wrist) / np.linalg.norm(finger - wrist)
        palm = wrist + 0.3 * (finger - wrist) - up * 0.012 * height
        # the dagger is built along +x (blade), y (across the blade) and z, then laid in the hand
        frame = np.stack([along, forward, np.cross(along, forward)], axis=1)
        stand = lambda p, n: (p @ frame.T + palm, n @ frame.T)
        grip, guard, edge = GRIP * height, GUARD * height, BLADE * height
        thick, wide = THICK * height, WIDE * height
        leather = box([-grip / 2, -thick / 2, -thick / 2], [grip / 2, thick / 2, thick / 2])
        cross = box([grip / 2, -guard / 2, -thick * 0.6], [grip / 2 + thick * 0.6, guard / 2, thick * 0.6])
        steel = blade(edge, wide, thick * 0.45)
        steel = (steel[0] + [grip / 2 + thick * 0.6, 0, 0], steel[1])
        steel = (np.concatenate([steel[0], cross[0]]), np.concatenate([steel[1], cross[1]]))

        hand = next(i for i, n in enumerate(nodes) if n.get("name", "").endswith("RightHand"))
        inverse = np.linalg.inv(rest_world(glb, hand))                # from the model's space into the hand bone's
        primitives = []
        for (p, n), colour, label in ((stand(*steel), STEEL, "DaggerSteel"), (stand(*leather), LEATHER, "DaggerGrip")):
            p = p @ inverse[:3, :3].T + inverse[:3, 3]
            n = n @ inverse[:3, :3].T
            glb.doc["materials"].append({"name": label, "pbrMetallicRoughness": {
                "baseColorFactor": colour, "metallicFactor": 0, "roughnessFactor": 0.45}})
            primitives.append({"attributes": {"POSITION": add(glb, p, "VEC3", 34962), "NORMAL": add(glb, n, "VEC3", 34962)},
                               "material": len(glb.doc["materials"]) - 1})
        glb.doc["meshes"].append({"name": NAME, "primitives": primitives})
        nodes.append({"name": NAME, "mesh": len(glb.doc["meshes"]) - 1})
        nodes[hand].setdefault("children", []).append(len(nodes) - 1)
        glb.save(path)
        print(path.name, f"| dagger of {grip + edge:.2f} units added to the right hand")


if __name__ == "__main__":
    main()
