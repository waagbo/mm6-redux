"""Exact collision test of a creature's clips: does what it holds cut its body, do its hands go into
its body, does it sink into the ground?

    python clip_hits.py lizardman                       # rigged (the stance) and all six clips
    python clip_hits.py goblin attack death --moments 60

Run from the repository root. For every clip it prints which thing cuts which part of the body and over
which stretch of the clip, as shares of the clip's length, so the same moments can be looked up in
clip_sheet.py (--columns, --views back top). A cut reported for the stance is how the model was made
(a hand resting on a hip); a cut in a clip that the stance does not have is the clip's doing. All five
files take about four minutes.
It does not test the body against itself elsewhere (shin through thigh) nor an archer's arrow
(tools/nock_arrow.py --report): those are for the sheets.
"""
import argparse
import os
import shutil
import subprocess
import sys
from pathlib import Path

BLENDER = os.environ.get("BLENDER") or shutil.which("blender") or "/Applications/Blender.app/Contents/MacOS/Blender"
CLIPS = ("rigged", "walking", "running", "attack", "flinch", "fidget", "death")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("name")
    ap.add_argument("clips", nargs="*", default=list(CLIPS))
    ap.add_argument("--moments", type=int, default=40)
    ap.add_argument("--models", type=Path, default=Path("assets/models"))
    a = ap.parse_args()
    cuts = 0
    for clip in a.clips:
        path = a.models / f"{a.name}_{clip}.glb"
        if not path.exists():
            print(f"== {path.name}: no such file")
            continue
        run = subprocess.run([BLENDER, "-b", "-P", str(Path(__file__).parent / "blender_hits.py"), "--",
                              str(path), str(a.moments)], capture_output=True, text=True)
        lines = [l[5:] for l in run.stdout.splitlines() if l.startswith("HITS ")]
        print(f"== {path.name}" + (" (the stance)" if clip == "rigged" else ""))
        if not lines:
            print("   Blender gave no answer:\n" + run.stdout[-800:] + run.stderr[-800:])
        for l in lines:
            cuts += l.startswith(("CUTS", "SINKS"))
            print("   " + l)
    print(f"\n{cuts} findings to look at in the clip sheets" if cuts else "\nnothing cuts and nothing sinks")


if __name__ == "__main__":
    main()
