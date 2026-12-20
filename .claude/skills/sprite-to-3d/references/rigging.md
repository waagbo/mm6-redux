# Rigging and clips

Contents: [What it costs](#what-it-costs) · [Holds a weapon](#holds-a-weapon) ·
[Empty hands](#empty-hands-the-t-pose-route) · [Four legs](#four-legs) ·
[Cannot be rigged](#cannot-be-rigged) · [Describing a motion](#describing-a-motion) ·
[add_clip.py](#add_clippy) · [Repairs](#repairs)

All tools are run from the repository root with `.venv/bin/python tools/<tool>.py <name> ...`
and have a full description at the top of their file. Files the service returns go to scratch
first; only `add_clip.py` and the copies you make of the rigged, walking and running files
write into `assets/models/`.

## What it costs

| Call | Credits |
|---|---|
| 4K reference sheet, `gemini-nano-banana-3` on ElevenLabs (`hd-views.md`) | 859 ElevenLabs |
| An edit of that sheet with two input pictures | 1,031 ElevenLabs |
| `multi_image_to_3d` or `image_to_3d`, textured | 30 |
| `image_to_image` with `nano-banana-3` (T-pose redraw) | 4 |
| `check_rigging` | 1 |
| `rig_model` (walking and running come with it) | 5 |
| `text_to_motion`, mode prime | 10 |
| `animate_model`, per action or motion | 3 |

A humanoid from nothing to all six clips is about 80 credits when the sprite-pose model can be
rigged and about 115 by the T-pose route (flinch and fidget add a motion or library action
each); allow one retry of a motion. `get_balance` has the
current prices.

## Holds a weapon

The model was generated in the sprite's stance with the weapon in its hand, as one mesh.

1. `check_rigging` on the model's task, then `rig_model` with the `animation_type` it gives
   (`biped`). If it refuses or the rigged model is torn, use the T-pose route below.
2. `download_model` three times from the rigging task: plain (`<name>_rigged.glb`), with
   `animation: walking` (`<name>_walking.glb`) and with `animation: running`
   (`<name>_running.glb`). Check each in scratch, then copy to `assets/models/`.
3. `fix_rig.py <name>`: binds the weapon rigidly to the hand. Without it the staff bends and
   the sword stretches, because the rig binds a weapon to every bone it passes.
4. `steady_weapon.py <name>`: holds the weapon arm near the sprite's carry in walking and
   running, so the weapon stops sweeping through the legs.
5. Attack: `text_to_motion` describing the sprite's attack frames, `animate_model` with its
   `motion_task_id`, download to scratch, `add_clip.py <name> attack <raw.glb>`, then
   `steady_weapon.py <name> --clips attack --bend`.
6. Death: a library action from `list_animations` (rig_type biped, category Fighting, or search
   "dying", "fall", "knock"; ids 8 and 181 to 190 are deaths), chosen to fall the way the
   sprite falls. `animate_model` with `action_ids`, download, then
   `add_clip.py <name> death <raw.glb> --cut <from> <to> --stand 0.15 --stay`, then
   `lay_weapon.py <name>` so the weapon ends lying beside the body, not standing in the fist.
7. Flinch and fidget, as in [Flinch and fidget](#flinch-and-fidget) below, then
   `steady_weapon.py <name> --clips flinch fidget --bend` if the weapon arm moves in them.
8. `monster_skins.py <name>`, link the new files, then the checks in SKILL.md step 5.

`pose_mode: t-pose` on a generation removes what the hands hold, which is why a creature with
a weapon is rigged in the sprite's own pose where the service accepts it.

## Empty hands: the T-pose route

For peasants and other unarmed humanoids, and for any humanoid the service refuses or tears in
the sprite's pose.

First try the four redrawn HD views themselves: `multi_image_to_3d` with them (front first),
`ai_model: meshy-7.5` and `pose_mode: t-pose` (30 credits) builds the same character standing in
a T-pose, with the HD look on every side. It worked for both New Sorpigal peasants, the woman
with her hands clasped included. Compare its thumbnail and a `clip_sheet.py --glb` render with
the sprite (clothes, colours, hair), then go on at step 3. Where it does not hold up, redraw:

1. Upload the front view and call `image_to_image` (`ai_model: nano-banana-3`) to redraw the
   same character in a T-pose. Name every garment and colour in the prompt so nothing is
   reinvented, for example: "Redraw this exact character in a T-pose for 3D character rigging:
   standing straight and facing the camera, both arms stretched out horizontally to the sides
   with open hands, legs straight and clearly apart with a visible gap between them. Keep the
   same face and short brown hair, green short-sleeved tunic with brown arm bands, brown
   leather belt with buckle, beige trousers and brown shoes, and the same 1990s pre-rendered 3D
   game art style. Full body in frame, plain white background, no shadows." Look at the result:
   it must be the same character.
2. `image_to_3d` from that picture's URL with `ai_model: meshy-7.5`, `texture_model: meshy-7`,
   `pose_mode: t-pose`.
3. `check_rigging`, `rig_model`, download rigged, walking and running as above. There is no
   weapon, so `fix_rig.py` and `steady_weapon.py` are not needed.
4. Attack, death, flinch and fidget as above. An item the sprite shows only while attacking
   is added to that clip afterwards (`hold_dagger.py` puts a dagger in the right hand).
5. `monster_skins.py <name>`: the rigged model has its own texture, so it gets
   `<name>_rigged_skin_*.jpg` of its own. `<name>.glb`, the sprite-pose model, stays as the
   standing model.

If a T-pose creature does carry something (the hermit's staff), say in the redraw prompt how
it is held, at arm's length and clear of the body, and check that the generated model still
has it.

## Four legs

`rig_model` with `animation_type: quadruped`. A quadruped rig plays only the library's
quadruped actions, never a `text_to_motion` motion: `list_animations` with
`rig_type: quadruped` and pick walk, run, an attack (bite, pounce) and a death by their
previews (the rat uses walk 1061 and run 1058; deaths 1250 and 1180 exist), and for flinch and
fidget the library's quadruped hit or hurt reactions and idles (search "hit", "hurt", "idle",
"sniff", "scratch"), chosen by what the sprite's frames show. Each goes through
`animate_model` and, for attack, flinch, fidget and death, `add_clip.py`.

## Cannot be rigged

Bats, snakes, spiders, insects and dragons: `check_rigging` answers that the body is neither
biped nor quadruped. They keep the standing model. `tumble_death.py` makes
`<name>_death.glb` by moving the whole model the way the death frames show (add the creature
and its move to `MOVES` in that tool). Flinch and fidget are made the same way, as whole-model
moves of the sprite's length: a flinch is a jolt back and a shudder that returns to where it
started, a fidget the small bob, sway or turn its fidget frames show. `tumble_death.py` makes
only deaths today; teach it these two by the same pattern (a move per creature, written to
`<name>_flinch.glb` and `<name>_fidget.glb` with animations "Flinch" and "Fidget"), keeping
its death output unchanged, and say in the report that you extended it. Where the fidget is
drawn with the same frames as the stand or flight (the bat's is), the fidget clip repeats
that movement. Walking, running and attack cannot be made this way: report that plainly as
the part of criterion 2 that is not met, and do not fake them.

## Flinch and fidget

Both start and end in the creature's stance, so the viewer can play them from standing and
return to it: give `add_clip.py` `--stand 0.15` and never `--stay`.

- **Flinch** (`add_clip.py <name> flinch <raw.glb> --stand 0.15`): the recoil when it takes
  damage. Read the frames: most creatures jerk back, raise the arms or turn the head away and
  recover. The library's reactions (`list_animations`, search "hit", "react", "hurt",
  "damage") often fit; a motion from words when none does: "A person standing in place is hit
  in the chest: the upper body jerks back, the arms come up in front of the face, then they
  recover to standing." The game's flinch lasts as long as its frames (0.75 s for most),
  so take the sharp part of a longer action with `--cut`.
- **Fidget** (`add_clip.py <name> fidget <raw.glb> --stand 0.15`): the idle gesture it makes
  while standing. These differ per creature and are worth reading closely: the Druid
  touches her hair, the Archer shifts and looks about. Describe what the frames show as a
  motion from words; a generic idle from the library seldom matches.

Held weapons stay in hand in both, and must clear the body as in every other clip.

## Describing a motion

`text_to_motion` takes at most 400 characters and a duration of at least 2 seconds;
`add_clip.py` retimes the result to the sprite's length afterwards. Describe what the sprite's
frames show, in order, for a generic person, with the feet planted and a return to standing:

> A fighter stands in place with feet planted, holding a sword in the right hand. He raises
> the sword high above his right shoulder, then slashes it diagonally down across his body to
> the lower left with a straight arm, and returns to standing.

Say which hand, where the weapon starts and ends, and what the body must not do ("his back
stays straight and upright the whole time; he does not bend over or crouch") when a first try
does it. A caster's attack is a described gesture too (hands together at the waist, right hand
raised overhead, thrown forward); the spell's light is the viewer's business, not the clip's.

## add_clip.py

It copies only the motion from the service's file onto `<name>_rigged.glb` (which carries the
repaired weights), names the clip, and retimes it to the sprite's length from the game's
tables. Options worth knowing:

- `--stand 0.15` start and end in the model's own stance, eased over that share of the clip.
  Use it when the model's rest pose is the sprite's stance.
- `--cut <from> <to>` keep only that stretch of the motion, in its own seconds. A library
  death often begins with a stagger the sprite does not have.
- `--stay` do not return to the rest pose at the end. Every death needs it.
- `--soften <bones> --keep 0.5` halve how far those bones leave their first pose, for a
  motion that bends the spine more than the sprite does.
- `--travel 0.3` keep that share of how far the motion carries the character over the ground.
- `--seconds 1.2` give the length yourself.

## Repairs

| What the sheet shows | Tool |
|---|---|
| Staff, sword or bow bends or stretches | `fix_rig.py <name>` |
| Weapon passes through legs, feet, back or cloak while walking or running | `steady_weapon.py <name>` |
| The same in an attack or death, where the arm's motion must stay | `steady_weapon.py <name> --clips attack --bend` |
| The body lies in the ground at the end of a death | `add_clip.py ... --travel` with a smaller share, another `--cut`, or another death action |
| The body hovers above the ground (`keep_ground.py <name> --measure`: lowest moment above about +0.5%) | `keep_ground.py <name> --clips walking attack flinch fidget death --settle keys`; for a run `--clips running --settle once`, which keeps its flight. Then look for a staff tip pushed into the ground |
| A long skirt is dragged by the legs, parts into trouser legs, or shows a heel through its back | `skirt_weights.py <name>` (its description has the peasant woman's settings per clip) |
| Hands vanish into a body that doubles over | Follow the sprite more closely: it usually has one arm across the belly and the other hanging free, and bends less far than a library action |
| Which keys a repair tool itself thinks are bad, changing nothing | `steady_weapon.py <name> --clips walking running attack flinch fidget death --measure` (rough: it has been wrong in both directions; `clip_hits.py` is the measurement) |
| Weapon stands upright out of the fist of a dead body | `lay_weapon.py <name>` |
| Attack sprite shows a dagger the model lacks | `hold_dagger.py <name>` |
| The motion itself is wrong for the sprite | a new `text_to_motion` with a sharper description, or another library action |

A tool marks a clip it has changed and skips it on a second run, so to try again start from
the clip as `add_clip.py` wrote it. If no tool removes a collision, the usual cause is the
motion: an arm that crosses the body with a long weapon cannot be bent clear, and a different
motion can.
