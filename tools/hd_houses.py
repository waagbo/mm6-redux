#!/usr/bin/env python3
"""Wide, high resolution pictures of the rooms shown while the party visits a building.

The game shows a small looping video (460 x 344) of the room in the opening of its
screen frame.  In a wide window that opening is wider than the video.  This tool makes
one still picture per video that fills it: the video's first frame, enlarged four times
by a learned upscaler (Topaz Image Upscale, "Low Resolution V2", run through
ElevenLabs), with the room continued to the left and right by an image model
(Gemini "nano banana 3", also through ElevenLabs).  The game's videos are not touched;
the pictures are written to assets/houses_hd, and the viewer lays the video's motion
over them.  What is beyond the video's edges is invented by the image model.

The rooms are those of the build in godot/mm6_redux/assets (tools/build_godot.py).

    python tools/hd_houses.py pack   WORK    # WORK/sheets/sheet_NN.png: four first frames a sheet
    ... upscale every sheet x4 and save it as WORK/up/sheet_NN.png ...
    python tools/hd_houses.py canvas WORK    # WORK/canvas/<video>.jpg: the enlarged frame between grey sides
    ... let the image model fill the grey sides (21:9, 4K), save as WORK/wide/<video>.jpg ...
    python tools/hd_houses.py finish WORK    # assets/houses_hd/<video>.webp + links

The Escape menu fills the same opening, and is done alongside the rooms:

    python tools/hd_houses.py menu-pack WORK     # WORK/menu/sheet.png: every picture of the menu
    ... upscale it x4 and save it as WORK/menu/up.png ...
    python tools/hd_houses.py menu-canvas WORK   # cuts the enlarged pictures apart
    python tools/hd_houses.py finish WORK --names menu   # assets/houses_hd/menu/<picture>.webp + links

The prompt used for the widening:

    Extend this pre-rendered 1990s CGI room interior to the left and right, filling the
    two flat grey areas with more of the same room in the same style, lighting and
    sharpness.  Keep the middle part exactly as it is.  No borders, no text, no people
    added.  Do not change the aspect ratio.

The menu's background (options) has no widened picture: ElevenLabs refused to widen it
(blocked by its moderation as a possible breach of its terms; the picture carries the
game's logo).  The menu uses only the enlarged pictures.

The castle gate (cstlgood) is not a room but the outside of a castle, seen head-on; with
the prompt above the image model put corridors beside it.  It was made with:

    Extend this pre-rendered 1990s CGI picture to the left and right, filling the two
    flat grey areas.  The picture is a flat, straight-on view of the outside of a
    castle: a great wooden gate set in the castle's outer wall, guarded by two armoured
    knights.  Continue the same outer castle wall to both sides: the same large grey
    stone blocks seen face-on, in the same flat frontal plane as the stones at the edges
    of the gate, with the same lighting and sharpness.  It is an exterior wall seen from
    outside: no corridors, no rooms, no openings, no perspective going into the
    distance, no floor, no torches, no banners, no windows, no extra people.  Keep the
    middle part exactly as it is.  No borders, no text.  Do not change the aspect ratio.

The doorways of dungeons and temples (d04, d10, d12 to d17, t2 to t5, t8) are outside
views too.  Each was widened with this prompt, with what its picture shows put in:

    Extend this pre-rendered 1990s CGI picture to the left and right, filling the two
    flat grey areas.  The picture is a flat, straight-on view of the entrance to a
    dungeon: <what is in the middle, e.g. "a wooden door in a dark grey stone wall, a
    horned skull carved above it, worn stone steps before it">.  Continue <what is to
    either side, e.g. "the same dark stone wall and stone floor"> to both sides, in the
    same frontal plane, with the same lighting and sharpness.  It is seen from outside:
    no corridors, no rooms, no further doors or openings, no perspective going into the
    distance, no extra people or creatures.  Keep the middle part exactly as it is.  No
    borders, no text.  Do not change the aspect ratio.

The earlier doorways (d01 to d03, d05 to d07, d11, d18, t1) were widened with the room prompt and
came out as walls all the same.  The training field of Riverside Academy (train6) is
outdoors: "Extend this pre-rendered 1990s CGI outdoor scene ...: a training field of
trampled earth with tents and wooden practice targets before snowy mountains under a
blue sky.  Continue the same field, tents and mountains to both sides ...", the rest as
the room prompt.
"""
import argparse
import json
import os
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_godot  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "houses_hd"
PROJECT = ROOT / "godot" / "mm6_redux"
VIDEO = (460, 344)    # every room video
FACTOR = 4            # the upscaler
SHEET = 1024          # the upscaler takes this to 4096, its largest output
MARGIN = 16           # source pixels around each frame on the sheet: its own edge, drawn out
SPOTS = [(26, 100), (538, 100), (26, 580), (538, 580)]     # where the four frames lie on a sheet
WIDE = 804            # width of the widened picture in pixels of the game's screen (21:9 at 344 high)
UNIT = 4.5            # pixels of the picture per pixel of the game's screen: a 3840 x 2160 screen
SEAM = 40             # picture pixels over which the enlarged frame is blended into its continuation


def videos(a):
    """The videos of the buildings the built maps let the party enter."""
    listing = a.project / "assets" / "rooms" / "rooms.json"
    if not listing.exists():
        raise SystemExit(f"{listing} is missing: run tools/build_godot.py first")
    return sorted(n for n in json.loads(listing.read_text()) if (ROOT / "extracted" / "videos" / f"{n}.smk").exists())


def first_frame(name, to):
    subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-i", str(ROOT / "extracted" / "videos" / f"{name}.smk"),
                    "-frames:v", "1", str(to)], check=True)


def pack(a):
    names = a.names or [n for n in videos(a) if a.redo or not (OUT / f"{n}.webp").exists()]
    frames = a.work / "frames"
    frames.mkdir(parents=True, exist_ok=True)
    (a.work / "sheets").mkdir(exist_ok=True)
    place = {}
    for i in range(0, len(names), len(SPOTS)):
        sheet = np.full((SHEET, SHEET, 3), 96, np.uint8)
        for name, (x, y) in zip(names[i:i + len(SPOTS)], SPOTS):
            first_frame(name, frames / f"{name}.png")
            im = np.array(Image.open(frames / f"{name}.png").convert("RGB"))
            assert im.shape[:2] == VIDEO[::-1], (name, im.shape)
            padded = np.pad(im, ((MARGIN, MARGIN), (MARGIN, MARGIN), (0, 0)), mode="edge")
            sheet[y - MARGIN:y + VIDEO[1] + MARGIN, x - MARGIN:x + VIDEO[0] + MARGIN] = padded
            place[name] = dict(sheet=i // len(SPOTS), x=x, y=y)
        Image.fromarray(sheet).save(a.work / "sheets" / f"sheet_{i // len(SPOTS):02d}.png")
    (a.work / "sheets.json").write_text(json.dumps(place, indent=1))
    print(f"{len(names)} rooms on {(len(names) + len(SPOTS) - 1) // len(SPOTS)} sheets in {a.work / 'sheets'}")


def canvas(a):
    place = json.loads((a.work / "sheets.json").read_text())
    for d in ("mid", "canvas"):
        (a.work / d).mkdir(exist_ok=True)
    w, h = VIDEO[0] * FACTOR, VIDEO[1] * FACTOR
    full = round(WIDE * FACTOR / 16) * 16
    done, missing = 0, set()
    for name, p in place.items():
        src = a.work / "up" / f"sheet_{p['sheet']:02d}.png"
        if not src.exists():
            missing.add(src.name)
            continue
        sheet = Image.open(src).convert("RGB")
        assert sheet.size == (SHEET * FACTOR, SHEET * FACTOR), (src, sheet.size)
        lay_out(a.work, name, sheet.crop((p["x"] * FACTOR, p["y"] * FACTOR, p["x"] * FACTOR + w, p["y"] * FACTOR + h)))
        done += 1
    print(f"{done} canvases in {a.work / 'canvas'}" + (f"; sheets not upscaled yet: {sorted(missing)}" if missing else ""))


def lay_out(work, name, mid):
    """Keep the enlarged frame, and put it between grey sides for the image model."""
    for d in ("mid", "canvas"):
        (work / d).mkdir(exist_ok=True)
    full = round(WIDE * FACTOR / 16) * 16
    mid.save(work / "mid" / f"{name}.png")
    c = Image.new("RGB", (full, mid.height), (128, 128, 128))
    c.paste(mid, ((full - mid.width) // 2, 0))
    c.save(work / "canvas" / f"{name}.jpg", quality=95, subsampling=0)


def menu_pack(a):
    """Every picture of the Escape menu (build_godot.MENU_PICS) on one sheet, tallest first."""
    d = a.work / "menu"
    d.mkdir(parents=True, exist_ok=True)
    icons = ROOT / "extracted" / "images" / "icons"
    pics = {n: np.array(Image.open(icons / f"{n}.png").convert("RGB")) for n in build_godot.MENU_PICS}
    sheet = np.full((SHEET, SHEET, 3), 96, np.uint8)
    place, x, y, row = {}, MARGIN, MARGIN, 0
    for name in sorted(pics, key=lambda n: (-pics[n].shape[0], n)):
        im = pics[name]
        h, w = im.shape[:2]
        if x + w + MARGIN > SHEET:
            x, y, row = MARGIN, y + row + 2 * MARGIN, 0
        assert y + h + MARGIN <= SHEET, "the menu's pictures do not fit on one sheet"
        sheet[y - MARGIN:y + h + MARGIN, x - MARGIN:x + w + MARGIN] = np.pad(im, ((MARGIN, MARGIN), (MARGIN, MARGIN), (0, 0)), mode="edge")
        place[name] = dict(x=x, y=y, w=w, h=h)
        x, row = x + w + 2 * MARGIN, max(row, h)
    Image.fromarray(sheet).save(d / "sheet.png")
    (d / "sheet.json").write_text(json.dumps(place, indent=1))
    print(f"{len(place)} pictures of the menu on {d / 'sheet.png'}")


def menu_canvas(a):
    d = a.work / "menu"
    place = json.loads((d / "sheet.json").read_text())
    sheet = Image.open(d / "up.png").convert("RGB")
    assert sheet.size == (SHEET * FACTOR, SHEET * FACTOR), sheet.size
    (d / "hd").mkdir(exist_ok=True)
    for name, p in place.items():
        pic = sheet.crop((p["x"] * FACTOR, p["y"] * FACTOR, (p["x"] + p["w"]) * FACTOR, (p["y"] + p["h"]) * FACTOR))
        pic.save(d / "hd" / f"{name}.png")
    print(f"{len(place)} pictures of the menu enlarged in {d / 'hd'}")


def register(wide, mid):
    """Where in the widened picture (already at the middle's scale) the enlarged frame
    lies: the image model keeps it in place to within a few pixels, not exactly."""
    k = 4
    a = np.asarray(wide.convert("L").resize((wide.width // k, wide.height // k), Image.BOX), np.float32)
    b = np.asarray(mid.convert("L").resize((mid.width // k, mid.height // k), Image.BOX), np.float32)
    x0, y0 = (a.shape[1] - b.shape[1]) // 2, (a.shape[0] - b.shape[0]) // 2
    best = None
    for dy in range(-4, 5):
        for dx in range(-4, 5):
            ys, xs = y0 + dy, x0 + dx
            top, bottom = max(ys, 0), min(ys + b.shape[0], a.shape[0])
            part = a[top:bottom, xs:xs + b.shape[1]]
            d = float(np.abs(part - b[top - ys:bottom - ys]).mean())
            if best is None or d < best[0]:
                best = (d, dx * k, dy * k)
    return best


def finish(a):
    OUT.mkdir(parents=True, exist_ok=True)
    links = a.project / "houses_hd"
    links.mkdir(exist_ok=True)
    (links / ".gdignore").touch()       # the viewer reads the pictures itself; Godot need not import them
    w, h = round(VIDEO[0] * UNIT), round(VIDEO[1] * UNIT)       # the enlarged frame in the picture
    full = round(WIDE * UNIT)
    done, missing, listing = 0, [], {}
    for src in sorted((a.work / "mid").glob("*.png")):
        name = src.stem
        if a.names and name not in a.names:
            continue
        made = a.work / "wide" / f"{name}.jpg"
        if not made.exists():
            missing.append(name)
            continue
        mid = Image.open(src).convert("RGB").resize((w, h), Image.LANCZOS)
        wide = Image.open(made).convert("RGB")
        wide = wide.resize((full, round(wide.height * full / wide.width)), Image.LANCZOS)
        diff, dx, dy = register(wide, mid)
        # The picture is cut so that the enlarged frame lies in its middle, top to bottom.
        left, top = (full - w) // 2, (wide.height - h) // 2 + dy
        rows = Image.new("RGB", (full, h))
        rows.paste(wide, (-dx, -top))
        if top < 0 or top + h > wide.height:                    # a row or two short: draw the edge out
            arr = np.asarray(rows).copy()
            if top < 0:
                arr[:-top] = arr[-top]
            if top + h > wide.height:
                arr[wide.height - top:] = arr[wide.height - top - 1]
            rows = Image.fromarray(arr)
        ramp = np.clip(np.minimum(np.arange(w) + 1, w - np.arange(w)) / SEAM, 0.0, 1.0)
        ramp = ramp * ramp * (3 - 2 * ramp)
        mask = Image.fromarray(np.tile((ramp * 255).astype(np.uint8), (h, 1)), "L")
        rows.paste(mid, (left, 0), mask)
        rows.save(OUT / f"{name}.webp", quality=92, method=6)
        link = links / f"{name}.webp"
        if not (link.exists() or link.is_symlink()):
            link.symlink_to(os.path.relpath(OUT / f"{name}.webp", links))
        listing[name] = round(diff, 1)
        done += 1
    print(f"{done} rooms written to {OUT.relative_to(ROOT)}" + (f"; not widened yet: {missing}" if missing else ""))
    menu = a.work / "menu" / "hd"
    if menu.is_dir() and (not a.names or "menu" in a.names):
        (OUT / "menu").mkdir(exist_ok=True)
        (links / "menu").mkdir(exist_ok=True)
        for src in sorted(menu.glob("*.png")):
            Image.open(src).save(OUT / "menu" / f"{src.stem}.webp", lossless=True, method=4)
            link = links / "menu" / f"{src.stem}.webp"
            if not (link.exists() or link.is_symlink()):
                link.symlink_to(os.path.relpath(OUT / "menu" / f"{src.stem}.webp", links / "menu"))
        print(f"{len(list(menu.glob('*.png')))} pictures of the menu written to {(OUT / 'menu').relative_to(ROOT)}")
    print("how far the image model's middle is from the enlarged frame (mean grey levels; above 12 look at it):")
    print("  " + ", ".join(f"{n} {d}" for n, d in sorted(listing.items(), key=lambda t: -t[1])[:12]))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("step", choices=("pack", "canvas", "finish", "menu-pack", "menu-canvas"))
    ap.add_argument("work", type=Path, help="folder for the sheets and what comes back")
    ap.add_argument("--names", nargs="+", help="only these videos, and \"menu\" for the menu's pictures "
                    "(default: all the built maps show, or all on hand)")
    ap.add_argument("--redo", action="store_true", help="also pack rooms that already have a picture")
    ap.add_argument("--project", type=Path, default=PROJECT)
    a = ap.parse_args()
    {"pack": pack, "canvas": canvas, "finish": finish, "menu-pack": menu_pack, "menu-canvas": menu_canvas}[a.step](a)


if __name__ == "__main__":
    main()
