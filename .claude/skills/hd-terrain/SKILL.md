---
name: hd-terrain
description: Make or remake the high resolution terrain (once called the experimental terrain) of an outdoor map in the mm6-redux Godot viewer (the ground it shows by default; Shift+G switches to the game's own), and check it against the game's own ground. Use this whenever someone asks for high-res, HD, modern or experimental terrain, ground, shoreline or water for a map (New Sorpigal, Misty Islands, any out*.odm map), wants another map "done like New Sorpigal", or wants to change how that terrain looks, even if they do not name tools/hd_terrain.py.
---

# High resolution terrain for an outdoor map

The viewer in `godot/mm6_redux` can show an outdoor map with a rebuilt ground instead of
the game's 128 x 128 grid: finer heights, a sea bed, ground materials blended per pixel,
and the game's own ragged water line with its blue-grey rim. One tool makes the data,
the viewer loads whatever is there. Your job is to run it for the map asked for, check
the result with your own eyes, and report.

Work from the repository root. Paths below are relative to it.

- Python: `.venv/bin/python`
- Godot 4 is not on PATH. The commands below write `$GODOT` for it; a shell variable
  does not survive from one command to the next, so start each command with
  `GODOT=~/Applications/Godot_4.7.2.app/Contents/MacOS/Godot;`. Each Godot run goes through
  the queue all worktrees share (`tools/queue.py`, see CLAUDE.md), as written below.
- `<scratch>` is your scratch folder. Nothing made while checking belongs in the repository.
- Map names are the game's file stems: `oute3` New Sorpigal, `oute2` Misty Islands,
  `outd2` Bootleg Bay, `outd3` Castle Ironfist. Those four have high resolution terrain
  (`HD_MAPS` in the `Makefile`).
  `godot/mm6_redux/assets/world.json` lists the maps of the current build with their titles.

## Steps

### 1. See whether the map can be done

```bash
.venv/bin/python tools/hd_terrain.py --map <map> --check
```

It answers in a line and writes nothing. Three outcomes:

- **"can be done"**: go on.
- **"ground this tool cannot read"**: the map has snow, sand, cracked earth or
  another ground the tool has not been taught. Stop and tell the user which squares, or, if they asked for
  that map knowing this, read `references/new-ground.md`. It is real work, not a flag.
- **Pictures missing**: the game's bitmaps have not been extracted. That is the
  project's extraction step (see `README.md`), not something to work around.

The map also has to be part of the viewer build (`godot/mm6_redux/assets/<map>/`
exists). If it is not, say so: adding it means `tools/build_godot.py --maps ...`, which
rewrites all of `assets/` and takes a while, so ask before running it.

### 2. Make the terrain

```bash
.venv/bin/python tools/hd_terrain.py --map <map> --preview <scratch>/<map>_preview.png
```

About fifteen seconds. It writes `godot/mm6_redux/terrain_hd/<map>/` (that map's heights,
material map, shading, shore outlines, `terrain.json`, and `buildings.gltf`: the
buildings that are drawn differently on this ground, see below) and prints what it did;
the line `written to ...` at the end means it finished. A map that already has a folder is simply
made again. Open the preview: it is the whole map from above and shows at once if land,
water or roads are in the wrong place. In it, dark rectangles are the shade under
buildings and bridges, dark dots the shade under trees, and the brown band along every
coast is the earth of the game's shore squares.

**Textures that are already in place stay as they are.** The ground materials and the
shader patterns are the same for every map and live in
`godot/mm6_redux/terrain_hd/materials/`. The tool makes only the ones that are missing
and prints which it made and which it kept; for a second map the line should read
"0 made (none), 13 already there and kept". That line is the evidence to quote; for proof,
compare `shasum godot/mm6_redux/terrain_hd/materials/*` from before and after. Leave it
that way:

- Do not pass `--remake-textures` unless the user asks for the materials to be made
  again. It replaces pictures that every other map's terrain also uses.
- Do not run `tools/hd_textures.py` or any upscaling service for this. The materials
  are made from the upscaled squares in `assets/textures_hd/` where those exist and
  from the game's own squares where they do not; both work. Upscaling spends the user's
  paid credits, so it happens only when they ask for it.
- Do not delete `terrain_hd/materials/` to "start clean".

### 3. Let Godot take in the new pictures

```bash
python3 tools/queue.py -- $GODOT --headless --path godot/mm6_redux --import
```

Without this the viewer cannot load the map's new `splat.png`, `shade.png` and
`buildings.gltf` and the test fails with load errors that look like something else. Afterwards the map's folder
holds `splat.png.import` and `shade.png.import`. It is safe beside a running viewer;
that viewer shows the new terrain once it is restarted.

### 4. Check it

First the checks, without a window:

```bash
python3 tools/queue.py -- $GODOT --headless --path godot/mm6_redux -- --map <map> --terrain <scratch>/<map>_check 2>&1 | tee <scratch>/<map>_check.log
```

The last line must read `SELFTEST n passed, 0 failed, ...`. It loads the map with the
game's ground and with the new one and checks that the creatures are the same and stand
on the ground, that the collision shape follows the heights, that one can stand and
walk, that the buildings made for this ground are shown in their new shape and walked
into in the game's own, and that switching back restores everything. A `FAIL` line says what is wrong; fix
the cause, do not report around it. Without a window every screenshot is skipped, and
the line says so ("16 screenshots skipped"); here that is expected, and the folder named
after `--terrain` (the argument is required) stays empty. How many creatures a map holds
is rolled anew on every run, within the range the test prints.

Then the pictures, which need a real window. It comes to the front for about half a
minute; that is part of the job and needs no asking.

```bash
python3 tools/queue.py --window -- $GODOT --path godot/mm6_redux --resolution 1280x720 --always-on-top -- --map <map> --terrain <scratch>/<map>_shots 2>&1 | tee <scratch>/<map>_shots.log
.venv/bin/python .claude/skills/hd-terrain/scripts/compare.py <scratch>/<map>_shots
```

The test saves each view twice, `game_<view>.png` and `hd_<view>.png`; `compare.py`
stacks them (game above, new below) as `compare_<view>.png`. `start` is the map's start
marker; the others the tool picked from the map and wrote to `terrain.json`: `above`,
`shore`, `rim`, `bay`, `hill`, and, where the map has them, `road`, `meet`, `leaves`
(tropical ground) and `swamp` (where swamp meets earth, on the most level ground); then one
of each kind of building that was drawn again, `b_<kind>` (`b_antiflye3w` is New
Sorpigal's dragon tower). The pictures are made even while the window is covered.
`--only <start of a view's name>` after `--terrain <dir>` takes just those views, e.g.
`--only b_` for the buildings.

A water's edge or distant ground cannot be judged at that size. For a close look,
`compare.py <folder> --zoom <view> <x> <y>` writes `zoom_<view>.png`: the part around
that point (shares of width and height from the top left) three times enlarged, game
left, new right.

**Look at the pictures.** The numbers passing says the ground can be walked on, not that
it looks right. What to look for:

- `rim`, `shore`: the water's edge has the same ragged outline as in the game's picture
  above it, with a thin blue-grey rim of even width on the land side and an unbroken
  line of foam. Only the corners of the coast's 5 m steps differ: they are rounded by
  about a metre on purpose (`ROUNDING` in the tool). A
  smooth or straight edge, water lying on dry land, bare bed with no water where the
  game has water, foam that stops short, or a dark gap at the edge is a fault. Zoom in
  for this. The nearest metre of `rim` is blurred in both pictures; judge further in.
- `above`, `bay`: land and water where the game has them; shallows that deepen away
  from the shore without straight steps of colour.
- `road`, `meet`: cobbles under the road, grass and earth where the game has them, their
  borders broken up instead of square.
- `hill`: slopes without terraces; a cliff, if the view has one, shows earth and not
  stretched grass.
- Everything that is not ground (buildings, trees, creatures, ships) is in the same
  place in both pictures and none of it floats or is buried.
- `b_...`: what the game builds on a circle from up to eight flat sides (towers,
  lighthouses, fountains, gate pillars) keeps its flat sides in the lower picture, with
  every corner between them rounded, all the way up and down the roof; with more sides
  (wells) it is round. The texture stays where it was. A wall or house whose foot hangs
  in the air in the upper picture goes down into the ground in the lower one, except
  under what stands on wheels (Bootleg Bay's circus wagons stay open underneath). Faults: a
  building with square corners that bulges or has rounded corners; a sharp corner left
  on a tower; sky showing through a seam; a curtain under a bridge or a pier that closes
  what was open.
- `button` (New Sorpigal): the dragon tower's red button and keyhole sit on its flat west
  side exactly as in the upper picture, with the rounded corner beside them.

Meant to differ from the game, so not faults: the sea bed showing through clear shallow
water; steep faces in earth where the game paints grass down them, dark where they face
away from the sun; soft shade under trees and beside buildings; cobbles and grass
losing contrast with distance; ripples instead of the game's bright net on the water.
Report one of these only if it is so strong that it hides the ground.

### 5. Report

Say what was made and what was kept (quote the "shared pictures" line), the test's last
line, and what you saw in the pictures, including anything that looks wrong; name the
compare pictures worth opening by full path. Tell the user how to see it themselves:

```bash
$GODOT --path godot/mm6_redux -- --map <map>
```

The viewer starts on the high resolution ground; **Shift+G** outdoors switches between the two
grounds, and `--original-terrain` starts on the game's own.

## Working beside others

Several sessions and the user's own viewer often use this project at once.

- Before a test run, look for another build: `ps aux | grep -E "build_godot|hd_terrain" | grep -v grep`.
  A `build_godot.py` in progress empties `assets/` and makes any test fail with JSON
  errors; wait for it and run step 3 again.
- A running viewer is probably the user's. Stop only programs you started.
- `main.gd`, `level.gd` and `selftest.gd` are edited by other sessions too: re-read
  before changing them and change little.

## Changing how the terrain looks

The pieces, should the task be to improve the result and not only to produce it:

- `tools/hd_terrain.py`: everything baked. Its docstring lists each file it writes; the
  constants at the top (mesh density, bank, strand, shore reach) carry their reasons.
- `godot/mm6_redux/shaders/terrain_hd.gdshader`, `water_hd.gdshader`: how ground and
  water are drawn. Both read the water line with the same `water_line()`; keep them
  identical or water and rim part company.
- `godot/mm6_redux/terrain_hd.gd`: loads the data, builds mesh and collision shape.
- `tools/hd_buildings.py`: which buildings are round or stand in the air, and the shape
  drawn for them (the terrain tool runs it; `level.gd` shows the shapes while this
  ground is on and keeps the game's model for walking into and clicking on).
- `godot/README.md`, "High resolution terrain": the design and its known limits.

After any such change, make the terrain again for every map that has a folder in
`terrain_hd/` and repeat step 4 for each; a change tuned on one map's shore can break
another's. `references/pitfalls.md` lists the mistakes already made once.
