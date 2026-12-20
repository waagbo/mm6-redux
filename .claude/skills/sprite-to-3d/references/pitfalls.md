# Things that went wrong before

Each of these cost a round with the owner or a wasted generation.

**The generator builds only what the pictures show.** A limb hidden under a cloak in the stand
frame is a missing limb in the model (the Druid). A flyer drawn with wings folded flat comes
out as a slab. Choose the frame, look at the four views, then spend credits.

**The best-looking model is not always the rigged one.** A model regenerated in a T-pose is
smoother and blander than the one made from four sprite views; the owner noticed at once that
"the first looks way better". Keep the four-view model as `<name>.glb`, and use the T-pose
route only where the creature has to be rigged that way.

**`pose_mode: t-pose` drops what the hands hold.** Weapons survive only when the sprite-pose
model is rigged directly, or when the redraw prompt spells out how the item is held and the
result is checked.

**The rig binds a weapon to the body.** Straight from the service, a staff bends with the
spine and fingers resting on a hip drag the skirt along. `fix_rig.py` first, always, on
anything that holds something.

**Library walks swing both arms as if empty.** Sword through the feet, staff into the
backside. `steady_weapon.py`, then look at the side rows of the sheet.

**A death that ends standing, or with the staff upright in the fist.** `--stay` on
`add_clip.py`, then `lay_weapon.py`.

**Clip length.** The service's clips are 2 seconds or more; the sprite's attack is usually
0.75 s. `add_clip.py` retimes from the game's tables; `check_model.py` confirms it.

**Uploads.** `create_upload` wants the exact byte size, and the PUT must carry exactly the
headers it returns (`Content-Type: image/png`, `If-None-Match: *`), within 15 minutes. A 403
means a header or the size differs.

**request_id.** A reused id returns the old result without saying so, which looks like the
service ignoring your new prompt. A fresh id on a call that may still be running pays twice.

**zsh.** `$VAR` is not split into words, and `"$J[..."` is read as a subscript. Build JSON
arguments in Python or a file, not in the shell.

**Godot runs that fail for someone else's reason.** `tools/build_godot.py` in another session
replaces `godot/mm6_redux/assets` while it runs; a self test started then fails on a missing
`scene.json`. Wait for `pgrep -fl "build_godot|--import"` to print nothing, import, test.
Stop only processes you started.

**The old weapon measure is rough.** `steady_weapon.py --measure` tests the weapon against
the nearest skin: it flagged a walk where the bow never came within 5% of the height of the
body, and gave a death "33% deep over 17 keys" where the real cuts were two brief ones. It
also stops on clips with scale tracks and on bodies without hands. Use `clip_hits.py`, which
tests triangle against triangle, and still look.

**What only shows from behind.** A bow through the quiver for a whole run cycle passed three
side views unnoticed. Use the back and top rows.

**A string or strap fused to the body.** Where the sprite's bow string passes close to the
arm and back, the generator joins them; the rig then splits the string between hand and
spine and it tears apart in every clip while looking whole in the stance.

**The plain sprite file is not always tier A.** The Lizard Man's pictures are stored in tier
B's colours and tier A's are in `extracted/sprites/recolored/`. Reference views made from
the wrong files give a model in the wrong tier's colours, and every skin made from it is
then wrong. The skill's scripts choose by palette; do not read the files directly.

**A death that ends in the floor.** Library deaths drop the hips below where the feet stood.
`clip_hits.py` reports it as SINKS.

**Tier colours.** `monster_skins.py` learns the tier B and C colours from the sprite's
palettes and applies them to the texture. A model whose texture drifted far from the sprite's
colours recolours badly; check the `stand` sheet with `--tier b` and `--tier c`.

**A body that floats.** The viewer stands every clip on the ground of the rest pose. A
motion made for other proportions can keep the lowest foot a few centimetres up the whole
time, and nothing but `keep_ground.py --measure` notices: the HD peasants' walks hovered 3-5
cm, a death still lay 7 cm up, the mage walked 2 cm above the ground. Settling him brought his
staff tip 3% into the ground, which the arm then had to lift.

**A long skirt rigged as trousers.** The rigging service binds each half of a long skirt to the
thigh and shin beside it, so every stride drags the hem along and the run parts it into two
legs with heels poking out behind. `skirt_weights.py` makes it hang from the hips.

**Arms inside a body that doubles over.** A deep bend with both hands at the belly hides the
forearms inside the torso (the peasant woman's flinch, hundreds of cutting triangles). The
sprite bent less, with one arm across and the other hanging free.

**The viewer.** It places models by their bounding box and scales them to the sprite's
height, so a model need not be centred or sized. It turns local +Z towards the player, so the
front must be +Z. Whether it plays the clips is decided in `godot/mm6_redux/level.gd`, which
another session maintains: report what it does today, do not rewrite it as part of a
conversion.
