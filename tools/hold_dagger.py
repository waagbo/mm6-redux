"""Put a dagger in a hand of a rigged character's clip.

The peasants' attack sprites show a dagger that their standing and walking sprites do not, so it is not part
of their model. This adds a small dagger mesh to <name>_<clip>.glb as a child of the hand's bone, so it
follows the hand through the clip: the grip lies along the palm and the blade runs on past the fingers, so it
leads the hand in a stab. (The rig has no finger bones, so the open hand cannot close around it.) The character's own
mesh, skin and animation are untouched; a second run does nothing.

    python tools/hold_dagger.py peasant_male peasant_female            # their _attack.glb

A creature rigged by hand (tools/hand_rig) says in its own file which hands hold one in which clip, and how
(DAGGERS); build.py then puts them there through give(), once, in the clip it has just written. They take their colours
from the character's own texture, because the viewer lays that over every mesh of a model, and the clip's root is moved
so that the body keeps its place. build.py also uses place(), for a creature that does not stand as it is modelled.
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
SPOT = 12                                       # texels along a side of the patch of texture that gives a colour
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


def spot(texture, colour):
    """Where in a texture (rows of rgb, 0-255) a patch of about that colour is, as (u, v): the evenest one, by the greatest
    difference from the colour in it."""
    off = np.abs(np.asarray(texture, float)[..., :3] - colour).max(-1)
    rows, columns = off.shape[0] // SPOT, off.shape[1] // SPOT
    worst = off[:rows * SPOT, :columns * SPOT].reshape(rows, SPOT, columns, SPOT).max((1, 3))
    row, column = np.unravel_index(worst.argmin(), worst.shape)
    return (column + 0.5) * SPOT / off.shape[1], (row + 0.5) * SPOT / off.shape[0]


def hold(glb, bone, palm, along, edge, height, share=BLADE, looks=None):
    """Hang a dagger on a hand's bone: the middle of its grip at `palm`, the blade pointing `along` and its edges facing
    `edge`, all in the model's rest pose. share: the blade's length, of the character's height; looks: the places in the
    character's texture for its (steel, leather), without which it has colours of its own."""
    nodes = glb.doc["nodes"]
    # the dagger is built along +x (blade), y (across the blade) and z, then laid in the hand
    frame = np.stack([along, edge, np.cross(along, edge)], axis=1)
    stand = lambda p, n: (p @ frame.T + palm, n @ frame.T)
    grip, guard, long = GRIP * height, GUARD * height, share * height
    thick, wide = THICK * height, WIDE * height
    leather = box([-grip / 2, -thick / 2, -thick / 2], [grip / 2, thick / 2, thick / 2])
    cross = box([grip / 2, -guard / 2, -thick * 0.6], [grip / 2 + thick * 0.6, guard / 2, thick * 0.6])
    steel = blade(long, wide, thick * 0.45)
    steel = (steel[0] + [grip / 2 + thick * 0.6, 0, 0], steel[1])
    steel = (np.concatenate([steel[0], cross[0]]), np.concatenate([steel[1], cross[1]]))

    hand = next(i for i, n in enumerate(nodes) if n.get("name", "").endswith(bone))
    inverse = np.linalg.inv(rest_world(glb, hand))                # from the model's space into the hand bone's
    primitives = []
    for k, ((p, n), colour, label) in enumerate(((stand(*steel), STEEL, "DaggerSteel"),
                                                 (stand(*leather), LEATHER, "DaggerGrip"))):
        p = p @ inverse[:3, :3].T + inverse[:3, 3]
        n = n @ inverse[:3, :3].T
        attributes = {"POSITION": add(glb, p, "VEC3", 34962), "NORMAL": add(glb, n, "VEC3", 34962)}
        if looks is None:
            glb.doc["materials"].append({"name": label, "pbrMetallicRoughness": {
                "baseColorFactor": colour, "metallicFactor": 0, "roughnessFactor": 0.45}})
            material = len(glb.doc["materials"]) - 1
        else:
            attributes["TEXCOORD_0"] = add(glb, np.tile(looks[k], (len(p), 1)), "VEC2", 34962)
            material = glb.prim["material"]
        primitives.append({"attributes": attributes, "material": material})
    glb.doc["meshes"].append({"name": NAME, "primitives": primitives})
    nodes.append({"name": NAME, "mesh": len(glb.doc["meshes"]) - 1})
    nodes[hand].setdefault("children", []).append(len(nodes) - 1)
    return grip + long


def boxed(glb):
    """The middle (x, 0, z) of the box round all meshes at rest: the viewer puts it on the creature's place."""
    corners = []
    for i, node in enumerate(glb.doc["nodes"]):
        for prim in glb.doc["meshes"][node["mesh"]]["primitives"] if "mesh" in node else ():
            box = glb.doc["accessors"][prim["attributes"]["POSITION"]]
            m = np.eye(4) if "skin" in node else rest_world(glb, i)
            for c in np.ndindex(2, 2, 2):
                corners.append(m[:3, :3] @ [(box["min"], box["max"])[k][axis] for axis, k in enumerate(c)] + m[:3, 3])
    return (np.min(corners, 0) + np.max(corners, 0)) / 2 * [1, 0, 1]


def move(glb, shift):
    """Move the body by `shift`, in the model's units, through the whole of its clip."""
    joints = glb.doc["skins"][0]["joints"]
    root = next(i for i in joints if not any(i in glb.doc["nodes"][j].get("children", []) for j in joints))
    above = [i for i, n in enumerate(glb.doc["nodes"]) if root in n.get("children", [])]
    turn = np.linalg.inv(rest_world(glb, above[0])[:3, :3]) if above else np.eye(3)
    clip = glb.doc["animations"][0]
    channel = next(c for c in clip["channels"] if c["target"] == {"node": root, "path": "translation"})
    out = clip["samplers"][channel["sampler"]]["output"]
    glb.put(out, glb.get(out) + turn @ shift)


def place(path, still):
    """Move a clip so that the viewer, which puts the middle of each file's box at rest on the creature's place, shows
    the body where `still`, the model that stands, has it."""
    glb = Glb(path)
    move(glb, boxed(glb) - boxed(Glb(still)))
    glb.save(path)


def give(path, hands, texture, share=BLADE):
    """Put a dagger in each of `hands` of a clip that build.py wrote. hands: side -> (the middle of the fist, the way the
    blade points, the way its edge faces), in the rest pose. The daggers would shift the box by which the viewer
    puts the model in its place, so the clip's root moves as far the other way. share: hold()'s."""
    glb = Glb(path)
    height = float(np.ptp(glb.attr("POSITION")[:, 1]))
    looks = [spot(texture, np.array(c[:3]) * 255) for c in (STEEL, LEATHER)]
    before = boxed(glb)
    for side, (palm, along, edge) in hands.items():
        along = np.asarray(along, float) / np.linalg.norm(along)
        edge = edge - np.dot(edge, along) * along
        hold(glb, side + "Hand", np.asarray(palm, float), along, edge / np.linalg.norm(edge), height, share, looks)
    shift = boxed(glb) - before
    move(glb, shift)
    glb.save(path)
    return shift


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="+")
    ap.add_argument("--clip", default="attack")
    ap.add_argument("--models", type=Path, default=Path("assets/models"))
    a = ap.parse_args()
    for name in a.names:
        path = a.models / f"{name}_{a.clip}.glb"
        glb = Glb(path)
        if any(n.get("name") == NAME for n in glb.doc["nodes"]):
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
        long = hold(glb, "RightHand", palm, along, forward, height)
        glb.save(path)
        print(path.name, f"| dagger of {long:.2f} units added to the right hand")


if __name__ == "__main__":
    main()
