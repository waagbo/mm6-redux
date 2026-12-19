"""List every animation a monster's sprite has, with its length, and draw them on one sheet.

    python sprite_poses.py Goblin --sheet <scratch>/goblin_sprite.png
    python sprite_poses.py --find druid            # which DMONLIST name goes with a display name or picture

Run from the repository root. The name is the DMONLIST name without its tier letter (Goblin, Druidess,
PeasantM2). The list is what the finished model has to cover; the sheet is what it has to look like.
"""
import argparse
import sys
from pathlib import Path

from PIL import Image, ImageDraw

sys.dont_write_bytecode = True          # keep the skill folder free of caches
sys.path.insert(0, str(Path(__file__).parent))
from sprites import ACTS, Tables, seconds


def find(t, text):
    text = text.lower()
    hits = [(k, v) for k, v in t.shown.items() if text in k or text in v.lower()]
    for k, v in hits:
        m = t.monsters.get(k)
        print(f"{m['name'] if m else k:16} {v:24} stand sprite {m['actStand'] if m else '?'}")
    if not hits:
        print("nothing matches")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("name", nargs="?")
    ap.add_argument("--find")
    ap.add_argument("--sheet", type=Path, help="write a contact sheet of every animation here")
    ap.add_argument("--extracted", type=Path, default=Path("extracted"))
    a = ap.parse_args()
    t = Tables(a.extracted)
    if a.find or not a.name:
        return find(t, a.find or "")
    m, acts = t.monster(a.name), t.acts(a.name)
    base = t.base(m["name"])
    names = [t.shown.get((base + x).lower(), "?") for x in "ABC"]
    print(f"{base}: {' / '.join(names)}   height {m['height']}, radius {m['radius']}")
    same = {}
    for act, frames in acts.items():
        group = frames[0]["group"]
        note = f"   (same frames as {same[group]})" if group in same else ""
        same.setdefault(group, act)
        print(f"  {act:7} {group:10} {len(frames):2} frames  {seconds(frames):5.3f} s  "
              f"{t.views(frames[0]['sprite'])} views  {frames[0]['sprite'].lower()}..{frames[-1]['sprite'].lower()}{note}")
    missing = [act for act, _ in ACTS if act not in acts]
    if missing:
        print("  no sprite for:", ", ".join(missing))
    one_attack = "attack" in acts and "shoot" in acts and acts["attack"][0]["group"] == acts["shoot"][0]["group"]
    print("\nThe model has to cover: stand (the model itself), walking and running (the game has one walk, "
          "used for both),")
    print(f"  attack ({seconds(acts['attack']):.3f} s)" + ("" if one_attack or "shoot" not in acts
          else f", a second attack for shooting ({seconds(acts['shoot']):.3f} s)")
          + f", flinch when hit ({seconds(acts.get('flinch', [])):.3f} s),")
    shared = same.get(acts["fidget"][0]["group"]) if "fidget" in acts else None
    print(f"  fidget ({seconds(acts.get('fidget', [])):.3f} s"
          + (f", drawn with the same frames as its {shared}: the clip repeats that" if shared not in (None, "fidget") else "")
          + f") and death ({seconds(acts.get('die', [])):.3f} s, ending in the 'dead' frame).")
    if t.shoots_arrows(a.name):
        print("  It shoots arrows (monsters.csv): its attack must take an arrow from the quiver, whether or not "
              "these frames draw that. See references/archers.md.")
    if a.sheet:
        rows = []
        for act, frames in acts.items():
            if frames[0]["group"] in [r[2] for r in rows]:
                continue
            if act in ("stand", "walk"):
                turned = [t.picture(frames[0]["sprite"], v, frames[0]["palette"])
                          for v in range(t.views(frames[0]["sprite"]))]
                rows.append((f"{act}: first frame from each side", turned, frames[0]["group"] + "/views"))
            if len(frames) > 1 or act != "stand":
                rows.append((f"{act}: {len(frames)} frames, {seconds(frames):.3f} s",
                             [t.picture(f["sprite"], 0, f["palette"]) for f in frames], frames[0]["group"]))
        rows = [(label, [p for p in pics if p], g) for label, pics, g in rows]
        high = max(p.height for _, pics, _ in rows for p in pics) + 22
        wide = max(sum(p.width + 6 for p in pics) for _, pics, _ in rows)
        sheet = Image.new("RGB", (wide, high * len(rows)), (90, 110, 130))
        draw = ImageDraw.Draw(sheet)
        for i, (label, pics, _) in enumerate(rows):
            x = 0
            for p in pics:
                sheet.paste(p, (x, i * high + high - p.height), p)
                x += p.width + 6
            draw.rectangle((0, i * high, wide, i * high + 15), fill=(40, 40, 48))      # the row's own heading
            draw.text((4, i * high + 2), label, fill=(255, 255, 0))
        if sheet.width > 2000:
            sheet = sheet.resize((2000, sheet.height * 2000 // sheet.width))
        a.sheet.parent.mkdir(parents=True, exist_ok=True)
        sheet.save(a.sheet)
        print("sheet:", a.sheet, sheet.size)


if __name__ == "__main__":
    main()
