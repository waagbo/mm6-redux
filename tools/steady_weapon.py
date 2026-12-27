"""Keep a held weapon out of the body in the walk and run clips of an auto-rigged humanoid.

After fix_rig.py the weapon follows the hand rigidly, but the clips swing the arm as if the hand were empty,
so a sword sweeps through the legs and a staff hits the back. For each clip this measures how deep the weapon
goes into the body over the cycle, and if it does, holds the weapon arm near the model's rest pose, which is
how the sprite carries the weapon, keeping a little of the original swing. Where the moving legs would still
hit it there, the upper arm is lifted out from the body a step at a time, and failing that the arm is held
near a pose of the cycle instead: the one that keeps the weapon clear with the most swing left. Only the rotation keys of that arm are rewritten, in place; the clip is marked so a second run skips it.

An attack cannot be held still: the arm's motion is the attack. With --bend the motion is kept and only turned
aside over the keys where the weapon would enter the body, by a turn of the upper arm (out sideways, up
forwards) or of the wrist, eased in and out around those keys. The turn is the one of a fixed set that leaves
the weapon inside the body at the fewest keys, tried up to three times in a row; a turn that does not improve
on what is there is not applied.

    python tools/fix_rig.py mage goblin archer
    python tools/steady_weapon.py mage goblin archer      # patches <name>_walking.glb and _running.glb
    python tools/steady_weapon.py mage goblin archer --clips attack --bend
"""
import argparse
from pathlib import Path

import numpy as np

from fix_rig import Glb, plan

REST_SWING = (0.25, 0.1, 0.0)        # shares of the original arm swing to try around the rest pose, most first
LIFT = (10, 20, 30, 40)              # degrees to lift the upper arm out sideways from the rest pose, least first
LIFT_SWING = 0.1
BEND_ARM = ((15, 0), (30, 0), (45, 0), (0, 15), (0, 30), (0, 45), (15, 15), (30, 30), (45, 45))   # degrees out, forward
BEND_WRIST = (20, 40, 60)            # degrees about each axis of the hand
BEND_SHARES = (0.25, 0.5, 0.75, 1.0)
SWING = (0.6, 0.4, 0.25, 0.1, 0.0)   # the same around a pose of the cycle, when the rest pose does not clear
ALLOWED = 0.004                       # of the character's height: penetration that is not worth correcting
BODY_POINTS, WEAPON_POINTS = 5000, 160
ARM_SHARE = 0.25                      # arm weight above which a vertex moves with the arm, so is not "the body"


def matrix(t, q, s=None):
    """4x4 matrices from translations (..., 3), xyzw quaternions (..., 4) and optional scales (..., 3)."""
    x, y, z, w = np.moveaxis(q / np.linalg.norm(q, axis=-1, keepdims=True), -1, 0)
    m = np.zeros(q.shape[:-1] + (4, 4))
    m[..., 0, 0], m[..., 0, 1], m[..., 0, 2] = 1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)
    m[..., 1, 0], m[..., 1, 1], m[..., 1, 2] = 2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)
    m[..., 2, 0], m[..., 2, 1], m[..., 2, 2] = 2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)
    if s is not None:
        m[..., :3, :3] *= s[..., None, :]
    m[..., :3, 3], m[..., 3, 3] = t, 1
    return m


def turn(axis, angle):
    """Quaternions for a turn of angle about each axis (..., 3)."""
    return np.concatenate([axis * np.sin(angle / 2), np.full(axis.shape[:-1] + (1,), np.cos(angle / 2))], -1)


def times(a, b):
    """Quaternion product: b first, then a."""
    ax, ay, az, aw = np.moveaxis(a, -1, 0)
    bx, by, bz, bw = np.moveaxis(b, -1, 0)
    return np.stack([aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx,
                     aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz], -1)


def slerp(a, b, share):
    """From quaternions a towards b by share (0 gives a, 1 gives b), the short way round."""
    dot = (a * b).sum(-1, keepdims=True)
    b = np.where(dot < 0, -b, b)
    angle = np.arccos(np.clip(np.abs(dot), 0, 1))
    near = angle < 1e-4
    sin = np.where(near, 1, np.sin(angle))
    out = np.where(near, a + share * (b - a), (np.sin((1 - share) * angle) * a + np.sin(share * angle) * b) / sin)
    return out / np.linalg.norm(out, axis=-1, keepdims=True)


class Clip:
    """One animation, sampled at its rotation keys: per-key local translation and rotation of every node."""

    def __init__(self, glb, animation):
        nodes = glb.doc["nodes"]
        assert not any("matrix" in n for n in nodes), "nodes given as matrices are not handled"
        self.above = {c: i for i, n in enumerate(nodes) for c in n.get("children", [])}
        depth = lambda i: 0 if i not in self.above else 1 + depth(self.above[i])
        self.order = sorted(range(len(nodes)), key=depth)
        self.rest = np.array([n.get("rotation", [0, 0, 0, 1]) for n in nodes], float)
        self.scale = np.array([n.get("scale", [1, 1, 1]) for n in nodes], float)
        rotations = [c for c in animation["channels"] if c["target"]["path"] == "rotation"]
        inputs = {animation["samplers"][c["sampler"]]["input"] for c in rotations}
        assert len(inputs) == 1, "rotation channels with different key times are not handled"
        self.times = glb.get(inputs.pop()).ravel()
        self.q = np.tile(self.rest, (len(self.times), 1, 1))
        self.t = np.tile(np.array([n.get("translation", [0, 0, 0]) for n in nodes], float), (len(self.times), 1, 1))
        self.sizes = None                        # every node's scale at every key, in a clip that changes any
        self.output = {}                         # node -> accessor holding its rotation keys
        for c in animation["channels"]:
            sampler, node, path = animation["samplers"][c["sampler"]], c["target"]["node"], c["target"]["path"]
            assert sampler.get("interpolation", "LINEAR") == "LINEAR"
            values = glb.get(sampler["output"]).astype(float)
            if path == "rotation":
                self.q[:, node], self.output[node] = values, sampler["output"]
            elif path == "translation":
                at = glb.get(sampler["input"]).ravel()
                self.t[:, node] = np.stack([np.interp(self.times, at, values[:, k]) for k in range(3)], axis=1)
            elif path == "scale":
                if self.sizes is None:
                    self.sizes = np.tile(self.scale, (len(self.times), 1, 1))
                at = glb.get(sampler["input"]).ravel()
                self.sizes[:, node] = np.stack([np.interp(self.times, at, values[:, k]) for k in range(3)], axis=1)
            else:
                raise AssertionError(f"{path} channels are not handled")

    def world(self):
        """World matrix of every node at every key: (keys, nodes, 4, 4)."""
        local = matrix(self.t, self.q, np.broadcast_to(self.scale if self.sizes is None else self.sizes, self.t.shape))
        out = np.empty_like(local)
        for i in self.order:
            out[:, i] = out[:, self.above[i]] @ local[:, i] if i in self.above else local[:, i]
        return out


def steady(glb, clip, side, hand, chain, weapon, height, rng, measure=False, bend=False):
    """New rotation keys for the weapon arm, or None if the weapon already stays clear. Also a report line.
    With measure, nothing is corrected: the line only says how deep the weapon goes. With bend, the arm's
    motion is turned aside where the weapon would hit, instead of being held."""
    skin = glb.doc["skins"][0]
    node = skin["joints"]
    names = [glb.doc["nodes"][n].get("name", "").split(":")[-1] for n in node]
    inverse = glb.get(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
    world = clip.world()
    pose = world[:, node] @ inverse                                   # (keys, joints, 4, 4)

    pos, normal = glb.attr("POSITION").astype(float), glb.attr("NORMAL").astype(float)
    joints, weights = glb.attr("JOINTS_0").astype(int), glb.attr("WEIGHTS_0").astype(float)
    body = np.flatnonzero(~weapon & ((weights * np.isin(joints, chain)).sum(1) <= ARM_SHARE))
    body = rng.choice(body, min(BODY_POINTS, len(body)), replace=False)
    blend = (pose[:, joints[body]] * weights[body][None, :, :, None, None]).sum(2)     # (keys, points, 4, 4)
    surface = np.einsum("kpij,pj->kpi", blend[..., :3, :3], pos[body]) + blend[..., :3, 3]
    outward = np.einsum("kpij,pj->kpi", blend[..., :3, :3], normal[body])
    outward /= np.linalg.norm(outward, axis=-1, keepdims=True)

    blade = np.flatnonzero(weapon)
    blade = pos[rng.choice(blade, min(WEAPON_POINTS, len(blade)), replace=False)]
    blade = np.einsum("ij,pj->pi", inverse[hand][:3, :3], blade) + inverse[hand][:3, 3]   # in the hand's frame

    arm = sorted((node[j] for j in chain if node[j] in clip.output and node[j] != node[hand] or j == hand),
                 key=clip.order.index)
    arm = arm[:arm.index(node[hand]) + 1]                             # shoulder .. hand, not the finger end
    assert names[node.index(arm[1])] == side + "Arm"
    assert all(clip.above[b] == a for a, b in zip(arm, arm[1:])), "the arm is not one chain of joints"
    root = world[:, clip.above[arm[0]]]

    def clearance(q):
        """How far the weapon stays from the body at each key with arm rotations q (keys, arm joints, 4):
        negative where it is inside."""
        m = root
        for k, n in enumerate(arm):
            m = m @ matrix(clip.t[:, n], q[:, k], np.broadcast_to(clip.scale[n], clip.t[:, n].shape))
        at = np.einsum("kij,pj->kpi", m[:, :3, :3], blade) + m[:, None, :3, 3]
        square = (at ** 2).sum(-1)[:, :, None] + (surface ** 2).sum(-1)[:, None, :] - 2 * at @ surface.transpose(0, 2, 1)
        nearest = square.argmin(-1)
        pick = np.arange(len(at))[:, None]
        along = ((at - surface[pick, nearest]) * outward[pick, nearest]).sum(-1)
        gap = np.where(along < 0, along, np.sqrt(np.maximum(square.min(-1), 0)))
        return gap.min(1)

    original = clip.q[:, arm]
    gap = clearance(original)
    before = max(0.0, -gap.min())
    if before <= ALLOWED * height:
        return None, f"{side.lower()} weapon stays clear ({before / height:.1%} of height)"
    inside0 = (gap < -ALLOWED * height).sum()
    if measure:
        return None, (f"{side.lower()} weapon goes {before / height:.1%} of height into the body, deepest at key "
                      f"{int(gap.argmin())} of {len(gap)}; inside at {int((gap < -ALLOWED * height).sum())} keys; "
                      f"percent of height by key: {' '.join(str(int(round(max(0, -g) / height * 100))) for g in gap)}")
    rest = [("rest", clip.rest[arm])]
    keys = [(f"key {k}", original[k]) for k in range(len(original))]
    # lifting the upper arm sideways: a turn about the character's forward axis, given in the shoulder's frame
    bind = np.linalg.inv(inverse)
    across = bind[names.index("LeftArm"), :3, 3] - bind[names.index("RightArm"), :3, 3]
    across /= np.linalg.norm(across)
    forward = np.cross(across, [0, 1, 0])
    frame = bind[node.index(arm[0]), :3, :3]
    frame = (frame / np.linalg.norm(frame, axis=0)).T
    forward, across = frame @ forward, frame @ across
    if bend:
        out = 1 if side == "Left" else -1
        turns = [(f"upper arm {a} degrees out, {b} forward", 1, a + b,
                  times(turn(forward, np.radians(out * a)), turn(-across, np.radians(b)))) for a, b in BEND_ARM]
        turns += [(f"wrist {d} degrees about {'-+'[sign > 0]}{'xyz'[axis]}", len(arm) - 1, d,
                   turn(sign * np.eye(3)[axis], np.radians(d))) for axis in range(3) for sign in (1, -1) for d in BEND_WRIST]

        def turned(q, joint, by, share):
            """Arm rotations q with one joint turned by `by`, as far as share (per key) says."""
            target = times(np.broadcast_to(by, q[:, joint].shape), q[:, joint]) if joint == 1 else \
                times(q[:, joint], np.broadcast_to(by, q[:, joint].shape))
            out = q.copy()
            out[:, joint] = slerp(q[:, joint], target, share)
            return out

        def judge(q):
            gap = clearance(q)
            return int((gap < -ALLOWED * height).sum()), max(0.0, -gap.min())

        q, done = original, []
        wide = max(2, len(q) // 15)                         # ease in and out over this many keys
        ends = np.clip(np.minimum(np.arange(len(q)), np.arange(len(q))[::-1]) / wide, 0, 1)   # the clip's own ends stay
        for _ in range(3):
            gap = clearance(q)
            inside = gap < -ALLOWED * height
            if not inside.any():
                break
            best = (judge(q), None, q)
            for label, joint, degrees, by in turns:
                need = np.full(len(q), np.inf)
                for share in BEND_SHARES[::-1]:
                    clear = clearance(turned(q, joint, by, share)) >= -ALLOWED * height
                    need[clear] = share
                need = np.where(inside, np.where(np.isinf(need), 1.0, need), 0.0)
                padded = np.pad(need, wide, mode="edge")
                spread = np.max([padded[k:k + len(need)] for k in range(2 * wide + 1)], axis=0)
                padded = np.pad(spread, wide, mode="edge")
                eased = np.mean([padded[k:k + len(need)] for k in range(2 * wide + 1)], axis=0)
                tried = turned(q, joint, by, (np.maximum(eased, need) * ends)[:, None])
                score = judge(tried)
                if score < best[0]:
                    best = (score, label, tried)
            if best[1] is None:
                break
            q = best[2]
            done.append(best[1])
        if not done:
            return None, (f"{side.lower()} weapon goes {before / height:.1%} of height into the body at {int(inside0)} keys; "
                          f"no turn of the arm or wrist improves it, left as it is")
        left, after = judge(q)
        note = (f"{side.lower()} weapon went {before / height:.1%} of height into the body at {int(inside0)} keys; "
                f"swing turned aside ({'; then '.join(done)}), now {after / height:.1%} at {left} keys")
        return dict(zip(arm, np.moveaxis(q, 1, 0))), note
    lifted = []
    for degrees in LIFT:
        hold = clip.rest[arm].copy()
        hold[1] = times(turn(forward, np.radians(degrees if side == "Left" else -degrees)), hold[1])
        lifted.append((LIFT_SWING, [(f"rest with the arm lifted {degrees} degrees", hold)]))
    best = None
    for share, holds in [(share, rest) for share in REST_SWING] + lifted + [(share, keys) for share in SWING]:
        for label, hold in holds:
            q = slerp(np.broadcast_to(hold, original.shape), original, share)
            gap = clearance(q)
            score = (min(gap.min(), -ALLOWED * height), gap.mean())    # first no deeper than allowed, then roomiest
            if best is None or score > best[0]:
                best = (score, share, label, q, max(0.0, -gap.min()))
        if best[4] <= ALLOWED * height:
            break
    _, share, label, q, after = best
    note = (f"{side.lower()} weapon went {before / height:.1%} of height into the body; arm held at {label} "
            f"with {share:.0%} of its swing, now {after / height:.1%}")
    return dict(zip(arm, np.moveaxis(q, 1, 0))), note


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="+")
    ap.add_argument("--models", type=Path, default=Path("assets/models"))
    ap.add_argument("--clips", nargs="+", default=["walking", "running"])
    ap.add_argument("--measure", action="store_true", help="only report how deep the weapon goes; change nothing")
    ap.add_argument("--bend", action="store_true", help="turn the swing aside where it hits, instead of holding the arm")
    a = ap.parse_args()
    for name in a.names:
        for kind in a.clips:
            path = a.models / f"{name}_{kind}.glb"
            if not path.exists():
                continue
            glb = Glb(path)
            animation = glb.doc["animations"][0]
            if animation.get("extras", {}).get("steadied") and not a.measure:
                print(path.name, "| already steadied, skipped")
                continue
            pos = glb.attr("POSITION")
            height = float(pos[:, 1].max() - pos[:, 1].min())
            done = {}
            for side, (hand, chain, weapon) in plan(glb)[3].items():
                keys, note = steady(glb, Clip(glb, animation), side, hand, chain, weapon, height,
                                    np.random.default_rng(0), a.measure, a.bend)
                print(path.name, "|", note)
                if keys:
                    clip = Clip(glb, animation)
                    for node, q in keys.items():
                        glb.put(clip.output[node], q)
                    done[side] = note
            if done:
                animation.setdefault("extras", {})["steadied"] = done
                glb.save(path)


if __name__ == "__main__":
    main()
