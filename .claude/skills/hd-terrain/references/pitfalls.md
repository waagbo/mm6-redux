# Mistakes already made once

Each of these cost time while the New Sorpigal terrain was built. They are here so a
change to the generator or the shaders does not bring them back.

## Water line

- **The water sheet must use the game's outline, not the ground's height.** The mesh has
  a point every 1.28 m; the game's shore squares draw the water line at 4 cm. The line
  therefore comes from `shore_index.r8` (which kind of shore square each map square is)
  and `shore_tiles.r8` (each kind's outline as distances). If the water instead ends
  where the mesh rises through sea level, the shore turns into straight edges.
- **Check from above and at eye level.** From above the ground's rim alone can look like
  a correct shoreline while the water ignores the outline. A debug colour on the water
  (`ALBEDO = vec3(1, 0, 1); ALPHA = present;`) shows where it really is.
- **`beyond > 0.0` is true inside the map on this GPU.** In `water_hd.gdshader`,
  `length(at - clamp(at, 0, 1))` is only nearly zero; the test is `> 0.01`. With `> 0.0`
  the whole sea counted as "outside the map" and the outline was never read.
- **The rim belongs to the land side only** (-0.10 to 0.27 m of the line). Without a
  lower bound the whole sea bed took the rim's colour and the rim had nothing to stand
  out against.
- **The rounding of the staircase is added to the game's line, not put in its place.**
  The first version drew a strongly smoothed line of its own: no staircase, but no
  ragged edge either, and the user missed that edge. Now `shore_wide.rg8` holds only how far
  to move the game's line at each spot (the difference of two smoothed lines, so it is
  nothing along a straight shore), `ROUNDING` = 1.2 m. The user asked for it gentler
  than that first version; raise it with care.
- **Two distances added are no longer a distance.** Where the line is moved its
  steepness is not one metre per metre, and a rim "0.27 m wide" came out three times
  that. `in_metres()` in both shaders divides by the steepness.
- **Rim width and colour are measured, not chosen**: about 20 cm, sRGB about
  (0.26, 0.28, 0.28), the mean of the land pixels nearest the water in the `wtrdr*`
  squares. The generator measures the colour per map (`Terrain.rim`).

## Sea bed

- **A strand runs along the whole shore: level ground 3 cm under the surface, 1.92 m
  to either side of the water line** (`SHALLOW`, `STRAND`). Both halves matter. If a
  triangle the line crosses rises above the surface, the water the outline asks for is
  missing there: bare bed, and foam that stops short. If it falls away, the land part of
  it (over which no water is drawn) becomes a window onto the deep bed beyond: a dark
  hole at the tip of every spit when seen at a glancing angle.
- **No crease in the bed.** A sudden change of slope shows through the water as a
  straight line. The fall starts gradually (`gentle`), is limited by distance from the
  strand, and the bed is blurred.
- **Dry land stays dry.** Ground the game holds at exactly sea level gets a beach a few
  centimetres high, or noise dips it under and puddles appear inland.

## Baked shade

- **Only buildings stand in the way of the sky, besides the ground itself.** Taking
  `max(ground, built)` with `built` = 0 where nothing stands put a lid at height 0 over
  the whole sea bed and shaded it black.
- **A tower counts as no taller than a house** (6 m) and the sky map never goes below
  0.3; a tall thin tower otherwise smears shade across half a hill.

## Buildings

- **A wall that hangs in the air is taken down to the ground, the ground is not raised
  to it.** The game leaves the same gap on its own ground (the end of New Sorpigal's
  town wall hangs 30 cm above the slope), so it is no fault of the heights. Raising the
  ground to "the lowest face over each cell" buried crates, fountain rims and the steps
  of walls, whose tops are also the lowest thing over their own middle. A face added
  under the wall's open lower edge cannot bury anything: where it is not needed it lies
  in the ground or inside the wall.
- **Corners on a circle do not make a thing round; edges round the circle do.** The eight
  points where the wall panels of the game's square houses meet lie on a circle, and the
  first version bulged every house. A ring counts only if each corner is joined to the
  next by an edge.
- **A ring's corners are up to 4 % off their circle** (the game stores whole numbers; a
  well of radius 0.95 m has corners at 93 and 96), and a post standing on a rim puts its
  own corners on the rim's edge. Too tight a test leaves the top of a well flat on the
  two sides where its posts stand.
- **A tower of eight sides is a polygon on purpose: round its corners, not the tower.**
  The first version drew the dragon tower as a cylinder; the user asked for it to stay
  an eight-sided tower with rounded corners. Up to `POLYGON` sides the sides stay flat
  and only a band `CORNER` x the distance from the axis wide bends onto an arc at each
  corner, up the walls and down the roof's hips. More sides (a well of twelve) stand for
  a circle and are drawn round.
- **A face with an event that moves must go into buildings.gltf.** The viewer draws such
  faces itself, from the game's shape, unless there is a `face_<model>_<face>` for it.
  The cylinder moved the dragon tower's west side 30 cm out and its button's niche with
  it, but the button (a face with an event) was not written out, so the viewer drew it
  where the game has it: 26 cm behind the niche, seen through a gap inside the tower.
  Faces with an event that any rounding moves are now written out; on the polygons the
  button side does not move at all.
- **A round wall has things set into it.** A tower's door stands in a flat side: its
  frame, the panels around it and the corners of the neighbouring faces all lie on that
  flat side and must move out onto the curve together, the door in its recess by the
  same share. Left alone, the side with the door stays flat between round neighbours
  (seen on Misty Islands' dragon tower).
- **A tower with a house built against it has no full ring at the bottom.** Round is
  carried up and down from a full ring along the wall's upright edges, so the part of
  the shaft that shows is round and the house keeps its corners.
- **Two faces must cut the edge they share alike.** Each round edge of one axis is drawn
  in the same number of pieces whatever angle it spans; cut by its own angle, the gallery
  of the dragon tower (two rings whose corners do not line up) opened hairline gaps.
- **What stands on wheels is open underneath.** Bootleg Bay's circus wagons (`Wag_*`)
  were founded like walls: their trim, axle beams and the flat bottoms of their wheels
  were carried down to the ground and closed the room under the wagon. No measure of the
  shape tells them apart (a pier's deck or a guild's foot is as narrow and hangs as
  high, and Misty Islands' lighthouse hangs 16 cm on every side), so they are named:
  `ON_WHEELS` in `hd_buildings.py`. A new map with carts or wagons may need its models
  added there; look at every `b_` view.
- **Only what is drawn changes.** The collision shape and the faces one clicks stay the
  game's, so nothing about walking, doors or scripts depends on the new shapes; the test
  checks that.
- **Check every map that has this ground.** The flat door side and the tower with a house
  against it showed only on Misty Islands, the bulging houses first on New Sorpigal.

## Engine

- **A ray straight down a grid line passes through a height field.** The game puts many
  creatures on round coordinates; the collision shape is offset by half a millimetre
  (`terrain_hd.gd`, end of `build`). Without it creatures "hang in the air".
- **Mesh and collision shape split their cells along the same diagonal** (north-east to
  south-west), and `Terrain.height()` interpolates the same two triangles. Bilinear
  interpolation there is off by up to 6 cm.
- **Derivatives (`dFdx`, `textureGrad` arguments) are taken outside any `if` or `?:`.**
  Inside a branch they are undefined.
- **Self-test checks run `--headless`; pictures need a window with `--always-on-top`.**
  A hidden window draws nothing and the pictures are skipped or stale.
- **New PNGs need `--import` before the viewer can `load()` them.**

## Process

- Other sessions rebuild `assets/` and edit `main.gd`, `level.gd`, `selftest.gd`. A test
  that fails with "Parse JSON failed" met a rebuild; it is not the terrain.
- `terrain_hd/` lies outside `assets/` on purpose, so a rebuild keeps it.
