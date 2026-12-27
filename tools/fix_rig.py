"""Repair the skin weights of an auto-rigged humanoid whose weapon is part of its mesh.

The models are generated in the sprite's standing pose, holding their weapon, and come back from the
rigging service as one fused mesh. The rig then binds the staff, sword or bow to whichever arm, torso and
leg bones it passes, so it bends when the character moves, and binds fingers that rest near the hip to the leg.

This finds everything that connects to the body only through a hand and binds it rigidly to that hand's bone,
and removes leg and torso influence from vertices that clearly belong to the hand. Where a hand rests on the hip
the two are one surface: every vertex there is given wholly to the forearm and hand or wholly to the hips and
legs, whichever held more of it, and the few triangles left spanning the two are collapsed, so a hand that
moves away no longer pulls a point of skirt after it. Only the joint, weight and index buffers are rewritten,
in place: vertices, UVs, texture and animations are untouched.

    python tools/fix_rig.py mage goblin archer      # patches <name>_rigged.glb and its _walking, _running, _attack, _death
"""
import argparse
import json
import struct
from pathlib import Path

import numpy as np

COMPONENT = {5126: "f4", 5123: "u2", 5125: "u4", 5121: "u1"}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
HAND_RADIUS = 0.053     # of the character's height: how far from the hand bone still counts as the hand
HAND_LENGTH = 0.13      # of the character's height: the most a hand can extend past the wrist
MIN_WEAPON = 100        # welded vertices hanging off a hand before it is called a weapon
THIN_REACH = 0.035      # of the character's height: the neighbourhood a vertex is judged thin in
THIN = 0.3              # spread across over spread along below which that neighbourhood is a rod: a bow limb, a string
MIN_LENGTH = 0.2        # of the character's height: the least a thin piece held in the hand spans to be a weapon
CLEARLY_ARM = 0.7       # arm weight above which a vertex near the hand is taken to be the hand, not the hip beside it
ARM = ("Shoulder", "Arm", "ForeArm", "Hand")
TRUNK = ("Hips", "Spine", "Spine1", "Leg", "Foot", "ToeBase", "Toe_End")     # what a forearm never blends with


class Glb:
    def __init__(self, path):
        data = Path(path).read_bytes()
        n = struct.unpack_from("<I", data, 12)[0]
        self.doc, self.bin = json.loads(data[20:20 + n]), bytearray(data[20 + n + 8:])
        self.prim = self.doc["meshes"][0]["primitives"][0]

    def _span(self, i):
        a = self.doc["accessors"][i]
        view = self.doc["bufferViews"][a["bufferView"]]
        kind, width = COMPONENT[a["componentType"]], WIDTH[a["type"]]
        assert view.get("byteStride") in (None, np.dtype(kind).itemsize * width), "interleaved buffers are not handled"
        return view.get("byteOffset", 0) + a.get("byteOffset", 0), a["count"], width, kind

    def get(self, i):
        start, count, width, kind = self._span(i)
        size = count * width * np.dtype(kind).itemsize
        return np.frombuffer(bytes(self.bin[start:start + size]), kind).reshape(count, width).copy()

    def put(self, i, values):
        start, count, width, kind = self._span(i)
        raw = np.ascontiguousarray(values, kind).tobytes()
        assert len(raw) == count * width * np.dtype(kind).itemsize
        self.bin[start:start + len(raw)] = raw

    def attr(self, name):
        return self.get(self.prim["attributes"][name])

    def joints(self):
        """(names, rest positions, parent indices) of the skin's joints."""
        skin = self.doc["skins"][0]
        inverse = self.get(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
        above = {c: i for i, node in enumerate(self.doc["nodes"]) for c in node.get("children", [])}
        slot = {n: k for k, n in enumerate(skin["joints"])}
        return ([self.doc["nodes"][n].get("name", "") for n in skin["joints"]],
                np.array([np.linalg.inv(m)[:3, 3] for m in inverse]),
                [slot.get(above.get(n), -1) for n in skin["joints"]])

    def top(self):
        """The node of the skeleton's top joint: the hips, or the root of a body that has none."""
        return self.doc["skins"][0]["joints"][self.joints()[2].index(-1)]

    def save(self, path):
        doc = json.dumps(self.doc, separators=(",", ":")).encode()
        doc += b" " * (-len(doc) % 4)
        Path(path).write_bytes(b"glTF" + struct.pack("<II", 2, 28 + len(doc) + len(self.bin))
                               + struct.pack("<II", len(doc), 0x4E4F534A) + doc
                               + struct.pack("<II", len(self.bin), 0x004E4942) + bytes(self.bin))


def to_segment(points, a, b):
    t = np.clip(((points - a) @ (b - a)) / max((b - a) @ (b - a), 1e-12), 0, 1)
    return np.linalg.norm(points - (a + t[:, None] * (b - a)), axis=1)


def components(count, edges, keep):
    parent = np.arange(count)

    def find(x):
        root = x
        while parent[root] != root:
            root = parent[root]
        while parent[x] != root:
            parent[x], x = root, parent[x]
        return root

    for a, b in edges:
        if keep[a] and keep[b]:
            ra, rb = find(a), find(b)
            if ra != rb:
                parent[rb] = ra
    return np.array([find(i) if keep[i] else -1 for i in range(count)])


def thin(points, reach):
    """Which points lie on something rod-like: their neighbours within reach spread along one line."""
    out = np.zeros(len(points), bool)
    for start in range(0, len(points), 500):
        part = points[start:start + 500]
        close = ((part[:, None] - points[None]) ** 2).sum(-1) < reach * reach
        for k, row in enumerate(close):
            around = points[row]
            if len(around) >= 6:
                spread = np.linalg.eigvalsh(np.cov(around.T))
                out[start + k] = spread[1] < THIN * spread[2]
    return out


def grow(count, edges, seed, allowed):
    """The allowed vertices that connect to a seed vertex through allowed vertices."""
    reached, front = seed.copy(), seed.copy()
    while front.any():
        a, b = edges[:, 0], edges[:, 1]
        new = np.zeros(count, bool)
        new[b[front[a]]] = True
        new[a[front[b]]] = True
        front = new & allowed & ~reached
        reached |= front
    return reached


def plan(glb):
    """New (joints, weights) for the mesh, a line per hand saying what was done, the weapons found:
    side -> (hand joint, the arm's joints, mask of the mesh vertices that are the weapon), and new indices."""
    pos = glb.attr("POSITION")
    _, first, inv = np.unique(np.round(pos * 20000).astype(np.int64), axis=0, return_index=True, return_inverse=True)
    inv = inv.ravel()
    welded = pos[first]
    tri = inv[glb.get(glb.prim["indices"]).ravel()].reshape(-1, 3)
    edges = np.unique(np.sort(np.concatenate([tri[:, [0, 1]], tri[:, [1, 2]], tri[:, [0, 2]]]), axis=1), axis=0)
    names, rest, above = glb.joints()
    joints, weights = glb.attr("JOINTS_0").astype(np.int64), glb.attr("WEIGHTS_0").astype(np.float64)
    height = pos[:, 1].max() - pos[:, 1].min()
    radius = HAND_RADIUS * height
    notes, held = [], {}
    index = glb.get(glb.prim["indices"]).ravel().reshape(-1, 3).copy()
    for side in ("Left", "Right"):
        hand = next(i for i, n in enumerate(names) if n.endswith(side + "Hand"))
        tip = next(i for i, n in enumerate(names) if side + "Hand" in n and i != hand)
        chain = [i for i, n in enumerate(names) if any(n.endswith(side + part) for part in ARM)]
        # the rig's hand-end joint is not to be trusted: one model had it at the knee
        reach = (rest[tip] - rest[hand]) * 1.3
        reach *= min(1.0, HAND_LENGTH * height / np.linalg.norm(reach))
        near = to_segment(welded, rest[hand], rest[hand] + reach) < radius
        label = components(len(welded), edges, ~near)
        ids, sizes = np.unique(label[label >= 0], return_counts=True)
        # a piece cut loose by removing the hand is a weapon only if it lies clear of the rest of the skeleton
        body = [(rest[i], rest[above[i]]) for i in range(len(names)) if above[i] >= 0 and i not in chain and i != tip]
        beside = np.zeros(len(welded), bool)                 # next to this hand
        beside[edges[near[edges[:, 0]], 1]] = True
        beside[edges[near[edges[:, 1]], 0]] = True
        hanging = np.zeros(len(welded), bool)
        for piece in ids[sizes < sizes.max()]:
            part = label == piece
            clear = np.min([to_segment(welded[part], a, b) for a, b in body], axis=0)
            if np.median(clear) > radius and (part & beside).any():
                hanging |= part

        if hanging.sum() < MIN_WEAPON:
            # a bow whose string also rests against the body is not cut loose by removing the hand: take what is
            # thin and reaches the hand through thin parts alone, and part it from the body where the two meet
            rod = thin(welded, THIN_REACH * height)
            reached = grow(len(welded), edges, near, rod | near) & ~near
            if reached.sum() >= MIN_WEAPON and np.ptp(welded[reached], axis=0).max() >= MIN_LENGTH * height:
                hanging |= reached
                # a thicker stretch of the bow between two thin ones is shut off from the body by them: it is bow too
                rest_of = components(len(welded), edges, ~(hanging | near))
                pieces, counts = np.unique(rest_of[rest_of >= 0], return_counts=True)
                hanging |= np.isin(rest_of, pieces[counts < counts.max()])
                weapon, other = hanging[inv[index]], ~(hanging | near)[inv[index]]
                index[weapon.any(1) & other.any(1)] = index[weapon.any(1) & other.any(1)][:, :1]

        # fingers that only just belong to the arm keep their blend; the ones that clearly do lose the leg and torso
        on_arm = np.isin(joints, chain)
        clean = near[inv] & ((weights * on_arm).sum(1) >= CLEARLY_ARM) & ((weights * ~on_arm).sum(1) > 0)
        weights[clean] = weights[clean] * on_arm[clean]
        weights[clean] /= weights[clean].sum(1, keepdims=True)

        rigid = hanging[inv]
        joints[rigid], weights[rigid] = [hand, 0, 0, 0], [1, 0, 0, 0]
        what = "weapon" if hanging.sum() >= MIN_WEAPON else "fingertip"
        if what == "weapon":
            held[side] = (hand, chain + [tip], rigid)

        # the hand resting on the hip: each vertex to the forearm and hand, or to the hips and legs
        lower = np.isin(joints, [i for i in chain if names[i].endswith(("ForeArm", "Hand"))] + [tip])
        trunk = np.isin(joints, [i for i, n in enumerate(names) if n.endswith(TRUNK)]) & ~lower
        mine, theirs = (weights * lower).sum(1), (weights * trunk).sum(1)
        both = (mine > 0) & (theirs > 0)
        weights[both] *= np.where((mine >= theirs)[both, None], ~trunk[both], ~lower[both])
        weights[both] /= weights[both].sum(1, keepdims=True)
        arm_side, trunk_side = np.zeros(len(welded), bool), np.zeros(len(welded), bool)
        arm_side[inv[(weights * lower).sum(1) >= 0.5]] = True
        trunk_side[inv[(weights * trunk).sum(1) > 0.5]] = True
        span = arm_side[inv[index]].any(1) & trunk_side[inv[index]].any(1)
        index[span] = index[span][:, :1]
        notes.append(f"{side.lower()} hand: {int(hanging.sum())} {what} vertices made rigid, {int(clean.sum())} cleaned, "
                     f"{int(both.sum())} parted from the hip, {int(span.sum())} triangles collapsed")
    return joints, weights, notes, held, index


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="+")
    ap.add_argument("--models", type=Path, default=Path("assets/models"))
    a = ap.parse_args()
    for name in a.names:
        rigged = Glb(a.models / f"{name}_rigged.glb")
        joints, weights, notes, _, index = plan(rigged)
        print(name, "|", "; ".join(notes))
        assert np.isfinite(weights).all() and np.allclose(weights.sum(1), 1, atol=1e-4)
        for kind in ("rigged", "walking", "running", "attack", "death"):
            path = a.models / f"{name}_{kind}.glb"
            if not path.exists():
                continue
            glb = Glb(path)
            assert np.array_equal(glb.attr("POSITION"), rigged.attr("POSITION")), f"{path.name}: mesh differs from the rigged file"
            glb.put(glb.prim["attributes"]["JOINTS_0"], joints)
            glb.put(glb.prim["attributes"]["WEIGHTS_0"], weights)
            glb.put(glb.prim["indices"], index.reshape(-1, 1))
            glb.save(path)


if __name__ == "__main__":
    main()
