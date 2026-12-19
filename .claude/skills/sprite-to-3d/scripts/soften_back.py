"""python soften_back.py <in.glb> <out.glb> [sigma, default 6 pixels]: blur the texture where the surface faces
away from the picture Meshy was given (-Z), where it paints a woven crosshatch instead of the rock's grain.
The side facing +Z, which comes from the sprite, keeps its texture; between them the two are blended."""
import io
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[4] / "tools"))
import numpy as np
from PIL import Image, ImageDraw
from fix_rig import Glb
from bump_maps import blur

FLAT = (False, False)
g = Glb(sys.argv[1])
sigma = float(sys.argv[3]) if len(sys.argv) > 3 else 6.0
doc = g.doc
img_view = doc["images"][0]["bufferView"]
bv = doc["bufferViews"][img_view]
start = bv.get("byteOffset", 0)
assert start + bv["byteLength"] <= len(g.bin) and all(
    v.get("byteOffset", 0) < start for i, v in enumerate(doc["bufferViews"]) if i != img_view), "the picture must come last"
pic = Image.open(io.BytesIO(bytes(g.bin[start:start + bv["byteLength"]]))).convert("RGB")
W, H = pic.size
at = g.prim["attributes"]
pos, uv, idx = g.get(at["POSITION"]), g.get(at["TEXCOORD_0"]), g.get(g.prim["indices"]).reshape(-1, 3)
n = np.cross(pos[idx[:, 1]] - pos[idx[:, 0]], pos[idx[:, 2]] - pos[idx[:, 0]])
n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
away = np.clip(-n[:, 2] * 1.5 + 0.25, 0, 1)            # 1 facing -Z, 0 facing the picture's side
face = Image.new("L", (W, H), 0)
cover = Image.new("L", (W, H), 0)
fd, cd = ImageDraw.Draw(face), ImageDraw.Draw(cover)
for t, a in zip(uv[idx] * [W, H], away):
    pts = [tuple(p) for p in t]
    fd.polygon(pts, fill=int(a * 255), outline=int(a * 255))
    cd.polygon(pts, fill=255, outline=255)
mask = np.asarray(cover, np.float32) / 255
w = np.asarray(face, np.float32) / 255
w = blur(w * mask, 6, FLAT) / np.maximum(blur(mask, 6, FLAT), 1e-4)
rgb = np.asarray(pic, np.float32)
soft = np.stack([blur(rgb[..., c] * mask, sigma, FLAT) for c in range(3)], -1) / np.maximum(blur(mask, sigma, FLAT), 1e-4)[..., None]
out = np.where(mask[..., None] > 0, rgb * (1 - w[..., None]) + soft * w[..., None], rgb)
buf = io.BytesIO()
Image.fromarray(np.clip(out + 0.5, 0, 255).astype(np.uint8)).save(buf, "JPEG", quality=92)
data = buf.getvalue()
g.bin = g.bin[:start] + bytearray(data) + bytearray(-len(data) % 4)
bv["byteLength"] = len(data)
doc["buffers"][0]["byteLength"] = len(g.bin)
g.save(sys.argv[2])
print(sys.argv[2], f"{w[mask > 0].mean():.0%} of the surface softened (mean weight)")
