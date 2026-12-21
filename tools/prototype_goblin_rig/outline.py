"""PROTOTYPE. How close is each clip's outline to the sprite's frames? Front view, intersection over union of the
silhouettes after one fit per rig: the stand sprite's outline is scaled and moved onto the model's rest outline
(height, feet, centre), and that same fit is used for every frame. Walks try every cyclic offset and keep the best.

    python outline.py <models dir> <tag> [clip ...]
"""
import json, os, subprocess, sys, tempfile
from pathlib import Path
import numpy as np
from PIL import Image
sys.path.insert(0, str(Path(".claude/skills/sprite-to-3d/scripts").resolve()))
from sprites import TICK, Tables

BL = "/Applications/Blender.app/Contents/MacOS/Blender"
HERE = Path(__file__).parent
d, tag = Path(sys.argv[1]), sys.argv[2]
clips = sys.argv[3:] or ["walking", "running", "attack", "flinch", "fidget", "death"]
T = Tables()
A = T.acts("Goblin", "a")
ACT = dict(walking="walk", running="walk", attack="attack", flinch="flinch", fidget="fidget", death="die")


def render(glb, shares):
    out = tempfile.mkdtemp(prefix="outline_")
    subprocess.run([BL, "-b", "-P", str(HERE / "outline_render.py"), "--", str(glb), out, json.dumps(shares)],
                   capture_output=True, text=True)
    return [np.array(Image.open(f"{out}/m_{i:02d}.png"))[:, :, 3] > 20 for i in range(len(shares))]


def sprite_mask(frame):
    im = T.picture(frame["sprite"], 0, frame["palette"]).convert("RGBA")
    return np.array(im)[:, :, 3] > 20


def box(m):
    ys, xs = np.nonzero(m)
    return xs.min(), xs.max(), ys.min(), ys.max()


rest = render(d / "goblin_rigged.glb", [0.0])[0]
stand = sprite_mask(A["stand"][0])
rx0, rx1, ry0, ry1 = box(rest)
sx0, sx1, sy0, sy1 = box(stand)
scale = (ry1 - ry0) / (sy1 - sy0)
H, W = rest.shape


def place(m):
    """The sprite mask in the model render's pixels: the stand fit (scale, feet on the rest feet, centres matched)."""
    ys, xs = np.nonzero(m)
    out = np.zeros((H, W), bool)
    cx_s, cx_r = (sx0 + sx1) / 2, (rx0 + rx1) / 2
    X = np.round((xs - cx_s) * scale + cx_r).astype(int)
    Y = np.round((ys - sy1) * scale + ry1).astype(int)
    k = (X >= 0) & (X < W) & (Y >= 0) & (Y < H)
    # splat each sprite pixel as a scale-sized square so the mask stays solid
    r = int(np.ceil(scale / 2))
    for dx in range(-r, r + 1):
        for dy in range(-r, r + 1):
            xx, yy = np.clip(X[k] + dx, 0, W - 1), np.clip(Y[k] + dy, 0, H - 1)
            out[yy, xx] = True
    return out


def iou(a, b):
    return (a & b).sum() / max(1, (a | b).sum())


print(f"stand fit: sprite outline x{scale:.2f}; stand IoU {iou(rest, place(stand)):.3f}")
res = {}
for c in clips:
    frames = list(A[ACT[c]])
    total = sum(f["time"] for f in frames) * TICK
    starts, t = [], 0.0
    for f in frames:
        starts.append(t / total)
        t += f["time"] * TICK
    targets = [place(sprite_mask(f)) for f in frames]
    if c == "death" and A.get("dead"):
        starts.append(1.0)
        targets.append(place(sprite_mask(A["dead"][0])))
    glb = d / f"goblin_{c}.glb"
    if c in ("walking", "running"):
        n = 24
        ms = render(glb, [k / n for k in range(n)])
        best = (-1, 0)
        for off in range(n):
            vals = [iou(ms[(round(s * n) + off) % n], tg) for s, tg in zip(starts, targets)]
            if np.mean(vals) > best[0]:
                best = (float(np.mean(vals)), off, vals)
        res[c] = dict(mean=best[0], frames=[round(v, 3) for v in best[2]], offset=best[1] / n)
    else:
        ms = render(glb, starts)
        vals = [iou(m, tg) for m, tg in zip(ms, targets)]
        res[c] = dict(mean=float(np.mean(vals)), frames=[round(v, 3) for v in vals])
    print(f"OUTLINE {tag} {c:8s} mean IoU {res[c]['mean']:.3f}  per frame {res[c]['frames']}")
Path(f"outline_{tag}.json").write_text(json.dumps(res, indent=1)) if os.environ.get("KEEP") else None
