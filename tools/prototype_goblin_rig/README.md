# PROTOTYPE: a hand-built rig for the HD Goblin, against the rigging service's (throwaway)

This is an experiment from 2026-12-21. It lives on the throwaway branch `doodle-goblin-rig` and is not meant for
main. It follows the Spider and Blood Sucker doodle (branch `doodle-hand-rig`), which asked the same of bodies
the service cannot rig at all.

**Question.** For a body the service *can* rig, the HD Goblin: does a scripted Blender armature with hand-keyed
clips give better results than the service's rig and clips? How long does it take?

**Answer.** Yes, for five of the six clips. Running is the exception: the service's library run looks livelier.

- **Same mesh.** Both rigs move the same 30,000 triangles, because the hand rig starts from the service's
  `goblin_rigged.glb` with its skeleton and weights thrown away.
- **Deformation.** The hand rig stretches half as many edges or fewer. Its worst stretch is 2–3.5× smaller in
  the attack, flinch and death.
- **Ground and feet.** Nothing sinks. In the viewer the feet do not skate: the run slides 7–8% against the
  service's 41%.
- **True to the sprite.** Its outlines are closer to the sprite's frames in every clip. The service's death
  kneels upright and ends with its arms in; the hand death follows all five frames.
- **Time.** About 18 minutes of agent time to six collision-free clips, and 27 minutes to the final set.
  - A rebuild of the rig and all six clips takes 3 s.
  - It costs no credits. The service's route is about 80 Meshy credits a humanoid.
  - For this Goblin the service's route also needed a second pull request (#45). There the attack had to be
    placed by hand anyway, in four rounds.

## What it measured

The service's files are the installed ones (`assets/models/goblin_*.glb`). Both rigs face the same checks.

### Collisions and ground

- **Collisions** (`clip_hits.py`, 40 moments): nothing cuts and nothing sinks, in all six clips of both rigs.
  - The hand rig got there in two rounds against the sheets, plus four small fixes.
  - The service's clips were repaired in earlier pull requests: `fix_rig`, `steady_weapon`, `lay_weapon`, and
    hand-placed IK for the attack.
- **Ground** (`keep_ground.py --measure`, the lowest moment against the goblin's height):

  | Rig     | Walk          | Flinch | Death          |
  |---------|---------------|--------|----------------|
  | Hand    | −0.4% … +0.2% | 0%     | 0% … +2.8%     |
  | Service | −1.3% … +1.5% | −1.0%  | −1.0% … +1.7%  |

### Deformation

`tear_check.py`, 40 moments, 52,892 edges. Each cell gives the edges past 1.4×, the worst stretch, and the
triangles collapsed below a quarter of their area. The seam gap is 0.000 mm in all twelve clips.

| Clip    | Hand              | Service              |
|---------|-------------------|----------------------|
| walking | 47 / 2.6× / 9     | 203 / 3.1× / 41      |
| running | 333 / 4.6× / 84   | 307 / 5.2× / 81      |
| attack  | 372 / 6.0× / 111  | 680 / 21.2× / 130    |
| flinch  | 422 / 5.7× / 219  | 927 / 12.2× / 314    |
| fidget  | 0 / 1.3× / 0      | 1 / 1.4× / 0         |
| death   | 658 / 5.6× / 75   | 1,415 / 14.0× / 662  |

The service's worst edges sit where `fix_rig.py` splits the sword hand from the hip and collapses the triangles
between them: they stretch as the hand leaves.

### Feet in the viewer

`foot_slide.py` measures the ball joint while the foot is planted, against the speed the viewer carries the
goblin forward. The Goblin walks at 1.6 m/s with speed scale 1.6/1.4, and runs at twice that, unscaled. One model
unit is 0.874 m.

| Rig     | Walking         | Running         |
|---------|-----------------|-----------------|
| Hand    | 5–6% of the speed | 7–8%          |
| Service | 8–9%            | 41%: its feet skate |

### Outline against the sprite

`outline.py` compares silhouettes from the front, as intersection over union. One fit per rig puts the stand
sprite on the rest pose; the stand itself scores 0.880. Walks keep their best cyclic offset, and running is
compared with the walk frames, as the game plays them.

| Clip    | Hand  | Service |
|---------|-------|---------|
| walking | 0.711 | 0.606   |
| running | 0.688 | 0.593   |
| attack  | 0.694 | 0.634   |
| flinch  | 0.614 | 0.574   |
| fidget  | 0.873 | 0.863   |
| death   | 0.504 | 0.438   |

### By eye, from the clip sheets

- **Walking.** The hand rig carries the blade down and out, as the sprite does. The service's points it straight
  ahead, and its feet cross onto one line.
- **Running.** The service's library run is the better one: it has knee drive and pumping arms. The hand run is a
  hunched scurry, although its feet hold the ground.
- **Attack.** Both follow the frames: across the belly, cocked over the left shoulder, flat sweep to the right.
  The service's twists the body more. Its shoulder pad bulges at the back; the hand rig's keeps its shape.
- **Flinch.** Both are close. The hand rig throws the sword arm out to the side, as the sprite does; the
  service's holds it in front.
- **Death.** The hand rig goes hunched, deeper bow, down on all fours, then face down with the arms spread, as
  in the dead frame. The service's library death kneels upright and ends with the arms in.

### Loading

A Godot 4.7 run-time load (`godot_load.gd`) found every file with 27 bones. The clip lengths are the sprite's:
0.750 s and 0.625 s, and 0.637 s for the run.

## Timing

Agent wall clock on 2026-12-21. Most of each step was reading the sheets.

| Clock | Step |
|-------|------|
| 20:31–20:37 | Joints. Orthographic renders with a 5 cm grid. 15 joints read by eye, 12 moved to the centre of mesh slices. |
| 20:37–20:41 | `goblin_rig.py` and a first draft of all six clips. The first build took 2.8 s, the bone heat 0.5 s. |
| 20:41–20:48 | Two rounds against the sheets. The death was rebuilt with IK and the heel-off fixed; the run and walk were changed and the attack poses moved. Four collision fixes followed: the free hand was routed round the thigh and head, the blade lifted. |
| 20:48 | **All six clips free of collisions.** |
| 20:48–20:58 | Outline scoring, a flatter dead pose, and 80 fps so the lengths come out exact. |
| 20:58–21:09 | The final measurement pass. About 10 minutes of it was spent waiting in the shared queue. |

- A rebuild takes 3 s.
- A full check pass takes 2–3 minutes: collisions for seven files, tears, ground.
- A pair of clip sheets takes about 5 s.

The service's route was not timed here. It has more steps, and each service call waits minutes:

1. `rig_model`, then the walking and running downloads.
2. `text_to_motion` and `animate_model` per clip, or a library death.
3. `add_clip`, `fix_rig`, `steady_weapon`, `lay_weapon`, `keep_ground`.
4. For this Goblin, pull request #45 rebuilt the attack: `text_to_motion` made a forehand (13 credits), so the
   clip was placed by hand in four rounds.

## Not settled here

- **Scope.** This is one creature, measured by the agent that built it.
- **Not yet checked:** the owner has not looked, and the clips have not been seen in the viewer, only loaded in
  Godot.
- **The run** needs more than a formula to match a captured motion.
- **Skirts.** Bone heat binds the kilt to the thighs, as the service does. The Goblin's kilt is short. A long
  skirt still needs `skirt_weights.py`, or its own weights.
- **Joints are read by eye for each creature:** heights from renders, centres from slices. That took about 6
  minutes here.

## Learned, for a real tool

- **Start from a bare mesh.** Weld the UV-seam copies before weighting. Blender's bone heat weighted every vertex
  of this fused mesh at the first try, in 0.5 s.
- **Held things.** Cut a 6 cm ball round the grip: whatever falls off is the sword. Bind it, and the ball, wholly
  to the hand.
- **Fit the repo's tools:**
  - Keep the service's bone names, plus the leaf bones `*HandMiddle4`, `*Toe_End` and `HeadTop_End`.
    `fix_rig.plan`, `keep_ground` and `clip_hits` look for them.
  - Export every key alike (`export_optimize_animation_size=False`); `steady_weapon.Clip` expects it.
  - Key at 80 fps, so 0.625 s and 0.75 s are whole frames.
- **Feet.**
  - The heel peels off about the ball of the foot, not the ankle, with the toes kept level. About the ankle,
    the toes sank 8.7 cm.
  - The stride comes from the viewer's speed: 1.2 units for a 0.75 s walk cycle, 2.32 for a 0.633 s run cycle.
- **Arms.**
  - The IK elbow pole comes from the rest pose. A fixed pole twisted the free hand into the thigh at the
    clip's first moments.
  - Free hands go out and round before they come back.
- **Deaths.** Settle the body onto the ground from the bow onward. Lay the arms out flat, or the chest props up
  on them.

## Run it

From the repository root (`S` is a scratch folder):

    blender -b -P tools/prototype_goblin_rig/goblin_rig.py -- assets/models/goblin_rigged.glb \
        tools/prototype_goblin_rig/joints.json $S/out [clip ...]
    S=$S tools/prototype_goblin_rig/metrics.sh $S/out hand        # clip_hits, keep_ground, tear_check
    blender -b -P tools/prototype_goblin_rig/foot_slide.py -- $S/out/goblin_walking.glb 1.602   # run: 3.661
    .venv/bin/python tools/prototype_goblin_rig/outline.py $S/out hand
    S=$S tools/prototype_goblin_rig/sheets.sh hand $S/out walking attack death

The first command writes `goblin_rigged.glb` and `goblin_<clip>.glb`, in the viewer's layout. Joints are
remade with `dump.py`, `ortho.py` + `grid.py` (to read heights), then `joints.py` with `eye.json`. Run the
heavier checks through `tools/queue.py`. `tear_check.py` is a copy from `doodle-hand-rig`.
