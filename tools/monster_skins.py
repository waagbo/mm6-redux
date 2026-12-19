"""Tier skins for the 3D monster models.

MM6 draws each monster once and recolours it with a palette per tier (Goblin, Goblin Shaman, Goblin King).
A model in assets/models was generated from the tier A sprites, so its texture carries the tier A colours.
This reads how every sprite pixel changes colour between tier A and tiers B and C, and applies the same
change to the model's texture. UVs are untouched, so one skin fits the static and the rigged model alike,
unless the rigged model was generated separately: then it gets <name>_rigged_skin_*.jpg of its own.

    python tools/monster_skins.py                 # every monster in MONSTERS
    python tools/monster_skins.py goblin rat

Writes <name>_skin_a.jpg (the texture as embedded), _skin_b.jpg, _skin_c.jpg and monsters.json to assets/models.
"""
import argparse
import csv
import io
import json
import struct
from collections import Counter
from pathlib import Path

import numpy as np
from PIL import Image

# model file stem -> DMONLIST name without the tier letter
MONSTERS = {
    "archer": "Archer", "bat": "Bat", "bloodsucker": "Bloodsucker", "cobra": "Cobra",
    "goblin": "Goblin", "mage": "PeasantM2", "peasant_female": "PeasantF1", "peasant_male": "PeasantM1",
    "rat": "Rat", "spider": "Spider", "lizardman": "LizardArch", "hermit": "PeasantM3", "cutpurse": "PeasantF3",
    "druid": "Druidess", "dragon": "DragonCover", "drake": "DragonFly",
}
GRID = 52          # lookup table points per channel
SOFT = 6.0         # colour distance, in 8-bit units, over which neighbouring palette entries blend


def glb_texture(path):
    """The first image embedded in a .glb, as bytes."""
    data = path.read_bytes()
    n = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + n])
    view = doc["bufferViews"][doc["images"][0]["bufferView"]]
    start = 20 + n + 8 + view.get("byteOffset", 0)
    return data[start:start + view["byteLength"]]


def tiers(extracted, base):
    """[(dmonlist name, display name, palette id, sprite scale, height, radius)] for tiers A, B, C."""
    tables = extracted / "tables"
    monlist = {m["name"].lower(): m for m in json.loads((tables / "dmonlist.json").read_text())}
    stand = {}
    for f in json.loads((tables / "dsft.json").read_text()):
        stand.setdefault(f["group"].lower(), f)
    shown = {}
    for r in csv.reader(open(tables / "monsters.csv", encoding="latin-1")):
        if r and r[0].isdigit():
            shown[r[1].lower()] = (int(r[0]), r[2])
    out = []
    for t in "ABC":
        m = monlist[(base + t).lower()]
        f = stand[m["actStand"].lower()]
        num, name = shown[(base + t).lower()]
        out.append(dict(tier=t, id=num, monster=base + t, name=name, palette=f["palette"], sprite=f["sprite"].lower(),
                        spriteScale=round(f["scale"], 3), height=m["height"], radius=m["radius"],
                        attackSeconds=stand[m["actAttack"].lower()]["totalTime"] / 16,    # a DSFT tick is 1/16 s
                        deathSeconds=stand[m["actDie"].lower()]["totalTime"] / 16,
                        flinchSeconds=stand[m["actStun"].lower()]["totalTime"] / 16,
                        fidgetSeconds=stand[m["actFidget"].lower()]["totalTime"] / 16))
    return out


def colour_pairs(sprites, index, pal_a, pal_b):
    """Sprite colour under palette A -> (colour under palette B, pixel count), over every frame drawn with both."""
    def frame(name, pal):
        p = sprites / f"{name}.png" if index[name]["palette"] == pal else sprites / "recolored" / f"{name}.p{pal:03d}.png"
        return np.asarray(Image.open(p).convert("RGBA")).reshape(-1, 4).astype(np.uint64)

    seen = Counter()
    for name, info in index.items():
        used = info.get("used_palettes", [])
        if pal_a not in used or pal_b not in used:
            continue
        a, b = frame(name, pal_a), frame(name, pal_b)
        keep = a[:, 3] > 0
        key = (a[keep, 0] << 40 | a[keep, 1] << 32 | a[keep, 2] << 24 | b[keep, 0] << 16 | b[keep, 1] << 8 | b[keep, 2])
        for k, c in zip(*np.unique(key, return_counts=True)):
            seen[int(k)] += int(c)
    best = {}
    for k, c in seen.items():                     # two palette slots can share a tier A colour: keep the commoner
        a = k >> 24
        if a not in best or c > best[a][1]:
            best[a] = (k & 0xFFFFFF, c)
    unpack = lambda v: [(v >> 16) & 255, (v >> 8) & 255, v & 255]
    src = np.array([unpack(a) for a in best], np.float32)
    dst = np.array([unpack(b) for b, _ in best.values()], np.float32)
    cnt = np.array([c for _, c in best.values()], np.float32)
    return src, dst, cnt


def recolour(tex, src, dst, cnt):
    """Shift every texel by the shift of the palette colours nearest to it."""
    axis = np.linspace(0, 255, GRID, dtype=np.float32)
    grid = np.stack(np.meshgrid(axis, axis, axis, indexing="ij"), -1).reshape(-1, 3)
    shift = np.empty_like(grid)
    for i in range(0, len(grid), 8192):
        d2 = ((grid[i:i + 8192, None, :] - src[None]) ** 2).sum(-1)
        w = cnt[None] ** 0.25 / (d2 + SOFT ** 2) ** 2
        shift[i:i + 8192] = (w[..., None] * (dst - src)[None]).sum(1) / w.sum(1, keepdims=True)
    shift = shift.reshape(GRID, GRID, GRID, 3)

    px = np.asarray(tex, np.float32)
    f = px * ((GRID - 1) / 255.0)
    i0 = np.clip(np.floor(f).astype(np.int32), 0, GRID - 2)
    t = f - i0
    out = np.zeros_like(px)
    for dr in (0, 1):
        for dg in (0, 1):
            for db in (0, 1):
                w = (t[..., 0] if dr else 1 - t[..., 0]) * (t[..., 1] if dg else 1 - t[..., 1]) * (t[..., 2] if db else 1 - t[..., 2])
                out += w[..., None] * shift[i0[..., 0] + dr, i0[..., 1] + dg, i0[..., 2] + db]
    return Image.fromarray(np.clip(px + out, 0, 255).astype(np.uint8), "RGB")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="*", default=list(MONSTERS))
    ap.add_argument("--extracted", type=Path, default=Path("extracted"))
    ap.add_argument("--models", type=Path, default=Path("assets/models"))
    a = ap.parse_args()
    sprites = a.extracted / "sprites"
    index = json.loads((sprites / "index.json").read_text())
    manifest_path = a.models / "monsters.json"
    manifest = json.loads(manifest_path.read_text()) if manifest_path.exists() else {}
    for name in a.names:
        info = tiers(a.extracted, MONSTERS[name])
        # a model that had to be regenerated in a T-pose for rigging has its own texture, so its own skins
        sources = {"skin": a.models / f"{name}.glb"}
        rigged = a.models / f"{name}_rigged.glb"
        if rigged.exists() and glb_texture(rigged) != glb_texture(sources["skin"]):
            sources["riggedSkin"] = rigged
        for key, source in sources.items():
            stem = name + ("_rigged" if key == "riggedSkin" else "") + "_skin_"
            raw = glb_texture(source)
            (a.models / f"{stem}a.jpg").write_bytes(raw)
            tex = Image.open(io.BytesIO(raw)).convert("RGB")
            for t in info[1:]:
                src, dst, cnt = colour_pairs(sprites, index, info[0]["palette"], t["palette"])
                recolour(tex, src, dst, cnt).save(a.models / f"{stem}{t['tier'].lower()}.jpg", quality=93, subsampling=0)
                print(f"{source.name} {t['tier']} {t['name']}: {len(src)} palette colours")
            for t in info:
                t[key] = f"{stem}{t['tier'].lower()}.jpg"
        files = {k: f"{name}_{k}.glb" for k in ("rigged", "walking", "running", "attack", "flinch", "fidget", "death") if (a.models / f"{name}_{k}.glb").exists()}
        manifest[name] = dict(model=f"{name}.glb", **files, tiers=info)
    manifest_path.write_text(json.dumps(manifest, indent=1) + "\n")


if __name__ == "__main__":
    main()
