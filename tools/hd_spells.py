#!/usr/bin/env python3
"""High resolution pictures of what spells send and leave behind: those that have a shape,
arrows, a gauntlet, blades, rocks, swirls.  (Fire, ice, lightning, smoke and poison have
none: the viewer draws them itself, godot/mm6_redux/shaders/spell.gdshader.)

The game's are 30 to 200 pixels wide and grainy, too small for an upscaler: Topaz gave a
boulder the skin of a lizard.  So an image model redraws them (Google "nano banana 3" through
ElevenLabs, 4K, 1:1, transparent background), up to 36 on a sheet, with the game's as a guide for
where everything is and how large.  Copied too closely the redraw keeps the grain, so the
guide is softened first and the prompt asks for every pixel anew.

    python tools/hd_spells.py guide WORK     # WORK/guide_<n>.png and WORK/prompt_<n>.txt
    ... have each redrawn and save it as WORK/redrawn_<n>.png ...
    python tools/hd_spells.py cut   WORK     # assets/spells_hd/<name>.png + links

`cut` prints how well each lies over the game's outline: 1.00 is the same.  Below about 0.9 look
at it: the model moved it, or drew it larger or smaller.

A picture is cut out with ROOM times the game's width and height, so that a glow has
somewhere to go; missile.gd shows it that much larger than the game's.
"""
import argparse
import os
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
SPRITES = ROOT / "extracted" / "sprites"
OUT = ROOT / "assets" / "spells_hd"
PROJECT = ROOT / "godot" / "mm6_redux"
GUIDE = 2048            # the guide is this wide; what comes back, twice as wide
COLUMNS = 6
CELL = GUIDE // COLUMNS
FILLS = 0.80            # share of its cell the largest picture of an animation fills
ROOM = 1.2              # as in missile.gd
SOFT = 0.8              # the grain is blurred away over this many of the game's pixels
HAZE = 10               # an alpha below this is the model's haze, not a glow


def letters(stem, which="abcdef"):
    return [stem + c for c in which]


# Each sheet: the grey it stands on, and its rows, (the pictures, what they show).  A row is one
# animation, or two short ones.  The first sheet, on light grey, has what is lit and has dark
# edges; the second, on black, what glows, and the swarm.
SHEETS = [
    (200, [
        (["gnt1", "gnt2", "gnt3", "gnt4", "gnt5", "gnt6"],
         "a flying steel gauntlet of a suit of plate armour, a clenched fist of polished blue-grey steel with "
         "overlapping plates and rivets, tumbling through the air: six different views of the same gauntlet"),
        (letters("proj12"),
         "a flat, spinning cluster of long sharp steel blades and splinters, dark polished metal with bright edges, "
         "seen almost from the side: six moments of its spin"),
        (letters("proj21"),
         "a tumbling boulder of rough brown-grey rock, solid stone with cracks, ledges and chipped edges, lit from the "
         "upper left: six moments of its turn"),
        (letters("proj24"),
         "a magic arrow that flies away from the viewer, seen from behind and a little above: a round wooden shaft with "
         "clear grain, a steel cap with a notch at its near end at the bottom, three feathers with crisp rainbow "
         "stripes that turn around the shaft from picture to picture, and green, blue and violet magic fire around its "
         "far end, with violet sparks falling behind"),
        (["frara0", "frarb0", "frarc0", "frara4", "frarb4", "frarc4"],
         "the first three: the burning head of a fire arrow that comes straight at the viewer, a dark arrowhead at the "
         "bottom wrapped in orange and yellow flames that stream upwards; the last three: the same arrow from behind, a "
         "wooden shaft with rainbow-striped feathers and flames beyond it"),
        (letters("explo10", "abcde") + ["frarc3"],
         "the first five: a rock that bursts, brown stones, pebbles and dust that fly apart, from a small handful to a "
         "wide ring of large and small stones; the last one: a fire arrow from the side, flying to the right, a thin "
         "wooden shaft with rainbow-striped feathers on the left and a burning head on the right"),
    ]),
    (0, [
        (letters("explo15"),
         "a whirl of rainbow light that grows: curved, tapering arms of glowing red, orange, yellow, green, blue and "
         "violet that wind around a bright centre, like luminous silk"),
        (letters("explo04"),
         "a whirlpool of green and yellow-green magic light with a dark violet eye, curved glowing arms that wind inwards; "
         "it shrinks from picture to picture until only a small ring is left"),
        (letters("explo16", "abcde"),
         "an explosion of orange fire in which bones, twigs and splinters fly apart: a small ball of flame first, then "
         "larger, with a red stone among the bones"),
        (letters("proj20"),
         "a turning flower of eight translucent petals of violet-blue crystal light, sharp glassy edges, all petals "
         "meeting in one bright white point"),
        (letters("effec01", "cdef"),
         "a wheel of glowing red energy: curved, tapering red strokes of light that chase each other around an empty "
         "middle, tightening into a smooth ring"),
        (letters("explo09", "abc"),
         "a swarm of many small flying insects, dark yellow-green wasps with blurred wings, loosely filling a circle; "
         "every speck in the guide is one insect"),
    ]),
]
PROMPT = """A layout guide for a sheet of effects from a fantasy game: {rows} rows with up to {columns} pictures each, enlarged from tiny, blurred originals. Use the guide only for what is where, how large it is, its outline and its colours. Redraw the whole image anew, every pixel, as crisp, richly detailed, photorealistic high-resolution artwork, as a modern fantasy game would show these things. Nothing of the guide's blur, blocks or grain may be left: surfaces get real material, edges are clean and sharp, light glows softly.

Each row is one animation of the same thing, in successive moments:
{lines}

Every picture stays exactly where it is in the guide, exactly as large, in the same position and turned the same way: laid over the guide, the outlines match. Do not add, leave out, move, enlarge, straighten or join pictures; cells that are empty in the guide stay empty. No text, no grid, no frames, no ground, no cast shadows. The background is fully transparent, and glows, flames and sparks fade out softly into it."""


def picture(name):
    return np.array(Image.open(SPRITES / f"{name}.png").convert("RGBA"))


def places(names, row):
    """Where each picture of an animation lies on the guide: (name, picture, scale, left, top) of its whole
    canvas.  Those of an animation have the scale at which its largest fills a cell, so they stay
    equally large to one another, and each stands in its cell as in the game about the middle
    they share."""
    ims = [picture(n) for n in names]
    # what has another canvas in the same row, as an arrow from another side, is an animation of its own
    groups = {}
    for n, im in zip(names, ims):
        groups.setdefault(im.shape, []).append(im)
    out = []
    for k, (n, im) in enumerate(zip(names, ims)):
        drawn = np.max([g[..., 3] for g in groups[im.shape]], axis=0)
        ys, xs = np.nonzero(drawn)
        x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
        s = CELL * FILLS / float(max(x1 - x0, y1 - y0))
        out.append((n, im, s, (k + 0.5) * CELL - (x0 + x1) / 2 * s, (row + 0.5) * CELL - (y0 + y1) / 2 * s))
    return out


def softened(im, scale):
    """The picture enlarged, its grain and its steps blurred away; premultiplied, so that nothing of
    the empty pixels' colour gets in."""
    a = im.astype(np.float32) / 255
    a[..., :3] *= a[..., 3:]
    size = (round(im.shape[1] * scale), round(im.shape[0] * scale))
    big = [Image.fromarray((a[..., c] * 255).astype(np.uint8)).resize(size, Image.BICUBIC).filter(ImageFilter.GaussianBlur(SOFT * scale))
           for c in range(4)]
    return np.stack([np.asarray(b) for b in big], -1).astype(np.float32) / 255


def guide(a):
    a.work.mkdir(parents=True, exist_ok=True)
    for i, (grey, rows) in enumerate(SHEETS):
        sheet = np.full((GUIDE, GUIDE, 3), grey / 255, np.float32)
        for r, (names, _) in enumerate(rows):
            for name, im, s, left, top in places(names, r):
                big = softened(im, s)
                x, y = round(left), round(top)
                ys, xs = np.nonzero(big[..., 3] > 0.004)        # its canvas may be larger than the cell; what is drawn is not
                part = big[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
                x, y = x + xs.min(), y + ys.min()
                under = sheet[y:y + part.shape[0], x:x + part.shape[1]]
                under[:] = under * (1 - part[..., 3:]) + part[..., :3]
        Image.fromarray((sheet * 255 + 0.5).astype(np.uint8)).save(a.work / f"guide_{i}.png")
        lines = "\n".join(f"Row {r + 1}: {what}." for r, (_, what) in enumerate(rows))
        (a.work / f"prompt_{i}.txt").write_text(PROMPT.format(rows=len(rows), columns=COLUMNS, lines=lines))
        print(f"{a.work / f'guide_{i}.png'}: {sum(len(n) for n, _ in rows)} pictures")


def cut(a):
    OUT.mkdir(parents=True, exist_ok=True)
    links = a.project / "spells_hd"
    links.mkdir(exist_ok=True)
    for i, (_, rows) in enumerate(SHEETS):
        f = a.work / f"redrawn_{i}.png"
        if not f.exists():
            print(f"{f} is not there yet")
            continue
        sheet = Image.open(f).convert("RGBA")
        if sheet.getchannel("A").getextrema()[0] == 255:
            sys.exit(f"{f} has no transparency: generate it with background 'transparent'")
        F = sheet.width / GUIDE
        for r, (names, _) in enumerate(rows):
            fits = []
            for k, (name, im, s, left, top) in enumerate(places(names, r)):
                h, w = im.shape[:2]
                cell = sheet.crop([round(v * F) for v in (k * CELL, r * CELL, (k + 1) * CELL, (r + 1) * CELL)])
                px = np.array(cell)
                px[px[..., 3] < HAZE] = 0
                size = (round(w * ROOM * s * F), round(h * ROOM * s * F))
                out = Image.new("RGBA", size)
                out.paste(Image.fromarray(px), (round(size[0] / 2 - (left + w * s / 2 - k * CELL) * F),
                                                round(size[1] / 2 - (top + h * s / 2 - r * CELL) * F)))
                out.save(OUT / f"{name}.png")
                link = links / f"{name}.png"
                if not (link.exists() or link.is_symlink()):
                    link.symlink_to(os.path.relpath(OUT / f"{name}.png", links))
                fits.append(f"{name} {overlap(im, out):.2f}")
            print("  ".join(fits))


def overlap(im, out):
    """How much of both outlines, the game's and the redrawn one's, is in both."""
    h, w = im.shape[:2]
    small = np.array(out.resize((round(w * ROOM), round(h * ROOM)), Image.BOX))[..., 3] > 100
    y, x = (small.shape[0] - h) // 2, (small.shape[1] - w) // 2
    game = np.zeros_like(small)
    game[y:y + h, x:x + w] = im[..., 3] > 127
    return (small & game).sum() / max(1, (small | game).sum())


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("step", choices=("guide", "cut"))
    ap.add_argument("work", type=Path, help="folder for the sheets")
    ap.add_argument("--project", type=Path, default=PROJECT)
    a = ap.parse_args()
    (guide if a.step == "guide" else cut)(a)


if __name__ == "__main__":
    main()
