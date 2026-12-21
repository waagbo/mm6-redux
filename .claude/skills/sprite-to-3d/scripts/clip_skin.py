"""What a creature's clips do to its skin: does a seam tear, does the skin stretch or collapse, does one limb
pass through another?

    python clip_skin.py cannibal_female                    # all six clips
    python clip_skin.py spider death --moments 80

Run from the repository root. Required for a rig built by hand (references/hand-rig.md), whose weights nobody
else has tried, and worth running on any other: clip_hits.py tests what is held, not a shin through a thigh or
a leg through a leg. How to read it:

- TEARS must never appear. Stretch belongs at joints: the figure to compare is another creature's (the HD
  Goblin: 6x and 400 edges in the hand-built attack, 21x and 700 in the service's). An edge far from a joint, or one that
  grows by several per cent of the height, is a vertex weighted to the wrong bone: the line gives its place.
- CROSSES names the two parts and when: look there with clip_sheet.py (--columns, --views). "One limb folding" is
  often a calf against its thigh in a deep crouch, which a body does too.
"""
import argparse
import os
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

BLENDER = os.environ.get("BLENDER") or shutil.which("blender") or "/Applications/Blender.app/Contents/MacOS/Blender"
CLIPS = ("walking", "running", "attack", "flinch", "fidget", "death")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("name")
    ap.add_argument("clips", nargs="*", default=list(CLIPS))
    ap.add_argument("--moments", type=int, default=40)
    ap.add_argument("--models", type=Path, default=Path("assets/models"))
    ap.add_argument("--jobs", type=int, default=3, help="clips measured at the same time")
    a = ap.parse_args()

    def measure(clip):
        path = a.models / f"{a.name}_{clip}.glb"
        if not path.exists():
            return [f"== {path.name}: no such file"], 1
        run = subprocess.run([BLENDER, "-b", "-P", str(Path(__file__).parent / "blender_skin.py"), "--", str(path),
                              str(a.moments)], capture_output=True, text=True)
        lines = [l[5:] for l in run.stdout.splitlines() if l.startswith("SKIN ")]
        if not lines:
            return [f"== {path.name}: Blender gave no answer", run.stdout[-800:] + run.stderr[-800:]], 1
        return [f"== {path.name}"] + ["   " + l for l in lines], sum(l.startswith(("TEARS", "CROSSES")) for l in lines)

    findings = 0
    with ThreadPoolExecutor(a.jobs) as pool:
        for lines, bad in pool.map(measure, a.clips):
            print("\n".join(lines), flush=True)
            findings += bad
    print(f"\n{findings} findings to look at in the clip sheets" if findings else "\nno seam tears and no limb crosses")
    sys.exit(0)


if __name__ == "__main__":
    main()
