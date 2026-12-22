"""What clip_hits.py and clip_skin.py share: measure a creature's clips with a Blender script, several at a time."""
import argparse
import json
import os
import shutil
import subprocess
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

BLENDER = os.environ.get("BLENDER") or shutil.which("blender") or "/Applications/Blender.app/Contents/MacOS/Blender"


def run(script, tag, clips, bad, clean):
    """Read the command line, run `script` on every clip and print the lines it starts with `tag`. Lines that
    start with one of `bad` are findings; `clean` is what to say when there are none."""
    ap = argparse.ArgumentParser()
    ap.add_argument("name")
    ap.add_argument("clips", nargs="*", default=list(clips))
    ap.add_argument("--moments", type=int, default=40)
    ap.add_argument("--models", type=Path, default=Path("assets/models"))
    ap.add_argument("--jobs", type=int, default=3, help="clips measured at the same time")
    a = ap.parse_args()
    listing = next((p for p in (a.models / "monsters.json", Path("assets/models/monsters.json")) if p.exists()), None)
    hover = json.loads(listing.read_text()).get(a.name, {}).get("hover", 0) if listing else 0

    def measure(clip):
        path = a.models / f"{a.name}_{clip}.glb"
        if not path.exists():
            return [f"== {path.name}: no such file"], 0, True
        ran = subprocess.run([BLENDER, "-b", "-P", str(Path(__file__).parent / script), "--", str(path),
                              str(a.moments), str(hover)], capture_output=True, text=True)
        lines = [line[len(tag) + 1:] for line in ran.stdout.splitlines() if line.startswith(tag + " ")]
        title = f"== {path.name}" + (" (the stance)" if clip == "rigged" else "")
        if not lines:
            return [title, "   Blender gave no answer:\n" + ran.stdout[-800:] + ran.stderr[-800:]], 0, True
        return [title] + ["   " + line for line in lines], sum(line.startswith(bad) for line in lines), False

    findings, unmeasured = 0, 0
    with ThreadPoolExecutor(a.jobs) as pool:
        for lines, found, missing in pool.map(measure, a.clips):
            print("\n".join(lines), flush=True)
            findings += found
            unmeasured += missing
    print(f"\n{findings} findings to look at in the clip sheets" if findings else
          f"\n{clean}" + (" in the others" if unmeasured else ""))
    if unmeasured:
        print(f"{unmeasured} files were not measured")
