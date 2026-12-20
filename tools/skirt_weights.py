"""Let a long skirt hang from the hips of an auto-rigged humanoid instead of being dragged by her legs.

The rigging service binds a long skirt like a pair of trousers, each half to the thigh and shin beside it, so with
every stride the hem is pulled along by one foot and the skirt parts into two legs, worst in the run. This gives the
skirt weights that depend only on where a point lies, so they change smoothly over the cloth and points that
coincide keep the same weights (nothing tears):

- from the hip joints down to the hem the hips give way to the thighs, which hold --legs of the hem, so the skirt
  hangs from the hips and its lower part swings a little with the stride (never with the shins: it does not fold
  where a knee bends);
- that thigh share is parted between the left and the right thigh by a smooth step across the body, half and half
  in the middle, so the front and the back stay whole where the legs part;
- above the hip joints the new weights fade into the rigged ones up to the hips bone.

The legs the generator built inside the skirt take the skirt's weights too, so they stay inside it; from a little
above the hem down, what shows of them under it (ankles and shoes) changes back to their own weights. So a foot that
steps forward comes out from under the hem with a longer ankle.

A run kicks the heels up behind and through the back of a long skirt: --stride draws the knees and hip joints of the
given clips towards their rest (straight legs), keeping that share of how far they bend, so the feet stay under it.
A walk does it too, more gently, and shorter steps suit a long skirt. What still shows of a running heel behind the
hem is covered by a larger --legs for that clip: its hem then follows the thighs further. For the peasant woman:
walking --stride 0.3 0.8, running --stride 0.2 0.675 and --legs 0.75. Then look at the side rows again.

The thighs' rest need not be upright (an auto-rig can put the knee joints in front of the knees), and a clip
that stands still holds them nearer upright than their rest, which swings the skirt's thigh share back off the
hips: give such a clip a smaller --legs with --clips (each clip file wears its own weights), after the first run.

A death that kneels sinks a skirt that hangs from the hips into the ground: give that clip the rig's own weights
back (--own, the rigging service's rigged file), which fold the skirt along the shins, and if she lands with her
heels in the air, straighten the legs from where she lies down (--stride 0 0 --after).

Only the joint and weight buffers are rewritten, in place, in the rigged file and every clip, and with --stride the
rotation keys of those leg bones; each file is marked and left alone on a second run. A clip made later with
add_clip.py takes its weights from the rigged file.

    python tools/skirt_weights.py peasant_female                                   # the rigged file and its clips
    python tools/skirt_weights.py peasant_female --stride 0.2 0.675 --clips running  # knees keep 0.2, hips 0.675
    python tools/skirt_weights.py peasant_female --legs 0.75 --clips running        # hem follows the run's strides
    python tools/skirt_weights.py peasant_female --legs 0 --clips fidget            # that clip's skirt: hips only
    python tools/skirt_weights.py peasant_female --own dl/rigged.glb --clips death   # kneels on the skirt
    python tools/skirt_weights.py peasant_female --stride 0 0 --after 0.55 0.8 --clips death  # lies with legs flat
    python tools/skirt_weights.py peasant_female --report                          # says what it would change

For a skirt or robe that closes around the legs. A cloak that hangs open at the front is cloth_weights.py's.
Look at the side and back rows of the walking and running sheets before and after.
"""
import argparse
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from fix_rig import Glb  # noqa: E402
from steady_weapon import Clip, slerp  # noqa: E402

LEGS = 0.5          # share of the hem's weight that the thighs hold
ACROSS = 0.1        # of the height: how wide the step from the left thigh to the right is, across the body
LEG_RADIUS = 0.035  # of the height: how far from the vertical through a foot joint the ankle's surface lies, at most
CLEAR = 0.1         # of the height: what lies further than this from both ankles, under the hips, is skirt
STUB = 0.08         # of the height: over how much of a leg above the hem it changes from its own weights to the skirt's
CLIPS = ("rigged", "walking", "running", "attack", "flinch", "fidget", "death")


def plan(glb, legs=LEGS, across=ACROSS, base=None):
    """New (joints, weights), the mask of vertices given the skirt's weights, and the hem's height.  With base, the
    (legs, across) the file's weights were already given, only the change from those to these."""
    names, rest, _ = glb.joints()
    short = [n.split(":")[-1] for n in names]
    at = {n: i for i, n in enumerate(short)}
    pos = glb.attr("POSITION").astype(float)
    joints = glb.attr("JOINTS_0").astype(int)
    weights = glb.attr("WEIGHTS_0").astype(float)
    height = pos[:, 1].max() - pos[:, 1].min()
    hip = rest[at["Hips"]][1]
    joint = (rest[at["LeftUpLeg"]][1] + rest[at["RightUpLeg"]][1]) / 2
    middle = (rest[at["LeftUpLeg"]][0] + rest[at["RightUpLeg"]][0]) / 2
    feet = [at[s + b] for s in ("Left", "Right") for b in ("Foot", "ToeBase", "Toe_End")]
    shoe = (weights * np.isin(joints, feet)).sum(1) >= 0.5
    # under the skirt each leg ends in an upright ankle over its foot joint
    side = np.where(pos[:, 0] > middle, 0, 1)
    ankle = np.array([rest[at["LeftFoot"]][[0, 2]], rest[at["RightFoot"]][[0, 2]]])
    off = np.linalg.norm(pos[:, [0, 2]] - ankle[side], axis=1)
    # the hem: the lowest point clear of the ankles that is not shoe
    hem = pos[(off > CLEAR * height) & ~shoe & (pos[:, 1] < joint), 1].min()
    leg = (off < LEG_RADIUS * height) & (pos[:, 1] < hem + STUB * height)

    count = len(short)
    full = np.zeros((len(pos), count))
    np.add.at(full, (np.arange(len(pos))[:, None].repeat(4, 1), joints), weights)
    t = np.clip((joint - pos[:, 1]) / (joint - hem), 0, 1)

    def skirt(legs, across):
        share = legs * t * t * (3 - 2 * t)
        left = 0.5 + 0.5 * np.tanh((pos[:, 0] - middle) / (across * height / 2))
        new = np.zeros_like(full)
        new[:, at["Hips"]] = 1 - share
        new[:, at["LeftUpLeg"]] = share * left
        new[:, at["RightUpLeg"]] = share * (1 - left)
        return new

    # how much of the skirt's weights a point takes: all of them from the hip joints down to the hem, fading into
    # its own above the joints; the legs inside the skirt too, so that they stay inside it, down to a little above
    # the hem, from where what shows of them under it takes its own again
    u = np.clip((hip - pos[:, 1]) / (hip - joint), 0, 1)
    v = np.clip((pos[:, 1] - hem) / (STUB * height), 0, 1)
    take = u * np.where(leg, v * v * (3 - 2 * v), 1.0) * ~shoe
    if base is None:
        blend = full * (1 - take[:, None]) + skirt(legs, across) * take[:, None]
    else:
        # the weights already hang the skirt as `base` = (legs, across) did: move the difference only
        blend = np.clip(full + (skirt(legs, across) - skirt(*base)) * take[:, None], 0, None)
    order = np.argsort(-blend, axis=1)[:, :4]
    top4 = np.take_along_axis(blend, order, 1)
    top4 /= top4.sum(1, keepdims=True)
    return order, top4, take, hem, leg


def stride(glb, keep, after=None):
    """Draw the knees and hip joints of the file's clip towards their rest: keep = (knees, hips). With after =
    (from, to), shares of the clip, only from `from` on, eased in until `to`."""
    nodes = glb.doc["nodes"]
    anim = glb.doc["animations"][0]
    clip = Clip(glb, dict(anim, channels=[c for c in anim["channels"] if c["target"]["path"] != "scale"]))
    ease = np.ones((len(clip.times), 1))
    if after:
        e = np.clip((clip.times / clip.times[-1] - after[0]) / (after[1] - after[0]), 0, 1)
        ease = (e * e * (3 - 2 * e))[:, None]
    for bone, share in (("Leg", keep[0]), ("UpLeg", keep[1])):
        for side in ("Left", "Right"):
            n = next(i for i, node in enumerate(nodes) if node.get("name", "").split(":")[-1] == side + bone)
            if n in clip.output:
                q = clip.q[:, n].astype(float)
                rest = np.broadcast_to(clip.rest[n] / np.linalg.norm(clip.rest[n]), q.shape)
                glb.put(clip.output[n], slerp(q, rest, ease * (1 - share)).astype(np.float32))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="+")
    ap.add_argument("--models", type=Path, default=Path("assets/models"))
    ap.add_argument("--legs", type=float, default=LEGS, help="share of the hem's weight that the thighs hold")
    ap.add_argument("--across", type=float, default=ACROSS, help="width of the step from one thigh to the other, of the height")
    ap.add_argument("--stride", type=float, nargs=2, metavar=("KNEES", "HIPS"),
                    help="only draw the knees and hip joints of --clips towards straight legs, keeping these shares")
    ap.add_argument("--clips", nargs="+",
                    help="the clips --stride changes (default: running), or that are given other --legs than the rest")
    ap.add_argument("--after", type=float, nargs=2, metavar=("FROM", "TO"),
                    help="with --stride: only from this share of the clip on, fully from TO (legs that lie down)")
    ap.add_argument("--own", type=Path, metavar="RIGGED",
                    help="give --clips back the weights of this file: the rigging service's own rigged file")
    ap.add_argument("--report", action="store_true")
    a = ap.parse_args()
    for name in a.names:
        if a.stride:
            for clip in a.clips or ["running"]:
                path = a.models / f"{name}_{clip}.glb"
                glb = Glb(path)
                extras = glb.doc["animations"][0].setdefault("extras", {})
                if extras.get("stride"):
                    print("  ", path.name, "stride done before, skipped")
                    continue
                if not a.report:
                    stride(glb, a.stride, a.after)
                    extras["stride"] = a.stride + (a.after or [])
                    glb.save(path)
                print("  ", path.name, f"knees keep {a.stride[0]}, hip joints {a.stride[1]} of their bend")
            continue
        if a.own:
            own = Glb(a.own)
            for clip in a.clips or []:
                path = a.models / f"{name}_{clip}.glb"
                glb = Glb(path)
                assert np.array_equal(glb.attr("POSITION"), own.attr("POSITION")), f"{path.name}: mesh differs from {a.own}"
                if not a.report:
                    glb.put(glb.prim["attributes"]["JOINTS_0"], own.attr("JOINTS_0"))
                    glb.put(glb.prim["attributes"]["WEIGHTS_0"], own.attr("WEIGHTS_0"))
                    glb.doc.setdefault("asset", {}).setdefault("extras", {})["skirt_weights"] = "own"
                    glb.save(path)
                print("  ", path.name, "has the rig's own weights again")
            continue
        rigged = Glb(a.models / f"{name}_rigged.glb")
        base = rigged.doc.get("asset", {}).get("extras", {}).get("skirt_weights")
        if base and not a.clips:
            print(f"{name}: done before; start again from the files as the rig and add_clip.py wrote them, "
                  "or name --clips to give other --legs")
            continue
        if a.clips and not base:
            sys.exit(f"{name}: give the rigged file and all clips the skirt's weights first, without --clips")
        joints, weights, take, hem, leg = plan(rigged, a.legs, a.across, base)
        print(f"{name}: hem at {hem:.3f} of a height of {np.ptp(rigged.attr('POSITION')[:, 1]):.3f}; "
              f"{int((take > 0.5).sum())} vertices take the skirt's weights, {int(leg.sum())} are ankle near the hem")
        if a.report:
            continue
        kind = rigged.doc["accessors"][rigged.prim["attributes"]["JOINTS_0"]]["componentType"]
        mark = [round(a.legs, 4), round(a.across, 4)]
        for clip in a.clips or CLIPS:
            path = a.models / f"{name}_{clip}.glb"
            if not path.exists():
                continue
            glb = Glb(path)
            extras = glb.doc.setdefault("asset", {}).setdefault("extras", {})
            if extras.get("skirt_weights") == mark or (extras.get("skirt_weights") and not a.clips):
                print("  ", path.name, "already done, skipped")
                continue
            extras["skirt_weights"] = mark
            assert np.array_equal(glb.attr("POSITION"), rigged.attr("POSITION")), f"{path.name}: mesh differs from the rigged file"
            glb.put(glb.prim["attributes"]["JOINTS_0"], joints.astype({5121: "u1", 5123: "u2"}[kind]))
            glb.put(glb.prim["attributes"]["WEIGHTS_0"], weights)
            glb.save(path)
            print("  ", path.name)


if __name__ == "__main__":
    main()
