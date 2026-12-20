# A map with ground the tool cannot read

`tools/hd_terrain.py --map <map> --check` names the squares it does not know. As of now
it reads earth (`dirttyl`), grass (`grastyl`, `grdrt*`), volcanic rock (`voltyl`,
`voldrt*`), tropical ground (`troptyl`, `trop*`), swamp (`swmtyl`, `swmdr*`), roads
(`drsr*`), shore (`wtrdr*`) and water (`wtrtyl`). That covers `oute1`, `oute2`, `oute3`,
`outd1`, `outd2`, `outd3` and `outc3`. The other outdoor maps also use:

| squares | ground | maps |
| --- | --- | --- |
| `crktyl`, `crk*` | cracked earth | outa1, outa2 |
| `sandtyl`, `sn*` (not `sno*`) | sand | outa2, outa3, outb2, outb3, outc2 |
| `snotyl`, `sno*` | snow | outb1, outc1 |

Tropical ground (Bootleg Bay, `outd2`) was the first added, swamp (Castle Ironfist,
`outd3`) the second; what was done for each is below each step. None of the steps is optional, and each has a way to see that it worked.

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
   *Tropical:* green leaves over red-brown earth, so the existing rule holds, by a wide
   margin (measured over all `trop*` squares: 95 % of the leaf pixels have green minus
   red above +0.067, 95 % of the earth pixels below -0.094). `cover()` now fills the
   map's two layers by name.
   *Swamp:* green moss and teal pools over red-brown earth: the same rule holds (moss
   and pools at +0.055 or more, earth at -0.13 or less).
3. **A material** in `MATERIALS`, and the new kind in `KINDS`. The shader holds four
   layers: earth, the map's two other kinds, cobbles; `splat.png` has a channel for each
   of the last three plus the shore distance. Which two kinds is per map
   (`Terrain.layers()`: the kinds the map uses, in `KINDS` order, filled up with grass
   and rock). The list is written to `terrain.json` as `layers` and `terrain_hd.gd`
   reads it; a `terrain.json` without it means dirt, grass, rock, cobble. The pictures
   stay shared in `terrain_hd/materials/`, one pair per material, made only when missing.
   A map with three kinds besides earth is refused. *Swamp:* Castle Ironfist has grass
   and swamp, so its layers are dirt, grass, swamp, cobble.
   Check: the "shared pictures" line names the new pair as made and every other picture
   as kept, and `shasum` of the old ones is unchanged.
4. **How the layer behaves** in `terrain_hd.gdshader`. The grass layer is treated as
   something that grows: it gives way on cliffs and at the water, and gets drier and
   lusher patches. The rock layer is not. A new ground needs one of the two behaviours
   or its own (snow lies on everything but steep rock; swamp is wet). It is the
   per-layer uniform `grows`, set from `terrain.json`'s `layers` (`GROWS` in the tool
   names the kinds that grow). *Tropical* grows, like grass. A third behaviour needs
   its own uniform beside `grows`. *Swamp* grows too (on Castle Ironfist's steep hills
   about 15 % of it gives way to earth, against 11 % of the grass there). Its wetness
   is in the material instead (`WET` in the tool): the pools, told from the moss by
   blue minus red, are made flat, smooth and shiny in `swamp_a/_n.png`.
5. **The shore.** Shore squares are earth and water on every map seen so far. If a map
   has another kind of shore square (check its names), `outlines()` and `rim()` have to
   take those in too. *Tropical:* Bootleg Bay's 572 shore squares are all `wtrdr*`.
   *Swamp:* so are Castle Ironfist's 964.

## How to know it is right

- `--check` says "can be done" and the totals per ground match what the map shows.
- `--preview` from above against `godot/mm6_redux/assets/<map>/minimap.png`.
- The steps of the skill from 3 on, on the new map, and again on every map that already
  has a folder in `terrain_hd/`: their pictures must not have changed. Take their
  pictures before the change; between two runs the sky, the water and the creatures
  differ anyway, the ground and the buildings must not.
- A view of the new ground up close: the tool adds a view `leaves` at the tropical
  transition square nearest the map's middle; a new ground wants one of its own. Swamp
  lies on slopes as often as not, and the nearest one looked into a bank: `swamp` takes
  the transition square on the most level ground instead.
- `--preview` tints water by its depth, so a narrow river (Castle Ironfist's, two or
  three squares wide, about 1.3 m deep) looks like a dry bed there. The viewer draws it
  as water; judge water in the screenshots, not the preview.

Update the table above and the "it reads ..." message in `build()` when a ground is added.
