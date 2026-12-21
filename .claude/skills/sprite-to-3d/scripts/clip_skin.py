"""What a creature's clips do to its skin: does a seam tear, does the skin stretch or collapse, does one limb
pass through another?

    python clip_skin.py cannibal_female                    # all six clips
    python clip_skin.py goblin death --moments 80

Run from the repository root. Required for a hand-built rig (references/hand-rig.md), whose weights nobody
else has tried, and worth running on any other: clip_hits.py tests what is held, not a shin through a thigh or
a leg through a leg. How to read it:

- TEARS must never appear. Stretch belongs at joints: the figure to compare is another creature's (the HD
  Goblin: 6x and 400 edges in the hand-built attack, 21x and 700 in the service's). An edge far from a joint, or one that
  grows by several per cent of the height, is a vertex weighted to the wrong bone: the line gives its place.
- CROSSES names the two parts and when: look there with clip_sheet.py (--columns, --views). "One limb folding" is
  often a calf against its thigh in a deep crouch, which a body does too.
"""
from clips_in_blender import run

if __name__ == "__main__":
    run("blender_skin.py", "SKIN", ("walking", "running", "attack", "flinch", "fidget", "death"),
        bad=("TEARS", "CROSSES"), clean="no seam tears and no limb crosses")
