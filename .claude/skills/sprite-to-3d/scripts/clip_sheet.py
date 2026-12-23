"""One picture that sets a model beside the sprite it replaces: the sprite's frames on top, the model
below at the same moments, seen from the front, its right side and its left side.

    python clip_sheet.py goblin attack --out <scratch>/goblin_attack.png
    python clip_sheet.py goblin walking --columns 16 --out ...      # more moments, to follow a weapon closely
    python clip_sheet.py lizardman running --views back top --tile 720 --out ...
                                                                    # other sides, larger: a bow through a quiver
                                                                    # shows only from behind or above
    python clip_sheet.py goblin stand --tier b --out ...            # tier B's sprite beside tier B's skin
    python clip_sheet.py goblin stand --out ...                     # the model from four sides beside the sprite's views
    python clip_sheet.py druid stand --glb <scratch>/dl/druid.glb --monster Druidess --out ...
                                                                    # a file that is not installed yet

Run from the repository root. The name is the model's name in assets/models/monsters.json; the clip is
stand, walking, running, attack, flinch, fidget or death. This is the check for "true to the sprite" and for a weapon,
shield, cloak or tail passing through the body: read every column, not only the first and last.

The sheets are for the owner too, who looks at them at full size: each picture is 640 pixels by default, each
side's camera is framed to what that side sees over the whole clip, and the sprite's frames are enlarged up to
four times with their pixels kept square. Keep that size for anything handed over.
"""
import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

sys.dont_write_bytecode = True          # keep the skill folder free of caches
sys.path.insert(0, str(Path(__file__).parent))
from sprites import TICK, Tables

BLENDER = os.environ.get("BLENDER") or shutil.which("blender") or "/Applications/Blender.app/Contents/MacOS/Blender"
SPRITE_ACTS = {"walking": "walk", "running": "walk", "attack": "attack", "flinch": "flinch", "fidget": "fidget",
               "death": "die"}
VIEWS = {"front": (0, 0.12), "front34": (-45, 0.12), "right": (-90, 0.12), "left": (90, 0.12), "back": (180, 0.12),
         "top": (0, 8)}
TILE = 640
GAP = 3                                 # dark line between pictures


def render(glb, views, shares, skin, light="STUDIO"):
    out = tempfile.mkdtemp(prefix="clip_sheet_")
    job = json.dumps({"views": [VIEWS[v] for v in views], "shares": shares, "size": TILE * 4 // 3,
                      "skin": str(skin) if skin else "", "light": light})
    run = subprocess.run([BLENDER, "-b", "-P", str(Path(__file__).parent / "blender_frames.py"), "--",
                          str(glb), out, job], capture_output=True, text=True)
    if "RENDERED" not in run.stdout:
        raise SystemExit("Blender did not render:\n" + run.stdout[-1500:] + run.stderr[-1500:])
    return [[Image.open(f"{out}/y{y}_{s:02d}.png").convert("RGB").resize((TILE, TILE), Image.LANCZOS) for s in range(len(shares))]
            for y in range(len(views))]


def fit(picture):
    """A sprite frame on a tile, feet on the bottom line, never enlarged past 4x."""
    box = TILE
    tile = Image.new("RGB", (box, box), (90, 110, 130))
    if picture is None:
        return tile
    picture = picture.crop(picture.getbbox())
    k = min(4.0, (box - 8) / picture.width, (box - 8) / picture.height)
    picture = picture.resize((max(1, int(picture.width * k)), max(1, int(picture.height * k))), Image.NEAREST)
    tile.paste(picture, ((box - picture.width) // 2, box - 4 - picture.height), picture)
    return tile


def main():
    global TILE
    ap = argparse.ArgumentParser()
    ap.add_argument("name")
    ap.add_argument("clip", choices=["stand", *SPRITE_ACTS])
    ap.add_argument("--out", type=Path, required=True)
    ap.add_argument("--columns", type=int, help="moments shown (default: one per sprite frame, at least 8)")
    ap.add_argument("--glb", type=Path, help="a file to show instead of the installed one")
    ap.add_argument("--monster", help="DMONLIST name without tier letter, if the model is not in monsters.json yet")
    ap.add_argument("--tier", default="a", choices=["a", "b", "c"], help="that tier's sprite colours and skin (with --glb and tier a, the file's own)")
    ap.add_argument("--views", nargs="+", choices=list(VIEWS), default=["front", "right", "left", "back"],
                    help="sides to show a clip from (default: front right left back)")
    ap.add_argument("--tile", type=int, default=TILE, help="size of one picture in the sheet, in pixels")
    ap.add_argument("--models", type=Path, default=Path("assets/models"))
    a = ap.parse_args()
    TILE = a.tile
    listing = json.loads((a.models / "monsters.json").read_text())
    entry = listing.get(a.name, {})
    monster = a.monster or (entry["tiers"][0]["monster"] if entry else None)
    if not monster:
        raise SystemExit(f"{a.name} is not in monsters.json; give --monster")
    tables = Tables()
    acts = tables.acts(monster, a.tier)
    glb = a.glb or a.models / (f"{a.name}.glb" if a.clip == "stand" else f"{a.name}_{a.clip}.glb")
    if not glb.exists():
        raise SystemExit(f"{glb} does not exist")
    skin = None
    if entry and not (a.glb and a.tier == "a"):
        rigged = a.clip != "stand" and (a.models / f"{a.name}_rigged_skin_{a.tier}.jpg").exists()
        skin = a.models / f"{a.name}{'_rigged' if rigged else ''}_skin_{a.tier}.jpg"
        if a.tier == "a" and not skin.exists():     # tier A may do with the model's own colours, as with --glb
            skin = None

    if a.clip == "stand":
        frame = acts["stand"][0]["sprite"]
        labels = ["front", "front 3/4", "right side", "back"]
        top = [fit(tables.picture(frame, v, acts["stand"][0]["palette"])) for v in (0, 1, 2, 4)]
        rows = [("sprite " + frame.lower(), top),
                ("model, plain light for true colours", [r[0] for r in render(glb, ["front", "front34", "right", "back"], [0.0], skin, "FLAT")])]
    else:
        frames = list(acts.get(SPRITE_ACTS[a.clip], []))
        if not frames:
            raise SystemExit(f"the sprite has no frames for {a.clip}")
        ends, t = [], 0.0
        for f in frames:
            t += f["time"] * TICK
            ends.append(t)
        n = a.columns or max(8, len(frames))
        shares = [k / (n - 1) for k in range(n)]
        shown = [next((i for i, e in enumerate(ends) if s * t < e), len(frames) - 1) for s in shares]
        if a.clip == "death" and acts.get("dead"):      # the clip is as long as the dying; it ends as the dead frame
            frames.append(acts["dead"][0])
            shown[-1] = len(frames) - 1
        labels = [f"{s * 100:.0f}%  {frames[i]['sprite'].lower()}" for s, i in zip(shares, shown)]
        rows = [(f"sprite, {t:.3f} s", [fit(tables.picture(frames[i]["sprite"], 0, frames[i]["palette"])) for i in shown])]
        rows += zip([f"model from {v}" for v in a.views], render(glb, a.views, shares, skin))
    font = ImageFont.load_default(size=max(11, TILE // 24))
    band = font.size + 10                   # the label strip above each row
    width, height = TILE + GAP, TILE + band
    sheet = Image.new("RGB", (width * len(labels) - GAP, height * len(rows)), (40, 40, 48))
    draw = ImageDraw.Draw(sheet)
    for r, (title, tiles) in enumerate(rows):
        for c, tile in enumerate(tiles):
            sheet.paste(tile, (c * width, r * height + band))
            draw.text((c * width + 6, r * height + 4), f"{title}:  {labels[c]}" if c == 0 else labels[c],
                      font=font, fill=(255, 255, 0))
    a.out.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(a.out)
    print(f"{a.out}  {sheet.size[0]} x {sheet.size[1]}: {glb.name} against {monster}, {len(labels)} columns")


if __name__ == "__main__":
    main()
