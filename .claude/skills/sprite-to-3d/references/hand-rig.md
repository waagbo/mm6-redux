# A hand-built rig

`tools/hand_rig` builds a creature's skeleton, weights and six clips with a Blender script, in place of the
rigging service. It costs no credits, a rebuild takes five seconds, and every pose is written down as numbers
read off the sprite's frames. Why it exists and how it compares: `docs/adr/0002-rig-creatures-by-hand.md`.

It has one creature kind so far, the female Cannibal (`tools/hand_rig/cannibal_female.py`), a humanoid. The
skeleton in `posing.py` is a humanoid's: a body with other limbs (spider, snake, bat) needs its own bones,
limb solve and gait added there first.

## The files

| File | What it is |
|---|---|
| `build.py` | Blender side: welds the mesh, weights it, runs the creature's file, writes the seven `.glb` files |
| `posing.py` | Turns, limbs that reach, a walk whose feet stand still, curves through key poses. No Blender |
| `<name>.py` | One creature kind: `JOINTS`, `EXTRA_BONES`, `skin(s)`, the clips and `SETTLE`. Copy the female Cannibal's |
| `look.py` | Close-up pictures of a model or a clip at any moment, with a grid for reading joints |

```bash
B=/Applications/Blender.app/Contents/MacOS/Blender
$B -b -P tools/hand_rig/build.py -- <name> --model <scratch>/<name>_dl/<name>.glb --out <scratch>/out    # while working
$B -b -P tools/hand_rig/build.py -- <name>                                          # assets/models/<name>.glb, installed
```

## The order of work

1. **Read the sprite's frames for what hangs where.** Look at every frame large, from the front and the sides.
   The female Cannibal's blade is no sword: it is a tusk strapped to her forearm, with the hand empty. A
   thing bound to the wrong bone looks wrong in every clip.
2. **Place the joints.** Render the model from the front, side and back with `look.py --grid 0.05` and read each
   joint off the grid. Joints lie in the middle of the limb, so check the depth in the side view. The build
   stands the model on y 0.
3. **Build, then correct the weights** in `skin(s)`. Bone heat gets a bare body right. What it cannot know:
   - What is rigid. Give a strapped or held thing wholly (share 1) to its bone; `clip_hits.py` finds it by that.
   - What only touches. The generator fuses a loincloth to a thigh: `s.part(a, b)` cuts them apart
     and closes the hole that leaves in each.
   - What hangs. Cloth gets bones of its own, so that the legs do not drag it.

   Choose vertices by place **and** by colour (`s.saturation`, `s.colour`): a box alone also takes the little toe
   beside a shield's tip. End with `s.soften` over each border, or the skin rips there instead of bending.
4. **Key the clips.** The pose of frame k of n is met in the middle of its share, (k + 0.5) / n. Write directions
   in the world as the sprite shows them. Attack, flinch and fidget start and end in the stance (`none` in the
   tables); a death does not return.
5. **Measure and look, in rounds.** `clip_hits.py` and `clip_skin.py` with `--models <scratch>/out`, then the clip
   sheets, then `look.py` at each moment the checks name. Then install and do SKILL.md's step 5.

## What to know about each clip

- **Walking.** The viewer plays the clip at speed / 1.4, so a second of it covers 1.4 m whatever the creature.
  `stride` is that distance in model units: 1.4 x the clip's seconds x (model height / drawn height in metres). The
  drawn height is the stand sprite's height in pixels x its `spriteScale` in `monsters.json` x 0.01.
- **Running.** Played as it is, whatever the creature's speed, which is twice its walking speed (`speed` in the
  monster table). Tiers differ; make the stride fit the middle one.
- **Feet.** The heel peels off about the ball of the foot (`on_ball`), never about the ankle, which pushes the
  toes into the ground.
- **Arms.** `p.arm` takes the direction of both halves and the way the strapped side faces, and shares the forearm's
  roll with the upper arm so that neither joint is wrung.
- **Cloth over a raised thigh.** Test the cloth against the leg from its middle down, not at its root: a
  point just below the root clears a raised thigh only when the cloth stands out like a shelf.
- **Death.** Name the clip in `SETTLE`, which lets the body down onto the ground. Then check that each limb lies
  on it, not only the lowest point: the Cannibal's heels and shield hung 7 cm up while `keep_ground.py` read 0%.
- **A shield or a hem that reaches the ground** lifts the whole body, in every clip, and the feet hover. It shows
  as a "highest" above 0% in `keep_ground.py --measure`, in a clip without a jump. Aim the arm or the cloth higher.

## What the checks mean here

- `clip_skin.py`: `TEARS` must never appear. Stretch is judged against another creature's (its description has
  the Goblin's figures) and by `look.py` at the worst place it names.
- `CROSSES` between cloth or feathers and the thigh under them is contact, if a close-up shows the one lying on the
  other. A calf on its own thigh in a run is flesh folding. A shin through the other leg is a fault.
