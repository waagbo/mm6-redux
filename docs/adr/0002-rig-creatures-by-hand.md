# Rig creatures by hand, with a script

A creature gets a hand-built rig: its skeleton, weights and clips are built by a Blender script in
`tools/hand_rig`, with one file of numbers per creature kind: where the joints are, which parts are rigid or
hang, and the pose at each of the sprite's frames. The Meshy service still makes the model; its rigging and
motions are no longer the first choice. The script costs no credits and follows the sprite's own frames, where the
service offers a library motion or one made from a sentence. The same route is open to bodies that the service
refuses (spider, bat, snake), once the tool has their limbs. The price is judgement: someone has to read joints
off the model and poses off the sprite, and check each round against both.

The service stays the route for four legs and for archers, whose tools (`nock_arrow.py`) are made for its rigs,
and for a humanoid where the hand route does not get there.

Two prototypes and the first real creature decided it, all on 2026-12-21:

- **Spider and Blood Sucker**, which the service cannot rig (prototypes that `tools/hand_rig/spider.py` and
  `bloodsucker.py` have since replaced): all twelve clips without an open seam. The Blood Sucker's wing flaps as one
  stiff sheet, because a fold at the wrist tears at the membrane.
- **Goblin**, which it can (branch `doodle-goblin-rig`), on the same mesh as the service's rig. In the attack the
  worst stretch was 6x against 21x, and the running feet slid 7-8% of the ground's speed against 41%. The
  outline was closer to the sprite's in all six clips. The service's run looked livelier.
- **Female Cannibal**, the first one built with the real tool: tusk and shield strapped to the forearms and a
  loincloth on its own bones, for the 30 credits of her model. By the service's route a humanoid takes about 80.

The files are the same either way (`<name>_rigged.glb` and six clips on one skeleton, a humanoid's with the
service's bone names), so the viewer and the checks do not know which route made them, and creatures already rigged
by the service stay as they are. A body that is not a humanoid has bones of its own names: the viewer reads only
how they hang together, but `clip_hits.py` looks for hands and forearms and so tests only the ground for it.

## Considered options

- **The service for every body it accepts, by hand only for the rest.** Less judgement per creature. But every
  weapon needed repair afterwards (`fix_rig`, `steady_weapon`, `lay_weapon`), and the Goblin's attack had to
  be placed by hand all the same.
- **Whole-model moves for bodies the service refuses** (`tumble_death.py`), as before. No walk, run or attack.
