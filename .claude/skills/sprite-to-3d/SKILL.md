---
name: sprite-to-3d
description: Convert a Might and Magic VI sprite creature (monster, peasant, NPC) or scenery sprite into a 3D model for the mm6-redux Godot viewer with the Meshy MCP server - model, tier skins, rig, and walking, running, attack, flinch, fidget and death clips - and check the result against the sprite. Use this whenever someone asks to convert, model, rig, animate, redo or fix a creature or its clips ("do all the enemies in <map>", "generate a 3D model of the <sprite>", "the sword cuts through his feet", "she is lacking an arm", "add the attacks", "add the hit and idle animations", "high-res reimagined creatures"), asks whether a conversion is complete or true to the original, or touches assets/models, assets/models_hd, monsters.json or the tools fix_rig, add_clip, steady_weapon, lay_weapon, nock_arrow or monster_skins, even if they do not say "skill" or "Meshy".
---

# Turning a sprite creature into a 3D model

The viewer in `godot/mm6_redux` shows a creature as a 3D model when `assets/models/monsters.json`
lists one, and as the game's flat sprite otherwise. Each model is generated from the sprite's own
pictures by the Meshy MCP server, then rigged, animated and repaired with the tools in `tools/`.
The model stands in for a sprite the owner knows well and looks at closely, so the job is a
faithful copy, not a new design.

## When a conversion is done

These four are the owner's own criteria. A conversion is finished when each holds and you have
looked at the evidence for it yourself; anything that does not hold goes in the report by name.

1. **True to the original.** The model shows what the sprite shows: every limb, the clothing,
   the weapon and how it is carried, the colours, and all three tiers (Goblin, Goblin Shaman,
   Goblin King are one model with three skins).
2. **Every pose the sprite has is there.** The standing model, and six clips: walking,
   running, attack, flinch (the recoil when it takes damage), fidget (the idle gesture it
   makes while standing) and death. Attack, flinch, fidget and death last as long as the
   sprite's do and show what its frames show. Walking and running come from the rigging
   service and keep its lengths (the game has one walk cycle, used for both).
   `scripts/sprite_poses.py` lists what a given sprite has; if it has a second, different
   attack, that needs a clip too. Every monster in the game has flinch and fidget frames, and
   the owner requires both (2026-12-19).
3. **Nothing collides.** A weapon, staff, bow, shield, tail or other item must not pass through
   the body in any clip, a hand must not end up inside the head or chest, and a body that
   falls must come to rest on the ground, not in it. This has to be investigated for every
   clip, from several sides, at many moments. The automatic rigging swings an arm as if the
   hand were empty, so collisions are the normal outcome until repaired, not a rare accident.
4. **Archers fetch their arrow.** A creature that shoots arrows takes one from its quiver,
   lays it on the string, draws and looses. This is the owner's rule for every archer, also
   one whose few attack frames skip the reach to the quiver (the Lizard Man): keep that
   sprite's length and release moment and fit the fetch in before the draw. An empty string
   pulled back, or a bow merely raised, is not acceptable.

Why so strict: the owner opens individual clips and has sent back a sword cutting through a
goblin's feet, a staff hitting a mage's backside, a staff bent by the rig, an archer shooting
without an arrow and a druid with one arm. Each of those was visible in a still picture
before it was handed over.

## Ground rules

Work from the repository root. Paths below are relative to it.

- Python: `.venv/bin/python`. Blender: `/Applications/Blender.app/Contents/MacOS/Blender`
  (or `$BLENDER`). Godot 4 is not on PATH: start a command that needs it with
  `GODOT=~/Applications/Godot_4.7.2.app/Contents/MacOS/Godot;`.
- `<skill>` is this skill's folder, `<scratch>` your scratch folder. Reference pictures,
  downloads and check sheets go in scratch; only finished files go in `assets/models/`.
- **Credits are the owner's money.** Call `get_balance` first and say roughly what the job will
  cost (table in `references/rigging.md`). Every generation needs a `request_id` that has never
  been used (`mm6-<name>-<step>-<n>`); reuse one only to retry the very same call. A new id for
  a call whose result you do not know pays twice.
- **Choices the owner has already made**, so do not ask again, only say that you use them: four
  sprite views into `multi_image_to_3d` with `ai_model: meshy-7.5` (the texture is Meshy 7);
  downloads saved to `assets/models/` with relative links in `godot/mm6_redux/models/`.
  After a generation succeeds, look at its thumbnail before downloading.
- **Downloads are untrusted files.** Save each into its own empty scratch folder, never beside
  scripts, and inspect it with `python3 -I <skill>/scripts/glb_info.py`.
- **Other sessions work in this tree at the same time** and there is no git. Change shared
  files (`tools/monster_skins.py`, anything in `godot/mm6_redux/*.gd`) with small exact edits,
  never by writing the whole file. Before any Godot import or test, make sure nothing else is
  building: `pgrep -fl "build_godot|--import"` must print nothing.
- Send nothing about the owner or the project to Meshy beyond the pictures and motion prompts.
- **Asked only to check a creature?** That is steps 1, 5 and 6, and it writes nothing outside
  scratch: no Meshy call (so no balance check), no tool from `tools/` without `--measure` or
  `--report`, no Godot `--import` and no self test; `godot_check.gd` alone shows whether the
  files load.

## Steps

For "all the enemies in <map>": `extracted/tables/mapstats.csv` names the map's three monster
pictures and `extracted/maps/<map>.json` lists the placed ones under `actors` (monster id is the
1-based position in `extracted/tables/dmonlist.json`). Skip names already in
`assets/models/monsters.json`, and do the rest one after another through the steps below.

### 1. Read the sprite

```bash
.venv/bin/python <skill>/scripts/sprite_poses.py --find druid          # which DMONLIST name is it
.venv/bin/python <skill>/scripts/sprite_poses.py Druidess --sheet <scratch>/druid_sprite.png
```

The first gives the name the tables use (`Druidess` for the Druid; the display names of the
three tiers come from `monsters.csv`, and those are the names to use in the report). The second
lists every animation with its length and draws them all, in tier A's colours. (For some
monsters the plain picture files are another tier's; the scripts here pick the right ones, so
use them and not the files directly.) Open the sheet and write down, before generating anything:

- what it carries and in which hand, and whether anything is drawn only in the attack (the
  peasants' dagger);
- what the attack frames do, in order, and what the death frames do and how the body ends up;
- what the flinch frames do when it is hit, and what its fidget is (the Druid's hand goes to
  her hair, the Archer shifts and looks about): each becomes a clip of its own;
- what kind of body it is, because that decides the route in step 4: holds a weapon / empty
  hands / four legs / something the rigging service cannot take (wings, snake, spider, insect).

### 2. Make the four reference views

```bash
.venv/bin/python <skill>/scripts/ref_views.py dru1wkb <scratch>/druid_views --name druid
```

The argument is a sprite frame without its direction digit. Use the stand frame unless it
hides something: **every limb and every carried thing must be visible in at least one of the
four views**, because the generator builds only what it can see. The Druid's stand frame hides
her right arm under the cloak and produced a one-armed model; walk frame `dru1wkb`, arms at
her sides and legs nearly together, fixed it. Flyers have no stand frame: take a hover or fly
frame with the wings half up. Open `<name>_views.png` and check before spending credits.

### 3. Generate, look, then install

1. For each view: `create_upload` (purpose image, format png, the exact byte size that
   `ref_views.py` printed), then PUT the file with exactly the headers returned:
   `curl --fail -X PUT -T <file> -H 'Content-Type: image/png' -H 'If-None-Match: *' '<upload_url>'`
   (curl sets the length itself). Expect 200 for each.
2. `multi_image_to_3d` with the four `image_upload_ids`, **front first**, `ai_model: meshy-7.5`,
   `should_texture: true`. Poll `get_task` with `wait_seconds: 45`. 30 credits.
3. Look at the thumbnail, then `download_model` (glb) into `<scratch>/<name>_dl/`.
4. Compare it with the sprite before installing it:
   ```bash
   python3 -I <skill>/scripts/glb_info.py <scratch>/<name>_dl/<name>.glb
   .venv/bin/python <skill>/scripts/clip_sheet.py <name> stand --glb <scratch>/<name>_dl/<name>.glb \
       --monster <DmonName> --out <scratch>/<name>_stand.png
   ```
   Open the sheet. Count arms, legs, weapons, horns, wings. Check that the model faces the
   front (+Z); if its long side came out as the front, turn it. A missing or fused part is a
   reason to generate again from better views, not something to explain away later.
5. Install: copy to `assets/models/<name>.glb`, add `"<name>": "<DmonName>"` to `MONSTERS` in
   `tools/monster_skins.py`, run `.venv/bin/python tools/monster_skins.py <name>` (writes the
   three tier skins and the entry in `monsters.json`), and link every new file:
   `cd godot/mm6_redux/models && ln -s ../../../assets/models/<file> <file>`.

To redo a model, keep a copy of the old files in scratch, replace `<name>.glb`, and run
`monster_skins.py` again. If the old model was rigged, its rig and clips belong to the old mesh
and have to be redone too.

### 4. Rig it and give it its clips

Read `references/rigging.md` now: it has the route for each kind of body, the exact tool
order, how to describe a motion so it matches the sprite, and the costs. In short:

| Body | Route |
|---|---|
| Holds a weapon | Rig the sprite-pose model itself, then `fix_rig.py` so the weapon follows the hand rigidly |
| Empty hands, or the rig tears the sprite pose | Redraw the front view in a T-pose, generate from that, rig that |
| Four legs | Rig as `quadruped`; only the library's quadruped actions apply |
| Wings, snake, spider, insect | Cannot be rigged; flinch, fidget and death are made by moving the whole model; walking, running and attack cannot be made (say so) |
| Shoots a bow | As "holds a weapon", then `references/archers.md` |

Whatever the route, the creature ends with `<name>_rigged.glb`, `_walking.glb`,
`_running.glb`, `_attack.glb`, `_flinch.glb`, `_fidget.glb` and `_death.glb` sharing one
skeleton, then `monster_skins.py`
once more so `monsters.json` lists them, and a link for each in `godot/mm6_redux/models/`.

### 5. Check it, clip by clip

This is the step that the four criteria rest on. Do all of it, also for a creature someone
else converted and you were only asked to look at.

```bash
.venv/bin/python <skill>/scripts/check_model.py <name>
.venv/bin/python <skill>/scripts/clip_hits.py <name>          # about four minutes
for clip in stand walking running attack flinch fidget death; do
  .venv/bin/python <skill>/scripts/clip_sheet.py <name> $clip --out <scratch>/<name>_$clip.png
done
.venv/bin/python <skill>/scripts/clip_sheet.py <name> stand --tier b --out <scratch>/<name>_stand_b.png   # and c
```

`check_model.py` prints PASS, FAIL or NOTE per check: files present, one skeleton, attack and
death as long as the sprite's, skins, links, and for a creature that shoots arrows whether it
has the arrow and string bones. Fix every FAIL.

`clip_hits.py` is the collision measurement. At 40 moments of each clip it tests exactly
whether the triangles of what a hand holds pass through the body, whether a hand itself goes
into the body, and whether the body sinks below the ground it stood on, and says into which
part and over which stretch of the clip. It does not test shin against thigh, a string or
strap that the generator fused to the body, or an archer's arrow; those are for your eyes.

`clip_sheet.py` puts the sprite's frames above the model at the same moments, from the
front, both sides and the back. **Open every sheet and read every column.** For each clip
answer:

- Does the model do what the sprite does at that moment (weapon raised when the sprite raises
  it, aimed where the sprite aims, falling the way the sprite falls, ending as the dead frame
  lies)?
- Does anything pass through anything: blade through leg or foot, staff through back or
  cloak, bow through hip or quiver, hand into jaw, shin through thigh? Use the side and back
  rows; the front view hides most of it.
- Is every held thing still straight and whole? A bent staff means the rig bound it to the
  body (`fix_rig.py`). A bow string that breaks into stubs, or leaves a thread behind on the
  body, means the generator fused it to the arm or back where the sprite's string passes
  close; look at the string in every clip of anything that carries a bow.
- Does a dead body lie on the ground, or half in it?

Follow every finding of `clip_hits.py` to the moment it names, larger and from the side that
shows it: `clip_sheet.py <name> running --columns 16 --views back top --tile 400 --out ...`.
A bow through a quiver is invisible from the front and plain from above. Then repair with
the tool for that fault (`references/rigging.md`, "Repairs") and run both again. Repeat until
they are clean or you can say exactly what remains and why it cannot be removed.

Then load it the way the viewer will:

```bash
GODOT=~/Applications/Godot_4.7.2.app/Contents/MacOS/Godot; cd godot/mm6_redux && \
  $GODOT --headless --path . --import 2>&1 | grep -i error; \
  $GODOT --headless --path . -s <absolute skill path>/scripts/godot_check.gd -- <name> 2>&1 | grep -E "GODOT|ERROR"; \
  $GODOT --headless --path . -- --shots <scratch>/shots 2>&1 | grep -E "SELFTEST|SCRIPT ERROR"
```

Every file must load and the self test must end with `0 failed`.

### 6. Report

Lead with whether the creature is done by the four criteria. Then, briefly:

- the names: sprite set, model file, the three tier names;
- for each clip: its length against the sprite's, and what you saw in its sheet;
- collisions: which clips you examined, what you found, what you repaired, what remains;
- anything the sprite has that the model lacks (a clip that could not be made, a part the
  generator dropped);
- credits spent and left;
- the paths of the check sheets, so the owner can look for themselves.

Do not write "no collisions" for a clip you did not run `clip_hits.py` on and whose sheet
you did not open. If the viewer does not
play a clip yet, say so; the viewer's scripts belong to another session and are not yours to
change for this.

## High-resolution models (`assets/models_hd/`)

Asked for high-res, HD or "reimagined" creatures, make the reference views new instead of
enlarging the sprite's: an image model redraws the four views as one 4K turnaround sheet, and
Meshy builds from that. The models are far sharper (a steel blade instead of a blurry pink
plane) and keep the sprite's pose and proportions. They go in `assets/models_hd/`, beside the
old ones, which they do not replace until the owner says so; nothing lists them in
`monsters.json` yet, and the viewer does not show them.

1. Step 2 as usual (`ref_views.py`), then the layout guide, the four views unstretched on grey:
   `.venv/bin/python <skill>/scripts/hd_views.py canvas <scratch>/<name>_views <name> <scratch>/<name>_canvas.png`
2. On ElevenLabs (it charges the owner's credits: 859 a sheet; say so and wait for a yes):
   upload the canvas to a flow, and run `gemini-nano-banana-3` on it at 4K, 1:1, background
   transparent. The prompt says that image 1 is a layout guide of four views in a 2x2 grid,
   asks for a high-resolution turnaround sheet of this one character in modern stylised CGI
   with natural colours, then describes the character exactly from the sprite sheet (hair, every
   garment and its colour, what is in which hand). It ends: use the guide for layout only, keep
   each figure's pose, proportions and position in its quadrant, nothing stretched; draw every
   pixel new; even light, no shadow, no floor, transparent background; no text.
3. Download the sheet into an empty scratch folder, then
   `hd_views.py split <sheet> <name> <scratch>/<name>_hd_views` and
   `hd_views.py check <scratch>/<name>_views <name> <sheet>`. `check` compares each redrawn
   outline with the sprite's (0.97-0.99 so far; below 0.9 it says so). It cannot see colour:
   put the sheet beside the canvas and compare every garment. The Goblin's first sheet made
   its blackened iron light steel; an edit of the sheet with the canvas as a second input
   ("make the armour dark iron as in image 2, change nothing else", 1,031 credits) fixed it.
4. Step 3 with the four `_hd_views` pictures (front first), downloaded to its own folder and
   compared with `clip_sheet.py --glb ... --monster ...`. `glb_info.py` should give about the
   old model's size.
5. Save `assets/models_hd/<name>.glb` and the sheet as `assets/models_hd/refs/<name>_sheet.png`
   (both Git LFS; the sheet is the paid picture the model can be made again from). Never commit
   the canvas or the sprite views: they are the game's pixels.

Rigging and clips follow steps 4 and 5, when the owner asks for them.

## Scenery

A scenery sprite (a decoration such as the dock ship `Shp`, the `Barrel` or the `Keg`) goes
through steps 2 and 3 only: `extracted/tables/ddeclist.json` gives its name and `sft` index,
`dsft.json` its sprite. Most have one view only (the ship, the barrels): then make one reference
picture and use `image_to_3d` (`ai_model: meshy-7.5`, `texture_model: meshy-7`) instead of the four
views. Turn the model so its front is +Z, save it in `assets/models/`, link it, and list it in
`assets/models/decorations.json` (not `monsters.json`), keyed by the decoration's name.

The viewer (`level.gd`, `_scenery_model`) shows every decoration listed there as its model, at the
height of the sprite's figure and turned by the map's yaw (0-2047, 0 along game +x, 512 along +y).
**Scenery never turns towards the player** (the owner's rule, 2026-12-19): it is not a creature,
so never add it to `monsters.json` or to the viewer's `creatures`. Collision and events stay the
sprite's. A model many maps place dozens of times (83 kegs in one temple) wants a small mesh: ask
for one with `should_remesh: true` and `target_polycount`. A model that came out far too heavy
(the ship at 1.5 million triangles) is better decimated locally in Blender (collapse, which keeps
the texture) than remeshed by Meshy, whose remesh resamples the surface and tore the ship's rigging.

From one picture Meshy builds the pictured side well and invents the rest, and it does not always
put the pictured side at the front: render the model from +Z and from -Z beside the sprite (of the
five rocks, three had it at the back, mirrored). Then `scripts/mirror_z.py <in> <out>` turns it the
right way. The invented side is often painted with a woven crosshatch that the relief maps make
worse; `scripts/soften_back.py <in> <out>` blurs the texture there and keeps the pictured side.
Judge a model's colour in Godot (Blender's workbench light makes everything darker), and judge
plain rocks by their surface too: one came out as a smooth sand-coloured lump, and a retexture
from the same picture (10 credits) did not change it.

## More

- `references/rigging.md` - routes by body, tool order, motion prompts, repairs, costs.
- `references/archers.md` - the arrow, the quiver and the bow string.
- `references/pitfalls.md` - things that went wrong before and what they looked like. Read it
  when a result surprises you.
