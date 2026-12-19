# Might and Magic VI asset formats

Source: GOG installer `setup_mm6_2.1.0.42.exe`. All values are little-endian. `cstr[n]` is a
zero-terminated string in an n-byte field; bytes after the terminator are often uninitialised junk.

## Rebuilding the output

    innoextract -e -I app -d game assets/setup_mm6_2.1.0.42.exe    # then move game/app/* up into game/
    python3 -m venv .venv && .venv/bin/pip install -r tools/requirements.txt
    .venv/bin/python tools/extract.py --mp4                         # or --only maps,scripts ...

| Output | Contents |
|---|---|
| `extracted/images/` | `bitmaps` (world textures), `icons` (UI, items, portraits), `screens` (PCX), `index.json` |
| `extracted/sprites/` | Sprites with their header palette; `recolored/<sprite>.pNNN.png` with the palettes the game uses |
| `extracted/fonts/` | Glyph atlas PNG plus metrics JSON |
| `extracted/tables/` | `.csv` from text tables, `.json` from binary tables |
| `extracted/scripts/` | Event scripts as readable `.txt` and structured `.json` |
| `extracted/maps/` | `.gltf` + `.bin` geometry, `.json` entities, `.height.png` for outdoor maps |
| `extracted/sounds/`, `videos/` | Original IMA ADPCM WAV; original `.smk` and converted `.mp4` |

Music is already plain MP3 in `game/Sounds/`: `<n>.mp3` is CD track n (2-16), and the "Redbook Track"
column of `mapstats` names the track of each map. Parsers are in `tools/mm6/`.

## Containers

**LOD** (`BITMAPS`, `SPRITES`, `icons`, `Games`): `"LOD\0"`, version string at 4, root record at 0x100
(`cstr[16] name, u32 start, u32 size, u32, u32 count`). At `start`: `count` records of
`cstr[16] name, u32 offset, u32 size, u32[2] zero`; offsets are relative to `start`.

**Audio.snd**: `u32 count`, then `cstr[40] name, u32 offset, u32 packed, u32 unpacked`. Payload is
zlib, or raw when the sizes are equal. Content is RIFF WAV, IMA ADPCM, 22050 Hz.

**Anims*.vid**: `u32 count`, then `cstr[40] name, u32 offset`. Size is implied by the next offset. Content is SMK2.

## Images

**Entry in icons / BITMAPS** (48-byte header):
`cstr[16] name, u32 imageSize, u32 packed, u16 w, h, log2w, log2h, w-1, h-1, u16 palette, u16, u32 unpacked, u32 bits`,
then data (zlib if `unpacked != 0`), then a 768-byte RGB palette for images. The same header wraps
non-image files (`bits = 0x100`). World textures hold four mip levels back to back.
`palNNN` entries have no pixels, only the palette.
Colour 0 is transparent if `bits & 0x200`, or if it is a cyan or magenta key colour.

**Sprite**: `cstr[12] name, u32 packed, u16 w, h, palette, u16, u16 yskip, u16, u32 unpacked`, then per
scanline `i16 first, i16 last, u32 offset` (`first < 0` = empty line), then zlib pixel runs. `palette` is N in `palN`.

The header palette is often a placeholder (bright green or magenta). **The real palette comes from `DSFT`**, which is how
one drawing becomes the A/B/C monster tiers.

**Font**: `u8 first, u8 last, u8 bpp, ..., u16 height` at 5, 32 bytes in all; `256 * (i32 left, width, right)`;
`256 * u32 offset`; pixels (0 empty, 1 shadow, 255 ink). `calig.fnt` uses an older layout:
`256 * u8 width`, `256 * u32 offset`.

## Binary tables (`*.BIN`)

`u32 count`, then fixed records. Field layouts are in `tools/mm6/tables.py`.

| Table | Record | Purpose |
|---|---|---|
| DSFT | 56 | Sprite animation frames. Header is `u32 frames, u32 groups`; a `u16[groups]` index, sorted by name, follows |
| DDECLIST / DOBJLIST | 80 / 52 | Decorations / items and projectiles |
| DMONLIST | 148 | Monster size, sounds and animation names |
| DTILE | 26 | Terrain tiles |
| DSOUNDS | 112 | Sound id to name |
| DTFT / DIFT / DPFT | 20 / 32 / 10 | Texture / icon / portrait animation |
| DCHEST / DOVERLAY | 36 / 8 | Chest types / overlays |

`sft` fields are direct DSFT **frame** indices. DSFT flags: 1 = another frame follows, 4 = group start,
0x10 = single view, `0x100 << view` = mirrored. Without 0x10, the view digit 0-4 is appended to the name and views 5-7 mirror 3-1.

## Maps (`Games.lod`)

Payload: `u32 packed, u32 unpacked`, zlib stream. `CD3.blv` and `d08.blv` were patched in place: their
stream ends with a gzip trailer (CRC32 + size) plus leftover bytes, so ordinary zlib calls reject them. They are intact.

Axes: x east, y north, z up. Angles: 2048 = full turn. Fixed point is 16.16.

**BLV (indoor)**, in order: 136-byte header (sizes of face, sector, light and door data at 0x68); vertices `i16[3]`;
faces (80); face vertex/UV arrays; texture names `cstr[10]`; face extras (36: UV offset, event id); extra names;
sectors (116) and their index lists; door count; decorations (28 + `cstr[32]` name); lights (12); BSP nodes (8);
spawns (20); outlines (12). UVs are in texels: add the extra's offset, divide by texture size.

**ODM (outdoor)**: five `cstr[32]` (name, file, version, sky, ground); four tilesets `u16 group, u16 firstTile`; 128x128 bytes
each of height (unsigned, x32), tile and attributes; models (188-byte header; `i32[3]` vertices in world space; 308-byte faces;
`u16` order; texture names `cstr[10]`; BSP nodes); decorations; object id list and 128x128 map; spawns.
A grid cell is 512 units; `x = (col-64)*512`, `y = (64-row)*512`. Tile byte below 90 is a direct DTILE index,
otherwise `tilesets[(t-90)/36].firstTile + (t-90)%36`.

**DLV / DDM (initial state)**: 8 bytes; revealed-map bits (875 indoor, 1936 outdoor); then counted arrays: actors (548), objects (100),
chests (4204: type, flags, 140 items of 28 bytes, grid); indoor only, 200 doors (80) and door data; 200 bytes
of map variables; 56 bytes of time data. Negative item ids -1..-6 mean random loot of that treasure level.

**Spawns**: type 3 = monster, 2 = item (index = treasure level). Monster index 1-3 is the map's monster 1-3 from
`mapstats`, as a group; 4-12 is one monster of a fixed tier: 4-6 = tier A of monster 1-3, 7-9 = B, 10-12 = C.
The spawn's `radius` field (always 32 in the maps looked at) is not read when monsters are placed.

**Filling a monster spawn point** (`MM6.exe` 0x455910; called for every spawn point when a map is loaded fresh,
from 0x455498 indoors and 0x469ea5 outdoors, and by the `SummonMonsters` script command at 0x43ea00):

- Index 1-3: count = low + rand() % (high - low + 1) from the `mapstats` "Appear #" column; the "Dif" column
  (capped at 4) picks the tier odds. Index 4-12: count 1, no roll.
- Tier roll per monster, r = rand() % 100 against a table at 0x4c0388 (three `u16` per setting): setting 1 =
  90 / 8 / 2 percent A / B / C, 2 = 70 / 20 / 10, 3 = 50 / 30 / 20, 4 = 30 / 40 / 30.
- The monster name is the `mapstats` picture name plus `A`, `B` or `C`, looked up in DMONLIST.
- If the actors already on the map plus the group would reach 500, the whole group is skipped.
- The first monster stands on the spawn point. Each later one is put at a random angle (rand() & 2047) at a fixed
  distance from it: 64 units indoors, 128 outdoors. Outdoors it keeps the spawn point's z. Indoors the place must be
  in the spawn point's sector and have a floor within 1024 units of its z (the monster then stands on that floor),
  otherwise the spawn point itself is used.
- `SummonMonsters slot, tier, count, x, y, z` builds a spawn point with index = slot + 3 x tier and passes the count.
- Many outdoor spawn points are stored at z = 0, under the ground, and one in New Sorpigal 175 m above it: the
  routine does not correct height; the game's actor movement does that afterwards.

### glTF export

Buffers keep game units; the root node converts to y-up and scales by 1/100. Indoor nodes are `sector_N` and `door_N`
(doors are separate so they can be animated, with travel data in the map JSON); outdoor nodes are `terrain`,
`shore_water` and `model_N_name`. Portals and invisible faces are left out. Decorations, monsters and lights are in the JSON only.

## Event scripts

Record: `u8 size, u16 event, u8 step, u8 opcode, args`. Opcodes and arguments are in `tools/mm6/evt.py`. Text arguments index the
map's `.STR` file (zero-separated strings), or `npctext` for `GLOBAL.EVT`.

In `MM6.exe`, the interpreter switch is at 0x43c948 (table 0x43e3c8). The variable switches are at 0x43fe68 (compare),
0x440834, 0x441303 and 0x44212f. Opcodes 0x14, 0x1B and 0x1C do nothing.

Ten files (`DBM1-5`, `DDB1`, `DWJ1`, `OUT`, `SPIRAL`, `LWSPIRAL`) are development leftovers in older encodings.

## Confidence

Proven: containers, images, sounds and map layouts consume every byte of every file, and stored checksums match. Computed
face normals match the stored ones across about 126,000 polygons.

Inferred, so check before relying on them:

- Which resistance and which of Speed / Accuracy each script variable means. Skill and condition numbers are not named.
- Most actor fields (only name, HP, level, AC, XP, size and position are decoded), most object fields, DSOUNDS type and flags,
  and DLV/DDM time data.
- `facet` and `decoration` ids in scripts are printed as stored.

Not covered: data compiled into `MM6.exe` (apart from the starting party and the menu layout, see the Godot viewer notes), save games, and the animation inside `extracted/videos` beyond standard Smacker decoding.

Defects in the original data: a few faces name textures that do not exist (`chkblkb`, `icwm043`, `drttyl`,
`li07a_b$`, `d3floor`, `flag043`) and 17 DSFT sprites were never shipped.

## Godot viewer

`tools/build_godot.py` converts maps into the assets of the Godot project in
`godot/mm6_redux`; see `godot/README.md`. What it relies on, and how sure each point is:

Checked against the data
- Doors are stored closed: every door in `d01` and `d02` has state 0 and its vertices sit
  exactly at the door's own offset arrays. `SetDoorState 1` moves them by `length` along
  `direction`.
- Texture coordinates of door faces are a projection of the vertex position: floors and
  ceilings use u = x, v = -y; other faces use u along (-ny, nx, 0)/|n_xy| and v = -z.
  With that, stored coordinates differ from the projection by a constant on 896 of 902
  door-face entries of the two maps.
- No vertex belongs to two doors, but 36 faces are listed by two doors.
- A decoration named `Party Start` marks where the party begins; yaw is in 1/2048 turns,
  0 = east, counter-clockwise.
- An event without a `Hint` line takes its hover text from its `EnterHouse` or
  `MoveToMap` house number (the Goblinwatch entrance works this way).

Inferred
- Face attribute bits, named after their apparent effect: `0x02000000` clickable (on 161
  of 162 outdoor event faces), `0x04000000` triggered by touch (floor plates, trip walls),
  `0x00040000` texture travels with the door, `0x1000`/`0x8000`/`0x8`/`0x20000` texture
  anchored to the left/right/top/bottom edge while a face is stretched.
- Door speed is in game units per second.
- The viewer settles creatures once instead of simulating movement: below the ground ->
  onto it, a walker in the air -> down to what is under it, a flyer keeps its height.
  That is what the game's movement code is assumed to end up with; it was not traced.
- Sector `min_ambient` is a darkness level, 0 = bright, 31 = black.
- In the 12-byte light record only the last field varies (55-640); the viewer treats it
  as strength. Its unit is unknown.
- A DSFT frame without flag `0x10` has one image per viewing angle (`<sprite>0` front to
  `<sprite>4` back); flag `0x01` means the next record continues the animation; one
  frame-time tick is taken as 1/16 s.

Buildings, people and dialogue (checked by playing the Goblinwatch key quest end to end)
- `EnterHouse n` refers to row `n` of `2DEvents.txt`: kind, name, keeper, keeper's title.
  For docks and stables the three cells after the price column list routes as
  `<place> <map square>,<days>,<travel days>`; `E2` is map `oute2`. The square is wrong in
  two rows: the ship Zephyr (58) lists `Mist E3` and Queen Catherine (59) `Volcano E3`.
  The viewer takes the outdoor map whose name in `MapStats.txt` starts with the place when
  exactly one does (`Mist` -> `oute2`), and the square otherwise (so `Volcano` stays
  `oute3`, which is not where that ship goes in the game).
- Terrain heights are unsigned: the game's height-of-a-cell routine at `0x46e340` clears
  `eax`, reads the byte into `al` and shifts left by 5. Every outdoor map stays at or
  below 127 except `outd3`, which has one cell of 250 among zeros at column 87, row 31
  (game x 11776, y 16896): a needle 8000 units tall north-west of Castle Ironfist's town.
  It is in the game's data and the viewer shows it as it is.
- `NPCdata.txt`: column 6 is the building a person stands in, columns 10-12 are up to
  three topics. A topic is an event number of `Global.evt`; its label is the row of that
  number in `NPCtopic.txt`.
- In `Global.evt`, `SetMessage n` shows row `n` of `NPCtext.txt`; `SetNPCTopic npc, slot,
  event` replaces one of a person's topics; `MoveNPC npc, house` moves them.
- In map scripts `SetMessage` only chooses a text; a later `SimpleMessage` shows it.
- A decoration's second extra field is the event started by using it (all 14 such
  values on New Sorpigal exist in its script). `SetSprite` addresses a decoration by its
  position in the map's decoration list.
- `OnLoadMap` can sit in the middle of an event: on entering the map, execution starts
  at that instruction, not at the top (the fruit trees restore their picked state so).
- The Misty Islands map names no sky texture.

The screen frame (the game draws at 640x480)
- Read from the frame routine at 0x417df0 in `MM6.exe` (offsets into a 640-wide screen
  of 16-bit pixels): `border3` at (0, 0), `border4` (0, 8), `border1.pcx` (468, 141),
  `border2.pcx` (0, 371); `tap1`-`tap4` goes at (468, 0) with its index 0 see-through
  (0x417960), and the status bar's `footer` at (0, 352) (0x418e50). That leaves
  (8, 8) 460x344 for the world. The small map's arch is thus at the top of the right
  panel, with the hirelings' windows, the books, food and gold and the four oval buttons
  below it. (The pieces also meet edge to edge with the arch at the bottom and
  `border1` at the top, which is how the viewer had them until the routine was read.)
- Checked: the four dark ovals in `border2` are exactly one portrait (59x79) each, at
  x = 22, 135, 248, 360, y = 12. A portrait carries its own oval rim.
- Checked: in `tap1`-`tap4` (the same arch under a dawn, day, dusk and night sky) pure
  red or pure green is a key colour. It marks the small map's opening, inside
  (16, 27) 147x112, and the compass slot (70, 10) 38x9.
- Checked: on the `compass` strip the labels are 30 pixels apart, 240 for a full turn;
  the strip is longer so that any heading has a whole slot's width of it.
- Checked: the outdoor pictures `icons.lod/<map>` (512x512) cover the whole
  65536-unit square of the map, north up: New Sorpigal's start marker lands at the town's
  south gate. Indoor maps have no picture; the BLV outline list (two vertices, two faces,
  a height, flags that are all 0 in the files) gives the wall lines.
- Read from `MM6.exe`: resetting the party (0x485fd7) gives the four members the classes
  9, 12, 3, 6 (rows of `class.txt`: Paladin, Archer, Cleric, Sorcerer) and the portraits
  0, 11, 9, 7, and copies their names from `global.txt` lines 506-509. A portrait above
  7 marks the character as female, so 0-7 are `malea`-`maleh` and 8-11 `girla`-`girld`;
  frame `01` of each is the resting face. (The pointer to `global.txt` line n is at
  0x56b830 + 4n.)
- Read from `MM6.exe`, the Escape menu: the draw code at 0x410128 puts `options`
  (460x344) at (8, 8), the frame's opening, and the pressed picture of the button under
  the mouse at `resume1` (18, 160), `control1` (242, 160), `new1` (18, 213), `load1`
  (242, 213), `save1` (18, 266), `quit1` (242, 266). (Screen positions are byte offsets
  into a 640-wide 16-bit picture: offset / 2 = y * 640 + x.) The viewer takes each
  pressed picture's box as the button; the game's own button boxes were not looked up.
- Read from `MM6.exe`, the Controls page (set up at 0x42d583, drawn at 0x40f550):
  `controlbg` (460x220) at (8, 132) over `options`. Buttons as x, y, width, height:
  Graphics Detail at y 211 and Turn Rate at y 261, each 74x18 at x 20, 95, 170; Walksound
  (21, 293) and Show Damage (21, 312), 224x16; for the three volumes at y 161 (sound),
  212 (music), 262 (voice) a left arrow at x 262 and a right arrow at x 438, 16x16, and
  the slider at x 278, 160x16; Resume Game (261, 292) 194x37, which sends message 0x71,
  the same as the Esc key. Drawn on top: the lit choice (`con_high`, `con_med`, `con_low`;
  `con_smoo`, `con_32x`, `con_16x`) one pixel inside its button, x from the table at
  0x4bcddc (171, 96, 21 for value 0, 1, 2); `con_x` at the two tick positions; the knob
  of a volume at x 278 + 16 * step, picture `convol10` for step 0 up to `convol90` for
  step 8 and `convol00` for step 9. `con_resh`, a pressed Resume Game, is in the files
  but not named in the program.
- Read from `MM6.exe`, the settings (registry names and defaults at 0x457af1): `soundflag`,
  `musicflag`, `CharVoices` 0-9, default 9; `WalkSound`, `ShowDamage` default 1;
  `graphicsmode` 0 = high, 1 = medium, 2 = low, default 0; `TurnDelta` stored as 0-3:
  0 = choose by the computer's speed (16x below 199, else 32x), 1 = 16x, 2 = 32x,
  3 = smooth. In play the turn rate is 128, 64 or 0: 2048ths of a turn added per turn
  action, or 0 for turning by elapsed time (0x4652ed). A volume step v plays at
  0.11 * v of full (table of floats at 0x4be38c, times 128); an arrow moves one step, a
  click on the slider sets (x - 278) / 16 (0x42b5bf). The ask-twice lines of Quit and
  New Game are `global.txt` 82 and 201.
- The viewer's own, for wide windows: the frame is cut at x = 8, 24, 452, 466 and 468
  and at y = 352. The top edge's middle (x 24-452) is stretched, the right panel moves
  out whole, and the plate under the opening (x 8-466: status bar and portraits) stays
  in the middle between two pillars (the 14 pixels of marble column at x 466-480 of the
  frame's lower right). The blank plates beside them keep the portrait plate's rims,
  its sill (5 rows on top, 4 below) and its notched corners; their stone is the
  list of the Load Game screen (`icons.lod/loadsave`, x 16-192, y 191-328), with the
  ruled lines at rows 208, 228, ... 328 taken out by filling in from the rows beside
  them, brought to the tone of the plain strips between the portraits (x 114, 227,
  340) and laid end to end, every other piece mirrored.

Sound effects (read from `MM6.exe` unless marked otherwise)
- The sounds in `Audio.snd` are WAV files in Microsoft IMA ADPCM (format 17, 22050 Hz,
  one or two channels, 1017 samples a block of 512 bytes a channel). `DSOUNDS` gives
  each a number; the routine that plays a number is 0x48eb40 (object 0x9cf598), called
  from 207 places with the arguments number, source, repeat, x, y, 0, volume, 0. Source
  -1 or 0 with x = -1 is a sound without a place; 0x324 is the party's steps, 0x32e a
  building's door, door * 8 + 1 a door of the map.
- The menu (message switch at 0x42b348): New Game (0x7c) and Quit (0x84) play 20001
  `quest` with their question; Quit's second click plays 7 `wooddrclose` (0x42dd42).
  Resume, Controls, Load and Save play nothing, nor does opening the menu. On the
  Controls page a click on the sound volume (0x6f) plays 218 `church` after setting
  it, on the music volume (0x70) 217 `harp` at the new music volume, on the voice
  volume (0xba) 5044 `MaleA22a` at the new voice volume - the last two not at step 0.
  The detail and turn-rate choices and the two ticks are silent.
- A button of the frame that shows a pressed picture (the small map's + and -) plays
  75 `StartMainChoice02` when the picture is drawn (0x410330 and the cases after it).
- Scripts (interpreter cases near 0x43df00): `EnterHouse` plays 6 `enter`; leaving a
  building plays 7 `wooddrclose` (0x42bd05); `MoveToMap` within the map plays 232
  `teleport`; `PlaySound` passes its number with source 0 and its x and y. Opening a
  chest plays 208 `openchest0101` (0x41e604). Adding gold goes through the party's
  "found gold" routine, which plays 200 `gold01` (0x41f06b); setting or taking gold is
  silent. `Set` (switch at 0x440834), `Add` (0x441303) and `Subtract` (0x44212f) play
  20001 `quest` for QBit, Award, Experience, Food and FoodRandom, and `Set` and `Add`
  also for every statistic, resistance, skill and condition, sex, class, HP, SP and
  PlayerBit - whether or not the value was already there. Silent: Item, NpcHired,
  Reputation, SkillPoints, Age, the map variables, the autonotes. (For `Subtract` only
  the variables named first were traced; the viewer treats the rest as for `Add`.)
- Footsteps (0x464c74 indoors, 0x466624 outdoors), only with `WalkSound` on and when a
  counter at 0x908cdc has run out: if the party moved more than 16 units (indoors) or 8
  (outdoors) since the last tick and stands on something, a sound is played with
  source 0x324 and repeat 1; else the source is stopped and the counter set to 64
  (half a second). Indoors: 103 `WalkWood` / 64 `RunWood`, on a water floor 102
  `WalkWaterIndoor` / 63 `RunWaterIndoor`. Outdoors on a building: the same wood; on
  the ground the routine at 0x46e380 answers for the square under the party (column
  (x >> 9) + 64, row 63 - (y >> 9)): a tile byte below 90, or with no tileset, gives 92
  `WalkDirt`; else the tile's tileset (as for its texture) names a DTILE record whose
  `tileset` field is the kind of ground: 0 and 8 grass (93), 1 snow (97), 2 desert
  (91), 3 cooled lava (90), 5 water (101), 6 badlands (88), 7 swamp (100), 10-17 and
  22-27 road (96), every other up to 27 mud (95). The Run sound is always 39 lower.
- Doors (0x4603e0): while a door moves, every tick plays the map's door sound with the
  door as source and repeat 1; when it arrives, the sound one higher plays once. Not
  for doors with attribute bit 2 or without vertices. The map's door sound is a table
  of words at 0x4c3b74 by the map's MapStats number: 300 for all outdoor maps, then
  one of 300-308 (wood, with 301-309 the latch) or 400-408 (stone, with the thud).
- Decorations: `DDECLIST` has a sound number for five kinds (campfire 4, fountain 10,
  boat 18, cauldron 228, memory crystal 229). Not traced: how the game plays them and
  how far any sound carries. The viewer loops them at the decoration and lets every
  placed sound fade over 45 m.
- Not traced: creature sounds, spell sounds, the party's voices.
- Inferred from the art alone: where the health and spell bars (`hitsfull`, `manafull`)
  and the gem (`buttgem`) sit beside a portrait, where numbers and status text sit in
  their fields, that `mapback` is the small map's indoor background (it lines up with the
  arch at (14, 24)), and that `mapdir1`-`mapdir8` run anticlockwise from north-east.
- Taken from how later games of the series are known to work, not traced here: small
  map zoom steps of 512, 1024 and 2048 (65536 units shown as that many pixels), `lucida`
  for the status bar and `smallnum` for food and gold.

