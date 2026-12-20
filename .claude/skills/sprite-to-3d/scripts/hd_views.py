"""High-resolution reference views, redrawn from the sprite's four views by an image model.

The sprite's views (ref_views.py) are enlargements of a figure about 100 pixels tall, so the
generator gets blur to work from. Instead, an image model (Google "nano banana 3" through
ElevenLabs, 4K, 1:1, transparent background) redraws all four views at once as one turnaround
sheet, using the sprite's views only as a layout guide, and the sheet is cut back into four
2048 px views for multi_image_to_3d.

    python hd_views.py canvas <views dir> <name> <out.png>       # the 2x2 layout guide to upload
    python hd_views.py split  <sheet.png> <name> <out dir>        # sheet -> <name>_<view>.png x4
    python hd_views.py check  <views dir> <name> <sheet.png>      # silhouettes against the sprite
    python hd_views.py compare <canvas.png> <sheet.png> <out.jpg> # side by side, for the colours

Why one sheet and a layout canvas (learnt on the intro remake): asked to "widen" or "redo" a
single picture, the model sometimes stretches it; given the old picture unstretched on a canvas
of the output's shape, and told to use it for layout only and to draw every pixel new, it keeps
places, sizes and proportions and leaves none of the old pixels. One sheet keeps the four views
the same creature. `check` measures what the eye can miss (a planet once came out 12 % too
tall): the redrawn silhouette against the sprite's, per view; the Goblin came out at 0.98.
"""
import argparse
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).parent))
from ref_views import bleed

ORDER = ("front", "front34", "side", "back")      # grid: top left, top right, bottom left, bottom right


def canvas(views, name, out):
    c = Image.new("RGB", (2048, 2048), (200, 200, 200))
    for i, v in enumerate(ORDER):
        im = Image.open(Path(views) / f"{name}_{v}.png").convert("RGBA")
        if im.size != (1024, 1024):
            sys.exit(f"{name}_{v}.png is {im.size}, expected 1024 x 1024 from ref_views.py")
        c.paste(im, ((i % 2) * 1024, (i // 2) * 1024), im)
    c.save(out)
    print(out, Path(out).stat().st_size, "bytes")


def quadrants(sheet):
    im = Image.open(sheet).convert("RGBA")
    n = im.width // 2
    return [im.crop(((i % 2) * n, (i // 2) * n, (i % 2 + 1) * n, (i // 2 + 1) * n)) for i in range(4)]


def split(sheet, name, out):
    Path(out).mkdir(parents=True, exist_ok=True)
    for v, q in zip(ORDER, quadrants(sheet)):
        if np.asarray(q)[..., 3].min() == 255:
            sys.exit("the sheet has no transparency: generate it with background 'transparent'")
        p = Path(out) / f"{name}_{v}.png"
        bleed(q, rounds=16).save(p, optimize=True)
        print(p, p.stat().st_size, "bytes")


def check(views, name, sheet):
    """Overlap of the redrawn silhouette with the sprite's (1.0 = the same outline), and the
    figure's height over width in both. Below about 0.9, or a height/width that differs by more
    than a few per cent, look at that view: the model moved, stretched or reposed the figure."""
    worst = 1.0
    for v, q in zip(ORDER, quadrants(sheet)):
        sp = np.asarray(Image.open(Path(views) / f"{name}_{v}.png").convert("RGBA"))[..., 3] > 128
        hd = np.asarray(q)[..., 3] > 128
        k = hd.shape[0] // sp.shape[0]
        big = np.kron(sp, np.ones((k, k), bool))[:hd.shape[0], :hd.shape[1]]
        iou = (big & hd).sum() / max(1, (big | hd).sum())

        def hw(m):
            ys, xs = np.nonzero(m)
            return (ys.max() - ys.min() + 1) / (xs.max() - xs.min() + 1)
        print(f"{v:8s} silhouette overlap {iou:.3f}   height/width sprite {hw(sp):.2f}  redrawn {hw(hd):.2f}")
        worst = min(worst, iou)
    print("OK" if worst >= 0.9 else "LOOK: a view moved away from the sprite's outline")


def compare(guide, sheet, out):
    """The layout guide and the sheet side by side on mid grey, 900 px each, to compare every
    garment's colour by eye: `check` sees outlines only."""
    def flat(path):
        im = Image.open(path).convert("RGBA")
        bg = Image.new("RGBA", im.size, (128, 128, 128, 255))
        bg.alpha_composite(im)
        return bg.convert("RGB").resize((900, 900), Image.LANCZOS)
    c = Image.new("RGB", (1800, 900))
    c.paste(flat(guide), (0, 0))
    c.paste(flat(sheet), (900, 0))
    c.save(out, quality=88)
    print(out)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    a = sub.add_parser("canvas"); a.add_argument("views"); a.add_argument("name"); a.add_argument("out")
    a = sub.add_parser("split"); a.add_argument("sheet"); a.add_argument("name"); a.add_argument("out")
    a = sub.add_parser("check"); a.add_argument("views"); a.add_argument("name"); a.add_argument("sheet")
    a = sub.add_parser("compare"); a.add_argument("guide"); a.add_argument("sheet"); a.add_argument("out")
    a = ap.parse_args()
    if a.cmd == "canvas":
        canvas(a.views, a.name, a.out)
    elif a.cmd == "split":
        split(a.sheet, a.name, a.out)
    elif a.cmd == "compare":
        compare(a.guide, a.sheet, a.out)
    else:
        check(a.views, a.name, a.sheet)


if __name__ == "__main__":
    main()
