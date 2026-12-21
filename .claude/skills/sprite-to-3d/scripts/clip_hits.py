"""Exact collision test of a creature's clips: does what it holds, or has strapped to a forearm, cut its body,
do its hands go into its body, does it sink into the ground?

    python clip_hits.py lizardman                       # rigged (the stance) and all six clips
    python clip_hits.py goblin attack death --moments 60

Run from the repository root. For every clip it prints which thing cuts which part of the body and over
which stretch of the clip, as shares of the clip's length, so the same moments can be looked up in
clip_sheet.py (--columns, --views back top). A cut reported for the stance is how the model was made
(a hand resting on a hip); a cut in a clip that the stance does not have is the clip's doing.
It does not test the body against itself elsewhere (shin through thigh: clip_skin.py does) nor an
archer's arrow (tools/nock_arrow.py --report): that is for the sheets.
"""
from clips_in_blender import run

if __name__ == "__main__":
    run("blender_hits.py", "HITS", ("rigged", "walking", "running", "attack", "flinch", "fidget", "death"),
        bad=("CUTS", "SINKS"), clean="nothing cuts and nothing sinks")
