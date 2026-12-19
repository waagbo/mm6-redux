#!/usr/bin/env python3
"""Put the terrain test's pictures side by side: the game's ground above, the high resolution
ground below, one file per view, and optionally one sheet of chosen views.

    python compare.py <folder of game_*.png and hd_*.png> [--sheet out.png --views shore rim road]
    python compare.py <folder> --zoom rim 0.4 0.6      # a close-up, 3 x, around a point of one view

Writes compare_<view>.png into the folder and prints their paths.  The whole pictures are
too coarse to judge a water's edge or distant ground by: --zoom writes zoom_<view>.png,
the quarter of the picture around the point (x, y as shares of width and height from the
top left), enlarged, game left and high resolution right.
"""
import argparse
from pathlib import Path

from PIL import Image


def pair(folder, view, width=None):
    a = Image.open(folder / f"game_{view}.png").convert("RGB")
    b = Image.open(folder / f"hd_{view}.png").convert("RGB")
    if width:
        size = (width, round(a.height * width / a.width))
        a, b = a.resize(size, Image.LANCZOS), b.resize(size, Image.LANCZOS)
    out = Image.new("RGB", (a.width, a.height + b.height))
    out.paste(a, (0, 0))
    out.paste(b, (0, a.height))
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("folder", type=Path)
    ap.add_argument("--sheet", type=Path, help="also save these views next to each other in one picture")
    ap.add_argument("--views", nargs="*", help="views for the sheet (default: all)")
    ap.add_argument("--zoom", nargs=3, metavar=("VIEW", "X", "Y"), help="also save a 3 x close-up of one view")
    a = ap.parse_args()
    views = sorted(p.stem[5:] for p in a.folder.glob("game_*.png") if (a.folder / f"hd_{p.stem[5:]}.png").exists())
    if not views:
        raise SystemExit(f"no game_*.png with a matching hd_*.png in {a.folder}: the terrain test saves "
                         f"pictures only when it runs in a window (not --headless)")
    for v in views:
        path = a.folder / f"compare_{v}.png"
        pair(a.folder, v).save(path)
        print(path)
    if a.zoom:
        view, x, y = a.zoom[0], float(a.zoom[1]), float(a.zoom[2])
        parts = []
        for kind in ("game", "hd"):
            im = Image.open(a.folder / f"{kind}_{view}.png").convert("RGB")
            w, h = im.width // 4, im.height // 4
            x0 = min(max(int(x * im.width) - w // 2, 0), im.width - w)
            y0 = min(max(int(y * im.height) - h // 2, 0), im.height - h)
            parts.append(im.crop((x0, y0, x0 + w, y0 + h)).resize((w * 3, h * 3), Image.LANCZOS))
        out = Image.new("RGB", (parts[0].width * 2 + 8, parts[0].height), (255, 0, 255))
        out.paste(parts[0], (0, 0))
        out.paste(parts[1], (parts[0].width + 8, 0))
        path = a.folder / f"zoom_{view}.png"
        out.save(path)
        print(path)
    if a.sheet:
        chosen = [v for v in (a.views or views) if v in views]
        cols = [pair(a.folder, v, 640) for v in chosen]
        sheet = Image.new("RGB", (sum(c.width for c in cols), max(c.height for c in cols)))
        x = 0
        for c in cols:
            sheet.paste(c, (x, 0))
            x += c.width
        sheet.save(a.sheet)
        print(a.sheet)


if __name__ == "__main__":
    main()
