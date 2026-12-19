"""Four reference pictures of one sprite frame for the 3D generator: front, front 3/4, side, back.

    python ref_views.py dru1wkb <scratch>/druid_views --name druid

Run from the repository root. The frame is the sprite name without its direction digit (gobsta, dru1wkb,
shp). All four are drawn at one scale on 1024 px squares, standing on the same line, with the colours
bled outwards under the transparent edge so no dark fringe is baked into the texture. Also writes
<name>_views.png, the four side by side on grey: look at it before spending credits.
"""
import argparse
from pathlib import Path

import sys

import numpy as np
from PIL import Image

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).parent))
from sprites import Tables

VIEWS = {0: "front", 1: "front34", 2: "side", 4: "back"}


def bleed(im, rounds=12):
    a = np.array(im).astype(np.float32)
    rgb, solid = a[..., :3] * (a[..., 3:] > 0), (a[..., 3:] > 0).astype(np.float32)
    for _ in range(rounds):
        total, count = np.zeros_like(rgb), np.zeros_like(solid)
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                total += np.roll(np.roll(rgb, dy, 0), dx, 1)
                count += np.roll(np.roll(solid, dy, 0), dx, 1)
        new = (solid == 0) & (count > 0)
        rgb = np.where(new, total / np.maximum(count, 1), rgb)
        solid = np.where(new, 1, solid)
    return Image.fromarray(np.dstack([rgb, a[..., 3]]).clip(0, 255).astype(np.uint8), "RGBA")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("frame")
    ap.add_argument("out", type=Path)
    ap.add_argument("--name")
    ap.add_argument("--palette", type=int, help="draw in this palette (default: the frame's first, tier A's)")
    ap.add_argument("--extracted", type=Path, default=Path("extracted"))
    a = ap.parse_args()
    name = a.name or a.frame
    tables = Tables(a.extracted)
    a.sprites = a.extracted / "sprites"
    palette = a.palette or tables.palette(a.frame)
    missing = [v for v in VIEWS if not (a.sprites / f"{a.frame.lower()}{v}.png").exists()]
    if missing:
        raise SystemExit(f"{a.frame} has no picture for direction {missing}: it is drawn from one side only. "
                         "Use a frame of the stand or walk animation; those are drawn from five sides.")
    pics = {v: tables.picture(a.frame, v, palette) for v in VIEWS}
    print(f"palette {palette}: " + ", ".join(tables.file(a.frame, v, palette).name for v in VIEWS))
    boxes = {v: p.getbbox() for v, p in pics.items()}
    figure = max(max(b[2] - b[0], b[3] - b[1]) for b in boxes.values())
    pad = int(figure * 0.08) + 2
    side = figure + 2 * pad
    a.out.mkdir(parents=True, exist_ok=True)
    strip = Image.new("RGBA", (4 * 400, 400), (90, 90, 110, 255))
    for i, (v, pic) in enumerate(pics.items()):
        b = boxes[v]
        w, h = b[2] - b[0], b[3] - b[1]
        canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
        canvas.paste(pic.crop(b), ((side - w) // 2, side - pad - h))
        big = bleed(canvas).resize((1024, 1024), Image.LANCZOS)
        path = a.out / f"{name}_{VIEWS[v]}.png"
        big.save(path)
        strip.alpha_composite(big.resize((400, 400)), (400 * i, 0))
        print(f"{path}  {path.stat().st_size} bytes")
    strip.convert("RGB").save(a.out / f"{name}_views.png")
    print(f"{a.out / (name + '_views.png')}  figure {figure} px tall or wide in the sprite")


if __name__ == "__main__":
    main()
