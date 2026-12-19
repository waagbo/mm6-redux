# Archers: the arrow, the quiver and the string

A creature that shoots a bow is not finished when its attack clip raises the bow. The game's
attack frames show the hand going to the quiver first, and the owner requires the model to do
the same: take an arrow from the quiver, lay it on the string, draw, loose.

The rule holds for every creature that shoots arrows (`sprite_poses.py` says so, from the
missile column of `monsters.csv`; `check_model.py` fails one without the arrow bones), also
where the sprite's few frames go from the hip straight to the bow. So far only the Archer
meets it; the Lizard Man does not.

## What the sprite does

`sprite_poses.py Archer` gives the attack as 1.1875 s (19 ticks of 1/16 s). Its frames, in
ticks: stance 0 to 3, hand to the quiver 3 to 6, arrow brought to the bow and laid on 6 to 11,
full draw aimed at the viewer 11 to 14, loosed with the bow still up and the string hand
flung out 14 to 17, back to the stance 17 to 19. Another archer may differ: read its own
frames.

## The tool

```bash
.venv/bin/python tools/nock_arrow.py archer            # rebuilds all five archer files
.venv/bin/python tools/nock_arrow.py archer --report   # also lists where the arrow comes near the body
```

It starts from `assets/models/source/<name>_rigged_plain.glb` and `_attack_plain.glb`, which
it saves the first time it runs, so it can be repeated after changing its numbers. It

- adds an arrow in the quiver on a bone `Arrow`, in all five files, so every clip carries it;
- replaces the bow string with one that a bone `BowString` pulls into a V;
- rebuilds the attack: the body turns side-on so the bow points where the model faces, the
  string arm is solved to reach the quiver, pull the arrow out along the quiver, swing it to
  the string and draw; the arrow leaves on the sprite's release tick and is hidden in flight.

Order matters: run `fix_rig.py`, `add_clip.py` and `steady_weapon.py` first, `nock_arrow.py`
last. It puts the arrow in the quiver of every clip file that exists (walking, running,
flinch, fidget, death) and rebuilds the attack, so a clip made after it needs it run again. Running one of the others on an archer afterwards undoes it; run `nock_arrow.py` again.

## A new archer

The tool was written on one model. The moments (`T_*`, `WARP`, the windows) follow the
archer's sprite ticks and the places (`QUIVER_MOUTH`, `QUIVER_DEEP`, `QUIVER_TOP`, the way
points of the hand) were measured on her mesh, as shares of her height. For another creature:

1. Measure on its rigged model where the quiver's mouth and bottom are, which side the bow is
   held on, and the string's line (the tool fits the string itself; the quiver it cannot find).
   Check first that the string is whole: on the Lizard Man the generator fused its middle
   into the forearm and back, the rig bound that stretch to the body, and the string breaks
   into two stubs and a thread at the waist as soon as the arm moves. The tool replaces the
   string, but its removal of the old one looks only at the hand and forearm of the bow arm.
2. Take the ticks from that creature's own attack frames.
3. Give the tool those numbers per creature, by small exact edits (other sessions share the
   file), keeping the existing archer's output unchanged; rerun it on `archer` and compare
   `glb_info.py` output before and after to be sure.

## Checking

- `check_model.py <name>` notes the `Arrow` and `BowString` bones and that all files share
  one skeleton.
- `clip_sheet.py <name> attack --columns 19 --out ...` gives one column per tick. Follow the
  string hand: at the quiver, arrow rising out of it, arrow on the string resting over the bow
  hand, string in a V at full draw, arrow gone and string straight after the release.
- `--report` lists each moment the held arrow is inside the body and by how much. Brief
  grazes of the shoulder as the arrow leaves the quiver have been accepted; an arrow through
  the head, chest or bow arm has not.
- The other clips: the arrow sits in the quiver and the bow does not cross the hips,
  legs or quiver. A bow carried level at the hip is the usual offender in running, and it
  shows only from behind or above (`clip_sheet.py ... --views back top`).
- The aim: at full draw the bow is upright and the arrow points where the model faces. A
  collision repair that turned the upper arm out leaves the shot going off to the side.

The rig has no finger bones, so the hand cannot close on the arrow. Say so in the report
rather than leave it to be found.
