# A map with ground the tool cannot read

`tools/hd_terrain.py --map <map> --check` names the squares it does not know. As of now
it reads earth (`dirttyl`), grass (`grastyl`, `grdrt*`), volcanic rock (`voltyl`,
`voldrt*`), roads (`drsr*`), shore (`wtrdr*`) and water (`wtrtyl`). That covers
`oute1`, `oute2`, `oute3` and `outd1`. The other outdoor maps also use:

| squares | ground | maps |
| --- | --- | --- |
| `crktyl`, `crk*` | cracked earth | outa1, outa2 |
| `sandtyl`, `sn*` (not `sno*`) | sand | outa2, outa3, outb2, outb3, outc2 |
| `snotyl`, `sno*` | snow | outb1, outc1 |
| `swmtyl`, `swm*` | swamp | outc3, outd3 |
| `troptyl`, `trop*` | tropical | outd2 |

Adding one has not been done yet. This is what it involves and where; none of it is
optional, and each step has a way to see that it worked.

## What has to change

1. **`family()`** in `tools/hd_terrain.py`: return a name for the new squares. Mind
   prefixes that overlap (`sn*` sand against `sno*` snow).
2. **Telling the two materials of a transition square apart** (`Terrain.cover`). Today
   one rule does it: a pixel is "not earth" if green minus red is above -20/255, because
   earth is the only red-brown ground among those handled. Sand and cracked earth are
   red-brown too, so that rule will misread them. Look at the transition squares in
   `extracted/images/bitmaps/` and find a rule that separates the pair, per family.
   Check: `--preview` shows the new ground where the game has it, with the wavy outline
   of the transition squares and not whole squares.
3. **A material** in `MATERIALS` and a layer for it. The shader holds exactly four
   layers (earth, grass, rock, cobbles), and `splat.png` has one channel each for the
   last three plus the shore distance. Every map uses earth, roads and at most two other
   kinds, so four layers are enough, but which two differs per map: the layer list has
   to become per map (written to `terrain.json`, read by `terrain_hd.gd` in place of the
   shared `materials.json` order) while the pictures stay shared in
   `terrain_hd/materials/`, one pair per material, made only when missing.
4. **How the layer behaves** in `terrain_hd.gdshader`. The grass layer is treated as
   something that grows: it gives way on cliffs and at the water, and gets drier and
   lusher patches. The rock layer is not. A new ground needs one of the two behaviours
   or its own (snow lies on everything but steep rock; swamp is wet). Today this is
   tied to the layer's position (`GRASS`, `ROCK`); make it a per-layer uniform.
5. **The shore.** Shore squares are earth and water on every map seen so far. If a map
   has another kind of shore square (check its names), `outlines()` and `rim()` have to
   take those in too.

## How to know it is right

- `--check` says "can be done" and the totals per ground match what the map shows.
- `--preview` from above against `godot/mm6_redux/assets/<map>/minimap.png`.
- The steps of the skill from 3 on, on the new map, and again on every map that already
  has a folder in `terrain_hd/`: their pictures must not have changed.

Update the table above and the "it reads ..." message in `build()` when a ground is added.
