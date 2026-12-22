"""Is a converted creature complete? Checks the files, clips, lengths, skins and links of one or more models.

    python check_model.py goblin druid

Run from the repository root with the project's Python (.venv/bin/python). The name is the model's name in
assets/models/monsters.json. Prints one line per check, starting PASS, FAIL or NOTE, and exits 1 if anything
failed. It checks what a program can check; whether the model and its clips look like the sprite, and
whether anything passes through the body, is for clip_sheet.py and your eyes.
"""
import argparse
import json
import sys
from pathlib import Path

sys.dont_write_bytecode = True          # keep the skill folder free of caches
sys.path.insert(0, str(Path(__file__).parent))
from glb_info import describe
from sprites import Tables, seconds

CLIPS = ("walking", "running", "attack", "flinch", "fidget", "death")
NAMES = {"walking": "Walking", "running": "Running", "attack": "Attack", "flinch": "Flinch", "fidget": "Fidget",
         "death": "Death"}
SPRITE = {"attack": "attack", "flinch": "flinch", "fidget": "fidget", "death": "die"}     # clip -> sprite act


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="+")
    ap.add_argument("--models", type=Path, default=Path("assets/models"))
    ap.add_argument("--godot", type=Path, default=Path("godot/mm6_redux/models"))
    a = ap.parse_args()
    listing = json.loads((a.models / "monsters.json").read_text())
    tables = Tables()
    failed = 0

    def say(ok, text):
        nonlocal failed
        failed += ok is False
        print({True: "PASS", False: "FAIL", None: "NOTE"}[ok], text)

    for name in a.names:
        print(f"== {name}")
        entry = listing.get(name)
        if not entry:
            say(False, f"{name} is not in monsters.json: add it to MONSTERS in tools/monster_skins.py and run that tool")
            continue
        monster = entry["tiers"][0]["monster"]
        acts = tables.acts(monster)
        want = {clip: seconds(acts.get(act, [])) for clip, act in SPRITE.items()}
        files = [entry["model"]] + [entry[k] for k in ("rigged", *CLIPS) if k in entry]
        say((a.models / entry["model"]).exists(), f"standing model {entry['model']}")
        rigged = "rigged" in entry
        if not rigged:
            say(None, "no skeleton: only right for a body the rigging service cannot take and tools/hand_rig has no "
                      "solve for yet (bat, snake, dragon); it still needs whole-model flinch, fidget and death clips "
                      "(references/rigging.md, Cannot be rigged)")
        bones = {}
        for clip in CLIPS if rigged else ("flinch", "fidget", "death"):
            path = a.models / f"{name}_{clip}.glb"
            if clip not in entry or not path.exists():
                say(False, f"{clip} clip is missing ({path.name})")
                continue
            d = describe(str(path))
            bones[clip] = d["bone_names"]
            if len(d["clips"]) != 1:
                say(False, f"{path.name} holds {len(d['clips'])} animations, expected one")
                continue
            title, length = d["clips"][0]
            if clip in want:                      # made by tools/add_clip.py or tumble_death.py, which name them
                say(title == NAMES[clip], f"{path.name} animation is called {title!r} (expected {NAMES[clip]!r})")
            if clip in want and want[clip]:
                say(abs(length - want[clip]) < 0.02,
                    f"{path.name} lasts {length:.3f} s; the sprite's {clip} lasts {want[clip]:.3f} s")
            else:
                say(None, f"{path.name} lasts {length:.3f} s (the sprite's walk cycle lasts "
                          f"{seconds(acts.get('walk', [])):.3f} s; the walk and the run may last as long as they like)")
        if rigged:
            d = describe(str(a.models / entry["rigged"]))
            bones["rigged"] = d["bone_names"]
            same = len({tuple(b) for b in bones.values()}) == 1
            say(same, "every file has the same bones" if same else
                "the files do not share one skeleton: " + ", ".join(f"{k} {len(b)}" for k, b in bones.items()))
            arrow = "Arrow" in d["bone_names"] and "BowString" in d["bone_names"]
            if tables.shoots_arrows(monster):
                say(arrow, "it shoots arrows, and has Arrow and BowString bones for fetching one from the quiver" if arrow
                    else "it shoots arrows (monsters.csv) but has no Arrow and BowString bones: its attack does not "
                         "fetch an arrow from the quiver (references/archers.md)")
        for t in entry["tiers"]:
            for key in ("skin", "riggedSkin"):
                if key in t:
                    files.append(t[key])
                    say((a.models / t[key]).exists(), f"tier {t['tier']} {t['name']}: {t[key]}")
        if len(entry["tiers"]) != 3:
            say(False, f"{len(entry['tiers'])} tiers listed, expected A, B and C")
        unlinked = [f for f in files if not (a.godot / f).exists()]
        say(not unlinked, "every file is linked into godot/mm6_redux/models" if not unlinked
            else "not linked into godot/mm6_redux/models: " + ", ".join(unlinked))
    print(f"\n{failed} failed" if failed else "\nnothing failed here; collisions and likeness are for "
          "clip_hits.py and the clip sheets")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
