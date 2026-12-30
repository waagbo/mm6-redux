# A hand-built rig

`tools/hand_rig` builds a creature's skeleton, weights and six clips with a Blender script, in place of the
rigging service. It costs no credits, a rebuild takes 5 to 25 seconds (with much cloth 90 to 110; name one clip
to build only that, and build several clips side by side), and every pose is written down as numbers read off the sprite's frames. Why it exists and how it compares: `docs/adr/0002-rig-creatures-by-hand.md`.

It builds five kinds of body:

- **A humanoid**, on the rigging service's bones and Blender's bone heat. The female Cannibal
  (`cannibal_female.py`) is the example; for one with a cape, a long tunic or a staff the Cleric (`cleric.py`): read
  "Cloth and a staff"; for one whose cloak goes round the whole body the Thief (`thief.py`): "A cloak that falls"; for
  one in a habit to the floor, or with folded arms, the Monk (`monk.py`): "A habit, and folded arms"; for bare bones,
  or a part that comes off, the Lich (`lich.py`): "Bare bones, and a head that comes off".
- **A body on jointed legs**, whose limbs it finds in the mesh. The Spider (`spider.py`) is the example; what is
  different for it is under "A body that is not humanoid".
- **A flyer**, with wings, a neck and a tail. The Blood Sucker (`bloodsucker.py`) is the example; read "A body that is
  not humanoid" first, then "A flyer".
- **A body without limbs**, that swells, sinks and runs. The Ooze (`ooze.py`) is the example: "A body without limbs".
- **Clothes with no body in them**, that hang in the air. The Ghost (`ghost.py`) is the example: "A shroud with nobody
  in it".

A snake's body on the ground has no solve in `posing.py` yet: add it with the first creature that needs it.

## The files

| File | What it is |
|---|---|
| `build.py` | Blender side: welds the mesh, weights it, runs the creature's file, writes the rigged model and the six clips |
| `posing.py` | Turns, limbs that reach, tables of key poses for arms, wrists, fists and legs, a hand round a staff, a walk and a crawl whose feet stand still, hanging cloth, a wing, a bending neck or tail, curves through key poses. No Blender |
| `limbs.py` | Finds the limbs of a body that is not a humanoid, their centre lines and how bones share their skin. No Blender |
| `cloth.py` | A cloak round the whole body, that falls as cloth over the posed clip. No Blender |
| `blob.py` | A net of bones over a body without limbs, moved by a function of places, and arms that grow out of it. No Blender |
| `<name>.py` | One creature kind: its joints and bones, `skin(s)`, the clips and `SETTLE`. Copy the example of its kind |
| `mend.py` | Repaints, in the model's own texture, what the generator painted in the colour of what it touches |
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
     and closes the hole that leaves in each. An arm under cloth is often fused to the trunk too far down: a raised arm
     then pulls the jerkin's side along as a web. Draw slices through the shoulders, and part the two up to 7 cm below the
     joint (the Thief's `PIT`).
   - What hangs. Cloth gets bones of its own, so that the legs do not drag it.

   Choose vertices by place **and** by colour (`s.saturation`, `s.colour`): a box alone also takes the little toe
   beside a shield's tip. End with `s.soften` over each border, or the skin rips there instead of bending.
4. **Key the clips.** The pose of frame k of n is met in the middle of its share, (k + 0.5) / n. Take n and the names of
   the frames from `sprite_poses.py`: a flinch may begin with the stance frame, and the dead frame is not one of the
   death's n but the pose it ends in. The Monk's two were first keyed a frame too early for that. Write directions
   in the world as the sprite shows them. Attack, flinch and fidget start and end in the stance (`none` in the
   tables); a death does not return.
5. **Measure and look, in rounds.** `clip_hits.py` and `clip_skin.py` with `--models <scratch>/out`, then the clip
   sheets, then `look.py` at each moment the checks name.
6. **Install, and have Godot take the clips as they are.** Its importer samples a clip 30 times a second and then
   drops keys it thinks it can spare. Between those the Spider's legs went 7% of her height into the floor as she
   rolled over, and 3% as she walked, while every check of the files was clean. So link the files, import once
   to get their `.import` files, change two lines in each clip's (not in `_rigged`'s) and import again. Do this
   once: Godot then writes the second of them over several lines. (The female Cannibal is older than this step and still has
   the default settings; her death goes 2.7% into the floor.)

   ```bash
   cd godot/mm6_redux/models && for c in walking running attack flinch fidget death; do
     sed -i '' -e 's/^animation\/fps=.*/animation\/fps=80/' -e \
       's|^_subresources=.*|_subresources={"nodes": {"PATH:AnimationPlayer": {"optimizer/enabled": false}}}|' <name>_$c.glb.import
   done
   ```

   The import says nothing when it did not run (the queue refuses below 3 GB of free disk) or kept the old settings:
   the imported clip must have 80 keys a second and one more, 61 in 0.75 s. Then do SKILL.md's step 5.

## Cloth and a staff

What the Cleric taught: a cape to the floor, a tunic to the knees and a staff.

- **Which piece is which.** The generator fuses cape, tunic, legs and sleeve wherever they touch, and paints one in the
  other's colour, so neither place nor colour alone tells them apart. `sort(s)` names for each piece the skin that is
  surely its own, well inside it, and the rest goes to the piece it is nearest to along the surface
  (`Surface.distance`). Draw slices through the model, coloured by piece, every 2 cm where two pieces meet; a wrong
  triangle there is a thread that stretches across in every step. Where cloth is one with a limb, measure the limb's
  shape there (an ellipse at each height, fitted to its free side) and let that decide; one round radius for both calves
  left tatters on the one and a hole in the cape behind the other.
- **Cut them apart** with `s.part`, the inner pieces first: the tunic from the legs, a hanging sleeve from the side, and
  last the cape from all of them. Cut the cape first and one patch closes calf and tunic together. A patch is flat: where
  the cape's own outer layer dips past it (look from behind) it shows through, and that hole is better left open
  (`bare`), the outer layer being right behind it.
- **Mend the paint first.** Cut free, a calf shows the cape's red. `mend(s)` in the creature's file lists which
  vertices are painted wrong, in which colours, and the right one; run `mend.py <name>` once on the installed model,
  before `monster_skins.py` and the last build (with `STANDS`: mend, build, and then the skins, which are made from the
  `<name>.glb` that the build writes). It writes over the model: keep the download. Where a patch's edge
  shows, give measures instead of a yes or no for each vertex: the edge then runs between the vertices (the Thief).
- **Bones.** Each piece hangs on two chains, left and right, from the bone it is fastened to (`EXTRA_BONES`). Weigh it by
  height along the chain, and from the left chain to the right over some width (`weigh`).
- **Hanging.** `p.drape` lets a chain hang down, or lean out behind, and pushes it clear of `p.balls`: balls along the
  limbs under it, and on the skin of cloth that lies under it. A limb is not round: where its skin stands out past the
  balls (calf, heel) give it one more line, or for the thigh's front balls on its skin (`skins`). Those are for the cloth
  in front alone: they also cover the seat, and stood the tunic's back up in the air in the death. Cloth that kinks at
  its second joint wants a small `fold`, so that it leans out from the belt as a whole. Hang the inner cloth first, then
  the outer over both. The build then smooths the chains from pose to pose (`flow`), always outwards, so that cloth
  neither jumps nor sinks in.
- **Falling in cloth.** `SETTLE` lets the lowest skin down to the ground, and a hem is skin. A tunic longer than his hips
  are high carried the Cleric 50 cm up as he knelt, then dropped him, and no check saw it: something was always at 0%.
  Print, key by key, the hips' height and the lowest skin that is not cloth. Before the staff and the cloth put the body
  down by its own skin (`p.stand`), let the legs trail instead of kneeling, and turn the pelvis with the thighs, so that
  the hem trails along the floor. A cape pressed closer to a body on its face digs its side edges in and lifts him too.
- **A staff** is one with the hand (share 1). `p.grip` puts the fist in a place with the staff pointing a way, and finds
  the arm that bends the wrist least. When the staff points along the forearm no arm does it well: the Cleric's wrist
  turned 150 degrees in the first attack. Print the wrist's angle for each frame, and above about 80 move the fist or the
  elbow; the sprite shows where they are. Print also how far the hand turns from key to key: as the staff swings in line
  with the forearm the solve may spin the fist round it (32 degrees a key as he levelled it). One more pose on the way
  there, with an elbow of its own, halved that. For a staff that stands on the floor, write down where its foot is and where the
  fist is over the ground, and work out the lean from its length (`leaning`): the foot then stays put while the body moves.

## A cloak that falls

What the Thief taught. His cloak wraps both arms and closes before the chest. Chains of bones cannot carry that: a raised
arm lifts it, and under the dead it spreads on the ground. `Cloak` in `cloth.py` lays a net of some 750 points over it, lets
those fall in every clip (weight, wind, the skin and the ground in the way), and turns a coarser net of 120 bones after
them. All of it is worked out at build time; the clips hold plain bone keys.

- **What the file gives**: `CLOAK` (where its bones lie, what its shoulders lie on), `METRE`, `WIND` and `sort(s)` with a piece
  "cloak". `weigh` gives the skin to the net, from the collar down; the hood goes with the head.
- **The shoulders are carried, the rest falls.** A mantle lying on moving shoulders slides off them when it only falls.
  Above `LIES` it goes with the skin it lies on, and below that it hangs more and more freely.
- **The arms' way out decides it.** A hand that goes straight up inside the cloak goes through it. Let it come out low in
  front of the cloak's edge and to the side first, and then up: the edge then slides to the elbow and lies on the arm,
  as on the sprite.
- **And so does their way down.** The arm must come back under the edge: bring the elbow down below the hand. With the
  elbow pointing out and back the edge slips behind it, and at the end of the clip it jumps over the arm in a few keys.
- **Keep the seam clean.** A few triangles of the cloak counted as arm stand off the raised arm as spikes. Compare the one arm
  with the other, mirrored, to find them. In the collar the cloak's two layers and the neck lie 1 to 3 cm apart: draw
  slices through it, coloured by piece. A strip of lining counted as body comes out through the cloth below the collar as a
  pale patch without a weave. No check names it, as such skin belongs to no one limb: look at the chest with `look.py`,
  0.8 wide, in every clip.
- **What the build prints** tells how it went: "moves on at" is how restless the cloak still is in the stance. Above about
  0.02 a second a point jumps between two pieces of skin there, and every clip has that twitch.
- **He lands by his own skin**, not by the cloak's: `SETTLE` leaves the cloak out, and it lies on the ground under him.
  Only what its coarser skin still has below the ground lifts them both (under 1 cm in the Thief's death).
- **The ragdoll.** The viewer makes a body of every bone that is long enough (`creatures.gd`). `stem` names the few
  columns whose bones form long chains, so that the cloak has some; the other bones hang on those.
- **What stays**: grazes of up to 16 triangles at a single moment where an arm turns fast under the cloak or his back hits it on
  the ground. `clip_skin.py` counts the whole net as one limb. More than that is worth another way for the arm: how the
  cloth falls turns on small things, so build four or so variants side by side and take the calmest.

**A weapon that only one clip shows** (the Thief's daggers) is not in the model. `DAGGERS` in his file hangs one in each fist
of that clip. The viewer lays the body's texture on every mesh and places a model by the box round all of them, so
`hold_dagger.py` takes the colours from the body's texture and moves the clip to make up for the bigger box.
`clip_hits.py` tests each of them against the body.

## A habit, and folded arms

What the Monk taught. His habit hides legs and feet, so the generator builds a closed skirt with nothing in it, and in
the stance his arms are folded with the hands in the sleeves, which it can only build fused to the chest.

- **Build him with open arms and fold them in the rig.** The reference sheet shows an attack frame with the arms off the
  body. That model is kept in `assets/models/source/` and named in `MODEL`; `STANDS` names the clip whose first pose is
  written as `<name>.glb`, so that the model without a skeleton stands folded too. The viewer places each file by the
  middle of its own box at rest, and open arms make another box than folded ones: he jumped 10 cm whenever a clip began.
  `build.py` moves every clip to where the standing model is (`hold_dagger.place`).
- **Folded arms** are two wide sleeves in the place of one. `p.squeeze` makes a forearm flatter and narrower along its own
  axes, and the hand is shrunk and drawn back into the sleeve. `SHUT` says where the wrists lie and how much is
  squeezed. The cuffs then lie in each other, which `clip_skin.py` reports as the forearms crossing in every clip;
  see with `look.py` that the bar is closed from the front, both sides and above. Such a bone has scale keys: read a clip
  with them, or the hands look as if they came through.
- **Legs that nobody sees.** `HIDDEN` gives the thighs and shins as capsules. The habit is a `Cloak` that hangs from the
  belt (`shoulders` at the waist, `closed`) and falls over them, and `p.stand` puts him down on them as if they had skin.
  `SETTLE` stays empty for such a body: it does not count cloth, and would let him down until his trunk touches.
- **The hem stays down.** Measure it on the skin, key by key, and not on the net: its lowest corner stays at 0 while
  another part rises 15 cm. What lifted it was, in turn: feet among the hidden limbs (leave them out), a heel or a foot
  lifted as for bare legs (1 cm and 8 degrees are enough), a run gait that kicks back (use the walk's at the run's
  speed), too soft a hold on the shape (`HOLD`), and the last push off the hidden limbs, which `cloth.py` now leaves out.
- **Every hem corner belongs to the cloth.** Sixteen corners counted as body, being farther out than `sort` looked, made
  the cloth burst at 25 units a second. When "moves on at" is large, look for skin that `sort` missed first.
- **Paint by the way the skin faces.** The hood is a thin shell: its dark inside and brown outside lie 1 cm apart, and so
  do cuff and hand. In `mend(s)`, `s.out` tells them apart where place cannot.
- **Falling inside a habit.** On his knees the hidden legs carry him, and the hips went up again as he tipped over them.
  Let him kneel upright, part the knees a little and fall forward between them with the legs trailing behind, and print
  the hips' height: it should only fall. A wide sleeve hangs a hand's breadth below its wrist, so on the ground lay it on
  its side, or it props the shoulder up.
- **Compare a death with the sprite at one scale.** `clip_sheet.py` enlarges every sprite frame to fill its tile, so the
  sheet showed a small heap as large as a body stretched out: he ended nearly twice as wide as the sprite, and it looked
  right. Measure each frame's height and width against the standing one's, and the clip's at the same moments.
- **In the viewer he falls as a ragdoll**, not with this clip (`godot/README.md`, "Fighting"), so look at that too: put one
  on open ground (`herd.add([record, place])`), kill him (`herd.wound(c, 9999)`) and take pictures as he falls and lies.
  The physics gives a squeezed forearm its full size back; the hand stays drawn in, so his sleeves end without hands.
- **An arm that passes close by its shoulder whips**: the elbow turns over in two or three keys. Print how far each wrist
  is from its shoulder, keep that above a third of the arm, and give the elbow's way a row in between.

## Bare bones, and a head that comes off

What the Lich taught: a skeleton in a cuirass, with a loincloth, whose crown and head leave the body as he dies.

- **Every bone is one stiff piece.** `sort(s)` names the pieces, each goes to its bone whole (`s.give`), and `s.part` cuts
  two where they meet. Nothing blends but the cuirass's waist, the neck, the boots and the cloth. Draw the pieces in
  colour from all sides first: a cut leaves a clean ring only where the border between two pieces is one.
- **A joint that opens shows what closes it.** A flat patch at a bent knee looks like a sawn bone. `swell` closes the
  upper piece with a round end instead (0.025 at the knee, 0.015 at the elbow). `like` gives the skin whose colour the
  closing gets: the rim of an arm hole is painted partly as sleeve, partly as shadow.
- **A ring round something** (a crown on a skull) leaves two rings in it when it is cut off. `wall` closes them with one
  wall from ring to ring; the crown's own side stays open (`bare`), as it is a band. Where the generator filled the
  front between the two, count that filling to the crown, and the wall becomes the forehead.
- **A part that comes off** needs only a bone of its own and `Pose.loose`: a share of the way from where its
  parent carries it to a place in the world, so it leaves without a jump. Leave it out of `p.stand`, or the body is held
  up by the head. Lift a crown straight off the skull before it tilts, and give its way as an offset from the skull's
  middle, or it leaves through the bone. In the viewer it stays on: the ragdoll makes bodies only of bones long enough (`LIMB` in
  `creatures.gd`), and a head is not.
- **A narrow loincloth over bare thighs.** Only what lies under its width pushes it, or a thigh kicked out sideways lifts
  it level; and its halves may lag behind each other by 12 degrees at most (`TORN`), or it stretches between them.
- **What `clip_skin.py` says of him.** Stiff ends that turn about one point cross at every joint, in every clip ("one limb
  folding"), and so do the heads of the thighs under the belt and the sleeves in the arm holes. Those stay; look at each
  joint at its widest bend instead. Hands, boots and the two legs must still be clear.
- **Look from below too** when the death lifts the legs: the generator had painted the inside of the belt as bone.
- **Most of him does not change with the tier.** A row in `MATERIALS` with one colour four times keeps a material as it
  is, and keeps its neighbour's colour off it. The sprite's own lit colours for everything washed him out.

## A body that is not humanoid

The creature's file gives its own bones: `JOINTS` and `BONES` for the trunk (the first bone is the root), and
`LIMBS`, for each limb where its tip is, the names of its bones and the trunk's bone it hangs on. Then:

- **Finding the limbs.** `TRUNK` is a few ellipsoids that cover the trunk and cut every limb off at its root. What
  sticks out of them is a limb, known by its tip. Read the tips off `look.py --grid 0.05`; the build says how many
  vertices each limb got, and stops when a tip has none. Compare left with right: numbers far apart mean that a limb
  took skin of the trunk or lost some.
- **Weights.** Each limb's skin goes to its own bones along its centre line and never to another limb's, so legs that
  nearly touch do not drag each other. `BLEND` is how far a joint's bend spreads along the skin, and how far limb and
  trunk blend where they meet. `skin(s)` shares out the trunk.
- **Legs.** Three bones make a leg: root, knee and ankle are found on the centre line. `JointedLeg` keeps each angle as
  near the rest pose as the claw's place allows. Give `prefer` where the pose is far from the stance; without it the
  leg may take a way there that crosses the next one. A body that stands on end wants the legs rolled as well.
- **Standing and lying.** `p.planted(leg, place)` puts the claw's lowest skin there. `p.lying(leg, angles)` lets a
  dead leg down until it touches the ground.
- **The crawl.** Neighbouring legs take turns. A claw sweeps `stride` x `duty`; when that is more than the gap to the
  next leg's claw, the legs cross at the ends of their sweeps. The remedy is two cycles of short steps in the clip.
  `PHASE` spreads the landings, so that at least four claws carry her in the walk.
- **A roll onto the back** turns eight legs through each other. Draw the claws in on their own side first, turn, and
  only then lay them down. Draw each pair in its own way (`GATHERED`): all alike, their knees meet.

## A flyer

- **The wing's bones.** Its limb has three: root, arm and fingers. Give its tip in `LIMBS`, and in `WINGS` the knot, the
  place where its fingers meet. The bones share the skin by the way along it from the shoulder, and all skin
  farther out than the knot hangs on the fingers. Do not cut a wing along a line, as a leg is: the web
  between two fingers then belongs to bones on either side of it, and tears.
- **The wing moves as one sheet.** `p.wing(bones, R)` turns it whole and lets root and arm share the turn, so the
  skin at the shoulder is not wrung. Aim it with two directions in the world, where it points (`span`) and where it
  trails (`chord`), both measured on the model at rest; the right wing mirrors the left. A tip that curls, as the
  sprite's does at both ends of the beat, is not there: a fold at the wrist tore the web in the prototype. Name it as a gap.
- **Reading a beat.** Enlarge the frames of the front and of the side on one baseline, with a grid in the model's units.
  The body goes up and down against the wings, for the Blood Sucker by a third of its height: read that height too, off
  the belly and not off the wing tips. Run the rows through `looped`. Between two rows the directions turn the
  short way, so where the wing passes edge on give it a row of its own.
- **The beat's length.** The viewer plays the walk at speed / 1.4, but never more than 2 times as fast, and the run as
  it is. Make the walk that many times longer than the sprite's beat, so that it is seen at the sprite's pace: 2 times for
  the Blood Sucker, whose tiers fly at 3 to 4 m/s. The drake's fly at 2.4 to 2.8.
- **A neck or a tail** is a chain that `p.curl` bends. A neck that ends in an open mouth goes in `HOLLOW` with the way it
  points: its farthest skin lies inside the mouth, and the centre line would turn back into it. The mouth's rim
  has a bone of its own (`CUTS`), scaled to open it; `clip_skin.py` then counts thousands of stretched edges
  there, which are meant.
- **Its ground is below its feet.** The viewer draws a model as high above its place as the sprite's canvas is
  empty below the figure. `monster_skins.py` writes that as `hover` for flyers, a share of the height, so run it before the
  first build. The build, `keep_ground.py` and `clip_hits.py` then take the ground from there: a clip may go below
  y 0, and no part goes below the real ground.
- **Its death falls.** Take the last row of the body below the ground it hovers over and leave the clip out of
  `SETTLE`: the build stops it there. In `SETTLE` it would lie on the ground from the first key. Then see
  that every part lies down, both wings too, and that the body rises no higher than the sprite's on the way.
  A tail that lashes from one side to the other passes straight down and lifts the whole body; curl it up for that moment.

## A body without limbs

What the Ooze taught: a flat slab that runs as a heap, grows an arm out of its middle and bursts.

- **The clips say nothing of bones.** The file gives a `NET` (how far its bones are apart, on the top and underneath) and
  each clip calls `NET.mould(pose, shape)`, where `shape` takes places on the body at rest and gives where they go.
  The bones follow it, and the build says how far the skin is from the shape at worst, and how much of it is far
  off. What the shape folds or stretches most is the worst; look at it in a close-up. Try the hardest clip on a
  plain slab of the sprite's measures before paying for a sheet.
- **Write the shape in the sprite's pixels.** The Ooze's is drawn from about 10 degrees above, so a place's height in the
  picture is y + 26 - 0.17 z. Side views give z, the front view x.
- **An arm** (`Arm`, `Tube`) takes the skin of a disc on the top. Discs must not overlap. It ends in half a ball round
  the last place of its line, so the tip is that much farther. Let it come up as a mound that stands upright and bend
  it only when it has wholly grown: skin that is half flat turns inside out when an arm leans over. Between two poses
  its pieces must turn (`pieces` in `ooze.py`): when the points of its line went straight, a tip that swung over shrank
  through its own arm, and a thorn shot out of the Ooze between two of the sprite's frames. No check said so. Read
  the columns between the sprite's frames too, and expect a distance from the shape that jumps in the build's report.
- **All bones start at the root's point.** So the viewer finds no body to make a ragdoll of and shows the death clip,
  where bones at their own places would give it a stiff board that tips over. The price is that a bone which turns
  far from one key to the next swings its skin through the floor between them. `Net.follow` spreads such turns; if
  `clip_hits.py` says SINKS at a single moment, look there for a shape that jumps.
- **A flat body's size.** The viewer makes a model as high as the sprite's picture, and a picture from above is higher
  than a slab is. `SEEN` adds a mark that nobody sees at that height (the Ooze: 87 pixels for a slab of 43); without it
  the slab would become twice as large each way. The checks give their shares of the height with the mark, so for
  the Ooze's own height each counts double: 1% there is 2% of the slab. `WET` is how rough the skin is, 0.25 for slime.
- **No coarser meshes for the distance** in the clips that stretch the skin (the Ooze's attack, flinch and death): set
  `meshes/generate_lods=false` in their `.import` files. Godot judges by the skin at rest which triangles nobody will
  miss, and drops those that `finer` cut for the arm; seven metres away its tip was a prism.
- **Normals of its own for each of those clips** (`STRETCHED` in the creature's file, `normals.py`). Godot turns a
  normal with the bone's matrix as it is, so where a bone stretches the skin, the skin is shaded with its lumps too
  steep: the Ooze's arm was 55 degrees off on average and looked like crumpled foil, now it is 15. The clip sheets do
  not show this, because Blender works the normals out anew: look at the arm in the viewer, close up.
- **Keep a thin floor.** Where the top sinks (a crater, a puddle), leave a fifth of the height above the underside, or
  the two cross.

## A shroud with nobody in it

What the Ghost taught: a skull and two bare forearms in a torn shroud, no trunk and no legs, hanging in the air. Read "A
body without limbs" first, for the net.

- **Moulded, not let fall.** `cloth.py` needs a body for the cloth to fall on, and here there is none. So the shroud is
  a `blob.Net`, and each clip's function says where its cloth goes. An armature that only the creature's file knows
  (`FIGURE`, posed as any humanoid) carries skull and arms; `worn` moves the cloth on an arm with it, and the cloth under
  the arm less and less the farther down it hangs. `swayed` swings tail and tatters, `swept` lets the sleeve trail, `strewn`
  throws strands up.
- **Take the outline from the sprite, height by height.** By eye the clips looked right, yet the hem opened half as far as
  the sprite's and the attack's sleeve trailed twice as far. How far the sprite's outline goes to the left and right of the
  head, at every tenth of its height in each of the six frames, beside the same of the posed model, shows it in numbers.
- **Two layers, 0.014 apart.** White outside, dark inside: wherever they swap, the lining shows as flecks with hard
  edges. `ONE_SIDED = True` in his file ends that: `mend.py` then has only the outside of the skin drawn, and a lining that comes
  through turns its back to whoever looks. It needs a closed skin, two triangles at every edge, and `mend.py` stops at an
  open one. Beside that, three things keep the layers in order, for a swap still moves the shading: turn the cloth with
  the line that it follows (`ridge`, `heading`); keep its thickness whatever the shape says (`Shroud.mould`); give both layers
  the weights of the place midway between them (`midway`).
- **What falls below the ground runs out along it.** Cut off at the ground, tail and hem are pressed flat and turn inside out.
- **A sleeve's end goes with the forearm bone**, not the net, whose bones are 0.115 apart: too wide for an elbow. Before
  that the cuff stretched 25 times and the bones stuck out through it. A raised arm still stretches it, up to 14 times in
  the attack.
- **Name stiff bones for what they are not.** `clip_hits.py` and `keep_ground.py` take a bone called `RightHand` for an arm with
  a length, and stop with an error when all bones start at one point. Hence `Skull`, `RightBones`, `RightFingers`.
- **The generator lines the cloth in the colour of its outside.** `mend(s)` paints it by which way the skin faces (`inwards`):
  towards the other sheet below, the arm in the sleeve, the neck in the hood. Run it once, on the untouched download.
- **No coarser meshes for the distance** in any of his files, the standing ones included (`meshes/generate_lods=false`): from
  about ten metres Godot's coarser cloth let the lining through in black flecks. His lining is dyed lighter than the
  sprite's, for the viewer shades it darker.
- **He hovers**, so `monsters.json` has his `hover`, and `keep_ground.py` shows +3 to +17% in every clip but the death.
  Never settle him.

## What to know about each clip

- **Walking.** The viewer plays the clip at speed / 1.4, so a second of it covers 1.4 m whatever the creature.
  `stride` is that distance in model units: 1.4 x the clip's seconds x (model height / drawn height in metres). The
  drawn height is the stand sprite's height in pixels x its `spriteScale` in `monsters.json` x 0.01.
- **Running.** Played as it is, whatever the creature's speed, which is twice its walking speed (`speed` in the
  monster table). Tiers differ; make the stride fit the middle one.
- **Tiers of different size.** One clip serves all three, and its steps grow with the model while the creature's
  speed does not. When the drawn heights differ (0.67, 0.86 and 1.06 m for the Spider), fit the middle tier and name
  in the report how much the others' feet slide: a fifth to a third of the ground's speed, for hers.
- **Feet.** The heel peels off about the ball of the foot (`on_ball`), never about the ankle, which pushes the
  toes into the ground.
- **Arms.** `p.arm` takes the direction of both halves and the way the strapped side faces, and shares the forearm's
  roll with the upper arm so that neither joint is wrung.
- **Cloth over a raised thigh.** Test the cloth against the leg from its middle down, not at its root: a
  point just below the root clears a raised thigh only when the cloth stands out like a shelf.
- **Death.** Name the clip in `SETTLE`, which lets the body down onto the ground (not a flyer's: "A flyer"; nor that of
  a body whose legs are hidden: "A habit"; nor that of one that is off the ground as it falls, or loses a part: "Bare
  bones"; `p.stand` puts those down). Then check that each limb lies on it, not only the lowest point: the Cannibal's heels and shield hung 7 cm up while `keep_ground.py` read 0%.
- **A shield or a hem that reaches the ground** lifts the whole body, in every clip, and the feet hover. It shows
  as a "highest" above 0% in `keep_ground.py --measure`, in a clip without a jump. Aim the arm or the cloth higher.

## What the checks mean here

- `clip_hits.py` finds what hands and forearms carry by the humanoid's bone names. For any other body it tests only
  the ground; `clip_skin.py` is the one that finds limbs passing through each other or the body.
- `clip_skin.py`: `TEARS` must never appear. Stretch is judged against another creature's (its description has
  the Goblin's figures) and by `look.py` at the worst place it names.
- `CROSSES` counts knees and elbows since the Spider; before that a joint's skin was left out, and creatures
  checked then (the Goblin, the female Cannibal) show crossings now that nobody had seen.
- For a net of bones every arm counts as a limb and the rest as one more. A handful of triangle pairs beside an arm's
  disc, on the rim, is a pucker of the skin (the Ooze's walk: 6 of 56,000 triangles); more than that is a fold.
  An arm is one part to it, so it cannot tell when an arm passes through itself: look at a hoop from several sides.
- `CROSSES` between cloth or feathers and the thigh under them is contact, if a close-up shows the one lying on the
  other. A calf on its own thigh in a run is flesh folding. A shin through the other leg is a fault.
